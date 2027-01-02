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
        self.assertEqual(inspect(self.root)["totals"]["Nelua"]["files"], 1)

    def test_compiler_directives(self):
        for code in ("## cemit 'int f(void) { return 1; }'", "##[[\ncemit('...')\n]]",
                     "## cinclude [[#define X 1]]", "## cinclude '<stdio.h>' .. extra",
                     "## cinclude 'private.c'", "## cfile 'a.c'", "## linklib 'm'",
                     "## pragmas.cflags = '-include /tmp/a.c'", "#include <stdio.h>"):
            with self.subTest(code=code):
                self.module.write_text(code)
                self.assertIn("compiler directive", self.errors())

    def test_new_changed_and_stale_sources(self):
        path = self.root / "src/bridge.c"
        path.write_text("extern int f(void);\n")
        self.assertIn("missing from", self.errors())
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        self.register.write_text(f"src/bridge.c\tabi\t{digest}\tNative ABI\n")
        self.assertEqual("", self.errors())
        path.write_text("int f(void) { return 0; }\n")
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
        for source in ("static inline int f(void) {return 0;}", "int f(void)\n{return 0;}"):
            header.write_text(source)
            self.assertIn("include/test.h", self.errors())

    def test_non_text_and_links(self):
        self.module.write_bytes(b"\0ELF")
        self.assertIn("binary data", self.errors())
        self.module.unlink()
        self.module.symlink_to("../include/main.h")
        self.assertIn("symlink", self.errors())

    def test_generated_files_do_not_belong_in_git(self):
        errors = []
        check_paths(["src/bridge.c", "tools/consumer.c", "benchmarks/bench.S", "examples/hello.c"], errors)
        self.assertFalse(errors)
        check_paths(["outside.c", "tools/__pycache__/scan.pyc", "examples/test.o"], errors)
        self.assertEqual(len(errors), 3)


if __name__ == "__main__":
    unittest.main()
