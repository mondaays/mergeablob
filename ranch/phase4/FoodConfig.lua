-- FoodConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > FoodConfig
-- Ranch Phase 4: every food item, its food group (diet), price at the Food
-- Stand and whether it can grow in a ranch Food Garden. Blobs eat any food of
-- their diet; their favourite food (SpeciesConfig) gives double gems.

local FoodConfig = {}

FoodConfig.MaxPerFood = 99 -- most of one food a player can hold
FoodConfig.Garden = {
	Beds = 3,
	GrowSeconds = 20, -- one food every 20 seconds per bed
	MaxStored = 12, -- a bed holds this many before you harvest
	DefaultCrops = { "carrot", "apple_slice", "lettuce" },
}

-- Meal effects
FoodConfig.Meal = {
	Fullness = 40, -- fullness gained per meal
	Happiness = 5, -- small happiness boost
	FavouriteGemMultiplier = 2,
}

-- id = { Name, Emoji, Diet, Price, Garden }
local F = {
	-- Fruit
	apple_slice = { "Apple Slice", "🍎", "Fruit", 8, true },
	banana_bunch = { "Banana Bunch", "🍌", "Fruit", 10, true },
	strawberry = { "Strawberry", "🍓", "Fruit", 10, true },
	blueberry = { "Blueberries", "🔵", "Fruit", 12, true },
	lemon_drop = { "Lemon Drop", "🍋", "Fruit", 12, false },
	cherry_pair = { "Cherry Pair", "🍒", "Fruit", 15, false },
	watermelon_slice = { "Watermelon Slice", "🍉", "Fruit", 15, false },
	pineapple_ring = { "Pineapple Ring", "🍍", "Fruit", 20, false },
	-- Veggie
	carrot = { "Carrot", "🥕", "Veggie", 8, true },
	potato = { "Potato", "🥔", "Veggie", 8, true },
	lettuce = { "Lettuce", "🥬", "Veggie", 8, true },
	tomato = { "Tomato", "🍅", "Veggie", 10, true },
	seaweed = { "Seaweed", "🌿", "Veggie", 15, false },
	bamboo_shoot = { "Bamboo Shoot", "🎋", "Veggie", 15, false },
	cactus_fruit = { "Cactus Fruit", "🌵", "Veggie", 20, false },
	spore_cap = { "Spore Cap", "🍄", "Veggie", 25, false },
	nectar = { "Flower Nectar", "🌼", "Veggie", 25, false },
	-- Protein
	fish_snack = { "Fish Snack", "🐟", "Protein", 15, false },
	meat_bone = { "Meaty Bone", "🍖", "Protein", 15, false },
	-- Sweets
	lollipop = { "Lollipop", "🍭", "Sweets", 12, false },
	cocoa_bean = { "Cocoa Bean", "🍫", "Sweets", 12, false },
	milk_drop = { "Milk Drop", "🥛", "Sweets", 12, false },
	sprinkles = { "Sprinkles", "🧁", "Sweets", 15, false },
	honeycomb = { "Honeycomb", "🍯", "Sweets", 20, false },
	snow_cone = { "Snow Cone", "🍧", "Sweets", 20, false },
	rainbow_sugar = { "Rainbow Sugar", "🌈", "Sweets", 40, false },
	-- Minerals
	ember_coal = { "Ember Coal", "🔥", "Minerals", 20, false },
	spark_berry = { "Spark Berry", "⚡", "Minerals", 20, false },
	geode = { "Geode", "💠", "Minerals", 30, false },
	-- Stardust
	rain_drop = { "Rain Drop", "💧", "Stardust", 15, false },
	plankton = { "Plankton", "🦐", "Stardust", 15, false },
	moon_dust = { "Moon Dust", "🌙", "Stardust", 30, false },
	star_candy = { "Star Candy", "⭐", "Stardust", 30, false },
}

FoodConfig.Foods = {}
FoodConfig.Order = {} -- stable display order: by diet, then price, then name
for id, row in F do
	FoodConfig.Foods[id] = { Id = id, Name = row[1], Emoji = row[2], Diet = row[3], Price = row[4], Garden = row[5] }
	table.insert(FoodConfig.Order, id)
end
local dietOrder = { Fruit = 1, Veggie = 2, Protein = 3, Sweets = 4, Minerals = 5, Stardust = 6 }
table.sort(FoodConfig.Order, function(a, b)
	local fa, fb = FoodConfig.Foods[a], FoodConfig.Foods[b]
	if fa.Diet ~= fb.Diet then
		return dietOrder[fa.Diet] < dietOrder[fb.Diet]
	end
	if fa.Price ~= fb.Price then
		return fa.Price < fb.Price
	end
	return fa.Name < fb.Name
end)

FoodConfig.GardenCrops = {}
for _, id in FoodConfig.Order do
	if FoodConfig.Foods[id].Garden then
		table.insert(FoodConfig.GardenCrops, id)
	end
end

function FoodConfig.Get(id: string)
	return FoodConfig.Foods[id]
end

return FoodConfig
