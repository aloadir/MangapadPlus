"""Compare MangaRead catalog labels with headings linked to the same series."""
import requests
from bs4 import BeautifulSoup
from urllib.parse import urlsplit
import time

for order in ('views','latest'):
    time.sleep(1)
    r = requests.get('https://www.mangaread.org/',params={'m_orderby':order},timeout=15)
    if not r.ok:
        print('probe status',r.status_code)
        break
    doc=BeautifulSoup(r.content,'html.parser')
    groups={}
    for a in doc.select('a[href*="/manga/"]'):
        path=urlsplit(a['href']).path.strip('/')
        if len(path.split('/'))!=2:
            continue
        row=groups.setdefault(path,[])
        row.append((a.parent.name,a.get('title'),(a.img or {}).get('alt'),a.get_text(' ',strip=True)[:70]))
    for i,(key,fields) in enumerate(groups.items()):
        if i in (0,2,7,10,14,17,20,26):
            print('probe',order,key[:64],str(fields)[:265])
