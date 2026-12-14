-- BiomeConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > BiomeConfig
-- The eight biomes. Blob Meadows is the starting island; the others are
-- islands around it, reached by bridges with a gate that opens once the
-- player has unlocked that biome with cash. Each biome has its own species;
-- together they cover all 64 foundation species.
--
-- Cost and MaxWild are starting guesses: balance them after playtesting.
-- Angle is where the biome's island sits around the main island (degrees,
-- 0 = +X). It is only used by the Phase 5 map script.

export type Biome = {
	Id: string,
	Name: string,
	Icon: string,
	Cost: number,
	MaxWild: number, -- most wild blobs in this biome at once
	Angle: number?,
	Ground: Color3,
	Accent: Color3,
	Material: Enum.Material,
	Species: { string },
}

local BiomeConfig = {}

BiomeConfig.Start = "Meadows" -- every player owns this one

BiomeConfig.List = {
	{
		Id = "Meadows",
		Name = "Blob Meadows",
		Icon = "🌼",
		Cost = 0,
		MaxWild = 14,
		Angle = nil,
		Ground = Color3.fromRGB(110, 200, 90),
		Accent = Color3.fromRGB(255, 240, 120),
		Material = Enum.Material.Grass,
		Species = { "basic", "aqua", "cat", "dog", "bunny", "fox", "bear", "wind" },
	},
	{
		Id = "Fruit",
		Name = "Fruit Paradise",
		Icon = "🍓",
		Cost = 2500,
		MaxWild = 8,
		Angle = 22.5,
		Ground = Color3.fromRGB(150, 225, 110),
		Accent = Color3.fromRGB(255, 120, 150),
		Material = Enum.Material.Grass,
		Species = { "apple", "banana", "strawberry", "watermelon", "lemon", "blueberry", "pineapple", "cherry" },
	},
	{
		Id = "Jungle",
		Name = "Wild Jungle",
		Icon = "🌴",
		Cost = 15000,
		MaxWild = 8,
		Angle = 67.5,
		Ground = Color3.fromRGB(60, 140, 60),
		Accent = Color3.fromRGB(40, 100, 45),
		Material = Enum.Material.LeafyGrass,
		Species = { "monkey", "tiger", "panda", "mushroom", "bamboo", "leaf", "moss", "flower", "cactus" },
	},
	{
		Id = "Coral",
		Name = "Coral Kingdom",
		Icon = "🐚",
		Cost = 75000,
		MaxWild = 8,
		Angle = 112.5,
		Ground = Color3.fromRGB(240, 220, 160),
		Accent = Color3.fromRGB(255, 120, 140),
		Material = Enum.Material.Sand,
		Species = { "shark", "octopus", "dolphin", "turtle", "jellyfish", "crab", "axolotl", "whale" },
	},
	{
		Id = "Volcanic",
		Name = "Volcanic Valley",
		Icon = "🌋",
		Cost = 250000,
		MaxWild = 8,
		Angle = 157.5,
		Ground = Color3.fromRGB(70, 55, 55),
		Accent = Color3.fromRGB(255, 100, 30),
		Material = Enum.Material.Basalt,
		Species = { "flame", "lava", "lightning", "earth", "dragon", "phoenix" },
	},
	{
		Id = "Candy",
		Name = "Candy Kingdom",
		Icon = "🍭",
		Cost = 1000000,
		MaxWild = 8,
		Angle = 202.5,
		Ground = Color3.fromRGB(255, 190, 220),
		Accent = Color3.fromRGB(120, 220, 255),
		Material = Enum.Material.SmoothPlastic,
		Species = { "chocolate", "donut", "pizza", "cookie", "icecream", "honey", "marshmallow", "candy" },
	},
	{
		Id = "Mystic",
		Name = "Mystic Realm",
		Icon = "🔮",
		Cost = 10000000,
		MaxWild = 8,
		Angle = 247.5,
		Ground = Color3.fromRGB(120, 90, 180),
		Accent = Color3.fromRGB(200, 160, 255),
		Material = Enum.Material.Grass,
		Species = { "unicorn", "ghost", "demon", "angel", "fairy", "slimeking", "crystal", "frost" },
	},
	{
		Id = "Cosmic",
		Name = "Cosmic Dimension",
		Icon = "🌌",
		Cost = 100000000,
		MaxWild = 8,
		Angle = 292.5,
		Ground = Color3.fromRGB(30, 30, 70),
		Accent = Color3.fromRGB(160, 120, 255),
		Material = Enum.Material.Slate,
		Species = { "moon", "sun", "star", "galaxy", "void", "cosmic", "meteor", "eclipse", "cloud" },
	},
} :: { Biome }

local byId: { [string]: Biome } = {}
local biomeOfSpecies: { [string]: string } = {}
for _, biome in BiomeConfig.List do
	byId[biome.Id] = biome
	for _, speciesId in biome.Species do
		assert(not biomeOfSpecies[speciesId], "BiomeConfig: " .. speciesId .. " is in two biomes")
		biomeOfSpecies[speciesId] = biome.Id
	end
end

function BiomeConfig.Get(id: string): Biome?
	return byId[id]
end

-- The biome a foundation species lives in, or nil
function BiomeConfig.GetBiomeOf(speciesId: string): string?
	return biomeOfSpecies[speciesId]
end

return BiomeConfig
