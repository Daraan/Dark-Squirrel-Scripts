// T-219: DScript.HasEngine - feature detection for NewDark API 12+ names while DScript targets API 11.
// The default mock is API 11: it has no API 12 members, so every API 12 name must read false.

DTest("T-219: HasEngine finds API 11 names and misses API 12 ones", function () {
	::DScript._EngineHas.clear()
	AssertTrue(::DScript.HasEngine("Object.Position"), "API 11 service method")
	AssertTrue(::DScript.HasEngine("SqRootScript.SetOneShotTimer"), "root script method")
	AssertTrue(::DScript.HasEngine("Quest"), "root name")
	AssertFalse(::DScript.HasEngine("Object.GetAll"), "API 12 method on an API 11 service")
	AssertFalse(::DScript.HasEngine("SqRootScript.SetPeriodicTimer"), "API 12 root script method")
	AssertFalse(::DScript.HasEngine("Listener"), "API 12 service")
	AssertFalse(::DScript.HasEngine("Listener.SubscribeLink"), "method of a missing service")
})

DTest("T-219: HasEngine caches its answer until the cache is cleared", function () {
	::DScript._EngineHas.clear()
	AssertFalse(::DScript.HasEngine("Listener"))
	::DScript._EngineHas["Listener"] <- true	// a cached answer wins over the root table
	AssertTrue(::DScript.HasEngine("Listener"), "cached")
	::DScript._EngineHas.clear()
	AssertFalse(::DScript.HasEngine("Listener"), "re-checked after clear")
})
