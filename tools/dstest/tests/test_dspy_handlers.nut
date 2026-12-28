// T-261: DSpy's OnBeginScript/OnEndScript and the inherited OnTimer/OnDPingBack never reached
// OnMessage, so the spy did not print those messages.

// run fn, return the message names the spy printed, in order
local function Spied(fn) {
	local out = [], orig = ::print
	::print <- function (s) {
		s = s.tostring()
		local at = s.find("Message received: ")
		if (at != null && s.find("[UI]") != 0)
			out.append(::split(s.slice(at + 18), " ")[0])
	}
	try fn() catch (e) { ::print <- orig; throw e }
	::print <- orig
	local joined = ""
	foreach (m in out) joined += (joined == "" ? "" : ",") + m
	return joined
}

local function Spy() {
	local obj = World.NewObj("Marker")
	World.SetDN(obj, "DSpyIgnore=0")
	return obj
}

DTest("T-261: BeginScript is printed once", function () {
	local obj = Spy()
	AssertEq(Spied(function () { World.AddScript(obj, "DSpy") }), "BeginScript")
})

DTest("T-261: Timer, DPingBack, ResetCount and EndScript are printed once each", function () {
	local obj = Spy()
	World.AddScript(obj, "DSpy")
	AssertEq(Spied(function () {
		World.SetTimer(obj, "DstTimer", 0.5, null)
		World.Advance(1)
		World.Send(0, obj, "DPingBack")
		World.Send(0, obj, "ResetCount")
		World.Send(0, obj, "EndScript")
		World.Pump()
	}), "Timer,DPingBack,ResetCount,EndScript")
})

DTest("T-261: the default DSpyIgnore prints Timer but not EndScript", function () {
	local obj = World.NewObj("Marker")
	World.AddScript(obj, "DSpy")
	AssertEq(Spied(function () {
		World.SetTimer(obj, "DstTimer", 0.5, null)
		World.Advance(1)
		World.Send(0, obj, "EndScript")
		World.Pump()
	}), "Timer")
})
