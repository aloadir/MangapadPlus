"""Sample public series listings. Output only counts and structural indicators."""
from urllib.parse import urljoin, urlsplit
import time
from bs4 import BeautifulSoup
import requests


def fetch(url):
    time.sleep(1.5)
    r = requests.get(url, timeout=15, allow_redirects=False)
    r.raise_for_status()
    return BeautifulSoup(r.content, 'html.parser'), len(r.content)


for origin, path in [('https://fanfox.net', '/directory/'), ('https://www.mangahere.cc', '/directory/1.htm')]:
    try:
        cat, _ = fetch(origin + path)
        paths = list(dict.fromkeys(urljoin(origin, img.find_parent('a')['href'])
                     for img in cat.select('ul[class*="manga-list-"] a[href*="/manga/"] img')))
        for url in paths[6:7] if "fanfox" in origin else paths[1:2]:
            if not url.startswith(origin + '/manga/'):
                continue
            doc, size = fetch(url)
            links = [urljoin(url, a['href']) for a in doc.select('ul.detail-main-list li a[href]')]
            matching = sum(link.startswith(url.rstrip('/') + '/') for link in links)
            for item in doc.select('.main-tip-1,.main-tip-2'):
                print('probe notice', item.name, [(i.name, i.get('class'), urlsplit(i.get('src','')).path[-60:], i.get('alt','')[:55]) for i in item.find_all(limit=6)], item.parent.get('class'), [c.get('class') for c in doc.select('.detail-main [class]')][:12])
            print('probe', urlsplit(url).hostname, size, len(links), matching)
    except requests.RequestException as e:
        print('probe', origin, type(e).__name__)
