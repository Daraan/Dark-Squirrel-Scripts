// T-40: DHub rewrite, design in docs/lanes/dhub-rewrite.md. The "baseline" block passed
// on the 0.81 DHub too; the T-40 Dn tests failed there (defect numbers from the design).

dofile("tools/dstest/tests/_params_rig.nut", true)

// trap(DHub, DN) -ControlDevice-> TestCatcher
local function HubRig(dn, editor = true) {
	::gCaught = []
	::gSpied = []
	World.editor = editor
	local trap = World.NewObj("Marker")
	local target = World.NewObj("Marker")
	World.SetDN(trap, dn)
	World.AddScript(trap, "DHub")
	World.AddScript(target, "TestCatcher")
	Link.Create("ControlDevice", trap, target)
	return trap
}

local function Hub(trap) { return World.GetScript(trap, "DHub") }

// A per-frame registration reposts DoUpdates forever; let the loop die on its flag.
local function SendNoLoop(trap, msg) {
	World.Send(0, trap, msg)
	::DHandler.ClearData("PerFrame_Active")
	World.Pump()
}

local function FrameRegistered(trap) {
	local inst = Hub(trap)
	if (::DHandler.PerFrame_database)
		foreach (k, d in ::DHandler.PerFrame_database) if (d[1] == inst) return true
	return false
}

local function MidFrameRegistered(trap) {
	local inst = Hub(trap)
	if (::DHandler.PerMidFrame_database)
		foreach (k, d in ::DHandler.PerMidFrame_database) if (d[0] == inst) return true
	return false
}

// ---- baseline: passed on 0.81 too ----

DTest("DHub: entry relays its TOn on its message", function () {
	local trap = HubRig("DHubTurnOn=\"TOn=Foo\"")
	PFire(trap, "TurnOn")
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "Foo")
	PFire(trap, "TurnOff")
	AssertEq(::gCaught.len(), 1, "TurnOff has no entry")
})

DTest("DHub: minimal entry \"==\" uses the defaults (TurnOn to ControlDevice)", function () {
	local trap = HubRig("DHubBar=\"==\"")
	PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "TurnOn")
})

DTest("DHub: DHub<Param> is the default for every entry", function () {
	local trap = HubRig("DHubTOn=Baz;DHubBar=\"==\";DHubQux=\"TOn=Own\"")
	PFire(trap, "Bar")
	PFire(trap, "Qux")
	AssertEq(::gCaught.len(), 2)
	AssertEq(::gCaught[0], "Baz")
	AssertEq(::gCaught[1], "Own", "entry value beats the default")
})

DTest("DHub: numbered entries run in order, a gap ends the chain", function () {
	local trap = HubRig("DHubBar=\"TOn=A\";DHubBar2=\"TOn=B\";DHubBar4=\"TOn=D\"")
	PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 2)
	AssertEq(::gCaught[0], "A")
	AssertEq(::gCaught[1], "B")
})

DTest("DHub: per-entry Count, ResetCount resets all, <Msg>ResetCount one entry", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Count=1\";DHubQux=\"TOn=B;Count=1\"")
	PFire(trap, "Bar"); PFire(trap, "Bar"); PFire(trap, "Qux")
	AssertEq(::gCaught.len(), 2, "one each")
	PFire(trap, "BarResetCount")
	PFire(trap, "Bar"); PFire(trap, "Qux")
	AssertEq(::gCaught.len(), 3, "only Bar was reset")
	PFire(trap, "ResetCount")
	PFire(trap, "Bar"); PFire(trap, "Qux")
	AssertEq(::gCaught.len(), 5, "both reset")
})

DTest("DHub: per-entry Capacitor", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Capacitor=2\"")
	PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 0)
	PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 1)
})

DTest("DHub: infinite timer repeat stops on <Msg>StopRepeat and on StopRepeat", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Delay=1;Repeat=-1\";DHubQux=\"TOn=B;Delay=1;Repeat=-1\"")
	PFire(trap, "Bar"); PFire(trap, "Qux")
	World.Advance(2.5)
	local n = ::gCaught.len()
	AssertTrue(n >= 4, "both repeat")
	PFire(trap, "BarStopRepeat")
	World.Advance(2.0)
	AssertEq(::gCaught.filter(@(i, m) m == "A").len(), n / 2, "Bar stopped")
	PFire(trap, "StopRepeat")
	local m = ::gCaught.len()
	World.Advance(3.0)
	AssertEq(::gCaught.len(), m, "Qux stopped")
})

DTest("DHub: ExclusiveMessage in an entry ends the chain and blocks later scripts", function () {
	::gCaught = []
	::gSpied = []
	local trap = World.NewObj("Marker")
	local target = World.NewObj("Marker")
	World.SetDN(trap, "DHubBar=\"TOn=A;ExclusiveMessage=1\";DHubBar2=\"TOn=B\"")
	World.AddScript(trap, "DHub")
	World.AddScript(trap, "TrapSpy")
	World.AddScript(target, "TestCatcher")
	Link.Create("ControlDevice", trap, target)
	PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gSpied.find("Bar"), null, "blocked for TrapSpy")
})

DTest("DHub: <Msg>StopRepeat also ends a finite repeat; <Msg>2StopRepeat only copy 2", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Delay=1;Repeat=5\";DHubBar2=\"TOn=B;Delay=1;Repeat=5\"")
	PFire(trap, "Bar")
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 2)
	PFire(trap, "Bar2StopRepeat")
	World.Advance(1.0)
	AssertEq(::gCaught.len(), 3, "only A")
	PFire(trap, "BarStopRepeat")
	World.Advance(5.0)
	AssertEq(::gCaught.len(), 3, "A stopped too")
})

DTest("DHub: <Msg>2ResetCount resets copy 2 only", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Count=1\";DHubBar2=\"TOn=B;Count=1\"")
	PFire(trap, "Bar"); PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 2)
	PFire(trap, "Bar2ResetCount")
	PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 3)
	AssertEq(::gCaught[2], "B")
})

DTest("DHub: Count, Capacitor and a pending Delay survive a game-mode load", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Count=2\";DHubCap=\"TOn=C;Capacitor=2\";DHubDel=\"TOn=D;Delay=2\"")
	PFire(trap, "Bar")
	PFire(trap, "Cap")
	PFire(trap, "Del")
	PGameReload()
	World.Advance(2.5)
	AssertEq(::gCaught.len(), 2, "A, then the delayed D")
	PFire(trap, "Cap")
	AssertEq(::gCaught.len(), 3, "capacitor kept its charge")
	PFire(trap, "Bar"); PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 4, "count kept its 1")
})

// ---- T-40 defects ----

// Constructor: any DHub<x> whose value contains '=' is taken as an entry, so a default
// condition is parsed as a sub-Design-Note and replaced by null; null blocks every entry.
DTest("DHub T-40 D1: a default DHubCondition containing '=' is a default, not an entry", function () {
	local trap = HubRig("DHubCondition=\"1==1\";DHubBar=\"TOn=A\"")
	PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 1, "true default condition must let Bar through")
})

// Constructor: SplitAny("=;") cuts every '=' - "Condition=1==2" becomes Condition=1.
DTest("DHub T-40 D2: '=' inside an entry value stays in the value", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Condition=1==2\"")
	PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 0, "false condition must block")
})

// OnMessage: (classname + msg) in userparams() matches default keys too.
DTest("DHub T-40 D3: a message named like a default parameter has no entry", function () {
	local trap = HubRig("DHubDelay=1;DHubBar=\"TOn=A\"")
	PFire(trap, "Delay")
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 0, "DHubDelay is a default, not an entry")
})

// Constructor: entry Count/Capacitor slots are only set up in the editor (T-37 analog).
DTest("DHub T-40 D4: entry Count works when the script is created in game mode", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Count=1\"", false)
	PFire(trap, "Bar"); PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 1)
})

// OnMessage StopRepeat: only kills DelayTimer; a per-frame repeat has none and keeps
// running (T-40 note).
DTest("DHub T-40 D5: <Msg>StopRepeat deregisters a per-frame repeat", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Delay=1F\"")
	SendNoLoop(trap, "Bar")
	AssertTrue(FrameRegistered(trap), "precondition")
	SendNoLoop(trap, "BarStopRepeat")
	AssertFalse(FrameRegistered(trap), "still registered")
	AssertFalse(Hub(trap).IsDataSet("DHubBarInfRepeat"))
})

DTest("DHub T-40 D5: StopRepeat deregisters a per-frame repeat", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Delay=1F\"")
	SendNoLoop(trap, "Bar")
	SendNoLoop(trap, "StopRepeat")
	AssertFalse(FrameRegistered(trap), "still registered")
})

// OnBeginScript: tests data[0] == 'F', but since T-70 the data is "<action>F<key>",
// so after a load the per-frame repeat lands in the PerMidFrame database.
DTest("DHub T-40 D6: a per-frame repeat re-registers per-frame after a load", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Delay=1F\"")
	SendNoLoop(trap, "Bar")
	::DHandler.SetData("PerFrame_Active")	// as saved; SendNoLoop only cleared it to stop the loop
	PGameReload()
	::DHandler.ClearData("PerFrame_Active")
	AssertTrue(FrameRegistered(trap), "per-frame after load")
	AssertFalse(MidFrameRegistered(trap), "not per-mid-frame")
})

// OnTimer: after handling its own Delayed timer it still runs OnMessage("Timer"),
// so an entry for the Timer message fires on every internal delay.
DTest("DHub T-40 D7: an internal Delayed timer does not dispatch a DHubTimer entry", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Delay=1\";DHubTimer=\"TOn=T\"")
	PFire(trap, "Bar")
	World.Advance(1.5)
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "A")
})

// DGetParamRaw falls back to DHub+<Param> for every name, so a default On/Off key
// replaces the message an entry reacts to.
DTest("DHub T-40 D8: a default DHubOn does not change which message an entry reacts to", function () {
	local trap = HubRig("DHubOn=Other;DHubBar=\"TOn=A\"")
	PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 1)
})

// T-91: a throw inside the entry loop skips the restore at the end of OnMessage.
::gExpectThrow <- false
seterrorhandler(function (e) { if (!::gExpectThrow) print("\nAN ERROR HAS OCCURRED [" + e + "]\n") })
DTest("DHub T-40 D9: a throwing entry condition restores _script", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Condition=_nothere.foo\";DHubQux=\"TOn=B\"")
	::gExpectThrow = true
	try PFire(trap, "Bar") catch (e) {}
	::gExpectThrow = false
	AssertEq(Hub(trap)._script, "DHub")
})

// ---- decisions Q2-Q9 in docs/lanes/dhub-rewrite.md ----

// Manual 0.71: "As an example and as script default DHubRelay="TurnOn"" - the code maps
// the old name inside entries only.
DTest("DHub Q2: DHubRelay (manual's example) is the TOn default", function () {
	local trap = HubRig("DHubRelay=Baz;DHubBar=\"==\"")
	PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "Baz")
})


DTest("DHub Q3: numbered entries are independent of the first one", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Count=1\";DHubBar2=\"TOn=B\"")
	PFire(trap, "Bar"); PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 3, "A, B, B")
	AssertEq(::gCaught[2], "B", "Bar2 does not inherit Bar's Count")
})

DTest("DHub Q4: a per-frame entry still relays after a load", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Delay=1F\"")
	SendNoLoop(trap, "Bar")
	::DHandler.SetData("PerFrame_Active")
	PGameReload()
	::DHandler.ClearData("PerFrame_Active")
	::gCaught = []
	foreach (k, d in ::DHandler.PerFrame_database) d[1].FrameUpdate(d[2])
	World.Pump()
	AssertEq(::gCaught.len(), 1)
	AssertEq(::gCaught[0], "A")
})

DTest("DHub Q5: DHubCopies is ignored", function () {
	local trap = HubRig("DHubCopies=2;DHubBar=\"TOn=A\";DHubBar2Delay=1")
	PFire(trap, "Bar")
	World.Advance(2.0)
	AssertEq(::gCaught.len(), 1)
	AssertFalse(Hub(trap).IsDataSet("DHub2Counter"))
})

DTest("DHub Q9: a top-level DHub<Msg><Param> key sets an entry parameter", function () {
	local trap = HubRig("DHubBar=\"TOn=A\";DHubBarCount=1")
	PFire(trap, "Bar"); PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 1)
})

DTest("DHub Q9: the top-level key wins over the entry string", function () {
	local trap = HubRig("DHubBar=\"TOn=A;TOn=B\";DHubBarTOn=C")
	PFire(trap, "Bar")
	AssertEq(::gCaught[0], "C")
})

DTest("DHub Q9: DHub<Msg><Param> with an '=' value is a parameter, not an entry", function () {
	local trap = HubRig("DHubBar=\"TOn=A\";DHubBarCondition=\"1==2\"")
	PFire(trap, "Bar")
	PFire(trap, "BarCondition")
	AssertEq(::gCaught.len(), 0, "condition false, and no BarCondition entry")
})

// As for a top-level key: an empty Condition blocks, an empty Delay is an invalid format and aborts.
DTest("DHub: an empty value in an entry is kept as \"\" and blocks (T-196)", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Condition=\";DHubQux=\"TOn=B;Delay=\"")
	PFire(trap, "Bar")
	PFire(trap, "Qux")
	AssertEq(::gCaught.len(), 0)
	AssertEq(Hub(trap)._hub.DHubQux.Delay, "")
})

DTest("DHub: the userparams() table is not modified", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Count=1\"")
	local DN = Hub(trap).userparams()
	AssertEq(DN.DHubBar, "TOn=A;Count=1")
	AssertFalse("DHubBarTOn" in DN)
})

DTest("DHub: Debug in one entry prints for that entry only", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Debug=1\";DHubQux=\"TOn=B\"")
	local hub = Hub(trap)
	hub._script = "DHubBar"
	AssertTrue(hub.DPrint())
	hub._script = "DHubQux"
	AssertFalse(hub.DPrint())
	hub._script = "DHub"
})

// T-194: DGetStringParamRaw looked at the first hit only and did not check for '=' after it.
DTest("T-194: DGetStringParamRaw finds the key, not a key it is part of", function () {
	AssertEq(::DScript.DGetStringParamRaw("On", "def", "TOn=a;On=b"), "b")
	AssertEq(::DScript.DGetStringParamRaw("On", "def", "OnTarget=x;On=b"), "b")
	AssertEq(::DScript.DGetStringParamRaw("On", "def", "TOn=a"), "def")
	AssertEq(::DScript.DGetStringParamRaw("On", "def", "On"), "def", "key without value")
	AssertEq(::DScript.DGetStringParamRaw("TOn", "def", "TOn=a;On=b"), "a")
	AssertEq(::DScript.DGetStringParamRaw("On", "def", "TOn=a;On=b;X=c"), "b")
	AssertEq(::DScript.DGetStringParamRaw("A", "def", "B=1,A=2", ",="), "2", "custom separators")
})

DTest("DHub Q9: DHub<Msg><Param> with an entry value stays an entry (Gate / GateOff)", function () {
	local trap = HubRig("DHubGate=\"TOn=A\";DHubGateOff=\"TOn=B\";DHubBar=\"TOn=C\";DHubBarCount=\"TOn=D\"")
	PFire(trap, "GateOff")
	PFire(trap, "BarCount")
	PFire(trap, "Bar"); PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 4)
	AssertEq(::gCaught[0], "B")
	AssertEq(::gCaught[1], "D")
	AssertEq(::gCaught[3], "C", "Bar has no Count")
})

// Review F-1: DoOn with PostMessage=0 delivers synchronously; a message back into the hub ran
// OnMessage in between, which left _script on "DHub" and SourceObj on its own sender, so the
// entry's ExclusiveMessage was read as unset and Bar2 ran.
DTest("DHub: a synchronous send back into the hub keeps the entry's ExclusiveMessage", function () {
	::gCaught = []
	::gSpied = []
	local trap = World.NewObj("Marker")
	local target = World.NewObj("Marker")
	World.SetDN(trap, "DHubBar=\"TOn=Qux;Target=[me];PostMessage=0;ExclusiveMessage=1\";DHubBar2=\"TOn=B\";DHubQux=\"TOn=C\"")
	World.AddScript(trap, "DHub")
	World.AddScript(trap, "TrapSpy")
	World.AddScript(target, "TestCatcher")
	Link.Create("ControlDevice", trap, target)
	PFire(trap, "Bar")
	AssertEq(::gCaught.len(), 1, "C only, Bar2 must not run")
	AssertEq(::gCaught[0], "C")
	AssertEq(::gSpied.find("Bar"), null, "Bar blocked for the later script")
	AssertEq(Hub(trap)._script, "DHub")
})

// Review F-2: the throw guards in OnTimer and OnBeginScript (T-91).
DTest("DHub: a throw in a delayed entry action restores _script (OnTimer)", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Delay=1;Target=_nothere.foo\"")
	PFire(trap, "Bar")
	::gExpectThrow = true
	local err = null
	try World.Advance(1.5) catch (e) err = e
	::gExpectThrow = false
	AssertTrue(err != null, "precondition: the delayed action throws")
	AssertEq(Hub(trap)._script, "DHub")
})

DTest("DHub: a throw while re-registering after a load restores _script (OnBeginScript)", function () {
	local trap = HubRig("DHubBar=\"TOn=A;Delay=1\"")
	Hub(trap).SetData("DHubBarInfRepeat", "1F99_DHubBar")	// per-frame data, but Delay has no F: re-register throws
	::gExpectThrow = true
	local err = null
	try PGameReload() catch (e) err = e
	::gExpectThrow = false
	AssertTrue(err != null, "precondition: OnBeginScript throws")
	AssertEq(Hub(trap)._script, "DHub")
})

// Review F-3: the reserved-name half of the classification (D1/D3/D12).
DTest("DHub: a default DHubCondition=\"1==1\" is no entry for the message Condition", function () {
	local trap = HubRig("DHubCondition=\"1==1\";DHubBar=\"TOn=A\"")
	PFire(trap, "Condition")
	AssertEq(::gCaught.len(), 0)
})

// Review F-4: ConstructParameters restores _script when an entry parameter throws (T-91).
DTest("DHub: a throwing entry parameter at construction restores _script", function () {
	::gCaught = []
	local trap = World.NewObj("Marker")
	World.SetDN(trap, "DHubBar=\"TOn=A;Capacitor=_nothere.foo\"")
	::gExpectThrow = true
	local err = null
	try World.AddScript(trap, "DHub") catch (e) err = e
	::gExpectThrow = false
	AssertTrue(err != null, "precondition: construction throws")
	local hub = World.GetScript(trap, "DHub")
	AssertTrue(hub != null, "mock keeps the instance")
	AssertEq(hub._script, "DHub")
})

// Review F-5: editor diagnostics. Captures what DPrint hands to print() while the rig is built.
local function EditorLines(dn) {
	local out = []
	local old = ::print
	::print = function (s) { out.append(s) }
	try HubRig(dn) catch (e) { ::print = old; throw e }
	::print = old
	local all = ""
	foreach (s in out) all += s + "\n"
	return all
}

local function AssertPrinted(lines, text) {
	AssertTrue(lines.find(text) != null, "missing editor line: " + text)
}

DTest("DHub: editor ERROR for DHubCopies", function () {
	AssertPrinted(EditorLines("DHubCopies=2;DHubBar=\"TOn=A\""), "DHubCopies is invalid")
})

DTest("DHub: editor ERROR for an empty value in an entry", function () {
	AssertPrinted(EditorLines("DHubBar=\"TOn=A;Condition=\""), "DHubBar: Condition is empty")
})

DTest("DHub: editor ERROR for a key an entry does not read", function () {
	local lines = EditorLines("DHubBar=\"TOn=A;To=player;Off=TurnOff;DelayMax=3\"")
	AssertPrinted(lines, "DHubBar: To is not a DHub entry parameter")
	AssertPrinted(lines, "DHubBar: Off is not a DHub entry parameter")
	AssertPrinted(lines, "DHubBar: DelayMax is not a DHub entry parameter")
})

DTest("DHub: no editor message for a clean entry", function () {
	local lines = EditorLines("DHubBar=\"Relay=A;Target=player;Delay=1;Repeat=2;Count=3;OnCapacitor=2;Condition=1==1;Debug=0\"")
	AssertEq(lines.find("ERROR"), null, lines)
	AssertEq(lines.find("WARNING"), null, lines)
})
