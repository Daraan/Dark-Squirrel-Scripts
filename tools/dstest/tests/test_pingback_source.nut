// T-285: DBaseFunction never runs for DPingBack, so the default reply went to SourceObj - the
// previous message's sender, or nothing - instead of the object that pinged.

dofile("tools/dstest/tests/_params_rig.nut", true)		// TestCatcher

local function Ping(cls, earlier) {
	::gCaught = []
	local obj = World.NewObj("Marker"), asker = World.NewObj("Marker")
	World.AddScript(obj, cls)
	World.AddScript(asker, "TestCatcher")
	if (earlier) World.Send(World.NewObj("Marker"), obj, "TurnOn")
	World.Send(asker, obj, "DPingBack")
	World.Pump()
}

DTest("T-285: the DPingBack reply goes to the sender", function () {
	Ping("ProbeTrap", false)
	AssertContains(::gCaught, "DPingingBack")
})

DTest("T-285: also after a message from another object", function () {
	Ping("ProbeTrap", true)
	AssertContains(::gCaught, "DPingingBack")
})

DTest("T-285: DSpy, which never sets SourceObj elsewhere, replies too", function () {
	Ping("DSpy", false)
	AssertContains(::gCaught, "DPingingBack")
})

// a "/" chain or a script can ping itself in the middle of an activation
class SelfPing extends DBaseTrap {
	function DoOn(DN) {
		SendMessage(self, "DPingBack", false, false, World.NewObj("Marker"))	// data3: the reply goes elsewhere
		::gCaught.append(SourceObj)
	}
}

DTest("T-285: a DPingBack during an activation leaves its [source] alone", function () {
	::gCaught = []
	local obj = World.NewObj("Marker"), sender = World.NewObj("Marker")
	World.AddScript(obj, "SelfPing")
	World.Send(sender, obj, "TurnOn")
	World.Pump()
	AssertEq(::gCaught[0], sender)
})
