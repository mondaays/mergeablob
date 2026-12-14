-- HudController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > HudController
-- A simple on-screen panel: cash, income per second, backpack, discoveries,
-- title, an UPGRADES button and a NURSERY button. Phase 12 replaces it with the full main UI.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local NumberFormat = require(Modules:WaitForChild("NumberFormat"))
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))

local UpgradeController = require(script.Parent:WaitForChild("UpgradeController"))
local NurseryController = require(script.Parent:WaitForChild("NurseryController"))

local HudController = {}

local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local DARK = Color3.fromRGB(25, 25, 35)

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number, color: Color3?)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = color or DARK
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = parent
end

local function label(parent: Instance, name: string, y: number, h: number, size: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position = UDim2.new(0, 14, 0, y)
	l.Size = UDim2.new(1, -28, 0, h)
	l.Font = FONT
	l.TextSize = size
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextColor3 = color
	stroke(l, 2)
	l.Parent = parent
	return l
end

function HudController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")

	local panel = Instance.new("Frame")
	panel.Name = "Stats"
	panel.AnchorPoint = Vector2.new(0, 0.5)
	panel.Position = UDim2.new(0, 12, 0.42, 0)
	panel.Size = UDim2.fromOffset(230, 248)
	panel.BackgroundColor3 = Color3.fromRGB(40, 40, 60)
	panel.BackgroundTransparency = 0.25
	corner(panel, 16)
	stroke(panel, 3)
	panel.Parent = gui

	-- Smaller on small screens (phones)
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function rescale()
		local camera = workspace.CurrentCamera
		local shortest = if camera then math.min(camera.ViewportSize.X, camera.ViewportSize.Y) else 800
		scale.Scale = math.clamp(shortest / 700, 0.65, 1)
	end
	rescale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end

	local cash = label(panel, "Cash", 10, 34, 30, Color3.fromRGB(120, 255, 120))
	local income = label(panel, "Income", 44, 22, 18, Color3.fromRGB(200, 255, 200))
	local backpack = label(panel, "Backpack", 70, 22, 17, Color3.fromRGB(180, 220, 255))
	local discoveries = label(panel, "Discoveries", 92, 22, 17, Color3.fromRGB(255, 230, 140))
	local title = label(panel, "Title", 114, 22, 17, Color3.fromRGB(255, 200, 255))

	local buy = Instance.new("TextButton")
	buy.Name = "Upgrades"
	buy.Position = UDim2.new(0, 12, 0, 144)
	buy.Size = UDim2.new(1, -24, 0, 44)
	buy.BackgroundColor3 = Color3.fromRGB(240, 170, 40)
	buy.Font = FONT
	buy.TextSize = 22
	buy.TextColor3 = Color3.new(1, 1, 1)
	buy.Text = "⬆️ UPGRADES"
	buy.AutoButtonColor = true
	corner(buy, 12)
	stroke(buy, 2)
	buy.Parent = panel
	buy.Activated:Connect(UpgradeController.Toggle)

	local nursery = Instance.new("TextButton")
	nursery.Name = "Nursery"
	nursery.Position = UDim2.new(0, 12, 0, 194)
	nursery.Size = UDim2.new(1, -24, 0, 44)
	nursery.BackgroundColor3 = Color3.fromRGB(110, 200, 150)
	nursery.Font = FONT
	nursery.TextSize = 22
	nursery.TextColor3 = Color3.new(1, 1, 1)
	nursery.Text = "🥚 NURSERY"
	nursery.AutoButtonColor = true
	corner(nursery, 12)
	stroke(nursery, 2)
	nursery.Parent = panel
	nursery.Activated:Connect(NurseryController.Toggle)

	local totalSpecies = RecipeBook.CountSpecies()
	local function refresh()
		local c = player:GetAttribute("Cash")
		local i = player:GetAttribute("IncomePerSecond")
		cash.Text = "💰 " .. NumberFormat.Money(if type(c) == "number" then c else 0)
		income.Text = "+" .. NumberFormat.Money(if type(i) == "number" then i else 0) .. " / sec"
		local carried = player:GetAttribute("BackpackCount")
		local capacity = player:GetAttribute("BackpackCapacity")
		backpack.Text = string.format("🌀 Tank %d / %d", if type(carried) == "number" then carried else 0, if type(capacity) == "number" then capacity else 3)
		local d = player:GetAttribute("Discoveries")
		discoveries.Text = string.format("📖 %d / %d species", if type(d) == "number" then d else 0, totalSpecies)
		local t = player:GetAttribute("DiscoveryTitle")
		title.Text = "🏅 " .. (if type(t) == "string" then t else "Blob Beginner")
	end
	refresh()
	for _, name in { "Cash", "IncomePerSecond", "Discoveries", "DiscoveryTitle", "BackpackCount", "BackpackCapacity" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
end

return HudController
