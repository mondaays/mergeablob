-- SpawnRegionBuilder (ModuleScript)
-- Location: ServerStorage > WorldTools > SpawnRegionBuilder
-- Edit-mode tool for island step 5. Places the special spawn regions that
-- SpawnRegionService uses:
--   * Blob Nests: 3 per biome, a twig nest with eggs. Wild blobs often
--     spawn around them, and rarer blobs are twice as likely there.
--   * Hidden spots: 1 per biome, tucked behind its landmark (behind the
--     waterfall in Blob Meadows). Blobs spawn there less often, but Epic
--     and rarer ones are four times as likely.
--
--   require(game.ServerStorage.WorldTools.SpawnRegionBuilder).Build()
--
-- Output: Workspace > Map > SpawnRegions > <BiomeId> > Nest1..3 / Hidden.
-- Each region is a Model whose PrimaryPart "Centre" carries the attributes
-- Kind ("Nest" or "Hidden"), Biome and Radius. Run it after BiomeBuilder
-- and MeadowsBuilder, so regions avoid their scenery.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BiomeConfig = require(Shared:WaitForChild("BiomeConfig"))
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))

local SpawnRegionBuilder = {}

local TAG = "[SpawnRegionBuilder]"
local NESTS_PER_BIOME = 3
local NEST_RADIUS = 18
local HIDDEN_RADIUS = 12

local rng = Random.new(WorldConfig.Seed + 31)

local LANDMARKS = {
	Fruit = "GreatFruitTree",
	Jungle = "TempleOfTheAncients",
	Coral = "Lighthouse",
	Volcanic = "EmberForge",
	Frozen = "FrostSpire",
	Candy = "GingerbreadCastle",
	Cosmic = "StarObservatory",
}

local function rayParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local list: { Instance } = { workspace.Terrain }
	local map = workspace:FindFirstChild("Map")
	for _, name in { "BiomeDecor", "Meadows", "Decorations", "Plots" } do
		local f = map and map:FindFirstChild(name)
		if f then
			table.insert(list, f)
		end
	end
	params.FilterDescendantsInstances = list
	return params
end

-- Open, flat, dry terrain at (x, z), or nil
local function groundAt(params: RaycastParams, x: number, z: number): Vector3?
	local hit = workspace:Raycast(Vector3.new(x, 700, z), Vector3.new(0, -900, 0), params)
	if hit and hit.Instance == workspace.Terrain and hit.Material ~= Enum.Material.Water
		and hit.Material ~= Enum.Material.CrackedLava and hit.Normal.Y > 0.85 and hit.Position.Y > WorldConfig.SeaLevel + 1 then
		return hit.Position
	end
	return nil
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

local function nearAnyPath(pos: Vector2, margin: number): boolean
	for _, biome in WorldConfig.Biomes do
		if biome.Angle and distToPath(pos, WorldConfig.GetPath(biome.Id)) < WorldConfig.PathHalfWidth + margin then
			return true
		end
	end
	return false
end

local function region(parent: Instance, name: string, kind: string, biomeId: string, pos: Vector3, radius: number): Model
	local m = Instance.new("Model")
	m.Name = name
	local centre = Instance.new("Part")
	centre.Name = "Centre"
	centre.Size = Vector3.new(1, 1, 1)
	centre.CFrame = CFrame.new(pos)
	centre.Transparency = 1
	centre.Anchored = true
	centre.CanCollide = false
	centre.CanQuery = false
	centre.CanTouch = false
	centre:SetAttribute("Kind", kind)
	centre:SetAttribute("Biome", biomeId)
	centre:SetAttribute("Radius", radius)
	centre.Parent = m
	m.PrimaryPart = centre
	m.Parent = parent
	return m
end

local function soft(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
end

-- A twig ring with three eggs in the biome's accent colour
local function nestProp(m: Model, pos: Vector3, accent: Color3)
	for i = 1, 10 do
		local a = i * math.pi * 2 / 10
		local twig = Instance.new("Part")
		twig.Name = "Twig"
		twig.Shape = Enum.PartType.Cylinder
		twig.Size = Vector3.new(4.2, 0.8, 0.8)
		twig.CFrame = CFrame.new(pos + Vector3.new(math.cos(a) * 3, 0.5 + (i % 2) * 0.4, math.sin(a) * 3)) * CFrame.Angles(0, -a + math.pi / 2, math.rad(8))
		twig.Color = Color3.fromRGB(130, 90, 55):Lerp(Color3.fromRGB(170, 125, 80), (i % 3) / 3)
		twig.Material = Enum.Material.Wood
		soft(twig)
		twig.Parent = m
	end
	for i = 1, 3 do
		local a = i * 2.1
		local egg = Instance.new("Part")
		egg.Name = "Egg"
		egg.Shape = Enum.PartType.Ball
		egg.Size = Vector3.new(1.6, 2, 1.6)
		egg.CFrame = CFrame.new(pos + Vector3.new(math.cos(a) * 0.9, 0.9, math.sin(a) * 0.9))
		egg.Color = accent:Lerp(Color3.new(1, 1, 1), 0.45)
		egg.Material = Enum.Material.SmoothPlastic
		soft(egg)
		egg.Parent = m
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = UDim2.fromOffset(140, 30)
	gui.StudsOffset = Vector3.new(0, 4, 0)
	gui.MaxDistance = 70
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = "🪺 Blob Nest"
	label.TextColor3 = Color3.fromRGB(255, 235, 170)
	label.TextStrokeTransparency = 0.2
	label.Parent = gui
	gui.Parent = m.PrimaryPart
end

local function pickNests(params: RaycastParams, biomeId: string): { Vector3 }
	local layout = WorldConfig.GetLayout(biomeId)
	local centre = WorldConfig.GetCentre(biomeId)
	local found: { Vector3 } = {}
	if not layout then
		return found
	end
	for _ = 1, 400 do
		if #found >= NESTS_PER_BIOME then
			break
		end
		local a = rng:NextNumber(0, math.pi * 2)
		local r = if biomeId == BiomeConfig.Start then rng:NextNumber(WorldConfig.SanctuaryRadius + 40, WorldConfig.SanctuaryRadius + 170) else math.sqrt(rng:NextNumber()) * layout.Radius * 1.2
		local pos2 = centre + Vector2.new(math.cos(a), math.sin(a)) * r
		local id, _, edge = WorldConfig.Classify(pos2.X, pos2.Y)
		if id == biomeId and edge > 40 and WorldConfig.CoastDistance(pos2.X, pos2.Y) > 60 and not nearAnyPath(pos2, 22) then
			local ok = true
			for _, other in found do
				if (Vector2.new(other.X, other.Z) - pos2).Magnitude < 90 then
					ok = false
					break
				end
			end
			-- the whole nest area must be open ground
			local pos = ok and groundAt(params, pos2.X, pos2.Y)
			if pos then
				for k = 0, 5 do
					local o = Vector2.new(math.cos(k * math.pi / 3), math.sin(k * math.pi / 3)) * NEST_RADIUS * 0.6
					if not groundAt(params, pos2.X + o.X, pos2.Y + o.Y) then
						pos = nil
						break
					end
				end
			end
			if pos then
				table.insert(found, pos)
			end
		end
	end
	return found
end

-- Behind the landmark, on the far side from the sanctuary
local function pickHidden(params: RaycastParams, biomeId: string): Vector3?
	local anchor: Vector2
	if biomeId == BiomeConfig.Start then
		anchor = WorldConfig.Polar(112.5, 360) -- behind the waterfall pond
	else
		local decor = workspace.Map:FindFirstChild("BiomeDecor")
		local landmark = decor and decor:FindFirstChild(biomeId) and decor[biomeId]:FindFirstChild(LANDMARKS[biomeId] or "")
		local p = if landmark then landmark:GetPivot().Position else nil
		local c = if p then Vector2.new(p.X, p.Z) else WorldConfig.GetCentre(biomeId)
		anchor = c + c.Unit * 45
	end
	for ring = 0, 5 do
		for k = 0, 11 do
			local pos2 = anchor + Vector2.new(math.cos(k * math.pi / 6), math.sin(k * math.pi / 6)) * ring * 10
			if WorldConfig.GetBiomeAt(pos2.X, pos2.Y) == biomeId and not nearAnyPath(pos2, 10) then
				local pos = groundAt(params, pos2.X, pos2.Y)
				if pos then
					return pos
				end
			end
		end
	end
	return nil
end

function SpawnRegionBuilder.Build()
	local map = workspace:WaitForChild("Map")
	local old = map:FindFirstChild("SpawnRegions")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "SpawnRegions"
	local params = rayParams()
	local nests, hidden = 0, 0
	for _, biome in BiomeConfig.List do
		local folder = Instance.new("Folder")
		folder.Name = biome.Id
		folder.Parent = root
		for i, pos in pickNests(params, biome.Id) do
			local m = region(folder, "Nest" .. i, "Nest", biome.Id, pos, NEST_RADIUS)
			nestProp(m, pos, biome.Accent)
			nests += 1
		end
		local spot = pickHidden(params, biome.Id)
		if spot then
			region(folder, "Hidden", "Hidden", biome.Id, spot, HIDDEN_RADIUS)
			hidden += 1
		end
	end
	root.Parent = map
	print(TAG, string.format("Placed %d nests and %d hidden spots.", nests, hidden))
	return nests, hidden
end

return SpawnRegionBuilder
