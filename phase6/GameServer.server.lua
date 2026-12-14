-- GameServer (Script)
-- Location: ServerScriptService > Server > GameServer
-- Starts the server side of the game and handles players joining and leaving.
-- Now: plots, biomes, wild blobs, backpack, discovery, cash, upgrades, the Fusion Lab and income.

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
local NurseryService = require(Services:WaitForChild("NurseryService"))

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
FusionService.Init()
NurseryService.Init()

local function onPlayerAdded(player: Player)
	local plot = PlotService.AssignPlot(player)
	if not plot then
		warn(TAG, "No free plot for", player.Name)
		player:Kick("Sorry, this server is full. Please join another server.")
		return
	end
	CurrencyService.InitPlayer(player) -- Phase 7 passes in saved cash
	UpgradeService.InitPlayer(player) -- and saved upgrade levels
	BackpackService.InitPlayer(player)
	BiomeService.InitPlayer(player) -- and saved biomes
	DiscoveryService.InitPlayer(player)
	NurseryService.InitPlayer(player) -- Phase 7 passes in saved breedings

	-- Phase 7 will load saved blobs here. New players start with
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

	print(TAG, string.format("%s owns %s with %d blob(s) and $%d.", player.Name, plot.Name, BlobService.CountBlobs(player), CurrencyService.Get(player)))
end

local function onPlayerRemoving(player: Player)
	BlobService.ClearPlayer(player)
	DiscoveryService.ClearPlayer(player)
	CurrencyService.ClearPlayer(player)
	UpgradeService.ClearPlayer(player)
	BackpackService.ClearPlayer(player)
	BiomeService.ClearPlayer(player)
	NurseryService.ClearPlayer(player)
	PlotService.ReleasePlot(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
-- Players who joined before this script finished loading (common in Studio)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

WildBlobService.Start()
IncomeService.Start()
BackpackService.Start()
BiomeService.Start()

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
