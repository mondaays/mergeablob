-- WorldConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > WorldConfig
-- The layout of Blob Island: one big terrain island with Blob Meadows (and
-- the player sanctuaries) in the middle and the seven other biomes around
-- it. Everything here is plain data plus a few pure maths functions, so the
-- server (terrain generator, biome checks, spawning) and the client (world
-- map, biome label) always agree on where each biome is.
--
-- Coordinates: +X is east, +Z is south (so -Z is north). Angles are in
-- degrees: 0 = east, 90 = south, 180 = west, 270 = north.
-- World expansion (about 6,000 x 6,000 studs): the central hub fills the
-- middle of the sanctuary, the 8 player ranches sit around it at angles 0,
-- 45, 90 ... (gate at radius 640, up to 400 x 400 studs, see BaseConfig),
-- and every main road leaves the sanctuary through one of the gaps between
-- ranches (22.5 + 45k degrees) towards its biome.
--
-- To change the island: edit the numbers below, then run the WorldGenerator
-- again from the command bar (see the island README). Biome prices, names
-- and species live in BiomeConfig, not here.

local WorldConfig = {}

WorldConfig.Seed = 20261214 -- change for a different coastline and hills

-- Overall size (studs). The island fits inside IslandRadius + CoastNoise.
WorldConfig.IslandRadius = 2800 -- average distance from the centre to the coast
WorldConfig.CoastNoise = 240 -- how far the coastline wobbles in and out
WorldConfig.OceanRadius = 3152 -- water is generated out to this distance (square; keep it a multiple of 4)
WorldConfig.SeaLevel = -8 -- water surface (keep it a multiple of 4)
WorldConfig.SeaFloor = -56 -- ocean bed far from the island
WorldConfig.TerrainBottom = -64 -- solid terrain starts here (multiple of 4)
WorldConfig.BeachWidth = 110 -- land within this distance of the coast slopes down to the sea
WorldConfig.ShelfWidth = 260 -- underwater slope from the coast to the sea floor

-- The flat sanctuary in the middle (plots, plaza, Fusion Lab). Terrain here
-- is exactly at SanctuaryHeight so the existing plots sit on it.
WorldConfig.SanctuaryRadius = 1120 -- hub (radius 600) + 8 ranches of up to 400 x 400 studs (outer corners at 1,060)
WorldConfig.SanctuaryHeight = 0

-- Biome boundaries: a ridge of hills separates neighbouring biomes; paths
-- cut through the ridges. BoundaryWarp makes the borders wiggle.
WorldConfig.BoundaryWarp = 150
WorldConfig.BoundaryWarpScale = 480
WorldConfig.RidgeHalfWidth = 46
WorldConfig.RidgeHeight = 60
WorldConfig.RidgeHeightNoise = 26

-- Paths from the sanctuary to each biome
WorldConfig.PathStartRadius = 1124
WorldConfig.PathHalfWidth = 16 -- main road: 32 studs of flat driving surface
WorldConfig.PathBlend = 26 -- slope from the path into the surroundings
WorldConfig.PathPoints = 64

export type BiomeLayout = {
	Id: string,
	Angle: number?, -- direction from the centre (nil for Meadows)
	Distance: number, -- centre of the biome from the island centre
	Radius: number, -- rough size; bigger = takes more of the island
	Height: number, -- base ground height
	Hills: number, -- hill height
	HillScale: number, -- hill width (studs)
	PathWiggle: number?, -- degrees the path swings left and right
	Ground: Enum.Material,
	Cliff: Enum.Material,
	Path: Enum.Material,
}

-- stylua: ignore
WorldConfig.Biomes = {
	{ Id = "Meadows",  Angle = nil,   Distance = 0,    Radius = 1450, Height = 0,   Hills = 22, HillScale = 260, Ground = Enum.Material.Grass,      Cliff = Enum.Material.Rock,      Path = Enum.Material.Ground },
	{ Id = "Jungle",   Angle = 22.5,  Distance = 2050, Radius = 700, Height = 30,  Hills = 46, HillScale = 240, PathWiggle = 5, Ground = Enum.Material.Mud,  Cliff = Enum.Material.Rock,      Path = Enum.Material.Ground },
	{ Id = "Coral",    Angle = 67.5,  Distance = 2000, Radius = 740, Height = -3,  Hills = 14, HillScale = 200, PathWiggle = 6, Ground = Enum.Material.Sand, Cliff = Enum.Material.Sandstone, Path = Enum.Material.Ground },
	{ Id = "Fruit",    Angle = 157.5, Distance = 1980, Radius = 740, Height = 20,  Hills = 26, HillScale = 280, PathWiggle = 6, Ground = Enum.Material.LeafyGrass, Cliff = Enum.Material.Sandstone, Path = Enum.Material.Ground },
	{ Id = "Candy",    Angle = 202.5, Distance = 2050, Radius = 700, Height = 40,  Hills = 36, HillScale = 200, PathWiggle = 5, Ground = Enum.Material.Salt, Cliff = Enum.Material.Brick,     Path = Enum.Material.Ground },
	{ Id = "Frozen",   Angle = 247.5, Distance = 2000, Radius = 740, Height = 100, Hills = 80, HillScale = 260, PathWiggle = 4, Ground = Enum.Material.Snow, Cliff = Enum.Material.Glacier,   Path = Enum.Material.Ground },
	{ Id = "Cosmic",   Angle = 292.5, Distance = 2080, Radius = 680, Height = 190, Hills = 46, HillScale = 220, PathWiggle = 4, Ground = Enum.Material.Slate, Cliff = Enum.Material.Cobblestone, Path = Enum.Material.Pavement },
	{ Id = "Volcanic", Angle = 337.5, Distance = 2000, Radius = 740, Height = 60,  Hills = 30, HillScale = 220, PathWiggle = 5, Ground = Enum.Material.Basalt, Cliff = Enum.Material.Rock,    Path = Enum.Material.Ground },
} :: { BiomeLayout }

-- Special landforms (heights are added on top of the biome's ground)
WorldConfig.Volcano = { Biome = "Volcanic", Distance = 2250, Angle = 345, Radius = 380, Height = 210, CraterRadius = 64, CraterDepth = 110 }
WorldConfig.Peaks = { -- extra mountains
	{ Biome = "Frozen", Distance = 2300, Angle = 240, Radius = 360, Height = 220 },
	{ Biome = "Frozen", Distance = 1800, Angle = 258, Radius = 230, Height = 130 },
	{ Biome = "Frozen", Distance = 2450, Angle = 255, Radius = 200, Height = 150 },
	{ Biome = "Cosmic", Distance = 2350, Angle = 298, Radius = 280, Height = 170 },
	{ Biome = "Jungle", Distance = 2300, Angle = 14, Radius = 260, Height = 110 },
	{ Biome = "Candy", Distance = 2350, Angle = 210, Radius = 220, Height = 90 },
	{ Biome = "Meadows", Distance = 1330, Angle = 112, Radius = 160, Height = 60 },
	{ Biome = "Meadows", Distance = 1300, Angle = 290, Radius = 150, Height = 55 },
}

-- Rivers: from a source in the hills down to the coast. Points are
-- { angle, distance } from the island centre. The river bed is carved
-- Depth below its water surface, which steps down towards the sea.
-- stylua: ignore
WorldConfig.Rivers = {
	{ Id = "JungleRiver", Width = 26, Depth = 7, Source = 70, Points = { { 12, 1780 }, { 20, 2000 }, { 16, 2250 }, { 26, 2500 }, { 22, 2900 } } },
	{ Id = "FrostRiver",  Width = 22, Depth = 6, Source = 150, Points = { { 236, 2050 }, { 244, 2300 }, { 238, 2550 }, { 246, 2950 } } },
	{ Id = "FruitRiver",  Width = 24, Depth = 6, Source = 40, Points = { { 150, 1650 }, { 160, 1900 }, { 154, 2200 }, { 164, 2500 }, { 158, 2900 } } },
	{ Id = "CandyStream", Width = 18, Depth = 5, Source = 70, Points = { { 210, 1750 }, { 200, 2050 }, { 208, 2350 }, { 198, 2950 } } },
	{ Id = "MeadowBrook", Width = 18, Depth = 5, Source = 30, Points = { { 108, 1240 }, { 118, 1420 }, { 112, 1650 }, { 124, 1900 }, { 118, 2200 }, { 126, 2600 }, { 120, 2950 } } },
}

-- Terrain colours (one colour per material for the whole map)
-- stylua: ignore
WorldConfig.MaterialColors = {
	[Enum.Material.Grass] = Color3.fromRGB(112, 204, 84),
	[Enum.Material.LeafyGrass] = Color3.fromRGB(170, 222, 96),
	[Enum.Material.Mud] = Color3.fromRGB(52, 128, 56),
	[Enum.Material.Sand] = Color3.fromRGB(246, 226, 168),
	[Enum.Material.Sandstone] = Color3.fromRGB(222, 168, 118),
	[Enum.Material.Salt] = Color3.fromRGB(255, 192, 222),
	[Enum.Material.Brick] = Color3.fromRGB(196, 118, 76),
	[Enum.Material.Snow] = Color3.fromRGB(238, 246, 255),
	[Enum.Material.Glacier] = Color3.fromRGB(160, 214, 244),
	[Enum.Material.Slate] = Color3.fromRGB(96, 74, 156),
	[Enum.Material.Cobblestone] = Color3.fromRGB(70, 54, 122),
	[Enum.Material.Pavement] = Color3.fromRGB(176, 150, 230),
	[Enum.Material.Basalt] = Color3.fromRGB(72, 58, 58),
	[Enum.Material.CrackedLava] = Color3.fromRGB(255, 110, 30),
	[Enum.Material.Rock] = Color3.fromRGB(128, 118, 104),
	[Enum.Material.Ground] = Color3.fromRGB(206, 170, 112),
	[Enum.Material.Asphalt] = Color3.fromRGB(236, 220, 188), -- main roads (RoadBuilder)
}
WorldConfig.WaterColor = Color3.fromRGB(40, 200, 210)

----------------------------------------------------------------------
-- Maths (shared by server and client)
----------------------------------------------------------------------

local byId: { [string]: BiomeLayout } = {}
local centres: { [string]: Vector2 } = {}
for _, biome in WorldConfig.Biomes do
	byId[biome.Id] = biome
	local a = math.rad(biome.Angle or 0)
	centres[biome.Id] = Vector2.new(math.cos(a), math.sin(a)) * biome.Distance
end

function WorldConfig.GetLayout(biomeId: string): BiomeLayout?
	return byId[biomeId]
end

-- Centre of a biome on the X/Z plane
function WorldConfig.GetCentre(biomeId: string): Vector2
	return centres[biomeId] or Vector2.zero
end

-- Point at a polar position (degrees, studs) on the X/Z plane
function WorldConfig.Polar(angle: number, distance: number): Vector2
	local a = math.rad(angle)
	return Vector2.new(math.cos(a), math.sin(a)) * distance
end

local S = WorldConfig.Seed % 1000 + 0.37

-- Distance from (x, z) to the coast: positive on land, negative at sea
function WorldConfig.CoastDistance(x: number, z: number): number
	local r = math.sqrt(x * x + z * z)
	local angle = math.atan2(z, x)
	local cx, cz = math.cos(angle), math.sin(angle)
	local wobble = math.noise(cx * 1.7 + S, cz * 1.7, S) * 1.2 + math.noise(cx * 4.3, cz * 4.3 + S, S) * 0.6 + math.noise(cx * 11, cz * 11 + S, S + 3) * 0.25
	return WorldConfig.IslandRadius + wobble * WorldConfig.CoastNoise - r
end

-- Which biome region a point belongs to (ignores the sea). Also returns the
-- second closest biome and the distance to the border between them.
function WorldConfig.Classify(x: number, z: number): (string, string, number)
	local scale = WorldConfig.BoundaryWarpScale
	local w = WorldConfig.BoundaryWarp * 2
	local s2 = scale * 0.4
	local wx = x + math.noise(x / scale, z / scale, S + 11) * w + math.noise(x / s2, z / s2, S + 13) * w * 0.4
	local wz = z + math.noise(x / scale + 40, z / scale - 25, S + 23) * w + math.noise(x / s2 - 9, z / s2 + 17, S + 29) * w * 0.4
	local p = Vector2.new(wx, wz)
	local best, second = "Meadows", "Meadows"
	local s1, s2 = math.huge, math.huge
	for _, biome in WorldConfig.Biomes do
		local score = (p - centres[biome.Id]).Magnitude - biome.Radius
		if score < s1 then
			best, second, s2, s1 = biome.Id, best, s1, score
		elseif score < s2 then
			second, s2 = biome.Id, score
		end
	end
	-- The sanctuary always belongs to Meadows
	if x * x + z * z < (WorldConfig.SanctuaryRadius + 40) ^ 2 then
		return "Meadows", second, math.max((s2 - s1) / 2, 60)
	end
	return best, second, (s2 - s1) / 2
end

-- The biome at a point, or nil out at sea. Matches the generated terrain.
function WorldConfig.GetBiomeAt(x: number, z: number): string?
	if WorldConfig.CoastDistance(x, z) < -WorldConfig.BeachWidth * 0.5 then
		return nil
	end
	return (WorldConfig.Classify(x, z))
end

-- The path from the sanctuary into a biome, as a list of Vector2 points.
-- It leaves the sanctuary exactly at the biome's gap angle, then swings
-- gently left and right.
local pathCache: { [string]: { Vector2 } } = {}
function WorldConfig.GetPath(biomeId: string): { Vector2 }
	if pathCache[biomeId] then
		return pathCache[biomeId]
	end
	local biome = byId[biomeId]
	local points = {}
	if biome and biome.Angle then
		local startR = WorldConfig.PathStartRadius
		local endR = biome.Distance - biome.Radius * 0.35
		local phase = (biome.Angle / 45) * 1.3
		for i = 0, WorldConfig.PathPoints do
			local t = i / WorldConfig.PathPoints
			local r = startR + (endR - startR) * t
			local swing = math.sin(t * math.pi * 1.6 + phase) * (biome.PathWiggle or 5) * math.min(t * 3, 1)
			table.insert(points, WorldConfig.Polar(biome.Angle + swing, r))
		end
	end
	pathCache[biomeId] = points
	return points
end

-- Where a biome's path crosses into the biome: position (X/Z), the
-- direction of travel (unit Vector2) and how far along the path (0 to 1).
local entranceCache: { [string]: { Position: Vector2, Direction: Vector2, T: number } } = {}
function WorldConfig.GetEntrance(biomeId: string)
	if entranceCache[biomeId] then
		return entranceCache[biomeId]
	end
	local points = WorldConfig.GetPath(biomeId)
	if #points < 2 then
		return nil
	end
	local steps = 400
	for i = 1, steps do
		local t = i / steps
		local f = t * (#points - 1) + 1
		local k = math.min(math.floor(f), #points - 1)
		local a, b = points[k], points[k + 1]
		local pos = a:Lerp(b, f - k)
		if WorldConfig.Classify(pos.X, pos.Y) == biomeId then
			local entrance = { Position = pos, Direction = (b - a).Unit, T = t }
			entranceCache[biomeId] = entrance
			return entrance
		end
	end
	return nil
end

return WorldConfig
