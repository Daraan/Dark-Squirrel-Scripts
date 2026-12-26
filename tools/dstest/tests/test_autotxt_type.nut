// T-255: DAutoTxtRepl.DoOn assigned `type` without `local`, overwriting Squirrel's root type().
// The constructor runs DoOn in the editor, so placing the script was enough.

local function CheckRootType(scenario) {
	local rootType = ::type
	local err = null
	try {
		scenario()
		AssertEq(typeof ::type, "function", "root type() overwritten")
	}
	catch (e)
		err = e
	::type = rootType			// do not poison the later tests
	if (err != null) throw err
}

DTest("T-255: DAutoTxtRepl leaves the root type() alone (detection mode)", function () {
	CheckRootType(function () {
		World.AddScript(World.NewObj("Marker"), "DAutoTxtRepl")		// no ModelName: returns early
	})
})

DTest("T-255: DAutoTxtRepl manual mode still reads the type it was given", function () {
	CheckRootType(function () {
		::gDTexTable["DstestTex"] <- ["fam\\dstest"]
		local obj = World.NewObj("Marker")
		World.SetDN(obj, "DAutoTxtReplType=DstestTex")
		World.AddScript(obj, "DAutoTxtRepl")
		AssertEq(Property.Get(obj, "OTxtRepr0"), "fam\\dstest")
	})
})
