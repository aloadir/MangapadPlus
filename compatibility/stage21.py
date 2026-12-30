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
            labels = ['licensed','unavailable','removed','copyright','not available','no chapters','sensitive','adult','mature']
            indicators = [word for word in labels if word in doc.get_text(' ',strip=True).lower()]
            tags = sorted({k for node in doc.select('[class]') for k in node.get('class') if any(v in k for v in ['warn','tip','detail-main','error','empty','limit','adult','chapter','notice','login','check','copyright'])})
            print('probe markup',tags)
            for node in doc.find_all(string=lambda t: t and any(w in t.lower() for w in ['log in','sign in','removed','sorry','18 years','not show','restricted','licensed','region','copyright','register','over 18','not found','unavailable'])):
                if node.parent.name not in ('script','style'):
                    print('probe notice',node.parent.name,node.parent.get('class'),node.parent.parent.get('class'),node.strip()[:100])
            print('probe', urlsplit(url).hostname, size, len(links), matching, indicators if not matching else [])
    except requests.RequestException as e:
        print('probe', origin, type(e).__name__)
