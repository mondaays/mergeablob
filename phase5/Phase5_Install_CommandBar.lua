--[[
	Merge a Blob — Phase 5 installer: biomes
	HOW TO USE: View > Command Bar, paste ALL of this, press Enter (edit mode, not Play).
	Needs Phases 1 to 4 installed first. Safe to run again.

	New scripts:
	  ReplicatedStorage > Shared > BiomeConfig (only if missing: your numbers are kept)
	  ServerScriptService > Server > Services > BiomeService
	  StarterPlayerScripts > Client > Controllers > BiomeController
	Replaced: SpawnConfig (per-biome rarity chances), WildBlobService (spawns in every biome)
	Changed (small edits): GameServer, ClientMain
	Added: Remotes > UnlockBiome (RemoteFunction) and Workspace > Map > Biomes
	  (7 islands with bridges and gates). Trees in the way of the bridges are removed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")

local TAG = "[Merge a Blob Phase 5]"

local function need(parent: Instance?, name: string): Instance
	local child = parent and parent:FindFirstChild(name)
	assert(child, TAG .. " Missing " .. name .. ". Install Phases 1 to 4 first.")
	return child :: Instance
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

-- Applies { old, new } text changes to an existing script. Skips changes
-- that are already there, so running the installer twice is safe.
local function patch(scriptInstance: Instance, changes: { { string } })
	local source = (scriptInstance :: any).Source
	for _, change in changes do
		local old, new = change[1], change[2]
		if string.find(source, new, 1, true) then
			continue
		end
		local first, last = string.find(source, old, 1, true)
		assert(first, TAG .. " " .. scriptInstance.Name .. ": couldn't find the text to change. Was it edited by hand? Reinstall Phases 2 to 4 first.")
		source = source:sub(1, first - 1) .. new .. source:sub(last + 1)
	end
	if source ~= (scriptInstance :: any).Source then
		writeScript(scriptInstance.Parent :: Instance, scriptInstance.ClassName, scriptInstance.Name, source)
	else
		print(TAG, "Already up to date:", scriptInstance:GetFullName())
	end
end

local shared = need(ReplicatedStorage, "Shared")
local modules = need(shared, "Modules")
local server = need(ServerScriptService, "Server")
local services = need(server, "Services")
local client = need(StarterPlayer:FindFirstChildOfClass("StarterPlayerScripts"), "Client")
local controllers = need(client, "Controllers")
local remotes = need(ReplicatedStorage, "Remotes")
need(services, "CurrencyService")
need(modules, "NumberFormat")

need(services, "BackpackService")
need(services, "UpgradeService")

if game:GetService("RunService"):IsRunning() then
	warn(TAG, "Stop the playtest first. Run this in edit mode.")
	return
end

local recording = ChangeHistoryService:TryBeginRecording("Install Merge a Blob Phase 5")

if not remotes:FindFirstChild("UnlockBiome") then
	local r = Instance.new("RemoteFunction")
	r.Name = "UnlockBiome"
	r.Parent = remotes
	print(TAG, "Created", r:GetFullName())
end

-- Configs
if not shared:FindFirstChild("BiomeConfig") then
	writeScript(shared, "ModuleScript", "BiomeConfig", [==[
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
]==])
else
	print(TAG, "Kept your BiomeConfig")
end
local spawnConfig = shared:FindFirstChild("SpawnConfig")
if spawnConfig and string.find((spawnConfig :: any).Source, "GetBiomeTable", 1, true) then
	print(TAG, "Kept your SpawnConfig")
else
	writeScript(shared, "ModuleScript", "SpawnConfig", [==[
-- SpawnConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > SpawnConfig
-- Wild blob spawning. Every biome (see BiomeConfig) spawns its own species.
-- Each spawn first rolls a rarity using RarityChances, then picks one of the
-- biome's species of that rarity at random. If a biome has no species of
-- a rarity, that chance goes to the nearest MORE COMMON rarity it has (or
-- the nearest rarer one if there is none). Rarities rarer than anything in
-- the biome are left out. So rare blobs keep their real chance everywhere.

local Shared = script.Parent
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local BiomeConfig = require(Shared:WaitForChild("BiomeConfig"))

local SpawnConfig = {}

SpawnConfig.Enabled = true
SpawnConfig.SpawnInterval = 1 -- seconds between spawns (one biome per spawn)
SpawnConfig.Lifetime = 90 -- seconds before an uncollected blob disappears
SpawnConfig.RareLifetime = 120 -- Legendary and rarer last longer
SpawnConfig.CollectDistance = 10 -- how close a player must be to collect (Collect Range upgrade raises it)
SpawnConfig.AnnounceFromRarity = "Legendary" -- tell the whole server when a blob this rare appears
-- After catching a Legendary or rarer wild blob, a player must wait this
-- long before catching another one, so one player can't take every rare spawn
SpawnConfig.RareCooldown = 60

-- Percent chance of each rarity for a wild spawn
SpawnConfig.RarityChances = {
	Common = 50,
	Uncommon = 25,
	Rare = 15,
	Epic = 7,
	Legendary = 2,
	Mythical = 0.8,
	Divine = 0.19,
	Secret = 0.01,
}

-- Most common first. Secret is for special species added in later updates.
SpawnConfig.RarityOrder = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical", "Divine", "Secret" }

local function speciesByRarity(biomeId: string): { [string]: { string } }
	local biome = BiomeConfig.Get(biomeId)
	local groups = {}
	if not biome then
		return groups
	end
	for _, speciesId in biome.Species do
		for _, f in BlobConfig.Foundations do
			if f.Id == speciesId then
				groups[f.Rarity] = groups[f.Rarity] or {}
				table.insert(groups[f.Rarity], speciesId)
				break
			end
		end
	end
	return groups
end

-- { { Id = speciesId, Chance = percent } } for one biome
function SpawnConfig.GetBiomeTable(biomeId: string): { { Id: string, Chance: number } }
	local groups = speciesByRarity(biomeId)
	local order = SpawnConfig.RarityOrder
	-- Move each rarity's chance to a rarity this biome actually has
	local chanceOf: { [string]: number } = {}
	local total = 0
	local rarest = 0
	for index, rarity in order do
		if groups[rarity] then
			rarest = index
		end
	end
	for index, rarity in order do
		if index > rarest then
			break
		end
		local chance = SpawnConfig.RarityChances[rarity] or 0
		local target = nil
		for i = index, 1, -1 do
			if groups[order[i]] then
				target = order[i]
				break
			end
		end
		if not target then
			for i = index + 1, #order do
				if groups[order[i]] then
					target = order[i]
					break
				end
			end
		end
		if target and chance > 0 then
			chanceOf[target] = (chanceOf[target] or 0) + chance
			total += chance
		end
	end
	local result = {}
	if total <= 0 then
		return result
	end
	for rarity, list in groups do
		local share = (chanceOf[rarity] or 0) / total * 100 / #list
		for _, speciesId in list do
			table.insert(result, { Id = speciesId, Chance = share })
		end
	end
	table.sort(result, function(a, b)
		return a.Chance > b.Chance
	end)
	return result
end

-- Picks a random species for a biome. Call on the server only.
function SpawnConfig.RollSpecies(rng: Random?, biomeId: string?): string?
	local random = rng or Random.new()
	local entries = SpawnConfig.GetBiomeTable(biomeId or BiomeConfig.Start)
	local roll = random:NextNumber() * 100
	local running = 0
	for _, entry in entries do
		running += entry.Chance
		if roll < running then
			return entry.Id
		end
	end
	return entries[1] and entries[1].Id
end

-- Every species that can spawn anywhere, with its chance in its own biome
function SpawnConfig.GetPool(): { { Id: string, Weight: number } }
	local pool = {}
	for _, biome in BiomeConfig.List do
		for _, entry in SpawnConfig.GetBiomeTable(biome.Id) do
			table.insert(pool, { Id = entry.Id, Weight = entry.Chance })
		end
	end
	return pool
end

-- Chance (percent) that a spawn in the species' own biome is this species
function SpawnConfig.GetChance(speciesId: string): number
	local biomeId = BiomeConfig.GetBiomeOf(speciesId)
	if not biomeId then
		return 0
	end
	for _, entry in SpawnConfig.GetBiomeTable(biomeId) do
		if entry.Id == speciesId then
			return entry.Chance
		end
	end
	return 0
end

return SpawnConfig
]==])
end

-- Scripts
writeScript(services, "ModuleScript", "BiomeService", [==[
-- BiomeService (ModuleScript)
-- Location: ServerScriptService > Server > Services > BiomeService
-- Which biomes each player has unlocked. Unlock a biome by holding E at its
-- gate (end of the bridge) or with Remotes > UnlockBiome. Unlocked biomes
-- are player attributes "Biome_<Id>" = true; the client uses them to open
-- the gates for that player only. The server also sends anyone who gets
-- into a locked biome back to their plot.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BiomeConfig = require(Shared:WaitForChild("BiomeConfig"))
local NumberFormat = require(Shared:WaitForChild("Modules"):WaitForChild("NumberFormat"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local NotifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent
local UnlockRemote = Remotes:WaitForChild("UnlockBiome") :: RemoteFunction

local Services = script.Parent
local PlotService = require(Services:WaitForChild("PlotService"))
local CurrencyService = require(Services:WaitForChild("CurrencyService"))

local BiomeService = {}

local RED = Color3.fromRGB(255, 120, 120)
local unlocked: { [Player]: { [string]: boolean } } = {}
local lastRequest: { [Player]: number } = {}
local regions: { { Id: string, Part: BasePart } } = {}
local mainGround: BasePart? = nil
local running = false

local function notify(player: Player, text: string, color: Color3?)
	NotifyRemote:FireClient(player, text, color)
end

local function inside(part: BasePart, position: Vector3, margin: number): boolean
	local p = part.CFrame:PointToObjectSpace(position)
	return math.abs(p.X) <= part.Size.X / 2 + margin and math.abs(p.Z) <= part.Size.Z / 2 + margin and p.Y > -30 and p.Y < 80
end

-- The biome at a world position, or nil (bridges and the sky count as none)
function BiomeService.GetBiomeAt(position: Vector3): string?
	for _, region in regions do
		if inside(region.Part, position, 0) then
			return region.Id
		end
	end
	if mainGround and inside(mainGround, position, 0) then
		return BiomeConfig.Start
	end
	return nil
end

-- The Ground part of a biome island (nil for the starting island)
function BiomeService.GetGround(biomeId: string): BasePart?
	for _, region in regions do
		if region.Id == biomeId then
			return region.Part
		end
	end
	return nil
end

function BiomeService.IsUnlocked(player: Player, biomeId: string): boolean
	if biomeId == BiomeConfig.Start then
		return true
	end
	local mine = unlocked[player]
	return mine ~= nil and mine[biomeId] == true
end

local function sync(player: Player)
	for _, biome in BiomeConfig.List do
		player:SetAttribute("Biome_" .. biome.Id, BiomeService.IsUnlocked(player, biome.Id))
	end
end

-- Buys a biome. Returns true, or false and a reason.
function BiomeService.Unlock(player: Player, biomeId: any): (boolean, string?)
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < 0.3 then
		return false, nil
	end
	lastRequest[player] = now
	local biome = if type(biomeId) == "string" then BiomeConfig.Get(biomeId) else nil
	if not biome or not unlocked[player] then
		return false, "Unknown biome"
	end
	if BiomeService.IsUnlocked(player, biome.Id) then
		return false, biome.Name .. " is already unlocked!"
	end
	if not CurrencyService.TrySpend(player, biome.Cost) then
		return false, "Not enough cash! " .. biome.Name .. " costs " .. NumberFormat.Money(biome.Cost) .. "."
	end
	unlocked[player][biome.Id] = true
	sync(player)
	notify(player, string.format("%s %s unlocked! New blobs await.", biome.Icon, biome.Name), biome.Accent)
	return true, nil
end

-- Sets up a joining player. Phase 7 passes in their saved biome list.
function BiomeService.InitPlayer(player: Player, saved: { string }?)
	local mine = { [BiomeConfig.Start] = true }
	if type(saved) == "table" then
		for _, id in saved do
			if type(id) == "string" and BiomeConfig.Get(id) then
				mine[id] = true
			end
		end
	end
	unlocked[player] = mine
	sync(player)
end

-- Plain data for saving (Phase 7): list of unlocked biome ids
function BiomeService.Serialize(player: Player): { string }
	local list = {}
	for id, isUnlocked in unlocked[player] or {} do
		if isUnlocked then
			table.insert(list, id)
		end
	end
	return list
end

function BiomeService.ClearPlayer(player: Player)
	unlocked[player] = nil
	lastRequest[player] = nil
end

local function setUpGate(biome: BiomeConfig.Biome, gate: BasePart)
	if gate:FindFirstChild("UnlockPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "UnlockPrompt"
	prompt.ActionText = "Unlock " .. NumberFormat.Money(biome.Cost)
	prompt.ObjectText = biome.Icon .. " " .. biome.Name
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0.6
	prompt.Parent = gate
	prompt.Triggered:Connect(function(player)
		local ok, problem = BiomeService.Unlock(player, biome.Id)
		if not ok and problem then
			notify(player, problem, RED)
		end
	end)
end

function BiomeService.Init()
	local map = workspace:WaitForChild("Map")
	local grass = map:WaitForChild("Ground"):FindFirstChild("Grass")
	mainGround = if grass and grass:IsA("BasePart") then grass else nil
	table.clear(regions)
	local biomes = map:FindFirstChild("Biomes")
	if not biomes then
		warn("[Merge a Blob] Workspace > Map > Biomes is missing. Run the Phase 5 biome map script.")
	else
		for _, biome in BiomeConfig.List do
			local model = biomes:FindFirstChild(biome.Id)
			local ground = model and model:FindFirstChild("Ground")
			if ground and ground:IsA("BasePart") then
				table.insert(regions, { Id = biome.Id, Part = ground })
				local gate = model:FindFirstChild("Gate")
				if gate and gate:IsA("BasePart") then
					setUpGate(biome, gate)
				end
			elseif biome.Id ~= BiomeConfig.Start then
				warn("[Merge a Blob] Biome island missing:", biome.Id)
			end
		end
	end

	UnlockRemote.OnServerInvoke = function(player: Player, biomeId: any)
		local ok, problem = BiomeService.Unlock(player, biomeId)
		return { Ok = ok, Reason = problem }
	end
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

-- Once a second: note which biome each player is in, and send anyone in a
-- biome they haven't unlocked back to their plot.
function BiomeService.Start()
	if running then
		return
	end
	running = true
	task.spawn(function()
		while running do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") and unlocked[player] then
					local biomeId = BiomeService.GetBiomeAt(root.Position)
					player:SetAttribute("CurrentBiome", biomeId)
					if biomeId and not BiomeService.IsUnlocked(player, biomeId) then
						local biome = BiomeConfig.Get(biomeId) :: BiomeConfig.Biome
						notify(player, "Unlock " .. biome.Name .. " at its gate first!", RED)
						PlotService.TeleportToPlot(player)
					end
				end
			end
		end
	end)
end

return BiomeService
]==])
writeScript(services, "ModuleScript", "WildBlobService", [==[
-- WildBlobService (ModuleScript)
-- Location: ServerScriptService > Server > Services > WildBlobService
-- Spawns wild blobs in every biome. Each biome spawns its own species (see
-- BiomeConfig and SpawnConfig) up to its MaxWild. A biome only spawns while
-- someone in the server has unlocked it. On Blob Meadows (the main island)
-- blobs never spawn on plots, the plaza or paths; on the other islands they
-- spawn anywhere on the island's Ground away from decorations.
-- Players walk up and press the prompt to collect one; it goes into their
-- backpack (BackpackService) until they go home.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local BiomeConfig = require(Shared:WaitForChild("BiomeConfig"))
local SpawnConfig = require(Shared:WaitForChild("SpawnConfig"))
local Modules = Shared:WaitForChild("Modules")
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))
local BlobModelGenerator = require(Modules:WaitForChild("BlobModelGenerator"))
local NotifyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local Services = script.Parent
local BackpackService = require(Services:WaitForChild("BackpackService"))
local DiscoveryService = require(Services:WaitForChild("DiscoveryService"))
local BiomeService = require(Services:WaitForChild("BiomeService"))

local WildBlobService = {}

type Box = { CFrame: CFrame, Half: Vector3 }
type Circle = { Position: Vector3, Radius: number }
type Area = {
	Ground: BasePart?, -- island ground (nil = the main island)
	Circles: { Circle },
}

local RED = Color3.fromRGB(255, 120, 120)
local ISLAND_INSET = 15 -- keep blobs this far from an island's edge

local rng = Random.new()
local folder: Folder
local wild: { [Model]: { Species: string, Biome: string, Rarity: string } } = {}
local areas: { [string]: Area } = {}
local blockedBoxes: { Box } = {} -- main island only
local groundTop = 0
local groundHalf = 300
local lastRareCatch: { [Player]: number } = {}
local running = false

local function notify(player: Player?, text: string, color: Color3?)
	if player then
		NotifyRemote:FireClient(player, text, color)
	else
		NotifyRemote:FireAllClients(text, color)
	end
end

local function isRare(rarity: string): boolean
	return BlobConfig.GetRarityIndex(rarity) >= BlobConfig.GetRarityIndex(SpawnConfig.AnnounceFromRarity)
end

local function addBox(part: BasePart, margin: number)
	table.insert(blockedBoxes, { CFrame = part.CFrame, Half = part.Size / 2 + Vector3.new(margin, 0, margin) })
end

local function decorationCircles(decorations: Instance?): { Circle }
	local circles = {}
	if not decorations then
		return circles
	end
	for _, decoration in decorations:GetChildren() do
		if decoration:IsA("Model") then
			local cf, size = decoration:GetBoundingBox()
			table.insert(circles, { Position = cf.Position, Radius = math.max(size.X, size.Z) / 2 + 3 })
		elseif decoration:IsA("BasePart") then
			table.insert(circles, { Position = decoration.Position, Radius = math.max(decoration.Size.X, decoration.Size.Z) / 2 + 3 })
		end
	end
	return circles
end

-- Reads the map once to learn where blobs may spawn.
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

	-- Main island: plots (with room for their fences), paths, plaza, trees
	table.clear(blockedBoxes)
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
	local plaza = map.Ground:FindFirstChild("Plaza")
	local plazaRadius = if plaza and plaza:IsA("BasePart") then plaza.Size.Y / 2 else 60
	local mainCircles = decorationCircles(map:WaitForChild("Decorations"))
	table.insert(mainCircles, { Position = Vector3.zero, Radius = plazaRadius + 8 })

	table.clear(areas)
	areas[BiomeConfig.Start] = { Ground = nil, Circles = mainCircles }
	local biomes = map:FindFirstChild("Biomes")
	for _, biome in BiomeConfig.List do
		local ground = BiomeService.GetGround(biome.Id)
		if ground then
			local model = biomes and biomes:FindFirstChild(biome.Id)
			areas[biome.Id] = { Ground = ground, Circles = decorationCircles(model and model:FindFirstChild("Decorations")) }
		end
	end
end

local function isOpen(area: Area, pos: Vector3): boolean
	for _, circle in area.Circles do
		local flat = Vector3.new(pos.X - circle.Position.X, 0, pos.Z - circle.Position.Z)
		if flat.Magnitude < circle.Radius then
			return false
		end
	end
	if not area.Ground then
		for _, box in blockedBoxes do
			local localPos = box.CFrame:PointToObjectSpace(pos)
			if math.abs(localPos.X) <= box.Half.X and math.abs(localPos.Z) <= box.Half.Z then
				return false
			end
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

local function findSpot(biomeId: string): Vector3?
	local area = areas[biomeId]
	if not area then
		return nil
	end
	local ground = area.Ground
	for _ = 1, 40 do
		local pos
		if ground then
			local hx = math.max(ground.Size.X / 2 - ISLAND_INSET, 1)
			local hz = math.max(ground.Size.Z / 2 - ISLAND_INSET, 1)
			local top = ground.CFrame * CFrame.new(rng:NextNumber(-hx, hx), ground.Size.Y / 2, rng:NextNumber(-hz, hz))
			pos = top.Position
		else
			pos = Vector3.new(rng:NextNumber(-groundHalf, groundHalf), groundTop, rng:NextNumber(-groundHalf, groundHalf))
		end
		if isOpen(area, pos) then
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
	local range = player:GetAttribute("CollectRange")
	if (root.Position - base.Position).Magnitude > (if type(range) == "number" then range else SpawnConfig.CollectDistance) + 6 then
		return
	end
	if not BiomeService.IsUnlocked(player, info.Biome) then
		local biome = BiomeConfig.Get(info.Biome)
		notify(player, "Unlock " .. (if biome then biome.Name else "this biome") .. " first!", RED)
		return
	end
	if BackpackService.IsFull(player) then
		notify(player, "Your backpack is full! Go back to your plot to unload it. 🎒", RED)
		return
	end
	local rare = isRare(info.Rarity)
	if rare and lastRareCatch[player] then
		local wait = SpawnConfig.RareCooldown - (os.clock() - lastRareCatch[player])
		if wait > 0 then
			notify(player, string.format("Give others a chance! You can catch another %s+ blob in %ds.", SpawnConfig.AnnounceFromRarity, math.ceil(wait)), RED)
			return
		end
	end

	removeWild(model) -- remove first so nobody else can collect it
	if not BackpackService.Add(player, info.Species, "Normal") then
		return
	end
	if rare then
		lastRareCatch[player] = os.clock()
	end
	DiscoveryService.Record(player, info.Species, "Normal")
	local species = RecipeBook.GetSpecies(info.Species)
	if species then
		notify(
			player,
			string.format("You caught a %s! %s  🎒 %d/%d", species.Name, species.Emoji, BackpackService.Count(player), BackpackService.GetCapacity(player)),
			BlobConfig.Rarities[species.Rarity].Color
		)
		if rare then
			notify(nil, string.format("%s caught the %s %s %s!", player.DisplayName, species.Rarity, species.Name, species.Emoji), BlobConfig.Rarities[species.Rarity].Color)
		end
	end
end

-- Rarer wild blobs are easier to spot: sparkles from Rare, a light beam from Legendary
local function addAura(model: Model, rarity: string)
	local body = model.PrimaryPart
	local index = BlobConfig.GetRarityIndex(rarity)
	if not body or index < 3 then
		return
	end
	local color = BlobConfig.Rarities[rarity].Color
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "RarityAura"
	emitter.Color = ColorSequence.new(color)
	emitter.Rate = 2 + index * 2
	emitter.Lifetime = NumberRange.new(1, 2)
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(30, 30)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.LightEmission = 0.8
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
	emitter.Parent = body
	if index >= 5 then
		local beam = Instance.new("Part")
		beam.Name = "RarityBeam"
		beam.Shape = Enum.PartType.Cylinder
		beam.Size = Vector3.new(60, 2, 2)
		beam.CFrame = CFrame.new(body.Position + Vector3.new(0, 31, 0)) * CFrame.Angles(0, 0, math.rad(90))
		beam.Material = Enum.Material.Neon
		beam.Color = color
		beam.Transparency = 0.55
		beam.Anchored = true
		beam.CanCollide = false
		beam.CanQuery = false
		beam.CanTouch = false
		beam.CastShadow = false
		beam.Parent = model
	end
end

-- Spawns one wild blob in a biome (a random species of that biome unless
-- speciesId is given). Returns the model, or nil if no open spot was found.
function WildBlobService.SpawnOne(speciesId: string?, biomeId: string?): Model?
	local biome = biomeId or (speciesId and BiomeConfig.GetBiomeOf(speciesId)) or BiomeConfig.Start
	local chosen = speciesId or SpawnConfig.RollSpecies(rng, biome)
	if not chosen then
		return nil
	end
	local data = RecipeBook.GetSpecies(chosen)
	local spot = findSpot(biome)
	if not data or not spot then
		return nil
	end

	local model = BlobModelGenerator.Build(chosen)
	model.Name = "Wild_" .. data.Name:gsub(" ", "")
	model:SetAttribute("BlobId", "Wild_" .. HttpService:GenerateGUID(false))
	model:SetAttribute("Wild", true)
	model:SetAttribute("Biome", biome)
	model:SetAttribute("Rarity", data.Rarity)
	local base = CFrame.new(spot + Vector3.new(0, BlobModelGenerator.GetHalfHeight(chosen), 0))
		* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	model:PivotTo(base)
	model:SetAttribute("BaseCFrame", base)
	addAura(model, data.Rarity)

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

	local rare = isRare(data.Rarity)
	wild[model] = { Species = chosen, Biome = biome, Rarity = data.Rarity }
	model.Parent = folder

	local lifetime = if rare then SpawnConfig.RareLifetime else SpawnConfig.Lifetime
	model:SetAttribute("DespawnAt", workspace:GetServerTimeNow() + lifetime)
	task.delay(lifetime, function()
		if wild[model] then
			removeWild(model)
		end
	end)

	if rare then
		local biomeData = BiomeConfig.Get(biome)
		notify(
			nil,
			string.format(
				"🌟 %s BLOB SPAWNED! A %s %s has appeared in %s! Despawns in %02d:%02d",
				string.upper(data.Rarity),
				data.Name,
				data.Emoji,
				if biomeData then biomeData.Icon .. " " .. biomeData.Name else biome,
				lifetime // 60,
				lifetime % 60
			),
			BlobConfig.Rarities[data.Rarity].Color
		)
	end
	return model
end

function WildBlobService.Count(biomeId: string?): number
	local count = 0
	for _, info in wild do
		if not biomeId or info.Biome == biomeId then
			count += 1
		end
	end
	return count
end

-- A biome spawns blobs while anyone in the server has unlocked it
local function isActive(biomeId: string): boolean
	if biomeId == BiomeConfig.Start then
		return true
	end
	for _, player in Players:GetPlayers() do
		if BiomeService.IsUnlocked(player, biomeId) then
			return true
		end
	end
	return false
end

-- Starts the spawn loop. Fills half of the main island straight away, then
-- adds up to one blob per active biome every SpawnInterval seconds.
function WildBlobService.Start()
	if running or not SpawnConfig.Enabled then
		return
	end
	running = true
	local start = BiomeConfig.Get(BiomeConfig.Start)
	for _ = 1, math.floor((if start then start.MaxWild else 10) / 2) do
		WildBlobService.SpawnOne(nil, BiomeConfig.Start)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastRareCatch[player] = nil
	end)
	task.spawn(function()
		while running do
			task.wait(SpawnConfig.SpawnInterval)
			if #Players:GetPlayers() > 0 then
				for _, biome in BiomeConfig.List do
					if areas[biome.Id] and isActive(biome.Id) and WildBlobService.Count(biome.Id) < biome.MaxWild then
						WildBlobService.SpawnOne(nil, biome.Id)
					end
				end
			end
		end
	end)
end

return WildBlobService
]==])
writeScript(controllers, "ModuleScript", "BiomeController", [==[
-- BiomeController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > BiomeController
-- Opens the gates of the biomes this player has unlocked (only on this
-- player's screen, so other players still see them closed) and shows which
-- biome the player is in at the top of the screen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BiomeConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BiomeConfig"))

local player = Players.LocalPlayer

local BiomeController = {}

local function setGate(biome: BiomeConfig.Biome, gate: BasePart)
	local open = player:GetAttribute("Biome_" .. biome.Id) == true
	gate.CanCollide = not open
	gate.Transparency = if open then 0.9 else 0.35
	local prompt = gate:FindFirstChild("UnlockPrompt")
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = not open
	end
	local gui = gate:FindFirstChild("LockGui")
	local label = gui and gui:FindFirstChildWhichIsA("TextLabel")
	if label then
		label.Text = if open then "✅ " .. biome.Name else gate:GetAttribute("LockedText") or label.Text
		label.TextColor3 = if open then Color3.fromRGB(140, 255, 140) else Color3.fromRGB(255, 230, 120)
	end
end

local function watchGates()
	local biomes = workspace:WaitForChild("Map"):WaitForChild("Biomes", 30)
	if not biomes then
		return
	end
	for _, biome in BiomeConfig.List do
		local model = biomes:WaitForChild(biome.Id, 10)
		local gate = model and model:WaitForChild("Gate", 10)
		if gate and gate:IsA("BasePart") then
			-- The prompt is added by the server; refresh once it arrives
			gate.ChildAdded:Connect(function()
				setGate(biome, gate)
			end)
			player:GetAttributeChangedSignal("Biome_" .. biome.Id):Connect(function()
				setGate(biome, gate)
			end)
			setGate(biome, gate)
		end
	end
end

local function makeBiomeLabel()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BiomeGui"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local label = Instance.new("TextLabel")
	label.Name = "BiomeLabel"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, 6)
	label.Size = UDim2.fromOffset(260, 30)
	label.BackgroundColor3 = Color3.fromRGB(30, 30, 45)
	label.BackgroundTransparency = 0.35
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = ""
	label.Visible = false
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = label
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingBottom = UDim.new(0, 4)
	padding.Parent = label

	local function refresh()
		local id = player:GetAttribute("CurrentBiome")
		local biome = if type(id) == "string" then BiomeConfig.Get(id) else nil
		label.Visible = biome ~= nil
		if biome then
			label.Text = "📍 " .. biome.Icon .. " " .. biome.Name
			label.TextColor3 = biome.Accent:Lerp(Color3.new(1, 1, 1), 0.4)
		end
	end
	player:GetAttributeChangedSignal("CurrentBiome"):Connect(refresh)
	refresh()
end

function BiomeController.Start()
	task.spawn(watchGates)
	task.spawn(makeBiomeLabel)
end

return BiomeController
]==])
patch(need(server, "GameServer"), {
	{ [==[
local UpgradeService = require(Services:WaitForChild("UpgradeService"))
]==], [==[
local UpgradeService = require(Services:WaitForChild("UpgradeService"))
local BiomeService = require(Services:WaitForChild("BiomeService"))
]==] },
	{ [==[
-- Now: plots, wild blobs, backpack, discovery, cash, upgrades, the Fusion Lab and income.]==], [==[
-- Now: plots, biomes, wild blobs, backpack, discovery, cash, upgrades, the Fusion Lab and income.]==] },
	{ [==[
PlotService.Init()
WildBlobService.Init()]==], [==[
PlotService.Init()
BiomeService.Init()
WildBlobService.Init()]==] },
	{ [==[
	BackpackService.InitPlayer(player)
]==], [==[
	BackpackService.InitPlayer(player)
	BiomeService.InitPlayer(player) -- and saved biomes
]==] },
	{ [==[
	BackpackService.ClearPlayer(player)
]==], [==[
	BackpackService.ClearPlayer(player)
	BiomeService.ClearPlayer(player)
]==] },
	{ [==[
BackpackService.Start()
]==], [==[
BackpackService.Start()
BiomeService.Start()
]==] },
})
patch(need(client, "ClientMain"), {
	{ [==[
local UpgradeController = require(Controllers:WaitForChild("UpgradeController"))
]==], [==[
local UpgradeController = require(Controllers:WaitForChild("UpgradeController"))
local BiomeController = require(Controllers:WaitForChild("BiomeController"))
]==] },
	{ [==[
FusionController.Start()
]==], [==[
FusionController.Start()
BiomeController.Start()
]==] },
	{ [==[
Client ready (Phase 4).]==], [==[
Client ready (Phase 5).]==] },
})

-- Biome islands
local function buildBiomeMap()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local RunService = game:GetService("RunService")

	local TAG = "[Merge a Blob Biomes]"
	local BiomeConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BiomeConfig"))

	local ISLAND_SIZE = 230 -- square islands, studs
	local ISLAND_RADIUS = 520 -- map centre to island centre
	local BRIDGE_START = 335 -- starts a little inside the main island's edge
	local BRIDGE_WIDTH = 16
	local CORRIDOR_HALF = 14 -- main-island decorations this close to a bridge's line are moved or removed

	local rng = Random.new(5050) -- fixed seed: same islands every time

	if RunService:IsRunning() then
		warn(TAG, "Stop the playtest first. Run this in edit mode.")
		return
	end

	local map = workspace:FindFirstChild("Map")
	assert(map, TAG .. " Workspace > Map is missing. Run the Phase 1 map script first.")
	local grass = map:FindFirstChild("Ground") and map.Ground:FindFirstChild("Grass")
	assert(grass and grass:IsA("BasePart"), TAG .. " Map > Ground > Grass is missing.")
	local TOP = grass.Position.Y + grass.Size.Y / 2

	local function part(props: { [string]: any }): BasePart
		local p = Instance.new(props.ClassName or "Part") :: BasePart
		p.Anchored = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Material = Enum.Material.SmoothPlastic
		if props.Shape then
			(p :: any).Shape = props.Shape
		end
		if props.Size then
			p.Size = props.Size
		end
		for key, value in props do
			if key ~= "Parent" and key ~= "ClassName" and key ~= "Shape" and key ~= "Size" then
				(p :: any)[key] = value
			end
		end
		p.Parent = props.Parent
		return p
	end

	local function model(name: string, parent: Instance): Model
		local m = Instance.new("Model")
		m.Name = name
		m.Parent = parent
		return m
	end

	local function label(parent: Instance, text: string, color: Color3): TextLabel
		local l = Instance.new("TextLabel")
		l.Name = "Label"
		l.BackgroundTransparency = 1
		l.Size = UDim2.fromScale(1, 1)
		l.Font = Enum.Font.FredokaOne
		l.TextScaled = true
		l.Text = text
		l.TextColor3 = color
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 3
		stroke.Color = Color3.fromRGB(30, 30, 40)
		stroke.Parent = l
		l.Parent = parent
		return l
	end

	local function billboard(adornee: BasePart, name: string, text: string, color: Color3, height: number, width: number, maxDistance: number)
		local gui = Instance.new("BillboardGui")
		gui.Name = name
		gui.Size = UDim2.fromScale(width, width * 0.4)
		gui.StudsOffsetWorldSpace = adornee.CFrame:VectorToObjectSpace(Vector3.new(0, height, 0))
		gui.MaxDistance = maxDistance
		gui.LightInfluence = 0
		gui.Adornee = adornee
		gui.Parent = adornee
		label(gui, text, color)
		return gui
	end

	local function money(n: number): string
		if n >= 1e6 then
			return "$" .. (string.format("%.1f", n / 1e6):gsub("%.0$", "")) .. "M"
		elseif n >= 1e3 then
			return "$" .. (string.format("%.1f", n / 1e3):gsub("%.0$", "")) .. "K"
		end
		return "$" .. n
	end

	local function dir(angle: number): Vector3
		local a = math.rad(angle)
		return Vector3.new(math.cos(a), 0, math.sin(a))
	end

	-- A frame on the ground at radius r along angle, -Z pointing back at the map centre
	local function radialFrame(angle: number, r: number, y: number): CFrame
		local pos = dir(angle) * r + Vector3.new(0, y, 0)
		return CFrame.lookAt(pos, Vector3.new(0, y, 0))
	end

	---------------------------------------------------------------------------
	-- Themed props. Each takes (parent, cf on the ground, scale, biome).
	---------------------------------------------------------------------------

	local function ball(parent: Instance, name: string, d: number, pos: Vector3, color: Color3, material: Enum.Material?)
		return part({ Name = name, Shape = Enum.PartType.Ball, Size = Vector3.one * d, CFrame = CFrame.new(pos), Color = color, Material = material or Enum.Material.SmoothPlastic, Parent = parent })
	end

	local function column(parent: Instance, name: string, d: number, h: number, cf: CFrame, color: Color3, material: Enum.Material?)
		return part({
			Name = name,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(h, d, d),
			CFrame = cf * CFrame.new(0, h / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = color,
			Material = material or Enum.Material.SmoothPlastic,
			Parent = parent,
		})
	end

	local TRUNK = Color3.fromRGB(120, 80, 50)

	local Props = {}

	function Props.FruitTree(parent: Instance, cf: CFrame, s: number)
		local m = model("FruitTree", parent)
		column(m, "Trunk", 2 * s, 9 * s, cf, TRUNK, Enum.Material.Wood)
		local top = cf.Position + Vector3.new(0, 11 * s, 0)
		ball(m, "Leaves", 10 * s, top, Color3.fromRGB(90, 190, 80), Enum.Material.Grass)
		local fruitColors = { Color3.fromRGB(230, 50, 60), Color3.fromRGB(255, 200, 40), Color3.fromRGB(255, 140, 40) }
		local fruit = fruitColors[rng:NextInteger(1, #fruitColors)]
		for i = 1, 6 do
			local a = i / 6 * math.pi * 2
			ball(m, "Fruit", 1.6 * s, top + Vector3.new(math.cos(a) * 4.6 * s, rng:NextNumber(-2, 1.5) * s, math.sin(a) * 4.6 * s), fruit)
		end
	end

	function Props.GiantFruit(parent: Instance, cf: CFrame, s: number)
		local m = model("GiantFruit", parent)
		local options = {
			{ Color3.fromRGB(80, 170, 60), Color3.fromRGB(230, 60, 70) }, -- watermelon
			{ Color3.fromRGB(230, 40, 60), Color3.fromRGB(60, 140, 50) }, -- strawberry
			{ Color3.fromRGB(255, 220, 60), Color3.fromRGB(90, 160, 60) }, -- lemon
		}
		local pick = options[rng:NextInteger(1, #options)]
		ball(m, "Fruit", 7 * s, cf.Position + Vector3.new(0, 3.2 * s, 0), pick[1])
		part({ Name = "Leaf", Size = Vector3.new(3, 0.6, 1.5) * s, CFrame = cf * CFrame.new(0, 6.8 * s, 0) * CFrame.Angles(0, rng:NextNumber(0, 3), 0.3), Color = pick[2], Parent = m })
	end

	function Props.Palm(parent: Instance, cf: CFrame, s: number)
		local m = model("Palm", parent)
		local h = 16 * s
		column(m, "Trunk", 1.8 * s, h, cf, Color3.fromRGB(140, 100, 60), Enum.Material.Wood)
		for i = 1, 6 do
			local a = i / 6 * math.pi * 2
			part({
				Name = "Frond",
				Size = Vector3.new(2.5 * s, 0.5, 9 * s),
				CFrame = cf * CFrame.new(0, h, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, -1, 4 * s) * CFrame.Angles(math.rad(-20), 0, 0),
				Color = Color3.fromRGB(50, 150, 60),
				Material = Enum.Material.Grass,
				Parent = m,
			})
		end
	end

	function Props.Bush(parent: Instance, cf: CFrame, s: number, biome: any)
		local m = model("Bush", parent)
		for i = 1, 3 do
			ball(m, "Leaves", rng:NextNumber(4, 6) * s, cf.Position + Vector3.new((i - 2) * 2.5 * s, 2 * s, rng:NextNumber(-1, 1) * s), biome.Accent:Lerp(Color3.fromRGB(40, 120, 40), 0.5), Enum.Material.Grass)
		end
	end

	function Props.Coral(parent: Instance, cf: CFrame, s: number)
		local m = model("Coral", parent)
		local colors = { Color3.fromRGB(255, 120, 140), Color3.fromRGB(255, 170, 80), Color3.fromRGB(190, 110, 255) }
		local color = colors[rng:NextInteger(1, #colors)]
		for i = 1, 4 do
			local h = rng:NextNumber(4, 9) * s
			column(m, "Branch", 1.4 * s, h, cf * CFrame.new(rng:NextNumber(-2, 2) * s, 0, rng:NextNumber(-2, 2) * s) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), 0, rng:NextNumber(-0.3, 0.3)), color)
		end
	end

	function Props.Shell(parent: Instance, cf: CFrame, s: number)
		local m = model("Shell", parent)
		part({ Name = "Shell", Shape = Enum.PartType.Ball, Size = Vector3.new(6, 3, 6) * s, CFrame = cf * CFrame.new(0, 1 * s, 0), Color = Color3.fromRGB(255, 220, 230), Parent = m })
		ball(m, "Pearl", 1.6 * s, cf.Position + Vector3.new(0, 2.6 * s, 0), Color3.fromRGB(245, 245, 255), Enum.Material.Glass)
	end

	function Props.Pool(parent: Instance, cf: CFrame, s: number, biome: any)
		local m = model("Pool", parent)
		local lava = biome.Id == "Volcanic"
		part({
			Name = if lava then "Lava" else "Water",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.4, 14 * s, 14 * s),
			CFrame = cf * CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = if lava then Color3.fromRGB(255, 100, 20) else Color3.fromRGB(80, 180, 255),
			Material = if lava then Enum.Material.Neon else Enum.Material.Glass,
			Transparency = if lava then 0 else 0.3,
			Parent = m,
		})
	end

	function Props.Rock(parent: Instance, cf: CFrame, s: number, biome: any)
		local m = model("Rock", parent)
		local color = biome.Ground:Lerp(Color3.fromRGB(40, 35, 35), 0.4)
		for i = 1, 3 do
			local size = Vector3.new(rng:NextNumber(3, 7), rng:NextNumber(3, 8), rng:NextNumber(3, 7)) * s
			part({ Name = "Rock", Size = size, CFrame = cf * CFrame.new((i - 2) * 3 * s, size.Y / 2 - 0.5, 0) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 3), rng:NextNumber(-0.3, 0.3)), Color = color, Material = Enum.Material.Basalt, Parent = m })
		end
	end

	function Props.Volcano(parent: Instance, cf: CFrame, s: number)
		local m = model("Volcano", parent)
		local steps = 5
		for i = 1, steps do
			local d = (30 - i * 5) * s
			part({
				Name = "Slope",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(4 * s, d, d),
				CFrame = cf * CFrame.new(0, (i - 0.5) * 4 * s, 0) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Color3.fromRGB(80 - i * 6, 60 - i * 5, 55 - i * 5),
				Material = Enum.Material.Basalt,
				Parent = m,
			})
		end
		ball(m, "Lava", 6 * s, cf.Position + Vector3.new(0, steps * 4 * s, 0), Color3.fromRGB(255, 110, 20), Enum.Material.Neon)
		local fire = Instance.new("Fire")
		fire.Size = 8
		fire.Heat = 15
		fire.Parent = m:FindFirstChild("Lava")
	end

	function Props.Lollipop(parent: Instance, cf: CFrame, s: number)
		local m = model("Lollipop", parent)
		column(m, "Stick", 0.8 * s, 10 * s, cf, Color3.fromRGB(250, 250, 250))
		local colors = { Color3.fromRGB(255, 90, 160), Color3.fromRGB(110, 210, 255), Color3.fromRGB(255, 220, 80) }
		part({
			Name = "Candy",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1.2 * s, 7 * s, 7 * s),
			CFrame = cf * CFrame.new(0, 13 * s, 0) * CFrame.Angles(0, rng:NextNumber(0, 3), 0),
			Color = colors[rng:NextInteger(1, #colors)],
			Parent = m,
		})
	end

	function Props.CandyCane(parent: Instance, cf: CFrame, s: number)
		local m = model("CandyCane", parent)
		for i = 0, 5 do
			column(m, "Stripe", 1.6 * s, 2 * s, cf * CFrame.new(0, i * 2 * s, 0), if i % 2 == 0 then Color3.fromRGB(230, 40, 50) else Color3.fromRGB(250, 250, 250))
		end
		part({ Name = "Hook", Size = Vector3.new(1.6, 1.6, 4) * s, CFrame = cf * CFrame.new(0, 12.5 * s, 1.5 * s), Color = Color3.fromRGB(230, 40, 50), Parent = m })
	end

	function Props.Gumdrop(parent: Instance, cf: CFrame, s: number)
		local m = model("Gumdrop", parent)
		local colors = { Color3.fromRGB(120, 230, 120), Color3.fromRGB(255, 120, 200), Color3.fromRGB(255, 200, 80), Color3.fromRGB(140, 160, 255) }
		part({ Name = "Gum", Shape = Enum.PartType.Ball, Size = Vector3.new(6, 5, 6) * s, CFrame = cf * CFrame.new(0, 1.5 * s, 0), Color = colors[rng:NextInteger(1, #colors)], Material = Enum.Material.Glass, Transparency = 0.15, Parent = m })
	end

	function Props.Crystal(parent: Instance, cf: CFrame, s: number, biome: any)
		local m = model("Crystal", parent)
		for i = 1, 4 do
			local h = rng:NextNumber(5, 12) * s
			part({
				Name = "Shard",
				Size = Vector3.new(2 * s, h, 2 * s),
				CFrame = cf * CFrame.new(rng:NextNumber(-2, 2) * s, h / 2 - 0.5, rng:NextNumber(-2, 2) * s) * CFrame.Angles(rng:NextNumber(-0.35, 0.35), rng:NextNumber(0, 3), rng:NextNumber(-0.35, 0.35)),
				Color = biome.Accent,
				Material = Enum.Material.Neon,
				Transparency = 0.2,
				Parent = m,
			})
		end
	end

	function Props.GlowShroom(parent: Instance, cf: CFrame, s: number, biome: any)
		local m = model("GlowShroom", parent)
		column(m, "Stem", 1.5 * s, 6 * s, cf, Color3.fromRGB(235, 230, 220))
		part({ Name = "Cap", Shape = Enum.PartType.Ball, Size = Vector3.new(8, 4, 8) * s, CFrame = cf * CFrame.new(0, 6.5 * s, 0), Color = biome.Accent, Material = Enum.Material.Neon, Parent = m })
	end

	function Props.Orb(parent: Instance, cf: CFrame, s: number, biome: any)
		local m = model("Orb", parent)
		column(m, "Pillar", 2 * s, 6 * s, cf, Color3.fromRGB(60, 60, 90), Enum.Material.Slate)
		local orb = ball(m, "Orb", 4 * s, cf.Position + Vector3.new(0, 9 * s, 0), biome.Accent, Enum.Material.Neon)
		local light = Instance.new("PointLight")
		light.Color = biome.Accent
		light.Range = 16
		light.Parent = orb
	end

	function Props.Planet(parent: Instance, cf: CFrame, s: number)
		local m = model("Planet", parent)
		local colors = { Color3.fromRGB(255, 170, 90), Color3.fromRGB(120, 200, 255), Color3.fromRGB(200, 140, 255) }
		local pos = cf.Position + Vector3.new(0, rng:NextNumber(14, 22) * s, 0)
		ball(m, "Planet", 8 * s, pos, colors[rng:NextInteger(1, #colors)])
		part({
			Name = "Ring",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.3, 14 * s, 14 * s),
			CFrame = CFrame.new(pos) * CFrame.Angles(0.4, rng:NextNumber(0, 3), math.rad(90)),
			Color = Color3.fromRGB(230, 220, 255),
			Material = Enum.Material.Neon,
			Transparency = 0.4,
			Parent = m,
		})
	end

	-- Which props each biome uses (repeated to make about 12 per island)
	local THEMES = {
		Fruit = { "FruitTree", "FruitTree", "GiantFruit", "Bush" },
		Jungle = { "Palm", "Palm", "Bush", "Rock" },
		Coral = { "Coral", "Coral", "Shell", "Pool" },
		Volcanic = { "Rock", "Rock", "Pool", "Crystal" },
		Candy = { "Lollipop", "CandyCane", "Gumdrop", "Gumdrop" },
		Mystic = { "Crystal", "GlowShroom", "GlowShroom", "Orb" },
		Cosmic = { "Orb", "Planet", "Crystal", "Rock" },
	}

	---------------------------------------------------------------------------
	-- Build
	---------------------------------------------------------------------------

	local old = map:FindFirstChild("Biomes")
	if old then
		old:Destroy()
	end
	local biomesFolder = Instance.new("Folder")
	biomesFolder.Name = "Biomes"
	biomesFolder.Parent = map

	local islandCount = 0
	for _, biome in BiomeConfig.List do
		if not biome.Angle then
			continue
		end
		islandCount += 1
		local angle = biome.Angle :: number
		local m = model(biome.Id, biomesFolder)
		m:SetAttribute("BiomeId", biome.Id)

		-- Island: ground on top of a rocky base. -Z of the ground faces the main island.
		local centre = radialFrame(angle, ISLAND_RADIUS, TOP)
		local ground = part({
			Name = "Ground",
			Size = Vector3.new(ISLAND_SIZE, 4, ISLAND_SIZE),
			CFrame = centre * CFrame.new(0, -2, 0),
			Color = biome.Ground,
			Material = biome.Material,
			Parent = m,
		})
		part({
			Name = "Cliff",
			Size = Vector3.new(ISLAND_SIZE - 6, 30, ISLAND_SIZE - 6),
			CFrame = centre * CFrame.new(0, -19, 0),
			Color = biome.Ground:Lerp(Color3.fromRGB(90, 75, 65), 0.65),
			Material = Enum.Material.Rock,
			Parent = m,
		})
		part({
			Name = "Underside",
			Size = Vector3.new(ISLAND_SIZE - 50, 30, ISLAND_SIZE - 50),
			CFrame = centre * CFrame.new(0, -46, 0),
			Color = biome.Ground:Lerp(Color3.fromRGB(70, 60, 55), 0.8),
			Material = Enum.Material.Rock,
			Parent = m,
		})
		m.PrimaryPart = ground

		-- Bridge from the main island to this island
		local islandEdge = ISLAND_RADIUS - ISLAND_SIZE / 2
		local bridgeEnd = islandEdge + 4
		local length = bridgeEnd - BRIDGE_START
		local mid = radialFrame(angle, (BRIDGE_START + bridgeEnd) / 2, TOP)
		local bridge = model("Bridge", m)
		part({ Name = "Deck", Size = Vector3.new(BRIDGE_WIDTH, 2, length), CFrame = mid * CFrame.new(0, -0.95, 0), Color = Color3.fromRGB(170, 120, 75), Material = Enum.Material.WoodPlanks, Parent = bridge })
		for _, side in { -1, 1 } do
			part({ Name = "Rail", Size = Vector3.new(1, 1, length), CFrame = mid * CFrame.new(side * (BRIDGE_WIDTH / 2 - 0.5), 3.5, 0), Color = Color3.fromRGB(130, 90, 55), Material = Enum.Material.Wood, Parent = bridge })
			for z = -length / 2 + 2, length / 2 - 2, 8 do
				part({ Name = "Post", Size = Vector3.new(1, 4, 1), CFrame = mid * CFrame.new(side * (BRIDGE_WIDTH / 2 - 0.5), 1.5, z), Color = Color3.fromRGB(130, 90, 55), Material = Enum.Material.Wood, Parent = bridge })
			end
		end

		-- Gate at the island end of the bridge
		local gateFrame = radialFrame(angle, islandEdge - 6, TOP)
		for _, side in { -1, 1 } do
			part({ Name = "GatePillar", Size = Vector3.new(3, 18, 3), CFrame = gateFrame * CFrame.new(side * (BRIDGE_WIDTH / 2 + 1.5), 9, 0), Color = biome.Accent:Lerp(Color3.fromRGB(60, 60, 70), 0.4), Material = Enum.Material.Slate, Parent = m })
		end
		part({ Name = "GateTop", Size = Vector3.new(BRIDGE_WIDTH + 6, 3, 3), CFrame = gateFrame * CFrame.new(0, 19.5, 0), Color = biome.Accent:Lerp(Color3.fromRGB(60, 60, 70), 0.4), Material = Enum.Material.Slate, Parent = m })
		local gate = part({
			Name = "Gate",
			Size = Vector3.new(BRIDGE_WIDTH, 18, 1),
			CFrame = gateFrame * CFrame.new(0, 9, 0),
			Color = biome.Accent,
			Material = Enum.Material.ForceField,
			Transparency = 0.35,
			CanCollide = true,
			Parent = m,
		})
		local lockedText = string.format("🔒 %s %s\n%s", biome.Icon, biome.Name, money(biome.Cost))
		gate:SetAttribute("LockedText", lockedText)
		billboard(gate, "LockGui", lockedText, Color3.fromRGB(255, 230, 120), 13, 16, 120)

		-- Big sign on the island, facing the bridge
		local signFrame = radialFrame(angle, islandEdge + 14, TOP) * CFrame.new(BRIDGE_WIDTH / 2 + 12, 0, 0)
		part({ Name = "SignPost", Size = Vector3.new(1.5, 14, 1.5), CFrame = signFrame * CFrame.new(0, 7, 0), Color = TRUNK, Material = Enum.Material.Wood, Parent = m })
		local board = part({ Name = "SignBoard", Size = Vector3.new(20, 7, 1), CFrame = signFrame * CFrame.new(0, 14, 0), Color = Color3.fromRGB(250, 245, 230), Parent = m })
		local surface = Instance.new("SurfaceGui")
		surface.Name = "SignGui"
		surface.Face = Enum.NormalId.Front
		surface.PixelsPerStud = 30
		surface.LightInfluence = 0
		surface.Parent = board
		label(surface, biome.Icon .. " " .. biome.Name, biome.Accent:Lerp(Color3.new(0, 0, 0), 0.15))

		-- Decorations, in a loose ring that leaves the middle and the entrance open
		local decorations = Instance.new("Folder")
		decorations.Name = "Decorations"
		decorations.Parent = m
		local theme = THEMES[biome.Id] or { "Rock" }
		local placed: { Vector3 } = {}
		local count = 0
		local tries = 0
		while count < 12 and tries < 300 do
			tries += 1
			local x = rng:NextNumber(-ISLAND_SIZE / 2 + 14, ISLAND_SIZE / 2 - 14)
			local z = rng:NextNumber(-ISLAND_SIZE / 2 + 14, ISLAND_SIZE / 2 - 14)
			-- -Z is toward the bridge: keep the entrance lane clear, and the centre
			if (math.abs(x) < 20 and z < -20) or (math.abs(x) < 22 and math.abs(z) < 22) then
				continue
			end
			local pos = (centre * CFrame.new(x, 0, z)).Position
			local tooClose = false
			for _, other in placed do
				if (other - pos).Magnitude < 26 then
					tooClose = true
					break
				end
			end
			if tooClose then
				continue
			end
			count += 1
			table.insert(placed, pos)
			local kind = theme[(count - 1) % #theme + 1]
			local builder = (Props :: any)[kind]
			local scale = rng:NextNumber(0.9, 1.4)
			if kind == "Volcano" then
				scale = 1
			end
			builder(decorations, CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), scale, biome)
		end
		if biome.Id == "Volcanic" then
			Props.Volcano(decorations, centre * CFrame.new(0, 0, ISLAND_SIZE / 2 - 30), 1)
		end
	end

	---------------------------------------------------------------------------
	-- Clear the walk from the plaza to each bridge on the main island
	---------------------------------------------------------------------------

	local moved, removed = 0, 0
	local decor = map:FindFirstChild("Decorations")
	if decor then
		for _, decoration in decor:GetChildren() do
			if not decoration:IsA("Model") then
				continue
			end
			local cf = decoration:GetBoundingBox()
			local flat = Vector3.new(cf.X, 0, cf.Z)
			for _, biome in BiomeConfig.List do
				if not biome.Angle then
					continue
				end
				local d = dir(biome.Angle :: number)
				local along = flat:Dot(d)
				local side = flat - d * along
				if along > 90 and side.Magnitude < CORRIDOR_HALF then
					if decoration.Name == "GiantDecorBlob" then
						-- Too cute to delete: slide it out of the way
						local away = if side.Magnitude > 0.1 then side.Unit else Vector3.new(-d.Z, 0, d.X)
						decoration:PivotTo(decoration:GetPivot() + away * (CORRIDOR_HALF + 6 - side.Magnitude))
						moved += 1
					else
						decoration:Destroy()
						removed += 1
					end
					break
				end
			end
		end
	end

	print(TAG, string.format("Built %d biome islands with bridges and gates. Main island: moved %d, removed %d decorations from the bridge paths.", islandCount, moved, removed))
end
buildBiomeMap()

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
print("[Merge a Blob Phase 5] Done! Press Play to test.")
