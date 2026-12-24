dofile("stubs.nut", true)
dofile("assert.nut", true)
dofile("../../DScript File&Blob.nut", true)

// dblob.open caches each file by path (the '>' operator's entry point).
function Put(name, contents){
	local f = ::file(name, "wb+")
	foreach (ch in contents) f.writen(ch, 'c')
	f.close()
	return name
}

Put("tmp_open.txt", "Name \"Daraan\"\nLine: one\n")

local a = dblob.open("tmp_open.txt")
AssertEq(a._searched, 0, "open: first open starts cold")
AssertEq(a.getParam("Name"), "Daraan", "open: first read")

local b = dblob.open("tmp_open.txt")
AssertEq(b._searched, 1, "open: a reopened file goes native at once")
AssertEq(b.getParam("Name"), "Daraan", "open: second read")
AssertTrue(b._strCache != null, "open: second read built the string")

local c = dblob.open("tmp_open.txt")
AssertTrue(c._strCache != null, "open: third open starts with the cached string")
AssertEq(c.getParam2("Line:"), "one", "open: third read")
AssertEq(c.find("Line"), 14, "open: native find on the cached string")

// a caller mutating its dblob must not change what the next open() returns
c[6] = "XXXXXX"
AssertEq(c.getParam("Name"), "XXXXXX", "open: the mutated copy sees its own change")
AssertEq(dblob.open("tmp_open.txt").getParam("Name"), "Daraan", "open: the cache is untouched")

// path and filename are joined before the lookup
AssertEq(dblob.open("open.txt", "tmp_").getParam("Name"), "Daraan", "open: path + filename")

// an edit that changes the length is picked up
Put("tmp_open.txt", "Name \"Someone else\"\n")
AssertEq(dblob.open("tmp_open.txt").getParam("Name"), "Someone else", "open: length change re-reads")
// policy: a same-length edit is NOT seen until script_reload clears the cache
Put("tmp_open.txt", "Name \"Someone ELSE\"\n")
AssertEq(dblob.open("tmp_open.txt").getParam("Name"), "Someone else", "open: same-length edit served from cache")

// an empty file - or a cached one truncated to empty - is an empty dblob, not a throw
// (readblob(0) throws "no data left to read"; Core calls getParam on the result)
Put("tmp_open_empty.txt", "")
AssertEq(dblob.open("tmp_open_empty.txt").getParam("Name", "def"), "def", "open: empty file")
Put("tmp_open.txt", "")
AssertEq(dblob.open("tmp_open.txt").getParam("Name", "def"), "def", "open: cached file truncated to empty")
// refilled at the SAME length as the entry cached before the truncation: must not be stale
Put("tmp_open.txt", "Name \"Refilled now\"\n")
AssertEq(dblob.open("tmp_open.txt").getParam("Name"), "Refilled now", "open: truncation drops the cache entry")

// a missing file is not cached and still returns null
AssertEq(dblob.open("tmp_open_missing.txt"), null, "open: missing file")
AssertTrue(!("tmp_open_missing.txt" in dblob._openCache), "open: missing file not cached")

// NUL-bearing files stay on the byte scan, reopened or not
Put("tmp_open_nul.txt", "ab" + (0).tochar() + "Key \"v\"")
for (local i = 0; i < 3; i++)
	AssertEq(dblob.open("tmp_open_nul.txt").getParam("Key"), "v", "open: NUL file, read " + i)

// an out-of-range start/offset misses on every evaluation, cold and warm alike
Put("tmp_open_off.txt", "ENVMAPVAR stuff\n")
for (local i = 0; i < 3; i++){
	AssertEq(dblob.open("tmp_open_off.txt").getParam2("ENV", "DEF", 0, 3, 9999), "DEF", "open: offset past EOS, eval " + i)
	AssertEq(dblob.open("tmp_open_off.txt").find("ENV", 9999), null, "open: find start past EOS, eval " + i)
	AssertEq(dblob.open("tmp_open_off.txt").find('E', 9999), null, "open: integer find start past EOS, eval " + i)
	AssertEq(dblob.open("tmp_open_off.txt").find("stuff", -9999), 10, "open: start before 0 clamps, eval " + i)
}

// the shared entry's string comes from the pristine bytes, not from one instance's copy
Put("tmp_open_poison.txt", "Name \"clean\"\n")
dblob.open("tmp_open_poison.txt")					// 1st: creates the entry
local pz = dblob.open("tmp_open_poison.txt")		// 2nd: would build the shared string
pz.myblob.seek(6); pz.myblob.writen('X', 'c')		// a raw write that bypasses _invalidate
pz.find("Name")
AssertEq(dblob.open("tmp_open_poison.txt").getParam("Name"), "clean", "open: raw write cannot poison the shared string")

TestSummary()
