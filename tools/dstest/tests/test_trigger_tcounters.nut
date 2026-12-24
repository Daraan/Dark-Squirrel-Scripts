// T-134: DTrigger's T-side Count / Capacitor were never initialised. ConstructParameters
// only created <Script>Counter / <Script>Capacitor (and the copies'), never
// <Script>TCounter / <Script>TCapacitor, and DCheckParameters skips a gate whose data
// slot is unset - so TCount, TCapacitor and TCapacitorFalloff were silently ignored.

dofile("tools/dstest/tests/_params_rig.nut", true)

class TrigProbe extends DTrigger {
	function DoOn(DN) { TriggerMessages("On", DN) }
}

DTest("T-134: TCapacitor=2 relays on the second trigger only", function () {
	local trap = PRig("TrigProbe", "TCapacitor=2;TOn=BaseOn")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 0, "first trigger only charges the T capacitor (bug: relays at once)")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 1)
})

DTest("T-134: TCount=1 relays once", function () {
	local trap = PRig("TrigProbe", "TCount=1;TOn=BaseOn")
	PFire(trap, "TurnOn")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 1, "bug: TCount ignored, relays every time")
})

DTest("T-134: TCapacitorFalloff decays the base T capacitor", function () {
	local trap = PRig("TrigProbe", "TCapacitor=3;TCapacitorFalloff=1;TOn=BaseOn")
	PFire(trap, "TurnOn")
	PFire(trap, "TurnOn")
	World.Advance(1.5)						// one charge decays
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 0, "2 - 1 + 1 charges stay below 3")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 1)
})

DTest("T-134: a copy's TCapacitor and TCount work", function () {
	local trap = PRig("TrigProbe", "Copies=2;2On=Foo;2TCapacitor=2;2TCount=1;2TOn=Copy2On")
	PFire(trap, "Foo")
	AssertEq(::gCaught.len(), 0, "first Foo only charges the copy's T capacitor")
	PFire(trap, "Foo")
	AssertEq(::gCaught.len(), 1)
	PFire(trap, "Foo")
	PFire(trap, "Foo")
	AssertEq(::gCaught.len(), 1, "copy's TCount=1 is used up")
	AssertEq(World.GetScript(trap, "TrigProbe")._script, "TrigProbe")
})

DTest("T-134: a copy's TCapacitorFalloff decays the copy's T capacitor", function () {
	local trap = PRig("TrigProbe", "Copies=2;2On=Foo;2TCapacitor=2;2TCapacitorFalloff=1;2TOn=Copy2On")
	PFire(trap, "Foo")
	World.Advance(1.5)
	PFire(trap, "Foo")
	AssertEq(::gCaught.len(), 0, "the first charge decayed")
	PFire(trap, "Foo")
	AssertEq(::gCaught.len(), 1)
})

DTest("T-134: ResetCount re-arms the T counters of base and copies", function () {
	local trap = PRig("TrigProbe", "TCount=1;TOn=BaseOn;Copies=2;2On=Foo;2TCount=1;2TOn=Copy2On")
	PFire(trap, "TurnOn")
	PFire(trap, "Foo")
	PFire(trap, "TurnOn")
	PFire(trap, "Foo")
	AssertEq(::gCaught.len(), 2)
	PFire(trap, "ResetCount")
	PFire(trap, "TurnOn")
	PFire(trap, "Foo")
	AssertEq(::gCaught.len(), 4, "both T counters reset")
})

DTest("T-134: a used-up TCount survives save/load", function () {
	local trap = PRig("TrigProbe", "TCount=1;TOn=BaseOn")
	PFire(trap, "TurnOn")
	PGameReload()
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 1, "game-mode constructor keeps the persisted TCounter")
})
