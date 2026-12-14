-- EcosystemConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > EcosystemConfig
-- Ranch Phase 7: island ecosystems. Every biome has wild food plants that
-- players can forage (free food of that biome's diets) and a biome resource
-- that sometimes drops with it. Resources are saved and are used for
-- crafting in Ranch Phase 9.

local EcosystemConfig = {}

-- Seconds before the same player can forage the same plant again
EcosystemConfig.Cooldown = 120
EcosystemConfig.ForageMin = 2
EcosystemConfig.ForageMax = 4
EcosystemConfig.ResourceChance = 0.2
EcosystemConfig.MaxResource = 999

-- stylua: ignore
EcosystemConfig.Biomes = {
	Meadows  = { Plants = 6, Foods = { "carrot", "potato", "lettuce", "apple_slice" }, Resource = "lucky_clover", Color = Color3.fromRGB(90, 170, 70) },
	Fruit    = { Plants = 8, Foods = { "strawberry", "blueberry", "cherry_pair", "watermelon_slice", "pineapple_ring", "lemon_drop" }, Resource = "sun_pollen", Color = Color3.fromRGB(110, 190, 80) },
	Jungle   = { Plants = 8, Foods = { "banana_bunch", "bamboo_shoot", "spore_cap", "nectar" }, Resource = "jungle_vine", Color = Color3.fromRGB(40, 120, 50) },
	Coral    = { Plants = 8, Foods = { "seaweed", "fish_snack", "plankton" }, Resource = "pearl", Color = Color3.fromRGB(80, 170, 150) },
	Volcanic = { Plants = 8, Foods = { "ember_coal", "geode", "cactus_fruit" }, Resource = "magma_shard", Color = Color3.fromRGB(90, 70, 60) },
	Frozen   = { Plants = 8, Foods = { "snow_cone", "rain_drop", "meat_bone" }, Resource = "frost_crystal", Color = Color3.fromRGB(190, 225, 240) },
	Candy    = { Plants = 8, Foods = { "lollipop", "cocoa_bean", "sprinkles", "honeycomb", "rainbow_sugar", "milk_drop" }, Resource = "sugar_gem", Color = Color3.fromRGB(240, 150, 200) },
	Cosmic   = { Plants = 8, Foods = { "moon_dust", "star_candy", "spark_berry" }, Resource = "stardust_core", Color = Color3.fromRGB(70, 60, 130) },
}

-- Order for display
EcosystemConfig.BiomeOrder = { "Meadows", "Fruit", "Jungle", "Coral", "Volcanic", "Frozen", "Candy", "Cosmic" }

-- stylua: ignore
EcosystemConfig.Resources = {
	lucky_clover  = { Name = "Lucky Clover", Emoji = "🍀" },
	sun_pollen    = { Name = "Sun Pollen", Emoji = "🌻" },
	jungle_vine   = { Name = "Jungle Vine", Emoji = "🌱" },
	pearl         = { Name = "Pearl", Emoji = "🦪" },
	magma_shard   = { Name = "Magma Shard", Emoji = "🌋" },
	frost_crystal = { Name = "Frost Crystal", Emoji = "❄️" },
	sugar_gem     = { Name = "Sugar Gem", Emoji = "🍬" },
	stardust_core = { Name = "Stardust Core", Emoji = "🌠" },
}

EcosystemConfig.ResourceOrder = { "lucky_clover", "sun_pollen", "jungle_vine", "pearl", "magma_shard", "frost_crystal", "sugar_gem", "stardust_core" }

function EcosystemConfig.GetResource(id: any)
	return if type(id) == "string" then EcosystemConfig.Resources[id] else nil
end

return EcosystemConfig
