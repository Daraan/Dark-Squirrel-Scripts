// T-246: DDirector's waypoint index and DObjectPanTo's pan timer no longer share the "Active" data.
// T-245: a director destroyed mid-ride gives the player view back.

dofile("tools/dstest/tests/_params_rig.nut", true)

local function Pump() {
	::DHandler.ClearData("PerFrame_Active")								// no frame loop in the message pump
	World.Pump()
}
local function Send(o, msg) { World.Send(0, o, msg); Pump() }
local function Tick(frames) {											// pan steps: timer rides by clock, FixedTime=0 rides by frame
	for (local i = 0; i < frames; i++) {
		if (::DHandler.PerFrame_database) {
			::DHandler.SetData("PerFrame_Active", 1)
			World.Send(0, ::DHandler.self, "DoUpdates", 0)
			::DHandler.ClearData("PerFrame_Active")
		}
		World.Advance(0.04)
		Pump()
	}
}
local function PanTimers() {
	local n = 0
	foreach (t in World.timers) if (!t.killed && t.name == "DFaceUpdate") n++
	return n
}

local function Rig(dn) {
	::gCaught = []
	local r = { dir = World.NewObj("Marker"), tgt = World.NewObj("Marker") }
	World.AddScript(r.tgt, "TestCatcher")
	local w1 = World.NewObj("Marker"), w2 = World.NewObj("Marker"), w3 = World.NewObj("Marker")
	World.Obj(w2).pos = vector(0, 10, 0)								// the camera has to turn to face it
	World.Obj(w3).pos = vector(0, 20, 0)
	Link.Create("TPathInit", r.dir, w1)
	LinkTools.LinkSetData(Link.Create("TPath", w1, w2), "Speed", 5)
	LinkTools.LinkSetData(Link.Create("TPath", w2, w3), "Speed", 5)
	World.SetDN(r.dir, "DDirectorOff=TurnOff;OnReachedWaypoint1Target=" + r.tgt + ";" + dn)
	World.AddScript(r.dir, "DDirector")
	return r
}

local function Load(r) {
	::DHandler.SetData("PerFrame_Active", 1)							// as in a real save
	World.Reload()
	World.Send(0, ::DHandler.self, "BeginScript")
	Send(r.dir, "BeginScript")
}

foreach (dn in ["", "DDirectorFixedTime=0"]) {
	local kind = dn == "" ? "timer" : "FixedTime=0", ride = dn

	DTest("T-246: " + kind + " ride - pan ticks leave the waypoint index alone, the ride ends and the pan stops", function () {
		local r = Rig(ride)
		Send(r.dir, "TurnOn")
		Tick(3)
		Send(r.dir, "MovingTerrainWaypoint")
		AssertEq(::gCaught.len(), 1, "ReachedWaypoint1")
		Tick(3)
		Send(r.dir, "MovingTerrainWaypoint")							// last waypoint
		AssertEq(Quest.Get("HIDE_UI_ELEMENTS"), 0)
		Tick(3)
		AssertEq(PanTimers(), 0)
		Send(r.dir, "TurnOn")											// a second ride starts from scratch
		AssertEq(World.TraceCalls("Camera", "StaticAttach").len(), 2)
	})

	DTest("T-246: " + kind + " ride - a load continues it: no restart, the camera still pans", function () {
		local r = Rig(ride)
		Send(r.dir, "TurnOn")
		Load(r)
		Property.Set(r.dir, "PhysState", "Facing", vector())			// the pan writes here (SetFacingForced)
		Tick(3)
		AssertEq(World.TraceCalls("Camera", "StaticAttach").len(), 1, "DoOn ran again")
		local held = 0
		foreach (l in Link.GetAll("Contains", ::PlayerID)) held++
		AssertEq(held, 1)
		AssertTrue(Property.Get(r.dir, "PhysState", "Facing").z != 0, "pan after load")
		Send(r.dir, "MovingTerrainWaypoint")
		AssertEq(::gCaught.len(), 1, "ReachedWaypoint1")
		Tick(3)
	})

	DTest("T-246: " + kind + " ride - a paused ride stays paused after a load", function () {
		local r = Rig(ride)
		Send(r.dir, "TurnOn")
		Property.Set(r.dir, "MovingTerrain", "active", false)
		Load(r)
		Tick(3)
		AssertFalse(Property.Get(r.dir, "MovingTerrain", "active"))
	})
}

local function Held() {
	local n = 0
	foreach (l in Link.GetAll("Contains", ::PlayerID)) n++
	return n
}

DTest("T-245: a director destroyed mid-ride gives the player view back", function () {
	local r = Rig("")
	Send(r.dir, "TurnOn")
	AssertEq(Held(), 1)
	Object.Destroy(r.dir)
	AssertEq(Quest.Get("HIDE_UI_ELEMENTS"), 0)
	AssertEq(World.TraceCalls("Camera", "ForceCameraReturn").len(), 1)
	AssertEq(Held(), 0)
})

DTest("T-245: destroying an idle director leaves the player view alone", function () {
	local r = Rig("")
	Quest.Set("HIDE_UI_ELEMENTS", 7)									// someone else's
	Object.Destroy(r.dir)
	AssertEq(Quest.Get("HIDE_UI_ELEMENTS"), 7)
	AssertEq(World.TraceCalls("Camera", "ForceCameraReturn").len(), 0)
})

DTest("T-245: a CameraDetach sent by the restore itself does not re-attach the camera", function () {
	local r = Rig("")
	Send(r.dir, "TurnOn")
	local camera = ::Camera, attached = 0
	::Camera <- {														// engine may detach synchronously
		function ForceCameraReturn() { World.Send(0, r.dir, "CameraDetach") }
		function StaticAttach(o) { attached++ }
		function DynamicAttach(o) { attached++ }
	}
	try Object.Destroy(r.dir)
	catch (e) { ::Camera <- camera; throw e }
	::Camera <- camera
	AssertEq(attached, 0)
})
