-- BiomeConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > BiomeConfig
-- The eight biomes of Blob Island. Blob Meadows (with the sanctuaries) is
-- in the middle; the others surround it and are unlocked with cash at the
-- entrance on their path. Each biome has its own species; together they
-- cover all 64 foundation species. Where each biome is on the island is in
-- WorldConfig.
--
-- Cost and MaxWild are starting guesses: balance them after playtesting.

export type Biome = {
	Id: string,
	Name: string,
	Icon: string,
	Cost: number,
	MaxWild: number, -- most wild blobs in this biome at once
	Description: string,
	Families: string, -- example blobs, shown on the unlock screen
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
		Ground = Color3.fromRGB(110, 200, 90),
		Accent = Color3.fromRGB(255, 240, 120),
		Material = Enum.Material.Grass,
		Description = "Rolling green hills around the sanctuary. Every blob keeper starts here.",
		Families = "Basic, Aqua, Cat, Dog, Bunny",
		Species = { "basic", "aqua", "cat", "dog", "bunny", "fox", "bear", "flower" },
	},
	{
		Id = "Fruit",
		Name = "Fruit Paradise",
		Icon = "🍓",
		Cost = 2500,
		MaxWild = 10,
		Ground = Color3.fromRGB(150, 225, 110),
		Accent = Color3.fromRGB(255, 120, 150),
		Material = Enum.Material.LeafyGrass,
		Description = "Colourful orchards of giant fruit trees, berry bushes and little streams.",
		Families = "Apple, Banana, Strawberry, Lemon, Watermelon",
		Species = { "apple", "banana", "strawberry", "watermelon", "lemon", "blueberry", "pineapple", "cherry" },
	},
	{
		Id = "Jungle",
		Name = "Wild Jungle",
		Icon = "🌴",
		Cost = 15000,
		MaxWild = 10,
		Ground = Color3.fromRGB(60, 140, 60),
		Accent = Color3.fromRGB(120, 200, 80),
		Material = Enum.Material.Mud,
		Description = "A dense jungle of tall trees, bamboo, giant mushrooms and hidden ruins.",
		Families = "Monkey, Tiger, Panda, Mushroom, Bamboo",
		Species = { "monkey", "tiger", "panda", "mushroom", "bamboo", "leaf", "moss", "cactus" },
	},
	{
		Id = "Coral",
		Name = "Coral Coast",
		Icon = "🐚",
		Cost = 75000,
		MaxWild = 10,
		Ground = Color3.fromRGB(240, 220, 160),
		Accent = Color3.fromRGB(255, 120, 170),
		Material = Enum.Material.Sand,
		Description = "Sandy beaches, coral reefs, warm lagoons and rocky islets.",
		Families = "Shark, Octopus, Turtle, Dolphin, Axolotl",
		Species = { "shark", "octopus", "dolphin", "turtle", "jellyfish", "crab", "axolotl", "whale" },
	},
	{
		Id = "Volcanic", -- id kept for saved data
		Name = "Ember Valley",
		Icon = "🌋",
		Cost = 250000,
		MaxWild = 10,
		Ground = Color3.fromRGB(70, 55, 55),
		Accent = Color3.fromRGB(255, 120, 40),
		Material = Enum.Material.Basalt,
		Description = "Volcanic mountains, glowing crystals and rivers of lava.",
		Families = "Flame, Lava, Earth, Dragon, Phoenix",
		Species = { "flame", "lava", "earth", "lightning", "dragon", "phoenix", "demon" },
	},
	{
		Id = "Frozen",
		Name = "Frozen Highlands",
		Icon = "❄️",
		Cost = 1000000,
		MaxWild = 10,
		Ground = Color3.fromRGB(235, 245, 255),
		Accent = Color3.fromRGB(140, 210, 255),
		Material = Enum.Material.Snow,
		Description = "Snowy mountains, ice caves, frozen waterfalls and blue crystals.",
		Families = "Frost, Wind, Crystal, Cloud, Ghost",
		Species = { "frost", "wind", "crystal", "cloud", "ghost", "angel" },
	},
	{
		Id = "Candy",
		Name = "Candy Kingdom",
		Icon = "🍭",
		Cost = 5000000,
		MaxWild = 10,
		Ground = Color3.fromRGB(255, 190, 220),
		Accent = Color3.fromRGB(120, 220, 255),
		Material = Enum.Material.Salt,
		Description = "Marshmallow hills, chocolate rivers, giant donuts and candy cane trees.",
		Families = "Chocolate, Donut, Cookie, Ice Cream, Candy",
		Species = { "chocolate", "donut", "pizza", "cookie", "icecream", "honey", "marshmallow", "candy" },
	},
	{
		Id = "Cosmic",
		Name = "Cosmic Peaks",
		Icon = "🌌",
		Cost = 25000000,
		MaxWild = 10,
		Ground = Color3.fromRGB(60, 45, 110),
		Accent = Color3.fromRGB(180, 130, 255),
		Material = Enum.Material.Slate,
		Description = "The island's highest peaks: floating rocks, star crystals and ancient temples.",
		Families = "Galaxy, Void, Cosmic, Meteor, Unicorn",
		Species = { "moon", "sun", "star", "galaxy", "void", "cosmic", "meteor", "eclipse", "unicorn", "fairy", "slimeking" },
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

-- Old biome ids from saved data, mapped to the biome that replaced them
BiomeConfig.Renamed = {
	Mystic = "Frozen",
}

function BiomeConfig.Get(id: string): Biome?
	return byId[id]
end

-- The biome a foundation species lives in, or nil
function BiomeConfig.GetBiomeOf(speciesId: string): string?
	return biomeOfSpecies[speciesId]
end

return BiomeConfig
