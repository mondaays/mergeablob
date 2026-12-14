-- BiomeController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > BiomeController
-- Biome entrances on this player's screen:
--   * Locked biomes show their natural barrier (Biomes > <Id> > Barrier) and
--     the gate blocks the way. Unlocked ones are open, for this player only.
--   * Pressing E at a locked gate opens the unlock screen: picture card,
--     name, description, blob families, landmark, cost, your cash and an
--     Unlock button. The server checks and takes the cash (UnlockBiome).
--   * When a biome is unlocked the barrier sinks away with a chime and a
--     burst of sparkles.
--   * The biome you are in is shown at the top of the screen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BiomeConfig = require(Shared:WaitForChild("BiomeConfig"))
local NumberFormat = require(Shared:WaitForChild("Modules"):WaitForChild("NumberFormat"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local UnlockRemote = Remotes:WaitForChild("UnlockBiome") :: RemoteFunction

local player = Players.LocalPlayer

local BiomeController = {}

local FONT = Enum.Font.FredokaOne
local WHITE = Color3.new(1, 1, 1)
local DARK = Color3.fromRGB(32, 30, 48)
local GREEN = Color3.fromRGB(90, 210, 110)
local RED = Color3.fromRGB(255, 110, 110)
local CHIME = "rbxasset://sounds/electronicpingshort.wav"

local LANDMARKS = {
	Fruit = "🍎 The Great Fruit Tree",
	Jungle = "🗿 Temple of the Ancients",
	Coral = "🏝️ Coral Lighthouse",
	Volcanic = "🔥 The Ember Forge",
	Frozen = "❄️ The Frost Spire",
	Candy = "🍭 Gingerbread Castle",
	Cosmic = "🔭 Star Observatory",
}

-- Original barrier part positions, so a barrier can be put back
local barrierHome: { [BasePart]: CFrame } = {}
local opened: { [string]: boolean } = {}

----------------------------------------------------------------------
-- Gates and barriers
----------------------------------------------------------------------

local function isUnlocked(id: string): boolean
	return id == BiomeConfig.Start or player:GetAttribute("Biome_" .. id) == true
end

local function chime()
	for i, speed in { 1, 1.26, 1.5 } do
		task.delay((i - 1) * 0.14, function()
			local s = Instance.new("Sound")
			s.SoundId = CHIME
			s.Volume = 0.6
			s.PlaybackSpeed = speed
			s.Parent = SoundService
			s:Play()
			s.Ended:Once(function()
				s:Destroy()
			end)
			task.delay(3, function()
				if s.Parent then
					s:Destroy()
				end
			end)
		end)
	end
end

local function sparkleBurst(gate: BasePart, colour: Color3)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(colour:Lerp(WHITE, 0.3), WHITE)
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0) })
	emitter.Lifetime = NumberRange.new(1, 1.8)
	emitter.Speed = NumberRange.new(10, 24)
	emitter.SpreadAngle = Vector2.new(70, 70)
	emitter.Acceleration = Vector3.new(0, -12, 0)
	emitter.Rate = 0
	emitter.Parent = gate
	emitter:Emit(80)
	task.delay(3, function()
		emitter:Destroy()
	end)
end

local function setBarrier(barrier: Instance?, open: boolean, animate: boolean)
	if not barrier then
		return
	end
	for _, p in barrier:GetDescendants() do
		if p:IsA("BasePart") then
			local home = barrierHome[p]
			if not home then
				home = p.CFrame
				barrierHome[p] = home
			end
			local base = p:GetAttribute("BaseTransparency")
			local shown = if type(base) == "number" then base else 0
			if open and animate then
				local info = TweenInfo.new(1.6 + math.random() * 0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				TweenService:Create(p, info, { CFrame = home * CFrame.new(0, -30, 0), Transparency = 1 }):Play()
			else
				p.CFrame = if open then home * CFrame.new(0, -30, 0) else home
				p.Transparency = if open then 1 else shown
			end
		end
	end
end

local function setGate(biome: BiomeConfig.Biome, model: Instance, animate: boolean)
	local gate = model:FindFirstChild("Gate")
	if not gate or not gate:IsA("BasePart") then
		return
	end
	local open = isUnlocked(biome.Id)
	local hasBarrier = model:FindFirstChild("Barrier") ~= nil
	gate.CanCollide = not open
	gate.Transparency = if open then 1 elseif hasBarrier then 0.85 else 0.35
	local prompt = gate:FindFirstChild("UnlockPrompt")
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = not open
	end
	local gui = gate:FindFirstChild("LockGui")
	local label = gui and gui:FindFirstChildWhichIsA("TextLabel")
	if label then
		label.Text = if open then "✅ " .. biome.Icon .. " " .. biome.Name else gate:GetAttribute("LockedText") or label.Text
		label.TextColor3 = if open then Color3.fromRGB(140, 255, 140) else Color3.fromRGB(255, 230, 120)
	end
	local doAnimate = animate and open and not opened[biome.Id]
	setBarrier(model:FindFirstChild("Barrier"), open, doAnimate)
	if doAnimate then
		chime()
		sparkleBurst(gate, biome.Accent)
	end
	opened[biome.Id] = open
end

----------------------------------------------------------------------
-- Unlock screen
----------------------------------------------------------------------

local screen: ScreenGui
local panel: Frame
local fields: { [string]: any } = {}
local showing: BiomeConfig.Biome? = nil

local function corner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function text(parent: Instance, name: string, pos: UDim2, size: UDim2, colour: Color3, wrapped: boolean?): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Font = FONT
	l.TextColor3 = colour
	l.TextScaled = not wrapped
	l.TextWrapped = true
	l.TextSize = 17
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = if wrapped then Enum.TextYAlignment.Top else Enum.TextYAlignment.Center
	l.Text = ""
	l.Parent = parent
	return l
end

local function close()
	showing = nil
	if screen then
		screen.Enabled = false
	end
end

local function refreshCash()
	local biome = showing
	if not biome then
		return
	end
	local cash = player:GetAttribute("Cash")
	cash = if type(cash) == "number" then cash else 0
	local enough = cash >= biome.Cost
	fields.Cash.Text = "Your cash: " .. NumberFormat.Money(cash)
	fields.Cash.TextColor3 = if enough then GREEN else RED
	fields.Button.BackgroundColor3 = if enough then GREEN else Color3.fromRGB(120, 120, 130)
	fields.Button.Text = if enough then "🔓 UNLOCK" else "Need " .. NumberFormat.Money(biome.Cost - cash) .. " more"
end

local function build()
	screen = Instance.new("ScreenGui")
	screen.Name = "BiomeUnlockGui"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 15
	screen.Enabled = false
	screen.Parent = player:WaitForChild("PlayerGui")

	panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(460, 330)
	panel.BackgroundColor3 = DARK
	panel.Parent = screen
	corner(panel, 18)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Parent = panel
	fields.Stroke = stroke
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function fit()
		local camera = workspace.CurrentCamera
		local size = if camera then camera.ViewportSize else Vector2.new(1000, 700)
		scale.Scale = math.clamp(math.min(size.X / 520, size.Y / 380), 0.55, 1.25)
	end
	fit()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end

	-- picture card: the biome's colours with its big icon
	local card = Instance.new("Frame")
	card.Name = "Preview"
	card.Position = UDim2.fromOffset(16, 16)
	card.Size = UDim2.fromOffset(150, 190)
	card.Parent = panel
	corner(card, 14)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Parent = card
	fields.Card, fields.Gradient = card, gradient
	local icon = text(card, "Icon", UDim2.fromScale(0.1, 0.12), UDim2.fromScale(0.8, 0.5), WHITE)
	icon.TextXAlignment = Enum.TextXAlignment.Center
	fields.Icon = icon
	local landmark = text(card, "Landmark", UDim2.fromScale(0.06, 0.68), UDim2.fromScale(0.88, 0.28), WHITE, true)
	landmark.TextXAlignment = Enum.TextXAlignment.Center
	landmark.TextSize = 14
	landmark.TextStrokeTransparency = 0.4
	fields.Landmark = landmark

	fields.Name = text(panel, "Title", UDim2.fromOffset(180, 16), UDim2.fromOffset(230, 34), WHITE)
	fields.Description = text(panel, "Description", UDim2.fromOffset(180, 56), UDim2.fromOffset(264, 76), Color3.fromRGB(220, 220, 235), true)
	fields.Families = text(panel, "Families", UDim2.fromOffset(180, 136), UDim2.fromOffset(264, 56), Color3.fromRGB(255, 225, 150), true)
	fields.Families.TextSize = 15
	fields.Cost = text(panel, "Cost", UDim2.fromOffset(16, 218), UDim2.fromOffset(210, 30), Color3.fromRGB(255, 220, 90))
	fields.Cash = text(panel, "Cash", UDim2.fromOffset(240, 218), UDim2.fromOffset(204, 30), GREEN)
	fields.Cash.TextXAlignment = Enum.TextXAlignment.Right
	fields.Message = text(panel, "Message", UDim2.fromOffset(16, 296), UDim2.fromOffset(428, 24), RED)
	fields.Message.TextXAlignment = Enum.TextXAlignment.Center

	local button = Instance.new("TextButton")
	button.Name = "Unlock"
	button.Position = UDim2.fromOffset(16, 254)
	button.Size = UDim2.fromOffset(428, 44)
	button.Font = FONT
	button.TextScaled = true
	button.TextColor3 = WHITE
	button.AutoButtonColor = true
	button.Parent = panel
	corner(button, 12)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = button
	fields.Button = button

	local x = Instance.new("TextButton")
	x.Name = "Close"
	x.AnchorPoint = Vector2.new(1, 0)
	x.Position = UDim2.new(1, -10, 0, 10)
	x.Size = UDim2.fromOffset(40, 40)
	x.BackgroundColor3 = Color3.fromRGB(230, 80, 90)
	x.Font = FONT
	x.Text = "X"
	x.TextScaled = true
	x.TextColor3 = WHITE
	x.Parent = panel
	corner(x, 20)
	x.Activated:Connect(close)

	local busy = false
	button.Activated:Connect(function()
		local biome = showing
		if not biome or busy then
			return
		end
		busy = true
		fields.Message.Text = ""
		local ok, result = pcall(function()
			return UnlockRemote:InvokeServer(biome.Id)
		end)
		busy = false
		if ok and type(result) == "table" and result.Ok then
			close()
		else
			fields.Message.Text = if ok and type(result) == "table" and result.Reason then result.Reason else "Try again in a moment."
		end
	end)
	player:GetAttributeChangedSignal("Cash"):Connect(refreshCash)
end

function BiomeController.OpenUnlock(biomeId: string)
	local biome = BiomeConfig.Get(biomeId)
	if not biome or isUnlocked(biome.Id) then
		return
	end
	if not screen then
		build()
	end
	showing = biome
	fields.Stroke.Color = biome.Accent
	fields.Card.BackgroundColor3 = WHITE
	fields.Gradient.Color = ColorSequence.new(biome.Accent:Lerp(WHITE, 0.25), biome.Ground:Lerp(DARK, 0.2))
	fields.Icon.Text = biome.Icon
	fields.Landmark.Text = LANDMARKS[biome.Id] or ""
	fields.Name.Text = biome.Icon .. " " .. biome.Name
	fields.Name.TextColor3 = biome.Accent:Lerp(WHITE, 0.35)
	fields.Description.Text = biome.Description or ""
	fields.Families.Text = "Blob families: " .. (biome.Families or "?") .. " and more"
	fields.Cost.Text = "Cost: " .. NumberFormat.Money(biome.Cost)
	fields.Message.Text = ""
	refreshCash()
	screen.Enabled = true
	panel.Size = UDim2.fromOffset(420, 300)
	TweenService:Create(panel, TweenInfo.new(0.18, Enum.EasingStyle.Back), { Size = UDim2.fromOffset(460, 330) }):Play()
end

----------------------------------------------------------------------
-- Wiring
----------------------------------------------------------------------

local function watchGates()
	local biomes = workspace:WaitForChild("Map"):WaitForChild("Biomes", 30)
	if not biomes then
		return
	end
	for _, biome in BiomeConfig.List do
		if biome.Id ~= BiomeConfig.Start then
			task.spawn(function()
				local model = biomes:WaitForChild(biome.Id, 20)
				local gate = model and model:WaitForChild("Gate", 20)
				if not (model and gate and gate:IsA("BasePart")) then
					return
				end
				local function hook(child: Instance)
					if child:IsA("ProximityPrompt") and child.Name == "UnlockPrompt" then
						child.Triggered:Connect(function()
							BiomeController.OpenUnlock(biome.Id)
						end)
					end
					setGate(biome, model, false)
				end
				gate.ChildAdded:Connect(hook)
				for _, child in gate:GetChildren() do
					hook(child)
				end
				model.ChildAdded:Connect(function(child)
					if child.Name == "Barrier" then
						setGate(biome, model, false)
					end
				end)
				-- animate only a real unlock (false -> true), not the first sync on join
				local previous = player:GetAttribute("Biome_" .. biome.Id)
				player:GetAttributeChangedSignal("Biome_" .. biome.Id):Connect(function()
					local now = player:GetAttribute("Biome_" .. biome.Id)
					setGate(biome, model, previous == false and now == true)
					previous = now
					if showing and showing.Id == biome.Id and isUnlocked(biome.Id) then
						close()
					end
				end)
				setGate(biome, model, false)
			end)
		end
	end
end

local function makeBiomeLabel()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BiomeGui"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local label = Instance.new("TextLabel")
	label.Name = "BiomeLabel"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, 6)
	label.Size = UDim2.fromOffset(260, 30)
	label.BackgroundColor3 = Color3.fromRGB(30, 30, 45)
	label.BackgroundTransparency = 0.35
	label.Font = FONT
	label.TextScaled = true
	label.TextColor3 = WHITE
	label.Text = ""
	label.Visible = false
	label.Parent = gui
	corner(label, 15)
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingBottom = UDim.new(0, 4)
	padding.Parent = label

	local function refresh()
		local id = player:GetAttribute("CurrentBiome")
		local biome = if type(id) == "string" then BiomeConfig.Get(id) else nil
		label.Visible = biome ~= nil
		if biome then
			label.Text = "📍 " .. biome.Icon .. " " .. biome.Name
			label.TextColor3 = biome.Accent:Lerp(WHITE, 0.4)
		end
	end
	player:GetAttributeChangedSignal("CurrentBiome"):Connect(refresh)
	refresh()
end

function BiomeController.Start()
	task.spawn(watchGates)
	task.spawn(makeBiomeLabel)
end

return BiomeController
