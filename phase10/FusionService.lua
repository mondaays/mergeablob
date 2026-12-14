-- FusionService (ModuleScript)
-- Location: ServerScriptService > Server > Services > FusionService
-- Fuses two blobs on a player's plot into a new species. The server checks
-- everything and rolls the mutation. The Fusion Lab panel on the client
-- calls it through Remotes > PreviewFusion and Remotes > Fuse.
--
-- Rules (change them here):
--   * both blobs must belong to the player and be on different slots
--   * only two DIFFERENT foundation species can fuse (hybrids are final)
--   * the result appears on the first blob's slot; the second slot is freed

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local EconomyConfig = require(Shared:WaitForChild("EconomyConfig"))
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local NotifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent
local PreviewRemote = Remotes:WaitForChild("PreviewFusion") :: RemoteFunction
local FuseRemote = Remotes:WaitForChild("Fuse") :: RemoteFunction

local BlobService = require(script.Parent:WaitForChild("BlobService"))
local DiscoveryService = require(script.Parent:WaitForChild("DiscoveryService"))
local WeatherService = require(script.Parent:WaitForChild("WeatherService"))

local FusionService = {}

local rng = Random.new()
local busy: { [Player]: boolean } = {} -- stops two fusions running at once for one player
local lastFuse: { [Player]: number } = {}

-- Slot numbers from the client must be whole numbers in range
local function isSlot(value: any): boolean
	return type(value) == "number" and value == value and value % 1 == 0 and value >= 1 and value <= 64
end

-- What fusing these two slots would make, without doing it.
-- Returns the result species id, or nil and a reason.
function FusionService.Preview(player: Player, slotA: number, slotB: number): (string?, string?)
	if not isSlot(slotA) or not isSlot(slotB) or slotA == slotB then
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
	local mutation = MutationConfig.Roll(rng, player:GetAttribute("Luck"), WeatherService.GetMutationMultipliers())
	local record, spawnProblem = BlobService.SpawnBlob(player, result, mutation, slotA)

	busy[player] = nil
	return record, spawnProblem
end

-- Connects the Fusion Lab remotes. Call once from GameServer.
function FusionService.Init()
	-- What the client sees before fusing. Undiscovered results stay a mystery.
	PreviewRemote.OnServerInvoke = function(player: Player, slotA: any, slotB: any)
		local result, problem = FusionService.Preview(player, slotA, slotB)
		if not result then
			return { Ok = false, Reason = problem }
		end
		local species = RecipeBook.GetSpecies(result) :: RecipeBook.Species
		local known = DiscoveryService.HasDiscovered(player, result)
		return {
			Ok = true,
			Known = known,
			Name = if known then species.Name else "??? New species",
			Emoji = if known then species.Emoji else "❓",
			Rarity = species.Rarity,
			Income = species.Income,
		}
	end

	FuseRemote.OnServerInvoke = function(player: Player, slotA: any, slotB: any)
		local now = os.clock()
		if lastFuse[player] and now - lastFuse[player] < EconomyConfig.RequestCooldown then
			return { Ok = false, Reason = "Slow down!" }
		end
		lastFuse[player] = now

		local record, problem = FusionService.Fuse(player, slotA, slotB)
		if not record then
			return { Ok = false, Reason = problem }
		end
		local species = RecipeBook.GetSpecies(record.Species) :: RecipeBook.Species
		local color = BlobConfig.Rarities[species.Rarity].Color
		if record.Mutation ~= MutationConfig.Default then
			local mutation = MutationConfig.Get(record.Mutation)
			NotifyRemote:FireClient(player, string.format("✨ %s MUTATION! %s %s", string.upper(record.Mutation), species.Name, species.Emoji), mutation and mutation.Color or color)
		else
			NotifyRemote:FireClient(player, "Fused a " .. species.Name .. "! " .. species.Emoji, color)
		end
		return { Ok = true, Slot = record.SlotIndex, Species = record.Species, Name = species.Name, Mutation = record.Mutation }
	end

	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
		lastFuse[player] = nil
	end)
end

return FusionService
