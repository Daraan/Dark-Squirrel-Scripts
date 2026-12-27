// T-264: with a missing log file DrawHUD called len() on a null stream every frame and threw.

DTest("T-264: the in-game log draws nothing when its file did not open", function () {
	local log = ::cDIngameLogOverlay()			// no monolog.txt in the repo root
	log.DrawHUD()
	log.DrawTOverlay()
	AssertEq(log.LastString, null)
})

DTest("T-264: the in-game log still draws an opened file", function () {
	local log = ::cDIngameLogOverlay()
	log.Logfile = ::dfile("CLAUDE.md")
	log.DrawHUD()
	AssertTrue(log.LastString.find("LOG OUTPUT:") == 0)
})
