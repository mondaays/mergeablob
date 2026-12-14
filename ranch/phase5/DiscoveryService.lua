-- DiscoveryService (ModuleScript)
-- Location: ServerScriptService > Server > Services > DiscoveryService
-- Records which species (and which mutations of them) each player has
-- discovered, and gives discovery titles. Phase 5 saves this data and
-- Phase 6 shows it in the Blob Index.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local DiscoveryConfig = require(Shared:WaitForChild("DiscoveryConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))
local NotifyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

-- Ranch Phase 5: big discovery animation on the client (DiscoveryController)
-- for hybrids and for Epic or rarer wild species
local DiscoveryRemote = ReplicatedStorage.Remotes:FindFirstChild("Discovery") :: RemoteEvent?
if not DiscoveryRemote then
	local remote = Instance.new("RemoteEvent")
	remote.Name = "Discovery"
	remote.Parent = ReplicatedStorage.Remotes
	DiscoveryRemote = remote
end

local BlobService = require(script.Parent:WaitForChild("BlobService"))

local DiscoveryService = {}

type Discoveries = { Species: { [string]: { [string]: boolean } }, Count: number }

local byPlayer: { [Player]: Discoveries } = {}

local function getData(player: Player): Discoveries
	local data = byPlayer[player]
	if not data then
		data = { Species = {}, Count = 0 }
		byPlayer[player] = data
	end
	return data
end

local function updateAttributes(player: Player, data: Discoveries)
	local title = DiscoveryConfig.GetTitle(data.Count)
	player:SetAttribute("Discoveries", data.Count)
	player:SetAttribute("DiscoveryTitle", title.Title)
	player:SetAttribute("DiscoveryLevel", title.Level)
end

-- Records a species + mutation for a player. Returns true if the species is new.
function DiscoveryService.Record(player: Player, speciesId: string, mutation: string): boolean
	local species = RecipeBook.GetSpecies(speciesId)
	if not species then
		return false
	end
	local data = getData(player)
	local mutations = data.Species[speciesId]
	local isNewSpecies = mutations == nil
	if isNewSpecies then
		mutations = {}
		data.Species[speciesId] = mutations
		local oldTitle = DiscoveryConfig.GetTitle(data.Count)
		data.Count += 1
		local newTitle = DiscoveryConfig.GetTitle(data.Count)
		NotifyRemote:FireClient(
			player,
			string.format("NEW DISCOVERY! %s %s (%d/%d)", species.Name, species.Emoji, data.Count, RecipeBook.CountSpecies()),
			BlobConfig.Rarities[species.Rarity].Color
		)
		if species.Generation >= 2 or BlobConfig.GetRarityIndex(species.Rarity) >= 4 then
			(DiscoveryRemote :: RemoteEvent):FireClient(player, {
				Name = species.Name,
				Emoji = species.Emoji,
				Rarity = species.Rarity,
				Generation = species.Generation,
				Count = data.Count,
				Total = RecipeBook.CountSpecies(),
			})
		end
		if newTitle.Level > oldTitle.Level then
			NotifyRemote:FireClient(player, "New title: " .. newTitle.Title .. "!", Color3.fromRGB(255, 215, 80))
		end
	end
	(mutations :: any)[mutation] = true
	updateAttributes(player, data)
	return isNewSpecies
end

function DiscoveryService.HasDiscovered(player: Player, speciesId: string): boolean
	return getData(player).Species[speciesId] ~= nil
end

function DiscoveryService.GetCount(player: Player): number
	return getData(player).Count
end

-- Plain data for saving (Phase 5): { [speciesId] = { mutation names } }
function DiscoveryService.Serialize(player: Player): { [string]: { string } }
	local out = {}
	for speciesId, mutations in getData(player).Species do
		local list = {}
		for mutation in mutations do
			table.insert(list, mutation)
		end
		out[speciesId] = list
	end
	return out
end

-- saved (Phase 7) is what Serialize returned: { [speciesId] = { mutation names } }.
-- It is loaded silently: no notifications and no title messages.
function DiscoveryService.InitPlayer(player: Player, saved: { [string]: { string } }?)
	local data: Discoveries = { Species = {}, Count = 0 }
	if type(saved) == "table" then
		for speciesId, mutations in saved do
			if type(speciesId) == "string" and RecipeBook.GetSpecies(speciesId) then
				local set = {}
				if type(mutations) == "table" then
					for _, mutation in mutations do
						if type(mutation) == "string" then
							set[mutation] = true
						end
					end
				end
				data.Species[speciesId] = set
				data.Count += 1
			end
		end
	end
	byPlayer[player] = data
	updateAttributes(player, data)
end

function DiscoveryService.ClearPlayer(player: Player)
	byPlayer[player] = nil
end

-- Every blob a player gets counts towards their discoveries
BlobService.OnBlobAdded = function(player, record)
	DiscoveryService.Record(player, record.Species, record.Mutation)
end

return DiscoveryService
