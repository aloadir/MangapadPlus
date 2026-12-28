"""Small original responses. Never contact a live site in CI."""
from urllib.parse import parse_qs

hosts = ['mangafire.to', '3wzrvo9ltl.execute-api.sa-east-1.amazonaws.com',
         'weebcentral.com', 'fanfox.net', 'm.fanfox.net', 'www.mangahere.cc',
         'm.mangahere.cc', 'www.mangago.me', 'pages.example']
seen = set()
image = 'https://pages.example/1.jpg'


def respond(server, request):
    host = server.headers['Host']
    if host not in hosts:
        return False
    path, query = request.path, parse_qs(request.query)
    seen.add(host)
    if host == 'pages.example':
        server.send(b'\xff\xd8\xff' + bytes(16))
        return True
    if host == 'mangafire.to':
        book = dict(url='/manga/blue.b1', title='Blue', poster=dict(large=image))
        if path == '/api/v2/titles':
            assert query['keyword'] == ['Blue'] and query['languages[]'] == ['pt-br']
            server.send(dict(data=[book], meta=dict(has_more=False)))
        elif path == '/api/v2/titles/b1':
            server.send(dict(data=book))
        elif path == '/api/v2/titles/b1/chapters':
            server.send(dict(data=[dict(id='ch2', number=2, volume=1)]))
        elif path == '/api/v2/chapters/ch2':
            server.send(dict(data=dict(pages=dict(items=[dict(url=image)]))))
        else:
            server.send({}, 404)
        return True
    if host == hosts[1]:
        book = dict(id=17, title='Blue', thumbnail=dict(original=image),
                    chapters=[dict(id=23, title='Chapter 2')])
        if path == '/dev/manhwas/search/':
            assert query['query'] == ['Blue']
            server.send([book])
        elif path == '/dev/manhwas/17/':
            server.send(book)
        elif path == '/dev/chapters/23/':
            server.send(dict(pages=[dict(images=dict(translated=image))]))
        else:
            server.send({}, 404)
        return True
    weeb, go = host == 'weebcentral.com', host == 'www.mangago.me'
    series = '/series/ABC/blue' if weeb else '/read-manga/blue' if go else '/manga/blue'
    chapter = '/chapters/XYZ' if weeb else series + ('/2' if go else '/c002/1.html')
    if path in ('/search/data', '/search', '/r/l_search'):
        if 'Broken' in query.get('name', []):
            server.send({}, 403)
            return True
        body = f'<article><section><ul class="manga-list-4-list"><li><a class="thm-effect" href="{series}" title="Blue"><img src="{image}"></a></li></ul></section></article>'
    elif path.rstrip('/') in (series, '/series/ABC/full-chapter-list'):
        body = f'<h1>Blue</h1><ul class="detail-main-list"><li><a class="chico" href="{chapter}">Chapter 2</a></li></ul>'
    elif path in ('/chapters/XYZ/images', '/roll_manga/blue/c002/', '/read-manga/blue/2'):
        body = f'<div id="viewer"><section x-data="scroll"><img data-original="{image}" src="{image}"></section></div>'
    else:
        server.send({}, 404)
        return True
    server.send(body.encode())
    return True
