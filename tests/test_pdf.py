"""Exercise the reader's C decisions with synthetic pages and a qpdf adapter."""
import ctypes as c
import io
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from PIL import Image

try:
    import pikepdf as pdf
except ImportError:
    if os.getenv('MP_QPDF'):
        raise
    pdf = None

normal = 'q 100 0 0 150 0 0 cm /Scan Do Q'
cases = [
    ('rgb', normal, True), ('gray', normal, True),
    ('ocr', normal+' BT 3 Tr (hidden) Tj ET', True),
    ('matrix', 'q 2 0 0 2 0 0 cm 50 0 0 75 0 0 cm /Scan Do Q', True),
    ('slight', normal.replace('100 0','99 0'), True),
    ('overlay', normal+' BT (title) Tj ET', False),
    ('textarray', normal+' BT [(title)] TJ ET', False),
    ('stroke', normal+' 0 0 m 10 10 l S', False),
    ('fill', normal+' 0 0 5 5 re f', False),
    ('clip', '0 0 50 50 re W n '+normal, False),
    ('blend', '/Transparency gs '+normal, False),
    ('duplicate', normal+' '+normal, False),
    ('blank', 'q Q', False), ('missing', '/Other Do', False),
    ('negative', normal.replace('100','-100'), False),
    ('inverted', normal.replace('150','-150'), False),
    ('shear', normal.replace('100 0','100 2'), False),
    ('skew', normal.replace('0 150','4 150'), False),
    ('offset', normal.replace('0 0 cm','4 0 cm'), False),
    ('oversize', normal.replace('100','104'), False),
    ('small', normal.replace('150','120'), False),
    ('unbalanced', normal[:-2], False), ('underflow', 'Q '+normal, False),
    ('ocrreset', normal+' BT 3 Tr (a) Tj 0 Tr (b) Tj ET', False),
    ('shading', normal+' /Shade sh', False),
] + [(x,normal,False) for x in ('rotated','cropped','cmyk','mask','smask','decode','flate','ratio','bits')]

def fixture(name, commands):
    with pdf.Pdf.new() as book:
        page = book.add_blank_page(page_size=(100,150))
        mode = {'gray':'L','cmyk':'CMYK'}.get(name,'RGB')
        w = 75 if name=='ratio' else 100
        pixels = Image.new(mode,(w,150))
        encoded = io.BytesIO()
        pixels.save(encoded,format='JPEG')
        obj = book.make_stream(pixels.tobytes() if name=='flate' else encoded.getvalue())
        obj.Type = pdf.Name('/XObject')
        obj.Subtype = pdf.Name('/Image')
        obj.Width, obj.Height = w, 150
        obj.ColorSpace = pdf.Name('/Device'+('Gray' if mode=='L' else mode))
        obj.BitsPerComponent = 4 if name=='bits' else 8
        if name!='flate':
            obj.Filter = pdf.Name('/DCTDecode')
        if name=='mask':
            obj.Mask = pdf.Array([0,0,0,0,0,0])
        if name=='smask':
            obj.SMask = book.make_stream(b'mask')
        if name=='decode':
            obj.Decode = pdf.Array([1,0,1,0,1,0])
        if name=='rotated':
            page.obj.Rotate = 90
        if name=='cropped':
            page.obj.CropBox = pdf.Array([10,0,90,150])
        page.obj.Resources = pdf.Dictionary(XObject=pdf.Dictionary(Scan=obj))
        page.obj.Contents = book.make_stream(commands.encode())
        buf = io.BytesIO()
        book.save(buf)
        buf.seek(0)
        return buf

class PDFTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.folder = tempfile.TemporaryDirectory()
        path = Path(cls.folder.name)/'rules.so'
        src = Path('app/core/MPPDFRules.h').read_text().replace('#pragma once','').replace('static inline ','')
        src += '\nMPScan scan; MPScan *getScan(void) {return &scan;}\n'
        subprocess.run(['cc','-std=c11','-shared','-fPIC','-Wall','-Werror','-x','c','-','-lm','-o',path],input=src,text=True,check=True)
        cls.lib = lib = c.CDLL(str(path))
        P,D,I = c.c_void_p,c.c_double,c.c_int
        lib.getScan.restype = P
        lib.MPDetailRect.argtypes = [D]*8+[c.POINTER(D)]
        lib.MPBeginScan.argtypes = [P,D,D,D,D,I]
        lib.MPDrawOp.argtypes = [P,c.c_char_p,c.POINTER(D)]
        lib.MPDrawJPEG.argtypes = [P,D,D,I,I,I]
        lib.MPDirect.argtypes = [P]
        lib.MPPDFSize.argtypes = [D,D,I,D,D,c.POINTER(I),c.POINTER(I)]

    @classmethod
    def tearDownClass(cls):
        cls.folder.cleanup()

    def test_paper_and_sizing(self):
        trim=self.lib.MPTrimPaper
        trim.argtypes=[c.c_char_p,c.c_int,c.c_int,c.c_int,c.POINTER(c.c_int)]
        trim.restype=None
        out=(c.c_int*4)()
        sheet=Image.new('RGBX',(200,300),'white')
        def box():
            trim(sheet.tobytes(),200,300,800,out)
            return tuple(out)
        self.assertEqual(box(),(0,0,200,300))
        sheet.paste((20,30,40,255),(32,55,170,248))
        self.assertEqual(box(),(28,51,146,201))
        sheet.putpixel((1,3),(220,220,220,255))
        self.assertEqual(box(),(0,0,174,252))
        sheet.putpixel((199,299),(0,0,0,255))
        self.assertEqual(box(),(0,0,200,300))
        fit=self.lib.MPFitZoom
        fit.argtypes=[c.c_int]+[c.c_double]*4
        fit.restype=c.c_double
        for mode in (0,1):
            self.assertEqual(fit(mode,1024,768,512,768),1)
        self.assertEqual(fit(2,1024,768,512,768),2)
        self.assertEqual(fit(2,768,1024,768,512),1)
        self.assertEqual(fit(3,768,1024,768,512),2)
        self.assertEqual(fit(3,768,1024,768,20),4)

    def test_zoom_regions(self):
        tile = (c.c_double*8)()
        for vw,vh in ((768,1024),(1024,768)):
            for scale in (1.21,2,3.75,4):
                for page_width in (vw, vw/2):
                    w,h = page_width*scale,vh*scale
                    for x,y in ((0,0),(page_width*scale,0),(12.5,13.5)):
                        for vx,vy in ((x,y),(x+w/2,y+h/2),(x+w-75,y+h-35)):
                            self.assertTrue(self.lib.MPDetailRect(x,y,w,h,vx,vy,vw,vh,tile))
                            left,top,tw,th,dx,dy,dw,dh=tile
                            self.assertLessEqual(tw,vw+130)
                            self.assertLessEqual(th,vh+130)
                            self.assertLessEqual(left,vx)
                            self.assertLessEqual(top,vy)
                            self.assertGreaterEqual(left+tw,min(x+w,vx+vw))
                            self.assertGreaterEqual(top+th,min(y+h,vy+vh))
                            self.assertAlmostEqual(left+dx,x)
                            self.assertAlmostEqual(top+th-dy-dh,y)
                            self.assertEqual((dw,dh),(w,h))
        self.assertFalse(self.lib.MPDetailRect(1024,0,500,800,0,0,1024,768,tile))
        self.assertFalse(self.lib.MPDetailRect(0,0,0,800,0,0,1024,768,tile))

    def test_document_zoom(self):
        scale=self.lib.MPDocumentScale
        scale.argtypes=[c.c_double,c.c_double]
        scale.restype=c.c_double
        fits=[1,1.25,2,1.75]
        for zoom in (2.5,1,3):
            self.assertEqual([scale(zoom,fits[i]) for i in (0,1,3,2,0)], [zoom]*5)
        self.assertEqual([scale(0,f) for f in fits],fits)
        self.assertEqual(scale(8,1),4)
        self.assertEqual(scale(float('nan'),1.25),1.25)

    def test_pinch_release(self):
        zoom=self.lib.MPPinchScale
        zoom.argtypes=[c.c_double]*3+[c.c_int]
        zoom.restype=c.c_double
        offset=self.lib.MPZoomOffset
        offset.argtypes=[c.c_double]*5
        offset.restype=c.c_double
        for start,factor,target in ((1,2,2),(2,2,4),(3,.5,1.5),(2,.1,1),(1,6,4)):
            last=zoom(start,factor,start,2)
            self.assertEqual(last,target)
            for touches in (1,0):
                self.assertEqual(zoom(start,1,last,touches),target)
        self.assertEqual(zoom(1,float('nan'),3,2),3)
        for size in (768,1024):
            for scale in (2,3,4):
                anchor=size*.55
                focus=size*.4
                pos=offset(anchor,scale,focus,size,size)
                self.assertAlmostEqual(anchor*scale-pos,focus)
                self.assertEqual(offset(0,scale,focus,size,size),0)
                self.assertEqual(offset(size,scale,0,size,size),size*(scale-1))

    def test_initial_density(self):
        density=self.lib.MPBaseDensity
        density.argtypes=[c.c_double,c.c_double,c.c_int]
        density.restype=c.c_double
        for width,height in ((768,1024),(1024,768),(384,1024),(512,768)):
            for trim in (0,1):
                factor=density(width,height,trim)
                self.assertGreaterEqual(factor,1.25)
                self.assertLessEqual(width*height*factor*factor,1800000)
                if trim:
                    self.assertGreaterEqual(.7*factor,1)
        self.assertEqual(density(768,0,1),1)

    def test_pixels(self):
        x,y = c.c_int(),c.c_int()
        for w,h,rotation,fw,fh,expected in [(600,800,0,768,1024,(768,1024)),(600,800,90,1024,768,(1024,768)),
                    (600,800,270,2048,2048,(2048,1536)),(100,150,180,116,152,(101,152))]:
            self.assertTrue(self.lib.MPPDFSize(w,h,rotation,fw,fh,c.byref(x),c.byref(y)))
            self.assertEqual((x.value,y.value),expected)
        for w,h in [(1,999999),(30,1500),(100,9000)]:
            self.assertTrue(self.lib.MPPDFSize(w,h,0,768,0,c.byref(x),c.byref(y)))
            self.assertLessEqual(x.value*y.value,9000000)
            self.assertLessEqual(y.value,32768)
        for w in (0,-3,float('inf'),float('nan')):
            self.assertFalse(self.lib.MPPDFSize(w,100,0,768,0,c.byref(x),c.byref(y)))

    def decision(self,box,rotation,ops,objects):
        lib=self.lib
        scan=lib.getScan()
        x,y,r,t=map(float,box)
        lib.MPBeginScan(scan,x,y,r-x,t-y,rotation)
        for args,op in ops:
            op=str(op)
            if op=='Do' and str(args[0]) in objects:
                obj=objects[str(args[0])]
                channels={'/DeviceRGB':3,'/DeviceGray':1}.get(str(obj.ColorSpace),0)
                plain=str(obj.get('/Filter'))=='/DCTDecode' and not any(k in obj for k in ('/Mask','/SMask','/Decode','/DecodeParms'))
                lib.MPDrawJPEG(scan,int(obj.Width),int(obj.Height),channels,int(obj.BitsPerComponent),int(plain))
            else:
                values=(c.c_double*6)(*map(float,args)) if op in ('cm','Tr') else None
                lib.MPDrawOp(scan,op.encode(),values)
        return bool(lib.MPDirect(scan))

    def test_matrix_and_operators(self):
        from types import SimpleNamespace
        obj=SimpleNamespace(Width=100,Height=150,ColorSpace='/DeviceRGB',BitsPerComponent=8)
        obj.get=lambda key: '/DCTDecode'
        class ImageDict(dict):
            def __getattr__(self, name): return getattr(obj,name)
            def get(self,key): return obj.get(key)
        for name,commands,expected in cases[:-9]:
            with self.subTest(case=name):
                ops,stack=[],[]
                for word in commands.split():
                    if word[0] in '/([0123456789-':
                        stack.append(word)
                    else:
                        ops.append((stack,word))
                        stack=[]
                self.assertEqual(self.decision([0,0,100,150],0,ops,{'/Scan':ImageDict()}),expected)

    @unittest.skipUnless(pdf,'qpdf adapter runs on GitHub Actions')
    def test_documents(self):
        for name,commands,expected in cases:
            with self.subTest(case=name), pdf.Pdf.open(fixture(name,commands)) as book:
                page=book.pages[0]
                box=page.obj.get('/CropBox',page.obj.MediaBox)
                ops=pdf.parse_content_stream(page)
                actual=self.decision(box,int(page.obj.get('/Rotate',0)),ops,page.obj.Resources.XObject)
                self.assertEqual(actual,expected)
        with pdf.Pdf.open(fixture('rgb',normal)) as book:
            buf=io.BytesIO()
            book.save(buf,encryption=pdf.Encryption(owner='owner',user='locked',R=6))
            buf.seek(0)
            with self.assertRaises(pdf.PasswordError):
                pdf.Pdf.open(buf)
        with self.assertRaises(pdf.PdfError):
            pdf.Pdf.open(io.BytesIO(b'%PDF-1.4 broken'))
        print('qpdf adapter passed',len(cases),'page cases plus protected and damaged documents')
