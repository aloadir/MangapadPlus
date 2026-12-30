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
        for url in paths[:9]:
            if not url.startswith(origin + '/manga/'):
                continue
            doc, size = fetch(url)
            links = [urljoin(url, a['href']) for a in doc.select('ul.detail-main-list li a[href]')]
            matching = sum(link.startswith(url.rstrip('/') + '/') for link in links)
            labels = ['licensed','unavailable','removed','copyright','not available','no chapters','sensitive','adult','mature']
            indicators = [word for word in labels if word in doc.get_text(' ',strip=True).lower()]
            print('probe', urlsplit(url).hostname, size, len(links), matching, indicators if not matching else [])
    except requests.RequestException as e:
        print('probe', origin, type(e).__name__)
