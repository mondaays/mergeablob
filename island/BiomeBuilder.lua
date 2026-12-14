-- BiomeBuilder (ModuleScript)
-- Location: ServerStorage > WorldTools > BiomeBuilder
-- Edit-mode tool for island step 3. It dresses the seven outer biomes with
-- a landmark each and themed scenery, keeping the paths, the entrance gates
-- and water clear:
--   Fruit Paradise   Great Fruit Tree, fruit trees, giant fruit, fruit crates
--   Wild Jungle      Temple of the Ancients, tall jungle trees, ferns, ruins
--   Coral Coast      Lighthouse, palm trees, coral, shells, starfish
--   Ember Valley     Ember Forge, lava glow in the volcano crater, basalt
--                    pillars, obsidian spikes, dead trees
--   Frozen Highlands Frost Spire, snowy pines, ice crystals, snowmen
--   Candy Kingdom    Gingerbread Castle, lollipops, candy canes, gumdrops
--   Cosmic Peaks     Star Observatory, crystal clusters, floating rocks, star orbs
--
--   require(game.ServerStorage.WorldTools.BiomeBuilder).Build()          -- all
--   require(game.ServerStorage.WorldTools.BiomeBuilder).Build("Jungle")  -- one
--
-- Everything goes in Workspace > Map > BiomeDecor > <BiomeId> (rebuilt each
-- run). Props sit on the terrain found by raycasting, so build the terrain
-- (WorldGenerator.Generate) first.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))
local BiomeConfig = require(Shared:WaitForChild("BiomeConfig"))

local BiomeBuilder = {}

local TAG = "[BiomeBuilder]"
local FONT = Enum.Font.FredokaOne
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local rng = Random.new(WorldConfig.Seed + 11)
local folder: Instance
local taken: { { Pos: Vector2, Radius: number } } = {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { workspace.Terrain }

----------------------------------------------------------------------
-- Small helpers
----------------------------------------------------------------------

local function part(props: { [string]: any }): BasePart
	local p: BasePart = Instance.new(props.ClassName or "Part") :: any
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		if key ~= "Parent" and key ~= "ClassName" then
			(p :: any)[key] = value
		end
	end
	p.Parent = props.Parent
	return p
end

local function block(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): BasePart
	return part({ Name = name, Size = size, CFrame = cf, Color = color, Material = material or Enum.Material.SmoothPlastic, Parent = parent })
end

local function ball(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): BasePart
	return part({ Name = name, Shape = Enum.PartType.Ball, Size = size, CFrame = cf, Color = color, Material = material or Enum.Material.SmoothPlastic, Parent = parent })
end

-- Vertical cylinder centred on cf (cylinders point along X, so turn it up)
local function cylinder(parent: Instance, name: string, height: number, diameter: number, cf: CFrame, color: Color3, material: Enum.Material?): BasePart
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

-- A cylinder from point a to point b
local function beam(parent: Instance, name: string, a: Vector3, b: Vector3, diameter: number, color: Color3, material: Enum.Material?): BasePart
	local length = (b - a).Magnitude
	local cf = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0)
	return part({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(length, diameter, diameter),
		CFrame = cf,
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

local function light(parent: BasePart, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
end

local function billboard(parent: BasePart, text: string, color: Color3, offset: number, width: number)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = UDim2.fromOffset(width, 50)
	gui.StudsOffset = Vector3.new(0, offset, 0)
	gui.MaxDistance = 260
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

-- Small props: no shadows, not queryable, no collision
local function soft(m: Instance)
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.CastShadow = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
end

local function pick<T>(list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

local function turn(): CFrame
	return CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
end

----------------------------------------------------------------------
-- Placement
----------------------------------------------------------------------

type Ground = { Pos: Vector3, Normal: Vector3, Material: Enum.Material }

local function groundAt(x: number, z: number): Ground?
	local hit = workspace:Raycast(Vector3.new(x, 700, z), Vector3.new(0, -900, 0), rayParams)
	if not hit then
		return nil
	end
	return { Pos = hit.Position, Normal = hit.Normal, Material = hit.Material }
end

local function distToPath(pos: Vector2, points: { Vector2 }): number
	local best = math.huge
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local ab = b - a
		local t = math.clamp((pos - a):Dot(ab) / ab:Dot(ab), 0, 1)
		best = math.min(best, (a + ab * t - pos).Magnitude)
	end
	return best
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

-- A random open spot inside the biome: not on its path, the entrance, a
-- ridge, water, lava or a steep slope. Returns the ground hit.
local function spotIn(biomeId: string, radius: number, maxSlope: number?): Ground?
	local layout = WorldConfig.GetLayout(biomeId)
	if not layout then
		return nil
	end
	local centre = WorldConfig.GetCentre(biomeId)
	local path = WorldConfig.GetPath(biomeId)
	local entrance = WorldConfig.GetEntrance(biomeId)
	for _ = 1, 50 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = math.sqrt(rng:NextNumber()) * layout.Radius * 1.35
		local pos = centre + Vector2.new(math.cos(a), math.sin(a)) * r
		local id, _, edge = WorldConfig.Classify(pos.X, pos.Y)
		if id == biomeId and edge > WorldConfig.RidgeHalfWidth + radius and isFree(pos, radius)
			and WorldConfig.CoastDistance(pos.X, pos.Y) > WorldConfig.BeachWidth * 0.4 + radius
			and distToPath(pos, path) > WorldConfig.PathHalfWidth + WorldConfig.PathBlend + radius
			and (not entrance or (entrance.Position - pos).Magnitude > 40 + radius) then
			local g = groundAt(pos.X, pos.Y)
			if g and g.Material ~= Enum.Material.Water and g.Material ~= Enum.Material.CrackedLava
				and g.Normal.Y > (maxSlope or 0.8) and g.Pos.Y > WorldConfig.SeaLevel + 1 then
				take(pos, radius)
				return g
			end
		end
	end
	return nil
end

-- Scatter `count` props made by `make(groundHit, scale)`
local function scatter(biomeId: string, count: number, radius: number, make: (Ground, number) -> (), minScale: number?, maxScale: number?): number
	local made = 0
	for _ = 1, count do
		local scale = rng:NextNumber(minScale or 0.85, maxScale or 1.25)
		local g = spotIn(biomeId, radius * scale)
		if g then
			make(g, scale)
			made += 1
		end
	end
	return made
end

-- Where the landmark goes: the biome centre (or the nearest good spot to it)
local function landmarkSpot(biomeId: string, radius: number, offset: Vector2?): Ground
	local centre = WorldConfig.GetCentre(biomeId) + (offset or Vector2.zero)
	local best: Ground? = nil
	for ring = 0, 6 do
		for k = 0, 7 do
			local pos = centre + Vector2.new(math.cos(k * math.pi / 4), math.sin(k * math.pi / 4)) * ring * 18
			local g = groundAt(pos.X, pos.Y)
			if g and g.Material ~= Enum.Material.Water and g.Material ~= Enum.Material.CrackedLava and g.Normal.Y > 0.85 then
				best = g
				break
			end
		end
		if best then
			break
		end
	end
	local g = best or (groundAt(centre.X, centre.Y) :: Ground)
	-- stand on the highest point under the footprint so nothing is buried
	local top = g.Pos.Y
	for k = 0, 11 do
		local a = k * math.pi / 6
		for _, r in { radius * 0.25, radius * 0.5 } do
			local h = groundAt(g.Pos.X + math.cos(a) * r, g.Pos.Z + math.sin(a) * r)
			if h then
				top = math.max(top, h.Pos.Y)
			end
		end
	end
	g = { Pos = Vector3.new(g.Pos.X, top, g.Pos.Z), Normal = g.Normal, Material = g.Material }
	take(Vector2.new(g.Pos.X, g.Pos.Z), radius)
	return g
end

-- Facing toward the sanctuary (the way players arrive)
local function faceHome(pos: Vector3): CFrame
	return CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0))
end

-- A stone plinth sunk into the slope so a landmark never floats
local function plinth(parent: Instance, g: Ground, size: Vector3, color: Color3, material: Enum.Material)
	block(parent, "Base", Vector3.new(size.X, size.Y + 40, size.Z), CFrame.new(g.Pos - Vector3.new(0, 20 - size.Y / 2, 0)), color, material)
end

----------------------------------------------------------------------
-- Fruit Paradise
----------------------------------------------------------------------

local FRUIT_COLOURS = {
	Color3.fromRGB(235, 50, 60), Color3.fromRGB(255, 150, 30), Color3.fromRGB(255, 220, 60),
	Color3.fromRGB(160, 220, 60), Color3.fromRGB(240, 90, 160), Color3.fromRGB(140, 60, 200),
}

local function fruitTree(g: Ground, s: number)
	local m = model("FruitTree")
	local p = g.Pos
	local h = 14 * s
	cylinder(m, "Trunk", h, 2.8 * s, CFrame.new(p + Vector3.new(0, h / 2 - 1, 0)), Color3.fromRGB(150, 100, 60), Enum.Material.Wood)
	local top = p + Vector3.new(0, h + 2 * s, 0)
	local leaf = Color3.fromRGB(110, 200, 70):Lerp(Color3.fromRGB(70, 170, 90), rng:NextNumber())
	ball(m, "Leaves", Vector3.new(17, 12, 17) * s, CFrame.new(top), leaf, Enum.Material.Grass)
	ball(m, "Leaves", Vector3.new(11, 9, 11) * s, CFrame.new(top + Vector3.new(4, 3, -2) * s), leaf:Lerp(WHITE, 0.1), Enum.Material.Grass)
	local fruit = pick(FRUIT_COLOURS)
	for i = 1, 6 do
		local a = i * math.pi / 3 + rng:NextNumber(-0.3, 0.3)
		local f = ball(m, "Fruit", Vector3.one * 2.4 * s, CFrame.new(top + Vector3.new(math.cos(a) * 7.6 * s, rng:NextNumber(-3, 1) * s, math.sin(a) * 7.6 * s)), fruit)
		f.CastShadow = false
	end
end

local function giantFruit(g: Ground, s: number)
	local m = model("GiantFruit")
	local p = g.Pos
	local kind = rng:NextInteger(1, 4)
	if kind == 1 then -- watermelon
		ball(m, "Melon", Vector3.new(12, 9, 9) * s, CFrame.new(p + Vector3.new(0, 3.5 * s, 0)) * turn(), Color3.fromRGB(60, 160, 60))
		ball(m, "Stripe", Vector3.new(12.2, 6, 9.2) * s, CFrame.new(p + Vector3.new(0, 3.5 * s, 0)), Color3.fromRGB(40, 120, 40))
	elseif kind == 2 then -- orange
		ball(m, "Orange", Vector3.one * 8 * s, CFrame.new(p + Vector3.new(0, 3.5 * s, 0)), Color3.fromRGB(255, 150, 30))
		ball(m, "Leaf", Vector3.new(3, 0.8, 1.6) * s, CFrame.new(p + Vector3.new(1, 7.6 * s, 0)), Color3.fromRGB(80, 170, 60))
	elseif kind == 3 then -- pineapple
		cylinder(m, "Body", 8 * s, 6 * s, CFrame.new(p + Vector3.new(0, 4 * s, 0)), Color3.fromRGB(235, 185, 50), Enum.Material.Cobblestone)
		for i = 1, 5 do
			local a = i * math.pi * 2 / 5
			block(m, "Crown", Vector3.new(1, 5, 2.2) * s, CFrame.new(p + Vector3.new(math.cos(a) * 0.8 * s, 9.5 * s, math.sin(a) * 0.8 * s)) * CFrame.Angles(0, -a, math.rad(20)), Color3.fromRGB(70, 160, 60))
		end
	else -- strawberry
		ball(m, "Berry", Vector3.new(7, 8, 7) * s, CFrame.new(p + Vector3.new(0, 3.6 * s, 0)), Color3.fromRGB(230, 40, 60))
		ball(m, "Top", Vector3.new(5, 1.2, 5) * s, CFrame.new(p + Vector3.new(0, 7.6 * s, 0)), Color3.fromRGB(70, 160, 60))
	end
end

local function fruitCrate(g: Ground, s: number)
	local m = model("FruitCrate")
	local cf = CFrame.new(g.Pos + Vector3.new(0, 1.4 * s, 0)) * turn()
	block(m, "Crate", Vector3.new(5, 3, 4) * s, cf, Color3.fromRGB(190, 140, 80), Enum.Material.WoodPlanks)
	local fruit = pick(FRUIT_COLOURS)
	for i = -1, 1 do
		ball(m, "Fruit", Vector3.one * 1.6 * s, cf * CFrame.new(i * 1.4 * s, 1.6 * s, 0), fruit)
	end
	soft(m)
end

local function buildFruit(): string
	local g = landmarkSpot("Fruit", 40)
	local m = model("GreatFruitTree")
	local p = g.Pos
	cylinder(m, "Trunk", 54, 14, CFrame.new(p + Vector3.new(0, 25, 0)), Color3.fromRGB(140, 92, 56), Enum.Material.Wood)
	for i = 1, 5 do -- roots
		local a = i * math.pi * 2 / 5
		beam(m, "Root", p + Vector3.new(0, 6, 0), p + Vector3.new(math.cos(a) * 13, -1, math.sin(a) * 13), 4, Color3.fromRGB(130, 85, 50), Enum.Material.Wood)
	end
	local top = p + Vector3.new(0, 56, 0)
	ball(m, "Canopy", Vector3.new(58, 34, 58), CFrame.new(top), Color3.fromRGB(110, 205, 80), Enum.Material.Grass)
	for i = 1, 6 do
		local a = i * math.pi / 3
		ball(m, "Canopy", Vector3.new(30, 22, 30), CFrame.new(top + Vector3.new(math.cos(a) * 24, rng:NextNumber(-6, 6), math.sin(a) * 24)), Color3.fromRGB(95, 190, 75):Lerp(WHITE, rng:NextNumber(0, 0.12)), Enum.Material.Grass)
	end
	for i = 1, 14 do
		local a = i * math.pi * 2 / 14
		local f = ball(m, "Fruit", Vector3.one * 5, CFrame.new(top + Vector3.new(math.cos(a) * 30, rng:NextNumber(-14, -6), math.sin(a) * 30)), FRUIT_COLOURS[(i % #FRUIT_COLOURS) + 1])
		f.CastShadow = false
	end
	local sign = block(m, "Sign", Vector3.new(1, 1, 1), CFrame.new(p + Vector3.new(0, 4, 0)), WHITE)
	sign.Transparency = 1
	sign.CanCollide = false
	billboard(sign, "🍎 The Great Fruit Tree", Color3.fromRGB(255, 230, 120), 82, 260)
	-- ring of crates round the trunk
	for i = 1, 6 do
		local a = i * math.pi / 3 + 0.3
		local pos = Vector2.new(p.X + math.cos(a) * 16, p.Z + math.sin(a) * 16)
		local cg = groundAt(pos.X, pos.Y)
		if cg then
			fruitCrate(cg, 1)
		end
	end
	local n = scatter("Fruit", 34, 10, fruitTree)
	n += scatter("Fruit", 14, 6, giantFruit, 0.8, 1.4)
	n += scatter("Fruit", 12, 3, fruitCrate)
	return string.format("Great Fruit Tree + %d props", n)
end

----------------------------------------------------------------------
-- Wild Jungle
----------------------------------------------------------------------

local function jungleTree(g: Ground, s: number)
	local m = model("JungleTree")
	local p = g.Pos
	local h = rng:NextNumber(24, 34) * s
	local lean = Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3)) * s
	local top = p + Vector3.new(0, h, 0) + lean
	beam(m, "Trunk", p - Vector3.new(0, 1, 0), top, 3 * s, Color3.fromRGB(110, 80, 55), Enum.Material.Wood)
	local leaf = Color3.fromRGB(40, 140, 60):Lerp(Color3.fromRGB(70, 170, 50), rng:NextNumber())
	ball(m, "Leaves", Vector3.new(28, 9, 28) * s, CFrame.new(top), leaf, Enum.Material.Grass)
	ball(m, "Leaves", Vector3.new(18, 8, 18) * s, CFrame.new(top + Vector3.new(0, 4, 0) * s), leaf:Lerp(WHITE, 0.08), Enum.Material.Grass)
	ball(m, "Leaves", Vector3.new(14, 7, 14) * s, CFrame.new(top + Vector3.new(8, -1, 5) * s), leaf:Lerp(BLACK, 0.08), Enum.Material.Grass)
	for i = 1, 3 do -- hanging vines
		local a = rng:NextNumber(0, math.pi * 2)
		local len = rng:NextNumber(6, 12) * s
		local at = top + Vector3.new(math.cos(a) * 7 * s, -2 * s - len / 2, math.sin(a) * 7 * s)
		local v = block(m, "Vine", Vector3.new(0.4, len, 0.4) * Vector3.new(s, 1, s), CFrame.new(at), Color3.fromRGB(60, 150, 50), Enum.Material.Grass)
		v.CanCollide = false
		v.CastShadow = false
	end
end

local function fern(g: Ground, s: number)
	local m = model("Fern")
	local colour = Color3.fromRGB(60, 160, 70):Lerp(Color3.fromRGB(100, 190, 60), rng:NextNumber())
	for i = 1, 6 do
		local a = i * math.pi / 3 + rng:NextNumber(-0.2, 0.2)
		block(m, "Frond", Vector3.new(1.8, 0.3, 7) * s, CFrame.new(g.Pos + Vector3.new(0, 1.2 * s, 0)) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -3 * s) * CFrame.Angles(math.rad(25), 0, 0), colour, Enum.Material.Grass)
	end
	soft(m)
end

local function bush(g: Ground, s: number)
	local m = model("Bush")
	local colour = Color3.fromRGB(50, 150, 60):Lerp(Color3.fromRGB(90, 180, 50), rng:NextNumber())
	ball(m, "Leaves", Vector3.new(8, 6, 8) * s, CFrame.new(g.Pos + Vector3.new(0, 1.6 * s, 0)), colour, Enum.Material.Grass)
	ball(m, "Leaves", Vector3.new(5, 4, 5) * s, CFrame.new(g.Pos + Vector3.new(3 * s, 1 * s, 1 * s)), colour:Lerp(WHITE, 0.1), Enum.Material.Grass)
	if rng:NextNumber() < 0.4 then
		ball(m, "Flower", Vector3.one * 1.2 * s, CFrame.new(g.Pos + Vector3.new(-1 * s, 4.4 * s, 1 * s)), Color3.fromRGB(255, 90, 140))
	end
	soft(m)
end

local MOSSY = Color3.fromRGB(120, 140, 110)

local function ruin(g: Ground, s: number)
	local m = model("Ruin")
	local h = rng:NextNumber(6, 14) * s
	local cf = CFrame.new(g.Pos + Vector3.new(0, h / 2 - 1, 0)) * turn() * CFrame.Angles(math.rad(rng:NextNumber(-6, 6)), 0, 0)
	block(m, "Pillar", Vector3.new(4, h, 4) * Vector3.new(s, 1, s), cf, MOSSY, Enum.Material.Cobblestone)
	ball(m, "Moss", Vector3.new(5, 1.6, 5) * s, cf * CFrame.new(0, h / 2, 0), Color3.fromRGB(90, 170, 70), Enum.Material.Grass)
end

local function buildJungle(): string
	local g = landmarkSpot("Jungle", 46)
	local m = model("TempleOfTheAncients")
	local face = faceHome(g.Pos)
	local base = CFrame.new(g.Pos) * (face - face.Position)
	block(m, "Base", Vector3.new(48, 14, 48), base * CFrame.new(0, -6, 0), MOSSY, Enum.Material.Cobblestone)
	local tiers = { { 40, 6 }, { 32, 6 }, { 24, 6 }, { 16, 6 } }
	local y = 1
	for i, t in tiers do
		block(m, "Tier" .. i, Vector3.new(t[1], t[2], t[1]), base * CFrame.new(0, y + t[2] / 2, 0), MOSSY:Lerp(Color3.fromRGB(150, 150, 130), i * 0.05), Enum.Material.Cobblestone)
		y += t[2]
	end
	-- front stairs (toward the sanctuary, -Z of the face frame)
	for i = 0, 11 do
		block(m, "Step", Vector3.new(10, 2, 2.2), base * CFrame.new(0, 1 + i * 2, -21 + i * 1.65), Color3.fromRGB(160, 160, 140), Enum.Material.Slate)
	end
	-- shrine on top
	local top = base * CFrame.new(0, y, 0)
	for _, x in { -5, 5 } do
		for _, z in { -5, 5 } do
			block(m, "Column", Vector3.new(2, 9, 2), top * CFrame.new(x, 4.5, z), Color3.fromRGB(170, 170, 150), Enum.Material.Cobblestone)
		end
	end
	block(m, "Roof", Vector3.new(14, 2, 14), top * CFrame.new(0, 10, 0), MOSSY, Enum.Material.Cobblestone)
	local gem = part({ Name = "Gem", Shape = Enum.PartType.Ball, Size = Vector3.one * 3.4, CFrame = top * CFrame.new(0, 4, 0), Color = Color3.fromRGB(80, 255, 140), Material = Enum.Material.Neon, CanCollide = false, Parent = m })
	light(gem, Color3.fromRGB(80, 255, 140), 24, 2)
	billboard(gem, "🗿 Temple of the Ancients", Color3.fromRGB(170, 255, 170), 10, 300)
	-- vines draped on the tiers
	for i = 1, 10 do
		local a = i * math.pi * 2 / 10
		local v = block(m, "Vine", Vector3.new(0.6, 10, 0.6), base * CFrame.new(math.cos(a) * 19, 8, math.sin(a) * 19), Color3.fromRGB(60, 150, 50), Enum.Material.Grass)
		v.CanCollide = false
	end
	local n = scatter("Jungle", 44, 9, jungleTree)
	n += scatter("Jungle", 40, 4, fern)
	n += scatter("Jungle", 26, 5, bush)
	n += scatter("Jungle", 12, 4, ruin)
	return string.format("Temple of the Ancients + %d props", n)
end

----------------------------------------------------------------------
-- Coral Coast
----------------------------------------------------------------------

local CORAL_COLOURS = { Color3.fromRGB(255, 110, 130), Color3.fromRGB(255, 160, 80), Color3.fromRGB(190, 110, 255), Color3.fromRGB(90, 220, 220) }

local function palm(g: Ground, s: number)
	local m = model("Palm")
	local p = g.Pos - Vector3.new(0, 0.5, 0)
	local dir = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1))
	dir = if dir.Magnitude > 0.1 then dir.Unit else Vector3.xAxis
	local last = p
	for i = 1, 5 do
		local t = i / 5
		local nextP = p + Vector3.new(0, 4.4 * i * s, 0) + dir * (t * t * 6 * s)
		beam(m, "Trunk", last, nextP, (2.4 - t * 0.6) * s, Color3.fromRGB(180, 140, 90), Enum.Material.Wood)
		last = nextP
	end
	for i = 1, 7 do
		local a = i * math.pi * 2 / 7
		block(m, "Frond", Vector3.new(2.6, 0.3, 11) * s, CFrame.new(last) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -5 * s) * CFrame.Angles(math.rad(-22), 0, 0), Color3.fromRGB(70, 180, 70), Enum.Material.Grass)
	end
	for i = 1, 3 do
		ball(m, "Coconut", Vector3.one * 1.6 * s, CFrame.new(last + Vector3.new(math.cos(i * 2) * 1.2, -1, math.sin(i * 2) * 1.2) * s), Color3.fromRGB(120, 80, 50))
	end
end

local function coral(g: Ground, s: number)
	local m = model("Coral")
	local colour = pick(CORAL_COLOURS)
	local base = g.Pos
	for i = 1, rng:NextInteger(3, 5) do
		local a = rng:NextNumber(0, math.pi * 2)
		local tip = base + Vector3.new(math.cos(a) * 2.5, rng:NextNumber(4, 8), math.sin(a) * 2.5) * s
		beam(m, "Branch", base, tip, 1.1 * s, colour)
		ball(m, "Tip", Vector3.one * 1.6 * s, CFrame.new(tip), colour:Lerp(WHITE, 0.25))
	end
	soft(m)
end

local function shell(g: Ground, s: number)
	local m = model("Shell")
	local colour = pick({ Color3.fromRGB(255, 220, 200), Color3.fromRGB(255, 190, 210), Color3.fromRGB(250, 240, 220) })
	local cf = CFrame.new(g.Pos) * turn()
	ball(m, "Shell", Vector3.new(4, 2.4, 3.4) * s, cf, colour, Enum.Material.Marble)
	for i = -2, 2 do
		block(m, "Ridge", Vector3.new(0.3, 1.3, 3.2) * s, cf * CFrame.new(i * 0.7 * s, 0.4 * s, 0), colour:Lerp(BLACK, 0.1))
	end
	soft(m)
end

local function starfish(g: Ground, s: number)
	local m = model("Starfish")
	local colour = pick({ Color3.fromRGB(255, 120, 80), Color3.fromRGB(255, 200, 60), Color3.fromRGB(240, 90, 150) })
	local cf = CFrame.new(g.Pos + Vector3.new(0, 0.3, 0)) * turn()
	for i = 1, 5 do
		block(m, "Arm", Vector3.new(1, 0.5, 2.6) * s, cf * CFrame.Angles(0, i * math.pi * 2 / 5, 0) * CFrame.new(0, 0, -1.3 * s), colour)
	end
	soft(m)
end

local function buildCoral(): string
	-- the lighthouse stands on the seaward side of the biome
	local outward = WorldConfig.Polar(67.5, 1).Unit * 120
	local g = landmarkSpot("Coral", 24, outward)
	local m = model("Lighthouse")
	local p = g.Pos
	plinth(m, g, Vector3.new(22, 4, 22), Color3.fromRGB(150, 140, 125), Enum.Material.Rock)
	for i = 0, 5 do
		local colour = if i % 2 == 0 then Color3.fromRGB(245, 245, 245) else Color3.fromRGB(220, 60, 60)
		cylinder(m, "Tower", 9, 14 - i * 1.2, CFrame.new(p + Vector3.new(0, 8.5 + i * 9, 0)), colour)
	end
	local top = p + Vector3.new(0, 62, 0)
	cylinder(m, "Balcony", 1.2, 12, CFrame.new(top), Color3.fromRGB(60, 60, 70), Enum.Material.Metal)
	local lamp = part({ Name = "Lamp", Shape = Enum.PartType.Ball, Size = Vector3.one * 6, CFrame = CFrame.new(top + Vector3.new(0, 4, 0)), Color = Color3.fromRGB(255, 240, 150), Material = Enum.Material.Neon, CanCollide = false, Parent = m })
	light(lamp, Color3.fromRGB(255, 230, 150), 60, 3)
	ball(m, "Cap", Vector3.new(9, 5, 9), CFrame.new(top + Vector3.new(0, 8, 0)), Color3.fromRGB(220, 60, 60))
	billboard(lamp, "🏝️ Coral Lighthouse", Color3.fromRGB(150, 240, 255), 9, 260)
	local n = scatter("Coral", 34, 8, palm)
	n += scatter("Coral", 30, 3, coral)
	n += scatter("Coral", 20, 2, shell)
	n += scatter("Coral", 20, 2, starfish)
	return string.format("Lighthouse + %d props", n)
end

----------------------------------------------------------------------
-- Ember Valley
----------------------------------------------------------------------

local function basaltPillars(g: Ground, s: number)
	local m = model("BasaltPillars")
	for i = 1, rng:NextInteger(3, 6) do
		local a = rng:NextNumber(0, math.pi * 2)
		local h = rng:NextNumber(5, 14) * s
		local off = Vector3.new(math.cos(a), 0, math.sin(a)) * rng:NextNumber(0, 3.5) * s
		cylinder(m, "Pillar", h, 3 * s, CFrame.new(g.Pos + off + Vector3.new(0, h / 2 - 1, 0)), Color3.fromRGB(60, 50, 52), Enum.Material.Basalt)
	end
end

local function spike(g: Ground, s: number)
	local m = model("ObsidianSpike")
	for i = 1, rng:NextInteger(2, 4) do
		local h = rng:NextNumber(14, 26) * s
		local cf = CFrame.new(g.Pos + Vector3.new(rng:NextNumber(-3, 3), h * 0.3, rng:NextNumber(-3, 3)) * Vector3.new(s, 1, s)) * CFrame.Angles(math.rad(rng:NextNumber(-15, 15)), 0, math.rad(rng:NextNumber(-15, 15)))
		ball(m, "Spike", Vector3.new(4.2 * s, h, 4.2 * s), cf, Color3.fromRGB(45, 30, 60), Enum.Material.Glass)
	end
end

local function lavaRock(g: Ground, s: number)
	local m = model("LavaRock")
	ball(m, "Rock", Vector3.new(7, 5, 6) * s, CFrame.new(g.Pos + Vector3.new(0, 1.2 * s, 0)) * turn(), Color3.fromRGB(70, 55, 55), Enum.Material.Basalt)
	local glow = block(m, "Crack", Vector3.new(0.6, 0.6, 5) * s, CFrame.new(g.Pos + Vector3.new(0, 3.4 * s, 0)) * turn(), Color3.fromRGB(255, 110, 30), Enum.Material.Neon)
	glow.CanCollide = false
	glow.CastShadow = false
end

local function deadTree(g: Ground, s: number)
	local m = model("DeadTree")
	local top = g.Pos + Vector3.new(rng:NextNumber(-1.5, 1.5), 13 * s, rng:NextNumber(-1.5, 1.5))
	beam(m, "Trunk", g.Pos - Vector3.new(0, 1, 0), top, 1.8 * s, Color3.fromRGB(50, 40, 38), Enum.Material.Wood)
	for i = 1, 3 do
		local a = rng:NextNumber(0, math.pi * 2)
		local from = g.Pos:Lerp(top, rng:NextNumber(0.5, 0.9))
		beam(m, "Branch", from, from + Vector3.new(math.cos(a) * 5, 4, math.sin(a) * 5) * s, 0.9 * s, Color3.fromRGB(55, 44, 40), Enum.Material.Wood)
	end
end

local function buildVolcanic(): string
	-- lava glow and smoke in the volcano crater
	local volcano = WorldConfig.Volcano
	local vc = WorldConfig.Polar(volcano.Angle, volcano.Distance)
	local crater = groundAt(vc.X, vc.Y)
	local m = model("VolcanoCrater")
	if crater then
		take(Vector2.new(vc.X, vc.Y), volcano.CraterRadius + 20)
		local pool = cylinder(m, "LavaPool", 2, volcano.CraterRadius * 1.5, CFrame.new(crater.Pos + Vector3.new(0, 1, 0)), Color3.fromRGB(255, 100, 20), Enum.Material.Neon)
		pool.CanCollide = false
		light(pool, Color3.fromRGB(255, 120, 40), 60, 4)
		local smoke = Instance.new("ParticleEmitter")
		smoke.Name = "Smoke"
		smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
		smoke.Rate = 6
		smoke.Lifetime = NumberRange.new(8, 12)
		smoke.Speed = NumberRange.new(8, 14)
		smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 14), NumberSequenceKeypoint.new(1, 40) })
		smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
		smoke.Color = ColorSequence.new(Color3.fromRGB(90, 80, 80))
		smoke.EmissionDirection = Enum.NormalId.Right -- the cylinder's axis points up
		smoke.Parent = pool
		local embers = Instance.new("ParticleEmitter")
		embers.Name = "Embers"
		embers.Rate = 12
		embers.Lifetime = NumberRange.new(2, 4)
		embers.Speed = NumberRange.new(10, 22)
		embers.SpreadAngle = Vector2.new(30, 30)
		embers.Size = NumberSequence.new(0.6)
		embers.LightEmission = 1
		embers.Color = ColorSequence.new(Color3.fromRGB(255, 160, 40))
		embers.EmissionDirection = Enum.NormalId.Right
		embers.Parent = pool
	end
	-- the Ember Forge: a basalt arch over a lava basin, at the biome centre
	local g = landmarkSpot("Volcanic", 30)
	local f = model("EmberForge")
	local face = faceHome(g.Pos)
	local base = CFrame.new(g.Pos) * (face - face.Position)
	plinth(f, g, Vector3.new(30, 2, 22), Color3.fromRGB(60, 50, 52), Enum.Material.Basalt)
	for _, x in { -11, 11 } do
		block(f, "Leg", Vector3.new(5, 22, 6), base * CFrame.new(x, 13, 0), Color3.fromRGB(55, 46, 48), Enum.Material.Basalt)
	end
	block(f, "Lintel", Vector3.new(30, 5, 7), base * CFrame.new(0, 26, 0), Color3.fromRGB(50, 40, 44), Enum.Material.Basalt)
	local basin = cylinder(f, "LavaBasin", 1.4, 10, base * CFrame.new(0, 2.8, 0), Color3.fromRGB(255, 110, 30), Enum.Material.Neon)
	basin.CanCollide = false
	light(basin, Color3.fromRGB(255, 120, 40), 30, 3)
	cylinder(f, "BasinRim", 2, 12, base * CFrame.new(0, 2.2, 0), Color3.fromRGB(40, 34, 36), Enum.Material.Basalt)
	billboard(basin, "🔥 The Ember Forge", Color3.fromRGB(255, 180, 90), 28, 260)
	local n = scatter("Volcanic", 24, 7, basaltPillars)
	n += scatter("Volcanic", 22, 5, spike)
	n += scatter("Volcanic", 22, 5, lavaRock)
	n += scatter("Volcanic", 18, 6, deadTree)
	return string.format("Ember Forge + crater glow + %d props", n)
end

----------------------------------------------------------------------
-- Frozen Highlands
----------------------------------------------------------------------

local ICE = Color3.fromRGB(170, 230, 255)

local function pine(g: Ground, s: number)
	local m = model("SnowPine")
	local p = g.Pos
	cylinder(m, "Trunk", 6 * s, 2 * s, CFrame.new(p + Vector3.new(0, 2 * s, 0)), Color3.fromRGB(100, 70, 50), Enum.Material.Wood)
	local green = Color3.fromRGB(40, 110, 80):Lerp(Color3.fromRGB(60, 130, 90), rng:NextNumber())
	for i = 0, 3 do
		local w = (14 - i * 3.2) * s
		local y = (6 + i * 4.6) * s
		ball(m, "Needles", Vector3.new(w, 5 * s, w), CFrame.new(p + Vector3.new(0, y, 0)), green, Enum.Material.Grass)
		ball(m, "Snow", Vector3.new(w * 0.8, 2 * s, w * 0.8), CFrame.new(p + Vector3.new(0, y + 2 * s, 0)), Color3.fromRGB(245, 250, 255), Enum.Material.Snow)
	end
end

local function iceCrystal(g: Ground, s: number)
	local m = model("IceCrystal")
	for i = 1, rng:NextInteger(3, 5) do
		local h = rng:NextNumber(5, 12) * s
		local cf = CFrame.new(g.Pos + Vector3.new(0, h * 0.3, 0)) * CFrame.Angles(math.rad(rng:NextNumber(-25, 25)), rng:NextNumber(0, 6), math.rad(rng:NextNumber(-25, 25)))
		local c = block(m, "Crystal", Vector3.new(1.8 * s, h, 1.8 * s), cf * CFrame.new(0, h / 2, 0), ICE, Enum.Material.Glass)
		c.Transparency = 0.25
	end
end

local function snowman(g: Ground, s: number)
	local m = model("Snowman")
	local p = g.Pos
	local cf = CFrame.new(p) * (faceHome(p) - faceHome(p).Position)
	ball(m, "Bottom", Vector3.one * 6 * s, cf * CFrame.new(0, 2.4 * s, 0), WHITE, Enum.Material.Snow)
	ball(m, "Middle", Vector3.one * 4.4 * s, cf * CFrame.new(0, 6.6 * s, 0), WHITE, Enum.Material.Snow)
	ball(m, "Head", Vector3.one * 3.2 * s, cf * CFrame.new(0, 9.8 * s, 0), WHITE, Enum.Material.Snow)
	block(m, "Nose", Vector3.new(0.5, 0.5, 1.6) * s, cf * CFrame.new(0, 9.8 * s, -1.9 * s), Color3.fromRGB(255, 140, 40))
	for _, x in { -0.6, 0.6 } do
		ball(m, "Eye", Vector3.one * 0.5 * s, cf * CFrame.new(x * s, 10.4 * s, -1.45 * s), BLACK)
	end
	block(m, "Scarf", Vector3.new(3.4, 0.7, 3.4) * s, cf * CFrame.new(0, 8.4 * s, 0), Color3.fromRGB(220, 60, 80), Enum.Material.Fabric)
end

local function buildFrozen(): string
	local g = landmarkSpot("Frozen", 34)
	local m = model("FrostSpire")
	local p = g.Pos
	plinth(m, g, Vector3.new(26, 2, 26), Color3.fromRGB(200, 230, 250), Enum.Material.Glacier)
	local specs = { { 0, 0, 70, 9, 0 }, { 7, 3, 44, 6, 14 }, { -6, 5, 38, 6, -16 }, { 2, -8, 34, 5, 12 }, { -4, -6, 28, 5, -10 } }
	for i, sp in specs do
		local cf = CFrame.new(p + Vector3.new(sp[1], 0, sp[2])) * CFrame.Angles(math.rad(sp[5]), i, math.rad(sp[5] * 0.6))
		local c = block(m, "Crystal", Vector3.new(sp[4], sp[3], sp[4]), cf * CFrame.new(0, sp[3] / 2 - 2, 0), ICE, Enum.Material.Glass)
		c.Transparency = 0.2
	end
	local core = part({ Name = "Core", Size = Vector3.new(4, 50, 4), CFrame = CFrame.new(p + Vector3.new(0, 27, 0)), Color = Color3.fromRGB(120, 220, 255), Material = Enum.Material.Neon, CanCollide = false, Parent = m })
	light(core, Color3.fromRGB(140, 220, 255), 40, 2)
	billboard(core, "❄️ The Frost Spire", Color3.fromRGB(200, 240, 255), 50, 260)
	local n = scatter("Frozen", 46, 8, pine)
	n += scatter("Frozen", 24, 4, iceCrystal)
	n += scatter("Frozen", 6, 4, snowman)
	return string.format("Frost Spire + %d props", n)
end

----------------------------------------------------------------------
-- Candy Kingdom
----------------------------------------------------------------------

local CANDY_COLOURS = {
	Color3.fromRGB(255, 110, 170), Color3.fromRGB(120, 210, 255), Color3.fromRGB(255, 220, 90),
	Color3.fromRGB(160, 120, 255), Color3.fromRGB(120, 230, 150), Color3.fromRGB(255, 140, 90),
}

local function lollipop(g: Ground, s: number)
	local m = model("Lollipop")
	local h = rng:NextNumber(10, 16) * s
	cylinder(m, "Stick", h, 0.9 * s, CFrame.new(g.Pos + Vector3.new(0, h / 2 - 1, 0)), WHITE)
	local colour = pick(CANDY_COLOURS)
	local face = CFrame.new(g.Pos + Vector3.new(0, h + 3 * s, 0)) * turn()
	local disc = part({ Name = "Candy", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2 * s, 8 * s, 8 * s), CFrame = face * CFrame.Angles(0, math.rad(90), 0), Color = colour, Parent = m })
	disc.Material = Enum.Material.SmoothPlastic
	part({ Name = "Swirl", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.3 * s, 4.4 * s, 4.4 * s), CFrame = face * CFrame.Angles(0, math.rad(90), 0), Color = colour:Lerp(WHITE, 0.55), Parent = m })
end

local function candyCane(g: Ground, s: number)
	local m = model("CandyCane")
	local cf = CFrame.new(g.Pos) * turn()
	local segs = 7
	for i = 0, segs - 1 do
		local colour = if i % 2 == 0 then Color3.fromRGB(230, 40, 50) else WHITE
		cylinder(m, "Cane", 2 * s, 1.6 * s, cf * CFrame.new(0, (i * 2 + 0.6) * s, 0), colour)
	end
	-- the hook
	local hookCentre = cf * CFrame.new(1.8 * s, segs * 2 * s, 0)
	for i = 0, 4 do
		local a = math.pi - i * math.pi / 4
		local pos = (hookCentre * CFrame.new(math.cos(a) * 1.8 * s, math.sin(a) * 1.8 * s, 0)).Position
		ball(m, "Hook", Vector3.one * 1.7 * s, CFrame.new(pos), if i % 2 == 0 then Color3.fromRGB(230, 40, 50) else WHITE)
	end
end

local function gumdrop(g: Ground, s: number)
	local m = model("Gumdrop")
	local colour = pick(CANDY_COLOURS)
	local gd = ball(m, "Gumdrop", Vector3.new(6, 7, 6) * s, CFrame.new(g.Pos + Vector3.new(0, 1 * s, 0)), colour, Enum.Material.Glass)
	gd.Transparency = 0.15
end

local function chocolateRock(g: Ground, s: number)
	local m = model("ChocolateRock")
	local cf = CFrame.new(g.Pos + Vector3.new(0, 1.2 * s, 0)) * turn()
	block(m, "Chocolate", Vector3.new(6, 3, 4) * s, cf * CFrame.Angles(0, 0, math.rad(8)), Color3.fromRGB(110, 65, 40))
	for i = -1, 1 do
		block(m, "Square", Vector3.new(1.8, 0.4, 3.6) * s, cf * CFrame.Angles(0, 0, math.rad(8)) * CFrame.new(i * 2 * s, 1.6 * s, 0), Color3.fromRGB(130, 80, 50))
	end
end

local function buildCandy(): string
	local g = landmarkSpot("Candy", 40)
	local m = model("GingerbreadCastle")
	local face = faceHome(g.Pos)
	local base = CFrame.new(g.Pos) * (face - face.Position)
	local ginger = Color3.fromRGB(190, 120, 70)
	local icing = Color3.fromRGB(255, 245, 250)
	plinth(m, g, Vector3.new(44, 2, 44), Color3.fromRGB(255, 190, 220), Enum.Material.Salt)
	-- keep: walls and gate facing the sanctuary
	block(m, "Keep", Vector3.new(24, 22, 24), base * CFrame.new(0, 13, 0), ginger, Enum.Material.SmoothPlastic)
	block(m, "Icing", Vector3.new(25, 1.4, 25), base * CFrame.new(0, 24.4, 0), icing)
	block(m, "Door", Vector3.new(7, 10, 0.6), base * CFrame.new(0, 7, -12.2), Color3.fromRGB(240, 80, 140))
	for _, x in { -6, 6 } do
		block(m, "Window", Vector3.new(3, 4, 0.6), base * CFrame.new(x, 15, -12.2), Color3.fromRGB(255, 230, 120), Enum.Material.Neon)
	end
	for _, x in { -14, 14 } do
		for _, z in { -14, 14 } do
			cylinder(m, "Tower", 32, 9, base * CFrame.new(x, 17, z), ginger)
			cylinder(m, "TowerIcing", 1.4, 9.6, base * CFrame.new(x, 33, z), icing)
			ball(m, "TowerTop", Vector3.new(10, 12, 10), base * CFrame.new(x, 37, z), pick(CANDY_COLOURS))
			ball(m, "Cherry", Vector3.one * 2.4, base * CFrame.new(x, 43.6, z), Color3.fromRGB(220, 30, 50))
		end
	end
	for i = -4, 4 do -- gumdrop trim along the front
		ball(m, "Trim", Vector3.one * 2, base * CFrame.new(i * 2.6, 25.6, -12.2), CANDY_COLOURS[(i % #CANDY_COLOURS) + 1])
	end
	local sign = block(m, "Sign", Vector3.one, base * CFrame.new(0, 26, 0), WHITE)
	sign.Transparency = 1
	sign.CanCollide = false
	billboard(sign, "🍭 Gingerbread Castle", Color3.fromRGB(255, 190, 230), 20, 260)
	local n = scatter("Candy", 34, 6, lollipop)
	n += scatter("Candy", 20, 4, candyCane)
	n += scatter("Candy", 26, 4, gumdrop, 0.7, 1.4)
	n += scatter("Candy", 14, 4, chocolateRock)
	return string.format("Gingerbread Castle + %d props", n)
end

----------------------------------------------------------------------
-- Cosmic Peaks
----------------------------------------------------------------------

local COSMIC_COLOURS = { Color3.fromRGB(190, 120, 255), Color3.fromRGB(120, 160, 255), Color3.fromRGB(255, 130, 230) }

local function cosmicCrystals(g: Ground, s: number)
	local m = model("CosmicCrystals")
	local colour = pick(COSMIC_COLOURS)
	for i = 1, rng:NextInteger(3, 5) do
		local h = rng:NextNumber(6, 14) * s
		local cf = CFrame.new(g.Pos) * CFrame.Angles(math.rad(rng:NextNumber(-25, 25)), rng:NextNumber(0, 6), math.rad(rng:NextNumber(-25, 25)))
		local c = block(m, "Crystal", Vector3.new(2 * s, h, 2 * s), cf * CFrame.new(0, h / 2 - 1, 0), colour, Enum.Material.Glass)
		c.Transparency = 0.1
	end
	local glow = part({ Name = "Glow", Shape = Enum.PartType.Ball, Size = Vector3.one * 1.6 * s, CFrame = CFrame.new(g.Pos + Vector3.new(0, 1, 0)), Color = colour, Material = Enum.Material.Neon, CanCollide = false, CastShadow = false, Parent = m })
	glow.CanQuery = false
end

local function floatingRock(g: Ground, s: number)
	local m = model("FloatingRock")
	local p = g.Pos + Vector3.new(0, rng:NextNumber(18, 34), 0)
	ball(m, "Rock", Vector3.new(10, 6, 9) * s, CFrame.new(p) * turn(), Color3.fromRGB(90, 72, 140), Enum.Material.Slate)
	ball(m, "Underside", Vector3.new(6, 6, 5) * s, CFrame.new(p - Vector3.new(0, 3 * s, 0)), Color3.fromRGB(70, 56, 120), Enum.Material.Slate)
	local c = block(m, "Crystal", Vector3.new(1.4, 5, 1.4) * s, CFrame.new(p + Vector3.new(1, 4, 0) * s) * CFrame.Angles(0, 0, 0.3), pick(COSMIC_COLOURS), Enum.Material.Neon)
	c.CastShadow = false
end

local function starOrb(g: Ground, s: number)
	local m = model("StarOrb")
	local orb = part({ Name = "Orb", Shape = Enum.PartType.Ball, Size = Vector3.one * 2.2 * s, CFrame = CFrame.new(g.Pos + Vector3.new(0, rng:NextNumber(5, 12), 0)), Color = Color3.fromRGB(255, 240, 160), Material = Enum.Material.Neon, Parent = m })
	local sparkle = Instance.new("Sparkles")
	sparkle.SparkleColor = Color3.fromRGB(255, 240, 180)
	sparkle.Parent = orb
	soft(m)
end

local function buildCosmic(): string
	local g = landmarkSpot("Cosmic", 34)
	local m = model("StarObservatory")
	local p = g.Pos
	plinth(m, g, Vector3.new(36, 2, 36), Color3.fromRGB(80, 64, 130), Enum.Material.Slate)
	cylinder(m, "Floor", 1, 34, CFrame.new(p + Vector3.new(0, 1.8, 0)), Color3.fromRGB(176, 150, 230), Enum.Material.Pavement)
	for i = 1, 8 do
		local a = i * math.pi / 4
		block(m, "Pillar", Vector3.new(2.4, 18, 2.4), CFrame.new(p + Vector3.new(math.cos(a) * 15, 11, math.sin(a) * 15)), Color3.fromRGB(110, 90, 170), Enum.Material.Marble)
		local cap = part({ Name = "Cap", Shape = Enum.PartType.Ball, Size = Vector3.one * 3, CFrame = CFrame.new(p + Vector3.new(math.cos(a) * 15, 21, math.sin(a) * 15)), Color = COSMIC_COLOURS[(i % 3) + 1], Material = Enum.Material.Neon, Parent = m })
		cap.CastShadow = false
	end
	-- a tilted ring of glowing segments above the circle
	local ringCf = CFrame.new(p + Vector3.new(0, 34, 0)) * CFrame.Angles(math.rad(70), 0, math.rad(20))
	for i = 1, 24 do
		local a = i * math.pi * 2 / 24
		local seg = block(m, "Ring", Vector3.new(4.4, 1.2, 1.2), ringCf * CFrame.Angles(0, 0, a) * CFrame.new(0, 13, 0), Color3.fromRGB(200, 170, 255), Enum.Material.Neon)
		seg.CanCollide = false
		seg.CastShadow = false
	end
	local core = part({ Name = "Core", Shape = Enum.PartType.Ball, Size = Vector3.one * 8, CFrame = CFrame.new(p + Vector3.new(0, 34, 0)), Color = Color3.fromRGB(255, 230, 140), Material = Enum.Material.Neon, CanCollide = false, Parent = m })
	light(core, Color3.fromRGB(220, 190, 255), 50, 3)
	billboard(core, "🔭 Star Observatory", Color3.fromRGB(220, 200, 255), 10, 260)
	local n = scatter("Cosmic", 30, 5, cosmicCrystals)
	n += scatter("Cosmic", 14, 8, floatingRock)
	n += scatter("Cosmic", 16, 2, starOrb)
	return string.format("Star Observatory + %d props", n)
end

----------------------------------------------------------------------
-- Entry point
----------------------------------------------------------------------

local builders: { [string]: () -> string } = {
	Fruit = buildFruit,
	Jungle = buildJungle,
	Coral = buildCoral,
	Volcanic = buildVolcanic,
	Frozen = buildFrozen,
	Candy = buildCandy,
	Cosmic = buildCosmic,
}
local ORDER = { "Fruit", "Jungle", "Coral", "Volcanic", "Frozen", "Candy", "Cosmic" }

function BiomeBuilder.Build(only: string?)
	local map = workspace:WaitForChild("Map")
	local root = map:FindFirstChild("BiomeDecor")
	if not root then
		root = Instance.new("Folder")
		root.Name = "BiomeDecor"
		root.Parent = map
	end
	local total = 0
	for _, id in ORDER do
		if only == nil or only == id then
			local old = (root :: Instance):FindFirstChild(id)
			if old then
				old:Destroy()
			end
			table.clear(taken)
			rng = Random.new(WorldConfig.Seed + 11 + #id * 97)
			local m = Instance.new("Model")
			m.Name = id
			m.ModelStreamingMode = Enum.ModelStreamingMode.Default
			folder = m
			local summary = builders[id]()
			m.Parent = root
			local parts = 0
			for _, d in m:GetDescendants() do
				if d:IsA("BasePart") then
					parts += 1
				end
			end
			total += parts
			local cfg = BiomeConfig.Get and BiomeConfig.Get(id)
			print(TAG, string.format("%s: %s, %d parts", if cfg and cfg.Name then cfg.Name else id, summary, parts))
		end
	end
	print(TAG, "Done,", total, "parts in all.")
	return total
end

return BiomeBuilder
