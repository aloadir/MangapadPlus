"""Create an original numbered comic for two-page checks on the device."""
import io
import sys
import zipfile
from PIL import Image, ImageDraw, ImageFont


def font(size):
    return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', size)


def make(path):
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED) as book:
        for number in range(1, 13):
            wide = number in (6, 10)
            w, h = (1440 if wide else 720), 1000
            dark = number in (1, 3, 6, 8, 11)
            paper, ink = ('#10172b', '#ffffff') if dark else ('#fffdf7', '#10172b')
            accent = '#54dfcc' if dark else '#a92844'
            page = Image.new('RGB', (w, h), paper)
            d = ImageDraw.Draw(page)
            d.rectangle((28, 28, w-29, h-29), outline=accent, width=5)
            d.text((65, 80), 'MangaPad+', font=font(36), fill=ink, anchor='lm')
            d.text((w-65, 80), '10', font=font(36), fill=accent, anchor='rm')
            d.line((65, 134, w-65, 134), fill=accent, width=3)
            d.text((w//2, 415), f'{number:02}', font=font(330), fill=ink, anchor='mm')
            label = 'WIDE  /  DUPLA' if wide else 'COVER  /  CAPA' if number == 1 else 'PAGE  /  PÁGINA'
            d.text((w//2, 670), label, font=font(39), fill=accent, anchor='mm')
            for i in range(12):
                x = 65 + (w-130)*i/12
                d.rectangle((x, 855, x+(w-130)/12-7, 886), fill=accent if i<number else ink)
            d.text((w//2, 930), f'{number} / 12', font=font(26), fill=ink, anchor='mm')
            data = io.BytesIO()
            page.save(data, format='PNG')
            book.writestr(f'page-{number:02}.png', data.getvalue())


if __name__ == '__main__':
    make(sys.argv[1])
