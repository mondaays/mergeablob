--[[
	Merge a Blob — Phase 2 installer: plot ownership, blob models and spawning
	HOW TO USE: View > Command Bar, paste ALL of this, press Enter (edit mode, not Play).
	Needs Phase 1 installed first. Safe to run again.
	It creates or REPLACES these scripts (your config scripts are not touched):
	  ReplicatedStorage > Shared > Modules > BlobModelGenerator
	  ServerScriptService > Server > Services > PlotService, BlobService, WildBlobService
	  ServerScriptService > Server > GameServer
	  StarterPlayerScripts > Client > Controllers > BlobAnimator, NotificationController
	  StarterPlayerScripts > Client > ClientMain
	It also creates ReplicatedStorage > Shared > SpawnConfig and Remotes > Notify
	if they are missing, and switches EconomyConfig to "start with no blobs".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")

local TAG = "[Merge a Blob Phase 2]"

local function need(parent: Instance?, name: string): Instance
	local child = parent and parent:FindFirstChild(name)
	assert(child, TAG .. " Missing " .. name .. ". Run the Phase 1 setup script first.")
	return child :: Instance
end

local function folder(parent: Instance, name: string): Instance
	local existing = parent:FindFirstChild(name)
	if existing then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function writeScript(parent: Instance, className: string, name: string, source: string)
	local existing = parent:FindFirstChild(name)
	if existing and existing.ClassName ~= className then
		existing:Destroy()
		existing = nil
	end
	local scriptInstance = existing or Instance.new(className)
	scriptInstance.Name = name
	local ok = pcall(function()
		(scriptInstance :: any).Source = source
	end)
	scriptInstance.Parent = parent
	if not ok then
		ScriptEditorService:UpdateSourceAsync(scriptInstance :: any, function()
			return source
		end)
	end
	print(TAG, if existing then "Updated" else "Created", scriptInstance:GetFullName())
end

assert(workspace:FindFirstChild("Map"), TAG .. " Workspace > Map is missing. Run the Phase 1 map script first.")
local shared = need(ReplicatedStorage, "Shared")
local server = need(ServerScriptService, "Server")
local client = need(StarterPlayer:FindFirstChildOfClass("StarterPlayerScripts"), "Client")

local recording = ChangeHistoryService:TryBeginRecording("Install Merge a Blob Phase 2")

-- New config script (kept if it already exists, so your spawn rates are safe)
if not shared:FindFirstChild("SpawnConfig") then
	writeScript(shared, "ModuleScript", "SpawnConfig", [==[
-- SpawnConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > SpawnConfig
-- Wild blobs appear around the island for players to collect.
-- Rarer levels have a smaller weight, so they spawn less often.
-- Weights don't need to add up to 100: a level's chance is its weight
-- divided by the total of all weights.

local SpawnConfig = {}

SpawnConfig.Enabled = true
SpawnConfig.MaxWildBlobs = 20 -- most wild blobs on the island at once
SpawnConfig.SpawnInterval = 2.5 -- seconds between spawn attempts
SpawnConfig.Lifetime = 90 -- seconds before an uncollected blob disappears
SpawnConfig.CollectDistance = 10 -- how close a player must be to collect
SpawnConfig.AnnounceFromLevel = 5 -- tell the whole server when a blob this rare appears

-- Spawn weight for each level (placeholder: balance after playtesting)
SpawnConfig.Weights = {
	[1] = 60, -- Basic       ~60%
	[2] = 22, -- Aqua        ~22%
	[3] = 9, -- Lemon        ~9%
	[4] = 4.5, -- Flame      ~4.5%
	[5] = 2.2, -- Toxic      ~2.2%
	[6] = 1.1, -- Frost      ~1.1%
	[7] = 0.6, -- Chocolate  ~0.6%
	[8] = 0.3, -- Rainbow    ~0.3%
	[9] = 0.15, -- Royal     ~1 in 670
	[10] = 0.07, -- Diamond  ~1 in 1,400
	[11] = 0.03, -- Galaxy   ~1 in 3,300
	[12] = 0.015, -- Celestial ~1 in 6,700
	[13] = 0.007, -- Void    ~1 in 14,000
	[14] = 0.003, -- Cosmic  ~1 in 33,000
	[15] = 0.001, -- God     ~1 in 100,000
}

local function totalWeight(): number
	local total = 0
	for _, weight in SpawnConfig.Weights do
		total += weight
	end
	return total
end

-- Chance of a level as a percentage (for the Blob Index and shop UI later)
function SpawnConfig.GetChance(level: number): number
	local weight = SpawnConfig.Weights[level] or 0
	local total = totalWeight()
	return if total > 0 then weight / total * 100 else 0
end

-- Picks a random level using the weights. Call on the server only.
function SpawnConfig.RollLevel(rng: Random?): number
	local random = rng or Random.new()
	local roll = random:NextNumber() * totalWeight()
	local running = 0
	for level = 1, #SpawnConfig.Weights do
		running += SpawnConfig.Weights[level] or 0
		if roll < running then
			return level
		end
	end
	return 1
end

return SpawnConfig
]==])
end

-- Start with no blobs: change only the untouched Phase 1 default
local economy = shared:FindFirstChild("EconomyConfig")
if economy then
	local old = "EconomyConfig.StartingBlobs = { 1, 1 } -- two Level 1 blobs"
	local new = "EconomyConfig.StartingBlobs = {} -- start with no blobs: catch wild ones (see SpawnConfig)"
	local source = (economy :: any).Source
	local first, last = string.find(source, old, 1, true)
	if first then
		writeScript(shared, "ModuleScript", "EconomyConfig", source:sub(1, first - 1) .. new .. source:sub(last + 1))
	end
end

-- RemoteEvent the server uses to show messages on screen
local remotes = folder(ReplicatedStorage, "Remotes")
if not remotes:FindFirstChild("Notify") then
	local notify = Instance.new("RemoteEvent")
	notify.Name = "Notify"
	notify.Parent = remotes
end

writeScript(folder(shared, "Modules"), "ModuleScript", "BlobModelGenerator", [==[
-- BlobModelGenerator (ModuleScript)
-- Location: ReplicatedStorage > Shared > Modules > BlobModelGenerator
-- Builds a cute blob model for any level and mutation, using only Roblox parts.
-- The model is built at the origin: move it with model:PivotTo(cframe).
-- Only the Body part is anchored; every other part is welded to it, so moving
-- the Body (or calling PivotTo) moves the whole blob.

local Shared = script.Parent.Parent
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))

local BlobModelGenerator = {}

local FACE_DARK = Color3.fromRGB(25, 25, 35)
local WHITE = Color3.new(1, 1, 1)

-- Width of a blob at this level (higher levels are a little bigger).
function BlobModelGenerator.GetDiameter(level: number): number
	return 4 + (level - 1) * 0.17
end

-- Distance from the blob's centre down to the ground it sits on.
function BlobModelGenerator.GetHalfHeight(level: number): number
	return BlobModelGenerator.GetDiameter(level) * 0.85 / 2
end

local function newPart(name: string, size: Vector3, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanTouch = false
	return p
end

-- A squashed sphere (ellipsoid) the exact size of the part
local function makeRound(p: BasePart)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
end

function BlobModelGenerator.Build(level: number, mutation: string?): Model
	local data = BlobConfig.Get(level)
	assert(data, "BlobModelGenerator: invalid level " .. tostring(level))
	mutation = if MutationConfig.IsValid(mutation) then mutation else MutationConfig.Default

	local d = BlobModelGenerator.GetDiameter(level)
	local a, b = d / 2, d * 0.85 / 2 -- horizontal and vertical radius
	local s = d / 20 -- face features are designed for a blob 20 studs wide

	local model = Instance.new("Model")
	model.Name = "Blob_Lv" .. level
	model:SetAttribute("Level", level)
	model:SetAttribute("Mutation", mutation)

	-- Body colour and material, adjusted by mutation
	local bodyColor, bodyMaterial = data.Color, data.Material
	if mutation == "Golden" then
		bodyColor, bodyMaterial = bodyColor:Lerp(Color3.fromRGB(255, 200, 40), 0.65), Enum.Material.Foil
	elseif mutation == "Glitched" then
		bodyColor, bodyMaterial = bodyColor:Lerp(Color3.fromRGB(0, 255, 140), 0.4), Enum.Material.Neon
	elseif mutation == "Corrupted" then
		bodyColor = bodyColor:Lerp(Color3.fromRGB(90, 0, 20), 0.6)
	end

	local body = newPart("Body", Vector3.new(d, b * 2, d), bodyColor, bodyMaterial)
	body.Anchored = true
	body.CanQuery = true -- so players can click or tap blobs in later phases
	makeRound(body)
	body.Parent = model
	model.PrimaryPart = body

	-- Adds a part welded to the body. localCF is relative to the blob's centre.
	local function add(name: string, size: Vector3, localCF: CFrame, color: Color3, material: Enum.Material?, transparency: number?, round: boolean?): Part
		local p = newPart(name, size, color, material)
		p.Anchored = false
		p.Massless = true
		p.CanQuery = false
		p.CastShadow = false
		p.Transparency = transparency or 0
		if round then
			p.Shape = Enum.PartType.Ball
			p.Size = size
		end
		p.CFrame = localCF
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = body
		weld.Part1 = p
		weld.Parent = p
		p.Parent = model
		return p
	end

	local function ball(name: string, diameter: number, pos: Vector3, color: Color3, material: Enum.Material?, transparency: number?): Part
		return add(name, Vector3.new(diameter, diameter, diameter), CFrame.new(pos), color, material, transparency, true)
	end

	-- Point on the front (-Z) of the body, pushed out by lift
	local function onFront(x: number, y: number, lift: number): Vector3
		local t = math.max(1 - (x * x) / (a * a) - (y * y) / (b * b), 0)
		return Vector3.new(x, y, -(a * math.sqrt(t) + lift))
	end

	-- Face
	for _, side in { -1, 1 } do
		local ex, ey = 3.4 * s * side, 1.6 * s
		ball("EyeWhite", 4.4 * s, onFront(ex, ey, -1.4 * s), WHITE)
		ball("Pupil", 2.6 * s, onFront(ex, ey - 0.2 * s, -0.3 * s), FACE_DARK)
		ball("Shine", 0.9 * s, onFront(ex + 0.6 * s, ey + 0.5 * s, 0.35 * s), WHITE, Enum.Material.Neon)
		ball("Cheek", 2.4 * s, onFront(5.4 * s * side, -1.6 * s, -0.7 * s), Color3.fromRGB(255, 130, 160), nil, 0.25)
	end
	for i = -3, 3 do
		ball("Smile", 0.9 * s, onFront(i * s, (-3.2 + 0.09 * i * i) * s, -0.25 * s), FACE_DARK)
	end
	ball("Highlight", 2.6 * s, onFront(-4.2 * s, 4.4 * s, -0.9 * s), WHITE, nil, 0.45)

	-- Accessory helpers. "top" is the height of the top of the head.
	local top = b
	local accessoryHeight = 0

	local function ringOfBalls(name: string, count: number, radius: number, height: number, size: number, color: Color3, tilt: number?)
		local tiltCF = CFrame.Angles(math.rad(tilt or 0), 0, 0)
		for i = 1, count do
			local angle = (i / count) * math.pi * 2
			local pos = (tiltCF * CFrame.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)).Position
			ball(name, size, pos + Vector3.new(0, height, 0), color, Enum.Material.Neon)
		end
	end

	local function crown(color: Color3, gem: Color3)
		local radius = d * 0.2
		for i = 1, 6 do
			local angle = (i / 6) * math.pi * 2
			local x, z = math.cos(angle) * radius, math.sin(angle) * radius
			add("Crown", Vector3.new(d * 0.14, d * 0.2, d * 0.08), CFrame.new(x, top + d * 0.06, z) * CFrame.Angles(0, -angle + math.pi / 2, 0), color, Enum.Material.Foil)
			ball("CrownTip", d * 0.07, Vector3.new(x, top + d * 0.18, z), color, Enum.Material.Foil)
		end
		ball("CrownGem", d * 0.1, Vector3.new(0, top + d * 0.08, -radius), gem, Enum.Material.Neon)
		accessoryHeight = math.max(accessoryHeight, d * 0.22)
	end

	local function halo(color: Color3)
		ringOfBalls("Halo", 14, d * 0.28, top + d * 0.32, d * 0.07, color)
		accessoryHeight = math.max(accessoryHeight, d * 0.36)
	end

	if level == 2 then -- Aqua: a little water droplet curl
		ball("Droplet", d * 0.18, Vector3.new(0, top, 0), Color3.fromRGB(150, 210, 255), Enum.Material.Glass, 0.2)
		ball("Droplet", d * 0.11, Vector3.new(0.02 * d, top + d * 0.12, 0), Color3.fromRGB(150, 210, 255), Enum.Material.Glass, 0.2)
		accessoryHeight = d * 0.18
	elseif level == 3 then -- Lemon: a leaf
		add("Leaf", Vector3.new(d * 0.32, d * 0.05, d * 0.16), CFrame.new(d * 0.1, top + d * 0.02, 0) * CFrame.Angles(0, 0, math.rad(25)), Color3.fromRGB(90, 190, 70))
		accessoryHeight = d * 0.12
	elseif level == 4 then -- Flame: flickering tuft
		ball("Flame", d * 0.3, Vector3.new(0, top + d * 0.02, 0), Color3.fromRGB(255, 120, 30), Enum.Material.Neon)
		ball("Flame", d * 0.2, Vector3.new(0, top + d * 0.18, 0), Color3.fromRGB(255, 180, 40), Enum.Material.Neon)
		ball("Flame", d * 0.1, Vector3.new(0, top + d * 0.3, 0), Color3.fromRGB(255, 240, 120), Enum.Material.Neon)
		accessoryHeight = d * 0.35
	elseif level == 5 then -- Toxic: bubbling top
		ball("Bubble", d * 0.16, Vector3.new(-d * 0.12, top - d * 0.02, 0), data.SecondaryColor, Enum.Material.Neon, 0.1)
		ball("Bubble", d * 0.11, Vector3.new(d * 0.1, top + d * 0.02, d * 0.05), data.SecondaryColor, Enum.Material.Neon, 0.1)
		ball("Bubble", d * 0.07, Vector3.new(0, top + d * 0.14, -d * 0.04), data.SecondaryColor, Enum.Material.Neon, 0.1)
		accessoryHeight = d * 0.18
	elseif level == 6 then -- Frost: ice spikes
		for i = 1, 5 do
			local angle = (i / 5) * math.pi * 2
			add("IceSpike", Vector3.new(d * 0.09, d * 0.28, d * 0.09), CFrame.new(math.cos(angle) * d * 0.14, top + d * 0.04, math.sin(angle) * d * 0.14) * CFrame.Angles(math.sin(angle) * 0.4, 0, -math.cos(angle) * 0.4), WHITE, Enum.Material.Ice)
		end
		accessoryHeight = d * 0.2
	elseif level == 7 then -- Chocolate: cream and a cherry
		add("Cream", Vector3.new(d * 0.08, d * 0.5, d * 0.5), CFrame.new(0, top - d * 0.03, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 245, 230)).Shape = Enum.PartType.Cylinder
		ball("Cherry", d * 0.16, Vector3.new(0, top + d * 0.08, 0), Color3.fromRGB(220, 30, 50))
		add("Stem", Vector3.new(d * 0.03, d * 0.14, d * 0.03), CFrame.new(d * 0.03, top + d * 0.2, 0) * CFrame.Angles(0, 0, math.rad(-20)), Color3.fromRGB(90, 140, 50))
		accessoryHeight = d * 0.26
	elseif level == 8 then -- Rainbow: colours cycle on the client
		model:SetAttribute("Rainbow", true)
		ball("Cloud", d * 0.18, Vector3.new(-d * 0.08, top + d * 0.02, 0), WHITE)
		ball("Cloud", d * 0.22, Vector3.new(d * 0.06, top + d * 0.04, 0), WHITE)
		accessoryHeight = d * 0.18
	elseif level == 9 then -- Royal: golden crown
		crown(Color3.fromRGB(255, 200, 50), data.SecondaryColor)
	elseif level == 10 then -- Diamond: floating gem
		add("Gem", Vector3.new(d * 0.2, d * 0.2, d * 0.2), CFrame.new(0, top + d * 0.2, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)), Color3.fromRGB(150, 250, 255), Enum.Material.Glass, 0.1)
		accessoryHeight = d * 0.34
	elseif level == 11 then -- Galaxy: orbiting stars
		ringOfBalls("Star", 5, a * 1.25, 0, d * 0.06, WHITE, 20)
	elseif level == 12 then -- Celestial: golden halo
		halo(Color3.fromRGB(255, 215, 90))
	elseif level == 13 then -- Void: purple halo of darkness
		ringOfBalls("VoidRing", 10, a * 1.35, b * 0.1, d * 0.07, data.SecondaryColor, 10)
	elseif level == 14 then -- Cosmic: planet ring
		ringOfBalls("PlanetRing", 22, a * 1.35, 0, d * 0.07, data.SecondaryColor, 18)
	elseif level == 15 then -- God: crown and halo
		crown(Color3.fromRGB(255, 230, 120), WHITE)
		halo(Color3.fromRGB(255, 250, 200))
	end

	-- Glow: a glowing ring under the blob and a soft light
	if data.Glow then
		local ring = add("GlowRing", Vector3.new(0.1, d * 1.25, d * 1.25), CFrame.new(0, -b + 0.06, 0) * CFrame.Angles(0, 0, math.rad(90)), data.SecondaryColor, Enum.Material.Neon, 0.35)
		ring.Shape = Enum.PartType.Cylinder
		local light = Instance.new("PointLight")
		light.Color = data.SecondaryColor
		light.Range = 8 + level * 0.4
		light.Brightness = 0.8
		light.Parent = body
	end

	local function sparkles(name: string, color: Color3, rate: number, size: number)
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = name
		emitter.Color = ColorSequence.new(color)
		emitter.Rate = rate
		emitter.Lifetime = NumberRange.new(1, 1.6)
		emitter.Speed = NumberRange.new(0.5, 1.5)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.LightEmission = 0.6
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
		emitter.Parent = body
	end

	if data.Particles then
		sparkles("Sparkles", data.SecondaryColor, 2 + level * 0.3, 0.25)
	end
	if mutation == "Shiny" then
		sparkles("ShinySparkles", WHITE, 8, 0.35)
	elseif mutation == "Golden" then
		sparkles("GoldenSparkles", Color3.fromRGB(255, 220, 80), 8, 0.35)
	elseif mutation == "Glitched" then
		model:SetAttribute("Glitch", true)
		sparkles("GlitchBits", Color3.fromRGB(0, 255, 140), 10, 0.3)
	elseif mutation == "Corrupted" then
		sparkles("CorruptSmoke", Color3.fromRGB(200, 20, 60), 12, 0.6)
	end

	-- Name tag
	local tag = Instance.new("BillboardGui")
	tag.Name = "InfoGui"
	tag.Size = UDim2.fromScale(7, 1.8)
	tag.StudsOffsetWorldSpace = Vector3.new(0, b + accessoryHeight + 1.4, 0)
	tag.MaxDistance = 60
	tag.LightInfluence = 0
	tag.Adornee = body
	tag.Parent = body

	local rarityColor = BlobConfig.RarityColors[data.Rarity] or WHITE
	local function tagLine(name: string, text: string, color: Color3, y: number, h: number)
		local label = Instance.new("TextLabel")
		label.Name = name
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, h)
		label.Position = UDim2.fromScale(0, y)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.Text = text
		label.TextColor3 = color
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Color = FACE_DARK
		stroke.Parent = label
		label.Parent = tag
	end

	if mutation ~= MutationConfig.Default then
		local mutationData = MutationConfig.Get(mutation :: string)
		tagLine("MutationLabel", "✨ " .. mutation, mutationData and mutationData.Color or WHITE, 0, 0.4)
		tagLine("NameLabel", "Lv." .. level .. " " .. data.Name, rarityColor, 0.42, 0.58)
	else
		tagLine("NameLabel", "Lv." .. level .. " " .. data.Name, rarityColor, 0.3, 0.7)
	end

	return model
end

return BlobModelGenerator
]==])
local services = folder(server, "Services")
writeScript(services, "ModuleScript", "PlotService", [==[
-- PlotService (ModuleScript)
-- Location: ServerScriptService > Server > Services > PlotService
-- Gives every player their own plot, updates the sign, sends the player to
-- their plot when they spawn, and frees the plot when they leave.

local Players = game:GetService("Players")

local PlotService = {}

local plots: { Model } = {} -- sorted by PlotId
local plotByPlayer: { [Player]: Model } = {}
local characterConnections: { [Player]: RBXScriptConnection } = {}

local function setSign(plot: Model, text: string)
	local sign = plot:FindFirstChild("Sign")
	local board = sign and sign:FindFirstChild("Board")
	local gui = board and board:FindFirstChild("SignGui")
	local label = gui and gui:FindFirstChild("OwnerLabel")
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

-- Finds the plots made by the Phase 1 map script. Call once at start-up.
function PlotService.Init()
	local map = workspace:WaitForChild("Map", 10)
	local folder = map and map:WaitForChild("Plots", 10)
	assert(folder, "PlotService: Workspace > Map > Plots is missing. Run the Phase 1 map script.")

	table.clear(plots)
	for _, plot in folder:GetChildren() do
		if plot:IsA("Model") and plot:GetAttribute("PlotId") then
			plot:SetAttribute("OwnerUserId", 0)
			setSign(plot, "Unclaimed Plot")
			if not plot:FindFirstChild("Blobs") then
				local blobs = Instance.new("Folder")
				blobs.Name = "Blobs"
				blobs.Parent = plot
			end
			table.insert(plots, plot)
		end
	end
	table.sort(plots, function(x, y)
		return x:GetAttribute("PlotId") < y:GetAttribute("PlotId")
	end)
end

function PlotService.GetPlot(player: Player): Model?
	return plotByPlayer[player]
end

-- Returns the player who owns a plot, or nil.
function PlotService.GetOwner(plot: Model): Player?
	for player, owned in plotByPlayer do
		if owned == plot then
			return player
		end
	end
	return nil
end

-- Returns the slot part with this index (1 to 64) on a plot.
function PlotService.GetSlot(plot: Model, slotIndex: number): BasePart?
	local slots = plot:FindFirstChild("Slots")
	local slot = slots and slots:FindFirstChild(string.format("Slot_%02d", slotIndex))
	return if slot and slot:IsA("BasePart") then slot else nil
end

-- Number of unlocked slots on a plot
function PlotService.GetCapacity(plot: Model): number
	return plot:GetAttribute("Capacity") or 16
end

-- Moves the player's character to the front of their plot, facing their blobs.
function PlotService.TeleportToPlot(player: Player)
	local plot = plotByPlayer[player]
	local character = player.Character
	local spawnPart = plot and plot:FindFirstChild("PlotSpawn")
	if not (character and spawnPart and spawnPart:IsA("BasePart")) then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart") or character:WaitForChild("HumanoidRootPart", 5)
	if root then
		-- PlotSpawn faces the map centre, so turn around to face into the plot
		character:PivotTo(spawnPart.CFrame * CFrame.Angles(0, math.pi, 0) + Vector3.new(0, 2, 0))
	end
end

-- Gives the player the first free plot. Returns the plot, or nil if all are taken.
function PlotService.AssignPlot(player: Player): Model?
	if plotByPlayer[player] then
		return plotByPlayer[player]
	end
	for _, plot in plots do
		if plot:GetAttribute("OwnerUserId") == 0 then
			plot:SetAttribute("OwnerUserId", player.UserId)
			plot:SetAttribute("OwnerName", player.DisplayName)
			setSign(plot, player.DisplayName .. "'s Sanctuary")
			plotByPlayer[player] = plot
			player:SetAttribute("PlotId", plot:GetAttribute("PlotId"))

			characterConnections[player] = player.CharacterAdded:Connect(function()
				task.defer(PlotService.TeleportToPlot, player)
			end)
			if player.Character then
				task.defer(PlotService.TeleportToPlot, player)
			end
			return plot
		end
	end
	return nil
end

-- Frees the player's plot. Call after their blobs have been removed.
function PlotService.ReleasePlot(player: Player)
	local plot = plotByPlayer[player]
	if characterConnections[player] then
		characterConnections[player]:Disconnect()
		characterConnections[player] = nil
	end
	if not plot then
		return
	end
	plotByPlayer[player] = nil
	plot:SetAttribute("OwnerUserId", 0)
	plot:SetAttribute("OwnerName", nil)
	setSign(plot, "Unclaimed Plot")
	local slots = plot:FindFirstChild("Slots")
	if slots then
		for _, slot in slots:GetChildren() do
			slot:SetAttribute("Occupied", false)
			slot:SetAttribute("BlobId", nil)
		end
	end
end

-- For anyone who wants every plot (used by later phases, e.g. leaderboards)
function PlotService.GetAllPlots(): { Model }
	return plots
end

Players.PlayerRemoving:Connect(function(player)
	-- Safety net in case GameServer did not release the plot
	if plotByPlayer[player] then
		task.defer(PlotService.ReleasePlot, player)
	end
end)

return PlotService
]==])
writeScript(services, "ModuleScript", "BlobService", [==[
-- BlobService (ModuleScript)
-- Location: ServerScriptService > Server > Services > BlobService
-- The server's list of every player's blobs, and the code that puts blob
-- models on (and takes them off) plot slots. Only the server changes blobs.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))
local BlobModelGenerator = require(Shared:WaitForChild("Modules"):WaitForChild("BlobModelGenerator"))

local PlotService = require(script.Parent:WaitForChild("PlotService"))

export type BlobRecord = {
	Id: string,
	Level: number,
	Mutation: string,
	SlotIndex: number,
	Model: Model?,
}

local BlobService = {}

local blobsByPlayer: { [Player]: { [number]: BlobRecord } } = {}

local function getList(player: Player): { [number]: BlobRecord }
	local list = blobsByPlayer[player]
	if not list then
		list = {}
		blobsByPlayer[player] = list
	end
	return list
end

-- True when the slot exists, is unlocked and has no blob on it.
function BlobService.IsSlotFree(player: Player, slotIndex: number): boolean
	local plot = PlotService.GetPlot(player)
	if not plot or type(slotIndex) ~= "number" then
		return false
	end
	local slot = PlotService.GetSlot(plot, slotIndex)
	return slot ~= nil and slot:GetAttribute("Unlocked") == true and getList(player)[slotIndex] == nil
end

-- Lowest-numbered free slot, or nil when the plot is full.
function BlobService.GetFreeSlotIndex(player: Player): number?
	local plot = PlotService.GetPlot(player)
	if not plot then
		return nil
	end
	local maxSlots = plot:GetAttribute("MaxCapacity") or 64
	for index = 1, maxSlots do
		if BlobService.IsSlotFree(player, index) then
			return index
		end
	end
	return nil
end

-- Builds the model for a record and places it on its slot.
local function placeModel(player: Player, record: BlobRecord): Model?
	local plot = PlotService.GetPlot(player)
	local slot = plot and PlotService.GetSlot(plot, record.SlotIndex)
	if not (plot and slot) then
		return nil
	end

	local model = BlobModelGenerator.Build(record.Level, record.Mutation)
	model.Name = "Blob_" .. record.SlotIndex
	model:SetAttribute("BlobId", record.Id)
	model:SetAttribute("SlotIndex", record.SlotIndex)
	model:SetAttribute("OwnerUserId", player.UserId)

	-- Sit on top of the slot, facing the same way as the plot (towards the map centre)
	local rotation = plot:GetPivot().Rotation
	local height = BlobModelGenerator.GetHalfHeight(record.Level)
	local base = CFrame.new(slot.Position + Vector3.new(0, slot.Size.X / 2 + height, 0)) * rotation
	model:PivotTo(base)
	model:SetAttribute("BaseCFrame", base) -- the client bounces the blob around this point

	model.Parent = plot:FindFirstChild("Blobs") or plot
	slot:SetAttribute("Occupied", true)
	slot:SetAttribute("BlobId", record.Id)
	return model
end

-- Creates a blob for a player. If slotIndex is nil the first free slot is used.
-- Returns the new record, or nil and a reason.
function BlobService.SpawnBlob(player: Player, level: number, mutation: string?, slotIndex: number?): (BlobRecord?, string?)
	if not BlobConfig.IsValidLevel(level) then
		return nil, "Invalid level"
	end
	if not PlotService.GetPlot(player) then
		return nil, "No plot"
	end
	local index = slotIndex or BlobService.GetFreeSlotIndex(player)
	if not index then
		return nil, "Plot is full"
	end
	if not BlobService.IsSlotFree(player, index) then
		return nil, "Slot is not free"
	end

	local record: BlobRecord = {
		Id = HttpService:GenerateGUID(false),
		Level = level,
		Mutation = if MutationConfig.IsValid(mutation) then mutation :: string else MutationConfig.Default,
		SlotIndex = index,
		Model = nil,
	}
	getList(player)[index] = record -- claim the slot before building, so two calls cannot share it
	record.Model = placeModel(player, record)
	return record, nil
end

-- Removes the blob on a slot. Returns the removed record, or nil.
function BlobService.RemoveBlob(player: Player, slotIndex: number): BlobRecord?
	local list = getList(player)
	local record = list[slotIndex]
	if not record then
		return nil
	end
	list[slotIndex] = nil
	if record.Model then
		record.Model:Destroy()
		record.Model = nil
	end
	local plot = PlotService.GetPlot(player)
	local slot = plot and PlotService.GetSlot(plot, slotIndex)
	if slot then
		slot:SetAttribute("Occupied", false)
		slot:SetAttribute("BlobId", nil)
	end
	return record
end

function BlobService.GetBlob(player: Player, slotIndex: number): BlobRecord?
	return getList(player)[slotIndex]
end

-- All of a player's blobs, keyed by slot index. Do not change the table directly.
function BlobService.GetBlobs(player: Player): { [number]: BlobRecord }
	return getList(player)
end

function BlobService.CountBlobs(player: Player): number
	local count = 0
	for _ in getList(player) do
		count += 1
	end
	return count
end

-- Plain data for saving (Phase 5): { {Level=, Mutation=, SlotIndex=}, ... }
function BlobService.Serialize(player: Player): { { Level: number, Mutation: string, SlotIndex: number } }
	local out = {}
	for _, record in getList(player) do
		table.insert(out, { Level = record.Level, Mutation = record.Mutation, SlotIndex = record.SlotIndex })
	end
	return out
end

-- Removes every blob a player owns (when they leave).
function BlobService.ClearPlayer(player: Player)
	local list = blobsByPlayer[player]
	if list then
		for slotIndex in list do
			BlobService.RemoveBlob(player, slotIndex)
		end
	end
	blobsByPlayer[player] = nil
end

return BlobService
]==])
writeScript(services, "ModuleScript", "WildBlobService", [==[
-- WildBlobService (ModuleScript)
-- Location: ServerScriptService > Server > Services > WildBlobService
-- Spawns wild blobs on open grass around the island (never on plots, the
-- plaza or paths). Players walk up and press the prompt to collect one;
-- it then moves to the first free slot on their plot.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local SpawnConfig = require(Shared:WaitForChild("SpawnConfig"))
local BlobModelGenerator = require(Shared:WaitForChild("Modules"):WaitForChild("BlobModelGenerator"))
local NotifyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local BlobService = require(script.Parent:WaitForChild("BlobService"))

local WildBlobService = {}

type Box = { CFrame: CFrame, Half: Vector3 }
type Circle = { Position: Vector3, Radius: number }

local rng = Random.new()
local folder: Folder
local wild: { [Model]: { Level: number } } = {}
local blockedBoxes: { Box } = {}
local blockedCircles: { Circle } = {}
local groundTop = 0
local groundHalf = 300
local running = false

local function notify(player: Player?, text: string, color: Color3?)
	if player then
		NotifyRemote:FireClient(player, text, color)
	else
		NotifyRemote:FireAllClients(text, color)
	end
end

local function addBox(part: BasePart, margin: number)
	table.insert(blockedBoxes, { CFrame = part.CFrame, Half = part.Size / 2 + Vector3.new(margin, 0, margin) })
end

-- Reads the map once to learn where blobs must not spawn.
function WildBlobService.Init()
	local map = workspace:WaitForChild("Map")
	folder = map:FindFirstChild("WildBlobs") :: Folder
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "WildBlobs"
		folder.Parent = map
	end

	local grass = map:WaitForChild("Ground"):FindFirstChild("Grass")
	if grass and grass:IsA("BasePart") then
		groundTop = grass.Position.Y + grass.Size.Y / 2
		groundHalf = math.min(grass.Size.X, grass.Size.Z) / 2 - 12
	end

	table.clear(blockedBoxes)
	table.clear(blockedCircles)
	-- Plots (with room for their fences) and paths
	for _, plot in map:WaitForChild("Plots"):GetChildren() do
		local base = plot:FindFirstChild("Base")
		if base and base:IsA("BasePart") then
			addBox(base, 6)
		end
	end
	for _, part in map.Ground:GetChildren() do
		if part:IsA("BasePart") and part.Name:match("^Path") then
			addBox(part, 3)
		end
	end
	-- Central plaza
	local plaza = map.Ground:FindFirstChild("Plaza")
	local plazaRadius = if plaza and plaza:IsA("BasePart") then plaza.Size.Y / 2 else 60
	table.insert(blockedCircles, { Position = Vector3.zero, Radius = plazaRadius + 8 })
	-- Trees and decorative giant blobs
	for _, decoration in map:WaitForChild("Decorations"):GetChildren() do
		if decoration:IsA("Model") then
			local cf, size = decoration:GetBoundingBox()
			table.insert(blockedCircles, { Position = cf.Position, Radius = math.max(size.X, size.Z) / 2 + 3 })
		end
	end
end

local function isOpenGround(pos: Vector3): boolean
	for _, circle in blockedCircles do
		local flat = Vector3.new(pos.X - circle.Position.X, 0, pos.Z - circle.Position.Z)
		if flat.Magnitude < circle.Radius then
			return false
		end
	end
	for _, box in blockedBoxes do
		local localPos = box.CFrame:PointToObjectSpace(pos)
		if math.abs(localPos.X) <= box.Half.X and math.abs(localPos.Z) <= box.Half.Z then
			return false
		end
	end
	for model in wild do
		local base = model:GetAttribute("BaseCFrame")
		if typeof(base) == "CFrame" and (Vector3.new(base.X, pos.Y, base.Z) - pos).Magnitude < 8 then
			return false
		end
	end
	return true
end

local function findSpot(): Vector3?
	for _ = 1, 40 do
		local pos = Vector3.new(rng:NextNumber(-groundHalf, groundHalf), groundTop, rng:NextNumber(-groundHalf, groundHalf))
		if isOpenGround(pos) then
			return pos
		end
	end
	return nil
end

local function removeWild(model: Model)
	wild[model] = nil
	if model.Parent then
		model:Destroy()
	end
end

local function collect(player: Player, model: Model)
	local info = wild[model]
	if not info then
		return -- someone else got it first, or it already disappeared
	end
	-- Check the player is really standing next to it
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local base = model:GetAttribute("BaseCFrame")
	if not (root and root:IsA("BasePart") and typeof(base) == "CFrame") then
		return
	end
	if (root.Position - base.Position).Magnitude > SpawnConfig.CollectDistance + 6 then
		return
	end
	if not BlobService.GetFreeSlotIndex(player) then
		notify(player, "Your plot is full! Merge blobs to make room.", Color3.fromRGB(255, 120, 120))
		return
	end

	removeWild(model) -- remove first so nobody else can collect it
	local record, problem = BlobService.SpawnBlob(player, info.Level)
	if not record then
		warn("[Merge a Blob] Collect failed for", player.Name, problem)
		return
	end
	local data = BlobConfig.Get(info.Level)
	if data then
		notify(player, "You caught a " .. data.Name .. "! " .. data.Emoji, BlobConfig.RarityColors[data.Rarity])
	end
end

-- Spawns one wild blob. Returns the model, or nil if no open spot was found.
function WildBlobService.SpawnOne(level: number?): Model?
	local chosen = level or SpawnConfig.RollLevel(rng)
	local spot = findSpot()
	if not spot then
		return nil
	end
	local data = BlobConfig.Get(chosen)
	if not data then
		return nil
	end

	local model = BlobModelGenerator.Build(chosen)
	model.Name = "Wild_" .. data.Name:gsub(" ", "")
	model:SetAttribute("BlobId", "Wild_" .. HttpService:GenerateGUID(false))
	model:SetAttribute("Wild", true)
	local base = CFrame.new(spot + Vector3.new(0, BlobModelGenerator.GetHalfHeight(chosen), 0))
		* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	model:PivotTo(base)
	model:SetAttribute("BaseCFrame", base)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CollectPrompt"
	prompt.ActionText = "Collect"
	prompt.ObjectText = "Lv." .. chosen .. " " .. data.Name
	prompt.MaxActivationDistance = SpawnConfig.CollectDistance
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = model.PrimaryPart
	prompt.Triggered:Connect(function(player)
		collect(player, model)
	end)

	wild[model] = { Level = chosen }
	model.Parent = folder

	task.delay(SpawnConfig.Lifetime, function()
		if wild[model] then
			removeWild(model)
		end
	end)

	if chosen >= SpawnConfig.AnnounceFromLevel then
		notify(nil, "A wild " .. data.Name .. " " .. data.Emoji .. " appeared somewhere on the island!", BlobConfig.RarityColors[data.Rarity])
	end
	return model
end

function WildBlobService.Count(): number
	local count = 0
	for _ in wild do
		count += 1
	end
	return count
end

-- Starts the spawn loop. Fills half the island straight away.
function WildBlobService.Start()
	if running or not SpawnConfig.Enabled then
		return
	end
	running = true
	for _ = 1, math.floor(SpawnConfig.MaxWildBlobs / 2) do
		WildBlobService.SpawnOne()
	end
	task.spawn(function()
		while running do
			task.wait(SpawnConfig.SpawnInterval)
			if #Players:GetPlayers() > 0 and WildBlobService.Count() < SpawnConfig.MaxWildBlobs then
				WildBlobService.SpawnOne()
			end
		end
	end)
end

return WildBlobService
]==])
writeScript(server, "Script", "GameServer", [==[
-- GameServer (Script)
-- Location: ServerScriptService > Server > GameServer
-- Starts the server side of the game and handles players joining and leaving.
-- Phase 2: plot ownership, starting blobs and wild blobs around the island.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local EconomyConfig = require(Shared:WaitForChild("EconomyConfig"))

local Services = script.Parent:WaitForChild("Services")
local PlotService = require(Services:WaitForChild("PlotService"))
local BlobService = require(Services:WaitForChild("BlobService"))
local WildBlobService = require(Services:WaitForChild("WildBlobService"))

local TAG = "[Merge a Blob]"

-- TESTING ONLY: set to true to get one blob of every level (1 to 15) when you
-- press Play in Studio, so you can see all the designs. Has no effect in a live game.
local DEBUG_SHOW_ALL_BLOBS = false

PlotService.Init()
WildBlobService.Init()

local function onPlayerAdded(player: Player)
	local plot = PlotService.AssignPlot(player)
	if not plot then
		warn(TAG, "No free plot for", player.Name)
		player:Kick("Sorry, this server is full. Please join another server.")
		return
	end

	-- Phase 5 will load saved blobs here. New players start with
	-- EconomyConfig.StartingBlobs (empty by default: they catch wild blobs instead).
	local levels = EconomyConfig.StartingBlobs
	if DEBUG_SHOW_ALL_BLOBS and RunService:IsStudio() then
		levels = {}
		for level = 1, BlobConfig.MaxLevel do
			table.insert(levels, level)
		end
	end
	for _, level in levels do
		local _, problem = BlobService.SpawnBlob(player, level)
		if problem then
			warn(TAG, "Could not give", player.Name, "a Level", level, "blob:", problem)
		end
	end

	print(TAG, string.format("%s owns %s with %d blob(s).", player.Name, plot.Name, BlobService.CountBlobs(player)))
end

local function onPlayerRemoving(player: Player)
	BlobService.ClearPlayer(player)
	PlotService.ReleasePlot(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
-- Players who joined before this script finished loading (common in Studio)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

WildBlobService.Start()

print(TAG, "Phase 2 server ready:", #PlotService.GetAllPlots(), "plots,", WildBlobService.Count(), "wild blobs.")
]==])
local controllers = folder(client, "Controllers")
writeScript(controllers, "ModuleScript", "BlobAnimator", [==[
-- BlobAnimator (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > BlobAnimator
-- Makes every blob near the camera gently bounce and squish. Runs only on
-- each player's own computer, so it costs the server nothing.

local RunService = game:GetService("RunService")

local BlobAnimator = {}

local MAX_DISTANCE = 140 -- blobs further away than this stay still
local BOUNCE_HEIGHT = 0.5
local BOUNCE_SPEED = 2.4

local blobs: { [Model]: number } = {} -- model -> random phase so blobs don't bounce in sync

local function track(instance: Instance)
	if instance:IsA("Model") and instance:GetAttribute("BlobId") then
		blobs[instance] = math.random() * math.pi * 2
	end
end

local function untrack(instance: Instance)
	blobs[instance :: Model] = nil
end

local function step()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local camPos = camera.CFrame.Position
	local t = os.clock()
	local rainbow = Color3.fromHSV((t * 0.15) % 1, 0.55, 1)

	for model, phase in blobs do
		local base = model:GetAttribute("BaseCFrame")
		local body = model.PrimaryPart
		if typeof(base) ~= "CFrame" or not body then
			continue
		end
		if (base.Position - camPos).Magnitude > MAX_DISTANCE then
			continue
		end
		local wave = t * BOUNCE_SPEED + phase
		local hop = math.abs(math.sin(wave)) * BOUNCE_HEIGHT
		local sway = math.sin(wave * 0.5) * math.rad(6)
		model:PivotTo(base * CFrame.new(0, hop, 0) * CFrame.Angles(0, sway, 0))

		if model:GetAttribute("Rainbow") then
			body.Color = rainbow
		end
		if model:GetAttribute("Glitch") then
			body.Transparency = if math.random() < 0.04 then 0.6 else 0
		end
	end
end

function BlobAnimator.Start()
	local map = workspace:WaitForChild("Map")
	-- Blobs on plots, and wild blobs around the island
	for _, container in { map:WaitForChild("Plots"), map:WaitForChild("WildBlobs") } do
		for _, descendant in container:GetDescendants() do
			track(descendant)
		end
		container.DescendantAdded:Connect(track)
		container.DescendantRemoving:Connect(untrack)
		-- Blob attributes can arrive a moment after the model itself
		container.DescendantAdded:Connect(function(instance)
			if instance:IsA("Model") and not instance:GetAttribute("BlobId") then
				instance:GetAttributeChangedSignal("BlobId"):Once(function()
					track(instance)
				end)
			end
		end)
	end
	RunService.RenderStepped:Connect(step)
end

return BlobAnimator
]==])
writeScript(controllers, "ModuleScript", "NotificationController", [==[
-- NotificationController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > NotificationController
-- Shows short messages at the top of the screen when the server sends them
-- through ReplicatedStorage > Remotes > Notify. Phase 4 restyles this.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local NotificationController = {}

local MAX_VISIBLE = 4
local SHOW_SECONDS = 3.5

local holder: Frame

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Notifications"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	holder = Instance.new("Frame")
	holder.Name = "Holder"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position = UDim2.new(0.5, 0, 0, 12)
	holder.Size = UDim2.new(0.9, 0, 0.4, 0)
	holder.Parent = gui

	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = Vector2.new(520, math.huge)
	constraint.Parent = holder

	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = holder
end

function NotificationController.Show(text: string, color: Color3?)
	if not holder then
		return
	end
	local toasts = {}
	for _, child in holder:GetChildren() do
		if child:IsA("TextLabel") then
			table.insert(toasts, child)
		end
	end
	if #toasts >= MAX_VISIBLE then
		toasts[1]:Destroy()
	end

	local toast = Instance.new("TextLabel")
	toast.Name = "Toast"
	toast.LayoutOrder = math.floor(os.clock() * 1000)
	toast.Size = UDim2.new(1, 0, 0, 44)
	toast.BackgroundColor3 = Color3.fromRGB(30, 30, 45)
	toast.BackgroundTransparency = 0.15
	toast.Font = Enum.Font.FredokaOne
	toast.TextScaled = true
	toast.Text = text
	toast.TextColor3 = color or Color3.new(1, 1, 1)
	toast.TextTransparency = 1

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = toast
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingBottom = UDim.new(0, 6)
	padding.Parent = toast
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = toast.TextColor3
	stroke.Thickness = 2
	stroke.Parent = toast

	toast.Parent = holder
	TweenService:Create(toast, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()
	task.delay(SHOW_SECONDS, function()
		if toast.Parent then
			local fade = TweenService:Create(toast, TweenInfo.new(0.4), { TextTransparency = 1, BackgroundTransparency = 1 })
			fade:Play()
			fade.Completed:Wait()
			toast:Destroy()
		end
	end)
end

function NotificationController.Start()
	build()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent
	remote.OnClientEvent:Connect(function(text, color)
		if type(text) == "string" then
			NotificationController.Show(text, if typeof(color) == "Color3" then color else nil)
		end
	end)
end

return NotificationController
]==])
writeScript(client, "LocalScript", "ClientMain", [==[
-- ClientMain (LocalScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > ClientMain
-- Starts every client controller. Later phases add the UIController here.

local Controllers = script.Parent:WaitForChild("Controllers")
local BlobAnimator = require(Controllers:WaitForChild("BlobAnimator"))
local NotificationController = require(Controllers:WaitForChild("NotificationController"))

NotificationController.Start()
BlobAnimator.Start()

print("[Merge a Blob] Client ready (Phase 2).")
]==])

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
print(TAG, "Done! Press Play to test.")
