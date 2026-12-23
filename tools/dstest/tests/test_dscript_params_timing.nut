// Universal DBaseTrap parameters, part 2 (ROADMAP 1.4): Delay, Repeat (finite
// and infinite), ExclusiveDelay -- On path, Off path, and pending timers across
// save/load. Every test runs against DRelayTrap and a bare DBaseTrap subclass.

dofile("tools/dstest/tests/_params_rig.nut", true)

// ---------------------------------------------------------------- Delay

PBoth("Delay defers a TurnOff too", function (cls) {
	local trap = PRig(cls, "Delay=1")
	PFire(trap, "TurnOff")
	World.Advance(0.5)
	AssertEq(::gCaught.len(), 0)
	World.Advance(1.0)
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "TurnOff")
	AssertFalse(PIsData(trap, cls, "DelayTimer"), "timer handle cleaned up")
})

PBoth("Delay: an On and an Off queued back to back both run, in order", function (cls) {
	local trap = PRig(cls, "Delay=1")
	PFire(trap, "TurnOn")
	World.Advance(0.3)
	PFire(trap, "TurnOff")
	World.Advance(2.0)
	AssertEq(::gCaught.len(), 2)
	AssertEq(::gCaught[0], "TurnOn")
	AssertEq(::gCaught[1], "TurnOff")
})

PBoth("Delay: a pending TurnOn survives game save/load", function (cls) {
	local trap = PRig(cls, "Delay=2")
	PFire(trap, "TurnOn")
	World.Advance(1.0)
	PGameReload()
	AssertEq(::gCaught.len(), 0)
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "TurnOn")
})

PBoth("Delay: a pending TurnOff survives game save/load", function (cls) {
	local trap = PRig(cls, "Delay=2")
	PFire(trap, "TurnOff")
	World.Advance(1.0)
	PGameReload()
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "TurnOff")
})

// ---------------------------------------------------------------- Repeat

PBoth("Repeat: a finite repeat of a TurnOff", function (cls) {
	local trap = PRig(cls, "Delay=1;Repeat=1")
	PFire(trap, "TurnOff")
	World.Advance(1.1); AssertEq(::gCaught.len(), 1)
	World.Advance(1.0); AssertEq(::gCaught.len(), 2)
	World.Advance(5.0); AssertEq(::gCaught.len(), 2, "no further repeats")
	AssertEq(::gCaught[1], "TurnOff")
	AssertFalse(PIsData(trap, cls, "DelayTimer"), "timer handle cleaned up")
})

PBoth("Repeat: remaining finite repeats survive save/load", function (cls) {
	local trap = PRig(cls, "Delay=1;Repeat=3")
	PFire(trap)
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
	PGameReload()
	World.Advance(10.0)
	AssertEq(::gCaught.len(), 4, "initial run + 3 repeats")
})

PBoth("Repeat=-1: TurnOn repeats until a TurnOff stops it", function (cls) {
	local trap = PRig(cls, "Delay=1;Repeat=-1")
	PFire(trap, "TurnOn")
	World.Advance(3.5)
	AssertEq(::gCaught.len(), 3)
	PFire(trap, "TurnOff")
	World.Advance(5.0)
	AssertEq(::gCaught.len(), 3, "stopped; the stopping TurnOff is not acted on")
	AssertFalse(PIsData(trap, cls, "InfRepeat"))
	AssertFalse(PIsData(trap, cls, "DelayTimer"))
})

PBoth("Repeat=-1: TurnOff repeats until a TurnOn stops it", function (cls) {
	local trap = PRig(cls, "Delay=1;Repeat=-1")
	PFire(trap, "TurnOff")
	World.Advance(2.5)
	AssertEq(::gCaught.len(), 2)
	AssertEq(::gCaught[1], "TurnOff")
	PFire(trap, "TurnOn")
	World.Advance(5.0)
	AssertEq(::gCaught.len(), 2)
	AssertFalse(PIsData(trap, cls, "InfRepeat"))
	AssertFalse(PIsData(trap, cls, "DelayTimer"))
})

PBoth("Repeat=-1: the same command again does not start a second chain", function (cls) {
	local trap = PRig(cls, "Delay=1;Repeat=-1")
	PFire(trap)
	World.Advance(1.5)
	PFire(trap)
	World.Advance(2.0)       // t=3.5: runs at 1, 2, 3
	AssertEq(::gCaught.len(), 3)
})

PBoth("Repeat=-1: infinite repeat survives save/load and stops after it", function (cls) {
	local trap = PRig(cls, "Delay=1;Repeat=-1")
	PFire(trap)
	World.Advance(1.5)
	PGameReload()
	World.Advance(2.0)
	AssertEq(::gCaught.len(), 3, "kept repeating after load")
	PFire(trap, "TurnOff")
	World.Advance(5.0)
	AssertEq(::gCaught.len(), 3, "TurnOff after load stops it")
	AssertFalse(PIsData(trap, cls, "InfRepeat"))
	AssertFalse(PIsData(trap, cls, "DelayTimer"))
})

// ---------------------------------------------------------------- ExclusiveDelay

PBoth("ExclusiveDelay restarts a running finite repeat chain", function (cls) {
	local trap = PRig(cls, "Delay=1;Repeat=2;ExclusiveDelay=1")
	PFire(trap)
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
	PFire(trap)              // kills the rest of chain 1, starts chain 2
	World.Advance(10.0)
	AssertEq(::gCaught.len(), 4, "1 from the first chain + 3 from the second")
})

PBoth("ExclusiveDelay: a TurnOff replaces the pending TurnOn", function (cls) {
	local trap = PRig(cls, "Delay=2;ExclusiveDelay=1")
	PFire(trap, "TurnOn")
	World.Advance(0.5)
	PFire(trap, "TurnOff")
	World.Advance(5.0)
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "TurnOff")
	AssertFalse(PIsData(trap, cls, "DelayTimer"))
})

PBoth("ExclusiveDelay + Repeat=-1: TurnOff stops the repeat", function (cls) {
	local trap = PRig(cls, "Delay=1;Repeat=-1;ExclusiveDelay=1")
	PFire(trap, "TurnOn")
	World.Advance(2.5)
	AssertEq(::gCaught.len(), 2)
	PFire(trap, "TurnOff")
	World.Advance(5.0)
	AssertEq(::gCaught.len(), 2)
	AssertFalse(PIsData(trap, cls, "InfRepeat"))
	AssertFalse(PIsData(trap, cls, "DelayTimer"))
})

PBoth("ExclusiveDelay + Repeat=-1: the same command keeps the one chain (T-38)", function (cls) {
	local trap = PRig(cls, "Delay=1;Repeat=-1;ExclusiveDelay=1")
	PFire(trap)
	World.Advance(1.5)
	PFire(trap)
	World.Advance(2.0)       // t=3.5: runs at 1, 2, 3
	AssertEq(::gCaught.len(), 3)
	AssertTrue(PIsData(trap, cls, "InfRepeat"), "still repeating")
})

PBoth("ExclusiveDelay still replaces a timer that was pending over save/load", function (cls) {
	local trap = PRig(cls, "Delay=2;ExclusiveDelay=1")
	PFire(trap)
	World.Advance(0.5)
	PGameReload()
	PFire(trap)
	World.Advance(5.0)
	AssertEq(::gCaught.len(), 1)
})
