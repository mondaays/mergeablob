-- SpawnConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > SpawnConfig
-- Wild blobs appear around the island for players to collect.
-- Rarer levels have a smaller weight, so they spawn less often.
-- Weights don't need to add up to 100: a level's chance is its weight
-- divided by the total of all weights.

local SpawnConfig = {}

SpawnConfig.Enabled = true
SpawnConfig.MaxWildBlobs = 20 -- most wild blobs on the island at once
SpawnConfig.SpawnInterval = 2.5 -- seconds between spawn attempts
SpawnConfig.Lifetime = 90 -- seconds before an uncollected blob disappears
SpawnConfig.CollectDistance = 10 -- how close a player must be to collect
SpawnConfig.AnnounceFromLevel = 5 -- tell the whole server when a blob this rare appears

-- Spawn weight for each level (placeholder: balance after playtesting)
SpawnConfig.Weights = {
	[1] = 60, -- Basic       ~60%
	[2] = 22, -- Aqua        ~22%
	[3] = 9, -- Lemon        ~9%
	[4] = 4.5, -- Flame      ~4.5%
	[5] = 2.2, -- Toxic      ~2.2%
	[6] = 1.1, -- Frost      ~1.1%
	[7] = 0.6, -- Chocolate  ~0.6%
	[8] = 0.3, -- Rainbow    ~0.3%
	[9] = 0.15, -- Royal     ~1 in 670
	[10] = 0.07, -- Diamond  ~1 in 1,400
	[11] = 0.03, -- Galaxy   ~1 in 3,300
	[12] = 0.015, -- Celestial ~1 in 6,700
	[13] = 0.007, -- Void    ~1 in 14,000
	[14] = 0.003, -- Cosmic  ~1 in 33,000
	[15] = 0.001, -- God     ~1 in 100,000
}

local function totalWeight(): number
	local total = 0
	for _, weight in SpawnConfig.Weights do
		total += weight
	end
	return total
end

-- Chance of a level as a percentage (for the Blob Index and shop UI later)
function SpawnConfig.GetChance(level: number): number
	local weight = SpawnConfig.Weights[level] or 0
	local total = totalWeight()
	return if total > 0 then weight / total * 100 else 0
end

-- Picks a random level using the weights. Call on the server only.
function SpawnConfig.RollLevel(rng: Random?): number
	local random = rng or Random.new()
	local roll = random:NextNumber() * totalWeight()
	local running = 0
	for level = 1, #SpawnConfig.Weights do
		running += SpawnConfig.Weights[level] or 0
		if roll < running then
			return level
		end
	end
	return 1
end

return SpawnConfig
