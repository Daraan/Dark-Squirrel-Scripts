#!/usr/bin/env python3
"""Convert the ODT manual to a static HTML page that keeps its styles.

Usage:
    python3 tools/odt_to_html.py [--out _site]
"""

from __future__ import annotations

import argparse
import html
import os
import re
import zipfile
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / 'DOC' / 'squirrel_script' / 'DScript0.81.odt'

NS = {
    'office': 'urn:oasis:names:tc:opendocument:xmlns:office:1.0',
    'style': 'urn:oasis:names:tc:opendocument:xmlns:style:1.0',
    'text': 'urn:oasis:names:tc:opendocument:xmlns:text:1.0',
    'table': 'urn:oasis:names:tc:opendocument:xmlns:table:1.0',
    'draw': 'urn:oasis:names:tc:opendocument:xmlns:drawing:1.0',
    'form': 'urn:oasis:names:tc:opendocument:xmlns:form:1.0',
    'fo': 'urn:oasis:names:tc:opendocument:xmlns:xsl-fo-compatible:1.0',
    'svg': 'urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0',
    'xlink': 'http://www.w3.org/1999/xlink',
}


def q(name: str) -> str:
    prefix, local = name.split(':')
    return '{%s}%s' % (NS[prefix], local)


# Elements whose content is not body text.
SKIP = {q(n) for n in ('text:tracked-changes', 'text:table-of-content', 'text:sequence-decls',
                       'office:forms')}

# fo:* properties that mean the same in CSS.
FO = ('color', 'background-color', 'font-size', 'font-weight', 'font-style', 'font-variant',
      'text-transform', 'letter-spacing', 'text-align', 'text-indent', 'line-height',
      'margin', 'margin-left', 'margin-right', 'margin-top', 'margin-bottom',
      'padding', 'padding-left', 'padding-right', 'padding-top', 'padding-bottom',
      'border', 'border-left', 'border-right', 'border-top', 'border-bottom')

UNDERLINE = {'dotted': 'dotted', 'dash': 'dashed', 'long-dash': 'dashed', 'dot-dash': 'dashed',
             'dot-dot-dash': 'dashed', 'wave': 'wavy'}

PAGE_CSS = """
* { box-sizing: border-box; }
body { margin: 0; display: flex; background: #fff; color: #000; }
nav { position: sticky; top: 0; height: 100vh; overflow: auto; flex: 0 0 18rem;
  padding: 1rem; border-right: 1px solid #ddd; font: 14px/1.4 sans-serif; }
nav a { display: block; color: #000; text-decoration: none; padding: .1rem 0; }
nav a:hover { text-decoration: underline; }
nav .l2 { padding-left: 1rem; }
nav .l3 { padding-left: 2rem; }
nav .l4 { padding-left: 3rem; }
main { flex: 1; min-width: 0; max-width: 62rem; padding: 1rem 2rem 4rem; tab-size: 4; }
p, div.p, pre, h1, h2, h3, h4, h5, h6 { margin: 0; white-space: pre-wrap;
  overflow-wrap: break-word; }
p:empty { height: 1em; }
table { border-collapse: collapse; max-width: 100%; }
td { vertical-align: top; }
img { max-width: 100%; height: auto; }
.box, pre { overflow-x: auto; max-width: 100%; }
.box { white-space: normal; }
.box p, pre { white-space: pre; }
pre { background: #f6f6f6; padding: .5rem; }
@media (max-width: 50rem) {
  body { display: block; }
  nav { position: static; height: auto; max-height: 40vh; border-right: 0;
    border-bottom: 1px solid #ddd; }
  main { padding: 1rem; }
}
"""


class Styles:
    """ODF styles to CSS classes. A class list repeats the parent chain."""

    def __init__(self, roots):
        self.fonts = {}
        self.styles = {}
        self.defaults = {}
        self.ordered_lists = set()
        for root in roots:
            for face in root.iter(q('style:font-face')):
                family = face.get(q('svg:font-family'), '').strip("'\"")
                generic = {'modern': 'monospace', 'roman': 'serif', 'swiss': 'sans-serif'}.get(
                    face.get(q('style:font-family-generic')), 'sans-serif')
                if face.get(q('style:font-pitch')) == 'fixed':
                    generic = 'monospace'
                self.fonts[face.get(q('style:name'))] = "'%s', %s" % (family, generic)
            for el in root.iter(q('style:style')):
                self.styles[el.get(q('style:name'))] = el
            for el in root.iter(q('style:default-style')):
                self.defaults[el.get(q('style:family'))] = el
            for el in root.iter(q('text:list-style')):
                if len(el) and el[0].tag == q('text:list-level-style-number'):
                    self.ordered_lists.add(el.get(q('style:name')))
        self.used = {}

    @staticmethod
    def cls(name: str) -> str:
        return 's-' + re.sub(r'[^A-Za-z0-9_-]', '-', name)

    def classes(self, name) -> str:
        chain = []
        while name in self.styles and name not in chain:
            chain.append(name)
            name = self.styles[name].get(q('style:parent-style-name'))
        chain.reverse()
        for depth, item in enumerate(chain):
            self.used[item] = max(depth, self.used.get(item, 0))
        return ' '.join(self.cls(n) for n in chain)

    def declarations(self, style) -> dict:
        css = {}
        decoration = []
        for props in style:
            for name in FO:
                value = props.get(q('fo:' + name))
                if value is not None and value != 'transparent':
                    css[name] = value
            font = props.get(q('style:font-name'))
            family = props.get(q('fo:font-family'))
            if font in self.fonts:
                css['font-family'] = self.fonts[font]
            elif family:
                css['font-family'] = family
            underline = props.get(q('style:text-underline-style'))
            strike = props.get(q('style:text-line-through-style'))
            if underline not in (None, 'none'):
                # Solid, dotted and dashed underlines mean different things in the manual.
                decoration.append('underline')
                css['text-decoration-style'] = UNDERLINE.get(underline, 'solid')
                if props.get(q('style:text-underline-width')) == 'bold':
                    css['text-decoration-thickness'] = '2px'
            if strike not in (None, 'none'):
                decoration.append('line-through')
            if underline == 'none' or strike == 'none':
                css.setdefault('text-decoration-line', 'none')
            position = props.get(q('style:text-position'), '')
            if position.startswith(('super', 'sub')):
                css['vertical-align'] = position.split()[0]
                css['font-size'] = 'smaller'
            if props.get(q('style:vertical-align')) in ('top', 'middle', 'bottom'):
                css['vertical-align'] = props.get(q('style:vertical-align'))
            width = props.get(q('style:width'))
            if width and props.tag == q('style:table-properties'):
                css['width'] = width
        if decoration:
            # Longhand only: the shorthand would reset the style to solid.
            css['text-decoration-line'] = ' '.join(decoration)
        return css

    def css(self) -> str:
        rules = []
        for family, selector in (('paragraph', 'body'), ('table-cell', 'td')):
            if family in self.defaults:
                rules.append((selector, self.declarations(self.defaults[family])))
        # Shallow before deep, so a child overrides its parent.
        for name in sorted(self.used, key=lambda n: self.used[n]):
            rules.append(('.' + self.cls(name), self.declarations(self.styles[name])))
        return ''.join('%s { %s }\n' % (sel, ' '.join('%s: %s;' % kv for kv in decl.items()))
                       for sel, decl in rules)


def plain(el) -> str:
    """Visible text of a heading."""
    out = el.text or ''
    for child in el:
        if child.tag == q('text:s'):
            out += ' ' * int(child.get(q('text:c'), '1'))
        elif child.tag == q('text:tab'):
            out += ' '
        elif child.tag == q('text:line-break'):
            out += '\n'
        elif child.tag not in SKIP | {q('draw:frame'), q('draw:control')}:
            out += plain(child)
        out += child.tail or ''
    return out


class Converter:
    def __init__(self, package: zipfile.ZipFile):
        self.package = package
        content = ET.fromstring(package.read('content.xml'))
        self.styles = Styles([ET.fromstring(package.read('styles.xml')), content])
        self.body = content.find('office:body/office:text', NS)
        self.controls = {
            el.get(q('form:id')): el.get(q('form:current-value'), '')
            for el in content.iter(q('form:textarea'))
        }
        self.images = []
        self.headings = []  # (level, id, text)
        self.anchors = {}   # heading element -> id
        for index, el in enumerate(self.body.iter(q('text:h'))):
            mark = el.find('.//text:bookmark-start', NS)
            if mark is None:
                mark = el.find('.//text:bookmark', NS)
            anchor = mark.get(q('text:name')) if mark is not None else 'h%d' % index
            self.anchors[el] = anchor
            # Some headings carry an explanation after a line break: list the title only.
            text = plain(el).strip().split('\n')[0].strip()
            if text:
                self.headings.append((int(el.get(q('text:outline-level'), '1')), anchor, text))

    def attr(self, el, key='text:style-name', extra='') -> str:
        classes = ' '.join(filter(None, (extra, self.styles.classes(el.get(q(key))))))
        return ' class="%s"' % classes if classes else ''

    def children(self, el) -> str:
        out = html.escape(el.text or '', quote=False)
        for child in el:
            out += self.node(child) + html.escape(child.tail or '', quote=False)
        return out

    def href(self, target: str) -> str:
        """LibreOffice's "#Heading text|outline" links become the heading's id."""
        if not (target.startswith('#') and target.endswith('|outline')):
            return target
        wanted = re.sub(r'^[\d.]+', '', target[1:-len('|outline')]).strip().lower()
        for _, anchor, text in self.headings:
            if text.lower() == wanted:
                return '#' + anchor
        raise ValueError('no heading for link %r' % target)

    def node(self, el) -> str:
        tag = el.tag
        if tag in SKIP:
            return ''
        if tag == q('text:p'):
            block = el.find('.//draw:frame', NS) is not None \
                or el.find('.//draw:control', NS) is not None
            inner = self.children(el)
            if block:
                return '<div%s>%s</div>\n' % (self.attr(el, extra='p'), inner)
            return '<p%s>%s</p>\n' % (self.attr(el), inner)
        if tag == q('text:h'):
            level = min(int(el.get(q('text:outline-level'), '1')), 6)
            # The heading carries the id, so its own bookmark must not repeat it.
            anchor = self.anchors[el]
            inner = self.children(el).replace('<span id="%s"></span>' % anchor, '')
            return '<h%d id="%s"%s>%s</h%d>\n' % (level, anchor, self.attr(el), inner, level)
        if tag == q('text:span'):
            return '<span%s>%s</span>' % (self.attr(el), self.children(el))
        if tag == q('text:a'):
            return '<a href="%s">%s</a>' % (
                html.escape(self.href(el.get(q('xlink:href'), ''))), self.children(el))
        if tag == q('text:s'):
            return ' ' * int(el.get(q('text:c'), '1'))
        if tag == q('text:tab'):
            return '\t'
        if tag == q('text:line-break'):
            return '<br>'
        if tag in (q('text:bookmark'), q('text:bookmark-start')):
            return '<span id="%s"></span>' % html.escape(el.get(q('text:name'), ''))
        if tag == q('text:list'):
            name = 'ol' if el.get(q('text:style-name')) in self.styles.ordered_lists else 'ul'
            return '<%s>%s</%s>\n' % (name, self.children(el), name)
        if tag in (q('text:list-item'), q('text:list-header')):
            return '<li>%s</li>' % self.children(el)
        if tag == q('table:table'):
            return self.table(el)
        if tag == q('draw:frame'):
            return self.frame(el)
        if tag == q('draw:control'):
            return '<pre>%s</pre>' % html.escape(
                self.controls[el.get(q('draw:control'))], quote=False)
        return self.children(el)

    def table(self, el) -> str:
        columns = []
        for column in el.iter(q('table:table-column')):
            style = self.styles.styles.get(column.get(q('table:style-name')))
            width = 0.0
            if style is not None:
                for props in style:
                    found = re.match(r'[\d.]+', props.get(q('style:column-width'), ''))
                    if found:
                        width = float(found.group())
            columns += [width] * int(column.get(q('table:number-columns-repeated'), '1'))
        total = sum(columns)
        out = '<table%s>' % self.attr(el, 'table:style-name')
        if total:
            out += '<colgroup>%s</colgroup>' % ''.join(
                '<col style="width:%.1f%%">' % (100 * w / total) for w in columns)
        for child in el:
            if child.tag == q('table:table-header-rows'):
                out += '<thead>%s</thead>' % ''.join(self.row(r) for r in child)
            elif child.tag == q('table:table-row'):
                out += self.row(child)
        return out + '</table>\n'

    def row(self, row) -> str:
        out = '<tr>'
        for cell in row:
            if cell.tag != q('table:table-cell'):
                continue  # covered cells are part of a span
            span = ''
            for key, name in (('table:number-columns-spanned', 'colspan'),
                              ('table:number-rows-spanned', 'rowspan')):
                if cell.get(q(key), '1') != '1':
                    span += ' %s="%s"' % (name, cell.get(q(key)))
            out += '<td%s%s>%s</td>' % (
                self.attr(cell, 'table:style-name'), span, self.children(cell))
        return out + '</tr>'

    def frame(self, el) -> str:
        box = el.find('draw:text-box', NS)
        if box is not None:
            return '<div class="box">%s</div>' % self.children(box)
        image = el.find('draw:image', NS)
        source = image.get(q('xlink:href'))
        if '://' not in source:
            self.images.append(source)
            source = 'img/' + os.path.basename(source)
        width = el.get(q('svg:width'))
        style = ' style="width:%s"' % width if width else ''
        return '<img src="%s" alt="%s" loading="lazy"%s>' % (
            html.escape(source), html.escape(el.get(q('draw:name'), '')), style)

    def page(self) -> str:
        main = self.children(self.body)
        nav = ''.join('<a class="l%d" href="#%s">%s</a>\n' % (level, anchor, html.escape(text))
                      for level, anchor, text in self.headings)
        return ('<!doctype html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n'
                '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
                '<title>DScript Documentation</title>\n<style>%s%s</style>\n</head>\n<body>\n'
                '<nav aria-label="Contents">\n<a href="%s">Download as ODT</a><hr>\n%s</nav>\n<main>\n%s</main>\n</body>\n</html>\n'
                % (PAGE_CSS, self.styles.css(), SRC.name, nav, main))


def convert(source: Path, out: Path) -> None:
    with zipfile.ZipFile(source) as package:
        converter = Converter(package)
        page = converter.page()
        out.mkdir(parents=True, exist_ok=True)
        (out / 'index.html').write_text(page, encoding='utf-8', newline='\n')
        for name in converter.images:
            (out / 'img').mkdir(exist_ok=True)
            (out / 'img' / os.path.basename(name)).write_bytes(package.read(name))
        (out / source.name).write_bytes(source.read_bytes())


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, default=ROOT / '_site')
    args = parser.parse_args()
    convert(SRC, args.out)
    print('wrote', args.out / 'index.html')
