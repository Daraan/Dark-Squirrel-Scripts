// T-131: a DTrigger copy's T-namespace timing (<Script>2TDelayed timers, per-frame
// <Script>2T repeats and their re-registration after load) was lost: DTrigger only
// matched its base name, and DBaseTrap's copy pass never re-enters DTrigger's handlers.
// T-133: DScriptHandler.DeRegisterAll left copies' (and T names') per-frame
// registrations behind at EndScript.

dofile("tools/dstest/tests/_params_rig.nut", true)

// Minimal DTrigger user: its action is to relay the trigger messages via the T namespace.
class TrigProbe extends DTrigger {
	function DoOn(DN) { TriggerMessages("On", DN) }
}

// A per-frame registration posts DoUpdates, which reposts itself forever; the mock's
// Pump would abort the storm. Send without pumping, then let the loop die on its flag.
// Frames are then driven by hand, the way OnDoUpdates does it.
local function SendNoLoop(trap, msg) {
	World.Send(0, trap, msg)
	::DHandler.ClearData("PerFrame_Active")
	World.Pump()
}
local function RunFrame() {
	foreach (d in clone ::DHandler.PerFrame_database) d[1].FrameUpdate(d[2])
	World.Pump()
}
local function FrameKeys(inst) {
	local keys = []
	if (::DHandler.PerFrame_database)
		foreach (k, d in ::DHandler.PerFrame_database) if (d[1] == inst) keys.append(d[2])
	keys.sort()
	local out = ""									// joined: AssertEq compares arrays by reference
	foreach (k in keys) out += (out == "" ? "" : ",") + k
	return out
}

// A DTrigger whose class name ends in T: "ProbeTDelayed" is its plain Delay timer, not a T one.
class ProbeT extends DTrigger {
	function DoOn(DN) { TriggerMessages("On", DN) }
}

DTest("TOwner: only the class name or class name + integer > 1 owns a T name", function () {
	local s = World.GetScript(PRig("TrigProbe", ""), "TrigProbe")
	AssertEq(s.TOwner("TrigProbeTDelayed", "TDelayed"), "TrigProbe")
	AssertEq(s.TOwner("TrigProbe2TDelayed", "TDelayed"), "TrigProbe2")
	AssertEq(s.TOwner("TrigProbe12TDelayed", "TDelayed"), "TrigProbe12")
	AssertEq(s.TOwner("TrigProbe2xTDelayed", "TDelayed"), null, "non-digit suffix (bug: tointeger read 2)")
	AssertEq(s.TOwner("TrigProbe1TDelayed", "TDelayed"), null)
	AssertEq(s.TOwner("TrigProbeXTDelayed", "TDelayed"), null)
	AssertEq(s.TOwner("TrigProbe2Delayed", "TDelayed"), null)
})

DTest("a DTrigger named ...T: plain Delay and TDelay both work", function () {
	local trap = PRig("ProbeT", "Delay=1;TOn=BaseOn")
	PFire(trap, "TurnOn")
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1, "plain Delay")
	trap = PRig("ProbeT", "TDelay=1;TOn=BaseOn")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 0, "nothing before the T delay")
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1, "TDelay")
})

// Control: the base T-delay works.
DTest("TrigProbe: base TDelay relays after the delay", function () {
	local trap = PRig("TrigProbe", "TDelay=1;TOn=BaseOn")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 0, "nothing before the delay")
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "BaseOn")
})

// Control: a copy without a T delay relays at once, so the copy pass itself works.
DTest("TrigProbe: a copy without TDelay relays at once", function () {
	local trap = PRig("TrigProbe", "Copies=2;2On=Foo;2TOn=Copy2On")
	PFire(trap, "Foo")
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "Copy2On")
})

DTest("T-131: TrigProbe: a copy's TDelay relays after the delay", function () {
	local trap = PRig("TrigProbe", "Copies=2;2On=Foo;2TDelay=1;2TOn=Copy2On")
	PFire(trap, "Foo")
	AssertEq(::gCaught.len(), 0, "nothing before the delay")
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1, "copy's TDelayed timer must relay (bug: never matched)")
	AssertEq(::gCaught[0], "Copy2On")
	AssertEq(World.GetScript(trap, "TrigProbe")._script, "TrigProbe")
})

DTest("T-131: TrigProbe: a copy's TDelay with TRepeat reschedules under the copy", function () {
	local trap = PRig("TrigProbe", "Copies=2;2On=Foo;2TDelay=1;2TRepeat=2;2TOn=Copy2On")
	PFire(trap, "Foo")
	World.Advance(3.5)
	AssertEq(::gCaught.len(), 3, "first fire plus two repeats")
	AssertEq(::gCaught[2], "Copy2On")
})

DTest("T-131: TrigProbe: a copy's TCapacitorFalloff decays the copy's T capacitor", function () {
	local trap = PRig("TrigProbe", "Copies=2;2On=Foo;2TCapacitor=3;2TCapacitorFalloff=1;2TOn=Copy2On")
	local inst = World.GetScript(trap, "TrigProbe")
	PFire(trap, "Foo")
	AssertEq(inst.GetData("TrigProbe2TCapacitor"), 1, "charged once")
	World.Advance(1.5)
	AssertEq(inst.GetData("TrigProbe2TCapacitor"), 0, "bug: copy's TFalloff timer never matched")
	AssertEq(inst._script, "TrigProbe")
	AssertEq(::gCaught.len(), 0)
})

DTest("T-131: TrigProbe: a copy's per-frame T repeat relays the copy's TOn", function () {
	local trap = PRig("TrigProbe", "Copies=2;2On=Foo;2TDelay=1F;2TOn=Copy2On")
	local inst = World.GetScript(trap, "TrigProbe")
	SendNoLoop(trap, "Foo")
	AssertEq(FrameKeys(inst), "TrigProbe2T")
	RunFrame()
	AssertEq(::gCaught.len(), 1, "one frame, one relay")
	AssertEq(::gCaught[0], "Copy2On", "bug: ran DoOn under TrigProbe2T and relayed the default TurnOn")
	AssertEq(inst._script, "TrigProbe", "_script restored after the frame")
})

DTest("T-131: TrigProbe: a copy's per-frame T repeat is re-registered after load", function () {
	local trap = PRig("TrigProbe", "Copies=2;2On=Foo;2TDelay=1F;2TOn=Copy2On")
	SendNoLoop(trap, "Foo")
	::DHandler.SetData("PerFrame_Active", 1)		// as in a real save: the loop flag is set
	World.editor = false
	World.Reload()									// no Pump: the posted DoUpdates loop would storm
	local inst = World.GetScript(trap, "TrigProbe")
	AssertEq(FrameKeys(inst), "TrigProbe2T", "re-registered for the new instance")
	AssertEq(inst._script, "TrigProbe")
	::DHandler.ClearData("PerFrame_Active")
	World.Pump()
	RunFrame()
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "Copy2On")
})

// T-133: base and copy 2 both repeat per frame; EndScript must remove both.
PBoth("T-133: EndScript deregisters the base and every copy", function (cls) {
	local trap = PRig(cls, "Delay=1F;Copies=2;2On=Foo;2Delay=1F")
	local inst = World.GetScript(trap, cls)
	World.Send(0, trap, "TurnOn")
	SendNoLoop(trap, "Foo")
	AssertEq(FrameKeys(inst), cls + "," + cls + "2")
	World.DestroyObj(trap)
	AssertEq(FrameKeys(inst), "", "bug: copy 2 stayed registered")
})

DTest("T-133: EndScript deregisters a DTrigger's T-name registrations", function () {
	local trap = PRig("TrigProbe", "TDelay=1F;Copies=2;2On=Foo;2TDelay=1F")
	local inst = World.GetScript(trap, "TrigProbe")
	World.Send(0, trap, "TurnOn")
	SendNoLoop(trap, "Foo")
	AssertEq(FrameKeys(inst), "TrigProbe2T,TrigProbeT")
	World.DestroyObj(trap)
	AssertEq(FrameKeys(inst), "", "bug: T names are not the base key")
})

DTest("T-133: EndScript with no registration at all does not throw", function () {
	local trap = PRig("DRelayTrap", "")
	World.DestroyObj(trap)
})

DTest("T-133: EndScript leaves other objects' registrations alone", function () {
	local a = PRig("DRelayTrap", "Delay=1F")
	local b = World.NewObj("Marker")
	World.SetDN(b, "DRelayTrapDelay=1F")
	World.AddScript(b, "DRelayTrap")
	local ia = World.GetScript(a, "DRelayTrap"), ib = World.GetScript(b, "DRelayTrap")
	World.Send(0, b, "TurnOn")
	SendNoLoop(a, "TurnOn")
	AssertEq(FrameKeys(ia), "DRelayTrap")
	AssertEq(FrameKeys(ib), "DRelayTrap")
	World.DestroyObj(a)
	AssertEq(FrameKeys(ia), "")
	AssertEq(FrameKeys(ib), "DRelayTrap", "the other object's entry must survive")
})

DTest("T-133: EndScript sweeps the per-mid-frame database by its instance slot", function () {
	local a = PRig("DRelayTrap", "")
	local b = World.NewObj("Marker")
	World.AddScript(b, "DRelayTrap")
	local ia = World.GetScript(a, "DRelayTrap"), ib = World.GetScript(b, "DRelayTrap")
	if (!::DHandler.PerMidFrame_database) ::DHandler.PerMidFrame_database = {}
	::DHandler.PerMidFrame_database["a"] <- [ia, "DRelayTrap"]
	::DHandler.PerMidFrame_database["a2"] <- [ia, "DRelayTrap2"]
	::DHandler.PerMidFrame_database["b"] <- [ib, "DRelayTrap"]
	World.DestroyObj(a)
	AssertEq(("a" in ::DHandler.PerMidFrame_database) || ("a2" in ::DHandler.PerMidFrame_database), false)
	AssertEq("b" in ::DHandler.PerMidFrame_database, true, "the other object's entry must survive")
})
