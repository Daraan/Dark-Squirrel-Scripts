// T-211: DDirector relays its waypoint messages under _script = "On<msg>", so a T-side
// delay or repeat on such a message (On<msg>TDelay) schedules as "On<msg>T" /
// "On<msg>TDelayed". DTrigger.TOwner did not know these names: the per-frame repeat fell
// through to DObjectPanTo.FrameUpdate (which starts the ride), the timer was ignored, and
// neither relayed.

dofile("tools/dstest/tests/_params_rig.nut", true)

local function SendNoLoop(obj, msg, d = null, d2 = null, d3 = null) {
	World.Send(0, obj, msg, d, d2, d3)
	::DHandler.ClearData("PerFrame_Active")
	World.Pump()
}
local function RunFrame() {
	foreach (d in clone ::DHandler.PerFrame_database) d[1].FrameUpdate(d[2])
	World.Pump()
}

local function Rig(dn) {
	::gCaught = []
	local dir = World.NewObj("Marker")
	local tgt = World.NewObj("Marker")
	World.AddScript(tgt, "TestCatcher")
	World.SetDN(dir, ::format(dn, tgt))
	World.AddScript(dir, "DDirector")
	return { dir = dir, tgt = tgt, s = World.GetScript(dir, "DDirector") }
}

DTest("T-211: per-frame On<msg>TDelay relays to the waypoint's target every frame", function () {
	local r = Rig("OnReachedWaypoint1Target=%d;OnReachedWaypoint1TDelay=1F")
	SendNoLoop(r.dir, "ReachedWaypoint1", 1, 0, r.dir)		// data = waypoint index, data2 = leave
	AssertTrue(r.s.IsDataSet("OnReachedWaypoint1TInfRepeat"), "per-frame T repeat registered")
	RunFrame(); RunFrame()
	AssertEq(::gCaught.len(), 2, "one TurnOn per frame")
	AssertEq(::gCaught[0], "TurnOn")
	AssertFalse(r.s.IsDataSet("Active"), "the ride must not start")
	AssertEq(r.s._script, "DDirector")
	SendNoLoop(r.dir, "ReachedWaypoint1", 1, 1, r.dir)		// the inverse action stops it (T-123)
	AssertFalse(r.s.IsDataSet("OnReachedWaypoint1TInfRepeat"))
	RunFrame()
	AssertEq(::gCaught.len(), 2)
})

DTest("T-211: timer On<msg>TDelay + TRepeat=-1 relays to the ScriptParams target", function () {
	local r = Rig("OnLeavingWaypoint2TDelay=1;OnLeavingWaypoint2TRepeat=-1")
	Link.Create("ScriptParams", r.dir, r.tgt)
	LinkTools.LinkSetData(Link.GetOne("ScriptParams", r.dir), "", "2")	// waypoint index 2, both directions
	World.Send(0, r.dir, "LeavingWaypoint2", 2, 0, r.dir)	// data3 = the waypoint object (the source)
	World.Pump()
	AssertEq(::gCaught.len(), 0, "delayed")
	World.Advance(2.5)
	AssertEq(::gCaught.len(), 2, "relayed at 1 s and 2 s")
	AssertEq(::gCaught[0], "TurnOn")
	AssertEq(r.s._script, "DDirector")
})

DTest("T-211: an undelayed waypoint relay still goes out once and leaves the Design Note as it was", function () {
	local r = Rig("DDirectorTOn=Foo")
	Link.Create("ScriptParams", r.dir, r.tgt)
	LinkTools.LinkSetData(Link.GetOne("ScriptParams", r.dir), "", "+3")	// waypoint 3, arrival only
	World.Send(0, r.dir, "ReachedWaypoint3", 3, 0, r.dir); World.Pump()
	World.Send(0, r.dir, "LeavingWaypoint3", 3, 1, r.dir); World.Pump()	// departure: the + link does not match
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "Foo", "DDirectorTOn is the fallback message")
	local DN = r.s.userparams()
	AssertFalse("OnReachedWaypoint3Target" in DN, "temporary target removed")
	AssertFalse("OnReachedWaypoint3TOn" in DN, "temporary message removed")
	AssertEq(r.s._script, "DDirector")
})
