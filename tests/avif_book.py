"""Generate three original reader checks without using a manga source."""
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile
from PIL import Image, ImageDraw

with tempfile.TemporaryDirectory() as tmp, zipfile.ZipFile(sys.argv[1], 'w') as book:
    for index, label in enumerate(['RED', 'GREEN', 'BLUE'], 1):
        im = Image.new('RGB', (768, 1024), 'red')
        draw = ImageDraw.Draw(im)
        draw.rectangle((16, 16, 751, 1007), fill='white')
        draw.rectangle((40, 48, 727, 467), fill=label.lower())
        for i in range(index):
            x = 90 + 210*i
            draw.ellipse((x, 590, x+150, 740), fill='black')
        for x in range(60, 710, 8):
            draw.line((x, 836, x, 960), 'black', 3)
        png = Path(tmp)/'in.png'
        avif = Path(tmp)/f'{index}.avif'
        im.save(png)
        subprocess.run(['avifenc', '-s', '9', str(png), str(avif)], check=True)
        if len(sys.argv) > 2:
            subprocess.run([sys.argv[2], str(avif)], check=True)
        book.write(avif, avif.name)
