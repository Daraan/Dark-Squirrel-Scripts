// The `_` operator / DScript.CheckAndCompileExpression - Core review 2026-12-24,
// T-180, T-181, T-185, T-188 (and harness gap H-1: Squirrel 3.2's array.apply passes the
// index as a second argument, so the old tokenizer could not even run here).

local function Rig(dn = "", name = "") {
	local o = World.NewObj("Marker", name)
	World.SetDN(o, dn)
	return { obj = o, s = World.AddScript(o, "DRelayTrap") }
}

local function Expr(s, str) { return ::DScript.CheckAndCompileExpression(s, str) }

DTest("T-180: a _ parameter value is compiled, not a wrong-arity throw", function () {
	Quest.Set("dstest_qa", 5)
	local r = Rig("DRelayTrapA=\"_1+1\";DRelayTrapB=\"__$dstest_qa_+1\";DRelayTrapC=\"_$dstest_qa_ > 3\"")
	AssertEq(r.s.DGetParam("DRelayTrapA"), 2)
	AssertEq(r.s.DGetParam("DRelayTrapB"), 6, "leading __ = operator + operand opener")
	AssertEq(r.s.DGetParam("DRelayTrapC"), true, "the operator _ also opens an operand")
})

DTest("T-180: the manual's examples evaluate", function () {
	Quest.Set("dstest_q1", 3); Quest.Set("dstest_q2", 4)
	local r = Rig("DRelayTrapA=\"_(_$dstest_q1_) * (_$dstest_q2_)\";DRelayTrapB=\"_(_[random]4,4_)+(_[random]1,1_)\"")
	AssertEq(r.s.DGetParam("DRelayTrapA"), 12)
	AssertEq(r.s.DGetParam("DRelayTrapB"), 5)
	AssertEq(Expr(r.s, "_(_$dstest_q1_) >= 2?(_[me]_) : (_[player]_)"), r.obj)
	AssertEq(Expr(r.s, "_(_$dstest_q1_) >= 2_"), true, "DTrigQVar doc form, trailing _ is a wrapper")
	// CHANGES_AND_VERIFICATION 12.1 recipes: a _( … )_ wrapper in the middle
	local VAL = 10
	AssertEq(::DScript.CheckAndCompileExpression(r.s, "VAL + _(_[random]2,2_)_"), 12)
	AssertEq(Expr(r.s, "_(_[random]3,3_) > 2_"), true)
	AssertEq(Expr(r.s, "(_$dstest_q1_)_ * 2"), 6)
	AssertEq(Expr(r.s, "(_$dstest_q1_)_*2"), 6, "a )_ wrapper never opens an operand")
	AssertEq(Expr(r.s, "_(_$dstest_q1_)_+1"), 4)
})

DTest("T-181: \\xA7 operand", function () {
	::Quest.BinSetTable("SharedBinTable", { dstest_sect = 7 })
	AssertEq(Expr(Rig().s, "_\xA7dstest_sect_ + 1"), 8)
})

DTest("T-188: DScript.CompileExpressions with the DScript table as this (File&Blob)", function () {
	AssertEq(::DScript.CompileExpressions("1+1"), 2, "fresh store")
	::DScript._tempstore.rawset("dstest_junk", 1)
	AssertEq(::DScript.CompileExpressions("1+1"), 2, "store with a leftover: the clear needs no self")
})

DTest("T-181: an operand followed by an operator character", function () {
	Quest.Set("dstest_qa", 5)
	local s = Rig().s
	AssertEq(Expr(s, "_$dstest_qa_+1"), 6)
	AssertEq(Expr(s, "_$dstest_qa_*2"), 10)
	AssertEq(Expr(s, "_$dstest_qa_>3"), true)
	AssertEq(Expr(s, "_$dstest_qa_/2"), 2)
	AssertEq(Expr(s, "2*_$dstest_qa_"), 10)
	AssertEq(Expr(s, "_1 < 2"), true, "a leading _ before a non-operator is only the marker")
})

DTest("T-181: [|set|] operand followed by .len()", function () {
	local arch = World.NewArchetype("DstExprArch")
	World.NewObj(arch); World.NewObj(arch); World.NewObj(arch)
	local s = Rig().s
	AssertEq(Expr(s, "_[|@DstExprArch|]_.len()"), 3)
	AssertEq(Expr(s, "_(_[|@DstExprArch|]_).len() > 0_"), true, "CHANGES_AND_VERIFICATION 1.x recipe")
})

DTest("T-181: underscores in identifiers, strings and QVar names are kept", function () {
	Quest.Set("goal_state_0", 3)
	local s = Rig().s
	local probe_under_score = 4		// read from the frame above CheckAndCompileExpression: call it directly
	AssertEq(::DScript.CheckAndCompileExpression(s, "probe_under_score + 1"), 5)
	AssertEq(Expr(s, "\"a_b\""), "a_b")
	AssertEq(Expr(s, "goal_state_0 + 1"), 4)
	AssertEq(Expr(s, "_$goal_state_0_ + 1"), 4, "underscores inside an operand")
})

DTest("T-181: non-string input", function () {
	AssertEq(Expr(Rig().s, 5), 5)
	local trap = World.NewObj("Marker")
	World.SetDN(trap, "DTrapSetQVarName=dstest_int;DTrapSetQVarOperation=7")
	World.AddScript(trap, "DTrapSetQVar")
	World.Send(0, trap, "TurnOn")
	AssertEq(Quest.Get("dstest_int"), 7)
})

DTest("T-185: QVAR() reads a quest variable", function () {
	Quest.Set("dstest_qv", 2); Quest.Set("goal_state_0", 3)
	local s = Rig().s
	AssertEq(Expr(s, "QVAR(\"dstest_qv\") * 2"), 4)
	AssertEq(Expr(s, "QVAR(\"goal_state_0\") * 2"), 6)
})

DTest("T-181: plain Squirrel without a closing _ passes through untouched", function () {
	local s = Rig().s
	AssertEq(Expr(s, "-3 + 1"), -2)
	AssertEq(Expr(s, "[1,2].len()"), 2)
	AssertEq(Expr(s, "{a_b = 1}.a_b"), 1, "underscore before a letter")
	AssertEq(Expr(s, "\"x_\" + \"_y\""), "x__y", "_ before a quote is not an opener")
	// Known limit: a name ending in _ directly before an operator character (x_<3, {a=x_}) opens
	// an operand. Strings are skipped (F-G3 test below).
})

DTest("T-188: the _tempstore clear removes every user variable", function () {
	local ts = ::DScript._tempstore
	for (local i = 0; i < 12; i++) ts.rawset("dstest_v" + i, i)
	Expr(Rig().s, "1")
	foreach (k, v in ts) AssertEq(k, "THIS", "left behind: " + k)
})

DTest("T-188: [|set|] reference slots do not accumulate", function () {
	World.NewObj(World.NewArchetype("DstExprRef"))
	local s = Rig().s
	for (local i = 0; i < 5; i++) AssertEq(Expr(s, "_[|@DstExprRef|]_.len()"), 1)
	foreach (k, v in ::DScript._tempstore) AssertFalse(::startswith(k, "_Ref"), "left behind: " + k)
})

// ---- review of 28783ae (F-G1 .. F-G4)

DTest("F-G2: a non-opening _ next to a parenthesis is a wrapper: (_5_), _(_NEW_) > 3", function () {
	local s = Rig().s
	AssertEq(Expr(s, "(_5_)"), 5)
	local NEW = 5
	AssertEq(::DScript.CheckAndCompileExpression(s, "_(_NEW_) > 3"), true)
})

DTest("F-G3: string literals are left alone", function () {
	local s = Rig().s
	AssertEq(Expr(s, "\"a_(b\""), "a_(b")
	AssertEq(Expr(s, "\"x_<y\" + \"_$z_\""), "x_<y_$z_", "no operand opens inside a string")
	AssertEq(Expr(s, "\"q\\\"_(\" + \"z\""), "q\"_(z", "an escaped quote does not end the literal")
	Quest.Set("dstest_qs", 2)
	AssertEq(Expr(s, "\"n=\" + _$dstest_qs_"), "n=2", "an operand after a string still opens")
})

DTest("F-G4: a throwing expression frees its [|set|] slots and the depth", function () {
	World.NewObj(World.NewArchetype("DstExprThrow"))
	local s = Rig().s
	// A throw crossing a native call reaches the VM error handler even when caught; the default
	// handler prints "AN ERROR HAS OCCURRED", which the runner counts as a failure (see test_trigger_throw.nut).
	local threw = false
	seterrorhandler(function (e) {})
	try { Expr(s, "_[|@DstExprThrow|]_.len() + nothere.foo") } catch (e) { threw = true }
	seterrorhandler(function (e) { print("\nAN ERROR HAS OCCURRED [" + e + "]\n") })
	AssertTrue(threw)
	foreach (k, v in ::DScript._tempstore) AssertFalse(::startswith(k, "_Ref"), "left behind: " + k)
	AssertEq(::DScript._exprDepth, 0)
})

DTest("T-201 (F-G1): a nested evaluation on another object keeps the outer expression intact", function () {
	local arch = World.NewArchetype("DstExprNest")
	World.NewObj(arch); World.NewObj(arch)
	local a = Rig()
	::gExprB <- Rig("DRelayTrapX=\"_[|@DstExprNest|]_.len()\"").s
	AssertEq(Expr(a.s, "::gExprB.DGetParam(\"DRelayTrapX\")*10 + _[|@DstExprNest|]_.len()"), 22, "outer slot survives")
	AssertEq(Expr(a.s, "(a <- 7, ::gExprB.DGetParam(\"DRelayTrapX\"), a)"), 7, "outer variable survives")
	AssertEq(Expr(a.s, "(::gExprB.DGetParam(\"DRelayTrapX\"), self)"), a.obj, "THIS restored")
	AssertEq(::DScript._exprDepth, 0)
	foreach (k, v in ::DScript._tempstore) AssertFalse(::startswith(k, "_Ref"), "left behind: " + k)
})

DTest("T-202: [|set|] outside an expression returns the set, no slot left behind", function () {
	local arch = World.NewArchetype("DstExprPlain")
	local o1 = World.NewObj(arch), o2 = World.NewObj(arch)
	local r = Rig("DRelayTrapX=\"[|@DstExprPlain|]\"")
	local all = r.s.DCheckString(r.s.DGetParamRaw("DRelayTrapX"), true)
	AssertEq(typeof all, "array")
	AssertEq(all.len(), 2)
	AssertTrue(all.find(o1) != null && all.find(o2) != null)
	AssertTrue(r.s.DGetParam("DRelayTrapX") == o1 || r.s.DGetParam("DRelayTrapX") == o2, "single value: one of the set")
	foreach (k, v in ::DScript._tempstore) AssertFalse(::startswith(k, "_Ref"), "left behind: " + k)
	// the scanner still gets a slot, also through [copy]
	AssertEq(Expr(r.s, "_[|@DstExprPlain|]_.len()"), 2)
	AssertEq(Expr(r.s, "_[copy]DRelayTrapX_.len()"), 2, "[copy] of a [|set|] inside an expression")
	foreach (k, v in ::DScript._tempstore) AssertFalse(::startswith(k, "_Ref"), "left behind: " + k)
})

DTest("T-202 review: a set operator inside an expression gets the [|set|] itself, not a slot name", function () {
	local arch = World.NewArchetype("DstExprCons")
	local o1 = World.NewObj(arch), o2 = World.NewObj(arch)
	local r = Rig()
	local one = Expr(r.s, "_+[|@DstExprCons|]+[me]_")		// was: 'expected array' throw in +; a set operand reads as one object
	AssertTrue([o1, o2, r.obj].find(one) != null, "got " + one)
	foreach (k, v in ::DScript._tempstore) AssertFalse(::startswith(k, "_Ref"), "left behind: " + k)
})

DTest("T-203: Operation=0 resets the QVar (the manual's corrected example)", function () {
	Quest.Set("dstest_reset", 5)
	local t = World.NewObj("Marker")
	World.SetDN(t, "DTrapSetQVarName=dstest_reset;DTrapSetQVarOperation=0")
	World.AddScript(t, "DTrapSetQVar")
	World.Send(0, t, "TurnOn")
	AssertEq(Quest.Get("dstest_reset"), 0, "integer 0 is an Operation, not a missing one")
})
