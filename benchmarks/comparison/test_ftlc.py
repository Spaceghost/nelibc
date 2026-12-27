"""Regression checks for the two independent pieces of FTLC export evidence."""
import unittest

from ftlc import unit_exports


def unit(source, defs):
    fields = [('target', 'x64-linux'), ('lang', 'c'), ('defs', defs), ('source', source)]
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

    def test_truncated_and_foreign_objects(self):
        obj = unit('NELUA_CEXPORT void* memcpy(void* d, const void* s, size_t n);', 'memcpy\n')
        for invalid in (obj[:-1], obj.replace(b'unit 1', b'unit 2'), b'\x7fELF'):
            with self.assertRaises(ValueError):
                unit_exports(invalid)


if __name__ == '__main__':
    unittest.main()
