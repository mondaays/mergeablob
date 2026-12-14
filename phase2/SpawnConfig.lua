-- SpawnConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > SpawnConfig
-- Wild blobs appear around the island for players to collect. Only
-- foundation species spawn in the wild; hybrids come from fusion.
-- How often each species appears depends on its rarity's SpawnWeight in
-- BlobConfig.Rarities (Common 100, Uncommon 35, Rare 10, Epic 3,
-- Legendary 0.8, Mythical 0.2, Divine 0.04).

local Shared = script.Parent
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))

local SpawnConfig = {}

SpawnConfig.Enabled = true
SpawnConfig.MaxWildBlobs = 20 -- most wild blobs on the island at once
SpawnConfig.SpawnInterval = 2.5 -- seconds between spawn attempts
SpawnConfig.Lifetime = 90 -- seconds before an uncollected blob disappears
SpawnConfig.CollectDistance = 10 -- how close a player must be to collect
SpawnConfig.AnnounceFromRarity = "Rare" -- tell the whole server when a blob this rare appears

-- true: only the 16 prototype species spawn (BlobConfig.PrototypeSpecies)
-- false: all 64 foundation species spawn
SpawnConfig.UsePrototypeSpecies = true

-- Optional per-species weight overrides, e.g. { dragon = 0.1 }
SpawnConfig.WeightOverrides = {}

-- The species that can spawn and their weights: { { Id = "cat", Weight = 100 }, ... }
function SpawnConfig.GetPool(): { { Id: string, Weight: number } }
	local allowed = nil
	if SpawnConfig.UsePrototypeSpecies then
		allowed = {}
		for _, id in BlobConfig.PrototypeSpecies do
			allowed[id] = true
		end
	end
	local pool = {}
	for _, species in BlobConfig.Foundations do
		if not allowed or allowed[species.Id] then
			local weight = SpawnConfig.WeightOverrides[species.Id] or BlobConfig.Rarities[species.Rarity].SpawnWeight
			if weight > 0 then
				table.insert(pool, { Id = species.Id, Weight = weight })
			end
		end
	end
	return pool
end

-- Chance (percent) that a wild spawn is this species
function SpawnConfig.GetChance(speciesId: string): number
	local total, mine = 0, 0
	for _, entry in SpawnConfig.GetPool() do
		total += entry.Weight
		if entry.Id == speciesId then
			mine = entry.Weight
		end
	end
	return if total > 0 then mine / total * 100 else 0
end

-- Picks a random species id using the weights. Call on the server only.
function SpawnConfig.RollSpecies(rng: Random?): string
	local random = rng or Random.new()
	local pool = SpawnConfig.GetPool()
	local total = 0
	for _, entry in pool do
		total += entry.Weight
	end
	local roll = random:NextNumber() * total
	local running = 0
	for _, entry in pool do
		running += entry.Weight
		if roll < running then
			return entry.Id
		end
	end
	return pool[1] and pool[1].Id or "basic"
end

return SpawnConfig
