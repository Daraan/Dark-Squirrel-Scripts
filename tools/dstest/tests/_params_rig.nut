// Shared rig for the universal-parameter tests (test_dscript_params*.nut and
// known_bugs/). Not a test file itself: the runner only globs test_*.nut.
// Load with: dofile("tools/dstest/tests/_params_rig.nut", true)
//
// Every parameter test runs twice: against DRelayTrap (observed via a
// ControlDevice-linked catcher) and against ProbeTrap, a bare DBaseTrap
// subclass whose DoOn/DoOff record what the relay would have sent.

::gCaught <- []      // actions that reached the outside world, in order
::gSpied  <- []      // messages seen by TrapSpy (a later script on the trap object)

class TestCatcher extends SqRootScript {
	function OnMessage() {
		local m = message()
		if (m.message == "BeginScript" || m.message == "EndScript") return
		::gCaught.append(m.message)
	}
}

class TrapSpy extends SqRootScript {
	function OnMessage() {
		local m = message()
		if (m.message == "BeginScript" || m.message == "EndScript") return
		::gSpied.append(m.message)
	}
}

// Records "TurnOn"/"TurnOff" for the base pass and "Copy<n>On"/"Copy<n>Off" for
// a Copies pass -- the same strings the relay rigs configure as <cls><n>TOn/TOff.
class ProbeTrap extends DBaseTrap {
	function _Tag(side) {
		local cname = GetClassName()
		return _script == cname ? "Turn" + side : "Copy" + _script.slice(cname.len()) + side
	}
	function DoOn(DN)  { ::gCaught.append(_Tag("On")) }
	function DoOff(DN) { ::gCaught.append(_Tag("Off")) }
}

// "Count=1;Delay=2" -> "<cls>Count=1;<cls>Delay=2"
::PDN <- function (cls, params) {
	local out = ""
	foreach (p in ::split(params, ";"))
		out += (out == "" ? "" : ";") + cls + p
	return out
}

// trap(cls, DN) -ControlDevice-> TestCatcher; optional extra script on the trap
::PRig <- function (cls, params, extraScript = null) {
	::gCaught = []
	::gSpied = []
	local trap = World.NewObj("Marker")
	local target = World.NewObj("Marker")
	if (params != "") World.SetDN(trap, ::PDN(cls, params))
	World.AddScript(trap, cls)
	if (extraScript != null) World.AddScript(trap, extraScript)
	World.AddScript(target, "TestCatcher")
	Link.Create("ControlDevice", trap, target)
	return trap
}

::PFire <- function (trap, msg = "TurnOn") {
	World.Send(0, trap, msg)
	World.Pump()
}

// save/load during play: game mode, so the constructor keeps persisted data
::PGameReload <- function () {
	World.editor = false
	World.Reload()
}

::PData <- function (trap, cls, key) {
	return World.GetScript(trap, cls).GetData(cls + key)
}

::PIsData <- function (trap, cls, key) {
	return World.GetScript(trap, cls).IsDataSet(cls + key)
}

::PCLASSES <- ["DRelayTrap", "ProbeTrap"]

local function MkTest(cls, body) { return function () { body(cls) } }

// register body(cls) once per class under test
::PBoth <- function (name, body) {
	foreach (cls in ::PCLASSES) DTest(cls + ": " + name, MkTest(cls, body))
}
