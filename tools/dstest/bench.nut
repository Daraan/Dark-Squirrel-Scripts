// dstest bench -- message throughput of the DScript core under stock sq.
// Run: bash tools/dstest/run_tests.sh bench.nut     (baseline: BENCH.md)
//
// Pass 1 times N TurnOn messages per scenario, unwrapped. Pass 2 wraps the parameter
// functions on the script classes (from here, DScript is untouched) and counts calls
// over a few messages. sq timing is a proxy for squirrel.osm: compare ratios only.
// The per-frame row drives FrameUpdate the way DScriptHandler.OnDoUpdates does, one call
// per "message"; IsDataSet/GetData are engine calls the mock makes nearly free.

local N = 10000          // timed messages per scenario
local NCOUNT = 100       // counted messages per scenario
local COUNTED = ["userparams", "DGetParam", "DGetParamRaw", "DCheckString", "IsDataSet", "GetData"]

::gBench <- { delivered = 0, activations = 0, calls = {} }

class BenchTrap extends DBaseTrap {           // the "DBaseTrap subclass" scenario
	function DoOn(DN)  { ::gBench.activations++ }
	function DoOff(DN) { ::gBench.activations++ }
}
class BenchSink extends SqRootScript {         // relay target: counts what arrives
	function OnMessage() { ::gBench.delivered++ }
}
class BenchNoop extends SqRootScript {         // mock dispatch cost, no DScript at all
	function OnMessage() {}
}

local function Scenarios() {
	World.NewArchetype("BenchTarget")
	local sink = World.NewObj("BenchTarget")
	World.AddScript(sink, "BenchSink")
	local function Obj(script, dn) {
		local o = World.NewObj("Marker")
		if (dn != "") World.SetDN(o, dn)
		World.AddScript(o, script)
		Link.Create("ControlDevice", o, sink)
		return o
	}
	return [
		["mock dispatch only (BenchNoop)", Obj("BenchNoop", "")],
		["DBaseTrap subclass, typical DN", Obj("BenchTrap",
			"BenchTrapOn=\"+FrobWorldEnd+TurnOn+[message]\";BenchTrapCount=1000000;BenchTrapCountOnly=1;BenchTrapExclusiveMessage=0")],
		["DRelayTrap, typical DN", Obj("DRelayTrap",
			"DRelayTrapTOn=\"+TurnOn+BenchPing\";DRelayTrapOnTarget=\"+&ControlDevice+@BenchTarget\";DRelayTrapCount=1000000;DRelayTrapPostMessage=1")],
		["DRelayTrap, no Design Note", Obj("DRelayTrap", "")],
		["DBaseTrap subclass, no Design Note", Obj("BenchTrap", "")],
		["per-frame repeat, FrameUpdate (Delay=1F)", Obj("BenchTrap", "BenchTrapDelay=1F"), "frame"],
	]
}

// A per-frame registration posts DoUpdates, which reposts itself forever: register without
// letting the loop run (as tests/test_trigger_copy_timer.nut does), then drive frames by hand.
local function StartFrames(o) {
	World.Send(0, o, "TurnOn")
	::DHandler.ClearData("PerFrame_Active")
	World.Pump()
	foreach (d in ::DHandler.PerFrame_database) if (d[1].self == o) return d
	throw "bench: per-frame registration missing"
}

local function Fire(s, n) {
	if (s.len() > 2) {								// per-frame row: s[3] is the registry entry
		local d = s[3]
		for (local i = 0; i < n; i++) d[1].FrameUpdate(d[2])
		return
	}
	for (local i = 0; i < n; i++) {
		World.Send(0, s[1], "TurnOn")
		World.Pump()
	}
}

local function Wrap(cls, name) {
	local orig = cls[name]
	cls[name] <- function (...) {
		::gBench.calls[name]++
		return orig.acall([this].extend(vargv))
	}
}

DTest("bench", function () {
	local rows = []
	foreach (s in Scenarios()) {
		if (s.len() > 2) s.append(StartFrames(s[1]))
		::gBench.delivered = 0; ::gBench.activations = 0
		local t0 = clock()
		Fire(s, N)
		local dt = clock() - t0
		rows.append({ name = s[0], obj = s, us = dt * 1e6 / N,
			act = (::gBench.activations + ::gBench.delivered).tofloat() / N })
	}

	foreach (cls in [BenchTrap, DRelayTrap])
		foreach (name in COUNTED) Wrap(cls, name)
	foreach (r in rows) {
		foreach (name in COUNTED) ::gBench.calls[name] <- 0
		Fire(r.obj, NCOUNT)
		r.calls <- clone ::gBench.calls
	}

	print(format("\n[bench] N=%d timed + %d counted TurnOn per scenario; clock() CPU time\n", N, NCOUNT))
	print("| Scenario | us/msg | userparams | DGetParam | DGetParamRaw | DCheckString | IsDataSet | GetData | effects/msg |\n")
	print("|---|---:|---:|---:|---:|---:|---:|---:|---:|\n")
	foreach (r in rows) {
		local c = r.calls
		print(format("| %s | %.1f | %.2f | %.2f | %.2f | %.2f | %.2f | %.2f | %.2f |\n", r.name, r.us,
			c.userparams.tofloat() / NCOUNT, c.DGetParam.tofloat() / NCOUNT,
			c.DGetParamRaw.tofloat() / NCOUNT, c.DCheckString.tofloat() / NCOUNT,
			c.IsDataSet.tofloat() / NCOUNT, c.GetData.tofloat() / NCOUNT, r.act))
	}
	// sanity: the DScript scenarios must actually fire, or the numbers mean nothing
	foreach (r in rows.slice(1)) AssertTrue(r.act > 0, r.name + " never fired")
})
