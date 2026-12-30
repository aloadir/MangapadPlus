"""Read a single public catalog entry per source and report image availability."""
from urllib.parse import urljoin, urlsplit
from bs4 import BeautifulSoup
import requests
import time


def fetch(url, ref=None):
    time.sleep(1)
    r = requests.get(url, headers={'Referer': ref} if ref else {}, timeout=15, allow_redirects=False)
    doc = BeautifulSoup(r.content, 'html.parser')
    print('probe', urlsplit(url).hostname, r.status_code, len(r.content), 'images', len(doc.select('img')), 'viewer', len(doc.select('#viewer img, img[data-original]')), 'location', urlsplit(r.headers.get('Location','')).hostname)
    return doc


def sample(raw, ref):
    url = urljoin(ref, raw).replace('http://', 'https://', 1)
    host = urlsplit(url).hostname
    if host not in ('fmcdn.mfcdn.net','fmcdn.mangahere.com','zjcdn.mangafox.me','zjcdn.mangahere.org'):
        print('probe unknown', host)
        return
    time.sleep(1)
    with requests.get(url, headers={'Referer': ref, 'User-Agent':'MangaPadPlus/1.1.0-beta.9 (iPad; iOS 9; personal manga reader)'}, stream=True, timeout=15, allow_redirects=False) as r:
        print('probe image', host, r.status_code, r.headers.get('Content-Type'), urlsplit(r.headers.get('Location','')).hostname)


for host, directory, mobile in [('fanfox.net','/directory/','m.fanfox.net'), ('www.mangahere.cc','/directory/1.htm','m.mangahere.cc')]:
    root = 'https://' + host
    try:
        cat = fetch(root + directory)
        a = cat.select_one('ul[class*="manga-list-"] a[href*="/manga/"] img')
        if not a:
            continue
        sample(a['src'],root+'/')
        series = urljoin(root, a.find_parent('a')['href'])
        if not series.startswith(root+'/manga/'):
            continue
        doc = fetch(series)
        print("probe details", [(sel,len(doc.select(sel))) for sel in ("h1", ".detail-info-right-title", "meta[property=og\:title]", "img.detail-info-cover", "ul.detail-main-list a")],[(t.name,t.get("class")) for t in doc.select("h1,h2,h3")[:5]])
        print("probe catalog",[(len(urlsplit(t["href"]).path.strip("/").split("/")), bool(t.img), t.get("class")) for t in cat.select("ul[class*=manga-list-] a[href*='/manga/']")[:9]])
        links = doc.select('ul.detail-main-list a[href]')
        if not links:
            continue
        chapter = urljoin(root,links[-1]['href'])
        if not chapter.startswith(root+'/manga/'):
            continue
        path = urlsplit(chapter).path
        if path.endswith('.html'):
            path = path.rsplit('/',1)[0]+'/'
        roll = fetch('https://'+mobile+path.replace('/manga/','/roll_manga/'),series)
        first = roll.select_one('img[data-original]')
        if first:
            sample(first['data-original'],'https://'+mobile+'/')
    except requests.RequestException as err:
        print('probe', type(err).__name__)
