"""Regression cases for the header scanner and static musl link contract."""

import os
import re
import unittest

from api_coverage import (
    MUSL_WRAPPERS, declaration_names, nm_functions, source_locations, source_map, wrapped_exports,
)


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
        self.assertEqual(list(source_locations("int stray(void) {return 1;}", ".c")), [])
        nelua = """-- <cexport, codename 'unused'>
--[=[ <cexport, codename 'also_unused'>
]=]
<cimport, codename 'foreign'>
<cexport, codename '__wrap_fread'>
<cexport,
    codename "strtol">
"""
        self.assertEqual(list(source_locations(nelua, ".nelua")), [("fread", 5), ("strtol", 7)])
        asm = "/*\nunused:\n*/\nentry:\n ret\n\n  next:"
        self.assertEqual(list(source_locations(asm, ".S")), [("entry", 4), ("next", 7)])

    def test_source_map_only_links_public_definitions(self):
        sources = {
            "malloc": {"src/b.nelua", "src/a.nelua#L1", "src/a.nelua"},
            "nelibc_private": {"src/a.nelua#L2"},
            "declared_only": {"src/c.nelua#L3"},
            "unknown": set(),
        }
        data = source_map(sources, {"malloc", "nelibc_private", "unknown"}, None)
        self.assertEqual(data, {"revision": None, "files": {"malloc": [
            "src/a.nelua#L1", "src/b.nelua",
        ]}})

    def test_nested_attributes(self):
        self.assertEqual(declaration_names("""
struct control { unsigned len; } __attribute__((aligned(sizeof(size_t))));
__attribute__ ((aligned((2 * sizeof(int))))) int send(int fd);
int take(void) __attribute__((deprecated("use other() instead")));
int done(void);
"""), {"send", "take", "done"})

    def test_generated_exports_use_the_defining_member(self):
        output = """
complex-abi-x86_64.o:
00000000 T cabs
00000040 T cacosl
         U hypot
unrelated.o:
00000020 T unrelated
00000060 D data
lib.a(credential-adapter-standalone-zig.o):
00000000 T setgid
alloc-exports-standalone-gcc.o:
00000000 W malloc
"""
        self.assertEqual(dict(nm_functions(output)), {
            "cabs": "src/complex_abi.nelua", "cacosl": "src/complex_abi.nelua",
            "unrelated": None, "setgid": "src/credential_adapter.nelua",
            "malloc": "src/alloc/standalone_exports.nelua",
        })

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
