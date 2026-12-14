-- IndexConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > IndexConfig
-- Ranch Phase 7: Blob Encyclopaedia milestone rewards. Claim each one in the
-- 📖 Index once you have discovered that many species. Rewards are useful,
-- not just titles (the 12 discovery titles in DiscoveryConfig stay).
--   Cash         cash given once
--   IncomeBoost  permanent passive income bonus (adds up: 0.05 = +5%)
--   Food         this many random Food Stand foods
--   Hints        free recipe hints (spent before cash in the Fusion Lab)

local IndexConfig = {}

-- stylua: ignore
IndexConfig.Milestones = {
	{ Count = 10,   Cash = 1000, Food = 10 },
	{ Count = 25,   Cash = 5000, Hints = 1 },
	{ Count = 50,   Cash = 20000, IncomeBoost = 0.02 },
	{ Count = 100,  Cash = 75000, Food = 30, Hints = 2 },
	{ Count = 200,  Cash = 250000, IncomeBoost = 0.05 },
	{ Count = 400,  Cash = 1000000, Hints = 3 },
	{ Count = 700,  Cash = 4000000, IncomeBoost = 0.08 },
	{ Count = 1000, Cash = 15000000, Food = 60, Hints = 5 },
	{ Count = 1500, Cash = 60000000, IncomeBoost = 0.12 },
	{ Count = 2096, Cash = 250000000, IncomeBoost = 0.25 },
}

function IndexConfig.Get(count: any)
	for _, milestone in IndexConfig.Milestones do
		if milestone.Count == count then
			return milestone
		end
	end
	return nil
end

-- "💰 $1K  📈 +2%  🍎 10  💡 1" style text for the panel
function IndexConfig.Describe(milestone: any, money: (number) -> string): string
	local parts = {}
	if milestone.Cash then
		table.insert(parts, "💰 " .. money(milestone.Cash))
	end
	if milestone.IncomeBoost then
		table.insert(parts, string.format("📈 +%d%% income", math.floor(milestone.IncomeBoost * 100 + 0.5)))
	end
	if milestone.Food then
		table.insert(parts, "🍎 " .. milestone.Food .. " food")
	end
	if milestone.Hints then
		table.insert(parts, "💡 " .. milestone.Hints .. " free hint" .. (if milestone.Hints == 1 then "" else "s"))
	end
	return table.concat(parts, "   ")
end

return IndexConfig
