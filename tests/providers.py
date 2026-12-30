"""Small original responses. Loopback fixtures only."""
from urllib.parse import parse_qs

hosts = ['weebcentral.com', 'fanfox.net', 'm.fanfox.net', 'www.mangahere.cc',
         'm.mangahere.cc', 'cdn.readdetectiveconan.com', 'pages.example', 'mangalivre.blog', 'mangapill.com', 'www.mangaread.org', 'cubari.moe',
         'ww3.mangafreak.me', 'demonicscans.org', 'mangahub.io']
hosts.extend(['img.mangakatana.com', 'mangakatana.com', 'atsu.moe', 'mangaball.net'])
origins = {'fmcdn.mfcdn.net': 'https://fanfox.net/', 'fmcdn.mangahere.com': 'https://www.mangahere.cc/',
           'zjcdn.mangafox.me': 'https://m.fanfox.net/', 'zjcdn.mangahere.org': 'https://m.mangahere.cc/'}
hosts.extend(origins)
seen = set()
downloads = []
image = 'https://pages.example/1.jpg'


def respond(server, request):
    host = server.headers['Host']
    if host not in hosts:
        return False
    path, query = request.path, parse_qs(request.query)
    seen.add(host)
    if host in origins:
        assert server.headers.get('Referer') == origins[host]
        assert query == {'a': ['b'], 'ttl': ['4']}
        server.send(bytes([255, 216, 255]) + bytes(16))
        return True
    if host == 'pages.example' and path.startswith('/saved-'):
        downloads.append(path)
        if path == '/saved-2.png' and downloads.count(path) == 1:
            server.send({}, 503)
        else:
            import base64
            server.send(base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII='))
        return True
    if host == 'weebcentral.com' and path == '/chapters/SAVED/images':
        server.send(b'<section x-data="scroll"><img src="https://pages.example/saved-1.png"><img src="https://pages.example/saved-2.png"></section>')
        return True
    if host == 'pages.example':
        server.send(b'\xff\xd8\xff' + bytes(16))
        return True
    if host == 'mangahub.io' and path == '/chapter/naruto_120/chapter-699':
        server.send(b'<html><h1>Series page</h1></html>')
        return True
    if host == 'mangahub.io' and path in ('/chapter/blue/chapter-1', '/chapter/blue/chapter-3'):
        server.send(f'<img alt="Blue - chapter - #1" src="{image}">'.encode())
        return True
    if host in ('ww3.mangafreak.me', 'demonicscans.org', 'mangahub.io'):
        freak, demon = host == 'ww3.mangafreak.me', host == 'demonicscans.org'
        series = '/Manga/Blue' if freak else '/manga/blue'
        chapter = '/Read1_Blue_2' if freak else '/chapter.php?id=2' if demon else '/chapter/blue/chapter-2'
        if path == series:
            body = f'<meta property="og:image" content="{image}"><h1>Blue</h1><div id="chapters-list">'
            body += f'<a class="chplinks" href="{chapter}">Chapter 2</a>' * 2 + '</div>'
        elif path == chapter.split('?')[0]:
            if demon:
                assert query['id'] == ['2']
            body = f'<img id="gohere" class="imgholder" alt="Blue - chapter 2 - #1" src="{image}">'
        else:
            if freak:
                assert path in ('/', '/Latest_Releases', '/Find')
                if path == '/Find':
                    assert query['search'][0] in ('Blue', 'Dandadan')
            if demon:
                assert path in ('/lastupdates.php', '/advanced.php', '/search.php')
                if path == '/search.php':
                    assert query['manga'][0] in ('Blue', 'Absolute Sword Sense')
            if not freak and not demon:
                assert path in ('/popular', '/updates', '/search')
                if path == '/search':
                    assert query['q'][0] in ('Blue', 'Dandadan', 'Naruto')
            body = f'<div><img src="{image}"><h4><a href="{series}">Blue</a></h4></div>'
        server.send(body.encode())
        return True
    if host == 'img.mangakatana.com':
        assert server.headers.get('Referer') == 'https://mangakatana.com/'
        server.send(bytes([0, 0, 0, 20]) + b'ftypmif1' + bytes(4) + b'avif')
        return True
    if host == 'mangakatana.com':
        if path == '/' and query.get('search') == ['Blue']:
            body = '<link rel="canonical" href="/manga/blue.42"><h1 class="heading">Blue</h1><div class="cover"><img src="' + image + '"></div>'
        elif path == '/manga/blue.42':
            body = '<h1 class="heading">Blue</h1><table><tr><td class="chapter"><a href="/manga/blue.42/c2">Chapter 2</a></td></tr></table>'
        elif path in ('/manga/blue.42/c3', '/manga/blue.42/c4'):
            assert query == {'sv': ['mk' if path.endswith('3') else '3']}
            body = "<script>var links=['https://img.mangakatana.com/a.avif']; img.attr('data-src', links[i]);</script>"
        elif path == '/manga/blue.42/c2':
            body = f"<script>var other=['bad']; var links=['{image}']; img.attr('data-src', links[i]);</script>"
        else:
            assert path in ('/page/1', '/manga/page/1') or (path == '/' and query.get('search'))
            body = f'<div id="book_list"><div><img src="{image}"><h3><a href="/manga/blue.42">Blue</a></h3></div></div>'
        server.send(body.encode())
        return True
    if host == 'atsu.moe':
        book = dict(id='blue', title='Blue', posterMedium=image)
        if path == '/api/manga/page':
            assert query['id'] == ['blue']
            server.send(dict(mangaPage=book))
        elif path == '/api/manga/allChapters':
            assert query['mangaId'] == ['blue']
            server.send(dict(chapters=[dict(id='ch2', number=2)]))
        elif path == '/api/read/chapter':
            assert query == dict(mangaId=['blue'], chapterId=['ch2'])
            server.send(dict(readChapter=dict(pages=[dict(image=image)])))
        elif path == '/collections/manga/documents/search':
            assert query['q']
            server.send(dict(hits=[dict(document=book)], found=1))
        else:
            assert path in ('/api/home2/popular', '/api/home2/recentlyUpdated')
            server.send(dict(items=[book]))
        return True
    if host == 'mangaball.net':
        book = dict(id='blue', name='Blue', image=dict(file=image))
        if path == '/api/v1/title/search-advanced':
            assert query['chapterLanguage'] == ['en']
            server.send(dict(data=[book], pagination=dict(total_pages=1)))
        elif path == '/api/v1/title/detail/blue':
            server.send(dict(data=book))
        else:
            assert path == '/api/v1/chapter-detail' and query['chapter_id'] == ['ch2']
            server.send(dict(data=dict(chapter=dict(pages=[image]))))
        return True
    if host == 'cdn.readdetectiveconan.com':
        expected = 'https://mangapill.com/'
        assert server.headers.get('Referer') == expected
        server.send(b'\xff\xd8\xff' + bytes(16))
        return True
    if host == 'cubari.moe':
        assert path == '/read/api/gist/series/ABC/'
        server.send(dict(title='Blue', cover=image, chapters={'2': dict(title='Chapter 2', groups={'team': [dict(src=image)]})}))
        return True
    if host in ('mangalivre.blog', 'mangapill.com', 'www.mangaread.org'):
        pill, livre = host == 'mangapill.com', host == 'mangalivre.blog'
        series = '/manga/12/blue' if pill else '/manga/blue/'
        chapter = '/chapters/11/blue-chapter-2' if pill else '/capitulo/blue-2/' if livre else series+'chapter-2/'
        if livre and path == '/manga/':
            assert query == {'ordem': ['popular']}
            body = f'<a href="{series}"><img alt="Blue" data-src="{image}"></a>'
        elif pill and path in ('/', '/chapters', '/search') and 'q' not in query:
            body = f'<h4>Trending Mangas</h4><a href="{series}"><img alt="Blue" data-src="{image}"></a>'
        elif path == ('/search' if pill else '/'):
            if pill or 's' in query:
                assert query['q' if pill else 's'][0] in ('Blue', 'One Piece')
            elif not livre:
                assert query['m_orderby'][0] in ('views', 'latest')
            body = f'<a href="{series}"><img alt="Blue" data-src="{image}"></a>'
        elif path == series:
            body = f'<h1>Blue</h1><a href="{chapter}">Chapter 2</a>'
        elif path == chapter and host == 'www.mangaread.org':
            if query.get('style') == ['list']:
                body = f'<img id="image-1" data-src="data:," src="{image}"><img id="image-1" src="{image}">'
            else:
                body = '<html><body>Choose a reading layout</body></html>'
        elif path == chapter and pill:
            body = '<picture><img data-src="https://cdn.readdetectiveconan.com/page.jpg" src="data:,"></picture>'
        elif path == chapter:
            body = f'<chapter-page><img class="wp-manga-chapter-img" alt="Página 1" data-src="{image}"></chapter-page>'
        else:
            server.send({}, 404)
            return True
        server.send(body.encode())
        return True
    weeb = host == 'weebcentral.com'
    series = '/series/ABC/blue' if weeb else '/manga/blue'
    chapter = '/chapters/XYZ' if weeb else series + '/c002/1.html'
    if host == 'www.mangahere.cc' and path == '/directory/1.htm':
        server.send({}, 403)
        return True
    if path in ('/search/data', '/search'):
        if host == 'www.mangahere.cc' and query.get('title') in (['Broken'], ['Dandadan']):
            server.send({}, 403)
            return True
        cdn = 'fmcdn.mfcdn.net' if host == 'fanfox.net' else 'fmcdn.mangahere.com'
        poster = image if weeb else f'http://{cdn}/cover.jpg?a=b&amp;ttl=4'
        body = f'<article><section><ul class="manga-list-4-list"><li><a class="thm-effect" href="{series}" title="Blue"><img src="{poster}"></a><a href="{chapter}">Chapter 2</a></li></ul></section></article>'
    elif path.rstrip('/') in (series, '/series/ABC/full-chapter-list'):
        title = '<h1>Blue</h1>' if weeb else '<p class="detail-info-right-title">Blue<span>Ongoing</span></p>'
        body = f'{title}<ul class="detail-main-list"><li><a class="chico" href="{chapter}">Chapter 2</a></li></ul>'
    elif path == '/roll_manga/blue/c002/':
        fox = host == 'm.fanfox.net'
        cdn = 'zjcdn.mangafox.me' if fox else 'zjcdn.mangahere.org'
        style = 'reader-page' if fox else 'lazy'
        body = f'<img class="{style}" data-original="//{cdn}/a.jpg?a=b&amp;ttl=4" src="/blank.png">'
    elif path == '/chapters/XYZ/images':
        body = f'<div id="viewer"><section x-data="scroll"><img data-original="{image}" src="{image}"></section></div>'
    else:
        server.send({}, 404)
        return True
    server.send(body.encode())
    return True
