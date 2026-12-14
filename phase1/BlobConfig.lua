-- BlobConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > BlobConfig
-- The 64 foundation blob species, their categories and rarities.
-- Hybrids (two species fused together) are built from this data by RecipeBook.
--
-- Each foundation species has:
--   Id         short unique id, never change it once players have saved data
--   Name       display name ("Ice Cream" becomes "Ice Cream Blob")
--   Adjective  used when this species is the "flavour" in a hybrid name ("Frosty Cat Blob")
--   Rarity     Common, Uncommon, Rare, Epic, Legendary, Mythical or Divine
--   Color / Secondary  placeholder colours until real designs are made

local BlobConfig = {}

BlobConfig.RarityOrder = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical", "Divine" }

-- Income is cash per second for a foundation species of that rarity.
-- SpawnWeight is how often wild blobs of that rarity appear (bigger = more often).
BlobConfig.Rarities = {
	Common = { Income = 1, SpawnWeight = 100, Color = Color3.fromRGB(200, 200, 200) },
	Uncommon = { Income = 3, SpawnWeight = 35, Color = Color3.fromRGB(90, 220, 110) },
	Rare = { Income = 10, SpawnWeight = 10, Color = Color3.fromRGB(70, 150, 255) },
	Epic = { Income = 30, SpawnWeight = 3, Color = Color3.fromRGB(180, 90, 255) },
	Legendary = { Income = 100, SpawnWeight = 0.8, Color = Color3.fromRGB(255, 190, 40) },
	Mythical = { Income = 300, SpawnWeight = 0.2, Color = Color3.fromRGB(255, 80, 160) },
	Divine = { Income = 1000, SpawnWeight = 0.04, Color = Color3.fromRGB(255, 250, 200) },
}

-- Kept for older scripts: rarity name -> colour
BlobConfig.RarityColors = {}
for name, data in BlobConfig.Rarities do
	BlobConfig.RarityColors[name] = data.Color
end

BlobConfig.Categories = { "Elemental", "Fruit", "Animal", "Aquatic", "Food", "Nature", "Fantasy", "Cosmic" }

-- Hybrid income = (parent A income + parent B income) x this
BlobConfig.HybridIncomeMultiplier = 2.5

-- In hybrid names, the species from the category with the LOWEST number
-- becomes the noun ("Lemon Cat"), the other becomes the adjective.
BlobConfig.NounPriority = {
	Animal = 1,
	Aquatic = 1,
	Fantasy = 2,
	Fruit = 3,
	Food = 4,
	Nature = 5,
	Elemental = 6,
	Cosmic = 7,
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function species(id, name, adjective, emoji, category, rarity, color, secondary)
	return {
		Id = id,
		Name = name,
		Adjective = adjective,
		Emoji = emoji,
		Category = category,
		Rarity = rarity,
		Color = color,
		Secondary = secondary,
	}
end

-- stylua: ignore
BlobConfig.Foundations = {
	-- Elemental
	species("basic", "Basic", "Plain", "🟢", "Elemental", "Common", rgb(110, 220, 90), rgb(170, 255, 150)),
	species("aqua", "Aqua", "Aqua", "💧", "Elemental", "Common", rgb(60, 150, 255), rgb(150, 210, 255)),
	species("flame", "Flame", "Fiery", "🔥", "Elemental", "Common", rgb(255, 120, 40), rgb(255, 220, 90)),
	species("frost", "Frost", "Frosty", "❄️", "Elemental", "Uncommon", rgb(170, 235, 255), rgb(255, 255, 255)),
	species("earth", "Earth", "Rocky", "🪨", "Elemental", "Common", rgb(140, 100, 60), rgb(110, 180, 80)),
	species("wind", "Wind", "Breezy", "🌪️", "Elemental", "Uncommon", rgb(200, 240, 230), rgb(255, 255, 255)),
	species("lightning", "Lightning", "Electric", "⚡", "Elemental", "Rare", rgb(255, 235, 60), rgb(120, 160, 255)),
	species("lava", "Lava", "Molten", "🌋", "Elemental", "Rare", rgb(200, 50, 20), rgb(255, 160, 40)),
	-- Fruit
	species("apple", "Apple", "Apple", "🍎", "Fruit", "Common", rgb(230, 40, 50), rgb(90, 180, 60)),
	species("banana", "Banana", "Banana", "🍌", "Fruit", "Common", rgb(255, 225, 80), rgb(140, 100, 50)),
	species("strawberry", "Strawberry", "Strawberry", "🍓", "Fruit", "Common", rgb(240, 60, 80), rgb(80, 190, 70)),
	species("watermelon", "Watermelon", "Melon", "🍉", "Fruit", "Uncommon", rgb(60, 170, 70), rgb(255, 90, 100)),
	species("lemon", "Lemon", "Lemon", "🍋", "Fruit", "Common", rgb(255, 230, 60), rgb(255, 250, 180)),
	species("blueberry", "Blueberry", "Blueberry", "🫐", "Fruit", "Uncommon", rgb(70, 80, 200), rgb(150, 160, 255)),
	species("pineapple", "Pineapple", "Pineapple", "🍍", "Fruit", "Rare", rgb(250, 200, 50), rgb(70, 160, 60)),
	species("cherry", "Cherry", "Cherry", "🍒", "Fruit", "Uncommon", rgb(180, 20, 40), rgb(80, 150, 50)),
	-- Animal
	species("cat", "Cat", "Kitty", "🐱", "Animal", "Common", rgb(250, 170, 80), rgb(255, 240, 220)),
	species("dog", "Dog", "Puppy", "🐶", "Animal", "Common", rgb(200, 150, 100), rgb(120, 80, 50)),
	species("bunny", "Bunny", "Bunny", "🐰", "Animal", "Common", rgb(245, 235, 240), rgb(255, 170, 200)),
	species("fox", "Fox", "Foxy", "🦊", "Animal", "Uncommon", rgb(240, 120, 40), rgb(255, 255, 255)),
	species("bear", "Bear", "Bear", "🐻", "Animal", "Uncommon", rgb(140, 90, 50), rgb(200, 160, 120)),
	species("panda", "Panda", "Panda", "🐼", "Animal", "Rare", rgb(245, 245, 245), rgb(30, 30, 30)),
	species("monkey", "Monkey", "Monkey", "🐵", "Animal", "Uncommon", rgb(150, 100, 60), rgb(240, 200, 160)),
	species("tiger", "Tiger", "Tiger", "🐯", "Animal", "Rare", rgb(255, 150, 30), rgb(30, 30, 30)),
	-- Aquatic
	species("shark", "Shark", "Shark", "🦈", "Aquatic", "Rare", rgb(110, 140, 170), rgb(240, 240, 250)),
	species("octopus", "Octopus", "Octo", "🐙", "Aquatic", "Uncommon", rgb(230, 100, 150), rgb(255, 190, 210)),
	species("dolphin", "Dolphin", "Dolphin", "🐬", "Aquatic", "Uncommon", rgb(100, 170, 230), rgb(220, 240, 255)),
	species("turtle", "Turtle", "Turtle", "🐢", "Aquatic", "Common", rgb(90, 160, 80), rgb(160, 120, 60)),
	species("jellyfish", "Jellyfish", "Jelly", "🪼", "Aquatic", "Uncommon", rgb(240, 150, 255), rgb(200, 240, 255)),
	species("crab", "Crab", "Crabby", "🦀", "Aquatic", "Common", rgb(230, 80, 50), rgb(255, 180, 140)),
	species("axolotl", "Axolotl", "Axolotl", "🦎", "Aquatic", "Epic", rgb(255, 170, 200), rgb(255, 100, 150)),
	species("whale", "Whale", "Whale", "🐋", "Aquatic", "Epic", rgb(60, 90, 170), rgb(200, 220, 240)),
	-- Food
	species("chocolate", "Chocolate", "Chocolate", "🍫", "Food", "Common", rgb(120, 70, 40), rgb(240, 200, 160)),
	species("donut", "Donut", "Donut", "🍩", "Food", "Common", rgb(230, 180, 120), rgb(255, 120, 180)),
	species("pizza", "Pizza", "Pizza", "🍕", "Food", "Uncommon", rgb(250, 200, 90), rgb(220, 60, 40)),
	species("cookie", "Cookie", "Cookie", "🍪", "Food", "Common", rgb(210, 160, 100), rgb(90, 60, 40)),
	species("icecream", "Ice Cream", "Sundae", "🍦", "Food", "Uncommon", rgb(255, 240, 220), rgb(255, 170, 200)),
	species("honey", "Honey", "Honey", "🍯", "Food", "Uncommon", rgb(255, 190, 40), rgb(255, 230, 140)),
	species("marshmallow", "Marshmallow", "Fluffy", "🍡", "Food", "Rare", rgb(255, 245, 250), rgb(255, 200, 220)),
	species("candy", "Candy", "Candy", "🍬", "Food", "Common", rgb(255, 110, 190), rgb(120, 220, 255)),
	-- Nature
	species("flower", "Flower", "Flower", "🌸", "Nature", "Common", rgb(255, 160, 210), rgb(255, 230, 100)),
	species("mushroom", "Mushroom", "Mushroom", "🍄", "Nature", "Common", rgb(220, 60, 60), rgb(255, 250, 240)),
	species("cactus", "Cactus", "Prickly", "🌵", "Nature", "Uncommon", rgb(80, 170, 90), rgb(255, 120, 170)),
	species("bamboo", "Bamboo", "Bamboo", "🎋", "Nature", "Uncommon", rgb(150, 200, 80), rgb(90, 140, 50)),
	species("leaf", "Leaf", "Leafy", "🍃", "Nature", "Common", rgb(90, 200, 90), rgb(40, 130, 50)),
	species("moss", "Moss", "Mossy", "🌿", "Nature", "Common", rgb(100, 140, 60), rgb(170, 200, 110)),
	species("crystal", "Crystal", "Crystal", "💎", "Nature", "Epic", rgb(150, 240, 255), rgb(220, 180, 255)),
	species("cloud", "Cloud", "Cloudy", "☁️", "Nature", "Rare", rgb(240, 245, 255), rgb(180, 210, 255)),
	-- Fantasy
	species("dragon", "Dragon", "Dragon", "🐉", "Fantasy", "Legendary", rgb(60, 170, 90), rgb(255, 200, 60)),
	species("unicorn", "Unicorn", "Unicorn", "🦄", "Fantasy", "Epic", rgb(255, 240, 255), rgb(200, 150, 255)),
	species("ghost", "Ghost", "Ghostly", "👻", "Fantasy", "Rare", rgb(230, 235, 255), rgb(150, 160, 220)),
	species("demon", "Demon", "Demonic", "😈", "Fantasy", "Epic", rgb(170, 30, 50), rgb(60, 10, 20)),
	species("angel", "Angel", "Angelic", "😇", "Fantasy", "Legendary", rgb(255, 255, 240), rgb(255, 215, 90)),
	species("fairy", "Fairy", "Fairy", "🧚", "Fantasy", "Rare", rgb(200, 255, 220), rgb(255, 170, 240)),
	species("phoenix", "Phoenix", "Phoenix", "🐦", "Fantasy", "Legendary", rgb(255, 90, 30), rgb(255, 220, 60)),
	species("slimeking", "Slime King", "Royal", "👑", "Fantasy", "Mythical", rgb(120, 230, 90), rgb(255, 210, 60)),
	-- Cosmic
	species("moon", "Moon", "Lunar", "🌙", "Cosmic", "Epic", rgb(220, 225, 240), rgb(140, 150, 190)),
	species("sun", "Sun", "Solar", "☀️", "Cosmic", "Legendary", rgb(255, 210, 60), rgb(255, 140, 30)),
	species("star", "Star", "Starry", "⭐", "Cosmic", "Rare", rgb(255, 240, 120), rgb(255, 255, 255)),
	species("galaxy", "Galaxy", "Cosmic", "🌌", "Cosmic", "Legendary", rgb(70, 30, 130), rgb(200, 150, 255)),
	species("void", "Void", "Void", "🕳️", "Cosmic", "Mythical", rgb(20, 15, 30), rgb(160, 60, 255)),
	species("cosmic", "Cosmic", "Astral", "🪐", "Cosmic", "Mythical", rgb(30, 40, 110), rgb(255, 120, 220)),
	species("meteor", "Meteor", "Meteor", "☄️", "Cosmic", "Epic", rgb(120, 90, 80), rgb(255, 140, 40)),
	species("eclipse", "Eclipse", "Eclipse", "🌑", "Cosmic", "Divine", rgb(15, 15, 20), rgb(255, 200, 80)),
}

-- The 16-species prototype. Only these spawn while SpawnConfig.UsePrototypeSpecies is true.
BlobConfig.PrototypeSpecies = {
	"basic", "aqua", "flame", "frost",
	"lemon", "strawberry", "banana",
	"cat", "bunny", "monkey",
	"shark",
	"chocolate", "honey",
	"flower",
	"dragon", "galaxy",
}

-- Index of a rarity (Common = 1 ... Divine = 7)
function BlobConfig.GetRarityIndex(rarity: string): number
	for index, name in BlobConfig.RarityOrder do
		if name == rarity then
			return index
		end
	end
	return 1
end

return BlobConfig
