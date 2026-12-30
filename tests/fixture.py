"""Run real Objective-C requests against a loopback-only TLS 1.3 fixture."""
import http.server
import providers
import json
import os
import ssl
import subprocess
import sys
import tempfile
import threading
import time
import zipfile
from urllib.parse import parse_qs, urlsplit

reports, starts, attempts = [], [], []


def chapter(ident, number, lang='pt-br', external=None):
    return dict(id=ident, attributes=dict(chapter=number, translatedLanguage=lang,
                externalUrl=external, pages=0 if external else 2))


class Fixture(http.server.BaseHTTPRequestHandler):
    def send(self, obj, status=200, **headers):
        raw = obj if isinstance(obj, bytes) else json.dumps(obj).encode()
        self.send_response(status)
        for key, value in headers.items():
            self.send_header(key, value)
        self.send_header('Content-Length', str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_POST(self):
        if self.headers['Host'] == 'mangaball.net':
            assert self.path == '/api/v1/chapter/chapter-listing-by-title-id'
            assert json.loads(self.rfile.read(int(self.headers['Content-Length']))) == {'title_id': 'blue'}
            self.send(dict(data=[dict(id='ch2', lang='en', number=2), dict(id='p3', lang='pt-br', number=3)]))
            return
        assert self.path == '/report'
        reports.append(json.loads(self.rfile.read(int(self.headers['Content-Length']))))
        self.send({})

    def do_GET(self):
        path = urlsplit(self.path)
        if providers.respond(self, path):
            return
        if self.headers['Host'] == 'api.mangadex.org':
            starts.append(time.monotonic())
        if path.path == '/manga':
            q = parse_qs(path.query)
            if 'title' not in q:
                order = 'popular' if q.get('order[followedCount]') == ['desc'] else 'latest'
                assert order == 'popular' or q.get('order[latestUploadedChapter]') == ['desc']
                self.send(dict(result='ok', data=[dict(id=order, attributes=dict(title={'en': order}))]))
                return
            if q.get('title') == ['Dandadan']:
                self.send(dict(result='ok', data=[dict(id='first', attributes=dict(title={'en':'Dandadan'}))]))
                return
            if q.get('title') == ['Blue']:
                self.send(dict(result='ok', data=[dict(id='42', attributes=dict(title={'en':'Blue'}))]))
                return
            assert q['title'] == ['A & B']
            assert q['availableTranslatedLanguage[]'] == ['pt-br', 'en']
            attrs = dict(title={'pt-br': 'Livro'}, description={'pt-br': 'Oi\n---\nhidden'},
                         tags=[dict(attributes=dict(name=dict(en='Long Strip')))],
                         availableTranslatedLanguages=['en', None])
            self.send(dict(result='ok', data=[None, dict(id='book', attributes=attrs)]))
        elif path.path == '/manga/book/feed':
            rows = [chapter('other', '10', 'en'), chapter('missing', None),
                    chapter('current', '9.5'), chapter('preferred', '10'),
                    chapter('external', '9.7', external='https://example.org'),
                    dict(id='empty', attributes=dict(pages=0))]
            self.send(dict(result='ok', total=len(rows), data=rows))
        elif path.path == '/at-home/server/chapter':
            self.send(dict(result='ok', baseUrl='https://images.example',
                           chapter=dict(hash='hash', data=['large.jpg'], dataSaver=['small.jpg'])))
        elif path.path == '/data-saver/hash/small.jpg':
            attempts.append(1)
            self.send(b'bad' if len(attempts) == 1 else b'\xff\xd8\xff' + bytes(15), **{'X-Cache': 'HIT'})
        elif path.path == '/challenge':
            self.send({}, 302, Location='/edge/challenge')
        elif path.path == '/limit':
            self.send({}, 429)
        else:
            self.send({}, 404)


if __name__ == '__main__':
    binary, roots = map(os.path.abspath, sys.argv[1:])
    with tempfile.TemporaryDirectory() as tmp:
        os.chdir(tmp)
        with zipfile.ZipFile('fixture.cbz', 'w', zipfile.ZIP_DEFLATED) as book:
            book.writestr('10.jpg', 'ten')
            book.writestr('2.jpg', 'two')
        subprocess.run(['openssl', 'req', '-newkey', 'rsa:2048', '-nodes', '-x509',
                        '-keyout', 'key.pem', '-out', 'cert.pem', '-days', '1',
                        '-subj', '/CN=api.mangadex.org', '-addext',
                        'subjectAltName=DNS:api.mangadex.org,DNS:images.example,DNS:limit.example,DNS:api.mangadex.network,' +
                        ','.join('DNS:' + host for host in providers.hosts)],
                       check=True)
        tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        tls.minimum_version = tls.maximum_version = ssl.TLSVersion.TLSv1_3
        tls.load_cert_chain('cert.pem', 'key.pem')
        with http.server.ThreadingHTTPServer(('127.0.0.1', 18443), Fixture) as server:
            server.socket = tls.wrap_socket(server.socket, server_side=True)
            threading.Thread(target=server.serve_forever, daemon=True).start()
            subprocess.run([binary, roots], check=True, timeout=55)
            server.shutdown()
        assert providers.downloads == ['/saved-1.png', '/saved-2.png', '/saved-2.png'], providers.downloads
        assert providers.seen == set(providers.hosts), providers.seen
        assert len(attempts) == 2
        assert sorted(r['success'] for r in reports) == [False, True]
        assert all(r['cached'] for r in reports)
        assert all(r["url"] == "https://images.example/data-saver/hash/small.jpg" for r in reports)
        assert len(starts) == 10 and all(b-a >= .20 for a,b in zip(starts,starts[1:])), starts
        print('TLS 1.3, request pacing, retry and reporting checks passed')
