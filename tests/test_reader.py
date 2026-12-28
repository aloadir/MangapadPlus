import ctypes as c
import random
import subprocess
import tempfile
import unittest
from pathlib import Path

D, I = c.c_double, c.c_int


def compiled(folder, broken):
    header = Path('app/core/MPLayout.h').read_text()
    if broken:
        header = header.replace('rtl ? count-page : page', 'page')
    path = Path(folder) / ('broken.so' if broken else 'layout.so')
    subprocess.run(['cc', '-std=c11', '-shared', '-fPIC', '-x', 'c', '-',
                    '-lm', '-o', path], input=header.replace('#pragma once', '').replace(
                        'static inline ', ''), text=True, check=True)
    lib = c.CDLL(str(path))
    for name, args, ret in [('MPNearest', [D,D,I,I], I), ('MPSlot', [I,I,I], I),
                            ('MPHeight', [D,D], D), ('MPZone', [D,D], I),
                            ('MPAt', [D,c.POINTER(D),I], I), ('MPResume', [I,I,I], I)]:
        fn = getattr(lib, name)
        fn.argtypes, fn.restype = args, ret
    return lib


class Reader(unittest.TestCase):
    def simulate(self, lib):
        rng = random.Random(310)
        n, p, w, mode = 36, 0, 768, 1
        ratios = [0.0]*n
        late = []
        generation = 0
        for _ in range(40000):
            action = rng.randrange(8)
            if action == 0:
                w = 1792-w
                generation += 1
            elif action == 1:
                mode = rng.randrange(3)
                generation += 1
            elif action == 2:
                x = rng.random()
                direction = -1 if x < .24 else 1 if x > .76 else 0
                self.assertEqual(lib.MPZone(x*w, w), direction)
                p = min(n, max(0, p+direction*(-1 if mode == 1 else 1)))
            elif action == 3:
                p = rng.randrange(n+1)
            elif action == 4:
                late.append((generation, rng.randrange(n), rng.choice([0,.2,.5,.7,1.4])))
            elif action == 5 and late:
                ticket, index, aspect = late.pop(0)
                if ticket == generation and aspect:
                    ratios[index] = aspect
            elif action == 6:
                saved = rng.randrange(-3, n+4)
                read = rng.choice([0,1])
                self.assertEqual(lib.MPResume(saved,n,read), saved if 0<=saved<n and not read else 0)
            if mode != 2:
                slot = lib.MPSlot(p,n,mode)
                self.assertEqual(slot, n-p if mode else p)
                pos = slot*w+rng.uniform(-.49,.49)*w
                self.assertEqual(lib.MPNearest(pos,w,n,mode),p)
            else:
                tops = (D*(n+1))()
                for j, ratio in enumerate(ratios):
                    tops[j+1] = tops[j] + lib.MPHeight(w,ratio)
                self.assertEqual(lib.MPAt(tops[p], tops,n), p)
                if p<n:
                    self.assertEqual(lib.MPAt(tops[p+1]-1,tops,n),p)
                y = rng.uniform(-30,tops[n]+100)
                self.assertEqual(lib.MPAt(y,tops,n),max(0,sum(t<=y for t in tops)-1))

    def test_layout(self):
        with tempfile.TemporaryDirectory() as d:
            self.simulate(compiled(d, False))
            with self.assertRaises(AssertionError):
                self.simulate(compiled(d, True))
