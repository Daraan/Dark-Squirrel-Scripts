// T-123: the inverse message that stops an infinite repeat (Repeat=-1, or a per-frame
// Delay="nF") goes straight to DStopInfRepeat, before FailChance, Capacitor and Count.
// It used to run the full DCheckParameters gate first, so an exhausted Count (or a
// FailChance roll, or an unfilled Capacitor) swallowed it and the repeat never ended.
// [On/Off]Condition still gates the stop on purpose.

dofile("tools/dstest/tests/_params_rig.nut", true)

local function StopsAfterOneRun(trap, cls) {
	PFire(trap, "TurnOff")
	World.Advance(3.0)
	AssertEq(::gCaught.len(), 1, "repeat must have stopped")
	AssertFalse(PIsData(trap, cls, "InfRepeat"))
	AssertFalse(PIsData(trap, cls, "DelayTimer"))
}

PBoth("T-123: TurnOff stops Repeat=-1 even when Count is used up", function (cls) {
	local trap = PRig(cls, "Count=1;Delay=1;Repeat=-1")
	PFire(trap, "TurnOn")            // uses the only charge, starts the repeat
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
	StopsAfterOneRun(trap, cls)
	AssertEq(PData(trap, cls, "Counter"), 1, "the stop does not burn a charge")
})

PBoth("T-123: FailChance=100 does not swallow the stop", function (cls) {
	local trap = PRig(cls, "Delay=1;Repeat=-1")
	PFire(trap, "TurnOn")
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
	World.GetScript(trap, cls).userparams()[cls + "FailChance"] <- 100	// every gated message fails now
	StopsAfterOneRun(trap, cls)
})

PBoth("T-123: an unfilled Capacitor does not swallow the stop", function (cls) {
	local trap = PRig(cls, "Capacitor=2;Delay=1;Repeat=-1")
	PFire(trap, "TurnOn")
	PFire(trap, "TurnOn")            // fills the capacitor, starts the repeat
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
	StopsAfterOneRun(trap, cls)
	AssertEq(PData(trap, cls, "Capacitor"), 0, "the stop does not charge the capacitor")
})

PBoth("T-123: OffCondition still gates the stop", function (cls) {
	local trap = PRig(cls, "OffCondition=0;Delay=1;Repeat=-1")
	PFire(trap, "TurnOn")
	World.Advance(1.5)
	PFire(trap, "TurnOff")           // Stage 2X: the condition blocks it, the repeat goes on
	World.Advance(2.0)
	AssertEq(::gCaught.len(), 3)
	AssertTrue(PIsData(trap, cls, "InfRepeat"))
})

class TrigProbe extends DTrigger {
	function DoOn(DN)  { TriggerMessages("On", DN) }
	function DoOff(DN) { TriggerMessages("Off", DN) }
}

DTest("T-123: DTrigger T side - TurnOff stops TRepeat=-1 even when TCount is used up", function () {
	local trap = PRig("TrigProbe", "TCount=1;TDelay=1;TRepeat=-1;TOn=BaseOn")
	PFire(trap, "TurnOn")
	World.Advance(2.5)
	AssertEq(::gCaught.len(), 2)
	PFire(trap, "TurnOff")
	World.Advance(3.0)
	AssertEq(::gCaught.len(), 2, "T repeat must have stopped")
	AssertFalse(PIsData(trap, "TrigProbe", "TInfRepeat"))
	AssertEq(PData(trap, "TrigProbe", "TCounter"), 1, "the stop does not burn a T charge")
})

// A DTrigger subclass passing a bool action (like DDirector's TriggerMessages(!leave, …)).
class BoolTrig extends DTrigger {
	function DoOn(DN)  { TriggerMessages(true, DN) }
	function DoOff(DN) { TriggerMessages(false, DN) }
}

local function SendNoLoop(trap, msg) {
	World.Send(0, trap, msg); ::DHandler.ClearData("PerFrame_Active"); World.Pump()
}

local function TRegistered(trap, cls) {
	local inst = World.GetScript(trap, cls)
	if (::DHandler.PerFrame_database)
		foreach (k, d in ::DHandler.PerFrame_database) if (d[1] == inst) return true
	return false
}

DTest("T-123 review: a bool action with a per-frame T repeat - same action keeps it, inverse stops it", function () {
	local trap = PRig("BoolTrig", "TDelay=1F;TOn=BaseOn")
	SendNoLoop(trap, "TurnOn")
	AssertTrue(PIsData(trap, "BoolTrig", "TInfRepeat"))
	SendNoLoop(trap, "TurnOn")			// was: 1 != true counted as the inverse, then DStopInfRepeat threw
	AssertTrue(PIsData(trap, "BoolTrig", "TInfRepeat"), "same action keeps the repeat")
	AssertTrue(TRegistered(trap, "BoolTrig"))
	SendNoLoop(trap, "TurnOff")
	AssertFalse(PIsData(trap, "BoolTrig", "TInfRepeat"), "inverse stops it")
	AssertFalse(TRegistered(trap, "BoolTrig"), "deregistered")
})

DTest("T-123 review: a bool action with a timer T repeat", function () {
	local trap = PRig("BoolTrig", "TDelay=1;TRepeat=-1;TOn=BaseOn")
	PFire(trap, "TurnOn")
	World.Advance(2.5)
	AssertEq(::gCaught.len(), 2, "was: 'true'.tointeger() threw in DTrigger.OnTimer")
	PFire(trap, "TurnOff")
	World.Advance(3.0)
	AssertEq(::gCaught.len(), 2)
	AssertFalse(PIsData(trap, "BoolTrig", "TInfRepeat"))
})

DTest("T-123: DTrigger T side - per-frame TCount=1 repeat is stopped by the inverse message", function () {
	local trap = PRig("TrigProbe", "TCount=1;TDelay=1F;TOn=BaseOn")
	SendNoLoop(trap, "TurnOn")
	AssertTrue(PIsData(trap, "TrigProbe", "TInfRepeat"))
	SendNoLoop(trap, "TurnOff")
	AssertFalse(PIsData(trap, "TrigProbe", "TInfRepeat"))
	AssertFalse(TRegistered(trap, "TrigProbe"), "deregistered")
})

// A per-frame registration posts DoUpdates, which reposts itself forever; see test_perframe_stop.nut.
PBoth("T-123: per-frame repeat - TurnOff stops it even when Count is used up", function (cls) {
	local trap = PRig(cls, "Count=1;Delay=1F")
	World.Send(0, trap, "TurnOn"); ::DHandler.ClearData("PerFrame_Active"); World.Pump()
	AssertTrue(PIsData(trap, cls, "InfRepeat"))
	World.Send(0, trap, "TurnOff"); ::DHandler.ClearData("PerFrame_Active"); World.Pump()
	AssertFalse(PIsData(trap, cls, "InfRepeat"), "inverse message stops it")
	local inst = World.GetScript(trap, cls)
	if (::DHandler.PerFrame_database)
		foreach (k, d in ::DHandler.PerFrame_database) AssertFalse(d[1] == inst, "still registered")
})
