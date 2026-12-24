// HUD / facing rotation math (DScript SFX.nut): DHudObject matrix helpers, basic vs
// ExactRotation modes of DHudObject / DHudCompass, DObjectFaceTarget.FacingTo.
// Proves the algebra only. The engine convention (R = Rz(h)*Ry(p)*Rx(b), rel rot =
// parent * R(rel), parent = player object) is an assumption - see docs/HUD_ROTATION.md.

local H = DHudObject
local TOL = 2e-3        // ~0.1 deg: the gimbal
                        // branch snaps pitch to +-90 within ~0.08 deg of the pole

// --- independent reference: nested matrices, written out by hand ---
local function D(deg) { return deg * kDegToRad }
local function RX(a) { local s = sin(D(a)), c = cos(D(a)); return [[1,0,0],[0,c,-s],[0,s,c]] }
local function RY(a) { local s = sin(D(a)), c = cos(D(a)); return [[c,0,s],[0,1,0],[-s,0,c]] }
local function RZ(a) { local s = sin(D(a)), c = cos(D(a)); return [[c,-s,0],[s,c,0],[0,0,1]] }
local function Mul(a, b) {
	local m = [[0,0,0],[0,0,0],[0,0,0]]
	for (local i = 0; i < 3; i++) for (local j = 0; j < 3; j++)
		m[i][j] = a[i][0]*b[0][j] + a[i][1]*b[1][j] + a[i][2]*b[2][j]
	return m
}
local function Flat(n) { return [n[0][0],n[0][1],n[0][2], n[1][0],n[1][1],n[1][2], n[2][0],n[2][1],n[2][2]] }
local function Ref(b, p, h) { return Flat(Mul(RZ(h), Mul(RY(p), RX(b)))) }

local function MatClose(a, b, note, tol = TOL) {
	for (local i = 0; i < 9; i++)
		if (fabs(a[i] - b[i]) > tol)
			Fail(format("%s: entry %d is %f, expected %f", note, i, a[i], b[i]))
}
local function Str(v) { return format("<%g,%g,%g>", v.x, v.y, v.z) }
// Two angle triples are the same rotation <=> their matrices match. Triples are not
// unique (<0,120,0> == <180,60,180>), so never compare them directly.
local function SameRot(u, v, note, tol = TOL) {
	MatClose(H.AnglesToMatrix(u), H.AnglesToMatrix(v), note + " " + Str(u) + " vs " + Str(v), tol)
}
local function Wrap(a) { while (a > 180) a -= 360; while (a <= -180) a += 360; return a }

// --- the pure functions ---

DTest("AnglesToMatrix is Rz(heading)*Ry(pitch)*Rx(bank), flat row-major", function () {
	MatClose(H.AnglesToMatrix(vector(30, 0, 0)), Flat(RX(30)), "bank only")
	MatClose(H.AnglesToMatrix(vector(0, 30, 0)), Flat(RY(30)), "pitch only")
	MatClose(H.AnglesToMatrix(vector(0, 0, 30)), Flat(RZ(30)), "heading only")
	MatClose(H.AnglesToMatrix(vector(10, -35, 120)), Ref(10, -35, 120), "three axes")
	local out = array(9, 7)
	AssertTrue(H.AnglesToMatrix(vector(1, 2, 3), out) == out, "writes into the storage it is given")
	MatClose(out, Ref(1, 2, 3), "reused storage")
})

DTest("convention: +x forward, positive pitch looks down - same as DScript.RelativeAngles", function () {
	local from = World.NewObj("Marker"), to = World.NewObj("Marker")
	foreach (d in [vector(3, 4, 5), vector(-2, 1, -3), vector(0, -5, 1), vector(-4, -4, 0)]) {
		Object.Teleport(from, vector(1, 1, 1), vector())
		Object.Teleport(to, vector(1, 1, 1) + d, vector())
		local m = H.AnglesToMatrix(DScript.RelativeAngles(from, to, false))
		local n = d.Length()
		// first column = where the object's +x (its front) points in the world
		AssertTrue(fabs(m[0] - d.x / n) < 1e-3 && fabs(m[3] - d.y / n) < 1e-3 && fabs(m[6] - d.z / n) < 1e-3,
			"RelativeAngles facing points +x at the target for d=" + Str(d))
	}
	local down = H.AnglesToMatrix(vector(0, 30, 0))
	AssertTrue(down[6] < 0, "pitch +30 tilts the front down")
})

DTest("MatrixToAngles round trip over a grid, incl. pitch +-90 and wrap-around", function () {
	local n = 0
	foreach (b in [-180, -135, -45, 0, 30, 90, 179, 180, 270, 360, 405])
	foreach (p in [-90, -89.95, -60, -30, 0, 15, 45, 89.95, 90, 120, 270])
	foreach (h in [-180, -90, 0, 45, 135, 180, 225, 359, 360, 720]) {
		local a = vector(b, p, h)
		local back = H.MatrixToAngles(H.AnglesToMatrix(a))
		SameRot(back, a, "round trip")
		AssertTrue(fabs(back.y) <= 90.001, "pitch range " + Str(back))       // T-163: was 90.017 with kDegToRad = 0.01745
		AssertTrue(fabs(back.x) <= 180.001 && fabs(back.z) <= 180.001, "bank/heading range " + Str(back))
		if (fabs(Wrap(p)) < 89 && Wrap(p) == p) {   // away from the pole the triple is unique
			// T-163: with kDegToRad = 0.01745 each 360 wrap cost 0.068 deg (720: 0.14), so this needed 0.2
			AssertTrue(fabs(Wrap(back.x - b)) < 0.01 && fabs(back.y - p) < 0.01 && fabs(Wrap(back.z - h)) < 0.01,
				"same triple modulo 360: " + Str(a) + " -> " + Str(back))
		}
		n++
	}
	AssertEq(n, 11 * 11 * 10)
})

DTest("gimbal lock: pitch +-90 folds bank into heading", function () {
	local up = H.MatrixToAngles(H.AnglesToMatrix(vector(30, 90, 50)))
	AssertTrue(up.x == 0 && fabs(up.y - 90) < 1e-3 && fabs(Wrap(up.z - 20)) < 0.01, "<30,90,50> -> <0,90,20>, got " + Str(up))
	local dn = H.MatrixToAngles(H.AnglesToMatrix(vector(30, -90, 50)))
	AssertTrue(dn.x == 0 && fabs(dn.y + 90) < 1e-3 && fabs(Wrap(dn.z - 80)) < 0.01, "<30,-90,50> -> <0,-90,80>, got " + Str(dn))
})

DTest("MatMul / MatMulT against hand-computed two-axis products", function () {
	// Rz(90)*Rx(90) = [[0,0,1],[1,0,0],[0,1,0]]  -> angles <90,0,90>
	local zx = H.MatMul(H.AnglesToMatrix(vector(0, 0, 90)), H.AnglesToMatrix(vector(90, 0, 0)))
	MatClose(zx, [0,0,1, 1,0,0, 0,1,0], "Rz90*Rx90")
	local a = H.MatrixToAngles(zx)
	AssertTrue(fabs(a.x - 90) < 0.01 && fabs(a.y) < 0.01 && fabs(a.z - 90) < 0.01, "Rz90*Rx90 = <90,0,90>, got " + Str(a))
	// Rx(90)*Rz(90) = [[0,-1,0],[0,0,-1],[1,0,0]] = Rz(90)*Ry(-90) -> <0,-90,90> (gimbal)
	local xz = H.MatMul(H.AnglesToMatrix(vector(90, 0, 0)), H.AnglesToMatrix(vector(0, 0, 90)))
	MatClose(xz, [0,-1,0, 0,0,-1, 1,0,0], "Rx90*Rz90")
	SameRot(H.MatrixToAngles(xz), vector(0, -90, 90), "Rx90*Rz90")
	// The Euler sum <90,0,0> + <0,0,90> gives <90,0,90> for BOTH orders - which is why it fails.
	// Rz(90)*Ry(90) = [[0,-1,0],[0,0,1],[-1,0,0]]
	MatClose(H.MatMul(H.AnglesToMatrix(vector(0, 0, 90)), H.AnglesToMatrix(vector(0, 90, 0))),
		[0,-1,0, 0,0,1, -1,0,0], "Rz90*Ry90")
	// general three-axis products against the nested reference
	local u = vector(20, -40, 75), v = vector(-110, 25, 10)
	MatClose(H.MatMul(H.AnglesToMatrix(u), H.AnglesToMatrix(v)), Flat(Mul(
		Mul(RZ(u.z), Mul(RY(u.y), RX(u.x))), Mul(RZ(v.z), Mul(RY(v.y), RX(v.x))))), "MatMul general")
	local mu = H.AnglesToMatrix(u), mv = H.AnglesToMatrix(v)
	local t = H.MatMulT(mu, mv)
	MatClose(H.MatMul(mu, t), mv, "MatMulT is the inverse: u * (u^T * v) == v")
	local alias = clone mu
	H.MatMul(alias, mv, alias)
	MatClose(alias, H.MatMul(mu, mv), "MatMul may write into its first operand")
})

// --- the HUD modes ---

local function Hud(cls, rot, spin = null, exact = false) {
	local inst = World.AddScript(World.NewObj("Marker"), cls)
	inst.rot_offset = rot
	inst.SpinBase = spin
	inst.spin = 0
	inst.rot_matrix = exact ? H.AnglesToMatrix(rot) : null
	inst.mA = array(9); inst.mB = array(9)
	return inst
}
local function Cam(b, p, h) { Object.Teleport(::PlayerID, vector(), vector(b, p, h)) }   // mock: Camera.GetFacing = player facing
local function Both(cls, rot, spin = null) {      // one frame of basic and of exact, same state
	local r = [Hud(cls, rot, spin).GetRotation(), Hud(cls, rot, spin, true).GetRotation()]
	return r
}

DTest("DHudObject: basic and exact agree where the Euler sum is exact", function () {
	local cams = [vector(0, 0, 0), vector(0, 40, 0), vector(0, -70, 200), vector(0, 25, 33)]
	foreach (c in cams) {
		Cam(c.x, c.y, c.z)
		foreach (rot in [vector(0, 0, 0), vector(35, 0, 0), vector(0, 50, 0), vector(-20, 0, 0)]) {
			local r = Both("DHudObject", rot)
			SameRot(r[0], r[1], "cam " + Str(c) + " rot " + Str(rot))
		}
	}
	Cam(15, 40, 90)                              // leaning: bank offsets stay exact
	local r = Both("DHudObject", vector(60, 0, 0))
	SameRot(r[0], r[1], "bank offset while leaning")
	Cam(0, 0, 123)                               // level camera: a heading offset is exact
	r = Both("DHudObject", vector(0, 0, 70))
	SameRot(r[0], r[1], "heading offset, level camera")
	local bi = Hud("DHudObject", vector(0, 0, 70), vector(0, 0, 3)), ei = Hud("DHudObject", vector(0, 0, 70), vector(0, 0, 3), true)
	for (local f = 0; f < 5; f++)
		SameRot(bi.GetRotation(), ei.GetRotation(), "heading spin, level camera, frame " + f)
})

DTest("DHudObject: heading offset while looking down - basic is wrong, exact is R(cam)*R(offset)", function () {
	Cam(0, 30, 200)
	local r = Both("DHudObject", vector(0, 0, 90))
	MatClose(H.AnglesToMatrix(r[1]), Flat(Mul(RY(30), RZ(90))), "exact = Ry(30)*Rz(90), heading cancelled by the parent")
	MatClose(H.AnglesToMatrix(r[0]), Flat(Mul(RZ(90), RY(30))), "basic = Rz(90)*Ry(30) - the offset turned around the vertical")
	AssertTrue(fabs(H.AnglesToMatrix(r[0])[6] - H.AnglesToMatrix(r[1])[6]) > 0.4, "the two modes really differ here")
})

DTest("DHudObject: exact spin turns around the object's own axis", function () {
	Cam(0, 30, 0)
	local inst = Hud("DHudObject", vector(0, 0, 90), vector(0, 0, 2), true)
	for (local f = 0; f < 10; f++) {
		local got = H.AnglesToMatrix(inst.GetRotation())
		MatClose(got, Flat(Mul(RY(30), Mul(RZ(90), RZ(2 * f)))), "frame " + f)
	}
	AssertEq(inst.spin, 10)
	inst.spin = 359
	inst.GetRotation()
	AssertEq(inst.spin, 0, "spin counter wraps at 360")
})

DTest("DHudCompass: basic and exact agree without spin and lean, for any Rotation", function () {
	foreach (c in [vector(0, 0, 0), vector(0, 35, 80), vector(0, -60, 250), vector(0, 89, 10)]) {
		Cam(c.x, c.y, c.z)
		foreach (rot in [vector(0, 0, 90), vector(0, 0, -45), vector(20, 40, 90), vector(-30, 15, 170)]) {
			local r = Both("DHudCompass", rot)
			SameRot(r[0], r[1], "cam " + Str(c) + " rot " + Str(rot))
		}
	}
	Cam(0, 20, 70)
	local r = Both("DHudCompass", vector(0, 0, 90), vector(0, 0, 4))   // spin about the same axis as the offset
	SameRot(r[0], r[1], "z spin with z offset")
	local inst = Hud("DHudCompass", vector(0, 0, 90), vector(0, 0, 4), true)
	inst.GetRotation()
	SameRot(inst.GetRotation(), vector(0, 0, 90 - 70 - 4), "compass spin turns the other way: offset - heading - spin")
})

DTest("DHudCompass exact: world orientation fixed under a heading-only parent, also while leaning", function () {
	// Independent of the formula: parent = Rz(camera heading) (the doc's assumption), world = parent * rel.
	foreach (c in [vector(0, 45, 0), vector(0, 45, 90), vector(0, -30, 222), vector(10, 0, 40), vector(-15, 30, 300)])
	foreach (rot in [vector(0, 0, 90), vector(20, 40, 90)]) {
		Cam(c.x, c.y, c.z)
		local world = H.MatMul(H.AnglesToMatrix(vector(0, 0, c.z)), H.AnglesToMatrix(Hud("DHudCompass", rot, null, true).GetRotation()))
		MatClose(world, H.AnglesToMatrix(rot), "world fixed, cam " + Str(c) + " rot " + Str(rot))
	}
	Cam(10, 0, 40)                                  // basic still subtracts the bank (original code, T-162)
	MatClose(H.AnglesToMatrix(Hud("DHudCompass", vector(0, 0, 90)).GetRotation()), Flat(Mul(RZ(50), RX(-10))), "basic = Euler <-10,0,50>")
})

DTest("DHudObject exact: fixed in view under a heading-only parent", function () {
	// parent = Rz(h); camera = R(b,p,h) = parent * R(b,p,0); the object seen from the camera must be R(rot)
	foreach (c in [vector(0, 60, 0), vector(0, 60, 90), vector(0, -40, 200), vector(12, 25, 33)])
	foreach (rot in [vector(0, 0, 45), vector(20, -35, 120)]) {
		Cam(c.x, c.y, c.z)
		local rel = H.AnglesToMatrix(Hud("DHudObject", rot, null, true).GetRotation())
		local world = H.MatMul(H.AnglesToMatrix(vector(0, 0, c.z)), rel)
		MatClose(H.MatMulT(H.AnglesToMatrix(c), world), H.AnglesToMatrix(rot), "in view, cam " + Str(c) + " rot " + Str(rot))
	}
})

DTest("DHudObject DoOn reads ExactRotation once and caches the offset matrix", function () {
	local o = World.NewObj("Marker")
	World.SetDN(o, "DHudObjectRotation=<0,0,90;DHudObjectExactRotation=1")
	local scale = DScript.ScaleToMaxSize
	DScript.ScaleToMaxSize = function (...) {}          // mock has no model bounding boxes
	local inst = World.AddScript(o, "DHudObject")
	inst.DoOn(inst.userparams(), World.NewObj("Marker"))
	local o2 = World.NewObj("Marker")
	World.SetDN(o2, "DHudObjectRotation=<0,0,90")
	local basic = World.AddScript(o2, "DHudObject")
	basic.DoOn(basic.userparams(), World.NewObj("Marker"))
	local o3 = World.NewObj("Marker")
	World.SetDN(o3, "DHudObjectSpin=2;DHudObjectExactRotation=1")   // a plain number Spin
	local num = World.AddScript(o3, "DHudObject")
	num.DoOn(num.userparams(), World.NewObj("Marker"))
	local o4 = World.NewObj("Marker")
	World.SetDN(o4, "DHudObjectSpin=2")                               // number Spin, basic mode
	local numb = World.AddScript(o4, "DHudObject")
	numb.DoOn(numb.userparams(), World.NewObj("Marker"))
	local o5 = World.NewObj("Marker")
	World.SetDN(o5, "DHudObjectRotation=<0,0,90;DHudObjectExactRotation=0")   // explicit 0
	local zero = World.AddScript(o5, "DHudObject")
	zero.DoOn(zero.userparams(), World.NewObj("Marker"))
	DScript.ScaleToMaxSize = scale

	Cam(0, 0, 0)
	num.GetRotation()
	SameRot(num.GetRotation(), vector(2, 2, 2), "number Spin = all three axes, also in exact mode")
	numb.GetRotation()
	local v = numb.GetRotation()
	AssertTrue(v.x == 2 && v.y == 2 && v.z == 2, "number Spin in basic mode: same as the original vector + number, got " + Str(v))
	AssertEq(zero.rot_matrix, null, "ExactRotation=0 is basic")

	AssertTrue(inst.rot_matrix != null, "exact mode cached R(Rotation)")
	MatClose(inst.rot_matrix, Flat(RZ(90)), "cached matrix")
	AssertEq(basic.rot_matrix, null, "default is basic")
	Cam(0, 30, 0)
	inst.FrameUpdate()
	SameRot(LinkTools.LinkGetData(inst.AttachLink, "rel rot"), H.MatrixToAngles(Flat(Mul(RY(30), RZ(90)))), "frame writes the exact rel rot")
	World.Reload()                                     // save/load: instance rebuilt, mode re-read on BeginScript
	AssertTrue(World.GetScript(o, "DHudObject").rot_matrix != null, "exact mode survives a reload")
})

DTest("DHudCompass DoOn: its default Rotation is in place before the exact matrix is built", function () {
	local o = World.NewObj("Marker")
	World.SetDN(o, "DHudCompassExactRotation=1")
	local scale = DScript.ScaleToMaxSize
	DScript.ScaleToMaxSize = function (...) {}
	local inst = World.AddScript(o, "DHudCompass")
	inst.DoOn(inst.userparams(), World.NewObj("Marker"))
	DScript.ScaleToMaxSize = scale
	MatClose(inst.rot_matrix, Flat(RZ(90)), "compass default <0,0,90> cached")
	Cam(0, 20, 30)
	SameRot(inst.GetRotation(), vector(0, 0, 60), "exact compass: Rz(-30)*Rz(90)")
})

// --- DObjectFaceTarget / DObjectPanTo ---

DTest("DObjectPanTo ExactRotation=1 pans to the composed end facing", function () {
	local viewer = World.NewObj("Marker"), target = World.NewObj("Marker", "DstPanTarget")
	Object.Teleport(viewer, vector(), vector())
	Object.Teleport(target, vector(4, 0, 4), vector())
	World.SetDN(viewer, "DObjectPanToTarget=DstPanTarget;DObjectPanToOffset=<0,0,-90;DObjectPanToSpeed=1000;DObjectPanToExactRotation=1")
	World.AddScript(viewer, "DObjectPanTo")
	World.Send(0, viewer, "TurnOn")                    // Speed 1000: snaps to the end facing on the first update
	SameRot(Property.Get(viewer, "PhysState", "Facing"), vector(45, 0, -90), "end facing R(face)*Rz(-90)")
})

DTest("DObjectPanTo ExactRotation=1 pans over several updates and caches R(Offset)", function () {
	local viewer = World.NewObj("Marker"), target = World.NewObj("Marker", "DstPanTarget2")
	Object.Teleport(viewer, vector(), vector())
	Object.Teleport(target, vector(4, 0, 4), vector())
	World.SetDN(viewer, "DObjectPanToTarget=DstPanTarget2;DObjectPanToOffset=<0,0,-90;DObjectPanToSpeed=10;DObjectPanToInterval=0.1;DObjectPanToExactRotation=1")
	local pan = World.AddScript(viewer, "DObjectPanTo")
	World.Send(0, viewer, "TurnOn")
	AssertEq(typeof pan.offset[0], "array", "R(Offset) built once in DoOn")
	local first = Object.Facing(viewer)
	AssertTrue((first - vector(45, 0, -90)).Length() > 1, "not there after one update: " + Str(first))
	World.Advance(5)
	SameRot(Object.Facing(viewer), vector(45, 0, -90), "end facing R(face)*Rz(-90) after the pan")
})

DTest("FacingTo: exact heading correction points the model's +y at a target above", function () {
	local from = World.NewObj("Marker"), to = World.NewObj("Marker")
	Object.Teleport(from, vector(), vector())
	Object.Teleport(to, vector(4, 0, 4), vector())
	local corr = vector(0, 0, -90)                    // model's front is its +y axis
	local ex = H.AnglesToMatrix(DObjectFaceTarget.FacingTo(from, to, corr, true))
	local s = sqrt(0.5)
	AssertTrue(fabs(ex[1] - s) < 1e-3 && fabs(ex[4]) < 1e-3 && fabs(ex[7] - s) < 1e-3, "exact: +y column points at the target")
	local bs = H.AnglesToMatrix(DObjectFaceTarget.FacingTo(from, to, corr, false))
	AssertTrue(fabs(bs[7]) < 1e-3, "basic: +y stays level (the old behaviour)")
	SameRot(DObjectFaceTarget.FacingTo(from, to, vector(0, 0, 0), true),
			DObjectFaceTarget.FacingTo(from, to, vector(0, 0, 0), false), "no correction: same")
	SameRot(DObjectFaceTarget.FacingTo(from, to, vector(25, 0, 0), true),
			DObjectFaceTarget.FacingTo(from, to, vector(25, 0, 0), false), "bank correction: same")
	AssertEq(typeof DObjectFaceTarget.FacingTo(from, to, 0, true), "vector", "scalar correction falls back to the sum")
})

DTest("DObjectFaceTarget ExactRotation=1 applies the composed facing", function () {
	local viewer = World.NewObj("Marker"), target = World.NewObj("Marker", "DstHudTarget")
	Object.Teleport(viewer, vector(), vector())
	Object.Teleport(target, vector(4, 0, 4), vector())
	World.SetDN(viewer, "DObjectFaceTargetTarget=DstHudTarget;DObjectFaceTargetOffset=<0,0,-90;DObjectFaceTargetExactRotation=1")
	World.AddScript(viewer, "DObjectFaceTarget")
	World.Send(0, viewer, "TurnOn")
	local m = H.AnglesToMatrix(Property.Get(viewer, "PhysState", "Facing"))
	AssertTrue(fabs(m[7] - sqrt(0.5)) < 1e-3, "+y tilted up towards the target")
})

DTest("T-163: kDegToRad is PI/180, so 90 deg is exactly a quarter turn", function () {
	AssertTrue(fabs(kDegToRad * 180 - PI) < 1e-5, "kDegToRad * 180 = " + (kDegToRad * 180))
	local m = H.AnglesToMatrix(vector(0, 90, 0))
	AssertTrue(fabs(m[0]) < 1e-5, "cos(90) is " + m[0] + " (3e-4 with the truncated 0.01745)")
	local back = H.MatrixToAngles(H.AnglesToMatrix(vector(10, 20, 30 + 720)))
	AssertTrue(fabs(Wrap(back.z - 30)) < 0.01, "two heading wraps come back on 30, got " + Str(back))
})
