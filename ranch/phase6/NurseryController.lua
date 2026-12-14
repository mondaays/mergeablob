-- NurseryController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > NurseryController
-- The NURSERY window (see NurseryConfig / NurseryService). Shows your active
-- breedings with live countdowns and a Claim button, and a searchable list of
-- the species on your plot with their cost and breeding time.
-- Opens from the "🥚 NURSERY" button on the HUD.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local NumberFormat = require(Shared:WaitForChild("Modules"):WaitForChild("NumberFormat"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StartRemote = Remotes:WaitForChild("NurseryStart") :: RemoteFunction
local ClaimRemote = Remotes:WaitForChild("NurseryClaim") :: RemoteFunction
local StateRemote = Remotes:WaitForChild("NurseryState") :: RemoteFunction

local NotificationController = require(script.Parent:WaitForChild("NotificationController"))

local NurseryController = {}

local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local DARK = Color3.fromRGB(25, 25, 35)
local SLOT_HEIGHT = 50
local ROW_HEIGHT = 52

local window: Frame? = nil
local slotHolder: Frame? = nil
local listFrame: ScrollingFrame? = nil
local searchBox: TextBox? = nil
local state: any = nil
local clockOffset = 0 -- server os.time() minus local os.time()
local busy = false
local slotRows: { { Frame: Frame, Info: TextLabel, Button: TextButton } } = {}
local discoveredRows: { { Frame: Frame, Name: string, Button: TextButton, Cost: number } } = {}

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

local function text(parent: Instance, value: string, pos: UDim2, size: UDim2, textSize: number, color: Color3, align: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Font = FONT
	l.TextSize = textSize
	l.TextColor3 = color
	l.TextXAlignment = align or Enum.TextXAlignment.Center
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Text = value
	stroke(l, 2)
	l.Parent = parent
	return l
end

local function button(parent: Instance, label: string, pos: UDim2, size: UDim2, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Position = pos
	b.Size = size
	b.BackgroundColor3 = color
	b.Font = FONT
	b.TextSize = 18
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = label
	corner(b, 10)
	stroke(b, 2)
	b.Parent = parent
	return b
end

local function formatTime(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	local h = seconds // 3600
	local m = (seconds % 3600) // 60
	local s = seconds % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, s)
	end
	return string.format("%d:%02d", m, s)
end

local function serverNow(): number
	return os.time() + clockOffset
end

local function speciesLabel(speciesId: string): string
	local species = RecipeBook.GetSpecies(speciesId)
	return if species then species.Emoji .. " " .. species.Name else speciesId
end

local function rarityColor(speciesId: string): Color3
	local species = RecipeBook.GetSpecies(speciesId)
	local rarity = species and BlobConfig.Rarities[species.Rarity]
	return if rarity then rarity.Color else Color3.new(1, 1, 1)
end

-- Cheap update of countdowns and button colours (runs every second)
local function tick()
	if not state then
		return
	end
	local now = serverNow()
	for index, row in slotRows do
		local entry = state.Slots[index]
		if entry then
			local left = entry.ReadyAt - now
			if left > 0 then
				row.Info.Text = speciesLabel(entry.Species) .. "  ⏳ " .. formatTime(left)
				row.Button.Text = "Breeding"
				row.Button.BackgroundColor3 = Color3.fromRGB(120, 120, 135)
			else
				row.Info.Text = speciesLabel(entry.Species) .. "  ✅ Ready!"
				row.Button.Text = "CLAIM"
				row.Button.BackgroundColor3 = Color3.fromRGB(60, 190, 90)
			end
		end
	end
	local cash = player:GetAttribute("Cash")
	cash = if type(cash) == "number" then cash else 0
	local full = #state.Slots >= state.MaxSlots
	for _, row in discoveredRows do
		local affordable = cash >= row.Cost and not full
		row.Button.BackgroundColor3 = if affordable then Color3.fromRGB(60, 190, 90) else Color3.fromRGB(120, 120, 135)
	end
end

local function applySearch()
	if not listFrame or not searchBox then
		return
	end
	local query = string.lower(searchBox.Text)
	local y = 0
	for _, row in discoveredRows do
		local match = query == "" or string.find(string.lower(row.Name), query, 1, true) ~= nil
		row.Frame.Visible = match
		if match then
			row.Frame.Position = UDim2.fromOffset(0, y)
			y += ROW_HEIGHT + 6
		end
	end
	listFrame.CanvasSize = UDim2.fromOffset(0, y)
end

local refresh: () -> ()

local function act(remote: RemoteFunction, arg: any)
	if busy then
		return
	end
	busy = true
	local ok, result = pcall(remote.InvokeServer, remote, arg)
	busy = false
	if not ok or type(result) ~= "table" then
		NotificationController.Show("Something went wrong. Try again.", Color3.fromRGB(255, 120, 120))
	end
	refresh()
end

local function rebuild()
	if not window or not slotHolder or not listFrame or not state then
		return
	end
	for _, child in slotHolder:GetChildren() do
		child:Destroy()
	end
	slotRows = {}
	for index = 1, state.MaxSlots do
		local frame = Instance.new("Frame")
		frame.Position = UDim2.fromOffset(0, (index - 1) * (SLOT_HEIGHT + 6))
		frame.Size = UDim2.new(1, 0, 0, SLOT_HEIGHT)
		frame.BackgroundColor3 = Color3.fromRGB(60, 55, 90)
		corner(frame, 12)
		frame.Parent = slotHolder
		local entry = state.Slots[index]
		if entry then
			local info = text(frame, "", UDim2.fromOffset(12, 0), UDim2.new(1, -140, 1, 0), 18, rarityColor(entry.Species), Enum.TextXAlignment.Left)
			local claim = button(frame, "", UDim2.new(1, -118, 0.5, -19), UDim2.fromOffset(106, 38), Color3.fromRGB(120, 120, 135))
			claim.Activated:Connect(function()
				if state and state.Slots[index] and state.Slots[index].ReadyAt <= serverNow() then
					act(ClaimRemote, index)
				end
			end)
			slotRows[index] = { Frame = frame, Info = info, Button = claim }
		else
			text(frame, "Empty slot: pick a species below", UDim2.fromOffset(12, 0), UDim2.new(1, -24, 1, 0), 16, Color3.fromRGB(170, 170, 195), Enum.TextXAlignment.Left)
		end
	end

	for _, child in listFrame:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	discoveredRows = {}
	local items = {}
	for _, d in state.Discovered do
		local species = RecipeBook.GetSpecies(d.Id)
		if species then
			table.insert(items, { Data = d, Species = species, RarityIndex = BlobConfig.GetRarityIndex(species.Rarity) })
		end
	end
	table.sort(items, function(a, b)
		if a.RarityIndex ~= b.RarityIndex then
			return a.RarityIndex < b.RarityIndex
		end
		return a.Species.Name < b.Species.Name
	end)
	for _, item in items do
		local d = item.Data
		local species = item.Species
		local frame = Instance.new("Frame")
		frame.Size = UDim2.new(1, -8, 0, ROW_HEIGHT)
		frame.BackgroundColor3 = Color3.fromRGB(60, 55, 90)
		corner(frame, 12)
		frame.Parent = listFrame
		text(frame, species.Emoji .. " " .. species.Name, UDim2.fromOffset(12, 4), UDim2.new(1, -140, 0, 24), 19, rarityColor(d.Id), Enum.TextXAlignment.Left)
		local foodText = if d.Food then string.format("  •  🍽️ %d %s", d.Food, tostring(d.Diet or "food")) else ""
		text(frame, string.format("%s  •  %s%s  •  %s", species.Rarity, NumberFormat.Money(d.Cost), foodText, formatTime(d.Time)), UDim2.fromOffset(12, 28), UDim2.new(1, -140, 0, 18), 14, Color3.fromRGB(200, 200, 220), Enum.TextXAlignment.Left)
		local breed = button(frame, "BREED", UDim2.new(1, -108, 0.5, -19), UDim2.fromOffset(96, 38), Color3.fromRGB(120, 120, 135))
		breed.Activated:Connect(function()
			act(StartRemote, d.Id)
		end)
		table.insert(discoveredRows, { Frame = frame, Name = species.Name, Button = breed, Cost = d.Cost })
	end
	applySearch()
	tick()
end

refresh = function()
	local ok, result = pcall(StateRemote.InvokeServer, StateRemote)
	if ok and type(result) == "table" and result.Ok then
		state = result
		clockOffset = result.Now - os.time()
		rebuild()
	end
end

function NurseryController.Open()
	if window then
		window.Visible = true
		refresh()
	end
end

function NurseryController.Close()
	if window then
		window.Visible = false
	end
end

function NurseryController.Toggle()
	if window then
		if window.Visible then
			NurseryController.Close()
		else
			NurseryController.Open()
		end
	end
end

function NurseryController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Nursery"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")

	local frame = Instance.new("Frame")
	frame.Name = "Window"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.47)
	frame.Size = UDim2.fromOffset(460, 540)
	frame.BackgroundColor3 = Color3.fromRGB(40, 35, 65)
	frame.Visible = false
	corner(frame, 18)
	stroke(frame, 4)
	frame.Parent = gui
	window = frame

	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local function rescale()
		local camera = workspace.CurrentCamera
		local size = if camera then camera.ViewportSize else Vector2.new(1000, 800)
		scale.Scale = math.clamp(math.min((size.X - 20) / 480, (size.Y - 40) / 540), 0.5, 1)
	end
	rescale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end

	text(frame, "🥚 BLOB NURSERY", UDim2.fromOffset(0, 12), UDim2.new(1, 0, 0, 34), 28, Color3.fromRGB(255, 220, 120))

	local close = button(frame, "X", UDim2.new(1, -46, 0, 10), UDim2.fromOffset(36, 36), Color3.fromRGB(230, 80, 80))
	close.TextSize = 22
	close.Name = "Close"
	close.Activated:Connect(NurseryController.Close)

	local holder = Instance.new("Frame")
	holder.Name = "Slots"
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(12, 56)
	holder.Size = UDim2.new(1, -24, 0, 2 * (SLOT_HEIGHT + 6))
	holder.Parent = frame
	slotHolder = holder

	local search = Instance.new("TextBox")
	search.Name = "Search"
	search.Position = UDim2.fromOffset(12, 56 + 2 * (SLOT_HEIGHT + 6) + 4)
	search.Size = UDim2.new(1, -24, 0, 34)
	search.BackgroundColor3 = Color3.fromRGB(25, 22, 45)
	search.Font = FONT
	search.TextSize = 18
	search.TextColor3 = Color3.new(1, 1, 1)
	search.PlaceholderText = "🔍 Search blobs on your plot..."
	search.PlaceholderColor3 = Color3.fromRGB(150, 150, 175)
	search.Text = ""
	search.ClearTextOnFocus = false
	corner(search, 10)
	search.Parent = frame
	searchBox = search
	search:GetPropertyChangedSignal("Text"):Connect(applySearch)

	local top = 56 + 2 * (SLOT_HEIGHT + 6) + 44
	local list = Instance.new("ScrollingFrame")
	list.Name = "Species"
	list.Position = UDim2.fromOffset(12, top)
	list.Size = UDim2.new(1, -24, 1, -top - 12)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.CanvasSize = UDim2.fromOffset(0, 0)
	list.Parent = frame
	listFrame = list

	-- Live countdowns
	task.spawn(function()
		while true do
			task.wait(1)
			if frame.Visible then
				tick()
			end
		end
	end)
	-- New blobs on the plot show up without reopening
	player:GetAttributeChangedSignal("IncomePerSecond"):Connect(function()
		if frame.Visible then
			refresh()
		end
	end)
	player:GetAttributeChangedSignal("Cash"):Connect(function()
		if frame.Visible then
			tick()
		end
	end)
end

return NurseryController
