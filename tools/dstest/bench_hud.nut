// dstest bench -- per-frame cost of the HUD rotation (DHudObject / DHudCompass GetRotation).
// Run: bash tools/dstest/run_tests.sh bench_hud.nut      (numbers: docs/HUD_ROTATION.md)
//
// Calls GetRotation() N times per scenario on a live instance, camera at a fixed
// multi-axis facing. "866bf63 nested" re-creates the previous matrix code (nested
// arrays, offset matrix rebuilt every frame) as the baseline the exact mode replaces.
// sq timing is a proxy for squirrel.osm: compare ratios only.

local N = 20000

local function A2M(a) {                 // 866bf63 AnglesToMatrix, nested
	local sx = sin(a.x * kDegToRad), cx = cos(a.x * kDegToRad)
	local sy = sin(a.y * kDegToRad), cy = cos(a.y * kDegToRad)
	local sz = sin(a.z * kDegToRad), cz = cos(a.z * kDegToRad)
	return [[cz*cy, cz*sy*sx - sz*cx, cz*sy*cx + sz*sx],
			[sz*cy, sz*sy*sx + cz*cx, sz*sy*cx - cz*sx],
			[-sy,   cy*sx,            cy*cx]]
}
local function MM(a, b) {
	local m = [[0,0,0],[0,0,0],[0,0,0]]
	for (local i = 0; i < 3; i++) for (local j = 0; j < 3; j++)
		m[i][j] = a[i][0]*b[0][j] + a[i][1]*b[1][j] + a[i][2]*b[2][j]
	return m
}
local function MMT(a, b) {
	local m = [[0,0,0],[0,0,0],[0,0,0]]
	for (local i = 0; i < 3; i++) for (local j = 0; j < 3; j++)
		m[i][j] = a[0][i]*b[0][j] + a[1][i]*b[1][j] + a[2][i]*b[2][j]
	return m
}
local function M2A(m) {
	if (m[2][0] <= -0.999999 || m[2][0] >= 0.999999)
		return vector(0, (m[2][0] < 0)? 90 : -90, atan2(-m[0][1], m[1][1]) / kDegToRad)
	return vector(atan2(m[2][1], m[2][2]) / kDegToRad, asin(-m[2][0]) / kDegToRad, atan2(m[1][0], m[0][0]) / kDegToRad)
}

local function Hud(cls, exact, spin) {
	local inst = World.AddScript(World.NewObj("Marker"), cls)
	inst.rot_offset = vector(20, 35, 90)
	inst.SpinBase = spin
	inst.spin = 0
	inst.rot_matrix = exact ? inst.AnglesToMatrix(inst.rot_offset) : null
	inst.mA = array(9); inst.mB = array(9)
	return inst
}

local function Time(f) {
	local t0 = clock()
	for (local i = 0; i < N; i++) f()
	return (clock() - t0) * 1e6 / N
}

DTest("bench_hud", function () {
	Object.Teleport(::PlayerID, vector(), vector(5, 30, 120))
	local rows = []
	local idle = Time(function () {})
	foreach (spin in [null, vector(0, 0, 1)]) {
		local tag = spin ? ", Spin" : ""
		foreach (cls in ["DHudObject", "DHudCompass"]) {
			local b = Hud(cls, false, spin), e = Hud(cls, true, spin), old = Hud(cls, false, spin)
			rows.append([cls + " basic" + tag, Time(@() b.GetRotation())])
			rows.append([cls + " exact" + tag, Time(@() e.GetRotation())])
			local cancel = function (v) { return vector(0, 0, v.z) }
			if (cls == "DHudCompass") cancel = function (v) { return vector(v.x, 0, v.z) }
			rows.append([cls + " 866bf63 nested" + tag, Time(function () {
				local m = MMT(A2M(cancel(Camera.GetFacing())), A2M(old.rot_offset))
				if (old.SpinBase) {
					m = MM(m, A2M(old.SpinBase * old.spin))
					if (++old.spin >= 360) old.spin = 0
				}
				return M2A(m)
			})])
		}
	}
	print(format("\n[bench_hud] N=%d GetRotation calls per row, clock() CPU time, loop overhead %.2f us subtracted\n", N, idle))
	print("| Scenario | us/frame | vs basic |\n|---|---:|---:|\n")
	for (local i = 0; i < rows.len(); i += 3) {
		local ref = rows[i][1] - idle
		for (local j = i; j < i + 3; j++)
			print(format("| %s | %.2f | %.1fx |\n", rows[j][0], rows[j][1] - idle, (rows[j][1] - idle) / ref))
	}
	AssertTrue(rows.len() == 12, "all scenarios ran")
})
