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
