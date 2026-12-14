-- ExplorationConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > ExplorationConfig
-- Ranch Phase 8: Titan Blobs, treasure chests, shrines and weather crystals.
--   Titans    one giant blob per biome. Feed it its favourite food until it
--             wakes up: big reward once, plus a permanent gem bonus.
--   Chests    hidden in every biome's secret spots; each opens once per player.
--   Shrines   one per biome; praying gives a short gem blessing, then the
--             shrine rests for you for a while.
--   Weather   each weather event drops a Weather Crystal somewhere on the
--             island; everyone can grab it once while the event lasts.

local ExplorationConfig = {}

-- Biome tier (1 = Meadows ... 8 = Cosmic): scales food needed and rewards
ExplorationConfig.Tiers = { Meadows = 1, Fruit = 2, Jungle = 3, Coral = 4, Volcanic = 5, Frozen = 6, Candy = 7, Cosmic = 8 }

-- Titans: which species each biome's Titan is
-- stylua: ignore
ExplorationConfig.Titans = {
	Meadows = "bear", Fruit = "pineapple", Jungle = "tiger", Coral = "octopus",
	Volcanic = "dragon", Frozen = "crystal", Candy = "candy", Cosmic = "galaxy",
}
ExplorationConfig.TitanFoodPerTier = 20 -- favourite foods needed = this x tier
ExplorationConfig.TitanFeedStep = 5 -- foods per "Feed Titan" press
ExplorationConfig.TitanGemBonus = 0.03 -- each awakened Titan: +3% gems from every meal
ExplorationConfig.TitanCash = { 2000, 10000, 40000, 150000, 500000, 2000000, 8000000, 30000000 }
ExplorationConfig.TitanResources = 5
ExplorationConfig.TitanScale = 5 -- size compared with a normal blob

-- Chests
ExplorationConfig.ChestCash = { 500, 2000, 8000, 30000, 100000, 400000, 1500000, 6000000 }
ExplorationConfig.ChestFood = 5
ExplorationConfig.ChestResources = { 1, 2 } -- min, max

-- Shrines
ExplorationConfig.BlessingSeconds = 600 -- 10 minutes
ExplorationConfig.BlessingGemMultiplier = 1.5
ExplorationConfig.ShrineCooldown = 3600 -- 1 hour per shrine per player

-- Weather crystals
ExplorationConfig.CrystalResources = 3
ExplorationConfig.CrystalHints = 1

function ExplorationConfig.TierOf(biomeId: string): number
	return ExplorationConfig.Tiers[biomeId] or 1
end

function ExplorationConfig.TitanFoodNeeded(biomeId: string): number
	return ExplorationConfig.TitanFoodPerTier * ExplorationConfig.TierOf(biomeId)
end

-- Gem multiplier from Titans and blessings, read from player attributes
-- (TitanBonus, BlessingUntil) so FeedingService needs no extra requires
function ExplorationConfig.GemMultiplier(player: Player): number
	local multiplier = 1
	local bonus = player:GetAttribute("TitanBonus")
	if type(bonus) == "number" then
		multiplier *= 1 + bonus
	end
	local untilTime = player:GetAttribute("BlessingUntil")
	if type(untilTime) == "number" and os.time() < untilTime then
		multiplier *= ExplorationConfig.BlessingGemMultiplier
	end
	return multiplier
end

return ExplorationConfig
