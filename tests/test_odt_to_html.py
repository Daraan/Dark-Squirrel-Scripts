import re
import tempfile
import unittest
import xml.etree.ElementTree as ET
import zipfile
from html.parser import HTMLParser
from pathlib import Path

from tools.odt_to_html import NS, SKIP, SRC, Styles, convert, merge_code, q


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

    def test_switching_off_one_line_keeps_the_other(self):
        office = 'xmlns:o="urn:oasis:names:tc:opendocument:xmlns:office:1.0" ' \
                 'xmlns:s="%s"' % NS['style']
        root = ET.fromstring(
            '<o:styles %s><s:style s:name="P" s:family="text"><s:text-properties '
            's:text-underline-style="solid"/></s:style><s:style s:name="C" s:family="text" '
            's:parent-style-name="P"><s:text-properties s:text-line-through-style="none"/>'
            '</s:style></o:styles>' % office)
        styles = Styles([root])
        css = styles.declarations(styles.styles['C'], styles.lines('P'))
        self.assertEqual(css['text-decoration-line'], 'underline')

    def test_underline_switched_off_inside_underlined_text(self):
        # Only "Values" is dotted in the manual, not the sentence after it.
        self.assertRegex(self.markup, r'<p class="[^"]*s-P478 no-underline">'
                                      r'<span class="[^"]*keep-s-P478">Values</span>')
        self.assertRegex(self.markup, r'\.keep-s-P478 \{[^}]*dotted')

    def test_constant_names_are_orange_like_const(self):
        # "const Name", six constants in the text and fourteen in the configuration table (1.29 adds two).
        self.assertEqual(len(re.findall(r'class="[^"]*s-T900[12]\b', self.markup)), 22)

    def test_neighbouring_frames_merge(self):
        self.assertIn('<div class="frame">', self.markup)

    def test_qvar_tiers_are_a_table_and_defaults_are_underlined(self):
        self.assertRegex(self.markup, r'(?s)<thead>.{0,400}Tier.{0,800}kIntegerMission')
        self.assertNotRegex(self.markup, r'default: <code><span class="s-Example">')

    def test_blanks_do_not_split_an_expression(self):
        self.assertEqual(merge_code('<code>a =</code> <span><code>|| b</code></span>'),
                         '<code>a = <span>|| b</span></code>')
        self.assertEqual(merge_code('<code>a</code> and <code>b</code>'), '<code>a</code> and <code>b</code>')
        self.assertEqual(merge_code('<code>a</code>\t<code>b</code>'), '<code>a</code>\t<code>b</code>')

    def test_example_lines_are_one_code_block(self):
        blocks = re.findall(r'<pre class="code[^"]*">(.*?)</pre>', self.markup, re.S)
        watch = next(b for b in blocks if 'DWatchMeOn' in b)
        self.assertEqual(watch.count('\n'), 2)
        self.assertNotIn('<code', ''.join(blocks))

    def test_script_groups_and_drunk_player_table(self):
        heads = [re.sub('<[^>]+>', '', h).split()[0] for h in
                 re.findall(r'<h[12][^>]*>(.*?)</h[12]>', self.markup, re.S) if re.sub('<[^>]+>', '', h).strip()]
        order = ['Gameplay', 'DTweqDevice', 'Special', 'DDrunkPlayerTrap', 'Inventory', 'Camera', 'DObjectFaceTarget',
                 'DObjectPanTo', 'DDirector', 'Teleport', 'Undercover', 'Editor']
        self.assertEqual([h for h in heads if h in order], order)
        table = re.search(r'DDrunkPlayerTrap .*?(<table.*?</table>)', self.markup, re.S)[1]
        self.assertNotIn('<li>', table)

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

    def test_linked_image_keeps_its_link(self):
        self.assertEqual(merge_code('<a href="u"><img src="i"></a>'), '<a href="u"><img src="i"></a>')

    def test_tables_count_only_their_own_columns(self):
        for group in re.findall(r'<colgroup>(.*?)</colgroup>', self.markup):
            self.assertLessEqual(group.count('<col '), 4)  # nested ones would give 14

    def test_anchor_explains_itself_and_notes_keep_indent(self):
        self.assertIn('class="anchor" tabindex="0" data-tip="Anchor:', self.markup)
        self.assertRegex(self.markup, r'<details class="note" style="margin-left:[\d.]+cm">')

    def test_starred_script_names_explain_the_star(self):
        starred = re.findall(r'<h\d[^>]*>(?:(?!</h\d>).)*class="star"', self.markup, re.S)
        self.assertEqual(len(starred), 7)
        self.assertEqual(self.markup.count('class="star" href="#__RefHeading___D81_dbt_copies"'), 7)
        self.assertIn('id="__RefHeading___D81_dbt_copies"', self.markup)
        self.assertEqual(self.markup.count('<span class="star-tip"'), 7)

    def test_parameters_are_a_name_line_and_an_indented_description(self):
        for name in ('DDirectorPanSpeed', 'DRelayTrapTOn', 'DTrigQVarName'):
            self.assertRegex(self.markup, r'<p class="[^"]*s-Parameter_20_Term[^"]*"[^>]*>(?:<[^>]+>)*' + name)
        self.assertRegex(self.markup, r'\.s-Parameter_20_Description \{[^}]*margin-left: 2cm')
        self.assertNotIn('##NewDark', self.markup)
        self.assertRegex(self.markup, r'<h4 [^>]*>(?:<[^>]+>)*Script Installation')

    def test_dbasetrap_has_sub_sections(self):
        subs = re.findall(r'<h([34]) id="__RefHeading___D81_dbt_(\w+)"', self.markup)
        self.assertEqual(sum(level == '3' for level, _ in subs), 6)
        self.assertLess([key for _, key in subs].index('exclusive'), [key for _, key in subs].index('debug'))
        self.assertIn('<a class="l4" href="#__RefHeading___D81_dbt_count">Count</a>', self.markup)

    def test_parameters_have_named_permalinks(self):
        ids = re.findall(r'<(?:p class="[^"]*"|tr) id="([^"]+)"', self.markup)
        for ident in ('drelaytrap-ton', 'drelaytrap-target', 'drelaytrap-postmessage', 'dtrigger-ton',
                      'dtrigger-target', 'dtrigger-tdelay', 'dtrigger-tcondition', 'ddrunkplayertrap-mode'):
            self.assertIn(ident, ids)
            self.assertIn('class="param-link" href="#%s"' % ident, self.markup)
        self.assertEqual([i for i in ids if re.search(r'-\d+$', i)], [])
        self.assertIn('href="#__RefHeading___D81_dbt_count" title="Permalink"', self.markup)

    def test_trigger_scripts_name_their_parent(self):
        text = [re.sub(r'<[^>]+>', '', h) for h in re.findall(r'<h2[^>]*>(.*?)</h2>', self.markup, re.S)]
        for name in ('DHitScanTrap', 'DObjectPanTo', 'DRenameItem'):
            heading = next(t for t in text if t.startswith(name))
            self.assertIn('(a DTrigger)', heading)
        self.assertIn('id="dhitscantrap-tonresult"', self.markup)

    def test_parameters_in_code_are_blue(self):
        plain = [re.sub('<[^>]+>', '', c) for c in re.findall(r'<code>(.*?)</code>', self.markup, re.S)]
        self.assertEqual([c for c in plain if re.match(r'\{[A-Z]\w+\}|\[ScriptName\]\w', c)], [])
        self.assertRegex(self.markup, r'code\.blue \{[^}]*color: #0000ff')

    def test_typed_bullets_are_real_lists(self):
        body = self.markup.split('</style>')[-1]
        self.assertNotIn('\u2022', body)
        self.assertNotIn('important important', body)
        self.assertIn('id="drenameitem-newname"', body)
        self.assertIn('id="dhitscantrap-triggers"', body)

    def test_text_box_does_not_inherit_the_style_around_it(self):
        out = merge_code('<span class="o"><div class="box"><p>x</p></div>y</span>')
        self.assertEqual(out, '<div class="box"><p>x</p></div><span class="o">y</span>')
        self.assertNotIn('<pre>', self.markup)

    def test_tabs_only_indent_code(self):
        body = self.markup.split('</style>')[-1]
        prose = re.sub(r'<(pre|nav)\b.*?</\1>', '', body, flags=re.S)
        self.assertNotIn('\t', prose)
        self.assertIn('DDrunkPlayerTrap', body)
        self.assertNotRegex(body, r'\bintern\b\)')

    def test_install_table_links_its_sections(self):
        for mark in ('D81_config', 'D81_fileblob', 'Toc21233_2554033218'):
            self.assertIn('<a href="#__RefHeading___%s">' % mark, self.markup)

    def test_comments_and_notes_fold(self):
        self.assertIn('<details class="comment"><summary>', self.markup)
        self.assertRegex(self.markup, r'<details class="note"[^>]*><summary>')


if __name__ == '__main__':
    unittest.main()
