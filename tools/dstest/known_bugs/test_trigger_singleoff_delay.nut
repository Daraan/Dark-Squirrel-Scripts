// T-273 (open): a delayed custom relay loses its name. The delay timer and the per-frame key
// store only the On/Off action, so TSingleOff with TDelay sends TOn.

dofile("tools/dstest/tests/_params_rig.nut", true)

class SingleOffTrig extends DTrigger {
	function DoOn(DN) { TriggerMessages("SingleOff", DN) }
}

DTest("T-273: a delayed SingleOff still sends TSingleOff", function () {
	local trap = PRig("SingleOffTrig", "TDelay=1;TSingleOff=One;TOn=Wrong")
	PFire(trap, "TurnOn")
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "One")
})
