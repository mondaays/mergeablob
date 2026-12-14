--[[
	Merge a Blob — Phase 2 installer: plots, species, wild blobs, discovery and fusion core
	HOW TO USE: View > Command Bar, paste ALL of this, press Enter (edit mode, not Play).
	Needs Phase 1 installed first. Safe to run again.

	It creates or REPLACES these scripts:
	  ReplicatedStorage > Shared > Modules > RecipeBook, BlobModelGenerator
	  ServerScriptService > Server > Services > PlotService, BlobService, WildBlobService,
	                                            DiscoveryService, FusionService
	  ServerScriptService > Server > Tests > RecipeTests
	  ServerScriptService > Server > GameServer
	  StarterPlayerScripts > Client > Controllers > BlobAnimator, NotificationController
	  StarterPlayerScripts > Client > ClientMain
	Config scripts (in ReplicatedStorage > Shared) are created if missing and only
	replaced if they are still the old 15-level version:
	  BlobConfig, MutationConfig, SpawnConfig, RecipeConfig, DiscoveryConfig
	It also creates Remotes > Notify and sets EconomyConfig to "start with no blobs".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")

local TAG = "[Merge a Blob Phase 2]"

local function need(parent: Instance?, name: string): Instance
	local child = parent and parent:FindFirstChild(name)
	assert(child, TAG .. " Missing " .. name .. ". Run the Phase 1 setup script first.")
	return child :: Instance
end

local function folder(parent: Instance, name: string): Instance
	local existing = parent:FindFirstChild(name)
	if existing then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function writeScript(parent: Instance, className: string, name: string, source: string)
	local existing = parent:FindFirstChild(name)
	if existing and existing.ClassName ~= className then
		existing:Destroy()
		existing = nil
	end
	local scriptInstance = existing or Instance.new(className)
	scriptInstance.Name = name
	local ok = pcall(function()
		(scriptInstance :: any).Source = source
	end)
	scriptInstance.Parent = parent
	if not ok then
		ScriptEditorService:UpdateSourceAsync(scriptInstance :: any, function()
			return source
		end)
	end
	print(TAG, if existing then "Updated" else "Created", scriptInstance:GetFullName())
end

-- Writes a config script only if it is missing or still contains oldMarker
local function writeConfig(parent: Instance, name: string, oldMarker: string?, source: string)
	local existing = parent:FindFirstChild(name)
	if existing and oldMarker and string.find((existing :: any).Source, oldMarker, 1, true) == nil then
		print(TAG, "Kept your", name)
		return
	end
	if existing and not oldMarker then
		print(TAG, "Kept your", name)
		return
	end
	writeScript(parent, "ModuleScript", name, source)
end

assert(workspace:FindFirstChild("Map"), TAG .. " Workspace > Map is missing. Run the Phase 1 map script first.")
local shared = need(ReplicatedStorage, "Shared")
local server = need(ServerScriptService, "Server")
local client = need(StarterPlayer:FindFirstChildOfClass("StarterPlayerScripts"), "Client")

local recording = ChangeHistoryService:TryBeginRecording("Install Merge a Blob Phase 2")

-- Configs
writeConfig(shared, "BlobConfig", "BlobConfig.Levels", [==[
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
]==])
writeConfig(shared, "MutationConfig", "Chance = 90", [==[
-- MutationConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > MutationConfig
-- Mutations are separate from species: any blob can carry any mutation.
-- Chances are percentages and should add up to 100. Rolls happen on the
-- server only, after a successful fusion.

export type Mutation = {
	Name: string,
	Chance: number, -- percent
	Multiplier: number, -- income multiplier
	Color: Color3, -- tint for effects and UI labels
}

local MutationConfig = {}

MutationConfig.Default = "Normal"

-- Mutated blobs are skipped by Merge All / Auto Merge unless the player opts in.
MutationConfig.ExcludeMutatedFromAutoMerge = true

MutationConfig.List = {
	{ Name = "Normal", Chance = 80, Multiplier = 1, Color = Color3.fromRGB(255, 255, 255) },
	{ Name = "Shiny", Chance = 10, Multiplier = 2, Color = Color3.fromRGB(180, 240, 255) },
	{ Name = "Golden", Chance = 5, Multiplier = 3, Color = Color3.fromRGB(255, 205, 50) },
	{ Name = "Frozen", Chance = 2, Multiplier = 5, Color = Color3.fromRGB(160, 230, 255) },
	{ Name = "Rainbow", Chance = 1.5, Multiplier = 8, Color = Color3.fromRGB(255, 120, 220) },
	{ Name = "Glitched", Chance = 0.8, Multiplier = 12, Color = Color3.fromRGB(0, 255, 140) },
	{ Name = "Radioactive", Chance = 0.4, Multiplier = 20, Color = Color3.fromRGB(150, 255, 50) },
	{ Name = "Corrupted", Chance = 0.2, Multiplier = 35, Color = Color3.fromRGB(130, 40, 200) },
	{ Name = "Celestial", Chance = 0.09, Multiplier = 50, Color = Color3.fromRGB(255, 220, 110) },
	{ Name = "Divine", Chance = 0.01, Multiplier = 100, Color = Color3.fromRGB(255, 255, 255) },
} :: { Mutation }

local byName: { [string]: Mutation } = {}
for _, mutation in MutationConfig.List do
	byName[mutation.Name] = mutation
end

-- Returns the mutation with this name, or nil.
function MutationConfig.Get(name: string): Mutation?
	return byName[name]
end

-- Income multiplier for a mutation name (1 if unknown).
function MutationConfig.GetMultiplier(name: string?): number
	local mutation = if name then byName[name] else nil
	return if mutation then mutation.Multiplier else 1
end

-- True when the name is a known mutation.
function MutationConfig.IsValid(name: any): boolean
	return type(name) == "string" and byName[name] ~= nil
end

-- Picks a random mutation name using the chances above. Call on the server only.
function MutationConfig.Roll(rng: Random?): string
	local random = rng or Random.new()
	local total = 0
	for _, mutation in MutationConfig.List do
		total += mutation.Chance
	end
	local roll = random:NextNumber() * total
	local running = 0
	for _, mutation in MutationConfig.List do
		running += mutation.Chance
		if roll < running then
			return mutation.Name
		end
	end
	return MutationConfig.Default
end

return MutationConfig
]==])
writeConfig(shared, "SpawnConfig", "RollLevel", [==[
-- SpawnConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > SpawnConfig
-- Wild blobs appear around the island for players to collect. Only
-- foundation species spawn in the wild; hybrids come from fusion.
-- How often each species appears depends on its rarity's SpawnWeight in
-- BlobConfig.Rarities (Common 100, Uncommon 35, Rare 10, Epic 3,
-- Legendary 0.8, Mythical 0.2, Divine 0.04).

local Shared = script.Parent
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))

local SpawnConfig = {}

SpawnConfig.Enabled = true
SpawnConfig.MaxWildBlobs = 20 -- most wild blobs on the island at once
SpawnConfig.SpawnInterval = 2.5 -- seconds between spawn attempts
SpawnConfig.Lifetime = 90 -- seconds before an uncollected blob disappears
SpawnConfig.CollectDistance = 10 -- how close a player must be to collect
SpawnConfig.AnnounceFromRarity = "Rare" -- tell the whole server when a blob this rare appears

-- true: only the 16 prototype species spawn (BlobConfig.PrototypeSpecies)
-- false: all 64 foundation species spawn
SpawnConfig.UsePrototypeSpecies = true

-- Optional per-species weight overrides, e.g. { dragon = 0.1 }
SpawnConfig.WeightOverrides = {}

-- The species that can spawn and their weights: { { Id = "cat", Weight = 100 }, ... }
function SpawnConfig.GetPool(): { { Id: string, Weight: number } }
	local allowed = nil
	if SpawnConfig.UsePrototypeSpecies then
		allowed = {}
		for _, id in BlobConfig.PrototypeSpecies do
			allowed[id] = true
		end
	end
	local pool = {}
	for _, species in BlobConfig.Foundations do
		if not allowed or allowed[species.Id] then
			local weight = SpawnConfig.WeightOverrides[species.Id] or BlobConfig.Rarities[species.Rarity].SpawnWeight
			if weight > 0 then
				table.insert(pool, { Id = species.Id, Weight = weight })
			end
		end
	end
	return pool
end

-- Chance (percent) that a wild spawn is this species
function SpawnConfig.GetChance(speciesId: string): number
	local total, mine = 0, 0
	for _, entry in SpawnConfig.GetPool() do
		total += entry.Weight
		if entry.Id == speciesId then
			mine = entry.Weight
		end
	end
	return if total > 0 then mine / total * 100 else 0
end

-- Picks a random species id using the weights. Call on the server only.
function SpawnConfig.RollSpecies(rng: Random?): string
	local random = rng or Random.new()
	local pool = SpawnConfig.GetPool()
	local total = 0
	for _, entry in pool do
		total += entry.Weight
	end
	local roll = random:NextNumber() * total
	local running = 0
	for _, entry in pool do
		running += entry.Weight
		if roll < running then
			return entry.Id
		end
	end
	return pool[1] and pool[1].Id or "basic"
end

return SpawnConfig
]==])
writeConfig(shared, "RecipeConfig", nil, [==[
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
]==])
writeConfig(shared, "DiscoveryConfig", nil, [==[
-- DiscoveryConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > DiscoveryConfig
-- Discovery titles. A discovery is the first time a player owns a species
-- (foundation or hybrid). Rewards for each title come in a later phase.

local DiscoveryConfig = {}

DiscoveryConfig.Titles = {
	{ Level = 1, Title = "Blob Beginner", Required = 0 },
	{ Level = 2, Title = "Blob Collector", Required = 10 },
	{ Level = 3, Title = "Blob Explorer", Required = 25 },
	{ Level = 4, Title = "Blob Breeder", Required = 50 },
	{ Level = 5, Title = "Blob Scientist", Required = 100 },
	{ Level = 6, Title = "Blob Alchemist", Required = 200 },
	{ Level = 7, Title = "Blob Expert", Required = 350 },
	{ Level = 8, Title = "Blob Master", Required = 500 },
	{ Level = 9, Title = "Blob Wizard", Required = 750 },
	{ Level = 10, Title = "Blob Legend", Required = 1000 },
	{ Level = 11, Title = "Blob Overlord", Required = 1500 },
	{ Level = 12, Title = "Blob God", Required = 2000 },
}

-- The highest title reached with this many discoveries
function DiscoveryConfig.GetTitle(discoveries: number): { Level: number, Title: string, Required: number }
	local best = DiscoveryConfig.Titles[1]
	for _, entry in DiscoveryConfig.Titles do
		if discoveries >= entry.Required then
			best = entry
		end
	end
	return best
end

return DiscoveryConfig
]==])

local economy = shared:FindFirstChild("EconomyConfig")
if economy then
	local source = (economy :: any).Source
	local changes = {
		{ "EconomyConfig.StartingBlobs = { 1, 1 } -- two Level 1 blobs", "EconomyConfig.StartingBlobs = {} -- start with no blobs: catch wild ones (see SpawnConfig)" },
		{ "EconomyConfig.BuyBlobLevel = 1\n", "EconomyConfig.BuyBlobGivesRandomSpecies = true -- Buy Blob gives a random wild-pool species (Phase 3)\n" },
	}
	local changed = false
	for _, change in changes do
		local first, last = string.find(source, change[1], 1, true)
		if first then
			source = source:sub(1, first - 1) .. change[2] .. source:sub(last + 1)
			changed = true
		end
	end
	if changed then
		writeScript(shared, "ModuleScript", "EconomyConfig", source)
	end
end

local remotes = folder(ReplicatedStorage, "Remotes")
if not remotes:FindFirstChild("Notify") then
	local notify = Instance.new("RemoteEvent")
	notify.Name = "Notify"
	notify.Parent = remotes
end

-- Shared modules
local modules = folder(shared, "Modules")
writeScript(modules, "ModuleScript", "RecipeBook", [==[
-- RecipeBook (ModuleScript)
-- Location: ReplicatedStorage > Shared > Modules > RecipeBook
-- Builds the full species list (64 foundation species + one result for every
-- pair of different foundation species = 2,016 recipes) from BlobConfig and
-- RecipeConfig. Everything is generated from data, so nothing here needs
-- editing to add or rename species.
--
-- Species ids: foundations use their own id ("cat"); hybrids use both parent
-- ids in BlobConfig order joined by "+" ("lemon+cat"), so A + B and B + A
-- always give the same id.

local Shared = script.Parent.Parent
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local RecipeConfig = require(Shared:WaitForChild("RecipeConfig"))

export type Species = {
	Id: string,
	Name: string,
	Emoji: string,
	Category: string, -- foundation category, or "Hybrid"
	Rarity: string,
	Income: number,
	Color: Color3, -- main body colour
	Secondary: Color3, -- second colour (the other parent, for hybrids)
	IsHybrid: boolean,
	Parents: { string }?, -- the two foundation ids, for hybrids
	Handcrafted: boolean,
}

local RecipeBook = {}

local speciesById: { [string]: Species } = {}
local order: { [string]: number } = {} -- foundation id -> position in BlobConfig
local recipes: { [string]: string } = {} -- pair key -> result species id
local foundations: { Species } = {}
local hybrids: { Species } = {}
local recipeCount = 0

-- Order-independent key for two foundation ids
function RecipeBook.PairKey(a: string, b: string): string
	if (order[a] or 0) > (order[b] or 0) then
		a, b = b, a
	end
	return a .. "+" .. b
end

local function bumpRarity(rarity: string, steps: number): string
	local index = math.clamp(BlobConfig.GetRarityIndex(rarity) + steps, 1, #BlobConfig.RarityOrder)
	return BlobConfig.RarityOrder[index]
end

local function build()
	for index, f in BlobConfig.Foundations do
		assert(not speciesById[f.Id], "RecipeBook: duplicate foundation id " .. f.Id)
		order[f.Id] = index
		local species: Species = {
			Id = f.Id,
			Name = f.Name .. " Blob",
			Emoji = f.Emoji,
			Category = f.Category,
			Rarity = f.Rarity,
			Income = BlobConfig.Rarities[f.Rarity].Income,
			Color = f.Color,
			Secondary = f.Secondary,
			IsHybrid = false,
			Parents = nil,
			Handcrafted = false,
		}
		speciesById[f.Id] = species
		table.insert(foundations, species)
	end

	local handcrafted = {}
	for _, recipe in RecipeConfig.Recipes do
		assert(order[recipe.A] and order[recipe.B], "RecipeConfig: unknown species in " .. tostring(recipe.A) .. " + " .. tostring(recipe.B))
		assert(recipe.A ~= recipe.B, "RecipeConfig: a species cannot fuse with itself (" .. recipe.A .. ")")
		handcrafted[RecipeBook.PairKey(recipe.A, recipe.B)] = recipe
	end

	local list = BlobConfig.Foundations
	for i = 1, #list do
		for j = i + 1, #list do
			local a, b = list[i], list[j]
			local key = RecipeBook.PairKey(a.Id, b.Id)
			local special = handcrafted[key]
			recipeCount += 1

			if special and special.Result then
				assert(speciesById[special.Result], "RecipeConfig: unknown Result " .. special.Result)
				recipes[key] = special.Result
				continue
			end

			-- Which parent is the noun ("Cat") and which the adjective ("Lemon")
			local noun, adjective = b, a
			local pa, pb = BlobConfig.NounPriority[a.Category] or 9, BlobConfig.NounPriority[b.Category] or 9
			if pa < pb then
				noun, adjective = a, b
			end

			local parentA, parentB = speciesById[a.Id], speciesById[b.Id]
			local topRarity = if BlobConfig.GetRarityIndex(a.Rarity) >= BlobConfig.GetRarityIndex(b.Rarity) then a.Rarity else b.Rarity
			local rarity = (special and special.Rarity) or bumpRarity(topRarity, 1)
			local income = (special and special.Income)
				or math.floor((parentA.Income + parentB.Income) * BlobConfig.HybridIncomeMultiplier)

			local species: Species = {
				Id = key,
				Name = (special and special.Name) or (adjective.Adjective .. " " .. noun.Name .. " Blob"),
				Emoji = (special and special.Emoji) or (noun.Emoji .. adjective.Emoji),
				Category = "Hybrid",
				Rarity = rarity,
				Income = income,
				Color = noun.Color,
				Secondary = adjective.Color,
				IsHybrid = true,
				Parents = { a.Id, b.Id },
				Handcrafted = special ~= nil,
			}
			speciesById[key] = species
			recipes[key] = key
			table.insert(hybrids, species)
		end
	end
end

build()

-- Species data for an id (foundation or hybrid), or nil
function RecipeBook.GetSpecies(id: string): Species?
	return speciesById[id]
end

function RecipeBook.IsValid(id: any): boolean
	return type(id) == "string" and speciesById[id] ~= nil
end

function RecipeBook.IsFoundation(id: string): boolean
	return order[id] ~= nil
end

-- Result species id of fusing a and b, or nil if they cannot fuse.
-- Only two DIFFERENT foundation species can fuse.
function RecipeBook.GetResult(a: string, b: string): string?
	if a == b or not order[a] or not order[b] then
		return nil
	end
	return recipes[RecipeBook.PairKey(a, b)]
end

function RecipeBook.GetFoundations(): { Species }
	return foundations
end

function RecipeBook.GetHybrids(): { Species }
	return hybrids
end

-- Number of fusion recipes (pairs of different foundation species)
function RecipeBook.CountRecipes(): number
	return recipeCount
end

-- Every species that exists (foundations + hybrids), for the Blob Index
function RecipeBook.CountSpecies(): number
	return #foundations + #hybrids
end

return RecipeBook
]==])
writeScript(modules, "ModuleScript", "BlobModelGenerator", [==[
-- BlobModelGenerator (ModuleScript)
-- Location: ReplicatedStorage > Shared > Modules > BlobModelGenerator
-- PLACEHOLDER models for every species: a rounded body in the species'
-- main colour, a cap in its second colour (for hybrids, the other parent's
-- colour), a cute face, a name tag and mutation effects. Real per-species
-- designs (ears, tails, toppings...) replace the cap later.
--
-- Build(speciesId, mutation) returns a Model at the origin; move it with
-- model:PivotTo(cframe). Only the Body is anchored; everything else is welded.

local Shared = script.Parent.Parent
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))
local RecipeBook = require(script.Parent:WaitForChild("RecipeBook"))

local BlobModelGenerator = {}

local FACE_DARK = Color3.fromRGB(25, 25, 35)
local WHITE = Color3.new(1, 1, 1)

-- Width of a blob: rarer species are a little bigger
function BlobModelGenerator.GetDiameter(speciesId: string): number
	local species = RecipeBook.GetSpecies(speciesId)
	local rarityIndex = if species then BlobConfig.GetRarityIndex(species.Rarity) else 1
	return 4 + (rarityIndex - 1) * 0.35
end

-- Distance from the blob's centre down to the ground it sits on
function BlobModelGenerator.GetHalfHeight(speciesId: string): number
	return BlobModelGenerator.GetDiameter(speciesId) * 0.85 / 2
end

local function newPart(name: string, size: Vector3, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanTouch = false
	return p
end

local function makeRound(p: BasePart)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
end

function BlobModelGenerator.Build(speciesId: string, mutation: string?): Model
	local species = RecipeBook.GetSpecies(speciesId)
	assert(species, "BlobModelGenerator: unknown species " .. tostring(speciesId))
	mutation = if MutationConfig.IsValid(mutation) then mutation else MutationConfig.Default

	local d = BlobModelGenerator.GetDiameter(speciesId)
	local a, b = d / 2, d * 0.85 / 2 -- horizontal and vertical radius
	local s = d / 20 -- face features are designed for a blob 20 studs wide

	local model = Instance.new("Model")
	model.Name = species.Name:gsub(" ", "")
	model:SetAttribute("Species", species.Id)
	model:SetAttribute("Mutation", mutation)

	-- Mutation changes to the body
	local bodyColor, bodyMaterial, capColor = species.Color, Enum.Material.SmoothPlastic, species.Secondary
	if mutation == "Golden" then
		bodyColor, capColor, bodyMaterial = bodyColor:Lerp(Color3.fromRGB(255, 200, 40), 0.7), capColor:Lerp(Color3.fromRGB(255, 220, 80), 0.7), Enum.Material.Foil
	elseif mutation == "Frozen" then
		bodyColor, bodyMaterial = bodyColor:Lerp(Color3.fromRGB(190, 240, 255), 0.6), Enum.Material.Ice
	elseif mutation == "Glitched" then
		bodyColor, bodyMaterial = bodyColor:Lerp(Color3.fromRGB(0, 255, 140), 0.4), Enum.Material.Neon
	elseif mutation == "Radioactive" then
		bodyColor = bodyColor:Lerp(Color3.fromRGB(150, 255, 50), 0.5)
	elseif mutation == "Corrupted" then
		bodyColor, capColor = bodyColor:Lerp(Color3.fromRGB(60, 10, 90), 0.65), capColor:Lerp(Color3.fromRGB(130, 40, 200), 0.5)
	elseif mutation == "Divine" then
		bodyColor, capColor, bodyMaterial = bodyColor:Lerp(WHITE, 0.75), capColor:Lerp(WHITE, 0.6), Enum.Material.Neon
	end

	local body = newPart("Body", Vector3.new(d, b * 2, d), bodyColor, bodyMaterial)
	body.Anchored = true
	body.CanQuery = true -- so players can click or tap blobs
	makeRound(body)
	body.Parent = model
	model.PrimaryPart = body

	local function add(name: string, size: Vector3, localCF: CFrame, color: Color3, material: Enum.Material?, transparency: number?, round: boolean?): Part
		local p = newPart(name, size, color, material)
		p.Anchored = false
		p.Massless = true
		p.CanQuery = false
		p.CastShadow = false
		p.Transparency = transparency or 0
		if round then
			p.Shape = Enum.PartType.Ball
			p.Size = size
		end
		p.CFrame = localCF
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = body
		weld.Part1 = p
		weld.Parent = p
		p.Parent = model
		return p
	end

	local function ball(name: string, diameter: number, pos: Vector3, color: Color3, material: Enum.Material?, transparency: number?): Part
		return add(name, Vector3.new(diameter, diameter, diameter), CFrame.new(pos), color, material, transparency, true)
	end

	local function onFront(x: number, y: number, lift: number): Vector3
		local t = math.max(1 - (x * x) / (a * a) - (y * y) / (b * b), 0)
		return Vector3.new(x, y, -(a * math.sqrt(t) + lift))
	end

	-- Cap in the second colour (placeholder for species features)
	local cap = add("Cap", Vector3.new(d * 0.78, b * 0.9, d * 0.78), CFrame.new(0, b * 0.62, d * 0.04), capColor, bodyMaterial)
	makeRound(cap)

	-- Face
	for _, side in { -1, 1 } do
		local ex, ey = 3.4 * s * side, 1.2 * s
		ball("EyeWhite", 4.4 * s, onFront(ex, ey, -1.4 * s), WHITE)
		ball("Pupil", 2.6 * s, onFront(ex, ey - 0.2 * s, -0.3 * s), FACE_DARK)
		ball("Shine", 0.9 * s, onFront(ex + 0.6 * s, ey + 0.5 * s, 0.35 * s), WHITE, Enum.Material.Neon)
		ball("Cheek", 2.4 * s, onFront(5.4 * s * side, -2 * s, -0.7 * s), Color3.fromRGB(255, 130, 160), nil, 0.25)
	end
	for i = -3, 3 do
		ball("Smile", 0.9 * s, onFront(i * s, (-3.4 + 0.09 * i * i) * s, -0.25 * s), FACE_DARK)
	end

	-- Hybrids get a small badge so they stand out from foundation species
	if species.IsHybrid then
		ball("HybridGem", d * 0.12, Vector3.new(0, b * 1.08, 0), WHITE, Enum.Material.Neon)
	end

	local function sparkles(name: string, color: Color3, rate: number, size: number)
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = name
		emitter.Color = ColorSequence.new(color)
		emitter.Rate = rate
		emitter.Lifetime = NumberRange.new(1, 1.6)
		emitter.Speed = NumberRange.new(0.5, 1.5)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.LightEmission = 0.6
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
		emitter.Parent = body
	end

	local function glowRing(color: Color3)
		local ring = add("GlowRing", Vector3.new(0.1, d * 1.3, d * 1.3), CFrame.new(0, -b + 0.06, 0) * CFrame.Angles(0, 0, math.rad(90)), color, Enum.Material.Neon, 0.3)
		ring.Shape = Enum.PartType.Cylinder
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 10
		light.Brightness = 1
		light.Parent = body
	end

	-- Rarity glow for the rarest species
	local rarityIndex = BlobConfig.GetRarityIndex(species.Rarity)
	if rarityIndex >= 5 and mutation == MutationConfig.Default then
		glowRing(BlobConfig.Rarities[species.Rarity].Color)
	end

	-- Mutation overlays
	local mutationData = MutationConfig.Get(mutation :: string)
	if mutation == "Shiny" then
		sparkles("ShinySparkles", WHITE, 8, 0.35)
	elseif mutation == "Golden" then
		sparkles("GoldenSparkles", Color3.fromRGB(255, 220, 80), 8, 0.35)
	elseif mutation == "Frozen" then
		sparkles("Snow", WHITE, 6, 0.3)
	elseif mutation == "Rainbow" then
		model:SetAttribute("Rainbow", true) -- the client cycles the colours
		sparkles("RainbowSparkles", Color3.fromRGB(255, 150, 230), 6, 0.3)
	elseif mutation == "Glitched" then
		model:SetAttribute("Glitch", true) -- the client makes it flicker
		sparkles("GlitchBits", Color3.fromRGB(0, 255, 140), 10, 0.3)
	elseif mutation == "Radioactive" then
		glowRing(Color3.fromRGB(150, 255, 50))
		sparkles("Radiation", Color3.fromRGB(150, 255, 50), 10, 0.35)
	elseif mutation == "Corrupted" then
		glowRing(Color3.fromRGB(130, 40, 200))
		sparkles("CorruptEnergy", Color3.fromRGB(130, 40, 200), 12, 0.6)
	elseif mutation == "Celestial" then
		for i = 1, 12 do
			local angle = (i / 12) * math.pi * 2
			ball("Halo", d * 0.07, Vector3.new(math.cos(angle) * d * 0.28, b * 1.35, math.sin(angle) * d * 0.28), Color3.fromRGB(255, 220, 110), Enum.Material.Neon)
		end
		sparkles("Stars", Color3.fromRGB(255, 240, 160), 8, 0.35)
	elseif mutation == "Divine" then
		glowRing(WHITE)
		sparkles("DivineLight", WHITE, 14, 0.5)
	end

	-- Name tag
	local tag = Instance.new("BillboardGui")
	tag.Name = "InfoGui"
	tag.Size = UDim2.fromScale(8, 1.8)
	tag.StudsOffsetWorldSpace = Vector3.new(0, b + 1.6, 0)
	tag.MaxDistance = 60
	tag.LightInfluence = 0
	tag.Adornee = body
	tag.Parent = body

	local function tagLine(name: string, text: string, color: Color3, y: number, h: number)
		local label = Instance.new("TextLabel")
		label.Name = name
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, h)
		label.Position = UDim2.fromScale(0, y)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.Text = text
		label.TextColor3 = color
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Color = FACE_DARK
		stroke.Parent = label
		label.Parent = tag
	end

	local rarityColor = BlobConfig.Rarities[species.Rarity].Color
	if mutation ~= MutationConfig.Default then
		tagLine("MutationLabel", "✨ " .. mutation, mutationData and mutationData.Color or WHITE, 0, 0.4)
		tagLine("NameLabel", species.Name, rarityColor, 0.42, 0.58)
	else
		tagLine("NameLabel", species.Name, rarityColor, 0.3, 0.7)
	end

	return model
end

return BlobModelGenerator
]==])

-- Server
local services = folder(server, "Services")
writeScript(services, "ModuleScript", "PlotService", [==[
-- PlotService (ModuleScript)
-- Location: ServerScriptService > Server > Services > PlotService
-- Gives every player their own plot, updates the sign, sends the player to
-- their plot when they spawn, and frees the plot when they leave.

local Players = game:GetService("Players")

local PlotService = {}

local plots: { Model } = {} -- sorted by PlotId
local plotByPlayer: { [Player]: Model } = {}
local characterConnections: { [Player]: RBXScriptConnection } = {}

local function setSign(plot: Model, text: string)
	local sign = plot:FindFirstChild("Sign")
	local board = sign and sign:FindFirstChild("Board")
	local gui = board and board:FindFirstChild("SignGui")
	local label = gui and gui:FindFirstChild("OwnerLabel")
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

-- Finds the plots made by the Phase 1 map script. Call once at start-up.
function PlotService.Init()
	local map = workspace:WaitForChild("Map", 10)
	local folder = map and map:WaitForChild("Plots", 10)
	assert(folder, "PlotService: Workspace > Map > Plots is missing. Run the Phase 1 map script.")

	table.clear(plots)
	for _, plot in folder:GetChildren() do
		if plot:IsA("Model") and plot:GetAttribute("PlotId") then
			plot:SetAttribute("OwnerUserId", 0)
			setSign(plot, "Unclaimed Plot")
			if not plot:FindFirstChild("Blobs") then
				local blobs = Instance.new("Folder")
				blobs.Name = "Blobs"
				blobs.Parent = plot
			end
			table.insert(plots, plot)
		end
	end
	table.sort(plots, function(x, y)
		return x:GetAttribute("PlotId") < y:GetAttribute("PlotId")
	end)
end

function PlotService.GetPlot(player: Player): Model?
	return plotByPlayer[player]
end

-- Returns the player who owns a plot, or nil.
function PlotService.GetOwner(plot: Model): Player?
	for player, owned in plotByPlayer do
		if owned == plot then
			return player
		end
	end
	return nil
end

-- Returns the slot part with this index (1 to 64) on a plot.
function PlotService.GetSlot(plot: Model, slotIndex: number): BasePart?
	local slots = plot:FindFirstChild("Slots")
	local slot = slots and slots:FindFirstChild(string.format("Slot_%02d", slotIndex))
	return if slot and slot:IsA("BasePart") then slot else nil
end

-- Number of unlocked slots on a plot
function PlotService.GetCapacity(plot: Model): number
	return plot:GetAttribute("Capacity") or 16
end

-- Moves the player's character to the front of their plot, facing their blobs.
function PlotService.TeleportToPlot(player: Player)
	local plot = plotByPlayer[player]
	local character = player.Character
	local spawnPart = plot and plot:FindFirstChild("PlotSpawn")
	if not (character and spawnPart and spawnPart:IsA("BasePart")) then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart") or character:WaitForChild("HumanoidRootPart", 5)
	if root then
		-- PlotSpawn faces the map centre, so turn around to face into the plot
		character:PivotTo(spawnPart.CFrame * CFrame.Angles(0, math.pi, 0) + Vector3.new(0, 2, 0))
	end
end

-- Gives the player the first free plot. Returns the plot, or nil if all are taken.
function PlotService.AssignPlot(player: Player): Model?
	if plotByPlayer[player] then
		return plotByPlayer[player]
	end
	for _, plot in plots do
		if plot:GetAttribute("OwnerUserId") == 0 then
			plot:SetAttribute("OwnerUserId", player.UserId)
			plot:SetAttribute("OwnerName", player.DisplayName)
			setSign(plot, player.DisplayName .. "'s Sanctuary")
			plotByPlayer[player] = plot
			player:SetAttribute("PlotId", plot:GetAttribute("PlotId"))

			characterConnections[player] = player.CharacterAdded:Connect(function()
				task.defer(PlotService.TeleportToPlot, player)
			end)
			if player.Character then
				task.defer(PlotService.TeleportToPlot, player)
			end
			return plot
		end
	end
	return nil
end

-- Frees the player's plot. Call after their blobs have been removed.
function PlotService.ReleasePlot(player: Player)
	local plot = plotByPlayer[player]
	if characterConnections[player] then
		characterConnections[player]:Disconnect()
		characterConnections[player] = nil
	end
	if not plot then
		return
	end
	plotByPlayer[player] = nil
	plot:SetAttribute("OwnerUserId", 0)
	plot:SetAttribute("OwnerName", nil)
	setSign(plot, "Unclaimed Plot")
	local slots = plot:FindFirstChild("Slots")
	if slots then
		for _, slot in slots:GetChildren() do
			slot:SetAttribute("Occupied", false)
			slot:SetAttribute("BlobId", nil)
		end
	end
end

-- For anyone who wants every plot (used by later phases, e.g. leaderboards)
function PlotService.GetAllPlots(): { Model }
	return plots
end

Players.PlayerRemoving:Connect(function(player)
	-- Safety net in case GameServer did not release the plot
	if plotByPlayer[player] then
		task.defer(PlotService.ReleasePlot, player)
	end
end)

return PlotService
]==])
writeScript(services, "ModuleScript", "BlobService", [==[
-- BlobService (ModuleScript)
-- Location: ServerScriptService > Server > Services > BlobService
-- The server's list of every player's blobs, and the code that puts blob
-- models on (and takes them off) plot slots. Only the server changes blobs.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))
local Modules = Shared:WaitForChild("Modules")
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))
local BlobModelGenerator = require(Modules:WaitForChild("BlobModelGenerator"))

local PlotService = require(script.Parent:WaitForChild("PlotService"))

export type BlobRecord = {
	Id: string,
	Species: string, -- species id from RecipeBook, e.g. "cat" or "lemon+cat"
	Mutation: string,
	SlotIndex: number,
	Model: Model?,
}

local BlobService = {}

local blobsByPlayer: { [Player]: { [number]: BlobRecord } } = {}

local function getList(player: Player): { [number]: BlobRecord }
	local list = blobsByPlayer[player]
	if not list then
		list = {}
		blobsByPlayer[player] = list
	end
	return list
end

-- True when the slot exists, is unlocked and has no blob on it.
function BlobService.IsSlotFree(player: Player, slotIndex: number): boolean
	local plot = PlotService.GetPlot(player)
	if not plot or type(slotIndex) ~= "number" then
		return false
	end
	local slot = PlotService.GetSlot(plot, slotIndex)
	return slot ~= nil and slot:GetAttribute("Unlocked") == true and getList(player)[slotIndex] == nil
end

-- Lowest-numbered free slot, or nil when the plot is full.
function BlobService.GetFreeSlotIndex(player: Player): number?
	local plot = PlotService.GetPlot(player)
	if not plot then
		return nil
	end
	local maxSlots = plot:GetAttribute("MaxCapacity") or 64
	for index = 1, maxSlots do
		if BlobService.IsSlotFree(player, index) then
			return index
		end
	end
	return nil
end

-- Builds the model for a record and places it on its slot.
local function placeModel(player: Player, record: BlobRecord): Model?
	local plot = PlotService.GetPlot(player)
	local slot = plot and PlotService.GetSlot(plot, record.SlotIndex)
	if not (plot and slot) then
		return nil
	end

	local model = BlobModelGenerator.Build(record.Species, record.Mutation)
	model.Name = "Blob_" .. record.SlotIndex
	model:SetAttribute("BlobId", record.Id)
	model:SetAttribute("SlotIndex", record.SlotIndex)
	model:SetAttribute("OwnerUserId", player.UserId)

	-- Sit on top of the slot, facing the same way as the plot (towards the map centre)
	local rotation = plot:GetPivot().Rotation
	local height = BlobModelGenerator.GetHalfHeight(record.Species)
	local base = CFrame.new(slot.Position + Vector3.new(0, slot.Size.X / 2 + height, 0)) * rotation
	model:PivotTo(base)
	model:SetAttribute("BaseCFrame", base) -- the client bounces the blob around this point

	model.Parent = plot:FindFirstChild("Blobs") or plot
	slot:SetAttribute("Occupied", true)
	slot:SetAttribute("BlobId", record.Id)
	return model
end

-- Called with (player, record) every time a player gets a blob, so the
-- Blob Index can record discoveries. Set by DiscoveryService.
BlobService.OnBlobAdded = nil :: ((Player, BlobRecord) -> ())?

-- Creates a blob for a player. If slotIndex is nil the first free slot is used.
-- Returns the new record, or nil and a reason.
function BlobService.SpawnBlob(player: Player, speciesId: string, mutation: string?, slotIndex: number?): (BlobRecord?, string?)
	if not RecipeBook.IsValid(speciesId) then
		return nil, "Unknown species"
	end
	if not PlotService.GetPlot(player) then
		return nil, "No plot"
	end
	local index = slotIndex or BlobService.GetFreeSlotIndex(player)
	if not index then
		return nil, "Plot is full"
	end
	if not BlobService.IsSlotFree(player, index) then
		return nil, "Slot is not free"
	end

	local record: BlobRecord = {
		Id = HttpService:GenerateGUID(false),
		Species = speciesId,
		Mutation = if MutationConfig.IsValid(mutation) then mutation :: string else MutationConfig.Default,
		SlotIndex = index,
		Model = nil,
	}
	getList(player)[index] = record -- claim the slot before building, so two calls cannot share it
	record.Model = placeModel(player, record)
	if BlobService.OnBlobAdded then
		BlobService.OnBlobAdded(player, record)
	end
	return record, nil
end

-- Removes the blob on a slot. Returns the removed record, or nil.
function BlobService.RemoveBlob(player: Player, slotIndex: number): BlobRecord?
	local list = getList(player)
	local record = list[slotIndex]
	if not record then
		return nil
	end
	list[slotIndex] = nil
	if record.Model then
		record.Model:Destroy()
		record.Model = nil
	end
	local plot = PlotService.GetPlot(player)
	local slot = plot and PlotService.GetSlot(plot, slotIndex)
	if slot then
		slot:SetAttribute("Occupied", false)
		slot:SetAttribute("BlobId", nil)
	end
	return record
end

function BlobService.GetBlob(player: Player, slotIndex: number): BlobRecord?
	return getList(player)[slotIndex]
end

-- All of a player's blobs, keyed by slot index. Do not change the table directly.
function BlobService.GetBlobs(player: Player): { [number]: BlobRecord }
	return getList(player)
end

function BlobService.CountBlobs(player: Player): number
	local count = 0
	for _ in getList(player) do
		count += 1
	end
	return count
end

-- Plain data for saving (Phase 5): { {Species=, Mutation=, SlotIndex=}, ... }
function BlobService.Serialize(player: Player): { { Species: string, Mutation: string, SlotIndex: number } }
	local out = {}
	for _, record in getList(player) do
		table.insert(out, { Species = record.Species, Mutation = record.Mutation, SlotIndex = record.SlotIndex })
	end
	return out
end

-- Removes every blob a player owns (when they leave).
function BlobService.ClearPlayer(player: Player)
	local list = blobsByPlayer[player]
	if list then
		for slotIndex in list do
			BlobService.RemoveBlob(player, slotIndex)
		end
	end
	blobsByPlayer[player] = nil
end

return BlobService
]==])
writeScript(services, "ModuleScript", "WildBlobService", [==[
-- WildBlobService (ModuleScript)
-- Location: ServerScriptService > Server > Services > WildBlobService
-- Spawns wild blobs on open grass around the island (never on plots, the
-- plaza or paths). Players walk up and press the prompt to collect one;
-- it then moves to the first free slot on their plot.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local SpawnConfig = require(Shared:WaitForChild("SpawnConfig"))
local Modules = Shared:WaitForChild("Modules")
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))
local BlobModelGenerator = require(Modules:WaitForChild("BlobModelGenerator"))
local NotifyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local BlobService = require(script.Parent:WaitForChild("BlobService"))

local WildBlobService = {}

type Box = { CFrame: CFrame, Half: Vector3 }
type Circle = { Position: Vector3, Radius: number }

local rng = Random.new()
local folder: Folder
local wild: { [Model]: { Species: string } } = {}
local blockedBoxes: { Box } = {}
local blockedCircles: { Circle } = {}
local groundTop = 0
local groundHalf = 300
local running = false

local function notify(player: Player?, text: string, color: Color3?)
	if player then
		NotifyRemote:FireClient(player, text, color)
	else
		NotifyRemote:FireAllClients(text, color)
	end
end

local function addBox(part: BasePart, margin: number)
	table.insert(blockedBoxes, { CFrame = part.CFrame, Half = part.Size / 2 + Vector3.new(margin, 0, margin) })
end

-- Reads the map once to learn where blobs must not spawn.
function WildBlobService.Init()
	local map = workspace:WaitForChild("Map")
	folder = map:FindFirstChild("WildBlobs") :: Folder
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "WildBlobs"
		folder.Parent = map
	end

	local grass = map:WaitForChild("Ground"):FindFirstChild("Grass")
	if grass and grass:IsA("BasePart") then
		groundTop = grass.Position.Y + grass.Size.Y / 2
		groundHalf = math.min(grass.Size.X, grass.Size.Z) / 2 - 12
	end

	table.clear(blockedBoxes)
	table.clear(blockedCircles)
	-- Plots (with room for their fences) and paths
	for _, plot in map:WaitForChild("Plots"):GetChildren() do
		local base = plot:FindFirstChild("Base")
		if base and base:IsA("BasePart") then
			addBox(base, 6)
		end
	end
	for _, part in map.Ground:GetChildren() do
		if part:IsA("BasePart") and part.Name:match("^Path") then
			addBox(part, 3)
		end
	end
	-- Central plaza
	local plaza = map.Ground:FindFirstChild("Plaza")
	local plazaRadius = if plaza and plaza:IsA("BasePart") then plaza.Size.Y / 2 else 60
	table.insert(blockedCircles, { Position = Vector3.zero, Radius = plazaRadius + 8 })
	-- Trees and decorative giant blobs
	for _, decoration in map:WaitForChild("Decorations"):GetChildren() do
		if decoration:IsA("Model") then
			local cf, size = decoration:GetBoundingBox()
			table.insert(blockedCircles, { Position = cf.Position, Radius = math.max(size.X, size.Z) / 2 + 3 })
		end
	end
end

local function isOpenGround(pos: Vector3): boolean
	for _, circle in blockedCircles do
		local flat = Vector3.new(pos.X - circle.Position.X, 0, pos.Z - circle.Position.Z)
		if flat.Magnitude < circle.Radius then
			return false
		end
	end
	for _, box in blockedBoxes do
		local localPos = box.CFrame:PointToObjectSpace(pos)
		if math.abs(localPos.X) <= box.Half.X and math.abs(localPos.Z) <= box.Half.Z then
			return false
		end
	end
	for model in wild do
		local base = model:GetAttribute("BaseCFrame")
		if typeof(base) == "CFrame" and (Vector3.new(base.X, pos.Y, base.Z) - pos).Magnitude < 8 then
			return false
		end
	end
	return true
end

local function findSpot(): Vector3?
	for _ = 1, 40 do
		local pos = Vector3.new(rng:NextNumber(-groundHalf, groundHalf), groundTop, rng:NextNumber(-groundHalf, groundHalf))
		if isOpenGround(pos) then
			return pos
		end
	end
	return nil
end

local function removeWild(model: Model)
	wild[model] = nil
	if model.Parent then
		model:Destroy()
	end
end

local function collect(player: Player, model: Model)
	local info = wild[model]
	if not info then
		return -- someone else got it first, or it already disappeared
	end
	-- Check the player is really standing next to it
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local base = model:GetAttribute("BaseCFrame")
	if not (root and root:IsA("BasePart") and typeof(base) == "CFrame") then
		return
	end
	if (root.Position - base.Position).Magnitude > SpawnConfig.CollectDistance + 6 then
		return
	end
	if not BlobService.GetFreeSlotIndex(player) then
		notify(player, "Your plot is full! Merge blobs to make room.", Color3.fromRGB(255, 120, 120))
		return
	end

	removeWild(model) -- remove first so nobody else can collect it
	local record, problem = BlobService.SpawnBlob(player, info.Species)
	if not record then
		warn("[Merge a Blob] Collect failed for", player.Name, problem)
		return
	end
	local species = RecipeBook.GetSpecies(info.Species)
	if species then
		notify(player, "You caught a " .. species.Name .. "! " .. species.Emoji, BlobConfig.Rarities[species.Rarity].Color)
	end
end

-- Spawns one wild blob. Returns the model, or nil if no open spot was found.
function WildBlobService.SpawnOne(speciesId: string?): Model?
	local chosen = speciesId or SpawnConfig.RollSpecies(rng)
	local spot = findSpot()
	if not spot then
		return nil
	end
	local data = RecipeBook.GetSpecies(chosen)
	if not data then
		return nil
	end

	local model = BlobModelGenerator.Build(chosen)
	model.Name = "Wild_" .. data.Name:gsub(" ", "")
	model:SetAttribute("BlobId", "Wild_" .. HttpService:GenerateGUID(false))
	model:SetAttribute("Wild", true)
	local base = CFrame.new(spot + Vector3.new(0, BlobModelGenerator.GetHalfHeight(chosen), 0))
		* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	model:PivotTo(base)
	model:SetAttribute("BaseCFrame", base)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CollectPrompt"
	prompt.ActionText = "Collect"
	prompt.ObjectText = data.Name
	prompt.MaxActivationDistance = SpawnConfig.CollectDistance
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = model.PrimaryPart
	prompt.Triggered:Connect(function(player)
		collect(player, model)
	end)

	wild[model] = { Species = chosen }
	model.Parent = folder

	task.delay(SpawnConfig.Lifetime, function()
		if wild[model] then
			removeWild(model)
		end
	end)

	if BlobConfig.GetRarityIndex(data.Rarity) >= BlobConfig.GetRarityIndex(SpawnConfig.AnnounceFromRarity) then
		notify(nil, "A wild " .. data.Rarity .. " " .. data.Name .. " " .. data.Emoji .. " appeared somewhere on the island!", BlobConfig.Rarities[data.Rarity].Color)
	end
	return model
end

function WildBlobService.Count(): number
	local count = 0
	for _ in wild do
		count += 1
	end
	return count
end

-- Starts the spawn loop. Fills half the island straight away.
function WildBlobService.Start()
	if running or not SpawnConfig.Enabled then
		return
	end
	running = true
	for _ = 1, math.floor(SpawnConfig.MaxWildBlobs / 2) do
		WildBlobService.SpawnOne()
	end
	task.spawn(function()
		while running do
			task.wait(SpawnConfig.SpawnInterval)
			if #Players:GetPlayers() > 0 and WildBlobService.Count() < SpawnConfig.MaxWildBlobs then
				WildBlobService.SpawnOne()
			end
		end
	end)
end

return WildBlobService
]==])
writeScript(services, "ModuleScript", "DiscoveryService", [==[
-- DiscoveryService (ModuleScript)
-- Location: ServerScriptService > Server > Services > DiscoveryService
-- Records which species (and which mutations of them) each player has
-- discovered, and gives discovery titles. Phase 5 saves this data and
-- Phase 6 shows it in the Blob Index.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local DiscoveryConfig = require(Shared:WaitForChild("DiscoveryConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))
local NotifyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local BlobService = require(script.Parent:WaitForChild("BlobService"))

local DiscoveryService = {}

type Discoveries = { Species: { [string]: { [string]: boolean } }, Count: number }

local byPlayer: { [Player]: Discoveries } = {}

local function getData(player: Player): Discoveries
	local data = byPlayer[player]
	if not data then
		data = { Species = {}, Count = 0 }
		byPlayer[player] = data
	end
	return data
end

local function updateAttributes(player: Player, data: Discoveries)
	local title = DiscoveryConfig.GetTitle(data.Count)
	player:SetAttribute("Discoveries", data.Count)
	player:SetAttribute("DiscoveryTitle", title.Title)
	player:SetAttribute("DiscoveryLevel", title.Level)
end

-- Records a species + mutation for a player. Returns true if the species is new.
function DiscoveryService.Record(player: Player, speciesId: string, mutation: string): boolean
	local species = RecipeBook.GetSpecies(speciesId)
	if not species then
		return false
	end
	local data = getData(player)
	local mutations = data.Species[speciesId]
	local isNewSpecies = mutations == nil
	if isNewSpecies then
		mutations = {}
		data.Species[speciesId] = mutations
		local oldTitle = DiscoveryConfig.GetTitle(data.Count)
		data.Count += 1
		local newTitle = DiscoveryConfig.GetTitle(data.Count)
		NotifyRemote:FireClient(
			player,
			string.format("NEW DISCOVERY! %s %s (%d/%d)", species.Name, species.Emoji, data.Count, RecipeBook.CountSpecies()),
			BlobConfig.Rarities[species.Rarity].Color
		)
		if newTitle.Level > oldTitle.Level then
			NotifyRemote:FireClient(player, "New title: " .. newTitle.Title .. "!", Color3.fromRGB(255, 215, 80))
		end
	end
	(mutations :: any)[mutation] = true
	updateAttributes(player, data)
	return isNewSpecies
end

function DiscoveryService.HasDiscovered(player: Player, speciesId: string): boolean
	return getData(player).Species[speciesId] ~= nil
end

function DiscoveryService.GetCount(player: Player): number
	return getData(player).Count
end

-- Plain data for saving (Phase 5): { [speciesId] = { mutation names } }
function DiscoveryService.Serialize(player: Player): { [string]: { string } }
	local out = {}
	for speciesId, mutations in getData(player).Species do
		local list = {}
		for mutation in mutations do
			table.insert(list, mutation)
		end
		out[speciesId] = list
	end
	return out
end

function DiscoveryService.InitPlayer(player: Player)
	updateAttributes(player, getData(player))
end

function DiscoveryService.ClearPlayer(player: Player)
	byPlayer[player] = nil
end

-- Every blob a player gets counts towards their discoveries
BlobService.OnBlobAdded = function(player, record)
	DiscoveryService.Record(player, record.Species, record.Mutation)
end

return DiscoveryService
]==])
writeScript(services, "ModuleScript", "FusionService", [==[
-- FusionService (ModuleScript)
-- Location: ServerScriptService > Server > Services > FusionService
-- Fuses two blobs on a player's plot into a new species. The server checks
-- everything and rolls the mutation. Phase 3 connects this to the Fusion
-- Laboratory buttons; for now it can be called from other server scripts.
--
-- Rules (change them here):
--   * both blobs must belong to the player and be on different slots
--   * only two DIFFERENT foundation species can fuse (hybrids are final)
--   * the result appears on the first blob's slot; the second slot is freed

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))

local BlobService = require(script.Parent:WaitForChild("BlobService"))

local FusionService = {}

local rng = Random.new()
local busy: { [Player]: boolean } = {} -- stops two fusions running at once for one player

-- What fusing these two slots would make, without doing it.
-- Returns the result species id, or nil and a reason.
function FusionService.Preview(player: Player, slotA: number, slotB: number): (string?, string?)
	if type(slotA) ~= "number" or type(slotB) ~= "number" or slotA == slotB then
		return nil, "Pick two different blobs"
	end
	local a, b = BlobService.GetBlob(player, slotA), BlobService.GetBlob(player, slotB)
	if not (a and b) then
		return nil, "Blob not found"
	end
	if a.Species == b.Species then
		return nil, "A species can't fuse with itself"
	end
	if not (RecipeBook.IsFoundation(a.Species) and RecipeBook.IsFoundation(b.Species)) then
		return nil, "Hybrids can't be fused again"
	end
	local result = RecipeBook.GetResult(a.Species, b.Species)
	if not result then
		return nil, "These blobs don't fuse"
	end
	return result, nil
end

-- Fuses the blobs on two slots. Returns the new blob record, or nil and a reason.
function FusionService.Fuse(player: Player, slotA: number, slotB: number)
	if busy[player] then
		return nil, "Busy"
	end
	busy[player] = true

	local result, problem = FusionService.Preview(player, slotA, slotB)
	if not result then
		busy[player] = nil
		return nil, problem
	end

	BlobService.RemoveBlob(player, slotA)
	BlobService.RemoveBlob(player, slotB)
	local mutation = MutationConfig.Roll(rng)
	local record, spawnProblem = BlobService.SpawnBlob(player, result, mutation, slotA)

	busy[player] = nil
	return record, spawnProblem
end

return FusionService
]==])
writeScript(folder(server, "Tests"), "ModuleScript", "RecipeTests", [==[
-- RecipeTests (ModuleScript)
-- Location: ServerScriptService > Server > Tests > RecipeTests
-- Automated checks for the recipe database. Run from the Command Bar:
--   require(game.ServerScriptService.Server.Tests.RecipeTests).Run()
-- GameServer also runs them when you press Play in Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))
local SpawnConfig = require(Shared:WaitForChild("SpawnConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))

local RecipeTests = {}

function RecipeTests.Run(): (boolean, { string })
	local failures = {}
	local function check(ok: boolean, message: string)
		if not ok then
			table.insert(failures, message)
		end
	end

	local foundations = RecipeBook.GetFoundations()
	local n = #foundations
	local expectedRecipes = n * (n - 1) / 2

	-- Counts
	check(n == #BlobConfig.Foundations, "Foundation count mismatch")
	check(RecipeBook.CountRecipes() == expectedRecipes, string.format("Expected %d recipes, got %d", expectedRecipes, RecipeBook.CountRecipes()))
	local perCategory = {}
	for _, species in foundations do
		perCategory[species.Category] = (perCategory[species.Category] or 0) + 1
	end
	for _, category in BlobConfig.Categories do
		check(perCategory[category] ~= nil, "Category has no species: " .. category)
	end

	-- Unique ids and names, valid rarities
	local ids, names = {}, {}
	local function register(species)
		check(not ids[species.Id], "Duplicate id: " .. species.Id)
		check(not names[species.Name], "Duplicate name: " .. species.Name)
		ids[species.Id] = true
		names[species.Name] = true
		check(BlobConfig.Rarities[species.Rarity] ~= nil, "Bad rarity on " .. species.Id)
		check(type(species.Income) == "number" and species.Income > 0, "Bad income on " .. species.Id)
	end
	for _, species in foundations do
		register(species)
	end
	for _, species in RecipeBook.GetHybrids() do
		register(species)
		check(species.Parents ~= nil and #species.Parents == 2, "Hybrid without two parents: " .. species.Id)
	end

	-- Every pair has a valid result, order does not matter, self-fusion is refused
	local reachable = 0
	for i = 1, n do
		local a = foundations[i].Id
		check(RecipeBook.GetResult(a, a) == nil, "Self-fusion allowed for " .. a)
		for j = i + 1, n do
			local b = foundations[j].Id
			local ab, ba = RecipeBook.GetResult(a, b), RecipeBook.GetResult(b, a)
			check(ab ~= nil and RecipeBook.IsValid(ab), "No valid result for " .. a .. " + " .. b)
			check(ab == ba, "Order changes result for " .. a .. " + " .. b)
			if ab then
				reachable += 1
			end
		end
	end
	check(reachable == expectedRecipes, "Some recipes are unreachable")

	-- Hybrids cannot be fused again
	local someHybrid = RecipeBook.GetHybrids()[1]
	if someHybrid then
		check(RecipeBook.GetResult(someHybrid.Id, foundations[1].Id) == nil, "Hybrid fusion should be refused")
	end

	-- Prototype species exist and can spawn
	for _, id in BlobConfig.PrototypeSpecies do
		check(RecipeBook.IsFoundation(id), "Prototype species missing: " .. id)
	end
	check(#SpawnConfig.GetPool() > 0, "Wild spawn pool is empty")

	-- Mutation chances add to 100
	local total = 0
	for _, mutation in MutationConfig.List do
		total += mutation.Chance
	end
	check(math.abs(total - 100) < 0.001, "Mutation chances add up to " .. total)

	local passed = #failures == 0
	if passed then
		print(string.format("[RecipeTests] PASSED: %d foundation species, %d recipes, %d hybrids, %d species in total.", n, RecipeBook.CountRecipes(), #RecipeBook.GetHybrids(), RecipeBook.CountSpecies()))
	else
		for _, message in failures do
			warn("[RecipeTests] FAIL:", message)
		end
		warn(string.format("[RecipeTests] %d check(s) failed.", #failures))
	end
	return passed, failures
end

return RecipeTests
]==])
writeScript(server, "Script", "GameServer", [==[
-- GameServer (Script)
-- Location: ServerScriptService > Server > GameServer
-- Starts the server side of the game and handles players joining and leaving.
-- Now: plot ownership, wild blobs, species discovery and the fusion core.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local EconomyConfig = require(Shared:WaitForChild("EconomyConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))

local Services = script.Parent:WaitForChild("Services")
local PlotService = require(Services:WaitForChild("PlotService"))
local BlobService = require(Services:WaitForChild("BlobService"))
local DiscoveryService = require(Services:WaitForChild("DiscoveryService"))
local WildBlobService = require(Services:WaitForChild("WildBlobService"))
local _FusionService = require(Services:WaitForChild("FusionService")) -- used from Phase 3

local TAG = "[Merge a Blob]"

-- TESTING ONLY (Studio): give every new player one of each of the 16
-- prototype species, so you can try fusions straight away.
local DEBUG_GIVE_PROTOTYPE_SPECIES = false

-- Run the recipe tests every time you press Play in Studio
if RunService:IsStudio() then
	local tests = script.Parent:FindFirstChild("Tests")
	local recipeTests = tests and tests:FindFirstChild("RecipeTests")
	if recipeTests then
		task.spawn(function()
			require(recipeTests).Run()
		end)
	end
end

PlotService.Init()
WildBlobService.Init()

local function onPlayerAdded(player: Player)
	local plot = PlotService.AssignPlot(player)
	if not plot then
		warn(TAG, "No free plot for", player.Name)
		player:Kick("Sorry, this server is full. Please join another server.")
		return
	end
	DiscoveryService.InitPlayer(player)

	-- Phase 5 will load saved blobs here. New players start with
	-- EconomyConfig.StartingBlobs (empty by default: they catch wild blobs instead).
	local starting = EconomyConfig.StartingBlobs
	if DEBUG_GIVE_PROTOTYPE_SPECIES and RunService:IsStudio() then
		starting = BlobConfig.PrototypeSpecies
	end
	for _, speciesId in starting do
		if type(speciesId) == "string" then
			local _, problem = BlobService.SpawnBlob(player, speciesId)
			if problem then
				warn(TAG, "Could not give", player.Name, speciesId, problem)
			end
		end
	end

	print(TAG, string.format("%s owns %s with %d blob(s).", player.Name, plot.Name, BlobService.CountBlobs(player)))
end

local function onPlayerRemoving(player: Player)
	BlobService.ClearPlayer(player)
	DiscoveryService.ClearPlayer(player)
	PlotService.ReleasePlot(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
-- Players who joined before this script finished loading (common in Studio)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

WildBlobService.Start()

print(
	TAG,
	string.format(
		"Server ready: %d plots, %d foundation species, %d fusion recipes, %d wild blobs.",
		#PlotService.GetAllPlots(),
		#RecipeBook.GetFoundations(),
		RecipeBook.CountRecipes(),
		WildBlobService.Count()
	)
)
]==])

-- Client
local controllers = folder(client, "Controllers")
writeScript(controllers, "ModuleScript", "BlobAnimator", [==[
-- BlobAnimator (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > BlobAnimator
-- Makes every blob near the camera gently bounce and sway. Also runs the
-- Rainbow and Glitched mutation effects. Runs only on
-- each player's own computer, so it costs the server nothing.

local RunService = game:GetService("RunService")

local BlobAnimator = {}

local MAX_DISTANCE = 140 -- blobs further away than this stay still
local BOUNCE_HEIGHT = 0.5
local BOUNCE_SPEED = 2.4

local blobs: { [Model]: number } = {} -- model -> random phase so blobs don't bounce in sync

local function track(instance: Instance)
	if instance:IsA("Model") and instance:GetAttribute("BlobId") then
		blobs[instance] = math.random() * math.pi * 2
	end
end

local function untrack(instance: Instance)
	blobs[instance :: Model] = nil
end

local function step()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local camPos = camera.CFrame.Position
	local t = os.clock()
	local rainbow = Color3.fromHSV((t * 0.15) % 1, 0.55, 1)

	for model, phase in blobs do
		local base = model:GetAttribute("BaseCFrame")
		local body = model.PrimaryPart
		if typeof(base) ~= "CFrame" or not body then
			continue
		end
		if (base.Position - camPos).Magnitude > MAX_DISTANCE then
			continue
		end
		local wave = t * BOUNCE_SPEED + phase
		local hop = math.abs(math.sin(wave)) * BOUNCE_HEIGHT
		local sway = math.sin(wave * 0.5) * math.rad(6)
		model:PivotTo(base * CFrame.new(0, hop, 0) * CFrame.Angles(0, sway, 0))

		if model:GetAttribute("Rainbow") then
			body.Color = rainbow
		end
		if model:GetAttribute("Glitch") then
			body.Transparency = if math.random() < 0.04 then 0.6 else 0
		end
	end
end

function BlobAnimator.Start()
	local map = workspace:WaitForChild("Map")
	-- Blobs on plots, and wild blobs around the island
	for _, container in { map:WaitForChild("Plots"), map:WaitForChild("WildBlobs") } do
		for _, descendant in container:GetDescendants() do
			track(descendant)
		end
		container.DescendantAdded:Connect(track)
		container.DescendantRemoving:Connect(untrack)
		-- Blob attributes can arrive a moment after the model itself
		container.DescendantAdded:Connect(function(instance)
			if instance:IsA("Model") and not instance:GetAttribute("BlobId") then
				instance:GetAttributeChangedSignal("BlobId"):Once(function()
					track(instance)
				end)
			end
		end)
	end
	RunService.RenderStepped:Connect(step)
end

return BlobAnimator
]==])
writeScript(controllers, "ModuleScript", "NotificationController", [==[
-- NotificationController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > NotificationController
-- Shows short messages at the top of the screen when the server sends them
-- through ReplicatedStorage > Remotes > Notify. Phase 4 restyles this.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local NotificationController = {}

local MAX_VISIBLE = 4
local SHOW_SECONDS = 3.5

local holder: Frame

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Notifications"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	holder = Instance.new("Frame")
	holder.Name = "Holder"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position = UDim2.new(0.5, 0, 0, 12)
	holder.Size = UDim2.new(0.9, 0, 0.4, 0)
	holder.Parent = gui

	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = Vector2.new(520, math.huge)
	constraint.Parent = holder

	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = holder
end

function NotificationController.Show(text: string, color: Color3?)
	if not holder then
		return
	end
	local toasts = {}
	for _, child in holder:GetChildren() do
		if child:IsA("TextLabel") then
			table.insert(toasts, child)
		end
	end
	if #toasts >= MAX_VISIBLE then
		toasts[1]:Destroy()
	end

	local toast = Instance.new("TextLabel")
	toast.Name = "Toast"
	toast.LayoutOrder = math.floor(os.clock() * 1000)
	toast.Size = UDim2.new(1, 0, 0, 44)
	toast.BackgroundColor3 = Color3.fromRGB(30, 30, 45)
	toast.BackgroundTransparency = 0.15
	toast.Font = Enum.Font.FredokaOne
	toast.TextScaled = true
	toast.Text = text
	toast.TextColor3 = color or Color3.new(1, 1, 1)
	toast.TextTransparency = 1

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = toast
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingBottom = UDim.new(0, 6)
	padding.Parent = toast
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = toast.TextColor3
	stroke.Thickness = 2
	stroke.Parent = toast

	toast.Parent = holder
	TweenService:Create(toast, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()
	task.delay(SHOW_SECONDS, function()
		if toast.Parent then
			local fade = TweenService:Create(toast, TweenInfo.new(0.4), { TextTransparency = 1, BackgroundTransparency = 1 })
			fade:Play()
			fade.Completed:Wait()
			toast:Destroy()
		end
	end)
end

function NotificationController.Start()
	build()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent
	remote.OnClientEvent:Connect(function(text, color)
		if type(text) == "string" then
			NotificationController.Show(text, if typeof(color) == "Color3" then color else nil)
		end
	end)
end

return NotificationController
]==])
writeScript(client, "LocalScript", "ClientMain", [==[
-- ClientMain (LocalScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > ClientMain
-- Starts every client controller. Later phases add the UIController here.

local Controllers = script.Parent:WaitForChild("Controllers")
local BlobAnimator = require(Controllers:WaitForChild("BlobAnimator"))
local NotificationController = require(Controllers:WaitForChild("NotificationController"))

NotificationController.Start()
BlobAnimator.Start()

print("[Merge a Blob] Client ready (Phase 2).")
]==])

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
print(TAG, "Done! Press Play to test.")
