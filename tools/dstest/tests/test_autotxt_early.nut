// T-274: gDTexTable/gDModTable have their delegate from load, not only after the first DoOn.
// Own file on purpose: the delegate is class-level and survives World.Reset(), so no DAutoTxtRepl may run here.
// Seeds and asserts go through _DataTable, so each test stands on its own.

DTest("T-274: before any DAutoTxtRepl, delete TexTable[\"Category:value\"] removes that entry", function () {
	::gDTexTable._DataTable.DstCat <- ["a", "Bee", "c"]
	delete ::gDTexTable["DstCat:bee"]
	AssertEq(::gDTexTable._DataTable.DstCat.len(), 2)
	AssertEq(::gDTexTable._DataTable.DstCat[1], "c")
})

DTest("T-274: before any DAutoTxtRepl, a new or existing category goes to the data table", function () {
	::gDTexTable.DstNew <- ["a"]
	::gDModTable.DstNew <- ["m"]
	AssertTrue("DstNew" in ::gDTexTable._DataTable, "TexTable")
	AssertTrue("DstNew" in ::gDModTable._DataTable, "ModTable")
	::gDTexTable.DstNew <- ["b"]							// existing category: extended
	AssertEq(::gDTexTable.DstNew.len(), 2, "read through")
})
