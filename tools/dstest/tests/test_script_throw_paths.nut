// T-91 (rest): the sites that point _script at a copy or T name by hand restored it on the
// normal path only. A throw in between (a Design Note typo is enough) left the instance on
// that name for good, and every later parameter lookup read the wrong namespace.
// Covered here: DBaseTrap.FrameUpdate, DTrigger.FrameUpdate, DTrigger.OnBeginScript,
// DTrigger.ConstructParameters, DHitScanTrap.DoOff. The DHub sites go with its rewrite (T-40).
// The TriggerMessages / DTrigger.OnTimer sites are in test_trigger_throw.nut.

dofile("tools/dstest/tests/_params_rig.nut", true)

::gThrow <- false

class ThrowProbe extends DBaseTrap {
	function DoOn(DN) { if (::gThrow) throw "doon failed"; ::gCaught.append(_script) }
}

class TrigProbe extends DTrigger {
	function DoOn(DN) { TriggerMessages("On", DN) }
	function DRelayMessages(OnOff, DN, data = null, data2 = null, data3 = null) {
		if (::gThrow) throw "relay failed"
		return base.DRelayMessages(OnOff, DN, data, data2, data3)
	}
}

class SlotProbe extends DTrigger {
	function ConstructSlots(keepExisting) {
		if (::gThrow && ::endswith(_script, "T")) throw "slot failed"
		base.ConstructSlots(keepExisting)
	}
}

// See test_trigger_throw.nut: a throw across a native call reaches the VM error handler.
// shortcut: replaces the default handler for this file (no callstack dump), fine while each file runs in its own sq.
::gExpectThrow <- false
seterrorhandler(function (e) { if (!::gExpectThrow) print("\nAN ERROR HAS OCCURRED [" + e + "]\n") })

local function Expect(fn) {
	local err = null
	::gExpectThrow = true
	try fn() catch (e) err = e
	::gExpectThrow = false
	::gThrow = false
	return err
}

// Per-frame registrations post a self-reposting DoUpdates; send without the loop and drive
// frames by hand, as in test_trigger_copy_timer.nut.
local function SendNoLoop(trap, msg) {
	World.Send(0, trap, msg)
	::DHandler.ClearData("PerFrame_Active")
	World.Pump()
}
local function RunFrame() {
	foreach (d in clone ::DHandler.PerFrame_database) d[1].FrameUpdate(d[2])
	World.Pump()
}

DTest("DBaseTrap.FrameUpdate: a throw in a copy's frame action restores _script", function () {
	local trap = PRig("ThrowProbe", "Copies=2;2On=Foo;2Delay=1F")
	local inst = World.GetScript(trap, "ThrowProbe")
	SendNoLoop(trap, "Foo")
	::gThrow = true
	AssertEq(Expect(RunFrame), "doon failed")
	AssertEq(inst._script, "ThrowProbe", "bug: left on ThrowProbe2")
	RunFrame()
	AssertEq(::gCaught.top(), "ThrowProbe2", "the copy's repeat still runs under its own name")
})

DTest("DTrigger.FrameUpdate: a throw in a copy's T relay restores _script", function () {
	local trap = PRig("TrigProbe", "Copies=2;2On=Foo;2TDelay=1F;2TOn=Copy2On")
	local inst = World.GetScript(trap, "TrigProbe")
	SendNoLoop(trap, "Foo")
	::gThrow = true
	AssertEq(Expect(RunFrame), "relay failed")
	AssertEq(inst._script, "TrigProbe", "bug: left on TrigProbe2")
	RunFrame()
	AssertEq(::gCaught.top(), "Copy2On")
})

DTest("DTrigger.OnBeginScript: a re-register that throws restores _script", function () {
	local trap = PRig("TrigProbe", "Copies=2;2On=Foo;2TDelay=1F;2TOn=Copy2On")
	SendNoLoop(trap, "Foo")
	World.SetDN(trap, ::PDN("TrigProbe", "Copies=2;2On=Foo;2TOn=Copy2On"))	// TDelay removed before the load: its re-register throws
	World.editor = false
	AssertEq(Expect(function () { World.Reload() }), "the index 'slice' does not exist", "the missing TDelay reads as null")
	AssertEq(World.GetScript(trap, "TrigProbe")._script, "TrigProbe", "bug: left on TrigProbe2T")
})

DTest("DTrigger.ConstructParameters: a throw in a T slot restores _script", function () {
	local trap = PRig("SlotProbe", "")
	local inst = World.GetScript(trap, "SlotProbe")
	::gThrow = true
	AssertEq(Expect(function () { inst.ConstructParameters() }), "slot failed")
	AssertEq(inst._script, "SlotProbe", "bug: left on SlotProbeT")
})

DTest("DHitScanTrap.DoOff: a throw while deregistering the T repeat restores _script", function () {
	local trap = World.NewObj("Marker")
	World.AddScript(trap, "DHitScanTrap")
	local inst = World.GetScript(trap, "DHitScanTrap")
	inst.SetData("DHitScanTrapTInfRepeat", "1F0")
	local handler = ::DHandler
	::DHandler <- { PerFrame_DeRegister = function (i) { throw "deregister failed" } }
	local err = Expect(function () { inst.DoOff(inst.userparams()) })
	::DHandler <- handler
	AssertEq(err, "deregister failed")
	AssertEq(inst._script, "DHitScanTrap", "bug: left on DHitScanTrapT")
})

// Review F-1: the same hand-juggling in DScript SFX.nut. TriggerMessages restores its entry
// name on a throw - here the copy or "On<msg>" name - so the caller must restore the class name.
DTest("DRenameItem.OnTimer: a throw at the end of a copy's countdown restores _script", function () {
	local trap = World.NewObj("Marker")
	World.SetDN(trap, "DRenameItemCopies=2;DRenameItem2TCondition=_nothere.foo")
	World.AddScript(trap, "DRenameItem")
	local inst = World.GetScript(trap, "DRenameItem")
	inst.SetData("DRenameItem2Ticks", 1)
	inst.DSetTimerData("DRenameItem", 1.0, "DRenameItem2", trap, "Foo")
	AssertEq(Expect(function () { World.Advance(1.5); World.Pump() }), "the index 'foo' does not exist")
	AssertEq(inst._script, "DRenameItem", "bug: left on DRenameItem2")
})

DTest("DDirector.OnMessage: a throw in the waypoint relay restores _script and the Design Note", function () {
	local trap = World.NewObj("Marker")
	local target = World.NewObj("Marker")
	World.SetDN(trap, "OnReachedTCondition=_nothere.foo")
	World.AddScript(trap, "DDirector")
	local inst = World.GetScript(trap, "DDirector")
	inst.userparams()["OnReachedTarget"] <- target
	AssertEq(Expect(function () { World.Send(0, trap, "Reached", 0, 0, 0) }), "the index 'foo' does not exist")
	AssertEq(inst._script, "DDirector", "bug: left on OnReached")
	AssertEq(inst.userparams()["OnReachedTarget"], target, "the author's target is put back")
})
