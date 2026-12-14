-- GemConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > GemConfig
-- Ranch Phase 4: Blob Gems. A fed blob makes gems; gems sell for cash.
-- Economy target (the brief): about 70% of earnings from gems, 15% from
-- passive income, 15% from exploration, quests and discoveries.
-- A blob that is fed every time it is hungry earns GemFactor times its
-- passive income from gems (4.67 x passive = 70 / 15), so a looked-after
-- ranch lands on the 70/15 split.

local Shared = script.Parent
local SpeciesConfig = require(Shared:WaitForChild("SpeciesConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))

local GemConfig = {}

GemConfig.GemFactor = 70 / 15
GemConfig.HappyBonus = { Above = 80, Multiplier = 1.25 } -- very happy blobs make more
GemConfig.SadPenalty = { Below = 40, Multiplier = 0.75 }
GemConfig.MaxPile = 500 -- gems a pen holds before you collect them

-- Cash value of one gem from this species
function GemConfig.ValueOf(speciesId: string): number
	local species = RecipeBook.GetSpecies(speciesId)
	local traits = SpeciesConfig.Get(speciesId)
	if not (species and traits) then
		return 0
	end
	return math.max(1, math.floor(species.Income * traits.FeedCooldown * GemConfig.GemFactor + 0.5))
end

-- How many gems one meal makes (whole number, at least 1)
function GemConfig.GemsPerMeal(mutationMultiplier: number, favourite: boolean, happiness: number): number
	local amount = mutationMultiplier
	if favourite then
		amount *= 2
	end
	if happiness >= GemConfig.HappyBonus.Above then
		amount *= GemConfig.HappyBonus.Multiplier
	elseif happiness < GemConfig.SadPenalty.Below then
		amount *= GemConfig.SadPenalty.Multiplier
	end
	return math.max(1, math.floor(amount + 0.5))
end

return GemConfig
