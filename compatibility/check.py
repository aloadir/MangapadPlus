"""Advisory checks only. Never execute scripts or retain response bodies."""
from concurrent.futures import ThreadPoolExecutor
from io import BytesIO
import json
import os
import re
import time
from urllib.parse import urljoin, urlsplit

import requests
from bs4 import BeautifulSoup
from PIL import Image

Image.MAX_IMAGE_PIXELS = 16_000_000
SITES = {
    'Manga Demon': ('demonicscans.org', '/search.php?manga=Absolute%20Sword%20Sense',
                    '/advanced.php?list=1&status=all&orderby=VIEWS%20DESC', '/lastupdates.php',
                    '/manga/Absolute-Sword-Sense', '#chapters-list a.chplinks', 'img.imgholder'),
    'MangaHub': ('mangahub.io', '/search?q=dandadan', '/popular', '/updates',
                 '/manga/dandadan', 'a[href*="/chapter/"]', 'img[src*="mghcdn"][alt*="age"], img[src*="imgx."]'),
    'MangaFreak': ('ww3.mangafreak.me', '/Find/Dandadan', '/', '/Latest_Releases',
                   '/Manga/Dandadan', 'a[href*="Read1_"]', 'img[src*="images.mangafreak"], img[id^="gohere"]'),
    'MangaKatana': ('mangakatana.com', '/?search=dandadan', '/manga/page/1', '/',
                    '/manga/isekai-walking.26776', '.chapter a', None),
    'Atsumaru': ('atsu.moe', '/collections/manga/documents/search?q=dandadan&query_by=title',
                 '/api/home2/popular?offset=0&limit=10&mediums=Comic&timeframe=daily',
                 '/api/home2/recentlyUpdated?offset=0&limit=10&mediums=Comic'),
    'MangaBall': ('mangaball.net', *('/api/v1/title/search-advanced?page=1&limit=24&adult_mode=no_18&'+q
                   for q in ('keyword=dandadan', 'sort_by=views&sort_order=desc', 'sort_by=lastupdate&sort_order=desc'))),
}
CDNS = ('mghcdn.com', 'mangafreak.me', 'mangakatana.com', 'demonicscans.org', 'atsu.moe', 'mangaball.net')


class Stop(Exception):
    pass


def samples(pages):
    return [pages[i] for i in sorted({0, len(pages)//2, len(pages)-1})] if pages else []


def page_list(doc, selector):
    if selector:
        return list(dict.fromkeys(i.get('data-src') or i['src'] for i in doc.select(selector)
                                  if i.get('data-src') or i.get('src')))
    for script in doc.find_all('script'):
        body = script.string or ''
        match = re.search(r"""data-src['"],\s*(\w+)""", body)
        if match:
            values = re.search(r'var\s+' + re.escape(match[1]) + r'\s*=\s*\[([^\]]+)\]', body)
            if values:
                return re.findall(r"""['"](https://[^'"]+)['"]""", values[1])
    return []


def valid(url, host, image):
    u = urlsplit(url)
    return (u.scheme == 'https' and u.netloc == u.hostname and
            (u.hostname == host or image and any(u.hostname == d or u.hostname.endswith('.'+d) for d in CDNS)))


def check(name):
    host, search, popular, latest, *html = SITES[name]
    root = 'https://' + host
    report = {}
    session = requests.Session()
    session.headers['User-Agent'] = 'MangaPadPlus/1.1.0-beta.1 (compatibility test)'
    blocked = set()

    def fetch(step, url, image=False, form=None):
        start = time.monotonic()
        try:
            for _ in range(3):
                url = urljoin(root, url)
                if not valid(url, host, image):
                    raise Stop('host review')
                domain = urlsplit(url).hostname
                if domain in blocked:
                    raise Stop('stopped')
                time.sleep(0.6)
                with session.request('POST' if form else 'GET', url, data=form, timeout=(5, 10), stream=True, allow_redirects=False) as r:
                    if r.is_redirect:
                        form = None
                        url = urljoin(url, r.headers['Location'])
                        continue
                    if r.status_code in (403, 429, 451):
                        blocked.add(domain)
                    if r.status_code != 200:
                        raise Stop('HTTP '+str(r.status_code))
                    data = bytearray()
                    for part in r.iter_content(65536):
                        data.extend(part)
                        if len(data) > 8*1024*1024 or time.monotonic()-start > 20:
                            raise Stop('limit')
                    if image:
                        with Image.open(BytesIO(data)) as im:
                            if min(im.size) < 80 or im.width*im.height > Image.MAX_IMAGE_PIXELS:
                                raise Stop('dimensions')
                            im.load()
                            report[step] = im.format
                            return True
                    if not html:
                        return json.loads(data)
                    doc = BeautifulSoup(bytes(data), 'html.parser')
                    if doc.title and 'just a moment' in doc.title.get_text().lower():
                        blocked.add(domain)
                        raise Stop('challenge')
                    doc.origin_url = url
                    return doc
            raise Stop('redirect')
        except Stop as e:
            report[step] = str(e)
        except (requests.RequestException, ValueError, OSError, Image.DecompressionBombError, SyntaxError) as e:
            report[step] = type(e).__name__
        finally:
            report[step+'Ms'] = round((time.monotonic()-start)*1000)
        return None

    for step, path in [('popular', popular), ('latest', latest), ('search', search)]:
        if name == 'MangaFreak' and step == 'search':
            form_page = fetch('form', '/Find')
            if form_page is None:
                continue
            form = form_page.select_one('form:has(input[placeholder*="mangaka"])') or form_page.select_one('form:has(input[placeholder*="Search"])')
            field = form.select_one('input[placeholder][name]') if form else None
            if field:
                print('Search form', form.get('method'), urlsplit(form.get('action','')).path[:40], field['name'][:30])
            if field and re.fullmatch('[a-zA-Z_]{1,32}', field['name']):
                action = urljoin(root+'/Find', form.get('action') or '/Find')
                if urlsplit(action).path.lower().startswith(('/search', '/find')):
                    payload = {field['name']: 'Dandadan'}
                    if form.get('method', 'get').lower() == 'post':
                        result = fetch(step, action, form=payload)
                    else:
                        result = fetch(step, action+'?'+field['name']+'=Dandadan')
                else:
                    result = fetch(step, path)
            else:
                result = fetch(step, path)
        else:
            result = fetch(step, path)
        if result is None:
            continue
        if html:
            if name == 'MangaFreak':
                print('Route', step, urlsplit(result.origin_url).path if result.origin_url else '-', 'links', [urlsplit(a['href']).path[:45] for a in result.select('a[href]') if 'popular' in a['href'].lower() or 'next' in a.get_text().lower()][:4])
                for a in result.select('a[href*="Manga/"]')[:2]:
                    print('Card',step, a.get('href','')[:50], list(a.attrs), a.parent.get('class'), list(a.img.attrs) if a.img else '-', len(a.get_text(strip=True)))
            links = [a['href'].lower() for a in result.select('a[href]') if '/manga/' in urljoin(root, a['href']).lower()]
            if step == 'search':
                target = 'absolute-sword-sense' if name == 'Manga Demon' else 'dandadan'
                links = [link for link in links if target in link]
            report[step] = 'links' if links else 'unconfirmed'
            if step == 'popular' and name == 'MangaFreak' and links:
                report[step] = 'home links'
        else:
            if isinstance(result, dict):
                rows = result.get('hits') or result.get('items') or result.get('data')
                if isinstance(rows, dict):
                    rows = rows.get('items') or rows.get('results')
                ok = isinstance(rows, list) and rows and (step != 'search' or 'dandadan' in json.dumps(rows).lower())
                report[step] = 'records' if ok else 'unconfirmed'
            else:
                report[step] = 'unknown schema'
    if html:
        series, chapters, selector = html
        doc = fetch('series', series)
        if doc is not None:
            cover = doc.select_one('meta[property="og:image"], #manga-page img, .cover img, .manga_series_image img')
            src = (cover.get('content') or cover.get('src')) if cover else None
            links = [a['href'] for a in doc.select(chapters) if a.get('href')]
            if name == 'MangaFreak':
                print('Chapter paths', links[:2], links[-2:])
            report['series'] = len(links) if links else 'no chapters'
            if links:
                chapter = urljoin(root+series, links[-1])
                reader = fetch('reader', chapter)
                if reader is not None:
                    pages = page_list(reader, selector)
                    if name == 'MangaFreak':
                        print('Image tags', [(list(i.attrs), i.get('id')) for i in reader.select(selector)[:2]])
                    report['reader'] = len(pages) if pages else 'no pages'
                    tested = samples(pages)
                    passed = 0
                    for i, page in enumerate(tested):
                        if fetch('sample'+str(i+1), urljoin(chapter, page), True):
                            passed += 1
                    if pages and passed == len(tested) and len(pages) <= 40:
                        for page in pages:
                            if page in tested:
                                continue
                            if not fetch('extra', urljoin(chapter, page), True):
                                break
                            passed += 1
                        report['decoded'] = f'{passed}/{len(pages)}'
            if src:
                fetch('cover', urljoin(root+series, src), True)
    session.close()
    return name, report


if __name__ == '__main__':
    with ThreadPoolExecutor(max_workers=2) as pool:
        rows = list(pool.map(check, ('MangaFreak', 'Manga Demon', 'MangaHub')))
    with open(os.environ.get('GITHUB_STEP_SUMMARY', os.devnull), 'a') as out:
        print('### Advisory compatibility checks\n\nCatalog links or records only. Series uses a fixed fixture. Counts show chapter links and page URLs. Samples show decoded formats. Chapters up to 40 pages get a full decode after all samples pass. Times include pacing. A dash means untested.\n', file=out)
        keys = 'popular latest search series cover reader sample1 sample2 sample3 decoded'.split()
        print('Source | '+' | '.join(keys), '---|'+'|'.join(['---']*len(keys)), sep='\n', file=out)
        for name, report in rows:
            print(name, json.dumps(report))
            print(name, *(report.get(k, '—') for k in keys), sep=' | ', file=out)
