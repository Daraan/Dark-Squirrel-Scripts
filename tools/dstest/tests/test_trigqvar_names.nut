// T-195: DTrigQVar's name filter was a substring test ("alarm" also reacted to QVar
// "a"), a non-matching base returned before the copy pass (so its copies never ran),
// and a script without Name / TrapQVar threw in OnBeginScript.
// T-204 (user decision: option C): a script or copy without a valid name never fires.

dofile("tools/dstest/tests/_params_rig.nut", true)

// trig(DTrigQVar, DN) -ControlDevice-> TestCatcher
local function Rig(dn) {
	::gCaught = []
	local trig = World.NewObj("Marker")
	local target = World.NewObj("Marker")
	World.SetDN(trig, dn)
	World.AddScript(target, "TestCatcher")
	Link.Create("ControlDevice", trig, target)
	World.AddScript(trig, "DTrigQVar")
	::gCaught = []
	return trig
}

local function Caught() {
	local s = ""
	foreach (i, m in ::gCaught) s += (i ? "," : "") + m
	return s
}

local COPY = "DTrigQVarCopies=2;DTrigQVarCondition=\"_NEW > 0\";DTrigQVar2Condition=\"_NEW > 0\";DTrigQVar2TOn=Copy2On"

DTest("T-195: a copy fires for its own QVar when the base listens to another", function () {
	Quest.Set("t195_alarm", 0); Quest.Set("t195_door", 0)
	Rig("DTrigQVarName=t195_alarm;DTrigQVar2Name=t195_door;" + COPY)
	Quest.Set("t195_door", 1)
	World.Pump()
	AssertEq(Caught(), "Copy2On", "bug: the base returned before the copy pass")
})

DTest("T-195: base 'alarm' does not fire for QVar 'a'", function () {
	Quest.Set("t195_alarm2", 0); Quest.Set("a", 0)
	Rig("DTrigQVarName=t195_alarm2;DTrigQVar2Name=a;" + COPY)
	Quest.Set("a", 1)
	World.Pump()
	AssertEq(Caught(), "Copy2On", "bug: substring match - the base fired too")
})

DTest("T-195: copy 'a' does not fire for QVar 'alarm'", function () {
	Quest.Set("alarm", 0); Quest.Set("a", 0)
	Rig("DTrigQVarName=alarm;DTrigQVar2Name=a;" + COPY)
	Quest.Set("alarm", 1)
	World.Pump()
	AssertEq(Caught(), "TurnOn")
})

DTest("T-195: names are matched case-insensitively", function () {
	Quest.Set("t195_case", 0)
	Rig("DTrigQVarName=T195_Case;DTrigQVarCondition=\"_NEW > 0\"")
	Quest.Set("t195_case", 1)
	World.Pump()
	AssertEq(Caught(), "TurnOn")
})

DTest("T-195: no Name and no TrapQVar does not throw", function () {
	local err = null
	try Rig("DTrigQVarCondition=\"_NEW > 0\"") catch (e) err = e
	AssertEq(err, null)
})

DTest("T-204: a copy without a Name of its own never fires", function () {
	Quest.Set("t204_alarm", 0); Quest.Set("t204_door", 0)
	Rig("DTrigQVarCopies=3;DTrigQVarName=t204_alarm;DTrigQVarCondition=\"_NEW > 0\""
		+ ";DTrigQVar2Condition=\"_NEW > 0\";DTrigQVar2TOn=Copy2On"
		+ ";DTrigQVar3Name=t204_door;DTrigQVar3Condition=\"_NEW > 0\";DTrigQVar3TOn=Copy3On")
	Quest.Set("t204_door", 1)
	World.Pump()
	AssertEq(Caught(), "Copy3On", "bug: copy 2 (no Name) reacted to copy 3's QVar")
	::gCaught = []
	Quest.Set("t204_alarm", 1)
	World.Pump()
	AssertEq(Caught(), "TurnOn", "bug: copy 2 (no Name) reacted to the base's QVar")
})

DTest("T-204: a base without a Name never fires through a copy's QVar", function () {
	Quest.Set("t204_door2", 0)
	Rig("DTrigQVarCopies=2;DTrigQVarCondition=\"_NEW > 0\";DTrigQVar2Name=t204_door2;DTrigQVar2Condition=\"_NEW > 0\";DTrigQVar2TOn=Copy2On")
	::gCaught = []
	Quest.Set("t204_door2", 1)
	World.Pump()
	AssertEq(Caught(), "Copy2On", "bug: the base (no Name) reacted to copy 2's QVar")
})

DTest("T-195: a base without Condition does not stop its copies (review F-2)", function () {
	Quest.Set("t195_nocond", 0)
	Rig("DTrigQVarCopies=2;DTrigQVarName=t195_nocond;DTrigQVar2Name=t195_nocond;DTrigQVar2Condition=\"_NEW > 0\";DTrigQVar2TOn=Copy2On")
	Quest.Set("t195_nocond", 1)
	World.Pump()
	AssertEq(Caught(), "Copy2On", "bug: the missing Condition returned before the copy pass")
})

DTest("T-195: a number-only name is watched as that QVar (review F-6)", function () {
	Quest.Set("5", 0)
	Rig("DTrigQVarName=5;DTrigQVarCondition=\"_NEW > 0\"")
	Quest.Set("5", 1)
	World.Pump()
	AssertEq(Caught(), "TurnOn")
})

DTest("T-196: an empty Condition does not stop the copies", function () {
	Quest.Set("t196_empty", 0)
	local err = null
	try {
		Rig("DTrigQVarCopies=2;DTrigQVarName=t196_empty;DTrigQVarCondition=\"\";DTrigQVar2Name=t196_empty;DTrigQVar2Condition=\"_NEW > 0\";DTrigQVar2TOn=Copy2On")
		Quest.Set("t196_empty", 1)
		World.Pump()
	} catch (e) err = e
	AssertEq(err, null)
	AssertEq(Caught(), "Copy2On")
})
