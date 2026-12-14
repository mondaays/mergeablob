-- WorkshopConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > WorkshopConfig
-- Ranch Phase 9: the 🔨 Workshop. Craft ranch machines (automation) and
-- gear (equipment) from cash plus the biome resources you forage
-- (EcosystemConfig.Resources) and win from Titans, chests and crystals.
--   Machines have 3 levels; each level is crafted in turn.
--   Gear is crafted once and is always on.
-- All numbers are starting guesses: balance after playtesting.

export type Cost = { Cash: number, Resources: { [string]: number } }

local WorkshopConfig = {}

WorkshopConfig.Machines = {
	{
		Id = "auto_feeder",
		Name = "Auto Feeder",
		Emoji = "🥣",
		Description = "Feeds hungry blobs in every pen from your food bag",
		Stat = "Interval", -- seconds between feeding rounds
		Values = { 45, 20, 8 },
		Unit = "s",
		Costs = {
			{ Cash = 5000, Resources = { lucky_clover = 4, sun_pollen = 2 } },
			{ Cash = 60000, Resources = { jungle_vine = 4, pearl = 4 } },
			{ Cash = 750000, Resources = { magma_shard = 5, frost_crystal = 5 } },
		},
	},
	{
		Id = "gem_collector",
		Name = "Gem Collector",
		Emoji = "🧺",
		Description = "Moves gems from every pen basket into your gem bag",
		Stat = "Interval",
		Values = { 60, 30, 10 },
		Unit = "s",
		Costs = {
			{ Cash = 8000, Resources = { lucky_clover = 3, sun_pollen = 3 } },
			{ Cash = 90000, Resources = { pearl = 5, jungle_vine = 3 } },
			{ Cash = 1000000, Resources = { frost_crystal = 5, sugar_gem = 4 } },
		},
	},
	{
		Id = "gem_silo",
		Name = "Gem Silo",
		Emoji = "🏺",
		Description = "Each pen basket holds more gems before it is full",
		Stat = "PileCap",
		Values = { 1000, 2500, 6000 },
		Unit = " gems",
		Costs = {
			{ Cash = 4000, Resources = { lucky_clover = 3 } },
			{ Cash = 40000, Resources = { sun_pollen = 4, jungle_vine = 2 } },
			{ Cash = 400000, Resources = { magma_shard = 4, pearl = 4 } },
		},
	},
	{
		Id = "auto_seller",
		Name = "Auto Seller",
		Emoji = "🏪",
		Description = "Sells your gem bag for you (can be switched off to keep gems for Gem Fusion)",
		Stat = "Interval",
		Values = { 120, 60, 30 },
		Unit = "s",
		SellRate = { 0.8, 0.9, 1 }, -- share of the gems' value paid
		Costs = {
			{ Cash = 15000, Resources = { sun_pollen = 4, lucky_clover = 4 } },
			{ Cash = 150000, Resources = { pearl = 5, magma_shard = 3 } },
			{ Cash = 2000000, Resources = { sugar_gem = 5, stardust_core = 3 } },
		},
	},
}

WorkshopConfig.Gear = {
	{
		Id = "forager_gloves",
		Name = "Forager Gloves",
		Emoji = "🧤",
		Description = "+2 food every time you forage a wild plant",
		Cost = { Cash = 3000, Resources = { lucky_clover = 3, sun_pollen = 1 } },
	},
	{
		Id = "jet_boots",
		Name = "Jet Boots",
		Emoji = "👢",
		Description = "+4 walk speed",
		Bonus = { WalkSpeed = 4 },
		Cost = { Cash = 12000, Resources = { sun_pollen = 3, jungle_vine = 3 } },
	},
	{
		Id = "vac_nozzle",
		Name = "Vac Nozzle",
		Emoji = "🌪️",
		Description = "+5 Blaster range",
		Bonus = { CollectRange = 5 },
		Cost = { Cash = 25000, Resources = { jungle_vine = 3, pearl = 3 } },
	},
	{
		Id = "big_tank",
		Name = "Big Tank",
		Emoji = "🛢️",
		Description = "+4 blobs in your Blaster tank",
		Bonus = { Backpack = 4 },
		Cost = { Cash = 60000, Resources = { pearl = 4, magma_shard = 3 } },
	},
	{
		Id = "lucky_charm",
		Name = "Lucky Charm",
		Emoji = "🧿",
		Description = "+0.5x mutation luck when fusing",
		Bonus = { Luck = 0.5 },
		Cost = { Cash = 250000, Resources = { lucky_clover = 10, frost_crystal = 4 } },
	},
	{
		Id = "gem_polisher",
		Name = "Gem Polisher",
		Emoji = "✨",
		Description = "Gems sell for 15% more",
		SellBonus = 0.15,
		Cost = { Cash = 1500000, Resources = { sugar_gem = 5, stardust_core = 5 } },
	},
}

local machineById, gearById = {}, {}
for _, m in WorkshopConfig.Machines do
	assert(#m.Values == #m.Costs, "WorkshopConfig: " .. m.Id .. " needs one value per level")
	machineById[m.Id] = m
end
for _, g in WorkshopConfig.Gear do
	gearById[g.Id] = g
end

WorkshopConfig.MaxLevel = 3
WorkshopConfig.ForageBonus = 2

function WorkshopConfig.GetMachine(id: any)
	return if type(id) == "string" then machineById[id] else nil
end

function WorkshopConfig.GetGear(id: any)
	return if type(id) == "string" then gearById[id] else nil
end

-- A machine's stat at a level (nil when not built)
function WorkshopConfig.Value(id: string, level: number): number?
	local m = machineById[id]
	return if m and level >= 1 then m.Values[math.min(level, #m.Values)] else nil
end

return WorkshopConfig
