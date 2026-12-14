-- RecipeConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > RecipeConfig
-- Handcrafted fusion recipes. Every pair of different foundation species
-- already has a procedural recipe; entries here replace those for the
-- combinations you want to be special.
--
-- Ingredient order never matters: A + B is the same as B + A.
-- Each entry needs A and B (foundation ids from BlobConfig) and EITHER:
--   Result = "<foundation id>"   the fusion makes an existing foundation species
--   Name = "..."                  the fusion makes a hybrid with this name
-- Optional for hybrids: Rarity, Income, Emoji.

local RecipeConfig = {}

RecipeConfig.Recipes = {
	{ A = "basic", B = "aqua", Result = "frost" },
	{ A = "basic", B = "flame", Result = "lava" },
	{ A = "aqua", B = "flame", Name = "Steam Blob", Emoji = "♨️" },
	{ A = "lemon", B = "aqua", Name = "Lemonade Blob", Emoji = "🍋" },
	{ A = "strawberry", B = "chocolate", Name = "Chocolate Strawberry Blob" },
	{ A = "cat", B = "flame", Name = "Fire Cat Blob" },
	{ A = "bunny", B = "frost", Name = "Snow Bunny Blob" },
	{ A = "dragon", B = "galaxy", Name = "Cosmic Dragon Blob", Rarity = "Mythical" },
	{ A = "banana", B = "monkey", Name = "Banana Monkey Blob" },
	{ A = "shark", B = "crystal", Name = "Crystal Shark Blob" },
	{ A = "honey", B = "flower", Name = "Honey Bee Blob", Emoji = "🐝" },
	{ A = "void", B = "sun", Result = "eclipse" },
	{ A = "cat", B = "lemon", Name = "Lemon Cat Blob" },
	{ A = "dragon", B = "strawberry", Name = "Strawberry Dragon Blob" },
	{ A = "shark", B = "flame", Name = "Magma Shark Blob" },
	{ A = "bunny", B = "chocolate", Name = "Chocolate Bunny Blob" },
	{ A = "panda", B = "galaxy", Name = "Cosmic Panda Blob" },
	{ A = "apple", B = "ghost", Name = "Haunted Apple Blob" },
	{ A = "watermelon", B = "turtle", Name = "Melon Turtle Blob" },
}

return RecipeConfig
