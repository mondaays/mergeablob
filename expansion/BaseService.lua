-- BaseService (ModuleScript)
-- Location: ServerScriptService > Server > Services > BaseService
-- Builds each player plot as a personal blob ranch, from the layout in
-- BaseConfig. Since the world expansion a ranch grows in five tiers with
-- Ranch Size (the PlotCapacity upgrade, counted in habitats):
--   Starter           160 x 160,  4 habitats   house, plaza fountain, Fusion Lab,
--                                              food garden, nursery, gem market,
--                                              garage, gate
--   Expanded          220 x 220,  8 habitats   + storage shed and silo
--   Advanced          280 x 280, 12 habitats   + Blob Exchange terminal, second garden
--   Expert            340 x 340, 15 habitats   + Workshop, habitat garden
--   Master Sanctuary  400 x 400, 18 habitats   + grand fountain
-- The habitats themselves (floors, energy walls, signs) are built by
-- RanchService, the gem baskets by GemService and the garden beds by
-- FeedingService; this module builds everything around them and moves the
-- plot's slots, pads, spawn and sign onto the layout.
-- Unowned plots show a Starter ranch. Owned ranches also show the next tier
-- as glowing locked platforms.
--
-- Prompts it makes: NurseryPrompt and FusionLabPrompt (opened by
-- MeadowsController), WorkshopPrompt (WorkshopController) and SellGemsPrompt
-- (handled here: sells the owner's gem bag). The garage and the Exchange
-- terminal carry the parts later phases use (VehicleSpawn, ExchangeTerminal).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BaseConfig = require(Shared:WaitForChild("BaseConfig"))

local Services = script.Parent
local PlotService = require(Services:WaitForChild("PlotService"))
local GemService = require(Services:WaitForChild("GemService"))

local NotifyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local BaseService = {}

local G = BaseConfig.FloorY - 0.5 -- terrain top in plot space (1.5)

local CREAM = Color3.fromRGB(250, 238, 212)
local PATH = Color3.fromRGB(244, 226, 192)
local ORANGE = Color3.fromRGB(255, 150, 60)
local ORANGE_DARK = Color3.fromRGB(228, 118, 45)
local MINT = Color3.fromRGB(140, 228, 196)
local PINK = Color3.fromRGB(255, 172, 205)
local LAVENDER = Color3.fromRGB(198, 172, 255)
local SKY = Color3.fromRGB(150, 222, 255)
local GLASS = Color3.fromRGB(175, 232, 255)
local WOOD = Color3.fromRGB(165, 112, 70)
local LEAF = { MINT, PINK, LAVENDER, Color3.fromRGB(255, 214, 140) }

local rebuildQueued: { [Model]: boolean } = {}

-- Solid pieces (everything else is walk-through decoration)
local SOLID = {
	HouseBody = true, HouseEnd = true, Door = true, LabWall = true, Chamber = true, MarketMachine = true,
	MarketCounter = true, NurseryHut = true, Shed = true, Silo = true, Workshop = true, FountainBasin = true,
	GatePillar = true, Trunk = true, LampPost = true, GarageBody = true, TerminalBody = true,
}

----------------------------------------------------------------------
-- Part helpers (everything is in the plot's own space)
----------------------------------------------------------------------

type Builder = {
	pivot: CFrame,
	folder: Instance,
	at: (x: number, y: number, z: number) -> CFrame,
	paths: { { number } }, -- path rects {x, z, w, d}, kept clear of landscaping
}

local function newPart(b: Builder, name: string, size: Vector3, cf: CFrame, color: Color3, props: { [string]: any }?): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	p.Size = size
	p.CFrame = cf
	p.Color = color
	if props then
		for k, v in props do
			(p :: any)[k] = v
		end
	end
	if SOLID[name] then
		p.CanCollide = true
		p.CanQuery = true
	end
	p.Parent = b.folder
	return p
end

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- turns a cylinder's axis from X to Y
local ALONG_Z = CFrame.Angles(0, math.rad(90), 0) -- turns a cylinder's axis from X to Z

-- Flat block on the ground (paths, pads), top at G + height
local function slab(b: Builder, name: string, x: number, z: number, w: number, d: number, height: number, color: Color3, material: Enum.Material?)
	if name == "Path" then
		table.insert(b.paths, { x, z, w, d })
	end
	return newPart(b, name, Vector3.new(w, 0.4, d), b.at(x, G + height - 0.2, z), color, { Material = material or Enum.Material.SmoothPlastic })
end

-- Flat disc on the ground, top at G + height
local function disc(b: Builder, name: string, x: number, z: number, diameter: number, height: number, color: Color3, props: { [string]: any }?)
	local p = newPart(b, name, Vector3.new(0.4, diameter, diameter), b.at(x, G + height - 0.2, z) * UPRIGHT, color, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Upright cylinder standing on the ground
local function column(b: Builder, name: string, x: number, z: number, diameter: number, height: number, color: Color3, props: { [string]: any }?, base: number?)
	local p = newPart(b, name, Vector3.new(height, diameter, diameter), b.at(x, G + (base or 0) + height / 2, z) * UPRIGHT, color, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function ball(b: Builder, name: string, x: number, y: number, z: number, diameter: number, color: Color3, props: { [string]: any }?)
	local p = newPart(b, name, Vector3.new(diameter, diameter, diameter), b.at(x, G + y, z), color, props)
	p.Shape = Enum.PartType.Ball
	return p
end

local function label(parent: BasePart, text: string, size: UDim2, offsetY: number, maxDistance: number?): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = size
	gui.StudsOffsetWorldSpace = Vector3.new(0, offsetY, 0)
	gui.MaxDistance = maxDistance or 90
	gui.LightInfluence = 0
	gui.Adornee = parent
	local t = Instance.new("TextLabel")
	t.Name = "Text"
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Text = text
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.fromRGB(40, 30, 50)
	stroke.Parent = t
	t.Parent = gui
	gui.Parent = parent
	return t
end

local function prompt(parent: BasePart, name: string, action: string, object: string): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.Name = name
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = 0
	p.MaxActivationDistance = 12
	p.RequiresLineOfSight = false
	p.Parent = parent
	return p
end

local function light(parent: BasePart, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
end

----------------------------------------------------------------------
-- Pieces
----------------------------------------------------------------------

-- A pastel tree: trunk and two round crowns
local function tree(b: Builder, x: number, z: number, seed: number)
	local rng = Random.new(seed)
	local h = rng:NextNumber(5, 7)
	column(b, "Trunk", x, z, 1.1, h, WOOD, { Material = Enum.Material.Wood })
	local leaf = LEAF[rng:NextInteger(1, #LEAF)]
	ball(b, "Crown", x, h + 0.8, z, rng:NextNumber(4.6, 5.6), leaf)
	ball(b, "Crown", x + rng:NextNumber(-1, 1), h + 2.6, z + rng:NextNumber(-1, 1), rng:NextNumber(3, 3.8), leaf:Lerp(Color3.new(1, 1, 1), 0.25))
end

-- A small cluster of flowers
local function flowers(b: Builder, x: number, z: number, seed: number)
	local rng = Random.new(seed)
	for i = 1, 5 do
		local fx, fz = x + rng:NextNumber(-1.6, 1.6), z + rng:NextNumber(-1.6, 1.6)
		newPart(b, "Stem", Vector3.new(0.15, 0.7, 0.15), b.at(fx, G + 0.35, fz), Color3.fromRGB(80, 160, 70))
		ball(b, "Flower", fx, 0.8, fz, 0.6, LEAF[(i + seed) % #LEAF + 1])
	end
end

local function rock(b: Builder, x: number, z: number, size: number, seed: number)
	local rng = Random.new(seed)
	newPart(b, "Rock", Vector3.new(size, size * 0.6, size * 0.8), b.at(x, G + size * 0.2, z) * CFrame.Angles(0, rng:NextNumber(0, 3), rng:NextNumber(-0.2, 0.2)), Color3.fromRGB(196, 192, 205), { Material = Enum.Material.Slate })
end

-- A lamp post with a glowing round top
local function lamp(b: Builder, x: number, z: number)
	column(b, "LampPost", x, z, 0.35, 4.2, ORANGE_DARK)
	local bulb = ball(b, "LampBulb", x, 4.6, z, 1.1, Color3.fromRGB(255, 240, 190), { Material = Enum.Material.Neon })
	light(bulb, Color3.fromRGB(255, 220, 160), 12, 0.8)
end

-- Low cream curb around a stage, with orange corner posts and a gate gap
local function curb(b: Builder, half: number, front: number, back: number)
	local gate = BaseConfig.Spots.Gate.W / 2
	local function wall(x: number, z: number, w: number, d: number)
		newPart(b, "Curb", Vector3.new(w, 0.9, d), b.at(x, G + 0.45, z), CREAM)
	end
	wall(-(half + gate) / 2, front, half - gate, 1)
	wall((half + gate) / 2, front, half - gate, 1)
	wall(0, back, half * 2, 1)
	wall(-half, (front + back) / 2, 1, back - front)
	wall(half, (front + back) / 2, 1, back - front)
	for _, c in { { -half, front }, { half, front }, { -half, back }, { half, back } } do
		column(b, "CornerPost", c[1], c[2], 1.8, 1.8, ORANGE)
		ball(b, "CornerCap", c[1], 2, c[2], 1.5, CREAM)
	end
end

local function gateArch(b: Builder, plot: Model)
	local s = BaseConfig.Spots.Gate
	for _, side in { -1, 1 } do
		column(b, "GatePillar", side * (s.W / 2 + 0.6), s.Z, 2, 9, ORANGE)
		ball(b, "GatePillarCap", side * (s.W / 2 + 0.6), 9.6, s.Z, 2.4, CREAM)
	end
	-- the plot's sign (owner name) becomes the arch's board
	local sign = plot:FindFirstChild("Sign")
	if sign and sign:IsA("Model") then
		for _, p in sign:GetChildren() do
			if p:IsA("BasePart") then
				p.Transparency = if p.Name == "SignPost" then 1 else 0
				p.CanCollide = false
			end
		end
		local board = sign:FindFirstChild("Board")
		if board and board:IsA("BasePart") then
			board.Size = Vector3.new(s.W + 2, 3.2, 0.8)
			board.CFrame = b.at(0, G + 8.2, s.Z)
			board.Color = CREAM
			board.Material = Enum.Material.SmoothPlastic
		end
	end
	-- round blob emblem on top of the arch
	local emblem = ball(b, "GateEmblem", 0, 11.2, s.Z, 2.6, MINT)
	ball(b, "EmblemEye", -0.5, 11.5, s.Z - 1.15, 0.45, Color3.fromRGB(40, 35, 50))
	ball(b, "EmblemEye", 0.5, 11.5, s.Z - 1.15, 0.45, Color3.fromRGB(40, 35, 50))
	light(emblem, MINT, 10, 0.6)
end

local function house(b: Builder)
	local s = BaseConfig.Spots.House
	local x, z = s.X, s.Z
	local front = z - s.D / 2
	-- body with rounded ends
	newPart(b, "HouseBody", Vector3.new(s.W - 9, 8, s.D - 2), b.at(x, G + 4, z), CREAM)
	for _, side in { -1, 1 } do
		column(b, "HouseEnd", x + side * (s.W / 2 - 4.5), z, s.D - 2, 8, CREAM)
	end
	-- rounded orange roof with domed ends
	local roof = newPart(b, "HouseRoof", Vector3.new(s.W - 6, s.D - 1.6, s.D - 1.6), b.at(x, G + 8, z), ORANGE)
	roof.Shape = Enum.PartType.Cylinder
	for _, side in { -1, 1 } do
		ball(b, "HouseDome", x + side * (s.W / 2 - 4.5), 8, z, s.D - 1.6, ORANGE)
	end
	newPart(b, "RoofTrim", Vector3.new(s.W - 9, 0.5, s.D - 1.4), b.at(x, G + 8, z), ORANGE_DARK)
	-- curved windows
	for _, wx in { -8.5, -4, 4, 8.5 } do
		local w = newPart(b, "Window", Vector3.new(0.3, 2.8, 2.8), b.at(x + wx, G + 4.6, front + 0.85) * ALONG_Z, GLASS, { Material = Enum.Material.Glass, Transparency = 0.15, Reflectance = 0.2 })
		w.Shape = Enum.PartType.Cylinder
		local frame = newPart(b, "WindowFrame", Vector3.new(0.2, 3.4, 3.4), b.at(x + wx, G + 4.6, front + 0.95) * ALONG_Z, ORANGE_DARK)
		frame.Shape = Enum.PartType.Cylinder
	end
	-- round-topped door
	newPart(b, "Door", Vector3.new(3.2, 4, 0.4), b.at(x, G + 2, front + 0.8), WOOD, { Material = Enum.Material.Wood })
	local arch = newPart(b, "DoorArch", Vector3.new(0.4, 3.2, 3.2), b.at(x, G + 4, front + 0.8) * ALONG_Z, WOOD, { Material = Enum.Material.Wood })
	arch.Shape = Enum.PartType.Cylinder
	slab(b, "DoorStep", x, front - 0.6, 5, 1.6, 0.35, CREAM)
	-- blob emblem above the door
	local emblem = ball(b, "HouseEmblem", x, 7.4, front + 0.6, 2.6, MINT)
	ball(b, "EmblemEye", x - 0.5, 7.7, front - 0.6, 0.45, Color3.fromRGB(40, 35, 50))
	ball(b, "EmblemEye", x + 0.5, 7.7, front - 0.6, 0.45, Color3.fromRGB(40, 35, 50))
	light(emblem, MINT, 12, 0.5)
	-- chimney
	column(b, "Chimney", x + 7, z + 2, 1.8, 3.5, ORANGE_DARK, nil, 11)
	label(emblem, "🏡 Ranch House", UDim2.fromScale(10, 1.6), 7.5, 70)
end

local function plaza(b: Builder)
	local s = BaseConfig.Spots.Plaza
	disc(b, "Plaza", s.X, s.Z, s.W + 2, 0.32, PATH)
	column(b, "FountainBasin", s.X, s.Z, 7, 1.2, CREAM)
	disc(b, "FountainWater", s.X, s.Z, 6, 1.3, SKY, { Material = Enum.Material.Glass, Transparency = 0.2 })
	column(b, "FountainPillar", s.X, s.Z, 1, 1.8, CREAM, nil, 1.2)
	local blob = ball(b, "FountainBlob", s.X, 3.8, s.Z, 2.2, Color3.fromRGB(120, 225, 255), { Material = Enum.Material.Neon, Transparency = 0.15 })
	local water = Instance.new("ParticleEmitter")
	water.Color = ColorSequence.new(Color3.fromRGB(190, 240, 255))
	water.Size = NumberSequence.new(0.35, 0.1)
	water.Transparency = NumberSequence.new(0.2, 1)
	water.Lifetime = NumberRange.new(0.8, 1.1)
	water.Rate = 18
	water.Speed = NumberRange.new(5, 7)
	water.SpreadAngle = Vector2.new(25, 25)
	water.Acceleration = Vector3.new(0, -14, 0)
	water.EmissionDirection = Enum.NormalId.Top
	water.Parent = blob
end

local function fusionLab(b: Builder)
	local s = BaseConfig.Spots.FusionLab
	slab(b, "LabFloor", s.X, s.Z, s.W, s.D, 0.35, Color3.fromRGB(226, 220, 240))
	-- back wall with a rounded top
	newPart(b, "LabWall", Vector3.new(s.W - 2, 6, 1.4), b.at(s.X, G + 3, s.Z + s.D / 2 - 1.2), CREAM)
	local top = newPart(b, "LabWallTop", Vector3.new(s.W - 2, 2.4, 2.4), b.at(s.X, G + 6, s.Z + s.D / 2 - 1.2), LAVENDER)
	top.Shape = Enum.PartType.Cylinder
	-- two glowing chambers
	for i, side in { -1, 1 } do
		local cx = s.X + side * 5.5
		local glow = if i == 1 then Color3.fromRGB(255, 120, 210) else Color3.fromRGB(110, 220, 255)
		column(b, "ChamberBase", cx, s.Z + 0.5, 5, 0.8, ORANGE, nil, 0.3)
		column(b, "Chamber", cx, s.Z + 0.5, 4.2, 5, GLASS, { Material = Enum.Material.Glass, Transparency = 0.55 }, 1.1)
		column(b, "ChamberCap", cx, s.Z + 0.5, 5, 0.8, ORANGE, nil, 6.1)
		local core = ball(b, "ChamberCore", cx, 3.6, s.Z + 0.5, 2.2, glow, { Material = Enum.Material.Neon })
		light(core, glow, 12, 1)
	end
	-- console between the chambers
	local console = newPart(b, "LabConsole", Vector3.new(3, 2.6, 2), b.at(s.X, G + 1.6, s.Z - 1.5), ORANGE_DARK)
	newPart(b, "LabScreen", Vector3.new(2.4, 1.2, 0.2), b.at(s.X, G + 2.6, s.Z - 2.55) * CFrame.Angles(math.rad(-20), 0, 0), Color3.fromRGB(120, 255, 200), { Material = Enum.Material.Neon })
	prompt(console, "FusionLabPrompt", "Fuse blobs", "Fusion Lab")
	label(console, "🧪 Fusion Lab", UDim2.fromScale(9, 1.5), 6.5, 70)
end

local function garden(b: Builder)
	local s = BaseConfig.Spots.Garden
	local hx, hz = s.W / 2, s.D / 2
	-- low wooden frame (FeedingService puts the beds inside)
	for _, side in { -1, 1 } do
		newPart(b, "GardenRail", Vector3.new(s.W, 0.7, 0.5), b.at(s.X, G + 0.35, s.Z + side * hz), WOOD, { Material = Enum.Material.Wood })
		newPart(b, "GardenRail", Vector3.new(0.5, 0.7, s.D), b.at(s.X + side * hx, G + 0.35, s.Z), WOOD, { Material = Enum.Material.Wood })
	end
	local post = column(b, "GardenSignPost", s.X + hx - 1, s.Z - hz, 0.4, 3, WOOD)
	label(post, "🥕 Food Garden", UDim2.fromScale(9, 1.5), 3, 70)
	flowers(b, s.X - hx - 1.6, s.Z - hz + 1, 11)
end

local function nursery(b: Builder)
	local s = BaseConfig.Spots.Nursery
	local hut = newPart(b, "NurseryHut", Vector3.new(10, 4.6, 5.5), b.at(s.X - 3, G + 2.3, s.Z + 0.5), Color3.fromRGB(255, 226, 236))
	local roof = newPart(b, "NurseryRoof", Vector3.new(11, 6.2, 6.2), b.at(s.X - 3, G + 4.6, s.Z + 0.5), PINK)
	roof.Shape = Enum.PartType.Cylinder
	local door = newPart(b, "NurseryDoor", Vector3.new(0.3, 3, 3), b.at(s.X - 3, G + 1.6, s.Z - 2.3) * ALONG_Z, Color3.fromRGB(255, 190, 120))
	door.Shape = Enum.PartType.Cylinder
	-- a nest of pastel eggs
	column(b, "Nest", s.X + 6, s.Z, 4, 0.8, WOOD, { Material = Enum.Material.Wood })
	for i, c in { MINT, SKY, LAVENDER } do
		local egg = ball(b, "Egg", s.X + 6 + (i - 2) * 1.1, 1.3, s.Z + (if i == 2 then 0.6 else -0.3), 1.2, c)
		egg.Size = Vector3.new(1.1, 1.5, 1.1)
	end
	prompt(hut, "NurseryPrompt", "Open Nursery", "Blob Nursery")
	label(hut, "🥚 Nursery", UDim2.fromScale(8, 1.4), 5.5, 70)
end

local function gemMarket(b: Builder)
	local s = BaseConfig.Spots.GemMarket
	local machine = newPart(b, "MarketMachine", Vector3.new(6, 5, 4), b.at(s.X + 3, G + 2.5, s.Z + 1), Color3.fromRGB(100, 200, 210))
	local cap = newPart(b, "MarketTop", Vector3.new(6.4, 4.4, 4.4), b.at(s.X + 3, G + 5, s.Z + 1), ORANGE)
	cap.Shape = Enum.PartType.Cylinder
	newPart(b, "MarketSlot", Vector3.new(3.4, 1.4, 0.2), b.at(s.X + 3, G + 3, s.Z - 1.05), Color3.fromRGB(40, 50, 70))
	local gem = newPart(b, "MarketGem", Vector3.new(1.6, 2.4, 1.6), b.at(s.X + 3, G + 8.2, s.Z + 1) * CFrame.Angles(0, math.rad(45), 0), Color3.fromRGB(150, 240, 255), { Material = Enum.Material.Neon })
	light(gem, Color3.fromRGB(150, 240, 255), 12, 0.9)
	newPart(b, "MarketCounter", Vector3.new(7, 2.2, 2.2), b.at(s.X - 4.5, G + 1.1, s.Z + 0.5), CREAM)
	for i = 1, 3 do
		newPart(b, "CounterGem", Vector3.new(0.6, 0.9, 0.6), b.at(s.X - 6.5 + i * 1.4, G + 2.65, s.Z + 0.5), LEAF[i], { Material = Enum.Material.Neon })
	end
	prompt(machine, "SellGemsPrompt", "Sell gems", "Gem Market")
	label(machine, "💎 Gem Market", UDim2.fromScale(9, 1.5), 6.5, 70)
end

local function storage(b: Builder, s: { [string]: number })
	newPart(b, "Shed", Vector3.new(9, 5, 8), b.at(s.X, G + 2.5, s.Z), CREAM)
	local roof = newPart(b, "ShedRoof", Vector3.new(10, 6, 6), b.at(s.X, G + 5, s.Z), ORANGE)
	roof.Shape = Enum.PartType.Cylinder
	newPart(b, "ShedDoor", Vector3.new(3, 3.6, 0.3), b.at(s.X, G + 1.8, s.Z - 4.05), WOOD, { Material = Enum.Material.Wood })
	for i = 1, 3 do
		newPart(b, "Crate", Vector3.new(1.8, 1.8, 1.8), b.at(s.X - 5.5 + (i - 1) * 0.6, G + 0.9 + (if i == 3 then 1.8 else 0), s.Z - 5 + (i - 1) * 1.9 * (if i == 3 then 0 else 1)), WOOD, { Material = Enum.Material.WoodPlanks })
	end
end

local function silo(b: Builder)
	local s = BaseConfig.Spots.Silo
	column(b, "Silo", s.X, s.Z, 7, 11, CREAM)
	for _, y in { 3, 7 } do
		column(b, "SiloBand", s.X, s.Z, 7.3, 0.5, ORANGE, nil, y)
	end
	ball(b, "SiloDome", s.X, 11, s.Z, 7, ORANGE)
	column(b, "SiloChute", s.X - 4, s.Z, 1.2, 4, ORANGE_DARK, nil, 1)
end

local function workshop(b: Builder)
	local s = BaseConfig.Spots.Workshop
	local body = newPart(b, "Workshop", Vector3.new(10, 7, 15), b.at(s.X, G + 3.5, s.Z), Color3.fromRGB(240, 220, 190))
	local roof = newPart(b, "WorkshopRoof", Vector3.new(16, 9, 9), b.at(s.X, G + 7, s.Z) * ALONG_Z, ORANGE)
	roof.Shape = Enum.PartType.Cylinder
	-- big door facing the ranch (+X side for the left workshop)
	local side = if s.X < 0 then 1 else -1
	newPart(b, "WorkshopDoor", Vector3.new(0.3, 5, 6), b.at(s.X + side * 5.05, G + 2.5, s.Z), WOOD, { Material = Enum.Material.Wood })
	local gear = newPart(b, "WorkshopGear", Vector3.new(0.6, 4, 4), b.at(s.X + side * 5.3, G + 8, s.Z), Color3.fromRGB(255, 200, 90), { Material = Enum.Material.Neon })
	gear.Shape = Enum.PartType.Cylinder
	column(b, "WorkshopChimney", s.X - side * 2, s.Z + 4, 1.6, 4, ORANGE_DARK, nil, 9)
	prompt(body, "WorkshopPrompt", "Open Workshop", "Workshop")
	label(gear, "🔨 Workshop", UDim2.fromScale(9, 1.5), 4, 80)
end

local function habitatGarden(b: Builder)
	local s = BaseConfig.Spots.HabitatGarden
	disc(b, "PondRim", s.X, s.Z, 11, 0.4, CREAM)
	disc(b, "Pond", s.X, s.Z, 9.6, 0.5, SKY, { Material = Enum.Material.Glass, Transparency = 0.2 })
	for i = 1, 3 do
		local pad = disc(b, "LilyPad", s.X + math.cos(i * 2.1) * 2.6, s.Z + math.sin(i * 2.1) * 2.6, 1.6, 0.6, Color3.fromRGB(110, 200, 100))
		pad.Size = Vector3.new(0.1, 1.6, 1.6)
	end
	rock(b, s.X - 4, s.Z + 7, 2.4, 3)
	rock(b, s.X + 3, s.Z - 7, 1.8, 4)
	tree(b, s.X + 3, s.Z + 7.5, 61)
	tree(b, s.X - 3, s.Z - 7.5, 62)
	flowers(b, s.X - 5, s.Z - 4, 63)
end

-- Garage: a rounded hangar with a big door facing the gate. Vehicles appear
-- on its VehicleSpawn pad (Phase 4).
local function garage(b: Builder)
	local s = BaseConfig.Spots.Garage
	local front = s.Z - s.D / 2
	slab(b, "GarageFloor", s.X, s.Z, s.W, s.D, 0.35, Color3.fromRGB(210, 210, 222))
	local body = newPart(b, "GarageBody", Vector3.new(s.W - 2, 7, s.D - 4), b.at(s.X, G + 3.5, s.Z + 1.5), CREAM)
	local roof = newPart(b, "GarageRoof", Vector3.new(s.W - 1, s.D - 3, s.D - 3), b.at(s.X, G + 7, s.Z + 1.5), ORANGE)
	roof.Shape = Enum.PartType.Cylinder
	newPart(b, "GarageDoor", Vector3.new(s.W - 8, 5.6, 0.3), b.at(s.X, G + 2.8, front + 2.4), Color3.fromRGB(120, 200, 230), { Material = Enum.Material.Glass, Transparency = 0.25 })
	for _, side in { -1, 1 } do
		newPart(b, "GarageStripe", Vector3.new(0.6, 5.6, 0.35), b.at(s.X + side * (s.W / 2 - 3.6), G + 2.8, front + 2.35), ORANGE_DARK)
	end
	local pad = slab(b, "VehicleSpawn", s.X, front - 3.5, 12, 6, 0.38, Color3.fromRGB(255, 214, 140))
	pad.CanQuery = true
	local wheel = newPart(b, "GarageSign", Vector3.new(0.5, 3.4, 3.4), b.at(s.X, G + 10.2, s.Z + 1.5 - (s.D - 4) / 2) * ALONG_Z, Color3.fromRGB(70, 70, 85))
	wheel.Shape = Enum.PartType.Cylinder
	label(wheel, "🚙 Garage", UDim2.fromScale(8, 1.4), 3, 80)
end

-- Blob Exchange terminal (Advanced tier): sell blobs from home (Phase 3)
local function exchangeTerminal(b: Builder)
	local s = BaseConfig.Spots.ExchangeTerminal
	disc(b, "TerminalPad", s.X, s.Z, s.W, 0.35, Color3.fromRGB(226, 220, 240))
	local body = column(b, "TerminalBody", s.X, s.Z, 3, 5, CREAM, nil, 0.35)
	ball(b, "TerminalCap", s.X, 5.6, s.Z, 3.2, Color3.fromRGB(110, 220, 255), { Material = Enum.Material.Neon, Transparency = 0.2 })
	newPart(b, "TerminalScreen", Vector3.new(2.6, 1.6, 0.2), b.at(s.X, G + 3.6, s.Z - 1.55) * CFrame.Angles(math.rad(-15), 0, 0), Color3.fromRGB(120, 255, 200), { Material = Enum.Material.Neon })
	body.Name = "ExchangeTerminal"
	body.CanCollide = true
	body.CanQuery = true
	label(body, "🔄 Exchange Terminal", UDim2.fromScale(10, 1.6), 5.5, 80)
end

-- Second garden (Advanced tier): flower beds and a bench
local function garden2(b: Builder)
	local s = BaseConfig.Spots.Garden2
	for i = 1, 3 do
		local z = s.Z + (i - 2) * 4.4
		slab(b, "FlowerBed", s.X, z, s.W - 4, 2.6, 0.55, Color3.fromRGB(120, 90, 60), Enum.Material.Ground)
		for k = 1, 5 do
			ball(b, "Flower", s.X - (s.W - 8) / 2 + (k - 1) * (s.W - 8) / 4, 1.1, z, 1.1, LEAF[(i + k) % #LEAF + 1])
		end
	end
	tree(b, s.X + s.W / 2 + 3, s.Z, 71)
	tree(b, s.X - s.W / 2 - 3, s.Z, 72)
end

-- Grand fountain (Master Sanctuary)
local function grandFountain(b: Builder)
	local s = BaseConfig.Spots.GrandFountain
	disc(b, "GrandPlaza", s.X, s.Z, s.W + 6, 0.32, PATH)
	column(b, "FountainBasin", s.X, s.Z, s.W - 4, 1.6, CREAM)
	disc(b, "FountainWater", s.X, s.Z, s.W - 5.2, 1.7, SKY, { Material = Enum.Material.Glass, Transparency = 0.2 })
	column(b, "FountainPillar", s.X, s.Z, 2.4, 5, CREAM, nil, 1.6)
	column(b, "FountainBowl", s.X, s.Z, 8, 0.8, ORANGE, nil, 6.6)
	local blob = ball(b, "FountainBlob", s.X, 9.6, s.Z, 4, Color3.fromRGB(255, 200, 120), { Material = Enum.Material.Neon, Transparency = 0.1 })
	light(blob, Color3.fromRGB(255, 220, 160), 24, 1)
	local water = Instance.new("ParticleEmitter")
	water.Color = ColorSequence.new(Color3.fromRGB(190, 240, 255))
	water.Size = NumberSequence.new(0.5, 0.15)
	water.Transparency = NumberSequence.new(0.2, 1)
	water.Lifetime = NumberRange.new(1, 1.4)
	water.Rate = 30
	water.Speed = NumberRange.new(7, 10)
	water.SpreadAngle = Vector2.new(35, 35)
	water.Acceleration = Vector3.new(0, -14, 0)
	water.EmissionDirection = Enum.NormalId.Top
	water.Parent = blob
	label(blob, "✨ Master Sanctuary", UDim2.fromScale(12, 2), 5, 140)
end

-- An empty corral on an unclaimed ranch (owned ranches get RanchService's corrals)
local function emptyCorral(b: Builder, n: number)
	local c = BaseConfig.Corrals[n]
	local size = BaseConfig.CorralSize
	local hx, hz = size.X / 2, size.Y / 2
	slab(b, "EmptyCorral", c.X, c.Z, size.X - 0.4, size.Y - 0.4, 0.55, Color3.fromRGB(120, 200, 95), Enum.Material.Grass)
	for _, w in { { 0, -hz, size.X, 0.25 }, { 0, hz, size.X, 0.25 }, { -hx, 0, 0.25, size.Y }, { hx, 0, 0.25, size.Y } } do
		newPart(b, "EmptyCorralWall", Vector3.new(w[3], 2.2, w[4]), b.at(c.X + w[1], G + 1.7, c.Z + w[2]), Color3.fromRGB(120, 220, 255), { Material = Enum.Material.ForceField, Transparency = 0.1 })
	end
	for _, k in { { -hx, -hz }, { hx, -hz }, { -hx, hz }, { hx, hz } } do
		column(b, "CornerPost", c.X + k[1], c.Z + k[2], 1.3, 2.8, ORANGE, nil, 0.5)
	end
end

-- Glowing locked platform for the next stage
local function lockedPlatform(b: Builder, x: number, z: number, w: number, d: number)
	newPart(b, "LockedPlatform", Vector3.new(w, 0.3, d), b.at(x, G + 0.2, z), Color3.fromRGB(120, 200, 255), { Material = Enum.Material.ForceField, Transparency = 0.2 })
end

local function lockedSign(b: Builder, x: number, z: number, text: string)
	local anchor = newPart(b, "LockedSign", Vector3.new(0.2, 0.2, 0.2), b.at(x, G + 6, z), Color3.new(1, 1, 1), { Transparency = 1 })
	local t = label(anchor, text, UDim2.fromScale(18, 3.6), 0, 140)
	t.TextColor3 = Color3.fromRGB(190, 235, 255)
end

----------------------------------------------------------------------
-- Paths
----------------------------------------------------------------------

local function paths(b: Builder, stage: number)
	local gate = BaseConfig.Spots.Gate
	local house = BaseConfig.Spots.House
	local houseFront = house.Z - house.D / 2
	-- Starter: spine from the gate to the house (through the plaza), cross
	-- paths in front of and behind the first four habitats
	slab(b, "Path", 0, (gate.Z + houseFront) / 2, 6, houseFront - gate.Z, 0.3, PATH)
	slab(b, "Path", 0, houseFront - 1.4, 72, 2.8, 0.3, PATH)
	slab(b, "Path", 0, -143, 146, 3, 0.29, PATH)
	slab(b, "Path", 0, -102.5, 146, 3, 0.29, PATH)
	if stage >= 2 then
		-- side paths out to habitats 5-8 and round the back of the house
		for _, side in { -1, 1 } do
			slab(b, "Path", side * 76, -90, 3, 160, 0.3, PATH)
		end
		slab(b, "Path", 0, -28, 155, 3, 0.3, PATH)
		slab(b, "Path", 0, -40, 4, 24, 0.3, PATH)
	end
	if stage >= 3 then
		-- back path along habitats 9-12, out to the terminal and garden 2
		slab(b, "Path", 0, 20, 155, 3, 0.31, PATH)
		for _, side in { -1, 1 } do
			slab(b, "Path", side * 76, 0, 3, 40, 0.31, PATH)
			slab(b, "Path", side * 100, -60, 48, 3, 0.3, PATH)
		end
		slab(b, "Path", 0, 4, 4, 30, 0.3, PATH)
	end
	if stage >= 4 then
		-- outer loop to the Workshop, habitat garden and habitats 13-15
		for _, side in { -1, 1 } do
			slab(b, "Path", side * 108, -10, 3, 180, 0.3, PATH)
			slab(b, "Path", side * 128, -95, 40, 3, 0.3, PATH)
		end
		slab(b, "Path", 0, 80, 219, 3, 0.31, PATH)
		slab(b, "Path", 0, 50, 4, 60, 0.31, PATH)
	end
	if stage >= 5 then
		-- grand avenue to the fountain and the last three habitats
		slab(b, "Path", 0, 140, 300, 3, 0.31, PATH)
		for _, side in { -1, 1 } do
			slab(b, "Path", side * 108, 110, 3, 60, 0.31, PATH)
		end
	end
end

----------------------------------------------------------------------
-- Landscaping
----------------------------------------------------------------------

-- Is a plot-space point clear of buildings, habitats and paths (for trees)?
local function isClear(b: Builder, stage: number, x: number, z: number, margin: number): boolean
	local hs = BaseConfig.HabitatSize
	for n, c in BaseConfig.Habitats do
		if BaseConfig.HabitatStage(n) <= stage + 1
			and math.abs(x - c.X) < hs.X / 2 + margin
			and math.abs(z - c.Z) < hs.Y / 2 + margin
		then
			return false
		end
	end
	for _, spot in BaseConfig.Spots do
		if (spot.Stage or 1) <= stage + 1 and math.abs(x - spot.X) < spot.W / 2 + margin and math.abs(z - spot.Z) < spot.D / 2 + margin then
			return false
		end
	end
	for _, r in b.paths do
		if math.abs(x - r[1]) < r[3] / 2 + margin - 1 and math.abs(z - r[2]) < r[4] / 2 + margin - 1 then
			return false
		end
	end
	return true
end

-- Trees, flowers and rocks along the inside of the curb and in open spaces,
-- lamps along the paths. Seeded by plot, so every rebuild looks the same.
local function landscape(b: Builder, stage: number, plotIndex: number)
	local def = BaseConfig.Stages[stage]
	local rng = Random.new(plotIndex * 977 + stage)
	local placed = 0
	-- a row of trees just inside the curb
	local inset = 5
	local function edge(x0: number, z0: number, x1: number, z1: number)
		local length = math.max(math.abs(x1 - x0), math.abs(z1 - z0))
		local steps = math.floor(length / 14)
		for i = 0, steps do
			local t = i / math.max(steps, 1)
			local x = x0 + (x1 - x0) * t + rng:NextNumber(-2, 2)
			local z = z0 + (z1 - z0) * t + rng:NextNumber(-2, 2)
			if isClear(b, stage, x, z, 4) then
				placed += 1
				if placed % 4 == 0 then
					flowers(b, x, z, plotIndex * 1000 + placed)
				else
					tree(b, x, z, plotIndex * 1000 + placed)
				end
			end
		end
	end
	local h, f, k = def.Half - inset, def.Front + inset, def.Back - inset
	edge(-h, f, -BaseConfig.Spots.Gate.W, f)
	edge(BaseConfig.Spots.Gate.W, f, h, f)
	edge(-h, f, -h, k)
	edge(h, f, h, k)
	edge(-h, k, h, k)
	-- scattered flowers and rocks in the open spaces
	for i = 1, 10 + stage * 8 do
		local x, z = rng:NextNumber(-h, h), rng:NextNumber(f, k)
		if isClear(b, stage, x, z, 3) then
			if i % 3 == 0 then
				rock(b, x, z, rng:NextNumber(1.2, 2.2), plotIndex * 31 + i)
			else
				flowers(b, x, z, plotIndex * 500 + i)
			end
		end
	end
	-- lamps beside the spine and the cross paths
	for _, p in { { -4.5, -190 }, { 4.5, -190 }, { -4.5, -160 }, { 4.5, -160 }, { -4.5, -120 }, { 4.5, -120 }, { -4.5, -80 }, { 4.5, -80 } } do
		lamp(b, p[1], p[2])
	end
	if stage >= 2 then
		for _, p in { { -79, -60 }, { 79, -60 }, { -79, -130 }, { 79, -130 } } do
			lamp(b, p[1], p[2])
		end
	end
	if stage >= 4 then
		for _, p in { { -111, 40 }, { 111, 40 }, { -111, -60 }, { 111, -60 } } do
			lamp(b, p[1], p[2])
		end
	end
end

----------------------------------------------------------------------
-- Arranging the plot's own parts (slots, pads, spawn) on the layout
----------------------------------------------------------------------

local function moveTo(part: Instance?, pivot: CFrame, x: number, y: number, z: number)
	if part and part:IsA("BasePart") then
		local rotation = pivot:ToObjectSpace(part.CFrame).Rotation
		part.CFrame = pivot * CFrame.new(x, y, z) * rotation
	end
end

-- Puts the slots, pads and spawn where BaseConfig says. Safe to call again.
function BaseService.Arrange(plot: Model)
	local base = plot:FindFirstChild("Base")
	if not (base and base:IsA("BasePart")) then
		return
	end
	local pivot = base.CFrame
	local slots = plot:FindFirstChild("Slots")
	if slots then
		for _, slot in slots:GetChildren() do
			local index = slot:GetAttribute("SlotIndex")
			if type(index) == "number" then
				local p = BaseConfig.SlotPosition(index)
				moveTo(slot, pivot, p.X, 0.7, p.Z)
			end
		end
	end
	local up, ex = BaseConfig.Spots.UpgradePad, BaseConfig.Spots.ExpandPad
	moveTo(plot:FindFirstChild("BuyButton"), pivot, up.X, G + 0.35, up.Z)
	moveTo(plot:FindFirstChild("ExpandButton"), pivot, ex.X, G + 0.35, ex.Z)
	local spawn = BaseConfig.Spots.Spawn
	moveTo(plot:FindFirstChild("PlotSpawn"), pivot, spawn.X, G + 1, spawn.Z)
end

----------------------------------------------------------------------
-- Building
----------------------------------------------------------------------

function BaseService.Build(plot: Model)
	local base = plot:FindFirstChild("Base")
	if not (base and base:IsA("BasePart")) then
		return
	end
	local owned = (plot:GetAttribute("OwnerUserId") or 0) ~= 0
	local stage = if owned then BaseConfig.StageFor(PlotService.GetHabitats(plot)) else 1
	if plot:GetAttribute("RanchStage") == stage and plot:FindFirstChild("RanchBase") and plot:GetAttribute("RanchOwned") == owned then
		return
	end

	local old = plot:FindFirstChild("RanchBase")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "RanchBase"
	local pivot = base.CFrame
	local b: Builder = {
		pivot = pivot,
		folder = folder,
		at = function(x: number, y: number, z: number): CFrame
			return pivot * CFrame.new(x, y, z)
		end,
		paths = {},
	}

	local def = BaseConfig.Stages[stage]
	curb(b, def.Half, def.Front, def.Back)
	gateArch(b, plot)
	paths(b, stage)
	plaza(b)
	house(b)
	fusionLab(b)
	garden(b)
	nursery(b)
	gemMarket(b)
	garage(b)
	storage(b, BaseConfig.Spots.Storage)
	if stage >= 2 then
		storage(b, BaseConfig.Spots.Shed)
		silo(b)
	end
	if stage >= 3 then
		exchangeTerminal(b)
		garden2(b)
	end
	if stage >= 4 then
		workshop(b)
		habitatGarden(b)
	end
	if stage >= 5 then
		grandFountain(b)
	end
	landscape(b, stage, plot:GetAttribute("PlotId") or 1)
	if not owned then
		for n = 1, BaseConfig.Stages[1].Habitats do
			emptyCorral(b, n)
		end
	end

	-- the next tier, locked
	if owned and stage < #BaseConfig.Stages then
		local nextStage = BaseConfig.Stages[stage + 1]
		local size = BaseConfig.HabitatSize
		local sumX, sumZ, count = 0, 0, 0
		for n = def.Habitats + 1, nextStage.Habitats do
			local c = BaseConfig.Habitats[n]
			lockedPlatform(b, c.X, c.Z, size.X, size.Y)
			sumX += c.X
			sumZ += c.Z
			count += 1
		end
		for _, spot in BaseConfig.Spots do
			if spot.Stage == stage + 1 then
				lockedPlatform(b, spot.X, spot.Z, spot.W, spot.D)
			end
		end
		local signX = if count > 0 and math.abs(sumX / count) > 40 then 0 else sumX / math.max(count, 1)
		local signZ = if count > 0 then sumZ / count else def.Back
		lockedSign(b, signX, signZ, string.format("🔒 %s\n%d habitats · blue pad", nextStage.Name, nextStage.Habitats))
	end

	plot:SetAttribute("RanchStage", stage)
	plot:SetAttribute("RanchOwned", owned)
	folder.Parent = plot
end

local function queueBuild(plot: Model)
	if rebuildQueued[plot] then
		return
	end
	rebuildQueued[plot] = true
	task.defer(function()
		rebuildQueued[plot] = nil
		BaseService.Build(plot)
	end)
end

----------------------------------------------------------------------
-- Gem market
----------------------------------------------------------------------

local function onPromptTriggered(prompt: ProximityPrompt, player: Player)
	if prompt.Name ~= "SellGemsPrompt" then
		return
	end
	local plot = prompt:FindFirstAncestorWhichIsA("Model")
	while plot and plot.Parent and plot.Parent.Name ~= "Plots" do
		plot = plot.Parent:FindFirstAncestorWhichIsA("Model")
	end
	if not plot or plot:GetAttribute("OwnerUserId") ~= player.UserId then
		NotifyRemote:FireClient(player, "💎 This is someone else's Gem Market. Sell gems at your own ranch!", Color3.fromRGB(255, 200, 120))
		return
	end
	GemService.SellAll(player)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

function BaseService.Init()
	for _, plot in PlotService.GetAllPlots() do
		BaseService.Arrange(plot)
		BaseService.Build(plot)
		plot:GetAttributeChangedSignal("Capacity"):Connect(function()
			queueBuild(plot)
		end)
		plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			queueBuild(plot)
		end)
	end
	game:GetService("ProximityPromptService").PromptTriggered:Connect(onPromptTriggered)
end

return BaseService
