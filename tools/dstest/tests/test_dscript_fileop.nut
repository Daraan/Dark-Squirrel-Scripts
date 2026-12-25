// The '>' Design Note operator end to end: DCheckString -> FindFileInPath -> dblob.open
// -> getParam / getParam2. The mock's FindFileInPath resolves into ::gMockFileDir.

::gMockFileDir <- "/tmp/dstest_fileop_"

local function Put(name, contents) {
	local f = ::file(::gMockFileDir + name, "wb+")
	foreach (ch in contents) f.writen(ch, 'c')
	f.close()
	return name
}

local function Rig() {
	local o = World.NewObj("Marker")
	return World.AddScript(o, "DRelayTrap")
}

local TEXT = "Intro \"skip me\"\nName \"Daraan\"\nSingle 'quoted'\nEsc \"a\\\"b\"\nLine: rest of line\nNum \"42\"\n"

DTest("'>' getParam form reads the quoted value", function () {
	local s = Rig(), f = Put("a.txt", TEXT)
	AssertEq(s.DCheckString(">strings/>" + f + ">Name"), "Daraan")
	AssertEq(s.DCheckString(">strings/>" + f + ">Num"), 42, "the value is itself run through DCheckString")
})

DTest("'>' custom separator and #n offset", function () {
	local s = Rig(), f = Put("b.txt", TEXT)
	AssertEq(s.DCheckString(">strings/>" + f + ">Single>#0>'"), "quoted")
	// #n starts the key search at byte n: past the first "Name" there is none
	AssertEq(s.DCheckString(">strings/>" + f + ">Name>#30"), null)
})

DTest("'>' offset key starts the search behind that key", function () {
	local s = Rig(), f = Put("c.txt", "A \"first\"\nSection2\nA \"second\"\n")
	AssertEq(s.DCheckString(">strings/>" + f + ">A"), "first")
	AssertEq(s.DCheckString(">strings/>" + f + ">A>Section2"), "second")
})

DTest("'>' getParam2 begin,end form reads to the end of the line", function () {
	local s = Rig(), f = Put("d.txt", TEXT)
	AssertEq(s.DCheckString(">strings/>" + f + ">Line:>#0>1,0"), "rest of line")
	AssertEq(s.DCheckString(">strings/>" + f + ">Line:>#0>1,4"), "rest", "length limits the read")
})

DTest("'>' an empty offset field skips the offset (T-117)", function () {
	local s = Rig(), f = Put("skip.txt", TEXT)
	AssertEq(s.DCheckString(">strings/>" + f + ">Line:>>1,0"), "rest of line", "begin,end form without an offset")
	AssertEq(s.DCheckString(">strings/>" + f + ">Single>>'"), "quoted", "separator form without an offset")
	AssertEq(s.DCheckString(">strings/>" + f + ">Line:>>1,4"), "rest")
})

DTest("'>' leading and trailing '>' keep the field numbering (T-117)", function () {
	local s = Rig(), f = Put("edges.txt", TEXT)
	AssertEq(s.DCheckString(">strings/>" + f + ">Name"), "Daraan", "the leading '>' is field 0")
	AssertEq(s.DCheckString(">strings/>" + f + ">Name>"), "Daraan", "a trailing '>' adds no field")
	AssertEq(s.DCheckString(">strings/>" + f + ">Line:>#0>1,0>"), "rest of line", "trailing '>' after begin,end")
	AssertEq(s.DCheckString(">strings/>" + f + ">Single>>'>>"), "quoted", "several trailing '>'")
	AssertEq(s.DCheckString(">>" + f + ">Name"), "Daraan", "an empty path field")
})

DTest("'>' escaped separator inside the value", function () {
	local s = Rig(), f = Put("e.txt", TEXT)
	AssertEq(s.DCheckString(">strings/>" + f + ">Esc"), "a\"b")
})

DTest("'>' missing key and missing file give null", function () {
	local s = Rig(), f = Put("f.txt", TEXT)
	AssertEq(s.DCheckString(">strings/>" + f + ">NoSuchKey"), null)
	AssertEq(s.DCheckString(">strings/>does_not_exist.txt>Name"), null)
})

DTest("'>' the same lookup repeated gives the same answer", function () {
	local s = Rig(), f = Put("g.txt", TEXT)
	for (local i = 0; i < 4; i++) {
		AssertEq(s.DCheckString(">strings/>" + f + ">Name"), "Daraan", "eval " + i)
		AssertEq(s.DCheckString(">strings/>" + f + ">A>Name"), null, "offset-key miss, eval " + i)
		AssertEq(s.DCheckString(">strings/>" + f + ">Line:>#0>1,0"), "rest of line", "eval " + i)
	}
})

DTest("'>' line form on a CRLF file gives the value without the CR (T-151)", function () {
	local s = Rig(), f = Put("h.txt", "Line: crlf value\r\nNum: 7\r\n")
	AssertEq(s.DCheckString(">strings/>" + f + ">Line:>#0>1,0"), "crlf value")
	AssertEq(s.DCheckString(">strings/>" + f + ">Num:>#0>1,0"), 7, "a number parses once the CR is gone")
	AssertEq(s.DCheckString(">strings/>" + f + ">Num:>#0>1,0"), 7, "repeat, from the cache")
})

DTest("'>' on an empty file gives null, not a script error", function () {
	local s = Rig(), f = Put("empty.txt", "")
	AssertEq(s.DCheckString(">strings/>" + f + ">Name"), null)
	AssertEq(s.DCheckString(">strings/>" + f + ">Name"), null, "repeat")
})

local function UICount(needle) {
	local n = 0
	foreach (t in World.TraceCalls("DarkUI", "TextMessage"))
		if (t[0].find(needle) != null) n++
	return n
}

// Runs fn; returns how many monolog lines (::print, editor only) contain needle.
local function MonologCount(needle, fn) {
	local n = 0, orig = ::print
	::print <- function (s) { if (s.tostring().find(needle) != null) n++ }
	try fn() catch (e) { ::print <- orig; throw e }
	::print <- orig
	return n
}

DTest("'>' an out-of-range #offset resolves as absent and warns in the monolog only", function () {
	local s = Rig(), f = Put("off.txt", TEXT)
	local ui = UICount("past the end")
	AssertEq(MonologCount("past the end", function () {
		AssertEq(s.DCheckString(">strings/>" + f + ">Name>#9999"), null)
		AssertEq(s.DCheckString(">strings/>" + f + ">Name>#9999"), null, "repeat, from the file cache")
	}), 2, "one warning per evaluation")
	AssertEq(MonologCount("past the end", function () {
		AssertEq(s.DCheckString(">strings/>" + f + ">Name>#" + TEXT.len()), null)
	}), 1, "#offset == file length: nothing can match, warns too (F-5)")
	AssertEq(MonologCount("past the end", function () {
		AssertEq(s.DCheckString(">strings/>" + f + ">Name>#0"), "Daraan")
	}), 0, "an in-range offset does not warn")
	AssertEq(UICount("past the end"), ui, "no on-screen text in the game (F-1)")
})

DTest("'>' an offset key missing from the file warns in the monolog only and reads from 0", function () {
	local s = Rig(), f = Put("offkey.txt", TEXT)
	local ui = UICount("not found in file")
	AssertEq(MonologCount("not found in file", function () {
		AssertEq(s.DCheckString(">strings/>" + f + ">Name>NoSuchKey"), "Daraan")
	}), 1)
	AssertEq(UICount("not found in file"), ui, "no on-screen text")
})

DTest("'>' caches the resolved path per file name (T-155)", function () {
	local s = Rig(), f = Put("loc.txt", TEXT)
	AssertEq(s.DCheckString(">strings/>" + f + ">Name"), "Daraan")
	local dir = ::gMockFileDir
	::gMockFileDir = null                     // FindFileInPath now fails for every name
	try {
		AssertEq(s.DCheckString(">strings/>" + f + ">Name"), "Daraan", "served from the cached path")
		AssertEq(s.DCheckString(">strings/>never_seen.txt>Name"), null, "an unseen name still needs the path search")
	} catch (e) { ::gMockFileDir = dir; throw e }
	::gMockFileDir = dir
})

DTest("'>' a missing file is not cached: it is found once it exists (T-155)", function () {
	local s = Rig(), name = "late.txt"
	try ::remove(::gMockFileDir + name) catch (e) {}
	AssertEq(s.DCheckString(">strings/>" + name + ">Name"), null)
	Put(name, TEXT)
	AssertEq(s.DCheckString(">strings/>" + name + ">Name"), "Daraan")
})

DTest("'>' a cached path whose file vanished gives null, then heals (T-155 null guard)", function () {
	local s = Rig(), f = Put("gone.txt", TEXT)
	AssertEq(s.DCheckString(">strings/>" + f + ">Name"), "Daraan")
	::remove(::gMockFileDir + f)
	AssertEq(s.DCheckString(">strings/>" + f + ">Name"), null, "no script error on the dead path")
	AssertEq(s.DCheckString(">strings/>" + f + ">Name>Intro"), null, "offset-key form: guard is before ofile.find")
	AssertFalse(f in ::DScript._FileLocCache, "the dead path was evicted")
	Put(f, TEXT)
	AssertEq(s.DCheckString(">strings/>" + f + ">Name"), "Daraan", "found again after recreation")
})

DTest("'>' an empty file or key field, or a 7th field, is a format error (T-117)", function () {
	local s = Rig(), f = Put("bad.txt", TEXT)
	local ui = UICount("wrong format")
	AssertEq(s.DCheckString(">strings/>" + f + ">>#0"), null, "empty key")
	AssertEq(s.DCheckString(">strings/>>Name"), null, "empty file")
	AssertEq(s.DCheckString(">strings/>" + f + ">Name>>>x"), null, "7 fields (threw: index 7)")
	AssertEq(s.DCheckString(">strings/>" + f + ">Name>#0>1,0>x"), null, "7 non-empty fields")
	AssertEq(UICount("wrong format"), ui + 4, "one ERROR each")
})

DTest("'>' objnames with an empty object field is a format error, not a script error (T-117 F-1)", function () {
	local s = Rig()
	local ui = UICount("wrong format")
	AssertEq(s.DCheckString(">>objnames"), null)
	AssertEq(s.DCheckString(">>objdescs"), null)
	AssertEq(UICount("wrong format"), ui + 2, "one ERROR each")
})
