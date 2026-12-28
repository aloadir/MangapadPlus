import ctypes as c
import subprocess
import tempfile
import unittest
import zipfile
import os
from pathlib import Path
from unittest.mock import patch


class Archives(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.temp.cleanup)
        cls.file = Path(cls.temp.name) / 'book.cbz'
        so = cls.file.with_suffix('.so')
        subprocess.run(['cc', '-Wall', '-Wextra', '-Werror', '-shared', '-fPIC',
                        'app/core/MPZip.c', '-lz', '-o', so], check=True)
        cls.lib = lib = c.CDLL(str(so))
        ptr, size = c.c_void_p, c.c_size_t
        for name, ret, args in [('open', ptr, [c.c_char_p]), ('count', size, [ptr]),
                                ('name', c.c_char_p, [ptr, size]), ('close', None, [ptr]),
                                ('read', ptr, [ptr, size, c.POINTER(size)])]:
            fn = getattr(lib, 'mp_' + name)
            fn.argtypes, fn.restype = args, ret

    def archive(self, method=0):
        with zipfile.ZipFile(self.file, 'w', method) as z:
            z.writestr('__MACOSX/x.jpg', b'x')
            z.writestr('readme.txt', b'n')
            z.writestr('Ação/10.JPEG', self.data)
        return self.file.read_bytes()

    def setUp(self):
        self.data = os.urandom(65537)

    def read(self, raw, corrupt=False):
        self.file.write_bytes(raw)
        lib = self.lib
        z = lib.mp_open(bytes(self.file))
        self.assertTrue(z)
        try:
            self.assertEqual(lib.mp_count(z), 1)
            self.assertEqual(lib.mp_name(z, 0).decode(), 'Ação/10.JPEG')
            n = c.c_size_t()
            self.assertFalse(lib.mp_read(z, 1, c.byref(n)))
            p = lib.mp_read(z, 0, c.byref(n))
            if corrupt:
                self.assertFalse(p)
            else:
                self.assertTrue(p)
                self.assertEqual(c.string_at(p, n.value), self.data)
            c.CDLL(None).free(c.c_void_p(p))
        finally:
            lib.mp_close(z)

    def test_formats(self):
        for method in (0, 8):
            raw = self.archive(method)
            self.read(raw)
            self.read(b'prefix' + raw)
        with patch.object(zipfile, 'ZIP64_LIMIT', 32):
            raw = self.archive(8)
            self.assertIn(b'PK\x06\x06', raw)
            self.read(raw)
            self.read(b'prefix' + raw)

    def test_rejections(self):
        raw = self.archive()
        self.read(raw.replace(self.data, b'x' * len(self.data)), True)
        i = raw.rindex(b'PK\x01\x02')
        for bad in [b'', raw[:-10], raw[:i+8]+b'\x01'+raw[i+9:],
                    raw[:i+24]+(105000000).to_bytes(4,'little')+raw[i+28:]]:
            self.file.write_bytes(bad)
            self.assertFalse(self.lib.mp_open(bytes(self.file)))
        self.file.unlink()
        self.assertFalse(self.lib.mp_open(bytes(self.file)))
