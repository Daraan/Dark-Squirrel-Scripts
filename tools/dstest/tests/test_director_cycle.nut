// T-247: a CycleMode ride goes on along the closing TPath link instead of throwing at the last waypoint.
// The mock moves no terrain: each MovingTerrainWaypoint below is one arrival at the next point.

dofile("tools/dstest/tests/_params_rig.nut", true)

local function Pump() {
	::DHandler.ClearData("PerFrame_Active")								// no frame loop in the message pump
	World.Pump()
}
local function Send(o, msg) { World.Send(0, o, msg); Pump() }
local function Arrive(r) { Send(r.dir, "MovingTerrainWaypoint") }

// waypoints w1 -> w2 -> w3 and the closing link w3 -> w1; the catcher gets R<n> (reached), L<n> (leaving), End, Cancel
local function Rig(dn, closingSpeed = 5) {
	::gCaught = []
	local r = { dir = World.NewObj("Marker"), tgt = World.NewObj("Marker") }
	World.AddScript(r.tgt, "TestCatcher")
	r.w <- [World.NewObj("Marker"), World.NewObj("Marker"), World.NewObj("Marker")]
	World.Obj(r.w[1]).pos = vector(0, 10, 0)
	World.Obj(r.w[2]).pos = vector(0, 20, 0)
	Link.Create("TPathInit", r.dir, r.w[0])
	LinkTools.LinkSetData(Link.Create("TPath", r.w[0], r.w[1]), "Speed", 5)
	LinkTools.LinkSetData(Link.Create("TPath", r.w[1], r.w[2]), "Speed", 5)
	if (closingSpeed != null)
		LinkTools.LinkSetData(Link.Create("TPath", r.w[2], r.w[0]), "Speed", closingSpeed)
	local out = "DDirectorOff=TurnOff;DDirectorCycleMode=1;OnReachedEndpointTarget=" + r.tgt + ";OnReachedEndpointTOff=End;"
	out += "OnCanceledTarget=" + r.tgt + ";OnCanceledTOn=Cancel"
	for (local n = 0; n < 3; n++) {
		out += ";OnReachedWaypoint" + n + "Target=" + r.tgt + ";OnReachedWaypoint" + n + "TOn=R" + n
		out += ";OnLeavingWaypoint" + n + "Target=" + r.tgt + ";OnLeavingWaypoint" + n + "TOff=L" + n
	}
	World.SetDN(r.dir, out + ";" + dn)
	World.AddScript(r.dir, "DDirector")
	r.s <- World.GetScript(r.dir, "DDirector")
	return r
}

local function Caught() {
	local out = ""
	foreach (m in ::gCaught) out += (out == ""? "" : " ") + m
	::gCaught = []
	return out
}

local function ToLastPoint(r) {
	Send(r.dir, "TurnOn")
	Arrive(r)
	Arrive(r)
	::gCaught = []
}

foreach (dn in ["", "DDirectorFixedTime=0"]) {
	local kind = dn == ""? "timer" : "FixedTime=0", ride = dn

	DTest("T-247: " + kind + " ride - three rounds, the index follows the waypoint the terrain is at", function () {
		local r = Rig(ride)
		Send(r.dir, "TurnOn")
		AssertEq(Caught().find("R0 L0"), 0)				// T-275: L0 comes twice; compare exactly once fixed
		for (local round = 0; round < 3; round++) {
			Arrive(r)
			AssertEq(Caught(), "R1 L1")
			Arrive(r)
			AssertEq(Caught(), "R2 End L2", "round " + round)
			AssertEq(r.s.GetData("Waypoint"), 2)
			AssertEq(r.s.target, r.w[0], "faces the first point on the closing link")
			AssertTrue(Property.Get(r.dir, "MovingTerrain", "active"), "keeps moving")
			Arrive(r)
			AssertEq(Caught(), "R0 L0")
			AssertEq(r.s.GetData("Waypoint"), 0)
		}
		AssertEq(Quest.Get("HIDE_UI_ELEMENTS"), 255, "the ride is still on")
	})
}

DTest("T-247: a pause on the closing link - TurnOn continues into the next round", function () {
	local r = Rig("", -5)
	ToLastPoint(r)
	AssertFalse(Property.Get(r.dir, "MovingTerrain", "active"), "paused at the last point")
	Send(r.dir, "TurnOn")
	AssertEq(Caught(), "L2")
	AssertTrue(Property.Get(r.dir, "MovingTerrain", "active"))
	Arrive(r)
	AssertEq(Caught(), "R0 L0")
})

DTest("T-247: a jump (Speed 0) on the closing link lands on the first point", function () {
	local r = Rig("", 0)
	ToLastPoint(r)
	AssertFalse(Property.Get(r.dir, "MovingTerrain", "active"))
	Link.Create("TPathNext", r.dir, r.w[0])								// the engine's link to the next point
	Send(r.dir, "TurnOn")
	AssertEq(Caught().find("L2 R0 L0"), 0)						// T-275: as above
	AssertEq(r.s.GetData("Waypoint"), 0)
	AssertEq(LinkDest(Link.GetOne("TPathNext", r.dir)), r.w[1])
	AssertTrue(Property.Get(r.dir, "MovingTerrain", "active"))
})

DTest("T-247: a jump onto the last point carries on to the closing link", function () {
	local r = Rig("")
	LinkTools.LinkSetData(Link.GetOne("TPath", r.w[1]), "Speed", 0)
	Send(r.dir, "TurnOn")
	Arrive(r)															// at w2, pauses before the jump to w3
	::gCaught = []
	Link.Create("TPathNext", r.dir, r.w[2])
	Send(r.dir, "TurnOn")
	AssertEq(Caught().find("L1 R2 End L2"), 0)					// T-275: as above
	AssertEq(LinkDest(Link.GetOne("TPathNext", r.dir)), r.w[0])
})

DTest("T-247: TurnOff on the closing leg cancels the ride", function () {
	local r = Rig("")
	ToLastPoint(r)
	Send(r.dir, "TurnOff")
	AssertEq(Caught(), "Cancel")
	AssertEq(Quest.Get("HIDE_UI_ELEMENTS"), 0)
	AssertFalse(r.s.IsDataSet("Waypoint"))
})

DTest("T-247: AllowCancel=2 camera detach cancels a CycleMode ride", function () {
	local r = Rig("DDirectorAllowCancel=2")
	ToLastPoint(r)
	Send(r.dir, "CameraDetach")
	AssertEq(Caught(), "Cancel")
	AssertEq(Quest.Get("HIDE_UI_ELEMENTS"), 0)
})

DTest("T-247: a load on the closing leg continues the ride", function () {
	local r = Rig("")
	ToLastPoint(r)
	::DHandler.SetData("PerFrame_Active", 1)							// as in a real save
	World.Reload()
	World.Send(0, ::DHandler.self, "BeginScript")
	Send(r.dir, "BeginScript")
	World.Advance(0.04)
	Pump()
	::gCaught = []
	Arrive(r)
	AssertEq(Caught(), "R0 L0")
})

DTest("T-247: CycleMode without a closing link ends at the last point", function () {
	local r = Rig("", null)
	ToLastPoint(r)
	AssertEq(Quest.Get("HIDE_UI_ELEMENTS"), 0)
	AssertFalse(r.s.IsDataSet("Waypoint"))
})
