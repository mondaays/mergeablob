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
