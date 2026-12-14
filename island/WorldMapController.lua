--[[
	WorldMapController
	Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > WorldMapController
	Full-screen world map (toggle with M or the round map button). Draws the island from
	merged Frame runs, a fog-of-war layer driven by the server's MapDiscovery events, path dots,
	biome labels, player markers, and fast travel (biome confirm dialog plus a Home button).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))
local BiomeConfig = require(Shared:WaitForChild("BiomeConfig"))
local NumberFormat = require(Shared:WaitForChild("Modules"):WaitForChild("NumberFormat"))

local WorldMapController = {}

local GRID = 64
local WORLD_HALF = 1200
local CELL = (WORLD_HALF * 2) / GRID
local FONT = Enum.Font.FredokaOne
local OCEAN = Color3.fromRGB(46, 150, 172)
local MEADOW_GREEN = Color3.fromRGB(116, 196, 92)
local FOG_COLOUR = Color3.fromRGB(12, 24, 36)
local FOG_THROTTLE = 0.5

local player = Players.LocalPlayer
local discovered: { [number]: boolean } = {}
local fogDirty = true
local lastFog = 0
local isOpen = false
local pending: string? = nil

local gui: ScreenGui
local root: Frame
local panel: Frame
local fogLayer: Frame
local dotsLayer: Frame
local selfDot: Frame
local selfArrow: TextLabel
local statusLabel: TextLabel
local confirm: Frame
local confirmTitle: TextLabel
local uiScale: UIScale
local content: Frame
local labels: { [string]: TextButton } = {}
local otherDots: { [Player]: Frame } = {}

local function corner(parent: Instance, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 12)
	c.Parent = parent
end

local function make(class: string, props: { [string]: any }, parent: Instance?): any
	local inst = Instance.new(class)
	for k, v in props do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst
end

local function newText(props: { [string]: any }, parent: Instance?): TextLabel
	props.Font = FONT
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.TextColor3 = props.TextColor3 or Color3.new(1, 1, 1)
	props.TextScaled = if props.TextScaled == nil then false else props.TextScaled
	return make("TextLabel", props, parent)
end

local function newButton(text: string, colour: Color3, size: UDim2, position: UDim2, parent: Instance): TextButton
	local b = make("TextButton", {
		Text = text, Font = FONT, TextSize = 22, TextColor3 = Color3.new(1, 1, 1),
		BackgroundColor3 = colour, Size = size, Position = position, AutoButtonColor = true,
	}, parent)
	corner(b, 12)
	return b
end

local function toScale(x: number, z: number): UDim2
	return UDim2.fromScale((x + WORLD_HALF) / (WORLD_HALF * 2), (z + WORLD_HALF) / (WORLD_HALF * 2))
end

local function isUnlocked(id: string): boolean
	return id == BiomeConfig.Start or player:GetAttribute("Biome_" .. id) == true
end

local function groundColour(id: string?): Color3
	if not id then
		return OCEAN
	end
	if id == BiomeConfig.Start then
		return MEADOW_GREEN
	end
	local info = BiomeConfig.Get(id)
	return if info then info.Ground else OCEAN
end

-- Draws horizontal runs of cells sharing a key; one Frame per run.
local function buildRuns(parent: Frame, colourAt: (number, number) -> Color3?, transparency: number)
	for cz = 0, GRID - 1 do
		local runStart = 0
		local runColour = colourAt(0, cz)
		for cx = 1, GRID do
			local colour = if cx < GRID then colourAt(cx, cz) else nil
			if cx == GRID or colour ~= runColour then
				if runColour then
					make("Frame", {
						BackgroundColor3 = runColour, BackgroundTransparency = transparency, BorderSizePixel = 0,
						Position = UDim2.fromScale(runStart / GRID, cz / GRID),
						Size = UDim2.fromScale((cx - runStart) / GRID + 0.003, 1 / GRID + 0.004), -- overlap hides seams
					}, parent)
				end
				runStart = cx
				runColour = colour
			end
		end
	end
end

local function cellCentre(cx: number, cz: number): (number, number)
	return -WORLD_HALF + (cx + 0.5) * CELL, -WORLD_HALF + (cz + 0.5) * CELL
end

local function rebuildFog()
	fogDirty = false
	lastFog = os.clock()
	fogLayer:ClearAllChildren()
	buildRuns(fogLayer, function(cx, cz)
		if discovered[cz * GRID + cx] then
			return nil
		end
		return FOG_COLOUR
	end, 0.25)
end

local function decodeHex(hex: string)
	for i = 0, 511 do
		local value = tonumber(string.sub(hex, i * 2 + 1, i * 2 + 2), 16)
		if value and value > 0 then
			for b = 0, 7 do
				if bit32.band(value, bit32.lshift(1, b)) ~= 0 then
					discovered[i * 8 + b] = true
				end
			end
		end
	end
end

local function onDiscovery(data: any)
	if type(data) == "string" then
		discovered = {}
		decodeHex(data)
	elseif type(data) == "table" then
		for _, index in data do
			if type(index) == "number" then
				discovered[index] = true
			end
		end
	end
	fogDirty = true
end

local function refreshLabels()
	for _, info in BiomeConfig.List do
		local button = labels[info.Id]
		if button then
			if isUnlocked(info.Id) then
				button.Text = info.Icon .. " " .. info.Name
				button.TextColor3 = Color3.new(1, 1, 1)
				button.BackgroundColor3 = info.Accent
			else
				button.Text = "🔒 " .. info.Name .. "\n" .. NumberFormat.Money(info.Cost)
				button.TextColor3 = Color3.fromRGB(205, 205, 205)
				button.BackgroundColor3 = Color3.fromRGB(88, 92, 100)
			end
		end
	end
end

local function setStatus(text: string, colour: Color3?)
	statusLabel.Text = text
	statusLabel.TextColor3 = colour or Color3.fromRGB(255, 240, 200)
end

local function travel(id: string)
	local ok, result = pcall(function()
		local remotes = ReplicatedStorage:WaitForChild("Remotes")
		local remote = remotes:WaitForChild("FastTravel", 5) :: RemoteFunction
		return remote:InvokeServer(id)
	end)
	if ok and type(result) == "table" and result.Ok then
		confirm.Visible = false
		WorldMapController.Close()
		return
	end
	local reason = "Travel failed."
	if ok and type(result) == "table" and type(result.Reason) == "string" then
		reason = result.Reason
	end
	setStatus(reason, Color3.fromRGB(255, 90, 90))
end

local function onBiomeClicked(id: string)
	local info = BiomeConfig.Get(id)
	if not info then
		return
	end
	if not isUnlocked(id) then
		confirm.Visible = false
		setStatus("Unlock at its gate (" .. NumberFormat.Money(info.Cost) .. ")", Color3.fromRGB(255, 220, 120))
		return
	end
	pending = id
	confirmTitle.Text = "Travel to " .. info.Icon .. " " .. info.Name .. "?"
	confirm.Visible = true
end

local function buildStatic()
	-- Terrain layer: biome ground colours merged into runs.
	local terrain = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1 }, panel)
	buildRuns(terrain, function(cx, cz)
		local x, z = cellCentre(cx, cz)
		return groundColour(WorldConfig.GetBiomeAt(x, z))
	end, 0)

	-- Paths as small dots every few points.
	local paths = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2 }, panel)
	for _, info in BiomeConfig.List do
		local points = WorldConfig.GetPath(info.Id)
		if points then
			for i = 1, #points, 3 do
				local dot = make("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(5, 5), BorderSizePixel = 0,
					BackgroundColor3 = Color3.fromRGB(240, 226, 186), Position = toScale(points[i].X, points[i].Y),
				}, paths)
				corner(dot, 3)
			end
		end
	end

	fogLayer = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3 }, panel)

	-- Biome labels (always visible, above the fog).
	local labelLayer = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4 }, panel)
	for _, info in BiomeConfig.List do
		local centre = WorldConfig.GetCentre(info.Id)
		local button = make("TextButton", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = toScale(centre.X, centre.Y),
			Size = UDim2.fromOffset(104, 40), Font = FONT, TextSize = 15, TextWrapped = true,
			BackgroundTransparency = 0.12, AutoButtonColor = true, Text = info.Name,
		}, labelLayer)
		corner(button, 10)
		button.Activated:Connect(function()
			onBiomeClicked(info.Id)
		end)
		labels[info.Id] = button
	end

	dotsLayer = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5 }, panel)
	selfDot = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(14, 14), BackgroundColor3 = Color3.fromRGB(255, 235, 60),
		BorderSizePixel = 0, ZIndex = 6,
	}, dotsLayer)
	corner(selfDot, 7)
	make("UIStroke", { Color = Color3.fromRGB(40, 40, 40), Thickness = 2 }, selfDot)
	selfArrow = newText({
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(30, 30),
		Text = "▲", TextSize = 24, TextColor3 = Color3.fromRGB(255, 80, 60), ZIndex = 7,
	}, selfDot)
end

local function buildGui()
	gui = make("ScreenGui", {
		Name = "WorldMap", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 20,
	}, player:WaitForChild("PlayerGui"))

	local toggle = newButton("🗺️", Color3.fromRGB(255, 190, 70), UDim2.fromOffset(60, 60), UDim2.new(0, 12, 1, -84), gui)
	toggle.TextSize = 32
	toggle.AnchorPoint = Vector2.new(0, 0)
	corner(toggle, 30)
	toggle.Activated:Connect(function()
		WorldMapController.Toggle()
	end)

	root = make("Frame", {
		Visible = false, Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(10, 20, 30),
		BackgroundTransparency = 0.25, Active = true,
	}, gui)
	uiScale = make("UIScale", {}, root)

	content = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1 }, root)

	newText({ Text = "🗺️ Blob Island", TextSize = 32, Size = UDim2.new(1, -60, 0, 44), TextXAlignment = Enum.TextXAlignment.Left }, content)
	local close = newButton("X", Color3.fromRGB(230, 90, 90), UDim2.fromOffset(44, 44), UDim2.new(1, -44, 0, 0), content)
	close.Activated:Connect(function()
		WorldMapController.Close()
	end)

	panel = make("Frame", {
		Position = UDim2.fromOffset(0, 48), BackgroundColor3 = OCEAN, ClipsDescendants = true,
	}, content)
	corner(panel, 16)
	make("UIAspectRatioConstraint", { AspectRatio = 1 }, panel)
	make("UIStroke", { Color = Color3.fromRGB(255, 255, 255), Thickness = 3 }, panel)
	buildStatic()

	statusLabel = newText({ Text = "Tap an unlocked biome to travel.", TextSize = 20, Position = UDim2.new(0, 0, 1, -44), Size = UDim2.new(1, -170, 0, 44), TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true }, content)
	local home = newButton("🏠 Home", Color3.fromRGB(90, 190, 110), UDim2.fromOffset(150, 44), UDim2.new(1, -150, 1, -44), content)
	home.Activated:Connect(function()
		setStatus("Travelling home...")
		travel("Home")
	end)

	confirm = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(320, 150),
		BackgroundColor3 = Color3.fromRGB(255, 248, 232), Visible = false, ZIndex = 20,
	}, root)
	corner(confirm, 16)
	make("UIStroke", { Color = Color3.fromRGB(255, 190, 70), Thickness = 3 }, confirm)
	confirmTitle = newText({ Size = UDim2.new(1, -20, 0, 70), Position = UDim2.fromOffset(10, 10), TextSize = 24, TextWrapped = true, TextColor3 = Color3.fromRGB(70, 50, 30), ZIndex = 21 }, confirm)
	local go = newButton("Travel", Color3.fromRGB(90, 190, 110), UDim2.fromOffset(130, 46), UDim2.new(0, 20, 1, -62), confirm)
	local cancel = newButton("Cancel", Color3.fromRGB(190, 120, 100), UDim2.fromOffset(130, 46), UDim2.new(1, -150, 1, -62), confirm)
	go.ZIndex, cancel.ZIndex = 21, 21
	go.Activated:Connect(function()
		if pending then
			setStatus("Travelling...")
			travel(pending)
		end
	end)
	cancel.Activated:Connect(function()
		confirm.Visible = false
	end)
end

local function updateLayout()
	local vp = workspace.CurrentCamera.ViewportSize
	local s = math.clamp(math.min(vp.X, vp.Y) / 700, 0.5, 1.3)
	uiScale.Scale = s
	local side = math.min(vp.X, vp.Y) * 0.8 / s - 100
	side = math.max(side, 200)
	content.Size = UDim2.fromOffset(side, side + 100)
	panel.Size = UDim2.fromOffset(side, side)
end

local function updateMarkers()
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		local p = hrp.Position
		selfDot.Position = toScale(p.X, p.Z)
		selfDot.Visible = true
		local look = workspace.CurrentCamera.CFrame.LookVector
		selfArrow.Rotation = math.deg(math.atan2(look.X, -look.Z))
	else
		selfDot.Visible = false
	end
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local oc = other.Character
			local oh = oc and oc:FindFirstChild("HumanoidRootPart")
			local dot = otherDots[other]
			if oh and oh:IsA("BasePart") then
				if not dot then
					dot = make("Frame", {
						AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(8, 8), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
					}, dotsLayer)
					corner(dot, 4)
					otherDots[other] = dot
				end
				dot.Position = toScale(oh.Position.X, oh.Position.Z)
			elseif dot then
				dot:Destroy()
				otherDots[other] = nil
			end
		end
	end
end

function WorldMapController.Open()
	isOpen = true
	root.Visible = true
	confirm.Visible = false
	setStatus("Tap an unlocked biome to travel.")
	updateLayout()
	refreshLabels()
	rebuildFog()
end

function WorldMapController.Close()
	isOpen = false
	root.Visible = false
	confirm.Visible = false
end

function WorldMapController.Toggle()
	if isOpen then
		WorldMapController.Close()
	else
		WorldMapController.Open()
	end
end

function WorldMapController.Start()
	buildGui()
	root.Visible = false

	task.spawn(function()
		local remotes = ReplicatedStorage:WaitForChild("Remotes")
		local remote = remotes:WaitForChild("MapDiscovery") :: RemoteEvent
		remote.OnClientEvent:Connect(onDiscovery)
	end)

	Players.PlayerRemoving:Connect(function(other)
		local dot = otherDots[other]
		if dot then
			dot:Destroy()
			otherDots[other] = nil
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.M then
			WorldMapController.Toggle()
		end
	end)

	RunService.RenderStepped:Connect(function()
		if not isOpen then
			return
		end
		updateMarkers()
		if os.clock() - lastFog >= FOG_THROTTLE then
			updateLayout()
			refreshLabels()
			if fogDirty then
				rebuildFog()
			else
				lastFog = os.clock()
			end
		end
	end)
end

return WorldMapController
