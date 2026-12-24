// dstest bench -- string IO: the '>' Design Note operator and dfile/dblob/dCSV.
// Run: bash tools/dstest/run_tests.sh bench_fileio.nut     (numbers: BENCH.md "String IO")
//
// sq timing is a proxy for squirrel.osm: compare ratios only. "opens/eval" counts ::file()
// calls, i.e. whether the file is re-opened (and re-scanned) on every evaluation.

local DIR = "/tmp/dstest_fileio_"	// file-name prefix; /tmp, not /mnt/c, so WSL 9P does not inflate open cost
local SIZES = [1024, 8192, 32768]

// ---- fixtures ---------------------------------------------------------------

// A realistic parameter file: one `Key0001 "value 1"` line per entry, padded to `size`.
local function MakeParamText(size) {
	local parts = [], n = 0, i = 0
	while (n < size - 40) {
		local line = ::format("Key%04d \"value %d\"\n", i, i)
		parts.append(line); n += line.len(); i++
	}
	parts.append("LastKey \"found it\"\n")
	parts.append("LineKey: line value\n")
	local s = ""
	foreach (p in parts) s += p
	return s
}

local function MakeCSVText(size) {
	local s = "Name\tA\tB\tC\n", i = 0
	while (s.len() < size) {
		s += ::format("Row%d\t%d\t'quoted %d'\t// comment\n", i, i * 2, i)
		i++
	}
	return s
}

local function WriteFile(name, contents) {
	local f = ::file(DIR + name, "wb+")
	foreach (ch in contents) f.writen(ch, 'c')
	f.close()
	return name
}

// Count ::file() calls without touching DScript: wrap the stdlib constructor.
::gOpens <- 0
local _file = ::file
::file <- function (path, mode) { ::gOpens++; return _file(path, mode) }

::gMockFileDir <- DIR		// mock FindFileInPath resolves into DIR, so '>' runs end to end

local function Time(n, fn) {
	local t0 = clock()
	for (local i = 0; i < n; i++) fn()
	return (clock() - t0) * 1e6 / n
}

local rows = []
local function Row(name, n, fn) {
	fn(); fn()			// steady state: the first evals of a file pay a one-off scan and string build
	::gOpens = 0
	local us = Time(n, fn)
	rows.append({ name = name, us = us, opens = ::gOpens.tofloat() / n })
}

DTest("bench string IO", function () {
	local o = World.NewObj("Marker")
	World.SetDN(o, "")
	local s = World.AddScript(o, "DRelayTrap")

	foreach (size in SIZES) {
		local fname = WriteFile("bench_param_" + size + ".txt", MakeParamText(size))
		// '>' operator, getParam form, key at the END (the scan's worst case)
		local q = ">strings/>" + fname + ">LastKey"
		AssertEq(s.DCheckString(q), "found it", "'>' getParam form must resolve")
		Row(::format("'>' getParam, key at end, %d B", size), 200, function () { s.DCheckString(q) })
		// '>' key near the start
		local q0 = ">strings/>" + fname + ">Key0001"
		AssertEq(s.DCheckString(q0), "value 1")
		Row(::format("'>' getParam, key at start, %d B", size), 200, function () { s.DCheckString(q0) })
		// '>' getParam2 form: begin,end slice to end of line, explicit #0 offset (T-117)
		local q2 = ">strings/>" + fname + ">LineKey:>#0>1,0"
		AssertEq(s.DCheckString(q2), "line value")
		Row(::format("'>' getParam2 line form, %d B", size), 200, function () { s.DCheckString(q2) })
		// '>' offset-key form: find "Key0003" first, then the key behind it - two searches per eval
		local q3 = ">strings/>" + fname + ">LastKey>Key0003"
		AssertEq(s.DCheckString(q3), "found it")
		Row(::format("'>' getParam after offset key, %d B", size), 200, function () { s.DCheckString(q3) })
	}

	// floor: DCheckString on a plain string, no operator
	Row("DCheckString plain string (floor)", 2000, function () { s.DCheckString("plain") })
	// .str goes to the engine's Data.GetString; DScript only splits the string.
	Row("'>' .str lookup (engine Data.GetString)", 2000,
		function () { s.DCheckString(">strings/>book.str>MyKey") })

	// dblob directly
	foreach (size in SIZES) {
		local text = MakeParamText(size)
		local b = dblob(text)
		Row(::format("dblob.getParam fresh blob, %d B", size), 100,
			function () { dblob(text).getParam("LastKey") })
		Row(::format("dblob.getParam same blob, %d B", size), 1000,
			function () { b.getParam("LastKey") })
		Row(::format("dblob.find fresh blob, %d B", size), 100,
			function () { dblob(text).find("LastKey") })
		Row(::format("dblob.tostring, %d B", size), 50,
			function () { dblob(text).tostring() })
		Row(::format("string build alone (_joinBytes), %d B", size), 50,
			function () { b._joinBytes(0, b.len()) })
		local fname = WriteFile("bench_open_" + size + ".txt", text)
		Row(::format("dblob.open + getParam, %d B", size), 100,
			function () { dblob.open(DIR + fname).getParam("LastKey") })
	}

	// dCSV parse
	foreach (size in [1024, 8192]) {
		local fname = WriteFile("bench_csv_" + size + ".csv", MakeCSVText(size))
		local c = dCSV.open(fname, { path = DIR })
		AssertEq(c["Row1"][2], "quoted 1", "csv parse sanity")
		Row(::format("dCSV.open parse, %d B", size), 20, function () { dCSV.open(fname, { path = DIR }) })
	}

	print("\n[bench] string IO; clock() CPU time\n")
	print("| Path | us/eval | opens/eval |\n|---|---:|---:|\n")
	foreach (r in rows)
		print(::format("| %s | %.1f | %.2f |\n", r.name, r.us, r.opens))
})
