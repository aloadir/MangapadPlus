"""Small original diagnostic booklet for the physical iPad, built in CI."""
import io
import sys
from pathlib import Path
import pikepdf as pdf
from PIL import Image, ImageDraw, ImageFont

def font(size):
    return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',size)

target=Path(sys.argv[1])
with pdf.Pdf.new() as book:
    for n in range(1,17):
        dark=n%4 in (0,1)
        bg,fg=('#11141c','#fffaf1') if dark else ('#fffaf1','#11141c')
        accent='#ff905f' if dark else '#00685f'
        im=Image.new('RGB',(800,1200),bg)
        d=ImageDraw.Draw(im)
        d.rectangle((44,44,755,1155),outline=accent,width=4)
        d.text((84,92),'MangaPad+   /   PDF',font=font(38),fill=fg)
        d.polygon([(400,213),(365,262),(435,262)],fill=accent)
        d.text((400,295),'TOP',font=font(28),anchor='mm',fill=fg)
        d.text((400,530),f'{n:02}',font=font(330),anchor='mm',fill=fg)
        label={3:'GREEN BAR BELOW',4:'ROTATED PAGE',5:'GRAYSCALE',6:'INVISIBLE OCR',7:'CROPPED EDGES',8:'VECTOR GRID',9:'VECTOR TEXT',10:'VECTOR TEXT'}.get(n,'JPEG SCAN')
        d.text((400,795),label,font=font(40),anchor='mm',fill=accent)
        d.text((80,1070),'LEFT',font=font(26),fill=fg)
        d.text((720,1070),'RIGHT',font=font(26),anchor='ra',fill=fg)
        if n==11:
            paper=Image.new('RGB',im.size,'white')
            paper.paste(im.resize((560,840)),(120,180))
            im=paper
        if n==5:
            im=im.convert('L')
        if n==4:
            im=im.transpose(Image.Transpose.ROTATE_90)
        out=io.BytesIO()
        im.save(out,format='JPEG',quality=90)
        page=book.add_blank_page(page_size=im.size)
        scan=book.make_stream(out.getvalue())
        scan.Type=pdf.Name('/XObject')
        scan.Subtype=pdf.Name('/Image')
        scan.Filter=pdf.Name('/DCTDecode')
        scan.Width,scan.Height=im.size
        scan.ColorSpace=pdf.Name('/DeviceGray' if n==5 else '/DeviceRGB')
        scan.BitsPerComponent=8
        page.obj.Resources=pdf.Dictionary(XObject=pdf.Dictionary(Scan=scan))
        commands=f'q {im.width} 0 0 {im.height} 0 0 cm /Scan Do Q'
        if n==3:
            commands+=' 0 0.65 0.35 rg 160 230 480 70 re f'
        if n==4:
            page.obj.Rotate=90
        if n==6:
            page.obj.Resources.Font=pdf.Dictionary(F1=pdf.Dictionary(Type=pdf.Name('/Font'),Subtype=pdf.Name('/Type1'),BaseFont=pdf.Name('/Helvetica')))
            commands+=' BT /F1 24 Tf 3 Tr 80 600 Td (Hidden OCR) Tj ET'
        if n==7:
            page.obj.CropBox=pdf.Array([54,54,746,1146])
        if n==8:
            commands+=' 1 0.45 0.25 RG 2 w '+ ' '.join(f'{i} 190 18 110 re S' for i in range(160,640,24))
        if n in (9,10):
            page.obj.Resources.Font=pdf.Dictionary(F1=pdf.Dictionary(Type=pdf.Name('/Font'),Subtype=pdf.Name('/Type1'),BaseFont=pdf.Name('/Helvetica')))
            commands+=' q 1 1 1 rg 80 170 640 180 re f 0 0 0 rg'
            for x,side in [(100,'LEFT'),(455,'RIGHT')]:
                for row,size in enumerate((16,12,9,7,5)):
                    text=f'{side}   /   {size} pt   /   Aa Bb 0123456789'
                    commands+=f' BT /F1 {size} Tf {x} {310-28*row} Td ({text}) Tj ET'
            commands+=' Q'
        page.obj.Contents=book.make_stream(commands.encode())
    book.save(target)
with pdf.Pdf.open(target) as check:
    assert len(check.pages)==16 and check.pages[3].obj.Rotate==90
    assert all(len(pdf.parse_content_stream(page))>=4 for page in check.pages)
    for page in (check.pages[8],check.pages[9]):
        assert sum(str(op)=='Tj' for args,op in pdf.parse_content_stream(page))==10
