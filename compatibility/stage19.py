"""Report markup structure and image availability for Stage 19 only."""
import re
import time
from urllib.parse import urlsplit, urljoin
from bs4 import BeautifulSoup
import requests

for host, paths in {
    'brscans.vercel.app': ['/', '/mangas', '/manga/214', '/manga/214/chapter/10041'],
    'mangapill.com': ['/', '/search?q=Blue&page=1','/chapters?page=1','/manga/7529/kagurabachi','/chapters/7529-10144000/kagurabachi-chapter-144']
}.items():
    root = 'https://' + host
    for path in paths:
        time.sleep(1)
        try:
            r = requests.get(root+path, timeout=12, allow_redirects=False)
            print(host, path, r.status_code, len(r.content))
            if r.status_code in (403,429,451):
                break
            if r.status_code != 200:
                continue
            doc = BeautifulSoup(r.content,'html.parser')
            for sel in ('a[href^="/manga/"]','a[href*="/chapter"]','img','h1','h4'):
                tags = doc.select(sel)
                if tags:
                    t = tags[0]
                    print(sel, len(tags), 'keys', list(t.attrs), 'children', [i.name for i in t.find_all(limit=5)],
                          'parent', t.parent.name, 'text length',len(t.get_text(strip=True)))
            if host.startswith('br'):
                print('Field counts',[(k,r.text.count(k)) for k in ('translated','original','thumbnail','/chapter/','cloudfront','Português')])
            if host.startswith('br'):
                for a in doc.select('a[href^="/manga/"]')[:5]:
                    print('link', a['href'], str(a)[:490].split(' src=')[0][-300:],a.get_text(' ', strip=True)[:50])
                print('headings',[(h.name,h.get_text(strip=True)[:27]) for h in doc.select('h1,h2,h3,h4')][:17])
                print('img fields',[(t.get('alt','')[:35],urlsplit(t.get('src','')).path[:63],t.get('data-page-index')) for t in doc.select('img')[:3]])
                if '/chapter/' in path:
                    for phrase in ('translated','original'):
                        i=r.text.rfind(phrase)
                        print(phrase, re.sub(r'https[^ ]{20,}?webp','URL',r.text[i-100:i+195]))
            elif path in ('/', '/chapters?page=1', '/search?q=Blue&page=1'):
                print('headings', [h.get_text(strip=True)[:26] for h in doc.select('h4')])
                print('links', [(a.get_text(' ',strip=True)[:60],(a.img or {}).get('alt'),a.parent.name) for a in doc.select('a[href^="/manga/"]')[:4]])
            if '/chapter' in path and len(path)>20 or path in ('/manga/214','/manga/7529/kagurabachi'):
                for t in doc.select('img'):
                    url = urljoin(root,t.get('data-src') or t.get('src',''))
                    u = urlsplit(url)
                    if u.scheme!='https' or u.hostname not in ('d47sf0ah3vbtc.cloudfront.net','cdn.readdetectiveconan.com'):
                        continue
                    print('asset',u.hostname, 'ext',u.path.split('.')[-1][:6], 'alt pattern', re.sub('[a-zA-Z]{3,}', 'txt',t.get('alt',''))[:32])
                    with requests.get(url, headers={'Referer':root+'/'},stream=True,timeout=10,allow_redirects=False) as img:
                        print('image',img.status_code,img.headers.get('Content-Type'))
                    break
        except requests.RequestException as error:
            print(type(error).__name__)
