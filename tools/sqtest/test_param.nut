dofile("stubs.nut", true)
dofile("assert.nut", true)
dofile("../../DScript File&Blob.nut", true)

// getParam / getParam2 / integer find must give the same answer whether the blob is
// cold (byte scan) or warm (string cache built, native search). Every case runs on both.
function Cold(text) { return dblob(text) }
function Warm(text) {
	local b = dblob(text)
	b.find("\x01never\x01"); b.find("\x01never\x01")	// the 2nd search builds the string cache
	return b
}

local TEXT = "Intro \"skip\"\nHi \xA7v\xE9l\xFF\xA7\nName \"Daraan\"\nEsc \"a\\\"b\"\nSingle 'q'\nLine: rest of line\nCR: crlf\r\nTail \"open"

foreach (mode, mk in { cold = Cold, warm = Warm }) {
	local t = mode + ": "
	AssertEq(mk(TEXT).getParam("Name"),              "Daraan",       t + "getParam basic")
	AssertEq(mk(TEXT).getParam("Name", "", '"', 30), "",             t + "getParam offset past the key gives def")
	AssertEq(mk(TEXT).getParam("Nope", "def"),       "def",          t + "getParam miss gives def")
	AssertEq(mk(TEXT).getParam("Esc"),               "a\"b",         t + "getParam escaped separator")
	AssertEq(mk(TEXT).getParam("Single", "", '\''),  "q",            t + "getParam custom separator")
	AssertEq(mk(TEXT).getParam("Tail"),              "open",         t + "getParam unclosed value runs to EOS")
	AssertEq(mk(TEXT).getParam2("Line:"),            "rest of line", t + "getParam2 to end of line")
	AssertEq(mk(TEXT).getParam2("Line:", "", 1, 4),  "rest",         t + "getParam2 length")
	AssertEq(mk(TEXT).getParam2("Line:", "", 6),     "of line",      t + "getParam2 start")
	AssertEq(mk(TEXT).getParam2("CR:"),              "crlf",         t + "getParam2 drops the CR of a CRLF line (T-151)")
	AssertEq(mk(TEXT).getParam2("Tail", "", 1),      "\"open",       t + "getParam2 at EOS without newline")
	AssertEq(mk(TEXT).getParam2("Esc", "", 1),       "\"a\"b\"",     t + "getParam2 drops escapes")
	AssertEq(mk(TEXT).getParam2("Nope", "def"),      "def",          t + "getParam2 miss gives def")
	AssertEq(mk(TEXT).find('\n'),                    12,             t + "find integer")
	AssertEq(mk(TEXT).find('\n', 13),                22,             t + "find integer with start")
	AssertEq(mk(TEXT).find('#'),                     null,           t + "find integer miss")
	AssertEq(mk("x\xE9y").find(0xE9),                1,              t + "find integer high byte")
	AssertEq(mk("x\xE9y").find('\xE9'),              1,              t + "find signed char literal")
	AssertEq(mk(TEXT).find('\n', -3),                null,           t + "find integer negative start")
	AssertEq(mk(TEXT).getParam("Hi", "", '\xA7'),    "v\xE9l\xFF",  t + "getParam high-byte separator and value")
	AssertEq(mk(TEXT).getParam("Hi"),                "Daraan",       t + "getParam high-byte value skipped to the next quote")
	AssertEq(mk(TEXT).getParam2("Hi"),               "\xA7v\xE9l\xFF\xA7", t + "getParam2 high-byte line")
	local pm = mk(TEXT); pm.seek(0); pm.find('#')
	AssertEq(pm.tell(), pm.len(),                                    t + "integer find miss leaves the pointer at EOS")
	local ps = mk(TEXT); ps.seek(0); ps.find("#none#")
	AssertEq(ps.tell() <= ps.len(), true,                            t + "string find miss keeps the pointer in range")
	AssertEq(mk(TEXT).tostring(),                    Cold(TEXT).tostring(), t + "tostring agrees")
}

// T-103: a separator found at index 0 is a hit, not a miss. The key's own quote is that
// separator, so the value is what follows it up to the next quote.
AssertEq(dblob("\"Key\" x").getParam("\"Key", "def"), "Key", "getParam: separator at index 0")

// pointer position after a getParam read: one past the closing separator, cold and warm
local pc = Cold(TEXT); pc.getParam("Name"); local pw = Warm(TEXT); pw.getParam("Name")
AssertEq(pw.tell(), pc.tell(), "getParam: pointer position agrees")

// a mutation after the cache was built must not leave a stale answer
local m = Warm("Name \"old\"")
AssertEq(m.getParam("Name"), "old", "mutation: before")
m[6] = "new"
AssertEq(m.getParam("Name"), "new", "mutation: after _set")
m * " Other \"x\""			// _mul appends in place; `+ string` gives a plain string instead
AssertEq(m.getParam("Other"), "x", "mutation: after _mul")

// a dblob built from a string: plain and NUL-bearing data, first and repeat search
local s = dblob("abc NUL-free text")
AssertEq(s.find("text"), 13, "ctor: string-built find")
local z = dblob("ab" + (0).tochar() + "cd text")
AssertEq(z.find("text"), 6, "ctor: NUL-bearing string still found by the byte scan")
AssertEq(z.find("text"), 6, "ctor: NUL-bearing string, repeat search")

TestSummary()
