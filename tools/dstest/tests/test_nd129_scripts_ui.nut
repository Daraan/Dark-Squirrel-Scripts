// NewDark 1.28/1.29 upgrades of existing behaviour (lane ND-S): T-228 DAddScript "Script" link, T-230 '>' mod paths,
// T-233 DDirector movement lock, T-238 MCP bridge script_ping. Each path is run on the default API 11 mock (unchanged
// behaviour) and inside WithApi12 (tools/dstest/engine/mock_api12_scripts.nut).

dofile("tools/dstest/engine/mock_api12_scripts.nut", true)

class TestAddedScript extends SqRootScript {}

local function AddScriptRig(dn) {
	local trap = World.NewObj("Marker")
	local target = World.NewObj("Marker")
	World.SetDN(trap, dn)
	World.AddScript(trap, "DAddScript")
	Link.Create("ControlDevice", trap, target)
	return { trap = trap, target = target }
}
local function On(o)  { World.Send(0, o, "TurnOn");  World.Pump() }
local function Off(o) { World.Send(0, o, "TurnOff"); World.Pump() }
local function ScriptLinks(o) {
	local out = []
	foreach (l in Link.GetAll("Script", o, o)) out.append(LinkTools.LinkGetData(l, ""))
	return out
}

// ---- T-228

DTest("T-228: API 11 - kDAddScriptViaLink on still writes slot 4, no link", function () {
	WithConsts({ kDAddScriptViaLink = true }, function () {
		local r = AddScriptRig("DAddScriptScript=\"TestAddedScript\"")
		On(r.trap)
		AssertEq(Property.Get(r.target, "Scripts", "Script 3"), "TestAddedScript")
		AssertEq(ScriptLinks(r.target).len(), 0)
		Off(r.trap)
		AssertEq(Property.Get(r.target, "Scripts", "Script 3"), "")
	})
})

DTest("T-228: API 12 with the switch off (default) keeps the slot", function () {
	WithApi12(function () {
		local r = AddScriptRig("DAddScriptScript=\"TestAddedScript\"")
		On(r.trap)
		AssertEq(Property.Get(r.target, "Scripts", "Script 3"), "TestAddedScript")
		AssertEq(ScriptLinks(r.target).len(), 0)
	})
})

DTest("T-228: API 12 + kDAddScriptViaLink adds one Script link, keeps slot 4 free, TurnOff removes only it", function () {
	WithApi12(function () {
		local r = AddScriptRig("DAddScriptScript=\"TestAddedScript\"")
		Property.Set(r.target, "Scripts", "Script 3", "ForeignScript")		// another mod's slot 4
		local other = Link.Create("Script", r.target, r.target)
		LinkTools.LinkSetData(other, "", "OtherScript")
		On(r.trap)
		On(r.trap)
		AssertTrue(Property.Possessed(r.target, "Scripts"), "links only count on objects with a Scripts property")
		AssertEq(Property.Get(r.target, "Scripts", "Script 3"), "ForeignScript", "slot 4 untouched")
		local names = ScriptLinks(r.target)
		AssertEq(names.len(), 2, "a second TurnOn adds no duplicate link")
		AssertTrue(names.find("TestAddedScript") != null)
		Off(r.trap)
		AssertEq(ScriptLinks(r.target).len(), 1)
		AssertEq(ScriptLinks(r.target)[0], "OtherScript", "only the matching link goes")
		AssertEq(Property.Get(r.target, "Scripts", "Script 3"), "ForeignScript", "slot 4 still untouched")
	}, { kDAddScriptViaLink = true })
})

DTest("T-228: link mode TurnOff without a matching link clears the slot only if it holds this script", function () {
	WithApi12(function () {
		local r = AddScriptRig("DAddScriptScript=\"TestAddedScript\"")
		Property.Add(r.target, "Scripts")
		Property.Set(r.target, "Scripts", "Script 3", "ForeignScript")
		Off(r.trap)
		AssertEq(Property.Get(r.target, "Scripts", "Script 3"), "ForeignScript", "another mod's slot 4 survives a stray TurnOff")
		Property.Set(r.target, "Scripts", "Script 3", "TestAddedScript")	// added to the slot before the switch (older save)
		Off(r.trap)
		AssertEq(Property.Get(r.target, "Scripts", "Script 3"), "")
	}, { kDAddScriptViaLink = true })
})

DTest("T-228: link mode adds no link when a slot of the object or its archetype already names the script", function () {
	WithApi12(function () {
		local r = AddScriptRig("DAddScriptScript=\"TestAddedScript\"")
		local arch = Object.Archetype(r.target)
		Property.Add(arch, "Scripts")
		Property.Set(arch, "Scripts", "Script 1", "testaddedscript")		// case-insensitive, like the engine
		On(r.trap)
		AssertEq(ScriptLinks(r.target).len(), 0)
		Property.Set(arch, "Scripts", "Script 1", "")
	}, { kDAddScriptViaLink = true })
})

local function UndercoverRig(slot3) {
	local ai = World.NewObj("Marker")
	Property.Add(ai, "AI_Alertness"); Property.Set(ai, "AI_Alertness", "Level", 0)
	if (slot3) { Property.Add(ai, "Scripts"); Property.Set(ai, "Scripts", "Script 3", slot3) }
	local trap = World.NewObj("Marker")
	World.SetDN(trap, "DImUndercoverOn=TurnOn;DImUndercoverMode=4;DImUndercoverAutoOff=1;DImUndercoverSelfLit=0;DImUndercoverTarget=" + ai)
	World.AddScript(trap, "DImUndercover")
	On(trap)
	return ai
}

DTest("T-228: DImUndercover with slot 4 taken uses a Script link only in link mode, never beside another DNotSuspAI", function () {
	local ai = UndercoverRig("ForeignScript")								// API 11: the metaproperty fallback
	AssertEq(ScriptLinks(ai).len(), 0)
	AssertTrue(Object.HasMetaProperty(ai, "M-DUndercover8"), "metaproperty fallback")
	WithApi12(function () {
		local ai2 = UndercoverRig("ForeignScript")
		AssertEq(ScriptLinks(ai2).len(), 1); AssertEq(ScriptLinks(ai2)[0], "DNotSuspAI")
		AssertFalse(Object.HasMetaProperty(ai2, "M-DUndercover8"))
		AssertEq(Property.Get(ai2, "Scripts", "Script 3"), "ForeignScript")
		local ai3 = UndercoverRig("DNotSuspAI3")							// another level: no second DNotSuspAI script
		AssertEq(ScriptLinks(ai3).len(), 0)
		local trap = World.NewObj("Marker")								// a second activation at another level adds no second link
		World.SetDN(trap, "DImUndercoverOn=TurnOn;DImUndercoverOff=TurnOff;DImUndercoverMode=4;DImUndercoverAutoOff=1;DImUndercoverSelfLit=0;DImUndercoverEnd=3;DImUndercoverTarget=" + ai2)
		World.AddScript(trap, "DImUndercover")
		On(trap)
		AssertEq(ScriptLinks(ai2).len(), 1)
		Off(trap)															// like the metaproperty it replaces, DoOff removes it
		AssertEq(ScriptLinks(ai2).len(), 0)
		local ai4 = UndercoverRig("")										// slot free: the slot, as before
		AssertEq(Property.Get(ai4, "Scripts", "Script 3"), "DNotSuspAI")
		AssertEq(ScriptLinks(ai4).len(), 0)
	}, { kDAddScriptViaLink = true })
})

DTest("T-228: DImUndercover turned on twice at the same level keeps its link, no metaproperty fallback", function () {
	WithApi12(function () {
		local ai = World.NewObj("Marker")
		Property.Add(ai, "AI_Alertness"); Property.Set(ai, "AI_Alertness", "Level", 0)
		Property.Add(ai, "Scripts"); Property.Set(ai, "Scripts", "Script 3", "ForeignScript")
		local trap = World.NewObj("Marker")
		World.SetDN(trap, "DImUndercoverOn=TurnOn;DImUndercoverMode=4;DImUndercoverAutoOff=1;DImUndercoverSelfLit=0;DImUndercoverTarget=" + ai)
		World.AddScript(trap, "DImUndercover")
		On(trap)
		On(trap)
		AssertEq(ScriptLinks(ai).len(), 1)
		AssertFalse(Object.HasMetaProperty(ai, "M-DUndercover8"), "the same level again is no reason for the fallback")
	}, { kDAddScriptViaLink = true })
})

// ---- T-230

// Two existing directories stand in for mod paths: one given with a trailing slash, one without.
local MODA = "/var/tmp/", MODB = "/tmp", DIR = "/tmp/dstest_nd129_"
local function Put(path, contents) {
	local f = ::file(path, "wb+")
	foreach (ch in contents) f.writen(ch, 'c')
	f.close()
}
local function FileRig() {
	local o = World.NewObj("Marker")
	return World.AddScript(o, "DRelayTrap")
}

DTest("T-230: API 11 - a file only in a mod path is not found", function () {
	::gMockFileDir <- null													// FindFileInPath misses everything
	::gMockModPaths = [MODB]
	Put(MODB + "/dstest_nd129_a.txt", "Key \"mod\"\n")
	::DScript._FileLocCache.clear()
	AssertEq(FileRig().DCheckString(">>dstest_nd129_a.txt>Key"), null)
	AssertEq(::DScript.FindInModPaths("dstest_nd129_a.txt"), null)
	::gMockModPaths = []
})

DTest("T-230: API 12 - after a miss the mod paths are tried in order, the hit is cached", function () {
	WithApi12(function () {
		::gMockFileDir <- null
		::gMockModPaths = [MODA, MODB]
		local name = "dstest_nd129_b.txt"
		try ::remove(MODA + name) catch (e) {}
		Put(MODB + "/" + name, "Key \"fromB\"\n")
		AssertEq(FileRig().DCheckString(">>" + name + ">Key"), "fromB")
		AssertEq(::DScript._FileLocCache[name], MODB + "/" + name, "a '/' is added between path and name")
		Put(MODA + name, "Key \"fromA\"\n")
		AssertEq(FileRig().DCheckString(">>" + name + ">Key"), "fromB", "cached path (T-155)")
		::DScript._FileLocCache.clear()
		AssertEq(FileRig().DCheckString(">>" + name + ">Key"), "fromA", "first mod path wins, no '/' doubled")
		AssertEq(::DScript._FileLocCache[name], MODA + name)
		AssertEq(FileRig().DCheckString(">>dstest_nd129_missing.txt>Key"), null)
	})
})

DTest("T-230: API 12 - FindFileInPath still wins when it finds the file", function () {
	WithApi12(function () {
		::gMockFileDir <- DIR + "base_"
		::gMockModPaths = [MODB]
		Put(DIR + "base_c.txt", "Key \"base\"\n")
		Put(MODB + "/c.txt", "Key \"mod\"\n")
		AssertEq(FileRig().DCheckString(">>c.txt>Key"), "base")
		::gMockFileDir <- null
	})
})

DTest("T-230: a GetModPath that ignores `which` ends the search", function () {
	WithApi12(function () {
		local v = ::Version
		::Version = (class { function GetModPath(sref, which = -1) { sref.set("same"); return 0 } })()
		try AssertEq(::DScript.FindInModPaths("nd_none.txt"), null)
		catch (e) { ::Version = v; throw e }
		::Version = v
	})
})

// ---- T-233

local function DirectorRig(dn) {
	local dir = World.NewObj("Marker")
	local w1 = World.NewObj("Marker"), w2 = World.NewObj("Marker")
	Link.Create("TPathInit", dir, w1)
	Link.Create("TPath", w1, w2)
	World.SetDN(dir, "DDirectorOff=TurnOff;" + dn)						// DDirector has no Off message by default
	World.AddScript(dir, "DDirector")
	return dir
}

DTest("T-233: API 11 - the switch on calls no LockMovement", function () {
	WithConsts({ kDDirectorLockMovement = true }, function () {
		local dir = DirectorRig("")
		On(dir)
		Off(dir)
		AssertEq(World.TraceCalls("Camera", "LockMovement").len(), 0)
		AssertEq(Quest.Get("HIDE_UI_ELEMENTS"), 0, "the old UI hiding still runs and is undone")
	})
})

DTest("T-233: API 12 - switch off (default): no lock", function () {
	WithApi12(function () {
		local dir = DirectorRig("")
		On(dir)
		Off(dir)
		AssertEq(World.TraceCalls("Camera", "LockMovement").len(), 0)
	})
})

DTest("T-233: an unlock after the switch went off still releases our own lock (mid-ride save)", function () {
	WithApi12(function () {
		local dir = DirectorRig("")
		WithConsts({ kDDirectorLockMovement = true }, function () { On(dir) })
		Off(dir)															// switch back off
		local calls = World.TraceCalls("Camera", "LockMovement")
		AssertEq(calls.len(), 2); AssertEq(calls[1][0], false)
	})
})

DTest("T-233: API 12 + kDDirectorLockMovement locks for the ride and unlocks at its end", function () {
	WithApi12(function () {
		local dir = DirectorRig("")
		On(dir)
		local calls = World.TraceCalls("Camera", "LockMovement")
		AssertEq(calls.len(), 1); AssertEq(calls[0][0], true)
		AssertEq(Quest.Get("HIDE_UI_ELEMENTS"), 255, "UI hiding is kept")
		World.Send(0, dir, "BeginScript"); World.Pump()						// as after a load: the lock is re-applied
		calls = World.TraceCalls("Camera", "LockMovement")
		AssertEq(calls.len(), 2); AssertEq(calls[1][0], true)
		Off(dir)
		calls = World.TraceCalls("Camera", "LockMovement")
		AssertEq(calls.len(), 3); AssertEq(calls[2][0], false)
	}, { kDDirectorLockMovement = true })
})

DTest("T-233: no lock with Freelook or AllowCancel=2, and no unlock either", function () {
	WithApi12(function () {
		foreach (dn in ["DDirectorFreelook=1", "DDirectorAllowCancel=2"]) {
			World.trace.clear()
			local dir = DirectorRig(dn)
			On(dir)
			AssertEq(World.TraceCalls("Camera", "LockMovement").len(), 0, dn)
			Off(dir)
			AssertEq(World.TraceCalls("Camera", "LockMovement").len(), 0, dn + ": nothing of ours to unlock")
		}
	}, { kDDirectorLockMovement = true })
})

DTest("T-244: a default (FixedTime) ride survives a load - no per-frame re-registration on a null database", function () {
	local dir = DirectorRig("")
	On(dir)
	local saved = ::DHandler.PerFrame_database
	::DHandler.PerFrame_database = null										// as after a load with no per-frame user
	try {
		World.Send(0, dir, "BeginScript"); World.Pump()					// threw: indexing null with string
		AssertEq(::DHandler.PerFrame_database, null, "a timer ride is not a per-frame user")
	} catch (e) { ::DHandler.PerFrame_database = saved; throw e }
	::DHandler.PerFrame_database = saved
	Off(dir)
	AssertEq(Quest.Get("HIDE_UI_ELEMENTS"), 0)
})

// ---- T-238

class TestBridge extends DMCPBridge {
	polls = 0
	function Poll() { polls++ }
}

DTest("T-238: a Ping / MCPPoll message pumps the bridge like script_test, other messages do not", function () {
	local o = World.NewObj("Marker")
	local b = World.AddScript(o, "TestBridge")
	local registered = false												// T-243: OnBeginScript threw before it registered
	foreach (d in ::DHandler.PerFrame_database) registered = registered || d[1] == b
	AssertTrue(registered, "the bridge polls per frame in game mode")
	::DHandler.ClearData("PerFrame_Active")									// no frame loop in the message pump
	foreach (m in ["DoUpdates", "TurnOn", "Timer"]) World.Send(0, o, m)
	World.Pump()
	AssertEq(b.polls, 0)
	foreach (m in ["Ping", "MCPPoll", "ScriptPing", "ping"]) World.Send(0, o, m)
	World.Pump()
	AssertEq(b.polls, 4)
})
