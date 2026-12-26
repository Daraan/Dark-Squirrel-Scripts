// T-243 (DMCPBridge.OnBeginScript) and T-244 (DDirector saved mid-ride). From test_nd129_scripts_ui.nut, API 11 only.

local function On(o) {
	World.Send(0, o, "TurnOn")
	::DHandler.ClearData("PerFrame_Active")								// no frame loop in the message pump
	World.Pump()
}
local function Off(o) { World.Send(0, o, "TurnOff"); World.Pump() }

local function DirectorRig(dn) {
	local dir = World.NewObj("Marker")
	local w1 = World.NewObj("Marker"), w2 = World.NewObj("Marker")
	Link.Create("TPathInit", dir, w1)
	Link.Create("TPath", w1, w2)
	World.SetDN(dir, "DDirectorOff=TurnOff;" + dn)						// DDirector has no Off message by default
	World.AddScript(dir, "DDirector")
	return dir
}

// BeginScript as after a load with no other per-frame user
local function LoadWithEmptyRegistry(dir, check) {
	local saved = ::DHandler.PerFrame_database
	::DHandler.PerFrame_database = null
	try {
		World.Send(0, dir, "BeginScript"); World.Pump()
		check(::DHandler.PerFrame_database)
	} catch (e) { ::DHandler.PerFrame_database = saved; throw e }
	::DHandler.PerFrame_database = saved
}

DTest("T-244: a default (FixedTime) ride survives a load - no per-frame re-registration on a null database", function () {
	local dir = DirectorRig("")
	On(dir)
	LoadWithEmptyRegistry(dir, function (db) { AssertEq(db, null, "a timer ride is not a per-frame user") })
	Off(dir)
	AssertEq(Quest.Get("HIDE_UI_ELEMENTS"), 0)
})

DTest("T-244: a FixedTime=0 ride is re-registered per frame after a load", function () {
	local dir = DirectorRig("DDirectorFixedTime=0")
	On(dir)
	local saved = ::DHandler.PerFrame_database
	::DHandler.PerFrame_database = {}									// as after a load: the entry is gone
	try {
		World.Send(0, dir, "BeginScript"); World.Pump()
		AssertEq(::DHandler.PerFrame_database.len(), 1)
	} catch (e) { ::DHandler.PerFrame_database = saved; throw e }
	::DHandler.PerFrame_database = saved
	Off(dir)
})

class TestBridge extends DMCPBridge {
	polls = 0
	function Poll() { polls++ }
}

DTest("T-243: DMCPBridge registers per frame at BeginScript", function () {
	local o = World.NewObj("Marker")
	local b = World.AddScript(o, "TestBridge")
	local registered = false
	foreach (d in ::DHandler.PerFrame_database) registered = registered || d[1] == b
	AssertTrue(registered, "the bridge polls per frame in game mode")
})
