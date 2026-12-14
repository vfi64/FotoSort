"""Verify proportional screenshot fitting in the generated offline help and website."""
from pathlib import Path
import re
import unittest
import generate_docs

ROOT = Path(__file__).resolve().parents[1]

class HelpImageTests(unittest.TestCase):
    def test_native_width_is_capped_by_available_space(self):
        pages = generate_docs.help_outputs(ROOT)
        pages.update(generate_docs.website_outputs(ROOT, pages))
        for path, content in pages.items():
            page = content.decode()
            with self.subTest(page=str(path)):
                self.assertTrue('figure img{width:var(--shot-width);max-width:100%;height:auto}' in page, 'screenshots must fit their container')
                self.assertTrue('width:var(--shot-width)' in page, 'missing native width')
                self.assertTrue('main{min-width:0}' in page, 'page must shrink without overflowing')
                figures = re.findall(r'<figure class="shot-([a-z-]+)"[^>]*style="--shot-width:([0-9.]+)px"', page)
                self.assertEqual({name for name, _ in figures}, {p.name[:-7] for p in (ROOT/'Prototypes/Integration/help-assets').glob('*-de.jpg')})
                widths = dict(figures)
                for name, width in [('themes',502),('redeye',1200),('perspective',1200),('color',1350),('retouch',1100),('date',332)]:
                    self.assertEqual(float(widths[name]), width)
                self.assertTrue('loading="lazy" tabindex="0"' in page)
                self.assertFalse('figure.shot-themes img{width:52%' in page)
                self.assertFalse('overflow-x:auto' in page)
                self.assertFalse('class="shot-frame"' in page)
                self.assertTrue('.holdzoom img{width:100%;height:100%;object-fit:contain;' in page)

if __name__ == '__main__':
    unittest.main()
