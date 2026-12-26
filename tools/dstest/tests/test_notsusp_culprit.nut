// T-254: DNotSuspAI.OnDamage resolved [culprit] from the sender of the last message instead of
// the damage culprit, so player damage did not end the disguise.

// undercover AI: saved team 3, currently 0
local function UndercoverAI() {
	local ai = World.NewObj("Marker")
	Property.SetSimple(ai, "AI_Team", 3)
	World.AddScript(ai, "DNotSuspAI")
	Property.SetSimple(ai, "AI_Team", 0)
	return ai
}

local function Hit(ai, lastSender, culprit) {
	World.Send(lastSender, ai, "Poke")
	World.SendSpecial("Damage", 0, ai, { kind = 0, damage = 1, culprit = culprit })
	World.Pump()
	return Property.Get(ai, "AI_Team")
}

DTest("T-254: player damage ends the disguise", function () {
	AssertEq(Hit(UndercoverAI(), World.NewObj("Marker"), ::PlayerID), 3)
})

DTest("T-254: damage by an object the player is CulpableFor ends the disguise", function () {
	local arrow = World.NewObj("Arrow")
	Link.Create("CulpableFor", ::PlayerID, arrow)
	AssertEq(Hit(UndercoverAI(), World.NewObj("Marker"), arrow), 3)
})

DTest("T-254: damage by someone else keeps it, even after a message from the player", function () {
	AssertEq(Hit(UndercoverAI(), ::PlayerID, World.NewObj("Marker")), 0)
})
