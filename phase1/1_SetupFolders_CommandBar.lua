--[[
	Merge a Blob — Phase 1, Step 1: Folder structure
	HOW TO USE: View > Command Bar, paste ALL of this, press Enter (edit mode, not Play).
	Safe to run again: anything that already exists is kept as it is,
	so your edits to configs and scripts are never overwritten.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Players = game:GetService("Players")
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")

local TAG = "[Merge a Blob setup]"
local created, kept = 0, 0

local function getOrCreate(parent: Instance, className: string, name: string): (Instance, boolean)
	local existing = parent:FindFirstChild(name)
	if existing then
		kept += 1
		return existing, false
	end
	local instance = Instance.new(className)
	instance.Name = name
	instance.Parent = parent
	created += 1
	return instance, true
end

local function setSource(scriptInstance: Instance, source: string)
	local ok = pcall(function()
		(scriptInstance :: any).Source = source
	end)
	if not ok then
		-- Collaborative editing is on: use the script editor API instead.
		ScriptEditorService:UpdateSourceAsync(scriptInstance :: any, function()
			return source
		end)
	end
end

local function makeScript(parent: Instance, className: string, name: string, source: string)
	local scriptInstance, isNew = getOrCreate(parent, className, name)
	if isNew then
		setSource(scriptInstance, source)
		print(TAG, "Created", scriptInstance:GetFullName())
	else
		print(TAG, "Kept existing", scriptInstance:GetFullName())
	end
end

local recording = ChangeHistoryService:TryBeginRecording("Merge a Blob folder setup")

-- ReplicatedStorage: code and data both server and client can read
local shared = getOrCreate(ReplicatedStorage, "Folder", "Shared")
getOrCreate(ReplicatedStorage, "Folder", "Remotes")
getOrCreate(shared, "Folder", "Modules") -- BlobModelGenerator goes here in Phase 2

makeScript(shared, "ModuleScript", "BlobConfig", [==[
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
makeScript(shared, "ModuleScript", "EconomyConfig", [==[
-- EconomyConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > EconomyConfig
-- All money and progression numbers live here so they are easy to balance.
-- Values marked "placeholder" are starting guesses: tune them after playtesting.

local EconomyConfig = {}

-- Players and plots
EconomyConfig.MaxPlayers = 8 -- also set Max Players to 8 on Creator Hub before launch
EconomyConfig.PlotCount = 8

-- New player
EconomyConfig.StartingCash = 100
EconomyConfig.StartingBlobs = {} -- start with no blobs: catch wild ones (see SpawnConfig)

-- Buying blobs
EconomyConfig.BlobPrice = 50
EconomyConfig.BuyBlobGivesRandomSpecies = true -- Buy Blob gives a random wild-pool species (Phase 3)

-- Plot slots
EconomyConfig.StartingSlots = 16
EconomyConfig.SlotsPerExpansion = 16
EconomyConfig.MaxSlots = 64
EconomyConfig.SlotColumns = 8 -- slots per row on the plot (8 x 8 = 64)

-- Cost to unlock each capacity tier (placeholder)
EconomyConfig.ExpansionCosts = {
	[32] = 2500,
	[48] = 75000,
	[64] = 2500000,
}

-- Income
EconomyConfig.IncomeTickSeconds = 1

-- Offline earnings
EconomyConfig.OfflineEarningsCapHours = 4
EconomyConfig.OfflineEarningsRate = 0.5 -- placeholder: 50% of normal income while away

-- Rebirths (placeholder)
EconomyConfig.RebirthBaseCost = 1000000
EconomyConfig.RebirthCostMultiplier = 3 -- each rebirth costs 3x the previous
EconomyConfig.RebirthIncomeBonus = 0.5 -- +50% income per rebirth

-- Anti-spam: minimum seconds between requests of the same kind from one player
EconomyConfig.RequestCooldown = 0.15

-- Number of slots for a given number of purchased expansions (0 to 3).
function EconomyConfig.GetCapacity(expansions: number): number
	return math.clamp(
		EconomyConfig.StartingSlots + expansions * EconomyConfig.SlotsPerExpansion,
		EconomyConfig.StartingSlots,
		EconomyConfig.MaxSlots
	)
end

-- Cost of the next rebirth for a player with this many rebirths.
function EconomyConfig.GetRebirthCost(rebirths: number): number
	return EconomyConfig.RebirthBaseCost * EconomyConfig.RebirthCostMultiplier ^ rebirths
end

-- Permanent income multiplier for a player with this many rebirths.
function EconomyConfig.GetRebirthMultiplier(rebirths: number): number
	return 1 + rebirths * EconomyConfig.RebirthIncomeBonus
end

return EconomyConfig
]==])
makeScript(shared, "ModuleScript", "MutationConfig", [==[
-- MutationConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > MutationConfig
-- Mutations are separate from species: any blob can carry any mutation.
-- Chances are percentages and should add up to 100. Rolls happen on the
-- server only, after a successful fusion.
--
-- Luck multiplies every non-Normal chance; Normal gets whatever is left
-- (at 5x luck Normal is 0%). If the boosted chances pass 100% they are
-- scaled back down so they add up to 100.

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

-- Chance (percent) of every mutation at a luck multiplier: { [name] = percent }
function MutationConfig.GetChances(luck: number?): { [string]: number }
	local multiplier = if type(luck) == "number" and luck == luck then math.max(luck, 0) else 1
	local chances = {}
	local special = 0
	for _, mutation in MutationConfig.List do
		if mutation.Name ~= MutationConfig.Default then
			chances[mutation.Name] = mutation.Chance * multiplier
			special += chances[mutation.Name]
		end
	end
	if special > 100 then
		for name, chance in chances do
			chances[name] = chance * 100 / special
		end
		special = 100
	end
	chances[MutationConfig.Default] = 100 - special
	return chances
end

-- Picks a random mutation name. luck is the player's mutation luck (1 = normal).
-- Call on the server only.
function MutationConfig.Roll(rng: Random?, luck: number?): string
	local random = rng or Random.new()
	local chances = MutationConfig.GetChances(luck)
	local roll = random:NextNumber() * 100
	local running = 0
	for _, mutation in MutationConfig.List do
		running += chances[mutation.Name]
		if roll < running then
			return mutation.Name
		end
	end
	return MutationConfig.Default
end

return MutationConfig
]==])

-- ServerScriptService: server-only logic
local server = getOrCreate(ServerScriptService, "Folder", "Server")
getOrCreate(server, "Folder", "Services") -- DataService, PlotService, BlobService... in later phases
makeScript(server, "Script", "GameServer", [==[
-- GameServer (Script)
-- Location: ServerScriptService > Server > GameServer
-- Phase 1 version: loads the shared configs and checks the generated map.
-- Later phases replace this with the real game start-up code.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local EconomyConfig = require(Shared:WaitForChild("EconomyConfig"))
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))

local TAG = "[Merge a Blob]"
local problems = 0

local function check(ok: boolean, message: string)
	if not ok then
		problems += 1
		warn(TAG, "PROBLEM:", message)
	end
end

-- Config checks
check(#BlobConfig.Foundations == 64, "BlobConfig should have 64 foundation species")

local chanceTotal = 0
for _, mutation in MutationConfig.List do
	chanceTotal += mutation.Chance
end
check(math.abs(chanceTotal - 100) < 0.001, "Mutation chances add up to " .. chanceTotal .. ", not 100")

-- Map checks
local map = workspace:FindFirstChild("Map")
check(map ~= nil, "Workspace > Map is missing. Run GenerateMap in the Command Bar.")

local plotsFolder = map and map:FindFirstChild("Plots")
local plotCount = 0
if plotsFolder then
	for _, plot in plotsFolder:GetChildren() do
		plotCount += 1
		local slots = plot:FindFirstChild("Slots")
		local slotCount = slots and #slots:GetChildren() or 0
		local unlocked = 0
		if slots then
			for _, slot in slots:GetChildren() do
				if slot:GetAttribute("Unlocked") then
					unlocked += 1
				end
			end
		end
		check(slotCount == EconomyConfig.MaxSlots, plot.Name .. " has " .. slotCount .. " slots, expected " .. EconomyConfig.MaxSlots)
		check(unlocked == EconomyConfig.StartingSlots, plot.Name .. " has " .. unlocked .. " unlocked slots, expected " .. EconomyConfig.StartingSlots)
		check(plot:FindFirstChild("BuyButton", true) ~= nil, plot.Name .. " is missing its BuyButton")
		check(plot:FindFirstChild("Sign", true) ~= nil, plot.Name .. " is missing its Sign")
	end
end
check(plotCount == EconomyConfig.PlotCount, "Found " .. plotCount .. " plots, expected " .. EconomyConfig.PlotCount)

if problems == 0 then
	print(
		TAG,
		string.format(
			"Phase 1 OK: %d foundation species, %d mutations, %d plots with %d/%d slots.",
			#BlobConfig.Foundations,
			#MutationConfig.List,
			plotCount,
			EconomyConfig.StartingSlots,
			EconomyConfig.MaxSlots
		)
	)
else
	warn(TAG, "Phase 1 finished with", problems, "problem(s). Read the warnings above.")
end

Players.PlayerAdded:Connect(function(player)
	print(TAG, player.Name, "joined. Plots and blobs arrive in Phase 2.")
end)
]==])

-- ServerStorage: server-only assets
getOrCreate(ServerStorage, "Folder", "BlobAssets")

-- StarterPlayerScripts: client code
local starterPlayerScripts = StarterPlayer:FindFirstChildOfClass("StarterPlayerScripts")
	or Instance.new("StarterPlayerScripts", StarterPlayer)
local client = getOrCreate(starterPlayerScripts, "Folder", "Client")
getOrCreate(client, "Folder", "Controllers") -- UIController and friends in later phases
makeScript(client, "LocalScript", "ClientMain", [==[
-- ClientMain (LocalScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > ClientMain
-- Phase 1 version: confirms the client can read the shared configs.
-- Later phases start the UIController and other client controllers from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))

print("[Merge a Blob] Client ready. It can see " .. #BlobConfig.Foundations .. " foundation species.")
]==])

-- Eight players per server (Studio may not allow this from a script; Game Settings works too)
if not pcall(function()
	Players.MaxPlayers = 8
end) then
	print(TAG, "Set Max Players to 8 yourself on Creator Hub before launch.")
end

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end

print(TAG, string.format("Done. Created %d new items, kept %d existing. Next: run GenerateMap.", created, kept))
