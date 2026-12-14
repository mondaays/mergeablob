-- GameServer (Script)
-- Location: ServerScriptService > Server > GameServer
-- Starts the server side of the game and handles players joining and leaving.
-- Phase 2: plot ownership, starting blobs and wild blobs around the island.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local EconomyConfig = require(Shared:WaitForChild("EconomyConfig"))

local Services = script.Parent:WaitForChild("Services")
local PlotService = require(Services:WaitForChild("PlotService"))
local BlobService = require(Services:WaitForChild("BlobService"))
local WildBlobService = require(Services:WaitForChild("WildBlobService"))

local TAG = "[Merge a Blob]"

-- TESTING ONLY: set to true to get one blob of every level (1 to 15) when you
-- press Play in Studio, so you can see all the designs. Has no effect in a live game.
local DEBUG_SHOW_ALL_BLOBS = false

PlotService.Init()
WildBlobService.Init()

local function onPlayerAdded(player: Player)
	local plot = PlotService.AssignPlot(player)
	if not plot then
		warn(TAG, "No free plot for", player.Name)
		player:Kick("Sorry, this server is full. Please join another server.")
		return
	end

	-- Phase 5 will load saved blobs here. New players start with
	-- EconomyConfig.StartingBlobs (empty by default: they catch wild blobs instead).
	local levels = EconomyConfig.StartingBlobs
	if DEBUG_SHOW_ALL_BLOBS and RunService:IsStudio() then
		levels = {}
		for level = 1, BlobConfig.MaxLevel do
			table.insert(levels, level)
		end
	end
	for _, level in levels do
		local _, problem = BlobService.SpawnBlob(player, level)
		if problem then
			warn(TAG, "Could not give", player.Name, "a Level", level, "blob:", problem)
		end
	end

	print(TAG, string.format("%s owns %s with %d blob(s).", player.Name, plot.Name, BlobService.CountBlobs(player)))
end

local function onPlayerRemoving(player: Player)
	BlobService.ClearPlayer(player)
	PlotService.ReleasePlot(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
-- Players who joined before this script finished loading (common in Studio)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

WildBlobService.Start()

print(TAG, "Phase 2 server ready:", #PlotService.GetAllPlots(), "plots,", WildBlobService.Count(), "wild blobs.")
