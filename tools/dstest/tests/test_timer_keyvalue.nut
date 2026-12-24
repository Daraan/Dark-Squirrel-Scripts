// T-197: DGetTimerData(data, true) split on kTimerKeyValue = "+=", which split()
// takes as one literal substring (T-94), so "a=1+b=2" came back as one token.

local function Join(ar) {
	local s = ""
	foreach (i, x in ar) s += (i ? "|" : "") + x
	return s
}

DTest("T-197: DGetTimerData key=value mode splits on + and =", function () {
	local o = World.NewObj("Marker")
	World.AddScript(o, "DRelayTrap")
	local s = World.GetScript(o, "DRelayTrap")
	AssertEq(Join(s.DGetTimerData("a=1+b=2", true)), "a|1|b|2", "bug: one token")
	AssertEq(Join(s.DGetTimerData("1+2+3")), "1|2|3", "plain mode unchanged")
})
