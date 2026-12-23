// KNOWN BUG T-123 (design question): the inverse message that should stop an
// infinite Repeat runs the full DCheckParameters gate first, so an exhausted
// Count swallows it and the repeat never ends. Kept out of the green suite; run with
//   bash tools/dstest/run_tests.sh known_bugs/test_infrepeat_stop.nut

dofile("tools/dstest/tests/_params_rig.nut", true)

PBoth("T-123: TurnOff stops Repeat=-1 even when Count is used up", function (cls) {
	local trap = PRig(cls, "Count=1;Delay=1;Repeat=-1")
	PFire(trap, "TurnOn")            // uses the only charge, starts the repeat
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
	PFire(trap, "TurnOff")           // bug: Stage 4X swallows it before the stop branch
	World.Advance(3.0)
	AssertEq(::gCaught.len(), 1, "repeat must have stopped")
	AssertFalse(PIsData(trap, cls, "InfRepeat"))
})
