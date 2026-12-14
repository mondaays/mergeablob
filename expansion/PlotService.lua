-- PlotService (ModuleScript)
-- Location: ServerScriptService > Server > Services > PlotService
-- Gives every player their own plot, updates the sign, sends the player to
-- their plot when they spawn, and frees the plot when they leave.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BaseConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BaseConfig"))

local PlotService = {}

local plots: { Model } = {} -- sorted by PlotId
local plotByPlayer: { [Player]: Model } = {}
local characterConnections: { [Player]: RBXScriptConnection } = {}

local function setSign(plot: Model, text: string)
	local sign = plot:FindFirstChild("Sign")
	local board = sign and sign:FindFirstChild("Board")
	local gui = board and board:FindFirstChild("SignGui")
	local label = gui and gui:FindFirstChild("OwnerLabel")
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

-- Finds the plots made by the Phase 1 map script. Call once at start-up.
function PlotService.Init()
	local map = workspace:WaitForChild("Map", 10)
	local folder = map and map:WaitForChild("Plots", 10)
	assert(folder, "PlotService: Workspace > Map > Plots is missing. Run the Phase 1 map script.")

	table.clear(plots)
	for _, plot in folder:GetChildren() do
		if plot:IsA("Model") and plot:GetAttribute("PlotId") then
			plot:SetAttribute("OwnerUserId", 0)
			setSign(plot, "Free Ranch")
			if not plot:FindFirstChild("Blobs") then
				local blobs = Instance.new("Folder")
				blobs.Name = "Blobs"
				blobs.Parent = plot
			end
			table.insert(plots, plot)
		end
	end
	table.sort(plots, function(x, y)
		return x:GetAttribute("PlotId") < y:GetAttribute("PlotId")
	end)
end

function PlotService.GetPlot(player: Player): Model?
	return plotByPlayer[player]
end

-- Returns the player who owns a plot, or nil.
function PlotService.GetOwner(plot: Model): Player?
	for player, owned in plotByPlayer do
		if owned == plot then
			return player
		end
	end
	return nil
end

-- Returns the slot part with this index (1 to 144) on a plot.
function PlotService.GetSlot(plot: Model, slotIndex: number): BasePart?
	local slots = plot:FindFirstChild("Slots")
	local slot = slots and slots:FindFirstChild(string.format("Slot_%02d", slotIndex))
	return if slot and slot:IsA("BasePart") then slot else nil
end

-- Number of open slots on a plot (open habitats x open slots in each)
function PlotService.GetCapacity(plot: Model): number
	return plot:GetAttribute("Capacity") or 16
end

-- Open habitats (1 to 18) and open slots per habitat (4 to 8)
function PlotService.GetHabitats(plot: Model): number
	return plot:GetAttribute("Habitats") or 4
end

function PlotService.GetHabitatSize(plot: Model): number
	return plot:GetAttribute("HabitatSize") or 4
end

-- Opens `habitats` habitats with `size` slots each and locks every other slot.
-- Both are clamped to the hard maximums (18 habitats, 8 slots), whatever asks.
-- Habitats and HabitatSize are set before Capacity, so scripts that listen to
-- Capacity see the new layout.
function PlotService.SetLayout(plot: Model, habitats: number, size: number)
	habitats = math.clamp(math.floor(habitats), 1, BaseConfig.MaxHabitats)
	size = math.clamp(math.floor(size), 1, BaseConfig.SlotsPerHabitat)
	plot:SetAttribute("Habitats", habitats)
	plot:SetAttribute("HabitatSize", size)
	plot:SetAttribute("MaxCapacity", BaseConfig.SlotCount)
	local slots = plot:FindFirstChild("Slots")
	local first = slots and slots:FindFirstChild("Slot_01")
	if slots and first and first:IsA("BasePart") then
		for _, slot in slots:GetChildren() do
			local index = slot:GetAttribute("SlotIndex")
			if slot:IsA("BasePart") and type(index) == "number" then
				local unlocked = BaseConfig.SlotOpen(index, habitats, size)
				slot:SetAttribute("Unlocked", unlocked)
				-- in ranch mode the habitats replace the slot discs
				slot.Transparency = if plot:GetAttribute("RanchMode") then 1 elseif unlocked then 0 else 0.55
				if index > 1 then
					slot.Color = if unlocked then first.Color else Color3.fromRGB(170, 170, 175)
					slot.Material = if unlocked then first.Material else Enum.Material.Slate
				end
			end
		end
	end
	plot:SetAttribute("Capacity", habitats * size)
end

-- Old call (a blob count): opens enough 4-slot habitats for it
function PlotService.SetCapacity(plot: Model, capacity: number)
	PlotService.SetLayout(plot, math.ceil(capacity / 4), 4)
end

-- Moves the player's character to the front of their plot, facing their blobs.
function PlotService.TeleportToPlot(player: Player)
	local plot = plotByPlayer[player]
	local character = player.Character
	local spawnPart = plot and plot:FindFirstChild("PlotSpawn")
	if not (character and spawnPart and spawnPart:IsA("BasePart")) then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart") or character:WaitForChild("HumanoidRootPart", 5)
	if root then
		-- PlotSpawn faces the map centre, so turn around to face into the plot
		character:PivotTo(spawnPart.CFrame * CFrame.Angles(0, math.pi, 0) + Vector3.new(0, 2, 0))
	end
end

-- Gives the player the first free plot. Returns the plot, or nil if all are taken.
function PlotService.AssignPlot(player: Player): Model?
	if plotByPlayer[player] then
		return plotByPlayer[player]
	end
	for _, plot in plots do
		if plot:GetAttribute("OwnerUserId") == 0 then
			plot:SetAttribute("OwnerUserId", player.UserId)
			plot:SetAttribute("OwnerName", player.DisplayName)
			setSign(plot, player.DisplayName .. "'s Ranch")
			plotByPlayer[player] = plot
			player:SetAttribute("PlotId", plot:GetAttribute("PlotId"))

			characterConnections[player] = player.CharacterAdded:Connect(function()
				task.defer(PlotService.TeleportToPlot, player)
			end)
			if player.Character then
				task.defer(PlotService.TeleportToPlot, player)
			end
			return plot
		end
	end
	return nil
end

-- Frees the player's plot. Call after their blobs have been removed.
function PlotService.ReleasePlot(player: Player)
	local plot = plotByPlayer[player]
	if characterConnections[player] then
		characterConnections[player]:Disconnect()
		characterConnections[player] = nil
	end
	if not plot then
		return
	end
	plotByPlayer[player] = nil
	plot:SetAttribute("OwnerUserId", 0)
	plot:SetAttribute("OwnerName", nil)
	setSign(plot, "Free Ranch")
	PlotService.SetLayout(plot, 4, 4)
	local slots = plot:FindFirstChild("Slots")
	if slots then
		for _, slot in slots:GetChildren() do
			slot:SetAttribute("Occupied", false)
			slot:SetAttribute("BlobId", nil)
		end
	end
end

-- For anyone who wants every plot (used by later phases, e.g. leaderboards)
function PlotService.GetAllPlots(): { Model }
	return plots
end

Players.PlayerRemoving:Connect(function(player)
	-- Safety net in case GameServer did not release the plot
	if plotByPlayer[player] then
		task.defer(PlotService.ReleasePlot, player)
	end
end)

return PlotService
