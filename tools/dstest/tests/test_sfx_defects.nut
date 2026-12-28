// T-250 DPortal, T-251 DDrunkPlayerTrap, T-252 DRenameItem, T-253 DModelByCount, T-265, T-266, T-279 DRay.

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

// ---------------------------------------------------------------- DRay

local function Ray(dn) {
	local beam = World.NewArchetype("ParticleBeam")
	Property.Set(beam, "PGLaunchInfo", "Velocity Max", vector(1, 0, 0))
	Property.Set(beam, "PGLaunchInfo", "Max time", 1.0)
	Property.Set(beam, "PGLaunchInfo", "Box Min", vector(-1, 0, 0))
	Property.Set(beam, "PGLaunchInfo", "Box Max", vector(1, 0, 0))
	Property.Set(beam, "ParticleGroup", "number of particles", 10)
	local trap = World.NewObj("Marker")
	World.SetDN(trap, "DRayOff=TurnOff;DRaySFX=ParticleBeam;" + dn)
	World.AddScript(trap, "DRay")
	return trap
}
local function Effects(from) {											// created effect objects, by target
	local out = {}
	foreach (l in Link.GetAll("ScriptParams", from))
		out[LinkDest(l)] <- split(LinkTools.LinkGetData(l, ""), "+")[2].tointeger()
	return out
}
local function Count(from) {
	local n = 0
	foreach (l in Link.GetAll("ScriptParams", from)) n++
	return n
}

DTest("T-265: DRayTo by name - a second TurnOn adds no effect, TurnOff removes it", function () {
	local b = World.NewObj("Marker", "RayEnd")
	World.Obj(b).pos = vector(10, 0, 0)
	local trap = Ray("DRayTo=RayEnd")
	World.Send(0, trap, "TurnOn")
	World.Send(0, trap, "TurnOn")
	AssertEq(Count(trap), 1)
	World.Send(0, trap, "TurnOff")
	AssertEq(Count(trap), 0)
})

DTest("T-265: DRayFrom by name - the from object is not rayed to itself", function () {
	local a = World.NewObj("Marker", "RayStart"), b = World.NewObj("Marker")
	World.Obj(b).pos = vector(10, 0, 0)
	local trap = Ray("DRayFrom=RayStart;DRayTo=+" + a + "+" + b)
	World.Send(0, trap, "TurnOn")
	World.Send(0, trap, "TurnOn")
	AssertEq(Count(a), 1)
	World.Send(0, trap, "TurnOff")
	AssertEq(Count(a), 0)
})

// monolog lines go to ::print
local function RayWarnings(fn) {
	local orig = ::print, hits = []
	::print <- function (s) { if (s.find("no object 'NoSuchThing', skipped") != null) hits.append(s) }
	try fn() catch (e) { ::print <- orig; throw e }
	::print <- orig
	return hits.len()
}

DTest("T-265: unknown DRayTo name - one warning per TurnOn in the editor, no effect", function () {
	local trap = Ray("DRayTo=NoSuchThing")
	AssertEq(RayWarnings(function () { World.Send(0, trap, "TurnOn") }), 1)
	AssertEq(RayWarnings(function () { World.Send(0, trap, "TurnOn") }), 1)
	AssertEq(Count(trap), 0)
})

DTest("T-265: unknown DRayTo name - no warning in game", function () {
	local trap = Ray("DRayTo=NoSuchThing")
	World.editor = false
	local n
	try n = RayWarnings(function () { World.Send(0, trap, "TurnOn") })
	catch (e) { World.editor = true; throw e }
	World.editor = true
	AssertEq(n, 0)
})

DTest("T-266: Scaling=0 - each effect sits between From and its own target, on every TurnOn", function () {
	local a = World.NewObj("Marker"), b = World.NewObj("Marker")
	World.Obj(a).pos = vector(11, 0, 0)
	World.Obj(b).pos = vector(0, 21, 0)
	local trap = Ray("DRayTo=+" + a + "+" + b)
	for (local i = 0; i < 2; i++) {
		World.Send(0, trap, "TurnOn")
		local fx = Effects(trap)
		AssertEq(Object.Position(fx[a]).x, 5.5, "first, TurnOn " + i)
		AssertEq(Object.Position(fx[b]).x, 0.0)
		AssertEq(Object.Position(fx[b]).y, 10.5, "second, TurnOn " + i)
	}
})

DTest("T-279: Scaling=0 - two targets at the same distance both get the box", function () {
	local a = World.NewObj("Marker"), b = World.NewObj("Marker")
	World.Obj(a).pos = vector(10, 0, 0)
	World.Obj(b).pos = vector(0, 10, 0)
	local trap = Ray("DRayTo=+" + a + "+" + b)
	World.Send(0, trap, "TurnOn")
	local fx = Effects(trap)
	AssertEq(Property.Get(fx[a], "PGLaunchInfo", "Box Max").x, 4.5)
	AssertEq(Property.Get(fx[b], "PGLaunchInfo", "Box Max").x, 4.5)
})

DTest("T-279: Scaling=1 - an effect follows its target back to the template's length", function () {
	local b = World.NewObj("Marker")
	World.Obj(b).pos = vector(10, 0, 0)
	local trap = Ray("DRayScaling=1;DRayTo=" + b)
	World.Send(0, trap, "TurnOn")
	World.Obj(b).pos = vector(1, 0, 0)
	World.Send(0, trap, "TurnOn")
	AssertEq(Property.Get(Effects(trap)[b], "PGLaunchInfo", "Max time"), 1.0)
})

DTest("T-265: an empty or [null] entry is skipped, not an error", function () {
	local b = World.NewObj("Marker")
	World.Obj(b).pos = vector(10, 0, 0)
	foreach (dn in ["DRayTo=[null]", "DRayTo=", "DRayFrom=[null];DRayTo=" + b]) {
		local trap = Ray(dn)
		World.Send(0, trap, "TurnOn")
		World.Send(0, trap, "TurnOff")
		AssertEq(Count(trap), 0, dn)
	}
	foreach (empty in [null, ""]) {
		local trap = Ray("DRayTo=" + b)
		World.GetScript(trap, "DRay").userparams().DRayTo = empty
		World.Send(0, trap, "TurnOn")
		AssertEq(Count(trap), 0, "raw " + typeof empty)
	}
	local trap = Ray("DRayTo=" + b)										// still works after all that
	World.Send(0, trap, "TurnOn")
	AssertEq(Count(trap), 1)
})
