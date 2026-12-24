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

// ---------------------------------------------------------------- DDumpModels

::gMockFileDir <- "/tmp/dstest_defects_"

local function DumpRig(dn) {
	local f = ::file(::gMockFileDir + "dm.txt", "wb+")
	foreach (ch in "ModelA\nModelB\nModelC\n") f.writen(ch, 'c')
	f.close()
	local trap = World.NewObj("Marker")
	Property.Set(::_ObjID("Marker"), "PhysDims", "Size", vector(2, 2, 2))	// mock has no model sizes
	World.SetDN(trap, dn)
	World.AddScript(trap, "DDumpModels")
	World.Send(0, trap, "TurnOn")
	local made = ""
	foreach (m in ["ModelA", "ModelB", "ModelC"]) made += Object.Named(m) != 0 ? "1" : "0"
	return made	// one char per model, "1" = created
}

DTest("DDumpModels reads _script-prefixed keys (T-171)", function () {
	local made = DumpRig("DDumpModelsFilename=dm.txt;DDumpModelsMaxModels=2;DDumpModelsFirst=ModelB")
	AssertEq(made, "011", "First=ModelB skips ModelA")
})

DTest("DDumpModels still reads the bare 0.71 keys (T-171)", function () {
	local made = DumpRig("Filename=dm.txt;MaxModels=1")
	AssertEq(made, "100")
})

DTest("DDumpModels: prefixed key wins over the bare one (T-171)", function () {
	local made = DumpRig("Filename=nope.txt;MaxModels=3;DDumpModelsFilename=dm.txt;DDumpModelsMaxModels=1")
	AssertEq(made, "100")
})

// ---------------------------------------------------------------- DHitScanTrap

// RenderType is restored after the cast, so read it from inside ObjRaycast.
local function RenderTypeDuringCast(dn, obj) {
	local trap = World.NewObj("Marker")
	World.SetDN(trap, dn)
	World.AddScript(trap, "DHitScanTrap")
	local seen = []
	local real = ::Engine
	::Engine <- { ObjRaycast = function (...) { seen.append(::Property.Get(obj, "RenderType")); return 0 } }
	local err = null
	try { World.Send(0, trap, "TurnOn"); World.Pump() } catch (e) { err = e }
	::Engine <- real
	if (err != null) throw err
	AssertEq(seen.len(), 1, "one raycast")
	return seen[0]
}

DTest("DHitScanTrap: documented ignore_set key still works (T-172)", function () {
	local crate = World.NewObj("Marker")
	AssertEq(RenderTypeDuringCast("DHitScanTrapignore_set=" + crate, crate), 1)
})

DTest("DHitScanTrap: IgnoreSet (parameter convention) is accepted too (T-172)", function () {
	local crate = World.NewObj("Marker")
	AssertEq(RenderTypeDuringCast("DHitScanTrapIgnoreSet=" + crate, crate), 1)
	AssertEq(Property.PossessedSimple(crate, "RenderType"), false, "restored after the cast")
})

DTest("DHitScanTrap: IgnoreSet wins over ignore_set when both are set (T-172)", function () {
	local a = World.NewObj("Marker"), b = World.NewObj("Marker")
	local dn = "DHitScanTrapIgnoreSet=" + a + ";DHitScanTrapignore_set=" + b
	AssertEq(RenderTypeDuringCast(dn, b), 0, "ignore_set is not read")
	AssertEq(RenderTypeDuringCast(dn, a), 1, "IgnoreSet is read")
})
