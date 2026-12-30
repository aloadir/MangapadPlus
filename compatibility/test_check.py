import unittest
from bs4 import BeautifulSoup
from check import SITES, samples, valid, page_list


class Compatibility(unittest.TestCase):
    def test_selection(self):
        self.assertEqual(len(SITES), 6)
        self.assertEqual(samples([]), [])
        self.assertEqual(samples([1, 2]), [1, 2])
        self.assertEqual(samples(range(64)), [0, 32, 63])

    def test_hosts(self):
        self.assertTrue(valid('https://imgx.mghcdn.com/page', 'mangahub.io', True))
        for url in ['http://mangahub.io', 'https://mangahub.io@localhost', 'https://xxxmghcdn.com', 'https://127.0.0.1']:
            self.assertFalse(valid(url, 'mangahub.io', True))

    def test_reader(self):
        doc = BeautifulSoup("""<img src="blank" data-src="p1"><img src="p1">
        <script>var links=['https://a/1','https://a/2'];f('data-src',links[i])</script>""", 'html.parser')
        self.assertEqual(page_list(doc, 'img'), ['p1'])
        self.assertEqual(page_list(doc, None), ['https://a/1', 'https://a/2'])
