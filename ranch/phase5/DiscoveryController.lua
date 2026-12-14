-- DiscoveryController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > DiscoveryController
-- Ranch Phase 5: the NEW DISCOVERY animation. The server (DiscoveryService)
-- fires Remotes > Discovery for every new hybrid and every new Epic or rarer
-- wild species. Shows a burst of rays and a card that pops in, then fades.
-- Tap anywhere to skip. Several discoveries in a row play one after another.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local DiscoveryRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Discovery") :: RemoteEvent

local DiscoveryController = {}

local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local DARK = Color3.fromRGB(25, 25, 35)
local HOLD_TIME = 2.6
local RAY_COUNT = 12

local queue: { any } = {}
local playing = false

local function stroke(parent: Instance, thickness: number, color: Color3?)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = color or DARK
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = parent
end

local function label(parent: Instance, name: string, y: number, height: number, size: number, color: Color3, value: string): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromOffset(0, y)
	l.Size = UDim2.new(1, 0, 0, height)
	l.Font = FONT
	l.TextSize = size
	l.TextColor3 = color
	l.Text = value
	l.TextWrapped = true
	stroke(l, 2)
	l.Parent = parent
	return l
end

local function play(info: any)
	local rarity = BlobConfig.Rarities[info.Rarity]
	local color = if rarity then rarity.Color else Color3.new(1, 1, 1)

	local gui = Instance.new("ScreenGui")
	gui.Name = "DiscoveryFX"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 50

	local dim = Instance.new("TextButton") -- a button so a tap can skip
	dim.Name = "Dim"
	dim.Text = ""
	dim.AutoButtonColor = false
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 1
	dim.Size = UDim2.fromScale(1, 1)
	dim.Parent = gui

	-- Rays spinning behind the card
	local rays = Instance.new("Frame")
	rays.Name = "Rays"
	rays.AnchorPoint = Vector2.new(0.5, 0.5)
	rays.Position = UDim2.fromScale(0.5, 0.5)
	rays.Size = UDim2.fromOffset(0, 0)
	rays.BackgroundTransparency = 1
	rays.Parent = gui
	for i = 1, RAY_COUNT do
		local ray = Instance.new("Frame")
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Size = UDim2.fromOffset(26, 900)
		ray.Rotation = (i - 1) * (180 / RAY_COUNT)
		ray.BackgroundColor3 = color
		ray.BackgroundTransparency = 1
		ray.BorderSizePixel = 0
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = 90
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		gradient.Parent = ray
		ray.Parent = rays
	end

	-- The card
	local card = Instance.new("Frame")
	card.Name = "Card"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(420, 270)
	card.BackgroundColor3 = Color3.fromRGB(40, 30, 70)
	card.BackgroundTransparency = 0.08
	local cornerUi = Instance.new("UICorner")
	cornerUi.CornerRadius = UDim.new(0, 22)
	cornerUi.Parent = card
	stroke(card, 4, color)
	local scale = Instance.new("UIScale")
	scale.Scale = 0
	scale.Parent = card
	card.Parent = gui

	label(card, "Header", 12, 34, 30, Color3.fromRGB(255, 225, 90), "✨ NEW DISCOVERY! ✨")
	label(card, "Emoji", 50, 84, 72, Color3.new(1, 1, 1), tostring(info.Emoji or "❓"))
	label(card, "Name", 138, 34, 28, color, tostring(info.Name or "???"))
	label(card, "Rarity", 176, 26, 20, color, string.format("%s  ·  Generation %d", tostring(info.Rarity), tonumber(info.Generation) or 1))
	label(card, "Index", 212, 24, 17, Color3.fromRGB(210, 200, 240), string.format("Blob Index %d / %d", tonumber(info.Count) or 0, tonumber(info.Total) or 0))

	gui.Parent = player:WaitForChild("PlayerGui")

	-- Pop in
	TweenService:Create(dim, TweenInfo.new(0.3), { BackgroundTransparency = 0.45 }):Play()
	TweenService:Create(scale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	for _, ray in rays:GetChildren() do
		TweenService:Create(ray, TweenInfo.new(0.5), { BackgroundTransparency = 0.35 }):Play()
	end
	local spin = RunService.RenderStepped:Connect(function(dt)
		rays.Rotation = (rays.Rotation + dt * 25) % 360
	end)

	local skipped = false
	local tapConnection = dim.Activated:Connect(function()
		skipped = true
	end)
	local started = os.clock()
	while not skipped and os.clock() - started < HOLD_TIME do
		task.wait(0.05)
	end
	tapConnection:Disconnect()

	-- Fade out
	local out = TweenInfo.new(0.35)
	TweenService:Create(dim, out, { BackgroundTransparency = 1 }):Play()
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play()
	for _, ray in rays:GetChildren() do
		TweenService:Create(ray, out, { BackgroundTransparency = 1 }):Play()
	end
	task.wait(0.4)
	spin:Disconnect()
	gui:Destroy()
end

local function pump()
	if playing then
		return
	end
	playing = true
	while #queue > 0 do
		local info = table.remove(queue, 1)
		local ok, problem = pcall(play, info)
		if not ok then
			warn("[DiscoveryController] " .. tostring(problem))
		end
	end
	playing = false
end

-- For testing from the command bar: DiscoveryController.Show({ Name = ..., ... })
function DiscoveryController.Show(info: any)
	if type(info) ~= "table" then
		return
	end
	if #queue < 5 then
		table.insert(queue, info)
	end
	task.spawn(pump)
end

function DiscoveryController.Start()
	DiscoveryRemote.OnClientEvent:Connect(DiscoveryController.Show)
end

return DiscoveryController
