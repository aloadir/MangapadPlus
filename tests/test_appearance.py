import ctypes
from pathlib import Path
import subprocess
import tempfile
import unittest


def linear(v):
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def luminance(rgb):
    return sum(weight * linear(((rgb >> shift) & 255) / 255)
               for weight, shift in zip((.2126, .7152, .0722), (16, 8, 0)))


class Appearance(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with tempfile.TemporaryDirectory() as folder:
            lib = Path(folder) / 'palette.so'
            subprocess.run(['cc', '-shared', '-fPIC', '-I', str(Path(__file__).resolve().parents[1]),
                            '-x', 'c', '-', '-o', lib], check=True, text=True, input="""
#include "app/ui/MPPalette.h"
double gray(unsigned theme,int role) { return MPGray(theme,role); }
unsigned rgb(unsigned index,int dark) { return MPRGB(index,dark); }
""")
            cls.palette = ctypes.CDLL(str(lib))
            cls.palette.gray.restype = ctypes.c_double

    def readable(self, a, b):
        self.assertGreaterEqual((max(a, b) + .05) / (min(a, b) + .05), 4.5)

    def test_themes_and_accents(self):
        for theme in range(3):
            canvas, panel, ink, secondary, pressed = [
                linear(self.palette.gray(theme, role)) for role in range(5)]
            self.readable(ink, pressed)
            for bg in (canvas, panel, linear((.937, .10, 0)[theme])):
                self.readable(ink, bg)
                self.readable(secondary, bg)
            for index in range(6):
                with self.subTest(theme=theme, accent=index):
                    accent = luminance(self.palette.rgb(index, theme != 0))
                    for bg in (canvas, panel, 0 if theme else 1):
                        self.readable(accent, bg)

    def test_invalid_accent(self):
        for dark in range(2):
            self.assertEqual(self.palette.rgb(99, dark), self.palette.rgb(0, dark))
