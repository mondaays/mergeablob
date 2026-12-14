-- MeadowsBuilder (ModuleScript)
-- Location: ServerStorage > WorldTools > MeadowsBuilder
-- Edit-mode tool that dresses Blob Meadows, the starting biome around the
-- sanctuary: dirt paths from the plaza to every biome path, ponds, a
-- waterfall, stylised trees, flower patches and boulders, plus the
-- buildings around the plaza (Fusion Lab dome, Blob Nursery hut, Upgrade
-- Shop, Travel Gate, How to Play board).
--
--   require(game.ServerStorage.WorldTools.MeadowsBuilder).Build()
--
-- Everything it makes goes in Workspace > Map > Meadows (rebuilt each run).
-- Terrain paint (paths, ponds) is added on top of the generated terrain,
-- so run WorldGenerator.Generate() first if you want a clean slate.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))
local BiomeConfig = require(Shared:WaitForChild("BiomeConfig"))
local BaseConfig = require(Shared:WaitForChild("BaseConfig"))
local WorldGenerator = require(script.Parent:WaitForChild("WorldGenerator"))

local MeadowsBuilder = {}

local TAG = "[MeadowsBuilder]"
local FONT = Enum.Font.FredokaOne
local WHITE = Color3.new(1, 1, 1)

local rng = Random.new(WorldConfig.Seed + 7)
local folder: Folder
local taken: { { Pos: Vector2, Radius: number } } = {}

----------------------------------------------------------------------
-- Small helpers
----------------------------------------------------------------------

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		if key ~= "Parent" then
			(p :: any)[key] = value
		end
	end
	p.Parent = props.Parent
	return p
end

local function ball(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	return part({ Name = name, Shape = Enum.PartType.Ball, Size = size, CFrame = cf, Color = color, Material = material or Enum.Material.SmoothPlastic, Parent = parent })
end

local function cylinder(parent: Instance, name: string, height: number, diameter: number, cf: CFrame, color: Color3, material: Enum.Material?): Part
	-- cylinders point along X; cf is the centre with the axis made vertical
	return part({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, diameter, diameter),
		CFrame = cf * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Parent = parent,
	})
end

local function model(name: string, parent: Instance?): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent or folder
	return m
end

local function ground(x: number, z: number): number
	return WorldGenerator.HeightAt(x, z)
end

local function polar(angle: number, r: number): Vector2
	return WorldConfig.Polar(angle, r)
end

local function billboard(parent: BasePart, text: string, color: Color3, offset: number, width: number)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = UDim2.fromOffset(width, 50)
	gui.StudsOffset = Vector3.new(0, offset, 0)
	gui.MaxDistance = 160
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = FONT
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.1
	label.Parent = gui
	gui.Parent = parent
end

local function prompt(parent: BasePart, name: string, action: string, object: string)
	local p = Instance.new("ProximityPrompt")
	p.Name = name
	p.ActionText = action
	p.ObjectText = object
	p.MaxActivationDistance = 16
	p.RequiresLineOfSight = false
	p.HoldDuration = 0
	p.Parent = parent
end

-- Angles of paths leaving the sanctuary (biome paths plus the south walk)
local pathAngles = {}
for _, biome in WorldConfig.Biomes do
	if biome.Angle then
		table.insert(pathAngles, biome.Angle)
	end
end
table.insert(pathAngles, 112.5) -- south walk to the waterfall pond

local function nearPath(pos: Vector2, margin: number): boolean
	local r = pos.Magnitude
	if r < 1 then
		return true
	end
	local angle = math.deg(math.atan2(pos.Y, pos.X))
	for _, a in pathAngles do
		local d = math.abs(((angle - a) + 180) % 360 - 180)
		-- biome paths swing a little further out, so allow extra room there
		local swing = if r > WorldConfig.PathStartRadius then 9 else 0
		if math.rad(math.max(d - swing, 0)) * r < WorldConfig.PathHalfWidth + margin then
			return true
		end
	end
	return false
end

local function isFree(pos: Vector2, radius: number): boolean
	for _, t in taken do
		if (t.Pos - pos).Magnitude < t.Radius + radius then
			return false
		end
	end
	return true
end

local function take(pos: Vector2, radius: number)
	table.insert(taken, { Pos = pos, Radius = radius })
end

-- A random open spot in the outer meadow (outside the sanctuary)
local function meadowSpot(radius: number, minR: number, maxR: number): Vector2?
	for _ = 1, 60 do
		local pos = polar(rng:NextNumber(0, 360), rng:NextNumber(minR, maxR))
		if WorldConfig.GetBiomeAt(pos.X, pos.Y) == "Meadows" and not nearPath(pos, radius + 4) and isFree(pos, radius) then
			local _, _, edge = WorldConfig.Classify(pos.X, pos.Y)
			if edge > WorldConfig.RidgeHalfWidth + radius then
				return pos
			end
		end
	end
	return nil
end

----------------------------------------------------------------------
-- Terrain paint: paths and ponds
----------------------------------------------------------------------

local function paintPaths()
	local terrain = workspace.Terrain
	for _, angle in pathAngles do
		local startR = if angle == 67.5 or angle == 112.5 then 124 else 66
		local endR = WorldConfig.PathStartRadius + 2
		local a, b = polar(angle, startR), polar(angle, endR)
		local mid = (a + b) / 2
		local length = (b - a).Magnitude
		local cf = CFrame.lookAt(Vector3.new(mid.X, -1.5, mid.Y), Vector3.new(b.X, -1.5, b.Y))
		terrain:FillBlock(cf, Vector3.new(WorldConfig.PathHalfWidth * 2, 3, length), Enum.Material.Ground)
		take(mid, 0) -- (paths are kept clear by nearPath)
	end
end

local ponds = {
	{ Angle = 112.5, R = 423, Radius = 30, Waterfall = true },
	{ Angle = 135, R = 388, Radius = 18 },
	{ Angle = 270, R = 406, Radius = 22 },
	{ Angle = 45, R = 393, Radius = 16 },
}

local function makePonds()
	local terrain = workspace.Terrain
	for _, pond in ponds do
		local c = polar(pond.Angle, pond.R)
		if WorldConfig.GetBiomeAt(c.X, c.Y) == "Meadows" then
			local base = CFrame.new(c.X, 0, c.Y)
			-- sandy rim, then carve out the bowl, line it and fill it with water up to y = 0
			terrain:FillCylinder(base * CFrame.new(0, -2, 0), 4, pond.Radius + 6, Enum.Material.Sand)
			terrain:FillCylinder(base * CFrame.new(0, 8, 0), 32, pond.Radius, Enum.Material.Air)
			terrain:FillCylinder(base * CFrame.new(0, 14, 0), 20, pond.Radius + 6, Enum.Material.Air)
			terrain:FillCylinder(base * CFrame.new(0, -12, 0), 8, pond.Radius + 2, Enum.Material.Sand)
			terrain:FillCylinder(base * CFrame.new(0, -4, 0), 8, pond.Radius, Enum.Material.Water)
			take(c, pond.Radius + 8)
			if pond.Waterfall then
				pond.Centre = c
			end
		end
	end
end

-- Mossy rock hill (terrain) with a waterfall pouring into the big south pond
local function makeWaterfall()
	local pond = ponds[1]
	local c = pond.Centre
	if not c then
		return
	end
	local terrain = workspace.Terrain
	local m = model("Waterfall")
	local out = c.Unit
	local side = Vector2.new(-out.Y, out.X)
	local hill = c + out * (pond.Radius + 16)
	-- a lumpy rock hill behind the pond, grass on top
	local lumps = { { 0, 0, 20, 14 }, { 14, 6, 15, 8 }, { -15, 5, 16, 8 }, { 4, 12, 14, 18 } }
	for _, l in lumps do
		local p = hill + side * l[1] + out * l[2]
		terrain:FillBall(Vector3.new(p.X, l[4], p.Y), l[3], Enum.Material.Rock)
	end
	for _, l in lumps do
		local p = hill + side * l[1] + out * l[2]
		terrain:FillBall(Vector3.new(p.X, l[4] + l[3] * 0.75, p.Y), l[3] * 0.55, Enum.Material.Grass)
	end
	-- the falling water: from the hill top down its face into the pond
	local top = hill - out * 8
	local face = CFrame.lookAt(Vector3.new(top.X, 0, top.Y), Vector3.new(c.X, 0, c.Y))
	local water = Color3.fromRGB(120, 220, 255)
	local fall = part({
		Name = "Fall",
		Size = Vector3.new(9, 30, 1.2),
		CFrame = face * CFrame.new(0, 14, -14) * CFrame.Angles(math.rad(-22), 0, 0),
		Color = water,
		Material = Enum.Material.Glass,
		Transparency = 0.3,
		CanCollide = false,
		Parent = m,
	})
	local foamPart = part({ Name = "Foam", Size = Vector3.new(12, 1, 6), CFrame = face * CFrame.new(0, 0.2, -20), Transparency = 1, CanCollide = false, Parent = m })
	local foam = Instance.new("ParticleEmitter")
	foam.Texture = "rbxasset://textures/particles/smoke_main.dds"
	foam.Color = ColorSequence.new(WHITE)
	foam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 7) })
	foam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	foam.Lifetime = NumberRange.new(1, 1.6)
	foam.Rate = 14
	foam.Speed = NumberRange.new(2, 5)
	foam.SpreadAngle = Vector2.new(60, 60)
	foam.Parent = foamPart
	local drops = Instance.new("ParticleEmitter")
	drops.Color = ColorSequence.new(water)
	drops.Size = NumberSequence.new(0.6)
	drops.Lifetime = NumberRange.new(0.8, 1.2)
	drops.Rate = 25
	drops.Speed = NumberRange.new(14, 18)
	drops.EmissionDirection = Enum.NormalId.Bottom
	drops.Acceleration = Vector3.new(0, -30, 0)
	drops.Parent = fall
	take(hill, 38)
end

----------------------------------------------------------------------
-- Plants and rocks
----------------------------------------------------------------------

local LEAF_COLOURS = {
	Color3.fromRGB(90, 190, 70),
	Color3.fromRGB(120, 210, 80),
	Color3.fromRGB(70, 160, 70),
	Color3.fromRGB(255, 160, 200), -- blossom
	Color3.fromRGB(255, 190, 220), -- blossom
}

local function tree(pos: Vector2, scale: number)
	local y = ground(pos.X, pos.Y)
	local m = model("Tree")
	local leaf = LEAF_COLOURS[rng:NextInteger(1, #LEAF_COLOURS)]
	local trunkH = 12 * scale
	cylinder(m, "Trunk", trunkH, 2.6 * scale, CFrame.new(pos.X, y + trunkH / 2 - 0.5, pos.Y), Color3.fromRGB(140, 95, 60), Enum.Material.Wood)
	local top = Vector3.new(pos.X, y + trunkH, pos.Y)
	ball(m, "Leaves", Vector3.new(16, 13, 16) * scale, CFrame.new(top + Vector3.new(0, 3 * scale, 0)), leaf, Enum.Material.Grass)
	ball(m, "Leaves", Vector3.new(11, 9, 11) * scale, CFrame.new(top + Vector3.new(4 * scale, 1 * scale, 2 * scale)), leaf:Lerp(WHITE, 0.08), Enum.Material.Grass)
	ball(m, "Leaves", Vector3.new(10, 9, 10) * scale, CFrame.new(top + Vector3.new(-3.5 * scale, 2 * scale, -3 * scale)), leaf:Lerp(Color3.new(0, 0, 0), 0.08), Enum.Material.Grass)
	for _, p in m:GetChildren() do
		(p :: BasePart).CastShadow = p.Name == "Leaves"
	end
end

local FLOWER_COLOURS = {
	Color3.fromRGB(255, 120, 160),
	Color3.fromRGB(255, 220, 90),
	Color3.fromRGB(170, 130, 255),
	Color3.fromRGB(255, 255, 255),
	Color3.fromRGB(255, 150, 80),
}

local function flowerPatch(pos: Vector2)
	local m = model("Flowers")
	local colour = FLOWER_COLOURS[rng:NextInteger(1, #FLOWER_COLOURS)]
	for _ = 1, rng:NextInteger(4, 7) do
		local p = pos + Vector2.new(rng:NextNumber(-5, 5), rng:NextNumber(-5, 5))
		local y = ground(p.X, p.Y)
		local h = rng:NextNumber(1.6, 2.6)
		local stem = part({ Name = "Stem", Size = Vector3.new(0.3, h, 0.3), CFrame = CFrame.new(p.X, y + h / 2, p.Y), Color = Color3.fromRGB(70, 160, 60), CanCollide = false, CastShadow = false, Parent = m })
		stem.CanQuery = false
		local head = ball(m, "Bloom", Vector3.new(1.4, 0.7, 1.4), CFrame.new(p.X, y + h, p.Y), colour, Enum.Material.SmoothPlastic)
		head.CanCollide = false
		head.CastShadow = false
		head.CanQuery = false
	end
end

local function boulder(pos: Vector2, scale: number)
	local y = ground(pos.X, pos.Y)
	local m = model("Boulder")
	local colour = Color3.fromRGB(160, 150, 135):Lerp(Color3.fromRGB(120, 115, 110), rng:NextNumber())
	ball(m, "Rock", Vector3.new(8, 6, 7) * scale, CFrame.new(pos.X, y + 1.5 * scale, pos.Y) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), colour, Enum.Material.Rock)
	if rng:NextNumber() < 0.6 then
		ball(m, "Rock", Vector3.new(5, 4, 5) * scale, CFrame.new(pos.X + 4 * scale, y + 1 * scale, pos.Y + 2 * scale), colour:Lerp(WHITE, 0.1), Enum.Material.Rock)
	end
	if rng:NextNumber() < 0.5 then
		ball(m, "Moss", Vector3.new(6, 2, 5) * scale, CFrame.new(pos.X, y + 4 * scale, pos.Y), Color3.fromRGB(100, 190, 80), Enum.Material.Grass)
	end
end

local function mushroom(pos: Vector2, scale: number)
	local y = ground(pos.X, pos.Y)
	local m = model("Mushroom")
	cylinder(m, "Stalk", 7 * scale, 2.4 * scale, CFrame.new(pos.X, y + 3.5 * scale, pos.Y), Color3.fromRGB(250, 240, 220))
	ball(m, "Cap", Vector3.new(9, 5, 9) * scale, CFrame.new(pos.X, y + 7.5 * scale, pos.Y), Color3.fromRGB(240, 80, 90))
	for i = 1, 4 do
		local a = i * 1.6
		ball(m, "Spot", Vector3.one * 1.4 * scale, CFrame.new(pos.X + math.cos(a) * 3 * scale, y + 9.3 * scale, pos.Y + math.sin(a) * 3 * scale), WHITE)
	end
end

-- Rings to fill: the hub between the plaza and the ranch gates, and the
-- outer meadow between the sanctuary and the biome edges (world expansion)
local function scatterRings(): { { number } }
	local layout = WorldConfig.GetLayout("Meadows")
	local outer = (if layout then layout.Radius else 1450) - 20
	local s = WorldConfig.SanctuaryRadius
	-- { min radius, max radius, density (1 = the old outer meadow) }
	return { { 160, 600, 0.6 }, { s + 8, outer, 1 } }
end

local function scatter()
	local counts = { trees = 0, flowers = 0, rocks = 0, mushrooms = 0 }
	for _, ring in scatterRings() do
		-- the old outer meadow (radius 276 to 560) had 46 trees, 18 boulders,
		-- 8 mushrooms and 34 flower patches; keep the same density per area
		local area = (ring[2] ^ 2 - ring[1] ^ 2) / (560 ^ 2 - 276 ^ 2) * ring[3]
		for _ = 1, math.floor(46 * area) do
			local pos = meadowSpot(9, ring[1] + 6, ring[2])
			if pos then
				tree(pos, rng:NextNumber(0.9, 1.35))
				take(pos, 9)
				counts.trees += 1
			end
		end
		for _ = 1, math.floor(18 * area) do
			local pos = meadowSpot(5, ring[1], ring[2] - 10)
			if pos then
				boulder(pos, rng:NextNumber(0.8, 1.6))
				take(pos, 5)
				counts.rocks += 1
			end
		end
		for _ = 1, math.floor(8 * area) do
			local pos = meadowSpot(5, ring[1] + 12, ring[2] - 30)
			if pos then
				mushroom(pos, rng:NextNumber(0.9, 1.4))
				take(pos, 5)
				counts.mushrooms += 1
			end
		end
		for _ = 1, math.floor(34 * area) do
			local pos = meadowSpot(5, ring[1], ring[2] - 20)
			if pos then
				flowerPatch(pos)
				take(pos, 5)
				counts.flowers += 1
			end
		end
	end
	-- flowers along the sanctuary edge, just behind each ranch
	local behind = BaseConfig.CentreRadius + BaseConfig.MaxSize / 2 + 30
	for k = 0, 7 do
		local pos = polar(k * 45, behind)
		flowerPatch(pos)
		flowerPatch(polar(k * 45 + 4, behind))
		flowerPatch(polar(k * 45 - 4, behind))
		counts.flowers += 3
	end
	return counts
end

----------------------------------------------------------------------
-- Buildings around the plaza
----------------------------------------------------------------------

local function sign(parent: Instance, cf: CFrame, width: number, height: number, lines: { string }, title: string, colour: Color3)
	local board = part({ Name = "Board", Size = Vector3.new(width, height, 0.8), CFrame = cf, Color = Color3.fromRGB(250, 245, 230), Parent = parent })
	for _, side in { -1, 1 } do
		-- from the ground (y = 0 in the plaza) up to the middle of the board
		part({ Name = "Post", Size = Vector3.new(1, cf.Y, 1), CFrame = cf * CFrame.new(side * (width / 2 - 1), -cf.Y / 2, 0.6), Color = Color3.fromRGB(140, 95, 60), Material = Enum.Material.Wood, Parent = parent })
	end
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.Parent = board
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 6)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.Parent = gui
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 14)
	pad.PaddingLeft = UDim.new(0, 18)
	pad.PaddingRight = UDim.new(0, 18)
	pad.Parent = gui
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.new(1, 0, 0, 56)
	t.Font = FONT
	t.TextScaled = true
	t.Text = title
	t.TextColor3 = colour
	t.Parent = gui
	for i, line in lines do
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Size = UDim2.new(1, 0, 0, 38)
		l.Font = FONT
		l.TextScaled = true
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Text = line
		l.TextColor3 = Color3.fromRGB(60, 50, 70)
		l.LayoutOrder = i
		l.Parent = gui
	end
	t.LayoutOrder = 0
	return board
end

local function fusionLab()
	local pos = polar(112.5, 100)
	local m = model("FusionLab")
	local base = CFrame.lookAt(Vector3.new(pos.X, 0, pos.Y), Vector3.new(0, 0, 0))
	cylinder(m, "Floor", 1.2, 34, base * CFrame.new(0, 0.6, 0), Color3.fromRGB(230, 220, 255), Enum.Material.Marble)
	cylinder(m, "Wall", 6, 31, base * CFrame.new(0, 4, 0), Color3.fromRGB(150, 110, 220))
	local dome = ball(m, "Dome", Vector3.new(30, 26, 30), base * CFrame.new(0, 7, 0), Color3.fromRGB(170, 230, 255), Enum.Material.Glass)
	dome.Transparency = 0.45
	cylinder(m, "Ring", 1.4, 31.5, base * CFrame.new(0, 7.2, 0), Color3.fromRGB(110, 255, 220), Enum.Material.Neon)
	local core = ball(m, "Core", Vector3.one * 7, base * CFrame.new(0, 10, 0), Color3.fromRGB(190, 120, 255), Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(190, 120, 255)
	light.Range = 24
	light.Brightness = 2
	light.Parent = core
	ball(m, "Antenna", Vector3.one * 2.4, base * CFrame.new(0, 21.5, 0), Color3.fromRGB(110, 255, 220), Enum.Material.Neon)
	local door = part({ Name = "Door", Size = Vector3.new(8, 9, 1.5), CFrame = base * CFrame.new(0, 4.5, -15.2), Color = Color3.fromRGB(90, 60, 150), Parent = m })
	billboard(door, "🧪 FUSION LAB", Color3.fromRGB(200, 170, 255), 16, 260)
	prompt(door, "FusionLabPrompt", "How to fuse", "🧪 Fusion Lab")
	take(pos, 22)
end

local function nursery()
	local pos = polar(67.5, 100)
	local m = model("BlobNursery")
	local base = CFrame.lookAt(Vector3.new(pos.X, 0, pos.Y), Vector3.new(0, 0, 0))
	cylinder(m, "Floor", 1.2, 28, base * CFrame.new(0, 0.6, 0), Color3.fromRGB(255, 240, 210), Enum.Material.WoodPlanks)
	local egg = ball(m, "Egg", Vector3.new(22, 30, 22), base * CFrame.new(0, 14, 0), Color3.fromRGB(255, 205, 225))
	egg.Material = Enum.Material.SmoothPlastic
	for i = 1, 7 do
		local a = i * 0.9
		local h = 6 + (i % 3) * 7
		ball(m, "Spot", Vector3.new(4, 4, 1.5), base * CFrame.Angles(0, a, 0) * CFrame.new(0, h, -10.6 + math.abs(h - 14) * 0.12), Color3.fromRGB(255, 160, 200))
	end
	part({ Name = "Roof", Shape = Enum.PartType.Ball, Size = Vector3.new(10, 4, 10), CFrame = base * CFrame.new(0, 29, 0), Color = Color3.fromRGB(255, 240, 160), Material = Enum.Material.Neon, Parent = m })
	local door = part({ Name = "Door", Size = Vector3.new(7, 9, 1.5), CFrame = base * CFrame.new(0, 4.5, -10.8), Color = Color3.fromRGB(200, 120, 80), Material = Enum.Material.Wood, Parent = m })
	billboard(door, "🥚 BLOB NURSERY", Color3.fromRGB(255, 200, 225), 26, 280)
	prompt(door, "NurseryPrompt", "Open Nursery", "🥚 Blob Nursery")
	-- a little nest of eggs by the door
	for i = -1, 1 do
		ball(m, "NestEgg", Vector3.new(2.4, 3, 2.4), base * CFrame.new(i * 3 + 7, 1.6, -13), FLOWER_COLOURS[i + 2])
	end
	take(pos, 18)
end

-- Old Phase 1 buildings in the plaza get new jobs
local function updatePlazaBuildings()
	local center = workspace.Map:FindFirstChild("Center")
	if not center then
		return
	end
	local shop = center:FindFirstChild("BlobShop")
	if shop then
		shop.Name = "UpgradeShop"
		for _, d in shop:GetDescendants() do
			if d:IsA("TextLabel") and d.Text:find("BLOB SHOP") then
				d.Text = "⬆️ UPGRADE SHOP"
			end
		end
		local trigger = shop:FindFirstChild("ShopTrigger")
		if trigger and trigger:IsA("BasePart") and not trigger:FindFirstChild("UpgradeShopPrompt") then
			prompt(trigger, "UpgradeShopPrompt", "Upgrades", "⬆️ Upgrade Shop")
		end
	end
	local portal = center:FindFirstChild("RebirthPortal")
	if portal then
		portal.Name = "TravelGate"
		for _, d in portal:GetDescendants() do
			if d:IsA("TextLabel") and d.Text:find("REBIRTH") then
				d.Text = "🗺️ TRAVEL GATE (soon)"
			end
		end
	end
end

local function howToPlay()
	local m = model("HowToPlay")
	local cf = CFrame.lookAt(Vector3.new(30, 7, 56), Vector3.new(0, 7, 0))
	sign(m, cf, 18, 12, {
		"1. Catch wild blobs around the island",
		"2. Bring them home to your plot",
		"3. Tap two blobs to fuse a new species",
		"4. Earn cash and unlock new biomes",
	}, "🌼 HOW TO PLAY", Color3.fromRGB(110, 190, 80))
end

-- Biome signposts where each path leaves the sanctuary
local function signposts()
	local m = model("Signposts")
	for _, biome in BiomeConfig.List do
		local layout = WorldConfig.GetLayout(biome.Id)
		if layout and layout.Angle then
			local pos = polar(layout.Angle + 4.2, WorldConfig.PathStartRadius - 12)
			local y = ground(pos.X, pos.Y)
			local post = part({ Name = "Post", Size = Vector3.new(1.2, 10, 1.2), CFrame = CFrame.new(pos.X, y + 5, pos.Y), Color = Color3.fromRGB(140, 95, 60), Material = Enum.Material.Wood, Parent = m })
			local toward = polar(layout.Angle, WorldConfig.PathStartRadius + 40)
			local arrow = part({
				Name = "Arrow",
				Size = Vector3.new(9, 2.4, 0.6),
				CFrame = CFrame.lookAt(Vector3.new(pos.X, y + 8.5, pos.Y), Vector3.new(toward.X, y + 8.5, toward.Y)) * CFrame.Angles(0, math.rad(90), 0),
				Color = biome.Accent,
				Parent = m,
			})
			billboard(post, biome.Icon .. " " .. biome.Name, biome.Accent:Lerp(WHITE, 0.3), 8, 220)
			arrow.CanCollide = false
		end
	end
end

----------------------------------------------------------------------

function MeadowsBuilder.Build()
	local map = workspace:WaitForChild("Map")
	local old = map:FindFirstChild("Meadows")
	if old then
		old:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "Meadows"
	table.clear(taken)
	rng = Random.new(WorldConfig.Seed + 7)
	-- keep the plaza, plots and the 7 old trees clear
	take(Vector2.zero, 150)
	for _, item in (map:FindFirstChild("Decorations") or folder):GetChildren() do
		if item:IsA("Model") then
			local p = item:GetPivot().Position
			take(Vector2.new(p.X, p.Z), 10)
		end
	end
	for k = 0, 7 do
		-- ranch footprints (up to 400 x 400, gate at radius 640)
		take(polar(k * 45, BaseConfig.CentreRadius), BaseConfig.MaxSize * 0.72)
	end

	paintPaths()
	makePonds()
	makeWaterfall()
	fusionLab()
	nursery()
	updatePlazaBuildings()
	howToPlay()
	signposts()
	local counts = scatter()
	folder.Parent = map
	local parts = 0
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
		end
	end
	print(TAG, string.format("Built Meadows: %d trees, %d flower patches, %d boulders, %d mushrooms, %d parts in all.", counts.trees, counts.flowers, counts.rocks, counts.mushrooms, parts))
	return parts
end

return MeadowsBuilder
