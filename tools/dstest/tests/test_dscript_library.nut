// The ::DScript library table -- stateless helpers.

DTest("DivideAtNext splits at the first separator only", function () {
	local r = DScript.DivideAtNext("a%b%c", "%")
	AssertEq(r[0], "a"); AssertEq(r[1], "b%c")
	r = DScript.DivideAtNext("nosep", "%")
	AssertEq(r[0], "nosep"); AssertEq(r[1], "")
	r = DScript.DivideAtNext("a%b", "%", true)
	AssertEq(r[1], "%b", "include=true keeps the separator")
})

DTest("GetAllDescendants walks the MetaProp hierarchy", function () {
	local arch = World.NewArchetype("DstLibArch")
	local sub = World.NewArchetype("DstLibSub", arch)
	local a = World.NewObj(arch), b = World.NewObj(sub), c = World.NewObj(sub)
	local all = []
	DScript.GetAllDescendants(arch, all)
	AssertEq(all.len(), 3)
	AssertContains(all, a); AssertContains(all, b); AssertContains(all, c)
	local direct = []
	DScript.GetAllDescendants(arch, direct, false)
	AssertEq(direct.len(), 1, "allowInherit=false stops at direct concrete children")
	local filtered = []
	DScript.GetAllDescendants(arch, filtered, true, @(id) id != b)
	AssertEq(filtered.len(), 2, "filterfunc drops b")
})

DTest("T-242: GetAllDescendants returns each object once, first-seen order", function () {
	local mp = World.NewArchetype("DstLibIsLoot")				// meta property (negative id)
	local treasure = World.NewArchetype("DstLibTreasure")
	local gem = World.NewArchetype("DstLibGem", treasure)
	Object.AddMetaProperty(treasure, mp)						// on two archetypes of one chain
	Object.AddMetaProperty(gem, mp)
	local g1 = World.NewObj(gem), g2 = World.NewObj(gem)
	Object.AddMetaProperty(g1, mp)								// and on the object itself
	local all = []
	DScript.GetAllDescendants(mp, all)
	AssertEq(all.len(), 2, "each gem once, not once per inheritance path")
	AssertContains(all, g1); AssertContains(all, g2)
	AssertEq(all[0], g1, "first-seen order: g1 (reached first via Treasure>Gem) stays first")
	local sum = 0
	DScript.GetAllDescendants(mp, null, true, function(id){ sum++; return false })
	AssertEq(sum, 2, "filterfunc (LootSounds) sees each object once")
})

DTest("GetObjectName: own name, else archetype name", function () {
	local arch = World.NewArchetype("DstLibCrate")
	local named = World.NewObj(arch, "SpecialCrate")
	local anon = World.NewObj(arch)
	AssertEq(DScript.GetObjectName(named), "SpecialCrate")
	AssertEq(DScript.GetObjectName(anon), "DstLibCrate")
})

DTest("ObjectsInPath follows a link chain", function () {
	local a = World.NewObj("Marker"), b = World.NewObj("Marker"), c = World.NewObj("Marker")
	Link.Create("TPath", a, b)
	Link.Create("TPath", b, c)
	local set = [a]
	DScript.ObjectsInPath("TPath", set)
	AssertEq(set.len(), 3)
	AssertEq(set[1], b); AssertEq(set[2], c)
})

DTest("VectorBetween without camera is a plain difference", function () {
	local a = World.NewObj("Marker"), b = World.NewObj("Marker")
	Object.Teleport(a, vector(1, 1, 1), vector())
	Object.Teleport(b, vector(4, 5, 6), vector())
	local v = DScript.VectorBetween(a, b, false)
	AssertEq(v.x, 3.0); AssertEq(v.y, 4.0); AssertEq(v.z, 5.0)
})
