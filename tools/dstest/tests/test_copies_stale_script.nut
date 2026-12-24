// T-121 / T-122: early returns inside a Copies pass (ExclusiveMessage, OnTimer
// delayed/falloff branches) used to leave _script on the copy's name.
// RepeatForCopies now restores the base name after the callee returns, too.

dofile("tools/dstest/tests/_params_rig.nut", true)

// T-121: DBaseTrap.OnTimer returns DoOn/DoOff from inside the copy pass. The next
// message was then handled for the copy only; RepeatForCopies reset on that pass.
PBoth("T-121: after a copy's delayed action the base handles the next message", function (cls) {
	local trap = PRig(cls, "Copies=2;2On=Foo;2TOn=Copy2On;2Delay=1")
	PFire(trap, "Foo")
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "Copy2On")
	AssertEq(World.GetScript(trap, cls)._script, cls, "_script restored after the timer")
	PFire(trap, "TurnOn")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 3, "base must relay both TurnOns (bug: first one lost)")
})

// T-121: the CapacitorFalloff branch of OnTimer has the same early return.
PBoth("T-121: after a copy's falloff tick the base handles the next message", function (cls) {
	local trap = PRig(cls, "Copies=2;2On=Foo;2TOn=Copy2On;2Capacitor=3;2CapacitorFalloff=1")
	PFire(trap, "Foo")
	World.Advance(1.5)
	AssertEq(World.GetScript(trap, cls)._script, cls, "_script restored after the tick")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 1, "base must relay TurnOn")
})

// T-122: DBaseFunction returns on ExclusiveMessage before RepeatForCopies resets
// _script. BeginScript already takes that path, so the base was dead from the start.
PBoth("T-122: a copy's ExclusiveMessage does not mute the base script", function (cls) {
	local trap = PRig(cls, "Copies=2;2On=Foo;2TOn=Copy2On;2ExclusiveMessage=1")
	AssertEq(World.GetScript(trap, cls)._script, cls, "_script after BeginScript")
	PFire(trap, "TurnOn")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 2, "base must relay every TurnOn")
})

// T-122, nested unwind: copy 2 is exclusive, so copy 3 never sees the message
// (pinned: copies emulate later script slots), and the base name survives both frames.
PBoth("T-122: Copies=3, exclusive copy 2 stops copy 3 and restores _script", function (cls) {
	local trap = PRig(cls, "Copies=3;2On=Foo;2TOn=Copy2On;2ExclusiveMessage=1;3On=Foo;3TOn=Copy3On")
	PFire(trap, "Foo")
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "Copy2On", "copy 3 must not see a message copy 2 blocked")
	AssertEq(World.GetScript(trap, cls)._script, cls, "_script restored through both copy frames")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 2, "base must relay TurnOn")
})

// DTrigger overrides RepeatForCopies (a second pass with GetClassName() + "T").
DTest("DTrigger: T-122: a copy's ExclusiveMessage does not mute the base script", function () {
	local trap = PRig("DTrigger", "Copies=2;2On=Foo;2TOn=Copy2On;2ExclusiveMessage=1")
	AssertEq(World.GetScript(trap, "DTrigger")._script, "DTrigger", "_script after BeginScript")
	PFire(trap, "TurnOn")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 2, "base must relay every TurnOn")
})

DTest("DTrigger: T-121: after a copy's delayed action the base handles the next message", function () {
	local trap = PRig("DTrigger", "Copies=2;2On=Foo;2TOn=Copy2On;2Delay=1")
	PFire(trap, "Foo")
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "Copy2On")
	AssertEq(World.GetScript(trap, "DTrigger")._script, "DTrigger", "_script restored after the timer")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 2, "base must relay TurnOn")
})

// T-102: DHub.OnMessage points _script at the sub-script (and its copy suffix) and
// left it there; OnBeginScript and OnTimer end in OnMessage, so one restore covers all.
DTest("DHub: T-102: _script is back on the class name after a sub-script ran", function () {
	::gCaught = []
	local trap = World.NewObj("Marker")
	local target = World.NewObj("Marker")
	World.SetDN(trap, "DHubTurnOn=\"TOn=Foo\";DHubBar=\"TOn=Baz;Delay=1\"")
	World.AddScript(trap, "DHub")
	World.AddScript(target, "TestCatcher")
	Link.Create("ControlDevice", trap, target)
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "Foo")
	AssertEq(World.GetScript(trap, "DHub")._script, "DHub", "_script after OnMessage (bug: DHubTurnOn2)")
	PFire(trap, "Bar")
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 2, "delayed sub-script still fires")
	AssertEq(::gCaught[1], "Baz")
	AssertEq(World.GetScript(trap, "DHub")._script, "DHub", "_script after OnTimer")
})
