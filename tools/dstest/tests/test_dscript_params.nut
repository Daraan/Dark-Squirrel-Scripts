// Universal DBaseTrap parameters, part 1 (ROADMAP 1.4): Count, Capacitor
// (+CapacitorFalloff), FailChance, Condition, ExclusiveMessage -- On path, Off
// path, and save/load where the parameter keeps state. Every test runs against
// DRelayTrap and a bare DBaseTrap subclass. Timing params: test_dscript_params_timing.nut,
// Copies: test_dscript_params_copies.nut.

dofile("tools/dstest/tests/_params_rig.nut", true)

// ---------------------------------------------------------------- Count

PBoth("Count: Off activations use up the same counter", function (cls) {
	local trap = PRig(cls, "Count=1")
	PFire(trap, "TurnOff")
	AssertEq(::gCaught.len(), 1, "first activation (Off) passes")
	AssertEq(::gCaught[0], "TurnOff")
	PFire(trap, "TurnOn")
	PFire(trap, "TurnOff")
	AssertEq(::gCaught.len(), 1, "counter exhausted for both sides")
})

PBoth("CountOnly=2 counts only Off activations", function (cls) {
	local trap = PRig(cls, "Count=1;CountOnly=2")
	PFire(trap, "TurnOff")
	PFire(trap, "TurnOff")
	AssertEq(::gCaught.len(), 1, "second Off swallowed")
	PFire(trap, "TurnOn")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 3, "On is not counted")
})

PBoth("ResetCount re-arms an exhausted counter", function (cls) {
	local trap = PRig(cls, "Count=1")
	PFire(trap)
	PFire(trap)
	AssertEq(::gCaught.len(), 1)
	PFire(trap, "ResetCount")
	AssertEq(PData(trap, cls, "Counter"), 0, "counter data reset")
	PFire(trap)
	AssertEq(::gCaught.len(), 2, "fires again after the reset")
})

PBoth("Count: a partly used counter survives game save/load", function (cls) {
	local trap = PRig(cls, "Count=2")
	PFire(trap)
	PGameReload()
	PFire(trap)
	PFire(trap)
	AssertEq(::gCaught.len(), 2, "one charge left after load, then exhausted")
})

PBoth("Count: ResetCount works on a counter restored from a save", function (cls) {
	local trap = PRig(cls, "Count=1")
	PFire(trap)
	PGameReload()
	PFire(trap)
	AssertEq(::gCaught.len(), 1, "still exhausted after load")
	PFire(trap, "ResetCount")
	PFire(trap)
	AssertEq(::gCaught.len(), 2)
})

// ---------------------------------------------------------------- Capacitor

PBoth("Capacitor: Off activations charge it too", function (cls) {
	local trap = PRig(cls, "Capacitor=2")
	PFire(trap, "TurnOff")
	AssertEq(::gCaught.len(), 0)
	PFire(trap, "TurnOff")
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "TurnOff")
	PFire(trap, "TurnOn")    // charge 1
	PFire(trap, "TurnOff")   // charge 2 -> discharges on the Off side
	AssertEq(::gCaught.len(), 2)
	AssertEq(::gCaught[1], "TurnOff")
})

PBoth("OffCapacitor throttles only the Off side", function (cls) {
	local trap = PRig(cls, "OffCapacitor=2")
	PFire(trap, "TurnOn");  AssertEq(::gCaught.len(), 1, "On unthrottled")
	PFire(trap, "TurnOff"); AssertEq(::gCaught.len(), 1, "first Off absorbed")
	PFire(trap, "TurnOff"); AssertEq(::gCaught.len(), 2, "second Off fires")
	AssertEq(::gCaught[1], "TurnOff")
})

PBoth("CapacitorFalloff drains one charge per period", function (cls) {
	local trap = PRig(cls, "Capacitor=3;CapacitorFalloff=1")
	PFire(trap)
	PFire(trap)
	World.Advance(2.5)       // both charges leak away
	AssertEq(PData(trap, cls, "Capacitor"), 0)
	AssertFalse(PIsData(trap, cls, "FalloffTimer"), "drained capacitor clears its timer")
	PFire(trap)
	AssertEq(::gCaught.len(), 0, "would have been the third charge without falloff")
	PFire(trap)
	PFire(trap)
	AssertEq(::gCaught.len(), 1)
})

PBoth("CapacitorFalloff: discharge kills the pending falloff timer", function (cls) {
	local trap = PRig(cls, "Capacitor=2;CapacitorFalloff=1")
	PFire(trap)
	PFire(trap)
	AssertEq(::gCaught.len(), 1)
	AssertFalse(PIsData(trap, cls, "FalloffTimer"))
	World.Advance(3.0)
	AssertEq(PData(trap, cls, "Capacitor"), 0, "no stray falloff tick below zero")
	PFire(trap)
	PFire(trap)
	AssertEq(::gCaught.len(), 2, "a full second cycle still takes two activations")
})

PBoth("OffCapacitorFalloff drains the Off capacitor", function (cls) {
	local trap = PRig(cls, "OffCapacitor=2;OffCapacitorFalloff=1")
	PFire(trap, "TurnOff")
	World.Advance(1.5)
	PFire(trap, "TurnOff")
	AssertEq(::gCaught.len(), 0, "the first charge leaked away")
	PFire(trap, "TurnOff")
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "TurnOff")
})

PBoth("Capacitor: partial charge survives game save/load", function (cls) {
	local trap = PRig(cls, "Capacitor=3")
	PFire(trap)
	PFire(trap)
	PGameReload()
	PFire(trap)
	AssertEq(::gCaught.len(), 1, "third activation after load discharges")
})

PBoth("CapacitorFalloff: pending falloff survives save/load", function (cls) {
	local trap = PRig(cls, "Capacitor=3;CapacitorFalloff=1")
	PFire(trap)
	PFire(trap)
	PGameReload()
	World.Advance(2.5)
	AssertEq(PData(trap, cls, "Capacitor"), 0, "falloff timer kept draining after load")
	PFire(trap)
	AssertEq(::gCaught.len(), 0)
})

// ---------------------------------------------------------------- FailChance
// Data.RandInt(lo, hi) is inclusive in the mock as in the engine, so +-100 are
// deterministic edges: 100 >= RandInt(0,100) and -100 <= RandInt(-100,0) always.

PBoth("FailChance=0 never blocks, On or Off", function (cls) {
	local trap = PRig(cls, "FailChance=0")
	for (local i = 0; i < 5; i++) { PFire(trap, "TurnOn"); PFire(trap, "TurnOff") }
	AssertEq(::gCaught.len(), 10)
})

PBoth("FailChance=100 blocks TurnOff too", function (cls) {
	local trap = PRig(cls, "FailChance=100")
	for (local i = 0; i < 10; i++) PFire(trap, "TurnOff")
	AssertEq(::gCaught.len(), 0)
})

PBoth("FailChance>0 is rolled before Count: no charge is used up", function (cls) {
	local trap = PRig(cls, "Count=1;FailChance=100")
	PFire(trap, "TurnOn")
	PFire(trap, "TurnOff")
	AssertEq(::gCaught.len(), 0)
	AssertEq(PData(trap, cls, "Counter"), 0)
})

PBoth("FailChance<0 is rolled after Count: the charge is used up", function (cls) {
	local trap = PRig(cls, "Count=2;FailChance=-100")
	PFire(trap, "TurnOn")
	AssertEq(PData(trap, cls, "Counter"), 1)
	PFire(trap, "TurnOff")
	AssertEq(PData(trap, cls, "Counter"), 2)
	AssertEq(::gCaught.len(), 0)
})

// ---------------------------------------------------------------- Condition

PBoth("OffCondition=0 blocks Off only", function (cls) {
	local trap = PRig(cls, "OffCondition=0")
	PFire(trap, "TurnOff")
	AssertEq(::gCaught.len(), 0)
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "TurnOn")
})

PBoth("Condition=0 blocks the Off side as well", function (cls) {
	local trap = PRig(cls, "Condition=0")
	PFire(trap, "TurnOff")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 0)
})

PBoth("OnCondition outranks Condition", function (cls) {
	local trap = PRig(cls, "Condition=0;OnCondition=1")
	PFire(trap, "TurnOn")
	PFire(trap, "TurnOff")
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "TurnOn")
})

PBoth("Condition is checked before Count: a blocked message uses no charge", function (cls) {
	Quest.Set("dstest_gate", 0)
	local trap = PRig(cls, "Count=1;Condition=$dstest_gate")
	PFire(trap, "TurnOff")
	AssertEq(PData(trap, cls, "Counter"), 0)
	Quest.Set("dstest_gate", 1)
	PFire(trap, "TurnOff")
	AssertEq(::gCaught.len(), 1)
})

// ---------------------------------------------------------------- ExclusiveMessage
// BlockMessage() stops delivery to later scripts on the same object (kSMF_MsgBlock).

PBoth("without ExclusiveMessage a later script on the object sees the message", function (cls) {
	local trap = PRig(cls, "", "TrapSpy")
	PFire(trap, "TurnOn")
	PFire(trap, "TurnOff")
	AssertEq(::gSpied.len(), 2)
	AssertEq(::gCaught.len(), 2)
})

PBoth("ExclusiveMessage=1 hides TurnOn from later scripts, still acts", function (cls) {
	local trap = PRig(cls, "ExclusiveMessage=1", "TrapSpy")
	PFire(trap, "TurnOn")
	AssertEq(::gSpied.len(), 0)
	AssertEq(::gCaught.len(), 1)
})

PBoth("ExclusiveMessage=1 hides TurnOff from later scripts, still acts", function (cls) {
	local trap = PRig(cls, "ExclusiveMessage=1", "TrapSpy")
	PFire(trap, "TurnOff")
	AssertEq(::gSpied.len(), 0)
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "TurnOff")
})

PBoth("ExclusiveMessage=$qvar is evaluated per message", function (cls) {
	Quest.Set("dstest_excl", 0)
	local trap = PRig(cls, "ExclusiveMessage=$dstest_excl", "TrapSpy")
	PFire(trap, "TurnOn")
	AssertEq(::gSpied.len(), 1, "qvar 0: passes through")
	Quest.Set("dstest_excl", 1)
	PFire(trap, "TurnOff")
	AssertEq(::gSpied.len(), 1, "qvar 1: blocked")
	AssertEq(::gCaught.len(), 2)
})
