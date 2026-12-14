-- BaseConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > BaseConfig
-- Ranch base redesign: each player plot is a personal blob ranch. This is
-- the layout, shared by the server (BaseService builds it) and the client.
--
-- Plot space: the plot pivot (its Base part) is the centre of the biggest
-- (Expert) ranch. -Z points at the map centre, where the entrance is, so
-- z = -64 is the front gate and z = +64 the back fence. The layout is
-- symmetric in X.
--
-- Stages grow with Ranch Size (the PlotCapacity upgrade):
--   Starter  64 x 64   16 blobs  corrals 1-2, house, Fusion Lab, garden, nursery, gem market
--   Advanced 96 x 96   32 blobs  corrals 3-4 behind the house, storage silo
--   Expert   128 x 128 48/64     corrals 5-8 along the back, Workshop (automation), habitat garden
-- Everything is 8 corrals of 8 blobs: 16 / 32 / 48 / 64 capacity = 2 / 4 / 6 / 8 corrals.

local BaseConfig = {}

BaseConfig.PlotCount = 8
BaseConfig.EntranceRadius = 190 -- distance from the map centre to the front gate
BaseConfig.MaxSize = 128
BaseConfig.CentreRadius = BaseConfig.EntranceRadius + BaseConfig.MaxSize / 2 -- 254: plot pivot
BaseConfig.GroundY = 0.5 -- plot pivot height (world); terrain top is world y 2.0 = plot y 1.5
BaseConfig.FloorY = 2.0 -- corral floors, paths and pads (plot space), same as HabitatConfig.FloorY

export type Rect = { X: number, Z: number, W: number, D: number }

BaseConfig.Stages = {
	{ Id = "Starter", Name = "Starter Ranch", MinCapacity = 0, Half = 32, Front = -64, Back = 0 },
	{ Id = "Advanced", Name = "Advanced Ranch", MinCapacity = 32, Half = 48, Front = -64, Back = 32 },
	{ Id = "Expert", Name = "Expert Ranch", MinCapacity = 48, Half = 64, Front = -64, Back = 64 },
}

-- Stage number (1-3) for a plot capacity
function BaseConfig.StageFor(capacity: number): number
	local stage = 1
	for i, s in BaseConfig.Stages do
		if capacity >= s.MinCapacity then
			stage = i
		end
	end
	return stage
end

-- Corrals (= ranch pens), 8 slots each, in plot space
BaseConfig.CorralSize = Vector2.new(22, 18)
BaseConfig.Corrals = {
	{ X = -19, Z = -27 }, -- 1  Starter, left of the plaza
	{ X = 19, Z = -27 }, -- 2  Starter, right of the plaza
	{ X = -19, Z = 11 }, -- 3  Advanced, behind the house
	{ X = 19, Z = 11 }, -- 4
	{ X = -45, Z = 47 }, -- 5  Expert, along the back
	{ X = -15, Z = 47 }, -- 6
	{ X = 15, Z = 47 }, -- 7
	{ X = 45, Z = 47 }, -- 8
}
BaseConfig.SlotsPerCorral = 8
-- slot grid inside a corral: 4 across, 2 deep
BaseConfig.SlotOffsets = {
	Vector2.new(-7.5, -3.5), Vector2.new(-2.5, -3.5), Vector2.new(2.5, -3.5), Vector2.new(7.5, -3.5),
	Vector2.new(-7.5, 3.5), Vector2.new(-2.5, 3.5), Vector2.new(2.5, 3.5), Vector2.new(7.5, 3.5),
}

-- Buildings and spots (centre X/Z, size W/D, stage that shows it)
BaseConfig.Spots = {
	Gate = { X = 0, Z = -64, W = 14, D = 3, Stage = 1 },
	Spawn = { X = 0, Z = -58, W = 4, D = 4, Stage = 1 },
	Nursery = { X = -19, Z = -57, W = 20, D = 8, Stage = 1 },
	GemMarket = { X = 19, Z = -57, W = 20, D = 8, Stage = 1 },
	FusionLab = { X = -19, Z = -44, W = 22, D = 13, Stage = 1 },
	Garden = { X = 19, Z = -44, W = 22, D = 13, Stage = 1 },
	Plaza = { X = 0, Z = -27, W = 12, D = 12, Stage = 1 },
	House = { X = 0, Z = -9, W = 30, D = 13, Stage = 1 },
	UpgradePad = { X = -24, Z = -9, W = 9, D = 9, Stage = 1 },
	ExpandPad = { X = 24, Z = -9, W = 9, D = 9, Stage = 1 },
	Storage = { X = -40, Z = -20, W = 12, D = 12, Stage = 2 },
	Silo = { X = 40, Z = -20, W = 12, D = 12, Stage = 2 },
	Workshop = { X = -56, Z = 0, W = 13, D = 18, Stage = 3 },
	HabitatGarden = { X = 56, Z = 0, W = 13, D = 18, Stage = 3 },
}

-- Plot space centre of corral n (on the floor) and its size
function BaseConfig.CorralRect(n: number): (Vector3, Vector2)
	local c = BaseConfig.Corrals[n] or BaseConfig.Corrals[1]
	return Vector3.new(c.X, BaseConfig.FloorY, c.Z), BaseConfig.CorralSize
end

-- Which corral a plot-space point is in (with a small margin), or nil
function BaseConfig.CorralAt(localPoint: Vector3, margin: number?): number?
	local m = margin or 0
	local half = BaseConfig.CorralSize / 2
	for n, c in BaseConfig.Corrals do
		if math.abs(localPoint.X - c.X) <= half.X + m and math.abs(localPoint.Z - c.Z) <= half.Y + m then
			return n
		end
	end
	return nil
end

-- Plot space position of slot i (1-64)
function BaseConfig.SlotPosition(index: number): Vector3
	local corral = math.ceil(index / BaseConfig.SlotsPerCorral)
	local c = BaseConfig.Corrals[corral] or BaseConfig.Corrals[1]
	local o = BaseConfig.SlotOffsets[(index - 1) % BaseConfig.SlotsPerCorral + 1]
	return Vector3.new(c.X + o.X, BaseConfig.FloorY, c.Z + o.Y)
end

-- World pivot of plot n (1-8): on the ring at 45-degree steps, -Z facing the centre
function BaseConfig.PlotCFrame(n: number): CFrame
	local a = math.rad((n - 1) * 360 / BaseConfig.PlotCount)
	local pos = Vector3.new(math.cos(a) * BaseConfig.CentreRadius, BaseConfig.GroundY, math.sin(a) * BaseConfig.CentreRadius)
	return CFrame.lookAt(pos, Vector3.new(0, BaseConfig.GroundY, 0))
end

return BaseConfig
