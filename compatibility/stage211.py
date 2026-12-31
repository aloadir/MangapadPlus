"""Inspect public catalog title fields only."""
import requests
from bs4 import BeautifulSoup
for url, selector in [
    ('https://weebcentral.com/search/data?text=&limit=32&offset=0&mediums=Comic&display_mode=Full%20Display&sort=Popularity','article a[href*="/series/"]'),
    ('https://www.mangaread.org/?m_orderby=views','a[href*="/manga/"]'),
    ('https://demonicscans.org/advanced.php?list=1&status=all&orderby=VIEWS%20DESC','a[href*="manga/"]'),
    ('https://mangapill.com/', 'a[href^="/manga/"]')]:
    try:
        r = requests.get(url, timeout=15)
        print("probe",url.split('/')[2],r.status_code)
        doc = BeautifulSoup(r.content,'html.parser')
        for a in [a for a in doc.select(selector) if a.img][:2]:
            print('probe',a['href'][:86],a.get('title'),a.img.get('alt'),[(x.name,x.get('class'),x.get_text(' ',strip=True)[:45]) for x in a.find_all(['h3','h4','span','div','p'],limit=6)],a.parent.name,a.parent.get('class'),a.parent.get_text(' ',strip=True)[:75])
    except requests.RequestException as e:
        print('probe',type(e).__name__)
