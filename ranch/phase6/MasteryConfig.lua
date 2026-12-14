-- MasteryConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > MasteryConfig
-- Ranch Phase 6: blob mastery. Every meal gives the blob XP; levels go from
-- 1 to 50. Higher levels make more gems per meal and a little more passive
-- income, and show a badge next to the blob's name. Mastery never changes
-- species, rarity, generation or mutation.

local MasteryConfig = {}

MasteryConfig.MaxLevel = 50
MasteryConfig.MealXP = 10 -- XP per meal
MasteryConfig.FavouriteXPMultiplier = 2 -- favourite food gives double XP

-- XP needed to go from level L to L + 1
function MasteryConfig.XPForLevel(level: number): number
	return math.floor(10 * level ^ 1.35)
end

-- Bonuses per level above 1
MasteryConfig.GemBonusPerLevel = 0.02 -- Lv 50 = x1.98 gems per meal
MasteryConfig.IncomeBonusPerLevel = 0.01 -- Lv 50 = x1.49 passive income

-- Badge shown before the level number, from this level up
-- stylua: ignore
MasteryConfig.Badges = {
	{ Level = 50, Badge = "👑" },
	{ Level = 25, Badge = "💫" },
	{ Level = 10, Badge = "🌟" },
	{ Level = 2, Badge = "⭐" },
}

-- Fusion "legacy": the new blob gets this share of both parents' XP,
-- but never more than LegacyMaxLevel
MasteryConfig.LegacyShare = 0.25
MasteryConfig.LegacyMaxLevel = 10

-- Total XP needed to reach each level (cumulative), built once
local totals = { [1] = 0 }
for level = 2, MasteryConfig.MaxLevel do
	totals[level] = totals[level - 1] + MasteryConfig.XPForLevel(level - 1)
end

function MasteryConfig.TotalXPFor(level: number): number
	return totals[math.clamp(math.floor(level), 1, MasteryConfig.MaxLevel)]
end

function MasteryConfig.LevelFromXP(xp: number): number
	local level = 1
	for l = 2, MasteryConfig.MaxLevel do
		if xp >= totals[l] then
			level = l
		else
			break
		end
	end
	return level
end

local function clampLevel(level: any): number
	return if type(level) == "number" then math.clamp(level, 1, MasteryConfig.MaxLevel) else 1
end

function MasteryConfig.GemMultiplier(level: any): number
	return 1 + MasteryConfig.GemBonusPerLevel * (clampLevel(level) - 1)
end

function MasteryConfig.IncomeMultiplier(level: any): number
	return 1 + MasteryConfig.IncomeBonusPerLevel * (clampLevel(level) - 1)
end

-- "" for level 1, else e.g. "🌟12"
function MasteryConfig.Tag(level: any): string
	local l = clampLevel(level)
	for _, badge in MasteryConfig.Badges do
		if l >= badge.Level then
			return badge.Badge .. l
		end
	end
	return ""
end

return MasteryConfig
