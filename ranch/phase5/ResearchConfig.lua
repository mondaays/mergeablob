-- ResearchConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > ResearchConfig
-- Ranch Phase 5: Fusion Lab research and recipe hints.
-- Research is bought once with cash and is saved. Ids must never change
-- once players may own them.

local ResearchConfig = {}

-- Shown in this order in the Fusion Lab's 🔬 Research list
-- stylua: ignore
ResearchConfig.Nodes = {
	{ Id = "recipe_scanner", Name = "Recipe Scanner", Emoji = "📡", Cost = 10000,
		Description = "Recipe hints cost half as much." },
	{ Id = "gem_fusion", Name = "Gem Fusion", Emoji = "💎", Cost = 25000,
		Description = "Fuse a blob with gems instead of a second blob." },
	{ Id = "fusion_reactor", Name = "Efficient Reactor", Emoji = "⚛️", Cost = 150000,
		Description = "All fusions cost 25% less cash." },
	{ Id = "primordial_lab", Name = "Primordial Lab", Emoji = "🧬", Cost = 5000000, Requires = "gem_fusion",
		Description = "Unlocks Generation 6 (Primordial) fusions." },
}

-- Gems of the second species needed for a Gem Fusion, by that species' rarity
ResearchConfig.GemsNeeded = {
	Common = 10,
	Uncommon = 15,
	Rare = 25,
	Epic = 40,
	Legendary = 60,
	Mythical = 90,
	Divine = 140,
}

-- Cash price of a recipe hint, by the generation of the blob you ask about
ResearchConfig.HintCost = {
	[1] = 500,
	[2] = 2500,
	[3] = 10000,
	[4] = 40000,
	[5] = 150000,
	[6] = 500000,
}
ResearchConfig.ScannerHintDiscount = 0.5
ResearchConfig.ReactorDiscount = 0.25
ResearchConfig.MaxHints = 40 -- saved hints kept per player (oldest dropped)

local byId = {}
for index, node in ResearchConfig.Nodes do
	node.Order = index
	byId[node.Id] = node
end

function ResearchConfig.Get(id: any)
	return if type(id) == "string" then byId[id] else nil
end

function ResearchConfig.GetGemsNeeded(rarity: string): number
	return ResearchConfig.GemsNeeded[rarity] or 200
end

function ResearchConfig.GetHintCost(generation: number, hasScanner: boolean): number
	local cost = ResearchConfig.HintCost[generation] or 500000
	if hasScanner then
		cost = math.floor(cost * ResearchConfig.ScannerHintDiscount)
	end
	return cost
end

return ResearchConfig
