// T-196: bare operator strings and an empty Condition threw inside DCheckString /
// DCheckCondition. `Condition=""` killed every message to the script.

dofile("tools/dstest/tests/_params_rig.nut", true)

// ---------------------------------------------------------------- empty Condition

PBoth("T-196: an empty Condition lets the message through", function (cls) {
	local trap = PRig(cls, "Condition=\"\"")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 1, "bug: index 0 thrown on every message")
})

PBoth("T-196: an empty OnCondition lets the message through", function (cls) {
	local trap = PRig(cls, "OnCondition=")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 1)
})

DTest("T-196: an empty ExclusiveMessage does not block", function () {
	local trap = PRig("DRelayTrap", "ExclusiveMessage=", "TrapSpy")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gSpied.len(), 1, "a later script still sees the message")
})
