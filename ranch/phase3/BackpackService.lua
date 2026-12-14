-- BackpackService (ModuleScript)
-- Location: ServerScriptService > Server > Services > BackpackService
-- Ranch Phase 3: this is now the Blob Blaster's TANK. Wild blobs you suck up
-- go in here; fire them into your ranch pens with the Blaster (CaptureService).
-- The tank size is the "Backpack" upgrade, now called Blob Tank (player
-- attribute BackpackCapacity). Saved with the player.
-- AUTO_UNLOAD: when true, blobs also unload by themselves when you walk onto
-- your own plot (the old behaviour). Off by default: the Blaster's Fire and
-- the "Unload all" button do it instead.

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

BackpackService.AUTO_UNLOAD = false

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

-- Attributes for the UI: count, and the next blob the Blaster will fire
local function sync(player: Player)
	local list = getList(player)
	player:SetAttribute("BackpackCount", #list)
	local nextItem = list[1]
	local species = nextItem and RecipeBook.GetSpecies(nextItem.Species)
	player:SetAttribute("TankNext", if species then species.Emoji .. " " .. species.Name .. (if nextItem.Mutation ~= MutationConfig.Default then " (" .. nextItem.Mutation .. ")" else "") else "")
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

-- Adds a blob to the tank. Returns false if it is full.
function BackpackService.Add(player: Player, speciesId: string, mutation: string?): boolean
	if BackpackService.IsFull(player) then
		return false
	end
	table.insert(getList(player), { Species = speciesId, Mutation = mutation or "Normal" })
	sync(player)
	return true
end

-- Takes the next blob out of the tank (first in, first out), or nil.
function BackpackService.TakeNext(player: Player): Item?
	local item = table.remove(getList(player), 1)
	sync(player)
	return item
end

-- Puts a blob back at the front of the tank (when firing it failed).
function BackpackService.PutBack(player: Player, item: Item)
	table.insert(getList(player), 1, item)
	sync(player)
end

-- Moves as many tank blobs as fit into the player's ranch. Returns how many moved.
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
	sync(player)
	if moved > 0 then
		warnedFull[player] = nil
		NotifyRemote:FireClient(player, string.format("Unloaded %d blob%s into your ranch! 🏡", moved, if moved == 1 then "" else "s"), Color3.fromRGB(150, 255, 150))
	end
	if #list > 0 and not warnedFull[player] then
		warnedFull[player] = true
		NotifyRemote:FireClient(player, string.format("Your ranch is full! %d blob%s still in your tank.", #list, if #list == 1 then " is" else "s are"), Color3.fromRGB(255, 120, 120))
	end
	return moved
end

-- True when the player's character stands on their own plot
function BackpackService.IsOnOwnPlot(player: Player): boolean
	local plot = PlotService.GetPlot(player)
	local base = plot and plot:FindFirstChild("Base")
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (base and base:IsA("BasePart") and root and root:IsA("BasePart")) then
		return false
	end
	local localPos = base.CFrame:PointToObjectSpace(root.Position)
	return math.abs(localPos.X) <= base.Size.X / 2 + 6 and math.abs(localPos.Z) <= base.Size.Z / 2 + 6 and math.abs(localPos.Y) < 25
end

function BackpackService.Start()
	if running then
		return
	end
	running = true
	task.spawn(function()
		while running do
			task.wait(0.5)
			if not BackpackService.AUTO_UNLOAD then
				continue
			end
			for _, player in Players:GetPlayers() do
				local list = contents[player]
				if list and #list > 0 then
					if BackpackService.IsOnOwnPlot(player) then
						BackpackService.Unload(player)
					else
						warnedFull[player] = nil
					end
				end
			end
		end
	end)
end

-- saved is what Serialize returned: { { Species, Mutation }, ... }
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

-- Plain data for saving
function BackpackService.Serialize(player: Player): { Item }
	return table.clone(getList(player))
end

function BackpackService.ClearPlayer(player: Player)
	contents[player] = nil
	warnedFull[player] = nil
end

return BackpackService
