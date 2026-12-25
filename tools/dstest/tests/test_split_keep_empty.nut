// DScript.SplitKeepEmpty: split() that keeps empty tokens, for fields addressed by position (T-117, T-104).

local function Same(got, want, msg) {
	AssertEq(got.len(), want.len(), msg + ": token count")
	foreach (i, w in want)
		AssertEq(got[i], w, msg + ": token " + i)
}

DTest("SplitKeepEmpty: one separator keeps leading, interior and trailing empties", function () {
	Same(::DScript.SplitKeepEmpty("a,b,c", ","), ["a", "b", "c"], "plain")
	Same(::DScript.SplitKeepEmpty("a,,b", ","), ["a", "", "b"], "interior")
	Same(::DScript.SplitKeepEmpty(">a>b", ">"), ["", "a", "b"], "leading")
	Same(::DScript.SplitKeepEmpty("a>", ">"), ["a", ""], "trailing")
	Same(::DScript.SplitKeepEmpty(">>", ">"), ["", "", ""], "only separators")
	Same(::DScript.SplitKeepEmpty("abc", ","), ["abc"], "no separator")
	Same(::DScript.SplitKeepEmpty("", ","), [""], "empty string")
})

DTest("SplitKeepEmpty: a separator set splits at each of its characters", function () {
	Same(::DScript.SplitKeepEmpty("a,b\nc", ",\n"), ["a", "b", "c"], "two separators")
	Same(::DScript.SplitKeepEmpty("{x=1}", "{=}"), ["", "x", "1", ""], "leading and trailing")
	Same(::DScript.SplitKeepEmpty("a,\nb", ",\n"), ["a", "", "b"], "adjacent separators")
})

local function Rig() {
	local o = World.NewObj("Marker")
	return World.AddScript(o, "DRelayTrap")
}

local function Vec(got, x, y, z, msg) {
	AssertEq(typeof got, "vector", msg)
	AssertEq(got.x, x, msg + ": x"); AssertEq(got.y, y, msg + ": y"); AssertEq(got.z, z, msg + ": z")
}

DTest("<x,y,z>: an empty component is 0 and stays on its axis (T-104)", function () {
	local s = Rig()
	Vec(s.DCheckString("<1,,3>"), 1.0, 0.0, 3.0, "<1,,3>")
	Vec(s.DCheckString("<,2,3>"), 0.0, 2.0, 3.0, "<,2,3>")
	Vec(s.DCheckString("<,1,2,3>"), 0.0, 1.0, 2.0, "<,1,2,3>: leading empty with three tokens left (the str[1] == ',' re-split)")
	Vec(s.DCheckString("<1,2,>"), 1.0, 2.0, 0.0, "<1,2,> (threw before)")
	Vec(s.DCheckString("<1,2,"), 1.0, 2.0, 0.0, "<1,2,")
	Vec(s.DCheckString("<,,>"), 0.0, 0.0, 0.0, "<,,>")
	Vec(s.DCheckString("<1, ,3"), 1.0, 0.0, 3.0, "blank component")
})

DTest("<x,y,z>: the full forms are unchanged (T-104)", function () {
	local s = Rig()
	Vec(s.DCheckString("<0.5,-0.6,-0.25>"), 0.5, -0.6, -0.25, "closing >")
	Vec(s.DCheckString("<90, 0, 0"), 90.0, 0.0, 0.0, "spaces, no >")
	Vec(s.DCheckString("<1,2>"), 0.0, 0.0, 0.0, "two components: empty vector (T-97)")
})

DTest("{(x,,z) box: an empty field leaves that axis unchecked (T-104; box indexed .x/.y/.z)", function () {
	local s = Rig()
	Object.Teleport(s.self, vector(0, 0, 0), vector())
	local farY = World.NewObj("Marker"), farX = World.NewObj("Marker"), near = World.NewObj("Marker")
	Object.Teleport(farY, vector(1, 100, 1), vector())		// outside on Y only
	Object.Teleport(farX, vector(10, 0, 10), vector())		// outside on X and Z
	Object.Teleport(near, vector(1, 1, 1), vector())
	local set = "+#" + farY + "+#" + farX + "+#" + near
	local full = s.DCheckString("{<(5,5,5):" + set, kReturnArray)
	AssertEq(full.len(), 1, "all three axes checked: only near is inside")
	AssertContains(full, near)
	local inside = s.DCheckString("{<(5,,5):" + set, kReturnArray)
	AssertEq(inside.len(), 2, "y is not checked: farY stays, farX goes")
	AssertContains(inside, farY); AssertContains(inside, near)
	local outside = s.DCheckString("{>(5,,5):" + set, kReturnArray)
	AssertEq(outside.len(), 1, "> keeps what is outside the x/z box")
	AssertContains(outside, farX)
})

DTest("{>(x,y,z) keeps what is outside on any checked axis; {< keeps what is inside on all (T-213)", function () {
	local s = Rig()
	Object.Teleport(s.self, vector(0, 0, 0), vector())
	local zOnly = World.NewObj("Marker"), inBox = World.NewObj("Marker"), allOut = World.NewObj("Marker"), yOnly = World.NewObj("Marker")
	Object.Teleport(zOnly, vector(1, 0, 100), vector())		// outside on z only
	Object.Teleport(inBox, vector(1, 1, 1), vector())
	Object.Teleport(allOut, vector(10, 10, 10), vector())
	Object.Teleport(yOnly, vector(1, 100, 1), vector())		// outside on y only
	local set = "+#" + zOnly + "+#" + inBox + "+#" + allOut + "+#" + yOnly
	local out = s.DCheckString("{>(5,5,5):" + set, kReturnArray)
	AssertEq(out.len(), 3, "everything but the object inside the box")
	AssertContains(out, zOnly); AssertContains(out, allOut); AssertContains(out, yOnly)
	local inside = s.DCheckString("{<(5,5,5):" + set, kReturnArray)
	AssertEq(inside.len(), 1, "< unchanged: inside on every axis")
	AssertContains(inside, inBox)
	local slab = s.DCheckString("{>(5,,5):" + set, kReturnArray)
	AssertEq(slab.len(), 2, "y unchecked counts as inside: yOnly is not outside")
	AssertContains(slab, zOnly); AssertContains(slab, allOut)
	AssertEq(s.DCheckString("{>(0,0,0):" + set, kReturnArray).len(), 4, "no checked axis: no box, nothing dropped")
})
