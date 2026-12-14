local out = {}
local function patch(inst, pairs, expect, base)
	local src = inst.Source
	if _G.MAB_ck(src) ~= base and _G.MAB_ck(src) ~= expect then table.insert(out, inst.Name .. " BASE MISMATCH " .. _G.MAB_ck(src)) return end
	for _, pr in pairs do
		if not string.find(src, pr[2], 1, true) then
			local a, b = string.find(src, pr[1], 1, true)
			if not a then table.insert(out, inst.Name .. " MISSING " .. pr[1]:sub(1, 40)) return end
			src = src:sub(1, a - 1) .. pr[2] .. src:sub(b + 1)
		end
	end
	inst.Source = src
	table.insert(out, inst.Name .. " " .. _G.MAB_ck(src) .. " expect " .. expect)
end
patch(game.ServerScriptService.Server.Services.GemService, {
{[==[GemService.OnSold = nil :: ((Player, number) -> ())?
]==], [==[GemService.OnSold = nil :: ((Player, number) -> ())?

-- Ranch Phase 9 (Workshop): gem sale multiplier and basket size per player
GemService.SellMultiplier = nil :: ((Player) -> number)?
GemService.PileCap = nil :: ((Player) -> number)?
]==]},
{[==[	if count(pile) >= GemConfig.MaxPile then]==], [==[	if count(pile) >= (if GemService.PileCap then GemService.PileCap(player) else GemConfig.MaxPile) then]==]},
{[==[function GemService.Collect(player: Player, pen: number): number]==], [==[function GemService.Collect(player: Player, pen: number, quiet: boolean?): number]==]},
{[==[	if moved > 0 then
		notify(player, string.format("💎 Collected]==], [==[	if moved > 0 and not quiet then
		notify(player, string.format("💎 Collected]==]},
{[==[function GemService.CollectAll(player: Player): number]==], [==[function GemService.CollectAll(player: Player, quiet: boolean?): number]==]},
{[==[			total += GemService.Collect(player, pen)]==], [==[			total += GemService.Collect(player, pen, quiet)]==]},
{[==[-- Sells every gem in the bag. Returns cash earned.
function GemService.SellAll(player: Player): number]==], [==[-- Sells every gem in the bag. Returns cash earned. `rate` (Auto Seller) pays a
-- share of the value and stays quiet when the bag is empty.
function GemService.SellAll(player: Player, rate: number?): number]==]},
{[==[	local cash = value(state.Bag)
	local n = count(state.Bag)
	if n == 0 then
]==], [==[	local cash = math.floor(value(state.Bag) * (rate or 1) * (if GemService.SellMultiplier then GemService.SellMultiplier(player) else 1) + 0.5)
	local n = count(state.Bag)
	if n == 0 then
		if rate then
			return 0
		end
]==]},
}, "13482 532332129", "12934 273688393")
patch(game.ServerScriptService.Server.Services.DataService, {
{[==[local ExplorationService = require(Services:WaitForChild("ExplorationService"))]==], [==[local ExplorationService = require(Services:WaitForChild("ExplorationService"))
local WorkshopService = require(Services:WaitForChild("WorkshopService"))]==]},
{[==[		Exploration = safeSerialize("exploration", function() return ExplorationService.Serialize(player) end, nil),]==], [==[		Exploration = safeSerialize("exploration", function() return ExplorationService.Serialize(player) end, nil),
		Workshop = safeSerialize("workshop", function() return WorkshopService.Serialize(player) end, nil),]==]},
}, "20022 485549899", "19846 818873549")
patch(game.ServerScriptService.Server.GameServer, {
{[==[local ExplorationService = require(Services:WaitForChild("ExplorationService"))]==], [==[local ExplorationService = require(Services:WaitForChild("ExplorationService"))
local WorkshopService = require(Services:WaitForChild("WorkshopService"))]==]},
{[==[ExplorationService.Init() -- Titans, shrines, chests, weather crystals
]==], [==[ExplorationService.Init() -- Titans, shrines, chests, weather crystals
WorkshopService.Init() -- machines, gear and crafting
]==]},
{[==[	ExplorationService.InitPlayer(player, saved.Exploration)
]==], [==[	ExplorationService.InitPlayer(player, saved.Exploration)
	WorkshopService.InitPlayer(player, saved.Workshop) -- after upgrades, gems and food
]==]},
{[==[	ExplorationService.ClearPlayer(player)
]==], [==[	ExplorationService.ClearPlayer(player)
	WorkshopService.ClearPlayer(player)
]==]},
}, "7996 614283953", "7746 635993277")
patch(game.StarterPlayer.StarterPlayerScripts.Client.ClientMain, {
{[==[local IndexController = require(Controllers:WaitForChild("IndexController"))]==], [==[local IndexController = require(Controllers:WaitForChild("IndexController"))
local WorkshopController = require(Controllers:WaitForChild("WorkshopController"))]==]},
{[==[IndexController.Start()]==], [==[IndexController.Start()
WorkshopController.Start()]==]},
}, "2093 123317364", "1983 217720126")
patch(game.ServerScriptService.Server.Services.UpgradeService, {
{[==[local UpgradeService = {}
]==], [==[local UpgradeService = {}

-- Ranch Phase 9: extra value per upgrade from Workshop gear (player, id) -> number
UpgradeService.Bonus = nil :: ((Player, string) -> number)?
]==]},
{[==[	return UpgradeConfig.GetValue(id, UpgradeService.GetLevel(player, id))
]==], [==[	local base = UpgradeConfig.GetValue(id, UpgradeService.GetLevel(player, id))
	return if UpgradeService.Bonus then base + UpgradeService.Bonus(player, id) else base
]==]},
{[==[		player:SetAttribute(VALUE_ATTRIBUTE[upgrade.Id] or upgrade.Id, UpgradeConfig.GetValue(upgrade.Id, level))]==], [==[		player:SetAttribute(VALUE_ATTRIBUTE[upgrade.Id] or upgrade.Id, UpgradeService.GetValue(player, upgrade.Id))]==]},
{[==[-- Buys the next level of an upgrade.]==], [==[-- Re-applies values (after gear changes)
function UpgradeService.Refresh(player: Player)
	if levels[player] then
		apply(player)
	end
end

-- Buys the next level of an upgrade.]==]},
}, "?", "7123 110031115")
return table.concat(out, "\n")