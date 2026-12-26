import re
import tempfile
import unittest
import xml.etree.ElementTree as ET
import zipfile
from html.parser import HTMLParser
from pathlib import Path

from tools.odt_to_html import NS, SKIP, SRC, convert, q


def squash(text):
    return re.sub(r'\s', '', text)


def odt_text(el, controls):
    if el.tag in SKIP:
        return ''
    out = controls.get(el.get(q('draw:control')), '') if el.tag == q('draw:control') else ''
    out += el.text or ''
    for child in el:
        out += odt_text(child, controls) + (child.tail or '')
    return out


class Page(HTMLParser):
    def __init__(self, markup):
        super().__init__()
        self.text, self.ids, self.links, self.images, self.classes = [], [], [], [], set()
        self.in_main = self.in_summary = False
        self.feed(markup)

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        self.in_main = self.in_main or tag == 'main'
        self.in_summary = self.in_summary or tag == 'summary'
        if 'id' in attrs:
            self.ids.append(attrs['id'])
        if tag == 'a':
            self.links.append(attrs['href'])
        if tag == 'img':
            self.images.append(attrs['src'])
        self.classes.update(attrs.get('class', '').split())

    def handle_endtag(self, tag):
        if tag == 'main':
            self.in_main = False
        if tag == 'summary':
            self.in_summary = False

    def handle_data(self, data):
        if self.in_main and not self.in_summary:
            self.text.append(data)


class OdtToHtmlTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(tmp.cleanup)
        cls.out = Path(tmp.name)
        convert(SRC, cls.out)
        cls.markup = (cls.out / 'index.html').read_text(encoding='utf-8')
        cls.page = Page(cls.markup)

    def test_text_is_the_odt_text_without_tracked_deletions(self):
        with zipfile.ZipFile(SRC) as package:
            root = ET.fromstring(package.read('content.xml'))
        controls = {el.get(q('form:id')): el.get(q('form:current-value'), '')
                    for el in root.iter(q('form:textarea'))}
        expected = odt_text(root.find('office:body/office:text', NS), controls)
        self.assertEqual(squash(''.join(self.page.text)), squash(expected))

    def test_links_resolve_and_ids_are_unique(self):
        self.assertEqual(len(self.page.ids), len(set(self.page.ids)))
        missing = [h for h in self.page.links
                   if h.startswith('#') and h[1:] not in self.page.ids]
        self.assertEqual(missing, [])

    def test_every_class_has_a_rule(self):
        css = self.markup.split('<style>')[1].split('</style>')[0]
        missing = [c for c in self.page.classes if c.startswith('s-')
                   and not re.search(r'\.%s\b' % re.escape(c), css)]
        self.assertEqual(missing, [])

    def test_local_images_exist(self):
        local = [src for src in self.page.images if '://' not in src]
        self.assertTrue(local)
        for src in local:
            self.assertTrue((self.out / src).is_file(), src)

    def test_character_styles_keep_their_look(self):
        for name in ('Parameter', 'Message', 'Example'):
            self.assertRegex(self.markup, r'\.s-%s \{ [^}]+\}' % name)

    def test_underline_kinds_stay_distinct(self):
        def rule(name):
            return re.search(r'\.s-%s \{ ([^}]*)\}' % name, self.markup).group(1)

        self.assertNotRegex(self.markup, r'\.s-[\w-]+ \{[^}]*text-decoration:')
        self.assertIn('text-decoration-style: solid', rule('Parameter_20_Default'))
        self.assertIn('repeating-linear-gradient', rule('Coded_20_Soft'))
        self.assertIn('text-decoration-style: dotted', rule('Coded_20_Hard'))

    def test_code_tags_follow_the_conventions(self):
        for code in ('[ScriptName]', '{Delay}'):
            self.assertRegex(self.markup, r'<code[^>]*>(<[^>]+>)*%s' % re.escape(code))
        self.assertNotIn('<code>pre-alpha', self.markup)  # emphasis stays prose

    def test_names_link_to_their_section(self):
        self.assertRegex(self.markup, r'<a class="ref" href="#[^"]*dtrigger">(?:<code>)?DTrigger')

    def test_no_link_to_the_title_and_code_stops_at_line_breaks(self):
        title = re.search(r'<h1 id="([^"]+)"', self.markup).group(1)
        self.assertNotIn('class="ref" href="#%s"' % title, self.markup)
        self.assertNotRegex(self.markup, r'<code>[^<]*Normally')

    def test_parent_class_in_a_heading_is_a_link(self):
        self.assertRegex(self.markup, r'<h2 [^\n]*DTrigger[^\n]*class="ref"[^\n]*DRelayTrap')

    def test_adjacent_code_is_one_chip(self):
        self.assertNotRegex(self.markup, r'</code>(</span>|<span class="[^"]*">)*<code')

    def test_tables_count_only_their_own_columns(self):
        for group in re.findall(r'<colgroup>(.*?)</colgroup>', self.markup):
            self.assertLessEqual(group.count('<col '), 4)  # nested ones would give 14

    def test_anchor_explains_itself_and_notes_keep_indent(self):
        self.assertIn('class="anchor" tabindex="0" data-tip="Anchor:', self.markup)
        self.assertRegex(self.markup, r'<details class="note" style="margin-left:[\d.]+cm">')

    def test_comments_and_notes_fold(self):
        self.assertIn('<details class="comment"><summary>', self.markup)
        self.assertRegex(self.markup, r'<details class="note"[^>]*><summary>')


if __name__ == '__main__':
    unittest.main()
