import plistlib
import subprocess
import tempfile
import unittest
from pathlib import Path
from PIL import Image
from tools import bundle, sdk, verify


class Tests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def test_repair(self):
        lib = self.root / 'usr/lib/libSystem.B.tbd'
        lib.parent.mkdir(parents=True)
        lib.write_text('archs: [ armv7, i386,\n x86_64 ]\nexports:\n'
                       '  - archs: [ armv7, i386 ]\n    symbols: [ _memcmp, _other ]\n'
                       '    re-exports: [ /usr/lib/system/liblaunch.dylib ]\n')
        sdk.repair(self.root)
        first = lib.read_text()
        sdk.repair(self.root)
        self.assertEqual(first, lib.read_text())
        self.assertNotRegex(first, 'i386|x86_64')
        for name in sdk.EXPORTS:
            self.assertIn(name, first)
        self.assertTrue((lib.parent / 'system/liblaunch.tbd').exists())

    def test_package(self):
        folder = self.root / 'pkg'
        bundle.generate(folder)
        app = folder / 'Applications/MangaPadPlus.app'
        info = plistlib.loads((app / 'Info.plist').read_bytes())
        self.assertEqual(info['CFBundleIdentifier'], 'io.github.mangapadplus')
        self.assertEqual(info['UIDeviceFamily'], [2])
        self.assertEqual(info['CFBundleShortVersionString'], '1.1.0')
        self.assertEqual(info['CFBundleVersion'], '43')
        self.assertEqual(info['CFBundleLocalizations'], ['en','pt-BR','es-419','it','pl','fr','de'])
        for code in ('es','it','pl','fr','de'):
            self.assertEqual((app / f'ui-{code}.json').read_bytes(),
                             Path(f'app/locales/{code}.json').read_bytes())
        self.assertIn('Version: 1.1.0~rc.3\n', (folder/'DEBIAN/control').read_text())
        self.assertIn('MangaPadPlus/1.1.0-rc.3 ', Path('app/core/MPHTTP.m').read_text())
        self.assertNotIn('Stage 4', (folder/'DEBIAN/control').read_text())
        document = info['CFBundleDocumentTypes'][0]
        self.assertTrue({'cbz', 'zip'} <= set(document['CFBundleTypeExtensions']))
        self.assertIn('com.adobe.pdf', document['LSItemContentTypes'])
        self.assertIn(bundle.CBZ, document['LSItemContentTypes'])
        self.assertIn('application/vnd.comicbook+zip', document['CFBundleTypeMIMETypes'])
        for n in bundle.SIZES:
            with Image.open(app / f'Icon-{n}.png') as icon:
                self.assertEqual(icon.size, (n, n))
        for name in ('postinst', 'postrm'):
            script = folder / 'DEBIAN' / name
            self.assertTrue(script.read_bytes().startswith(b'#!/bin/sh\n'))
            subprocess.run(['sh', '-n', script], check=True)
        deb = self.root / 'test.deb'
        subprocess.run(['dpkg-deb', '--root-owner-group', '--uniform-compression',
                        '-Zgzip', '-b', folder, deb], check=True)
        self.assertEqual(subprocess.check_output(['ar', 't', deb]).splitlines(),
                         [b'debian-binary', b'control.tar.gz', b'data.tar.gz'])
        self.assertIn(b'root/root', subprocess.check_output(['dpkg-deb', '-c', deb]))

    def test_binary_rules(self):
        header = 'ARM V7 0x00 EXECUTE PIE\ncmd LC_VERSION_MIN_IPHONEOS\ncmdsize 16\nversion 9.0\nsdk 9.3'
        sig = 'CandidateCDHash sha1=' + 'a'*40
        verify.check(header, sig, '_memcpy')
        for old in ('V7', 'PIE', '9.0', '9.3'):
            with self.assertRaises(ValueError):
                verify.check(header.replace(old, 'bad'), sig, '')
        with self.assertRaises(ValueError):
            verify.check(header, sig.replace('sha1', 'sha256'), '')
        for symbol in ('_clock_gettime', '_getentropy', '_objc_alloc_init', '_objc_opt_class'):
            with self.assertRaises(ValueError):
                verify.check(header, sig, symbol)
