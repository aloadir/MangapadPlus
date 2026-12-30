"""Read a single public catalog entry per source and report image availability."""
from urllib.parse import urljoin, urlsplit
from bs4 import BeautifulSoup
import requests
import time


def fetch(url, ref=None):
    time.sleep(1)
    r = requests.get(url, headers={'Referer': ref} if ref else {}, timeout=15, allow_redirects=False)
    doc = BeautifulSoup(r.content, 'html.parser')
    print('probe', url, r.status_code, len(r.content), 'images', len(doc.select('img')), 'viewer', len(doc.select('#viewer img, img[data-original]')), 'location', urlsplit(r.headers.get('Location','')).hostname)
    return doc


for host, directory, mobile in [('fanfox.net','/directory/','m.fanfox.net'), ('www.mangahere.cc','/directory/1.htm','m.mangahere.cc')]:
    root = 'https://' + host
    try:
        cat = fetch(root + directory)
        a = cat.select_one('ul[class*="manga-list-"] a[href*="/manga/"] img')
        if not a:
            continue
        print('probe cover',str(a)[:240])
        series = urljoin(root, a.find_parent('a')['href'])
        if not series.startswith(root+'/manga/'):
            continue
        doc = fetch(series)
        links = doc.select('ul.detail-main-list a[href]')
        if not links:
            continue
        chapter = urljoin(root,links[-1]['href'])
        if not chapter.startswith(root+'/manga/'):
            continue
        page = fetch(chapter, series)
        print('probe markers', [t.get('id') for t in page.select('[id]') if 'viewer' in t['id'] or 'reader' in t['id']], [i.get('src','')[:80] for i in page.select('#viewer img')[:1]])
        path = urlsplit(chapter).path
        if path.endswith('.html'):
            path = path.rsplit('/',1)[0]+'/'
        roll = fetch('https://'+mobile+path.replace('/manga/','/roll_manga/'),series)
        print('probe mobile', str(roll.select_one('#viewer img, img[data-original]'))[:180])
    except requests.RequestException as err:
        print('probe', type(err).__name__)
