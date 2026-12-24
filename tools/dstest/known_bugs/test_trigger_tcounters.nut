// KNOWN BUG T-134: DTrigger's T-side Count / Capacitor are never initialised.
// ConstructParameters only creates <Script>Counter / <Script>Capacitor (and the copies'),
// never <Script>TCounter / <Script>TCapacitor, and DCheckParameters skips a gate whose
// data slot is unset - so TCount and TCapacitor are silently ignored.
// Kept out of the green suite; run with
//   bash tools/dstest/run_tests.sh known_bugs/test_trigger_tcounters.nut
// Move into tests/ once fixed.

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
