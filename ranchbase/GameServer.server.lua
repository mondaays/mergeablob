-- GameServer (Script)
-- Location: ServerScriptService > Server > GameServer
-- Starts the server side of the game and handles players joining and leaving.
-- Now: ranches, biomes, wild blobs, backpack, discovery, cash, upgrades, the Fusion Lab and income.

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
local FusionService = require(Services:WaitForChild("FusionService"))
local CurrencyService = require(Services:WaitForChild("CurrencyService"))
local IncomeService = require(Services:WaitForChild("IncomeService"))
local BackpackService = require(Services:WaitForChild("BackpackService"))
local UpgradeService = require(Services:WaitForChild("UpgradeService"))
local BiomeService = require(Services:WaitForChild("BiomeService"))
local WeatherService = require(Services:WaitForChild("WeatherService"))
local LeaderboardService = require(Services:WaitForChild("LeaderboardService"))
local FastTravelService = require(Services:WaitForChild("FastTravelService"))
local RanchService = require(Services:WaitForChild("RanchService"))
local BaseService = require(Services:WaitForChild("BaseService")) -- ranch base redesign: houses, corrals layout, buildings
local BlobBehaviourService = require(Services:WaitForChild("BlobBehaviourService"))
local CaptureService = require(Services:WaitForChild("CaptureService"))
local GemService = require(Services:WaitForChild("GemService"))
local FeedingService = require(Services:WaitForChild("FeedingService"))
local ResearchService = require(Services:WaitForChild("ResearchService"))
local MasteryService = require(Services:WaitForChild("MasteryService"))
local EcosystemService = require(Services:WaitForChild("EcosystemService"))
local IndexService = require(Services:WaitForChild("IndexService"))
local ExplorationService = require(Services:WaitForChild("ExplorationService"))
local WorkshopService = require(Services:WaitForChild("WorkshopService"))
local DataService = require(Services:WaitForChild("DataService"))
local NurseryModule = Services:FindFirstChild("NurseryService") -- optional (written separately)
local NurseryService = if NurseryModule then require(NurseryModule) else nil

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
BiomeService.Init()
WildBlobService.Init()
UpgradeService.Init()
ResearchService.Init()
MasteryService.Init()
IndexService.Init()
FusionService.Init()
FastTravelService.Init()
RanchService.Init()
CaptureService.Init()
GemService.Init()
FeedingService.Init()
BaseService.Init() -- after PlotService: moves slots/pads onto the ranch layout and builds each ranch
WeatherService.Init()
if NurseryService then
	NurseryService.Init()
end

local function onPlayerAdded(player: Player)
	local plot = PlotService.AssignPlot(player)
	if not plot then
		warn(TAG, "No free plot for", player.Name)
		player:Kick("Sorry, this server is full. Please join another server.")
		return
	end

	-- Load saved data (yields). If the player leaves meanwhile, DataService has
	-- already given the lock back and we stop: nothing is initialised or saved.
	local saved, status = DataService.Load(player)
	if player.Parent ~= Players then
		return
	end
	-- status "disabled" (Studio without API access) or "failed" (load error)
	-- leaves saved = nil: the player plays with fresh defaults and is not saved.
	saved = saved or {}

	CurrencyService.InitPlayer(player, saved.Cash)
	UpgradeService.InitPlayer(player, saved.Upgrades)
	BackpackService.InitPlayer(player, saved.Backpack)
	BiomeService.InitPlayer(player, saved.Biomes)
	RanchService.InitPlayer(player, saved.Ranch) -- after upgrades (pen count), before blobs
	GemService.InitPlayer(player, saved.Gems)
	FeedingService.InitPlayer(player, saved.Feeding)
	DiscoveryService.InitPlayer(player, saved.Discoveries) -- before blobs, so restoring them stays silent
	FusionService.InitPlayer(player, saved.FusionHistory)
	ResearchService.InitPlayer(player, saved.Research)
	EcosystemService.InitPlayer(player, saved.Ecosystem)
	IndexService.InitPlayer(player, saved.Index) -- after discoveries
	ExplorationService.InitPlayer(player, saved.Exploration)
	WorkshopService.InitPlayer(player, saved.Workshop) -- after upgrades, gems and food
	FastTravelService.InitPlayer(player, saved.MapDiscovery)
	if NurseryService then
		NurseryService.InitPlayer(player, saved.Nursery)
	end

	if status == "ok" and not saved.IsNewPlayer then
		DataService.RestoreBlobs(player, saved.Blobs)
	else
		-- New players start with EconomyConfig.StartingBlobs (empty by default:
		-- they catch wild blobs instead).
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
	end

	MasteryService.InitPlayer(player) -- after blobs are restored: level badges

	print(TAG, string.format("%s owns %s with %d blob(s) and $%d.", player.Name, plot.Name, BlobService.CountBlobs(player), CurrencyService.Get(player)))
end

local function onPlayerRemoving(player: Player)
	-- SAVE FIRST: the snapshot is taken right here, before any ClearPlayer wipes
	-- state. (Players who left while still loading have no session: not saved.)
	DataService.SaveOnLeave(player)

	if NurseryService then
		NurseryService.ClearPlayer(player)
	end
	BlobService.ClearPlayer(player)
	DiscoveryService.ClearPlayer(player)
	CurrencyService.ClearPlayer(player)
	UpgradeService.ClearPlayer(player)
	BackpackService.ClearPlayer(player)
	BiomeService.ClearPlayer(player)
	FusionService.ClearPlayer(player)
	ResearchService.ClearPlayer(player)
	MasteryService.ClearPlayer(player)
	IndexService.ClearPlayer(player)
	EcosystemService.ClearPlayer(player)
	ExplorationService.ClearPlayer(player)
	WorkshopService.ClearPlayer(player)
	FastTravelService.ClearPlayer(player)
	RanchService.ClearPlayer(player)
	FeedingService.ClearPlayer(player)
	GemService.ClearPlayer(player)
	PlotService.ReleasePlot(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
-- Players who joined before this script finished loading (common in Studio)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

WildBlobService.Start()
DataService.Start() -- autosave + BindToClose
IncomeService.Start()
BackpackService.Start()
BiomeService.Start()
WeatherService.Start()
LeaderboardService.Start()
FastTravelService.Start()
BlobBehaviourService.Start()
FeedingService.Start()
EcosystemService.Init() -- places the wild food plants
ExplorationService.Init() -- Titans, shrines, chests, weather crystals
WorkshopService.Init() -- machines, gear and crafting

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
