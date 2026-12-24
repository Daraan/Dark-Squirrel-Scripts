// T-189: a per-frame repeat (Delay="1F") is ended by the inverse message, as the
// comment in DCheckParameters says. The stop test was `if (!ScriptAction)`, so an
// Off-started repeat (T-70) ignored TurnOn and was stopped by a second TurnOff.

dofile("tools/dstest/tests/_params_rig.nut", true)

// A per-frame registration posts DoUpdates, which reposts itself forever; the mock's
// Pump would abort the storm. Send, then let the loop die on its flag.
local function SendNoLoop(trap, msg) {
	World.Send(0, trap, msg)
	::DHandler.ClearData("PerFrame_Active")
	World.Pump()
}

local function Registered(trap, cls) {
	local inst = World.GetScript(trap, cls)
	if (::DHandler.PerFrame_database)
		foreach (k, d in ::DHandler.PerFrame_database) if (d[1] == inst) return true
	return false
}

local function State(trap, cls) {
	return (Registered(trap, cls) ? "registered" : "-") + " " + (PIsData(trap, cls, "InfRepeat") ? "InfRepeat" : "-")
}

PBoth("T-189: On-started per-frame repeat - TurnOn keeps it, TurnOff stops it", function (cls) {
	local trap = PRig(cls, "Delay=1F")
	SendNoLoop(trap, "TurnOn")
	AssertEq(State(trap, cls), "registered InfRepeat")
	SendNoLoop(trap, "TurnOn")
	AssertEq(State(trap, cls), "registered InfRepeat", "same message keeps the repeat")
	SendNoLoop(trap, "TurnOff")
	AssertEq(State(trap, cls), "- -", "inverse message stops it")
})

PBoth("T-189: Off-started per-frame repeat - TurnOff keeps it, TurnOn stops it", function (cls) {
	local trap = PRig(cls, "Delay=1F")
	SendNoLoop(trap, "TurnOff")
	AssertEq(State(trap, cls), "registered InfRepeat")
	SendNoLoop(trap, "TurnOff")
	AssertEq(State(trap, cls), "registered InfRepeat", "bug: a second TurnOff stopped it")
	SendNoLoop(trap, "TurnOn")
	AssertEq(State(trap, cls), "- -", "bug: TurnOn did nothing")
})
