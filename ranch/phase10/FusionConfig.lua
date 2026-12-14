-- FusionConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > FusionConfig
-- Advanced fusion (generations 3 to 6) and Fusion Lab settings.
--
-- Generation 1 = wild (foundation) species, generation 2 = two different
-- foundation species (the 2,016 procedural recipes in RecipeBook).
-- Generations 3 to 6 come ONLY from the curated recipes below; any other
-- hybrid combination simply doesn't fuse. Add new recipes in updates: never
-- change or remove an Id once players may own it.
--
-- Each recipe:
--   Id          unique, lower case; the species id becomes "adv:<Id>"
--   Name, Emoji display
--   Generation  3 (hybrid + foundation), 4 (hybrid + hybrid), 5 (secret)
--               or 6 (Primordial: needs the Primordial Lab research)
--   A, B        ingredients. A foundation id ("sun"), a generation-2 hybrid
--               written as its two foundation parents ({ "lemon", "cat" }),
--               or another advanced recipe ("adv:solar_lemon_cat")
--   Rarity      optional: defaults to one tier above the rarer ingredient
--   Income      optional: defaults to (A + B) x GenerationIncome[Generation]
--   Color, Secondary  optional: default to the ingredients' colours

local FusionConfig = {}

-- Cash cost to fuse, by the RESULT's rarity
FusionConfig.CostByRarity = {
	Common = 0,
	Uncommon = 10,
	Rare = 50,
	Epic = 250,
	Legendary = 1500,
	Mythical = 10000,
	Divine = 75000,
}

-- Income multiplier for advanced results: (ingredient A + ingredient B) x this
FusionConfig.GenerationIncome = {
	[3] = 3,
	[4] = 3.5,
	[5] = 5,
	[6] = 2, -- Gen 5 parents are already huge earners (tune in Phase 10)
}

-- Minimum cash cost by generation (used when higher than the rarity cost)
-- Phase 10 balance: a Gen 4-6 blob earns its fusion cost back in about
-- 1-3 minutes (Gen 5 used to cost $75K but earns ~$80K/s with gems)
FusionConfig.GenerationCost = {
	[3] = 50000,
	[4] = 500000,
	[5] = 5000000,
	[6] = 50000000,
}

-- How many past fusions the history keeps per player (saved)
FusionConfig.HistorySize = 25

-- stylua: ignore
FusionConfig.Recipes = {
	-- Generation 3: hybrid + foundation
	{ Id = "solar_lemon_cat", Name = "Solar Lemon Cat Blob", Emoji = "🌞🍋🐱", Generation = 3, A = { "lemon", "cat" }, B = "sun" },
	{ Id = "thunder_steam", Name = "Thunder Steam Blob", Emoji = "⛈️", Generation = 3, A = { "aqua", "flame" }, B = "lightning" },
	{ Id = "sugar_berry_bunny", Name = "Sugar Berry Bunny Blob", Emoji = "🍬🍓🐰", Generation = 3, A = { "strawberry", "bunny" }, B = "candy" },
	{ Id = "tropical_banana_monkey", Name = "Tropical Banana Monkey Blob", Emoji = "🍍🍌🐵", Generation = 3, A = { "banana", "monkey" }, B = "pineapple" },
	{ Id = "tidal_shock_shark", Name = "Tidal Shock Shark Blob", Emoji = "🌊⚡🦈", Generation = 3, A = { "lightning", "shark" }, B = "aqua" },
	{ Id = "magma_fire_dragon", Name = "Magma Fire Dragon Blob", Emoji = "🌋🔥🐉", Generation = 3, A = { "flame", "dragon" }, B = "lava" },
	{ Id = "nectar_fairy_blossom", Name = "Nectar Fairy Blossom Blob", Emoji = "🍯🌸🧚", Generation = 3, A = { "flower", "fairy" }, B = "honey" },
	{ Id = "starry_moon_cat", Name = "Starry Moon Cat Blob", Emoji = "⭐🌙🐱", Generation = 3, A = { "moon", "cat" }, B = "star" },

	-- Generation 4: hybrid + hybrid
	{ Id = "celestial_fire_cat", Name = "Celestial Fire Cat Blob", Emoji = "🌌🔥🐱", Generation = 4, A = { "flame", "cat" }, B = { "sun", "moon" } },
	{ Id = "astral_phoenix_dragon", Name = "Astral Phoenix Dragon Blob", Emoji = "✨🐦‍🔥🐉", Generation = 4, A = { "dragon", "galaxy" }, B = { "phoenix", "flame" } },
	{ Id = "dreamy_starlight_unicorn", Name = "Dreamy Starlight Unicorn Blob", Emoji = "💫🦄", Generation = 4, A = { "unicorn", "candy" }, B = { "fairy", "star" } },
	{ Id = "abyssal_horror", Name = "Abyssal Horror Blob", Emoji = "🕳️🐙👻", Generation = 4, A = { "octopus", "void" }, B = { "ghost", "demon" } },
	{ Id = "jungle_king_panda", Name = "Jungle King Panda Blob", Emoji = "👑🐼🐯", Generation = 4, A = { "panda", "bamboo" }, B = { "tiger", "leaf" } },

	-- Generation 5: secret recipes
	{ Id = "eternal_cat", Name = "Eternal Cat Blob", Emoji = "♾️🐱", Generation = 5, A = "adv:celestial_fire_cat", B = "adv:solar_lemon_cat", Rarity = "Divine" },
	{ Id = "eclipse_dragon_emperor", Name = "Eclipse Dragon Emperor Blob", Emoji = "🌑👑🐉", Generation = 5, A = "adv:astral_phoenix_dragon", B = "eclipse", Rarity = "Divine" },
	{ Id = "chaos_unicorn", Name = "Chaos Unicorn Blob", Emoji = "🌀🦄", Generation = 5, A = "adv:abyssal_horror", B = "adv:dreamy_starlight_unicorn", Rarity = "Divine" },

	-- Generation 6: Primordial (Ranch Phase 5, needs the Primordial Lab research)
	{ Id = "primordial_genesis", Name = "Primordial Genesis Blob", Emoji = "🌅🧬", Generation = 6, A = "adv:eternal_cat", B = "adv:chaos_unicorn", Rarity = "Divine" },
	{ Id = "primordial_eclipse", Name = "Primordial Eclipse Blob", Emoji = "🌘🧬", Generation = 6, A = "adv:eclipse_dragon_emperor", B = "adv:eternal_cat", Rarity = "Divine" },
	{ Id = "primordial_chaos", Name = "Primordial Chaos Blob", Emoji = "🌀🧬", Generation = 6, A = "adv:chaos_unicorn", B = "adv:eclipse_dragon_emperor", Rarity = "Divine" },
}

function FusionConfig.GetCost(rarity: string, generation: number?): number
	local cost = FusionConfig.CostByRarity[rarity] or 0
	local floor = generation and FusionConfig.GenerationCost[generation]
	if floor and floor > cost then
		cost = floor
	end
	return cost
end

return FusionConfig
