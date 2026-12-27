// T-275, T-276: DDirector pauses and jumps that a TurnOn runs into.
// The mock moves no terrain: each MovingTerrainWaypoint below is one arrival at the next point.

local function Send(o, msg) {
	World.Send(0, o, msg)
	::DHandler.ClearData("PerFrame_Active")								// no frame loop in the message pump
	World.Pump()
}

// waypoints w1 -> w2 -> w3 with the given link speeds
local function Rig(speed1, speed2) {
	local r = { dir = World.NewObj("Marker") }
	r.w <- [World.NewObj("Marker"), World.NewObj("Marker"), World.NewObj("Marker")]
	World.Obj(r.w[1]).pos = vector(0, 10, 0)
	World.Obj(r.w[2]).pos = vector(0, 20, 0)
	Link.Create("TPathInit", r.dir, r.w[0])
	LinkTools.LinkSetData(Link.Create("TPath", r.w[0], r.w[1]), "Speed", speed1)
	LinkTools.LinkSetData(Link.Create("TPath", r.w[1], r.w[2]), "Speed", speed2)
	World.SetDN(r.dir, "DDirectorOff=TurnOff")
	World.AddScript(r.dir, "DDirector")
	return r
}

DTest("T-275: a pause on the first link holds at the start of the ride", function () {
	local r = Rig(-5, 5)
	Send(r.dir, "TurnOn")
	AssertFalse(Property.Get(r.dir, "MovingTerrain", "active"))
})

DTest("T-276: a jump onto the last waypoint ends the ride", function () {
	local r = Rig(5, 0)
	Send(r.dir, "TurnOn")
	Send(r.dir, "MovingTerrainWaypoint")								// at w2, pauses before the jump to w3
	Link.Create("TPathNext", r.dir, r.w[2])								// the engine's link to the next point
	Send(r.dir, "TurnOn")
	AssertEq(Quest.Get("HIDE_UI_ELEMENTS"), 0)
})

DTest("T-276: a jump onto a last waypoint with a pause ends after the pause", function () {
	local r = Rig(5, 0)
	Send(r.dir, "TurnOn")
	LinkTools.LinkSetData(Link.GetOne("TPath", r.w[1]), "Pause (ms)", 1000)
	Send(r.dir, "MovingTerrainWaypoint")
	Link.Create("TPathNext", r.dir, r.w[2])
	Send(r.dir, "TurnOn")
	AssertFalse(Property.Get(r.dir, "MovingTerrain", "active"), "waits at the last point")
	AssertEq(Quest.Get("HIDE_UI_ELEMENTS"), 255)
	World.Advance(1.1)
	AssertEq(Quest.Get("HIDE_UI_ELEMENTS"), 0)
})
