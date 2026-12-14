-- HabitatConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > HabitatConfig
-- Ranch habitats ("pens" in code and saves, corrals on the ranch). Since the
-- world expansion a plot's 144 slots form 18 habitats of 8, laid out by
-- BaseConfig. Ranch Size upgrades open habitats (4 / 8 / 12 / 15 / 18, hard
-- maximum 18); Habitat Size upgrades open 4 to 8 slots in each. Each habitat
-- has a type; blobs whose home type matches are the most comfortable.

local BaseConfig = require(script.Parent:WaitForChild("BaseConfig"))

local HabitatConfig = {}

HabitatConfig.PenCount = BaseConfig.MaxHabitats -- 18
HabitatConfig.SlotsPerPen = BaseConfig.SlotsPerCorral -- 8
HabitatConfig.Layout = 2 -- save layout: 1 = old 4 pens of 16, 2 = 8 corrals of 8

HabitatConfig.FloorY = BaseConfig.FloorY -- 2.0, just above the island terrain
-- How far ranch blobs are raised (client) from their slot so they stand on the pen floor
HabitatConfig.BlobLift = HabitatConfig.FloorY + 0.08 - 0.9

-- Order matters: it is the order shown in the ranch panel
HabitatConfig.Order = { "Standard", "Aquatic", "Volcanic", "Frozen", "Shadow" }

HabitatConfig.Habitats = {
	Standard = { Name = "Meadow Pen", Emoji = "🌿", Cost = 0, Floor = Color3.fromRGB(120, 200, 95), Material = Enum.Material.Grass, Accent = Color3.fromRGB(255, 230, 120), Description = "Grass and sunshine. Most blobs are happy here." },
	Aquatic = { Name = "Aquatic Pool", Emoji = "💧", Cost = 5000, Floor = Color3.fromRGB(70, 160, 230), Material = Enum.Material.Glass, Accent = Color3.fromRGB(240, 225, 170), Description = "A shallow pool with sandy edges for water blobs." },
	Volcanic = { Name = "Volcanic Vent", Emoji = "🌋", Cost = 25000, Floor = Color3.fromRGB(70, 55, 55), Material = Enum.Material.Basalt, Accent = Color3.fromRGB(255, 110, 30), Description = "Warm rock and glowing vents for fiery blobs." },
	Frozen = { Name = "Frozen Den", Emoji = "❄️", Cost = 100000, Floor = Color3.fromRGB(225, 240, 255), Material = Enum.Material.Snow, Accent = Color3.fromRGB(150, 215, 255), Description = "Snow and ice for chilly blobs." },
	Shadow = { Name = "Shadow Grove", Emoji = "🌙", Cost = 500000, Floor = Color3.fromRGB(55, 40, 85), Material = Enum.Material.Slate, Accent = Color3.fromRGB(170, 110, 255), Description = "A dim grove of glowing crystals for night and cosmic blobs." },
}

-- Comfort of a blob (home habitat) in a pen (pen habitat), from 0 to 1
HabitatConfig.Comfort = {
	Match = 1.0,
	StandardPen = 0.7, -- a special blob in a plain Standard pen
	Wrong = 0.4, -- a special blob in another special habitat
}

function HabitatConfig.GetComfort(home: string, pen: string): number
	if home == pen then
		return HabitatConfig.Comfort.Match
	elseif home == "Standard" then
		-- Standard blobs don't mind special pens much
		return 0.85
	elseif pen == "Standard" then
		return HabitatConfig.Comfort.StandardPen
	end
	return HabitatConfig.Comfort.Wrong
end

function HabitatConfig.PenOfSlot(slotIndex: number): number
	return math.ceil(slotIndex / HabitatConfig.SlotsPerPen)
end

function HabitatConfig.SlotRange(pen: number): (number, number)
	local first = (pen - 1) * HabitatConfig.SlotsPerPen + 1
	return first, first + HabitatConfig.SlotsPerPen - 1
end

-- Centre (plot space) and size of a corral
function HabitatConfig.PenRect(pen: number): (Vector3, Vector2)
	return BaseConfig.CorralRect(pen)
end

-- Which corral a plot-space point is in (2-stud margin), or nil
function HabitatConfig.PenAt(localPoint: Vector3): number?
	return BaseConfig.CorralAt(localPoint, 2)
end

-- Ranch tier (1-5) in which a habitat is built
function HabitatConfig.PenStage(pen: number): number
	return BaseConfig.HabitatStage(pen)
end

-- Is habitat `pen` built on a ranch with this many habitats (it may still be locked)
function HabitatConfig.PenVisible(pen: number, habitats: number): boolean
	return HabitatConfig.PenStage(pen) <= BaseConfig.StageFor(habitats)
end

-- Number of open habitats and open slots per habitat on a plot
function HabitatConfig.PensForPlot(plot: Instance): number
	local n = plot:GetAttribute("Habitats")
	return math.clamp(if type(n) == "number" then n else 4, 1, HabitatConfig.PenCount)
end

function HabitatConfig.SizeForPlot(plot: Instance): number
	local n = plot:GetAttribute("HabitatSize")
	return math.clamp(if type(n) == "number" then n else 4, 1, HabitatConfig.SlotsPerPen)
end

-- Garden bed centre (plot space), 3 beds stacked in the garden plot
function HabitatConfig.GardenBed(index: number): Vector3
	local g = BaseConfig.Spots.Garden
	return Vector3.new(g.X, HabitatConfig.FloorY + 0.3, g.Z + (index - 2) * 4.2)
end

-- Old save layout: pen k of 16 slots becomes corrals 2k-1 and 2k
function HabitatConfig.MigratePens(old: { any }): { any }
	local pens = {}
	for k = 1, 4 do
		if old[k] ~= nil then
			pens[2 * k - 1] = old[k]
			pens[2 * k] = old[k]
		end
	end
	return pens
end

-- Old name (before habitats had a size): habitats needed for a blob count
function HabitatConfig.PensForCapacity(capacity: number): number
	return math.clamp(math.ceil(capacity / 4), 1, HabitatConfig.PenCount)
end

-- Care tuning (seconds and points out of 100)
HabitatConfig.Care = {
	TickSeconds = 5,
	EnergyDrainPerMinute = 10, -- awake: about 10 minutes from full to empty
	EnergyGainPerMinute = 50, -- asleep: about 2 minutes to refill
	SleepBelowEnergy = 15,
	WakeAtEnergy = 95,
	HappinessStepPerMinute = 20, -- how fast happiness drifts toward comfort
	FullnessDecay = true, -- Ranch Phase 4: blobs get hungry (online only)
	FullnessDecayPerMinute = 4,
	CareAffectsIncome = true, -- Ranch Phase 4: happy blobs earn full passive income
}

return HabitatConfig
