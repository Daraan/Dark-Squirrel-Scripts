// KNOWN BUG T-131: a DTrigger copy's T-namespace timer (<Script>2TDelayed) is never
// matched. DTrigger.OnTimer only knows the base name; DBaseTrap.OnTimer re-enters
// itself (::callee()) for the copy pass, so DTrigger.OnTimer never sees "<Script>2".
// Kept out of the green suite; run with
//   bash tools/dstest/run_tests.sh known_bugs/test_trigger_copy_timer.nut
// Move into tests/ once fixed.

dofile("tools/dstest/tests/_params_rig.nut", true)

// Minimal DTrigger user: its action is to relay the trigger messages via the T namespace.
class TrigProbe extends DTrigger {
	function DoOn(DN) { TriggerMessages("On", DN) }
}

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
	AssertEq(World.GetScript(trap, "TrigProbe")._script, "TrigProbe")
})
