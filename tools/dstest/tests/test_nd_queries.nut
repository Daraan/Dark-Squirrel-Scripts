// Lane ND-Q: NewDark API 12 query upgrades, each run on API 11 (default mock) and API 12 (mock_api12_queries.nut).
dofile("tools/dstest/engine/mock_api12_queries.nut", true)

local function StimMsg(lid) {
	return MakeMsg(sStimMsg, { from = 0, to = 2, message = "DstWaterStimulus", time = 0, flags = 0,
		data = null, data2 = null, data3 = null,
		stimulus = 0, intensity = 1.0, sensor = 0, source = lid })
}
local function StimFrom(lid) { return StimMsg(lid)._dFROM }

DTest("T-234: DSpy shows the stim source link's source on API 11 and API 12", function () {
	local src = World.NewObj("Marker"), stim = World.NewArchetype("DstWater")
	local lid = Link.Create("DstStimSource", src, stim)
	local spy = World.AddScript(World.NewObj("Marker"), "DSpy")
	local function Shown() {
		World.msgStack.push(StimMsg(lid))	// InterpretConstants reads message()
		try { local s = spy.InterpretConstants("source", lid); World.msgStack.pop(); return s }
		catch (e) { World.msgStack.pop(); throw e }
	}
	local api11 = Shown()
	AssertTrue(api11.find(src + "\t") == 0, "API 11 shows the source object: " + api11)
	AssertEq(World.TraceCalls("SqRootScript", "LinkSource").len(), 0)
	AssertEq(WithApi12Queries(Shown), api11, "API 12: same line")
	AssertEq(World.TraceCalls("SqRootScript", "LinkSource").len(), 1, "API 12 path calls LinkSource")
})

DTest("T-225/T-242: the ~MetaProp walk returns each object once, first-seen order (contract for a native GetAll)", function () {
	// IsLoot-style diamond: metaproperty M on archetype A and directly on o2 (archetype A).
	local m = World.NewArchetype("DstM"), a = World.NewArchetype("DstA")
	Object.AddMetaProperty(a, m)
	local o1 = World.NewObj(a), o2 = World.NewObj(a), o3 = World.NewObj("Marker")
	Object.AddMetaProperty(o2, m)
	Object.AddMetaProperty(o3, m)
	local all = []
	DScript.GetAllDescendants(m, all)
	AssertEq(all.len(), 3, "o1, o2 via DstA, then o3 directly: o2 once (T-242)")
	AssertEq(all.filter(@(i, id) id == o2).len(), 1)
	AssertEq(all[1], o2, "o2 keeps its first-seen place")
	AssertEq(all.filter(@(i, id) id < 0).len(), 0, "no abstract ids, not DstM itself")
	AssertEq(World.AddScript(World.NewObj("Marker"), "DRelayTrap").DCheckString("@DstM"), all.top(),
		"a single-object @ returns the walk's last element")
	local direct = []
	DScript.GetAllDescendants(m, direct, false)
	AssertEq(direct.len(), 2, "* : only o2 and o3 carry DstM directly")
})

DTest("T-234: stim _dFROM is the source link's source on API 11 and API 12", function () {
	local src = World.NewObj("Marker"), stim = World.NewArchetype("DstWater")
	local lid = Link.Create("DstStimSource", src, stim)
	AssertEq(StimFrom(lid), src, "API 11: sLink(source).source")
	AssertEq(World.TraceCalls("SqRootScript", "LinkSource").len(), 0, "API 11 has no LinkSource")
	AssertEq(WithApi12Queries(@() StimFrom(lid)), src, "API 12: same object")
	AssertEq(World.TraceCalls("SqRootScript", "LinkSource").len(), 1, "API 12 path calls LinkSource")
	AssertEq(StimFrom(lid), src, "API 11 again after restore")
	AssertEq(World.TraceCalls("SqRootScript", "LinkSource").len(), 1, "restored: LinkSource not called")
})
