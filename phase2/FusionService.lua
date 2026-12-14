-- FusionService (ModuleScript)
-- Location: ServerScriptService > Server > Services > FusionService
-- Fuses two blobs on a player's plot into a new species. The server checks
-- everything and rolls the mutation. Phase 3 connects this to the Fusion
-- Laboratory buttons; for now it can be called from other server scripts.
--
-- Rules (change them here):
--   * both blobs must belong to the player and be on different slots
--   * only two DIFFERENT foundation species can fuse (hybrids are final)
--   * the result appears on the first blob's slot; the second slot is freed

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))

local BlobService = require(script.Parent:WaitForChild("BlobService"))

local FusionService = {}

local rng = Random.new()
local busy: { [Player]: boolean } = {} -- stops two fusions running at once for one player

-- What fusing these two slots would make, without doing it.
-- Returns the result species id, or nil and a reason.
function FusionService.Preview(player: Player, slotA: number, slotB: number): (string?, string?)
	if type(slotA) ~= "number" or type(slotB) ~= "number" or slotA == slotB then
		return nil, "Pick two different blobs"
	end
	local a, b = BlobService.GetBlob(player, slotA), BlobService.GetBlob(player, slotB)
	if not (a and b) then
		return nil, "Blob not found"
	end
	if a.Species == b.Species then
		return nil, "A species can't fuse with itself"
	end
	if not (RecipeBook.IsFoundation(a.Species) and RecipeBook.IsFoundation(b.Species)) then
		return nil, "Hybrids can't be fused again"
	end
	local result = RecipeBook.GetResult(a.Species, b.Species)
	if not result then
		return nil, "These blobs don't fuse"
	end
	return result, nil
end

-- Fuses the blobs on two slots. Returns the new blob record, or nil and a reason.
function FusionService.Fuse(player: Player, slotA: number, slotB: number)
	if busy[player] then
		return nil, "Busy"
	end
	busy[player] = true

	local result, problem = FusionService.Preview(player, slotA, slotB)
	if not result then
		busy[player] = nil
		return nil, problem
	end

	BlobService.RemoveBlob(player, slotA)
	BlobService.RemoveBlob(player, slotB)
	local mutation = MutationConfig.Roll(rng)
	local record, spawnProblem = BlobService.SpawnBlob(player, result, mutation, slotA)

	busy[player] = nil
	return record, spawnProblem
end

return FusionService
