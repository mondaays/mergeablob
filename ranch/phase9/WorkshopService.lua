-- WorkshopService (ModuleScript)
-- Location: ServerScriptService > Server > Services > WorkshopService
-- Ranch Phase 9: automation and crafting (see WorkshopConfig).
-- Machines run on their own timers while you are in the game:
--   Auto Feeder   -> FeedingService.FeedPen on every pen
--   Gem Collector -> GemService.CollectAll (quiet)
--   Gem Silo      -> bigger pen baskets (GemService.PileCap)
--   Auto Seller   -> GemService.SellAll at its sell rate (switchable)
-- Gear gives fixed bonuses through UpgradeService.Bonus (walk speed, Blaster
-- range, tank size, luck), GemService.SellMultiplier and extra forage food.
-- Remotes > WorkshopAction (RemoteFunction):
--   { Action = "GetState" } / { Action = "Craft", Id = id } / { Action = "ToggleSeller" }
-- Saved as Workshop = { Machines = { [id] = level }, Gear = { id, ... }, AutoSell = bool }

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorkshopConfig = require(Shared:WaitForChild("WorkshopConfig"))
local EcosystemConfig = require(Shared:WaitForChild("EcosystemConfig"))
local HabitatConfig = require(Shared:WaitForChild("HabitatConfig"))
local NumberFormat = require(Shared:WaitForChild("Modules"):WaitForChild("NumberFormat"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local NotifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent

local Services = script.Parent
local CurrencyService = require(Services:WaitForChild("CurrencyService"))
local UpgradeService = require(Services:WaitForChild("UpgradeService"))
local GemService = require(Services:WaitForChild("GemService"))
local FeedingService = require(Services:WaitForChild("FeedingService"))
local EcosystemService = require(Services:WaitForChild("EcosystemService"))

local WorkshopService = {}

type State = {
	Machines: { [string]: number },
	Gear: { [string]: boolean },
	AutoSell: boolean,
	Next: { [string]: number }, -- os.clock() when each machine runs next
	LastStarved: number,
}

local states: { [Player]: State } = {}
local lastAction: { [Player]: number } = {}

local GREEN = Color3.fromRGB(120, 255, 140)
local ORANGE = Color3.fromRGB(255, 200, 120)

-- Called with (player, id, level) after a craft (quests can hook in)
WorkshopService.OnCraft = nil :: ((Player, string, number) -> ())?

local function notify(player: Player, text: string, color: Color3?)
	NotifyRemote:FireClient(player, text, color)
end

local function sync(player: Player)
	local state = states[player]
	if not state then
		return
	end
	local parts = {}
	for _, m in WorkshopConfig.Machines do
		local level = state.Machines[m.Id]
		if level then
			table.insert(parts, m.Id .. "=" .. level)
		end
	end
	for _, g in WorkshopConfig.Gear do
		if state.Gear[g.Id] then
			table.insert(parts, g.Id)
		end
	end
	player:SetAttribute("Workshop", table.concat(parts, ","))
	player:SetAttribute("AutoSell", if state.Machines.auto_seller then state.AutoSell else nil)
end

function WorkshopService.GetLevel(player: Player, id: string): number
	local state = states[player]
	return if state then state.Machines[id] or 0 else 0
end

function WorkshopService.HasGear(player: Player, id: string): boolean
	local state = states[player]
	return state ~= nil and state.Gear[id] == true
end

-- Sum of a stat's bonus from owned gear (used by UpgradeService.Bonus)
function WorkshopService.Bonus(player: Player, stat: string): number
	local state = states[player]
	if not state then
		return 0
	end
	local total = 0
	for _, g in WorkshopConfig.Gear do
		if state.Gear[g.Id] and g.Bonus and g.Bonus[stat] then
			total += g.Bonus[stat]
		end
	end
	return total
end

function WorkshopService.SellMultiplier(player: Player): number
	local state = states[player]
	local m = 1
	if state then
		for _, g in WorkshopConfig.Gear do
			if state.Gear[g.Id] and g.SellBonus then
				m += g.SellBonus
			end
		end
	end
	return m
end

function WorkshopService.PileCap(player: Player): number
	local level = WorkshopService.GetLevel(player, "gem_silo")
	return WorkshopConfig.Value("gem_silo", level) or 500
end

----------------------------------------------------------------------
-- Crafting
----------------------------------------------------------------------

local function costText(cost: WorkshopConfig.Cost): string
	local parts = { NumberFormat.Money(cost.Cash) }
	for id, n in cost.Resources do
		local r = EcosystemConfig.GetResource(id)
		table.insert(parts, n .. " " .. (if r then r.Emoji .. " " .. r.Name else id))
	end
	return table.concat(parts, ", ")
end

-- What is missing for a cost, or nil when the player can pay
local function missing(player: Player, cost: WorkshopConfig.Cost): string?
	local have = EcosystemService.GetResources(player)
	local short = {}
	for id, n in cost.Resources do
		if (have[id] or 0) < n then
			local r = EcosystemConfig.GetResource(id)
			table.insert(short, string.format("%d more %s", n - (have[id] or 0), if r then r.Emoji .. " " .. r.Name else id))
		end
	end
	if #short > 0 then
		table.sort(short)
		return "You need " .. table.concat(short, ", ")
	end
	if CurrencyService.Get and CurrencyService.Get(player) < cost.Cash then
		return "You need " .. NumberFormat.Money(cost.Cash)
	end
	return nil
end

local function pay(player: Player, cost: WorkshopConfig.Cost): (boolean, string?)
	local problem = missing(player, cost)
	if problem then
		return false, problem
	end
	if not CurrencyService.TrySpend(player, cost.Cash) then
		return false, "You need " .. NumberFormat.Money(cost.Cash)
	end
	for id, n in cost.Resources do
		EcosystemService.SpendResource(player, id, n)
	end
	return true
end

-- Crafts the next level of a machine, or a piece of gear
function WorkshopService.Craft(player: Player, id: any): (boolean, string?)
	local state = states[player]
	if not state then
		return false, "Not ready"
	end
	local machine = WorkshopConfig.GetMachine(id)
	local gear = WorkshopConfig.GetGear(id)
	if machine then
		local level = state.Machines[machine.Id] or 0
		if level >= #machine.Costs then
			return false, machine.Name .. " is already max level!"
		end
		local ok, why = pay(player, machine.Costs[level + 1])
		if not ok then
			return false, why
		end
		state.Machines[machine.Id] = level + 1
		if machine.Id == "auto_seller" and level == 0 then
			state.AutoSell = true
		end
		state.Next[machine.Id] = os.clock() + (WorkshopConfig.Value(machine.Id, level + 1) or 30)
		sync(player)
		notify(player, string.format("🔨 Crafted %s %s (Lv %d)!", machine.Emoji, machine.Name, level + 1), GREEN)
		if WorkshopService.OnCraft then
			WorkshopService.OnCraft(player, machine.Id, level + 1)
		end
		return true
	elseif gear then
		if state.Gear[gear.Id] then
			return false, "You already have " .. gear.Name
		end
		local ok, why = pay(player, gear.Cost)
		if not ok then
			return false, why
		end
		state.Gear[gear.Id] = true
		sync(player)
		UpgradeService.Refresh(player)
		notify(player, string.format("🔨 Crafted %s %s!", gear.Emoji, gear.Name), GREEN)
		if WorkshopService.OnCraft then
			WorkshopService.OnCraft(player, gear.Id, 1)
		end
		return true
	end
	return false, "Unknown item"
end

function WorkshopService.ToggleSeller(player: Player): boolean
	local state = states[player]
	if not state or not state.Machines.auto_seller then
		return false
	end
	state.AutoSell = not state.AutoSell
	state.Next.auto_seller = os.clock() + (WorkshopConfig.Value("auto_seller", state.Machines.auto_seller) or 60)
	sync(player)
	notify(player, if state.AutoSell then "🏪 Auto Seller on" else "🏪 Auto Seller off: your gems stay in the bag", ORANGE)
	return true
end

function WorkshopService.GetState(player: Player)
	local state = states[player]
	if not state then
		return { Ok = false }
	end
	local machines = {}
	for _, m in WorkshopConfig.Machines do
		local level = state.Machines[m.Id] or 0
		local nextCost = m.Costs[level + 1]
		table.insert(machines, {
			Id = m.Id,
			Level = level,
			Cost = if nextCost then costText(nextCost) else nil,
			CanCraft = nextCost ~= nil and missing(player, nextCost) == nil,
		})
	end
	local gear = {}
	for _, g in WorkshopConfig.Gear do
		table.insert(gear, {
			Id = g.Id,
			Owned = state.Gear[g.Id] == true,
			Cost = costText(g.Cost),
			CanCraft = not state.Gear[g.Id] and missing(player, g.Cost) == nil,
		})
	end
	return { Ok = true, Machines = machines, Gear = gear, AutoSell = state.AutoSell, Resources = EcosystemService.GetResources(player) }
end

local function onAction(player: Player, request: any)
	if type(request) ~= "table" then
		return { Ok = false }
	end
	local message = nil
	if request.Action ~= "GetState" then
		local now = os.clock()
		if lastAction[player] and now - lastAction[player] < 0.3 then
			return WorkshopService.GetState(player)
		end
		lastAction[player] = now
		if request.Action == "Craft" then
			local ok, why = WorkshopService.Craft(player, request.Id)
			if not ok then
				message = why
				notify(player, why or "Can't craft that", ORANGE)
			end
		elseif request.Action == "ToggleSeller" then
			WorkshopService.ToggleSeller(player)
		end
	end
	local result = WorkshopService.GetState(player)
	result.Message = message
	return result
end

----------------------------------------------------------------------
-- Machines
----------------------------------------------------------------------

local function runMachines(player: Player, state: State)
	local now = os.clock()
	for id, level in state.Machines do
		if now < (state.Next[id] or 0) then
			continue
		end
		state.Next[id] = now + (WorkshopConfig.Value(id, level) or 60)
		if id == "auto_feeder" then
			local unfed = 0
			for pen = 1, HabitatConfig.PenCount do
				local _, u = FeedingService.FeedPen(player, pen)
				unfed += u
			end
			if unfed > 0 and now - state.LastStarved > 300 then
				state.LastStarved = now
				notify(player, string.format("🥣 Auto Feeder: %d hungry blob%s need food of their diet. Restock at the Food Stand 🍎", unfed, if unfed == 1 then "" else "s"), ORANGE)
			end
		elseif id == "gem_collector" then
			GemService.CollectAll(player, true)
		elseif id == "auto_seller" then
			if state.AutoSell then
				local machine = WorkshopConfig.GetMachine(id)
				GemService.SellAll(player, machine.SellRate[math.min(level, #machine.SellRate)])
			end
		end
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

function WorkshopService.Init()
	local remote = Remotes:FindFirstChild("WorkshopAction")
	if not remote then
		remote = Instance.new("RemoteFunction")
		remote.Name = "WorkshopAction"
		remote.Parent = Remotes
	end
	(remote :: RemoteFunction).OnServerInvoke = onAction

	UpgradeService.Bonus = function(player: Player, stat: string): number
		return WorkshopService.Bonus(player, stat)
	end
	GemService.SellMultiplier = WorkshopService.SellMultiplier
	GemService.PileCap = WorkshopService.PileCap

	local previousForage = EcosystemService.OnForage
	EcosystemService.OnForage = function(player, biomeId, foodId, added, resourceId)
		if previousForage then
			previousForage(player, biomeId, foodId, added, resourceId)
		end
		if WorkshopService.HasGear(player, "forager_gloves") and type(foodId) == "string" then
			FeedingService.AddFood(player, foodId, WorkshopConfig.ForageBonus)
		end
	end

	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				local state = states[player]
				if state then
					local ok, err = pcall(runMachines, player, state)
					if not ok then
						warn("[Workshop] " .. tostring(err))
					end
				end
			end
		end
	end)
end

function WorkshopService.InitPlayer(player: Player, saved: any)
	local state: State = { Machines = {}, Gear = {}, AutoSell = true, Next = {}, LastStarved = 0 }
	if type(saved) == "table" then
		if type(saved.Machines) == "table" then
			for id, level in saved.Machines do
				local m = WorkshopConfig.GetMachine(id)
				if m and type(level) == "number" and level >= 1 then
					state.Machines[id] = math.clamp(math.floor(level), 1, #m.Costs)
				end
			end
		end
		if type(saved.Gear) == "table" then
			for _, id in saved.Gear do
				if WorkshopConfig.GetGear(id) then
					state.Gear[id] = true
				end
			end
		end
		if type(saved.AutoSell) == "boolean" then
			state.AutoSell = saved.AutoSell
		end
	end
	local now = os.clock()
	for id, level in state.Machines do
		state.Next[id] = now + (WorkshopConfig.Value(id, level) or 30)
	end
	states[player] = state
	sync(player)
	UpgradeService.Refresh(player)
end

function WorkshopService.Serialize(player: Player)
	local state = states[player]
	if not state then
		return nil
	end
	local gear = {}
	for id in state.Gear do
		table.insert(gear, id)
	end
	table.sort(gear)
	return { Machines = table.clone(state.Machines), Gear = gear, AutoSell = state.AutoSell }
end

function WorkshopService.ClearPlayer(player: Player)
	states[player] = nil
	lastAction[player] = nil
end

return WorkshopService
