--[[
	Merge a Blob — Phase 5 biome map
	Builds Workspace > Map > Biomes: one island for each biome except Blob
	Meadows (the main island), each joined to the main island by a bridge
	with a locked gate. The Phase 5 installer runs this for you. Running it
	again rebuilds the islands (anything you added inside Map > Biomes is lost).
	Run in edit mode, not Play.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TAG = "[Merge a Blob Biomes]"
local BiomeConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BiomeConfig"))

local ISLAND_SIZE = 230 -- square islands, studs
local ISLAND_RADIUS = 520 -- map centre to island centre
local BRIDGE_START = 335 -- starts a little inside the main island's edge
local BRIDGE_WIDTH = 16
local CORRIDOR_HALF = 14 -- main-island decorations this close to a bridge's line are moved or removed

local rng = Random.new(5050) -- fixed seed: same islands every time

if RunService:IsRunning() then
	warn(TAG, "Stop the playtest first. Run this in edit mode.")
	return
end

local map = workspace:FindFirstChild("Map")
assert(map, TAG .. " Workspace > Map is missing. Run the Phase 1 map script first.")
local grass = map:FindFirstChild("Ground") and map.Ground:FindFirstChild("Grass")
assert(grass and grass:IsA("BasePart"), TAG .. " Map > Ground > Grass is missing.")
local TOP = grass.Position.Y + grass.Size.Y / 2

local function part(props: { [string]: any }): BasePart
	local p = Instance.new(props.ClassName or "Part") :: BasePart
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	if props.Shape then
		(p :: any).Shape = props.Shape
	end
	if props.Size then
		p.Size = props.Size
	end
	for key, value in props do
		if key ~= "Parent" and key ~= "ClassName" and key ~= "Shape" and key ~= "Size" then
			(p :: any)[key] = value
		end
	end
	p.Parent = props.Parent
	return p
end

local function model(name: string, parent: Instance): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

local function label(parent: Instance, text: string, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = "Label"
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = text
	l.TextColor3 = color
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(30, 30, 40)
	stroke.Parent = l
	l.Parent = parent
	return l
end

local function billboard(adornee: BasePart, name: string, text: string, color: Color3, height: number, width: number, maxDistance: number)
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Size = UDim2.fromScale(width, width * 0.4)
	gui.StudsOffsetWorldSpace = adornee.CFrame:VectorToObjectSpace(Vector3.new(0, height, 0))
	gui.MaxDistance = maxDistance
	gui.LightInfluence = 0
	gui.Adornee = adornee
	gui.Parent = adornee
	label(gui, text, color)
	return gui
end

local function money(n: number): string
	if n >= 1e6 then
		return "$" .. (string.format("%.1f", n / 1e6):gsub("%.0$", "")) .. "M"
	elseif n >= 1e3 then
		return "$" .. (string.format("%.1f", n / 1e3):gsub("%.0$", "")) .. "K"
	end
	return "$" .. n
end

local function dir(angle: number): Vector3
	local a = math.rad(angle)
	return Vector3.new(math.cos(a), 0, math.sin(a))
end

-- A frame on the ground at radius r along angle, -Z pointing back at the map centre
local function radialFrame(angle: number, r: number, y: number): CFrame
	local pos = dir(angle) * r + Vector3.new(0, y, 0)
	return CFrame.lookAt(pos, Vector3.new(0, y, 0))
end

---------------------------------------------------------------------------
-- Themed props. Each takes (parent, cf on the ground, scale, biome).
---------------------------------------------------------------------------

local function ball(parent: Instance, name: string, d: number, pos: Vector3, color: Color3, material: Enum.Material?)
	return part({ Name = name, Shape = Enum.PartType.Ball, Size = Vector3.one * d, CFrame = CFrame.new(pos), Color = color, Material = material or Enum.Material.SmoothPlastic, Parent = parent })
end

local function column(parent: Instance, name: string, d: number, h: number, cf: CFrame, color: Color3, material: Enum.Material?)
	return part({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(h, d, d),
		CFrame = cf * CFrame.new(0, h / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Parent = parent,
	})
end

local TRUNK = Color3.fromRGB(120, 80, 50)

local Props = {}

function Props.FruitTree(parent: Instance, cf: CFrame, s: number)
	local m = model("FruitTree", parent)
	column(m, "Trunk", 2 * s, 9 * s, cf, TRUNK, Enum.Material.Wood)
	local top = cf.Position + Vector3.new(0, 11 * s, 0)
	ball(m, "Leaves", 10 * s, top, Color3.fromRGB(90, 190, 80), Enum.Material.Grass)
	local fruitColors = { Color3.fromRGB(230, 50, 60), Color3.fromRGB(255, 200, 40), Color3.fromRGB(255, 140, 40) }
	local fruit = fruitColors[rng:NextInteger(1, #fruitColors)]
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		ball(m, "Fruit", 1.6 * s, top + Vector3.new(math.cos(a) * 4.6 * s, rng:NextNumber(-2, 1.5) * s, math.sin(a) * 4.6 * s), fruit)
	end
end

function Props.GiantFruit(parent: Instance, cf: CFrame, s: number)
	local m = model("GiantFruit", parent)
	local options = {
		{ Color3.fromRGB(80, 170, 60), Color3.fromRGB(230, 60, 70) }, -- watermelon
		{ Color3.fromRGB(230, 40, 60), Color3.fromRGB(60, 140, 50) }, -- strawberry
		{ Color3.fromRGB(255, 220, 60), Color3.fromRGB(90, 160, 60) }, -- lemon
	}
	local pick = options[rng:NextInteger(1, #options)]
	ball(m, "Fruit", 7 * s, cf.Position + Vector3.new(0, 3.2 * s, 0), pick[1])
	part({ Name = "Leaf", Size = Vector3.new(3, 0.6, 1.5) * s, CFrame = cf * CFrame.new(0, 6.8 * s, 0) * CFrame.Angles(0, rng:NextNumber(0, 3), 0.3), Color = pick[2], Parent = m })
end

function Props.Palm(parent: Instance, cf: CFrame, s: number)
	local m = model("Palm", parent)
	local h = 16 * s
	column(m, "Trunk", 1.8 * s, h, cf, Color3.fromRGB(140, 100, 60), Enum.Material.Wood)
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		part({
			Name = "Frond",
			Size = Vector3.new(2.5 * s, 0.5, 9 * s),
			CFrame = cf * CFrame.new(0, h, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, -1, 4 * s) * CFrame.Angles(math.rad(-20), 0, 0),
			Color = Color3.fromRGB(50, 150, 60),
			Material = Enum.Material.Grass,
			Parent = m,
		})
	end
end

function Props.Bush(parent: Instance, cf: CFrame, s: number, biome: any)
	local m = model("Bush", parent)
	for i = 1, 3 do
		ball(m, "Leaves", rng:NextNumber(4, 6) * s, cf.Position + Vector3.new((i - 2) * 2.5 * s, 2 * s, rng:NextNumber(-1, 1) * s), biome.Accent:Lerp(Color3.fromRGB(40, 120, 40), 0.5), Enum.Material.Grass)
	end
end

function Props.Coral(parent: Instance, cf: CFrame, s: number)
	local m = model("Coral", parent)
	local colors = { Color3.fromRGB(255, 120, 140), Color3.fromRGB(255, 170, 80), Color3.fromRGB(190, 110, 255) }
	local color = colors[rng:NextInteger(1, #colors)]
	for i = 1, 4 do
		local h = rng:NextNumber(4, 9) * s
		column(m, "Branch", 1.4 * s, h, cf * CFrame.new(rng:NextNumber(-2, 2) * s, 0, rng:NextNumber(-2, 2) * s) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), 0, rng:NextNumber(-0.3, 0.3)), color)
	end
end

function Props.Shell(parent: Instance, cf: CFrame, s: number)
	local m = model("Shell", parent)
	part({ Name = "Shell", Shape = Enum.PartType.Ball, Size = Vector3.new(6, 3, 6) * s, CFrame = cf * CFrame.new(0, 1 * s, 0), Color = Color3.fromRGB(255, 220, 230), Parent = m })
	ball(m, "Pearl", 1.6 * s, cf.Position + Vector3.new(0, 2.6 * s, 0), Color3.fromRGB(245, 245, 255), Enum.Material.Glass)
end

function Props.Pool(parent: Instance, cf: CFrame, s: number, biome: any)
	local m = model("Pool", parent)
	local lava = biome.Id == "Volcanic"
	part({
		Name = if lava then "Lava" else "Water",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, 14 * s, 14 * s),
		CFrame = cf * CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = if lava then Color3.fromRGB(255, 100, 20) else Color3.fromRGB(80, 180, 255),
		Material = if lava then Enum.Material.Neon else Enum.Material.Glass,
		Transparency = if lava then 0 else 0.3,
		Parent = m,
	})
end

function Props.Rock(parent: Instance, cf: CFrame, s: number, biome: any)
	local m = model("Rock", parent)
	local color = biome.Ground:Lerp(Color3.fromRGB(40, 35, 35), 0.4)
	for i = 1, 3 do
		local size = Vector3.new(rng:NextNumber(3, 7), rng:NextNumber(3, 8), rng:NextNumber(3, 7)) * s
		part({ Name = "Rock", Size = size, CFrame = cf * CFrame.new((i - 2) * 3 * s, size.Y / 2 - 0.5, 0) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 3), rng:NextNumber(-0.3, 0.3)), Color = color, Material = Enum.Material.Basalt, Parent = m })
	end
end

function Props.Volcano(parent: Instance, cf: CFrame, s: number)
	local m = model("Volcano", parent)
	local steps = 5
	for i = 1, steps do
		local d = (30 - i * 5) * s
		part({
			Name = "Slope",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(4 * s, d, d),
			CFrame = cf * CFrame.new(0, (i - 0.5) * 4 * s, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(80 - i * 6, 60 - i * 5, 55 - i * 5),
			Material = Enum.Material.Basalt,
			Parent = m,
		})
	end
	ball(m, "Lava", 6 * s, cf.Position + Vector3.new(0, steps * 4 * s, 0), Color3.fromRGB(255, 110, 20), Enum.Material.Neon)
	local fire = Instance.new("Fire")
	fire.Size = 8
	fire.Heat = 15
	fire.Parent = m:FindFirstChild("Lava")
end

function Props.Lollipop(parent: Instance, cf: CFrame, s: number)
	local m = model("Lollipop", parent)
	column(m, "Stick", 0.8 * s, 10 * s, cf, Color3.fromRGB(250, 250, 250))
	local colors = { Color3.fromRGB(255, 90, 160), Color3.fromRGB(110, 210, 255), Color3.fromRGB(255, 220, 80) }
	part({
		Name = "Candy",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.2 * s, 7 * s, 7 * s),
		CFrame = cf * CFrame.new(0, 13 * s, 0) * CFrame.Angles(0, rng:NextNumber(0, 3), 0),
		Color = colors[rng:NextInteger(1, #colors)],
		Parent = m,
	})
end

function Props.CandyCane(parent: Instance, cf: CFrame, s: number)
	local m = model("CandyCane", parent)
	for i = 0, 5 do
		column(m, "Stripe", 1.6 * s, 2 * s, cf * CFrame.new(0, i * 2 * s, 0), if i % 2 == 0 then Color3.fromRGB(230, 40, 50) else Color3.fromRGB(250, 250, 250))
	end
	part({ Name = "Hook", Size = Vector3.new(1.6, 1.6, 4) * s, CFrame = cf * CFrame.new(0, 12.5 * s, 1.5 * s), Color = Color3.fromRGB(230, 40, 50), Parent = m })
end

function Props.Gumdrop(parent: Instance, cf: CFrame, s: number)
	local m = model("Gumdrop", parent)
	local colors = { Color3.fromRGB(120, 230, 120), Color3.fromRGB(255, 120, 200), Color3.fromRGB(255, 200, 80), Color3.fromRGB(140, 160, 255) }
	part({ Name = "Gum", Shape = Enum.PartType.Ball, Size = Vector3.new(6, 5, 6) * s, CFrame = cf * CFrame.new(0, 1.5 * s, 0), Color = colors[rng:NextInteger(1, #colors)], Material = Enum.Material.Glass, Transparency = 0.15, Parent = m })
end

function Props.Crystal(parent: Instance, cf: CFrame, s: number, biome: any)
	local m = model("Crystal", parent)
	for i = 1, 4 do
		local h = rng:NextNumber(5, 12) * s
		part({
			Name = "Shard",
			Size = Vector3.new(2 * s, h, 2 * s),
			CFrame = cf * CFrame.new(rng:NextNumber(-2, 2) * s, h / 2 - 0.5, rng:NextNumber(-2, 2) * s) * CFrame.Angles(rng:NextNumber(-0.35, 0.35), rng:NextNumber(0, 3), rng:NextNumber(-0.35, 0.35)),
			Color = biome.Accent,
			Material = Enum.Material.Neon,
			Transparency = 0.2,
			Parent = m,
		})
	end
end

function Props.GlowShroom(parent: Instance, cf: CFrame, s: number, biome: any)
	local m = model("GlowShroom", parent)
	column(m, "Stem", 1.5 * s, 6 * s, cf, Color3.fromRGB(235, 230, 220))
	part({ Name = "Cap", Shape = Enum.PartType.Ball, Size = Vector3.new(8, 4, 8) * s, CFrame = cf * CFrame.new(0, 6.5 * s, 0), Color = biome.Accent, Material = Enum.Material.Neon, Parent = m })
end

function Props.Orb(parent: Instance, cf: CFrame, s: number, biome: any)
	local m = model("Orb", parent)
	column(m, "Pillar", 2 * s, 6 * s, cf, Color3.fromRGB(60, 60, 90), Enum.Material.Slate)
	local orb = ball(m, "Orb", 4 * s, cf.Position + Vector3.new(0, 9 * s, 0), biome.Accent, Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Color = biome.Accent
	light.Range = 16
	light.Parent = orb
end

function Props.Planet(parent: Instance, cf: CFrame, s: number)
	local m = model("Planet", parent)
	local colors = { Color3.fromRGB(255, 170, 90), Color3.fromRGB(120, 200, 255), Color3.fromRGB(200, 140, 255) }
	local pos = cf.Position + Vector3.new(0, rng:NextNumber(14, 22) * s, 0)
	ball(m, "Planet", 8 * s, pos, colors[rng:NextInteger(1, #colors)])
	part({
		Name = "Ring",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 14 * s, 14 * s),
		CFrame = CFrame.new(pos) * CFrame.Angles(0.4, rng:NextNumber(0, 3), math.rad(90)),
		Color = Color3.fromRGB(230, 220, 255),
		Material = Enum.Material.Neon,
		Transparency = 0.4,
		Parent = m,
	})
end

-- Which props each biome uses (repeated to make about 12 per island)
local THEMES = {
	Fruit = { "FruitTree", "FruitTree", "GiantFruit", "Bush" },
	Jungle = { "Palm", "Palm", "Bush", "Rock" },
	Coral = { "Coral", "Coral", "Shell", "Pool" },
	Volcanic = { "Rock", "Rock", "Pool", "Crystal" },
	Candy = { "Lollipop", "CandyCane", "Gumdrop", "Gumdrop" },
	Mystic = { "Crystal", "GlowShroom", "GlowShroom", "Orb" },
	Cosmic = { "Orb", "Planet", "Crystal", "Rock" },
}

---------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------

local old = map:FindFirstChild("Biomes")
if old then
	old:Destroy()
end
local biomesFolder = Instance.new("Folder")
biomesFolder.Name = "Biomes"
biomesFolder.Parent = map

local islandCount = 0
for _, biome in BiomeConfig.List do
	if not biome.Angle then
		continue
	end
	islandCount += 1
	local angle = biome.Angle :: number
	local m = model(biome.Id, biomesFolder)
	m:SetAttribute("BiomeId", biome.Id)

	-- Island: ground on top of a rocky base. -Z of the ground faces the main island.
	local centre = radialFrame(angle, ISLAND_RADIUS, TOP)
	local ground = part({
		Name = "Ground",
		Size = Vector3.new(ISLAND_SIZE, 4, ISLAND_SIZE),
		CFrame = centre * CFrame.new(0, -2, 0),
		Color = biome.Ground,
		Material = biome.Material,
		Parent = m,
	})
	part({
		Name = "Cliff",
		Size = Vector3.new(ISLAND_SIZE - 6, 30, ISLAND_SIZE - 6),
		CFrame = centre * CFrame.new(0, -19, 0),
		Color = biome.Ground:Lerp(Color3.fromRGB(90, 75, 65), 0.65),
		Material = Enum.Material.Rock,
		Parent = m,
	})
	part({
		Name = "Underside",
		Size = Vector3.new(ISLAND_SIZE - 50, 30, ISLAND_SIZE - 50),
		CFrame = centre * CFrame.new(0, -46, 0),
		Color = biome.Ground:Lerp(Color3.fromRGB(70, 60, 55), 0.8),
		Material = Enum.Material.Rock,
		Parent = m,
	})
	m.PrimaryPart = ground

	-- Bridge from the main island to this island
	local islandEdge = ISLAND_RADIUS - ISLAND_SIZE / 2
	local bridgeEnd = islandEdge + 4
	local length = bridgeEnd - BRIDGE_START
	local mid = radialFrame(angle, (BRIDGE_START + bridgeEnd) / 2, TOP)
	local bridge = model("Bridge", m)
	part({ Name = "Deck", Size = Vector3.new(BRIDGE_WIDTH, 2, length), CFrame = mid * CFrame.new(0, -0.95, 0), Color = Color3.fromRGB(170, 120, 75), Material = Enum.Material.WoodPlanks, Parent = bridge })
	for _, side in { -1, 1 } do
		part({ Name = "Rail", Size = Vector3.new(1, 1, length), CFrame = mid * CFrame.new(side * (BRIDGE_WIDTH / 2 - 0.5), 3.5, 0), Color = Color3.fromRGB(130, 90, 55), Material = Enum.Material.Wood, Parent = bridge })
		for z = -length / 2 + 2, length / 2 - 2, 8 do
			part({ Name = "Post", Size = Vector3.new(1, 4, 1), CFrame = mid * CFrame.new(side * (BRIDGE_WIDTH / 2 - 0.5), 1.5, z), Color = Color3.fromRGB(130, 90, 55), Material = Enum.Material.Wood, Parent = bridge })
		end
	end

	-- Gate at the island end of the bridge
	local gateFrame = radialFrame(angle, islandEdge - 6, TOP)
	for _, side in { -1, 1 } do
		part({ Name = "GatePillar", Size = Vector3.new(3, 18, 3), CFrame = gateFrame * CFrame.new(side * (BRIDGE_WIDTH / 2 + 1.5), 9, 0), Color = biome.Accent:Lerp(Color3.fromRGB(60, 60, 70), 0.4), Material = Enum.Material.Slate, Parent = m })
	end
	part({ Name = "GateTop", Size = Vector3.new(BRIDGE_WIDTH + 6, 3, 3), CFrame = gateFrame * CFrame.new(0, 19.5, 0), Color = biome.Accent:Lerp(Color3.fromRGB(60, 60, 70), 0.4), Material = Enum.Material.Slate, Parent = m })
	local gate = part({
		Name = "Gate",
		Size = Vector3.new(BRIDGE_WIDTH, 18, 1),
		CFrame = gateFrame * CFrame.new(0, 9, 0),
		Color = biome.Accent,
		Material = Enum.Material.ForceField,
		Transparency = 0.35,
		CanCollide = true,
		Parent = m,
	})
	local lockedText = string.format("🔒 %s %s\n%s", biome.Icon, biome.Name, money(biome.Cost))
	gate:SetAttribute("LockedText", lockedText)
	billboard(gate, "LockGui", lockedText, Color3.fromRGB(255, 230, 120), 13, 16, 120)

	-- Big sign on the island, facing the bridge
	local signFrame = radialFrame(angle, islandEdge + 14, TOP) * CFrame.new(BRIDGE_WIDTH / 2 + 12, 0, 0)
	part({ Name = "SignPost", Size = Vector3.new(1.5, 14, 1.5), CFrame = signFrame * CFrame.new(0, 7, 0), Color = TRUNK, Material = Enum.Material.Wood, Parent = m })
	local board = part({ Name = "SignBoard", Size = Vector3.new(20, 7, 1), CFrame = signFrame * CFrame.new(0, 14, 0), Color = Color3.fromRGB(250, 245, 230), Parent = m })
	local surface = Instance.new("SurfaceGui")
	surface.Name = "SignGui"
	surface.Face = Enum.NormalId.Front
	surface.PixelsPerStud = 30
	surface.LightInfluence = 0
	surface.Parent = board
	label(surface, biome.Icon .. " " .. biome.Name, biome.Accent:Lerp(Color3.new(0, 0, 0), 0.15))

	-- Decorations, in a loose ring that leaves the middle and the entrance open
	local decorations = Instance.new("Folder")
	decorations.Name = "Decorations"
	decorations.Parent = m
	local theme = THEMES[biome.Id] or { "Rock" }
	local placed: { Vector3 } = {}
	local count = 0
	local tries = 0
	while count < 12 and tries < 300 do
		tries += 1
		local x = rng:NextNumber(-ISLAND_SIZE / 2 + 14, ISLAND_SIZE / 2 - 14)
		local z = rng:NextNumber(-ISLAND_SIZE / 2 + 14, ISLAND_SIZE / 2 - 14)
		-- -Z is toward the bridge: keep the entrance lane clear, and the centre
		if (math.abs(x) < 20 and z < -20) or (math.abs(x) < 22 and math.abs(z) < 22) then
			continue
		end
		local pos = (centre * CFrame.new(x, 0, z)).Position
		local tooClose = false
		for _, other in placed do
			if (other - pos).Magnitude < 26 then
				tooClose = true
				break
			end
		end
		if tooClose then
			continue
		end
		count += 1
		table.insert(placed, pos)
		local kind = theme[(count - 1) % #theme + 1]
		local builder = (Props :: any)[kind]
		local scale = rng:NextNumber(0.9, 1.4)
		if kind == "Volcano" then
			scale = 1
		end
		builder(decorations, CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0), scale, biome)
	end
	if biome.Id == "Volcanic" then
		Props.Volcano(decorations, centre * CFrame.new(0, 0, ISLAND_SIZE / 2 - 30), 1)
	end
end

---------------------------------------------------------------------------
-- Clear the walk from the plaza to each bridge on the main island
---------------------------------------------------------------------------

local moved, removed = 0, 0
local decor = map:FindFirstChild("Decorations")
if decor then
	for _, decoration in decor:GetChildren() do
		if not decoration:IsA("Model") then
			continue
		end
		local cf = decoration:GetBoundingBox()
		local flat = Vector3.new(cf.X, 0, cf.Z)
		for _, biome in BiomeConfig.List do
			if not biome.Angle then
				continue
			end
			local d = dir(biome.Angle :: number)
			local along = flat:Dot(d)
			local side = flat - d * along
			if along > 90 and side.Magnitude < CORRIDOR_HALF then
				if decoration.Name == "GiantDecorBlob" then
					-- Too cute to delete: slide it out of the way
					local away = if side.Magnitude > 0.1 then side.Unit else Vector3.new(-d.Z, 0, d.X)
					decoration:PivotTo(decoration:GetPivot() + away * (CORRIDOR_HALF + 6 - side.Magnitude))
					moved += 1
				else
					decoration:Destroy()
					removed += 1
				end
				break
			end
		end
	end
end

print(TAG, string.format("Built %d biome islands with bridges and gates. Main island: moved %d, removed %d decorations from the bridge paths.", islandCount, moved, removed))
