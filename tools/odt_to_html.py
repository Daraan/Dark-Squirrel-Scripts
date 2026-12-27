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

# CSS has no dot-dash underline, so it is painted: 6px dash, gap, 2px dot, gap.
DOT_DASH = ('repeating-linear-gradient(90deg, currentColor 0 6px, transparent 6px 8px, '
            'currentColor 8px 10px, transparent 10px 12px)')

BLUE = ('#0000ff', '#0000cd')
HIDDEN = '#eeeeee'   # text the manual hides by painting it in its own background
NOTE = '#ff8c00'     # border colour of the Squirrel note boxes

# [ScriptName]On, {Delay}, D[Add/Remove] ...
TOKEN = re.compile(r'\w*(?:\[[^\[\]\n]{1,40}\]|\{[^{}\n]{1,40}\})(?:\w+|\[[^\[\]\n]{1,20}\])*')
# An italic run that looks like this is an example, not emphasis.
CODEISH = re.compile(r'[\[\]{}=_<>+&@$%^#/"\\]|\(\)|[a-z][A-Z]')
# Headings naming a script; a plural or alias the text uses for the same section.
NAME = re.compile(r'\b(?:(?!DScript\b)D[A-Z0-9]\w+|dfile|dblob|dCSV|LootSounds)\b')
ALIASES = {'DHandler': 'DScriptHandler', 'DDrunkPlayer': 'DDrunkPlayerTrap'}

ANCHOR = '\u2693'
ANCHOR_TIP = ('Anchor: this operator can use another object as its reference instead of the '
              'script object. Put that object between two % right behind the operator, '
              'e.g. &%[Player]%Contains.')
INLINE_TAG = re.compile(r'(<span id="[^"]*"></span>)|(<(?:span|a)\b[^>]*>)|(</(?:span|a)>)'
                        r'|(<code(?: class="blue")?>)|(</code>)|(<[^>]*>)|([^<]+)')


def merge_code(markup: str) -> str:
    """One code chip per run: move <code> outside the styled spans it was split by."""
    out, stack, code, chip = [], [], '', ''
    gap, gap_text = [], ''  # spaces after a chip, until we know whether it goes on
    boxes = []  # [outer spans, open divs] per text box we are inside

    def close():
        nonlocal chip, gap_text
        if chip:
            out.append('</code>')
            chip = ''
        out.extend(gap)
        gap.clear()
        gap_text = ''

    for match in INLINE_TAG.finditer(markup):
        mark, opening, closing, start, end, other, text = match.groups()
        if opening:
            stack.append(opening)
        elif closing:
            stack.pop()
        elif start:
            code = start
        elif end:
            code = ''
        elif other:
            close()
            # an image inside a link keeps it; the text pieces get theirs below
            links = [t for t in stack if t.startswith('<a')] if other.startswith('<img') else []
            out.append(''.join(links) + other + '</a>' * len(links))
            # a text box does not inherit the style of the run it is anchored in
            if other == '<div class="box">':
                boxes.append([stack[:], 0])
                stack.clear()
            elif boxes and other.startswith('<div'):
                boxes[-1][1] += 1
            elif boxes and other == '</div>':
                if boxes[-1][1]:
                    boxes[-1][1] -= 1
                else:
                    stack[:] = boxes.pop()[0]
        else:
            piece = mark or text
            ends = ''.join('</a>' if t.startswith('<a') else '</span>' for t in reversed(stack))
            wrapped = ''.join(stack) + piece + ends
            # one expression typed as several runs: only blanks lie between them
            if chip and not code and (mark and gap or text and not text.strip(' \t')):
                gap.append(wrapped)
                gap_text += text or ''
                continue
            if gap and code == chip and ('\t' not in gap_text or piece.startswith('=')):
                out.extend(gap)
                gap.clear()
                gap_text = ''
            elif gap:
                close()
            if code and not chip:
                chip = code
                out.append(chip)
            elif not code and not mark:
                close()
            out.append(wrapped)
    close()
    return ''.join(out)


CODE_LINES = re.compile(r'(?:<p class="[^"]*\bs-Preformatted_20_Text\b[^"]*">(?:(?!</p>).)*</p>(?:\s|<span class="[^"]*">\s*</span>)*)+', re.S)


def code_blocks(markup: str) -> str:
    """Neighbouring "Preformatted Text" paragraphs become one code block."""
    def block(match):
        # a paragraph without text is a blank line of the block
        lines = re.findall(r'<p [^>]*>((?:(?!</p>).)*)</p>', match[0], re.S)
        # the automatic style of the first line carries the indent under a parameter
        indent = ''.join(' ' + c for c in re.findall(r'\bs-P\d+\b', match[0].split('>', 1)[0]))
        text = '\n'.join(lines).replace('<br>', '\n')
        # the block is code already; only the blue of parameters has to survive
        text = re.sub(r'<code( class="blue")?>', r'<span\1>', text).replace('</code>', '</span>')
        return '<pre class="code%s">%s</pre>\n' % (indent, text)

    return CODE_LINES.sub(block, markup)


# Headings added inside a script's section (DBaseTrap): parameter lines and groups,
# listed under a short name and never auto-linked.
SUB = '__RefHeading___D81_dbt_'
# links to the Copies entry under DBaseTrap
STAR = '<a class="star" href="#__RefHeading___D81_dbt_copies" aria-label="No Copies support">'
PARAMETER = re.compile(
    r'<h([1-6]) id="([^"]+)"([^>]*)>(.*?)</h\1>'
    r'|<p class="([^"]*\bs-Parameter_20_Term\b[^"]*)"([^>]*)>(.*?)</p>'
    r'|<tr([^>]*)>(\s*<td[^>]*>)(.*?)</td>', re.S)


def blue_parameters(markup: str) -> str:
    """{Delay} or [ScriptName]Count is a parameter, so blue, even if typed as plain code."""
    def colour(match):
        plain = html.unescape(re.sub('<[^>]+>', '', match[1]))
        if re.match(r'\{(?:On|Off|ON)?[A-Z]?\w*\}|\[ScriptName\](?:\[On/Off\]|T)?\w', plain) and plain[1] != '}':
            return '<code class="blue">%s</code>' % match[1]
        return match[0]
    return re.sub(r'<code>(.*?)</code>', colour, markup, flags=re.S)


def permalinks(markup: str) -> str:
    """A permalink on every heading and parameter entry. An entry is a term line or the
    first cell of a parameter table; its id is script-parameter, e.g. drelaytrap-ton."""
    script, used = None, set()

    def link(ident):
        # the mark itself is CSS, so titles, search and the ODT text stay clean
        return '<a class="param-link" href="#%s" title="Permalink" aria-label="Permalink"></a>' % ident

    def entry(inner):
        text = html.unescape(re.sub(r'<[^>]+>', '', inner)).strip()
        onoff = '[On/Off]' in text
        text = re.sub(r'(?i)default:.*|\[(ScriptName|On/Off)\]', '', text, flags=re.S)
        name = re.search(r'[A-Za-z]\w*', text)[0]
        if name.startswith(script):
            name = name[len(script):] or 'value'
        base = ident = ('%s-%s' % (script, name)).lower()
        if ident in used and onoff:    # ...Name and ...[On/Off]Name are two parameters
            base = ident = ('%s-onoff-%s' % (script, name)).lower()
        number = 1
        while ident in used:
            number += 1
            ident = '%s-%d' % (base, number)
        used.add(ident)
        return ident

    def add(match):
        nonlocal script
        level, ident, attrs, title, classes, p_attrs, term, tr_attrs, td, cell = match.groups()
        if level:
            if level <= '2':
                found = NAME.search(re.sub(r'<[^>]+>', '', title))
                script = found[0] if found else None
            return '<h%s id="%s"%s>%s%s</h%s>' % (level, ident, attrs, title, link(ident), level)
        if classes is not None:
            if not script or 'class="blue"' not in term:
                return match[0]
            ident = entry(term)
            return '<p class="%s" id="%s"%s>%s%s</p>' % (classes, ident, p_attrs, term, link(ident))
        plain_cell = html.unescape(re.sub(r'<[^>]+>', '', cell)).strip()
        if not (script and 'class="blue"' in cell
                and re.fullmatch(r'(?s)(\{\w+\}|[A-Za-z]\w*)\s*(Default:.*)?', plain_cell)):
            return match[0]
        ident = entry(cell)
        head, end, tail = cell.rpartition('</p>')
        cell = head + link(ident) + end + tail if end else cell + link(ident)
        return '<tr id="%s"%s>%s%s</td>' % (ident, tr_attrs, td, cell)

    return PARAMETER.sub(add, markup)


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
/* Like inline code in markdown. Translucent, so underlines show through. */
code { font-family: ui-monospace, 'Liberation Mono', Consolas, monospace; font-size: .88em;
  background: rgba(129, 139, 152, .16); border-radius: 6px; padding: .1em .35em;
  box-decoration-break: clone; -webkit-box-decoration-break: clone; }
code.blue { background: rgba(9, 105, 218, .11); color: #0000ff; }
code span { font-size: inherit; font-family: inherit; }
/* Frames, over whatever the ODT cell style says. */
table, td table { width: 100% !important; margin: .4em 0; }
/* Keep the ODT column widths: long unspaced examples must wrap, not squeeze the neighbour. */
table { table-layout: fixed; }
td { overflow-wrap: anywhere; }
td { border: 1px solid #d0d7de !important; padding: .3em .6em !important; }
.anchor { position: relative; cursor: help; }
.anchor:hover::after, .anchor:focus::after { content: attr(data-tip); position: absolute;
  z-index: 2; left: 0; top: 1.6em; width: max-content; max-width: min(24rem, 70vw);
  padding: .5em .7em; border-radius: 6px; background: #1f2328; color: #fff;
  font: normal 14px/1.4 sans-serif; white-space: normal; }
/* The * after a script name. Empty spans with CSS text, so titles and search stay "*". */
.star { position: relative; text-decoration: none; }
.star-tip { display: none; position: absolute; z-index: 2; left: 0; top: 1.6em; width: max-content;
  padding: .5em .7em; border-radius: 6px; background: #1f2328; color: #fff;
  font: normal 14px/1.4 sans-serif; }
.star:hover .star-tip, .star:focus .star-tip { display: block; }
.star-tip::before { content: "No "; }
.star-tip span::before { content: "Copies"; font-family: monospace; }
.star-tip::after { content: " support"; }
h4.term { font: inherit; }
.param-link { margin-left: .4em; color: #999; text-decoration: none; opacity: 0; }
.param-link::after { content: "\\00b6"; }
.param-link:hover { color: #0969da; }
*:hover > .param-link, tr:hover .param-link, :target .param-link, .param-link:focus { opacity: 1; }
@media (hover: none) { .param-link { opacity: .6; } }
a.ref { color: inherit; text-decoration: none; background: rgba(40, 110, 230, .09); }
a.ref code { background: none; }
a.ref:hover, a.ref:focus { background: #dbe8ff; }
details.comment { display: inline-block; vertical-align: top; max-width: 100%; margin: .1em 0;
  padding: 0 .4em; background: #f3f3f3; border-radius: 3px; }
.frame { border: 1px solid #000; margin: .5em 0; }
.frame > p, .frame > div { border: 0 !important; margin-top: 0; margin-bottom: 0; }
pre.code { white-space: pre-wrap; background: rgba(130, 140, 150, .12); padding: .5em .7em;
  margin-top: .5em; margin-bottom: .5em; margin-right: 0; }
pre.code, pre.code span { font-family: 'Liberation Mono', monospace; font-size: 11pt; }
pre.code .blue { color: #0000ff; }
pre, pre.code { tab-size: 4; }
pre.code { font-weight: normal; }   /* a snippet may sit inside a heading */
/* lists and code blocks under a parameter description keep its indent */
.s-Parameter_20_Description + ul, .s-Parameter_20_Description + pre.code { margin-left: 2cm; }
li > p.s-Parameter_20_Description { margin-left: 0; }
details.note { margin: .5em 0; border: 1px solid #ff8c00; border-radius: 3px; padding: .25em .5em; }
details.note > p, details.note > div.p { border: 0; margin-left: 0; }
summary { cursor: pointer; font-family: sans-serif; font-size: .8em; color: #555; }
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
        self.kept = set()  # styles whose underline moves to their children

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

    def lines(self, name) -> tuple:
        """(underline, strike-through) in effect for a style, parents included."""
        found = [None, None]
        for item in self.chain(name):
            for props in self.styles[item]:
                for i, key in enumerate(('underline', 'line-through')):
                    found[i] = props.get(q('style:text-%s-style' % key), found[i])
        return tuple(found)

    def declarations(self, style, inherited=(None, None)) -> dict:
        css = {}
        decoration = []
        switches = False  # does this style set underline or strike-through at all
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
                css['background-image'] = 'none'
            # long-dash marks the same thing in the manual: ResetCount and friends.
            if underline in ('dot-dash', 'long-dash'):
                css['background-image'] = DOT_DASH
                css['background-repeat'] = 'repeat-x'
                css['background-position'] = 'left bottom'
                css['background-size'] = '12px 1px'
                css['padding-bottom'] = '1px'
            elif underline not in (None, 'none'):
                # Solid, dotted and dashed underlines mean different things in the manual.
                css['text-decoration-style'] = UNDERLINE.get(underline, 'solid')
                if props.get(q('style:text-underline-width')) == 'bold':
                    css['text-decoration-thickness'] = '2px'
            if underline == 'none':
                css['background-image'] = 'none'
            if underline or strike:
                # One CSS property holds both lines, so keep what the parent style has.
                switches = True
                under, struck = underline or inherited[0], strike or inherited[1]
                decoration = ['underline'] if under not in (None, 'none', 'dot-dash', 'long-dash') else []
                if struck not in (None, 'none'):
                    decoration.append('line-through')
            position = props.get(q('style:text-position'), '')
            if position.startswith(('super', 'sub')):
                css['vertical-align'] = position.split()[0]
                css['font-size'] = 'smaller'
            if props.get(q('style:vertical-align')) in ('top', 'middle', 'bottom'):
                css['vertical-align'] = props.get(q('style:vertical-align'))
            width = props.get(q('style:width'))
            if width and props.tag == q('style:table-properties'):
                css['width'] = width
        if css.get('color') == HIDDEN:
            css.pop('color')
            css.pop('background-color', None)
        if switches:
            # Longhand only: the shorthand would reset the style to solid.
            css['text-decoration-line'] = ' '.join(decoration) or 'none'
        return css

    def chain(self, name):
        seen = []
        while name in self.styles and name not in seen:
            seen.append(name)
            name = self.styles[name].get(q('style:parent-style-name'))
        return seen[::-1]

    def look(self, name) -> dict:
        """What the converter needs to know about a style's meaning."""
        found = {}
        for item in self.chain(name):
            if not re.match(r'(?:[TP]|MT)\d+$', item):
                found['named'] = item
            for props in self.styles[item]:
                for key in ('fo:color', 'fo:font-style', 'fo:border', 'style:font-name'):
                    if props.get(q(key)) is not None:
                        found[key.split(':')[1]] = props.get(q(key))
        return found

    def margin_left(self, name) -> str:
        value = ''
        for item in self.chain(name):
            for props in self.styles[item]:
                value = props.get(q('fo:margin-left'), value)
        return value

    def css(self) -> str:
        rules = []
        for family, selector in (('paragraph', 'body'), ('table-cell', 'td')):
            if family in self.defaults:
                rules.append((selector, self.declarations(self.defaults[family])))
        # Shallow before deep, so a child overrides its parent.
        for name in sorted(self.used, key=lambda n: self.used[n]):
            parent = self.styles[name].get(q('style:parent-style-name'))
            rules.append(('.' + self.cls(name),
                          self.declarations(self.styles[name], self.lines(parent))))
        for name in sorted(self.kept):
            look = self.declarations(self.styles[name], self.lines(name))
            rules.append(('.keep-' + self.cls(name), {
                k: v for k, v in look.items()
                if k.startswith(('text-decoration', 'background-'))}))
        rules.append(('.no-underline', {'background-image': 'none', 'text-decoration-line': 'none'}))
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
        self.marks = self.underline_marks()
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
            # Sentences styled as headings are prose, not contents entries.
            if anchor.startswith(SUB):
                text = re.sub(r'\[[^\]]*\]|default:.*|\*| [-\u2013] .*', '', text).strip()
            if text and not text.endswith('.'):
                self.headings.append((int(el.get(q('text:outline-level'), '1')), anchor, text))

        self.refs = {}
        phrases = []
        for level, anchor, text in self.headings:
            if anchor.startswith(SUB):
                continue
            if level == 1 and NAME.search(text) is None and 'Documentation' in text:
                continue
            title = text.split('(')[0]
            for name in NAME.findall(title):
                self.refs.setdefault(name, anchor)
            if level > 1 and ' ' in title.strip() and len(title) <= 40 and not NAME.search(title):
                self.refs.setdefault(title.strip(), anchor)
                phrases.append(title.strip())
        for alias, name in ALIASES.items():
            if name in self.refs:
                self.refs[alias] = self.refs[name]
        self.ref = re.compile('|'.join(
            [re.escape(p) for p in phrases] + [NAME.pattern]))
        self.context = [{}]      # looks of the open styled elements
        self.tokens = {}         # (element, 'text'|'tail') -> [(start, end)] of [..] / {..}
        self.section = None      # anchor of the heading we are under
        self.heading = False
        self.raw = 0             # inside a heading, link or code box: leave text alone
        self.body_paragraphs = set(self.body)

    def find_tokens(self, paragraph) -> None:
        """Brackets may span several styled runs, so match on the paragraph's whole text."""
        pieces = []

        def walk(el):
            if el.tag in SKIP or el.tag in (q('draw:frame'), q('draw:control')):
                return
            pieces.append(((el, 'text'), el.text or ''))
            if el.tag in (q('text:line-break'), q('text:tab'), q('text:s')):
                pieces.append(((el, 'break'), '\n'))
            for child in el:
                walk(child)
                pieces.append(((child, 'tail'), child.tail or ''))

        walk(paragraph)
        spans = [m.span() for m in TOKEN.finditer(''.join(t for _, t in pieces))]
        offset = 0
        for key, text in pieces:
            end = offset + len(text)
            self.tokens[key] = [(max(a, offset) - offset, min(b, end) - offset)
                                for a, b in spans if a < end and b > offset]
            offset = end

    def look_now(self) -> dict:
        look = {}
        for item in self.context:
            look.update(item)
        return look

    def is_code(self, text: str) -> bool:
        look = self.look_now()
        named = look.get('named')
        if named in ('Variable', 'Teletype', 'Example') or 'Mono' in look.get('font-name', ''):
            return True
        if look.get('color') in BLUE:
            return True
        if look.get('font-style') != 'italic' or named in ('Emphasis', 'Citation'):
            return False
        return look.get('color') in ('#db933c', '#ff8c00') or bool(CODEISH.search(text))

    def link(self, text: str) -> str:
        out, last = '', 0
        for match in self.ref.finditer(text):
            anchor = self.refs.get(match.group())
            if not anchor or anchor == self.section:
                continue
            out += html.escape(text[last:match.start()], quote=False)
            out += '<a class="ref" href="#%s">%s</a>' % (
                html.escape(anchor), html.escape(match.group(), quote=False))
            last = match.end()
        return out + html.escape(text[last:], quote=False)

    def text(self, el, which: str) -> str:
        text = el.text if which == 'text' else el.tail
        if not text:
            return ''
        if self.raw:
            return html.escape(text, quote=False)
        if self.heading:
            return self.link(text)
        if self.is_code(text):
            runs = [(0, len(text), True)]
        else:
            runs, last = [], 0
            for start, end in self.tokens.get((el, which), []):
                runs += [(last, start, False), (start, end, True)]
                last = end
            runs.append((last, len(text), False))
        out = ''
        for start, end, code in runs:
            part = text[start:end]
            if code and part.strip():
                core = part.strip()
                lead = part[:len(part) - len(part.lstrip())]
                blue = ' class="blue"' if self.look_now().get('color') in BLUE else ''
                out += lead + '<code%s>%s</code>' % (blue, self.link(core)) \
                    + part[len(lead) + len(core):]
            else:
                out += self.link(part)
        return out

    def underline_marks(self) -> dict:
        """Classes for text that switches off an underline around it.

        CSS cannot do that from inside, so the outer element drops the line and
        its other children draw it instead.
        """
        marks = {}
        for el in self.body.iter():
            if el.tag not in (q('text:p'), q('text:span')):
                continue
            outer = el.get(q('text:style-name'))
            if self.styles.lines(outer)[0] in (None, 'none'):
                continue
            inner = [(kid, self.styles.lines(kid.get(q('text:style-name')))[0]) for kid in el]
            if all(under != 'none' for _, under in inner):
                continue
            # shortcut: text directly in the outer element loses its line too; the
            # manual has none, wrap it in a span if it ever does.
            marks.setdefault(el, []).append('no-underline')
            for kid, under in inner:
                if under is None and kid.tag == q('text:span'):
                    marks.setdefault(kid, []).append('keep-' + self.styles.cls(outer))
                    self.styles.kept.add(outer)
        return marks

    def attr(self, el, key='text:style-name', extra='') -> str:
        classes = ' '.join(filter(None, (extra, self.styles.classes(el.get(q(key))),
                                         *self.marks.get(el, ()))))
        return ' class="%s"' % classes if classes else ''

    def children(self, el) -> str:
        if el is self.body:
            return self.blocks(el)
        out = self.text(el, 'text')
        for child in el:
            out += self.node(child) + self.text(child, 'tail')
        return out

    def blocks(self, body) -> str:
        """Top level: consecutive bordered paragraphs share one box, orange ones a note."""
        out, note, frame = '', [], []

        def flush():
            nonlocal out
            if note:
                first = re.sub(r'^(Squirrel Note|Tip):\s*', '', ' '.join(plain(note[0][0]).split()))
                indent = self.styles.margin_left(note[0][0].get(q('text:style-name')))
                out += ('<details class="note"%s><summary>Squirrel note: %s</summary>\n%s</details>\n'
                        % (' style="margin-left:%s"' % indent if indent else '',
                           html.escape(first[:60] + ('…' if len(first) > 60 else ''), quote=False),
                           ''.join(markup for _, markup in note)))
                note.clear()

        def close():
            nonlocal out
            if len(frame) > 1:  # ODF draws one frame around the run, CSS one per paragraph
                out += '<div class="frame">\n%s</div>\n' % ''.join(frame)
            else:
                out += ''.join(frame)
            frame.clear()

        for child in body:
            markup = self.node(child)
            style = child.get(q('text:style-name'))
            border = self.styles.look(style).get('border', 'none') if child.tag == q('text:p') else 'none'
            if NOTE in border:
                close()
                note.append((child, markup))
                continue
            flush()
            if border == 'none':
                close()
                out += markup
            else:
                frame.append(markup)
        flush()
        close()
        return out

    def is_hidden(self, el) -> bool:
        return self.styles.look(el.get(q('text:style-name'))).get('color') == HIDDEN

    def paragraph_content(self, el) -> tuple[str, bool]:
        """Inner HTML, with hidden comments folded away."""
        def fold(markup):
            return '<details class="comment"><summary>Comment</summary>%s</details>' % markup

        if self.is_hidden(el):
            inner = self.children(el)
            return (fold(inner), True) if inner else ('', False)
        out, run, folded = self.text(el, 'text'), '', False
        for child in el:
            markup, tail = self.node(child), self.text(child, 'tail')
            if child.tag == q('text:span') and self.is_hidden(child) \
                    or run and child.tag in (q('text:s'), q('text:line-break')):
                run += markup
                if (child.tail or '').strip():
                    out, run, folded = out + fold(run) + tail, '', True
                else:
                    run += tail
                continue
            if run:
                out, run, folded = out + fold(run), '', True
            out += markup + tail
        if run:
            out, folded = out + fold(run), True
        return out, folded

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
        style = el.get(q('text:style-name'))
        self.context.append(self.styles.look(style) if style else {})
        try:
            return self.element(el)
        finally:
            self.context.pop()

    def element(self, el) -> str:
        tag = el.tag
        if tag in SKIP:
            return ''
        if tag == q('text:p'):
            block = el.find('.//draw:frame', NS) is not None \
                or el.find('.//draw:control', NS) is not None
            self.find_tokens(el)
            inner, folded = self.paragraph_content(el)
            if block or folded:
                return '<div%s>%s</div>\n' % (self.attr(el, extra='p'), inner)
            return '<p%s>%s</p>\n' % (self.attr(el), inner)
        if tag == q('text:h'):
            level = min(int(el.get(q('text:outline-level'), '1')), 6)
            # The heading carries the id, so its own bookmark must not repeat it.
            anchor = self.anchors[el]
            if anchor.startswith(SUB):
                # a parameter line that is also a heading: formatted like a paragraph
                self.find_tokens(el)
                inner = self.children(el).replace('<span id="%s"></span>' % anchor, '')
                return '<h%d id="%s"%s>%s</h%d>\n' % (
                    level, anchor, self.attr(el, extra='term' if level == 4 else ''), inner, level)
            self.section = anchor
            self.heading = True
            inner = self.children(el)
            self.heading = False
            ident = html.escape(anchor)
            inner = inner.replace('<span id="%s"></span>' % ident, '')
            # A * after a script name means it has no Copies support (see DBaseTrap).
            inner = re.sub(r'\*(?![^<>]*>)', STAR + '*</a>', inner)
            return '<h%d id="%s"%s>%s</h%d>\n' % (level, ident, self.attr(el), inner, level)
        if tag == q('text:span'):
            return '<span%s>%s</span>' % (self.attr(el), self.children(el))
        if tag == q('text:a'):
            self.raw += 1
            inner = self.children(el)
            self.raw -= 1
            return '<a href="%s">%s</a>' % (
                html.escape(self.href(el.get(q('xlink:href'), ''))), inner)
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
            return '<pre class="code">%s</pre>' % html.escape(
                self.controls[el.get(q('draw:control'))], quote=False)
        return self.children(el)

    def table(self, el) -> str:
        columns = []
        groups = (q('table:table-columns'), q('table:table-header-columns'))
        own = [c for child in el for c in (child if child.tag in groups else [child])
               if c.tag == q('table:table-column')]
        for column in own:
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
            self.raw += 1
            inner = self.children(box)
            self.raw -= 1
            return '<div class="box">%s</div>' % inner
        image = el.find('draw:image', NS)
        if image is None:
            raise ValueError('frame %r is neither a text box nor an image' % el.get(q('draw:name')))
        source = image.get(q('xlink:href'))
        if '://' not in source:
            self.images.append(source)
            source = 'img/' + os.path.basename(source)
        width = el.get(q('svg:width'))
        style = ' style="width:%s"' % width if width else ''
        return '<img src="%s" alt="%s" loading="lazy"%s>' % (
            html.escape(source), html.escape(el.get(q('draw:name'), '')), style)

    def page(self) -> str:
        main = code_blocks(merge_code(self.children(self.body))).replace(ANCHOR, (
            '<span class="anchor" tabindex="0" data-tip="%s">%s</span>'
            % (html.escape(ANCHOR_TIP), ANCHOR)))
        # added after merge_code, which drops tags without text
        main = main.replace(STAR + '*</a>', STAR + '*<span class="star-tip" aria-hidden="true">'
                            '<span></span></span></a>')
        main = permalinks(blue_parameters(main))
        nav = ''.join('<a class="l%d" href="#%s">%s</a>\n' % (level, html.escape(anchor), html.escape(text))
                      for level, anchor, text in self.headings)
        return ('<!doctype html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n'
                '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
                '<title>DScript Documentation</title>\n<style>%s%s</style>\n</head>\n<body>\n'
                '<nav aria-label="Contents">\n<a href="%s">Download as ODT</a><hr>\n%s</nav>\n<main>\n%s</main>\n</body>\n</html>\n'
                % (PAGE_CSS, self.styles.css(),
                   html.escape(os.path.basename(self.package.filename)), nav, main))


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
