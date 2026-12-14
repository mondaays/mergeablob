-- HabitatConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > HabitatConfig
-- Ranch pens and habitats. A plot's 64 slots form 4 pens of 16 (two rows of
-- the 8-column grid each). Capacity upgrades unlock pens. Each pen has one
-- habitat; blobs whose home habitat matches are the most comfortable.

local HabitatConfig = {}

HabitatConfig.PenCount = 4
HabitatConfig.SlotsPerPen = 16

-- Pen rectangles in the plot's own space (plot pivot): centre X/Z and size.
-- Slots sit at x = -31.5..31.5 and z = -30..33 (9 studs apart).
HabitatConfig.PenWidth = 72
HabitatConfig.PenDepth = 18
HabitatConfig.FirstPenZ = -25.5
HabitatConfig.FloorY = 2.0 -- just above the island terrain (which covers the plot base)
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

-- Centre (plot space) and size of a pen
function HabitatConfig.PenRect(pen: number): (Vector3, Vector2)
	local z = HabitatConfig.FirstPenZ + (pen - 1) * HabitatConfig.PenDepth
	return Vector3.new(0, HabitatConfig.FloorY, z), Vector2.new(HabitatConfig.PenWidth, HabitatConfig.PenDepth)
end

-- Number of unlocked pens for a plot capacity (16, 32, 48 or 64)
function HabitatConfig.PensForCapacity(capacity: number): number
	return math.clamp(math.ceil(capacity / HabitatConfig.SlotsPerPen), 1, HabitatConfig.PenCount)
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
