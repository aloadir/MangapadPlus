"""Check only BRScans, comparing published links with the app's route."""
import re
import time
from bs4 import BeautifulSoup
import requests

root = 'https://brscans.vercel.app'
headers = {'User-Agent': 'MangaPadPlus/1.1.0-beta.8 (iPad; iOS 9; personal manga reader)'}


def fetch(path):
    time.sleep(1)
    r = requests.get(root + path, headers=headers, timeout=15, allow_redirects=False)
    doc = BeautifulSoup(r.content, 'html.parser')
    print('check', path.split('?')[0], r.status_code, len(r.content),
          'pages', len(doc.select('img[data-page-index]')), 'query', '?' in path)
    if r.status_code in (403, 429, 451):
        raise SystemExit('Access limited')
    return doc


targets = {'suprema espada': [1], 'guerreiro de escolta': [1, 153], 'romeu da minha': [1]}
seen = set()
for source in ('/', '/mangas'):
    for a in fetch(source).select('a[href^="/manga/"]'):
        path = a['href']
        if not re.fullmatch('/manga/[0-9]+', path) or path in seen or not a.img:
            continue
        numbers = next((ns for name, ns in targets.items() if name in a.img.get('alt', '').lower()), None)
        if not numbers:
            continue
        seen.add(path)
        links = fetch(path).select('a[href*="/chapter/"]')
        for n in numbers:
            link = next((x['href'] for x in links if re.search(r'Chapter\s+' + str(n) + r'(?![\d.])', x.get_text(' ',strip=True))), None)
            print('chapter', n, 'found', bool(link))
            if link and re.fullmatch(path + r'/chapter/\d+/?(\?.*)?', link):
                fetch(link)
fetch('/manga/214/chapter/10041')
