-- FusionService (ModuleScript)
-- Location: ServerScriptService > Server > Services > FusionService
-- Fuses two blobs on a player's plot into a new species. The server checks
-- everything, takes the fusion cost and rolls the mutation. The Fusion Lab
-- panel on the client calls it through Remotes > PreviewFusion and Fuse.
-- Also: locking blobs (Remotes > ToggleLock) so they can't be fused by
-- accident, and a saved history of recent fusions (Remotes > FusionHistory).
--
-- Rules (change them here or in FusionConfig):
--   * both blobs must belong to the player, be on different slots and be unlocked
--   * two different foundation species always fuse (generation 2)
--   * hybrids only fuse through the curated recipes in FusionConfig (generations 3 to 5)
--   * a valid fusion always succeeds; it costs FusionConfig.CostByRarity[result rarity]
--   * the result appears on the first blob's slot; the second slot is freed
--   * mutations carry over: the result keeps the best mutation of its two
--     parents, and the mutation roll can upgrade it but never downgrade it
-- Ranch Phase 5:
--   * Gem Fusion (needs the Gem Fusion research): one blob + gems of another
--     species give the same result as fusing the two blobs (same RecipeBook
--     table). The gems are used up instead of the second blob.
--   * Generation 6 (Primordial) needs the Primordial Lab research
--   * the Efficient Reactor research makes every fusion 25% cheaper
--   Remotes > GemFusion: { Action = "Options", Slot } / { Action = "Fuse", Slot, Gem }

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local EconomyConfig = require(Shared:WaitForChild("EconomyConfig"))
local FusionConfig = require(Shared:WaitForChild("FusionConfig"))
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))
local Modules = Shared:WaitForChild("Modules")
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))
local NumberFormat = require(Modules:WaitForChild("NumberFormat"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local NotifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent
local PreviewRemote = Remotes:WaitForChild("PreviewFusion") :: RemoteFunction
local FuseRemote = Remotes:WaitForChild("Fuse") :: RemoteFunction
local LockRemote = Remotes:WaitForChild("ToggleLock") :: RemoteFunction
local HistoryRemote = Remotes:WaitForChild("FusionHistory") :: RemoteFunction

local BlobService = require(script.Parent:WaitForChild("BlobService"))
local DiscoveryService = require(script.Parent:WaitForChild("DiscoveryService"))
local CurrencyService = require(script.Parent:WaitForChild("CurrencyService"))
local WeatherService = require(script.Parent:WaitForChild("WeatherService"))
local ResearchService = require(script.Parent:WaitForChild("ResearchService"))
local GemService = require(script.Parent:WaitForChild("GemService"))
local ResearchConfig = require(Shared:WaitForChild("ResearchConfig"))
local MasteryService = require(script.Parent:WaitForChild("MasteryService"))

local GemFusionRemote = Remotes:FindFirstChild("GemFusion") :: RemoteFunction?
if not GemFusionRemote then
	local remote = Instance.new("RemoteFunction")
	remote.Name = "GemFusion"
	remote.Parent = Remotes
	GemFusionRemote = remote
end

local FusionService = {}

type HistoryEntry = { A: string, B: string, Result: string, Mutation: string, Time: number, Gem: boolean? }

local rng = Random.new()
local busy: { [Player]: boolean } = {} -- stops two fusions running at once for one player
local lastFuse: { [Player]: number } = {}
local lastLock: { [Player]: number } = {}
local histories: { [Player]: { HistoryEntry } } = {}
local lastGem: { [Player]: number } = {}

-- Cash cost of making this species for this player (research discounts)
function FusionService.GetCost(player: Player, species: RecipeBook.Species): number
	local cost = FusionConfig.GetCost(species.Rarity, species.Generation)
	if ResearchService.Has(player, "fusion_reactor") then
		cost = math.floor(cost * (1 - ResearchConfig.ReactorDiscount))
	end
	return cost
end

-- nil if the player may make this species, else the reason they can't
local function gateProblem(player: Player, species: RecipeBook.Species): string?
	if species.Generation >= 6 and not ResearchService.Has(player, "primordial_lab") then
		return "🧬 Research the Primordial Lab to make Generation 6 blobs"
	end
	return nil
end

-- Slot numbers from the client must be whole numbers in range
local function isSlot(value: any): boolean
	return type(value) == "number" and value == value and value % 1 == 0 and value >= 1 and value <= 64
end

-- What fusing these two slots would make, without doing it.
-- Returns the result species id and the cost, or nil and a reason.
function FusionService.Preview(player: Player, slotA: number, slotB: number): (string?, any)
	if not isSlot(slotA) or not isSlot(slotB) or slotA == slotB then
		return nil, "Pick two different blobs"
	end
	local a, b = BlobService.GetBlob(player, slotA), BlobService.GetBlob(player, slotB)
	if not (a and b) then
		return nil, "Blob not found"
	end
	if (a :: any).Locked or (b :: any).Locked then
		return nil, "🔒 Unlock that blob first"
	end
	if a.Species == b.Species then
		return nil, "A species can't fuse with itself"
	end
	local result = RecipeBook.GetResult(a.Species, b.Species)
	if not result then
		if RecipeBook.IsFoundation(a.Species) and RecipeBook.IsFoundation(b.Species) then
			return nil, "These blobs don't fuse"
		end
		return nil, "No recipe for these two... yet! Try other combinations"
	end
	local species = RecipeBook.GetSpecies(result) :: RecipeBook.Species
	local problem = gateProblem(player, species)
	if problem then
		return nil, problem
	end
	return result, FusionService.GetCost(player, species)
end

-- The most valuable of the given mutations (by income multiplier)
local function bestMutation(...: string?): string
	local best, bestMultiplier = MutationConfig.Default, 0
	for _, name in { ... } do
		if MutationConfig.IsValid(name) then
			local multiplier = MutationConfig.GetMultiplier(name)
			if multiplier > bestMultiplier then
				best, bestMultiplier = name :: string, multiplier
			end
		end
	end
	return best
end

local function addHistory(player: Player, entry: HistoryEntry)
	local list = histories[player]
	if not list then
		list = {}
		histories[player] = list
	end
	table.insert(list, 1, entry)
	while #list > FusionConfig.HistorySize do
		table.remove(list)
	end
end

-- Fuses the blobs on two slots. Returns the new blob record, or nil and a reason.
function FusionService.Fuse(player: Player, slotA: number, slotB: number)
	if busy[player] then
		return nil, "Busy"
	end
	busy[player] = true

	local result, costOrProblem = FusionService.Preview(player, slotA, slotB)
	if not result then
		busy[player] = nil
		return nil, costOrProblem
	end
	local cost = costOrProblem :: number
	if cost > 0 and not CurrencyService.TrySpend(player, cost) then
		busy[player] = nil
		return nil, "Not enough cash! This fusion costs " .. NumberFormat.Money(cost) .. "."
	end

	local a = BlobService.RemoveBlob(player, slotA)
	local b = BlobService.RemoveBlob(player, slotB)
	local rolled = MutationConfig.Roll(rng, player:GetAttribute("Luck"), WeatherService.GetMutationMultipliers())
	local inherited = bestMutation(a and a.Mutation, b and b.Mutation)
	local mutation = bestMutation(rolled, inherited)
	local record, spawnProblem = BlobService.SpawnBlob(player, result, mutation, slotA)
	if record then
		-- true when the mutation came from a parent rather than a new roll
		local rec: any = record
		rec.Inherited = mutation ~= MutationConfig.Default and mutation == inherited and MutationConfig.GetMultiplier(rolled) < MutationConfig.GetMultiplier(inherited)
	end
	if record and a and b then
		addHistory(player, { A = a.Species, B = b.Species, Result = result, Mutation = record.Mutation, Time = os.time() })
		MasteryService.Legacy(player, record, (a.XP or 0) + (b.XP or 0)) -- Ranch Phase 6
	end

	busy[player] = nil
	return record, spawnProblem
end

-- Gem Fusion preview: what the blob on a slot makes with gems of gemSpecies.
-- Returns result id, cash cost, gems needed; or nil and a reason.
function FusionService.PreviewGem(player: Player, slot: number, gemSpecies: any): (string?, any, number?)
	if not ResearchService.Has(player, "gem_fusion") then
		return nil, "💎 Research Gem Fusion in the Fusion Lab first"
	end
	if not isSlot(slot) or not RecipeBook.IsValid(gemSpecies) then
		return nil, "Pick a blob and a gem"
	end
	local a = BlobService.GetBlob(player, slot)
	if not a then
		return nil, "Blob not found"
	end
	if (a :: any).Locked then
		return nil, "🔒 Unlock that blob first"
	end
	if a.Species == gemSpecies then
		return nil, "A species can't fuse with itself"
	end
	local result = RecipeBook.GetResult(a.Species, gemSpecies)
	if not result then
		return nil, "These don't fuse"
	end
	local species = RecipeBook.GetSpecies(result) :: RecipeBook.Species
	local problem = gateProblem(player, species)
	if problem then
		return nil, problem
	end
	local gemData = RecipeBook.GetSpecies(gemSpecies) :: RecipeBook.Species
	return result, FusionService.GetCost(player, species), ResearchConfig.GetGemsNeeded(gemData.Rarity)
end

-- Fuses the blob on a slot with gems. Returns the new blob record, or nil and a reason.
function FusionService.GemFuse(player: Player, slot: number, gemSpecies: string)
	if busy[player] then
		return nil, "Busy"
	end
	busy[player] = true
	local result, costOrProblem, gemsNeeded = FusionService.PreviewGem(player, slot, gemSpecies)
	if not result then
		busy[player] = nil
		return nil, costOrProblem
	end
	local cost = costOrProblem :: number
	local need = gemsNeeded :: number
	if GemService.GetCount(player, gemSpecies) < need then
		busy[player] = nil
		local gemData = RecipeBook.GetSpecies(gemSpecies)
		return nil, string.format("You need %d %s gems (you have %d)", need, gemData and gemData.Name or gemSpecies, GemService.GetCount(player, gemSpecies))
	end
	if cost > 0 and not CurrencyService.TrySpend(player, cost) then
		busy[player] = nil
		return nil, "Not enough cash! This fusion costs " .. NumberFormat.Money(cost) .. "."
	end
	if not GemService.Spend(player, gemSpecies, need) then
		CurrencyService.Add(player, cost) -- refund; shouldn't happen
		busy[player] = nil
		return nil, "Not enough gems"
	end

	local a = BlobService.RemoveBlob(player, slot)
	local rolled = MutationConfig.Roll(rng, player:GetAttribute("Luck"), WeatherService.GetMutationMultipliers())
	local inherited = bestMutation(a and a.Mutation)
	local mutation = bestMutation(rolled, inherited)
	local record, spawnProblem = BlobService.SpawnBlob(player, result, mutation, slot)
	if record then
		local rec: any = record
		rec.Inherited = mutation ~= MutationConfig.Default and mutation == inherited and MutationConfig.GetMultiplier(rolled) < MutationConfig.GetMultiplier(inherited)
		if a then
			addHistory(player, { A = a.Species, B = gemSpecies, Result = result, Mutation = record.Mutation, Time = os.time(), Gem = true })
			MasteryService.Legacy(player, record, a.XP or 0)
		end
	end
	busy[player] = nil
	return record, spawnProblem
end

-- Every gem kind in the bag that fuses with the blob on a slot, for the panel
function FusionService.GemOptions(player: Player, slot: any)
	if not ResearchService.Has(player, "gem_fusion") then
		return { Ok = false, Reason = "💎 Research Gem Fusion in the Fusion Lab first (🔬)" }
	end
	if not isSlot(slot) then
		return { Ok = false, Reason = "Pick a blob first" }
	end
	local a = BlobService.GetBlob(player, slot)
	if not a then
		return { Ok = false, Reason = "Blob not found" }
	end
	local options = {}
	for gemSpecies, count in GemService.GetBag(player) do
		local result, cost, need = FusionService.PreviewGem(player, slot, gemSpecies)
		if result then
			local gemData = RecipeBook.GetSpecies(gemSpecies) :: RecipeBook.Species
			local species = RecipeBook.GetSpecies(result) :: RecipeBook.Species
			local known = DiscoveryService.HasDiscovered(player, result)
			table.insert(options, {
				Gem = gemSpecies,
				GemName = gemData.Emoji .. " " .. gemData.Name,
				Have = count,
				Need = need,
				Cost = cost,
				Result = if known then species.Emoji .. " " .. species.Name else "❓ ??? NEW SPECIES",
				Known = known,
				Rarity = species.Rarity,
				Generation = species.Generation,
			})
		end
	end
	table.sort(options, function(x, y)
		local xr, yr = (x.Have >= x.Need), (y.Have >= y.Need)
		if xr ~= yr then
			return xr
		end
		if x.Known ~= y.Known then
			return not x.Known -- new species first
		end
		return x.GemName < y.GemName
	end)
	while #options > 30 do
		table.remove(options)
	end
	return { Ok = true, Options = options }
end

-- Saved history (Phase 7 DataService): list of { A, B, Result, Mutation, Time }
function FusionService.InitPlayer(player: Player, saved: any?)
	local list: { HistoryEntry } = {}
	if type(saved) == "table" then
		for _, item in saved do
			if #list >= FusionConfig.HistorySize then
				break
			end
			if type(item) == "table" and RecipeBook.IsValid(item.A) and RecipeBook.IsValid(item.B) and RecipeBook.IsValid(item.Result) then
				table.insert(list, {
					A = item.A,
					B = item.B,
					Result = item.Result,
					Mutation = if MutationConfig.IsValid(item.Mutation) then item.Mutation else MutationConfig.Default,
					Time = if type(item.Time) == "number" then item.Time else 0,
					Gem = if item.Gem == true then true else nil,
				})
			end
		end
	end
	histories[player] = list
end

function FusionService.Serialize(player: Player): { HistoryEntry }
	local out = {}
	for _, entry in histories[player] or {} do
		table.insert(out, table.clone(entry))
	end
	return out
end

function FusionService.ClearPlayer(player: Player)
	histories[player] = nil
	busy[player] = nil
	lastFuse[player] = nil
	lastLock[player] = nil
end

-- Connects the Fusion Lab remotes. Call once from GameServer.
function FusionService.Init()
	-- What the client sees before fusing. Undiscovered results stay a mystery.
	PreviewRemote.OnServerInvoke = function(player: Player, slotA: any, slotB: any)
		local result, costOrProblem = FusionService.Preview(player, slotA, slotB)
		if not result then
			return { Ok = false, Reason = costOrProblem }
		end
		local species = RecipeBook.GetSpecies(result) :: RecipeBook.Species
		local known = DiscoveryService.HasDiscovered(player, result)
		return {
			Ok = true,
			Known = known,
			Name = if known then species.Name else "??? NEW SPECIES",
			Emoji = if known then species.Emoji else "❓",
			Rarity = species.Rarity,
			Income = species.Income,
			Generation = species.Generation,
			Cost = costOrProblem,
			Id = if known then result else nil, -- unknown results stay hidden
		}
	end

	local function announce(player: Player, record: any)
		local species = RecipeBook.GetSpecies(record.Species) :: RecipeBook.Species
		local color = BlobConfig.Rarities[species.Rarity].Color
		local inherited = (record :: any).Inherited
		if inherited then
			local mutation = MutationConfig.Get(record.Mutation)
			NotifyRemote:FireClient(player, string.format("Fused a %s %s %s! It kept its %s mutation ✨", record.Mutation, species.Name, species.Emoji, record.Mutation), mutation and mutation.Color or color)
		elseif record.Mutation ~= MutationConfig.Default then
			local mutation = MutationConfig.Get(record.Mutation)
			NotifyRemote:FireClient(player, string.format("✨ %s MUTATION! %s %s", string.upper(record.Mutation), species.Name, species.Emoji), mutation and mutation.Color or color)
		else
			NotifyRemote:FireClient(player, "Fused a " .. species.Name .. "! " .. species.Emoji, color)
		end
		if species.Generation >= 3 then
			NotifyRemote:FireAllClients(string.format("🧬 %s created a Generation %d %s %s!", player.DisplayName, species.Generation, species.Name, species.Emoji), color)
		end
		return { Ok = true, Slot = record.SlotIndex, Species = record.Species, Name = species.Name, Mutation = record.Mutation }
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
		return announce(player, record)
	end

	(GemFusionRemote :: RemoteFunction).OnServerInvoke = function(player: Player, request: any)
		if type(request) ~= "table" then
			return { Ok = false }
		end
		if request.Action == "Options" then
			return FusionService.GemOptions(player, request.Slot)
		elseif request.Action == "Fuse" then
			local now = os.clock()
			if lastGem[player] and now - lastGem[player] < EconomyConfig.RequestCooldown then
				return { Ok = false, Reason = "Slow down!" }
			end
			lastGem[player] = now
			local record, problem = FusionService.GemFuse(player, request.Slot, request.Gem)
			if not record then
				return { Ok = false, Reason = problem }
			end
			return announce(player, record)
		end
		return { Ok = false }
	end

	-- Lock or unlock a blob so it can't be fused by accident
	LockRemote.OnServerInvoke = function(player: Player, slot: any)
		local now = os.clock()
		if lastLock[player] and now - lastLock[player] < 0.2 then
			return { Ok = false, Reason = "Slow down!" }
		end
		lastLock[player] = now
		if not isSlot(slot) then
			return { Ok = false, Reason = "Bad slot" }
		end
		local record = BlobService.GetBlob(player, slot)
		if not record then
			return { Ok = false, Reason = "Blob not found" }
		end
		local locked = not (record :: any).Locked
		BlobService.SetLocked(player, slot, locked)
		return { Ok = true, Locked = locked }
	end

	HistoryRemote.OnServerInvoke = function(player: Player)
		return FusionService.Serialize(player)
	end

	Players.PlayerRemoving:Connect(function(player)
		lastGem[player] = nil
		busy[player] = nil
		lastFuse[player] = nil
		lastLock[player] = nil
	end)
end

return FusionService
