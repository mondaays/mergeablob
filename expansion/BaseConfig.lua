-- BaseConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > BaseConfig
-- Personal blob ranches: layout shared by the server (BaseService builds it)
-- and the client.
--
-- World expansion: 8 ranches around the central hub, each with room for the
-- biggest tier (Master Sanctuary, 400 x 400 studs). Plot space: the plot
-- pivot (its Base part) is the centre of the Master ranch; -Z points at the
-- map centre, where the gate is (z = -200, radius 640 from the centre).
-- Smaller tiers keep the gate and grow backwards and sideways.
--
-- Tiers (Ranch Size upgrade = number of habitats, hard maximum 18):
--   Starter           160 x 160   4 habitats   house, Fusion Lab, nursery, garden, gem market, garage
--   Expanded          220 x 220   8 habitats   + storage shed and silo
--   Advanced          280 x 280  12 habitats   + Blob Exchange terminal pad, second garden
--   Expert            340 x 340  15 habitats   + Workshop, habitat garden
--   Master Sanctuary  400 x 400  18 habitats   + grand fountain
-- Every habitat (a corral, "pen" in code and saves) has 8 slots; Habitat
-- Size upgrades open 4, 5, 6, 7 or 8 of them. Slot i is in habitat
-- ceil(i / 8), so slot numbers never change when a ranch grows.

local BaseConfig = {}

BaseConfig.PlotCount = 8
BaseConfig.EntranceRadius = 640 -- distance from the map centre to the front gate
BaseConfig.MaxSize = 400
BaseConfig.CentreRadius = BaseConfig.EntranceRadius + BaseConfig.MaxSize / 2 -- 840: plot pivot
BaseConfig.GroundY = 0.5 -- plot pivot height (world); the sanctuary terrain top is world y 2.0 = plot y 1.5
BaseConfig.FloorY = 2.0 -- habitat floors, paths and pads (plot space): just above the terrain

BaseConfig.MaxHabitats = 18 -- nothing (upgrades, passes, purchases) may go past this
BaseConfig.SlotsPerHabitat = 8
BaseConfig.SlotCount = BaseConfig.MaxHabitats * BaseConfig.SlotsPerHabitat -- 144

-- stylua: ignore
BaseConfig.Stages = {
	{ Id = "Starter",  Name = "Starter Ranch",    Habitats = 4,  Half = 80,  Front = -200, Back = -40 },
	{ Id = "Expanded", Name = "Expanded Ranch",   Habitats = 8,  Half = 110, Front = -200, Back = 20 },
	{ Id = "Advanced", Name = "Advanced Ranch",   Habitats = 12, Half = 140, Front = -200, Back = 80 },
	{ Id = "Expert",   Name = "Expert Ranch",     Habitats = 15, Half = 170, Front = -200, Back = 140 },
	{ Id = "Master",   Name = "Master Sanctuary", Habitats = 18, Half = 200, Front = -200, Back = 200 },
}

-- Tier (1-5) for a number of habitats
function BaseConfig.StageFor(habitats: number): number
	local stage = 1
	for i, s in BaseConfig.Stages do
		if habitats >= s.Habitats then
			stage = i
		end
	end
	return stage
end

-- Tier in which habitat n is built
function BaseConfig.HabitatStage(n: number): number
	for i, s in BaseConfig.Stages do
		if n <= s.Habitats then
			return i
		end
	end
	return #BaseConfig.Stages
end

-- Habitats (centre X/Z in plot space), 28 x 24 studs each
BaseConfig.HabitatSize = Vector2.new(28, 24)
-- stylua: ignore
BaseConfig.Habitats = {
	{ X = -57, Z = -120 }, { X = -25, Z = -120 }, { X = 25, Z = -120 }, { X = 57, Z = -120 },   -- 1-4   Starter
	{ X = -95, Z = -150 }, { X = 95, Z = -150 }, { X = -95, Z = -110 }, { X = 95, Z = -110 },  -- 5-8   Expanded (sides)
	{ X = -57, Z = 45 }, { X = -25, Z = 45 }, { X = 25, Z = 45 }, { X = 57, Z = 45 },          -- 9-12  Advanced (behind the house)
	{ X = -125, Z = 20 }, { X = 125, Z = 20 }, { X = 0, Z = 110 },                             -- 13-15 Expert
	{ X = -60, Z = 170 }, { X = 0, Z = 170 }, { X = 60, Z = 170 },                             -- 16-18 Master
}
-- slot grid inside a habitat: 4 across, 2 deep (the front row opens first)
BaseConfig.SlotOffsets = {
	Vector2.new(-10.5, -5), Vector2.new(-3.5, -5), Vector2.new(3.5, -5), Vector2.new(10.5, -5),
	Vector2.new(-10.5, 5), Vector2.new(-3.5, 5), Vector2.new(3.5, 5), Vector2.new(10.5, 5),
}

-- Buildings and spots (centre X/Z, size W/D, tier that shows it)
-- stylua: ignore
BaseConfig.Spots = {
	Gate = { X = 0, Z = -200, W = 16, D = 3, Stage = 1 },
	Spawn = { X = 0, Z = -192, W = 4, D = 4, Stage = 1 },
	GemMarket = { X = -45, Z = -184, W = 26, D = 10, Stage = 1 },
	Garage = { X = 45, Z = -182, W = 28, D = 16, Stage = 1 },
	Nursery = { X = -45, Z = -160, W = 26, D = 10, Stage = 1 },
	Garden = { X = 45, Z = -158, W = 26, D = 14, Stage = 1 },
	Plaza = { X = 0, Z = -92, W = 18, D = 18, Stage = 1 },
	FusionLab = { X = -50, Z = -90, W = 26, D = 14, Stage = 1 },
	Storage = { X = 50, Z = -90, W = 22, D = 14, Stage = 1 },
	House = { X = 0, Z = -60, W = 30, D = 13, Stage = 1 },
	UpgradePad = { X = -30, Z = -60, W = 9, D = 9, Stage = 1 },
	ExpandPad = { X = 30, Z = -60, W = 9, D = 9, Stage = 1 },
	Shed = { X = -50, Z = -10, W = 16, D = 14, Stage = 2 },
	Silo = { X = 50, Z = -10, W = 12, D = 12, Stage = 2 },
	ExchangeTerminal = { X = -125, Z = -60, W = 12, D = 12, Stage = 3 },
	Garden2 = { X = 125, Z = -60, W = 26, D = 14, Stage = 3 },
	Workshop = { X = -155, Z = -120, W = 26, D = 30, Stage = 4 },
	HabitatGarden = { X = 155, Z = -120, W = 26, D = 30, Stage = 4 },
	GrandFountain = { X = 0, Z = 140, W = 24, D = 24, Stage = 5 },
}

-- Plot space centre of habitat n (on the floor) and its size
function BaseConfig.HabitatRect(n: number): (Vector3, Vector2)
	local c = BaseConfig.Habitats[n] or BaseConfig.Habitats[1]
	return Vector3.new(c.X, BaseConfig.FloorY, c.Z), BaseConfig.HabitatSize
end

-- Which habitat a plot-space point is in (with a small margin), or nil
function BaseConfig.HabitatAt(localPoint: Vector3, margin: number?): number?
	local m = margin or 0
	local half = BaseConfig.HabitatSize / 2
	for n, c in BaseConfig.Habitats do
		if math.abs(localPoint.X - c.X) <= half.X + m and math.abs(localPoint.Z - c.Z) <= half.Y + m then
			return n
		end
	end
	return nil
end

-- Habitat of slot i, and the slot's place in it (1-8)
function BaseConfig.SlotHabitat(index: number): (number, number)
	return math.ceil(index / BaseConfig.SlotsPerHabitat), (index - 1) % BaseConfig.SlotsPerHabitat + 1
end

-- Is slot i open on a ranch with this many habitats of this size
function BaseConfig.SlotOpen(index: number, habitats: number, size: number): boolean
	local habitat, place = BaseConfig.SlotHabitat(index)
	return habitat <= habitats and place <= size
end

-- Plot space position of slot i (1-144)
function BaseConfig.SlotPosition(index: number): Vector3
	local habitat, place = BaseConfig.SlotHabitat(index)
	local c = BaseConfig.Habitats[habitat] or BaseConfig.Habitats[1]
	local o = BaseConfig.SlotOffsets[place]
	return Vector3.new(c.X + o.X, BaseConfig.FloorY, c.Z + o.Y)
end

-- World pivot of plot n (1-8): on the ring at 45-degree steps, -Z facing the centre
function BaseConfig.PlotCFrame(n: number): CFrame
	local a = math.rad((n - 1) * 360 / BaseConfig.PlotCount)
	local pos = Vector3.new(math.cos(a) * BaseConfig.CentreRadius, BaseConfig.GroundY, math.sin(a) * BaseConfig.CentreRadius)
	return CFrame.lookAt(pos, Vector3.new(0, BaseConfig.GroundY, 0))
end

-- Back-compatible names (corral = habitat)
BaseConfig.Corrals = BaseConfig.Habitats
BaseConfig.CorralSize = BaseConfig.HabitatSize
BaseConfig.SlotsPerCorral = BaseConfig.SlotsPerHabitat
BaseConfig.CorralRect = BaseConfig.HabitatRect
BaseConfig.CorralAt = BaseConfig.HabitatAt

return BaseConfig
