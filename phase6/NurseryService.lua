-- NurseryService (ModuleScript)
-- Location: ServerScriptService > Server > Services > NurseryService
-- The Blob Nursery (see NurseryConfig). Players pay cash to breed a species
-- they currently have on their plot. It takes a while; then they claim the blob.
-- Timers are stored as absolute os.time() ready times, so they keep running
-- while the player is offline and survive saving (Serialize / InitPlayer).
-- Remotes: NurseryStart(speciesId), NurseryClaim(slotIndex), NurseryState().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local NurseryConfig = require(Shared:WaitForChild("NurseryConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))
local NumberFormat = require(Shared:WaitForChild("Modules"):WaitForChild("NumberFormat"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local NotifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent
local StartRemote = Remotes:WaitForChild("NurseryStart") :: RemoteFunction
local ClaimRemote = Remotes:WaitForChild("NurseryClaim") :: RemoteFunction
local StateRemote = Remotes:WaitForChild("NurseryState") :: RemoteFunction

local Services = script.Parent
local BlobService = require(Services:WaitForChild("BlobService"))
local BackpackService = require(Services:WaitForChild("BackpackService"))
local CurrencyService = require(Services:WaitForChild("CurrencyService"))

local NurseryService = {}

type Entry = { Species: string, ReadyAt: number }

local slotsByPlayer: { [Player]: { Entry } } = {} -- list of active breedings, in order
local lastRequest: { [Player]: number } = {}
local RATE_LIMIT = 0.25
local started = false

local RED = Color3.fromRGB(255, 120, 120)

local function notify(player: Player, text: string, color: Color3?)
	NotifyRemote:FireClient(player, text, color or RED)
end

local function limited(player: Player): boolean
	local now = os.clock()
	if now - (lastRequest[player] or 0) < RATE_LIMIT then
		return true
	end
	lastRequest[player] = now
	return false
end

local function getList(player: Player): { Entry }
	local list = slotsByPlayer[player]
	if not list then
		list = {}
		slotsByPlayer[player] = list
	end
	return list
end

-- Loads saved breedings: a list of { Species, ReadyAt }
function NurseryService.InitPlayer(player: Player, saved: any?)
	local list: { Entry } = {}
	if type(saved) == "table" then
		for _, item in saved do
			if #list >= NurseryConfig.Slots then
				break
			end
			if type(item) == "table" and type(item.Species) == "string" and RecipeBook.IsValid(item.Species) and type(item.ReadyAt) == "number" and item.ReadyAt == item.ReadyAt then
				table.insert(list, { Species = item.Species, ReadyAt = item.ReadyAt })
			end
		end
	end
	slotsByPlayer[player] = list
end

function NurseryService.Serialize(player: Player): { Entry }
	local out = {}
	for _, entry in getList(player) do
		table.insert(out, { Species = entry.Species, ReadyAt = entry.ReadyAt })
	end
	return out
end

function NurseryService.ClearPlayer(player: Player)
	slotsByPlayer[player] = nil
	lastRequest[player] = nil
end

local function stateFor(player: Player)
	local slots = {}
	for index, entry in getList(player) do
		table.insert(slots, { Index = index, Species = entry.Species, ReadyAt = entry.ReadyAt })
	end
	local discovered = {}
	local seen = {}
	for _, record in BlobService.GetBlobs(player) do
		local speciesId = record.Species
		local species = RecipeBook.GetSpecies(speciesId)
		if species and not seen[speciesId] then
			seen[speciesId] = true
			table.insert(discovered, {
				Id = speciesId,
				Cost = NurseryConfig.GetCost(speciesId),
				Time = NurseryConfig.GetTime(species.Rarity),
			})
		end
	end
	return { Ok = true, Now = os.time(), MaxSlots = NurseryConfig.Slots, Slots = slots, Discovered = discovered }
end

function NurseryService.Start(player: Player, speciesId: any): (boolean, string?)
	if type(speciesId) ~= "string" or #speciesId > 64 then
		return false, "Pick a species."
	end
	local species = RecipeBook.GetSpecies(speciesId)
	if not species then
		return false, "Unknown species."
	end
	local onPlot = false
	for _, record in BlobService.GetBlobs(player) do
		if record.Species == speciesId then
			onPlot = true
			break
		end
	end
	if not onPlot then
		return false, "You need that blob on your plot to breed it."
	end
	local list = getList(player)
	if #list >= NurseryConfig.Slots then
		return false, "All nursery slots are busy."
	end
	local cost = NurseryConfig.GetCost(speciesId)
	if not cost or not CurrencyService.TrySpend(player, cost) then
		return false, "Not enough cash (" .. NumberFormat.Money(cost or 0) .. ")."
	end
	table.insert(list, { Species = speciesId, ReadyAt = os.time() + NurseryConfig.GetTime(species.Rarity) })
	return true, nil
end

function NurseryService.Claim(player: Player, index: any): (boolean, string?)
	if type(index) ~= "number" or index ~= index or index % 1 ~= 0 then
		return false, "Bad slot."
	end
	local list = getList(player)
	local entry = list[index]
	if not entry then
		return false, "That slot is empty."
	end
	if os.time() < entry.ReadyAt then
		return false, "Not ready yet."
	end
	-- Plot first, then backpack. Only remove the entry once the blob is placed.
	local record = BlobService.SpawnBlob(player, entry.Species, "Normal")
	if not record then
		if not BackpackService.Add(player, entry.Species, "Normal") then
			return false, "Your plot and backpack are full!"
		end
		notify(player, "Plot full: your new blob went into your backpack. 🎒", Color3.fromRGB(180, 220, 255))
	else
		local species = RecipeBook.GetSpecies(entry.Species)
		notify(player, string.format("A new %s %s hatched! 🥚", species and species.Name or entry.Species, species and species.Emoji or ""), Color3.fromRGB(150, 255, 150))
	end
	table.remove(list, index)
	return true, nil
end

function NurseryService.Init()
	if started then
		return
	end
	started = true
	StartRemote.OnServerInvoke = function(player: Player, speciesId: any)
		if limited(player) then
			return { Ok = false, Reason = "Slow down!" }
		end
		local ok, reason = NurseryService.Start(player, speciesId)
		if not ok and reason then
			notify(player, reason)
		end
		return { Ok = ok, Reason = reason }
	end
	ClaimRemote.OnServerInvoke = function(player: Player, index: any)
		if limited(player) then
			return { Ok = false, Reason = "Slow down!" }
		end
		local ok, reason = NurseryService.Claim(player, index)
		if not ok and reason then
			notify(player, reason)
		end
		return { Ok = ok, Reason = reason }
	end
	StateRemote.OnServerInvoke = function(player: Player)
		return stateFor(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return NurseryService
