import json
import re
import unittest
from pathlib import Path


class Localization(unittest.TestCase):
    def test_coverage_and_formats(self):
        ui = '\n'.join(p.read_text() for p in Path('app/ui').glob('*.m'))
        pairs = re.findall(r'\bL\(@"([^"]*)"\s*,\s*@"([^"]*)"\)', ui)
        core = Path('app/core/MPCore.m').read_text().split('NSString *MPMessage')[1].split('static NSDictionary *defaults')[0]
        pairs += re.findall(r'@\[@"([^"]+)",@"([^"]+)"\]', core)
        pairs += re.findall(r"\bt\('([^']*)','([^']*)'\)", Path('app/transfer.html').read_text())
        pairs += re.findall(r'en="([^"]*)",?[*]?;?\s*pt="([^"]*)"', Path('app/core/MPServer.c').read_text())
        pairs.append(('HTTP error %ld. Try again.', 'Erro HTTP %ld. Tente novamente.'))
        keys = {key.replace('\\n', '\n') for key, _ in pairs}
        self.assertGreater(len(keys), 400)
        for code in ('es', 'it', 'pl', 'fr', 'de', 'pt-br'):
            with self.subTest(language=code):
                if code == 'pt-br':
                    strings = {k.replace('\\n','\n'):v.replace('\\n','\n') for k,v in pairs}
                else:
                    strings = json.loads(Path(f'app/locales/{code}.json').read_text())
                    self.assertEqual(set(strings), keys | {'Transfer totals'})
                    self.assertCountEqual(re.findall(r'{(\w+)}', strings['Transfer totals']),
                                          'done n sent failed skipped stopped waiting'.split())
                for key in keys:
                    value = strings[key]
                    self.assertTrue(value.strip(), key)
                    self.assertEqual(re.findall(r'%(?:[0-9.l]*[duf@%])', key),
                                     re.findall(r'%(?:[0-9.l]*[duf@%])', value), key)
                    self.assertEqual(key.count('\n'), value.count('\n'), key)
