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
	Locked: boolean?, -- Phase 8: locked blobs can't be fused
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

	if record.Locked then
		model:SetAttribute("Locked", true)
	end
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

-- Locks or unlocks a blob (Phase 8). Locked blobs can't be fused. Shows a
-- small 🔒 above the blob. Returns true when the blob exists.
function BlobService.SetLocked(player: Player, slotIndex: number, locked: boolean): boolean
	local record = getList(player)[slotIndex]
	if not record then
		return false
	end
	record.Locked = if locked then true else nil
	local model = record.Model
	if model then
		model:SetAttribute("Locked", record.Locked)
		local icon = model:FindFirstChild("LockIcon")
		if locked and not icon then
			local gui = Instance.new("BillboardGui")
			gui.Name = "LockIcon"
			gui.Size = UDim2.fromOffset(34, 34)
			gui.StudsOffset = Vector3.new(0, 3.2, 0)
			gui.AlwaysOnTop = true
			gui.MaxDistance = 80
			gui.Adornee = model.PrimaryPart
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Size = UDim2.fromScale(1, 1)
			label.Text = "🔒"
			label.TextScaled = true
			label.Parent = gui
			gui.Parent = model
		elseif not locked and icon then
			icon:Destroy()
		end
	end
	return true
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

-- Plain data for saving: { {Species=, Mutation=, SlotIndex=, Locked=}, ... }
function BlobService.Serialize(player: Player): { { Species: string, Mutation: string, SlotIndex: number, Locked: boolean? } }
	local out = {}
	for _, record in getList(player) do
		table.insert(out, { Species = record.Species, Mutation = record.Mutation, SlotIndex = record.SlotIndex, Locked = record.Locked })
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
