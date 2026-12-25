// T-212: DObjectPanTo.FrameUpdate (the pan step) hides DTrigger.FrameUpdate, so a per-frame
// T repeat of its finish relay (TOff with TDelay=nF) ran the pan instead: target is null
// after DoOff, so every frame called DoOn and started the pan again, and nothing relayed.

dofile("tools/dstest/tests/_params_rig.nut", true)

local function RunFrame() {
	foreach (d in clone ::DHandler.PerFrame_database) d[1].FrameUpdate(d[2])
	World.Pump()
}

DTest("T-212: a per-frame TOff repeat relays each frame and does not restart the pan", function () {
	::gCaught = []
	local viewer = World.NewObj("Marker"), target = World.NewObj("Marker", "DstPanTTarget")
	Object.Teleport(viewer, vector(), vector())
	Object.Teleport(target, vector(4, 0, 4), vector())
	World.AddScript(target, "TestCatcher")		// DRelayMessages: Target > TDest > ControlDevice, so the relay goes to the pan target
	World.SetDN(viewer, "DObjectPanToTarget=DstPanTTarget;DObjectPanToSpeed=1000;DObjectPanToTOff=Done;DObjectPanToTDelay=1F")
	local pan = World.AddScript(viewer, "DObjectPanTo")
	World.Send(0, viewer, "TurnOn")
	::DHandler.ClearData("PerFrame_Active")		// see test_perframe_stop.nut: no DoUpdates storm in Pump
	World.Pump()
	AssertTrue(pan.IsDataSet("DObjectPanToTInfRepeat"), "finished at once (Speed 1000): the T repeat is registered")
	AssertEq(pan.target, null, "DoOff ran")
	RunFrame(); RunFrame()
	AssertEq(::gCaught.len(), 2, "one Done per frame")
	AssertEq(::gCaught[0], "Done")
	AssertEq(pan.target, null, "the pan did not restart")
	AssertFalse(pan.IsDataSet("Active"))
	AssertEq(pan._script, "DObjectPanTo")
})
