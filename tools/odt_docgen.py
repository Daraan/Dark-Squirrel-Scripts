#!/usr/bin/env python3
"""Build DScript0.81.odt from DScript0.71.odt. This script is the only source of the 0.81 manual:
edit the text here and regenerate; never edit the .odt by hand.

The 0.71 manual is the last hand-written revision. Rather than re-typesetting it, this script
applies a change set to the body of ``content.xml``, in this order:

1. ``REPLACEMENTS`` - literal corrections to the 0.71 markup;
2. ``BODY_EDITS`` / ``TOC_EDITS`` - ranges of top-level 0.71 blocks, each replaced by what a
   ``sec_*`` / ``toc_*`` function returns;
3. ``FINAL_REPLACEMENTS`` - additions inside 0.71 text that step 2 keeps;
4. ``AUTO_STYLES`` (content.xml) and ``NAMED_STYLES`` (styles.xml) - the styles the new text uses.

Every step asserts what it changes (match count, or a hash of the replaced blocks), so a silent
no-op or misplaced edit is impossible. All other parts of the package are copied unchanged, and
``mimetype`` keeps its required stored-first position.

Writing text: ``p()`` / ``term()`` / ``desc()`` / ``h()`` / ``table()`` take the mini-markup below.
``x()`` is verbatim ODF for what the mini-markup cannot express. ``patch(i, ...)`` is 0.71 block
``i`` with small literal changes.

A new ``REPLACEMENTS`` entry inside a block that ``BODY_EDITS`` covers breaks its hash (and patch
offsets): change such text in its ``sec_*`` function, or add it to ``FINAL_REPLACEMENTS``.

Usage:
    python3 tools/odt_docgen.py            # writes DOC/squirrel_script/DScript0.81.odt
    python3 tools/odt_docgen.py --check    # dry run, reports the change set only
"""

from __future__ import annotations

import argparse
import hashlib
import os
import re
import shutil
import sys
import zipfile

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(HERE, 'DOC', 'squirrel_script', 'DScript0.71.odt')
DST = os.path.join(HERE, 'DOC', 'squirrel_script', 'DScript0.81.odt')

# --------------------------------------------------------------------------------------
# ODF helpers
# --------------------------------------------------------------------------------------

BODY = 'Text_20_body'

# Inline mini-markup used by the section text below.
#   `x`    design-note parameter name  -> character style "Parameter"
#   ~x~    game message name           -> character style "Message"
#   |x|    literal value / file / code -> character style "Example"
#   ''x''  emphasis                    -> character style "Emphasis"
INLINE = [('`', 'Parameter'), ('~', 'Message'), ('|', 'Example')]


def esc(text: str) -> str:
    return (text.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')
                .replace('"', '&quot;'))


def _inline(text: str) -> str:
    """Expand the mini-markup, newlines and tabs into ODF inline elements."""
    out = re.sub(r"''(.+?)''", '\x00Emphasis\x01\\1\x02', text, flags=re.S)
    for mark, style in INLINE:
        pattern = re.escape(mark) + r'([^' + re.escape(mark) + r']+)' + re.escape(mark)
        out = re.sub(pattern, lambda m, s=style: '\x00%s\x01%s\x02' % (s, m.group(1)), out)
    out = esc(out)
    out = re.sub(r'\x00([A-Za-z_0-9]+)\x01(.*?)\x02',
                 r'<text:span text:style-name="\1">\2</text:span>', out, flags=re.S)
    return out.replace('\n', '<text:line-break/>').replace('\t', '<text:tab/>')


def p(text: str = '', style: str = BODY) -> str:
    """A body paragraph."""
    if not text:
        return '<text:p text:style-name="%s"/>' % style
    return '<text:p text:style-name="%s">%s</text:p>' % (style, _inline(text))


def h(text: str, level: int, bookmark: str) -> str:
    """A heading the table of contents can link to."""
    return ('<text:h text:style-name="Heading_20_%d" text:outline-level="%d">'
            '<text:bookmark-start text:name="%s"/>%s'
            '<text:bookmark-end text:name="%s"/></text:h>'
            % (level, level, bookmark, _inline(text), bookmark))


def term(text: str) -> str:
    """The first line of a parameter entry: its name (and default)."""
    return p(text, 'Parameter_20_Term')


def desc(text: str) -> str:
    """The indented description under a term()."""
    return p(text, 'Parameter_20_Description')


def table(n: int, header: list, *rows: list) -> str:
    """Table number ``n`` with a header row; its DSTable<n> styles are in AUTO_STYLES."""
    def row(cells, style):
        return '<table:table-row>%s</table:table-row>' % ''.join(
            '<table:table-cell table:style-name="DSTable%d.A1" office:value-type="string">%s'
            '</table:table-cell>' % (n, p(c, style)) for c in cells)
    return ('<table:table table:name="DSTable%d" table:style-name="DSTable%d">' % (n, n)
            + ''.join('<table:table-column table:style-name="DSTable%d.%s"/>' % (n, c)
                      for c in 'ABCDEFG'[:len(header)])
            + '<table:table-header-rows>%s</table:table-header-rows>'
            % row(header, 'Table_20_Heading')
            + ''.join(row(r, 'Table_20_Contents') for r in rows) + '</table:table>')


def x(xml: str) -> str:
    """Verbatim ODF."""
    return xml


_SOURCE_BLOCKS: list = []    # top-level blocks of the corrected 0.71 body, set by apply_edits


def patch(index: int, changes: list) -> str:
    """0.71 body block ``index`` with ``(offset, old, new)`` literal changes."""
    block = _SOURCE_BLOCKS[index]
    for offset, old, new in reversed(changes):
        if block[offset:offset + len(old)] != old:
            raise ValueError('patch of block %d: %r not found at %d' % (index, old, offset))
        block = block[:offset] + new + block[offset + len(old):]
    return block


def toc_entry(text: str, bookmark: str, level: int = 2) -> str:
    style = 'P624' if level == 1 else 'P625'
    return ('<text:p text:style-name="%s"><text:a xlink:type="simple" xlink:href="#%s" '
            'text:style-name="Index_20_Link" text:visited-style-name="Index_20_Link">%s'
            '</text:a></text:p>' % (style, bookmark, esc(text)))


def bm(slug: str) -> str:
    """Bookmark name for a new heading, kept clear of LibreOffice's own Toc names."""
    return '__RefHeading___D81_%s' % slug


# --------------------------------------------------------------------------------------
# 1. Literal corrections. (old, new, expected match count)
#    The manual's text is split across styled spans, so these carry their markup.
# --------------------------------------------------------------------------------------

REPLACEMENTS = [
    # --- version stamps -------------------------------------------------------------
    ('<text:span text:style-name="T610">V 0.71</text:span>',
     '<text:span text:style-name="T610">V 0.81</text:span>', 1),
    ('>DScript Documentation V 0.71</text:a>',
     '>DScript Documentation V 0.81</text:a>', 1),
    ('<text:span text:style-name="T1116">6</text:span></text:span>'
     '<text:span text:style-name="Squirrel_20_Heading">'
     '<text:span text:style-name="T1117">9</text:span></text:span>',
     '<text:span text:style-name="T1116">8</text:span></text:span>'
     '<text:span text:style-name="Squirrel_20_Heading">'
     '<text:span text:style-name="T1117">1</text:span></text:span>', 1),
    ('>DScript 0.69 Squirrel Features</text:a>',
     '>DScript 0.81 Squirrel Features</text:a>', 1),

    # --- installation: the real requirement is script API 11 ------------------------
    ('<text:span text:style-name="T761">NewDark 1.25 </text:span>',
     '<text:span text:style-name="T761">NewDark T2 v1.27 / SS2 v2.48 '
     'or newer (GetAPIVersion() &gt;= 11) </text:span>', 1),

    # --- installation: 0.81 is a file set, not a single DScript.nut -----------------
    ('<text:span text:style-name="T763">DScript.nut</text:span></text:a>',
     '<text:span text:style-name="T763">the DScript .nut files</text:span></text:a>', 1),
    ('2. Extract the contents of the .zip directly into your main folder or the '
     'DScript.nut into your sq_scripts folder.',
     '2. Extract the contents of the .zip directly into your main folder, or the '
     'individual .nut files into your sq_scripts folder — see “Which files to install” '
     'below.', 1),

    # --- the parameter is Copies; Instances is the old internal name ----------------
    ('<text:span text:style-name="T1081">{Instances}= 1</text:span>',
     '<text:span text:style-name="T1081">{Copies}= 1</text:span>', 1),
    ('<text:span text:style-name="T30">{Instances} = </text:span>',
     '<text:span text:style-name="T30">{Copies} = </text:span>', 1),
    ('<text:span text:style-name="T1209">RepeatForInstances( </text:span>',
     '<text:span text:style-name="T1209">RepeatForCopies( </text:span>', 1),

    # --- Copies is no longer capped at 9 --------------------------------------------
    ('<text:span text:style-name="T690">9</text:span>'
     '<text:span text:style-name="T1068">. Then you can use',
     '<text:span text:style-name="T690">9 (any number as of 0.81)</text:span>'
     '<text:span text:style-name="T1068">. Then you can use', 1),
    ('<text:span text:style-name="T1054">Theoretically values above </text:span>'
     '<text:span text:style-name="T1055">9</text:span>'
     '<text:span text:style-name="T1054"> are possible, </text:span>'
     '<text:span text:style-name="T1055">the suffixes would be the ASCII characters '
     'following ‘9’=57 ‘:’=58..</text:span>',
     '<text:span text:style-name="T1054">Values above 9 work as of 0.81: the whole '
     'numeric suffix is parsed, so </text:span>'
     '<text:span text:style-name="T1055">{Copies}=12</text:span>'
     '<text:span text:style-name="T1054"> gives you the parameter sets </text:span>'
     '<text:span text:style-name="T1055">[ScriptName]10, 11 and 12</text:span>'
     '<text:span text:style-name="T1054">. A non-numeric suffix aborts the copy pass '
     'instead of corrupting the script name.</text:span>', 1),

    # --- > operator begin,end form: plain numbers, a literal # throws (T-214) ----------
    ('<text:span text:style-name="T985">&gt;&gt;#skip,#end </text:span>',
     '<text:span text:style-name="T985">&gt;&gt;skip,end </text:span>', 1),
    ('<text:span text:style-name="T485"> when the line ends. Use an end value of 0 to read '
     'everything until the line ends.</text:span>',
     '<text:span text:style-name="T485"> when the line ends. Use an end value of 0 to read '
     'everything until the line ends. Write plain numbers without # — '
     '&gt;Path&gt;File&gt;Keyname&gt;&gt;3,0 — a # there is an error.</text:span>', 1),

    # --- _ operator: which underscores delimit an operand (T-181) ---------------------
    ('<text:span text:style-name="T1188"> (_Expression_)</text:span></text:p>',
     '<text:span text:style-name="T1188"> (_Expression_)</text:span></text:p>'
     '<text:p text:style-name="P246">' + esc(
         '0.81: an _ opens an enclosed operand only when a DScript operator character '
         'follows it ($ [ ] @ & * + > < / ^ ? { } # § or ->). The operand ends at the next _ '
         'that is not followed by a letter or digit, so _$goal_state_0_ works. A _ at the very '
         'start or end, and one that touches a parenthesis (_( )_ (_ _)), are dropped, so (_5_) '
         'is 5. Text inside "…" strings is left alone. Every other underscore is kept: '
         'identifiers and QVar names such as goal_state_0 are written as they are. One limit: a '
         'name ending in _ directly before an operator character (x_<3, {a=x_}) opens an '
         'operand; put a space after the _. (Before 0.81 every _ was removed.)') + '</text:p>', 1),

    # --- DSpyIgnore: five presets, code default 22, EndScript in preset 2 (T-261) -----
    ('combinations of these four presets', 'combinations of these five presets', 1),
    ('the default is </text:span><text:span text:style-name="Parameter_20_Default">6</text:span>.',
     'the default is </text:span><text:span text:style-name="Parameter_20_Default">22</text:span>.', 1),
    ('>Using +2+4 is also an alternative.<',
     '>That is 2+4+16, so Timer is shown by default. Using +2+4+16 is also an alternative.<', 1),
    # P439 is the visible table; the same list also sits in a tracked deletion (P579)
    ('"P439">&quot;BeginScript&quot;, &quot;Sim&quot;', '"P439">&quot;BeginScript&quot;, &quot;EndScript&quot;, &quot;Sim&quot;', 1),
    ('<text:p text:style-name="P444"><text:span text:style-name="Parameter">16</text:span>',
     '<text:p text:style-name="P444"><text:span text:style-name="Parameter_20_Default">16</text:span>', 1),
]


# --------------------------------------------------------------------------------------
# 2. The new text, in document order
# --------------------------------------------------------------------------------------


def sec_form_examples() -> str:
    return ''.join([
        x('<office:forms form:automatic-focus="true" form:apply-design-mode="false">'
          '<form:form form:name="unnamed0" form:allow-deletes="false" '
          'form:allow-inserts="false" form:allow-updates="false" '
          'form:apply-filter="true" form:escape-processing="false" '
          'form:enctype="application/text" form:method="post" form:command-type="table" '
          'form:control-implementation="ooo:com.sun.star.form.component.Form" '
          'office:target-frame="" xlink:href="" xlink:type="simple"><form:properties>'
          '<form:property form:property-name="PropertyChangeNotificationEnabled" '
          'office:value-type="boolean" office:boolean-value="true"/></form:properties>'
          '<form:textarea form:name="PingBack" '
          'form:control-implementation="ooo:com.sun.star.form.component.TextField" '
          'xml:id="control1" form:id="control1" form:readonly="true" '
          'form:tab-stop="false" form:current-value="function OnDPingBack(){&#10;&#9;/* '
          'Used for ping backs on different levels &#10;&#9;&#9;- Sending a normal '
          'DPingBack message and the script will reply DPingingBack; with a Parameter on '
          'the target this message can be changed.&#10;&#9;&#9;- If message.data2 is set '
          'it will reply that value.&#10;&#9;&#9;- If message.data3 is set it will reply '
          'to a different obj.&#10;&#9;&#9;- If message.data is set uses the Reply() '
          '-&gt; SendMessage feature; use to get data set on another object / '
          'script.&#10;&#9;&#9;&#10;&#9;&#9;A DScript can not react to a DPingBack '
          'message.&#10;&#9;*/&#10;&#9;&#9;local bmsg = '
          'message()&#10;&#9;&#9;BlockMessage()&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;// '
          'Only one DScript should react.&#10;&#9;&#9;local replies = '
          'DGetParam(&quot;OnDPingBack&quot;, false, userparams(), kReturnArray)&#9;// '
          "Custom message? This is 'global' for objects. No + script.&#10;&#9;&#9;if "
          '(replies[0] == null)&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;// If OnPingBack '
          '= [null] it will stop here&#10;&#9;&#9;&#9;return '
          'Reply(false)&#10;&#9;&#9;&#9;&#10;&#9;&#9;// Custom reply&#10;&#9;&#9;if '
          '(bmsg.data){&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;// Use Reply() '
          '-&gt; SendMessage feature.&#10;&#9;&#9;&#9;local inter = '
          'DCheckString(bmsg.data)&#9;&#9;&#9;&#9;&#9;// Especially for the / operator '
          'this returns false&#10;&#9;&#9;&#9;if (!inter)&#10;&#9;&#9;&#9;&#9;return '
          'Reply(false)&#10;&#9;&#9;&#9;Reply(inter)&#10;&#9;&#9;} '
          '&#10;&#9;&#9;else&#10;&#9;&#9;&#9;ReplyWithObj(self)&#10;&#9;&#9;&#10;&#9;&#9;if '
          '(replies[0]){&#10;&#9;&#9;&#9;local targets = '
          'DGetParam(&quot;OnDPingBackTarget&quot;, bmsg.data3? bmsg.data3 : SourceObj, '
          'userparams(), kReturnArray)&#9;&#9;// If the data3 slot is used it will sent '
          'to the obj stored there, else the source.&#10;&#9;&#9;&#9;foreach (replywith '
          'in replies){&#10;&#9;&#9;&#9;&#9;if (replywith[0] == '
          "'\\\\'){&#10;&#9;&#9;&#9;&#9;&#9;Reply(false)&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;// "
          'When the Parameter starts with \\ the internal Reply is '
          'used&#10;&#9;&#9;&#9;&#9;&#9;foreach (obj in '
          'DCheckString(replywith)){&#10;&#9;&#9;&#9;&#9;&#9;&#9;if '
          '(::gSHARED_SET.find(obj) == '
          'null)&#10;&#9;&#9;&#9;&#9;&#9;&#9;&#9;::gSHARED_SET.append(obj)&#10;&#9;&#9;&#9;&#9;&#9;}&#10;&#9;&#9;&#9;&#9;} '
          'else {&#10;&#9;&#9;&#9;&#9;&#9;foreach (obj in '
          'targets)&#10;&#9;&#9;&#9;&#9;&#9;&#9;DRelayTrap.DSendMessage.call(this, obj, '
          'replywith)&#9;&#9;// Else a message will be '
          'sent&#10;&#9;&#9;&#9;&#9;}&#10;&#9;&#9;&#9;}&#10;&#9;&#9;} &#10;&#9;&#9;else '
          '&#10;&#9;&#9;{&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;// No reply '
          'parameter&#10;&#9;&#9;&#9;if '
          '(bmsg.data2){&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;// For the / operator: '
          'if the data2 slot is in use it reply the message in '
          'data2.&#10;&#9;&#9;&#9;&#9;SendMessage(bmsg.data3? bmsg.data3 : SourceObj, '
          'bmsg.data2)&#10;&#9;&#9;&#9;&#9;return&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;// '
          "Also the script can't react further to the DPingBack&#10;&#9;&#9;&#9;} else "
          '{&#10;&#9;&#9;&#9;&#9;SendMessage(bmsg.data3? bmsg.data3 : SourceObj, '
          '&quot;DPingingBack&quot;)&#9;// The default reply if nothing special was '
          'set.&#10;&#9;&#9;&#9;}&#10;&#9;&#9;}&#10;&#9;}" form:value="function '
          'OnDPingBack(){&#10;&#9;/* Used for ping backs on different levels '
          '&#10;&#9;&#9;- Sending a normal DPingBack message and the script will reply '
          'DPingingBack; with a Parameter on the target this message can be '
          'changed.&#10;&#9;&#9;- If message.data2 is set it will reply that '
          'value.&#10;&#9;&#9;- If message.data3 is set it will reply to a different '
          'obj.&#10;&#9;&#9;- If message.data is set uses the Reply() -&gt; SendMessage '
          'feature; use to get data set on another object / '
          'script.&#10;&#9;&#9;&#10;&#9;&#9;A DScript can not react to a DPingBack '
          'message.&#10;&#9;*/&#10;&#9;&#9;local bmsg = '
          'message()&#10;&#9;&#9;BlockMessage()&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;// '
          'Only one DScript should react.&#10;&#9;&#9;local replies = '
          'DGetParam(&quot;OnDPingBack&quot;, false, userparams(), kReturnArray)&#9;// '
          "Custom message? This is 'global' for objects. No + script.&#10;&#9;&#9;if "
          '(replies[0] == null)&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;// If OnPingBack '
          '= [null] it will stop here&#10;&#9;&#9;&#9;return '
          'Reply(false)&#10;&#9;&#9;&#9;&#10;&#9;&#9;// Custom reply&#10;&#9;&#9;if '
          '(bmsg.data){&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;// Use Reply() '
          '-&gt; SendMessage feature.&#10;&#9;&#9;&#9;local inter = '
          'DCheckString(bmsg.data)&#9;&#9;&#9;&#9;&#9;// Especially for the / operator '
          'this returns false&#10;&#9;&#9;&#9;if (!inter)&#10;&#9;&#9;&#9;&#9;return '
          'Reply(false)&#10;&#9;&#9;&#9;Reply(inter)&#10;&#9;&#9;} '
          '&#10;&#9;&#9;else&#10;&#9;&#9;&#9;ReplyWithObj(self)&#10;&#9;&#9;&#10;&#9;&#9;if '
          '(replies[0]){&#10;&#9;&#9;&#9;local targets = '
          'DGetParam(&quot;OnDPingBackTarget&quot;, bmsg.data3? bmsg.data3 : SourceObj, '
          'userparams(), kReturnArray)&#9;&#9;// If the data3 slot is used it will sent '
          'to the obj stored there, else the source.&#10;&#9;&#9;&#9;foreach (replywith '
          'in replies){&#10;&#9;&#9;&#9;&#9;if (replywith[0] == '
          "'\\\\'){&#10;&#9;&#9;&#9;&#9;&#9;Reply(false)&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;// "
          'When the Parameter starts with \\ the internal Reply is '
          'used&#10;&#9;&#9;&#9;&#9;&#9;foreach (obj in '
          'DCheckString(replywith)){&#10;&#9;&#9;&#9;&#9;&#9;&#9;if '
          '(::gSHARED_SET.find(obj) == '
          'null)&#10;&#9;&#9;&#9;&#9;&#9;&#9;&#9;::gSHARED_SET.append(obj)&#10;&#9;&#9;&#9;&#9;&#9;}&#10;&#9;&#9;&#9;&#9;} '
          'else {&#10;&#9;&#9;&#9;&#9;&#9;foreach (obj in '
          'targets)&#10;&#9;&#9;&#9;&#9;&#9;&#9;DRelayTrap.DSendMessage.call(this, obj, '
          'replywith)&#9;&#9;// Else a message will be '
          'sent&#10;&#9;&#9;&#9;&#9;}&#10;&#9;&#9;&#9;}&#10;&#9;&#9;} &#10;&#9;&#9;else '
          '&#10;&#9;&#9;{&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;// No reply '
          'parameter&#10;&#9;&#9;&#9;if '
          '(bmsg.data2){&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;// For the / operator: '
          'if the data2 slot is in use it reply the message in '
          'data2.&#10;&#9;&#9;&#9;&#9;SendMessage(bmsg.data3? bmsg.data3 : SourceObj, '
          'bmsg.data2)&#10;&#9;&#9;&#9;&#9;return&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;&#9;// '
          "Also the script can't react further to the DPingBack&#10;&#9;&#9;&#9;} else "
          '{&#10;&#9;&#9;&#9;&#9;SendMessage(bmsg.data3? bmsg.data3 : SourceObj, '
          '&quot;DPingingBack&quot;)&#9;// The default reply if nothing special was '
          'set.&#10;&#9;&#9;&#9;}&#10;&#9;&#9;}&#10;&#9;}" form:input-required="false" '
          'form:convert-empty-to-null="true"><form:properties><form:property '
          'form:property-name="ControlTypeinMSO" office:value-type="float" '
          'office:value="0"/><form:property form:property-name="DefaultControl" '
          'office:value-type="string" '
          'office:string-value="com.sun.star.form.control.TextField"/><form:property '
          'form:property-name="HScroll" office:value-type="boolean" '
          'office:boolean-value="true"/><form:property '
          'form:property-name="HideInactiveSelection" office:value-type="boolean" '
          'office:boolean-value="false"/><form:property form:property-name="MultiLine" '
          'office:value-type="boolean" office:boolean-value="true"/><form:property '
          'form:property-name="ObjIDinMSO" office:value-type="float" '
          'office:value="65535"/><form:property form:property-name="VScroll" '
          'office:value-type="boolean" office:boolean-value="true"/></form:properties>'
          '</form:textarea></form:form></office:forms>'),
        patch(1, [
            (8965, ' = </text:span>',
             '</text:span>, else '),
            (9030, '[me]',
             '&amp;ControlDevice'),
            (11145, ' = </text:span>',
             '</text:span>, else '),
            (11210, '[me]',
             '&amp;ControlDevice'),
        ]),
    ])


def sec_status_of_this_release() -> str:
    return ''.join([
        h('Status of this release', 3, bm('status')),
        p("DScript 0.81 is a ''pre-alpha'' rewrite. The monolithic |DScript.nut| of the "
          '0.4x line was split into layers (|DScript Core.nut|, |DScript General.nut|, '
          '|DScript SFX.nut|, |DScript Overlays.nut|, |DScript File&Blob.nut|, '
          '|DScript_ModdingTools.nut|), and large parts of it have never been run in a '
          'mission.'),
        p('Two static reviews of the framework confirmed 141 defects. The fixes for them '
          "are in this release but are ''not runtime-verified''. Before you build a "
          "mission on 0.81, read ''Known issues at 0.81'' in the Appendix — it lists "
          'what is known not to work and what to avoid.'),
        p('Where this manual and the code disagree, the code wins. The |.nut| files '
          'carry their own comments and are the authoritative reference.'),
    ])


def sec_newdark_squirrel_installation() -> str:
    return ''.join([
        x('<text:h text:style-name="Heading_20_4" '
          'text:outline-level="4">NewDark+Squirrel Installation</text:h>'),
        x('<text:p text:style-name="P322"><text:span text:style-name="T761">1. Be sure '
          'to have at least </text:span><text:a xlink:type="simple" '
          'xlink:href="http://www.ttlg.com/forums/showthread.php?t=147689" '
          'office:target-frame-name="_blank" xlink:show="new" '
          'text:style-name="Internet_20_link" '
          'text:visited-style-name="Visited_20_Internet_20_Link"><text:span '
          'text:style-name="T761">NewDark T2 v1.27 / SS2 v2.48 or newer (GetAPIVersion() '
          '&gt;= 11) </text:span></text:a><text:line-break/><text:span '
          'text:style-name="T761">2. Beside new_dark.zip and editor.zip inside the '
          'NewDark1.2</text:span><text:span text:style-name="T762">X</text:span>'
          '<text:span text:style-name="T761">.zip open contrib.zip and export '
          'squirrel.osm into your main </text:span><text:span text:style-name="T778">o'
          '</text:span><text:span text:style-name="T779">r script_path folder.'
          '</text:span><text:line-break/><text:span text:style-name="T761">3. If not '
          'present create a folder named </text:span><text:span '
          'text:style-name="T823">sq_scripts</text:span><text:span '
          'text:style-name="T761"> in your </text:span><text:span '
          'text:style-name="T763">main</text:span><text:span text:style-name="T761"> '
          'folder </text:span><text:span text:style-name="T762">or in any other valid '
          'mod_path.</text:span></text:p>'),
        x('<text:h text:style-name="Heading_20_4" text:outline-level="4">Script '
          'Installation</text:h>'),
        x('<text:p text:style-name="P322"><text:span text:style-name="T761">1. Download '
          '</text:span><text:a xlink:type="simple" '
          'xlink:href="https://www.ttlg.com/forums/showthread.php?t=147713" '
          'text:style-name="Internet_20_link" '
          'text:visited-style-name="Visited_20_Internet_20_Link"><text:span '
          'text:style-name="T763">the DScript .nut files</text:span></text:a><text:span '
          'text:style-name="T763"> </text:span><text:span text:style-name="T764">(GitHub '
          '– most recent</text:span><text:span text:style-name="T393">*</text:span>'
          '<text:span text:style-name="T764">) </text:span><text:span '
          'text:style-name="T763">(</text:span><text:a xlink:type="simple" '
          'xlink:href="https://www.ttlg.com/forums/showthread.php?t=147713" '
          'office:name="TTLG post" text:style-name="Internet_20_link" '
          'text:visited-style-name="Visited_20_Internet_20_Link"><text:span '
          'text:style-name="T763">Forum post at ttlg.com</text:span></text:a><text:span '
          'text:style-name="T763">)</text:span><text:span text:style-name="T405"> * '
          '</text:span><text:span text:style-name="T406">There might be even more recent '
          '– but not finally tested versions</text:span><text:span '
          'text:style-name="T407"> – </text:span><text:span text:style-name="T406">in '
          'other branches.</text:span><text:line-break/><text:span '
          'text:style-name="T761">2. Extract the contents of the .zip directly into your '
          'main folder, or the individual .nut files into your sq_scripts folder — see '
          '“Which files to install” below.</text:span><text:line-break/><text:span '
          'text:style-name="T761">3. In the editor script_load squirrel.</text:span>'
          '</text:p>'),
    ])


def sec_which_files_to_install() -> str:
    return ''.join([
        h('Which files to install', 3, bm('files')),
        x('<text:p text:style-name="Text_20_body">0.81 is no longer a single file. Drop '
          'these into <text:span text:style-name="Example">sq_scripts/</text:span> (the '
          'config files are explained under <text:a xlink:type="simple" '
          'xlink:href="#__RefHeading___D81_config">Configuration files</text:a>):'
          '</text:p>'),
        x('<table:table table:name="DSTable4" table:style-name="DSTable4">'
          '<table:table-column table:style-name="DSTable4.A"/><table:table-column '
          'table:style-name="DSTable4.B"/><table:table-header-rows><table:table-row>'
          '<table:table-cell table:style-name="DSTable4.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Heading">File</text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable4.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Heading">Contents</text:p>'
          '</table:table-cell></table:table-row></table:table-header-rows>'
          '<table:table-row><table:table-cell table:style-name="DSTable4.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="Example">DSConfigDefAutoTxt.nut</text:span>'
          '</text:p></table:table-cell><table:table-cell table:style-name="DSTable4.A1" '
          'office:value-type="string"><text:p '
          'text:style-name="Table_20_Contents">Texture-replacement tables for '
          'DAutoTxtRepl.</text:p></table:table-cell></table:table-row><table:table-row>'
          '<table:table-cell table:style-name="DSTable4.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:span '
          'text:style-name="Example">DSConfigDefault.nut</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable4.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">The '
          'main configuration file with the shipped defaults, see <text:a '
          'xlink:type="simple" xlink:href="#__RefHeading___D81_config">Configuration '
          'files</text:a>. <text:span text:style-name="Strong_20_Emphasis">Do not edit '
          'this file!</text:span></text:p></table:table-cell></table:table-row>'
          '<table:table-row><table:table-cell table:style-name="DSTable4.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="Example">DSConfigMyFM.nut</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable4.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">Your '
          'mission’s overrides. This is the file you edit.</text:p></table:table-cell>'
          '</table:table-row><table:table-row><table:table-cell '
          'table:style-name="DSTable4.A1" office:value-type="string"><text:p '
          'text:style-name="Table_20_Contents"><text:span '
          'text:style-name="Example">DScript Core.nut</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable4.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">The '
          'framework: DBasics, DBaseTrap, DRelayTrap, DTrigger, DScriptHandler, DHub and '
          'the QVar traps. <text:span text:style-name="Emphasis">Required.</text:span>'
          '</text:p></table:table-cell></table:table-row><table:table-row>'
          '<table:table-cell table:style-name="DSTable4.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:span '
          'text:style-name="Example">DScript File&amp;Blob.nut</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable4.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">The '
          '<text:span text:style-name="Example">dfile</text:span> / <text:span '
          'text:style-name="Example">dblob</text:span> / <text:span '
          'text:style-name="Example">dCSV</text:span> library behind the <text:span '
          'text:style-name="Parameter">&gt;</text:span> operator, plus the '
          'persistent-save scripts. Standalone. See: <text:a xlink:type="simple" '
          'xlink:href="#__RefHeading___D81_fileblob">File &amp; Blob Library</text:a>.'
          '</text:p></table:table-cell></table:table-row><table:table-row>'
          '<table:table-cell table:style-name="DSTable4.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:span '
          'text:style-name="Example">DScript General.nut</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable4.A1" '
          'office:value-type="string"><text:p '
          'text:style-name="Table_20_Contents">Gameplay traps and the undercover suite.'
          '</text:p></table:table-cell></table:table-row><table:table-row>'
          '<table:table-cell table:style-name="DSTable4.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:span '
          'text:style-name="Example">DScript Overlays.nut</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable4.A1" '
          'office:value-type="string"><text:p '
          'text:style-name="Table_20_Contents">Overlay handlers. Needed by the in-game '
          'log, the HUD scripts and every per-mid-frame update.</text:p>'
          '</table:table-cell></table:table-row><table:table-row><table:table-cell '
          'table:style-name="DSTable4.A1" office:value-type="string"><text:p '
          'text:style-name="Table_20_Contents"><text:span '
          'text:style-name="Example">DScript SFX.nut</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable4.A1" '
          'office:value-type="string"><text:p '
          'text:style-name="Table_20_Contents">Visual, inventory, HUD and teleport '
          'scripts.</text:p></table:table-cell></table:table-row><table:table-row>'
          '<table:table-cell table:style-name="DSTable4.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:span '
          'text:style-name="Example">DScript_ModdingTools.nut</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable4.A1" '
          'office:value-type="string"><text:p '
          'text:style-name="Table_20_Contents">Editor-only tools. Read the note under '
          '<text:a xlink:type="simple" '
          'xlink:href="#__RefHeading___Toc21233_2554033218">Editor Scripts</text:a> '
          'before shipping without it.</text:p></table:table-cell></table:table-row>'
          '<table:table-row><table:table-cell table:style-name="DSTable4.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="Example">DT2UndercoverWeapons.nut</text:span>'
          '</text:p></table:table-cell><table:table-cell table:style-name="DSTable4.A1" '
          'office:value-type="string"><text:p '
          'text:style-name="Table_20_Contents">Optional companion for DImUndercover on '
          'Thief 2.</text:p></table:table-cell></table:table-row></table:table>'),
        p("''Load order matters.'' |squirrel.osm| compiles every |.nut| in |sq_scripts/| "
          'in filename order and later definitions win. Your own file must sort '
          "''after'' |DScript Core.nut| for |extends DBaseTrap| to resolve."),
    ])


def sec_scriptname_is_the_name() -> str:
    return ''.join([
        patch(9, [
            (3978, 'text:tab/><',
             ''),
            (4200, '<text:tab/>',
             ' '),
            (4382, '><text:tab/',
             ''),
            (4866, 'Coded_20_Hard"><text:span text:style-name="T251">Name</text:span>',
             'T9001">Name'),
            (4971, 'Coded_20_Hard',
             'T947'),
            (7412, 'important ',
             ''),
        ]),
    ])


def sec_base_scripts() -> str:
    return ''.join([
        x('<text:h text:style-name="Heading_20_1" text:outline-level="1">'
          '<text:bookmark-start text:name="__RefHeading___DSgroup_base"/>Base Scripts'
          '<text:bookmark-end text:name="__RefHeading___DSgroup_base"/></text:h>'),
    ])


def sec_every_p_arameter_explained() -> str:
    return ''.join([
        patch(15, [
            (2045, 'text:tab/><',
             ''),
        ]),
    ])


def sec_trigger_messages() -> str:
    return ''.join([
        x('<text:h text:style-name="Heading_20_3" text:outline-level="3"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_g_messages"/>Trigger messages</text:h>'),
        x('<text:h text:style-name="P9154" text:outline-level="4"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_onoff"/><text:span '
          'text:style-name="T41">[ScriptName]On</text:span><text:span '
          'text:style-name="T37"> </text:span><text:span text:style-name="T332">and'
          '</text:span><text:span text:style-name="T38"> </text:span><text:span '
          'text:style-name="T40">[ScriptName]</text:span><text:span '
          'text:style-name="T41">Off</text:span></text:h>'),
        x('<text:p text:style-name="P9155"><text:span text:style-name="T219">Normally '
          'scripts react to </text:span><text:span text:style-name="T220">TurnOn'
          '</text:span><text:span text:style-name="T219"> and </text:span><text:span '
          'text:style-name="T220">TurnOff</text:span><text:span text:style-name="T219"> '
          'messages </text:span><text:span text:style-name="T267">to perform their On '
          'respectively their Off action.</text:span></text:p>'),
        x('<text:p text:style-name="P9100"><text:span text:style-name="T219">With '
          '</text:span><text:span text:style-name="T34">[ScriptName]On="YourMessage"'
          '</text:span><text:span text:style-name="T219"> you can define other messages '
          'this script will react to.<text:line-break/></text:span></text:p>'),
        patch(20, [
            (25, 'P557',
             'P9101'),
        ]),
        x('<text:p text:style-name="P9102"><text:span text:style-name="T254">Here the '
          'script </text:span><text:span text:style-name="T268">will</text:span>'
          '<text:span text:style-name="T254"> react to a TurnOn message as well as a '
          'FrobWorldEnd (release of the right mouse button)</text:span></text:p>'),
        patch(22, [
            (25, 'P547',
             'P9103'),
        ]),
        patch(23, [
            (25, 'P536',
             'P9104'),
        ]),
        patch(24, [
            (25, 'P536',
             'P9104'),
        ]),
        x('<text:h text:style-name="Heading_20_3" text:outline-level="3"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_g_limits"/>Activation limits</text:h>'),
        x('<text:h text:style-name="P9145" text:outline-level="4"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_count"/><text:span '
          'text:style-name="T63">[ScriptName]Count</text:span></text:h>'),
        patch(26, [
            (25, 'P541',
             'P9105'),
        ]),
        x('<text:h text:style-name="P9145" text:outline-level="4"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_capacitor"/><text:span '
          'text:style-name="T63">[ScriptName][On/Off]Capacitor</text:span></text:h>'),
        patch(28, [
            (25, 'P541',
             'P9105'),
        ]),
        x('<text:p text:style-name="P9106"><text:span text:style-name="T628">'
          '<text:line-break/></text:span><text:span '
          'text:style-name="T64">[ScriptName][On/Off]CapacitorFalloff</text:span>'
          '<text:span text:style-name="T628"> can be used to specify the time, in '
          '[seconds], that it takes for the trap to "lose charge", and the activation '
          'count to go back down by one activation.</text:span></text:p>'),
        patch(30, [
            (25, 'P392',
             'P9107'),
        ]),
        x('<text:p text:style-name="P9108"><text:span text:style-name="T654">Therefore I '
          'suggest that you insert the script_reload command into your GameMode.cmd'
          '</text:span><text:span text:style-name="T655"> so the data gets updated'
          '</text:span><text:span text:style-name="T656"> before entering game mode.'
          '</text:span></text:p>'),
        patch(32, [
            (25, 'P558',
             'P9109'),
        ]),
    ])


def sec_timing() -> str:
    return ''.join([
        x('<text:h text:style-name="Heading_20_3" text:outline-level="3"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_g_timing"/>Timing</text:h>'),
        x('<text:h text:style-name="P9146" text:outline-level="4"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_delay"/><text:span '
          'text:style-name="T63">[ScriptName]Delay</text:span></text:h>'),
        patch(35, [
            (25, 'P538',
             'P9110'),
        ]),
        patch(36, [
            (25, 'P548',
             'P9111'),
        ]),
    ])


def sec_scriptname_repeat() -> str:
    return ''.join([
        x('<text:h text:style-name="P9147" text:outline-level="4"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_repeat"/><text:span '
          'text:style-name="T63">[ScriptName]Repeat</text:span></text:h>'),
        patch(39, [
            (25, 'P537',
             'P9112'),
        ]),
        patch(40, [
            (25, 'P549',
             'P9113'),
        ]),
        patch(41, [
            (25, 'P256',
             'P9114'),
        ]),
        x('<text:h text:style-name="Heading_20_3" text:outline-level="3"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_g_conditions"/>Conditions and blocking'
          '</text:h>'),
        x('<text:h text:style-name="P9148" text:outline-level="4"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_failchance"/><text:span '
          'text:style-name="T39">[ScriptName]FailChance</text:span></text:h>'),
        patch(43, [
            (25, 'P534',
             'P9115'),
        ]),
        p('NEW:', 'P9116'),
        x('<text:h text:style-name="P9150" text:outline-level="4"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_condition"/><text:span '
          'text:style-name="T102">[ScriptName]</text:span><text:span '
          'text:style-name="T105">[On/Off]</text:span><text:span '
          'text:style-name="T103">Condition</text:span></text:h>'),
        x('<text:p text:style-name="P9120"><text:span text:style-name="T862">{'
          '</text:span><text:span text:style-name="T860">Condition} = Exp</text:span>'
          '</text:p>'),
        patch(53, [
            (25, 'P543',
             'P9121'),
        ]),
        x('<text:p text:style-name="P9122"><text:span text:style-name="T577">Prefix '
          '</text:span><text:span text:style-name="T585">the Expression</text:span>'
          '<text:span text:style-name="T577"> with an </text:span><text:span '
          'text:style-name="T587">!</text:span><text:span text:style-name="T577"> and '
          'the script will only execute when the Condition e</text:span><text:span '
          'text:style-name="T578">valuates to</text:span><text:span '
          'text:style-name="T577"> </text:span><text:span text:style-name="T578">0'
          '</text:span><text:span text:style-name="T577">.</text:span></text:p>'),
        x('<text:p text:style-name="P9120"><text:span text:style-name="T863">{'
          '</text:span><text:span text:style-name="T860">Condition} = </text:span>'
          '<text:span text:style-name="T396">Exp1 || Exp2</text:span></text:p>'),
        x('<text:p text:style-name="P9123"><text:span '
          'text:style-name="T579">Alternatively: </text:span><text:span '
          'text:style-name="T574">Y</text:span><text:span text:style-name="T575">ou can '
          'compare two expressions with these operators between them:</text:span>'
          '</text:p>'),
        patch(57, [
            (25, 'P544',
             'P9123'),
        ]),
        patch(58, [
            (462, 'tab',
             'line-break'),
            (1519, ' <text:s text:c="2"/><text:tab',
             '<text:line-break'),
            (2284, 'tab/> <text:tab',
             'line-break'),
        ]),
        p('Examples', 'P9124'),
    ])


def sec_scriptname_exclusive_message_not() -> str:
    return ''.join([
        x('<text:h text:style-name="P9151" text:outline-level="4"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_exclusive"/><text:span '
          'text:style-name="T102">[ScriptName]Exclusive</text:span><text:span '
          'text:style-name="T104">Message</text:span><text:span text:style-name="T162"> '
          '– </text:span><text:span text:style-name="T411">not to be confused with '
          'ExclusiveDelay.</text:span></text:h>'),
        x('<text:p text:style-name="P9125"><text:span text:style-name="T1062">This '
          'parameter </text:span><text:span text:style-name="T676">can stop other'
          '</text:span><text:span text:style-name="T1062"> – even non Squirrel – scripts '
          'from </text:span><text:span text:style-name="T676">executing, they will not '
          'receive their triggering message.<text:line-break/></text:span><text:span '
          'text:style-name="T678">Only Condition: </text:span><text:span '
          'text:style-name="T741">This Script must be in a Script Slot with a lower '
          'number.</text:span></text:p>'),
        patch(64, [
            (25, 'P555',
             'P9126'),
        ]),
        x('<text:p text:style-name="P9127"><text:span text:style-name="T677">Uses the '
          'same Syntax as [ScriptName]Condition.<text:line-break/></text:span><text:span '
          'text:style-name="T681">NOTE: You CAN </text:span><text:span '
          'text:style-name="T683">NOT</text:span><text:span text:style-name="T681"> just '
          'write the message name </text:span><text:span text:style-name="T725">or =1, '
          'this would block everything!</text:span></text:p>'),
        x('<text:p text:style-name="P9128"><text:span text:style-name="T681">A '
          '</text:span><text:span text:style-name="T662">valid block condition will also '
          'cancel the execution of all other </text:span><text:span '
          'text:style-name="T725">Copies</text:span><text:span text:style-name="T662"> '
          'of the same script.</text:span></text:p>'),
        x('<text:p text:style-name="P9129"><text:span text:style-name="T681">E'
          '</text:span><text:span text:style-name="T662">xamples:</text:span></text:p>'),
    ])


def sec_debugging_replies_and_copies() -> str:
    return ''.join([
        x('<text:h text:style-name="Heading_20_3" text:outline-level="3"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_g_other"/>Debugging, replies and copies'
          '</text:h>'),
        x('<text:h text:style-name="P9149" text:outline-level="4"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_debug"/><text:span '
          'text:style-name="T102">[ScriptName]Debug </text:span><text:span '
          'text:style-name="T223">*</text:span></text:h>'),
        x('<text:p text:style-name="P9117"><text:span text:style-name="T568">The scripts '
          'have some build in debug outputs that can be activated with this parameter to '
          'help you build</text:span><text:span text:style-name="T572">ing</text:span>'
          '<text:span text:style-name="T568"> your setup</text:span><text:span '
          'text:style-name="T572">s</text:span><text:span text:style-name="T568"> or to '
          'track down errors.</text:span></text:p>'),
        x('<text:p text:style-name="P9118"><text:span text:style-name="T568">The '
          'parameter accepts </text:span><text:span text:style-name="T569">different '
          'values d</text:span><text:span text:style-name="T571">epending on the wanted'
          '</text:span><text:span text:style-name="T569"> the output. Add together the '
          'numbers to combine the effects.</text:span></text:p>'),
        patch(48, [
        ]),
        patch(49, [
            (25, 'P388',
             'P9119'),
        ]),
        p('', 'P389'),
    ])


def sec_ondpingback_without_scriptname_only() -> str:
    return ''.join([
        x('<text:h text:style-name="P9152" text:outline-level="4"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_dpingback"/><text:span '
          'text:style-name="T42">OnDPingBack - </text:span><text:span '
          'text:style-name="T429"><text:s/></text:span><text:span '
          'text:style-name="T567">without </text:span><text:span '
          'text:style-name="T430">[ScriptName]! - only one DScript will react.'
          '</text:span></text:h>'),
        patch(71, [
            (25, 'P546',
             'P9130'),
        ]),
        patch(72, [
            (25, 'P551',
             'P9131'),
        ]),
    ])


def sec_scriptname_copies() -> str:
    return ''.join([
        x('<text:h text:style-name="P9152" text:outline-level="4"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_copies"/><text:span '
          'text:style-name="T106">[ScriptName]</text:span><text:span '
          'text:style-name="T109">Copies</text:span><text:span text:style-name="T107"> '
          '</text:span><text:span text:style-name="T223">*</text:span></text:h>'),
        patch(75, [
            (25, 'P546',
             'P9130'),
        ]),
        patch(76, [
            (25, 'P284',
             'P9132'),
        ]),
    ])


def sec_reference_object_and_subsets() -> str:
    return ''.join([
        x('<text:h text:style-name="Heading_20_4" text:outline-level="4"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_reference"/>Reference object and Subsets'
          '</text:h>'),
    ])


def sec_standard_operators() -> str:
    return ''.join([
        x('<text:h text:style-name="Heading_20_4" text:outline-level="4"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_operators"/>Standard operators</text:h>'),
    ])


def sec_standard_parameters_objectname_the() -> str:
    return ''.join([
        patch(89, [
            (516, 'ObjectName',
             '<text:span text:style-name="Example">ObjectName</text:span>'),
            (912, 'ObjID',
             '<text:span text:style-name="Example">ObjID</text:span>'),
            (1265, 'T1',
             'Example'),
            (1579, '[source]',
             '<text:span text:style-name="Example">[source]</text:span>'),
            (3489, '“Frob[…]”',
             '<text:span text:style-name="Message">“Frob[…]”</text:span>'),
            (3748, '[...]Stimulus',
             '<text:span text:style-name="Message">[...]Stimulus</text:span>'),
            (4420, '“PhysEnter”, “PhysExit”',
             '<text:span text:style-name="Message">“PhysEnter”, “PhysExit”</text:span>'),
            (4711, '“Container”',
             '<text:span text:style-name="Message">“Container”</text:span>'),
            (4979, '“Contained”',
             '<text:span text:style-name="Message">“Contained”</text:span>'),
            (5249, '“Combine”',
             '<text:span text:style-name="Message">“Combine”</text:span>'),
            (6033, '',
             '<text:span text:style-name="Message">'),
            (6104, '',
             '</text:span>'),
            (6444, '<text:tab/><text:tab/><text:tab/>',
             ' '),
            (6860, '<text:tab/><text:tab/>',
             ' '),
            (7263, '<text:tab/></text:span><text:tab/><text:tab/><text:tab/',
             ' </text:span'),
            (7702, '<text:tab/><text:tab/><text:tab/><text:tab/>',
             ' '),
            (8788, '<text:tab/>',
             ' '),
            (9197, '<text:tab/><text:tab/><text:tab/><text:tab/>',
             ' '),
            (9788, '',
             '<text:span text:style-name="Message">'),
            (9897, '',
             '</text:span>'),
            (10505, '[player]',
             '<text:span text:style-name="Example">[player]</text:span>'),
            (10962, '[culprit]',
             '<text:span text:style-name="Example">[culprit]</text:span>'),
            (11089, '[source] object has a “~CulpableFor',
             '<text:span text:style-name="Parameter"><text:span '
             'text:style-name="Parameter">[source]</text:span></text:span> object has a “'
             '<text:span text:style-name="Example">~CulpableFor</text:span>'),
            (12112, '[item]',
             '<text:span text:style-name="Example">[item]</text:span>'),
            (12289, '<text:tab/>',
             ''),
            (12572, '><text:tab/',
             ''),
            (13619, '[weapon]',
             '<text:span text:style-name="Example">[weapon]</text:span>'),
            (13756, '<text:tab/><text:tab/>',
             ''),
            (14002, '[message]',
             '<text:span text:style-name="Example">[message]</text:span>'),
            (14522, '[message]datafield',
             '<text:span text:style-name="Example">[message]datafield</text:span>'),
            (15334, 'T1069',
             'Example'),
            (15531, '[random] #low, #high',
             '<text:span text:style-name="Example">[random] #low, #high</text:span>'),
            (15967, '/text:span><text:span text:style-name="Parameter_20_Example"><text:span '
             'text:style-name="T1094">[copy]{Repeat}</text:span></text:span><text:tab/>'
             '<text:tab/',
             'text:span text:style-name="Example">[copy]{Repeat}</text:span></text:span'),
            (16263, '[copy]Parameter',
             '<text:span text:style-name="Example">[copy]Parameter</text:span>'),
            (17104, '{ } will automatically prefix the [ScriptName]',
             '<text:span text:style-name="Example">{ }</text:span> will automatically '
             'prefix the <text:span text:style-name="Example">[ScriptName]</text:span>'),
            (18299, 'T882',
             'Example'),
            (19507, 'T1',
             'Example'),
            (20367, 'T892',
             'Example'),
            (24971, 'text:tab/><',
             ''),
            (25399, '<text:tab/>',
             ''),
            (28877, 'T927',
             'Example'),
            (29103, '<text:tab/><text:tab/>',
             ' '),
            (30101, 'T927',
             'Example'),
            (30229, '<text:tab/><text:tab/>',
             ''),
            (30667, '<text:tab/><text:tab/>',
             ''),
            (31161, 'T927',
             'Example'),
            (31286, '<text:tab/><text:tab/>',
             ' '),
            (31672, ']',
             '<text:span text:style-name="Example">]</text:span>'),
            (31822, '&gt;Path&gt;File&gt;Keyname',
             '<text:span text:style-name="Example">&gt;Path&gt;File&gt;Keyname'
             '</text:span>'),
            (32261, '/><text:tab',
             ''),
            (34400, 'T1067">&gt;Path&gt;File&gt;Keyname</text:span><text:span '
             'text:style-name="T985">',
             'Example">&gt;Path&gt;File&gt;Keyname'),
            (35616, 'T1067">&gt;Path&gt;File&gt;Keyname</text:span><text:span '
             'text:style-name="T985">',
             'Example">&gt;Path&gt;File&gt;Keyname'),
            (37365, 'T1067">&gt;Path&gt;File&gt;Keyname</text:span><text:span '
             'text:style-name="T985">',
             'Example">&gt;Path&gt;File&gt;Keyname'),
            (38852, 'T998',
             'Example'),
            (39079, 'T998',
             'Example'),
            (40192, '',
             '<text:span text:style-name="Example">'),
            (40242, '',
             '</text:span>'),
            (41306, '<text:span text:style-name="Parameter_20_Example"><text:span '
             'text:style-name="T344">',
             ''),
            (41436, '</text:span></text:span>',
             ''),
            (41539, 'strings\\OBJNAMES.STR',
             '<text:span text:style-name="Example">strings\\OBJNAMES.STR</text:span>'),
            (42288, 'T927',
             'Example'),
            (42614, '<text:tab/><text:tab/><text:tab/>',
             ' '),
            (46727, '?Subset',
             '<text:span text:style-name="Example">?Subset</text:span>'),
            (47712, '{TOn}=?+TurnOn+TurnOff',
             '<text:span text:style-name="Example">{TOn}=?+TurnOn+TurnOff</text:span>'),
            (49722, '/><text:tab',
             ''),
            (54092, '[+LinkType1+LinkType2',
             '<text:span text:style-name="Example">[+LinkType1+LinkType2</text:span>'),
            (54653, ']Player]Contains',
             '<text:span text:style-name="Example">]Player]Contains</text:span>'),
            (54906, '&amp;%Player%Contains',
             '<text:span text:style-name="Example">&amp;%Player%Contains</text:span>'),
            (55124, ']&amp;=AIPatrol]^~AICurrentPatrol',
             '<text:span text:style-name="Example">]&amp;=AIPatrol]^~AICurrentPatrol'
             '</text:span>'),
            (55482, '^]&amp;=AIPatrol]~AICurrentPatrol',
             '<text:span text:style-name="Example">^]&amp;=AIPatrol]~AICurrentPatrol'
             '</text:span>'),
            (55810, '',
             '<text:span text:style-name="Example">'),
            (55859, '',
             '</text:span>'),
            (56499, '<text:tab/><text:tab/><text:tab/><text:tab/>',
             ' '),
            (60921, 'T927',
             'Example'),
            (62524, 'T1045',
             'Example'),
            (70279, '^Subset',
             '<text:span text:style-name="Example">^Subset</text:span>'),
            (70539, '}Subset',
             '<text:span text:style-name="Example">}Subset</text:span>'),
            (70586, '}!Subset',
             '<text:span text:style-name="Example">}!Subset</text:span>'),
            (71870, '<text:tab/><text:tab/><text:tab/>',
             ' '),
            (73092, '/><text:tab',
             ''),
        ]),
    ])


def sec_data_type_operators() -> str:
    return ''.join([
        x('<text:h text:style-name="Heading_20_4" text:outline-level="4"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_datatypes"/>Data type operators</text:h>'),
        patch(91, [
            (630, '&lt;x,y,z',
             '<text:span text:style-name="Example">&lt;x,y,z</text:span>'),
            (914, '#integer',
             '<text:span text:style-name="Example">#integer</text:span>'),
            (3483, 'P233',
             'DSCode1'),
            (3626, 'P220',
             'DSCode2'),
        ]),
    ])


def sec_the_operator() -> str:
    return ''.join([
        x('<text:h text:style-name="Heading_20_4" text:outline-level="4"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_plus"/>The + Operator</text:h>'),
    ])


def sec_like_42_17_example() -> str:
    return ''.join([
        x('<text:p text:style-name="P315"><text:span text:style-name="Source_20_Text">'
          '<text:span text:style-name="T1018">Like</text:span></text:span><text:span '
          'text:style-name="Source_20_Text"><text:span text:style-name="T1015">: '
          '</text:span></text:span><text:span text:style-name="Source_20_Text">'
          '<text:span text:style-name="T161">+#42+#-17</text:span></text:span><text:span '
          'text:style-name="Source_20_Text"><text:span text:style-name="T761"/>'
          '</text:span><text:line-break/><text:span text:style-name="Source_20_Text">'
          '<text:span text:style-name="T761"/></text:span><text:line-break/><text:span '
          'text:style-name="Source_20_Text"><text:span text:style-name="T761">Example: '
          '</text:span></text:span></text:p>'),
        x('<text:p text:style-name="DSCode3"><text:span text:style-name="Source_20_Text">'
          '<text:span text:style-name="T761"><text:tab/></text:span></text:span>'
          '<text:span text:style-name="Source_20_Text"><text:span '
          'text:style-name="T825"/></text:span><text:span '
          'text:style-name="Source_20_Text"><text:span '
          'text:style-name="T827">[ScriptName]</text:span></text:span><text:span '
          'text:style-name="Source_20_Text"><text:span '
          'text:style-name="T825">Target="+@guard+-@M-FrontGateGuard+-@M-TopFloorGuard"'
          '</text:span></text:span></text:p>'),
        patch(96, [
            (108, '><text:tab/',
             ''),
        ]),
    ])


def sec_scriptname_target_me_controldevice() -> str:
    return ''.join([
        x('<text:p text:style-name="DSCode4"><text:span text:style-name="Source_20_Text">'
          '<text:span text:style-name="T825"/></text:span><text:span '
          'text:style-name="Source_20_Text"><text:span '
          'text:style-name="T827">[ScriptName]</text:span></text:span><text:span '
          'text:style-name="Source_20_Text"><text:span '
          'text:style-name="T825">Target="+[me]+&amp;~ControlDevice+coolguy+#42"'
          '</text:span></text:span><text:span text:style-name="Source_20_Text">'
          '<text:span text:style-name="T761"/></text:span></text:p>'),
        x('<text:p text:style-name="P316"><text:span text:style-name="Source_20_Text">'
          '<text:span text:style-name="T761">This will give back the object itself, all '
          "~ControlDevice'd linked objects, the object named coolguy and the object with "
          'the number 42. </text:span></text:span></text:p>'),
    ])


def sec_use_in_your_own() -> str:
    return ''.join([
        x('<text:h text:style-name="Heading_20_3" text:outline-level="3"><text:bookmark '
          'text:name="__RefHeading___D81_dbt_g_own"/>Use in your own scripts</text:h>'),
    ])


def sec_drelaytrapton() -> str:
    return ''.join([
        p('DRelayTrapTOn', 'P9153'),
        patch(110, [
            (25, 'P24',
             'P9133'),
        ]),
        p('DRelayTrap[On/Off]Target', 'P9153'),
        x('<text:p text:style-name="P9134">With <text:span '
          'text:style-name="T19">DRelayTrap[On/Off]Target</text:span> you can specify '
          'where to sent the message(s) to. Default are <text:span '
          'text:style-name="T15">&amp;</text:span><text:span '
          'text:style-name="T13">ControlDevice</text:span> linked objects.</text:p>'),
        x('<text:p text:style-name="P9134">If <text:span text:style-name="T19">DRelayTrap'
          '</text:span><text:span text:style-name="T20">On</text:span><text:span '
          'text:style-name="T19">Target</text:span> is specified then it will take '
          'priority over <text:span text:style-name="T19">DRelayTrapTarget</text:span>'
          '<text:span text:style-name="T330">.</text:span><text:span '
          'text:style-name="T336"> </text:span><text:span text:style-name="T345">So y'
          '</text:span><text:span text:style-name="T336">ou can target different objects '
          'for the TurnOn/Off messages.</text:span></text:p>'),
        x('<text:p text:style-name="P9135"><text:span '
          'text:style-name="T50">DRelayTrap[On/Off]TDest</text:span><text:span '
          'text:style-name="T337"> is also a valid alternative option to be more similar '
          'to NVScript.</text:span><text:line-break/></text:p>'),
        patch(115, [
            (25, 'P8',
             'P9136'),
        ]),
    ])


def sec_the_intensity_of_the() -> str:
    return ''.join([
        x('<text:p text:style-name="P9137">The intensity of the Stimulus will undergo a'
          '<text:span text:style-name="T1098">n</text:span> <text:span '
          'text:style-name="T1098">operator</text:span> check <text:span '
          'text:style-name="T1098">as well</text:span> so <text:span '
          'text:style-name="Parameter_20_Example">[$QVar]WaterStim</text:span> will be '
          'replaced by the value of the variable named QVar. </text:p>'),
        x('<text:p text:style-name="P9138"><text:span text:style-name="T865">To send a '
          'Stimulus with a random intensity use </text:span><text:span '
          'text:style-name="Parameter_20_Example">[[random]#-2,#4]WaterStim</text:span>. '
          '<text:span text:style-name="T1098">More than 2x2 [[]] is not allowed.'
          '</text:span></text:p>'),
        x('<text:p text:style-name="P9136"><text:span text:style-name="T833">NOTE:'
          '</text:span><text:span text:style-name="T861"> Because of that </text:span>'
          '<text:span text:style-name="T833">I recommend writing normal values as #3 or '
          '.2.25 this is much </text:span><text:span text:style-name="T836">more '
          'efficient</text:span><text:span text:style-name="T833"> compared to only '
          '</text:span><text:span text:style-name="T836">writing </text:span><text:span '
          'text:style-name="T833">3 and 2.25.</text:span></text:p>'),
        x('<text:p text:style-name="P9139"><text:span text:style-name="T204">If you '
          'wrote / </text:span><text:span text:style-name="T205">write</text:span>'
          '<text:span text:style-name="T204"> .25 for 0.25 this will be interpreted as '
          '25.</text:span><text:span text:style-name="T206">00!</text:span></text:p>'),
    ])


def sec_postmessage_low_compatibility_risk() -> str:
    return ''.join([
        x('<text:p text:style-name="P9156"><text:span text:style-name="T108">PostMessage'
          '</text:span><text:span text:style-name="T780"> – </text:span><text:span '
          'text:style-name="T211">Low compatibility Risk*</text:span><text:span '
          'text:style-name="T780">: </text:span></text:p>'),
        patch(122, [
            (25, 'P375"><text:span text:style-name="T108">PostMessage</text:span><text:span '
             'text:style-name="T780"> – </text:span><text:span '
             'text:style-name="T211">Low compatibility Risk*</text:span><text:span '
             'text:style-name="T780">: <text:line-break/></text:span',
             'P9157"'),
            (705, 'span text:style-name="T881"><text:line-break/></text:span',
             'line-break/'),
        ]),
        x('<text:p text:style-name="P9140"><text:span text:style-name="T214">*'
          '</text:span><text:span text:style-name="T415">Only on complex Setups with '
          'other scripts, </text:span><text:span text:style-name="T416">like '
          'NVLinkBuilder</text:span><text:span text:style-name="T415"> are in danger – '
          'where an immediate message was necessary to </text:span><text:span '
          'text:style-name="T416">for example create a link and send a message via this '
          'new link at the same moment.</text:span></text:p>'),
        patch(124, [
            (25, 'P10',
             'P9141'),
        ]),
        x('<text:p text:style-name="P9141"><text:span text:style-name="T397">Immediately '
          'message can also be used in the editor: </text:span><text:span '
          'text:style-name="T404">{On}=Test;{PostMessage}=0;{TOn}=TurnOn and the command '
          '‘script_test ObjId’</text:span><text:span text:style-name="T398">, lets you '
          'create specific messages in the editor, for example to activate a '
          'NVLinkBuilder </text:span><text:span text:style-name="T403">inside the editor.'
          '</text:span><text:span text:style-name="T398"> See also DEditorTrap.'
          '</text:span></text:p>'),
    ])


def sec_design_note_example() -> str:
    return ''.join([
        x('<text:p text:style-name="P9142"><text:span text:style-name="T837">Design Note '
          'example:</text:span><text:span text:style-name="T761"/></text:p>'),
        x('<text:p text:style-name="P9143"><text:span text:style-name="T761"/><text:span '
          'text:style-name="T778">D</text:span><text:span '
          'text:style-name="T761">RelayTrapOn="+TurnOn+BashStimStimulus"; </text:span>'
          '<text:span text:style-name="T778">D</text:span><text:span '
          'text:style-name="T761">RelayTrapTOn="+TurnOn+[</text:span><text:span '
          'text:style-name="T782">#</text:span><text:span '
          'text:style-name="T761">5]FireStim"; </text:span><text:span '
          'text:style-name="T778">D</text:span><text:span '
          'text:style-name="T761">RelayTrapOnTarget="+player+^</text:span><text:span '
          'text:style-name="T782">@</text:span><text:span '
          'text:style-name="T761">ZombieTypes"</text:span></text:p>'),
        x('<text:p text:style-name="P9142"><text:span text:style-name="T761">What will '
          'happen:</text:span><text:line-break/><text:span text:style-name="T761">On '
          'TurnOn or when bashed it will send a TurnOn and a FireStim with intensity 5 '
          'to the player and the closest Zombie. (relative to the object with the script)'
          '</text:span><text:line-break/><text:span text:style-name="T761">As nothing '
          'else is specified on TurnOff will send a TurnOff to all ControlDevice linked '
          'objects.</text:span></text:p>'),
    ])


def sec_dscripthandler_a_drelaytrap_dhandler() -> str:
    return ''.join([
        x('<text:h text:style-name="P621" text:outline-level="2"><text:span '
          'text:style-name="T1126">DScriptHandler </text:span><text:span '
          'text:style-name="T736">(a DRelayTrap) </text:span><text:span '
          'text:style-name="Squirrel_20_Heading"><text:span '
          'text:style-name="T1126">::DHandler</text:span></text:span></text:h>'),
    ])


def sec_const_kuseingamelog_true_const() -> str:
    return ''.join([
        patch(134, [
            (447, 'Coded_20_Hard',
             'T9001'),
            (523, '<text:tab/>',
             ''),
            (781, 'Coded_20_Hard',
             'T9001'),
            (857, '<text:tab/>',
             ''),
            (2099, 'Coded_20_Hard">k',
             'T9001">kGame'),
            (2155, 'Coded_20_Hard',
             'T9001'),
            (2314, '<text:tab/><text:tab/>',
             ' '),
        ]),
    ])


def sec_dtrigger_a_drelaytrap() -> str:
    return ''.join([
        h('DTrigger (a DRelayTrap)', 2, bm('dtrigger')),
        p("A DTrigger is a DRelayTrap with a ''second, parallel set of parameters'' for "
          'the sending side. It exists because a script often needs two independent '
          'timings: one for when it reacts, and one for when it passes a message on.'),
        p('DTrigger is a base class for other scripts and is not meant to be used '
          'directly. Put on an object it behaves like a DRelayTrap; the T parameters '
          'only act when a script built on it sends its trigger messages.'),
        p("Every DBaseTrap parameter can be written a second time with a ''T'' inserted "
          'after the script name. That copy gates only the outgoing messages.'),
        term('`[ScriptName]TOn / [ScriptName]TOff`'),
        desc('The messages to send — as for DRelayTrap.'),
        term('`[ScriptName][On/Off]Target, [ScriptName][On/Off]TDest`'),
        desc('Where to send them — as for DRelayTrap.'),
        term('`[ScriptName]TDelay, TRepeat, TCount, TCountOnly, TCapacitor, '
             'TCapacitorFalloff, TFailChance, TExclusiveDelay`'),
        desc("The same meaning as the un-prefixed parameters, applied to the ''sending'' "
             'rather than to the reacting.'),
        term('`[ScriptName]TCondition, [ScriptName]T[On/Off]Condition`'),
        desc('Checked before the messages go out. When neither is set the messages are '
             'always sent; `[ScriptName]Condition` is not used for them.'),
        x('<text:p text:style-name="Text_20_body">So <text:span '
          'text:style-name="Parameter_20_Example">{Delay}=2</text:span> delays the '
          "script's own action by two seconds, while <text:span "
          'text:style-name="Parameter_20_Example">{TDelay}=2</text:span> lets the action '
          'happen at once and delays only the outgoing messages. Both can be used '
          'together and count down independently.</text:p>'),
        x('<text:list text:style-name="L1"><text:list-item><text:p '
          'text:style-name="Text_20_body"><text:span text:style-name="Parameter">{TDelay}'
          '</text:span> accepts a frame delay (<text:span '
          'text:style-name="Parameter_20_Example">{TDelay}=3Frames</text:span>). '
          'Per-frame T repeats are re-registered after a save-game load.</text:p>'
          '</text:list-item><text:list-item><text:p text:style-name="Text_20_body">The '
          "trigger side never runs the script's own On/Off action; it only relays."
          '</text:p></text:list-item><text:list-item><text:p '
          'text:style-name="Text_20_body">Under <text:span '
          'text:style-name="Parameter">Copies</text:span> the copy pass runs twice, once '
          'for the plain namespace and once for the T namespace.</text:p>'
          '</text:list-item></text:list>'),
        p('Scripts built on DTrigger, and when they send their trigger messages:'),
        x('<table:table table:name="DTriggerSends" table:style-name="DSTable5">'
          '<table:table-column table:style-name="DSTable5.A"/><table:table-column '
          'table:style-name="DSTable5.A"/><table:table-column '
          'table:style-name="DSTable5.B"/><table:table-header-rows><table:table-row>'
          '<table:table-cell table:style-name="DSTable5.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Heading">Script</text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable5.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Heading">Sends</text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable5.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Heading">When</text:p></table:table-cell>'
          '</table:table-row></table:table-header-rows><table:table-row>'
          '<table:table-cell table:style-name="DSTable5.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:a xlink:type="simple" '
          'xlink:href="#__RefHeading___Toc21469_2554033218">DHitScanTrap</text:a>'
          '</text:p></table:table-cell><table:table-cell table:style-name="DSTable5.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="Parameter">TOn</text:span> (default <text:span '
          'text:style-name="Message">TurnOn</text:span>)</text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable5.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents">On <text:span '
          'text:style-name="Message">TurnOn</text:span>, when the scan result matches '
          '<text:span text:style-name="Parameter">DHitScanTrapTOnResult</text:span> and '
          'the object hit is one of <text:span '
          'text:style-name="Parameter">DHitScanTrapTriggers</text:span> (if set).'
          '</text:p></table:table-cell></table:table-row><table:table-row>'
          '<table:table-cell table:style-name="DSTable5.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"></text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable5.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:span '
          'text:style-name="Parameter">TOff</text:span></text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable5.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents">Instead of the above, when the '
          'result matches <text:span text:style-name="Parameter">DHitScanTrapTOffResult'
          '</text:span>.</text:p></table:table-cell></table:table-row><table:table-row>'
          '<table:table-cell table:style-name="DSTable5.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:a xlink:type="simple" '
          'xlink:href="#__RefHeading___Toc21481_2554033218">DObjectPanTo</text:a>'
          '</text:p></table:table-cell><table:table-cell table:style-name="DSTable5.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="Parameter">TSingleOff</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable5.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">Each '
          'time one Viewer reaches its final facing. Only if <text:span '
          'text:style-name="Parameter">DObjectPanToTSingleOff</text:span> is set.'
          '</text:p></table:table-cell></table:table-row><table:table-row>'
          '<table:table-cell table:style-name="DSTable5.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"></text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable5.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:span '
          'text:style-name="Parameter">TOff</text:span></text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable5.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents">When all Viewers are done, with '
          '<text:span text:style-name="Parameter">{AutoOff}</text:span> = 1. Only if '
          '<text:span text:style-name="Parameter">DObjectPanToTOff</text:span> is set.'
          '</text:p></table:table-cell></table:table-row><table:table-row>'
          '<table:table-cell table:style-name="DSTable5.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:a xlink:type="simple" '
          'xlink:href="#__RefHeading___D81_ddirector">DDirector</text:a></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable5.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="Parameter">TOn</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable5.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="Message">ReachedWaypoint&lt;n&gt;</text:span> and '
          '<text:span text:style-name="Message">Canceled</text:span>.</text:p>'
          '</table:table-cell></table:table-row><table:table-row><table:table-cell '
          'table:style-name="DSTable5.A1" office:value-type="string"><text:p '
          'text:style-name="Table_20_Contents"></text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable5.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:span '
          'text:style-name="Parameter">TOff</text:span></text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable5.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:span '
          'text:style-name="Message">LeavingWaypoint&lt;n&gt;</text:span> and <text:span '
          'text:style-name="Message">ReachedEndpoint</text:span>.</text:p>'
          '</table:table-cell></table:table-row><table:table-row><table:table-cell '
          'table:style-name="DSTable5.A1" office:value-type="string"><text:p '
          'text:style-name="Table_20_Contents"><text:a xlink:type="simple" '
          'xlink:href="#__RefHeading___Toc21477_2554033218">DRenameItem</text:a></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable5.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="Parameter">TOn</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable5.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">After '
          'a <text:span text:style-name="Message">TurnOn</text:span> has renamed the '
          'item. Only if <text:span text:style-name="Parameter">DRenameItemTOn'
          '</text:span> is set.</text:p></table:table-cell></table:table-row>'
          '<table:table-row><table:table-cell table:style-name="DSTable5.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '</text:p></table:table-cell><table:table-cell table:style-name="DSTable5.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="Parameter">TOff</text:span> (default <text:span '
          'text:style-name="Message">TurnOff</text:span>)</text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable5.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents">When the <text:span '
          'text:style-name="Parameter">[Timer]</text:span> countdown reaches 0.</text:p>'
          '</table:table-cell></table:table-row></table:table>'),
        p('A trigger with its own name, like `TSingleOff`, uses its own message and '
          'target parameters, for example `[ScriptName]SingleOffTarget`. Without it '
          '`[ScriptName]Target` is used, else `&ControlDevice`.'),
        x('<text:p text:style-name="P547"><text:span text:style-name="T167">Squirrel '
          'Note: </text:span>the entry point is <text:span '
          'text:style-name="Example">TriggerMessages(action, DN, data, data2, data3)'
          '</text:span>. While the T namespace is active, <text:span '
          'text:style-name="Example">GetClassName()</text:span> returns <text:span '
          'text:style-name="Example">typeof this + "T"</text:span> and <text:span '
          'text:style-name="Example">_script</text:span> carries the T suffix. Any code '
          'that mutates <text:span text:style-name="Example">_script</text:span> by hand '
          'must restore it on every exit path, exceptions included.</text:p>'),
    ])


def sec_0_81_dhub_was() -> str:
    return ''.join([
        x('<text:p text:style-name="Text_20_body"><text:span '
          'text:style-name="Emphasis">0.81:</text:span> DHub was rewritten and is '
          'unverified in DromEd. Changes to the text below: numbered entries are '
          'independent — <text:span text:style-name="Parameter">DHub[Message]2'
          '</text:span> falls back to the <text:span '
          'text:style-name="Parameter">DHub[Parameter]</text:span> defaults, not to '
          '<text:span text:style-name="Parameter">DHub[Message]</text:span>. <text:span '
          'text:style-name="Example">Relay</text:span> is accepted inside an entry and '
          'as the default <text:span text:style-name="Parameter">DHubRelay</text:span>; '
          '<text:span text:style-name="Example">TOn</text:span> is the main name. '
          '<text:span text:style-name="Example">Condition</text:span>, <text:span '
          'text:style-name="Example">ExclusiveMessage</text:span> and <text:span '
          'text:style-name="Example">Debug</text:span> work per entry, and a value may '
          'contain <text:span text:style-name="Example">=</text:span>. An entry '
          'parameter can also be written as its own key, <text:span '
          'text:style-name="Parameter_20_Example">DHub[Message][Parameter]=Value'
          '</text:span>; it wins over the same parameter inside the string. A message '
          'named like a parameter (<text:span text:style-name="Example">Delay'
          '</text:span>, <text:span text:style-name="Example">Count</text:span>, …) '
          'cannot have an entry. Per-frame delays survive save and load. <text:span '
          'text:style-name="Parameter">DHubCopies</text:span> is invalid, use numbered '
          'entries. <text:span text:style-name="Example">DelayMax</text:span> is not '
          'implemented. Any other key inside an entry string (<text:span '
          'text:style-name="Example">To=</text:span>, <text:span '
          'text:style-name="Example">On=</text:span>, a typo) is ignored with an editor '
          'error. <text:span text:style-name="Parameter">DHub.DGetStringParam'
          '</text:span> now finds <text:span text:style-name="Example">On</text:span> in '
          '<text:span text:style-name="Example">TOn=a;On=b</text:span>, and needs the '
          '<text:span text:style-name="Example">=</text:span> right after the key.'
          '</text:p>'),
    ])


def sec_ton_formerly_relay_sadly() -> str:
    return ''.join([
        patch(146, [
            (338, 'tab',
             'line-break'),
            (1699, 'Target',
             '<text:span text:style-name="Parameter">Target</text:span>'),
            (1809, '<text:span text:style-name="Source_20_Text"><text:span '
             'text:style-name="T882">T</text:span></text:span><text:span '
             'text:style-name="Source_20_Text"><text:span text:style-name="T887">o '
             'target(s)</text:span></text:span>',
             'To target(s)'),
            (2191, 'Source_20_Text"><text:span text:style-name="T761">Delay<text:line-break/>'
             '</text:span>',
             'Parameter">Delay'),
            (3480, 'Source_20_Text"><text:span text:style-name="T761">ExclusiveDelay'
             '</text:span>',
             'Parameter">ExclusiveDelay'),
            (4392, 'Source_20_Text"><text:span text:style-name="T767">Repeat</text:span>',
             'Parameter">Repeat'),
            (6623, 'Source_20_Text"><text:span text:style-name="T761">Count</text:span>',
             'Parameter">Count'),
            (8088, 'Source_20_Text"><text:span text:style-name="T761">Capacitor</text:span>',
             'Parameter">Capacitor'),
            (8836, 'Source_20_Text"><text:span text:style-name="T765">CapacitorFalloff'
             '</text:span>',
             'Parameter">CapacitorFalloff'),
            (9570, 'Source_20_Text"><text:span text:style-name="T765">FailChance</text:span>',
             'Parameter">FailChance'),
        ]),
    ])


def sec_default_parameter() -> str:
    return ''.join([
        x('<text:p text:style-name="P9158"><text:span text:style-name="T761">Default '
          'Parameter:</text:span></text:p>'),
        patch(149, [
            (25, 'P4"><text:span text:style-name="T761">Default Parameter:<text:line-break/',
             'P9159"><text:span text:style-name="T761"'),
            (311, 'text:line-break/',
             '/text:span><text:line-break/><text:span text:style-name="T761"'),
            (620, 'text:line-break/><text:line-break/></text:span',
             '/text:span><text:line-break/><text:line-break/'),
            (738, 'span text:style-name="T761"><text:line-break/></text:span',
             'line-break/'),
        ]),
    ])


def sec_quest_variable_scripts() -> str:
    return ''.join([
        x('<text:h text:style-name="Heading_20_1" text:outline-level="1">'
          '<text:bookmark-start text:name="__RefHeading___DSgroup_quest"/>Quest Variable '
          'Scripts<text:bookmark-end text:name="__RefHeading___DSgroup_quest"/></text:h>'),
        h('The QVar system', 2, bm('qvarsystem')),
        p("0.81 extends Quest Variables past the engine's plain mission and campaign "
          'integers. |DScript.GetQVar|, |SetQVar| and |DeleteQVar| pick a storage tier, '
          'and the three traps below expose that to the Design Note.'),
        x('<text:p text:style-name="Text_20_body">The tier is chosen with <text:span '
          'text:style-name="Parameter">[ScriptName]Type</text:span>. <text:span '
          'text:style-name="Parameter_20_Default">[auto]</text:span> — the default — '
          'detects the type of an existing variable and keeps it, or picks the narrowest '
          'tier a new value fits:</text:p>'),
        table(1,
            ['Value',
             'Tier',
             'Holds'],
            ['|0|',
             '|kIntegerMission|',
             'an ordinary mission Quest Variable. Cleared on a new game.'],
            ['|1|',
             '|kIntegerCampaign|',
             'an ordinary campaign Quest Variable. Survives between missions.'],
            ['|-1|',
             '|kScalarMission|',
             'a non-integer scalar (float, string, vector) stored on the DScriptHandler '
             'object, for this mission only.'],
            ['|-2|',
             '|kScalarCampaign|',
             'the same, in the shared binary campaign table (|kSharedBinTable| in your '
             'config file).'],
            ['|-3|',
             '|kNonScalarCampaign|',
             'a table or array with its own campaign table.'],
            ['|-4|',
             '|kNonScalarMission|',
             'a table or array in campaign storage, purged between missions.'],
            ['|-5|',
             '|kCampaignBlob|',
             'a raw binary blob (|Quest.BinGet| / |Quest.BinSet|).']),
        p('The `$` operator reads any of these. The `§` operator reads a binary campaign '
          'variable directly, optionally from a named table: |§BinQVarName.MyBinTable|.'),
        p('|$name| and a bare name in an |_| expression look for the engine Quest '
          'Variable first, then in the tiers above. An integer Quest Variable keeps its '
          'kind: a number written onto it is stored as an integer, a float rounded half '
          'away from zero (5.5 becomes 6, -2.5 becomes -3) with a WARNING, '
          '|true|/|false| as 1/0 with an INFO line; a string, vector or table is not '
          'written (ERROR). Delete the variable first to change its kind.'),
        h('DTrapSetQVar', 2, bm('dtrapsetqvar')),
        p('Writes a Quest Variable on TurnOn and TurnOff. The value is an expression, '
          'evaluated by the same compiler as the `_` operator, so the current value and '
          'every DScript operator are available.'),
        term('`DTrapSetQVarName`'),
        desc('The variable to write. Falls back to the Trap->Quest Var (|TrapQVar|) '
             'property.'),
        term('`DTrapSetQVar[On/Off]Name`'),
        desc('A different variable for the On and for the Off action.'),
        term('`DTrapSetQVar[On/Off]Operation`'),
        x('<text:p text:style-name="Parameter_20_Description">The expression to store. '
          '<text:span text:style-name="Example">VAL</text:span> is the current value, so '
          '<text:span text:style-name="Parameter_20_Example">{OnOperation}=VAL+1'
          '</text:span> is a counter and <text:span '
          'text:style-name="Parameter_20_Example">{OffOperation}=0</text:span> resets '
          'it. Without an Operation nothing is written.</text:p>'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DTrapSetQVar[On/Off]InitValue</text:span>   '
          'default: <text:span text:style-name="Parameter_20_Default">0</text:span>'
          '</text:p>'),
        desc('Used as |VAL| when the variable does not exist yet.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DTrapSetQVarType</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">[auto]</text:span></text:p>'),
        desc('Storage tier — see the list above.'),
        term('`DTrapSetQVarTableKey`'),
        desc('Key inside the table, for the non-scalar tiers.'),
        p('The Trap->Quest Var property is read once at mission start as well: '
          '|QVarName:Value|, or several |Name:Value;Name2:Value2| pairs, are written on '
          '~Sim~.'),
        h('DTrigQVar (a DRelayTrap)', 2, bm('dtrigqvar')),
        p('Subscribes to one or more Quest Variables and fires its On or Off action when '
          'a condition over them changes. It is a DRelayTrap, so it relays messages like '
          "one, but it has ''no'' default On/Off message — it is driven by the variable, "
          'not by a message.'),
        term('`DTrigQVarName`'),
        desc('The variable(s) to watch. The `+` operator works, and |*| watches every '
             'variable. Falls back to the Trap->Quest Var property. A copy needs its own '
             "Name (or the object's Trap->Quest Var property); without one it never "
             'fires and an ERROR is printed at load.'),
        term('`DTrigQVarCondition`'),
        x('<text:p text:style-name="Parameter_20_Description">The expression that '
          'decides On against Off. Falls back to the Trap-&gt;Quest Var property. '
          'Example: <text:span '
          'text:style-name="Parameter_20_Example">{Condition}=_(_$Alarm_) &gt;= 2_'
          '</text:span>.</text:p>'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DTrigQVarType</text:span>   default: <text:span '
          'text:style-name="Parameter_20_Default">0</text:span></text:p>'),
        desc('Storage tier of the watched variable.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DTrigQVarAllowRepeats</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">0</text:span></text:p>'),
        desc("By default the script fires only when the ''result'' of the condition "
             'changes. Set this to fire on every change of the variable.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DTrigQVarAllowOnRepeats / DTrigQVarAllowOffRepeats'
          '</text:span>   default: <text:span text:style-name="Parameter_20_Default">0'
          '</text:span></text:p>'),
        desc('The same, restricted to the On or to the Off direction.'),
        p('The first evaluation after mission start always fires, so the world can be '
          'brought into the state the variable describes.'),
        h('DTrapDeleteQVar', 2, bm('dtrapdeleteqvar')),
        p('Deletes a Quest Variable on TurnOn.'),
        term('`DTrapDeleteQVarName`'),
        desc('The variable to delete.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DTrapDeleteQVarType</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">[auto]</text:span></text:p>'),
        desc('Storage tier. Pass it explicitly if the variable is not a plain integer.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DTrapDeleteQVarCache</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">0</text:span></text:p>'),
        desc('Set to 1 to keep the deleted scalar on the DScriptHandler object under '
             '|qvar_deleted|, so a later script can still read it. Tables, arrays and '
             'blobs are never cached.'),
        x('<text:h text:style-name="Heading_20_1" text:outline-level="1">'
          '<text:bookmark-start text:name="__RefHeading___DSgroup_gameplay"/>Gameplay '
          'Scripts<text:bookmark-end text:name="__RefHeading___DSgroup_gameplay"/>'
          '</text:h>'),
    ])


def sec_default_target_scriptparams_source() -> str:
    return ''.join([
        x('<text:p text:style-name="P328"><text:span text:style-name="T1159">Default:'
          '<text:line-break/></text:span><text:span text:style-name="Parameter">{Target} '
          '<text:s text:c="2"/>= <text:s/></text:span><text:span '
          'text:style-name="Parameter_20_Default">&amp;ScriptParams</text:span>'
          '<text:span text:style-name="T761"><text:line-break/> </text:span><text:span '
          'text:style-name="Parameter">{Source} <text:s/>= </text:span><text:span '
          'text:style-name="Parameter_20_Default">[me]</text:span></text:p>'),
    ])


def sec_design_note_example_2() -> str:
    return ''.join([
        x('<text:p text:style-name="P82"><text:span text:style-name="T2">Design Note '
          'example:</text:span></text:p>'),
        x('<text:p text:style-name="DSCode6"><text:span text:style-name="T2"/>D'
          '<text:span text:style-name="T1159">C</text:span>opyPropertyTrapProperty= '
          '+PhysControl+RenderAlpha; D<text:span text:style-name="T1159">C'
          '</text:span>opyPropertyTrapSource ="&amp;Owns"; D<text:span '
          'text:style-name="T1159">C</text:span>opyPropertyTrapTarget="[me]"</text:p>'),
    ])


def sec_design_note_examples() -> str:
    return ''.join([
        x('<text:p text:style-name="P39"><text:span text:style-name="T2">Design Note '
          'Examples:</text:span></text:p>'),
        p('DWatchMeOn="WaterStimStimulus"; DWatchMeTarget="@guard"; '
          'DWatchMeFailChance=60\nDWatchMeOn="TurnOn"; DWatchMeTarget=42\nDWatchMeTarget = '
          'ValidObjectName', 'DSCode7'),
    ])


def sec_adds_the_script_specified() -> str:
    return ''.join([
        x('<text:p text:style-name="P26">Adds the Script specified by <text:span '
          'text:style-name="T19">DAddScriptScript</text:span> to the objects specified '
          'by <text:span text:style-name="T19">DAddScriptTarget</text:span>, by default '
          '<text:span text:style-name="T13">&amp;ControlDevice</text:span>.</text:p>'),
        x('<text:p text:style-name="P26">Additionally it sets the DesignNote via '
          '<text:span text:style-name="T19">DAddScriptDN</text:span>. If Script '
          'parameter is not set only the DesignNote is added/changed.</text:p>'),
        p('', 'P26'),
        x('<text:p text:style-name="P26">On <text:span text:style-name="T13">TurnOff'
          '</text:span> will clear the <text:span text:style-name="Coded_20_Hard">'
          '<text:span text:style-name="T329">S-&gt;Script: </text:span></text:span>'
          '<text:span text:style-name="Coded_20_Hard"><text:span '
          'text:style-name="T328">Script 4</text:span></text:span> slot.</text:p>'),
        p('', 'P26'),
        p('NOTE:', 'P26'),
        x('<text:list text:style-name="L1"><text:list-item><text:p '
          'text:style-name="P26">It will try to add the Script in Slot 4. It will check '
          'if its empty or in case if it\'s not <text:span text:style-name="T390">it got '
          'copied from the Archetype</text:span>, else you will get an error and should '
          'use a Metaproperty.</text:p></text:list-item><text:list-item><text:p '
          'text:style-name="P26">It is possible to only change the DesignNote with this '
          'script and so change the behavior of other scripts BUT this only works for '
          'non-squirrel scripts!</text:p></text:list-item><text:list-item><text:p '
          'text:style-name="P26">Using Capacitor or Count for will not work for newly '
          'added DScripts. As these are created and kept clean in the Editor.</text:p>'
          '</text:list-item></text:list>'),
    ])


def sec_dstacktoqvar() -> str:
    return ''.join([
        h('DStackToQVar', 2, bm('dstacktoqvar')),
        p("Keeps a Quest Variable in step with the ''stack count'' of a stackable item — "
          'arrows, potions, anything with a Stack Count property.'),
        p('By default it reacts to ~Contained~, ~Create~ and ~Combine~, which covers '
          'picking the item up, splitting one off the stack, and merging two stacks. On '
          '~Create~ the script looks up the item that stayed in the inventory rather '
          'than reading the copy that was just split off.'),
        term('`DStackToQVarVar`'),
        desc('The Quest Variable to write. Falls back to the Trap->Quest Var property.'),
        h('DModelByCount (a DStackToQVar)', 2, bm('dmodelbycount')),
        p("Everything DStackToQVar does, and it swaps the item's model to match the "
          'stack size. The models come from the Tweq->Models property, so there are five '
          'of them: Model 0 to Model 4 are used for stacks of 1 to 5 and above.'),
        p('Both the item in the inventory and the object dropped in the world are '
          'updated.'),
    ])


def sec_darmattachmentuseobject() -> str:
    return ''.join([
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="T33">DArmAttachmentUseObject</text:span><text:span '
          'text:style-name="T219">: </text:span></text:p>'),
        x('<table:table table:name="DSTable6" table:style-name="DSTable6">'
          '<table:table-column table:style-name="DSTable6.A"/><table:table-column '
          'table:style-name="DSTable6.B"/><table:table-header-rows><table:table-row>'
          '<table:table-cell table:style-name="DSTable6.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Heading">Value</text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable6.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Heading">Behaviour</text:p>'
          '</table:table-cell></table:table-row></table:table-header-rows>'
          '<table:table-row><table:table-cell table:style-name="DSTable6.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="T220">0</text:span> (Default)</text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable6.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="T219">Will create a dummy object and give it the '
          '</text:span><text:span text:style-name="T223">Shape-&gt;Model</text:span>'
          '<text:span text:style-name="T219">: </text:span><text:span '
          'text:style-name="T33">DArmAttachmentModel</text:span><text:span '
          'text:style-name="T219"/></text:p></table:table-cell></table:table-row>'
          '<table:table-row><table:table-cell table:style-name="DSTable6.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="T219">1</text:span></text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable6.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:span '
          'text:style-name="T219">Will create a copy of a real object/archetype '
          'specified in </text:span><text:span text:style-name="T33">DArmAttachmentModel'
          '</text:span><text:span text:style-name="T219">. If you want to attach special '
          'effects for example.</text:span></text:p></table:table-cell></table:table-row>'
          '<table:table-row><table:table-cell table:style-name="DSTable6.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="T219">2 (experimental and not really working)'
          '</text:span></text:p></table:table-cell><table:table-cell '
          'table:style-name="DSTable6.A1" office:value-type="string"><text:p '
          'text:style-name="Table_20_Contents"><text:span text:style-name="T219">Same as '
          '1 but the object will be really physical -&gt; Real collision sounds based on '
          'the object.</text:span></text:p></table:table-cell></table:table-row>'
          '<table:table-row><table:table-cell table:style-name="DSTable6.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="T219">3 (experimental little working)</text:span>'
          '</text:p></table:table-cell><table:table-cell table:style-name="DSTable6.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="T219">Same as 2 but works even better. '
          'Disadvantage: Errors in DromED, Model will pass through walls / objects.'
          '</text:span></text:p></table:table-cell></table:table-row></table:table>'),
        x('<text:p text:style-name="Parameter_20_Description"><text:span '
          'text:style-name="T33">DArmAttachmentModel</text:span><text:span '
          'text:style-name="T219">: depending on (DarmAttachmentUseObject) </text:span>'
          '<text:span text:style-name="T272">has to be a </text:span><text:span '
          'text:style-name="T219">model </text:span><text:span '
          'text:style-name="T272">file name</text:span><text:span '
          'text:style-name="T219">(0) or </text:span><text:span '
          'text:style-name="T272">an </text:span><text:span '
          'text:style-name="T219">object / Arch</text:span><text:span '
          'text:style-name="T287">e</text:span><text:span text:style-name="T219">type '
          '(1) </text:span></text:p>'),
    ])


def sec_darmattachmentrot_and_darmattachmentpos() -> str:
    return ''.join([
        x('<text:p text:style-name="P9160"><text:span '
          'text:style-name="T33">DArmAttachmentRot</text:span><text:span '
          'text:style-name="T219"> and </text:span><text:span '
          'text:style-name="T33">DArmAttachmentPos</text:span><text:span '
          'text:style-name="T219">: </text:span></text:p>'),
        patch(180, [
            (25, 'P85',
             'P9144'),
        ]),
    ])


def sec_tip_best_method_how() -> str:
    return ''.join([
        x('<text:p text:style-name="P9144"><text:span text:style-name="T273">TIP: '
          '</text:span><text:span text:style-name="T219">Best method how to figure out '
          'the numbers is to use it in combination with set game_mode_backup 0 ('
          '</text:span><text:span text:style-name="T222">NEVER SAVE AFTER!</text:span>'
          '<text:span text:style-name="T219">) and modify the DetailAttachment Link. '
          "It's trial and error.</text:span></text:p>"),
    ])


def sec_dhitscantrap_a_dtrigger() -> str:
    return ''.join([
        x('<text:h text:style-name="P606" text:outline-level="2"><text:bookmark-start '
          'text:name="__RefHeading___Toc21469_2554033218"/><text:span '
          'text:style-name="T2">DHitScanTrap</text:span><text:span '
          'text:style-name="T730"> (</text:span><text:span text:style-name="T734">a '
          '</text:span><text:span text:style-name="T730">DTrigger)</text:span>'
          '<text:bookmark-end text:name="__RefHeading___Toc21469_2554033218"/></text:h>'),
        p("''0.81:'' this script is a DTrigger now, not a plain DRelayTrap — its "
          'T-parameters have their own delay, count, capacitor and condition. See the '
          'DTrigger section.'),
    ])


def sec_when_activated_will_scan() -> str:
    return ''.join([
        p('When activated will scan if there is an object or a wall between two objects. '
          'Imagine it as an invisible scanning laser beam. '),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DHitScanTrapFrom</text:span><text:s '
          'text:c="3"/>default: <text:span text:style-name="Parameter_20_Default">[me]'
          '</text:span></text:p>'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DHitScanTrapTo</text:span><text:s '
          'text:c="3"/>default: <text:span text:style-name="Parameter_20_Default">[me]'
          '</text:span></text:p>'),
        x('<text:p text:style-name="Parameter_20_Description">The start and end object '
          'are specified by <text:span text:style-name="T20">DHitScanTrapFrom'
          '</text:span> and <text:span text:style-name="T20">DHitScanTrapTo</text:span>, '
          'the script object is used as default if none is specified. </text:p>'),
        x('<text:p text:style-name="Parameter_20_Description">If the From object is the '
          'player the camera position is used, if the To object is the player as well '
          'then the ray will follow the center of the players view<text:span '
          'text:style-name="T391"> – </text:span>for example to check if hes exactly '
          'facing something.</text:p>'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DHitScanTrapHitMsg</text:span><text:s '
          'text:c="3"/>default: <text:span '
          'text:style-name="Parameter_20_Default">DHitScan</text:span></text:p>'),
        x('<text:p text:style-name="Parameter_20_Description">The Object that was hit '
          'will receive the message specified by <text:span '
          'text:style-name="T19">DHitScanTrapHitMsg</text:span> (default is <text:span '
          'text:style-name="T339">DHitScan</text:span>). </text:p>'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DHitScanTrapTOn</text:span><text:s '
          'text:c="3"/>default: <text:span text:style-name="Parameter_20_Default">TurnOn'
          '</text:span></text:p>'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DHitScanTrapTDest</text:span><text:s '
          'text:c="3"/>default: <text:span '
          'text:style-name="Parameter_20_Default">&amp;ControlDevice</text:span></text:p>'),
        x('<text:p text:style-name="Parameter_20_Description">By default when any object '
          'is hit a <text:span text:style-name="T182">TurnOn</text:span> will be sent to '
          '<text:span text:style-name="T13">C</text:span><text:span '
          'text:style-name="T16">ontrol</text:span><text:span text:style-name="T13">D'
          '</text:span><text:span text:style-name="T16">evice</text:span> linked '
          'objects. Of course these can be changed via <text:span '
          'text:style-name="T19">DHitScanTrapTOn</text:span> and <text:span '
          'text:style-name="T19">DHitScanTrapTDest</text:span></text:p>'),
        term('`DHitScanTrapTriggers`'),
        x('<text:p text:style-name="Parameter_20_Description">Alternatively if just a '
          'special set of objects should trigger a <text:span '
          'text:style-name="T13">TurnOn</text:span> then these can be specified via '
          '<text:span text:style-name="T19">DHitScanTrapTrigger</text:span><text:span '
          'text:style-name="T54">s</text:span>. <text:span text:style-name="T212">THIS '
          'WAS CHANGED in 0.28a from Target to Trigger</text:span><text:span '
          'text:style-name="T213">s</text:span><text:span text:style-name="T212">!'
          '</text:span></text:p>'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DHitScanTrapTOnResult</text:span><text:s '
          'text:c="3"/>default: <text:span text:style-name="Parameter_20_Default">34'
          '</text:span></text:p>'),
        desc('Scan results which send the `TOn` messages: 1 nothing, 2 terrain, 3 '
             'object, 4 mesh object (for example a character). Several digits accept '
             'several results.'),
        term('`DHitScanTrapTOffResult`'),
        desc('Scan results which send the `TOff` messages instead. Not set by default, '
             'so no `TOff` is sent.'),
        term('`DHitScanTrapIgnoreSet`'),
        desc('Objects the beam passes through. The old spelling `DHitScanTrapignore_set` '
             'still works; if both are set, IgnoreSet wins.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DHitScanTrapRenderedOnly</text:span><text:s '
          'text:c="3"/>default: <text:span text:style-name="Parameter_20_Default">2'
          '</text:span></text:p>'),
        desc('With 2 the scan only hits objects whose Render Type is Normal or Unlit. '
             'Set 0 to include the others.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DHitScanTrapIgnoreAI</text:span><text:s '
          'text:c="3"/>default: <text:span text:style-name="Parameter_20_Default">0'
          '</text:span></text:p>'),
        desc('Set to 1 to leave mesh objects such as characters out of the scan.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DHitScanTrapAutoOff</text:span><text:s '
          'text:c="3"/>default: <text:span text:style-name="Parameter_20_Default">0'
          '</text:span></text:p>'),
        desc('If set, a repeating `{On}` is stopped as soon as the scan has sent its '
             'trigger messages.'),
        x('<text:p text:style-name="Text_20_body">NOTE: Unlike other scripts '
          'DHitScanTrapFrom and To only take single objects at the moment. I can add '
          'multiple object support as well but <text:span text:style-name="T391">want to '
          'do some performance test first.</text:span></text:p>'),
        p("NOTE2: The scanning is described as a rather expensive progress. So don't use "
          'it like 100 times per second over long distances. Best to only activate it '
          "when you need it. (That's why this is no real Trigger)"),
    ])


def sec_dtweqdevice() -> str:
    return ''.join([
        h('DTweqDevice', 2, bm('dtweqdevice')),
        p('Drives Tweq animations from a frob, or from any other message, without a '
          'StdController chain. By default it reacts to ~FrobWorldEnd~.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DTweqDeviceTarget</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">[me]</text:span></text:p>'),
        desc('The objects whose Tweq to drive.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DTweqDeviceJoints</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">1,2,3,4,5,6</text:span>'
          '</text:p>'),
        x('<text:p text:style-name="Parameter_20_Description">Which joints to animate. '
          'Prefix a joint with <text:span text:style-name="Example">-</text:span> to run '
          'it in reverse, for example <text:span '
          'text:style-name="Parameter_20_Example">{Joints}=1,-2</text:span>.</text:p>'),
        term('`DTweqDeviceControl`'),
        desc('The Tweq type to activate (see |eTweqType|; 2 is Joints). Left unset, the '
             'script only flips the joint state and leaves activation to the native '
             'scripts, so it can be combined with them.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DTweqDeviceNoFix</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">0</text:span></text:p>'),
        desc('By default the constructor moves every reversed joint to its end position, '
             'so a door that starts closed really starts closed. Set this to 1 to skip '
             'that.'),
    ])


def sec_drayscaling() -> str:
    return ''.join([
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="T19">DRayScaling</text:span>:</text:p>'),
        x('<table:table table:name="DSTable7" table:style-name="DSTable7">'
          '<table:table-column table:style-name="DSTable7.A"/><table:table-column '
          'table:style-name="DSTable7.B"/><table:table-header-rows><table:table-row>'
          '<table:table-cell table:style-name="DSTable7.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Heading">Value</text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable7.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Heading">Behaviour</text:p>'
          '</table:table-cell></table:table-row></table:table-header-rows>'
          '<table:table-row><table:table-cell table:style-name="DSTable7.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="T13">0</text:span> (Default)</text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable7.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">For '
          'even<text:span text:style-name="T392">ly stretched</text:span> particle '
          'effects. This will scale up their spawn box and the particles used. A small '
          'effect with look exactly like a big one.</text:p></table:table-cell>'
          '</table:table-row><table:table-row><table:table-cell '
          'table:style-name="DSTable7.A1" office:value-type="string"><text:p '
          'text:style-name="Table_20_Contents">1</text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable7.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents">For "shooting" Particle effects '
          'which start at the From location. <text:span text:style-name="T392">Increases '
          'not the number of particles but their lifetime </text:span>(Min=Max).</text:p>'
          '</table:table-cell></table:table-row></table:table>'),
    ])


def sec_tips() -> str:
    return ''.join([
        p('', 'P50'),
        x('<text:p text:style-name="P50"><text:span text:style-name="T220">TIPS:'
          '</text:span></text:p>'),
        x('<text:list text:style-name="L1"><text:list-item><text:p text:style-name="P50">'
          '<text:span text:style-name="T219">A good template is the ParticleBeam(-3445)'
          '</text:span></text:p></text:list-item><text:list-item><text:p '
          'text:style-name="P50"><text:span text:style-name="T219">You can use this '
          'script </text:span><text:span text:style-name="T274">directly </text:span>'
          '<text:span text:style-name="T219">in the editor </text:span><text:span '
          'text:style-name="T274">to automatically set up effects</text:span><text:span '
          'text:style-name="T219"> with an appropriate </text:span><text:span '
          'text:style-name="T33">DRayOn</text:span><text:span text:style-name="T219"> '
          'message. For example "</text:span><text:span text:style-name="T287">T'
          '</text:span><text:span text:style-name="T219">est" (use script_test objId) or '
          'Sim (objects will be created after leaving game mode) and then delete the '
          'script object.</text:span></text:p></text:list-item><text:list-item><text:p '
          'text:style-name="P50"><text:span text:style-name="T219">By using </text:span>'
          '<text:span text:style-name="T222">Particles Start Launched</text:span>'
          '<text:span text:style-name="T219"> you can create </text:span><text:span '
          'text:style-name="T275">a</text:span><text:span text:style-name="T219"> '
          'different and more solid effect but they will be less accurate in hitting the '
          'To object.</text:span></text:p></text:list-item><text:list-item><text:p '
          'text:style-name="P50"><text:span text:style-name="T219">You can either use an '
          'infinite repeating TurnOn from an outside Trap or </text:span><text:span '
          'text:style-name="T33">DRayRepeat = -1</text:span><text:span '
          'text:style-name="T219"> to constantly update your special effects i'
          '</text:span><text:span text:style-name="T275">f your objects are moving.'
          '</text:span></text:p></text:list-item><text:list-item><text:p '
          'text:style-name="P50"><text:span text:style-name="T219">If you don\'t want to '
          'turn off the special effect the second method is better else I recommend the '
          'first. (Else you would need +TurnOff+TurnOff+TurnOn sequence to deactivate '
          'the script completely.</text:span></text:p></text:list-item><text:list-item>'
          '<text:p text:style-name="P50"><text:span text:style-name="T219">When using '
          'launched very fast particles (like the laser in the video) the effect '
          'degenerates after a few seconds, so sending a "+TurnOff+TurnOn" </text:span>'
          '<text:span text:style-name="T287">from the outside </text:span><text:span '
          'text:style-name="T219">with </text:span><text:span '
          'text:style-name="Parameter_20_Example">DRayOffCapacitor=50</text:span>'
          '<text:span text:style-name="T219"> will update the effect 50 times and then '
          "create a new one. The capacitor doesn't have to be that high but </text:span>"
          '<text:span text:style-name="T275">with a low / no capacitor very</text:span>'
          '<text:span text:style-name="T219"> much performance is used to calculate the '
          'launched particles! (</text:span><text:span '
          'text:style-name="T275">additionally</text:span><text:span '
          'text:style-name="T219"> it\'s smoother as well)</text:span></text:p>'
          '</text:list-item><text:list-item><text:p text:style-name="P50"><text:span '
          'text:style-name="T219">My Demo effects are rather simple, be creative with '
          'the particle settings, share your stuff if you for example created a spiral '
          'or or or...:D</text:span></text:p></text:list-item></text:list>'),
    ])


def sec_dhudobject_position() -> str:
    return ''.join([
        patch(209, [
            (3160, '<text:tab/><text:tab/>',
             ''),
        ]),
    ])


def sec_0_81_dhudobject_and() -> str:
    return ''.join([
        p("''0.81:'' DHudObject and DHudCompass have a new parameter `{ExactRotation}`. "
          'The default 0 keeps the original arithmetic, which is exact only for a '
          'single-axis Rotation or Spin. 1 composes the rotations correctly, at about '
          '2-3x the per-frame cost. Unverified in DromEd.'),
    ])


def sec_drenameitem_a_dtrigger() -> str:
    return ''.join([
        x('<text:h text:style-name="P613" text:outline-level="2"><text:bookmark-start '
          'text:name="__RefHeading___Toc21477_2554033218"/>DRenameItem <text:span '
          'text:style-name="T735">(a DTrigger)</text:span><text:bookmark-end '
          'text:name="__RefHeading___Toc21477_2554033218"/></text:h>'),
        p("''0.81:'' this script is a DTrigger now, not a plain DRelayTrap — see the "
          'DTrigger section.'),
    ])


def sec_drenameitem_default_me() -> str:
    return ''.join([
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DRenameItem</text:span><text:s '
          'text:c="3"/>default: <text:span text:style-name="Parameter_20_Default">[me]'
          '</text:span></text:p>'),
        desc('The Item to rename.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DRenameItemNewName</text:span><text:s '
          'text:c="3"/>default: <text:span text:style-name="Parameter_20_Default">'
          '<text:span text:style-name="T3">-&gt;ModelName</text:span></text:span>'
          '</text:p>'),
        x('<text:p text:style-name="Parameter_20_Description"><text:span '
          'text:style-name="T1102">First for language support will check if there is a '
          'name defined for the YourName in </text:span><text:span '
          'text:style-name="T186">strings</text:span><text:span text:style-name="T189">\\'
          '</text:span><text:span text:style-name="T186">[language\\]objnames.str.'
          '</text:span><text:span text:style-name="T1102"> (The Name_ before YourName is '
          'not needed!).</text:span></text:p>'),
        x('<text:p text:style-name="Parameter_20_Description"><text:span '
          'text:style-name="T1102">If there is no native or English name support it will '
          'rename the item to what you have specified:</text:span></text:p>'),
        x('<text:list text:style-name="L1"><text:list-item><text:p '
          'text:style-name="Parameter_20_Description"><text:span '
          'text:style-name="Parameter_20_Example">DRenameItemNewName = water</text:span>'
          '<text:span text:style-name="T1102"> would rename the item to </text:span>'
          '<text:span text:style-name="T186">Water Arrow, Wasserpfeil,…</text:span>'
          '<text:span text:style-name="T1102"> depending on the language of the user.'
          '</text:span></text:p></text:list-item><text:list-item><text:p '
          'text:style-name="Parameter_20_Description"><text:span '
          'text:style-name="Parameter_20_Example">DRenameItemNewName = </text:span>'
          '<text:span text:style-name="Parameter_20_Example"><text:span '
          'text:style-name="T1103">MyCoolName </text:span></text:span>, <text:span '
          'text:style-name="T1103">now it depends is there a Name_MyCoolName entry in '
          '</text:span><text:span text:style-name="T185">strings\\objnames.str</text:span>'
          '<text:span text:style-name="T1103">? Then that value in the file will be '
          'used, if not the item will my displayed as </text:span><text:span '
          'text:style-name="Example"><text:span text:style-name="T185">MyCoolName'
          '</text:span></text:span><text:span text:style-name="T185"> </text:span>'
          '<text:span text:style-name="T319">for every user.</text:span></text:p>'
          '</text:list-item></text:list>'),
        term('`DRenameItemAppend`'),
        patch(229, [
            (25, 'P311',
             'Parameter_20_Description'),
        ]),
        x('<text:p text:style-name="Parameter_20_Description"><text:span '
          'text:style-name="T313">But a very special feature is </text:span><text:span '
          'text:style-name="Parameter"><text:span text:style-name="T3">{Append} = [Timer]'
          '</text:span></text:span><text:span text:style-name="Parameter"><text:span '
          'text:style-name="T1142">#</text:span></text:span><text:span '
          'text:style-name="Parameter">Countdown</text:span><text:span '
          'text:style-name="T313">. (Countdown </text:span><text:span '
          'text:style-name="T325">in seconds;</text:span><text:span '
          'text:style-name="T313"> can use operators)</text:span><text:line-break/>'
          '<text:span text:style-name="T313"></text:span><text:span '
          'text:style-name="Example">[Timer]</text:span> is a special syntax of '
          '<text:span text:style-name="Parameter">DRenameItemAppend</text:span> only, no '
          'other script or parameter understands it. The value has to start with it.'
          '</text:p>'),
        x('<text:p text:style-name="Parameter_20_Description"><text:span '
          'text:style-name="T313">Which will display </text:span><text:span '
          'text:style-name="Example"><text:span text:style-name="T183">min:s</text:span>'
          '</text:span><text:span text:style-name="T313"> </text:span><text:span '
          'text:style-name="T325">behind</text:span><text:span text:style-name="T313"> '
          'the item</text:span><text:span text:style-name="T325">s</text:span><text:span '
          'text:style-name="T313"> name, </text:span><text:span '
          'text:style-name="T320">that gets updated every second.</text:span></text:p>'),
        x('<text:p text:style-name="Parameter_20_Description"><text:span '
          'text:style-name="T325">Example:</text:span></text:p>'),
        x('<text:p text:style-name="Preformatted_20_Text"><text:span '
          'text:style-name="Parameter_20_Example">{NewName} = Bomb; {Append} = [Timer]#90'
          '</text:span><text:span text:style-name="T325"> </text:span></text:p>'),
        x('<text:p text:style-name="Parameter_20_Description"><text:span '
          'text:style-name="T325">will be displayed as </text:span><text:span '
          'text:style-name="T190">Bomb 1:30, Bomb 1:29</text:span><text:span '
          'text:style-name="T325">...</text:span></text:p>'),
        term('`DRenameItemNoRestart`'),
        desc('While a countdown (set by `{Append} = [Timer]#Countdown`) is active, a new '
             '`{On}` message restarts it. `DRenameItemNoRestart` changes this:'),
        x('<text:list text:style-name="L1"><text:list-item><text:p '
          'text:style-name="Parameter_20_Description"><text:span '
          'text:style-name="Parameter">{NoR</text:span><text:span '
          'text:style-name="Parameter"><text:span text:style-name="T1105">estart} = 1,'
          '</text:span></text:span> <text:span text:style-name="T1105">will disallow '
          'resetting the timer while it is running. After it reached 0 it can start '
          'again. </text:span></text:p></text:list-item><text:list-item><text:p '
          'text:style-name="Parameter_20_Description"><text:span '
          'text:style-name="Parameter">{NoRestart} = 2</text:span>, the countdown can '
          'not be started again after it has run out. This is very similar to <text:span '
          'text:style-name="Parameter">{Count}=1</text:span>, the difference is that a '
          '<text:span text:style-name="Message">TurnOff</text:span> still works: it '
          'changes the name back and resets the block, so the countdown can start again. '
          'Set <text:span text:style-name="Parameter">{Off}=[null]</text:span> if you do '
          'not want this reset. This also blocks changing the name back by <text:span '
          'text:style-name="Message">TurnOff</text:span>, it then only returns when the '
          'countdown reaches 0.</text:p></text:list-item></text:list>'),
    ])


def sec_drenameitemton_default_null() -> str:
    return ''.join([
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DRenameItemTOn</text:span><text:s '
          'text:c="3"/>default: <text:span text:style-name="Parameter_20_Default">[null]'
          '</text:span></text:p>'),
        x('<text:p text:style-name="Parameter_20_Description">The <text:span '
          'text:style-name="Parameter">DRenameItemTOn = </text:span><text:span '
          'text:style-name="Parameter_20_Default">[null]</text:span> message will only '
          'be sent if you specify it.</text:p>'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DRenameItemTOff</text:span><text:s '
          'text:c="3"/>default: <text:span text:style-name="Parameter_20_Default">TurnOff'
          '</text:span></text:p>'),
        patch(232, [
            (25, 'P374',
             'Parameter_20_Description'),
            (534, '<text:span text:style-name="Parameter"><text:span '
             'text:style-name="T346">will be sent to </text:span></text:span>',
             'will be sent to '),
            (1052, 'text:line-break/><text:span text:style-name="T1104">And the Item will get '
             'its original name back.</text:span><',
             ''),
        ]),
        x('<text:p text:style-name="Parameter_20_Description"><text:span '
          'text:style-name="T1104">And the Item will get its original name back.'
          '</text:span></text:p>'),
    ])


def sec_ddrunkplayertrap() -> str:
    return ''.join([
        x('<text:h text:style-name="P2" text:outline-level="2"><text:bookmark-start '
          'text:name="__RefHeading___Toc21483_2554033218"/><text:change-end '
          'text:change-id="ct94170776793056"/><text:change '
          'text:change-id="ct94170776915936"/>DDrunkPlayerTrap *<text:bookmark-end '
          'text:name="__RefHeading___Toc21483_2554033218"/></text:h>'),
        patch(261, [
        ]),
        x('<text:p text:style-name="P14"><text:span text:style-name="T761">Optional '
          'parameters:</text:span></text:p>'),
        patch(263, [
            (1267, 'list xml:id="list1868837116" text:style-name="L5"><text:list-header>'
             '<text:p text:style-name="P494',
             'p text:style-name="P296'),
            (1586, '></text:list-header></text:list',
             ''),
            (1955, 'Source_20_Text"><text:span text:style-name="T770">A</text:span></text:span>'
             '<text:span text:style-name="Source_20_Text"',
             'T770">A</text:span'),
            (2171, '/text:span><text:span text:style-name="Source_20_Text"><',
             ''),
            (2281, '></text:span><text:span text:style-name="Source_20_Text"',
             ''),
            (2408, '/text:span><text:span text:style-name="Source_20_Text"><',
             ''),
            (2509, '></text:span><text:span text:style-name="Source_20_Text"',
             ''),
            (2650, '></text:span',
             ''),
            (2789, 'list xml:id="list183322055055736" text:continue-numbering="true" '
             'text:style-name="L5"><text:list-header><text:p text:style-name="P494',
             'p text:style-name="P296'),
            (3144, '></text:list-header></text:list',
             ''),
            (3511, 'Source_20_Text"><text:span text:style-name="T854">How</text:span>'
             '</text:span><text:span text:style-name="Source_20_Text"',
             'T854">How</text:span'),
            (3728, '/text:span><text:span text:style-name="Source_20_Text"><',
             ''),
            (3838, '></text:span><text:span text:style-name="Source_20_Text"',
             ''),
            (3948, '/text:span><text:span text:style-name="Source_20_Text"><',
             ''),
            (4057, '/text:span><text:span text:style-name="Source_20_Text"><',
             ''),
            (4159, '</text:span>',
             ''),
            (4297, 'list xml:id="list183321995864593" text:continue-numbering="true" '
             'text:style-name="L5"><text:list-header><text:p text:style-name="P494',
             'p text:style-name="P296'),
            (4652, '></text:list-header></text:list',
             ''),
            (5019, 'Source_20_Text"><text:span text:style-name="',
             ''),
            (5146, '</text:span>',
             ''),
            (5856, 'Source_20_Text"><text:span text:style-name="T858">Only</text:span>'
             '</text:span><text:span text:style-name="Source_20_Text"',
             'T858">Only</text:span'),
            (6046, '></text:span><text:span text:style-name="Source_20_Text"',
             ''),
            (6241, 'span></text:',
             ''),
            (6360, 'list xml:id="list183322822036816" text:continue-numbering="true" '
             'text:style-name="L5"><text:list-header><text:p text:style-name="P494',
             'p text:style-name="P296'),
            (6706, 'text:span text:style-name="Source_20_Text"><text:span '
             'text:style-name="T115"><text:tab/></text:span></text:span></text:p>'
             '</text:list-header></text:list',
             '/text:p'),
            (7192, 'Source_20_Text"><text:span text:style-name="T873">Bitflag:</text:span>'
             '</text:span><text:span text:style-name="Source_20_Text"',
             'T873">Bitflag:</text:span'),
            (7396, 'span></text:p',
             'p><table:table table:name="DrunkMode" table:style-name="DMode">'
             '<table:table-column table:style-name="DMode.A"/><table:table-column '
             'table:style-name="DMode.B"/><table:table-row><table:table-cell '
             'table:style-name="DMode.Cell" office:value-type="string"'),
            (7468, 'Source_20_Text"><text:span text:style-name="T870">1 shaking the camera'
             '</text:span></text:span></text:p',
             'T870">1</text:span></text:p></table:table-cell><table:table-cell '
             'table:style-name="DMode.Cell" office:value-type="string"'),
            (7629, 'Source_20_Text"><text:span text:style-name="T873">2 </text:span>'
             '</text:span><text:span text:style-name="Source_20_Text',
             'T870">shaking the camera</text:span></text:p></table:table-cell>'
             '</table:table-row><table:table-row><table:table-cell '
             'table:style-name="DMode.Cell" office:value-type="string"><text:p '
             'text:style-name="P92"><text:span text:style-name="T870">2</text:span>'
             '</text:p></table:table-cell><table:table-cell '
             'table:style-name="DMode.Cell" office:value-type="string"><text:p '
             'text:style-name="P92'),
            (7847, 'span></text:p><text:p text:style-name="P92"><text:span '
             'text:style-name="Source_20_Text',
             'p></table:table-cell></table:table-row></table:table><text:p '
             'text:style-name="P92'),
            (7996, '</text:span>',
             ''),
            (8217, 'Source_20_Text"><text:span text:style-name="',
             ''),
            (8345, 'span></text:',
             ''),
        ]),
        patch(264, [
        ]),
        p('', 'P404'),
        x('<text:h text:style-name="Heading_20_1" text:outline-level="1">'
          '<text:bookmark-start text:name="__RefHeading___DSgroup_inventory"/>Inventory '
          'Scripts<text:bookmark-end text:name="__RefHeading___DSgroup_inventory"/>'
          '</text:h>'),
        h('DInventoryMaster', 2, bm('dinventorymaster')),
        p('Draws the contents of a container as real objects floating in front of the '
          'camera — a visual inventory instead of the stock item cycle. Selecting the '
          'container (~InvSelect~, ~FrobInvEnd~ or ~InvFocus~) opens it, ~InvDeSelect~ '
          'closes it.'),
        p('One anchor object is created to carry the item dummies; frobbing a dummy '
          'selects the real item.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DInventoryMasterItemPosition</text:span>   '
          'default: <text:span text:style-name="Parameter_20_Default">&lt;0,0,0'
          '</text:span></text:p>'),
        desc('Offset applied to every displayed item.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DInventoryMasterItemRotation</text:span>   '
          'default: <text:span text:style-name="Parameter_20_Default">&lt;0,0,0'
          '</text:span></text:p>'),
        desc('Rotation applied to every displayed item.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DInventoryMasterAnchorPosition</text:span>   '
          'default: <text:span text:style-name="Parameter_20_Default">&lt;0.3,0,0'
          '</text:span></text:p>'),
        desc('Where the anchor sits relative to the camera.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DInventoryMasterAnchorRotation</text:span>   '
          'default: <text:span text:style-name="Parameter_20_Default">&lt;0,0,0'
          '</text:span></text:p>'),
        desc('Rotation of the anchor.'),
        term('`DInventoryMasterAnchorModel`'),
        desc('Give the anchor a visible model. Pass an integer to reuse the script '
             "object's own model."),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DInventoryMasterAnchorScale</text:span>   '
          'default: <text:span text:style-name="Parameter_20_Default">&lt;1,1,1'
          '</text:span></text:p>'),
        desc('Scale of that model.'),
        x('<text:p text:style-name="Text_20_body">The config constant <text:span '
          'text:style-name="Example">kDInvMasterExtraInfo</text:span> (see <text:a '
          'xlink:type="simple" xlink:href="#__RefHeading___D81_config">Configuration '
          'files</text:a>) controls the labels:</text:p>'),
        table(5,
            ['Value',
             'Labels'],
            ['|0|',
             'off'],
            ['|1|',
             'stack counts'],
            ['|2|',
             'key names'],
            ['|3|',
             'every item except lockpicks'],
            ['|4|',
             'everything']),
        x('<text:p text:style-name="Text_20_body">The script registers itself with '
          '<text:span text:style-name="Squirrel_20_Function">::DHandler</text:span> '
          'under the name <text:span text:style-name="Example">DInventoryMaster'
          '</text:span>, so there is one master per mission.</text:p>'),
        h('DSubInventory (a DInventoryMaster)', 2, bm('dsubinventory')),
        p('The same, but it shows only its own contents — a pouch, a key ring, a quiver.'),
        term('`DSubInventoryName`'),
        x('<text:p text:style-name="Parameter_20_Description">The category name other '
          'scripts address it by. Registers as <text:span '
          'text:style-name="Example">SubInv&lt;Name&gt;</text:span> with <text:span '
          'text:style-name="Squirrel_20_Function">::DHandler</text:span>.</text:p>'),
        p("''Not implemented:'' `DSubInventoryRemoveIfEmpty` appears in the source, but "
          'the author discontinued it. It has no effect.'),
        h('DUseInventoryMaster', 2, bm('duseinventorymaster')),
        p("Put this on an ''item'', not on a container. When the player picks the item "
          'up it moves itself into a sub-inventory instead of the main one, and if that '
          'sub-inventory is not being carried it is brought along.'),
        term('`DUseSubInventory`'),
        desc('Which sub-inventory to join: a DSubInventory name, a concrete object name, '
             'or |auto| to pick the first sub-inventory whose archetype this item '
             'descends from. With no match the item goes to the master.'),
        h('DInventoryDummy', 2, bm('dinventorydummy')),
        p('Internal. It sits on the floating dummy objects DInventoryMaster creates and '
          'routes a frob back to the real item. You never add it by hand.'),
        h('LootSounds', 2, bm('lootsounds')),
        x('<text:p text:style-name="Text_20_body">A replacement for the stock <text:span '
          'text:style-name="Example">LootSounds</text:span> script that also appends the '
          "mission's running loot total to the item name as it is picked up — <text:span "
          'text:style-name="Example">Gold Candlestick / 1250</text:span>. Thief only, '
          'and only while <text:span text:style-name="Example">kDisplayTotalLoot'
          '</text:span> is true in the config (see <text:a xlink:type="simple" '
          'xlink:href="#__RefHeading___D81_config">Configuration files</text:a>).'
          '</text:p>'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">LootSoundsTreasure</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">pickup_loot</text:span>'
          '</text:p>'),
        desc('Schema played for objects inheriting from |IsLoot|.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">LootSoundsItem</text:span>   default: <text:span '
          'text:style-name="Parameter_20_Default">pickup_power</text:span></text:p>'),
        desc('Schema played for everything else.'),
        p('The total is computed once by walking every |IsLoot| descendant and is then '
          'cached in the Quest Variable |DTotalLoot|, so it survives a save-game load.'),
        x('<text:h text:style-name="Heading_20_1" text:outline-level="1">'
          '<text:bookmark-start text:name="__RefHeading___DSgroup_device"/>Camera Scripts'
          '<text:bookmark-end text:name="__RefHeading___DSgroup_device"/></text:h>'),
        x('<text:h text:style-name="P610" text:outline-level="2"><text:bookmark-start '
          'text:name="__RefHeading___Toc21479_2554033218"/>DObjectFaceTarget *'
          '<text:bookmark-end text:name="__RefHeading___Toc21479_2554033218"/></text:h>'),
        x('<text:p text:style-name="Text_20_body"><text:span '
          'text:style-name="Emphasis">0.81:</text:span> this script was called '
          '<text:span text:style-name="Example">DFocusObject</text:span> before the '
          'rename. With <text:span '
          'text:style-name="Parameter_20_Example">{ExactRotation}=1</text:span>, '
          '<text:span text:style-name="Parameter">{Offset}</text:span> is composed in '
          "the object's own frame.</text:p>"),
        x('<text:p text:style-name="P323">Default:<text:line-break/><text:span '
          'text:style-name="Parameter">{Viewer} = </text:span><text:span '
          'text:style-name="Parameter_20_Default">[me</text:span><text:span '
          'text:style-name="Parameter">]<text:line-break/>{Target} = </text:span>'
          '<text:span text:style-name="Parameter_20_Default">[me]</text:span></text:p>'),
    ])


def sec_dobjectpanto_a_dtrigger() -> str:
    return ''.join([
        x('<text:h text:style-name="P611" text:outline-level="2"><text:bookmark-start '
          'text:name="__RefHeading___Toc21481_2554033218"/>DObjectPanTo * (a DTrigger)'
          '<text:bookmark-end text:name="__RefHeading___Toc21481_2554033218"/></text:h>'),
        x('<text:p text:style-name="Text_20_body"><text:span '
          'text:style-name="Emphasis">0.81:</text:span> this script was called '
          '<text:span text:style-name="Example">DFocusOverTime</text:span> before the '
          'rename, and it is a DTrigger now — see the DTrigger section. With <text:span '
          'text:style-name="Parameter_20_Example">{ExactRotation}=1</text:span>, '
          '<text:span text:style-name="Parameter">{Offset}</text:span> is composed in '
          "the object's own frame.</text:p>"),
        x('<text:p text:style-name="P323">Default:<text:line-break/><text:span '
          'text:style-name="Parameter">{Viewer} = </text:span><text:span '
          'text:style-name="Parameter_20_Default">[me</text:span><text:span '
          'text:style-name="Parameter">]<text:line-break/>{Target} = </text:span>'
          '<text:span text:style-name="Parameter_20_Default">[me]</text:span></text:p>'),
    ])


def sec_dobjectpanto_singleofftarget() -> str:
    return ''.join([
        patch(258, [
            (669, ' = </text:span>',
             '</text:span>, else '),
            (734, '[me]',
             '&amp;ControlDevice'),
            (2715, ' = </text:span>',
             '</text:span>, else '),
            (2780, '[me]',
             '&amp;ControlDevice'),
        ]),
    ])


def sec_ddirector_a_dobjectpanto() -> str:
    return ''.join([
        h('DDirector (a DObjectPanTo)', 2, bm('ddirector')),
        p('A camera ride. Put it on a moving-terrain object with a TPath chain and it '
          'travels the path while smoothly panning to look at what you want it to look '
          'at, then hands control back to the player.'),
        p('At each waypoint the next look-at target comes from a ScriptParams link on '
          'that waypoint — the link data is the pan speed — or from `DDirectorTarget`, '
          'or, with neither, from the next waypoint itself.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DDirectorPanSpeed</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">3</text:span></text:p>'),
        desc('Degrees per step, when the link data does not give one.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DDirectorInterval</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">3</text:span></text:p>'),
        desc('Time between steps. A float is seconds, an integer is a number of frames.'),
        term('`DDirectorFixedTime`'),
        desc('Run the ride over a fixed duration instead of at a fixed speed.'),
        term('`DDirectorAllowCancel`'),
        desc('Let the player abort the ride.'),
        term('`DDirectorFreelook`'),
        desc('Leave the player free to look around during the ride.'),
        term('`DDirectorCycleMode`'),
        desc('What to do when the path ends.'),
        term('`DDirectorPlayerEndPos / DDirectorPlayerEndRot`'),
        desc('Where to leave the player when the ride finishes.'),
        p('Each waypoint also sends messages you can hook: ~ReachedWaypoint<n>~ and '
          '~LeavingWaypoint<n>~, plus ~Canceled~. Their targets come from '
          '|On[Reached/Leaving]Waypoint<n>Target|, or from ScriptParams links on the '
          'DDirector itself whose link data is the waypoint index — prefix that index '
          'with |+| for arrival only and with |-| for departure only.'),
        p('~ReachedWaypoint<n>~ and ~Canceled~ relay as On: they send |On<msg>TOn|, else '
          '`DDirectorTOn`, else ~TurnOn~. ~LeavingWaypoint<n>~ and ~ReachedEndpoint~ '
          'relay as Off: |On<msg>TOff|, else `DDirectorTOff`, else ~TurnOff~. A key for '
          'the other direction (|OnLeavingWaypoint2TOn|) is never read; the editor '
          'prints a warning about it when you enter game mode.'),
        p('DDirector is a DTrigger through DObjectPanTo, see the DTrigger section. For '
          'waypoint messages the T parameters are read under the name of the message, '
          'for example `OnReachedWaypoint2TDelay`, not under `DDirector`.'),
        x('<text:h text:style-name="Heading_20_1" text:outline-level="1">'
          '<text:bookmark-start text:name="__RefHeading___DSgroup_teleport"/>Teleport '
          'Scripts<text:bookmark-end text:name="__RefHeading___DSgroup_teleport"/>'
          '</text:h>'),
    ])


def sec_dteleportplayertrap() -> str:
    return ''.join([
        p('Base script for the other 3 scripts. Has by itself no use.', 'P29'),
        x('<text:list text:style-name="L1"><text:list-item><text:p '
          'text:style-name="P29">If a patrolling AI is teleported it will <text:span '
          'text:style-name="T389">reassume</text:span> its patrol after teleportation '
          'from the now closest Patrol Point.</text:p></text:list-item><text:list-item>'
          '<text:p text:style-name="P29">Contains the <text:span '
          'text:style-name="T166">DTeleportation(who, where)</text:span> function which '
          'teleports a given object to absolute world coordinates.</text:p>'
          '</text:list-item></text:list>'),
        x('<text:h text:style-name="Heading_20_2" text:outline-level="2">'
          '<text:bookmark-start text:name="__RefHeading___Toc21487_2554033218"/>'
          '<text:span text:style-name="T2">D</text:span><text:span '
          'text:style-name="T10">T</text:span><text:span '
          'text:style-name="T2">eleportPlayerTrap</text:span> (a DTPBase)'
          '<text:bookmark-end text:name="__RefHeading___Toc21487_2554033218"/></text:h>'),
    ])


def sec_dtrapteleporter_a_dtpbase() -> str:
    return ''.join([
        x('<text:list text:style-name="L1"><text:list-item><text:p text:style-name="P15">'
          '<text:span text:style-name="T761">Upon receiving </text:span><text:span '
          'text:style-name="T851">TurnOn</text:span><text:span text:style-name="T761"> '
          'moves the player by </text:span><text:span text:style-name="T806">the '
          '</text:span><text:span text:style-name="T761">x,y,z values specified '
          '</text:span><text:span text:style-name="T805">either via</text:span></text:p>'
          '</text:list-item></text:list>'),
        p('directly as vector: `DTeleportPlayerTrapXYZ= < x, y, z`', 'P374'),
        x('<text:p text:style-name="P374"><text:span text:style-name="T778">o</text:span>'
          '<text:span text:style-name="T805">r individually by </text:span><text:span '
          'text:style-name="T216">DTpX = </text:span><text:span text:style-name="T217">x'
          '</text:span><text:span text:style-name="T216">; DTpY = </text:span><text:span '
          'text:style-name="T217">y</text:span><text:span text:style-name="T216">; DTpZ '
          '= </text:span><text:span text:style-name="T217">z</text:span><text:span '
          'text:style-name="T761">.</text:span></text:p>'),
        x('<text:list text:style-name="L1"><text:list-item><text:p '
          'text:style-name="P374"><text:span text:style-name="T761">If no parameter is '
          'set or all are 0 then the player </text:span><text:span '
          'text:style-name="T805">is</text:span><text:span text:style-name="T761"> '
          'teleported to the location of this object instead.</text:span></text:p>'
          '</text:list-item></text:list>'),
        x('<text:p text:style-name="P374"><text:span text:style-name="T837">Design Note '
          'Example:</text:span></text:p>'),
        x('<text:p text:style-name="P374"><text:span '
          'text:style-name="Parameter_20_Example">DTeleportPlayerTrapXYZ </text:span>'
          '<text:span text:style-name="Parameter"><text:span '
          'text:style-name="Parameter_20_Example">= &lt;-3.5, 0, 10</text:span>'
          '</text:span><text:span text:style-name="Parameter"> </text:span><text:span '
          'text:style-name="Parameter"><text:span text:style-name="T330">or</text:span>'
          '</text:span><text:span text:style-name="Parameter"><text:span '
          'text:style-name="T1147"> </text:span></text:span><text:span '
          'text:style-name="Parameter_20_Example">DTpX=-3.5; DTpZ=10 </text:span>'
          '</text:p>'),
        x('<text:h text:style-name="Heading_20_2" text:outline-level="2">'
          '<text:bookmark-start '
          'text:name="__RefHeading___Toc21489_2554033218"/>DTrapTeleporter (a DTPBase)'
          '<text:bookmark-end text:name="__RefHeading___Toc21489_2554033218"/></text:h>'),
        patch(273, [
            (1112, 'text:line-break/>DTeleportStatic=0'
             '<text:line-break/>DTrapTeleporterTarget=@Zombie types <',
             ''),
        ]),
        p('DTeleportStatic=0\nDTrapTeleporterTarget=@Zombie types ', 'DSCode8'),
        x('<text:h text:style-name="P612" text:outline-level="2"><text:bookmark-start '
          'text:name="__RefHeading___Toc21491_2554033218"/>D<text:span '
          'text:style-name="T1163">P</text:span>ortal (a DTPBase)<text:bookmark-end '
          'text:name="__RefHeading___Toc21491_2554033218"/></text:h>'),
        patch(275, [
            (74, 'text:line-break/></text:span',
             '/text:span><text:line-break/><text:span text:style-name="T1163"/'),
            (191, '><text:tab/',
             ''),
            (410, '><text:line-break/></text:span',
             '/><text:line-break/><text:span text:style-name="T761"/'),
            (606, '><text:line-break/><text:line-break/',
             '/><text:line-break/><text:span text:style-name="T761"/><text:line-break/>'
             '<text:span text:style-name="T761"'),
            (824, 'text:line-break/',
             '/text:span><text:line-break/><text:span text:style-name="T761"'),
            (1308, 'text:line-break/',
             '/text:span><text:line-break/><text:span text:style-name="T761"'),
            (1529, 'text:line-break/><text:line-break/></text:span',
             '/text:span><text:line-break/><text:span text:style-name="T761"/>'
             '<text:line-break/><text:span text:style-name="T761"/'),
            (1675, '><text:line-break/>DTpX=-3.5;DTpZ=10'
             '<text:line-break/>DPortalTarget=&quot;+player+#88+@M-MySpecialAIs&quot;'
             '<text:line-break/></text:span><text:span text:style-name="T837">Tip'
             '</text:span><text:span text:style-name="T761"><text:line-break/>If you use '
             'the ScriptParams link and want a seamless transition, place the '
             'destination object ~3 units above the ground </text:span',
             '/'),
        ]),
        x('<text:p text:style-name="DSCode9"><text:span '
          'text:style-name="T761">DTpX=-3.5;DTpZ=10</text:span><text:line-break/>'
          '<text:span text:style-name="T761">DPortalTarget="+player+#88+@M-MySpecialAIs"'
          '</text:span></text:p>'),
        x('<text:p text:style-name="P353"><text:span text:style-name="T761"/><text:span '
          'text:style-name="T837">Tip</text:span><text:span text:style-name="T761"/>'
          '<text:line-break/><text:span text:style-name="T761">If you use the '
          'ScriptParams link and want a seamless transition, place the destination '
          'object ~3 units above the ground </text:span></text:p>'),
    ])


def sec_undercover_scripts() -> str:
    return ''.join([
        h('Undercover Scripts', 1, bm('undercover')),
        p('A small suite that lets the player move among AIs without being attacked — a '
          "disguise, a servant's uniform, a bribe. It is the least reviewed part of the "
          'framework; treat it as experimental.'),
        h('DImUndercover', 2, bm('dimundercover')),
        p('The control script. Put it on an inventory item; frobbing the item '
          '(~FrobInvEnd~, the default On message) toggles the disguise on and off, and '
          'dropping the item turns it off.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DImUndercoverTarget</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">@Human</text:span></text:p>'),
        desc('The AIs to affect.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DImUndercoverMode</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">9</text:span></text:p>'),
        desc('Bit flags, added together — see below.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DImUndercoverSight</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">6.5</text:span></text:p>'),
        desc('Vision-cone range left to the AIs in mode 2. Below 2 they are blinded '
             'completely.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DImUndercoverDeaf</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">2</text:span></text:p>'),
        desc('Hearing level used by mode 1.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DImUndercoverSelfLit</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">5</text:span></text:p>'),
        desc('Self-illumination given to the player while undercover, so an ignored '
             'player is still visible to you. 0 disables it.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DImUndercoverEnd</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">2</text:span></text:p>'),
        desc('Alertness at which an AI drops the disguise. Selects DNotSuspAI1, '
             'DNotSuspAI or DNotSuspAI3.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DImUndercoverAutoOff</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">0</text:span></text:p>'),
        desc('Adds the watchdog script to the AIs even without mode 8, so damage or an '
             'alarm signal ends the disguise.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DImUndercoverUseMetas</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">0</text:span></text:p>'),
        desc('Apply the |M-DUndercover1/2/4/8| metaproperties instead of writing AI '
             'properties directly. Use this when you want full control over what changes.'),
        term('`DImUndercoverPlayerFactor`'),
        desc('Suspicious Type written on the player by mode 8, on Thief 2.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DImUndercoverUseDif</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">0</text:span></text:p>'),
        desc('Adds the current difficulty to the value above.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DImUndercoverForgetMe</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">0</text:span></text:p>'),
        desc('Sets up an AI watch point so the AIs forget the player when he leaves the '
             'area, and creates AIWatchObj links in mode 8.'),
        p('Modes, added together:'),
        table(2,
            ['Value',
             'Effect'],
            ['|1|',
             'Reduced hearing.'],
            ['|2|',
             'Reduced vision.'],
            ['|4|',
             'No investigating.'],
            ['|8|',
             'The AIs join team 0 and, on Thief 2, the player becomes a suspicious '
             'object. This mode also installs the watchdog script.'],
            ['|16| and |32|',
             'Apply the |M-DUndercover16| / |M-DUndercover32| metaproperties, for '
             'whatever you want to put in them.']),
        p('Mode 9 — the default — is reduced hearing plus the team change.'),
        p('Modes 1, 2 and 4 are applied only to AIs whose alertness is below 2. An '
          'already alerted guard is not fooled.'),
        p("''Fixed in 0.81:'' the mode test used a bitwise OR where a bitwise AND was "
          'meant, so every mode always applied and `DImUndercoverMode` had no effect.'),
        h('DNotSuspAI, DNotSuspAI1, DNotSuspAI3', 2, bm('dnotsuspai')),
        p('The watchdog DImUndercover adds to each affected AI, in script slot 4. It '
          "restores the AI's original team and removes the undercover properties and "
          'metaproperties when the disguise should end: on an alarm signal, on damage '
          "dealt by the player, or when alertness reaches the class's maximum."),
        p('The number in the class name is that maximum. DNotSuspAI1 gives up at '
          'alertness 1, DNotSuspAI at 2, DNotSuspAI3 at 3, and `DImUndercoverEnd` picks '
          'which one is installed.'),
        p('The AI also answers an ~EndIgnore~ message with a lighter cleanup that '
          'restores the team only.'),
        h('DGoMissing', 2, bm('dgomissing')),
        p('Put this on a stealable object. When the player frobs it out of the world '
          '(~FrobWorldEnd~) it leaves a |MissingLoot| marker behind, as the stock '
          "|GoMissing| script does — but for the first two seconds the marker's "
          'Suspicious Type is |blood| rather than |missingloot|, so an AI that sees it '
          'reacts as sharply as if it had watched the theft. After two seconds it '
          'settles into the ordinary missing-loot reaction.'),
        h('DT2UndercoverWeapons.nut', 2, bm('undercoverweapons')),
        p('An optional companion file for Thief 2 holding |BlackJack|, |Sword| and '
          '|Arrow| scripts, written against the raw engine API. Include it in your '
          'mission if you use DImUndercover on T2 and want drawing a weapon to break the '
          'disguise. It is not built on DBaseTrap and is not a model for new scripts.'),
    ])


def sec_the_dfrom_source_fix() -> str:
    return ''.join([
        x('<text:p text:style-name="P334"><text:bookmark '
          'text:name="__RefHeading___D81_dfrom"/><text:span text:style-name="T1054">The '
          '_dFROM source fix:<text:line-break/>The engine sends a good number of '
          'messages with the source set to object 0, which makes <text:span '
          'text:style-name="Example">[source]</text:span> useless for exactly the '
          'messages you most want it for. <text:span '
          'text:style-name="Example">DSConfigDefault.nut</text:span> patches every '
          '<text:span text:style-name="Example">sScrMsg</text:span> subclass with an '
          'extra <text:span text:style-name="Example">_dFROM</text:span> slot holding '
          'the <text:span text:style-name="Emphasis">corrected</text:span> source, and '
          'the <text:span text:style-name="Parameter">[source]</text:span> operator '
          'reads it.<text:line-break/>That is why <text:span '
          'text:style-name="Example">[source]</text:span> resolves to the frobber for '
          '<text:span text:style-name="Message">FrobWorldEnd</text:span>, the colliding '
          'object for <text:span text:style-name="Message">PhysCollision</text:span>, '
          'the contained item for <text:span text:style-name="Message">Container'
          '</text:span>, the stimulus source for a stimulus message, the entered room '
          'for <text:span text:style-name="Message">ObjRoomTransit</text:span>, and so '
          'on. DSpy shows the <text:span text:style-name="Example">_dFROM</text:span> '
          'slot in its dump.</text:span></text:p>'),
    ])


def sec_further_in_the_config() -> str:
    return ''.join([
        patch(288, [
            (259, 'Coded_20_Hard',
             'T9001'),
        ]),
    ])


def sec_first_the_model_name() -> str:
    return ''.join([
        patch(294, [
            (25, 'P78',
             'P9142'),
            (68, '<text:tab/><text:tab/>',
             ' '),
            (390, '<text:tab/>',
             ''),
            (528, '<text:tab/>',
             ' '),
        ]),
    ])


def sec_actreact_stimulate_object_named() -> str:
    return ''.join([
        x('<text:p text:style-name="DSCode10"><text:span '
          'text:style-name="Source_20_Text"><text:span '
          'text:style-name="T761">ActReact.Stimulate(Object.Named("player"),"BashStim",20);/* '
          'now comes a new line</text:span></text:span><text:line-break/><text:span '
          'text:style-name="Source_20_Text"><text:span '
          'text:style-name="T761">*/DarkUI.TextMessage("String made by DCompileTrap");/*'
          '</text:span></text:span><text:line-break/><text:span '
          'text:style-name="Source_20_Text"><text:span '
          'text:style-name="T761">*/DarkGame.KillPlayer()</text:span></text:span>'
          '</text:p>'),
    ])


def sec_dautotxtrepl() -> str:
    return ''.join([
        h('DAutoTxtRepl', 2, bm('dautotxtrepl')),
        p('Editor tool. Bulk-replaces textures across a mission from the lookup tables '
          'in |DSConfigDefAutoTxt.nut| (|gDTexTable|, |gDModTable| and the '
          '|eDAutoTxtRepl| enum) — for converting a mission to a different texture '
          'family, or swapping a whole model set.'),
        term('`DAutoTxtReplMode`'),
        desc('When the object replaces its texture by itself: |0| only on ~TurnOn~, |1| also '
             'when it is created or reloaded in the editor, |2| also in the game. The default '
             'is |1|, or |2| if |kUseInGame| in the |eDAutoTxtRepl| enum is |1| or |2|. '
             '|DAutoTxtReplMode=1| keeps one object out of the game.'),
        term('`DAutoTxtReplType`'),
        desc('Restrict the replacement to one texture family.'),
        term('`DAutoTxtReplField`'),
        desc('Which property field to rewrite.'),
        p('In a CSV file, a row of |{field=value}| cells below |_TEXTURES_| builds one nested '
          'category, like |DBookWithSide|, and replaces it. A row that mixes plain and |{}| '
          'cells is skipped with an error.'),
        p("''Known limitation:'' sub-tables in the lookup tables are always overwritten "
          'rather than merged, and a |#| range that resolves to 0 is not handled.'),
        h('DEditorTrap', 2, bm('deditortrap')),
        p("Editor tool — ''use with caution.'' It reacts only to ~Create~ and ~test~, "
          "and it sends its messages ''immediately, in the editor'', so non-Squirrel "
          'scripts such as |NVLinkBuilder| or |NVMetaTrap| actually run while you are '
          'building. That is the point of it: it lets you drive those scripts at edit '
          'time.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DEditorTrapTarget</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">0</text:span></text:p>'),
        desc('Who to send to.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DEditorTrapRelay</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">null</text:span></text:p>'),
        desc('What to send.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DEditorTrapPending</text:span>   default: '
          '<text:span text:style-name="Parameter_20_Default">0</text:span></text:p>'),
        desc('Post the message instead, so it is delivered when game mode starts. '
             "''Every'' run — every |script_reload|, every exit from game mode — queues "
             'another one, and they are not cleaned up automatically. Check and clear '
             'them with |edit_scriptdata|, and switch the trap off after use.'),
        p('Its effects are permanent in the mission file. Save first.'),
        h('DTestTrap', 2, bm('dtesttrap')),
        p('Editor tool. Fires on ~Test~ (|script_test <objId>|) and gives you a scratch '
          'place to try things out. Its static |DumpTable(table)| prints any table, '
          'class or array recursively to the monolog, and |PrintAllConstants()| dumps '
          'the whole constant table.'),
        p("''Important:'' the framework's own debug paths call |DTestTrap.DumpTable| "
          'when `Debug` is on. If you ship a mission without |DScript_ModdingTools.nut|, '
          'keep `Debug` off in the release — or ship the file with it.'),
        h('DPerformanceTest', 2, bm('dperformancetest')),
        p('Editor tool for measuring how often a Squirrel expression runs in one second, '
          'with an optional second expression to compare against. Edit the expressions '
          'into the class body between the marked lines and fire it with |script_test|. '
          "Strip the framework's own debug prints before trusting a measurement."),
        h('DMyScript', 2, bm('dmyscript')),
        p('A template. It overrides |OnMessage| to run |DBaseFunction| once per name '
          'listed in its `DMyScript` parameter, which is how one object gets several '
          'independent parameter namespaces without using `Copies`. Copy it into your '
          'own file as a starting point.'),
        h('File & Blob Library', 1, bm('fileblob')),
        p('|DScript File&Blob.nut| is a standalone library for reading data out of files '
          'and for working with binary blobs. The `>` operator is built on it, and it '
          'can be used on its own — it does not need the rest of DScript.'),
        p("Files are ''streamed'' from the OS, so editing a file changes what a script "
          'reads without a reload. That is how the in-game log overlay tails '
          '|monolog.txt|.'),
        h('dfile', 2, bm('dfile')),
        p('|dfile(filename, path = "")| opens a file for reading. Its interesting method '
          'is |getParam(keyname, ...)|, the function behind the `>` operator: find a '
          'key, then return the value that follows it.'),
        p("''Known limitation:'' with Windows (CRLF) line endings the read position "
          'gains one character per line, so a value spanning a line break can come back '
          'shifted. Unix (LF) files are read correctly.'),
        h('dblob', 2, bm('dblob')),
        p('|dblob| is a blob that also behaves like a string. It combines the blob and '
          'file primitives (|seek|, |readn|, |writec|) with string operations (|slice|, '
          '|find|, |+|) and the same |getParam| search.'),
        p('Construction: |dblob("string")| stores the characters, |dblob(blob)| wraps a '
          'real blob, |dblob(file)| reads from the current file position, and '
          '|dblob.open(file, path)| reads a file whole. |+| concatenates into a new '
          'blob; |*| appends in place and is much faster.'),
        h('dCSV', 2, bm('dcsv')),
        p('|dCSV(source, useFirstColumnAsKey, separator, delimiter, commentstring, '
          'streamFile)| parses a delimited table out of a file, string or blob. With a '
          'row key it becomes a table of rows; without one, an array. The defaults are '
          "tab-separated with |//| comments, which matches the engine's own dump files."),
        h('DPersistentSave, DPersistentSaveSimple (a DRelayTrap)', 2, bm('dpersistentsave')),
        p("Campaign-persistent state that survives ''outside'' the save game, so a "
          'choice made in mission 2 can still be seen in mission 8, or in a replay. Both '
          'write a |.dsav| file next to the installation.'),
        p('DPersistentSaveSimple records that a single event happened: on TurnOn it '
          'dumps a marker file, and at every mission start it relays its ~TOn~ messages '
          'if that file exists.'),
        term('`DPersistentSaveSimpleEventName`'),
        desc('Name of the marker file.'),
        x('<text:p text:style-name="Parameter_20_Term"><text:span '
          'text:style-name="Parameter">DPersistentSaveSimpleClearAtNewGame</text:span>   '
          'default: <text:span text:style-name="Parameter_20_Default">1</text:span>'
          '</text:p>'),
        desc('Tie the file to the current playthrough by stamping it with a timestamp '
             'taken at mission start, so a new game starts clean. Set to 0 for a marker '
             'that outlives every playthrough.'),
        p('DPersistentSave is the general form: a shared handler keeps a table of '
          'numbered events, each holding a small value.'),
        term('`DPersistentSaveEventID`'),
        desc('The event slot, 1 to 57.'),
        term('`DPersistentSaveData`'),
        desc('The value to store, 0 to 15.'),
        term('`DPersistentSaveDataMatch`'),
        desc('Only act when the stored value matches this.'),
        term('`DPersistentSaveAllowNewGame`'),
        desc('Whether the stored data is honoured in a fresh campaign.'),
        p("''Read the Known-issues section before using these.'' The whole chain was "
          'non-functional at 0.80. The fixes are in 0.81, but they have not been run.'),
        h('Configuration files', 1, bm('config')),
        x('<text:p text:style-name="Text_20_body">Three layers, applied in filename '
          'order. Later files win, which is why you <text:span '
          'text:style-name="Strong_20_Emphasis">never edit the first one</text:span>:'
          '</text:p>'),
        term('|DSConfigDefault.nut|'),
        x('<text:p text:style-name="Parameter_20_Description">Ship defaults, the '
          '<text:span text:style-name="Example">eDQVarType</text:span> / <text:span '
          'text:style-name="Example">eSeparator</text:span> / <text:span '
          'text:style-name="Example">eAlarmSignals</text:span> enums, the <text:span '
          'text:style-name="Example">MissionConstants</text:span> table, and the '
          '<text:span text:style-name="Example">_dFROM</text:span> message patch. '
          '<text:span text:style-name="Strong_20_Emphasis">Read it, do not edit it.'
          '</text:span></text:p>'),
        term('|DSConfigFix.nut|'),
        desc('Fixes that apply to a whole mod or campaign.'),
        term('|DSConfigMyFM.nut|'),
        desc("Your mission's overrides. This is the file you edit; it ships as a stub "
             'showing the syntax.'),
        p('A constant is overridden by re-declaring it, for example |const kUseIngameLog '
          '= false|. The ones worth knowing:'),
        x('<table:table table:name="DSTable3" table:style-name="DSTable3">'
          '<table:table-column table:style-name="DSTable3.A"/><table:table-column '
          'table:style-name="DSTable3.B"/><table:table-header-rows><table:table-row>'
          '<table:table-cell table:style-name="DSTable3.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Heading">Constant</text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable3.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Heading">What it '
          'does</text:p></table:table-cell></table:table-row></table:table-header-rows>'
          '<table:table-row><table:table-cell table:style-name="DSTable3.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="T9001">kUseIngameLog</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable3.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">true, '
          'false, or a <text:span text:style-name="Example">"X / Y"</text:span> position '
          'string. Draws the tail of the log on screen, in the editor and in the game.'
          '</text:p></table:table-cell></table:table-row><table:table-row>'
          '<table:table-cell table:style-name="DSTable3.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:span '
          'text:style-name="T9001">kGameLogAlpha</text:span></text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable3.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents">How dark the log background is. 0 '
          'is off, 255 is opaque.</text:p></table:table-cell></table:table-row>'
          '<table:table-row><table:table-cell table:style-name="DSTable3.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="T9001">kDisplayTotalLoot</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable3.A1" '
          'office:value-type="string"><text:p '
          'text:style-name="Table_20_Contents">Enables LootSounds\' running loot total.'
          '</text:p></table:table-cell></table:table-row><table:table-row>'
          '<table:table-cell table:style-name="DSTable3.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:span '
          'text:style-name="T9001">kDAddScriptViaLink</text:span></text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable3.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents">false by default. On NewDark T2 v1.28 / SS2 v2.49 and newer, DAddScript adds its script as a &quot;Script&quot; link instead of writing script slot 4, so it no longer collides with other scripts there; older engines keep using the slot. Experimental until checked in DromEd.'
          '</text:p></table:table-cell></table:table-row><table:table-row>'
          '<table:table-cell table:style-name="DSTable3.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:span '
          'text:style-name="T9001">kDDirectorLockMovement</text:span></text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable3.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents">false by default. On NewDark T2 v1.28 / SS2 v2.49 and newer, DDirector stops the player from walking during a camera ride (not with Freelook or AllowCancel=2). Experimental until checked in DromEd.'
          '</text:p></table:table-cell></table:table-row><table:table-row>'
          '<table:table-cell table:style-name="DSTable3.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:span '
          'text:style-name="T9001">kDInvMasterExtraInfo</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable3.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">How '
          'much DInventoryMaster labels its items.</text:p></table:table-cell>'
          '</table:table-row><table:table-row><table:table-cell '
          'table:style-name="DSTable3.A1" office:value-type="string"><text:p '
          'text:style-name="Table_20_Contents"><text:span '
          'text:style-name="T9001">kDSpyPhysRegister</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable3.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">Which '
          'physics messages DSpy enables on its object.</text:p></table:table-cell>'
          '</table:table-row><table:table-row><table:table-cell '
          'table:style-name="DSTable3.A1" office:value-type="string"><text:p '
          'text:style-name="Table_20_Contents"><text:span '
          'text:style-name="T9001">kEnableDistanceOperator</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable3.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">Turns '
          'the <text:span text:style-name="Parameter">{</text:span> distance filter on '
          'or off globally.</text:p></table:table-cell></table:table-row>'
          '<table:table-row><table:table-cell table:style-name="DSTable3.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="T9001">kReplaceQVarOperatorWith</text:span>'
          '</text:p></table:table-cell><table:table-cell table:style-name="DSTable3.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">The '
          'variable the difficulty substitution reads. <text:span '
          'text:style-name="Coded_20_Soft"><text:span '
          'text:style-name="Example">DebugDifficulty</text:span></text:span> by default, '
          'so you can test the other difficulties.</text:p></table:table-cell>'
          '</table:table-row><table:table-row><table:table-cell '
          'table:style-name="DSTable3.A1" office:value-type="string"><text:p '
          'text:style-name="Table_20_Contents"><text:span '
          'text:style-name="T9001">kSharedBinTable</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable3.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">Name '
          'of the binary campaign table used by the § operator and the scalar-campaign '
          'QVar tier.</text:p></table:table-cell></table:table-row><table:table-row>'
          '<table:table-cell table:style-name="DSTable3.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:span '
          'text:style-name="T9001">kResetCountMsg</text:span></text:p></table:table-cell>'
          '<table:table-cell table:style-name="DSTable3.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents">The message that resets '
          '<text:span text:style-name="Parameter">Count</text:span>. <text:span '
          'text:style-name="Coded_20_Soft"><text:span '
          'text:style-name="Example">ResetCount</text:span></text:span> by default, to '
          'match NVScript.</text:p></table:table-cell></table:table-row><table:table-row>'
          '<table:table-cell table:style-name="DSTable3.A1" office:value-type="string">'
          '<text:p text:style-name="Table_20_Contents"><text:span '
          'text:style-name="T9001">dRequiredVersion</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable3.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">The '
          'DScript version your mission needs. Players on an older build get a warning '
          'at mission start.</text:p></table:table-cell></table:table-row>'
          '<table:table-row><table:table-cell table:style-name="DSTable3.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="T9001">dHelloMessage</text:span> and the '
          '<text:span text:style-name="Example">dsnohello</text:span> config var</text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable3.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">The '
          'editor greeting.</text:p></table:table-cell></table:table-row>'
          '<table:table-row><table:table-cell table:style-name="DSTable3.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">'
          '<text:span text:style-name="T9001">MissionConstants</text:span></text:p>'
          '</table:table-cell><table:table-cell table:style-name="DSTable3.A1" '
          'office:value-type="string"><text:p text:style-name="Table_20_Contents">A '
          'table of your own named values — and functions — that the <text:span '
          'text:style-name="Parameter">$</text:span> operator falls back to when no '
          'Quest Variable of that name exists. The cheapest way to give a mission its '
          'own tunable constants without another <text:span '
          'text:style-name="Example">.nut</text:span> file.</text:p></table:table-cell>'
          '</table:table-row></table:table>'),
    ])


def sec_the_difference_between_the() -> str:
    return ''.join([
        patch(305, [
            (559, 'userparams()',
             '<text:span text:style-name="Example">userparams()</text:span>'),
        ]),
        patch(306, [
            (973, 'DGetAllDescendants',
             '<text:span text:style-name="Example">DGetAllDescendants</text:span>'),
        ]),
        patch(307, [
            (112, 'DCheckString',
             '<text:span text:style-name="Example">DCheckString</text:span>'),
        ]),
        patch(308, [
            (112, 'DGetParam',
             '<text:span text:style-name="Example">DGetParam</text:span>'),
            (1379, 'userparams()',
             '<text:span text:style-name="Example">userparams()</text:span>'),
            (2070, 'DCheckString',
             '<text:span text:style-name="Example">DCheckString</text:span>'),
            (2304, 'DGetParamRaw',
             '<text:span text:style-name="Example">DGetParamRaw</text:span>'),
        ]),
        patch(309, [
            (230, 'DGetStringParam',
             '<text:span text:style-name="Example">DGetStringParam</text:span>'),
            (1851, 'DGetParam',
             '<text:span text:style-name="Example">DGetParam</text:span>'),
            (2022, 'DCheckString',
             '<text:span text:style-name="Example">DCheckString</text:span>'),
            (2243, 'DGetAllDescendants',
             '<text:span text:style-name="Example">DGetAllDescendants</text:span>'),
        ]),
    ])


def sec_string_darraytostring_array_separator() -> str:
    return ''.join([
        patch(311, [
            (183, '<text:tab/>',
             ''),
            (303, 'DArrayToString',
             '<text:span text:style-name="Example">DArrayToString</text:span>'),
            (476, 'Seperator',
             'Separator'),
            (1317, 'DGetTimerData',
             '<text:span text:style-name="Example">DGetTimerData</text:span>'),
            (1664, 'Coded_20_Hard',
             'T9001'),
        ]),
        patch(312, [
            (93, '<text:tab/>',
             ''),
            (308, 'DSetTimerData',
             '<text:span text:style-name="Example">DSetTimerData</text:span>'),
            (539, '<text:tab/>',
             ''),
            (1396, '<text:tab/><text:tab/>',
             ''),
        ]),
    ])


def sec_local_array_dgettimerdata_message() -> str:
    return ''.join([
        patch(318, [
            (30, '><text:tab/',
             ''),
            (265, 'P627',
             'DSCode11'),
            (506, '><text:line-break/></text:span',
             '/><text:line-break/><text:span text:style-name="T1205"/'),
            (773, '><text:line-break/></text:span><text:span text:style-name="T1205">loval',
             '/><text:line-break/><text:span text:style-name="T1205"/><text:span '
             'text:style-name="T1205">local'),
            (1008, '><text:line-break/></text:span><text:span text:style-name="T1205">'
             '<text:line-break/></text:span',
             '/><text:line-break/><text:span text:style-name="T1205"/><text:span '
             'text:style-name="T1205"/><text:line-break/><text:span '
             'text:style-name="T1205"/'),
            (1386, '><text:line-break/></text:span',
             '/><text:line-break/><text:span text:style-name="T1205"/'),
            (1518, 'P627',
             'DSCode11'),
            (1594, 'P627',
             'DSCode11'),
            (1686, 'P627',
             'DSCode11'),
            (1835, 'P627',
             'DSCode11'),
            (1911, 'P627',
             'DSCode11'),
            (2003, '><text:line-break/></text:span',
             '/><text:line-break/><text:span text:style-name="T1205"/'),
            (2183, '“',
             '"'),
            (2233, '”',
             '"'),
        ]),
    ])


def sec_but_now_let_me() -> str:
    return ''.join([
        patch(320, [
            (1104, 'SetData',
             '<text:span text:style-name="Example">SetData</text:span>'),
        ]),
    ])


def sec_we_would_need_to() -> str:
    return ''.join([
        patch(322, [
            (88, 'SetOneShotTimer',
             '<text:span text:style-name="Example">SetOneShotTimer</text:span>'),
            (172, 'SetData',
             '<text:span text:style-name="Example">SetData</text:span>'),
            (521, 'SetTimedMessage(2)',
             '<text:span text:style-name="Example">SetTimedMessage(2)</text:span>'),
        ]),
    ])


def sec_the_dscripthandler_instance_can() -> str:
    return ''.join([
        x('<text:p text:style-name="P365"><text:span text:style-name="T1127">The '
          'DScriptHandler Instance can be accessed by </text:span><text:span '
          'text:style-name="Squirrel_20_Heading"><text:span text:style-name="T1127">::'
          '<text:span text:style-name="Example">DHandler</text:span></text:span>'
          '</text:span>, <text:span text:style-name="T1131">the concrete object via '
          '</text:span><text:span text:style-name="Squirrel_20_Function">::D</text:span>'
          '<text:span text:style-name="Squirrel_20_Function"><text:span '
          'text:style-name="T1175">H</text:span></text:span><text:span '
          'text:style-name="Squirrel_20_Function">andler.self</text:span>.</text:p>'),
    ])


def sec_dhandler_perframe_register() -> str:
    return ''.join([
        patch(330, [
            (248, 'DHandler.PerFrame_Register',
             '<text:span text:style-name="Example">DHandler</text:span>.<text:span '
             'text:style-name="Example">PerFrame_Register</text:span>'),
            (936, 'DHandler.PerMidFrame_Register',
             '<text:span text:style-name="Example">DHandler</text:span>.<text:span '
             'text:style-name="Example">PerMidFrame_Register</text:span>'),
        ]),
        x('<text:p text:style-name="P367"><text:span text:style-name="T1132">This '
          'returned unique LinkID is like a key and savegame persistent (</text:span>'
          '<text:span text:style-name="Squirrel_20_Function"><text:span '
          'text:style-name="Example">SetData</text:span></text:span><text:span '
          'text:style-name="T1129">) and used to deregister the object again and to '
          'associate it with the correct script after reload.</text:span></text:p>'),
        patch(332, [
            (117, 'DHandler.PerFrame_ReRegister',
             '<text:span text:style-name="Example">DHandler</text:span>.<text:span '
             'text:style-name="Example">PerFrame_ReRegister</text:span>'),
            (406, 'DHandler.PerMidFrame_ReRegister',
             '<text:span text:style-name="Example">DHandler</text:span>.<text:span '
             'text:style-name="Example">PerMidFrame_ReRegister</text:span>'),
        ]),
        patch(333, [
            (117, 'DHandler',
             '<text:span text:style-name="Example">DHandler</text:span>'),
            (234, 'ReRegisterWithKey',
             '<text:span text:style-name="Example">ReRegisterWithKey</text:span>'),
        ]),
        x('<text:p text:style-name="P471"><text:span '
          'text:style-name="Squirrel_20_Heading">::</text:span><text:span '
          'text:style-name="Squirrel_20_Heading"><text:span text:style-name="T1130">'
          '<text:span text:style-name="Example">DHandler</text:span>.<text:span '
          'text:style-name="Example">Per[Mid]Frame_DeRegister</text:span>(</text:span>'
          '</text:span><text:span text:style-name="Squirrel_20_Heading"><text:span '
          'text:style-name="T191">this</text:span></text:span><text:span '
          'text:style-name="Squirrel_20_Heading"><text:span text:style-name="T1130">)'
          '<text:line-break/></text:span></text:span><text:span '
          'text:style-name="T1133">This deregisters a script from doing their '
          'FrameUpdate function.</text:span></text:p>'),
        patch(335, [
            (178, 'DHandler.DeRegisterAll',
             '<text:span text:style-name="Example">DHandler</text:span>.<text:span '
             'text:style-name="Example">DeRegisterAll</text:span>'),
            (623, 'DHandler',
             '<text:span text:style-name="Example">DHandler</text:span>'),
        ]),
        patch(336, [
            (465, 'DHandler.AmIRegistered',
             '<text:span text:style-name="Example">DHandler</text:span>.<text:span '
             'text:style-name="Example">AmIRegistered</text:span>'),
        ]),
        x('<text:p text:style-name="P366"><text:span text:style-name="T3">How does it '
          'work?<text:line-break/></text:span><text:span '
          'text:style-name="T1134">PerFrame – get’s the frame change via the PostMessage '
          'queue, which are sent at the begging of a frame.<text:line-break/>PerMidFrame '
          '– via a <text:span text:style-name="Example">OverlayHandler::DrawHUD()'
          '</text:span>, which is also called per frame but a little b</text:span>i'
          '<text:span text:style-name="T1134">t later.</text:span></text:p>'),
        x('<text:p text:style-name="P364"><text:span text:style-name="T1134">...and why '
          'two ways?<text:line-break/>At the time of the PerFrame action not everything '
          'has internally been updated: </text:span><text:span '
          'text:style-name="Squirrel_20_Heading"><text:span text:style-name="T1134">'
          '<text:span text:style-name="Example">Camera.GetFacing()</text:span>'
          '</text:span></text:span> <text:span text:style-name="T1134">still returns the '
          'data from the frame before!<text:line-break/>During PerMidFrame this data has '
          'been updated.<text:line-break/>Strictly PerMidFrame is still very close to '
          'the beginning of a frame.</text:span></text:p>'),
    ])


def sec_a_smaller_thing_this() -> str:
    return ''.join([
        patch(340, [
            (216, 'PlayerID',
             '<text:span text:style-name="Example">PlayerID</text:span>'),
            (370, '“player”',
             '"player"'),
            (533, 'PlayerID',
             '<text:span text:style-name="Example">PlayerID</text:span>'),
        ]),
    ])


def sec_therefore_if_you_use() -> str:
    return ''.join([
        p('Therefore if you use any of these handlers think about if you should add a '
          'base.On[ThatMessage] in your function. As a little side note if there is a '
          'normal message handler |OnMessage()| will not be called for that message.', 'P350'),
        patch(345, [
            (266, 'constructor()',
             '<text:span text:style-name="Example">constructor()</text:span>'),
            (527, 'base.constructor()',
             '<text:span text:style-name="Example">base.constructor()</text:span>'),
            (706, 'OnBeginScript()',
             '<text:span text:style-name="Example">OnBeginScript()</text:span>'),
            (857, 'DHandler',
             '<text:span text:style-name="Example">DHandler</text:span>'),
            (1004, 'OnTimer()',
             '<text:span text:style-name="Example">OnTimer()</text:span>'),
            (1405, 'base.OnTimer()',
             '<text:span text:style-name="Example">base.OnTimer()</text:span>'),
            (1671, 'OnMessage()',
             '<text:span text:style-name="Example">OnMessage()</text:span>'),
            (2263, 'FrameUpdate(script)',
             '<text:span text:style-name="Example">FrameUpdate(script)</text:span>'),
            (2437, 'DHandler',
             '<text:span text:style-name="Example">DHandler</text:span>'),
            (3325, 'Coded_20_Soft',
             'T9002'),
            (3595, 'OnDPingBack()',
             '<text:span text:style-name="Example">OnDPingBack()</text:span>'),
            (3936, 'OnEndScript()',
             '<text:span text:style-name="Example">OnEndScript()</text:span>'),
            (4061, 'DHandler.<text:span text:style-name="T1182">DeRegisterAll',
             '<text:span text:style-name="Example">DHandler</text:span>.<text:span '
             'text:style-name="T1182"><text:span text:style-name="Example">DeRegisterAll'
             '</text:span>'),
        ]),
    ])


def sec_dcountcapacheck_script_name_design() -> str:
    return ''.join([
        patch(349, [
            (113, 'DCountCapaCheck',
             '<text:span text:style-name="Example">DCountCapaCheck</text:span>'),
            (467, 'DCapacitorCheck',
             '<text:span text:style-name="Example">DCapacitorCheck</text:span>'),
            (649, 'DCheckParameters',
             '<text:span text:style-name="Example">DCheckParameters</text:span>'),
        ]),
    ])


def sec_repeatforcopies() -> str:
    return ''.join([
        patch(358, [
            (492, 'callee()',
             '<text:span text:style-name="Example">callee()</text:span>'),
            (1794, '“Copies”',
             '"Copies"'),
        ]),
        patch(359, [
            (204, '”ParamName”',
             '"ParamName"'),
            (680, 'P627',
             'DSCode11'),
            (795, 'P627',
             'DSCode11'),
            (883, 'P627',
             'DSCode11'),
            (975, 'T1207',
             'T1208'),
            (1089, 'P627',
             'DSCode11'),
            (1165, 'P627',
             'DSCode11'),
            (1334, 'P627',
             'DSCode11'),
            (1535, 'T1207',
             'T1208'),
            (1709, 'P627',
             'DSCode11'),
            (2022, 'P627',
             'DSCode11'),
            (2226, 'P627',
             'DSCode11'),
            (2457, 'P627',
             'DSCode11'),
            (2670, 'T1207',
             'T1208'),
            (2732, '”Param”))</text:span></text:p><text:p',
             '"Param"))</text:span></text:p><text:p text:style-name="DSCode11"'),
            (2902, '',
             ' text:style-name="DSCode11"'),
            (3314, '',
             ' text:style-name="DSCode11"'),
            (3626, '',
             ' text:style-name="DSCode11"'),
            (3872, '',
             ' text:style-name="DSCode11"'),
            (4071, 'P627',
             'DSCode11'),
            (4217, 'P627',
             'DSCode11'),
            (4293, 'P627',
             'DSCode11'),
        ]),
        x('<text:h text:style-name="P485" text:outline-level="3"><text:span '
          'text:style-name="Squirrel_20_Heading"><text:span text:style-name="T193">'
          '<text:span text:style-name="Example">callee()</text:span></text:span>'
          '</text:span> <text:span text:style-name="T1184">is automatically the current '
          'function, you could replace it with the functions name but can cause unwanted '
          'behaviors if base and child share functions with the same name.</text:span>'
          '</text:h>'),
    ])


def sec_drelaymessages_on_or_off() -> str:
    return ''.join([
        patch(362, [
            (114, 'DRelayMessages',
             '<text:span text:style-name="Example">DRelayMessages</text:span>'),
        ]),
        patch(363, [
            (1131, 'DSendMessage',
             '<text:span text:style-name="Example">DSendMessage</text:span>'),
            (1439, 'DSendMessage',
             '<text:span text:style-name="Example">DSendMessage</text:span>'),
        ]),
        patch(364, [
            (80, 'DSendMessage',
             '<text:span text:style-name="Example">DSendMessage</text:span>'),
        ]),
    ])


def sec_known_issues_at_0() -> str:
    return ''.join([
        h('Known issues at 0.81', 2, bm('knownissues')),
        p('0.81 is pre-alpha. Two static reviews confirmed 141 defects across the '
          'framework and the individual scripts. The fixes are in this release, but '
          "''none of them has been verified at runtime''. What follows is what to watch "
          'for. If your problem is not listed, that does not mean the feature works — it '
          'may only mean nobody has looked at it yet.'),
        p("''Still broken''"),
        x('<text:list text:style-name="L1"><text:list-item><text:p '
          'text:style-name="Text_20_body"><text:span text:style-name="Example">set dhelp'
          '</text:span> is an empty stub, and the editor greeting is gated behind a '
          'version higher than this one, so it never appears.</text:p></text:list-item>'
          '<text:list-item><text:p text:style-name="Text_20_body">The <text:span '
          'text:style-name="Parameter">&gt;</text:span> file operator has no FM-relative '
          'path resolution.</text:p></text:list-item><text:list-item><text:p '
          'text:style-name="Text_20_body"><text:span '
          'text:style-name="Parameter">DRayAttach</text:span>, and <text:span '
          'text:style-name="Parameter">DArmAttachmentUseObject</text:span> modes 2 and '
          '3, are documented but unfinished — the author labels the latter experimental.'
          '</text:p></text:list-item><text:list-item><text:p '
          'text:style-name="Text_20_body"><text:span '
          'text:style-name="Parameter">DSubInventoryRemoveIfEmpty</text:span> was '
          'implemented and then discontinued.</text:p></text:list-item><text:list-item>'
          '<text:p text:style-name="Text_20_body"><text:span '
          'text:style-name="Example">DScript_ModdingTools.nut</text:span> has never been '
          'reviewed line by line, and neither has the undercover suite beyond its '
          'tracked bugs.</text:p></text:list-item></text:list>'),
        p("''Fixed in 0.81, but unverified.'' All of these were confirmed broken in 0.80 "
          'and are the first places to look when something misbehaves: the `]` links '
          'operator and `==` conditions; `&<LinkType` net traversal; the `/` ping-back '
          'chain; QVar writes for the non-integer storage tiers; DTrigQVar subscribing '
          'at all; DHitScanTrap in both directions; DRay on the second TurnOn; the '
          'persistence chain; DTeleportPlayerTrap, DTPBase and DPortal destinations; '
          "DImUndercover's mode flags; `DDrunkPlayerTrap`'s fades; DAddScript's slot "
          "check; DDirector; DObjectPanTo's viewer list; the per-mid-frame subsystem "
          'refusing to re-attach; and DHudObject / DHudCompass rotation. DHub was '
          'rewritten from scratch (see its section) and needs the most testing.'),
        p("''Rules of thumb for the alpha''"),
        x('<text:list text:style-name="L1"><text:list-item><text:p '
          'text:style-name="Text_20_body">Treat every TurnOff and cleanup path as '
          'unverified. They are systematically weaker than the TurnOn paths.</text:p>'
          '</text:list-item><text:list-item><text:p text:style-name="Text_20_body">'
          '<text:span text:style-name="Parameter">Count</text:span> and <text:span '
          'text:style-name="Parameter">Capacitor</text:span> data is initialised in the '
          'editor, so objects created at runtime do not get counters. Put <text:span '
          'text:style-name="Example">script_reload</text:span> in your <text:span '
          'text:style-name="Example">GameMode.cmd</text:span> so the data is refreshed '
          'before you enter game mode.</text:p></text:list-item><text:list-item><text:p '
          'text:style-name="Text_20_body">System Shock 2 support has open gaps the '
          'author marked <text:span text:style-name="Example">#HELP ME</text:span>: the '
          'log filename, whether <text:span text:style-name="Example">taglist_vals.txt'
          '</text:span> exists, and how the contain messages are generated. Treat V2 on '
          'SS2 as untested.</text:p></text:list-item><text:list-item><text:p '
          'text:style-name="Text_20_body">Set <text:span '
          'text:style-name="Parameter_20_Example">[ScriptName]Debug=1</text:span> on the '
          "object to get the framework's own stage-by-stage trace in <text:span "
          'text:style-name="Example">monolog.txt</text:span> / <text:span '
          'text:style-name="Example">Thief2.log</text:span>. It is the fastest way to '
          'find out why a trap did not fire.</text:p></text:list-item></text:list>'),
        p("Please report anything not listed here, with the object's Design Note, the "
          'game (T1/T2/SS2) and the relevant tail of the log.'),
        h('What changed since 0.71', 2, bm('changelog')),
        term("''New scripts''"),
        desc('DTrigger, DTrapSetQVar, DTrigQVar, DTrapDeleteQVar, DStackToQVar, '
             'DModelByCount, DImUndercover, DNotSuspAI and its 1 / 3 variants, '
             'DGoMissing, DInventoryMaster, DSubInventory, DUseInventoryMaster, '
             'DInventoryDummy, LootSounds, DTweqDevice, DDirector, DPersistentSave, '
             'DPersistentSaveSimple, DAutoTxtRepl, DEditorTrap, DTestTrap, '
             'DPerformanceTest, DMyScript.'),
        term("''Renamed''"),
        desc('|DFocusObject| is now DObjectFaceTarget, and |DFocusOverTime| is now '
             'DObjectPanTo. Same classes, new names.'),
        term("''Re-based''"),
        desc('DHitScanTrap, DObjectPanTo and DRenameItem are DTriggers now rather than '
             'plain DRelayTraps, so their T-side parameters have their own timing.'),
        term("''Split''"),
        desc('The old single |DScript.nut| became |DScript Core.nut| plus the companion '
             'files listed under Installation. The v0.42a monolith and '
             '|DSEditorScripts.nut| were removed — they used to shadow the V2 classes, '
             'because they sorted later in the load order.'),
        term("''Copies beyond 9''"),
        x('<text:p text:style-name="Parameter_20_Description">The copy suffix is parsed '
          'as a whole number now, so <text:span '
          'text:style-name="Parameter_20_Example">{Copies}=12</text:span> works. It used '
          'to walk off the end of the digits into <text:span text:style-name="Example">:'
          '</text:span> and <text:span text:style-name="Example">;</text:span>.</text:p>'),
        term("''T-side Count and Capacitor''"),
        desc('`{TCount}`, `{TCapacitor}`, `{TOnCapacitor}`, `{TOffCapacitor}` and '
             '`{TCapacitorFalloff}` now gate the outgoing messages of a DTrigger and of '
             'every script based on it, copies included. Before, they were silently '
             'ignored. A mission that carries one of these keys will behave differently '
             'after the update — check such Design Notes. Unverified in DromEd.'),
        term("''Ping-back chains''"),
        x('<text:p text:style-name="Parameter_20_Description">An object whose DScript '
          'answers a <text:span text:style-name="Parameter">DPingBack</text:span> with '
          '<text:span text:style-name="Parameter_20_Example">OnDPingBack=[null]'
          '</text:span> or with a <text:span text:style-name="Example">\\</text:span> '
          'reply is no longer added to the result of a <text:span '
          'text:style-name="Example">//</text:span> chain itself; a <text:span '
          'text:style-name="Example">\\</text:span> reply adds only its own object set '
          '(it used to add character codes). Objects without scripts stay in the chain. '
          'Unverified in DromEd.</text:p>'),
        term("''DTrigQVar names''"),
        desc('A name matches a Quest Variable exactly (case does not matter); |alarm| no '
             'longer reacts to a variable |a|. A copy with its own `{Name}` now fires '
             'for its variable even when the base script listens to a different one — '
             'such copies never ran before. Unverified in DromEd.'),
        term("''FailChance''"),
        x('<text:p text:style-name="Parameter_20_Description"><text:span '
          'text:style-name="Parameter_20_Example">{FailChance}=N</text:span> now fails '
          'exactly N % of the time; it used to fail N+1 times in 101 (1 % behaved like 2 '
          '%).</text:p>'),
        term("''Empty values''"),
        x('<text:p text:style-name="Parameter_20_Description">A parameter written with '
          'an empty value (<text:span text:style-name="Parameter_20_Example">{Condition}='
          '</text:span> or <text:span '
          'text:style-name="Parameter_20_Example">{Condition}=""</text:span>) is an '
          'author error. DromEd reports every such key once with an ERROR line when the '
          'script loads. At run time an empty condition blocks its direction and an '
          'empty <text:span text:style-name="Parameter">{ExclusiveMessage}</text:span> '
          'blocks nothing; both used to raise an error on every message. To say '
          '\'nothing\', write <text:span text:style-name="Example">[null]</text:span>.'
          '</text:p>'),
        term("''Non-integer Quest Variables''"),
        x('<text:p text:style-name="Parameter_20_Description"><text:span '
          'text:style-name="Example">$name</text:span> and <text:span '
          'text:style-name="Example">_name_</text:span> now read float, string, vector '
          'and table Quest Variables too; before they saw only the engine integers. A '
          'float written onto an existing integer Quest Variable (<text:span '
          'text:style-name="Parameter_20_Example">{Operation}=VAL + 0.5</text:span>) '
          'used to create a second copy that <text:span text:style-name="Example">$name'
          '</text:span> did not see; now it stays one integer variable, rounded half '
          'away from zero, with a WARNING; <text:span text:style-name="Example">true'
          '</text:span>/<text:span text:style-name="Example">false</text:span> are '
          'stored as 1/0 with an INFO line. Strings, vectors, tables, null and floats '
          'outside the integer range are refused there with an ERROR. A save that '
          'already holds both copies reads the integer one. A DTrigQVar listens to the '
          'engine variable whatever its <text:span text:style-name="Parameter">{Type}'
          '</text:span>. In <text:span text:style-name="Example">$name</text:span> such '
          'a variable now beats a config variable or a <text:span '
          'text:style-name="Example">MissionConstants</text:span> entry of the same '
          'name, and in <text:span text:style-name="Example">_..._</text:span> a bare '
          'word that is not a local or global variable reads it instead of staying a '
          'word. Unverified in DromEd.</text:p>'),
        term("''File operator fields''"),
        desc('An empty field in the |>| operator now skips that field: '
             '|>strings/>file.txt>Key>>1,0| reads from the start of the file with no '
             'offset. Before, the empty field vanished and the fields after it moved up '
             'one place. So a doubled |>| now counts: |>[me]>>objnames| used to read the '
             'name and is a format error now; write |>[me]>objnames|. Unverified in '
             'DromEd.'),
        term("''Vectors''"),
        desc('A closing |>| is accepted: |<0.6, 0, -70>| and |<0.6, 0, -70| both parse. '
             'An empty component is 0 and keeps its place: |<1,,3>| is |(1, 0, 3)|; it '
             'used to lose the middle field. In a |{| box, |(5,,5)| leaves the y axis '
             'unchecked. |{>(x,y,z)| now keeps every object outside the box; it used to '
             'drop one that was inside on any single axis, so it kept only objects '
             'outside on all of them. Unverified in DromEd.'),
        term("''HUD and facing rotation''"),
        x('<text:p text:style-name="Parameter_20_Description">DHudObject, DHudCompass, '
          'DObjectFaceTarget and DObjectPanTo take <text:span '
          'text:style-name="Parameter_20_Example">{ExactRotation}=1</text:span> to '
          'compose rotations exactly; the default 0 keeps the original arithmetic. '
          'Unverified in DromEd.</text:p>'),
        term("''Requirements''"),
        desc('The framework needs script API version 11 — NewDark T2 v1.27 / SS2 v2.48 '
             'or newer — and says so at load time.'),
    ])


def sec_others() -> str:
    return ''.join([
        x('<text:h text:style-name="P623" text:outline-level="4">Others</text:h>'),
    ])


def toc_status_of_this_release() -> str:
    return ''.join([
        toc_entry('Status of this release', '__RefHeading___D81_status', 2),
        toc_entry('Which files to install', '__RefHeading___D81_files', 2),
    ])


def toc_dtrigger_a_drelaytrap() -> str:
    return ''.join([
        toc_entry('DTrigger (a DRelayTrap)', '__RefHeading___D81_dtrigger', 2),
    ])


def toc_the_qvar_system() -> str:
    return ''.join([
        toc_entry('The QVar system', '__RefHeading___D81_qvarsystem', 2),
        toc_entry('DTrapSetQVar', '__RefHeading___D81_dtrapsetqvar', 2),
        toc_entry('DTrigQVar', '__RefHeading___D81_dtrigqvar', 2),
        toc_entry('DTrapDeleteQVar', '__RefHeading___D81_dtrapdeleteqvar', 2),
    ])


def toc_dstacktoqvar() -> str:
    return ''.join([
        toc_entry('DStackToQVar', '__RefHeading___D81_dstacktoqvar', 2),
        toc_entry('DModelByCount (a DStackToQVar)', '__RefHeading___D81_dmodelbycount', 2),
    ])


def toc_undercover_scripts() -> str:
    return ''.join([
        toc_entry('Undercover Scripts', '__RefHeading___D81_undercover', 1),
        toc_entry('DImUndercover', '__RefHeading___D81_dimundercover', 2),
        toc_entry('DNotSuspAI, DNotSuspAI1, DNotSuspAI3', '__RefHeading___D81_dnotsuspai', 2),
        toc_entry('DGoMissing', '__RefHeading___D81_dgomissing', 2),
        toc_entry('DT2UndercoverWeapons.nut', '__RefHeading___D81_undercoverweapons', 2),
    ])


def toc_dinventorymaster() -> str:
    return ''.join([
        toc_entry('DInventoryMaster', '__RefHeading___D81_dinventorymaster', 2),
        toc_entry('DSubInventory (a DInventoryMaster)', '__RefHeading___D81_dsubinventory', 2),
        toc_entry('DUseInventoryMaster', '__RefHeading___D81_duseinventorymaster', 2),
        toc_entry('DInventoryDummy', '__RefHeading___D81_dinventorydummy', 2),
        toc_entry('LootSounds', '__RefHeading___D81_lootsounds', 2),
        toc_entry('DTweqDevice', '__RefHeading___D81_dtweqdevice', 2),
        toc_entry('DDirector (a DObjectPanTo)', '__RefHeading___D81_ddirector', 2),
    ])


def toc_dautotxtrepl() -> str:
    return ''.join([
        toc_entry('DAutoTxtRepl', '__RefHeading___D81_dautotxtrepl', 2),
        toc_entry('DEditorTrap', '__RefHeading___D81_deditortrap', 2),
        toc_entry('DTestTrap', '__RefHeading___D81_dtesttrap', 2),
        toc_entry('DPerformanceTest', '__RefHeading___D81_dperformancetest', 2),
        toc_entry('DMyScript', '__RefHeading___D81_dmyscript', 2),
        toc_entry('File & Blob Library', '__RefHeading___D81_fileblob', 1),
        toc_entry('dfile', '__RefHeading___D81_dfile', 2),
        toc_entry('dblob', '__RefHeading___D81_dblob', 2),
        toc_entry('dCSV', '__RefHeading___D81_dcsv', 2),
        toc_entry('DPersistentSave, DPersistentSaveSimple', '__RefHeading___D81_dpersistentsave', 2),
        toc_entry('Configuration files', '__RefHeading___D81_config', 1),
        toc_entry('The _dFROM source fix', '__RefHeading___D81_dfrom', 2),
    ])


def toc_known_issues_at_0() -> str:
    return ''.join([
        toc_entry('Known issues at 0.81', '__RefHeading___D81_knownissues', 2),
        toc_entry('What changed since 0.71', '__RefHeading___D81_changelog', 2),
    ])


AUTO_STYLES = [
    '<style:style style:name="T9001" style:family="text" '
    'style:parent-style-name="Coded_20_Hard"><style:text-properties '
    'style:use-window-font-color="false" fo:color="#db933c" fo:font-weight="bold"/>'
    '</style:style>',
    '<style:style style:name="T9002" style:family="text" '
    'style:parent-style-name="Coded_20_Soft"><style:text-properties '
    'style:use-window-font-color="false" fo:color="#db933c" fo:font-weight="bold"/>'
    '</style:style>',
    '<style:style style:name="DSTable1" style:family="table"><style:table-properties '
    'style:width="21.500cm" table:align="left"/></style:style>',
    '<style:style style:name="DSTable1.A" style:family="table-column">'
    '<style:table-column-properties style:column-width="2.000cm"/></style:style>',
    '<style:style style:name="DSTable1.B" style:family="table-column">'
    '<style:table-column-properties style:column-width="5.500cm"/></style:style>',
    '<style:style style:name="DSTable1.C" style:family="table-column">'
    '<style:table-column-properties style:column-width="14.000cm"/></style:style>',
    '<style:style style:name="DSTable1.A1" style:family="table-cell">'
    '<style:table-cell-properties fo:padding="0.097cm" fo:border="0.05pt solid #000000"/>'
    '</style:style>',
    '<style:style style:name="DSTable2" style:family="table"><style:table-properties '
    'style:width="21.500cm" table:align="left"/></style:style>',
    '<style:style style:name="DSTable2.A" style:family="table-column">'
    '<style:table-column-properties style:column-width="3.000cm"/></style:style>',
    '<style:style style:name="DSTable2.B" style:family="table-column">'
    '<style:table-column-properties style:column-width="18.500cm"/></style:style>',
    '<style:style style:name="DSTable2.A1" style:family="table-cell">'
    '<style:table-cell-properties fo:padding="0.097cm" fo:border="0.05pt solid #000000"/>'
    '</style:style>',
    '<style:style style:name="DSTable3" style:family="table"><style:table-properties '
    'style:width="21.500cm" table:align="left"/></style:style>',
    '<style:style style:name="DSTable3.A" style:family="table-column">'
    '<style:table-column-properties style:column-width="6.500cm"/></style:style>',
    '<style:style style:name="DSTable3.B" style:family="table-column">'
    '<style:table-column-properties style:column-width="15.000cm"/></style:style>',
    '<style:style style:name="DSTable3.A1" style:family="table-cell">'
    '<style:table-cell-properties fo:padding="0.097cm" fo:border="0.05pt solid #000000"/>'
    '</style:style>',
    '<style:style style:name="DSTable4" style:family="table"><style:table-properties '
    'style:width="21.500cm" table:align="left"/></style:style>',
    '<style:style style:name="DSTable4.A" style:family="table-column">'
    '<style:table-column-properties style:column-width="7.000cm"/></style:style>',
    '<style:style style:name="DSTable4.B" style:family="table-column">'
    '<style:table-column-properties style:column-width="14.500cm"/></style:style>',
    '<style:style style:name="DSTable4.A1" style:family="table-cell">'
    '<style:table-cell-properties fo:padding="0.097cm" fo:border="0.05pt solid #000000"/>'
    '</style:style>',
    '<style:style style:name="DSTable5" style:family="table"><style:table-properties '
    'style:width="13.000cm" table:align="left"/></style:style>',
    '<style:style style:name="DSTable5.A" style:family="table-column">'
    '<style:table-column-properties style:column-width="3.000cm"/></style:style>',
    '<style:style style:name="DSTable5.B" style:family="table-column">'
    '<style:table-column-properties style:column-width="10.000cm"/></style:style>',
    '<style:style style:name="DSTable5.A1" style:family="table-cell">'
    '<style:table-cell-properties fo:padding="0.097cm" fo:border="0.05pt solid #000000"/>'
    '</style:style>',
    '<style:style style:name="DSTable6" style:family="table"><style:table-properties '
    'style:width="21.500cm" table:align="left"/></style:style>',
    '<style:style style:name="DSTable6.A" style:family="table-column">'
    '<style:table-column-properties style:column-width="4.000cm"/></style:style>',
    '<style:style style:name="DSTable6.B" style:family="table-column">'
    '<style:table-column-properties style:column-width="17.500cm"/></style:style>',
    '<style:style style:name="DSTable6.A1" style:family="table-cell">'
    '<style:table-cell-properties fo:padding="0.097cm" fo:border="0.05pt solid #000000"/>'
    '</style:style>',
    '<style:style style:name="DSTable7" style:family="table"><style:table-properties '
    'style:width="21.500cm" table:align="left"/></style:style>',
    '<style:style style:name="DSTable7.A" style:family="table-column">'
    '<style:table-column-properties style:column-width="4.000cm"/></style:style>',
    '<style:style style:name="DSTable7.B" style:family="table-column">'
    '<style:table-column-properties style:column-width="17.500cm"/></style:style>',
    '<style:style style:name="DSTable7.A1" style:family="table-cell">'
    '<style:table-cell-properties fo:padding="0.097cm" fo:border="0.05pt solid #000000"/>'
    '</style:style>',
    '<style:style style:name="DSCode1" style:family="paragraph" '
    'style:parent-style-name="Preformatted_20_Text"><style:paragraph-properties '
    'fo:margin-top="0.101cm" fo:margin-bottom="0.101cm" loext:contextual-spacing="false" '
    'fo:line-height="115%"/></style:style>',
    '<style:style style:name="DSCode2" style:family="paragraph" '
    'style:parent-style-name="Preformatted_20_Text"><style:paragraph-properties '
    'fo:margin-top="0.101cm" fo:margin-bottom="0.101cm" loext:contextual-spacing="false" '
    'fo:line-height="115%"/></style:style>',
    '<style:style style:name="DSCode3" style:family="paragraph" '
    'style:parent-style-name="Preformatted_20_Text"><style:paragraph-properties '
    'fo:margin-left="1cm" fo:margin-right="1cm" fo:margin-top="0cm" fo:margin-bottom="0cm" '
    'loext:contextual-spacing="false" fo:line-height="115%" fo:text-indent="0cm" '
    'style:auto-text-indent="false" fo:background-color="transparent" fo:padding="0.049cm" '
    'fo:border="0.06pt solid #000000"/></style:style>',
    '<style:style style:name="DSCode4" style:family="paragraph" '
    'style:parent-style-name="Preformatted_20_Text"><style:paragraph-properties '
    'fo:margin-left="1cm" fo:margin-right="1cm" fo:margin-top="0cm" fo:margin-bottom="0cm" '
    'loext:contextual-spacing="false" fo:line-height="115%" fo:text-indent="0cm" '
    'style:auto-text-indent="false" fo:background-color="transparent" fo:padding="0.049cm" '
    'fo:border="0.06pt solid #000000"/></style:style>',
    '<style:style style:name="DSCode5" style:family="paragraph" '
    'style:parent-style-name="Preformatted_20_Text"><style:paragraph-properties '
    'fo:margin-top="0cm" fo:margin-bottom="0cm" loext:contextual-spacing="false" '
    'fo:line-height="115%" fo:padding="0.049cm" fo:border="0.06pt solid #000000"/>'
    '</style:style>',
    '<style:style style:name="DSCode6" style:family="paragraph" '
    'style:parent-style-name="Preformatted_20_Text"><style:paragraph-properties '
    'fo:margin-top="0cm" fo:margin-bottom="0cm" loext:contextual-spacing="false" '
    'fo:line-height="150%" fo:padding="0.049cm" fo:border="0.06pt solid #000000"/>'
    '</style:style>',
    '<style:style style:name="DSCode7" style:family="paragraph" '
    'style:parent-style-name="Preformatted_20_Text"><style:paragraph-properties '
    'fo:margin-top="0cm" fo:margin-bottom="0cm" loext:contextual-spacing="false"/>'
    '</style:style>',
    '<style:style style:name="DSCode8" style:family="paragraph" '
    'style:parent-style-name="Preformatted_20_Text"><style:paragraph-properties '
    'fo:margin-top="0cm" fo:margin-bottom="0cm" loext:contextual-spacing="false" '
    'fo:line-height="115%"/></style:style>',
    '<style:style style:name="DSCode9" style:family="paragraph" '
    'style:parent-style-name="Preformatted_20_Text"><style:paragraph-properties '
    'fo:margin-left="1cm" fo:margin-right="0cm" fo:margin-top="0cm" '
    'fo:margin-bottom="0.247cm" loext:contextual-spacing="false" fo:line-height="115%" '
    'fo:text-indent="0cm" style:auto-text-indent="false" style:page-number="auto" '
    'fo:background-color="transparent"/></style:style>',
    '<style:style style:name="DSCode10" style:family="paragraph" '
    'style:parent-style-name="Preformatted_20_Text"><style:paragraph-properties '
    'fo:margin-top="0cm" fo:margin-bottom="0cm" loext:contextual-spacing="false" '
    'fo:line-height="115%"/></style:style>',
    '<style:style style:name="DSCode11" style:family="paragraph" '
    'style:parent-style-name="Preformatted_20_Text"><style:paragraph-properties '
    'fo:margin-top="0cm" fo:margin-bottom="0cm" fo:line-height="115%"/></style:style>',
    '<style:style style:name="P9100" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" fo:font-size="14pt" '
    'officeooo:paragraph-rsid="0009ba82" style:font-size-asian="14pt" '
    'style:font-size-complex="14pt"/></style:style>',
    '<style:style style:name="P9101" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" fo:font-size="14pt" '
    'officeooo:paragraph-rsid="000b3e62" style:font-size-asian="14pt" '
    'style:font-size-complex="14pt"/></style:style>',
    '<style:style style:name="P9102" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" fo:font-size="14pt" '
    'officeooo:paragraph-rsid="000b9cd1" style:font-size-asian="14pt" '
    'style:font-size-complex="14pt"/></style:style>',
    '<style:style style:name="P9103" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%" fo:padding="0.049cm" '
    'fo:border="0.06pt solid #ff8c00"/><style:text-properties style:font-name="Liberation '
    'Serif" fo:font-size="14pt" officeooo:paragraph-rsid="000b9cd1" '
    'style:font-size-asian="14pt" style:font-size-complex="14pt"/></style:style>',
    '<style:style style:name="P9104" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" officeooo:paragraph-rsid="0067c60c"/></style:style>',
    '<style:style style:name="P9105" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="110%"/><style:text-properties '
    'style:font-name="Liberation Serif" officeooo:paragraph-rsid="01fbe06f"/></style:style>',
    '<style:style style:name="P9106" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="110%"/><style:text-properties '
    'style:font-name="Liberation Serif" officeooo:paragraph-rsid="00cf32e9"/></style:style>',
    '<style:style style:name="P9107" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="100%"/><style:text-properties '
    'style:font-name="Liberation Serif" officeooo:paragraph-rsid="008b9af6"/></style:style>',
    '<style:style style:name="P9108" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false"/><style:text-properties style:font-name="Liberation '
    'Serif" officeooo:paragraph-rsid="004a9fdc"/></style:style>',
    '<style:style style:name="P9109" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" officeooo:paragraph-rsid="01fbe06f"/></style:style>',
    '<style:style style:name="P9110" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><loext:graphic-properties '
    'draw:fill="none"/><style:paragraph-properties loext:contextual-spacing="false" '
    'fo:line-height="115%" fo:background-color="transparent"/><style:text-properties '
    'style:font-name="Liberation Serif" officeooo:paragraph-rsid="01fbe06f"/></style:style>',
    '<style:style style:name="P9111" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" officeooo:paragraph-rsid="00ae7287"/></style:style>',
    '<style:style style:name="P9112" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" officeooo:paragraph-rsid="01fbe06f"/></style:style>',
    '<style:style style:name="P9113" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" officeooo:paragraph-rsid="01fbe06f"/></style:style>',
    '<style:style style:name="P9114" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" fo:font-size="14pt" '
    'officeooo:paragraph-rsid="0049824d" style:font-size-asian="14pt" '
    'style:font-size-complex="14pt"/></style:style>',
    '<style:style style:name="P9115" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" fo:font-size="14pt" '
    'officeooo:paragraph-rsid="01fbe06f" style:font-size-asian="14pt" '
    'style:font-size-complex="14pt"/></style:style>',
    '<style:style style:name="P9116" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" fo:font-size="14pt" fo:language="en" fo:country="US" '
    'fo:font-weight="bold" officeooo:rsid="004bc1ab" officeooo:paragraph-rsid="004bc1ab" '
    'style:font-size-asian="14pt" style:font-weight-asian="bold" '
    'style:font-size-complex="14pt" style:font-weight-complex="bold"/></style:style>',
    '<style:style style:name="P9117" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="01fbe06f"/></style:style>',
    '<style:style style:name="P9118" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="0095ffc5"/></style:style>',
    '<style:style style:name="P9119" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="00d009d9"/></style:style>',
    '<style:style style:name="P9120" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'fo:color="#0000ff" officeooo:rsid="00b45fcf" officeooo:paragraph-rsid="00b45fcf"/>'
    '</style:style>',
    '<style:style style:name="P9121" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="01fd3f08"/></style:style>',
    '<style:style style:name="P9122" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="01fd3f08"/></style:style>',
    '<style:style style:name="P9123" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="00b45fcf"/></style:style>',
    '<style:style style:name="P9124" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'fo:color="#000000" style:text-position="0% 100%" style:font-name="Liberation Serif" '
    'fo:font-size="14pt" fo:language="en" fo:country="US" fo:font-weight="normal" '
    'officeooo:rsid="00b45fcf" officeooo:paragraph-rsid="00b45fcf" '
    'style:font-size-asian="14pt" style:font-weight-asian="normal" '
    'style:font-size-complex="14pt" style:font-weight-complex="normal"/></style:style>',
    '<style:style style:name="P9125" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="02017f9f"/></style:style>',
    '<style:style style:name="P9126" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="00d202c8"/></style:style>',
    '<style:style style:name="P9127" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'fo:line-height="115%"/><style:text-properties officeooo:paragraph-rsid="00bd496b"/>'
    '</style:style>',
    '<style:style style:name="P9128" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'fo:line-height="115%"/><style:text-properties officeooo:rsid="00dab6fe" '
    'officeooo:paragraph-rsid="00dab6fe"/></style:style>',
    '<style:style style:name="P9129" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:rsid="00c412bb" officeooo:paragraph-rsid="00c412bb"/></style:style>',
    '<style:style style:name="P9130" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="02030e07"/></style:style>',
    '<style:style style:name="P9131" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="01876c13"/></style:style>',
    '<style:style style:name="P9132" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="01876c13"/></style:style>',
    '<style:style style:name="P9133" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" fo:font-size="14pt" fo:language="en" fo:country="US" '
    'officeooo:paragraph-rsid="012c39e3" style:font-size-asian="14pt" '
    'style:font-size-complex="14pt"/></style:style>',
    '<style:style style:name="P9134" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" fo:font-size="14pt" fo:language="en" fo:country="US" '
    'officeooo:paragraph-rsid="012dcd74" style:font-size-asian="14pt" '
    'style:font-size-complex="14pt"/></style:style>',
    '<style:style style:name="P9135" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" fo:font-size="14pt" fo:language="en" fo:country="US" '
    'officeooo:paragraph-rsid="0027388b" style:font-size-asian="14pt" '
    'style:font-size-complex="14pt"/></style:style>',
    '<style:style style:name="P9136" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="00985d6e"/></style:style>',
    '<style:style style:name="P9137" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" fo:font-size="14pt" fo:language="en" fo:country="US" '
    'fo:font-weight="normal" officeooo:rsid="00985d6e" officeooo:paragraph-rsid="00985d6e" '
    'style:font-size-asian="14pt" style:font-weight-asian="normal" '
    'style:font-size-complex="14pt" style:font-weight-complex="normal"/></style:style>',
    '<style:style style:name="P9138" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'fo:line-height="115%"/></style:style>',
    '<style:style style:name="P9139" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="00a9bbc3"/></style:style>',
    '<style:style style:name="P9140" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="012f67ab"/></style:style>',
    '<style:style style:name="P9141" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="012f67ab"/></style:style>',
    '<style:style style:name="P9142" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%" fo:padding="0.049cm" '
    'fo:border="0.06pt solid #000000"/><style:text-properties '
    'officeooo:paragraph-rsid="0027388b"/></style:style>',
    '<style:style style:name="P9143" style:family="paragraph" '
    'style:parent-style-name="Preformatted_20_Text"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%" fo:padding="0.049cm" '
    'fo:border="0.06pt solid #000000" fo:margin-left="2cm"/></style:style>',
    '<style:style style:name="P9144" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%" fo:padding="0.049cm" '
    'fo:border="0.06pt solid #000000"/><style:text-properties style:font-name="Liberation '
    'Serif" fo:font-size="14pt" officeooo:paragraph-rsid="0027388b" '
    'style:font-size-asian="14pt" style:font-size-complex="14pt"/></style:style>',
    '<style:style style:name="P9145" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Term"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="110%"/><style:text-properties '
    'style:font-name="Liberation Serif" officeooo:paragraph-rsid="01fbe06f"/></style:style>',
    '<style:style style:name="P9146" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Term" style:master-page-name="">'
    '<loext:graphic-properties draw:fill="none"/><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%" style:page-number="auto" '
    'fo:background-color="transparent"/><style:text-properties style:font-name="Liberation '
    'Serif" officeooo:paragraph-rsid="01fbe06f"/></style:style>',
    '<style:style style:name="P9147" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Term"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" officeooo:paragraph-rsid="01fbe06f"/></style:style>',
    '<style:style style:name="P9148" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Term"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" fo:font-size="14pt" '
    'officeooo:paragraph-rsid="01fbe06f" style:font-size-asian="14pt" '
    'style:font-size-complex="14pt"/></style:style>',
    '<style:style style:name="P9149" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Term"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="01fbe06f"/></style:style>',
    '<style:style style:name="P9150" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Term"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="0080b514"/></style:style>',
    '<style:style style:name="P9151" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Term"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="02017f9f"/></style:style>',
    '<style:style style:name="P9152" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Term"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'officeooo:paragraph-rsid="02030e07"/></style:style>',
    '<style:style style:name="P9153" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Term"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'fo:color="#0000ff" style:font-name="Liberation Serif" fo:font-size="14pt" '
    'fo:language="en" fo:country="US" fo:font-weight="bold" '
    'officeooo:paragraph-rsid="012c39e3" style:font-size-asian="14pt" '
    'style:font-weight-asian="bold" style:font-size-complex="14pt" '
    'style:font-weight-complex="bold"/></style:style>',
    '<style:style style:name="P9154" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Term"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" fo:font-size="14pt" '
    'officeooo:paragraph-rsid="01fbe06f" style:font-size-asian="14pt" '
    'style:font-size-complex="14pt"/></style:style>',
    '<style:style style:name="P9155" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/><style:text-properties '
    'style:font-name="Liberation Serif" fo:font-size="14pt" '
    'officeooo:paragraph-rsid="01fbe06f" style:font-size-asian="14pt" '
    'style:font-size-complex="14pt"/></style:style>',
    '<style:style style:name="P9156" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Term"><style:paragraph-properties '
    'fo:line-height="115%"/><style:text-properties officeooo:paragraph-rsid="012f67ab"/>'
    '</style:style>',
    '<style:style style:name="P9157" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'fo:line-height="115%"/><style:text-properties officeooo:paragraph-rsid="012f67ab"/>'
    '</style:style>',
    '<style:style style:name="P9158" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Term"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/></style:style>',
    '<style:style style:name="P9159" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Description"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%"/></style:style>',
    '<style:style style:name="P9160" style:family="paragraph" '
    'style:parent-style-name="Parameter_20_Term"><style:paragraph-properties '
    'loext:contextual-spacing="false" fo:line-height="115%" fo:padding="0.049cm" '
    'fo:border="0.06pt solid #000000"/><style:text-properties style:font-name="Liberation '
    'Serif" fo:font-size="14pt" officeooo:paragraph-rsid="0027388b" '
    'style:font-size-asian="14pt" style:font-size-complex="14pt"/></style:style>',
    '<style:style style:name="DMode" style:family="table"><style:table-properties '
    'style:width="9cm" table:align="left"/></style:style>',
    '<style:style style:name="DMode.A" style:family="table-column">'
    '<style:table-column-properties style:column-width="1.2cm"/></style:style>',
    '<style:style style:name="DMode.B" style:family="table-column">'
    '<style:table-column-properties style:column-width="7.8cm"/></style:style>',
    '<style:style style:name="DMode.Cell" style:family="table-cell">'
    '<style:table-cell-properties fo:padding="0.1cm" fo:border="0.05pt solid #808080"/>'
    '</style:style>',
]

NAMED_STYLES = [  # appended to <office:styles> in styles.xml
    '<style:style style:name="Preformatted_20_Text" style:display-name="Preformatted Text" '
    'style:family="paragraph" style:parent-style-name="Standard" style:class="html">'
    '<style:paragraph-properties fo:margin-top="0cm" fo:margin-bottom="0cm"/>'
    '<style:text-properties style:font-name="Liberation Mono" fo:font-family="\'Liberation '
    'Mono\'" style:font-family-generic="modern" style:font-pitch="fixed" fo:font-size="11pt"/>'
    '</style:style>',
    '<style:style style:name="Parameter_20_Term" style:display-name="Parameter Term" '
    'style:family="paragraph" style:parent-style-name="Text_20_body" style:class="text">'
    '<style:paragraph-properties fo:margin-left="1cm" fo:margin-right="0cm" '
    'fo:margin-top="0.25cm" fo:margin-bottom="0cm" fo:text-indent="0cm" '
    'fo:keep-with-next="always"/></style:style>',
    '<style:style style:name="Parameter_20_Description" style:display-name="Parameter '
    'Description" style:family="paragraph" style:parent-style-name="Text_20_body" '
    'style:class="text"><style:paragraph-properties fo:margin-left="2cm" '
    'fo:margin-right="0cm" fo:margin-top="0cm" fo:margin-bottom="0cm" fo:text-indent="0cm"/>'
    '</style:style>',
]

BODY_EDITS = [
    (0, 2, 'c71a486fcf', sec_form_examples),  # was: Unknown Author 2020-02-07T10:33:38.718000000 DHudO bject
    (4, 0, 'da39a3ee5e', sec_status_of_this_release),
    (5, 1, '1b3c814062', sec_newdark_squirrel_installation),  # was: ##NewDark+Squirrel Installation## 1. Be sure to have at 
    (8, 0, 'da39a3ee5e', sec_which_files_to_install),
    (9, 1, '10c1ba8079', sec_scriptname_is_the_name),  # was: [ScriptName] is the name of the script you are currently
    (13, 0, 'da39a3ee5e', sec_base_scripts),
    (15, 1, '6faba0a602', sec_every_p_arameter_explained),  # was: Every p arameter explained here has to be put into the E
    (18, 15, '5af172ff07', sec_trigger_messages),  # was: [ScriptName]On and [ScriptName] Off Normally scripts rea
    (34, 3, 'b965ed9a4e', sec_timing),  # was: [ScriptName]Delay Setting this to a value greater 0 will
    (38, 22, '6e9bc5dd02', sec_scriptname_repeat),  # was: [ScriptName]Repeat If you want a script to repeat its ac
    (62, 6, '530396dd42', sec_scriptname_exclusive_message_not),  # was: [ScriptName]Exclusive Message – not to be confused with 
    (69, 0, 'da39a3ee5e', sec_debugging_replies_and_copies),
    (70, 3, '48dfdb07e3', sec_ondpingback_without_scriptname_only),  # was: OnDPingBack - without [ScriptName]! - only one DScript w
    (74, 3, 'e88ed3be9c', sec_scriptname_copies),  # was: [ScriptName] Copies * This works like the multiple copie
    (81, 0, 'da39a3ee5e', sec_reference_object_and_subsets),
    (88, 0, 'da39a3ee5e', sec_standard_operators),
    (89, 1, '758ac1229e', sec_standard_parameters_objectname_the),  # was: Standard Parameters ObjectName The specific custom name 
    (91, 1, '768120566e', sec_data_type_operators),  # was: O perators for data types <x,y,z Will be interpreted as 
    (93, 1, 'a6bd434668', sec_the_operator),  # was: The + Operator
    (95, 2, 'e34b2ece99', sec_like_42_17_example),  # was: Like : +#42+#-17 Example: • [ScriptName] Target="+@guard
    (98, 1, 'ebf6f7e943', sec_scriptname_target_me_controldevice),  # was: • [ScriptName] Target="+[me]+&~ControlDevice+coolguy+#42
    (100, 0, 'da39a3ee5e', sec_use_in_your_own),
    (109, 7, '7c9e643772', sec_drelaytrapton),  # was: DRelayTrapTOn On TurnOn it will relay the message s spec
    (117, 4, 'cfe10bab5f', sec_the_intensity_of_the),  # was: The intensity of the Stimulus will undergo a n operator 
    (122, 4, 'b75184b4f3', sec_postmessage_low_compatibility_risk),  # was: PostMessage – Low compatibility Risk* : By default m ess
    (127, 1, 'fd354d14e3', sec_design_note_example),  # was: Design Note example: D RelayTrapOn="+TurnOn+BashStimStim
    (129, 1, '71b26d4f23', sec_dscripthandler_a_drelaytrap_dhandler),  # was: DScriptHandler (a DRelayTrap) ::DHandler
    (134, 1, 'f410159238', sec_const_kuseingamelog_true_const),  # was: const kUseIngameLog = true const kUseIngameLog = “ X / Y
    (137, 0, 'da39a3ee5e', sec_dtrigger_a_drelaytrap),
    (138, 0, 'da39a3ee5e', sec_0_81_dhub_was),
    (146, 1, 'a83458ae82', sec_ton_formerly_relay_sadly),  # was: TOn formerly Relay, sadly no way to make this downward c
    (149, 1, 'a78df53e21', sec_default_parameter),  # was: Default Parameter: By setting DHub[Parameter]="Value" . 
    (151, 0, 'da39a3ee5e', sec_quest_variable_scripts),
    (152, 1, '3b1a4bcc89', sec_default_target_scriptparams_source),  # was: Default: {Target} = &ScriptParams Source} = [me]
    (154, 1, 'aeb26e29b6', sec_design_note_example_2),  # was: Design Note example: D C opyPropertyTrapProperty= +PhysC
    (165, 1, '1048b36d46', sec_design_note_examples),  # was: Design Note Examples: DWatchMeOn="WaterStimStimulus"; DW
    (171, 1, 'dac6914af0', sec_adds_the_script_specified),  # was: Adds the Script specified by DAddScriptScript to the obj
    (174, 0, 'da39a3ee5e', sec_dstacktoqvar),
    (177, 1, 'ff3bae0ea4', sec_darmattachmentuseobject),  # was: DArmAttachmentUseObject : = 0 (Default): Will create a d
    (179, 2, 'fa343c0dba', sec_darmattachmentrot_and_darmattachmentpos),  # was: DArmAttachmentRot and DArmAttachmentPos : The model will
    (182, 1, 'a17cd9e465', sec_tip_best_method_how),  # was: TIP: Best method how to figure out the numbers is to use
    (186, 1, 'f00837570f', sec_dhitscantrap_a_dtrigger),  # was: DHitScanTrap ( a DRelayTrap)
    (188, 1, '328ccdbecd', sec_when_activated_will_scan),  # was: When activated will scan if there is an object or a wall
    (190, 1, '47cbc72dd9', sec_dtweqdevice),
    (196, 1, '4a98ed0609', sec_drayscaling),  # was: DRayScaling : = 0 (Default): For even ly stretched parti
    (199, 1, '70bbfc50b1', sec_tips),  # was: TIPS: • A good template is the ParticleBeam(-3445) • You
    (209, 1, 'bb41abae1e', sec_dhudobject_position),  # was: DHudO bject Position Default: <0. 6 , 0, - 70 Adjust the
    (212, 0, 'da39a3ee5e', sec_0_81_dhudobject_and),
    (224, 2, '275810220f', sec_drenameitem_a_dtrigger),  # was: DRenameItem (a DRelayTrap) Default DRenameItem = [me] {N
    (227, 4, '2ff76a4ecd', sec_drenameitem_default_me),  # was: First for language support will check if there is a name
    (232, 4, '4dc52f794a', sec_drenameitemton_default_null),  # was: When the Countdown reaches 0. The DRenameItemTOff = Turn
    (237, 4, '4cd8a7ad5d', sec_ddrunkplayertrap),  # was: #TODO test with \b for no space within append. DObjectFa
    (244, 2, '760601d628', sec_dobjectpanto_a_dtrigger),  # was: DObjectPanTo * Default: {Viewer} = [me ] {Target} = [me]
    (258, 1, '0d2565bdb3', sec_dobjectpanto_singleofftarget),  # was: DObjectPanTo S ingleOffTarget Default: {Target} = [me] W
    (260, 6, '07c6c9dde0', sec_ddirector_a_dobjectpanto),  # was: DDrunkPlayer * On TurnOn makes you drunk a TurnOff sober
    (267, 2, 'fe8bb4323e', sec_dteleportplayertrap),  # was: Base script for the other 3 scripts. Has by itself no us
    (270, 6, 'f84c51d1e2', sec_dtrapteleporter_a_dtpbase),  # was: • Upon receiving TurnOn moves the player by the x,y,z va
    (277, 0, 'da39a3ee5e', sec_undercover_scripts),
    (285, 0, 'da39a3ee5e', sec_the_dfrom_source_fix),
    (288, 1, '0bdf5a1b26', sec_further_in_the_config),  # was: Further in the Config file there is the const kDSpyPhysR
    (294, 1, '1edb5be85e', sec_first_the_model_name),  # was: First = the model name of the first model you want to us
    (299, 1, '2d4934ddc4', sec_actreact_stimulate_object_named),  # was: ActReact.Stimulate(Object.Named("player"),"BashStim",20)
    (301, 0, 'da39a3ee5e', sec_dautotxtrepl),
    (305, 5, '3850636baf', sec_the_difference_between_the),  # was: The difference between the DBasics class and DScript tab
    (311, 2, '74ca02816d', sec_string_darraytostring_array_separator),  # was: string ← DArrayToString ( Array , Seperator = "+" ) C on
    (318, 1, '18225b6bd8', sec_local_array_dgettimerdata_message),  # was: local array = DGetTimerData(message().data, true) local 
    (320, 1, 'ce1a70106a', sec_but_now_let_me),  # was: But now let me explain why these functions are important
    (322, 1, '8dfb2d1f8c', sec_we_would_need_to),  # was: We would need to save three values. But SetOneShotTimer 
    (328, 1, '86f20dab40', sec_the_dscripthandler_instance_can),  # was: The DScriptHandler Instance can be accessed by ::DHandle
    (330, 9, 'ebca2afeaa', sec_dhandler_perframe_register),  # was: FUniqueKey ← ::DHandler.PerFrame_Register( t his , Repea
    (340, 1, 'c0c461a337', sec_a_smaller_thing_this),  # was: A smaller thing this script does as well: It caches the 
    (344, 2, 'ee75061c35', sec_therefore_if_you_use),  # was: Therefore if you use any of these handlers think about i
    (349, 1, '4438b05dd8', sec_dcountcapacheck_script_name_design),  # was: DCountCapaCheck (Script Name, Design Note, 1 / 0 for On 
    (358, 3, '8205f649fe', sec_repeatforcopies),  # was: RepeatFor C opies ( callee() , parameters…) This functio
    (362, 3, '2a5c9edf3d', sec_drelaymessages_on_or_off),  # was: DRelayMessages ("On" or "Off", DesignNote, data=null, da
    (384, 0, 'da39a3ee5e', sec_known_issues_at_0),
    (389, 1, '4221d88c35', sec_others),  # was: Others
]

TOC_EDITS = [
    (1, 0, 'da39a3ee5e', toc_status_of_this_release),
    (5, 0, 'da39a3ee5e', toc_dtrigger_a_drelaytrap),
    (6, 0, 'da39a3ee5e', toc_the_qvar_system),
    (10, 0, 'da39a3ee5e', toc_dstacktoqvar),
    (12, 0, 'da39a3ee5e', toc_undercover_scripts),
    (20, 0, 'da39a3ee5e', toc_dinventorymaster),
    (28, 0, 'da39a3ee5e', toc_dautotxtrepl),
    (35, 0, 'da39a3ee5e', toc_known_issues_at_0),
]


# --------------------------------------------------------------------------------------
# 3. Additions inside 0.71 text that the edits above keep. (old, new, expected match count)
# --------------------------------------------------------------------------------------

_SUBSET_CELL = ('<text:p text:style-name="P201"><text:span text:style-name="T521">'
                'This operator enables specific filtering ')
_PINGBACK_TARGET = ('<text:span text:style-name="T49">Target</text:span>'
                    '<text:span text:style-name="T219">.</text:span>')

FINAL_REPLACEMENTS = [
    # --- the // operator is experimental ----------------------------------------------
    (_SUBSET_CELL,
     p("''Experimental:'' the |//| operator is complex, unverified in DromEd and may be "
       "removed. Feedback from the community on real uses is welcome.", 'P201')
     + _SUBSET_CELL, 1),
    # --- [source] inside OnDPingBackTarget ----------------------------------------------
    (_PINGBACK_TARGET,
     _PINGBACK_TARGET + '<text:span text:style-name="T281">' + _inline(
         " In it, `[source]` is the object that sent the DPingBack (in a |//| chain, the "
         "previous hop); the default target is the chain's origin, or the %anchor%.")
     + '</text:span>', 1),
]


# --------------------------------------------------------------------------------------
# Driver
# --------------------------------------------------------------------------------------

class Report:
    def __init__(self):
        self.lines = []
        self.failed = False

    def ok(self, msg):
        self.lines.append('  ok    %s' % msg)

    def fail(self, msg):
        self.lines.append('  FAIL  %s' % msg)
        self.failed = True

    def dump(self):
        print('\n'.join(self.lines))


def apply_replacements(xml: str, replacements: list, rep: Report) -> str:
    for old, new, count in replacements:
        found = xml.count(old)
        if found != count:
            rep.fail('expected %d match(es), found %d: %.70s' % (count, found, old))
            continue
        xml = xml.replace(old, new)
        rep.ok('replaced %dx: %.66s' % (count, re.sub(r'<[^>]+>', '', old)[:66]))
    return xml


_TAG = re.compile(r'<(/?)([\w:.-]+)((?:[^>"\']|"[^"]*"|\'[^\']*\')*?)(/?)>')
_TOC_BODY = re.compile(r'(<text:index-body>).*(</text:index-body>)', re.S)


def _children(xml: str, tag: str):
    """Split the element ``tag`` into (before, [child elements], after)."""
    first = _TAG.match(xml, xml.index('<' + tag))
    pos = start = first.end()
    depth, out = 0, []
    for m in _TAG.finditer(xml, pos):
        if m.group(1):
            if depth == 0:
                return xml[:pos], out, xml[m.start():]
            depth -= 1
        elif not m.group(4):
            depth += 1
            continue
        if depth == 0:
            out.append(xml[start:m.end()])
            start = m.end()
    raise ValueError('unclosed %s' % tag)


def apply_edits(xml: str, tag: str, edits: list, rep: Report) -> str:
    """Replace ranges of ``tag``'s children: (first, count, hash of the old ones, builder)."""
    head, blocks, tail = _children(xml, tag)
    # The table of contents is edited by TOC_EDITS, so it does not count for the body hashes.
    plain = [_TOC_BODY.sub(r'\1\2', b) for b in blocks]
    _SOURCE_BLOCKS[:] = plain
    for first, count, digest, build in reversed(edits):
        found = hashlib.sha1(''.join(plain[first:first + count]).encode('utf-8')).hexdigest()[:10]
        if found != digest:
            rep.fail('%s: blocks %d+%d have hash %s, expected %s'
                     % (build.__name__, first, count, found, digest))
            continue
        blocks[first:first + count] = [build()]
        rep.ok('%-52s %s %d+%d' % (build.__name__, tag, first, count))
    return head + ''.join(blocks) + tail


def append_to(xml: str, tag: str, parts: list, rep: Report) -> str:
    """Append ``parts`` as the last children of ``tag``."""
    closing = '</%s>' % tag
    if xml.count(closing) != 1:
        rep.fail('%s not unique' % closing)
        return xml
    rep.ok('%d styles appended to %s' % (len(parts), tag))
    return xml.replace(closing, ''.join(parts) + closing)


def rewrite_zip(src: str, dst: str, parts: dict) -> None:
    zin = zipfile.ZipFile(src)
    tmp = dst + '.tmp'
    with zipfile.ZipFile(tmp, 'w') as zout:
        for info in zin.infolist():
            data = (parts[info.filename].encode('utf-8') if info.filename in parts
                    else zin.read(info.filename))
            new = zipfile.ZipInfo(info.filename, date_time=info.date_time)
            new.external_attr = info.external_attr
            # mimetype must stay uncompressed and first, per the ODF package spec.
            new.compress_type = (zipfile.ZIP_STORED if info.filename == 'mimetype'
                                 else zipfile.ZIP_DEFLATED)
            zout.writestr(new, data)
    zin.close()
    shutil.move(tmp, dst)


def main() -> int:
    ap = argparse.ArgumentParser(description='Build DScript0.81.odt from DScript0.71.odt')
    ap.add_argument('--check', action='store_true',
                    help='report the change set, write nothing')
    ap.add_argument('--src', default=SRC)
    ap.add_argument('--dst', default=DST)
    args = ap.parse_args()

    source = zipfile.ZipFile(args.src)
    xml = source.read('content.xml').decode('utf-8')
    styles = source.read('styles.xml').decode('utf-8')
    before = len(xml)
    rep = Report()
    xml = apply_replacements(xml, REPLACEMENTS, rep)
    xml = apply_edits(xml, 'office:text', BODY_EDITS, rep)
    xml = apply_edits(xml, 'text:index-body', TOC_EDITS, rep)
    xml = apply_replacements(xml, FINAL_REPLACEMENTS, rep)
    xml = append_to(xml, 'office:automatic-styles', AUTO_STYLES, rep)
    styles = append_to(styles, 'office:styles', NAMED_STYLES, rep)
    rep.dump()
    print('  content.xml %d -> %d bytes (+%d)' % (before, len(xml), len(xml) - before))

    if rep.failed:
        print('\nchange set did not apply cleanly - nothing written')
        return 1
    if args.check:
        print('\n--check: nothing written')
        return 0
    rewrite_zip(args.src, args.dst, {'content.xml': xml, 'styles.xml': styles})
    print('\nwrote %s' % args.dst)
    return 0


if __name__ == '__main__':
    sys.exit(main())
