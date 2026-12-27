// T-263: DCompileTrap without DCompileTrapCode compiled "_null" and said nothing.

dofile("tools/dstest/tests/_params_rig.nut", true)

local function Printed(fn) {
	local out = "", orig = ::print
	::print <- function (s) { out += s.tostring() }
	try fn() catch (e) { ::print <- orig; throw e }
	::print <- orig
	return out
}

DTest("T-263: a DCompileTrap without DCompileTrapCode reports it", function () {
	local trap = PRig("DCompileTrap", "")
	local out = Printed(function () { PFire(trap) })
	AssertTrue(out.find("DCompileTrapCode is not set") != null, out)
})

DTest("T-263: with DCompileTrapCode the code runs and nothing is reported", function () {
	::gCompiled <- 0
	local trap = PRig("DCompileTrap", "Code=::gCompiled <- 1")
	local out = Printed(function () { PFire(trap) })
	AssertEq(::gCompiled, 1)
	AssertEq(out.find("is not set"), null, out)
})
