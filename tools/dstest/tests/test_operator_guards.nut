// T-196: bare operator strings and an empty Condition threw inside DCheckString /
// DCheckCondition. `Condition=""` killed every message to the script.

dofile("tools/dstest/tests/_params_rig.nut", true)

// ---------------------------------------------------------------- empty Condition

PBoth("T-196: an empty Condition lets the message through", function (cls) {
	local trap = PRig(cls, "Condition=\"\"")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 1, "bug: index 0 thrown on every message")
})

PBoth("T-196: an empty OnCondition lets the message through", function (cls) {
	local trap = PRig(cls, "OnCondition=")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 1)
})

DTest("T-196: an empty ExclusiveMessage does not block", function () {
	local trap = PRig("DRelayTrap", "ExclusiveMessage=", "TrapSpy")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gSpied.len(), 1, "a later script still sees the message")
})

// ---------------------------------------------------------------- DCheckString

::gIn <- null; ::gArr <- false; ::gOut <- null
class EvalProbe extends DBaseTrap {
	function OnEval() { ::gOut = DCheckString(::gIn, ::gArr) }
}

::OGShow <- function (v) {
	if (typeof v == "array") {
		local s = "["
		foreach (i, x in v) s += (i ? "," : "") + ::OGShow(x)
		return s + "]"
	}
	if (v == null) return "null"
	if (typeof v == "string") return "'" + v + "'"
	return v.tostring()
}

// Evaluates str inside a message handler (some operators read message()); returns the
// shown value or "THROW <error>".
local function Eval(str, arr = false) {
	local o = World.NewObj("Marker")
	World.AddScript(o, "EvalProbe")
	::gIn = str; ::gArr = arr; ::gOut = "<unset>"
	local err = null
	try { World.Send(0, o, "Eval"); World.Pump() } catch (e) err = e
	return err != null ? "THROW " + err : ::OGShow(::gOut)
}

// [input, expected single, expected array] - one row per line of the review's table.
local ROWS = [
	["&",       "'&'",  "['&']"],
	["&%x%",    "0",    "[]"],
	["@",       "'@'",  "['@']"],
	["*",       "'*'",  "['*']"],
	["^",       "'^'",  "['^']"],
	["-",       "'-'",  "['-']"],
	["->",      "'->'", "['->']"],
	["}",       "'}'",  "['}']"],
	["/",       "'/'",  "['/']"],
	["//",      "'//'", "['//']"],
	["$",       "'$'",  "['$']"],
	["#",       "'#'",  "['#']"],
	["#x",      "'#x'", "['#x']"],
	[".",       "'.'",  "['.']"],
	[".x",      "'.x'", "['.x']"],
	["[copy]",  "null", "[null]"],
	["[copy]nothere", "null", "[null]"],
	[">",       "'>'",  "['>']"],
	[">x",      "null", "[null]"],
	// controls: unchanged behaviour
	["5",       "5",    "[5]"],
	["-3",      "-3",   "[-3]"],
	["#12",     "12",   "[12]"],
	["a",       "'a'",  "['a']"],
]

foreach (row in ROWS) {
	local r = row
	DTest("T-196: DCheckString(\"" + r[0] + "\")", function () {
		AssertEq(Eval(r[0]), r[1])
		AssertEq(Eval(r[0], true), r[2])
	})
}

DTest("T-196: /x outside a // chain does not need gSHARED_SET", function () {
	if ("gSHARED_SET" in ::getroottable()) delete ::gSHARED_SET
	AssertEq(Eval("/[me]"), "false", "bug: the index 'gSHARED_SET' does not exist")
})

DTest("T-196: DScript.IsNumber(\"\") is false", function () {
	local r = null
	try r = ::DScript.IsNumber("") catch (e) r = "THROW " + e
	AssertEq(r, false)
})
