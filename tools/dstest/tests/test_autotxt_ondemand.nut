// T-270: with Mode=0 a TurnOn ran DoOn on unparsed tables, and kUseInGame=2 left the class
// uncompiled in the game. Own file: the parse runs once per VM.

DTest("T-270: Mode=0 parses the tables on the first TurnOn", function () {
	::gDTexTable._DataTable["DstMode0"] <- ["dst#", 1]	// as a config entry; sugar, parsed it is ["dst1"]
	local obj = World.NewObj("Marker")
	World.SetDN(obj, "DAutoTxtReplMode=0;DAutoTxtReplType=DstMode0")
	World.AddScript(obj, "DAutoTxtRepl")
	AssertEq(::gDTexTable._DataTable["DstMode0"].len(), 2, "Mode=0 does nothing when constructed")
	World.Send(0, obj, "TurnOn")
	World.Pump()
	AssertEq(Property.Get(obj, "OTxtRepr0"), "obj\\txt16\\dst1")
})

// keep last: recompiles DScript_ModdingTools.nut as the game would
DTest("T-270: kUseInGame=2 compiles DAutoTxtRepl in the game", function () {
	local consts = getconsttable().eDAutoTxtRepl, old = consts.kUseInGame
	local Compiled = function (value) {
		consts.kUseInGame = value
		if ("DAutoTxtRepl" in ::getroottable())
			delete ::DAutoTxtRepl
		::dofile("DScript_ModdingTools.nut", true)		// ::, so the classes land in the root table
		return "DAutoTxtRepl" in ::getroottable()
	}
	World.editor = false
	local err = null, two = null, off = null
	try { two = Compiled(2); off = Compiled(false) }
	catch (e) err = e
	consts.kUseInGame = old
	World.editor = true
	if (err != null) throw err
	AssertTrue(two, "kUseInGame=2")
	AssertFalse(off, "kUseInGame=false")
})
