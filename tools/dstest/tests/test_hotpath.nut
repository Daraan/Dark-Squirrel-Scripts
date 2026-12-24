// Lane I (hot path): characterization of the per-message path for scripts whose Design Note
// has few or no keys of their own. Written green against the unoptimised core (1deb189), so
// P-3 (keyless fast path), P-2 (slot mask) and P-1 (FrameUpdate action) must keep it green.

dofile("tools/dstest/tests/_params_rig.nut", true)

class ProbeDefOn extends ProbeTrap {		// a class-level DefOn list and no DefOff
	DefOn  = "+Foo+Bar"
	DefOff = null
}

class HotTrig extends DTrigger {			// relays the trigger messages via the T namespace
	function DoOn(DN)  { ::gCaught.append("DoOn");  TriggerMessages("On", DN) }
	function DoOff(DN) { ::gCaught.append("DoOff"); TriggerMessages("Off", DN) }
}

local function Seq() {
	local s = ""
	foreach (x in ::gCaught) s += (s == "" ? "" : ",") + x
	return s
}

PBoth("no Design Note: TurnOn/TurnOff act, other messages do not", function (cls) {
	local trap = PRig(cls, "")
	PFire(trap, "TurnOn"); PFire(trap, "Foo"); PFire(trap, "TurnOff")
	AssertEq(Seq(), "TurnOn,TurnOff")
})

PBoth("a Design Note with only another script's keys behaves like none", function (cls) {
	local trap = World.NewObj("Marker"), target = World.NewObj("Marker")
	World.SetDN(trap, "DOtherScriptOn=Foo;DOtherScriptCount=1;DOtherScriptDelay=5")
	World.AddScript(trap, cls)
	World.AddScript(target, "TestCatcher")
	Link.Create("ControlDevice", trap, target)
	::gCaught = []
	PFire(trap, "TurnOn"); PFire(trap, "Foo"); PFire(trap, "TurnOn"); PFire(trap, "TurnOff")
	AssertEq(Seq(), "TurnOn,TurnOn,TurnOff")
})

PBoth("keyless: the next script on the object still gets the message (no ExclusiveMessage)", function (cls) {
	local trap = PRig(cls, "", "TrapSpy")
	PFire(trap, "TurnOn")
	AssertEq(::gSpied.len(), 1)
	local excl = PRig(cls, "ExclusiveMessage=1", "TrapSpy")
	PFire(excl, "TurnOn")
	AssertEq(::gSpied.len(), 0, "ExclusiveMessage=1 blocks")
})

DTest("Copies=2 with a keyless copy: the base counts, the copy acts every time", function () {
	local trap = PRig("ProbeTrap", "Copies=2;Count=1")
	PFire(trap); PFire(trap)
	AssertEq(Seq(), "TurnOn,Copy2On,Copy2On")
})

DTest("Copies=2 with a keyless base: the copy's own Count applies to the copy only", function () {
	local trap = PRig("ProbeTrap", "Copies=2;2Count=1")
	PFire(trap); PFire(trap)
	AssertEq(Seq(), "TurnOn,Copy2On,TurnOn")
})

DTest("class DefOn list and DefOff = null", function () {
	local trap = PRig("ProbeDefOn", "")
	PFire(trap, "Foo"); PFire(trap, "TurnOn"); PFire(trap, "Bar"); PFire(trap, "TurnOff")
	AssertEq(Seq(), "TurnOn,TurnOn", "Foo and Bar turn on; TurnOn/TurnOff do nothing")
})

DTest("only <Script>Debug=1: acts like no Design Note", function () {
	local trap = PRig("ProbeTrap", "Debug=1")
	PFire(trap, "TurnOn"); PFire(trap, "TurnOff")
	AssertEq(Seq(), "TurnOn,TurnOff")
})

DTest("DTrigger with only <Script>TDelay: the trap acts now, the trigger side later", function () {
	local trap = PRig("HotTrig", "TDelay=1")
	PFire(trap, "TurnOn")
	AssertEq(Seq(), "DoOn", "T side delayed")
	World.Advance(1.5)
	AssertEq(Seq(), "DoOn,TurnOn")
})

DTest("keyless DTrigger relays TurnOn/TurnOff to ControlDevice", function () {
	local trap = PRig("HotTrig", "")
	PFire(trap, "TurnOn"); PFire(trap, "TurnOff")
	AssertEq(Seq(), "DoOn,TurnOn,DoOff,TurnOff")
})

PBoth("a key written into userparams() after the first message is seen", function (cls) {
	local trap = PRig(cls, "")
	local s = World.GetScript(trap, cls)
	PFire(trap, "TurnOn")
	s.userparams()[cls + "On"] <- "Foo"
	PFire(trap, "TurnOn"); PFire(trap, "Foo")
	AssertEq(Seq(), "TurnOn,TurnOn", "On=Foo replaces the default")
	s.userparams()[cls + "Delay"] <- 2
	PFire(trap, "Foo")
	AssertEq(Seq(), "TurnOn,TurnOn", "Delay=2 holds it back")
	World.Advance(2.5)
	AssertEq(Seq(), "TurnOn,TurnOn,TurnOn")
})

PBoth("keyless script survives save/load unchanged", function (cls) {
	local trap = PRig(cls, "")
	PFire(trap, "TurnOn")
	PGameReload()
	PFire(trap, "TurnOff"); PFire(trap, "Foo")
	AssertEq(Seq(), "TurnOn,TurnOff")
})

// ---- Count/Capacitor slots (P-2 characterization)

PBoth("OnCapacitor=2 and OffCapacitor=3 charge separately and survive save/load", function (cls) {
	local trap = PRig(cls, "OnCapacitor=2;OffCapacitor=3")
	PFire(trap, "TurnOn"); PFire(trap, "TurnOff"); PFire(trap, "TurnOff")
	AssertEq(Seq(), "", "both still charging")
	PGameReload()
	PFire(trap, "TurnOn"); PFire(trap, "TurnOff")
	AssertEq(Seq(), "TurnOn,TurnOff")
})

DTest("copy 2's Capacitor charges across save/load, the base acts every time", function () {
	local trap = PRig("ProbeTrap", "Copies=2;2Capacitor=2")
	PFire(trap)
	PGameReload()
	PFire(trap)
	AssertEq(Seq(), "TurnOn,TurnOn,Copy2On")
})

DTest("DTrigger TCapacitor=2 charged before save/load relays after it", function () {
	local trap = PRig("HotTrig", "TCapacitor=2")
	PFire(trap)
	PGameReload()
	PFire(trap)
	AssertEq(Seq(), "DoOn,DoOn,TurnOn")
})

DTest("a script added in game mode gets its Count slot", function () {
	World.editor = false
	local trap = PRig("ProbeTrap", "Count=1")
	PFire(trap); PFire(trap)
	AssertEq(Seq(), "TurnOn")
	World.editor = true
})

// ---- Per-frame repeats (P-1 characterization). A registration posts DoUpdates, which reposts
// itself forever: send without letting the loop run, then drive frames by hand.
local function SendNoLoop(trap, msg) {
	World.Send(0, trap, msg)
	::DHandler.ClearData("PerFrame_Active")
	World.Pump()
}
local function RunFrame() {
	if (::DHandler.PerFrame_database)
		foreach (d in clone ::DHandler.PerFrame_database) d[1].FrameUpdate(d[2])
	World.Pump()
}
local function ReloadNoLoop() {
	::DHandler.SetData("PerFrame_Active", 1)		// as in a real save: the loop flag is set
	World.editor = false
	World.Reload()
	::DHandler.ClearData("PerFrame_Active")
	World.Pump()
}

PBoth("Delay=1F: TurnOn repeats On every frame, TurnOff stops it", function (cls) {
	local trap = PRig(cls, "Delay=1F")
	SendNoLoop(trap, "TurnOn")
	RunFrame(); RunFrame()
	SendNoLoop(trap, "TurnOff")
	RunFrame()
	AssertEq(Seq(), "TurnOn,TurnOn")
})

PBoth("Delay=1F: an Off repeat runs Off; stopped and restarted as On it runs On", function (cls) {
	local trap = PRig(cls, "Delay=1F")
	SendNoLoop(trap, "TurnOff")
	RunFrame(); RunFrame()
	World.GetScript(trap, cls).DStopInfRepeat()		// stop without a message: lane H owns the message stop rules
	RunFrame()
	SendNoLoop(trap, "TurnOn")
	RunFrame()
	AssertEq(Seq(), "TurnOff,TurnOff,TurnOn")
})

PBoth("Delay=1F: an Off repeat keeps running Off after save/load", function (cls) {
	local trap = PRig(cls, "Delay=1F")
	SendNoLoop(trap, "TurnOff")
	RunFrame()
	ReloadNoLoop()
	RunFrame()
	AssertEq(Seq(), "TurnOff,TurnOff")
})

DTest("DTrigger TDelay=1F: the T side relays Off per frame for TurnOff", function () {
	local trap = PRig("HotTrig", "TDelay=1F")
	SendNoLoop(trap, "TurnOff")
	RunFrame(); RunFrame()
	AssertEq(Seq(), "DoOff,TurnOff,TurnOff")
})

DTest("DTrigger TDelay=1F: the T-side Off repeat survives save/load", function () {
	local trap = PRig("HotTrig", "TDelay=1F")
	SendNoLoop(trap, "TurnOff")
	ReloadNoLoop()
	RunFrame()
	AssertEq(Seq(), "DoOff,TurnOff")
})

// ---- P-3 pins: fail when the keyless fast path is removed.
::gLookups <- { DGetParam = 0, DGetParamRaw = 0 }
class CountingProbe extends ProbeTrap {
	function DGetParam(par, defaultValue = null, DN = null, returnInArray = false) {
		::gLookups.DGetParam++
		return base.DGetParam(par, defaultValue, DN, returnInArray)
	}
	function DGetParamRaw(par, defaultValue = null, DN = null) {
		::gLookups.DGetParamRaw++
		return base.DGetParamRaw(par, defaultValue, DN)
	}
}
class CountingRelay extends DRelayTrap {
	function DGetParam(par, defaultValue = null, DN = null, returnInArray = false) {
		::gLookups.DGetParam++
		return base.DGetParam(par, defaultValue, DN, returnInArray)
	}
	function DGetParamRaw(par, defaultValue = null, DN = null) {
		::gLookups.DGetParamRaw++
		return base.DGetParamRaw(par, defaultValue, DN)
	}
}

local function LookupsPerMessage(trap) {
	PFire(trap)											// warm-up: DPrint's one Debug lookup
	::gLookups.DGetParam = 0; ::gLookups.DGetParamRaw = 0
	PFire(trap); PFire(trap); PFire(trap)
	return [::gLookups.DGetParam / 3, ::gLookups.DGetParamRaw / 3]
}

DTest("P-3: a keyless DBaseTrap reads only the class DefOn/DefOff per message", function () {
	local l = LookupsPerMessage(PRig("CountingProbe", ""))
	AssertEq(l[0], 2, "DGetParam: DefOn + DefOff (was 8)")
	AssertEq(l[1], 0, "DGetParamRaw: no Condition/ExclusiveMessage (was 3)")
	AssertEq(Seq(), "TurnOn,TurnOn,TurnOn,TurnOn")
})

DTest("P-3: a keyless DRelayTrap skips Target/TOn/PostMessage/ToQVar lookups", function () {
	local l = LookupsPerMessage(PRig("CountingRelay", ""))
	AssertEq(l[0], 2, "DGetParam: DefOn + DefOff (was 12)")
	AssertEq(l[1], 0, "DGetParamRaw (was 6)")
	AssertEq(Seq(), "TurnOn,TurnOn,TurnOn,TurnOn")
})

DTest("P-3: a keyed script still reads its parameters", function () {
	local l = LookupsPerMessage(PRig("CountingProbe", "On=TurnOn"))
	AssertTrue(l[0] > 2, "keyed: the full path")
})

// ---- P-2 pin: fails when DCheckParameters asks the engine for the slots again.
::gIsDataSet <- 0
class SlotProbe extends ProbeTrap {
	function IsDataSet(name) { ::gIsDataSet++; return base.IsDataSet(name) }
}

DTest("P-2: no IsDataSet per message for Count/Capacitor checks", function () {
	local trap = PRig("SlotProbe", "Count=100;OnCapacitor=1;Condition=1")
	PFire(trap)
	::gIsDataSet = 0
	PFire(trap); PFire(trap); PFire(trap)
	AssertEq(::gIsDataSet, 0, "was 4 per message")
	AssertEq(Seq(), "TurnOn,TurnOn,TurnOn,TurnOn")
})

DTest("P-2: a name ConstructSlots never saw still asks the engine", function () {
	local trap = PRig("SlotProbe", "Count=1")
	local s = World.GetScript(trap, "SlotProbe")
	s._dSlots = null								// as for a subclass that skips base.constructor
	PFire(trap); PFire(trap)
	AssertEq(Seq(), "TurnOn", "Count=1 still holds")
})

// ---- P-1 pin: fails when FrameUpdate reads the InfRepeat data on every frame again.
DTest("P-1: FrameUpdate makes no IsDataSet call after the first frame", function () {
	local trap = PRig("SlotProbe", "Delay=1F")
	SendNoLoop(trap, "TurnOff")
	RunFrame()
	::gIsDataSet = 0
	RunFrame(); RunFrame(); RunFrame()
	AssertEq(::gIsDataSet, 0, "was 1 per frame (plus a GetData)")
	AssertEq(Seq(), "TurnOff,TurnOff,TurnOff,TurnOff")
})

// ---- P-5: DCheckString on plain values (characterization + pin)
DTest("DCheckString: plain values come back as they are, operators still work", function () {
	local s = World.GetScript(PRig("ProbeTrap", ""), "ProbeTrap")
	AssertEq(s.DCheckString("TurnOn"), "TurnOn")
	AssertEq(s.DCheckString("zTurnOn"), "zTurnOn")
	local a = s.DCheckString("TurnOn", kReturnArray)
	AssertEq(typeof a, "array"); AssertEq(a.len(), 1); AssertEq(a[0], "TurnOn")
	local l = s.DCheckString("+TurnOn+BenchPing", kReturnArray)
	AssertEq(l.len(), 2); AssertEq(l[1], "BenchPing")
	AssertEq(s.DCheckString("42"), 42)
	AssertEq(s.DCheckString("-3"), -3)
	AssertEq(s.DCheckString("[me]"), s.self)
	AssertEq(s.DCheckString("{TurnOn}"), s.DCheckString("{TurnOn}"), "brace operator unchanged")
})

DTest("P-5: a plain value returns before the operator switch (no _FormatForReturn)", function () {
	local s = World.GetScript(PRig("ProbeTrap", ""), "ProbeTrap")
	local orig = ::DScript._FormatForReturn, n = 0
	::DScript._FormatForReturn = function (p, a = false) { n++; return orig(p, a) }
	try {
		s.DCheckString("TurnOn"); s.DCheckString("TurnOn", kReturnArray)
	} catch (e) { ::DScript._FormatForReturn = orig; throw e }
	::DScript._FormatForReturn = orig
	AssertEq(n, 0, "was 2")
})

// A subclass that skips base.constructor has _script = null: it must still reach DoOn (and the
// "_script NOT SET!" warning) as on 1deb189, not throw in the P-3/P-2 helpers.
class NoCtorProbe extends DBaseTrap {
	constructor() {}
	function DoOn(DN) { ::gCaught.append("TurnOn") }
}

DTest("a script without base.constructor still acts (no throw in DIsKeyless)", function () {
	local trap = PRig("NoCtorProbe", "")
	PFire(trap)
	AssertEq(Seq(), "TurnOn")
})

// Review F-1: DoOn may write keys into the Design Note; the ExclusiveMessage check and the Off
// branch of the same message must see them (the keyless memo re-scans on the changed key count).
class WriteExclusiveProbe extends ProbeTrap {
	function DoOn(DN) { ::gCaught.append("TurnOn"); DN[_script + "ExclusiveMessage"] <- 1 }
}
class WriteExclusiveOffProbe extends ProbeTrap {
	function DoOff(DN) { ::gCaught.append("TurnOff"); DN[_script + "ExclusiveMessage"] <- 1 }
}
class WriteOffCondProbe extends DBaseTrap {
	DefOn  = "Foo"
	DefOff = "Foo"
	function DoOn(DN)  { ::gCaught.append("On"); DN[_script + "OffCondition"] <- 0 }
	function DoOff(DN) { ::gCaught.append("Off") }
}

DTest("F-1: an ExclusiveMessage key written by DoOn blocks the same message", function () {
	local trap = PRig("WriteExclusiveProbe", "", "TrapSpy")
	PFire(trap)
	AssertEq(Seq(), "TurnOn")
	AssertEq(::gSpied.len(), 0, "the later script must not get the message")
})

DTest("F-1: an ExclusiveMessage key written by DoOff blocks the same message", function () {
	local trap = PRig("WriteExclusiveOffProbe", "", "TrapSpy")
	PFire(trap, "TurnOff")
	AssertEq(Seq(), "TurnOff")
	AssertEq(::gSpied.len(), 0, "the later script must not get the message")
})

DTest("F-1: an OffCondition key written by DoOn gates the Off branch of the same message", function () {
	local trap = PRig("WriteOffCondProbe", "")
	PFire(trap, "Foo")
	AssertEq(Seq(), "On", "OffCondition=0 written during DoOn")
})

// Review F-2: a name ConstructSlots never saw, no keys, but a slot set: the Stage-5 early return
// must not apply, the slot keeps its old effect (a Capacitor without a threshold never fills).
DTest("F-2: keyless name with a stray Capacitor slot takes the full path", function () {
	local trap = PRig("ProbeTrap", "")
	local s = World.GetScript(trap, "ProbeTrap")
	s._dSlots = null									// as for a name ConstructSlots never saw
	s.SetData("ProbeTrapCapacitor", 0)
	PFire(trap); PFire(trap)
	AssertEq(Seq(), "", "Capacitor slot without a threshold aborts, as on 1deb189")
})
