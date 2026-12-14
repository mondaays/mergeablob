-- RecipeTests (ModuleScript)
-- Location: ServerScriptService > Server > Tests > RecipeTests
-- Automated checks for the recipe database. Run from the Command Bar:
--   require(game.ServerScriptService.Server.Tests.RecipeTests).Run()
-- GameServer also runs them when you press Play in Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))
local SpawnConfig = require(Shared:WaitForChild("SpawnConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))

local RecipeTests = {}

function RecipeTests.Run(): (boolean, { string })
	local failures = {}
	local function check(ok: boolean, message: string)
		if not ok then
			table.insert(failures, message)
		end
	end

	local foundations = RecipeBook.GetFoundations()
	local n = #foundations
	local expectedRecipes = n * (n - 1) / 2

	-- Counts
	check(n == #BlobConfig.Foundations, "Foundation count mismatch")
	check(RecipeBook.CountRecipes() == expectedRecipes, string.format("Expected %d recipes, got %d", expectedRecipes, RecipeBook.CountRecipes()))
	local perCategory = {}
	for _, species in foundations do
		perCategory[species.Category] = (perCategory[species.Category] or 0) + 1
	end
	for _, category in BlobConfig.Categories do
		check(perCategory[category] ~= nil, "Category has no species: " .. category)
	end

	-- Unique ids and names, valid rarities
	local ids, names = {}, {}
	local function register(species)
		check(not ids[species.Id], "Duplicate id: " .. species.Id)
		check(not names[species.Name], "Duplicate name: " .. species.Name)
		ids[species.Id] = true
		names[species.Name] = true
		check(BlobConfig.Rarities[species.Rarity] ~= nil, "Bad rarity on " .. species.Id)
		check(type(species.Income) == "number" and species.Income > 0, "Bad income on " .. species.Id)
	end
	for _, species in foundations do
		register(species)
	end
	for _, species in RecipeBook.GetHybrids() do
		register(species)
		check(species.Parents ~= nil and #species.Parents == 2, "Hybrid without two parents: " .. species.Id)
	end

	-- Every pair has a valid result, order does not matter, self-fusion is refused
	local reachable = 0
	for i = 1, n do
		local a = foundations[i].Id
		check(RecipeBook.GetResult(a, a) == nil, "Self-fusion allowed for " .. a)
		for j = i + 1, n do
			local b = foundations[j].Id
			local ab, ba = RecipeBook.GetResult(a, b), RecipeBook.GetResult(b, a)
			check(ab ~= nil and RecipeBook.IsValid(ab), "No valid result for " .. a .. " + " .. b)
			check(ab == ba, "Order changes result for " .. a .. " + " .. b)
			if ab then
				reachable += 1
			end
		end
	end
	check(reachable == expectedRecipes, "Some recipes are unreachable")

	-- Hybrids cannot be fused again
	local someHybrid = RecipeBook.GetHybrids()[1]
	if someHybrid then
		check(RecipeBook.GetResult(someHybrid.Id, foundations[1].Id) == nil, "Hybrid fusion should be refused")
	end

	-- Prototype species exist and can spawn
	for _, id in BlobConfig.PrototypeSpecies do
		check(RecipeBook.IsFoundation(id), "Prototype species missing: " .. id)
	end
	check(#SpawnConfig.GetPool() > 0, "Wild spawn pool is empty")

	-- Mutation chances add to 100
	local total = 0
	for _, mutation in MutationConfig.List do
		total += mutation.Chance
	end
	check(math.abs(total - 100) < 0.001, "Mutation chances add up to " .. total)

	local passed = #failures == 0
	if passed then
		print(string.format("[RecipeTests] PASSED: %d foundation species, %d recipes, %d hybrids, %d species in total.", n, RecipeBook.CountRecipes(), #RecipeBook.GetHybrids(), RecipeBook.CountSpecies()))
	else
		for _, message in failures do
			warn("[RecipeTests] FAIL:", message)
		end
		warn(string.format("[RecipeTests] %d check(s) failed.", #failures))
	end
	return passed, failures
end

return RecipeTests
