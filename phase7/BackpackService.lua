-- BackpackService (ModuleScript)
-- Location: ServerScriptService > Server > Services > BackpackService
-- Wild blobs you collect go into your backpack. Walk back onto your own
-- plot and they are unloaded onto free slots automatically. The backpack
-- size is the "Backpack" cash upgrade (player attribute BackpackCapacity).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))
local NotifyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local Services = script.Parent
local PlotService = require(Services:WaitForChild("PlotService"))
local BlobService = require(Services:WaitForChild("BlobService"))

local BackpackService = {}

export type Item = { Species: string, Mutation: string }

local contents: { [Player]: { Item } } = {}
local warnedFull: { [Player]: boolean } = {}
local running = false

local function getList(player: Player): { Item }
	local list = contents[player]
	if not list then
		list = {}
		contents[player] = list
	end
	return list
end

local function sync(player: Player)
	player:SetAttribute("BackpackCount", #getList(player))
end

function BackpackService.GetCapacity(player: Player): number
	local capacity = player:GetAttribute("BackpackCapacity")
	return if type(capacity) == "number" then capacity else UpgradeConfig.GetValue("Backpack", 1)
end

function BackpackService.Count(player: Player): number
	return #getList(player)
end

function BackpackService.IsFull(player: Player): boolean
	return #getList(player) >= BackpackService.GetCapacity(player)
end

-- Adds a blob to the backpack. Returns false if it is full.
function BackpackService.Add(player: Player, speciesId: string, mutation: string?): boolean
	if BackpackService.IsFull(player) then
		return false
	end
	table.insert(getList(player), { Species = speciesId, Mutation = mutation or "Normal" })
	sync(player)
	return true
end

-- Moves as many backpack blobs as fit onto the player's plot. Returns how many moved.
function BackpackService.Unload(player: Player): number
	local list = getList(player)
	local moved = 0
	while #list > 0 and BlobService.GetFreeSlotIndex(player) do
		local item = table.remove(list, 1) :: Item
		local record = BlobService.SpawnBlob(player, item.Species, item.Mutation)
		if not record then
			table.insert(list, 1, item) -- put it back
			break
		end
		moved += 1
	end
	if moved > 0 then
		sync(player)
		warnedFull[player] = nil
		NotifyRemote:FireClient(player, string.format("Unloaded %d blob%s onto your plot! 🏡", moved, if moved == 1 then "" else "s"), Color3.fromRGB(150, 255, 150))
	end
	if #list > 0 and not warnedFull[player] then
		warnedFull[player] = true
		NotifyRemote:FireClient(player, string.format("Your plot is full! %d blob%s still in your backpack.", #list, if #list == 1 then " is" else "s are"), Color3.fromRGB(255, 120, 120))
	end
	return moved
end

-- True when the player's character stands on their own plot
local function isOnOwnPlot(player: Player): boolean
	local plot = PlotService.GetPlot(player)
	local base = plot and plot:FindFirstChild("Base")
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (base and base:IsA("BasePart") and root and root:IsA("BasePart")) then
		return false
	end
	local localPos = base.CFrame:PointToObjectSpace(root.Position)
	return math.abs(localPos.X) <= base.Size.X / 2 + 2 and math.abs(localPos.Z) <= base.Size.Z / 2 + 2 and math.abs(localPos.Y) < 20
end

-- Checks twice a second whether anyone with a full-ish backpack is home
function BackpackService.Start()
	if running then
		return
	end
	running = true
	task.spawn(function()
		while running do
			task.wait(0.5)
			for _, player in Players:GetPlayers() do
				local list = contents[player]
				if list and #list > 0 then
					if isOnOwnPlot(player) then
						BackpackService.Unload(player)
					else
						warnedFull[player] = nil
					end
				end
			end
		end
	end)
end

-- saved (Phase 7) is what Serialize returned: { { Species, Mutation }, ... }
function BackpackService.InitPlayer(player: Player, saved: { Item }?)
	local list: { Item } = {}
	if type(saved) == "table" then
		for _, item in saved do
			if type(item) == "table" and type(item.Species) == "string" and RecipeBook.IsValid(item.Species) then
				table.insert(list, {
					Species = item.Species,
					Mutation = if MutationConfig.IsValid(item.Mutation) then item.Mutation else MutationConfig.Default,
				})
			end
		end
	end
	contents[player] = list
	warnedFull[player] = nil
	sync(player)
end

-- Plain data for saving (Phase 7)
function BackpackService.Serialize(player: Player): { Item }
	return table.clone(getList(player))
end

function BackpackService.ClearPlayer(player: Player)
	contents[player] = nil
	warnedFull[player] = nil
end

return BackpackService
