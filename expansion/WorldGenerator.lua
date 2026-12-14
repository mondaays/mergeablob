-- WorldGenerator (ModuleScript)
-- Location: ServerStorage > WorldTools > WorldGenerator
-- Builds Blob Island out of Roblox Terrain from the numbers in WorldConfig:
-- coastline, ocean, the flat sanctuary, each biome's ground and hills,
-- ridges between biomes, the volcano and mountains, and the paths that lead
-- from the sanctuary into every biome, and the rivers. It is an editing
-- tool: run it from the command bar in Edit mode, never during play.
-- World expansion: the map is about 6,300 x 6,300 studs, so it is sampled
-- and written one strip at a time to keep memory low (several minutes).
--
--   local Gen = require(game.ServerStorage.WorldTools.WorldGenerator)
--   Gen.Generate()            -- rebuilds all terrain (several minutes, Studio stays usable)
--   Gen.HeightAt(x, z)        -- ground height the generator uses at a point
--
-- Progress is printed to the Output window. Re-running replaces the terrain.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WorldConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WorldConfig"))

local WorldGenerator = {}

local TAG = "[WorldGenerator]"
local CELL = 4
local S = WorldConfig.Seed % 1000 + 0.37

local function smoothstep(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function hill(x: number, z: number, scale: number, salt: number): number
	-- roughly -0.6 .. 0.6
	return math.noise(x / scale, z / scale, S + salt) * 0.65 + math.noise(x / (scale * 0.45), z / (scale * 0.45), S + salt + 5) * 0.35
end

-- Pre-computed landforms
local volcano = WorldConfig.Volcano
local volcanoPos = WorldConfig.Polar(volcano.Angle, volcano.Distance)
local peaks = {}
for _, peak in WorldConfig.Peaks do
	table.insert(peaks, { Biome = peak.Biome, Pos = WorldConfig.Polar(peak.Angle, peak.Distance), Radius = peak.Radius, Height = peak.Height })
end

-- Ground height of one biome at a point, ignoring borders, paths and coast.
-- Returns height and whether the point is in the volcano's lava crater.
local function biomeHeight(id: string, x: number, z: number): (number, boolean)
	local b = WorldConfig.GetLayout(id) :: WorldConfig.BiomeLayout
	local n = hill(x, z, b.HillScale, 3)
	local h
	local lava = false
	if id == "Meadows" then
		local r = math.sqrt(x * x + z * z)
		local s = WorldConfig.SanctuaryRadius
		local k = smoothstep(s, s + 140, r)
		h = WorldConfig.SanctuaryHeight + (math.max(n, -0.15) + 0.15) * b.Hills * 1.4 * k
	elseif id == "Frozen" then
		local ridged = 1 - math.abs(math.noise(x / 340, z / 340, S + 31)) * 2
		h = b.Height + (n + 0.5) * b.Hills * 0.6 + math.max(ridged, 0) ^ 2 * b.Hills
	elseif id == "Candy" then
		-- rounded marshmallow hills
		h = b.Height + math.max(n + 0.15, 0) ^ 0.8 * b.Hills * 1.6
	elseif id == "Cosmic" then
		h = b.Height + (n + 0.5) * b.Hills
		local spire = math.noise(x / 110, z / 110, S + 41)
		if spire > 0.38 then
			h += math.min((spire - 0.38) * 420, 80)
		end
	elseif id == "Coral" then
		h = b.Height + n * b.Hills * 1.6 -- dips below the sea make lagoons
	else
		h = b.Height + (n + 0.5) * b.Hills
	end

	for _, peak in peaks do
		if peak.Biome == id then
			local d = (Vector2.new(x, z) - peak.Pos).Magnitude
			if d < peak.Radius then
				local t = 1 - (d / peak.Radius) ^ 2
				h += peak.Height * t ^ 1.5 * (0.85 + 0.15 * math.noise(x / 30, z / 30, S + 51))
			end
		end
	end
	if id == volcano.Biome then
		local d = (Vector2.new(x, z) - volcanoPos).Magnitude
		if d < volcano.Radius then
			h += volcano.Height * (1 - d / volcano.Radius) ^ 1.4
			if d < volcano.CraterRadius then
				h -= volcano.CraterDepth * (1 - (d / volcano.CraterRadius) ^ 2)
				lava = d < volcano.CraterRadius * 0.85
			end
		end
	end
	return h, lava
end

-- Nearest path to a point: distance, how far along it (0..1), biome id
local pathData = {}
for _, b in WorldConfig.Biomes do
	if b.Angle then
		local points = WorldConfig.GetPath(b.Id)
		local entrance = WorldConfig.GetEntrance(b.Id)
		local endHeight = b.Height + b.Hills * 0.5
		if b.Id == "Coral" then
			endHeight = math.max(b.Height, WorldConfig.SeaLevel + 3)
		end
		table.insert(pathData, {
			Id = b.Id,
			Angle = b.Angle,
			Points = points,
			MinR = WorldConfig.PathStartRadius - 40,
			MaxR = b.Distance - b.Radius * 0.35 + 40,
			EndHeight = endHeight,
			EntranceT = if entrance then entrance.T else 0.5,
			Wiggle = (b.PathWiggle or 5) + 8,
		})
	end
end

local function angleDiff(a: number, b: number): number
	local d = (a - b) % 360
	return if d > 180 then 360 - d else d
end

local function nearestPath(x: number, z: number): (number, number, any)
	local r = math.sqrt(x * x + z * z)
	local angle = math.deg(math.atan2(z, x)) % 360
	local bestD, bestT, best = math.huge, 0, nil
	for _, path in pathData do
		if r > path.MinR and r < path.MaxR and angleDiff(angle, path.Angle) < path.Wiggle then
			local points = path.Points
			local p = Vector2.new(x, z)
			local count = #points - 1
			for k = 1, count do
				local a, b = points[k], points[k + 1]
				local ab = b - a
				local t = math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1)
				local d = (p - (a + ab * t)).Magnitude
				if d < bestD then
					bestD, bestT, best = d, (k - 1 + t) / count, path
				end
			end
		end
	end
	return bestD, bestT, best
end

-- Height of a path at fraction t: level with the sanctuary at the start,
-- reaching the biome's height a little after its entrance.
local function pathHeight(path: any, t: number): number
	local k = smoothstep(0.08, math.min(path.EntranceT + 0.18, 0.95), t)
	return lerp(WorldConfig.SanctuaryHeight, path.EndHeight, k)
end

-- Rivers (WorldConfig.Rivers): polylines in X/Z with a water surface that
-- falls from the river's Source height to the sea
local riverData = {}
for _, river in WorldConfig.Rivers or {} do
	local points = {}
	for _, p in river.Points do
		table.insert(points, WorldConfig.Polar(p[1], p[2]))
	end
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, p in points do
		minX, maxX = math.min(minX, p.X), math.max(maxX, p.X)
		minZ, maxZ = math.min(minZ, p.Y), math.max(maxZ, p.Y)
	end
	local pad = river.Width + 40
	table.insert(riverData, {
		Id = river.Id,
		Points = points,
		Half = river.Width / 2,
		Depth = river.Depth,
		Source = river.Source,
		Box = { minX - pad, maxX + pad, minZ - pad, maxZ + pad },
	})
end

local function nearestRiver(x: number, z: number): (number, number, any)
	local bestD, bestT, best = math.huge, 0, nil
	local p = Vector2.new(x, z)
	for _, river in riverData do
		local box = river.Box
		if x > box[1] and x < box[2] and z > box[3] and z < box[4] then
			local points = river.Points
			local count = #points - 1
			for k = 1, count do
				local a, b = points[k], points[k + 1]
				local ab = b - a
				-- gentle meander between the control points
				local t = math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1)
				local side = Vector2.new(-ab.Y, ab.X).Unit
				local meander = side * math.sin(t * math.pi * 2 + k) * 30 * math.sin(t * math.pi)
				local d = (p - (a + ab * t + meander)).Magnitude
				if d < bestD then
					bestD, bestT, best = d, (k - 1 + t) / count, river
				end
			end
		end
	end
	return bestD, bestT, best
end

export type Column = { Height: number, Biome: string?, Lava: boolean, Path: string?, Coast: number, Water: number? }

-- Everything the generator knows about one column of the map
function WorldGenerator.Sample(x: number, z: number): Column
	local coast = WorldConfig.CoastDistance(x, z)
	if coast < -WorldConfig.ShelfWidth then
		return { Height = WorldConfig.SeaFloor, Biome = nil, Lava = false, Path = nil, Coast = coast }
	end
	local id, id2, edge = WorldConfig.Classify(x, z)
	local h, lava = biomeHeight(id, x, z)

	-- ridge along the border with the neighbouring biome
	local rhw = WorldConfig.RidgeHalfWidth
	if edge < rhw and id2 ~= id then
		local h2 = biomeHeight(id2, x, z)
		local top = math.max(h, h2) + WorldConfig.RidgeHeight + math.noise(x / 70, z / 70, S + 61) * WorldConfig.RidgeHeightNoise
		h = lerp(top, h, smoothstep(0, rhw, edge))
		lava = false
	end

	-- paths cut through ridges and smooth the way into each biome
	local pathId = nil
	local d, t, path = nearestPath(x, z)
	local half, blend = WorldConfig.PathHalfWidth, WorldConfig.PathBlend
	if path and d < half + blend then
		local fade = smoothstep(0.92, 1, t) -- let the path melt into the biome at its end
		local ph = pathHeight(path, t)
		h = lerp(ph, h, math.max(smoothstep(half, half + blend, d), fade))
		lava = false
		if d < half and t < 0.97 then
			pathId = path.Id
		end
	end

	-- rivers: carve a channel and fill it with water
	local water = nil
	local rd, rt, river = nearestRiver(x, z)
	if river then
		local bank = 14
		if rd < river.Half + bank then
			local curve = WorldConfig.SeaLevel + (river.Source - WorldConfig.SeaLevel) * (1 - rt) ^ 1.3
			local surface = math.max(math.min(curve, h - 1.5), WorldConfig.SeaLevel)
			if rd < river.Half then
				local k = 1 - (rd / river.Half) ^ 2
				h = math.min(h, surface - 1 - river.Depth * k)
				water = surface
				pathId = nil
			else
				h = math.min(h, lerp(surface + 0.6, h, smoothstep(river.Half, river.Half + bank, rd)))
			end
			lava = false
		end
	end

	-- coast: beaches and sea cliffs, then the underwater shelf
	local beach = WorldConfig.BeachWidth
	if coast < beach then
		if coast >= 0 then
			local beachH = WorldConfig.SeaLevel + 1.5
			h = lerp(beachH, h, smoothstep(0, beach, coast))
		else
			h = lerp(WorldConfig.SeaLevel - 2, WorldConfig.SeaFloor, smoothstep(0, WorldConfig.ShelfWidth, -coast))
		end
		lava = false
	end

	return { Height = h, Biome = if coast >= -beach * 0.5 then id else nil, Lava = lava, Path = pathId, Coast = coast, Water = water }
end

function WorldGenerator.HeightAt(x: number, z: number): number
	return WorldGenerator.Sample(x, z).Height
end

-- Applies the terrain colours and water settings from WorldConfig
function WorldGenerator.ApplyColors()
	local terrain = workspace.Terrain
	for material, color in WorldConfig.MaterialColors do
		terrain:SetMaterialColor(material, color)
	end
	terrain.WaterColor = WorldConfig.WaterColor
	terrain.WaterTransparency = 0.45
	terrain.WaterReflectance = 0.15
	terrain.WaterWaveSize = 0.12
	terrain.WaterWaveSpeed = 8
end

-- Rebuilds all terrain, one strip of CHUNK columns at a time. Yields;
-- prints progress and sets workspace attribute "WorldGenProgress" (0-100).
-- Generates the whole island, or only the columns inside `bounds` (studs,
-- world X/Z) without clearing the rest: used to repair a small area.
function WorldGenerator.Generate(bounds: { MinX: number, MinZ: number, MaxX: number, MaxZ: number }?)
	local terrain = workspace.Terrain
	local half = WorldConfig.OceanRadius
	local x0, z0 = -half, -half
	local n = math.floor(half * 2 / CELL) -- columns per side
	local bottom = WorldConfig.TerrainBottom
	local sea = WorldConfig.SeaLevel
	local started = os.clock()
	local CHUNK = 48
	local iFirst, iLast, jFirst, jLast = 1, n, 1, n
	if bounds then
		iFirst = math.max(1, math.floor((bounds.MinX - x0) / CELL) + 1)
		iLast = math.min(n, math.ceil((bounds.MaxX - x0) / CELL))
		jFirst = math.max(1, math.floor((bounds.MinZ - z0) / CELL) + 1)
		jLast = math.min(n, math.ceil((bounds.MaxZ - z0) / CELL))
	else
		terrain:Clear()
	end
	WorldGenerator.ApplyColors()
	print(TAG, string.format("Generating %d x %d columns in strips of %d...", n, n, CHUNK))

	local sand = Enum.Material.Sand
	local waterMat = Enum.Material.Water
	local air = Enum.Material.Air
	local lavaMat = Enum.Material.CrackedLava
	local layouts = {}
	for _, b in WorldConfig.Biomes do
		layouts[b.Id] = b
	end

	local written = 0
	for ci = iFirst, iLast, CHUNK do
		local ni = math.min(CHUNK, iLast - ci + 1)
		-- sample this strip plus a one-column border (for slopes)
		local heights, info = {}, {}
		for i = ci - 1, ci + ni do
			local hrow, irow = table.create(n + 2), table.create(n + 2)
			local x = x0 + CELL * (i - 1) + CELL / 2
			for j = jFirst - 1, jLast + 1 do
				local z = z0 + CELL * (j - 1) + CELL / 2
				local c = WorldGenerator.Sample(x, z)
				hrow[j] = c.Height
				irow[j] = c
			end
			heights[i] = hrow
			info[i] = irow
			if i % 6 == 0 then
				task.wait()
			end
		end

		local function materials(i: number, j: number): (Enum.Material, Enum.Material)
			local c = info[i][j]
			local h = c.Height
			if c.Lava then
				return lavaMat, Enum.Material.Basalt
			end
			local b = c.Biome and layouts[c.Biome]
			if not b or (c.Coast < 12 and h < sea + 5) or h < sea - 1 then
				return sand, sand
			end
			if c.Water then
				return sand, b.Cliff
			end
			if c.Path then
				return layouts[c.Path].Path, b.Cliff
			end
			local hr = heights[i]
			local slope = math.max(math.abs(heights[i + 1][j] - heights[i - 1][j]), math.abs(hr[j + 1] - hr[j - 1])) / (2 * CELL)
			if slope > 0.95 then
				return b.Cliff, b.Cliff
			end
			return b.Ground, b.Cliff
		end

		for cj = jFirst, jLast, CHUNK do
			local nj = math.min(CHUNK, jLast - cj + 1)
			local top = sea
			for i = ci, ci + ni - 1 do
				local hr, ir = heights[i], info[i]
				for j = cj, cj + nj - 1 do
					top = math.max(top, hr[j], ir[j].Water or sea)
				end
			end
			local ny = math.ceil((top + CELL - bottom) / CELL)
			local mats = table.create(ni)
			local occ = table.create(ni)
			for a = 1, ni do
				local i = ci + a - 1
				local mrow, orow = table.create(ny), table.create(ny)
				for y = 1, ny do
					mrow[y] = table.create(nj)
					orow[y] = table.create(nj)
				end
				for b = 1, nj do
					local j = cj + b - 1
					local h = heights[i][j]
					local level = math.max(sea, info[i][j].Water or sea)
					local surface, deep = materials(i, j)
					for y = 1, ny do
						local yb = bottom + CELL * (y - 1)
						local fill = (h - yb) / CELL
						if fill >= 1 then
							mrow[y][b] = if h - yb <= CELL * 2.5 then surface else deep
							orow[y][b] = 1
						elseif fill > 0 then
							mrow[y][b] = surface
							orow[y][b] = math.max(fill, 0.08)
						elseif yb + CELL <= level then
							mrow[y][b] = waterMat
							orow[y][b] = 1
						else
							mrow[y][b] = air
							orow[y][b] = 0
						end
					end
				end
				mats[a] = mrow
				occ[a] = orow
			end
			local minV = Vector3.new(x0 + CELL * (ci - 1), bottom, z0 + CELL * (cj - 1))
			local maxV = minV + Vector3.new(CELL * ni, CELL * ny, CELL * nj)
			terrain:WriteVoxels(Region3.new(minV, maxV), CELL, mats, occ)
			written += 1
			task.wait()
		end
		local pct = math.floor(math.min(ci + CHUNK - 1, n) / n * 100)
		workspace:SetAttribute("WorldGenProgress", pct)
		print(TAG, string.format("%d%% (%.0fs)", pct, os.clock() - started))
	end
	print(TAG, string.format("Done: %d chunks in %.1fs.", written, os.clock() - started))
	workspace:SetAttribute("WorldGenProgress", 100)
	return written
end

return WorldGenerator
