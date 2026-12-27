// T-271: the deditor announce ran before _script was set and without kDoPrint, so it never printed.

local function Announcements(deditor) {
	local count = [0], ui = [0], orig = ::print, engine = ::Engine
	::Engine <- { ConfigIsDefined = @(name) deditor && name == "deditor",
				GetCanvasSize = @(w, h) engine.GetCanvasSize(w, h) }		// the in-game log overlay asks too
	::print <- function (s) { if (s.tostring().find("DEditorScripts(DDebug)") == 0) count[0]++; if (s.tostring().find("[UI] ") == 0) ui[0]++ }
	try World.AddScript(World.NewObj("Marker"), "DEditorScripts")
	catch (e) { ::print <- orig; ::Engine <- engine; throw e }
	::print <- orig
	::Engine <- engine
	AssertEq(ui[0], 0)								// monolog only, not on screen
	return count[0]
}

DTest("T-271: an editor script announces itself once when deditor is set", function () {
	AssertEq(Announcements(true), 1)
})

DTest("T-271: no announce without deditor", function () {
	AssertEq(Announcements(false), 0)
})
