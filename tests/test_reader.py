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
    for name, args, ret in [('MPSpreads', [I,c.POINTER(D),I,I,c.POINTER(I),c.POINTER(I)], I),
                            ('MPLeftHalf', [I,I], I), ('MPNearest', [D,D,I,I], I), ('MPSlot', [I,I,I], I),
                            ('MPHeight', [D,D], D), ('MPZone', [D,D], I),
                            ('MPAt', [D,c.POINTER(D),I], I), ('MPResume', [I,I,I], I)]:
        fn = getattr(lib, name)
        fn.argtypes, fn.restype = args, ret
    return lib


class Reader(unittest.TestCase):
    def test_all_four_margins(self):
        with tempfile.TemporaryDirectory() as folder:
            lib = compiled(folder, False)
            lib.MPWhiteEdge.argtypes = [c.POINTER(c.c_ubyte)]
            lib.MPWhiteMargin.argtypes = [I, I, I]
            for n in range(65):
                line = (c.c_ubyte * 64)(*([128]*n + [127]*(64-n)))
                self.assertEqual(lib.MPWhiteEdge(line), n > 32)
            for mask in range(16):
                for edge in range(4):
                    self.assertEqual(lib.MPWhiteMargin(0, mask, edge), 0)
                    self.assertEqual(lib.MPWhiteMargin(1, mask, edge), 1)
                    self.assertEqual(lib.MPWhiteMargin(2, mask, edge), (mask >> edge) & 1)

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

    def test_portrait_landscape_spreads(self):
        with tempfile.TemporaryDirectory() as d:
            lib = compiled(d, False)
            lib.MPFitHalf.argtypes = [D,D,D,D,I,c.POINTER(D)]
            lib.MPFitHalf.restype = None
            for rtl in (0, 1):
                for shift in (0, 1):
                    for w,h in ((768,1024), (1024,768), (768,1024)):
                        first, slot = (I*8)(), (I*8)()
                        n = lib.MPSpreads(7,(D*7)(.7,.7,.7,.7,1.6,.7,.7),1,shift,first,slot)
                        self.assertEqual(slot[1], slot[0 if shift else 2])
                        self.assertEqual(first[slot[4]+1]-first[slot[4]], 1)
                        pos = lib.MPSlot(slot[1],n,rtl)*w
                        self.assertEqual(lib.MPNearest(pos,w,n,rtl),slot[1])
                        for second in (0,1):
                            left = lib.MPLeftHalf(second,rtl)
                            for iw,ih in ((700,1000),(350,1200)):
                                r = (D*4)()
                                lib.MPFitHalf(w/2,h,iw,ih,left,r)
                                x,y,width,height = r
                                self.assertEqual(x+width if left else x, w/2 if left else 0)
                                self.assertTrue(0 < width <= w/2 and 0 < height <= h)
                                self.assertLessEqual(abs(2*y+height-h),1)
                                self.assertLessEqual(abs(width-height*iw/ih),1)
                                if w<h and iw==700:
                                    self.assertEqual(width,384)
                                    self.assertGreater(y,0)

    def test_spreads(self):
        with tempfile.TemporaryDirectory() as d:
            lib = compiled(d, False)
            rng = random.Random(9031)
            for case in range(40000):
                n = rng.randrange(1, 65)
                ratio = [rng.choice([0, .6, .7, 1.05, 1.06, 2]) for _ in range(n)]
                shift, two, rtl = [rng.randrange(2) for _ in range(3)]
                if case < 4:
                    n, two, shift = 6, 1, case % 2
                    ratio = [.7]*6
                    if case >= 2:
                        ratio[3] = 1.5
                pages, slots = (I*(n+1))(), (I*(n+1))()
                total = lib.MPSpreads(n,(D*n)(*ratio),two,shift,pages,slots)
                self.assertEqual((pages[0], pages[total], slots[n]), (0,n,total))
                if case < 4:
                    self.assertEqual(list(pages[:total]), [[0,1,3,5],[0,2,4],[0,1,3,4],[0,2,3,4]][case])
                anchor = rng.randrange(n)
                self.assertTrue(pages[slots[anchor]] <= anchor < pages[slots[anchor]+1])
                for s in range(total):
                    a, b = pages[s], pages[s+1]
                    pair = two and (a or shift) and a+1<n and max(ratio[a:a+2])<=1.05
                    self.assertEqual(b-a, 2 if pair else 1)
                    self.assertEqual(slots[a:b], [s]*(b-a))
                self.assertEqual(lib.MPLeftHalf(0,rtl), 1-rtl)
                self.assertEqual(lib.MPLeftHalf(1,rtl), rtl)
                lib.MPSpreads(n,(D*n)(*ratio),0,shift,pages,slots)
                self.assertEqual(slots[anchor], anchor)

    def test_layout(self):
        with tempfile.TemporaryDirectory() as d:
            self.simulate(compiled(d, False))
            with self.assertRaises(AssertionError):
                self.simulate(compiled(d, True))
