-- NatureBuilder (ModuleScript)
-- Location: ServerStorage > WorldTools > NatureBuilder
-- World expansion: extra nature for the bigger island. Run after the
-- terrain, MeadowsBuilder and BiomeBuilder:
--   require(game.ServerStorage.WorldTools.NatureBuilder).Build()
-- Builds into Workspace > Map > Nature:
--   * a waterfall where every river (WorldConfig.Rivers) starts: a rocky
--     cliff, a falling water sheet, mist and a plunge pool
--   * one cave per biome: a rocky hill with a tunnel through it and glowing
--     crystals inside (the cave mouth is marked with a CaveMouth part)
--   * forest groves in the outer meadow: tight clumps of trees with a clearing
-- Everything is seeded, so running it again gives the same world.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))

local NatureBuilder = {}

local TAG = "[NatureBuilder]"

local CAVE_BIOMES = { "Fruit", "Jungle", "Coral", "Volcanic", "Frozen", "Candy", "Cosmic" }
local CRYSTAL = {
	Fruit = Color3.fromRGB(255, 170, 90),
	Jungle = Color3.fromRGB(120, 255, 150),
	Coral = Color3.fromRGB(110, 220, 255),
	Volcanic = Color3.fromRGB(255, 110, 40),
	Frozen = Color3.fromRGB(170, 230, 255),
	Candy = Color3.fromRGB(255, 150, 220),
	Cosmic = Color3.fromRGB(190, 130, 255),
}
local GROVES = 10
local TREES_PER_GROVE = { 12, 20 }

local rng = Random.new(1)
local folder: Folder
local terrainParams = RaycastParams.new()
terrainParams.FilterType = Enum.RaycastFilterType.Include

local function ground(x: number, z: number): (number, Enum.Material?)
	local hit = workspace:Raycast(Vector3.new(x, 900, z), Vector3.new(0, -1400, 0), terrainParams)
	if hit then
		return hit.Position.Y, hit.Material
	end
	return WorldConfig.SeaLevel, nil
end

local function part(props: { [string]: any }): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in props do
		if k ~= "Parent" then
			(p :: any)[k] = v
		end
	end
	p.Parent = props.Parent
	return p
end

local function model(name: string, parent: Instance?): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent or folder
	return m
end

local function distToPolyline(pos: Vector2, points: { Vector2 }): number
	local best = math.huge
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local ab = b - a
		local t = math.clamp((pos - a):Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
		best = math.min(best, (a + ab * t - pos).Magnitude)
	end
	return best
end

local function nearAnyPath(pos: Vector2, margin: number): boolean
	for _, biome in WorldConfig.Biomes do
		if biome.Angle then
			local path = WorldConfig.GetPath(biome.Id)
			if path and #path > 1 and distToPolyline(pos, path) < WorldConfig.PathHalfWidth + margin then
				return true
			end
		end
	end
	return false
end

----------------------------------------------------------------------
-- Waterfalls
----------------------------------------------------------------------

local function waterfall(river: any): boolean
	local first = river.Points[1]
	local second = river.Points[2]
	local a = WorldConfig.Polar(first[1], first[2])
	local b = WorldConfig.Polar(second[1], second[2])
	local downstream = (b - a).Unit
	-- the cliff stands just upstream of the source, facing down the river
	local top = river.Source + 26
	local cliffCentre = a - downstream * 14
	local look = CFrame.lookAt(Vector3.new(cliffCentre.X, 0, cliffCentre.Y), Vector3.new(a.X, 0, a.Y))
	local terrain = workspace.Terrain
	local baseY = river.Source - river.Depth
	terrain:FillBlock(look * CFrame.new(0, (baseY + top) / 2, 6), Vector3.new(river.Width + 40, top - baseY + 10, 30), Enum.Material.Rock)
	terrain:FillBall(Vector3.new(cliffCentre.X, top - 8, cliffCentre.Y) - Vector3.new(downstream.X, 0, downstream.Y) * 24, river.Width * 0.5 + 14, Enum.Material.Rock)
	-- keep the space in front of the cliff open, so the falls can be seen
	terrain:FillBlock(look * CFrame.new(0, (river.Source + 1 + top + 14) / 2, -24), Vector3.new(river.Width + 16, top + 14 - (river.Source + 1), 29), Enum.Material.Air)
	-- a notch at the top for the water to pour through
	terrain:FillBlock(look * CFrame.new(0, top + 2, 0), Vector3.new(river.Width * 0.6, 8, 34), Enum.Material.Air)
	-- plunge pool
	terrain:FillCylinder(CFrame.new(a.X, river.Source - 3, a.Y), 6, river.Width * 0.9, Enum.Material.Water)

	local m = model(river.Id .. "Falls")
	local height = top - river.Source + 2
	local sheet = part({
		Name = "WaterSheet",
		Size = Vector3.new(river.Width * 0.55, height, 1.2),
		CFrame = look * CFrame.new(0, river.Source + height / 2 - 1, -16),
		Color = Color3.fromRGB(160, 220, 255),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.2,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Parent = m,
	})
	-- white streaks running down the sheet
	local stream = Instance.new("ParticleEmitter")
	stream.Name = "Stream"
	stream.Color = ColorSequence.new(Color3.fromRGB(245, 252, 255))
	stream.Size = NumberSequence.new(1.2, 2)
	stream.Transparency = NumberSequence.new(0.3, 0.8)
	stream.Lifetime = NumberRange.new(height / 30, height / 24)
	stream.Rate = 30
	stream.Speed = NumberRange.new(26, 30)
	stream.EmissionDirection = Enum.NormalId.Bottom
	stream.Parent = sheet
	local foam = part({
		Name = "Foam",
		Size = Vector3.new(river.Width * 0.7, 1, 6),
		CFrame = look * CFrame.new(0, river.Source + 0.2, -18),
		Color = Color3.fromRGB(240, 250, 255),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.3,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Parent = m,
	})
	local fall = Instance.new("ParticleEmitter")
	fall.Name = "Spray"
	fall.Color = ColorSequence.new(Color3.fromRGB(210, 240, 255))
	fall.Size = NumberSequence.new(1.6, 3.2)
	fall.Transparency = NumberSequence.new(0.35, 1)
	fall.Lifetime = NumberRange.new(1.2, 1.8)
	fall.Rate = 40
	fall.Speed = NumberRange.new(2, 5)
	fall.SpreadAngle = Vector2.new(60, 20)
	fall.EmissionDirection = Enum.NormalId.Top
	fall.Parent = foam
	m:SetAttribute("River", river.Id)
	return true
end

----------------------------------------------------------------------
-- Caves
----------------------------------------------------------------------

local function caveSpot(biomeId: string): (Vector2?, number?)
	local layout = WorldConfig.GetLayout(biomeId)
	if not layout then
		return nil
	end
	local centre = WorldConfig.GetCentre(biomeId)
	for _ = 1, 120 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local r = layout.Radius * rng:NextNumber(0.35, 0.75)
		local pos = centre + Vector2.new(math.cos(angle), math.sin(angle)) * r
		local id, _, edge = WorldConfig.Classify(pos.X, pos.Y)
		if id == biomeId and edge > WorldConfig.RidgeHalfWidth + 60 and not nearAnyPath(pos, 70)
			and WorldConfig.CoastDistance(pos.X, pos.Y) > WorldConfig.BeachWidth + 60 then
			local y, material = ground(pos.X, pos.Y)
			if material and material ~= Enum.Material.Water and material ~= Enum.Material.CrackedLava and y > WorldConfig.SeaLevel + 3 then
				return pos, y
			end
		end
	end
	return nil
end

local function cave(biomeId: string): boolean
	local pos, y = caveSpot(biomeId)
	if not pos or not y then
		return false
	end
	local terrain = workspace.Terrain
	local facing = rng:NextNumber(0, math.pi * 2)
	local cf = CFrame.new(pos.X, y, pos.Y) * CFrame.Angles(0, facing, 0)
	local hillMaterial = if biomeId == "Frozen" then Enum.Material.Glacier
		elseif biomeId == "Volcanic" then Enum.Material.Basalt
		elseif biomeId == "Candy" then Enum.Material.Salt
		elseif biomeId == "Cosmic" then Enum.Material.Slate
		else Enum.Material.Rock
	-- the hill
	terrain:FillBall(cf.Position + Vector3.new(0, 4, 0), 42, hillMaterial)
	terrain:FillBall((cf * CFrame.new(18, 10, 10)).Position, 30, hillMaterial)
	terrain:FillBall((cf * CFrame.new(-16, 8, -6)).Position, 28, hillMaterial)
	-- the tunnel (in one side, round a bend, out the other)
	terrain:FillBlock(cf * CFrame.new(0, 8, 0), Vector3.new(14, 14, 100), Enum.Material.Air)
	terrain:FillBall((cf * CFrame.new(0, 10, 0)).Position, 16, Enum.Material.Air)
	terrain:FillBlock(cf * CFrame.new(0, -1.5, 0), Vector3.new(16, 3, 100), hillMaterial)

	local m = model(biomeId .. "Cave")
	m:SetAttribute("Biome", biomeId)
	local glow = CRYSTAL[biomeId] or Color3.fromRGB(180, 220, 255)
	for i = 1, 9 do
		local side = if i % 2 == 0 then 1 else -1
		local z = rng:NextNumber(-22, 22)
		local h = rng:NextNumber(2.5, 5.5)
		local crystal = part({
			Name = "Crystal",
			Size = Vector3.new(1.4, h, 1.4),
			CFrame = cf * CFrame.new(side * rng:NextNumber(5.2, 6.4), h / 2 + 0.2, z) * CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, 3), side * 0.35),
			Color = glow,
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
			Parent = m,
		})
		if i % 3 == 0 then
			local light = Instance.new("PointLight")
			light.Color = glow
			light.Range = 18
			light.Brightness = 1.2
			light.Parent = crystal
		end
	end
	for _, side in { -1, 1 } do
		part({
			Name = "CaveMouth",
			Size = Vector3.new(14, 14, 1),
			CFrame = cf * CFrame.new(0, 7.5, side * 46),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			Parent = m,
		})
	end
	return true
end

----------------------------------------------------------------------
-- Forest groves in the outer meadow
----------------------------------------------------------------------

local LEAVES = {
	Color3.fromRGB(86, 170, 70),
	Color3.fromRGB(110, 190, 80),
	Color3.fromRGB(70, 150, 75),
	Color3.fromRGB(140, 200, 90),
}

local function tree(parent: Instance, x: number, z: number, scale: number)
	local y = ground(x, z)
	local h = 14 * scale
	local m = model("Tree", parent)
	part({
		Name = "Trunk",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(h, 2.2 * scale, 2.2 * scale),
		CFrame = CFrame.new(x, y + h / 2 - 0.5, z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(130, 90, 60),
		Material = Enum.Material.Wood,
		Parent = m,
	})
	local leaf = LEAVES[rng:NextInteger(1, #LEAVES)]
	for k = 1, 3 do
		local s = (11 - k * 2) * scale
		part({
			Name = "Leaves",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * s,
			CFrame = CFrame.new(x + rng:NextNumber(-1.5, 1.5) * scale, y + h - 1 + k * 2.6 * scale, z + rng:NextNumber(-1.5, 1.5) * scale),
			Color = leaf:Lerp(Color3.new(1, 1, 1), (k - 1) * 0.06),
			Material = Enum.Material.Grass,
			CanCollide = false,
			CastShadow = k == 1,
			Parent = m,
		})
	end
end

local function grove(index: number): number
	local inner = WorldConfig.SanctuaryRadius + 40
	local layout = WorldConfig.GetLayout("Meadows")
	local outer = (if layout then layout.Radius else 1450) - 60
	for _ = 1, 80 do
		local angle = rng:NextNumber(0, 360)
		local r = rng:NextNumber(inner, outer)
		local pos = WorldConfig.Polar(angle, r)
		-- stay off the paths and away from the ranches' back fences
		if WorldConfig.GetBiomeAt(pos.X, pos.Y) == "Meadows" and not nearAnyPath(pos, 50) then
			local m = model("Grove" .. index)
			local count = rng:NextInteger(TREES_PER_GROVE[1], TREES_PER_GROVE[2])
			for i = 1, count do
				-- a ring of trees round a little clearing
				local a = i / count * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
				local d = rng:NextNumber(16, 34)
				tree(m, pos.X + math.cos(a) * d, pos.Y + math.sin(a) * d, rng:NextNumber(0.8, 1.3))
			end
			m:SetAttribute("Clearing", Vector3.new(pos.X, ground(pos.X, pos.Y), pos.Y))
			return count
		end
	end
	return 0
end

----------------------------------------------------------------------

function NatureBuilder.Build()
	local map = workspace:WaitForChild("Map")
	local old = map:FindFirstChild("Nature")
	if old then
		old:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "Nature"
	terrainParams.FilterDescendantsInstances = { workspace.Terrain }
	rng = Random.new((WorldConfig.Seed or 1) + 503)

	local falls, caves, trees = 0, 0, 0
	for _, river in WorldConfig.Rivers or {} do
		if waterfall(river) then
			falls += 1
		end
		task.wait()
	end
	for _, id in CAVE_BIOMES do
		if cave(id) then
			caves += 1
		end
		task.wait()
	end
	for i = 1, GROVES do
		trees += grove(i)
	end
	folder.Parent = map
	local parts = 0
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
		end
	end
	print(TAG, string.format("Built %d waterfalls, %d caves, %d groves (%d trees), %d parts.", falls, caves, GROVES, trees, parts))
	return parts
end

return NatureBuilder
