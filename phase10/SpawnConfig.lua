-- SpawnConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > SpawnConfig
-- Wild blob spawning. Every biome (see BiomeConfig) spawns its own species.
-- Each spawn first rolls a rarity using RarityChances, then picks one of the
-- biome's species of that rarity at random. If a biome has no species of
-- a rarity, that chance goes to the nearest MORE COMMON rarity it has (or
-- the nearest rarer one if there is none). Rarities rarer than anything in
-- the biome are left out. So rare blobs keep their real chance everywhere.

local Shared = script.Parent
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local BiomeConfig = require(Shared:WaitForChild("BiomeConfig"))

local SpawnConfig = {}

SpawnConfig.Enabled = true
SpawnConfig.SpawnInterval = 1 -- seconds between spawns (one biome per spawn)
SpawnConfig.Lifetime = 90 -- seconds before an uncollected blob disappears
SpawnConfig.RareLifetime = 120 -- Legendary and rarer last longer
SpawnConfig.CollectDistance = 10 -- how close a player must be to collect (Collect Range upgrade raises it)
SpawnConfig.AnnounceFromRarity = "Legendary" -- tell the whole server when a blob this rare appears
-- After catching a Legendary or rarer wild blob, a player must wait this
-- long before catching another one, so one player can't take every rare spawn
SpawnConfig.RareCooldown = 60

-- Percent chance of each rarity for a wild spawn
SpawnConfig.RarityChances = {
	Common = 50,
	Uncommon = 25,
	Rare = 15,
	Epic = 7,
	Legendary = 2,
	Mythical = 0.8,
	Divine = 0.19,
	Secret = 0.01,
}

-- Most common first. Secret is for special species added in later updates.
SpawnConfig.RarityOrder = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythical", "Divine", "Secret" }

local function speciesByRarity(biomeId: string): { [string]: { string } }
	local biome = BiomeConfig.Get(biomeId)
	local groups = {}
	if not biome then
		return groups
	end
	for _, speciesId in biome.Species do
		for _, f in BlobConfig.Foundations do
			if f.Id == speciesId then
				groups[f.Rarity] = groups[f.Rarity] or {}
				table.insert(groups[f.Rarity], speciesId)
				break
			end
		end
	end
	return groups
end

-- { { Id = speciesId, Chance = percent } } for one biome
function SpawnConfig.GetBiomeTable(biomeId: string): { { Id: string, Chance: number } }
	local groups = speciesByRarity(biomeId)
	local order = SpawnConfig.RarityOrder
	-- Move each rarity's chance to a rarity this biome actually has
	local chanceOf: { [string]: number } = {}
	local total = 0
	local rarest = 0
	for index, rarity in order do
		if groups[rarity] then
			rarest = index
		end
	end
	for index, rarity in order do
		if index > rarest then
			break
		end
		local chance = SpawnConfig.RarityChances[rarity] or 0
		local target = nil
		for i = index, 1, -1 do
			if groups[order[i]] then
				target = order[i]
				break
			end
		end
		if not target then
			for i = index + 1, #order do
				if groups[order[i]] then
					target = order[i]
					break
				end
			end
		end
		if target and chance > 0 then
			chanceOf[target] = (chanceOf[target] or 0) + chance
			total += chance
		end
	end
	local result = {}
	if total <= 0 then
		return result
	end
	for rarity, list in groups do
		local share = (chanceOf[rarity] or 0) / total * 100 / #list
		for _, speciesId in list do
			table.insert(result, { Id = speciesId, Chance = share })
		end
	end
	table.sort(result, function(a, b)
		return a.Chance > b.Chance
	end)
	return result
end

-- Picks a random species for a biome. Call on the server only.
-- weightFn (optional, e.g. WeatherService.GetSpawnMultiplier) multiplies each
-- species' chance; the chances are then renormalised. Without it nothing changes.
function SpawnConfig.RollSpecies(rng: Random?, biomeId: string?, weightFn: ((string) -> number)?): string?
	local random = rng or Random.new()
	local entries = SpawnConfig.GetBiomeTable(biomeId or BiomeConfig.Start)
	local chances = {}
	local total = 0
	for index, entry in entries do
		local chance = entry.Chance
		if weightFn then
			local weight = weightFn(entry.Id)
			chance *= if type(weight) == "number" and weight == weight and weight >= 0 then weight else 1
		end
		chances[index] = chance
		total += chance
	end
	if total <= 0 then
		return entries[1] and entries[1].Id
	end
	-- Without weightFn total is ~100, so this is the same roll as before
	local roll = random:NextNumber() * (if weightFn then total else 100)
	local running = 0
	for index, entry in entries do
		running += chances[index]
		if roll < running then
			return entry.Id
		end
	end
	return entries[1] and entries[1].Id
end

-- Every species that can spawn anywhere, with its chance in its own biome
function SpawnConfig.GetPool(): { { Id: string, Weight: number } }
	local pool = {}
	for _, biome in BiomeConfig.List do
		for _, entry in SpawnConfig.GetBiomeTable(biome.Id) do
			table.insert(pool, { Id = entry.Id, Weight = entry.Chance })
		end
	end
	return pool
end

-- Chance (percent) that a spawn in the species' own biome is this species
function SpawnConfig.GetChance(speciesId: string): number
	local biomeId = BiomeConfig.GetBiomeOf(speciesId)
	if not biomeId then
		return 0
	end
	for _, entry in SpawnConfig.GetBiomeTable(biomeId) do
		if entry.Id == speciesId then
			return entry.Chance
		end
	end
	return 0
end

return SpawnConfig
