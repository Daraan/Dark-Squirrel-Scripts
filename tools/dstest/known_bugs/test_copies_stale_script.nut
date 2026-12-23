// KNOWN BUGS T-121 / T-122: early returns inside a Copies pass leave _script on
// the copy's name; RepeatForCopies only restores it when the callee throws (T-91).
// Kept out of the green suite; run with
//   bash tools/dstest/run_tests.sh known_bugs/test_copies_stale_script.nut
// Move these into tests/ once the bugs are fixed.

dofile("tools/dstest/tests/_params_rig.nut", true)

// T-121: DBaseTrap.OnTimer returns DoOn/DoOff from inside the copy pass. The next
// message is then handled for the copy only; RepeatForCopies resets on that pass.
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
// _script. BeginScript already takes that path, so the base is dead from the start.
PBoth("T-122: a copy's ExclusiveMessage does not mute the base script", function (cls) {
	local trap = PRig(cls, "Copies=2;2On=Foo;2TOn=Copy2On;2ExclusiveMessage=1")
	AssertEq(World.GetScript(trap, cls)._script, cls, "_script after BeginScript")
	PFire(trap, "TurnOn")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 2, "base must relay every TurnOn")
})
