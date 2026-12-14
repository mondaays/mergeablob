-- UpgradeConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > UpgradeConfig
-- Cash upgrades. Every upgrade starts at level 1 (Values[1], free).
-- Costs[n] is the price of going from level n to level n + 1, so an upgrade
-- has one more value than costs. All numbers are starting guesses: balance
-- them against real earnings after playtesting.

local EconomyConfig = require(script.Parent:WaitForChild("EconomyConfig"))

export type Upgrade = {
	Id: string,
	Name: string,
	Icon: string,
	Description: string,
	Unit: string, -- shown after values, e.g. " slots"
	Values: { number },
	Costs: { number },
}

local UpgradeConfig = {}

UpgradeConfig.List = {
	{
		Id = "PlotCapacity",
		Name = "Ranch Size",
		Icon = "🏡",
		Description = "Grow your ranch: Expanded 8, Advanced 12, Expert 15, Master Sanctuary 18 habitats",
		Unit = " habitats",
		Values = { 4, 8, 12, 15, 18 }, -- never above BaseConfig.MaxHabitats (18)
		Costs = EconomyConfig.RanchTierCosts,
	},
	{
		Id = "HabitatSize",
		Name = "Habitat Size",
		Icon = "🧱",
		Description = "Every habitat holds more blobs (up to 8)",
		Unit = " blobs each",
		Values = { 4, 5, 6, 7, 8 }, -- never above BaseConfig.SlotsPerHabitat (8)
		Costs = EconomyConfig.HabitatSizeCosts,
	},
	{
		Id = "Backpack",
		Name = "Blob Tank",
		Icon = "🌀",
		Description = "Your Blob Blaster's tank holds more blobs",
		Unit = " blobs",
		Values = { 3, 5, 8, 12, 16, 20 },
		Costs = { 500, 2500, 10000, 50000, 250000 },
	},
	{
		Id = "Luck",
		Name = "Mutation Luck",
		Icon = "🍀",
		Description = "Better mutation chances when fusing",
		Unit = "x",
		Values = { 1, 1.25, 1.5, 2, 3, 5 },
		Costs = { 1000, 10000, 100000, 1000000, 25000000 },
	},
	{
		Id = "WalkSpeed",
		Name = "Walk Speed",
		Icon = "👟",
		Description = "Explore the island faster",
		Unit = "",
		Values = { 16, 18, 20, 23, 26, 30 },
		Costs = { 300, 2000, 12000, 60000, 300000 },
	},
	{
		Id = "CollectRange",
		Name = "Blaster Range",
		Icon = "🧲",
		Description = "Suck up blobs from further away (Blaster reach is 2.5x this)",
		Unit = " studs",
		Values = { 10, 13, 16, 20, 25 },
		Costs = { 800, 6000, 40000, 200000 },
	},
} :: { Upgrade }

local byId: { [string]: Upgrade } = {}
for _, upgrade in UpgradeConfig.List do
	assert(#upgrade.Values == #upgrade.Costs + 1, "UpgradeConfig: " .. upgrade.Id .. " needs one more value than costs")
	byId[upgrade.Id] = upgrade
end

function UpgradeConfig.Get(id: string): Upgrade?
	return byId[id]
end

function UpgradeConfig.MaxLevel(id: string): number
	local upgrade = byId[id]
	return if upgrade then #upgrade.Values else 1
end

-- The upgrade's value at a level (level 1 if the level is out of range)
function UpgradeConfig.GetValue(id: string, level: number): number
	local upgrade = byId[id]
	assert(upgrade, "UpgradeConfig: unknown upgrade " .. tostring(id))
	return upgrade.Values[math.clamp(level, 1, #upgrade.Values)]
end

-- Cost to go from this level to the next, or nil at max level
function UpgradeConfig.GetCost(id: string, level: number): number?
	local upgrade = byId[id]
	return upgrade and upgrade.Costs[level]
end

return UpgradeConfig
