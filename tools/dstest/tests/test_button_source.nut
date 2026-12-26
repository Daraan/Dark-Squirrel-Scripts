// T-248: a DStdButton press bypasses DBaseFunction, so SourceObj was null or left over from
// the last message - [source], [culprit] and ToQVar named the wrong object.

local function Button() {
	local button = World.NewObj("Button")
	World.SetDN(button, "DStdButtonToQVar=dstest_presser")
	World.AddScript(button, "DStdButton")
	World.Send(World.NewObj("Marker"), button, "Poke")		// leaves a stale sender behind
	World.Pump()
	return button
}

DTest("T-248: a frob records the frobber as source", function () {
	local button = Button()
	World.SendSpecial("FrobWorldEnd", 0, button, {
		SrcObjId = 0, DstObjId = button, Frobber = ::PlayerID,
		SrcLoc = eFrobLoc.kFrobLocNone, DstLoc = eFrobLoc.kFrobLocWorld,
		Sec = 0.1, Abort = false })
	World.Pump()
	AssertEq(Quest.Get("dstest_presser"), ::PlayerID)
})

DTest("T-248: a collision press records the colliding object as source", function () {
	local button = Button()
	local arrow = World.NewObj("Arrow")
	World.SendSpecial("PhysCollision", 0, button, { Submod = 4, collType = 2, collObj = arrow })
	World.Pump()
	AssertEq(Quest.Get("dstest_presser"), arrow)
})
