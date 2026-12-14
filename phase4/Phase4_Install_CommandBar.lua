--[[
	Merge a Blob — Phase 4 installer: cash upgrades and the backpack
	HOW TO USE: View > Command Bar, paste ALL of this, press Enter (edit mode, not Play).
	Needs Phases 1, 2 and 3 installed first. Safe to run again.

	New scripts:
	  ReplicatedStorage > Shared > UpgradeConfig (only if missing: your numbers are kept)
	  ServerScriptService > Server > Services > BackpackService, UpgradeService
	  StarterPlayerScripts > Client > Controllers > UpgradeController
	Changed scripts (small edits, the rest is kept):
	  MutationConfig (mutation luck), EconomyConfig (no $50 price), PlotService (plot expansion),
	  WildBlobService (backpack), FusionService (luck), GameServer, ClientMain, HudController
	Removed: ShopService and Remotes > BuyBlob (the $50 Buy Blob).
	Added: Remotes > BuyUpgrade (RemoteFunction). The gold pad on each plot becomes UPGRADES.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")

local TAG = "[Merge a Blob Phase 4]"

local function need(parent: Instance?, name: string): Instance
	local child = parent and parent:FindFirstChild(name)
	assert(child, TAG .. " Missing " .. name .. ". Install Phases 1 to 3 first.")
	return child :: Instance
end

local function writeScript(parent: Instance, className: string, name: string, source: string)
	local existing = parent:FindFirstChild(name)
	if existing and existing.ClassName ~= className then
		existing:Destroy()
		existing = nil
	end
	local scriptInstance = existing or Instance.new(className)
	scriptInstance.Name = name
	local ok = pcall(function()
		(scriptInstance :: any).Source = source
	end)
	scriptInstance.Parent = parent
	if not ok then
		ScriptEditorService:UpdateSourceAsync(scriptInstance :: any, function()
			return source
		end)
	end
	print(TAG, if existing then "Updated" else "Created", scriptInstance:GetFullName())
end

-- Applies { old, new } text changes to an existing script. Skips changes
-- that are already there, so running the installer twice is safe.
local function patch(scriptInstance: Instance, changes: { { string } })
	local source = (scriptInstance :: any).Source
	for _, change in changes do
		local old, new = change[1], change[2]
		if string.find(source, new, 1, true) then
			continue
		end
		local first, last = string.find(source, old, 1, true)
		assert(first, TAG .. " " .. scriptInstance.Name .. ": couldn't find the text to change. Was it edited by hand? Reinstall Phases 2 and 3 first.")
		source = source:sub(1, first - 1) .. new .. source:sub(last + 1)
	end
	if source ~= (scriptInstance :: any).Source then
		writeScript(scriptInstance.Parent :: Instance, scriptInstance.ClassName, scriptInstance.Name, source)
	else
		print(TAG, "Already up to date:", scriptInstance:GetFullName())
	end
end

local shared = need(ReplicatedStorage, "Shared")
local modules = need(shared, "Modules")
local server = need(ServerScriptService, "Server")
local services = need(server, "Services")
local client = need(StarterPlayer:FindFirstChildOfClass("StarterPlayerScripts"), "Client")
local controllers = need(client, "Controllers")
local remotes = need(ReplicatedStorage, "Remotes")
need(services, "CurrencyService")
need(modules, "NumberFormat")

local recording = ChangeHistoryService:TryBeginRecording("Install Merge a Blob Phase 4")

-- Remotes
if not remotes:FindFirstChild("BuyUpgrade") then
	local r = Instance.new("RemoteFunction")
	r.Name = "BuyUpgrade"
	r.Parent = remotes
	print(TAG, "Created", r:GetFullName())
end
local oldBuy = remotes:FindFirstChild("BuyBlob")
if oldBuy then
	oldBuy:Destroy()
	print(TAG, "Removed Remotes.BuyBlob")
end
local oldShop = services:FindFirstChild("ShopService")
if oldShop then
	oldShop:Destroy()
	print(TAG, "Removed ShopService")
end

-- New config (kept if you already have one)
if not shared:FindFirstChild("UpgradeConfig") then
	writeScript(shared, "ModuleScript", "UpgradeConfig", [==[
-- UpgradeConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > UpgradeConfig
-- Cash upgrades. Every upgrade starts at level 1 (Values[1], free).
-- Costs[n] is the price of going from level n to level n + 1, so an upgrade
-- has one more value than costs. All numbers are starting guesses: balance
-- them against real earnings after playtesting.

local EconomyConfig = require(script.Parent:WaitForChild("EconomyConfig"))

export type Upgrade = {
	Id: string,
	Name: string,
	Icon: string,
	Description: string,
	Unit: string, -- shown after values, e.g. " slots"
	Values: { number },
	Costs: { number },
}

local UpgradeConfig = {}

UpgradeConfig.List = {
	{
		Id = "PlotCapacity",
		Name = "Plot Size",
		Icon = "🏡",
		Description = "More slots on your plot that earn cash",
		Unit = " slots",
		Values = { 16, 32, 48, 64 },
		Costs = { EconomyConfig.ExpansionCosts[32], EconomyConfig.ExpansionCosts[48], EconomyConfig.ExpansionCosts[64] },
	},
	{
		Id = "Backpack",
		Name = "Backpack",
		Icon = "🎒",
		Description = "Carry more wild blobs before going home",
		Unit = " blobs",
		Values = { 3, 5, 8, 12, 16, 20 },
		Costs = { 500, 2500, 10000, 50000, 250000 },
	},
	{
		Id = "Luck",
		Name = "Mutation Luck",
		Icon = "🍀",
		Description = "Better mutation chances when fusing",
		Unit = "x",
		Values = { 1, 1.25, 1.5, 2, 3, 5 },
		Costs = { 1000, 10000, 100000, 1000000, 25000000 },
	},
	{
		Id = "WalkSpeed",
		Name = "Walk Speed",
		Icon = "👟",
		Description = "Explore the island faster",
		Unit = "",
		Values = { 16, 18, 20, 23, 26, 30 },
		Costs = { 300, 2000, 12000, 60000, 300000 },
	},
	{
		Id = "CollectRange",
		Name = "Collect Range",
		Icon = "🧲",
		Description = "Collect wild blobs from further away",
		Unit = " studs",
		Values = { 10, 13, 16, 20, 25 },
		Costs = { 800, 6000, 40000, 200000 },
	},
} :: { Upgrade }

local byId: { [string]: Upgrade } = {}
for _, upgrade in UpgradeConfig.List do
	assert(#upgrade.Values == #upgrade.Costs + 1, "UpgradeConfig: " .. upgrade.Id .. " needs one more value than costs")
	byId[upgrade.Id] = upgrade
end

function UpgradeConfig.Get(id: string): Upgrade?
	return byId[id]
end

function UpgradeConfig.MaxLevel(id: string): number
	local upgrade = byId[id]
	return if upgrade then #upgrade.Values else 1
end

-- The upgrade's value at a level (level 1 if the level is out of range)
function UpgradeConfig.GetValue(id: string, level: number): number
	local upgrade = byId[id]
	assert(upgrade, "UpgradeConfig: unknown upgrade " .. tostring(id))
	return upgrade.Values[math.clamp(level, 1, #upgrade.Values)]
end

-- Cost to go from this level to the next, or nil at max level
function UpgradeConfig.GetCost(id: string, level: number): number?
	local upgrade = byId[id]
	return upgrade and upgrade.Costs[level]
end

return UpgradeConfig
]==])
else
	print(TAG, "Kept your UpgradeConfig")
end

-- Small changes to existing scripts
patch(need(shared, "MutationConfig"), {
	{ [==[
-- Chances are percentages and should add up to 100. Rolls happen on the
-- server only, after a successful fusion.]==], [==[
-- Chances are percentages and should add up to 100. Rolls happen on the
-- server only, after a successful fusion.
--
-- Luck multiplies every non-Normal chance; Normal gets whatever is left
-- (at 5x luck Normal is 0%). If the boosted chances pass 100% they are
-- scaled back down so they add up to 100.]==] },
	{ [==[
-- Picks a random mutation name using the chances above. Call on the server only.
function MutationConfig.Roll(rng: Random?): string
	local random = rng or Random.new()
	local total = 0
	for _, mutation in MutationConfig.List do
		total += mutation.Chance
	end
	local roll = random:NextNumber() * total
	local running = 0
	for _, mutation in MutationConfig.List do
		running += mutation.Chance
		if roll < running then
			return mutation.Name
		end
	end
	return MutationConfig.Default
end]==], [==[
-- Chance (percent) of every mutation at a luck multiplier: { [name] = percent }
function MutationConfig.GetChances(luck: number?): { [string]: number }
	local multiplier = if type(luck) == "number" and luck == luck then math.max(luck, 0) else 1
	local chances = {}
	local special = 0
	for _, mutation in MutationConfig.List do
		if mutation.Name ~= MutationConfig.Default then
			chances[mutation.Name] = mutation.Chance * multiplier
			special += chances[mutation.Name]
		end
	end
	if special > 100 then
		for name, chance in chances do
			chances[name] = chance * 100 / special
		end
		special = 100
	end
	chances[MutationConfig.Default] = 100 - special
	return chances
end

-- Picks a random mutation name. luck is the player's mutation luck (1 = normal).
-- Call on the server only.
function MutationConfig.Roll(rng: Random?, luck: number?): string
	local random = rng or Random.new()
	local chances = MutationConfig.GetChances(luck)
	local roll = random:NextNumber() * 100
	local running = 0
	for _, mutation in MutationConfig.List do
		running += chances[mutation.Name]
		if roll < running then
			return mutation.Name
		end
	end
	return MutationConfig.Default
end]==] },
})
patch(need(shared, "EconomyConfig"), {
	{ [==[
-- Buying blobs
EconomyConfig.BlobPrice = 50
EconomyConfig.BuyBlobGivesRandomSpecies = true -- Buy Blob gives a random wild-pool species (Phase 3)
]==], [==[
-- No cash blob purchases: blobs come from the wild, fusion and (later) the Nursery
]==] },
	{ [==[
-- Cost to unlock each capacity tier (placeholder)]==], [==[
-- Cost to unlock each capacity tier (placeholder). Used by UpgradeConfig > Plot Size.]==] },
})
patch(need(services, "PlotService"), {
	{ [==[
-- Number of unlocked slots on a plot
function PlotService.GetCapacity(plot: Model): number
	return plot:GetAttribute("Capacity") or 16
end]==], [==[
-- Number of unlocked slots on a plot
function PlotService.GetCapacity(plot: Model): number
	return plot:GetAttribute("Capacity") or 16
end

-- Unlocks slots 1 to capacity and locks the rest (plot expansion)
function PlotService.SetCapacity(plot: Model, capacity: number)
	plot:SetAttribute("Capacity", capacity)
	local slots = plot:FindFirstChild("Slots")
	local first = slots and slots:FindFirstChild("Slot_01")
	if not (slots and first and first:IsA("BasePart")) then
		return
	end
	for _, slot in slots:GetChildren() do
		local index = slot:GetAttribute("SlotIndex")
		if slot:IsA("BasePart") and type(index) == "number" and index > 1 then
			local unlocked = index <= capacity
			slot:SetAttribute("Unlocked", unlocked)
			slot.Transparency = if unlocked then 0 else 0.55
			slot.Color = if unlocked then first.Color else Color3.fromRGB(170, 170, 175)
			slot.Material = if unlocked then first.Material else Enum.Material.Slate
		end
	end
end]==] },
	{ [==[
	setSign(plot, "Unclaimed Plot")
	local slots = plot:FindFirstChild("Slots")]==], [==[
	setSign(plot, "Unclaimed Plot")
	PlotService.SetCapacity(plot, 16)
	local slots = plot:FindFirstChild("Slots")]==] },
})
patch(need(services, "WildBlobService"), {
	{ [==[
-- plaza or paths). Players walk up and press the prompt to collect one;
-- it then moves to the first free slot on their plot.]==], [==[
-- plaza or paths). Players walk up and press the prompt to collect one;
-- it goes into their backpack (BackpackService) until they go home.]==] },
	{ [==[
local BlobService = require(script.Parent:WaitForChild("BlobService"))

local WildBlobService = {}]==], [==[
local BackpackService = require(script.Parent:WaitForChild("BackpackService"))
local DiscoveryService = require(script.Parent:WaitForChild("DiscoveryService"))

local WildBlobService = {}]==] },
	{ [==[
	if (root.Position - base.Position).Magnitude > SpawnConfig.CollectDistance + 6 then
		return
	end
	if not BlobService.GetFreeSlotIndex(player) then
		notify(player, "Your plot is full! Merge blobs to make room.", Color3.fromRGB(255, 120, 120))
		return
	end

	removeWild(model) -- remove first so nobody else can collect it
	local record, problem = BlobService.SpawnBlob(player, info.Species)
	if not record then
		warn("[Merge a Blob] Collect failed for", player.Name, problem)
		return
	end
	local species = RecipeBook.GetSpecies(info.Species)
	if species then
		notify(player, "You caught a " .. species.Name .. "! " .. species.Emoji, BlobConfig.Rarities[species.Rarity].Color)
	end]==], [==[
	local range = player:GetAttribute("CollectRange")
	if (root.Position - base.Position).Magnitude > (if type(range) == "number" then range else SpawnConfig.CollectDistance) + 6 then
		return
	end
	if BackpackService.IsFull(player) then
		notify(player, "Your backpack is full! Go back to your plot to unload it. 🎒", Color3.fromRGB(255, 120, 120))
		return
	end

	removeWild(model) -- remove first so nobody else can collect it
	if not BackpackService.Add(player, info.Species, "Normal") then
		return
	end
	DiscoveryService.Record(player, info.Species, "Normal")
	local species = RecipeBook.GetSpecies(info.Species)
	if species then
		notify(
			player,
			string.format("You caught a %s! %s  🎒 %d/%d", species.Name, species.Emoji, BackpackService.Count(player), BackpackService.GetCapacity(player)),
			BlobConfig.Rarities[species.Rarity].Color
		)
	end]==] },
})
patch(need(services, "FusionService"), {
	{ [==[
	local mutation = MutationConfig.Roll(rng)]==], [==[
	local mutation = MutationConfig.Roll(rng, player:GetAttribute("Luck"))]==] },
})
patch(need(server, "GameServer"), {
	{ [==[
-- Now: plots, wild blobs, discovery, cash, buying, the Fusion Lab and income.]==], [==[
-- Now: plots, wild blobs, backpack, discovery, cash, upgrades, the Fusion Lab and income.]==] },
	{ [==[
local ShopService = require(Services:WaitForChild("ShopService"))
]==], [==[
local BackpackService = require(Services:WaitForChild("BackpackService"))
local UpgradeService = require(Services:WaitForChild("UpgradeService"))
]==] },
	{ [==[
ShopService.Init()
]==], [==[
UpgradeService.Init()
]==] },
	{ [==[
	CurrencyService.InitPlayer(player) -- Phase 5 passes in saved cash
	DiscoveryService.InitPlayer(player)
]==], [==[
	CurrencyService.InitPlayer(player) -- Phase 7 passes in saved cash
	UpgradeService.InitPlayer(player) -- and saved upgrade levels
	BackpackService.InitPlayer(player)
	DiscoveryService.InitPlayer(player)
]==] },
	{ [==[
	-- Phase 5 will load saved blobs here.]==], [==[
	-- Phase 7 will load saved blobs here.]==] },
	{ [==[
	CurrencyService.ClearPlayer(player)
]==], [==[
	CurrencyService.ClearPlayer(player)
	UpgradeService.ClearPlayer(player)
	BackpackService.ClearPlayer(player)
]==] },
	{ [==[
IncomeService.Start()
]==], [==[
IncomeService.Start()
BackpackService.Start()
]==] },
})
patch(need(client, "ClientMain"), {
	{ [==[
local FusionController = require(Controllers:WaitForChild("FusionController"))
]==], [==[
local FusionController = require(Controllers:WaitForChild("FusionController"))
local UpgradeController = require(Controllers:WaitForChild("UpgradeController"))
]==] },
	{ [==[
HudController.Start()
]==], [==[
UpgradeController.Start()
HudController.Start()
]==] },
	{ [==[
print("[Merge a Blob] Client ready (Phase 3).")]==], [==[
print("[Merge a Blob] Client ready (Phase 4).")]==] },
})
patch(need(controllers, "HudController"), {
	{ [==[
-- A simple on-screen panel: cash, income per second, discoveries and title,
-- and a Buy Blob button. Phase 4 replaces it with the full main UI.]==], [==[
-- A simple on-screen panel: cash, income per second, backpack, discoveries,
-- title and an UPGRADES button. Phase 12 replaces it with the full main UI.]==] },
	{ [==[
local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyConfig = require(Shared:WaitForChild("EconomyConfig"))
local Modules = Shared:WaitForChild("Modules")
local NumberFormat = require(Modules:WaitForChild("NumberFormat"))
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))
local BuyBlobRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BuyBlob") :: RemoteEvent
]==], [==[
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Modules = Shared:WaitForChild("Modules")
local NumberFormat = require(Modules:WaitForChild("NumberFormat"))
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))

local UpgradeController = require(script.Parent:WaitForChild("UpgradeController"))
]==] },
	{ [==[
	panel.Size = UDim2.fromOffset(230, 176)]==], [==[
	panel.Size = UDim2.fromOffset(230, 198)]==] },
	{ [==[
	local discoveries = label(panel, "Discoveries", 70, 22, 17, Color3.fromRGB(255, 230, 140))
	local title = label(panel, "Title", 92, 22, 17, Color3.fromRGB(255, 200, 255))
]==], [==[
	local backpack = label(panel, "Backpack", 70, 22, 17, Color3.fromRGB(180, 220, 255))
	local discoveries = label(panel, "Discoveries", 92, 22, 17, Color3.fromRGB(255, 230, 140))
	local title = label(panel, "Title", 114, 22, 17, Color3.fromRGB(255, 200, 255))
]==] },
	{ [==[
	local buy = Instance.new("TextButton")
	buy.Name = "BuyBlob"
	buy.Position = UDim2.new(0, 12, 0, 122)]==], [==[
	local buy = Instance.new("TextButton")
	buy.Name = "Upgrades"
	buy.Position = UDim2.new(0, 12, 0, 144)]==] },
	{ [==[
	buy.BackgroundColor3 = Color3.fromRGB(70, 200, 90)]==], [==[
	buy.BackgroundColor3 = Color3.fromRGB(240, 170, 40)]==] },
	{ [==[
	buy.Text = "BUY BLOB  " .. NumberFormat.Money(EconomyConfig.BlobPrice)]==], [==[
	buy.Text = "⬆️ UPGRADES"]==] },
	{ [==[
	buy.Activated:Connect(function()
		BuyBlobRemote:FireServer()
	end)]==], [==[
	buy.Activated:Connect(UpgradeController.Toggle)]==] },
	{ [==[
		income.Text = "+" .. NumberFormat.Money(if type(i) == "number" then i else 0) .. " / sec"
]==], [==[
		income.Text = "+" .. NumberFormat.Money(if type(i) == "number" then i else 0) .. " / sec"
		local carried = player:GetAttribute("BackpackCount")
		local capacity = player:GetAttribute("BackpackCapacity")
		backpack.Text = string.format("🎒 %d / %d", if type(carried) == "number" then carried else 0, if type(capacity) == "number" then capacity else 3)
]==] },
	{ [==[
	for _, name in { "Cash", "IncomePerSecond", "Discoveries", "DiscoveryTitle" } do]==], [==[
	for _, name in { "Cash", "IncomePerSecond", "Discoveries", "DiscoveryTitle", "BackpackCount", "BackpackCapacity" } do]==] },
})

-- New scripts
writeScript(services, "ModuleScript", "BackpackService", [==[
-- BackpackService (ModuleScript)
-- Location: ServerScriptService > Server > Services > BackpackService
-- Wild blobs you collect go into your backpack. Walk back onto your own
-- plot and they are unloaded onto free slots automatically. The backpack
-- size is the "Backpack" cash upgrade (player attribute BackpackCapacity).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))
local NotifyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local Services = script.Parent
local PlotService = require(Services:WaitForChild("PlotService"))
local BlobService = require(Services:WaitForChild("BlobService"))

local BackpackService = {}

export type Item = { Species: string, Mutation: string }

local contents: { [Player]: { Item } } = {}
local warnedFull: { [Player]: boolean } = {}
local running = false

local function getList(player: Player): { Item }
	local list = contents[player]
	if not list then
		list = {}
		contents[player] = list
	end
	return list
end

local function sync(player: Player)
	player:SetAttribute("BackpackCount", #getList(player))
end

function BackpackService.GetCapacity(player: Player): number
	local capacity = player:GetAttribute("BackpackCapacity")
	return if type(capacity) == "number" then capacity else UpgradeConfig.GetValue("Backpack", 1)
end

function BackpackService.Count(player: Player): number
	return #getList(player)
end

function BackpackService.IsFull(player: Player): boolean
	return #getList(player) >= BackpackService.GetCapacity(player)
end

-- Adds a blob to the backpack. Returns false if it is full.
function BackpackService.Add(player: Player, speciesId: string, mutation: string?): boolean
	if BackpackService.IsFull(player) then
		return false
	end
	table.insert(getList(player), { Species = speciesId, Mutation = mutation or "Normal" })
	sync(player)
	return true
end

-- Moves as many backpack blobs as fit onto the player's plot. Returns how many moved.
function BackpackService.Unload(player: Player): number
	local list = getList(player)
	local moved = 0
	while #list > 0 and BlobService.GetFreeSlotIndex(player) do
		local item = table.remove(list, 1) :: Item
		local record = BlobService.SpawnBlob(player, item.Species, item.Mutation)
		if not record then
			table.insert(list, 1, item) -- put it back
			break
		end
		moved += 1
	end
	if moved > 0 then
		sync(player)
		warnedFull[player] = nil
		NotifyRemote:FireClient(player, string.format("Unloaded %d blob%s onto your plot! 🏡", moved, if moved == 1 then "" else "s"), Color3.fromRGB(150, 255, 150))
	end
	if #list > 0 and not warnedFull[player] then
		warnedFull[player] = true
		NotifyRemote:FireClient(player, string.format("Your plot is full! %d blob%s still in your backpack.", #list, if #list == 1 then " is" else "s are"), Color3.fromRGB(255, 120, 120))
	end
	return moved
end

-- True when the player's character stands on their own plot
local function isOnOwnPlot(player: Player): boolean
	local plot = PlotService.GetPlot(player)
	local base = plot and plot:FindFirstChild("Base")
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (base and base:IsA("BasePart") and root and root:IsA("BasePart")) then
		return false
	end
	local localPos = base.CFrame:PointToObjectSpace(root.Position)
	return math.abs(localPos.X) <= base.Size.X / 2 + 2 and math.abs(localPos.Z) <= base.Size.Z / 2 + 2 and math.abs(localPos.Y) < 20
end

-- Checks twice a second whether anyone with a full-ish backpack is home
function BackpackService.Start()
	if running then
		return
	end
	running = true
	task.spawn(function()
		while running do
			task.wait(0.5)
			for _, player in Players:GetPlayers() do
				local list = contents[player]
				if list and #list > 0 then
					if isOnOwnPlot(player) then
						BackpackService.Unload(player)
					else
						warnedFull[player] = nil
					end
				end
			end
		end
	end)
end

function BackpackService.InitPlayer(player: Player)
	getList(player)
	sync(player)
end

-- Plain data for saving (Phase 7)
function BackpackService.Serialize(player: Player): { Item }
	return table.clone(getList(player))
end

function BackpackService.ClearPlayer(player: Player)
	contents[player] = nil
	warnedFull[player] = nil
end

return BackpackService
]==])
writeScript(services, "ModuleScript", "UpgradeService", [==[
-- UpgradeService (ModuleScript)
-- Location: ServerScriptService > Server > Services > UpgradeService
-- Cash upgrades (see UpgradeConfig). Buy from the UPGRADES window
-- (Remotes > BuyUpgrade) or expand your plot from the blue pad.
-- Each upgrade's level is the player attribute "Upgrade_<Id>", and its
-- current value is set as an attribute too (BackpackCapacity, Luck,
-- WalkSpeed, CollectRange) so other scripts and the UI can read it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))
local NumberFormat = require(Shared:WaitForChild("Modules"):WaitForChild("NumberFormat"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local NotifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent
local BuyUpgradeRemote = Remotes:WaitForChild("BuyUpgrade") :: RemoteFunction

local Services = script.Parent
local PlotService = require(Services:WaitForChild("PlotService"))
local CurrencyService = require(Services:WaitForChild("CurrencyService"))

local UpgradeService = {}

local levels: { [Player]: { [string]: number } } = {}
local lastRequest: { [Player]: number } = {}

-- Player attribute that holds each upgrade's current value
local VALUE_ATTRIBUTE = {
	Backpack = "BackpackCapacity",
	Luck = "Luck",
	WalkSpeed = "WalkSpeed",
	CollectRange = "CollectRange",
	PlotCapacity = "PlotCapacity",
}

function UpgradeService.GetLevel(player: Player, id: string): number
	local mine = levels[player]
	return (mine and mine[id]) or 1
end

function UpgradeService.GetValue(player: Player, id: string): number
	return UpgradeConfig.GetValue(id, UpgradeService.GetLevel(player, id))
end

local function applyWalkSpeed(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = UpgradeService.GetValue(player, "WalkSpeed")
	end
end

-- Updates the blue expand pad on the player's plot
local function updateExpandPad(player: Player)
	local plot = PlotService.GetPlot(player)
	local pad = plot and plot:FindFirstChild("ExpandButton")
	if not pad then
		return
	end
	local level = UpgradeService.GetLevel(player, "PlotCapacity")
	local current = UpgradeConfig.GetValue("PlotCapacity", level)
	local cost = UpgradeConfig.GetCost("PlotCapacity", level)
	local text = if cost
		then string.format("EXPAND PLOT\n%d → %d  %s", current, UpgradeConfig.GetValue("PlotCapacity", level + 1), NumberFormat.Money(cost))
		else string.format("PLOT MAXED\n%d slots", current)
	local gui = pad:FindFirstChild("ExpandGui")
	local label = gui and gui:FindFirstChildWhichIsA("TextLabel")
	if label then
		label.Text = text
	end
	pad:SetAttribute("NextCapacity", if cost then UpgradeConfig.GetValue("PlotCapacity", level + 1) else nil)
end

local function apply(player: Player)
	for _, upgrade in UpgradeConfig.List do
		local level = UpgradeService.GetLevel(player, upgrade.Id)
		player:SetAttribute("Upgrade_" .. upgrade.Id, level)
		player:SetAttribute(VALUE_ATTRIBUTE[upgrade.Id] or upgrade.Id, UpgradeConfig.GetValue(upgrade.Id, level))
	end
	applyWalkSpeed(player)
	local plot = PlotService.GetPlot(player)
	if plot then
		PlotService.SetCapacity(plot, UpgradeService.GetValue(player, "PlotCapacity"))
		updateExpandPad(player)
	end
end

-- Buys the next level of an upgrade. Returns true, or false and a reason.
function UpgradeService.Buy(player: Player, id: any): (boolean, string?)
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < 0.2 then
		return false, "Slow down!"
	end
	lastRequest[player] = now

	if type(id) ~= "string" or not UpgradeConfig.Get(id) or not levels[player] then
		return false, "Unknown upgrade"
	end
	local level = UpgradeService.GetLevel(player, id)
	local cost = UpgradeConfig.GetCost(id, level)
	if not cost then
		return false, "Already maxed!"
	end
	if not CurrencyService.TrySpend(player, cost) then
		return false, "Not enough cash! You need " .. NumberFormat.Money(cost) .. "."
	end
	levels[player][id] = level + 1
	apply(player)

	local upgrade = UpgradeConfig.Get(id) :: UpgradeConfig.Upgrade
	NotifyRemote:FireClient(
		player,
		string.format("%s %s upgraded to level %d!", upgrade.Icon, upgrade.Name, level + 1),
		Color3.fromRGB(150, 255, 150)
	)
	return true, nil
end

-- Sets up a joining player. Phase 7 passes in saved levels.
function UpgradeService.InitPlayer(player: Player, savedLevels: { [string]: number }?)
	local mine = {}
	for _, upgrade in UpgradeConfig.List do
		local saved = savedLevels and savedLevels[upgrade.Id]
		mine[upgrade.Id] = if type(saved) == "number" then math.clamp(math.floor(saved), 1, #upgrade.Values) else 1
	end
	levels[player] = mine
	apply(player)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Humanoid", 10)
		applyWalkSpeed(player)
	end)
end

-- Plain data for saving (Phase 7)
function UpgradeService.Serialize(player: Player): { [string]: number }
	return table.clone(levels[player] or {})
end

function UpgradeService.ClearPlayer(player: Player)
	levels[player] = nil
	lastRequest[player] = nil
end

local function setUpPads(plot: Model)
	-- Gold pad: opens the Upgrades window on the client
	local upgradesPad = plot:FindFirstChild("BuyButton")
	if upgradesPad and upgradesPad:IsA("BasePart") then
		local old = upgradesPad:FindFirstChild("BuyPrompt")
		if old then
			old:Destroy()
		end
		if not upgradesPad:FindFirstChild("UpgradesPrompt") then
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "UpgradesPrompt"
			prompt.ActionText = "Upgrades"
			prompt.ObjectText = "Sanctuary"
			prompt.MaxActivationDistance = 10
			prompt.RequiresLineOfSight = false
			prompt.HoldDuration = 0
			prompt.Parent = upgradesPad
		end
	end
	-- Blue pad: buys the next plot expansion
	local expandPad = plot:FindFirstChild("ExpandButton")
	if expandPad and expandPad:IsA("BasePart") and not expandPad:FindFirstChild("ExpandPrompt") then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "ExpandPrompt"
		prompt.ActionText = "Expand Plot"
		prompt.ObjectText = "Plot Size"
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.HoldDuration = 0.5
		prompt.Parent = expandPad
		prompt.Triggered:Connect(function(player)
			if PlotService.GetPlot(player) ~= plot then
				NotifyRemote:FireClient(player, "This isn't your plot!", Color3.fromRGB(255, 120, 120))
				return
			end
			local ok, problem = UpgradeService.Buy(player, "PlotCapacity")
			if not ok and problem then
				NotifyRemote:FireClient(player, problem, Color3.fromRGB(255, 120, 120))
			end
		end)
	end
end

function UpgradeService.Init()
	for _, plot in PlotService.GetAllPlots() do
		setUpPads(plot)
	end
	BuyUpgradeRemote.OnServerInvoke = function(player: Player, id: any)
		local ok, problem = UpgradeService.Buy(player, id)
		return { Ok = ok, Reason = problem }
	end
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return UpgradeService
]==])
writeScript(controllers, "ModuleScript", "UpgradeController", [==[
-- UpgradeController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > UpgradeController
-- The UPGRADES window (see UpgradeConfig). Opens from the button on the
-- left panel or the gold pad on your plot. Also applies your Collect Range
-- upgrade to the Collect prompts on wild blobs.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))
local NumberFormat = require(Shared:WaitForChild("Modules"):WaitForChild("NumberFormat"))
local BuyUpgradeRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BuyUpgrade") :: RemoteFunction

local NotificationController = require(script.Parent:WaitForChild("NotificationController"))

local UpgradeController = {}

local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local DARK = Color3.fromRGB(25, 25, 35)
local ROW_HEIGHT = 64

local window: Frame? = nil
local rows: { [string]: { Info: TextLabel, Button: TextButton } } = {}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = DARK
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = parent
end

local function text(parent: Instance, value: string, pos: UDim2, size: UDim2, textSize: number, color: Color3, align: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Font = FONT
	l.TextSize = textSize
	l.TextColor3 = color
	l.TextXAlignment = align or Enum.TextXAlignment.Center
	l.Text = value
	stroke(l, 2)
	l.Parent = parent
	return l
end

local function formatValue(upgrade: UpgradeConfig.Upgrade, value: number): string
	return (if value % 1 == 0 then tostring(value) else string.format("%.2f", value):gsub("0+$", "")) .. upgrade.Unit
end

local function refreshRow(upgrade: UpgradeConfig.Upgrade)
	local row = rows[upgrade.Id]
	if not row then
		return
	end
	local level = player:GetAttribute("Upgrade_" .. upgrade.Id)
	level = if type(level) == "number" then level else 1
	local current = UpgradeConfig.GetValue(upgrade.Id, level)
	local cost = UpgradeConfig.GetCost(upgrade.Id, level)
	if cost then
		row.Info.Text = string.format("Lv %d/%d   %s → %s", level, #upgrade.Values, formatValue(upgrade, current), formatValue(upgrade, UpgradeConfig.GetValue(upgrade.Id, level + 1)))
		row.Button.Text = NumberFormat.Money(cost)
		local cash = player:GetAttribute("Cash")
		local affordable = type(cash) == "number" and cash >= cost
		row.Button.BackgroundColor3 = if affordable then Color3.fromRGB(60, 190, 90) else Color3.fromRGB(120, 120, 135)
		row.Button.AutoButtonColor = affordable
	else
		row.Info.Text = string.format("Lv %d/%d   %s", level, #upgrade.Values, formatValue(upgrade, current))
		row.Button.Text = "MAX"
		row.Button.BackgroundColor3 = Color3.fromRGB(240, 170, 40)
		row.Button.AutoButtonColor = false
	end
end

local function refreshAll()
	for _, upgrade in UpgradeConfig.List do
		refreshRow(upgrade)
	end
end

function UpgradeController.Open()
	if window then
		refreshAll()
		window.Visible = true
	end
end

function UpgradeController.Close()
	if window then
		window.Visible = false
	end
end

function UpgradeController.Toggle()
	if window then
		if window.Visible then
			UpgradeController.Close()
		else
			UpgradeController.Open()
		end
	end
end

-- Collect Range: wild blob prompts work from further away for this player
local function applyCollectRange()
	local range = player:GetAttribute("CollectRange")
	if type(range) ~= "number" then
		return
	end
	local map = workspace:FindFirstChild("Map")
	local wild = map and map:FindFirstChild("WildBlobs")
	if wild then
		for _, prompt in wild:GetDescendants() do
			if prompt:IsA("ProximityPrompt") and prompt.Name == "CollectPrompt" then
				prompt.MaxActivationDistance = range
			end
		end
	end
end

function UpgradeController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Upgrades"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")

	local list = UpgradeConfig.List
	local frame = Instance.new("Frame")
	frame.Name = "Window"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.47)
	frame.Size = UDim2.fromOffset(460, 62 + #list * (ROW_HEIGHT + 8) + 8)
	frame.BackgroundColor3 = Color3.fromRGB(40, 35, 65)
	frame.Visible = false
	corner(frame, 18)
	stroke(frame, 4)
	frame.Parent = gui
	window = frame

	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local function rescale()
		local camera = workspace.CurrentCamera
		local size = if camera then camera.ViewportSize else Vector2.new(1000, 800)
		scale.Scale = math.clamp(math.min((size.X - 20) / 480, (size.Y - 40) / frame.Size.Y.Offset), 0.5, 1)
	end
	rescale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end

	text(frame, "⬆️ UPGRADES", UDim2.fromOffset(0, 12), UDim2.new(1, 0, 0, 34), 28, Color3.fromRGB(255, 220, 120))

	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -10, 0, 10)
	close.Size = UDim2.fromOffset(36, 36)
	close.BackgroundColor3 = Color3.fromRGB(230, 80, 80)
	close.Font = FONT
	close.TextSize = 22
	close.TextColor3 = Color3.new(1, 1, 1)
	close.Text = "X"
	corner(close, 10)
	stroke(close, 2)
	close.Parent = frame
	close.Activated:Connect(UpgradeController.Close)

	local busy = false
	for index, upgrade in list do
		local row = Instance.new("Frame")
		row.Name = upgrade.Id
		row.Position = UDim2.fromOffset(12, 58 + (index - 1) * (ROW_HEIGHT + 8))
		row.Size = UDim2.new(1, -24, 0, ROW_HEIGHT)
		row.BackgroundColor3 = Color3.fromRGB(60, 55, 90)
		corner(row, 12)
		row.Parent = frame

		text(row, upgrade.Icon .. " " .. upgrade.Name, UDim2.fromOffset(12, 4), UDim2.new(1, -150, 0, 24), 20, Color3.new(1, 1, 1), Enum.TextXAlignment.Left)
		local info = text(row, "", UDim2.fromOffset(12, 28), UDim2.new(1, -150, 0, 18), 15, Color3.fromRGB(200, 255, 200), Enum.TextXAlignment.Left)
		text(row, upgrade.Description, UDim2.fromOffset(12, 45), UDim2.new(1, -150, 0, 15), 12, Color3.fromRGB(200, 200, 220), Enum.TextXAlignment.Left)

		local button = Instance.new("TextButton")
		button.Name = "Buy"
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -10, 0.5, 0)
		button.Size = UDim2.fromOffset(120, 44)
		button.Font = FONT
		button.TextSize = 22
		button.TextColor3 = Color3.new(1, 1, 1)
		corner(button, 12)
		stroke(button, 2)
		button.Parent = row
		button.Activated:Connect(function()
			if busy then
				return
			end
			busy = true
			local ok, result = pcall(BuyUpgradeRemote.InvokeServer, BuyUpgradeRemote, upgrade.Id)
			busy = false
			if not ok or type(result) ~= "table" then
				NotificationController.Show("Couldn't buy that. Try again.", Color3.fromRGB(255, 120, 120))
			elseif not result.Ok and result.Reason then
				NotificationController.Show(tostring(result.Reason), Color3.fromRGB(255, 120, 120))
			end
			refreshAll()
		end)
		rows[upgrade.Id] = { Info = info, Button = button }
		player:GetAttributeChangedSignal("Upgrade_" .. upgrade.Id):Connect(function()
			refreshRow(upgrade)
		end)
	end
	refreshAll()
	player:GetAttributeChangedSignal("Cash"):Connect(function()
		if frame.Visible then
			refreshAll()
		end
	end)

	-- The gold pad on your own plot opens the window
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name ~= "UpgradesPrompt" then
			return
		end
		local plot = prompt:FindFirstAncestorOfClass("Model")
		if plot and plot:GetAttribute("OwnerUserId") == player.UserId then
			UpgradeController.Open()
		end
	end)

	-- Collect Range
	applyCollectRange()
	player:GetAttributeChangedSignal("CollectRange"):Connect(applyCollectRange)
	task.spawn(function()
		local map = workspace:WaitForChild("Map")
		local wild = map:WaitForChild("WildBlobs", 30)
		if wild then
			applyCollectRange()
			wild.DescendantAdded:Connect(function(descendant)
				if descendant:IsA("ProximityPrompt") and descendant.Name == "CollectPrompt" then
					local range = player:GetAttribute("CollectRange")
					if type(range) == "number" then
						descendant.MaxActivationDistance = range
					end
				end
			end)
		end
	end)
end

return UpgradeController
]==])

-- The gold pad on each plot becomes the UPGRADES pad
local map = workspace:FindFirstChild("Map")
local plots = map and map:FindFirstChild("Plots")
if plots then
	for _, plot in plots:GetChildren() do
		local pad = plot:FindFirstChild("BuyButton")
		if pad and pad:IsA("BasePart") then
			pad.Color = Color3.fromRGB(255, 190, 40)
			pad:SetAttribute("Price", nil)
			local gui = pad:FindFirstChild("PriceGui")
			local label = gui and gui:FindFirstChildWhichIsA("TextLabel")
			if label then
				label.Text = "UPGRADES\nSanctuary"
				label.TextColor3 = Color3.fromRGB(255, 220, 120)
			end
		end
	end
end

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
print(TAG, "Done! Press Play to test.")
