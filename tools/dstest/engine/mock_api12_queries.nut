// API 12 (T2 v1.28 / SS2 v2.49) mock members for lane ND-Q (T-234). The default mock stays API 11;
// a test loads this file with dofile and runs its API 12 half inside WithApi12Queries.

::SqRootScriptApi12 <- class extends ::SqRootScript {
	function LinkSource(lid) {
		::World.Trace("SqRootScript", "LinkSource", [lid])
		local rec = ::World.LinkRec(lid)
		if (rec == null) return 0
		return (lid < 0) ? rec.to : rec.from
	}
}

// Runs fn with the API 12 classes in the root table and a cleared HasEngine cache; restores both.
::WithApi12Queries <- function (fn) {
	local saved = ::SqRootScript
	::SqRootScript = ::SqRootScriptApi12
	::DScript._EngineHas.clear()
	local result = null, err = null
	try result = fn()
	catch (e) err = e
	::SqRootScript = saved
	::DScript._EngineHas.clear()
	if (err != null) throw err
	return result
}
