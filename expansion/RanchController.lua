-- RanchController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > RanchController
-- Ranch Phase 2. The 🏡 button (bottom left) opens the ranch panel: each
-- corral's habitat, how many blobs it holds and how happy they are, buttons to
-- change a corral's habitat (tap once to see the price, again to buy), and
-- Auto-sort, which moves every blob to the corral that suits it best.
-- The server checks every request (Remotes > RanchAction).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HabitatConfig = require(Shared:WaitForChild("HabitatConfig"))
local NumberFormat = require(Shared:WaitForChild("Modules"):WaitForChild("NumberFormat"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local RanchRemote = Remotes:WaitForChild("RanchAction") :: RemoteFunction

local player = Players.LocalPlayer

local RanchController = {}

local FONT = Enum.Font.FredokaOne
local DARK = Color3.fromRGB(30, 34, 48)
local CARD = Color3.fromRGB(46, 52, 70)
local WHITE = Color3.new(1, 1, 1)
local GREEN = Color3.fromRGB(90, 200, 110)
local GREY = Color3.fromRGB(110, 115, 130)

local screen: ScreenGui
local panel: Frame
local rows: { Frame } = {}
local statusLabel: TextLabel
local pendingBuy: { Pen: number, Habitat: string, Until: number }? = nil
local busy = false
local lastState: any = nil

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function text(props: { [string]: any }, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = FONT
	label.TextColor3 = WHITE
	label.TextScaled = false
	label.TextSize = 18
	label.TextXAlignment = Enum.TextXAlignment.Left
	for k, v in props do
		(label :: any)[k] = v
	end
	label.Parent = parent
	return label
end

local function button(label: string, colour: Color3, size: UDim2, position: UDim2, parent: Instance): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.BackgroundColor3 = colour
	b.Size = size
	b.Position = position
	b.Font = FONT
	b.TextColor3 = WHITE
	b.TextSize = 18
	b.Text = label
	b.Parent = parent
	corner(b, 10)
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Thickness = 1.5
	stroke.Color = Color3.fromRGB(20, 20, 30)
	stroke.Parent = b
	return b
end

local function shortCost(cost: number): string
	return if cost <= 0 then "Free" else NumberFormat.Money(cost)
end

local function render(state: any)
	if type(state) ~= "table" or type(state.Pens) ~= "table" then
		return
	end
	lastState = state
	for pen, row in rows do
		local info = state.Pens[pen]
		if not info then
			continue
		end
		local def = HabitatConfig.Habitats[info.Habitat] or HabitatConfig.Habitats.Standard
		local title = row:FindFirstChild("Title") :: TextLabel
		local detail = row:FindFirstChild("Detail") :: TextLabel
		local buttons = row:FindFirstChild("Habitats") :: Frame
		if info.Unlocked then
			title.Text = string.format("Habitat %d · %s %s", pen, def.Emoji, def.Name)
			local mood = if info.Count == 0 then "no blobs yet" elseif info.Happiness >= 80 then "😊 " .. info.Happiness .. "% happy" elseif info.Happiness >= 55 then "🙂 " .. info.Happiness .. "% happy" else "😟 " .. info.Happiness .. "% happy"
			detail.Text = string.format("%d/%d blobs · %s", info.Count, state.SlotsPerPen or HabitatConfig.SlotsPerPen, mood)
			row.BackgroundColor3 = CARD
		else
			title.Text = string.format("Habitat %d · 🔒 Locked", pen)
			detail.Text = "Expand your ranch at the blue pad"
			row.BackgroundColor3 = Color3.fromRGB(40, 42, 52)
		end
		buttons.Visible = info.Unlocked
		for _, b in buttons:GetChildren() do
			if b:IsA("TextButton") then
				local habitat = b.Name
				local hdef = HabitatConfig.Habitats[habitat]
				local isCurrent = habitat == info.Habitat
				local isPending = pendingBuy and pendingBuy.Pen == pen and pendingBuy.Habitat == habitat and os.clock() < pendingBuy.Until
				b.BackgroundColor3 = if isCurrent then GREEN elseif isPending then Color3.fromRGB(240, 170, 50) else GREY
				b.Text = if isPending then "Buy " .. shortCost(hdef.Cost) .. "?" else hdef.Emoji
				b.TextSize = if isPending then 13 else 22
			end
		end
	end
end

local function request(payload: any)
	if busy then
		return
	end
	busy = true
	local ok, result = pcall(function()
		return RanchRemote:InvokeServer(payload)
	end)
	busy = false
	if ok and type(result) == "table" then
		if result.Ok == false and result.Message then
			statusLabel.Text = result.Message
		elseif result.Moved ~= nil then
			statusLabel.Text = if result.Moved > 0 then string.format("Moved %d blob(s).", result.Moved) else "Every blob is already in its best corral."
		end
		render(result)
	else
		statusLabel.Text = "Couldn't reach the ranch. Try again."
	end
end

local function onHabitatClicked(pen: number, habitat: string)
	local def = HabitatConfig.Habitats[habitat]
	if lastState and lastState.Pens[pen] and lastState.Pens[pen].Habitat == habitat then
		statusLabel.Text = def.Description
		return
	end
	if pendingBuy and pendingBuy.Pen == pen and pendingBuy.Habitat == habitat and os.clock() < pendingBuy.Until then
		pendingBuy = nil
		request({ Action = "SetHabitat", Pen = pen, Habitat = habitat })
		return
	end
	pendingBuy = { Pen = pen, Habitat = habitat, Until = os.clock() + 4 }
	local cash = player:GetAttribute("Cash") or 0
	statusLabel.Text = string.format("%s %s: %s %s Tap again to buy.", def.Emoji, def.Name, def.Description, if cash < def.Cost then "(You need " .. shortCost(def.Cost - cash) .. " more.)" else "")
	render(lastState)
	task.delay(4.1, function()
		if pendingBuy == nil or os.clock() >= pendingBuy.Until then
			render(lastState)
		end
	end)
end

local function build()
	screen = Instance.new("ScreenGui")
	screen.Name = "RanchGui"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 14
	screen.Parent = player:WaitForChild("PlayerGui")

	local toggle = button("🏡", Color3.fromRGB(120, 200, 95), UDim2.fromOffset(60, 60), UDim2.new(0, 12, 1, -152), screen)
	toggle.Name = "RanchButton"
	toggle.TextSize = 30
	toggle.Activated:Connect(function()
		RanchController.Toggle()
	end)

	panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Visible = false
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(560, 580)
	panel.BackgroundColor3 = DARK
	panel.Parent = screen
	corner(panel, 18)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(120, 200, 95)
	stroke.Parent = panel
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function fit()
		local camera = workspace.CurrentCamera
		local size = if camera then camera.ViewportSize else Vector2.new(1000, 700)
		scale.Scale = math.clamp(math.min(size.X / 600, size.Y / 620), 0.5, 1.2)
	end
	fit()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end

	text({ Text = "🏡 My Ranch", TextSize = 30, Position = UDim2.fromOffset(18, 10), Size = UDim2.new(1, -80, 0, 40) }, panel)
	local close = button("X", Color3.fromRGB(230, 90, 90), UDim2.fromOffset(40, 40), UDim2.new(1, -52, 0, 12), panel)
	close.TextSize = 22
	close.Activated:Connect(function()
		RanchController.Close()
	end)

	-- 18 habitats: the rows scroll
	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(0, 56)
	list.Size = UDim2.new(1, 0, 1, -130)
	list.CanvasSize = UDim2.fromOffset(0, HabitatConfig.PenCount * 56 + 4)
	list.ScrollBarThickness = 8
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.Parent = panel
	for pen = 1, HabitatConfig.PenCount do
		local row = Instance.new("Frame")
		row.Name = "Pen" .. pen
		row.BackgroundColor3 = CARD
		row.Position = UDim2.fromOffset(16, 2 + (pen - 1) * 56)
		row.Size = UDim2.new(1, -40, 0, 52)
		row.Parent = list
		corner(row, 12)
		text({ Name = "Title", Text = "Habitat " .. pen, TextSize = 18, Position = UDim2.fromOffset(12, 4), Size = UDim2.new(0.5, 0, 0, 22) }, row)
		text({ Name = "Detail", Text = "", TextSize = 13, TextColor3 = Color3.fromRGB(200, 205, 220), Position = UDim2.fromOffset(12, 26), Size = UDim2.new(0.55, 0, 0, 20), TextWrapped = true }, row)
		local habitats = Instance.new("Frame")
		habitats.Name = "Habitats"
		habitats.BackgroundTransparency = 1
		habitats.AnchorPoint = Vector2.new(1, 0.5)
		habitats.Position = UDim2.new(1, -10, 0.5, 0)
		habitats.Size = UDim2.fromOffset(5 * 46 - 4, 46)
		habitats.Parent = row
		for i, habitat in HabitatConfig.Order do
			local b = button(HabitatConfig.Habitats[habitat].Emoji, GREY, UDim2.fromOffset(42, 42), UDim2.fromOffset((i - 1) * 46, 2), habitats)
			b.Name = habitat
			b.Activated:Connect(function()
				onHabitatClicked(pen, habitat)
			end)
		end
		rows[pen] = row
	end

	local sort = button("🔀 Auto-sort blobs", Color3.fromRGB(80, 150, 230), UDim2.fromOffset(200, 44), UDim2.new(0, 16, 1, -60), panel)
	sort.Activated:Connect(function()
		statusLabel.Text = "Sorting..."
		request({ Action = "AutoSort" })
	end)
	statusLabel = text({
		Name = "Status",
		Text = "Blobs are happiest in their home habitat.",
		TextSize = 14,
		TextWrapped = true,
		TextColor3 = Color3.fromRGB(220, 225, 240),
		Position = UDim2.new(0, 228, 1, -64),
		Size = UDim2.new(1, -244, 0, 52),
	}, panel)
end

function RanchController.Open()
	panel.Visible = true
	statusLabel.Text = "Blobs are happiest in their home habitat."
	task.spawn(request, { Action = "GetState" })
end

function RanchController.Close()
	panel.Visible = false
	pendingBuy = nil
end

function RanchController.Toggle()
	if panel.Visible then
		RanchController.Close()
	else
		RanchController.Open()
	end
end

function RanchController.Start()
	build()
	-- keep the numbers fresh while the panel is open
	task.spawn(function()
		while true do
			task.wait(5)
			if panel.Visible and not busy then
				request({ Action = "GetState" })
			end
		end
	end)
end

return RanchController
