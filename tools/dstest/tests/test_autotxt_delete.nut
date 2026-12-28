// T-274: the delegate had _del, but Squirrel calls _delslot, so `delete TexTable["Category:value"]` threw.

// parse the tables first; the case without a DAutoTxtRepl is in test_autotxt_early.nut
local function Parsed() {
	World.AddScript(World.NewObj("Marker"), "DAutoTxtRepl")
}

DTest("T-274: delete TexTable[\"Category:value\"] removes that entry only", function () {
	Parsed()
	::gDTexTable["DstCat"] <- ["a", "Bee", "c"]
	delete ::gDTexTable["DstCat:bee"]						// the category is case-sensitive, the value is not
	AssertEq(::gDTexTable["DstCat"].len(), 2)
	AssertEq(::gDTexTable["DstCat"][1], "c")
	delete ::gDTexTable["DstCat:missing"]					// nothing to remove, no error
	AssertEq(::gDTexTable["DstCat"].len(), 2)
})

DTest("T-274: delete TexTable[\"Category\"] removes the category", function () {
	Parsed()
	::gDModTable["DstCat"] <- ["a"]
	delete ::gDModTable["DstCat"]
	AssertFalse("DstCat" in ::gDModTable._DataTable)
})
