-- FusionController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > FusionController
-- The Fusion Lab. Click or tap two blobs on your own plot to select them;
-- the panel shows what they would make (a mystery if you haven't discovered
-- it yet). Press FUSE! and the server does the rest.
-- Phase 8: shows each fusion's cost and generation, lets you lock a single
-- picked blob (locked blobs can't be fused), and lists your recent fusions.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local Modules = Shared:WaitForChild("Modules")
local NumberFormat = require(Modules:WaitForChild("NumberFormat"))
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local PreviewRemote = Remotes:WaitForChild("PreviewFusion") :: RemoteFunction
local FuseRemote = Remotes:WaitForChild("Fuse") :: RemoteFunction
local LockRemote = Remotes:WaitForChild("ToggleLock") :: RemoteFunction
local HistoryRemote = Remotes:WaitForChild("FusionHistory") :: RemoteFunction

local NotificationController = require(script.Parent:WaitForChild("NotificationController"))

local FusionController = {}

local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local DARK = Color3.fromRGB(25, 25, 35)
local RED = Color3.fromRGB(255, 120, 120)

type Pick = { Model: Model, Slot: number, Highlight: Highlight, Connection: RBXScriptConnection }

local picks: { Pick } = {}
local previewToken = 0
local fusing = false
local locking = false
local fuseLabel = "FUSE!"
local ui: { [string]: any } = {}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = DARK
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = parent
end

local function text(parent: Instance, name: string, pos: UDim2, size: UDim2, textSize: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Font = FONT
	l.TextSize = textSize
	l.TextColor3 = color
	l.TextWrapped = true
	stroke(l, 2)
	l.Parent = parent
	return l
end

local function button(parent: Instance, name: string, label: string, pos: UDim2, size: UDim2, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Position = pos
	b.Size = size
	b.BackgroundColor3 = color
	b.Font = FONT
	b.TextSize = 22
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = label
	corner(b, 12)
	stroke(b, 2)
	b.Parent = parent
	return b
end

local function myPlot(): Model?
	local map = workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, plot in plots:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			return plot :: Model
		end
	end
	return nil
end

local function speciesLabel(model: Model): string
	local species = RecipeBook.GetSpecies(model:GetAttribute("Species") or "")
	if not species then
		return "?"
	end
	return species.Emoji .. " " .. species.Name
end

local function refresh()
	local a, b = picks[1], picks[2]
	ui.SlotA.Text = if a then speciesLabel(a.Model) else "Tap a blob"
	ui.SlotB.Text = if b then speciesLabel(b.Model) else "Tap another blob"
	ui.Fuse.Visible = a ~= nil and b ~= nil
	ui.Clear.Visible = a ~= nil
	ui.Lock.Visible = a ~= nil and b == nil
	fuseLabel = "FUSE!"
	ui.Fuse.Text = fuseLabel
	if a and not b then
		local locked = a.Model:GetAttribute("Locked") == true
		ui.Lock.Text = if locked then "🔓 Unlock" else "🔒 Lock"
		ui.Result.Text = if locked then "🔒 Locked: this blob can't be fused" else "Tap another blob to fuse, or lock this one"
		ui.Result.TextColor3 = Color3.fromRGB(220, 220, 240)
		return
	end
	if not (a and b) then
		ui.Result.Text = "Tap two different blobs on your plot to fuse them"
		ui.Result.TextColor3 = Color3.fromRGB(220, 220, 240)
		return
	end

	-- Ask the server what they make
	previewToken += 1
	local token = previewToken
	ui.Result.Text = "..."
	task.spawn(function()
		local ok, info = pcall(PreviewRemote.InvokeServer, PreviewRemote, a.Slot, b.Slot)
		if token ~= previewToken then
			return -- the selection changed meanwhile
		end
		if not ok or type(info) ~= "table" then
			ui.Result.Text = "Couldn't check this fusion"
			ui.Result.TextColor3 = RED
			ui.Fuse.Visible = false
		elseif not info.Ok then
			ui.Result.Text = "✖ " .. tostring(info.Reason)
			ui.Result.TextColor3 = RED
			ui.Fuse.Visible = false
		else
			local rarity = BlobConfig.Rarities[info.Rarity]
			ui.Result.Text = string.format("= %s %s  (%s, Gen %d, %s/sec)", info.Emoji, info.Name, info.Rarity, info.Generation or 2, NumberFormat.Money(info.Income))
			ui.Result.TextColor3 = if rarity then rarity.Color else Color3.new(1, 1, 1)
			local cost = tonumber(info.Cost) or 0
			fuseLabel = if cost > 0 then "FUSE! " .. NumberFormat.Money(cost) else "FUSE! (free)"
			ui.Fuse.Text = fuseLabel
		end
	end)
end

local function unpick(index: number)
	local pick = table.remove(picks, index)
	if pick then
		pick.Connection:Disconnect()
		pick.Highlight:Destroy()
	end
end

local function clearPicks()
	while #picks > 0 do
		unpick(#picks)
	end
	refresh()
end

local function pick(model: Model)
	for index, existing in picks do
		if existing.Model == model then
			unpick(index) -- tapping a selected blob unselects it
			refresh()
			return
		end
	end
	if #picks >= 2 then
		unpick(2) -- replace the second pick
	end
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.fromRGB(255, 240, 120)
	highlight.FillTransparency = 0.65
	highlight.OutlineColor = Color3.fromRGB(255, 230, 60)
	highlight.Adornee = model
	highlight.Parent = model
	local entry: Pick = {
		Model = model,
		Slot = model:GetAttribute("SlotIndex"),
		Highlight = highlight,
		Connection = nil :: any,
	}
	entry.Connection = model.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			for index, existing in picks do
				if existing == entry then
					unpick(index)
					refresh()
					break
				end
			end
		end
	end)
	table.insert(picks, entry)
	refresh()
end

-- Finds the player's own blob under a screen position
local function blobAt(screenPosition: Vector2): Model?
	local plot = myPlot()
	local blobs = plot and plot:FindFirstChild("Blobs")
	local camera = workspace.CurrentCamera
	if not (blobs and camera) then
		return nil
	end
	local ray = camera:ScreenPointToRay(screenPosition.X, screenPosition.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { blobs }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
	local model = hit and hit.Instance:FindFirstAncestorOfClass("Model")
	if model and model:GetAttribute("SlotIndex") then
		return model
	end
	return nil
end

local function onTap(screenPosition: Vector2)
	local model = blobAt(screenPosition)
	if model then
		pick(model)
	end
end

local function fuse()
	local a, b = picks[1], picks[2]
	if fusing or not (a and b) then
		return
	end
	fusing = true
	ui.Fuse.Text = "FUSING..."
	local ok, result = pcall(FuseRemote.InvokeServer, FuseRemote, a.Slot, b.Slot)
	fusing = false
	ui.Fuse.Text = fuseLabel
	if not ok or type(result) ~= "table" then
		NotificationController.Show("Fusion failed. Try again.", RED)
	elseif not result.Ok then
		NotificationController.Show(tostring(result.Reason), RED)
	end
	clearPicks()
end

-- Locks or unlocks the single picked blob
local function toggleLock()
	local a = picks[1]
	if locking or not a or picks[2] then
		return
	end
	locking = true
	local ok, result = pcall(LockRemote.InvokeServer, LockRemote, a.Slot)
	locking = false
	if not ok or type(result) ~= "table" then
		NotificationController.Show("Couldn't lock that blob. Try again.", RED)
	elseif not result.Ok then
		NotificationController.Show(tostring(result.Reason), RED)
	else
		NotificationController.Show(if result.Locked then "🔒 Locked! It can't be fused now." else "🔓 Unlocked.", Color3.fromRGB(255, 230, 120))
	end
	clearPicks()
end

local function speciesName(id: string): string
	local species = RecipeBook.GetSpecies(id)
	return if species then species.Emoji .. " " .. species.Name else id
end

-- Fills the history list from the server
local function showHistory()
	local frame = ui.History
	if frame.Visible then
		frame.Visible = false
		return
	end
	frame.Visible = true
	local list = ui.HistoryList
	for _, child in list:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	local ok, entries = pcall(HistoryRemote.InvokeServer, HistoryRemote)
	if not ok or type(entries) ~= "table" then
		entries = {}
	end
	if #entries == 0 then
		local empty = text(list, "Empty", UDim2.new(), UDim2.new(1, -10, 0, 26), 16, Color3.fromRGB(200, 200, 220))
		empty.Text = "No fusions yet. Pick two blobs to start!"
		return
	end
	for index, entry in entries do
		local species = RecipeBook.GetSpecies(entry.Result)
		local rarity = species and BlobConfig.Rarities[species.Rarity]
		local mutation = if entry.Mutation and entry.Mutation ~= "Normal" then " [" .. entry.Mutation .. "]" else ""
		local line = text(list, "Entry" .. index, UDim2.new(), UDim2.new(1, -10, 0, 24), 15, if rarity then rarity.Color else Color3.new(1, 1, 1))
		line.LayoutOrder = index
		line.TextXAlignment = Enum.TextXAlignment.Left
		line.Text = string.format("%s + %s → %s%s", speciesName(entry.A), speciesName(entry.B), speciesName(entry.Result), mutation)
	end
end

function FusionController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "FusionLab"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -14)
	panel.Size = UDim2.fromOffset(520, 150)
	panel.BackgroundColor3 = Color3.fromRGB(45, 35, 75)
	panel.BackgroundTransparency = 0.2
	corner(panel, 16)
	stroke(panel, 3)
	panel.Parent = gui

	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function rescale()
		local camera = workspace.CurrentCamera
		local width = if camera then camera.ViewportSize.X else 1000
		scale.Scale = math.clamp((width - 20) / 540, 0.55, 1)
	end
	rescale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end

	text(panel, "Title", UDim2.fromOffset(0, 6), UDim2.new(1, 0, 0, 26), 24, Color3.fromRGB(200, 170, 255)).Text = "🧪 FUSION LAB"
	ui.SlotA = text(panel, "SlotA", UDim2.fromOffset(10, 36), UDim2.new(0.5, -40, 0, 28), 18, Color3.new(1, 1, 1))
	text(panel, "Plus", UDim2.new(0.5, -30, 0, 36), UDim2.fromOffset(60, 28), 24, Color3.fromRGB(255, 230, 120)).Text = "+"
	ui.SlotB = text(panel, "SlotB", UDim2.new(0.5, 30, 0, 36), UDim2.new(0.5, -40, 0, 28), 18, Color3.new(1, 1, 1))
	ui.Result = text(panel, "Result", UDim2.fromOffset(10, 66), UDim2.new(1, -20, 0, 30), 18, Color3.new(1, 1, 1))
	ui.Fuse = button(panel, "Fuse", "FUSE!", UDim2.new(0.5, -150, 1, -48), UDim2.fromOffset(190, 40), Color3.fromRGB(170, 80, 255))
	ui.Clear = button(panel, "Clear", "Clear", UDim2.new(0.5, 50, 1, -48), UDim2.fromOffset(100, 40), Color3.fromRGB(110, 110, 130))
	ui.Lock = button(panel, "Lock", "🔒 Lock", UDim2.new(0.5, -150, 1, -48), UDim2.fromOffset(190, 40), Color3.fromRGB(220, 160, 40))
	ui.HistoryButton = button(panel, "HistoryButton", "📜", UDim2.new(1, -50, 0, 6), UDim2.fromOffset(40, 30), Color3.fromRGB(90, 70, 140))
	ui.HistoryButton.TextSize = 18

	-- Recent fusions, shown above the panel
	local history = Instance.new("Frame")
	history.Name = "History"
	history.AnchorPoint = Vector2.new(0.5, 1)
	history.Position = UDim2.new(0.5, 0, 0, -8)
	history.Size = UDim2.new(1, 0, 0, 210)
	history.BackgroundColor3 = Color3.fromRGB(45, 35, 75)
	history.BackgroundTransparency = 0.15
	history.Visible = false
	corner(history, 14)
	stroke(history, 3)
	history.Parent = panel
	text(history, "Title", UDim2.fromOffset(0, 4), UDim2.new(1, 0, 0, 24), 20, Color3.fromRGB(200, 170, 255)).Text = "📜 RECENT FUSIONS"
	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(12, 32)
	list.Size = UDim2.new(1, -20, 1, -40)
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 6
	list.Parent = history
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2)
	layout.Parent = list
	ui.History = history
	ui.HistoryList = list

	ui.Fuse.Activated:Connect(fuse)
	ui.Clear.Activated:Connect(clearPicks)
	ui.Lock.Activated:Connect(toggleLock)
	ui.HistoryButton.Activated:Connect(showHistory)
	refresh()

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.UserInputType == Enum.UserInputType.MouseButton1 then
			onTap(Vector2.new(input.Position.X, input.Position.Y))
		end
	end)
	UserInputService.TouchTapInWorld:Connect(function(position, processed)
		if not processed then
			onTap(position)
		end
	end)
end

return FusionController
