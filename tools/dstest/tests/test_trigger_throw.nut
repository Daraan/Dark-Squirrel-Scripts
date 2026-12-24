// T-91 (review F-1): DTrigger switches _script to "<Script>T" and sets _TModus while it
// handles the trigger side. A throw in between (a Design Note typo in TCondition is
// enough) used to leave the instance in T mode for good: GetClassName() then returned
// "<Script>T", so RepeatForCopies never put _script back and every later lookup read the
// T namespace.

dofile("tools/dstest/tests/_params_rig.nut", true)

::gRelayThrows <- false

class TrigProbe extends DTrigger {
	function DoOn(DN) { TriggerMessages("On", DN) }
	function DRelayMessages(OnOff, DN, data = null, data2 = null, data3 = null) {
		if (::gRelayThrows) throw "relay failed"
		return base.DRelayMessages(OnOff, DN, data, data2, data3)
	}
}

// A throw that crosses a native call (acall) reaches the VM error handler even when a try
// further up catches it; the default handler prints "AN ERROR HAS OCCURRED", which the
// runner counts as a failure. Silence it while a throw is expected.
// shortcut: replaces the default handler for this file (no callstack dump), fine while each file runs in its own sq.
::gExpectThrow <- false
seterrorhandler(function (e) { if (!::gExpectThrow) print("\nAN ERROR HAS OCCURRED [" + e + "]\n") })

local function Expect(fn) {
	local err = null
	::gExpectThrow = true
	try fn() catch (e) err = e
	::gExpectThrow = false
	return err
}

local function FireCatch(trap, msg) {
	return Expect(function () { PFire(trap, msg) })
}

local function State(trap) {
	local s = World.GetScript(trap, "TrigProbe")
	return s._script + " " + s._TModus
}

DTest("TCondition that throws leaves the base out of T mode", function () {
	::gRelayThrows = false
	local trap = PRig("TrigProbe", "TOn=Relayed;TCondition=_nothere.foo")
	AssertTrue(FireCatch(trap, "TurnOn") != null, "the bad condition throws")
	AssertEq(State(trap), "TrigProbe false", "bug: TrigProbeT true - TrigProbeTOn read as the On list from now on")
})

DTest("TCondition that throws in a copy leaves the copy pass clean", function () {
	::gRelayThrows = false
	local trap = PRig("TrigProbe", "Copies=2;2On=Foo;2TCondition=_nothere.foo;2TOn=Copy2On")
	AssertTrue(FireCatch(trap, "Foo") != null, "the bad condition throws")
	AssertEq(State(trap), "TrigProbe false")
})

DTest("a throw in the relay leaves the base out of T mode", function () {
	::gRelayThrows = true
	local trap = PRig("TrigProbe", "TOn=Relayed")
	local err = FireCatch(trap, "TurnOn")
	::gRelayThrows = false
	AssertTrue(err != null, "the relay throws")
	AssertEq(State(trap), "TrigProbe false")
})

DTest("a throw in a copy's delayed T relay restores _script", function () {
	local trap = PRig("TrigProbe", "Copies=2;2On=Foo;2TDelay=1;2TOn=Copy2On")
	PFire(trap, "Foo")
	::gRelayThrows = true
	local err = Expect(function () { World.Advance(1.5); World.Pump() })
	::gRelayThrows = false
	AssertTrue(err != null, "the delayed relay throws")
	AssertEq(State(trap), "TrigProbe false")
})
