// T-273: the delay timer and the per-frame key stored only the On/Off action, so a delayed
// TSingleOff sent TOn.

dofile("tools/dstest/tests/_params_rig.nut", true)

class SingleOffTrig extends DTrigger {
	function DoOn(DN) { TriggerMessages("SingleOff", DN) }
}

local function Frame() {
	foreach (d in clone ::DHandler.PerFrame_database) d[1].FrameUpdate(d[2])
	World.Pump()
}

DTest("T-273: a delayed SingleOff still sends TSingleOff", function () {
	local trap = PRig("SingleOffTrig", "TDelay=1;TSingleOff=One;TOn=Wrong")
	PFire(trap, "TurnOn")
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "One")
})

DTest("T-273: every TRepeat of a delayed SingleOff sends TSingleOff, also after a load", function () {
	local trap = PRig("SingleOffTrig", "TDelay=1;TRepeat=2;TSingleOff=One;TOn=Wrong")
	PFire(trap, "TurnOn")
	World.Advance(1.2)
	PGameReload()
	World.Advance(3)
	AssertEq(::gCaught.len(), 3)
	foreach (msg in ::gCaught) AssertEq(msg, "One")
})

DTest("T-273: a per-frame SingleOff sends TSingleOff, also after a load", function () {
	local trap = PRig("SingleOffTrig", "TDelay=1F;TSingleOff=One;TOn=Wrong")
	World.Send(0, trap, "TurnOn")
	::DHandler.ClearData("PerFrame_Active")			// no DoUpdates loop: frames are driven by hand
	World.Pump()
	Frame()
	::DHandler.SetData("PerFrame_Active", 1)		// as in a real save
	World.editor = false
	World.Reload()
	::DHandler.ClearData("PerFrame_Active")
	World.Pump()
	Frame()
	AssertEq(::gCaught.len(), 2)
	foreach (msg in ::gCaught) AssertEq(msg, "One")
})
