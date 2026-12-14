-- ResearchService (ModuleScript)
-- Location: ServerScriptService > Server > Services > ResearchService
-- Ranch Phase 5: Fusion Lab research (bought once with cash, saved) and
-- recipe hints (bought with cash, saved). See ResearchConfig.
-- Remotes > ResearchAction (RemoteFunction):
--   { Action = "GetState" } -> { Ok, Nodes = {...}, Hints = {...} }
--   { Action = "Buy", Id = "gem_fusion" }
--   { Action = "Hint", Slot = n }  -> a hint for the blob on that slot

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ResearchConfig = require(Shared:WaitForChild("ResearchConfig"))
local Modules = Shared:WaitForChild("Modules")
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))
local NumberFormat = require(Modules:WaitForChild("NumberFormat"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local NotifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent

local Services = script.Parent
local BlobService = require(Services:WaitForChild("BlobService"))
local CurrencyService = require(Services:WaitForChild("CurrencyService"))
local DiscoveryService = require(Services:WaitForChild("DiscoveryService"))

local ResearchService = {}

type Hint = { A: string, B: string }
type State = { Done: { [string]: boolean }, Hints: { Hint }, FreeHints: number }

local states: { [Player]: State } = {}
local lastAction: { [Player]: number } = {}
local rng = Random.new()

local GOLD = Color3.fromRGB(255, 220, 110)
local RED = Color3.fromRGB(255, 130, 130)

local function notify(player: Player, text: string, color: Color3?)
	NotifyRemote:FireClient(player, text, color)
end

local function sync(player: Player)
	local state = states[player]
	if not state then
		return
	end
	local list = {}
	for id in state.Done do
		table.insert(list, id)
	end
	table.sort(list)
	player:SetAttribute("Research", table.concat(list, ","))
	player:SetAttribute("FreeHints", state.FreeHints)
end

-- Ranch Phase 7: free hints from Index milestone rewards (used before cash)
function ResearchService.AddFreeHints(player: Player, amount: number)
	local state = states[player]
	if state and type(amount) == "number" and amount > 0 then
		state.FreeHints = math.min(999, state.FreeHints + math.floor(amount))
		sync(player)
	end
end

function ResearchService.Has(player: Player, id: string): boolean
	local state = states[player]
	return state ~= nil and state.Done[id] == true
end

-- Buys a research node. Returns true on success.
function ResearchService.Buy(player: Player, id: any): boolean
	local state = states[player]
	local node = ResearchConfig.Get(id)
	if not (state and node) then
		return false
	end
	if state.Done[node.Id] then
		notify(player, "You already have " .. node.Name .. ".", GOLD)
		return false
	end
	if node.Requires and not state.Done[node.Requires] then
		local need = ResearchConfig.Get(node.Requires)
		notify(player, "Research " .. (if need then need.Name else node.Requires) .. " first.", RED)
		return false
	end
	if not CurrencyService.TrySpend(player, node.Cost) then
		notify(player, "Not enough cash! " .. node.Name .. " costs " .. NumberFormat.Money(node.Cost) .. ".", RED)
		return false
	end
	state.Done[node.Id] = true
	sync(player)
	notify(player, string.format("🔬 Research complete: %s %s!", node.Emoji, node.Name), GOLD)
	return true
end

-- Every (partner, result) this species can fuse with
local function partnersOf(speciesId: string): { { Partner: string, Result: string } }
	local out = {}
	if RecipeBook.IsFoundation(speciesId) then
		for _, f in RecipeBook.GetFoundations() do
			local result = RecipeBook.GetResult(speciesId, f.Id)
			if result then
				table.insert(out, { Partner = f.Id, Result = result })
			end
		end
	end
	for _, adv in RecipeBook.GetAdvanced() do
		local parents = adv.Parents
		if parents then
			if parents[1] == speciesId then
				table.insert(out, { Partner = parents[2], Result = adv.Id })
			elseif parents[2] == speciesId then
				table.insert(out, { Partner = parents[1], Result = adv.Id })
			end
		end
	end
	return out
end

local function hasHint(state: State, a: string, b: string): boolean
	for _, hint in state.Hints do
		if (hint.A == a and hint.B == b) or (hint.A == b and hint.B == a) then
			return true
		end
	end
	return false
end

-- Buys a hint for the blob on a slot: one undiscovered recipe it is part of.
-- Prefers partners the player has already discovered.
function ResearchService.Hint(player: Player, slot: any): Hint?
	local state = states[player]
	if not state or type(slot) ~= "number" or slot % 1 ~= 0 then
		return nil
	end
	local record = BlobService.GetBlob(player, slot)
	local species = record and RecipeBook.GetSpecies(record.Species)
	if not (record and species) then
		notify(player, "Pick one of your blobs first.", RED)
		return nil
	end
	local known, other = {}, {}
	for _, option in partnersOf(record.Species) do
		if not DiscoveryService.HasDiscovered(player, option.Result) and not hasHint(state, record.Species, option.Partner) then
			if DiscoveryService.HasDiscovered(player, option.Partner) then
				table.insert(known, option)
			else
				table.insert(other, option)
			end
		end
	end
	local pool = if #known > 0 then known else other
	if #pool == 0 then
		notify(player, "💡 You've found every fusion " .. species.Name .. " can make (or already have hints for them)!", GOLD)
		return nil
	end
	local cost = ResearchConfig.GetHintCost(species.Generation, state.Done.recipe_scanner == true)
	if state.FreeHints > 0 then
		state.FreeHints -= 1
		cost = 0
		sync(player)
	end
	if cost > 0 and not CurrencyService.TrySpend(player, cost) then
		notify(player, "Not enough cash! A hint for this blob costs " .. NumberFormat.Money(cost) .. ".", RED)
		return nil
	end
	local option = pool[rng:NextInteger(1, #pool)]
	local hint = { A = record.Species, B = option.Partner }
	table.insert(state.Hints, 1, hint)
	while #state.Hints > ResearchConfig.MaxHints do
		table.remove(state.Hints)
	end
	local partner = RecipeBook.GetSpecies(option.Partner)
	notify(player, string.format("💡 Hint: try fusing %s %s with %s %s!", species.Emoji, species.Name, partner and partner.Emoji or "", partner and partner.Name or option.Partner), GOLD)
	return hint
end

function ResearchService.GetState(player: Player)
	local state = states[player]
	if not state then
		return { Ok = false }
	end
	local nodes = {}
	for _, node in ResearchConfig.Nodes do
		table.insert(nodes, {
			Id = node.Id,
			Name = node.Name,
			Emoji = node.Emoji,
			Description = node.Description,
			Cost = node.Cost,
			Done = state.Done[node.Id] == true,
			Locked = node.Requires ~= nil and not state.Done[node.Requires],
		})
	end
	local hints = {}
	for _, hint in state.Hints do
		local a, b = RecipeBook.GetSpecies(hint.A), RecipeBook.GetSpecies(hint.B)
		local result = RecipeBook.GetResult(hint.A, hint.B)
		table.insert(hints, {
			A = if a then a.Emoji .. " " .. a.Name else hint.A,
			B = if b then b.Emoji .. " " .. b.Name else hint.B,
			Found = result ~= nil and DiscoveryService.HasDiscovered(player, result),
		})
	end
	return { Ok = true, Nodes = nodes, Hints = hints, FreeHints = state.FreeHints }
end

local function onAction(player: Player, request: any)
	if type(request) ~= "table" then
		return { Ok = false }
	end
	if request.Action ~= "GetState" then
		local now = os.clock()
		if lastAction[player] and now - lastAction[player] < 0.4 then
			return ResearchService.GetState(player)
		end
		lastAction[player] = now
	end
	if request.Action == "Buy" then
		ResearchService.Buy(player, request.Id)
	elseif request.Action == "Hint" then
		ResearchService.Hint(player, request.Slot)
	end
	return ResearchService.GetState(player)
end

function ResearchService.Init()
	local remote = Remotes:FindFirstChild("ResearchAction")
	if not remote then
		remote = Instance.new("RemoteFunction")
		remote.Name = "ResearchAction"
		remote.Parent = Remotes
	end
	(remote :: RemoteFunction).OnServerInvoke = onAction
end

-- saved = { Done = { ids }, Hints = { { A, B } } }
function ResearchService.InitPlayer(player: Player, saved: any)
	local state: State = { Done = {}, Hints = {}, FreeHints = 0 }
	if type(saved) == "table" then
		if type(saved.FreeHints) == "number" and saved.FreeHints == saved.FreeHints then
			state.FreeHints = math.clamp(math.floor(saved.FreeHints), 0, 999)
		end
		if type(saved.Done) == "table" then
			for _, id in saved.Done do
				if ResearchConfig.Get(id) then
					state.Done[id] = true
				end
			end
		end
		if type(saved.Hints) == "table" then
			for _, hint in saved.Hints do
				if #state.Hints >= ResearchConfig.MaxHints then
					break
				end
				if type(hint) == "table" and RecipeBook.IsValid(hint.A) and RecipeBook.IsValid(hint.B) then
					table.insert(state.Hints, { A = hint.A, B = hint.B })
				end
			end
		end
	end
	states[player] = state
	sync(player)
end

function ResearchService.Serialize(player: Player)
	local state = states[player]
	if not state then
		return nil
	end
	local done = {}
	for id in state.Done do
		table.insert(done, id)
	end
	table.sort(done)
	local hints = {}
	for _, hint in state.Hints do
		table.insert(hints, { A = hint.A, B = hint.B })
	end
	return { Done = done, Hints = hints, FreeHints = state.FreeHints }
end

function ResearchService.ClearPlayer(player: Player)
	states[player] = nil
	lastAction[player] = nil
end

return ResearchService
