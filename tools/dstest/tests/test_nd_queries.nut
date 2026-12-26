// Lane ND-Q: NewDark API 12 query upgrades, each run on API 11 (default mock) and API 12 (mock_api12_queries.nut).
dofile("tools/dstest/engine/mock_api12_queries.nut", true)

local function StimFrom(lid) {
	return MakeMsg(sStimMsg, { from = 0, to = 2, message = "DstWaterStimulus", time = 0, flags = 0,
		data = null, data2 = null, data3 = null,
		stimulus = 0, intensity = 1.0, sensor = 0, source = lid })._dFROM
}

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
