// T-286 / T-101: CSV {field=value} cells were all written to one slot named "key" and an empty table
// took their place in the category. Own file: the CSV is read on the first parse, once per VM.

::gMockFileDir <- "/tmp/dstest_autotxt_"
local f = ::file(::gMockFileDir + "DAutoTxtRepl.csv", "wb+")
foreach (ch in "DstBook;DstBookModel\n_TEXTURES_\nDstPlain;dst#,2\nDstBook;{0=Book#-0,13}{1=Book#-1,13}{KeepIndex=01}\n"
	+ "DBookWithSide;{0=Side#,2};{1=Side}\nDstMixed;plain;{0=x}\n")
	f.writen(ch, 'c')
f.close()

local function Parsed() {
	local obj = World.NewObj("Marker")
	Property.SetSimple(obj, "ModelName", "dstbookmodel")		// detection mode: the nested consumer
	World.AddScript(obj, "DAutoTxtRepl")
	return obj
}

DTest("T-286/T-101: a CSV row of {field=value} cells becomes a nested category", function () {
	local obj = Parsed()
	local book = ::gDTexTable["DstBook"]
	AssertEq(book.len(), 3, "fields 0, 1 and KeepIndex")
	AssertEq(book["KeepIndex"], "01")
	AssertEq(book["0"].len(), 13)
	AssertEq(book["0"][0], "Book1-0")
	AssertEq(book["1"][12], "Book13-1")
	AssertFalse("key" in ::gDTexTable._DataTable, "no literal slot 'key'")
	AssertEq(::gDTexTable["DstPlain"].len(), 2, "plain row")
	// KeepIndex: both fields get the same index
	local a = Property.Get(obj, "OTxtRepr0"), b = Property.Get(obj, "OTxtRepr1")
	AssertEq(a.slice(0, -1) + "1", b)
})

DTest("T-286/T-101: nested rows replace a config category, several cells add up, mixed rows are skipped", function () {
	Parsed()
	local side = ::gDTexTable["DBookWithSide"]
	AssertEq(side.len(), 2)
	AssertEq(side["0"].len(), 2)
	AssertEq(side["1"][0], "Side")
	AssertFalse("DstMixed" in ::gDTexTable._DataTable)
})
