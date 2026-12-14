-- EconomyConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > EconomyConfig
-- All money and progression numbers live here so they are easy to balance.
-- Values marked "placeholder" are starting guesses: tune them after playtesting.

local EconomyConfig = {}

-- Players and plots
EconomyConfig.MaxPlayers = 8 -- also set Max Players to 8 on Creator Hub before launch
EconomyConfig.PlotCount = 8

-- New player
EconomyConfig.StartingCash = 100
EconomyConfig.StartingBlobs = {} -- start with no blobs: catch wild ones (see SpawnConfig)

-- Buying blobs
EconomyConfig.BlobPrice = 50
EconomyConfig.BuyBlobGivesRandomSpecies = true -- Buy Blob gives a random wild-pool species (Phase 3)

-- Plot slots
EconomyConfig.StartingSlots = 16
EconomyConfig.SlotsPerExpansion = 16
EconomyConfig.MaxSlots = 64
EconomyConfig.SlotColumns = 8 -- slots per row on the plot (8 x 8 = 64)

-- Cost to unlock each capacity tier (placeholder)
EconomyConfig.ExpansionCosts = {
	[32] = 2500,
	[48] = 75000,
	[64] = 2500000,
}

-- Income
EconomyConfig.IncomeTickSeconds = 1

-- Offline earnings
EconomyConfig.OfflineEarningsCapHours = 4
EconomyConfig.OfflineEarningsRate = 0.5 -- placeholder: 50% of normal income while away

-- Rebirths (placeholder)
EconomyConfig.RebirthBaseCost = 1000000
EconomyConfig.RebirthCostMultiplier = 3 -- each rebirth costs 3x the previous
EconomyConfig.RebirthIncomeBonus = 0.5 -- +50% income per rebirth

-- Anti-spam: minimum seconds between requests of the same kind from one player
EconomyConfig.RequestCooldown = 0.15

-- Number of slots for a given number of purchased expansions (0 to 3).
function EconomyConfig.GetCapacity(expansions: number): number
	return math.clamp(
		EconomyConfig.StartingSlots + expansions * EconomyConfig.SlotsPerExpansion,
		EconomyConfig.StartingSlots,
		EconomyConfig.MaxSlots
	)
end

-- Cost of the next rebirth for a player with this many rebirths.
function EconomyConfig.GetRebirthCost(rebirths: number): number
	return EconomyConfig.RebirthBaseCost * EconomyConfig.RebirthCostMultiplier ^ rebirths
end

-- Permanent income multiplier for a player with this many rebirths.
function EconomyConfig.GetRebirthMultiplier(rebirths: number): number
	return 1 + rebirths * EconomyConfig.RebirthIncomeBonus
end

return EconomyConfig
