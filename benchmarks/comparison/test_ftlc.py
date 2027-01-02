"""Regression checks for FTLC options and export evidence."""
import os
import unittest
from unittest.mock import patch

from ftlc import compiler_flags, unit_exports


class CompilerFlagsTest(unittest.TestCase):
    @patch.dict(os.environ, {}, clear=True)
    def test_per_suite_defaults_and_target_override(self):
        self.assertEqual(compiler_flags(), ['-O3'])
        self.assertEqual(compiler_flags('-O2'), ['-O2'])
        self.assertEqual(compiler_flags(''), [])
        os.environ['FTLCFLAGS'] = '-O3 -march=x86-64'
        for default in ('-O3', '-O2', ''):
            self.assertEqual(compiler_flags(default), ['-O3', '-march=x86-64'])


def unit(source, defs, path='test.c'):
    fields = [('path', path), ('target', 'x64-linux'), ('lang', 'c'), ('defs', defs), ('source', source)]
    body = ''.join(f'{key} {len(value)}\n{value}\n' for key, value in fields)
    return b'\x7fELF\x00ftlc-unit 1\n' + body.encode('ascii')


class ExportTest(unittest.TestCase):
    def test_public_function_and_private_runtime_names(self):
        source = ('NELUA_CEXPORT int __attribute__((__pure__)) isdigit(int c);\n'
                  'NELUA_CIMPORT void free(void* ptr);\n')
        self.assertEqual(unit_exports(unit(source, 'isdigit\nfree\nerrno\n')), {'isdigit'})

    def test_import_does_not_confirm_an_export(self):
        with self.assertRaisesRegex(ValueError, 'unconfirmed'):
            unit_exports(unit('NELUA_CEXPORT int atoi(const char* s);', 'atol\n'))

    def test_assembly_member_has_no_public_nelua_exports(self):
        path = 'src/memory_x86_64.S'
        helper = 'nelibc_x86_64_sse_memcpy\n'
        self.assertEqual(unit_exports(unit('', helper, path), assembly=True), set())
        for invalid in (unit('', helper), unit('', '', path),
                        unit('NELUA_CEXPORT void f(void);', helper + 'f\n', path)):
            with self.assertRaisesRegex(ValueError, 'assembly'):
                unit_exports(invalid, assembly=True)

    def test_truncated_and_foreign_objects(self):
        obj = unit('NELUA_CEXPORT void* memcpy(void* d, const void* s, size_t n);', 'memcpy\n')
        for invalid in (obj[:-1], obj.replace(b'unit 1', b'unit 2'), b'\x7fELF'):
            with self.assertRaises(ValueError):
                unit_exports(invalid)


if __name__ == '__main__':
    unittest.main()
