import concurrent.futures
import http.client
import io
import json
from pathlib import Path
import shutil
import os
import socket
import subprocess
import tempfile
import time
import unittest
import urllib.parse
import zipfile

try:
    from playwright.sync_api import sync_playwright
except ImportError:
    sync_playwright = None

BROWSER = shutil.which('google-chrome') or shutil.which('chromium')
if BROWSER and not os.environ.get('MP_BROWSER') and subprocess.run(
        [BROWSER, '--version'], capture_output=True).returncode:
    BROWSER = None

HEADER = {'X-MangaPad': '1'}


class Transfer(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temp.cleanup)
        cls.exe = Path(temp.name) / 'transfer'
        subprocess.run(['cc', '-O2', '-Wall', '-Wextra', '-Werror', '-pthread', '-Iapp/core',
                        'app/core/MPServer.c', 'app/core/MPZip.c', '-x', 'c', '-', '-lz',
                        '-o', cls.exe], check=True, text=True, input=r"""
#include "MPServer.h"
#include <stdio.h>
#include <string.h>

int main(int argc,char **argv) {
    char html[64000]={0};
    FILE *file=fopen("page","rb");
    if((argc!=2&&argc!=3)||!file||!fread(html,1,sizeof html-1,file)) return 1;
    fclose(file);
    int port;
    MPServer *s=mp_session(argv[1],"127.0.0.1",html,1,&port,argc==3?argv[2]:NULL,NULL);
    if(!s) return 2;
    printf("%d\n",port); fflush(stdout);
    getchar();
    mp_stop(s); return 0;
}
""")

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name) / 'Manga'
        self.root.mkdir()
        (self.root.parent / 'page').write_text(Path('app/transfer.html').read_text().replace('__LANG__', 'pt-BR'))
        self.proc = subprocess.Popen([self.exe, self.root], cwd=tmp.name, stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        self.addCleanup(self.stop)
        self.port = int(self.proc.stdout.readline())

    def stop(self):
        if self.proc.stdin.closed:
            return
        self.proc.stdin.close()
        self.assertEqual(self.proc.wait(timeout=4), 0)
        self.proc.stdout.close()

    def call(self, op, status=200, body=b'', headers=HEADER, method=None, **params):
        conn = http.client.HTTPConnection('127.0.0.1', self.port, timeout=15)
        try:
            conn.request(method or ('GET' if op == 'list' else 'POST'),
                         '/api/' + op + '?' + urllib.parse.urlencode(params), body, headers)
            res = conn.getresponse()
            self.assertIsNone(res.getheader('Access-Control-Allow-Origin'))
            data = json.loads(res.read())
            self.assertEqual(res.status, status, data)
            if status != 200:
                self.assertEqual(data['error'], status)
                self.assertTrue(data['message'])
            return data
        finally:
            conn.close()

    def test_report_isolation(self):
        def report():
            conn = http.client.HTTPConnection('127.0.0.1', self.port, timeout=4)
            try:
                conn.request('GET', '/report.txt')
                response = conn.getresponse()
                return response.status, response.getheader('Content-Disposition'), response.read()
            finally:
                conn.close()
        self.assertEqual(report()[0], 403)
        self.stop()
        self.proc = subprocess.Popen([self.exe, self.root, 'Filtered report'], cwd=self.root.parent,
                                     stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        self.port = int(self.proc.stdout.readline())
        status, disposition, data = report()
        self.assertEqual((status, data), (200, b'Filtered report'))
        self.assertIn('attachment', disposition)
        self.call('list', 403)
        self.call('mkdir', 403, name='denied')
        self.assertFalse((self.root/'denied').exists())

    def test_boundary(self):
        self.call('list', 403, headers={})
        self.call('list', 403, headers=dict(HEADER, Host='example.org'))
        self.call('list', 403, method='OPTIONS')
        self.call('list', headers=dict(HEADER, Host='ipad.local'))
        self.call('list', headers=dict(HEADER, Host='localhost'))
        (self.root / 'link').symlink_to(self.root.parent)
        (self.root / 'book.pdf').symlink_to(self.root.parent / 'page')
        for path in ['..', '.private', '/tmp', 'link', 'a\\b', 'x\0y']:
            self.call('list', 400 if '\\' in path or '\0' in path else 403, path=path)
        self.call('delete', 403, path='')
        self.call('upload', 403, name='book.pdf', body=b'%PDF-x', mode='replace')
        self.call('mkdir', 400, name='../out')
        self.call('mkdir', 400, name='.secret')
        self.call('check', 507, name='huge.pdf', size=2**60)
        self.call('upload', 415, name='x.cbr', body=b'x')
        self.call('upload', 400, name='x.pdf')
        self.call('upload', 422, name='x.pdf', body=b'wrong')
        self.call('upload', 422, name='x.cbz', body=b'wrong')
        self.assertEqual(self.call('list')['entries'], [])

    def test_folders_and_duplicates(self):
        folder = 'Ação & livros + 1'
        self.call('mkdir', name=folder)
        self.call('mkdir', 409, name=folder)
        for entry in ['notes.txt', '1.png']:
            buffer = io.BytesIO()
            with zipfile.ZipFile(buffer, 'w') as z:
                z.writestr(entry, b'page')
            self.call('upload', 422 if entry.endswith('txt') else 200, buffer.getvalue(), path=folder, name='book.zip')
        self.call('check', 409, path=folder, name='book.zip', size=10)
        self.call('upload', 409, buffer.getvalue(), path=folder, name='book.zip')
        self.call('upload', 422, b'broken', path=folder, name='book.zip', mode='replace')
        self.assertEqual((self.root / folder / 'book.zip').read_bytes(), buffer.getvalue())
        self.call('upload', 200, buffer.getvalue(), path=folder, name='book.zip', mode='keep')
        self.call('rename', path=folder+'/book (2).zip', name='volume')
        self.assertEqual(sorted(e['name'] for e in self.call('list', path=folder)['entries']), ['book.zip','volume.zip'])
        self.call('delete', path=folder+'/volume.zip')
        self.call('delete', path=folder)
        self.call('list', 404, path=folder)

    def test_parallel(self):
        with concurrent.futures.ThreadPoolExecutor(30) as pool:
            list(pool.map(lambda i: self.call('mkdir', name=str(i)), range(30)))
        self.assertEqual(len(self.call('list')['entries']), 30)

    def partial(self):
        sock = socket.create_connection(('127.0.0.1', self.port))
        sock.sendall(b'POST /api/upload?name=x.pdf&mode=replace HTTP/1.1\r\nHost: localhost\r\nX-MangaPad: 1\r\nContent-Length: 1000000\r\n\r\n%PDF-')
        for _ in range(100):
            if list(self.root.glob('.mp-upload-*')):
                break
            time.sleep(.01)
        self.assertTrue(list(self.root.glob('.mp-upload-*')))
        return sock

    def test_interrupt_and_stop(self):
        (self.root / 'x.pdf').write_bytes(b'original')
        self.partial().close()
        self.call('list')
        sock = self.partial()
        self.stop()
        sock.close()
        self.assertEqual(list(self.root.iterdir()), [self.root / 'x.pdf'])
        self.assertEqual((self.root / 'x.pdf').read_bytes(), b'original')
        with self.assertRaises(OSError):
            socket.create_connection(('127.0.0.1', self.port), timeout=1)

    def test_large(self):
        class Book:
            left = 300 * 1024 * 1024
            def read(self, n):
                if not self.left:
                    return b''
                n = min(self.left, n)
                self.left -= n
                return b'%PDF-' + bytes(n - 5)
        self.call('upload', body=Book(), headers=dict(HEADER, **{'Content-Length': str(Book.left)}), name='large.pdf')
        self.assertEqual((self.root / 'large.pdf').stat().st_size, Book.left)
        # VmHWM measures this executable only. getrusage also counts the
        # Python parent's resident memory inherited between fork and exec.
        status = Path('/proc/%d/status' % self.proc.pid).read_text()
        peak = int(status.split('VmHWM:')[1].split()[0])
        print('300 MiB transfer, server peak RSS in KiB', peak)
        self.assertLess(peak, 20*1024)

    @unittest.skipUnless(sync_playwright and BROWSER, 'Chromium and Playwright needed')
    def test_browser(self):
        with sync_playwright() as p:
            browser = p.chromium.launch(executable_path=BROWSER, args=['--no-sandbox'])
            page = browser.new_page(color_scheme='dark')
            page.set_default_timeout(5000)
            errors = []
            page.on('pageerror', lambda e: errors.append(str(e)))
            template = Path('app/transfer.html').read_text()
            for code in ('en','es','it','pl','fr','de'):
                strings = {} if code=='en' else json.loads(Path(f'app/locales/{code}.json').read_text())
                html = template.replace('__LANG__', strings.get('en','en')).replace('/*__UI__*/{}', json.dumps(strings))
                preview = browser.new_page()
                preview.route('http://preview.test/', lambda route: route.fulfill(content_type='text/html', body=html))
                preview.goto('http://preview.test/')
                self.assertEqual(preview.locator('#headline').text_content(),
                                 strings.get('Drop files or folders here','Drop files or folders here'))
                preview.close()
            page.goto('http://127.0.0.1:%d/' % self.port)
            page.get_by_text('Pasta vazia').wait_for()
            folder = self.root.parent / 'Série'
            (folder / 'Vol 1').mkdir(parents=True)
            file = folder / 'Vol 1' / 'A.pdf'
            file.write_bytes(b'%PDF-original')
            page.locator('#tree').set_input_files(folder)
            page.get_by_text('Enviado', exact=True).wait_for()
            self.assertEqual((self.root / 'Série/Vol 1/A.pdf').read_bytes(), file.read_bytes())
            page.locator('#tree').set_input_files(folder)
            page.locator('#keep').click()
            page.get_by_text('Enviado', exact=True).nth(1).wait_for()
            self.assertTrue((self.root / 'Série/Vol 1/A (2).pdf').exists())
            page.get_by_text('2 de 2 concluídos',exact=False).wait_for()
            page.locator('#clear').click()
            self.assertTrue(page.locator('#queue').is_hidden())
            hidden=folder / '__MACOSX'
            hidden.mkdir()
            (hidden / 'ignored.pdf').write_bytes(b'%PDF-ignore')
            (folder / '.ignored.pdf').write_bytes(b'%PDF-ignore')
            page.locator('#tree').set_input_files(folder)
            page.locator('#stopConflict').click()
            page.get_by_text('Interrompido',exact=True).wait_for()
            self.assertEqual(page.locator('#jobs .row').count(),1)
            self.assertFalse((self.root/'Série/__MACOSX').exists())
            page.locator('#clear').click()
            page.set_input_files('#pick',[
                dict(name='A.pdf',mimeType='application/pdf',buffer=b'%PDF-A'),
                dict(name='B.pdf',mimeType='application/pdf',buffer=b'%PDF-B')])
            page.get_by_text('2 de 2 concluídos',exact=False).wait_for()
            page.locator('#clear').click()
            page.set_input_files('#pick',[
                dict(name='A.pdf',mimeType='application/pdf',buffer=b'%PDF-replacement'),
                dict(name='C.pdf',mimeType='application/pdf',buffer=b'%PDF-C')])
            page.locator('#stopConflict').click()
            page.get_by_text('2 interrompidos',exact=False).wait_for()
            self.assertFalse((self.root/'C.pdf').exists())
            self.assertEqual((self.root/'A.pdf').read_bytes(),b'%PDF-A')
            page.locator('#pick').set_input_files(dict(name='Bad.cbr', mimeType='application/octet-stream', buffer=b'x'))
            page.get_by_text('Formato incompatível').wait_for()
            self.assertFalse(errors, errors)
            browser.close()
