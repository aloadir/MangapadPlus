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
            if path=='/':
                heading=next((h for h in doc.select('h2,h4') if re.search('Top Mang|Trending',h.get_text())),None)
                if heading:
                    print('heading structure', heading.parent.name,heading.parent.parent.name,
                          len(heading.parent.select('a')),len(heading.parent.parent.select('a')))
                    print('rank card fields',[(a.get_text(' ',strip=True)[:45],(a.img or {}).get('alt')) for a in heading.find_all_next('a')[:3]])
            if path=='/chapters?page=1':
                print('latest',str(doc.select_one('a[href^="/manga/"]'))[:530])
            if '/chapter/' in path:
                for phrase in ('translated',):
                    for m in re.finditer(phrase,r.text):
                        print('language',r.text[m.start()-65:m.end()+62])
                print('scripts', [urlsplit(t['src']).path[:36] for t in doc.select('script[src]')])
                for tag in doc.select('script[src]'):
                    src=tag['src']
                    if not src.startswith('/_next/static/') or '.js' not in src:
                        continue
                    code=requests.get(root+src,timeout=10,allow_redirects=False).text
                    print('reader script size',len(code))
                    if 'translated' in code:
                        print('reader language markers',re.findall(r'.{0,72}translated.{0,76}',code)[:6])
                        print('reader preferences',re.findall(r'.{0,35}(?:searchParams.get|language=|version=|translation=|variant=|mode=|lang=).{0,56}',code)[:5])
                    time.sleep(.25)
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
