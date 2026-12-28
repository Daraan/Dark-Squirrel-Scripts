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

// T-285 follow-up: [source] inside OnDPingBack is the pinger, and the previous value comes back

DTest("T-285: OnDPingBackTarget=[source] is the pinger, not the previous activator", function () {
	::gCaught = []
	local obj = World.NewObj("Marker"), earlier = World.NewObj("Marker"), asker = World.NewObj("Marker")
	World.SetDN(obj, "OnDPingBack=TurnOn;OnDPingBackTarget=[source]")	// before AddScript: userparams is cached
	World.AddScript(obj, "ProbeTrap")
	World.AddScript(asker, "TestCatcher")		// records only what reaches the pinger
	World.Send(earlier, obj, "TurnOn")
	::gCaught = []								// ProbeTrap.DoOn records there too
	World.Send(asker, obj, "DPingBack")
	World.Pump()
	AssertContains(::gCaught, "TurnOn")
})

// DCheckString("//...") needs a message around it
::gSet <- null
class ChainAsker extends DBaseTrap {
	function OnEval() { ::gSet = DCheckString("//" + message().data, true) }
}

DTest("T-285: \\[source] in a // chain answers with the asker", function () {
	local asker = World.NewObj("Marker"), replier = World.NewObj("Marker")
	World.SetDN(replier, "OnDPingBack=\\[source]")
	World.AddScript(replier, "DRelayTrap")
	World.AddScript(asker, "ChainAsker")
	World.Send(World.NewObj("Marker"), replier, "TurnOn")
	::gSet = null
	World.Send(0, asker, "Eval", replier)
	World.Pump()
	AssertEq(::gSet.len(), 1)
	AssertEq(::gSet[0], asker)
})

// the reply to a self-ping lands on the object again and runs DBaseFunction inside the handler
class SelfPingBack extends DBaseTrap {
	function DoOn(DN) {
		SendMessage(self, "DPingBack")
		::gCaught.append(SourceObj)
	}
}

DTest("T-285: a self-ping answering itself leaves the outer [source] alone", function () {
	foreach (dn in ["", "OnDPingBack=[null]", "OnDPingBack=DPingingBack"]) {
		::gCaught = []
		local obj = World.NewObj("Marker"), sender = World.NewObj("Marker")
		World.SetDN(obj, dn)
		World.AddScript(obj, "SelfPingBack")
		World.Send(sender, obj, "TurnOn")
		World.Pump()
		AssertEq(::gCaught[0], sender)
	}
})

DTest("T-285: a DPingBack that throws restores [source]", function () {
	local obj = World.NewObj("Marker"), earlier = World.NewObj("Marker")
	local script = World.AddScript(obj, "ProbeTrap")
	World.Send(earlier, obj, "TurnOn")
	local err = null
	try { World.Send(World.NewObj("Marker"), obj, "DPingBack", "[message]nope"); World.Pump() } catch (e) err = e
	AssertTrue(err != null)
	AssertEq(script.SourceObj, earlier)
})
