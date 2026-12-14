-- DiscoveryConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > DiscoveryConfig
-- Discovery titles. A discovery is the first time a player owns a species
-- (foundation or hybrid). Rewards for each title come in a later phase.

local DiscoveryConfig = {}

DiscoveryConfig.Titles = {
	{ Level = 1, Title = "Blob Beginner", Required = 0 },
	{ Level = 2, Title = "Blob Collector", Required = 10 },
	{ Level = 3, Title = "Blob Explorer", Required = 25 },
	{ Level = 4, Title = "Blob Breeder", Required = 50 },
	{ Level = 5, Title = "Blob Scientist", Required = 100 },
	{ Level = 6, Title = "Blob Alchemist", Required = 200 },
	{ Level = 7, Title = "Blob Expert", Required = 350 },
	{ Level = 8, Title = "Blob Master", Required = 500 },
	{ Level = 9, Title = "Blob Wizard", Required = 750 },
	{ Level = 10, Title = "Blob Legend", Required = 1000 },
	{ Level = 11, Title = "Blob Overlord", Required = 1500 },
	{ Level = 12, Title = "Blob God", Required = 2000 },
}

-- The highest title reached with this many discoveries
function DiscoveryConfig.GetTitle(discoveries: number): { Level: number, Title: string, Required: number }
	local best = DiscoveryConfig.Titles[1]
	for _, entry in DiscoveryConfig.Titles do
		if discoveries >= entry.Required then
			best = entry
		end
	end
	return best
end

return DiscoveryConfig
