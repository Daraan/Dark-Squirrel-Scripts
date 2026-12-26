// T-216: the CONTAINED() expression helper called Container.isHeld; the engine method is IsHeld.

DTest("T-216: CONTAINED(containee, container) and the default container in an expression", function () {
	local s = World.AddScript(World.NewObj("Marker"), "DRelayTrap")
	local box = World.NewObj("Marker"), other = World.NewObj("Marker")
	local item = World.NewObj("Marker"), loose = World.NewObj("Marker")
	Container.Add(item, box)
	local function Expr(str) { return ::DScript.CheckAndCompileExpression(s, str) }
	AssertEq(Expr("CONTAINED(" + item + ", " + box + ")"), true, "held by the container")
	AssertEq(Expr("CONTAINED(" + loose + ", " + box + ")"), false, "not held")
	AssertEq(Expr("CONTAINED(" + item + ", " + other + ")"), false, "held by another container")
	AssertEq(Expr("CONTAINED(" + item + ")"), true, "default container = any")
	AssertEq(Expr("CONTAINED(" + loose + ")"), false, "default container, held by nobody")
	// the Design Note form the DromEd recipe uses
	local trap = World.NewObj("Marker")
	World.SetDN(trap, "DRelayTrapA=\"_CONTAINED(" + item + "," + box + ")\"")
	AssertEq(World.AddScript(trap, "DRelayTrap").DGetParam("DRelayTrapA"), true)
})
