// KNOWN BUG T-162 (undecided until DromEd recipe step D): basic DHudCompass subtracts
// the camera bank. Under the heading-only parent that the exact mode and the rel pos
// math assume, that tilts the compass while leaning instead of keeping it level.
// If recipe D shows the parent DOES bank, this test is wrong instead - delete it then.
// Kept out of the green suite; run with
//   bash tools/dstest/run_tests.sh known_bugs/test_hud_compass_lean.nut

DTest("T-162: basic DHudCompass stays world-fixed while leaning (heading-only parent)", function () {
	local H = DHudObject
	local inst = World.AddScript(World.NewObj("Marker"), "DHudCompass")
	inst.rot_offset = vector(0, 0, 90)
	inst.SpinBase = null
	foreach (c in [vector(10, 0, 40), vector(-15, 30, 300)]) {
		Object.Teleport(::PlayerID, vector(), c)          // mock: Camera.GetFacing = player facing
		local world = H.MatMul(H.AnglesToMatrix(vector(0, 0, c.z)), H.AnglesToMatrix(inst.GetRotation()))
		local want = H.AnglesToMatrix(vector(0, 0, 90))
		for (local i = 0; i < 9; i++)
			if (fabs(world[i] - want[i]) > 2e-3)
				Fail(format("cam <%g,%g,%g>: entry %d is %f, expected %f", c.x, c.y, c.z, i, world[i], want[i]))
	}
})
