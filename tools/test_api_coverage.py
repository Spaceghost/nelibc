"""Regression cases for the header scanner and static musl link contract."""

import os
import re
import unittest

from api_coverage import MUSL_WRAPPERS, declaration_names, source_names, wrapped_exports


class CoverageTests(unittest.TestCase):
    def test_linkage_attributes_and_macros(self):
        declarations = declaration_names(r"""
#ifdef __cplusplus
extern "C" {
typedef unsigned long thrd_t;
#else
typedef struct __pthread *thrd_t;
#endif
#define EXAMPLE(name) \
    int name(void)
__NELIBC_COMPARE(double, d, __fpclassify)
struct __attribute__((packed)) header { int field; };
__attribute__((const)) int *location(void);
int spawn(thrd_t *, int (*start)(void *), void *);
static inline int helper(void) { return 0; }
int tail(void) __attribute__((aligned(16)));
#ifdef __cplusplus
}
#endif
""")
        self.assertEqual(declarations, {"location", "spawn", "tail"})

    def test_sources(self):
        c = """
#define SENTINEL ((char *)&value)
FILE *setmntent(const char *path, const char *mode) {
    if (strcmp(path, mode)) { return NULL; }
    return fopen(path, mode);
}
DEFINE_CALL(wrapper, other)
"""
        names = source_names(c, ".c")
        self.assertTrue({"setmntent", "wrapper"} <= names)
        self.assertFalse({"strcmp", "fopen"} & names)
        self.assertIn("entry", source_names("entry:\n ret", ".S"))
        self.assertIn("fread", source_names("codename '__wrap_fread'", ".nelua"))

    def test_nested_attributes(self):
        self.assertEqual(declaration_names("""
struct control { unsigned len; } __attribute__((aligned(sizeof(size_t))));
__attribute__ ((aligned((2 * sizeof(int))))) int send(int fd);
int take(void) __attribute__((deprecated("use other() instead")));
int done(void);
"""), {"send", "take", "done"})
        self.assertEqual(source_names("""
__attribute__((aligned(sizeof(void *)))) int probe(void) { return 0; }
""", ".c"), {"probe"})

    def test_parenthesized_declarators(self):
        self.assertEqual(declaration_names("""
int (ns_msg_getflag)(ns_msg, int);
extern const char *( lookup ) (const char *);
extern int (*callback)(int);
void (*signal(int, void (*)(int)))(int);
"""), {"ns_msg_getflag", "lookup", "signal"})

    def test_wrapper_scope(self):
        symbols = {"__wrap_test", "__wrap_free", "__wrap_fread", "fread"}
        self.assertEqual(wrapped_exports("zig_musl", symbols), {"free"})
        self.assertEqual(wrapped_exports("gcc_glibc", symbols), set())
        if "MUSL_STDIO_WRAP_FLAGS" in os.environ:
            flags = os.environ["MUSL_STDIO_WRAP_FLAGS"]
            self.assertEqual(set(re.findall(r"--wrap=(\w+)", flags)), MUSL_WRAPPERS)


if __name__ == "__main__":
    unittest.main()
