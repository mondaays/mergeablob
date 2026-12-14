-- NurseryConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > NurseryConfig
-- Settings for the Blob Nursery: how long each rarity takes to breed, what
-- it costs, and how many nursery slots a player has. Edit freely.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))

local NurseryConfig = {}

-- How many blobs can breed at once
NurseryConfig.Slots = 2

-- Seconds to breed one blob, per rarity (design section 4.6)
NurseryConfig.Times = {
	Common = 15,
	Uncommon = 30,
	Rare = 60,
	Epic = 180,
	Legendary = 300,
	Mythical = 900,
	Divine = 1800,
	Secret = 3600,
}

-- Cost = this many seconds of the species' income (minimum NurseryConfig.MinCost)
NurseryConfig.CostSeconds = 60
NurseryConfig.MinCost = 25

-- Used when a rarity is missing from BlobConfig (e.g. Secret before it is added)
NurseryConfig.FallbackIncome = {
	Secret = 5000,
}

-- Ranch Phase 6: breeding also costs food of the species' diet
NurseryConfig.FoodCost = {
	Common = 2,
	Uncommon = 3,
	Rare = 5,
	Epic = 8,
	Legendary = 12,
	Mythical = 18,
	Divine = 25,
}

-- Mutation duplication limits: a baby copies its parent's mutation only
-- with this chance, and only mutations up to MaxInheritMultiplier (Rainbow).
-- Rarer mutations are never copied: find or fuse them instead.
NurseryConfig.InheritChance = 0.3
NurseryConfig.MaxInheritMultiplier = 8

function NurseryConfig.GetFoodCost(rarity: string): number
	return NurseryConfig.FoodCost[rarity] or 30
end

function NurseryConfig.GetTime(rarity: string): number
	return NurseryConfig.Times[rarity] or 60
end

-- Cost in cash to breed the species. Returns nil for an unknown species.
function NurseryConfig.GetCost(speciesId: string): number?
	local species = RecipeBook.GetSpecies(speciesId)
	if not species then
		return nil
	end
	local income = species.Income
	if type(income) ~= "number" then
		local rarity = BlobConfig.Rarities[species.Rarity]
		income = (rarity and rarity.Income) or NurseryConfig.FallbackIncome[species.Rarity] or 1
	end
	return math.max(NurseryConfig.MinCost, math.floor(income * NurseryConfig.CostSeconds))
end

-- Breeding time in seconds for a species. Returns nil for an unknown species.
function NurseryConfig.GetSpeciesTime(speciesId: string): number?
	local species = RecipeBook.GetSpecies(speciesId)
	return if species then NurseryConfig.GetTime(species.Rarity) else nil
end

return NurseryConfig
