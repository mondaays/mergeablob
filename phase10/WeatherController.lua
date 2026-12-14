-- WeatherController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > WeatherController
-- Shows the weather event banner (icon, name, description, mm:ss countdown)
-- under the biome label, and adds simple visuals: Lighting tints for every
-- event, rain near the camera for Rainstorm, falling neon meteors for Meteor
-- Shower and a red screen tint for Blood Moon. Everything is restored when
-- the event ends. Reads the workspace attributes Weather and WeatherEndsAt.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local WeatherConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WeatherConfig"))

local player = Players.LocalPlayer

local WeatherController = {}

local FADE = TweenInfo.new(2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

local banner: Frame
local titleLabel: TextLabel
local timerLabel: TextLabel
local original: { [string]: any }? = nil -- Lighting values saved before the first event
local tint: ColorCorrectionEffect? = nil
local effectFolder: Folder? = nil
local effectConn: RBXScriptConnection? = nil
local meteorToken = 0
local active: WeatherConfig.Event? = nil

local function makeBanner()
	local gui = Instance.new("ScreenGui")
	gui.Name = "WeatherGui"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Sits under the biome label (y = 6, 30 px tall)
	banner = Instance.new("Frame")
	banner.Name = "WeatherBanner"
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.new(0.5, 0, 0, 42)
	banner.Size = UDim2.fromOffset(520, 30)
	banner.BackgroundColor3 = Color3.fromRGB(30, 30, 45)
	banner.BackgroundTransparency = 0.25
	banner.Visible = false
	banner.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = banner
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Stroke"
	stroke.Thickness = 2
	stroke.Parent = banner

	titleLabel = Instance.new("TextLabel")
	titleLabel.BackgroundTransparency = 1
	titleLabel.Position = UDim2.fromOffset(14, 3)
	titleLabel.Size = UDim2.new(1, -90, 1, -6)
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.TextScaled = true
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextColor3 = Color3.new(1, 1, 1)
	titleLabel.Text = ""
	titleLabel.Parent = banner

	timerLabel = Instance.new("TextLabel")
	timerLabel.BackgroundTransparency = 1
	timerLabel.AnchorPoint = Vector2.new(1, 0)
	timerLabel.Position = UDim2.new(1, -14, 0, 3)
	timerLabel.Size = UDim2.new(0, 64, 1, -6)
	timerLabel.Font = Enum.Font.FredokaOne
	timerLabel.TextScaled = true
	timerLabel.TextXAlignment = Enum.TextXAlignment.Right
	timerLabel.TextColor3 = Color3.new(1, 1, 1)
	timerLabel.Text = "00:00"
	timerLabel.Parent = banner
end

local function saveLighting()
	if not original then
		original = {
			Ambient = Lighting.Ambient,
			OutdoorAmbient = Lighting.OutdoorAmbient,
			Brightness = Lighting.Brightness,
			ClockTime = Lighting.ClockTime,
		}
	end
end

local function stopEffects()
	meteorToken += 1
	if effectConn then
		effectConn:Disconnect()
		effectConn = nil
	end
	if effectFolder then
		effectFolder:Destroy()
		effectFolder = nil
	end
	if tint then
		local old = tint
		tint = nil
		local tween = TweenService:Create(old, FADE, { TintColor = Color3.new(1, 1, 1), Saturation = 0 })
		tween.Completed:Connect(function()
			old:Destroy()
		end)
		tween:Play()
	end
end

local function startRain()
	local folder = effectFolder :: Folder
	local part = Instance.new("Part")
	part.Name = "RainEmitter"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(80, 1, 80)
	part.Parent = folder
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Color3.fromRGB(150, 190, 255))
	emitter.Rate = 300
	emitter.Lifetime = NumberRange.new(1.2, 1.5)
	emitter.Speed = NumberRange.new(70, 90)
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.SpreadAngle = Vector2.new(3, 3)
	emitter.Transparency = NumberSequence.new(0.35)
	emitter.Size = NumberSequence.new(0.25)
	emitter.Parent = part
	effectConn = RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if camera then
			part.Position = camera.CFrame.Position + Vector3.new(0, 40, 0)
		end
	end)
end

local function startMeteors()
	meteorToken += 1
	local mine = meteorToken
	local folder = effectFolder :: Folder
	task.spawn(function()
		local rng = Random.new()
		while meteorToken == mine do
			local camera = workspace.CurrentCamera
			if camera then
				local center = camera.CFrame.Position
				local start = center + Vector3.new(rng:NextNumber(-120, 120), rng:NextNumber(110, 150), rng:NextNumber(-120, 120))
				local goal = Vector3.new(start.X + rng:NextNumber(-40, 40), center.Y - 5, start.Z + rng:NextNumber(-40, 40))
				local meteor = Instance.new("Part")
				meteor.Name = "Meteor"
				meteor.Shape = Enum.PartType.Ball
				meteor.Size = Vector3.one * rng:NextNumber(2, 4)
				meteor.Material = Enum.Material.Neon
				meteor.Color = Color3.fromRGB(255, 160 + rng:NextInteger(0, 60), 80)
				meteor.Anchored = true
				meteor.CanCollide = false
				meteor.CanQuery = false
				meteor.CanTouch = false
				meteor.CastShadow = false
				meteor.Position = start
				meteor.Parent = folder
				local trail = Instance.new("ParticleEmitter")
				trail.Color = ColorSequence.new(Color3.fromRGB(255, 200, 120), Color3.fromRGB(255, 80, 40))
				trail.Rate = 40
				trail.Lifetime = NumberRange.new(0.5, 0.8)
				trail.Speed = NumberRange.new(0, 2)
				trail.LightEmission = 1
				trail.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 0) })
				trail.Parent = meteor
				local tween = TweenService:Create(meteor, TweenInfo.new(rng:NextNumber(1.6, 2.4), Enum.EasingStyle.Linear), { Position = goal })
				tween.Completed:Connect(function()
					meteor:Destroy()
				end)
				tween:Play()
			end
			task.wait(rng:NextNumber(0.4, 1.0))
		end
	end)
end

local function startEffects(event: WeatherConfig.Event)
	stopEffects()
	effectFolder = Instance.new("Folder")
	effectFolder.Name = "WeatherEffects"
	effectFolder.Parent = workspace
	if event.Id == "Rainstorm" then
		startRain()
	elseif event.Id == "MeteorShower" then
		startMeteors()
	elseif event.Id == "BloodMoon" then
		tint = Instance.new("ColorCorrectionEffect")
		tint.Name = "WeatherTint"
		tint.Parent = Lighting
		TweenService:Create(tint, FADE, { TintColor = Color3.fromRGB(255, 150, 150), Saturation = 0.1 }):Play()
	end
end

local function applyLighting(event: WeatherConfig.Event?)
	saveLighting()
	local target = original :: { [string]: any }
	local goal = {}
	for _, key in { "Ambient", "OutdoorAmbient", "Brightness", "ClockTime" } do
		local value = if event then event.Lighting[key] else nil
		goal[key] = if value ~= nil then value else target[key]
	end
	TweenService:Create(Lighting, FADE, goal):Play()
end

local function refresh()
	local event = WeatherConfig.Get(workspace:GetAttribute("Weather"))
	active = event
	banner.Visible = event ~= nil
	applyLighting(event)
	if event then
		titleLabel.Text = string.format("%s %s: %s", event.Icon, event.Name, event.Description)
		titleLabel.TextColor3 = event.Color:Lerp(Color3.new(1, 1, 1), 0.35)
		;(banner:FindFirstChild("Stroke") :: UIStroke).Color = event.Color
		startEffects(event)
	else
		stopEffects()
	end
end

function WeatherController.Start()
	makeBanner()
	workspace:GetAttributeChangedSignal("Weather"):Connect(refresh)
	refresh()
	task.spawn(function()
		while true do
			if active then
				local endsAt = workspace:GetAttribute("WeatherEndsAt")
				local left = if type(endsAt) == "number" then math.max(0, math.ceil(endsAt - workspace:GetServerTimeNow())) else 0
				timerLabel.Text = string.format("%02d:%02d", left // 60, left % 60)
			end
			task.wait(0.25)
		end
	end)
end

return WeatherController
