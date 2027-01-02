#!/usr/bin/env python3
"""Use tiny synthetic trees to exercise the runtime source policy."""

import hashlib
from pathlib import Path
import tempfile
import unittest

from runtime_sources import REGISTER, check_paths, inspect


class RuntimeSources(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name)
        for name in ("src", "include", "tools"):
            (self.root / name).mkdir()
        self.register = self.root / REGISTER
        self.register.touch()
        self.module = self.root / "src/main.nelua"
        self.module.write_text("## cinclude '<stdio.h>'\nlocal function close(fd: cint): cint <cimport> end\n")
        (self.root / "include/main.h").write_text("int close(int);\n")

    def errors(self):
        return "\n".join(inspect(self.root)["errors"])

    def test_declarations_and_nelua(self):
        self.assertEqual(self.errors(), "")
        totals = inspect(self.root)["totals"]
        self.assertEqual(totals["Nelua"]["files"], 1)
        for language in ("C", "Private header"):
            self.assertEqual(totals[language], {"files": 0, "lines": 0})

    def test_compiler_directives(self):
        for code in ("## cemit 'int f(void) { return 1; }'", "##[[\ncemit('...')\n]]",
                     "## cinclude [[#define X 1]]", "## cinclude '<stdio.h>' .. extra",
                     "## cinclude 'private.c'", "## cfile 'a.c'", "## linklib 'm'",
                     "## cemitdefn '...'", "## cincdir './src'", "## linkdir '.'",
                     "##[[\ncflags('-include a.c')\n]]", "## io.popen('build')",
                     "## os.execute('cc')", "## dofile('local.lua')",
                     "## pragmas.cflags = '-include /tmp/a.c'", "#include <stdio.h>"):
            with self.subTest(code=code):
                self.module.write_text(code)
                self.assertIn("compiler directive", self.errors())

    def test_abi_annotations_are_declarations(self):
        for annotation in ("cimport 'close'", 'codename "close"', "cqualifier '__thread'",
                           "cattribute '__pure__'", "cexport, codename 'f', cattribute 'weak'"):
            with self.subTest(annotation=annotation):
                self.module.write_text(f"local function f(): cint <{annotation}> end")
                self.assertFalse(self.errors())
        for annotation in ("cimport 'f(); int extra(void)'", "cexport 'f() {}'",
                           "codename #[arbitrary]#", "cattribute 'weak)); int injected('",
                           "cqualifier 'int f() {}'", "cpostqualifier 'volatile'",
                           "codename [[foo; int injected]]", "cimport('bad')"):
            with self.subTest(annotation=annotation):
                self.module.write_text(f"local function f(): cint <{annotation}> end")
                self.assertIn("annotation", self.errors())

    def test_no_c_source_or_private_header_even_if_registered(self):
        for name in ("src/bridge.c", "src/internal.h"):
            with self.subTest(name=name):
                path = self.root / name
                path.write_text("int f(void) { return 0; }\n")
                digest = hashlib.sha256(path.read_bytes()).hexdigest()
                self.register.write_text(f"{name}\tabi\t{digest}\tNative ABI\n")
                self.assertIn("unexpected file", self.errors())
                path.unlink()

    def test_new_changed_and_stale_assembly(self):
        path = self.root / "src/bridge.S"
        path.write_text(".text\n")
        self.assertIn("missing from", self.errors())
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        self.register.write_text(f"src/bridge.S\tassembly\t{digest}\tEntry point\n")
        self.assertEqual("", self.errors())
        path.write_text(".text\nret\n")
        self.assertIn("changed since", self.errors())
        path.unlink()
        self.assertIn("stale", self.errors())

    def test_hidden_files_and_headers(self):
        for name in ("src/source.inc", "src/extra.S", "src/lib.o", "include/foreign.c"):
            with self.subTest(name=name):
                path = self.root / name
                path.write_text("")
                self.assertIn(name, self.errors())
                path.unlink()
        header = self.root / "include/test.h"
        for source in ("static inline int f(void) {return 0;}", "int f(void)\n{return 0;}",
                       '#include "../tools/consumer.c"'):
            header.write_text(source)
            self.assertIn("include/test.h", self.errors())

    def test_header_helpers_are_declarations(self):
        header = self.root / "include/macros.h"
        header.write_text("void __nelibc_clear(void *set);\n#define CLEAR(set) __nelibc_clear(set)\n")
        self.assertEqual("", self.errors())
        header.write_text("#define CLEAR(set) \\\n do { (set)[0] = 0; } while (0)\n")
        self.assertIn("statement macro", self.errors())
        header.write_text("static inline int f(void) {return 0;}\n")
        digest = hashlib.sha256(header.read_bytes()).hexdigest()
        self.register.write_text(f"include/macros.h\tinline\t{digest}\tHelper\n")
        self.assertIn("move the header function", self.errors())

    def test_build_recipes(self):
        recipe = self.root / "profile.mk"
        recipe.write_text("test: tools/consumer.c src/memory.nelua src/vector.S\n"
                          "\t$(NELUA) --print-code -r $< > $(OUT)/test-generated.c\n")
        self.assertFalse(self.errors())
        for rule in ("$(CC) -c src/bridge.c", "input: src/sys/bridge.h",
                     "echo body >> $(OUT)/generated.c", 'print("__asm__(" + text)'):
            with self.subTest(rule=rule):
                recipe.write_text(rule)
                self.assertIn("runtime build rules", self.errors())

    def test_non_text_and_links(self):
        self.module.write_bytes(b"\0ELF")
        self.assertIn("binary data", self.errors())
        self.module.unlink()
        self.module.symlink_to("../include/main.h")
        self.assertIn("symlink", self.errors())

    def test_caller_sources(self):
        for folder in ("examples", "benchmarks/comparison"):
            location = self.root / folder
            location.mkdir(parents=True)
            source = location / "main.nelua"
            source.write_text("## cinclude '<math.h>'\n")
            self.assertFalse(self.errors())
            source.write_text("## cemit 'return 1;'\n")
            self.assertIn("unreviewed compiler directive", self.errors())
            source.unlink()
            for ext in (".c", ".C", ".h", ".inc", ".cpp"):
                extra = source.with_suffix(ext)
                extra.touch()
                self.assertIn("write the caller in Nelua", self.errors())
                extra.unlink()

    def test_generated_files_do_not_belong_in_git(self):
        errors = []
        check_paths(["src/bridge.S", "tools/consumer.c", "benchmarks/bench.S", "examples/hello.nelua"], errors)
        self.assertFalse(errors)
        check_paths(["src/bridge.c", "outside.c", "tools/__pycache__/scan.pyc", "examples/test.o"], errors)
        self.assertEqual(len(errors), 4)


if __name__ == "__main__":
    unittest.main()
