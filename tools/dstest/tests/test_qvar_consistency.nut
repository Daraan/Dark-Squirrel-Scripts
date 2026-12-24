// Lane J - QVar consistency: T-182, T-183, T-184, T-187 (A + C), T-192, T-200.
// Author decision 2026-12-24 for T-187:
//  A: `$name` and bare names in `_..._` read the engine QVar first, then DScript.GetQVar
//     (handler slot, SharedBinTable, bin tables).
//  C: no second copy. A number written onto an existing engine integer QVar stays in the
//     engine, a float rounded (half away from zero) with a WARNING; anything else is
//     refused with an ERROR. A write to the engine QVar deletes a stale handler slot.

dofile("tools/dstest/tests/_params_rig.nut", true)

::gIn <- null; ::gArr <- false; ::gOut <- null; ::gFn <- null
class QEvalProbe extends DBaseTrap {
	function OnEval() { ::gOut = DCheckString(::gIn, ::gArr) }
	function OnRun()  { ::gOut = ::gFn() }
	function OnDel()  { ::gOut = ::DScript.DeleteQVar(null) }	// a direct call from a handler, no frame in between
}

::QShow <- function (v) {
	if (typeof v == "array") {
		local s = "["
		foreach (i, x in v) s += (i ? "," : "") + ::QShow(x)
		return s + "]"
	}
	if (v == null) return "null"
	if (typeof v == "string") return "'" + v + "'"
	if (typeof v == "table" || typeof v == "vector" || typeof v == "blob") return typeof v
	return v.tostring()
}

local function Probe() {
	local o = World.NewObj("Marker")
	World.AddScript(o, "QEvalProbe")
	return o
}

// DCheckString(str) inside a message handler; the shown value or "THROW <error>".
local function Eval(str, arr = false) {
	local o = Probe()
	::gIn = str; ::gArr = arr; ::gOut = "<unset>"
	local err = null
	try { World.Send(0, o, "Eval"); World.Pump() } catch (e) err = e
	return err != null ? "THROW " + err : ::QShow(::gOut)
}

// Runs fn inside a message handler (bare DPrint in DScript functions needs an instance).
local function Run(fn) {
	local o = Probe()
	::gFn = fn; ::gOut = "<unset>"
	World.Send(0, o, "Run"); World.Pump()
	return ::gOut
}

// Collects every printed line while fn runs.
local function Prints(fn) {
	local out = []
	local orig = ::print
	::print <- function (s) { out.append(s.tostring()) }
	try fn() catch (e) { ::print <- orig; throw e }
	::print <- orig
	local r = ""
	foreach (x in out) r += x + "\n"
	return r
}

// A table standing in for an engine service instance: overrides first, the rest from orig.
::QWrap <- function (orig, overrides) {
	return overrides.setdelegate({ _get = function (k) { local f = orig[k]; return typeof f == "function" ? f.bindenv(orig) : f } })
}

// ---------------------------------------------------------------- T-183

DTest("T-183: $name falling through to a named bin table keeps the first character", function () {
	Probe()
	::Quest.BinSetTable("j183tbl", {foo = 7, oo = 99})
	AssertEq(Eval("$foo.j183tbl"), "7", "bug: looked up 'oo' and returned 99")
})

DTest("T-183: the not-found warning names the whole QVar", function () {
	Probe()
	local p = Prints(function () { Eval("$j183nope") })
	AssertTrue(p.find("WARNING j183nope was not found") != null, p)
})

// ---------------------------------------------------------------- T-182

DTest("T-182: a float written with Type=1 to a new name is stored, no throw", function () {
	local trap = PRig("DTrapSetQVar", "Name=j182f;Type=1;Operation=2.5")
	PFire(trap, "TurnOn")
	AssertEq(::QShow(Run(@() ::DScript.GetQVar("j182f"))), "2.5", "bug: bare kMonolog threw, nothing stored")
	AssertEq(::DScript._GetQVarType("j182f"), eDQVarType.kScalarCampaign)
})

// ---------------------------------------------------------------- T-187 A

DTest("T-187 A: $name reads a float QVar in the handler slot", function () {
	Run(@() ::DScript.SetQVar("j187f", 2.5))
	AssertEq(::DScript._GetQVarType("j187f"), eDQVarType.kScalarMission)
	AssertEq(Eval("$j187f"), "2.5")
})

DTest("T-187 A: $name reads a string QVar", function () {
	Run(@() ::DScript.SetQVar("j187s", "hello"))
	AssertEq(Eval("$j187s"), "'hello'")
})

DTest("T-187 A: $name reads a scalar campaign QVar", function () {
	Run(@() ::DScript.SetQVar("j187c", 1.5, eDQVarType.kScalarCampaign))
	AssertEq(Eval("$j187c"), "1.5")
})

DTest("T-187 A: a bare name in _..._ reads a float QVar", function () {
	Run(@() ::DScript.SetQVar("j187e", 2.5))
	AssertEq(Eval("_j187e_"), "2.5", "bug: unresolved names became the string 'j187e'")
	AssertEq(Eval("_j187e * 2_"), "5")
})

DTest("T-187 A: an unknown bare name in _..._ is still its own string", function () {
	Probe()
	AssertEq(Eval("_j187unknown_"), "'j187unknown'")
})

DTest("T-187 A: with both copies (old save) every reader sees the engine value", function () {
	Probe()
	::Quest.Set("j187b", 5)
	::DHandler.SetData("qvar_j187b", 5.5)
	AssertEq(Eval("$j187b"), "5")
	AssertEq(Eval("_j187b_"), "5")
	AssertEq(::QShow(Run(@() ::DScript.GetQVar("j187b"))), "5", "bug: GetQVar read the stale slot first")
})

DTest("T-187 A: $name is unchanged for engine QVars, config vars and MissionConstants", function () {
	Probe()
	::Quest.Set("j187i", 3)
	AssertEq(Eval("$j187i"), "3")
	getconsttable().MissionConstants.j187mc <- 11
	AssertEq(Eval("$j187mc"), "11")
	delete getconsttable().MissionConstants.j187mc
})

// ---------------------------------------------------------------- T-187 C

DTest("T-187 C: a float onto an engine integer QVar stays in the engine, rounded, with a WARNING", function () {
	::Quest.Set("qmix", 5)
	local trap = PRig("DTrapSetQVar", "Name=qmix;Operation=VAL + 0.5")
	local p = Prints(function () { PFire(trap, "TurnOn") })
	AssertEq(::Quest.Get("qmix"), 6, "5.5 rounds half away from zero")
	AssertEq(typeof ::Quest.Get("qmix"), "integer")
	AssertFalse(::DHandler.IsDataSet("qvar_qmix"), "bug: a second copy in the handler slot")
	AssertEq(Eval("$qmix"), "6")
	AssertTrue(p.find("WARNING") != null && p.find("qmix") != null, p)
	AssertEq(p.find("SERIOUS"), null, p)
})

DTest("T-187 C: rounding is half away from zero", function () {
	local vals = [[2.5, 3], [-2.5, -3], [-0.4, 0], [2.4, 2], [-1.6, -2]]
	foreach (v in vals) {
		::Quest.Set("jround", 0)
		Run(@() ::DScript.SetQVar("jround", v[0]))
		AssertEq(::Quest.Get("jround"), v[1], "" + v[0])
	}
})

DTest("T-187 C: an explicit non-integer Type does not fork an engine integer QVar", function () {
	foreach (t in [eDQVarType.kScalarMission, eDQVarType.kScalarCampaign, eQuestDataType.kQuestDataMission]) {
		::Quest.Set("jexp", 1)
		Run(@() ::DScript.SetQVar("jexp", 4.2, t))
		AssertEq(::Quest.Get("jexp"), 4, "type " + t)
		AssertFalse(::DHandler.IsDataSet("qvar_jexp"), "type " + t)
		local shared = ::Quest.BinExists(kSharedBinTable) ? ::Quest.BinGetTable(kSharedBinTable) : {}
		AssertFalse("jexp" in shared, "type " + t)
	}
})

DTest("T-187 C: VAL with an explicit scalar Type reads the engine QVar it then writes", function () {
	foreach (t in [-1, -2]) {
		::Quest.Set("jvalt", 5)
		local trap = PRig("DTrapSetQVar", "Name=jvalt;Type=" + t + ";Operation=VAL + 1")
		PFire(trap, "TurnOn")
		AssertEq(::Quest.Get("jvalt"), 6, "Type=" + t + ": bug: VAL read the empty tier and fell back to InitValue 0")
	}
})

DTest("T-187 C: an explicit table Type on an engine QVar name keeps the old path", function () {
	::Quest.Set("jtblx", 5)
	Run(@() ::DScript.SetQVar("jtblx", 3, eDQVarType.kNonScalarCampaign, "key"))
	AssertEq(::Quest.Get("jtblx"), 5, "the engine QVar is not touched")
	AssertEq(::Quest.BinGetTable("jtblx").key, 3)
})

DTest("T-187 C: DTrigQVar sees the rounded write, and nothing for a refused one", function () {
	::gCaught = []
	::Quest.Set("jtrig", 0)
	local trig = World.NewObj("Marker")
	local target = World.NewObj("Marker")
	World.SetDN(trig, "DTrigQVarName=jtrig;DTrigQVarCondition=\"_NEW == 2\";DTrigQVarAllowRepeats=1")
	World.AddScript(target, "TestCatcher")
	Link.Create("ControlDevice", trig, target)
	World.AddScript(trig, "DTrigQVar")
	::gCaught = []
	Run(@() ::DScript.SetQVar("jtrig", 1.6))
	World.Pump()
	AssertEq(::QShow(::gCaught), "['TurnOn']", "1.6 arrives as 2")
	::gCaught = []
	Run(@() ::DScript.SetQVar("jtrig", "abc"))
	World.Pump()
	AssertEq(::gCaught.len(), 0, "a refused write sends nothing")
})

DTest("T-187 C: a string onto an engine integer QVar is refused with an ERROR", function () {
	::Quest.Set("jstr", 7)
	local p = Prints(function () { Run(@() ::DScript.SetQVar("jstr", "abc")) })
	AssertEq(::Quest.Get("jstr"), 7)
	AssertFalse(::DHandler.IsDataSet("qvar_jstr"))
	AssertTrue(p.find("ERROR") != null && p.find("jstr") != null, p)
})

DTest("T-187 C: a vector or table onto an engine integer QVar is refused", function () {
	::Quest.Set("jvec", 7)
	Run(@() ::DScript.SetQVar("jvec", ::vector(1, 2, 3)))
	Run(@() ::DScript.SetQVar("jvec", {a = 1}))
	AssertEq(::Quest.Get("jvec"), 7)
	AssertFalse(::DHandler.IsDataSet("qvar_jvec"))
	AssertFalse(::Quest.BinExists("jvec"))
})

DTest("T-187 C: an engine write deletes a stale handler slot (old save)", function () {
	Probe()
	::Quest.Set("jstale", 5)
	::DHandler.SetData("qvar_jstale", 5.5)
	Run(@() ::DScript.SetQVar("jstale", 9))
	AssertEq(::Quest.Get("jstale"), 9)
	AssertFalse(::DHandler.IsDataSet("qvar_jstale"))
})

DTest("T-187 C: a float QVar that is not in the engine keeps its float", function () {
	Run(@() ::DScript.SetQVar("jfl", 1.25))
	Run(@() ::DScript.SetQVar("jfl", 2.75))
	AssertFalse(::Quest.Exists("jfl"))
	AssertEq(::QShow(Run(@() ::DScript.GetQVar("jfl"))), "2.75")
})

// ---------------------------------------------------------------- T-184

DTest("T-184: >path>file with one $ is replaced by the difficulty", function () {
	Probe()
	::Quest.Set("difficulty", 2)
	local got = null
	local orig = ::Data
	::Data <- ::QWrap(orig, { GetString = function (file, key, def = "", path = "") { got = path + "/" + file + ":" + key; return "ok" } })
	local r = null
	try r = Eval(">strings>lvl$.str>key")
	catch (e) { ::Data <- orig; throw e }
	::Data <- orig
	AssertEq(r, "'ok'", "bug: index '2' thrown")
	AssertEq(got, "strings/lvl2.str:key")
})

DTest("T-184: >path>$qvar$file and file$qvar$ forms", function () {
	Probe()
	::Quest.Set("j184", 4)
	local got = []
	local orig = ::Data
	::Data <- ::QWrap(orig, { GetString = function (file, key, def = "", path = "") { got.append(file); return "ok" } })
	local r1 = null, r2 = null, r3 = null
	try { r1 = Eval(">strings>$j184$x.str>key"); r2 = Eval(">strings>x$j184$.str>key"); r3 = Eval(">strings>a$j184$b.str>key") }
	catch (e) { ::Data <- orig; throw e }
	::Data <- orig
	AssertEq(r1 + r2 + r3, "'ok''ok''ok'")
	AssertEq(::QShow(got), "['4x.str','x4.str','a4b.str']")
})

// ---------------------------------------------------------------- T-192

DTest("T-192: DeleteQVar with kNonScalarCampaign deletes the bin table", function () {
	Run(@() ::DScript.SetQVar("jtbl", {a = 1}, eDQVarType.kNonScalarCampaign))
	AssertTrue(::Quest.BinExists("jtbl"))
	Run(@() ::DScript.DeleteQVar("jtbl", eDQVarType.kNonScalarCampaign))
	AssertFalse(::Quest.BinExists("jtbl"))
})

DTest("T-192: deleting a kNonScalarMission table removes its name from MissBinTables", function () {
	Run(@() ::DScript.SetQVar("jmt", {a = 1}, eDQVarType.kNonScalarMission))
	AssertTrue(::Quest.BinGetTable("MissBinTables").names.find("jmt") != null)
	Run(@() ::DScript.DeleteQVar("jmt"))
	AssertFalse(::Quest.BinExists("jmt"))
	AssertEq(::Quest.BinGetTable("MissBinTables").names.find("jmt"), null)
})

// ---------------------------------------------------------------- T-200

DTest("T-200: the first scalar-campaign write does not read a missing SharedBinTable", function () {
	Probe()
	if (::Quest.BinExists(kSharedBinTable)) ::Quest.BinDelete(kSharedBinTable)
	local orig = ::Quest
	// Stand-in for an engine that throws on a missing bin name (unknown; the mock returns null).
	::Quest <- ::QWrap(orig, { BinGetTable = function (n) { if (!orig.BinExists(n)) throw "no bin " + n; return orig.BinGetTable(n) } })
	local err = null
	try Run(@() ::DScript.SetQVar("j200", 1.5, eDQVarType.kScalarCampaign))
	catch (e) err = e
	::Quest <- orig
	AssertEq(err, null)
	AssertEq(::QShow(::Quest.BinGetTable(kSharedBinTable).j200), "1.5")
})

// ---------------------------------------------------------------- lane J review

// review F-1: one DTrigQVar per case; `pre` prepares the QVar before the trigger subscribes.
local function TrigCount(trigType, pre, write) {
	::gCaught = []
	local trig = World.NewObj("Marker")
	local target = World.NewObj("Marker")
	World.SetDN(trig, "DTrigQVarName=jf1;DTrigQVarCondition=\"_NEW > 0\";DTrigQVarAllowRepeats=1"
		+ (trigType == null ? "" : ";DTrigQVarType=" + trigType))
	World.AddScript(target, "TestCatcher")
	Link.Create("ControlDevice", trig, target)
	if (::Quest.Exists("jf1")) ::Quest.Delete("jf1")
	if (::DHandler.IsDataSet("qvar_jf1")) ::DHandler.ClearData("qvar_jf1")
	pre()
	World.AddScript(trig, "DTrigQVar")
	World.Pump()
	::gCaught = []
	Run(write)
	World.Pump()
	local n = ::gCaught.len()
	World.DestroyObj(trig)
	return n
}

DTest("review F-1: a DTrigQVar hears every write exactly once, whatever its Type", function () {
	Probe()
	AssertEq(TrigCount(-1, @() ::Quest.Set("jf1", 1), @() ::DScript.SetQVar("jf1", 5, -1)), 1, "Type=-1, write redirected to the engine")
	AssertEq(TrigCount(-1, @() null, @() ::DScript.SetQVar("jf1", 5.5, -1)), 1, "Type=-1, slot write")
	AssertEq(TrigCount(null, @() ::Quest.Set("jf1", 1), @() ::DScript.SetQVar("jf1", 5)), 1, "default Type, engine write")
	AssertEq(TrigCount(null, @() ::DScript.SetQVar("jf1", 2.5), @() ::DScript.SetQVar("jf1", 5.5)), 1, "default Type, slot write")
	AssertEq(TrigCount(null, @() null, @() ::DScript.SetQVar("jf1", 5)), 1, "default Type, new engine QVar")
})

DTest("review F-2: $name before the handler exists still reads MissionConstants", function () {
	Probe()
	getconsttable().MissionConstants.jf2 <- "fromconst"
	local h = ::DHandler
	::DHandler <- null
	local r = null
	try r = Eval("$jf2") catch (e) r = "THROW " + e
	::DHandler <- h
	delete getconsttable().MissionConstants.jf2
	AssertEq(r, "'fromconst'", "bug: the root-table guard is always true, IsDataSet on null threw")
})

DTest("review F-2: an engine write before the handler exists does not throw", function () {
	Probe()
	::Quest.Set("jf2b", 1)
	local h = ::DHandler
	::DHandler <- null
	local err = null
	try ::DScript.SetQVar("jf2b", 3) catch (e) err = e
	::DHandler <- h
	AssertEq(err, null)
	AssertEq(::Quest.Get("jf2b"), 3)
})

DTest("review F-3: NaN, infinity and out-of-range floats onto an engine QVar are refused", function () {
	foreach (v in [::sqrt(-1), 1e30, -1e30, 2147483648.0, -2147483649.0]) {
		::Quest.Set("jf3", 7)
		local p = Prints(function () { Run(@() ::DScript.SetQVar("jf3", v)) })
		AssertEq(::Quest.Get("jf3"), 7, "" + v)
		AssertTrue(p.find("ERROR") != null, "" + v + ": " + p)
	}
	::Quest.Set("jf3", 7)
	Run(@() ::DScript.SetQVar("jf3", 2000000000.0))	// Squirrel floats are 32 bit: 2147483647.0 is 2^31 and refused
	AssertEq(::Quest.Get("jf3"), 2000000000, "large values inside the range still fit")
})

DTest("review F-4 (T-205): DeleteQVar without a name, called straight from a handler, prints instead of throwing", function () {
	local o = Probe()
	::gOut = "<unset>"
	local err = null
	local p = Prints(function () { try { World.Send(0, o, "Del"); World.Pump() } catch (e) err = e })
	AssertEq(err, null)
	AssertEq(::gOut, null)
	AssertTrue(p.find("No QVar name given") != null, p)
})

DTest("review F-7: $name resolves a string QVar again; _name_ returns it raw", function () {
	Probe()
	::Quest.Set("jf7target", 9)
	Run(@() ::DScript.SetQVar("jf7", "$jf7target"))
	AssertEq(Eval("$jf7"), "9", "the string value goes through DCheckString, like the \xA7 lookup")
	AssertEq(Eval("_jf7_"), "'$jf7target'", "an expression operand is the raw value")
})

DTest("T-187 C (author 2026-12-24): true/false onto an engine integer QVar are stored as 1/0", function () {
	::Quest.Set("jbool", 7)
	local p = Prints(function () { Run(@() ::DScript.SetQVar("jbool", true)) })
	AssertEq(::Quest.Get("jbool"), 1)
	AssertEq(typeof ::Quest.Get("jbool"), "integer")
	AssertEq(p.find("ERROR"), null, p)
	Run(@() ::DScript.SetQVar("jbool", false))
	AssertEq(::Quest.Get("jbool"), 0)
	AssertFalse(::DHandler.IsDataSet("qvar_jbool"), "no second copy")
	local trap = PRig("DTrapSetQVar", "Name=jbool;Operation=VAL < 3")	// a comparison result is a bool
	PFire(trap, "TurnOn")
	AssertEq(::Quest.Get("jbool"), 1)
})

DTest("T-187 C: a bool for a name that is not an engine QVar keeps the old tier", function () {
	Run(@() ::DScript.SetQVar("jbool2", true))
	AssertFalse(::Quest.Exists("jbool2"))
	AssertEq(::QShow(Run(@() ::DScript.GetQVar("jbool2"))), "true")
})

local function Count(hay, needle) {
	local n = 0, i = hay.find(needle)
	while (i != null) { n++; i = hay.find(needle, i + needle.len()) }
	return n
}

DTest("T-187 C (user 2026-12-24): a bool onto an engine QVar prints one INFO line per write", function () {
	::Quest.Set("jbinfo", 7)
	local p = Prints(function () { Run(@() ::DScript.SetQVar("jbinfo", true)) })
	AssertEq(Count(p, "INFO: QVar 'jbinfo': bool true stored as 1 (engine QVars hold integers)."), 1, p)
	AssertEq(p.find("WARNING"), null, p)
	p = Prints(function () { Run(@() ::DScript.SetQVar("jbinfo", false)) })
	AssertEq(Count(p, "INFO: QVar 'jbinfo': bool false stored as 0"), 1, p)
	p = Prints(function () { Eval("$jbinfo"); Eval("_jbinfo_"); Run(@() ::DScript.GetQVar("jbinfo")) })
	AssertEq(p.find("INFO"), null, "reads print nothing: " + p)
})
