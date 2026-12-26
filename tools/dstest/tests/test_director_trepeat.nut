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
	local out = "", at
	while ((at = dn.find("%d")) != null){ out += dn.slice(0, at) + tgt; dn = dn.slice(at + 2) }	// every %d is the target
	World.SetDN(dir, out + dn)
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
	AssertFalse(r.s.IsDataSet("Waypoint"), "the ride must not start")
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
	World.Send(0, r.dir, "LeavingWaypoint2", 2, 1, r.dir)	// as DDirector sends it: data2 = TRUE (leave = Off), data3 = the waypoint
	World.Pump()
	AssertEq(::gCaught.len(), 0, "delayed")
	World.Advance(2.5)
	AssertEq(::gCaught.len(), 2, "relayed at 1 s and 2 s")
	AssertEq(::gCaught[0], "TurnOff", "leaving is the Off action")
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

// ---- review of de92033

class OnHit extends DTrigger {
	function DoOn(DN) { TriggerMessages(1, DN) }
}

local function OnHitRig(withDirector) {
	::gCaught = []
	local obj = World.NewObj("Marker"), tgt = World.NewObj("Marker")
	World.AddScript(tgt, "TestCatcher")
	Link.Create("ControlDevice", obj, tgt)
	World.SetDN(obj, "OnHitOn=Go;OnHitTDelay=1;OnHitTOn=Bar")
	if (withDirector) World.AddScript(obj, "DDirector")
	World.AddScript(obj, "OnHit")
	World.Send(0, obj, "Go"); World.Pump()
	World.Advance(1.5)
}

DTest("T-211 review: another script's On... T timer is not claimed by DDirector", function () {
	OnHitRig(false)
	AssertEq(::gCaught.len(), 1, "control: OnHit alone")
	OnHitRig(true)
	AssertEq(::gCaught.len(), 1, "with a DDirector on the same object")
	AssertEq(::gCaught[0], "Bar")
})

DTest("T-211 review: a delayed Canceled relay keeps its waypoint index", function () {
	local r = Rig("OnCanceledTDelay=1")
	Link.Create("ScriptParams", r.dir, r.tgt)
	LinkTools.LinkSetData(Link.GetOne("ScriptParams", r.dir), "", "4")
	World.Send(0, r.dir, "Canceled", 4, null, r.dir); World.Pump()	// as DoOff sends it: data = the active index
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1, "was: no digits in the name, index lost")
})

DTest("T-211 review: a delayed relay with a two-digit waypoint index", function () {
	local r = Rig("OnReachedWaypoint12TDelay=1")
	Link.Create("ScriptParams", r.dir, r.tgt)
	LinkTools.LinkSetData(Link.GetOne("ScriptParams", r.dir), "", "12")
	World.Send(0, r.dir, "ReachedWaypoint12", 12, 0, r.dir); World.Pump()
	r.s.ClearData("OnReachedWaypoint12Idx")							// the name's number alone must give 12, not 2
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
})

DTest("T-211 review: a user's own On<msg>TOn is used and kept", function () {
	local r = Rig("OnReachedWaypoint5Target=%d;OnReachedWaypoint5TOn=Foo;OnReachedWaypoint5TDelay=1")
	World.Send(0, r.dir, "ReachedWaypoint5", 5, 0, r.dir); World.Pump()
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "Foo")
	AssertEq(r.s.userparams()["OnReachedWaypoint5TOn"], "Foo", "still in the Design Note")
})

DTest("T-211 review: a per-frame waypoint repeat is re-registered after a load", function () {
	local r = Rig("OnReachedWaypoint1Target=%d;OnReachedWaypoint1TDelay=1F")
	SendNoLoop(r.dir, "ReachedWaypoint1", 1, 0, r.dir)
	RunFrame()
	AssertEq(::gCaught.len(), 1)
	::DHandler.SetData("PerFrame_Active", 1)		// as in a real save: the loop flag is set (see test_trigger_copy_timer.nut)
	World.editor = false
	World.Reload()								// no Pump: the posted DoUpdates loop would storm
	::DHandler.ClearData("PerFrame_Active")
	World.Pump()
	RunFrame(); RunFrame()
	AssertEq(::gCaught.len(), 3, "was: lost after the load, and the stale TInfRepeat blocked re-arming")
	AssertEq(World.GetScript(r.dir, "DDirector")._script, "DDirector")
})

DTest("T-211 review: StopWaypointRepeats (the ride's DoOff) ends per-frame and timer waypoint repeats", function () {
	local r = Rig("OnReachedWaypoint1Target=%d;OnReachedWaypoint1TDelay=1F;OnLeavingWaypoint1Target=%d;OnLeavingWaypoint1TDelay=1;OnLeavingWaypoint1TRepeat=-1")
	SendNoLoop(r.dir, "ReachedWaypoint1", 1, 0, r.dir)
	SendNoLoop(r.dir, "LeavingWaypoint1", 1, 1, r.dir)
	AssertTrue(r.s.IsDataSet("OnReachedWaypoint1TInfRepeat") && r.s.IsDataSet("OnLeavingWaypoint1TInfRepeat"))
	r.s.StopWaypointRepeats()
	AssertFalse(r.s.IsDataSet("OnReachedWaypoint1TInfRepeat"))
	AssertFalse(r.s.IsDataSet("OnLeavingWaypoint1TInfRepeat"))
	AssertFalse(r.s.IsDataSet("OnLeavingWaypoint1Idx"), "stored index cleared")
	::gCaught = []
	RunFrame(); World.Advance(3.0)
	AssertEq(::gCaught.len(), 0, "nothing relays any more")
	AssertEq(r.s._script, "DDirector")
})
