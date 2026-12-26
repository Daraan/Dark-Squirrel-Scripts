// T-217: DGoMissing finishes the marker with Object.EndCreate (the Object service has no EndContact).

DTest("T-217: frobbing creates a finished MissingLoot marker that calms down after 2 s", function () {
	local arch = World.NewArchetype("MissingLoot")
	local loot = World.NewObj("Marker")
	World.AddScript(loot, "DGoMissing")
	World.Send(0, loot, "FrobWorldEnd"); World.Pump()				// threw before OutOfPlace and the timer
	local s = World.GetScript(loot, "DGoMissing")
	AssertTrue(s.IsDataSet("OutOfPlace"))
	local marker = 0
	foreach (id, r in World.objs)
		if (id > 0 && id != loot && Object.Archetype(id) == arch) marker = id
	AssertTrue(marker != 0, "marker created")
	AssertEq(Property.Get(marker, "SuspObj", "Suspicious Type"), "blood")
	World.Advance(2.5)
	AssertEq(Property.Get(marker, "SuspObj", "Suspicious Type"), "missingloot")
})
