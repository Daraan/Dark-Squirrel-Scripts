// T-215: DDirector relays a waypoint message under _script = "On<msg>" in one direction:
// ReachedWaypoint<n> and Canceled as On, LeavingWaypoint<n> and ReachedEndpoint (data2 = TRUE)
// as Off. The message sent is On<msg>T<OnOff> > DDirectorT<OnOff> > Turn<OnOff>; it injected
// only ...TOn, which an Off relay never reads. The editor warns about the other direction's key.

dofile("tools/dstest/tests/_params_rig.nut", true)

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

local function Leave(r, i) { World.Send(0, r.dir, "LeavingWaypoint" + i, i, 1, r.dir); World.Pump() }	// as DDirector sends it
local function Reach(r, i) { World.Send(0, r.dir, "ReachedWaypoint" + i, i, 0, r.dir); World.Pump() }

// Runs fn; returns the monolog lines (::print, editor only) that contain needle. The mock's
// DarkUI.TextMessage also prints, as "[UI] ...": those are skipped.
local function Monolog(needle, fn) {
	local out = [], orig = ::print
	::print <- function (s) { s = s.tostring(); if (s.find(needle) != null && s.find("[UI]") != 0) out.append(s) }
	try fn() catch (e) { ::print <- orig; throw e }
	::print <- orig
	return out
}

DTest("T-215: leaving relays OnLeavingWaypoint2TOff, else DDirectorTOff, else TurnOff", function () {
	local r = Rig("OnLeavingWaypoint2Target=%d;OnLeavingWaypoint2TOff=Foo;DDirectorTOff=Bar")
	Leave(r, 2)
	AssertEq(::gCaught.len(), 1); AssertEq(::gCaught[0], "Foo")
	r = Rig("OnLeavingWaypoint2Target=%d;DDirectorTOff=Bar")
	Leave(r, 2)
	AssertEq(::gCaught.len(), 1); AssertEq(::gCaught[0], "Bar", "was: TurnOff, DDirectorTOff never read")
	AssertFalse("OnLeavingWaypoint2TOff" in r.s.userparams(), "temporary message removed")
	r = Rig("OnLeavingWaypoint2Target=%d")
	Leave(r, 2)
	AssertEq(::gCaught.len(), 1); AssertEq(::gCaught[0], "TurnOff")
	AssertEq(r.s._script, "DDirector")
})

DTest("T-215: arrival relays OnReachedWaypoint2TOn, else DDirectorTOn, else TurnOn", function () {
	local r = Rig("OnReachedWaypoint2Target=%d;OnReachedWaypoint2TOn=Foo;DDirectorTOn=Bar")
	Reach(r, 2)
	AssertEq(::gCaught.len(), 1); AssertEq(::gCaught[0], "Foo")
	r = Rig("OnReachedWaypoint2Target=%d;DDirectorTOn=Bar")
	Reach(r, 2)
	AssertEq(::gCaught.len(), 1); AssertEq(::gCaught[0], "Bar")
	r = Rig("OnReachedWaypoint2Target=%d")
	Reach(r, 2)
	AssertEq(::gCaught.len(), 1); AssertEq(::gCaught[0], "TurnOn")
})

DTest("T-215: DDirectorTOn does not change a leaving relay", function () {
	local r = Rig("OnLeavingWaypoint2Target=%d;DDirectorTOn=Activate")
	Leave(r, 2)
	AssertEq(::gCaught.len(), 1); AssertEq(::gCaught[0], "TurnOff")
})

DTest("T-215: OnLeavingWaypoint3TOn alone is ignored on leaving; the editor warns once at load", function () {
	local r = null
	local lines = Monolog("WARNING", function () {
		r = Rig("OnLeavingWaypoint3Target=%d;OnLeavingWaypoint3TOn=X;OnReachedWaypoint3TOn=Y;OnCanceledTOff=Z;OnReachedEndpointTOn=Q;OnReachedWaypoint4TOff=W;OnReachedEndpointTOff=V;DDirectorCopies=2")
		Leave(r, 3)
		Reach(r, 3)
	})
	AssertEq(::gCaught.len(), 1); AssertEq(::gCaught[0], "TurnOff")	// arrival has no target: OnLeavingWaypoint3Target only
	local n = 0
	foreach (l in lines) if (l.find("OnLeavingWaypoint3TOn is ignored - OnLeavingWaypoint3 relays as Off; use OnLeavingWaypoint3TOff") != null) n++
	AssertEq(n, 1, "once, not per copy and not per message: " + lines.len())
	n = 0
	foreach (l in lines) if (l.find("OnCanceledTOff is ignored - OnCanceled relays as On; use OnCanceledTOn") != null) n++
	AssertEq(n, 1, "Canceled relays as On")
	n = 0
	foreach (l in lines) if (l.find("OnReachedEndpointTOn is ignored - OnReachedEndpoint relays as Off; use OnReachedEndpointTOff") != null) n++
	AssertEq(n, 1, "ReachedEndpoint relays as Off, unlike the other OnReached... names")
	n = 0
	foreach (l in lines) if (l.find("OnReachedWaypoint4TOff is ignored - OnReachedWaypoint4 relays as On; use OnReachedWaypoint4TOn") != null) n++
	AssertEq(n, 1)
	AssertEq(lines.len(), 4, "the right-direction keys do not warn")
})

DTest("T-215: Canceled relays as On: OnCanceledTOn", function () {
	local r = Rig("OnCanceledTarget=%d;OnCanceledTOn=Foo;OnCanceledTOff=Bar")
	World.Send(0, r.dir, "Canceled", 4, null, r.dir); World.Pump()	// as DoOff sends it: data2 = null
	AssertEq(::gCaught.len(), 1); AssertEq(::gCaught[0], "Foo")
})

DTest("T-215: no warning outside the editor", function () {
	World.editor = false
	local lines = null
	try lines = Monolog("WARNING", function () { Rig("OnLeavingWaypoint3TOn=X") })
	catch (e) { World.editor = true; throw e }
	World.editor = true
	AssertEq(lines.len(), 0)
})

DTest("T-215: a delayed (TDelay) leaving relay reads the same key", function () {
	local r = Rig("OnLeavingWaypoint2Target=%d;OnLeavingWaypoint2TDelay=1;DDirectorTOff=Bar")
	Leave(r, 2)
	AssertEq(::gCaught.len(), 0, "delayed")
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1); AssertEq(::gCaught[0], "Bar")
	r = Rig("OnLeavingWaypoint2Target=%d;OnLeavingWaypoint2TDelay=1;OnLeavingWaypoint2TOff=Foo;DDirectorTOff=Bar")
	Leave(r, 2)
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1); AssertEq(::gCaught[0], "Foo")
	AssertEq(r.s._script, "DDirector")
})
