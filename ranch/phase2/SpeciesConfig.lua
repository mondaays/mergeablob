-- SpeciesConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > SpeciesConfig
-- Ranch traits for every species: home habitat, diet, favourite food,
-- personality, how it moves, its ability and the gem it makes. The 64
-- foundation species are listed by hand; hybrids and advanced species take
-- their traits from their parents (see SpeciesConfig.Get).
-- Gem values and feeding cooldowns are per rarity (used from Ranch Phase 4).

local Shared = script.Parent
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))

local SpeciesConfig = {}

-- Food groups a blob can eat (food items come in Ranch Phase 4)
SpeciesConfig.Diets = { "Fruit", "Veggie", "Protein", "Sweets", "Minerals", "Stardust" }

-- How each way of moving looks and how fast it goes (studs per second)
SpeciesConfig.Movements = {
	Hop = { Speed = 5, HopHeight = 1.2, HopRate = 2.6 },
	Bounce = { Speed = 6, HopHeight = 2.0, HopRate = 2.0 },
	Waddle = { Speed = 3.5, HopHeight = 0.35, HopRate = 4.0 },
	Glide = { Speed = 7, HopHeight = 0.15, HopRate = 1.2 },
	Float = { Speed = 4, HopHeight = 0.6, HopRate = 0.8, Hover = 1.5 },
}

-- Personality changes how often a blob wanders, naps and plays
SpeciesConfig.Personalities = {
	Playful = { Wander = 0.75, Nap = 0.6, Speed = 1.15 },
	Sleepy = { Wander = 0.35, Nap = 1.8, Speed = 0.8 },
	Shy = { Wander = 0.45, Nap = 1.0, Speed = 0.9 },
	Curious = { Wander = 0.85, Nap = 0.8, Speed = 1.0 },
	Grumpy = { Wander = 0.4, Nap = 1.2, Speed = 0.85 },
	Brave = { Wander = 0.7, Nap = 0.8, Speed = 1.1 },
	Lazy = { Wander = 0.25, Nap = 1.5, Speed = 0.7 },
	Proud = { Wander = 0.6, Nap = 0.9, Speed = 1.0 },
	Gentle = { Wander = 0.5, Nap = 1.0, Speed = 0.9 },
	Bouncy = { Wander = 0.9, Nap = 0.5, Speed = 1.2 },
}

-- Per rarity: gem value (cash when sold) and seconds between meals
SpeciesConfig.GemValue = { Common = 5, Uncommon = 15, Rare = 50, Epic = 150, Legendary = 500, Mythical = 1500, Divine = 5000, Secret = 15000 }
SpeciesConfig.FeedCooldown = { Common = 60, Uncommon = 75, Rare = 90, Epic = 120, Legendary = 150, Mythical = 180, Divine = 240, Secret = 300 }

-- id = Habitat, Diet, FavouriteFood, Personality, Movement, GemName, Ability
local F = {
	-- Elemental
	basic = { "Standard", "Veggie", "carrot", "Gentle", "Hop", "Plain Pebble", "Gets along with everyone: never unhappy in a Standard pen" },
	aqua = { "Aquatic", "Fruit", "watermelon_slice", "Playful", "Glide", "Droplet Gem", "Splashes nearby blobs, cooling them on hot days" },
	flame = { "Volcanic", "Minerals", "ember_coal", "Brave", "Bounce", "Cinder Gem", "Keeps its pen warm at night" },
	earth = { "Standard", "Veggie", "potato", "Lazy", "Waddle", "Clay Gem", "Digs up an extra gem now and then" },
	wind = { "Standard", "Fruit", "apple_slice", "Curious", "Glide", "Breeze Gem", "Moves faster than other blobs" },
	frost = { "Frozen", "Sweets", "snow_cone", "Shy", "Glide", "Frost Gem", "Slows food spoiling in its pen" },
	lightning = { "Standard", "Minerals", "spark_berry", "Bouncy", "Bounce", "Volt Gem", "Wakes sleeping blobs nearby" },
	lava = { "Volcanic", "Minerals", "ember_coal", "Grumpy", "Waddle", "Magma Gem", "Melts nearby snow and ice" },
	-- Fruit
	apple = { "Standard", "Fruit", "apple_slice", "Gentle", "Hop", "Apple Seed Gem", "Shares fruit with hungry neighbours" },
	banana = { "Standard", "Fruit", "banana_bunch", "Playful", "Bounce", "Peel Gem", "Slips past other blobs" },
	lemon = { "Standard", "Fruit", "lemon_drop", "Grumpy", "Hop", "Zest Gem", "Sour mood makes it hard to scare" },
	strawberry = { "Standard", "Fruit", "strawberry", "Gentle", "Hop", "Berry Gem", "Cheers up sad blobs nearby" },
	blueberry = { "Standard", "Fruit", "blueberry", "Shy", "Hop", "Blueberry Gem", "Hides when strangers visit" },
	cherry = { "Standard", "Fruit", "cherry_pair", "Playful", "Bounce", "Cherry Gem", "Often found in pairs" },
	watermelon = { "Standard", "Fruit", "watermelon_slice", "Lazy", "Waddle", "Rind Gem", "Stays full for longer" },
	pineapple = { "Standard", "Fruit", "pineapple_ring", "Proud", "Hop", "Crown Gem", "Spiky top keeps pests away" },
	-- Animal
	cat = { "Standard", "Protein", "fish_snack", "Curious", "Hop", "Whisker Gem", "Naps in sunny spots for extra happiness" },
	dog = { "Standard", "Protein", "meat_bone", "Playful", "Bounce", "Bone Gem", "Follows its owner around the pen" },
	bunny = { "Standard", "Veggie", "carrot", "Bouncy", "Bounce", "Clover Gem", "Hops higher than any other blob" },
	bear = { "Standard", "Sweets", "honeycomb", "Sleepy", "Waddle", "Pawprint Gem", "Hibernates: sleeps long, wakes rested" },
	fox = { "Standard", "Protein", "meat_bone", "Curious", "Hop", "Ember Fur Gem", "Sniffs out hidden nests nearby" },
	monkey = { "Standard", "Fruit", "banana_bunch", "Playful", "Bounce", "Vine Gem", "Swings around its pen" },
	panda = { "Standard", "Veggie", "bamboo_shoot", "Lazy", "Waddle", "Yin Yang Gem", "Calms grumpy blobs nearby" },
	tiger = { "Standard", "Protein", "meat_bone", "Brave", "Hop", "Stripe Gem", "Guards its pen from pests" },
	-- Aquatic
	crab = { "Aquatic", "Protein", "fish_snack", "Grumpy", "Waddle", "Shell Gem", "Walks sideways, never gets stuck" },
	turtle = { "Aquatic", "Veggie", "seaweed", "Sleepy", "Waddle", "Turtle Shell Gem", "Very slow, very calm" },
	dolphin = { "Aquatic", "Protein", "fish_snack", "Playful", "Glide", "Wave Gem", "Leaps and splashes for joy" },
	jellyfish = { "Aquatic", "Stardust", "plankton", "Gentle", "Float", "Jelly Gem", "Glows softly at night" },
	octopus = { "Aquatic", "Protein", "fish_snack", "Curious", "Glide", "Ink Gem", "Juggles food for neighbours" },
	shark = { "Aquatic", "Protein", "fish_snack", "Brave", "Glide", "Fin Gem", "Always first to the food" },
	axolotl = { "Aquatic", "Veggie", "seaweed", "Gentle", "Waddle", "Gill Gem", "Recovers happiness quickly" },
	whale = { "Aquatic", "Stardust", "plankton", "Gentle", "Float", "Song Gem", "Its song cheers up the whole pen" },
	-- Food
	candy = { "Standard", "Sweets", "lollipop", "Bouncy", "Bounce", "Sugar Gem", "Sugar rush: more energy" },
	chocolate = { "Standard", "Sweets", "cocoa_bean", "Lazy", "Waddle", "Cocoa Gem", "Melts a little on hot days" },
	cookie = { "Standard", "Sweets", "milk_drop", "Playful", "Hop", "Crumb Gem", "Leaves crumbs that others snack on" },
	donut = { "Standard", "Sweets", "sprinkles", "Bouncy", "Bounce", "Sprinkle Gem", "Rolls instead of hopping" },
	honey = { "Standard", "Sweets", "honeycomb", "Gentle", "Waddle", "Amber Gem", "Sticky: never wanders far" },
	icecream = { "Frozen", "Sweets", "snow_cone", "Playful", "Hop", "Scoop Gem", "Loves cold pens" },
	pizza = { "Standard", "Veggie", "tomato", "Proud", "Waddle", "Crust Gem", "Shares slices with neighbours" },
	marshmallow = { "Standard", "Sweets", "lollipop", "Sleepy", "Bounce", "Fluff Gem", "Soft landing: extra comfy naps" },
	-- Nature
	flower = { "Standard", "Veggie", "nectar", "Gentle", "Hop", "Petal Gem", "Makes its pen prettier for everyone" },
	leaf = { "Standard", "Veggie", "lettuce", "Shy", "Glide", "Leaf Gem", "Drifts on the wind" },
	moss = { "Standard", "Veggie", "lettuce", "Lazy", "Waddle", "Moss Gem", "Happy almost anywhere" },
	mushroom = { "Shadow", "Veggie", "spore_cap", "Shy", "Hop", "Spore Gem", "Likes dark, damp corners" },
	bamboo = { "Standard", "Veggie", "bamboo_shoot", "Proud", "Hop", "Bamboo Gem", "Grows taller when happy" },
	cactus = { "Volcanic", "Veggie", "cactus_fruit", "Grumpy", "Hop", "Needle Gem", "Needs very little water" },
	cloud = { "Standard", "Stardust", "rain_drop", "Sleepy", "Float", "Mist Gem", "Floats above the ground" },
	crystal = { "Frozen", "Minerals", "geode", "Proud", "Glide", "Prism Gem", "Sparkles in the sun" },
	-- Fantasy
	fairy = { "Standard", "Stardust", "nectar", "Playful", "Float", "Pixie Gem", "Sprinkles luck on nearby blobs" },
	ghost = { "Shadow", "Stardust", "moon_dust", "Shy", "Float", "Ecto Gem", "Fades in and out" },
	unicorn = { "Standard", "Sweets", "rainbow_sugar", "Proud", "Bounce", "Horn Gem", "Brings out rainbow colours" },
	demon = { "Volcanic", "Minerals", "ember_coal", "Grumpy", "Hop", "Brimstone Gem", "Hard to please, gives big gems" },
	angel = { "Standard", "Stardust", "star_candy", "Gentle", "Float", "Halo Gem", "Keeps the whole pen happy" },
	dragon = { "Volcanic", "Protein", "meat_bone", "Proud", "Glide", "Scale Gem", "Breathes warmth into its pen" },
	phoenix = { "Volcanic", "Stardust", "ember_coal", "Brave", "Glide", "Plume Gem", "Bounces back from a bad mood" },
	slimeking = { "Standard", "Sweets", "rainbow_sugar", "Proud", "Bounce", "Royal Gem", "Other blobs follow its lead" },
	-- Cosmic
	star = { "Shadow", "Stardust", "star_candy", "Playful", "Float", "Starlight Gem", "Twinkles at night" },
	moon = { "Shadow", "Stardust", "moon_dust", "Sleepy", "Float", "Moonstone", "Stronger at night" },
	sun = { "Volcanic", "Stardust", "star_candy", "Brave", "Float", "Sunstone", "Stronger during the day" },
	meteor = { "Volcanic", "Minerals", "geode", "Bouncy", "Bounce", "Meteorite Gem", "Crash-lands instead of hopping" },
	galaxy = { "Shadow", "Stardust", "star_candy", "Curious", "Float", "Nebula Gem", "Swirls with tiny stars" },
	cosmic = { "Shadow", "Stardust", "moon_dust", "Proud", "Float", "Cosmic Gem", "Bends gravity: floats higher" },
	void = { "Shadow", "Stardust", "moon_dust", "Shy", "Float", "Void Gem", "Swallows light around it" },
	eclipse = { "Shadow", "Stardust", "moon_dust", "Proud", "Float", "Eclipse Gem", "Half light, half shadow" },
}

local foundation = {}
for id, row in F do
	foundation[id] = {
		Habitat = row[1],
		Diet = row[2],
		FavouriteFood = row[3],
		Personality = row[4],
		Movement = row[5],
		GemName = row[6],
		Ability = row[7],
	}
end
SpeciesConfig.Foundations = foundation

local cache = {}

-- Ranch traits for any species id (foundation, hybrid or advanced).
-- Returns a table with Habitat, Diet, FavouriteFood, Personality, Movement,
-- GemName, Ability, GemValue, FeedCooldown, Rarity. Never nil for a valid id.
function SpeciesConfig.Get(speciesId: string)
	if cache[speciesId] then
		return cache[speciesId]
	end
	local species = RecipeBook.GetSpecies(speciesId)
	if not species then
		return nil
	end
	local traits
	local base = foundation[speciesId]
	if base then
		traits = table.clone(base)
	else
		local parents = species.Parents or {}
		local a = parents[1] and SpeciesConfig.Get(parents[1])
		local b = parents[2] and SpeciesConfig.Get(parents[2])
		a = a or b or foundation.basic
		b = b or a
		-- Home: the first parent that needs a special habitat, otherwise Standard
		local habitat = if a.Habitat ~= "Standard" then a.Habitat elseif b.Habitat ~= "Standard" then b.Habitat else "Standard"
		traits = {
			Habitat = habitat,
			Diet = a.Diet,
			FavouriteFood = b.FavouriteFood,
			Personality = a.Personality,
			Movement = b.Movement,
			GemName = species.Name .. " Gem",
			Ability = a.Ability, -- hybrids inherit the first parent's ability for now
		}
	end
	traits.Rarity = species.Rarity
	traits.GemValue = SpeciesConfig.GemValue[species.Rarity] or 5
	traits.FeedCooldown = SpeciesConfig.FeedCooldown[species.Rarity] or 60
	if species.IsHybrid then
		traits.GemValue = math.floor(traits.GemValue * (BlobConfig.HybridIncomeMultiplier or 2.5))
	end
	cache[speciesId] = traits
	return traits
end

-- Movement and personality numbers for a species, for the client animator
function SpeciesConfig.GetMotion(speciesId: string)
	local traits = SpeciesConfig.Get(speciesId) or foundation.basic
	local move = SpeciesConfig.Movements[traits.Movement] or SpeciesConfig.Movements.Hop
	local mood = SpeciesConfig.Personalities[traits.Personality] or SpeciesConfig.Personalities.Gentle
	return move, mood
end

return SpeciesConfig
