// T-193: FailChance=N failed N+1 of 101 draws (RandInt(0,100) includes 0), so 1 %
// behaved as ~2 %. The negative form had the same bias. A stub RandInt walks every
// value of its range once, so the count is exact.

dofile("tools/dstest/tests/_params_rig.nut", true)

::gDraw <- 0
::gRange <- ""

// Fires `n` TurnOns with a RandInt that returns lo, lo+1, ... in turn; returns
// "<lo>..<hi> <relays>".
local function Run(cls, chance, n) {
	local trap = PRig(cls, "FailChance=" + chance)
	local real = ::Data
	::gDraw = 0
	::Data <- { RandInt = function (lo, hi) { ::gRange = lo + ".." + hi; return lo + (::gDraw++ % (hi - lo + 1)) } }
	local err = null
	try { for (local i = 0; i < n; i++) PFire(trap, "TurnOn") } catch (e) err = e
	::Data <- real
	if (err != null) throw err
	return ::gRange + " " + ::gCaught.len()
}

PBoth("T-193: FailChance=1 fails 1 of 100 draws", function (cls) {
	AssertEq(Run(cls, 1, 100), "1..100 99", "bug: 0..100, fails 2 of the first 100")
})

PBoth("T-193: FailChance=30 fails 30 of 100 draws", function (cls) {
	AssertEq(Run(cls, 30, 100), "1..100 70")
})

PBoth("T-193: FailChance=100 always fails", function (cls) {
	AssertEq(Run(cls, 100, 100), "1..100 0")
})

PBoth("T-193: FailChance=-30 fails 30 of 100 draws", function (cls) {
	AssertEq(Run(cls, -30, 100), "-100..-1 70", "bug: -100..0")
})
