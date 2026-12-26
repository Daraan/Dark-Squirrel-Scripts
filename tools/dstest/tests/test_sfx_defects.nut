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
