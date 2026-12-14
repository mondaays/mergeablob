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
-- Every blob level in the game. Change names, colours or income here and
-- every other script picks up the change automatically.

export type BlobLevel = {
	Level: number,
	Name: string,
	Emoji: string,
	Rarity: string,
	Income: number, -- cash per second, before mutations and multipliers
	Color: Color3, -- main body colour
	SecondaryColor: Color3, -- accents, highlights and particles
	Material: Enum.Material,
	Glow: boolean, -- adds a soft light and highlight
	Particles: boolean, -- adds sparkle particles
}

local BlobConfig = {}

BlobConfig.MaxLevel = 15

BlobConfig.RarityColors = {
	Common = Color3.fromRGB(200, 200, 200),
	Uncommon = Color3.fromRGB(90, 220, 110),
	Rare = Color3.fromRGB(70, 150, 255),
	Epic = Color3.fromRGB(180, 90, 255),
	Legendary = Color3.fromRGB(255, 190, 40),
	Mythical = Color3.fromRGB(255, 80, 160),
	Divine = Color3.fromRGB(255, 245, 190),
	Secret = Color3.fromRGB(40, 40, 40),
	Ultimate = Color3.fromRGB(255, 60, 60),
}

local function level(
	n: number,
	name: string,
	emoji: string,
	rarity: string,
	income: number,
	color: Color3,
	secondary: Color3,
	material: Enum.Material,
	glow: boolean,
	particles: boolean
): BlobLevel
	return {
		Level = n,
		Name = name,
		Emoji = emoji,
		Rarity = rarity,
		Income = income,
		Color = color,
		SecondaryColor = secondary,
		Material = material,
		Glow = glow,
		Particles = particles,
	}
end

local SMOOTH = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon
local GLASS = Enum.Material.Glass
local ICE = Enum.Material.Ice
local FOIL = Enum.Material.Foil

BlobConfig.Levels = {
	level(1, "Basic Blob", "🟢", "Common", 1, Color3.fromRGB(110, 220, 90), Color3.fromRGB(170, 255, 150), SMOOTH, false, false),
	level(2, "Aqua Blob", "🔵", "Common", 3, Color3.fromRGB(60, 150, 255), Color3.fromRGB(150, 210, 255), SMOOTH, false, false),
	level(3, "Lemon Blob", "🟡", "Uncommon", 9, Color3.fromRGB(255, 225, 60), Color3.fromRGB(255, 250, 170), SMOOTH, false, false),
	level(4, "Flame Blob", "🟠", "Uncommon", 27, Color3.fromRGB(255, 130, 40), Color3.fromRGB(255, 220, 90), SMOOTH, false, true),
	level(5, "Toxic Blob", "🟣", "Rare", 81, Color3.fromRGB(150, 60, 220), Color3.fromRGB(120, 255, 90), SMOOTH, false, true),
	level(6, "Frost Blob", "🧊", "Rare", 243, Color3.fromRGB(170, 235, 255), Color3.fromRGB(255, 255, 255), ICE, true, true),
	level(7, "Chocolate Blob", "🍫", "Epic", 729, Color3.fromRGB(120, 70, 40), Color3.fromRGB(240, 200, 160), SMOOTH, false, true),
	level(8, "Rainbow Blob", "🌈", "Epic", 2187, Color3.fromRGB(255, 90, 170), Color3.fromRGB(90, 200, 255), SMOOTH, true, true),
	level(9, "Royal Blob", "👑", "Legendary", 6561, Color3.fromRGB(240, 190, 40), Color3.fromRGB(130, 50, 200), FOIL, true, true),
	level(10, "Diamond Blob", "💎", "Legendary", 19683, Color3.fromRGB(80, 240, 255), Color3.fromRGB(230, 255, 255), GLASS, true, true),
	level(11, "Galaxy Blob", "🌌", "Mythical", 59049, Color3.fromRGB(70, 30, 130), Color3.fromRGB(200, 150, 255), SMOOTH, true, true),
	level(12, "Celestial Blob", "☀️", "Divine", 177147, Color3.fromRGB(255, 250, 235), Color3.fromRGB(255, 205, 70), SMOOTH, true, true),
	level(13, "Void Blob", "🕳️", "Secret", 531441, Color3.fromRGB(20, 15, 30), Color3.fromRGB(160, 60, 255), SMOOTH, true, true),
	level(14, "Cosmic Blob", "🪐", "Secret", 1594323, Color3.fromRGB(30, 40, 110), Color3.fromRGB(255, 120, 220), SMOOTH, true, true),
	level(15, "God Blob", "⚡", "Ultimate", 4782969, Color3.fromRGB(255, 215, 60), Color3.fromRGB(255, 255, 200), NEON, true, true),
}

-- Returns the config for a level, or nil if the level does not exist.
function BlobConfig.Get(levelNumber: number): BlobLevel?
	return BlobConfig.Levels[levelNumber]
end

-- Base income per second for a level (0 for an invalid level).
function BlobConfig.GetIncome(levelNumber: number): number
	local data = BlobConfig.Levels[levelNumber]
	return if data then data.Income else 0
end

-- True when the level is a real blob level.
function BlobConfig.IsValidLevel(levelNumber: any): boolean
	return type(levelNumber) == "number"
		and levelNumber == math.floor(levelNumber)
		and levelNumber >= 1
		and levelNumber <= BlobConfig.MaxLevel
end

-- True when two blobs of this level can merge (the top level cannot).
function BlobConfig.CanMerge(levelNumber: number): boolean
	return BlobConfig.IsValidLevel(levelNumber) and levelNumber < BlobConfig.MaxLevel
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
EconomyConfig.BuyBlobLevel = 1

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
-- Mutation chances and income multipliers. Chances are percentages and
-- should add up to 100. Rolls happen on the server only.

export type Mutation = {
	Name: string,
	Chance: number, -- percent
	Multiplier: number,
	Color: Color3, -- tint used for effects and UI labels
}

local MutationConfig = {}

MutationConfig.Default = "Normal"

-- Mutated blobs are skipped by Merge All / Auto Merge unless the player opts in.
MutationConfig.ExcludeMutatedFromAutoMerge = true

MutationConfig.List = {
	{ Name = "Normal", Chance = 90, Multiplier = 1, Color = Color3.fromRGB(255, 255, 255) },
	{ Name = "Shiny", Chance = 6, Multiplier = 2, Color = Color3.fromRGB(180, 240, 255) },
	{ Name = "Golden", Chance = 3, Multiplier = 5, Color = Color3.fromRGB(255, 205, 50) },
	{ Name = "Glitched", Chance = 0.9, Multiplier = 10, Color = Color3.fromRGB(0, 255, 140) },
	{ Name = "Corrupted", Chance = 0.1, Multiplier = 25, Color = Color3.fromRGB(200, 20, 60) },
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
check(#BlobConfig.Levels == BlobConfig.MaxLevel, "BlobConfig should have " .. BlobConfig.MaxLevel .. " levels")
for i, data in BlobConfig.Levels do
	check(data.Level == i, "Blob level " .. i .. " has the wrong Level number")
end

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
			"Phase 1 OK: %d blob levels, %d mutations, %d plots with %d/%d slots. Top blob: %s ($%d/sec).",
			#BlobConfig.Levels,
			#MutationConfig.List,
			plotCount,
			EconomyConfig.StartingSlots,
			EconomyConfig.MaxSlots,
			BlobConfig.Levels[BlobConfig.MaxLevel].Name,
			BlobConfig.Levels[BlobConfig.MaxLevel].Income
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

print("[Merge a Blob] Client ready. It can see " .. #BlobConfig.Levels .. " blob levels.")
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
