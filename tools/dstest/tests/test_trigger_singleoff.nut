// T-249: TriggerMessages turned every string but "off" into "On", so DObjectPanTo's "SingleOff"
// sent TOn and TSingleOff was never read.

dofile("tools/dstest/tests/_params_rig.nut", true)

DTest("T-249: DObjectPanTo sends TSingleOff, not TOn, when a viewer arrives", function () {
	::gCaught = []
	local viewer = World.NewObj("Marker"), target = World.NewObj("Marker", "DstSingleOffTarget")
	Object.Teleport(viewer, vector(), vector())
	Object.Teleport(target, vector(4, 0, 4), vector())
	World.AddScript(target, "TestCatcher")		// DRelayMessages: Target > TDest > ControlDevice
	World.SetDN(viewer, "DObjectPanToTarget=DstSingleOffTarget;DObjectPanToSpeed=1000;"
		+ "DObjectPanToTSingleOff=One;DObjectPanToTOn=Wrong;DObjectPanToTOff=Done")
	World.AddScript(viewer, "DObjectPanTo")
	World.Send(0, viewer, "TurnOn")
	World.Pump()
	AssertEq(::gCaught.len(), 2)
	AssertEq(::gCaught[0], "One")
	AssertEq(::gCaught[1], "Done")
})
