-- FoodController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > FoodController
-- Ranch Phase 4: the 🍎 button (bottom left) opens the Food & Gems panel:
--   gem bag (Collect all baskets, Sell all), hungry blobs (Feed all, Harvest
--   garden) and the Food Stand (buy 1 or 10 of any food).
-- The server checks everything (Remotes > FoodAction and GemAction).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FoodConfig = require(Shared:WaitForChild("FoodConfig"))
local NumberFormat = require(Shared:WaitForChild("Modules"):WaitForChild("NumberFormat"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local FoodRemote = Remotes:WaitForChild("FoodAction") :: RemoteFunction
local GemRemote = Remotes:WaitForChild("GemAction") :: RemoteFunction

local player = Players.LocalPlayer

local FoodController = {}

local FONT = Enum.Font.FredokaOne
local DARK = Color3.fromRGB(30, 34, 48)
local CARD = Color3.fromRGB(46, 52, 70)
local WHITE = Color3.new(1, 1, 1)

local panel: Frame
local gemLabel: TextLabel
local hungryLabel: TextLabel
local statusLabel: TextLabel
local cells: { [string]: TextLabel } = {}
local busy = false

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function label(props: { [string]: any }, parent: Instance): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = FONT
	l.TextColor3 = WHITE
	l.TextSize = 17
	l.TextXAlignment = Enum.TextXAlignment.Left
	for k, v in props do
		(l :: any)[k] = v
	end
	l.Parent = parent
	return l
end

local function button(text: string, colour: Color3, size: UDim2, position: UDim2, parent: Instance): TextButton
	local b = Instance.new("TextButton")
	b.BackgroundColor3 = colour
	b.Size = size
	b.Position = position
	b.Font = FONT
	b.TextColor3 = WHITE
	b.TextSize = 16
	b.Text = text
	b.Parent = parent
	corner(b, 10)
	return b
end

local function render(state: any)
	if type(state) ~= "table" or not state.Ok then
		return
	end
	local gems = state.Gems
	if type(gems) == "table" and gems.Ok then
		local waiting = 0
		for _, n in gems.Piles do
			waiting += n
		end
		gemLabel.Text = string.format("💎 %d gems in your bag (worth %s) · %d waiting in baskets", gems.Total, NumberFormat.Money(gems.Value), waiting)
	end
	local hungry = 0
	for _, n in state.Hungry do
		hungry += n
	end
	local ready = 0
	for _, bed in state.Beds do
		ready += bed.Ready
	end
	hungryLabel.Text = string.format("🍽️ %d hungry blob%s · 🌱 %d food ready in your garden", hungry, if hungry == 1 then "" else "s", ready)
	for foodId, cell in cells do
		local food = FoodConfig.Get(foodId)
		cell.Text = string.format("%s %s\nYou have %d · %s each", food.Emoji, food.Name, state.Food[foodId] or 0, NumberFormat.Money(food.Price))
	end
	if type(state.Message) == "string" then
		statusLabel.Text = state.Message
	end
end

local function request(remote: RemoteFunction, payload: any)
	if busy then
		return
	end
	busy = true
	local ok, result = pcall(function()
		return remote:InvokeServer(payload)
	end)
	busy = false
	if not ok then
		statusLabel.Text = "Couldn't reach the server. Try again."
		return
	end
	if remote == GemRemote then
		-- gem actions return gem state only: refresh everything
		task.spawn(function()
			local ok2, full = pcall(function()
				return FoodRemote:InvokeServer({ Action = "GetState" })
			end)
			if ok2 then
				render(full)
			end
		end)
	else
		render(result)
	end
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "FoodGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 14
	gui.Parent = player:WaitForChild("PlayerGui")

	local toggle = button("🍎", Color3.fromRGB(235, 110, 90), UDim2.fromOffset(60, 60), UDim2.new(0, 12, 1, -220), gui)
	toggle.Name = "FoodButton"
	toggle.TextSize = 30
	toggle.Activated:Connect(function()
		FoodController.Toggle()
	end)

	panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Visible = false
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(640, 520)
	panel.BackgroundColor3 = DARK
	panel.Parent = gui
	corner(panel, 18)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(235, 110, 90)
	stroke.Parent = panel
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function fit()
		local camera = workspace.CurrentCamera
		local size = if camera then camera.ViewportSize else Vector2.new(1000, 700)
		scale.Scale = math.clamp(math.min(size.X / 680, size.Y / 560), 0.45, 1.2)
	end
	fit()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end

	label({ Text = "🍎 Food & 💎 Gems", TextSize = 28, Position = UDim2.fromOffset(18, 10), Size = UDim2.new(1, -80, 0, 38) }, panel)
	local close = button("X", Color3.fromRGB(230, 90, 90), UDim2.fromOffset(40, 40), UDim2.new(1, -52, 0, 10), panel)
	close.TextSize = 22
	close.Activated:Connect(function()
		FoodController.Close()
	end)

	-- Gems row
	local gemCard = Instance.new("Frame")
	gemCard.BackgroundColor3 = CARD
	gemCard.Position = UDim2.fromOffset(16, 56)
	gemCard.Size = UDim2.new(1, -32, 0, 80)
	gemCard.Parent = panel
	corner(gemCard, 12)
	gemLabel = label({ Text = "💎", Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 26), TextWrapped = true }, gemCard)
	button("💎 Collect all baskets", Color3.fromRGB(80, 150, 230), UDim2.fromOffset(200, 34), UDim2.fromOffset(12, 38), gemCard).Activated:Connect(function()
		request(GemRemote, { Action = "CollectAll" })
	end)
	button("💰 Sell all gems", Color3.fromRGB(90, 190, 100), UDim2.fromOffset(180, 34), UDim2.fromOffset(222, 38), gemCard).Activated:Connect(function()
		request(GemRemote, { Action = "SellAll" })
	end)

	-- Feeding row
	local feedCard = Instance.new("Frame")
	feedCard.BackgroundColor3 = CARD
	feedCard.Position = UDim2.fromOffset(16, 144)
	feedCard.Size = UDim2.new(1, -32, 0, 80)
	feedCard.Parent = panel
	corner(feedCard, 12)
	hungryLabel = label({ Text = "🍽️", Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 26), TextWrapped = true }, feedCard)
	button("🍽️ Feed all pens", Color3.fromRGB(235, 140, 60), UDim2.fromOffset(200, 34), UDim2.fromOffset(12, 38), feedCard).Activated:Connect(function()
		request(FoodRemote, { Action = "FeedAll" })
	end)
	button("🌱 Harvest garden", Color3.fromRGB(110, 170, 80), UDim2.fromOffset(180, 34), UDim2.fromOffset(222, 38), feedCard).Activated:Connect(function()
		request(FoodRemote, { Action = "HarvestAll" })
	end)

	-- Food Stand
	label({ Text = "🛒 Food Stand (blobs eat food of their diet; favourites give double gems)", TextSize = 15, Position = UDim2.fromOffset(18, 230), Size = UDim2.new(1, -36, 0, 22) }, panel)
	local list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromOffset(16, 256)
	list.Size = UDim2.new(1, -32, 0, 210)
	list.ScrollBarThickness = 8
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = panel
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(292, 58)
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = list
	for order, foodId in FoodConfig.Order do
		local cell = Instance.new("Frame")
		cell.BackgroundColor3 = CARD
		cell.LayoutOrder = order
		cell.Parent = list
		corner(cell, 10)
		cells[foodId] = label({ Text = foodId, TextSize = 14, Position = UDim2.fromOffset(8, 4), Size = UDim2.new(1, -110, 1, -8), TextWrapped = true }, cell)
		button("+1", Color3.fromRGB(90, 150, 220), UDim2.fromOffset(44, 40), UDim2.new(1, -98, 0, 9), cell).Activated:Connect(function()
			request(FoodRemote, { Action = "Buy", Food = foodId, Amount = 1 })
		end)
		button("+10", Color3.fromRGB(70, 120, 200), UDim2.fromOffset(46, 40), UDim2.new(1, -50, 0, 9), cell).Activated:Connect(function()
			request(FoodRemote, { Action = "Buy", Food = foodId, Amount = 10 })
		end)
	end

	statusLabel = label({ Text = "Feed pens at their gem basket (R) or here. Collect gems at the basket (E).", TextSize = 14, TextWrapped = true, TextColor3 = Color3.fromRGB(220, 225, 240), Position = UDim2.new(0, 18, 1, -46), Size = UDim2.new(1, -36, 0, 40) }, panel)
end

function FoodController.Open()
	panel.Visible = true
	task.spawn(request, FoodRemote, { Action = "GetState" })
end

function FoodController.Close()
	panel.Visible = false
end

function FoodController.Toggle()
	if panel.Visible then
		FoodController.Close()
	else
		FoodController.Open()
	end
end

function FoodController.Start()
	build()
	task.spawn(function()
		while true do
			task.wait(4)
			if panel.Visible and not busy then
				request(FoodRemote, { Action = "GetState" })
			end
		end
	end)
end

return FoodController
