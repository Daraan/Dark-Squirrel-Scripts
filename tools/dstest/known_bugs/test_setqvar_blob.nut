// KNOWN BUG T-124: DScript.SetQVar's `case eDQVarType.kCampaignBlob` has no `break`.
// It falls into `default: return ::Quest.Set(...)`, so the blob is also written as a
// plain QVar (type -5) and DScript.Quest.QuestChange is never called - DTrigQVar
// watchers never see the change. Kept out of the green suite; run with
//   bash tools/dstest/run_tests.sh known_bugs/test_setqvar_blob.nut

class T124Watcher {
	calls = null
	constructor() { calls = [] }
	function CheckQuest(name, newval, oldval) { calls.append(name) }
}

// Any DScript object brings the DScriptHandler marker, and so ::DHandler, to life.
function T124Boot() { World.AddScript(World.NewObj("Marker"), "DRelayTrap") }

DTest("T-124: SetQVar with kCampaignBlob notifies QVar watchers", function () {
	T124Boot()
	local w = T124Watcher()
	::DScript.Quest.Triggers[w] <- null          // null = watch all names ("*")
	try {
		local b = blob(4)
		::DScript.SetQVar("dstest_blob", b, -5)  // -5 = eDQVarType.kCampaignBlob
		AssertEq(w.calls.len(), 1, "QuestChange must reach the watcher")
	} catch (e) {
		delete ::DScript.Quest.Triggers[w]
		throw e
	}
	delete ::DScript.Quest.Triggers[w]
})

DTest("T-124: SetQVar with kCampaignBlob stores only the bin, not a plain QVar", function () {
	T124Boot()
	::DScript.SetQVar("dstest_blob2", blob(4), -5)
	AssertTrue(::Quest.BinExists("dstest_blob2"), "blob stored via BinSet")
	AssertFalse(::Quest.Exists("dstest_blob2"), "fall-through must not also Quest.Set it")
})
