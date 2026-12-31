local _, ns = ...
local H = 3600

-- Spell IDs and Forever durations. Durations are only a fallback if the game returns nothing.
-- group = recipes that share one timer.
ns.SPELLS = {
	[17187]   = { recipe = { out = 12360, reagents = { {12359, 1}, {12363, 1} } }, prof = 171, group = "transmute", dur = 47 * H }, -- Arcanite
	[1317279] = { recipe = { out = 251290, reagents = { {251291, 1}, {248819, 1} } }, prof = 171, group = "transmute", dur = 47 * H }, -- Legionite
	[17559]   = { recipe = { out = 7078, reagents = { {7082, 1} } }, prof = 171, group = "transmute", dur = 23 * H }, -- Air to Fire
	[17560]   = { recipe = { out = 7076, reagents = { {7078, 1} } }, prof = 171, group = "transmute", dur = 23 * H }, -- Fire to Earth
	[17561]   = { recipe = { out = 7080, reagents = { {7076, 1} } }, prof = 171, group = "transmute", dur = 23 * H }, -- Earth to Water
	[17562]   = { recipe = { out = 7082, reagents = { {7080, 1} } }, prof = 171, group = "transmute", dur = 23 * H }, -- Water to Air
	[17563]   = { recipe = { out = 7080, reagents = { {12808, 1} } }, prof = 171, group = "transmute", dur = 23 * H }, -- Undeath to Water
	[17564]   = { recipe = { out = 12808, reagents = { {7080, 1} } }, prof = 171, group = "transmute", dur = 23 * H }, -- Water to Undeath
	[17565]   = { recipe = { out = 7076, reagents = { {12803, 1} } }, prof = 171, group = "transmute", dur = 23 * H }, -- Life to Earth
	[17566]   = { recipe = { out = 12803, reagents = { {7076, 1} } }, prof = 171, group = "transmute", dur = 23 * H }, -- Earth to Life
	[11479]   = { recipe = { out = 3577, reagents = { {3575, 1} } }, prof = 171, dur = H },      -- Iron to Gold
	[11480]   = { recipe = { out = 6037, reagents = { {3860, 1} } }, prof = 171, dur = H },      -- Mithril to Truesilver
	[25146]   = { prof = 171, dur = 600 },    -- Elemental Fire
	[18560]   = { recipe = { out = 14342, reagents = { {14256, 2} } }, prof = 197, dur = 95 * H }, -- Mooncloth
	[1225469] = { dur = 23 * H, cast = true }, -- Dedicated Study (Legacy perk)
}

ns.ITEMS = {
	[15846] = { key = "salt", dur = 71 * H, recipe = { out = 15409, reagents = { {8150, 1} } } }, -- Salt Shaker
}
