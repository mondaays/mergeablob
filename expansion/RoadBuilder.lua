-- RoadBuilder (ModuleScript)
-- Location: ServerStorage > WorldTools > RoadBuilder
-- World expansion Phase 2: the road network. Run after the terrain and the
-- decoration builders (it clears props that end up on a road):
--   require(game.ServerStorage.WorldTools.RoadBuilder).Build()
--
-- Main roads (Config.MainWidth, 32 studs): a ring road round the hub just
-- inside the ranch gates, and one road from the ring out to every biome
-- (along WorldConfig.GetPath, through the biome gate, to the landmark).
-- Ranch spokes: the plaza paths to the ranch gates are widened to 28.
-- Trails (Config.TrailWidth, 14 studs, dirt): an outer meadow loop (the
-- off-road shortcut between biome roads), a loop round every biome and spurs
-- to its cave and waterfall.
--
-- Roads are painted into the terrain and graded: bumps are cut down and dips
-- filled, so vehicles drive smoothly. Where a road meets a hill much higher
-- than the land around it, it goes through a tunnel instead; where it meets
-- water, a bridge is built; steep mountain sections get guard rails (passes).
-- Builds parts into Workspace > Map > Roads, and saves the road lines as a
-- JSON StringValue (Map.Roads.RoadData) for vehicles and the map later.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))
local BaseConfig = require(Shared:WaitForChild("BaseConfig"))
local BiomeConfig = require(Shared:WaitForChild("BiomeConfig"))
local WorldGenerator = require(script.Parent:WaitForChild("WorldGenerator"))

local RoadBuilder = {}

local TAG = "[RoadBuilder]"

-- All the numbers in one place
local Config = {
	MainWidth = 32,
	TrailWidth = 14,
	SpokeWidth = 28,
	Step = 6, -- studs between road samples
	RingRadius = BaseConfig.EntranceRadius - 32, -- 608: just inside the ranch gates
	MeadowLoopRadius = 1290, -- between the ranch backs (1040) and the meadow edge (1450)
	BiomeLoop = 0.55, -- biome trail loop, as a fraction of the biome radius
	RoadMaterial = Enum.Material.Asphalt,
	RoadColour = Color3.fromRGB(236, 220, 188), -- warm cream, like the ranch paths
	TrailMaterial = Enum.Material.Ground,
	GradeWindow = 12, -- samples each side used to find the "lay of the land"
	Smoothing = 0.55, -- 0 = follow the ground, 1 = follow the lay of the land
	TunnelAbove = 16, -- ground this far above the lay of the land: tunnel
	TunnelHeight = 16,
	Clearance = 14, -- air cleared above a road
	PassHeight = 110, -- roads above this height get guard rails
	PassSlope = 0.12, -- or steeper than this (rise per stud)
	LampEvery = 96, -- ring road lamps
	PropClearance = 5, -- props this close to a road edge are removed
}
RoadBuilder.Config = Config

local CREAM = Color3.fromRGB(250, 238, 212)
local ORANGE = Color3.fromRGB(255, 150, 60)
local WOOD = Color3.fromRGB(165, 112, 70)
local STONE = Color3.fromRGB(150, 140, 128)

type Road = {
	Id: string,
	Kind: string, -- "Main" or "Trail"
	Width: number,
	Points: { Vector2 },
	Closed: boolean?,
}

local folder: Folder
local terrain = workspace.Terrain
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
local stats = { roads = 0, length = 0, bridges = 0, tunnels = 0, rails = 0, removed = 0 }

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
	p.Parent = props.Parent or folder
	return p
end

local function model(name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = folder
	return m
end

-- Terrain surface at (x, z): height, material
local function ground(x: number, z: number): (number, Enum.Material?)
	local hit = workspace:Raycast(Vector3.new(x, 900, z), Vector3.new(0, -1400, 0), params)
	if hit then
		return hit.Position.Y, hit.Material
	end
	return WorldConfig.SeaLevel, nil
end

----------------------------------------------------------------------
-- Road lines
----------------------------------------------------------------------

-- Evenly spaced samples along a polyline
local function resample(points: { Vector2 }, step: number, closed: boolean?): { Vector2 }
	local pts = table.clone(points)
	if closed then
		table.insert(pts, points[1])
	end
	local out = { pts[1] }
	local carry = 0
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local length = (b - a).Magnitude
		local d = step - carry
		while d <= length do
			table.insert(out, a + (b - a) * (d / length))
			d += step
		end
		carry = length - (d - step)
	end
	if not closed and (out[#out] - pts[#pts]).Magnitude > step * 0.3 then
		table.insert(out, pts[#pts])
	end
	return out
end

local function wobblyLoop(centre: Vector2, radius: number, count: number, wobble: number, seed: number): { Vector2 }
	local points = {}
	for i = 0, count - 1 do
		local a = i / count * math.pi * 2
		local r = radius + math.noise(i * 0.37, seed, 0.5) * wobble
		table.insert(points, centre + Vector2.new(math.cos(a), math.sin(a)) * r)
	end
	return points
end

local function makeRoads(): { Road }
	local roads: { Road } = {}
	-- ring road round the hub
	table.insert(roads, { Id = "HubRing", Kind = "Main", Width = Config.MainWidth, Points = wobblyLoop(Vector2.zero, Config.RingRadius, 96, 0, 0), Closed = true })
	-- one main road from the ring out to every biome's landmark
	for _, biome in WorldConfig.Biomes do
		if biome.Angle then
			local points = {}
			for r = Config.RingRadius, WorldConfig.PathStartRadius - 1, 40 do
				table.insert(points, WorldConfig.Polar(biome.Angle, r))
			end
			for _, p in WorldConfig.GetPath(biome.Id) do
				table.insert(points, p)
			end
			-- on to the landmark at the biome centre
			table.insert(points, WorldConfig.GetCentre(biome.Id))
			table.insert(roads, { Id = biome.Id .. "Road", Kind = "Main", Width = Config.MainWidth, Points = points })
		end
	end
	-- the outer meadow loop: a dirt shortcut between all the biome roads. It
	-- stops short of the ridges round the biomes (trails never cross a biome
	-- border, so nothing gets past a locked gate)
	local meadowLoop = wobblyLoop(Vector2.zero, Config.MeadowLoopRadius, 72, 40, 3)
	local run = {}
	local function flush()
		if #run >= 3 then
			table.insert(roads, { Id = "MeadowLoop" .. #roads, Kind = "Trail", Width = Config.TrailWidth, Points = run })
		end
		run = {}
	end
	local firstOut = nil
	for i, p in meadowLoop do
		local id, _, edge = WorldConfig.Classify(p.X, p.Y)
		if id == "Meadows" and edge > WorldConfig.RidgeHalfWidth + 40 then
			table.insert(run, p)
		else
			firstOut = firstOut or i
			flush()
		end
	end
	if firstOut then
		-- join the last run to the first one (the loop wraps round)
		for i = 1, firstOut - 1 do
			table.insert(run, meadowLoop[i])
		end
		flush()
	else
		table.insert(roads, { Id = "MeadowLoop", Kind = "Trail", Width = Config.TrailWidth, Points = meadowLoop, Closed = true })
	end
	-- a loop round every biome, and spurs to its cave and waterfall
	local nature = workspace.Map:FindFirstChild("Nature")
	for _, biome in WorldConfig.Biomes do
		if biome.Angle then
			local centre = WorldConfig.GetCentre(biome.Id)
			local loop = wobblyLoop(centre, biome.Radius * Config.BiomeLoop, 28, biome.Radius * 0.08, #biome.Id)
			-- keep only the parts of the loop that are in the biome (it can poke into the sea or over a ridge)
			local inside = {}
			for _, p in loop do
				local id, _, edge = WorldConfig.Classify(p.X, p.Y)
				if id == biome.Id and edge > WorldConfig.RidgeHalfWidth + 20 and WorldConfig.CoastDistance(p.X, p.Y) > WorldConfig.BeachWidth then
					table.insert(inside, p)
				else
					if #inside >= 3 then
						table.insert(roads, { Id = biome.Id .. "Loop" .. #roads, Kind = "Trail", Width = Config.TrailWidth, Points = inside })
					end
					inside = {}
				end
			end
			if #inside == #loop then
				table.insert(roads, { Id = biome.Id .. "Loop", Kind = "Trail", Width = Config.TrailWidth, Points = inside, Closed = true })
			elseif #inside >= 3 then
				table.insert(roads, { Id = biome.Id .. "Loop" .. #roads, Kind = "Trail", Width = Config.TrailWidth, Points = inside })
			end
			local cave = nature and nature:FindFirstChild(biome.Id .. "Cave")
			if cave and cave:IsA("Model") then
				local mouth = cave:FindFirstChild("CaveMouth")
				local target = if mouth and mouth:IsA("BasePart") then mouth.Position else cave:GetPivot().Position
				local t2 = Vector2.new(target.X, target.Z)
				-- from the nearest loop point
				local best, bestD = centre, math.huge
				for _, p in loop do
					if (p - t2).Magnitude < bestD then
						best, bestD = p, (p - t2).Magnitude
					end
				end
				table.insert(roads, { Id = biome.Id .. "CaveTrail", Kind = "Trail", Width = Config.TrailWidth, Points = { best, (best + t2) / 2 + Vector2.new(9, -7), t2 } })
			end
		end
	end
	return roads
end

----------------------------------------------------------------------
-- Painting and grading
----------------------------------------------------------------------

type Sample = { P: Vector2, H: number, Water: boolean, Y: number, Tunnel: boolean, Dir: Vector2, Blocked: boolean }

local function sampleRoad(road: Road): { Sample }
	local pts = resample(road.Points, Config.Step, road.Closed)
	local samples: { Sample } = {}
	for i, p in pts do
		-- grade from the generated (natural) height, so running this again
		-- gives the same road; water from the terrain as it is now
		local _, material = ground(p.X, p.Y)
		local h = WorldGenerator.HeightAt(p.X, p.Y)
		local nextP = pts[math.min(i + 1, #pts)]
		local prevP = pts[math.max(i - 1, 1)]
		local dir = (nextP - prevP)
		dir = if dir.Magnitude > 0 then dir.Unit else Vector2.new(0, 1)
		local sample = { P = p, H = h, Water = material == Enum.Material.Water, Y = h, Tunnel = false, Dir = dir, Blocked = false }
		if road.Kind == "Trail" then
			-- never cut into the ridge between two biomes
			local _, _, edge = WorldConfig.Classify(p.X, p.Y)
			sample.Blocked = edge < WorldConfig.RidgeHalfWidth + 12
		end
		table.insert(samples, sample)
	end
	-- the lay of the land (a moving average, water samples skipped)
	local n = #samples
	for i, s in samples do
		local sum, count = 0, 0
		for k = -Config.GradeWindow, Config.GradeWindow do
			local j = i + k
			if road.Closed then
				j = (j - 1) % n + 1
			end
			local o = samples[j]
			if o and not o.Water then
				sum += o.H
				count += 1
			end
		end
		local lay = if count > 0 then sum / count else s.H
		if s.H - lay > Config.TunnelAbove then
			s.Tunnel = true
			s.Y = lay
		else
			s.Y = s.H + (lay - s.H) * Config.Smoothing
		end
	end
	-- the road surface never goes below the sea
	for _, s in samples do
		s.Y = math.max(s.Y, WorldConfig.SeaLevel + 1.5)
	end
	return samples
end

local function paint(road: Road, samples: { Sample })
	local material = if road.Kind == "Main" then Config.RoadMaterial else Config.TrailMaterial
	for i = 1, #samples - 1 do
		if i % 60 == 0 then
			task.wait()
		end
		local a, b = samples[i], samples[i + 1]
		if a.Water or b.Water or a.Blocked or b.Blocked then
			continue
		end
		local mid = (a.P + b.P) / 2
		local y = (a.Y + b.Y) / 2
		local length = (b.P - a.P).Magnitude + 2
		local look = CFrame.lookAt(Vector3.new(mid.X, y, mid.Y), Vector3.new(b.P.X, y, b.P.Y))
		local h = (a.H + b.H) / 2
		if a.Tunnel or b.Tunnel then
			-- tunnel: floor, then hollow out the hill above it
			terrain:FillBlock(look * CFrame.new(0, 0, 0), Vector3.new(road.Width, 5, length), material)
			terrain:FillBlock(look * CFrame.new(0, Config.TunnelHeight / 2 + 2.6, 0), Vector3.new(road.Width - 2, Config.TunnelHeight, length), Enum.Material.Air)
		else
			-- fill dips under the road (an embankment, its top kept below the
			-- surface layer so the road material wins), then the road surface
			local depth = math.max(4, y - h + 6)
			terrain:FillBlock(look * CFrame.new(0, -4 - depth / 2, 0), Vector3.new(road.Width + 4, depth, length), Enum.Material.Ground)
			-- (terrain keeps a voxel's old material unless the new fill is fuller,
			-- so the road layer pokes 1 stud above the old surface)
			terrain:FillBlock(look * CFrame.new(0, 0, 0), Vector3.new(road.Width, 5, length), material)
			-- cut bumps above it
			terrain:FillBlock(look * CFrame.new(0, 2.6 + Config.Clearance / 2, 0), Vector3.new(road.Width + 2, Config.Clearance, length), Enum.Material.Air)
		end
	end
end

----------------------------------------------------------------------
-- Bridges, tunnels, passes, lamps, signs
----------------------------------------------------------------------

local function bridge(road: Road, samples: { Sample }, first: number, last: number)
	local a = samples[math.max(first - 1, 1)]
	local b = samples[math.min(last + 1, #samples)]
	local deckY = math.max(a.Y, b.Y) + 2.7
	local from = Vector3.new(a.P.X, deckY, a.P.Y)
	local to = Vector3.new(b.P.X, deckY, b.P.Y)
	local span = (to - from).Magnitude + 12
	local look = CFrame.lookAt((from + to) / 2, to)
	local m = model(road.Id .. "Bridge")
	local width = road.Width + 2
	part({ Name = "Deck", Size = Vector3.new(width, 1.6, span), CFrame = look * CFrame.new(0, -0.8, 0), Color = WOOD, Material = Enum.Material.WoodPlanks, Parent = m })
	for _, side in { -1, 1 } do
		part({ Name = "Rail", Size = Vector3.new(0.8, 0.8, span), CFrame = look * CFrame.new(side * (width / 2 - 0.4), 3, 0), Color = CREAM, Parent = m })
		local posts = math.max(2, math.floor(span / 10))
		for k = 0, posts do
			local z = -span / 2 + k * span / posts
			part({ Name = "Post", Size = Vector3.new(1.2, 3.6, 1.2), CFrame = look * CFrame.new(side * (width / 2 - 0.4), 1.4, z), Color = ORANGE, Parent = m })
		end
	end
	-- piers down to the river bed
	local piers = math.max(1, math.floor(span / 24))
	for k = 1, piers do
		local z = -span / 2 + k * span / (piers + 1)
		part({ Name = "Pier", Size = Vector3.new(width - 4, 14, 2.4), CFrame = look * CFrame.new(0, -8.2, z), Color = STONE, Material = Enum.Material.Slate, Parent = m })
	end
	stats.bridges += 1
end

local function tunnelPortal(road: Road, s: Sample, name: string)
	local m = model(road.Id .. name)
	local look = CFrame.lookAt(Vector3.new(s.P.X, s.Y, s.P.Y), Vector3.new(s.P.X + s.Dir.X, s.Y, s.P.Y + s.Dir.Y))
	local w = road.Width
	for _, side in { -1, 1 } do
		part({ Name = "Pillar", Size = Vector3.new(3, Config.TunnelHeight, 3), CFrame = look * CFrame.new(side * (w / 2 + 0.5), Config.TunnelHeight / 2 + 2.5, 0), Color = STONE, Material = Enum.Material.Cobblestone, Parent = m })
	end
	part({ Name = "Arch", Size = Vector3.new(w + 4, 3, 3), CFrame = look * CFrame.new(0, Config.TunnelHeight + 4, 0), Color = STONE, Material = Enum.Material.Cobblestone, Parent = m })
	local lamp = part({ Name = "TunnelLamp", Shape = Enum.PartType.Ball, Size = Vector3.one * 1.6, CFrame = look * CFrame.new(0, Config.TunnelHeight + 1.5, 0), Color = Color3.fromRGB(255, 230, 170), Material = Enum.Material.Neon, CanCollide = false, Parent = m })
	local light = Instance.new("PointLight")
	light.Range = 30
	light.Brightness = 1.2
	light.Color = Color3.fromRGB(255, 225, 170)
	light.Parent = lamp
end

local function tunnelLights(road: Road, samples: { Sample }, first: number, last: number)
	local m = model(road.Id .. "TunnelLights")
	for i = first, last, 4 do
		local s = samples[i]
		local lamp = part({ Name = "Light", Size = Vector3.new(2, 0.6, 2), CFrame = CFrame.new(s.P.X, s.Y + Config.TunnelHeight + 2, s.P.Y), Color = Color3.fromRGB(255, 235, 180), Material = Enum.Material.Neon, CanCollide = false, CastShadow = false, Parent = m })
		local light = Instance.new("PointLight")
		light.Range = 22
		light.Brightness = 1
		light.Parent = lamp
	end
end

local function guardRails(road: Road, samples: { Sample })
	local m: Model? = nil
	for i = 1, #samples - 1, 3 do
		local a, b = samples[i], samples[math.min(i + 3, #samples)]
		local slope = math.abs(b.Y - a.Y) / math.max((b.P - a.P).Magnitude, 1)
		if not a.Water and not a.Tunnel and (a.Y > Config.PassHeight or slope > Config.PassSlope) then
			m = m or model(road.Id .. "Pass")
			local mid = (a.P + b.P) / 2
			local y = (a.Y + b.Y) / 2 + 2.5
			local look = CFrame.lookAt(Vector3.new(mid.X, y, mid.Y), Vector3.new(b.P.X, b.Y, b.P.Y))
			local length = (Vector3.new(b.P.X, b.Y, b.P.Y) - Vector3.new(a.P.X, a.Y, a.P.Y)).Magnitude
			for _, side in { -1, 1 } do
				part({ Name = "GuardRail", Size = Vector3.new(0.6, 1, length), CFrame = look * CFrame.new(side * (road.Width / 2 + 0.8), 2.2, 0), Color = CREAM, Parent = m })
				part({ Name = "RailPost", Size = Vector3.new(0.8, 2.6, 0.8), CFrame = look * CFrame.new(side * (road.Width / 2 + 0.8), 1.3, -length / 2), Color = ORANGE, Parent = m })
			end
			stats.rails += 1
		end
	end
end

local function lamps(road: Road, samples: { Sample })
	local m = model(road.Id .. "Lamps")
	local every = math.max(1, math.floor(Config.LampEvery / Config.Step))
	for i = 1, #samples, every do
		local s = samples[i]
		if not s.Water and not s.Tunnel then
			local side = Vector2.new(-s.Dir.Y, s.Dir.X) * (road.Width / 2 + 2)
			local p = s.P + side
			local y = s.Y + 2.5
			part({ Name = "LampPost", Shape = Enum.PartType.Cylinder, Size = Vector3.new(9, 0.6, 0.6), CFrame = CFrame.new(p.X, y + 4.5, p.Y) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(228, 118, 45), Parent = m })
			local bulb = part({ Name = "LampBulb", Shape = Enum.PartType.Ball, Size = Vector3.one * 1.6, CFrame = CFrame.new(p.X, y + 9.5, p.Y), Color = Color3.fromRGB(255, 240, 190), Material = Enum.Material.Neon, CanCollide = false, Parent = m })
			local light = Instance.new("PointLight")
			light.Range = 18
			light.Brightness = 0.9
			light.Color = Color3.fromRGB(255, 220, 160)
			light.Parent = bulb
		end
	end
end

local function signpost(at: Vector2, toward: Vector2, text: string, colour: Color3)
	local m = model("Signpost")
	local y = ground(at.X, at.Y)
	local post = part({ Name = "Post", Size = Vector3.new(1, 9, 1), CFrame = CFrame.new(at.X, y + 4.5, at.Y), Color = WOOD, Material = Enum.Material.Wood, Parent = m })
	part({
		Name = "Arrow",
		Size = Vector3.new(0.5, 2.2, 10),
		CFrame = CFrame.lookAt(Vector3.new(at.X, y + 8, at.Y), Vector3.new(toward.X, y + 8, toward.Y)) * CFrame.new(0, 0, -4),
		Color = colour,
		CanCollide = false,
		Parent = m,
	})
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(14, 2.4)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 6.5, 0)
	gui.MaxDistance = 200
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = text
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = label
	label.Parent = gui
	gui.Parent = post
end

----------------------------------------------------------------------
-- Clearing props off the roads
----------------------------------------------------------------------

-- Road samples bucketed on a coarse grid, so props can be checked quickly
local CELL = 64
local function buildGrid(all: { { Road: Road, Samples: { Sample } } }): { [number]: { { number } } }
	local grid = {}
	for _, entry in all do
		for i = 1, #entry.Samples, 2 do
			local p = entry.Samples[i].P
			local key = math.floor(p.X / CELL) * 100000 + math.floor(p.Y / CELL)
			local list = grid[key]
			if not list then
				list = {}
				grid[key] = list
			end
			table.insert(list, { p.X, p.Y, entry.Road.Width / 2 })
		end
	end
	return grid
end

local function onRoad(grid: { [number]: { { number } } }, p: Vector2, radius: number): boolean
	local cx, cz = math.floor(p.X / CELL), math.floor(p.Y / CELL)
	for dx = -1, 1 do
		for dz = -1, 1 do
			local list = grid[(cx + dx) * 100000 + (cz + dz)]
			if list then
				for _, q in list do
					local ex, ez = q[1] - p.X, q[2] - p.Y
					local reach = q[3] + radius + Config.PropClearance
					if ex * ex + ez * ez < reach * reach then
						return true
					end
				end
			end
		end
	end
	return false
end

local function clearProps(all: { { Road: Road, Samples: { Sample } } })
	local map = workspace.Map
	local grid = buildGrid(all)
	local containers = {}
	for _, name in { "Meadows", "Nature", "Decorations" } do
		local f = map:FindFirstChild(name)
		if f then
			table.insert(containers, f)
		end
	end
	local decor = map:FindFirstChild("BiomeDecor")
	if decor then
		for _, biomeModel in decor:GetChildren() do
			table.insert(containers, biomeModel)
		end
	end
	for _, container in containers do
		for _, item in container:GetChildren() do
			if item:IsA("Model") or item:IsA("BasePart") then
				local size = if item:IsA("Model") then item:GetExtentsSize() else item.Size
				-- big landmarks stay; the roads lead to them
				if math.max(size.X, size.Z) < 40 then
					local pos = if item:IsA("Model") then item:GetPivot().Position else item.Position
					local p = Vector2.new(pos.X, pos.Z)
					local radius = math.min(math.max(size.X, size.Z) / 2, 20)
					if onRoad(grid, p, radius) then
						item:Destroy()
						stats.removed += 1
					end
				end
			end
		end
		task.wait()
	end
end

----------------------------------------------------------------------

function RoadBuilder.Build()
	local map = workspace:WaitForChild("Map")
	local old = map:FindFirstChild("Roads")
	if old then
		old:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "Roads"
	folder.Parent = map
	params.FilterDescendantsInstances = { workspace.Terrain }
	for k in stats do
		stats[k] = 0
	end
	terrain:SetMaterialColor(Config.RoadMaterial, Config.RoadColour)

	local roads = makeRoads()
	local all = {}
	local data = {}
	for _, road in roads do
		local samples = sampleRoad(road)
		paint(road, samples)
		table.insert(all, { Road = road, Samples = samples })
		stats.roads += 1
		stats.length += #samples * Config.Step
		-- bridges over water, portals and lights in tunnels
		local i = 1
		while i <= #samples do
			local s = samples[i]
			if (s.Water or s.Tunnel) and not s.Blocked then
				local j = i
				while j + 1 <= #samples and (samples[j + 1].Water == s.Water) and (samples[j + 1].Tunnel == s.Tunnel) do
					j += 1
				end
				if s.Water then
					bridge(road, samples, i, j)
				elseif j - i >= 2 then
					tunnelPortal(road, samples[math.max(i - 1, 1)], "TunnelIn")
					tunnelPortal(road, samples[math.min(j + 1, #samples)], "TunnelOut")
					tunnelLights(road, samples, i, j)
					stats.tunnels += 1
				end
				i = j + 1
			else
				i += 1
			end
		end
		if road.Kind == "Main" then
			guardRails(road, samples)
		end
		if road.Id == "HubRing" then
			lamps(road, samples)
		end
		local line = {}
		for k = 1, #samples, 4 do
			table.insert(line, { math.floor(samples[k].P.X), math.floor(samples[k].Y * 10) / 10, math.floor(samples[k].P.Y) })
		end
		table.insert(data, { Id = road.Id, Kind = road.Kind, Width = road.Width, Points = line })
		task.wait()
	end

	-- signposts where each biome road leaves the ring
	for _, biome in BiomeConfig.List do
		local layout = WorldConfig.GetLayout(biome.Id)
		if layout and layout.Angle then
			local at = WorldConfig.Polar(layout.Angle + 3.6, Config.RingRadius + Config.MainWidth / 2 + 6)
			signpost(at, WorldConfig.Polar(layout.Angle, Config.RingRadius + 200), biome.Icon .. " " .. biome.Name, biome.Accent)
		end
	end

	-- ranch spokes: the plaza paths to every ranch gate become 28 wide
	local groundFolder = map:FindFirstChild("Ground")
	if groundFolder then
		for k = 1, BaseConfig.PlotCount do
			local p = groundFolder:FindFirstChild("Path" .. k)
			if p and p:IsA("BasePart") then
				p.Size = Vector3.new(Config.SpokeWidth, p.Size.Y, p.Size.Z)
			end
		end
	end

	clearProps(all)

	local value = Instance.new("StringValue")
	value.Name = "RoadData"
	value.Value = HttpService:JSONEncode(data)
	value.Parent = folder

	local parts = 0
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
		end
	end
	print(TAG, string.format("Built %d roads (%.1f km), %d bridges, %d tunnels, %d guard-rail sections; removed %d props; %d parts.", stats.roads, stats.length / 1000, stats.bridges, stats.tunnels, stats.rails, stats.removed, parts))
	return stats
end

return RoadBuilder
