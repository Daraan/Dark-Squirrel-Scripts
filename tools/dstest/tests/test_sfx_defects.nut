// T-250 DPortal, T-251 DDrunkPlayerTrap, T-252 DRenameItem, T-253 DModelByCount.

dofile("tools/dstest/tests/_params_rig.nut", true)

// ---------------------------------------------------------------- DPortal (T-250)

local function PortalRig(dn) {
	local r = { portal = World.NewObj("Marker"), walker = World.NewObj("Marker") }
	World.Obj(r.walker).pos = vector(1, 2, 3)
	World.SetDN(r.portal, "DPortalXYZ=<10,0,0>" + dn)
	World.AddScript(r.portal, "DPortal")
	return r
}
// PhysEnter is a sPhysMsg in the engine: transObj is the entering object, .from is 0
local function Enter(r) {
	World.DeliverMsg(MakeMsg(::sPhysMsg, { from = 0, to = r.portal, message = "PhysEnter", time = World.time,
		flags = 0, data = null, data2 = null, data3 = null, collType = 0, contactType = 0, transObj = r.walker }))
}

DTest("T-250: DPortalTarget on a plain TurnOn teleports the target", function () {
	local other = World.NewObj("Marker")
	local r = PortalRig(";DPortalOn=TurnOn;DPortalTarget=" + other)
	World.Send(0, r.portal, "TurnOn")
	World.Advance(0.2)
	AssertEq(Object.Position(other).x, 10.0)
})

DTest("T-250: no DPortalTarget - PhysEnter teleports the entering object", function () {
	local r = PortalRig("")
	Enter(r)
	World.Advance(0.2)
	AssertEq(Object.Position(r.walker).x, 11.0)
})

DTest("T-250: DPortalDelay - the delayed activation still knows the entering object", function () {
	local r = PortalRig(";DPortalDelay=1")
	Enter(r)
	World.Advance(1.5)
	AssertEq(Object.Position(r.walker).x, 11.0)
})

DTest("T-250: DPortalDelay with DPortalTarget", function () {
	local other = World.NewObj("Marker")
	local r = PortalRig(";DPortalDelay=1;DPortalTarget=" + other)
	Enter(r)
	World.Advance(1.5)
	AssertEq(Object.Position(other).x, 10.0)
	AssertEq(Object.Position(r.walker).x, 1.0, "only the target moves")
})

DTest("T-259: no offset and no ScriptParams link - nobody is teleported", function () {
	local r = { portal = World.NewObj("Marker"), walker = World.NewObj("Marker") }
	World.Obj(r.portal).pos = vector(5, 5, 5)
	World.Obj(r.walker).pos = vector(1, 2, 3)
	World.SetDN(r.portal, "")
	World.AddScript(r.portal, "DPortal")
	Enter(r)
	World.Advance(0.2)
	AssertEq(Object.Position(r.walker).x, 1.0)
	Link.Create("ScriptParams", r.portal, World.NewObj("Marker"))		// with the link: relative to it (at the origin)
	Enter(r)
	World.Advance(0.2)
	AssertEq(Object.Position(r.walker).x, -4.0)
})

// ---------------------------------------------------------------- DDrunkPlayerTrap (T-251)

local function Drunk(dn) {
	local trap = World.NewObj("Marker")
	World.SetDN(trap, dn)
	World.AddScript(trap, "DDrunkPlayerTrap")
	World.Send(0, trap, "TurnOn")
	return trap
}
local function Slowdowns() { return World.TraceCalls("DrkInv", "AddSpeedControl").len() }

DTest("T-251: DDrunkPlayerTrapDelay activates after the delay", function () {
	Drunk("DDrunkPlayerTrapDelay=1;DDrunkPlayerTrapLength=0.5")
	AssertEq(Slowdowns(), 0, "delayed")
	World.Advance(1.1)
	AssertEq(Slowdowns(), 1)
})

DTest("T-251: DDrunkPlayerTrapRepeat activates again", function () {
	Drunk("DDrunkPlayerTrapDelay=1;DDrunkPlayerTrapRepeat=2;DDrunkPlayerTrapLength=0.5")
	for (local i = 0; i < 40; i++) World.Advance(0.1)
	AssertEq(Slowdowns(), 3)
})

DTest("T-251: capacitor falloff drops a charge", function () {
	local trap = Drunk("DDrunkPlayerTrapCapacitor=2;DDrunkPlayerTrapCapacitorFalloff=1")
	World.Advance(1.5)
	World.Send(0, trap, "TurnOn")
	AssertEq(Slowdowns(), 0, "the first charge fell off")
	World.Send(0, trap, "TurnOn")
	AssertEq(Slowdowns(), 1)
})

// ---------------------------------------------------------------- DRenameItem (T-252)

DTest("T-252: DRenameItem with an object name and [Timer] counts down", function () {
	local item = World.NewObj("Marker", "RenameMe"), trap = World.NewObj("Marker")
	World.SetDN(trap, "DRenameItem=RenameMe;DRenameItemNewName=Key;DRenameItemAppend=[Timer]3")
	World.AddScript(trap, "DRenameItem")
	World.Send(0, trap, "TurnOn")
	World.Advance(1.1)
	AssertEq(Property.Get(item, "GameName"), ":\"Key 0:02\"")
	World.Advance(1.1)
	AssertEq(Property.Get(item, "GameName"), ":\"Key 0:01\"")
})

// ---------------------------------------------------------------- DModelByCount (T-253)

local function Stack(dn) {
	local item = World.NewObj("Marker")
	Property.SetSimple(item, "StackCount", 3)
	World.SetDN(item, dn)
	World.AddScript(item, "DModelByCount")
	Link.Create("Contains", ::PlayerID, item)
	World.SendSpecial("Combine", 0, item, { combiner = 0 })
	return item
}

DTest("T-253: DModelByCount writes the stack count to DModelByCountVar", function () {
	Stack("DModelByCountVar=dstest_models")
	AssertEq(Quest.Get("dstest_models"), 3)
})

DTest("T-253: DModelByCount falls back to the Trap->Quest Var property", function () {
	local item = World.NewObj("Marker")
	Property.SetSimple(item, "StackCount", 4)
	Property.SetSimple(item, "TrapQVar", "dstest_models_prop")
	World.AddScript(item, "DModelByCount")
	Link.Create("Contains", ::PlayerID, item)
	World.SendSpecial("Combine", 0, item, { combiner = 0 })
	AssertEq(Quest.Get("dstest_models_prop"), 4)
})
