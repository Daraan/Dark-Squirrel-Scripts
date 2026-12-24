// DPrint / [Script]Debug behaviour. Written against the uncached DPrint first, so the
// debug-flag memo (lane/core-followups) must keep every one of these green: base script,
// a copy pass (_script = Cls2), DTrigger's T namespace, two objects of one class, the
// DScript.DPrint delegate, the no-argument DPrint() probe and kDoPrint with Debug off.

dofile("tools/dstest/tests/_params_rig.nut", true)

// DoOn relays through TriggerMessages: the catcher records the relayed TurnOn.
class ProbeTrigger extends DTrigger {
	function DoOn(DN) { ::gCaught.append("TriggerOn"); TriggerMessages(kScriptTurnOn, DN) }
}

class ProbeViaLib extends DBaseTrap {
	function DoOn(DN) { ::gCaught.append("LibRet:" + ::DScript.DPrint("via lib")) }
}

// Monolog lines (editor, mode & kMonolog) go to ::print: record "Stage N" / the text into ::gCaught.
local function Capture(fn) {
	local orig = ::print
	::print <- function (s) {
		s = s.tostring()
		local at = s.find("(DDebug) on ")
		if (at == null) return
		local st = s.find("Stage ")
		::gCaught.append(st != null ? s.slice(st, st + 7) : s.slice(s.find(": ", at) + 2))
	}
	try fn() catch (e) { ::print <- orig; throw e }
	::print <- orig
}

local function Seq(a) {
	local s = ""
	foreach (x in a) s += (s == "" ? "" : ",") + x
	return s
}

DTest("Debug=1 on the base script prints stages 1, 2, 5 before DoOn", function () {
	local trap = PRig("ProbeTrap", "Debug=1")
	::gCaught = []
	Capture(function () { PFire(trap) })
	AssertEq(Seq(::gCaught), "Stage 1,Stage 2,Stage 5,TurnOn")
})

DTest("no Debug: nothing printed, DPrint() is falsy", function () {
	local trap = PRig("ProbeTrap", "")
	::gCaught = []
	Capture(function () { PFire(trap) })
	AssertEq(Seq(::gCaught), "TurnOn")
	AssertFalse(World.GetScript(trap, "ProbeTrap").DPrint(), "no-arg probe with Debug off")
})

DTest("DPrint() returns true when Debug is set", function () {
	local trap = PRig("ProbeTrap", "Debug=1")
	AssertEq(World.GetScript(trap, "ProbeTrap").DPrint(), true)
})

DTest("kDoPrint prints with Debug off, in the requested mode", function () {
	local trap = PRig("ProbeTrap", "")
	local s = World.GetScript(trap, "ProbeTrap")
	local before = World.TraceCalls("DarkUI", "TextMessage").len()
	AssertEq(s.DPrint("forced", kDoPrint, ePrintTo.kUI), true)
	local ui = World.TraceCalls("DarkUI", "TextMessage")
	AssertEq(ui.len(), before + 1)
	AssertTrue(ui.top()[0].find("forced") != null, "message text: " + ui.top()[0])
})

DTest("Copies: only the copy with <Cls>2Debug prints, inside the copy pass", function () {
	local trap = PRig("ProbeTrap", "Copies=2;2Debug=1")
	::gCaught = []
	Capture(function () { PFire(trap); PFire(trap) })
	AssertEq(Seq(::gCaught), "TurnOn,Stage 1,Stage 2,Stage 5,Copy2On,TurnOn,Stage 1,Stage 2,Stage 5,Copy2On")
})

DTest("Copies: base Debug does not leak into the copy pass", function () {
	local trap = PRig("ProbeTrap", "Copies=2;Debug=1")
	::gCaught = []
	Capture(function () { PFire(trap); PFire(trap) })
	AssertEq(Seq(::gCaught), "Stage 1,Stage 2,Stage 5,TurnOn,Copy2On,Stage 1,Stage 2,Stage 5,TurnOn,Copy2On")
})

DTest("DTrigger: <Cls>TDebug prints only the T-namespace stages", function () {
	local trap = PRig("ProbeTrigger", "TDebug=1")
	::gCaught = []
	Capture(function () { PFire(trap); PFire(trap) })
	AssertEq(Seq(::gCaught), "TriggerOn,Stage 5,TurnOn,TriggerOn,Stage 5,TurnOn")
})

DTest("DTrigger: base Debug does not print the T-namespace stage", function () {
	local trap = PRig("ProbeTrigger", "Debug=1")
	::gCaught = []
	Capture(function () { PFire(trap); PFire(trap) })
	AssertEq(Seq(::gCaught), "Stage 1,Stage 2,Stage 5,TriggerOn,TurnOn,Stage 1,Stage 2,Stage 5,TriggerOn,TurnOn")
})

DTest("two objects of one class: the Debug flag stays per object", function () {
	local on  = PRig("ProbeTrap", "Debug=1")
	local off = PRig("ProbeTrap", "")
	::gCaught = []
	Capture(function () { PFire(on); PFire(off); PFire(on); PFire(off) })
	AssertEq(Seq(::gCaught), "Stage 1,Stage 2,Stage 5,TurnOn,TurnOn,Stage 1,Stage 2,Stage 5,TurnOn,TurnOn")
})

DTest("DScript.DPrint delegate uses the calling instance's Debug flag", function () {
	local on  = PRig("ProbeViaLib", "Debug=1")
	local off = PRig("ProbeViaLib", "")
	::gCaught = []
	Capture(function () { PFire(off); PFire(on) })
	AssertEq(Seq(::gCaught), "LibRet:null,Stage 1,Stage 2,Stage 5,via lib,LibRet:true")
})

DTest("Debug survives save/load (instances rebuilt)", function () {
	local trap = PRig("ProbeTrap", "Debug=1")
	World.Reload()
	::gCaught = []
	Capture(function () { PFire(trap) })
	AssertEq(Seq(::gCaught), "Stage 1,Stage 2,Stage 5,TurnOn")
})

// T-142 memo: fails if DPrint goes back to one <Script>Debug lookup per call.
class DebugLookupProbe extends ProbeTrap {
	function DGetParamRaw(par, defaultValue = null, DN = null) {
		if (typeof par == "string" && par.len() > 5 && par.slice(-5) == "Debug") {
			if (!(par in ::gDebugLookups)) ::gDebugLookups[par] <- 0
			::gDebugLookups[par]++
		}
		return base.DGetParamRaw(par, defaultValue, DN)
	}
}

DTest("T-142: one <Script>Debug lookup per effective name, not per message", function () {
	::gDebugLookups <- {}
	local trap = PRig("DebugLookupProbe", "Copies=2;Debug=1")
	Capture(function () { PFire(trap); PFire(trap); PFire(trap) })
	AssertEq(::gDebugLookups.len(), 2, "base and copy name")
	AssertEq(::gDebugLookups["DebugLookupProbeDebug"], 1, "Debug on, memoised")
	AssertEq(::gDebugLookups["DebugLookupProbe2Debug"], 1, "Debug off, memoised")
})

DTest("T-142: a Debug key written into userparams() at run time needs _dDebugFlags = null", function () {
	local trap = PRig("ProbeTrap", "")
	local s = World.GetScript(trap, "ProbeTrap")
	AssertFalse(s.DPrint(), "off, now memoised")
	s.userparams()["ProbeTrapDebug"] <- 1
	AssertFalse(s.DPrint(), "the memo hides the runtime write")
	s._dDebugFlags = null
	AssertEq(s.DPrint(), true, "after the reset the write is seen")
})
