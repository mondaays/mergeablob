-- IndexService (ModuleScript)
-- Location: ServerScriptService > Server > Services > IndexService
-- Ranch Phase 7: the Blob Encyclopaedia. Sends the client what the player
-- has discovered (with mutation counts) and handles milestone rewards
-- (IndexConfig). Claimed milestones are saved; the permanent income bonus
-- they give is the player attribute IndexBoost (IncomeService reads it).
-- Remotes > IndexAction (RemoteFunction):
--   { Action = "GetState" } -> { Ok, Count, Total, Discovered, Milestones, Resources }
--   { Action = "Claim", Count = 50 }

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local IndexConfig = require(Shared:WaitForChild("IndexConfig"))
local FoodConfig = require(Shared:WaitForChild("FoodConfig"))
local Modules = Shared:WaitForChild("Modules")
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))
local NumberFormat = require(Modules:WaitForChild("NumberFormat"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local NotifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent

local Services = script.Parent
local DiscoveryService = require(Services:WaitForChild("DiscoveryService"))
local CurrencyService = require(Services:WaitForChild("CurrencyService"))
local FeedingService = require(Services:WaitForChild("FeedingService"))
local ResearchService = require(Services:WaitForChild("ResearchService"))
local EcosystemService = require(Services:WaitForChild("EcosystemService"))

local IndexService = {}

type State = { Claimed: { [number]: boolean }, Announced: number }

local states: { [Player]: State } = {}
local connections: { [Player]: RBXScriptConnection } = {}
local lastAction: { [Player]: number } = {}
local rng = Random.new()
local GOLD = Color3.fromRGB(255, 220, 110)

local function notify(player: Player, text: string, color: Color3?)
	NotifyRemote:FireClient(player, text, color)
end

local function readyCount(player: Player, state: State): number
	local count = DiscoveryService.GetCount(player)
	local n = 0
	for _, milestone in IndexConfig.Milestones do
		if count >= milestone.Count and not state.Claimed[milestone.Count] then
			n += 1
		end
	end
	return n
end

local function sync(player: Player)
	local state = states[player]
	if not state then
		return
	end
	local boost = 0
	for _, milestone in IndexConfig.Milestones do
		if state.Claimed[milestone.Count] and milestone.IncomeBoost then
			boost += milestone.IncomeBoost
		end
	end
	player:SetAttribute("IndexBoost", boost)
	player:SetAttribute("IndexRewardsReady", readyCount(player, state))
end

-- Tells the player when a new milestone becomes claimable
local function checkNewMilestones(player: Player)
	local state = states[player]
	if not state then
		return
	end
	local count = DiscoveryService.GetCount(player)
	for _, milestone in IndexConfig.Milestones do
		if count >= milestone.Count and milestone.Count > state.Announced and not state.Claimed[milestone.Count] then
			state.Announced = milestone.Count
			notify(player, string.format("🏆 %d species discovered! Claim your reward in the 📖 Index.", milestone.Count), GOLD)
		end
	end
	sync(player)
end

function IndexService.Claim(player: Player, count: any): boolean
	local state = states[player]
	local milestone = IndexConfig.Get(count)
	if not (state and milestone) then
		return false
	end
	if state.Claimed[milestone.Count] then
		notify(player, "You already claimed this reward.", GOLD)
		return false
	end
	if DiscoveryService.GetCount(player) < milestone.Count then
		notify(player, string.format("Discover %d species to claim this.", milestone.Count), Color3.fromRGB(255, 140, 140))
		return false
	end
	state.Claimed[milestone.Count] = true
	if milestone.Cash then
		CurrencyService.Add(player, milestone.Cash)
	end
	if milestone.Food then
		local order = FoodConfig.Order
		for _ = 1, milestone.Food do
			FeedingService.AddFood(player, order[rng:NextInteger(1, #order)], 1)
		end
	end
	if milestone.Hints then
		ResearchService.AddFreeHints(player, milestone.Hints)
	end
	sync(player)
	notify(player, "🏆 Index reward: " .. IndexConfig.Describe(milestone, NumberFormat.Money), GOLD)
	return true
end

function IndexService.GetState(player: Player)
	local state = states[player]
	if not state then
		return { Ok = false }
	end
	local discovered = {}
	for speciesId, mutations in DiscoveryService.Serialize(player) do
		discovered[speciesId] = #mutations
	end
	local count = DiscoveryService.GetCount(player)
	local milestones = {}
	for _, milestone in IndexConfig.Milestones do
		table.insert(milestones, {
			Count = milestone.Count,
			Text = IndexConfig.Describe(milestone, NumberFormat.Money),
			Claimed = state.Claimed[milestone.Count] == true,
			Ready = count >= milestone.Count,
		})
	end
	return {
		Ok = true,
		Count = count,
		Total = RecipeBook.CountSpecies(),
		Discovered = discovered,
		Milestones = milestones,
		Resources = EcosystemService.GetResources(player),
		Boost = player:GetAttribute("IndexBoost") or 0,
	}
end

local function onAction(player: Player, request: any)
	if type(request) ~= "table" then
		return { Ok = false }
	end
	if request.Action == "Claim" then
		local now = os.clock()
		if not (lastAction[player] and now - lastAction[player] < 0.4) then
			lastAction[player] = now
			IndexService.Claim(player, request.Count)
		end
	end
	return IndexService.GetState(player)
end

function IndexService.Init()
	local remote = Remotes:FindFirstChild("IndexAction")
	if not remote then
		remote = Instance.new("RemoteFunction")
		remote.Name = "IndexAction"
		remote.Parent = Remotes
	end
	(remote :: RemoteFunction).OnServerInvoke = onAction
end

-- saved = { Claimed = { counts } }. Call after DiscoveryService.InitPlayer.
function IndexService.InitPlayer(player: Player, saved: any)
	local state: State = { Claimed = {}, Announced = 0 }
	if type(saved) == "table" and type(saved.Claimed) == "table" then
		for _, count in saved.Claimed do
			if IndexConfig.Get(count) then
				state.Claimed[count] = true
			end
		end
	end
	-- don't re-announce milestones that were already reached before joining
	local count = DiscoveryService.GetCount(player)
	for _, milestone in IndexConfig.Milestones do
		if count >= milestone.Count then
			state.Announced = milestone.Count
		end
	end
	states[player] = state
	sync(player)
	if connections[player] then
		connections[player]:Disconnect()
	end
	connections[player] = player:GetAttributeChangedSignal("Discoveries"):Connect(function()
		checkNewMilestones(player)
	end)
end

function IndexService.Serialize(player: Player)
	local state = states[player]
	if not state then
		return nil
	end
	local claimed = {}
	for count in state.Claimed do
		table.insert(claimed, count)
	end
	table.sort(claimed)
	return { Claimed = claimed }
end

function IndexService.ClearPlayer(player: Player)
	if connections[player] then
		connections[player]:Disconnect()
		connections[player] = nil
	end
	states[player] = nil
	lastAction[player] = nil
end

return IndexService
