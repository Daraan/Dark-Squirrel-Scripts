// Script-level defects outside the core: DDrunkPlayerTrap (SS2 service), DDumpModels
// (Design Note key prefix), DHitScanTrap (IgnoreSet spelling).

// ---------------------------------------------------------------- DDrunkPlayerTrap

DTest("DDrunkPlayerTrap: SS2 uses ShockGame speed control, not DrkInv (T-170)", function () {
	World.darkGame = 1
	local trap = World.NewObj("Marker")
	World.AddScript(trap, "DDrunkPlayerTrap")
	World.Send(0, trap, "TurnOn")
	World.Send(0, trap, "TurnOff")
	AssertEq(World.TraceCalls("DrkInv", "AddSpeedControl").len(), 0, "DrkInv is Thief-only")
	AssertEq(World.TraceCalls("DrkInv", "RemoveSpeedControl").len(), 0, "DrkInv is Thief-only")
	local add = World.TraceCalls("ShockGame", "AddSpeedControl")
	AssertEq(add.len(), 1)
	AssertEq(add[0][0], "DDrunk")
	AssertEq(World.TraceCalls("ShockGame", "RemoveSpeedControl").len(), 1)
})

DTest("DDrunkPlayerTrap: Thief still uses DrkInv speed control (T-170)", function () {
	local trap = World.NewObj("Marker")          // default World.darkGame = 2 (T2)
	World.AddScript(trap, "DDrunkPlayerTrap")
	World.Send(0, trap, "TurnOn")
	World.Send(0, trap, "TurnOff")
	AssertEq(World.TraceCalls("DrkInv", "AddSpeedControl").len(), 1)
	AssertEq(World.TraceCalls("DrkInv", "RemoveSpeedControl").len(), 1)
	AssertEq(World.TraceCalls("ShockGame", "AddSpeedControl").len(), 0)
})
