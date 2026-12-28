// T-287: with kUseInGame set, DAutoTxtRepl compiled in the game but the default Mode=1 never ran it there.
// Own file: it recompiles DScript_ModdingTools.nut as the game would.

DTest("T-287: kUseInGame 1 and 2 make the default Mode run in the game; Mode=1 opts out", function () {
	local consts = getconsttable().eDAutoTxtRepl, old = consts.kUseInGame
	local tex = ::gDTexTable._DataTable, mod = ::gDModTable._DataTable
	tex["DstGame"] <- ["dstgame"]
	local err = null, got = []
	World.editor = false
	try {
		foreach (value in [1, 2]) {
			consts.kUseInGame = value		// an enum: baked in when the file compiles
			::gDTexTable <- tex				// the class wraps these again
			::gDModTable <- mod
			::Quest.Delete("DAutoTxtReplDone")
			delete ::DAutoTxtRepl
			::dofile("DScript_ModdingTools.nut", true)
			foreach (dn in ["", ";DAutoTxtReplMode=1"]) {
				local obj = World.NewObj("Marker")
				World.SetDN(obj, "DAutoTxtReplType=DstGame" + dn)
				World.AddScript(obj, "DAutoTxtRepl")
				got.append(Property.Get(obj, "OTxtRepr0") == "obj\\txt16\\dstgame")
			}
		}
	}
	catch (e) err = e
	consts.kUseInGame = old
	World.editor = true
	if (err != null) throw err
	AssertTrue(got[0], "kUseInGame=1")
	AssertFalse(got[1], "kUseInGame=1, Mode=1")
	AssertTrue(got[2], "kUseInGame=2")
	AssertFalse(got[3], "kUseInGame=2, Mode=1")
})
