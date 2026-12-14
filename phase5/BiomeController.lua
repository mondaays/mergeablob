-- BiomeController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > BiomeController
-- Opens the gates of the biomes this player has unlocked (only on this
-- player's screen, so other players still see them closed) and shows which
-- biome the player is in at the top of the screen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BiomeConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BiomeConfig"))

local player = Players.LocalPlayer

local BiomeController = {}

local function setGate(biome: BiomeConfig.Biome, gate: BasePart)
	local open = player:GetAttribute("Biome_" .. biome.Id) == true
	gate.CanCollide = not open
	gate.Transparency = if open then 0.9 else 0.35
	local prompt = gate:FindFirstChild("UnlockPrompt")
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = not open
	end
	local gui = gate:FindFirstChild("LockGui")
	local label = gui and gui:FindFirstChildWhichIsA("TextLabel")
	if label then
		label.Text = if open then "✅ " .. biome.Name else gate:GetAttribute("LockedText") or label.Text
		label.TextColor3 = if open then Color3.fromRGB(140, 255, 140) else Color3.fromRGB(255, 230, 120)
	end
end

local function watchGates()
	local biomes = workspace:WaitForChild("Map"):WaitForChild("Biomes", 30)
	if not biomes then
		return
	end
	for _, biome in BiomeConfig.List do
		local model = biomes:WaitForChild(biome.Id, 10)
		local gate = model and model:WaitForChild("Gate", 10)
		if gate and gate:IsA("BasePart") then
			-- The prompt is added by the server; refresh once it arrives
			gate.ChildAdded:Connect(function()
				setGate(biome, gate)
			end)
			player:GetAttributeChangedSignal("Biome_" .. biome.Id):Connect(function()
				setGate(biome, gate)
			end)
			setGate(biome, gate)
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
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = ""
	label.Visible = false
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = label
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
			label.TextColor3 = biome.Accent:Lerp(Color3.new(1, 1, 1), 0.4)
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
