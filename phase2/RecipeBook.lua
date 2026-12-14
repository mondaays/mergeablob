-- RecipeBook (ModuleScript)
-- Location: ReplicatedStorage > Shared > Modules > RecipeBook
-- Builds the full species list (64 foundation species + one result for every
-- pair of different foundation species = 2,016 recipes) from BlobConfig and
-- RecipeConfig. Everything is generated from data, so nothing here needs
-- editing to add or rename species.
--
-- Species ids: foundations use their own id ("cat"); hybrids use both parent
-- ids in BlobConfig order joined by "+" ("lemon+cat"), so A + B and B + A
-- always give the same id.

local Shared = script.Parent.Parent
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local RecipeConfig = require(Shared:WaitForChild("RecipeConfig"))

export type Species = {
	Id: string,
	Name: string,
	Emoji: string,
	Category: string, -- foundation category, or "Hybrid"
	Rarity: string,
	Income: number,
	Color: Color3, -- main body colour
	Secondary: Color3, -- second colour (the other parent, for hybrids)
	IsHybrid: boolean,
	Parents: { string }?, -- the two foundation ids, for hybrids
	Handcrafted: boolean,
}

local RecipeBook = {}

local speciesById: { [string]: Species } = {}
local order: { [string]: number } = {} -- foundation id -> position in BlobConfig
local recipes: { [string]: string } = {} -- pair key -> result species id
local foundations: { Species } = {}
local hybrids: { Species } = {}
local recipeCount = 0

-- Order-independent key for two foundation ids
function RecipeBook.PairKey(a: string, b: string): string
	if (order[a] or 0) > (order[b] or 0) then
		a, b = b, a
	end
	return a .. "+" .. b
end

local function bumpRarity(rarity: string, steps: number): string
	local index = math.clamp(BlobConfig.GetRarityIndex(rarity) + steps, 1, #BlobConfig.RarityOrder)
	return BlobConfig.RarityOrder[index]
end

local function build()
	for index, f in BlobConfig.Foundations do
		assert(not speciesById[f.Id], "RecipeBook: duplicate foundation id " .. f.Id)
		order[f.Id] = index
		local species: Species = {
			Id = f.Id,
			Name = f.Name .. " Blob",
			Emoji = f.Emoji,
			Category = f.Category,
			Rarity = f.Rarity,
			Income = BlobConfig.Rarities[f.Rarity].Income,
			Color = f.Color,
			Secondary = f.Secondary,
			IsHybrid = false,
			Parents = nil,
			Handcrafted = false,
		}
		speciesById[f.Id] = species
		table.insert(foundations, species)
	end

	local handcrafted = {}
	for _, recipe in RecipeConfig.Recipes do
		assert(order[recipe.A] and order[recipe.B], "RecipeConfig: unknown species in " .. tostring(recipe.A) .. " + " .. tostring(recipe.B))
		assert(recipe.A ~= recipe.B, "RecipeConfig: a species cannot fuse with itself (" .. recipe.A .. ")")
		handcrafted[RecipeBook.PairKey(recipe.A, recipe.B)] = recipe
	end

	local list = BlobConfig.Foundations
	for i = 1, #list do
		for j = i + 1, #list do
			local a, b = list[i], list[j]
			local key = RecipeBook.PairKey(a.Id, b.Id)
			local special = handcrafted[key]
			recipeCount += 1

			if special and special.Result then
				assert(speciesById[special.Result], "RecipeConfig: unknown Result " .. special.Result)
				recipes[key] = special.Result
				continue
			end

			-- Which parent is the noun ("Cat") and which the adjective ("Lemon")
			local noun, adjective = b, a
			local pa, pb = BlobConfig.NounPriority[a.Category] or 9, BlobConfig.NounPriority[b.Category] or 9
			if pa < pb then
				noun, adjective = a, b
			end

			local parentA, parentB = speciesById[a.Id], speciesById[b.Id]
			local topRarity = if BlobConfig.GetRarityIndex(a.Rarity) >= BlobConfig.GetRarityIndex(b.Rarity) then a.Rarity else b.Rarity
			local rarity = (special and special.Rarity) or bumpRarity(topRarity, 1)
			local income = (special and special.Income)
				or math.floor((parentA.Income + parentB.Income) * BlobConfig.HybridIncomeMultiplier)

			local species: Species = {
				Id = key,
				Name = (special and special.Name) or (adjective.Adjective .. " " .. noun.Name .. " Blob"),
				Emoji = (special and special.Emoji) or (noun.Emoji .. adjective.Emoji),
				Category = "Hybrid",
				Rarity = rarity,
				Income = income,
				Color = noun.Color,
				Secondary = adjective.Color,
				IsHybrid = true,
				Parents = { a.Id, b.Id },
				Handcrafted = special ~= nil,
			}
			speciesById[key] = species
			recipes[key] = key
			table.insert(hybrids, species)
		end
	end
end

build()

-- Species data for an id (foundation or hybrid), or nil
function RecipeBook.GetSpecies(id: string): Species?
	return speciesById[id]
end

function RecipeBook.IsValid(id: any): boolean
	return type(id) == "string" and speciesById[id] ~= nil
end

function RecipeBook.IsFoundation(id: string): boolean
	return order[id] ~= nil
end

-- Result species id of fusing a and b, or nil if they cannot fuse.
-- Only two DIFFERENT foundation species can fuse.
function RecipeBook.GetResult(a: string, b: string): string?
	if a == b or not order[a] or not order[b] then
		return nil
	end
	return recipes[RecipeBook.PairKey(a, b)]
end

function RecipeBook.GetFoundations(): { Species }
	return foundations
end

function RecipeBook.GetHybrids(): { Species }
	return hybrids
end

-- Number of fusion recipes (pairs of different foundation species)
function RecipeBook.CountRecipes(): number
	return recipeCount
end

-- Every species that exists (foundations + hybrids), for the Blob Index
function RecipeBook.CountSpecies(): number
	return #foundations + #hybrids
end

return RecipeBook
