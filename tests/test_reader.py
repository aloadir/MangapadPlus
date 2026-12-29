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
    lib.MPPlanSpreads.argtypes = [I,c.POINTER(D),I,I,c.POINTER(c.c_ubyte),
                                  c.POINTER(I),c.POINTER(I),c.POINTER(I)]
    lib.MPRealSecond.argtypes = [I,I,I]
    lib.MPDrawRange.argtypes = [I,I,c.POINTER(I),I,I,I,I,c.POINTER(I),c.POINTER(I)]
    lib.MPDrawRange.restype = None
    return lib


class Reader(unittest.TestCase):
    def test_blueprint(self):
        cases = [
            (6, [], [], [[0],[1,2],[3,4],[5]]),
            (6, [3], [], [[0],[1,2],[3],[4,5]]),
            (6, [], [3], [[0],[1,2],[-4,3],[4,5]]),
            (6, [], [2], [[0],[1,-3],[2,3],[4,5]]),
            (5, [2], [2], [[0],[1,-3],[2],[3,4]]),
            (4, [1], [1], [[0],[1],[2,3]]),
            (4, [], [0], [[-1,0],[1,2],[3]]),
            (1, [], [0], [[-1,0]]),
            (3, [0,1,2], [0,1,2], [[0],[1],[2]]),
        ]
        with tempfile.TemporaryDirectory() as folder:
            lib = compiled(folder, False)
            for n, wide, blanks, expected in cases:
                ratio = (D*n)(*(1.06 if i in wide else 1.05 for i in range(n)))
                before = (c.c_ubyte*n)(*(i in blanks for i in range(n)))
                marker, first, slot = [(I*(n+1))() for _ in range(3)]
                total = lib.MPPlanSpreads(n,ratio,1,0,before,marker,first,slot)
                result = []
                for s in range(total):
                    pages = list(range(first[s],first[s+1]))
                    if marker[s]:
                        pages.insert(0 if lib.MPRealSecond(pages[0],first[s],marker[s]) else 1,marker[s])
                    result.append(pages)
                self.assertEqual(result,expected)
                self.assertEqual((first[total],slot[n],marker[total]),(n,total,0))

    def test_virtual_page_navigation(self):
        rng = random.Random(10009)
        with tempfile.TemporaryDirectory() as folder:
            lib = compiled(folder, False)
            n, anchor, width, mode, shift, generation = 31, 0, 768, 3, 0, 0
            ratios, before = (D*n)(), (c.c_ubyte*n)()
            marker, first, slot = [(I*(n+1))() for _ in range(3)]
            pending = []
            for step in range(40000):
                action = rng.randrange(11)
                if action == 0:
                    width = 1792-width
                elif action == 1:
                    mode = rng.randrange(5)
                elif action == 2:
                    shift ^= 1
                elif action == 3:
                    before[rng.randrange(n)] ^= 1
                elif action == 4:
                    anchor = rng.randrange(n+1)
                elif action == 5:
                    pending.append((generation,rng.randrange(n),rng.choice([0,.65,1.05,1.051,1.9])))
                elif action == 6 and pending:
                    token, page, ratio = pending.pop(0)
                    if token == generation and ratio:
                        ratios[page] = ratio
                if action < 4:
                    generation += 1
                rtl, two = mode in (1,3), mode in (2,3)
                total = lib.MPPlanSpreads(n,ratios,two,shift,before,marker,first,slot)
                self.assertEqual((first[0],first[total],slot[n],marker[total]),(0,n,total,0))
                s = slot[anchor]
                self.assertTrue(first[s]<=anchor and (anchor==n or anchor<first[s+1]))
                for j in range(total):
                    a,b,m = first[j],first[j+1],marker[j]
                    self.assertIn(b-a,(1,2))
                    self.assertEqual(slot[a:b],[j]*(b-a))
                    if ratios[a]>1.05 or not two:
                        self.assertEqual((b-a,m),(1,0))
                    if b-a==2:
                        self.assertTrue(two and not m and not before[a+1] and ratios[a+1]<=1.05)
                    if m:
                        self.assertEqual(b-a,1)
                        self.assertIn(-m-1,(a,a+1))
                        self.assertTrue(before[-m-1])
                        self.assertEqual(lib.MPRealSecond(a,a,m),-m-1==a)
                        self.assertNotEqual(m,marker[j+1])
                lo,hi=first[max(s-1,0)],first[min(total,s+2)]-1
                start,stop=I(),I()
                conserve=step%9==0
                lib.MPDrawRange(s,total,first,lo,hi,mode==4,conserve,c.byref(start),c.byref(stop))
                if conserve:
                    expected=lo,hi
                elif mode==4:
                    expected=lo,min(n-1,hi+3)
                else:
                    expected=first[max(0,s-2)],first[min(total,s+4)]-1
                self.assertEqual((start.value,stop.value),expected)
                if action in (7,8,9) and mode!=4:
                    delta=rng.choice([-1,1])
                    target=max(0,min(total,s+delta))
                    offset=(lib.MPSlot(target,total,rtl)+rng.uniform(-.49,.49))*width
                    landing=lib.MPNearest(offset,width,total,rtl)
                    self.assertEqual(landing,target)
                    anchor=first[landing]
                elif action==10 and mode==4:
                    tops=(D*(n+1))()
                    for i in range(n):
                        tops[i+1]=tops[i]+lib.MPHeight(width,ratios[i])
                    anchor=lib.MPAt(tops[anchor]+rng.choice([-1,1])*.85*(1792-width),tops,n)
                    self.assertTrue(0<=anchor<=n)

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
