-- WorkshopController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > WorkshopController
-- Ranch Phase 9: the 🔨 Workshop panel. Craft machines that run your ranch
-- (Auto Feeder, Gem Collector, Gem Silo, Auto Seller) and gear, paying cash
-- plus the biome resources you have collected. Opened from the 🔨 button
-- or the Workshop building on an Expert ranch (prompt WorkshopPrompt).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorkshopConfig = require(Shared:WaitForChild("WorkshopConfig"))
local EcosystemConfig = require(Shared:WaitForChild("EcosystemConfig"))
local WorkshopRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("WorkshopAction") :: RemoteFunction

local WorkshopController = {}

local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local DARK = Color3.fromRGB(25, 25, 35)
local GREEN = Color3.fromRGB(70, 190, 100)
local GREY = Color3.fromRGB(95, 90, 115)

local ui: { [string]: any } = {}
local busy = false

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

local function label(parent: Instance, textValue: string, pos: UDim2, size: UDim2, textSize: number, color: Color3, align: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Font = FONT
	l.TextSize = textSize
	l.TextColor3 = color
	l.Text = textValue
	l.TextXAlignment = align or Enum.TextXAlignment.Center
	l.TextTruncate = Enum.TextTruncate.AtEnd
	stroke(l, 1.5)
	l.Parent = parent
	return l
end

local function button(parent: Instance, textValue: string, pos: UDim2, size: UDim2, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Position = pos
	b.Size = size
	b.BackgroundColor3 = color
	b.Font = FONT
	b.TextSize = 16
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = textValue
	corner(b, 10)
	stroke(b, 2)
	b.Parent = parent
	return b
end

local function clearList()
	for _, child in ui.List:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function row(height: number, order: number): Frame
	local f = Instance.new("Frame")
	f.Size = UDim2.new(1, -10, 0, height)
	f.BackgroundColor3 = Color3.fromRGB(70, 58, 50)
	f.BackgroundTransparency = 0.2
	f.LayoutOrder = order
	corner(f, 10)
	f.Parent = ui.List
	return f
end

local function header(textValue: string, order: number)
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.new(1, -10, 0, 30)
	f.LayoutOrder = order
	f.Parent = ui.List
	label(f, textValue, UDim2.fromOffset(4, 0), UDim2.new(1, -8, 1, 0), 20, Color3.fromRGB(255, 210, 140), Enum.TextXAlignment.Left)
end

local render: (any) -> ()

local function send(request: any)
	if busy then
		return
	end
	busy = true
	local ok, result = pcall(function()
		return WorkshopRemote:InvokeServer(request)
	end)
	busy = false
	if ok and type(result) == "table" and result.Ok then
		render(result)
	end
end

local function statText(machine: any, level: number): string
	local function fmt(v: number?): string
		return if v then tostring(v) .. machine.Unit else "-"
	end
	local current = WorkshopConfig.Value(machine.Id, level)
	local nextValue = WorkshopConfig.Value(machine.Id, level + 1)
	local word = if machine.Stat == "Interval" then "every " else ""
	if level == 0 then
		return "Lv 1: " .. word .. fmt(WorkshopConfig.Value(machine.Id, 1))
	elseif level >= #machine.Values then
		return "Lv " .. level .. " (max): " .. word .. fmt(current)
	end
	return string.format("Lv %d: %s%s  →  Lv %d: %s%s", level, word, fmt(current), level + 1, word, fmt(nextValue))
end

render = function(state: any)
	clearList()
	-- resources strip
	local parts = {}
	for _, id in EcosystemConfig.ResourceOrder do
		local r = EcosystemConfig.Resources[id]
		table.insert(parts, r.Emoji .. " " .. tostring(state.Resources[id] or 0))
	end
	ui.Resources.Text = table.concat(parts, "   ")

	header("🤖 Machines (run your ranch while you play)", 1)
	for i, info in state.Machines do
		local machine = WorkshopConfig.GetMachine(info.Id)
		local f = row(78, 1 + i)
		f.Name = info.Id
		label(f, machine.Emoji .. " " .. machine.Name .. (if info.Level > 0 then "  (Lv " .. info.Level .. ")" else ""), UDim2.fromOffset(10, 4), UDim2.new(1, -170, 0, 24), 19, Color3.new(1, 1, 1), Enum.TextXAlignment.Left)
		label(f, machine.Description, UDim2.fromOffset(10, 27), UDim2.new(1, -170, 0, 18), 14, Color3.fromRGB(220, 210, 200), Enum.TextXAlignment.Left)
		label(f, statText(machine, info.Level) .. (if info.Cost then "   •   " .. info.Cost else ""), UDim2.fromOffset(10, 50), UDim2.new(1, -170, 0, 20), 14, Color3.fromRGB(255, 230, 140), Enum.TextXAlignment.Left)
		if info.Cost then
			local craft = button(f, if info.Level == 0 then "Craft" else "Upgrade", UDim2.new(1, -150, 0, 18), UDim2.fromOffset(140, 40), if info.CanCraft then GREEN else GREY)
			craft.Name = "Craft"
			craft.Activated:Connect(function()
				send({ Action = "Craft", Id = info.Id })
			end)
		else
			label(f, "✅ MAX", UDim2.new(1, -150, 0, 18), UDim2.fromOffset(140, 40), 18, Color3.fromRGB(140, 255, 160))
		end
		if info.Id == "auto_seller" and info.Level > 0 then
			local toggle = button(f, if state.AutoSell then "ON" else "OFF", UDim2.new(1, -220, 0, 18), UDim2.fromOffset(60, 40), if state.AutoSell then GREEN else Color3.fromRGB(200, 80, 80))
			toggle.Name = "Toggle"
			toggle.Activated:Connect(function()
				send({ Action = "ToggleSeller" })
			end)
		end
	end

	header("🎒 Gear (always on once crafted)", 20)
	for i, info in state.Gear do
		local gear = WorkshopConfig.GetGear(info.Id)
		local f = row(60, 20 + i)
		f.Name = info.Id
		label(f, gear.Emoji .. " " .. gear.Name, UDim2.fromOffset(10, 4), UDim2.new(1, -170, 0, 24), 19, Color3.new(1, 1, 1), Enum.TextXAlignment.Left)
		label(f, gear.Description .. (if info.Owned then "" else "   •   " .. info.Cost), UDim2.fromOffset(10, 32), UDim2.new(1, -170, 0, 20), 14, Color3.fromRGB(255, 230, 140), Enum.TextXAlignment.Left)
		if info.Owned then
			label(f, "✅ Owned", UDim2.new(1, -150, 0, 10), UDim2.fromOffset(140, 40), 18, Color3.fromRGB(140, 255, 160))
		else
			local craft = button(f, "Craft", UDim2.new(1, -150, 0, 10), UDim2.fromOffset(140, 40), if info.CanCraft then GREEN else GREY)
			craft.Name = "Craft"
			craft.Activated:Connect(function()
				send({ Action = "Craft", Id = info.Id })
			end)
		end
	end
end

local function refresh()
	send({ Action = "GetState" })
end

function WorkshopController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Workshop"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	local open = button(gui, "🔨", UDim2.new(0, 80, 1, -288), UDim2.fromOffset(60, 60), Color3.fromRGB(190, 120, 60))
	open.Name = "WorkshopButton"
	open.TextSize = 30

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.47)
	panel.Size = UDim2.fromOffset(720, 520)
	panel.BackgroundColor3 = Color3.fromRGB(55, 40, 32)
	panel.BackgroundTransparency = 0.05
	panel.Visible = false
	corner(panel, 18)
	stroke(panel, 3)
	panel.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function rescale()
		local camera = workspace.CurrentCamera
		local size = if camera then camera.ViewportSize else Vector2.new(1000, 800)
		scale.Scale = math.clamp(math.min((size.X - 20) / 720, (size.Y - 40) / 520), 0.5, 1)
	end
	rescale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end

	label(panel, "🔨 WORKSHOP", UDim2.fromOffset(16, 8), UDim2.new(0.5, 0, 0, 34), 26, Color3.fromRGB(255, 200, 130), Enum.TextXAlignment.Left)
	local close = button(panel, "X", UDim2.new(1, -50, 0, 8), UDim2.fromOffset(38, 34), Color3.fromRGB(220, 80, 80))
	close.TextSize = 20
	ui.Resources = label(panel, "", UDim2.fromOffset(16, 46), UDim2.new(1, -32, 0, 26), 17, Color3.new(1, 1, 1), Enum.TextXAlignment.Left)

	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(12, 80)
	list.Size = UDim2.new(1, -20, 1, -90)
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollBarThickness = 6
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = list
	ui.List = list

	open.Activated:Connect(function()
		panel.Visible = not panel.Visible
		if panel.Visible then
			refresh()
		end
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
	-- keep the panel current while open (resources and cash change)
	player:GetAttributeChangedSignal("Resources"):Connect(function()
		if panel.Visible then
			refresh()
		end
	end)
	-- the Workshop building on an Expert ranch opens the panel too
	game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt)
		if prompt.Name == "WorkshopPrompt" then
			WorkshopController.Open()
		end
	end)
end

function WorkshopController.Open()
	local panel = player.PlayerGui:FindFirstChild("Workshop") and player.PlayerGui.Workshop:FindFirstChild("Panel")
	if panel then
		panel.Visible = true
		refresh()
	end
end

return WorkshopController
