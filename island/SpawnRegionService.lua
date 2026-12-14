-- SpawnRegionService (ModuleScript)
-- Location: ServerScriptService > Server > Services > SpawnRegionService
-- Special places where wild blobs like to appear (built in Edit mode by
-- SpawnRegionBuilder into Workspace > Map > SpawnRegions):
--   * Nest:   picked for 35% of a biome's spawns; Rare and rarer blobs are
--             twice as likely there.
--   * Hidden: picked for 8% of spawns; Epic and rarer blobs are four times
--             as likely, Common ones half as likely.
-- Weather still applies on top (WeatherService.GetSpawnMultiplier).
-- WildBlobService asks Pick(biomeId) before each spawn and, when it gets a
-- region, rolls the species with Weight(region) and spawns near its centre.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))

local SpawnRegionService = {}

export type Region = { Kind: string, Biome: string, Position: Vector3, Radius: number, Name: string }

local CHANCE = { Nest = 0.35, Hidden = 0.08 }

-- Rarity multipliers by kind (rarity index: 1 Common, 2 Uncommon, 3 Rare, 4 Epic, ...)
local function boost(kind: string, rarityIndex: number): number
	if kind == "Nest" then
		return if rarityIndex >= 3 then 2 else 1
	elseif kind == "Hidden" then
		if rarityIndex >= 4 then
			return 4
		elseif rarityIndex <= 1 then
			return 0.5
		end
	end
	return 1
end

local regions: { [string]: { Nest: { Region }, Hidden: { Region } } } = {}
local rng = Random.new()

function SpawnRegionService.Init()
	table.clear(regions)
	local root = workspace:WaitForChild("Map"):FindFirstChild("SpawnRegions")
	if not root then
		warn("[Merge a Blob] Workspace > Map > SpawnRegions is missing. Run SpawnRegionBuilder.")
		return
	end
	local count = 0
	for _, folder in root:GetChildren() do
		for _, m in folder:GetChildren() do
			local centre = m:FindFirstChild("Centre")
			if centre and centre:IsA("BasePart") then
				local kind = centre:GetAttribute("Kind")
				local biome = centre:GetAttribute("Biome")
				local radius = centre:GetAttribute("Radius")
				if (kind == "Nest" or kind == "Hidden") and type(biome) == "string" then
					regions[biome] = regions[biome] or { Nest = {}, Hidden = {} }
					table.insert(regions[biome][kind], {
						Kind = kind,
						Biome = biome,
						Position = centre.Position,
						Radius = if type(radius) == "number" then radius else 15,
						Name = m.Name,
					})
					count += 1
				end
			end
		end
	end
	print(string.format("[Merge a Blob] %d spawn regions (nests and hidden spots).", count))
end

-- A region for the next spawn in this biome, or nil for an ordinary spot
function SpawnRegionService.Pick(biomeId: string): Region?
	local set = regions[biomeId]
	if not set then
		return nil
	end
	local roll = rng:NextNumber()
	if roll < CHANCE.Hidden and #set.Hidden > 0 then
		return set.Hidden[rng:NextInteger(1, #set.Hidden)]
	elseif roll < CHANCE.Hidden + CHANCE.Nest and #set.Nest > 0 then
		return set.Nest[rng:NextInteger(1, #set.Nest)]
	end
	return nil
end

-- Species weight for SpawnConfig.RollSpecies, on top of another weight
function SpawnRegionService.Weight(region: Region, base: ((string) -> number)?): (string) -> number
	return function(speciesId: string): number
		local w = if base then base(speciesId) else 1
		local data = RecipeBook.GetSpecies(speciesId)
		if data then
			w *= boost(region.Kind, BlobConfig.GetRarityIndex(data.Rarity))
		end
		return w
	end
end

-- A random point (X/Z) inside the region
function SpawnRegionService.RandomPoint(region: Region): Vector2
	local a = rng:NextNumber(0, math.pi * 2)
	local r = math.sqrt(rng:NextNumber()) * region.Radius
	return Vector2.new(region.Position.X + math.cos(a) * r, region.Position.Z + math.sin(a) * r)
end

function SpawnRegionService.GetAll(): { [string]: { Nest: { Region }, Hidden: { Region } } }
	return regions
end

return SpawnRegionService
