// T-186: OnDPingBack's '\' reply ("answer with this object set") walked the reply
// string's characters - it passed the leading '\' on and no kReturnArray - and
// appended their character codes to ::gSHARED_SET. Outside a // chain there is no
// ::gSHARED_SET at all.

::gIn <- null; ::gOut <- null
class ChainProbe extends DBaseTrap {
	function OnEval() { ::gOut = DCheckString(::gIn, true) }
}

local function Join(ar) {
	local s = ""
	foreach (i, x in ar) s += (i ? "," : "") + x
	return s
}

// asker -(//<replier>)-> replier with OnDPingBack=<reply>; returns the chain's result set.
local function Chain(reply) {
	local asker = World.NewObj("Marker")
	local replier = World.NewObj("Marker")
	World.SetDN(replier, "OnDPingBack=" + reply)
	World.AddScript(replier, "DRelayTrap")
	World.AddScript(asker, "ChainProbe")
	::gIn = "//" + replier; ::gOut = null
	World.Send(0, asker, "Eval")
	World.Pump()
	return [replier, Join(::gOut)]
}

DTest("T-186: '\\[me]' reply adds the replier's id to the chain", function () {
	local r = Chain("\\[me]")
	AssertEq(r[1], r[0].tostring(), "bug: character codes 92,91,109,101,93")
})

DTest("T-186: '\\' reply with an object set adds the set", function () {
	local other = World.NewObj("Marker")
	local r = Chain("\\" + other)
	AssertEq(r[1], other.tostring())
})

DTest("T-186: a lone '\\' adds nothing", function () {
	Chain("\\")
	AssertEq(::gOut.len(), 0, "no \"\" entry (Join hides it)")
})

DTest("T-186: a '\\' reply outside a // chain does not throw", function () {
	if ("gSHARED_SET" in ::getroottable()) delete ::gSHARED_SET
	local replier = World.NewObj("Marker")
	World.SetDN(replier, "OnDPingBack=\\[me]")
	World.AddScript(replier, "DRelayTrap")
	local err = null
	try { World.Send(0, replier, "DPingBack"); World.Pump() } catch (e) err = e
	AssertEq(err, null, "bug: the index 'gSHARED_SET' does not exist")
})

DTest("T-186: OnDPingBack=[null] keeps the replier out of the chain", function () {
	local r = Chain("[null]")
	AssertEq(r[1], "", "bug: Reply(FALSE) is 0, and 0 != false - the replier was added anyway")
})

DTest("T-186: a plain DScript replier is added once", function () {
	local asker = World.NewObj("Marker")
	local replier = World.NewObj("Marker")
	World.AddScript(replier, "DRelayTrap")
	World.AddScript(asker, "ChainProbe")
	::gIn = "//" + replier
	World.Send(0, asker, "Eval")
	World.Pump()
	AssertEq(Join(::gOut), replier.tostring())
})

// Relies on SendMessage returning null when no script replies (author's comment at the
// '/' operator; the engine docs do not say). Needs DromEd.
DTest("T-186: an object without scripts stays in the chain", function () {
	local asker = World.NewObj("Marker")
	local plain = World.NewObj("Marker")
	World.AddScript(asker, "ChainProbe")
	::gIn = "//" + plain
	World.Send(0, asker, "Eval")
	World.Pump()
	AssertEq(Join(::gOut), plain.tostring())
})
