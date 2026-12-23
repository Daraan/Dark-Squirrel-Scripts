// Universal DBaseTrap parameters, part 3 (ROADMAP 1.4): Copies -- a second,
// independent parameter namespace <cls>2... on the same script instance. On
// path, Off path, and per-copy state across save/load. Every test runs against
// DRelayTrap and a bare DBaseTrap subclass (ProbeTrap tags copy actions "Copy2On").

dofile("tools/dstest/tests/_params_rig.nut", true)

PBoth("Copies=2: the copy defaults to TurnOn as well, so both act", function (cls) {
	local trap = PRig(cls, "Copies=2;2TOn=Copy2On")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 2)
	AssertContains(::gCaught, "TurnOn")
	AssertContains(::gCaught, "Copy2On")
})

PBoth("Copies=2: the copy reacts to its own On message only", function (cls) {
	local trap = PRig(cls, "Copies=2;2On=Foo;2TOn=Copy2On")
	PFire(trap, "Foo")
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "Copy2On")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 2)
	AssertEq(::gCaught[1], "TurnOn", "base pass ignores the copy's On")
})

PBoth("Copies=2: the copy reacts to its own Off message only", function (cls) {
	local trap = PRig(cls, "Copies=2;2Off=Bar;2TOff=Copy2Off;2On=Nothing")
	PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "Copy2Off")
	PFire(trap, "TurnOff")
	AssertEq(::gCaught.len(), 2)
	AssertEq(::gCaught[1], "TurnOff")
})

PBoth("Copies: each copy keeps its own counter", function (cls) {
	local trap = PRig(cls, "Copies=2;2On=Foo;2TOn=Copy2On;2Count=1")
	PFire(trap, "Foo")
	PFire(trap, "Foo")
	AssertEq(::gCaught.len(), 1, "copy counter exhausted")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 2, "base has no Count")
})

PBoth("Copies: a copy's counter survives game save/load", function (cls) {
	local trap = PRig(cls, "Copies=2;2On=Foo;2TOn=Copy2On;2Count=1")
	PFire(trap, "Foo")
	PGameReload()
	PFire(trap, "Foo")
	AssertEq(::gCaught.len(), 1, "still exhausted after load")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 2)
})

PBoth("Copies: ResetCount resets the copy counters too", function (cls) {
	local trap = PRig(cls, "Copies=2;2On=Foo;2TOn=Copy2On;2Count=1")
	PFire(trap, "Foo")
	PFire(trap, "Foo")
	PFire(trap, "ResetCount")
	PFire(trap, "Foo")
	AssertEq(::gCaught.len(), 2)
})

PBoth("Copies: a copy's Capacitor is independent of the base", function (cls) {
	local trap = PRig(cls, "Copies=2;2On=Foo;2TOn=Copy2On;2Capacitor=2")
	PFire(trap, "Foo")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 1, "base fires, copy still charging")
	PFire(trap, "Foo")
	AssertEq(::gCaught.len(), 2)
	AssertEq(::gCaught[1], "Copy2On")
})

PBoth("Copies: a copy's pending Delay survives save/load", function (cls) {
	local trap = PRig(cls, "Copies=2;2On=Foo;2TOn=Copy2On;2Delay=2")
	PFire(trap, "Foo")
	World.Advance(1.0)
	PGameReload()
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "Copy2On")
})
