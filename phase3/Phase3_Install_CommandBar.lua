--[[
	Merge a Blob — Phase 3 installer: cash, buying, the Fusion Lab and passive income
	HOW TO USE: View > Command Bar, paste ALL of this, press Enter (edit mode, not Play).
	Needs Phases 1 and 2 installed first. Safe to run again.

	It creates or REPLACES these scripts:
	  ReplicatedStorage > Shared > Modules > NumberFormat
	  ServerScriptService > Server > Services > CurrencyService, IncomeService, ShopService, FusionService
	  ServerScriptService > Server > GameServer
	  StarterPlayerScripts > Client > Controllers > HudController, FusionController
	  StarterPlayerScripts > Client > ClientMain
	It also creates the remotes BuyBlob (RemoteEvent), PreviewFusion and Fuse (RemoteFunctions).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ScriptEditorService = game:GetService("ScriptEditorService")

local TAG = "[Merge a Blob Phase 3]"

local function need(parent: Instance?, name: string): Instance
	local child = parent and parent:FindFirstChild(name)
	assert(child, TAG .. " Missing " .. name .. ". Install Phases 1 and 2 first.")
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

local function remote(parent: Instance, className: string, name: string)
	if not parent:FindFirstChild(name) then
		local r = Instance.new(className)
		r.Name = name
		r.Parent = parent
		print(TAG, "Created", r:GetFullName())
	end
end

local shared = need(ReplicatedStorage, "Shared")
local modules = need(shared, "Modules")
local server = need(ServerScriptService, "Server")
local services = need(server, "Services")
local client = need(StarterPlayer:FindFirstChildOfClass("StarterPlayerScripts"), "Client")
local controllers = need(client, "Controllers")
local remotes = need(ReplicatedStorage, "Remotes")
need(services, "FusionService")

local recording = ChangeHistoryService:TryBeginRecording("Install Merge a Blob Phase 3")

remote(remotes, "RemoteEvent", "BuyBlob")
remote(remotes, "RemoteFunction", "PreviewFusion")
remote(remotes, "RemoteFunction", "Fuse")

writeScript(modules, "ModuleScript", "NumberFormat", [==[
-- NumberFormat (ModuleScript)
-- Location: ReplicatedStorage > Shared > Modules > NumberFormat
-- Short, readable money numbers: 950 -> "950", 12500 -> "12.5K", 3400000 -> "3.4M".

local NumberFormat = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

function NumberFormat.Short(value: number): string
	if value ~= value then
		return "0" -- NaN
	end
	local negative = value < 0
	value = math.abs(value)
	local index = 1
	while value >= 1000 and index < #SUFFIXES do
		value /= 1000
		index += 1
	end
	local text
	if index == 1 then
		text = tostring(math.floor(value))
	elseif value >= 100 then
		text = string.format("%d", math.floor(value))
	else
		text = string.format("%.1f", math.floor(value * 10) / 10):gsub("%.0$", "")
	end
	return (if negative then "-" else "") .. text .. SUFFIXES[index]
end

-- "$12.5K"
function NumberFormat.Money(value: number): string
	return "$" .. NumberFormat.Short(value)
end

return NumberFormat
]==])
writeScript(services, "ModuleScript", "CurrencyService", [==[
-- CurrencyService (ModuleScript)
-- Location: ServerScriptService > Server > Services > CurrencyService
-- Each player's cash. Only the server changes it. Shown on the leaderboard
-- (leaderstats > Cash) and as the player attribute "Cash" for the HUD.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EconomyConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("EconomyConfig"))

local CurrencyService = {}

local cashByPlayer: { [Player]: number } = {}

local function sync(player: Player)
	local cash = cashByPlayer[player] or 0
	player:SetAttribute("Cash", cash)
	local leaderstats = player:FindFirstChild("leaderstats")
	local value = leaderstats and leaderstats:FindFirstChild("Cash")
	if value and value:IsA("NumberValue") then
		value.Value = math.floor(cash)
	end
end

-- Sets up a joining player's cash. Phase 5 passes in their saved cash.
function CurrencyService.InitPlayer(player: Player, savedCash: number?)
	local leaderstats = player:FindFirstChild("leaderstats") or Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	if not leaderstats:FindFirstChild("Cash") then
		local value = Instance.new("NumberValue")
		value.Name = "Cash"
		value.Parent = leaderstats
	end
	leaderstats.Parent = player

	local start = if type(savedCash) == "number" and savedCash == savedCash then savedCash else EconomyConfig.StartingCash
	cashByPlayer[player] = math.max(start, 0)
	sync(player)
end

function CurrencyService.Get(player: Player): number
	return cashByPlayer[player] or 0
end

-- Gives cash. amount must be a positive number.
function CurrencyService.Add(player: Player, amount: number)
	if cashByPlayer[player] == nil or type(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return
	end
	cashByPlayer[player] += amount
	sync(player)
end

-- Takes cash if the player has enough. Returns true if it was taken.
function CurrencyService.TrySpend(player: Player, amount: number): boolean
	local cash = cashByPlayer[player]
	if cash == nil or type(amount) ~= "number" or amount ~= amount or amount < 0 or cash < amount then
		return false
	end
	cashByPlayer[player] = cash - amount
	sync(player)
	return true
end

function CurrencyService.ClearPlayer(player: Player)
	cashByPlayer[player] = nil
end

return CurrencyService
]==])
writeScript(services, "ModuleScript", "IncomeService", [==[
-- IncomeService (ModuleScript)
-- Location: ServerScriptService > Server > Services > IncomeService
-- Every blob on a plot earns its species' income per second, times its
-- mutation multiplier (and later the rebirth bonus). Paid once a second.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyConfig = require(Shared:WaitForChild("EconomyConfig"))
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))

local BlobService = require(script.Parent:WaitForChild("BlobService"))
local CurrencyService = require(script.Parent:WaitForChild("CurrencyService"))

local IncomeService = {}

local running = false

-- Income of one blob per second
function IncomeService.GetBlobIncome(speciesId: string, mutation: string?): number
	local species = RecipeBook.GetSpecies(speciesId)
	if not species then
		return 0
	end
	return species.Income * MutationConfig.GetMultiplier(mutation)
end

-- A player's total income per second
function IncomeService.GetIncome(player: Player): number
	local total = 0
	for _, record in BlobService.GetBlobs(player) do
		total += IncomeService.GetBlobIncome(record.Species, record.Mutation)
	end
	local rebirths = player:GetAttribute("Rebirths")
	return total * EconomyConfig.GetRebirthMultiplier(if type(rebirths) == "number" then rebirths else 0)
end

function IncomeService.Start()
	if running then
		return
	end
	running = true
	task.spawn(function()
		while running do
			local tick = EconomyConfig.IncomeTickSeconds
			task.wait(tick)
			for _, player in Players:GetPlayers() do
				local income = IncomeService.GetIncome(player)
				player:SetAttribute("IncomePerSecond", income)
				if income > 0 then
					CurrencyService.Add(player, income * tick)
				end
			end
		end
	end)
end

return IncomeService
]==])
writeScript(services, "ModuleScript", "ShopService", [==[
-- ShopService (ModuleScript)
-- Location: ServerScriptService > Server > Services > ShopService
-- Buying blobs. Players buy from the green BUY BLOB pad on their own plot
-- or the Buy Blob button on screen (Remotes > BuyBlob). Each purchase gives
-- a random species from the wild spawn pool, using the same rarity odds.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local EconomyConfig = require(Shared:WaitForChild("EconomyConfig"))
local SpawnConfig = require(Shared:WaitForChild("SpawnConfig"))
local Modules = Shared:WaitForChild("Modules")
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))
local NumberFormat = require(Modules:WaitForChild("NumberFormat"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local NotifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent
local BuyBlobRemote = Remotes:WaitForChild("BuyBlob") :: RemoteEvent

local Services = script.Parent
local PlotService = require(Services:WaitForChild("PlotService"))
local BlobService = require(Services:WaitForChild("BlobService"))
local CurrencyService = require(Services:WaitForChild("CurrencyService"))

local ShopService = {}

local RED = Color3.fromRGB(255, 120, 120)
local rng = Random.new()
local lastRequest: { [Player]: number } = {}

local function notify(player: Player, text: string, color: Color3?)
	NotifyRemote:FireClient(player, text, color)
end

-- Buys one blob for the player. Returns true, or false and a reason.
function ShopService.BuyBlob(player: Player): (boolean, string?)
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < EconomyConfig.RequestCooldown then
		return false, nil -- too fast: ignore quietly
	end
	lastRequest[player] = now

	if not PlotService.GetPlot(player) then
		return false, "You don't have a plot yet"
	end
	if not BlobService.GetFreeSlotIndex(player) then
		return false, "Your plot is full! Fuse blobs to make room."
	end
	local price = EconomyConfig.BlobPrice
	if not CurrencyService.TrySpend(player, price) then
		return false, "Not enough cash! A blob costs " .. NumberFormat.Money(price) .. "."
	end

	local speciesId = SpawnConfig.RollSpecies(rng)
	local record, problem = BlobService.SpawnBlob(player, speciesId)
	if not record then
		CurrencyService.Add(player, price) -- refund
		return false, problem
	end
	local species = RecipeBook.GetSpecies(speciesId)
	if species then
		notify(player, "You bought a " .. species.Name .. "! " .. species.Emoji, BlobConfig.Rarities[species.Rarity].Color)
	end
	return true, nil
end

local function tryBuy(player: Player)
	local ok, problem = ShopService.BuyBlob(player)
	if not ok and problem then
		notify(player, problem, RED)
	end
end

local function setUpPad(plot: Model)
	local pad = plot:FindFirstChild("BuyButton")
	if not (pad and pad:IsA("BasePart")) or pad:FindFirstChild("BuyPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BuyPrompt"
	prompt.ActionText = "Buy Blob"
	prompt.ObjectText = NumberFormat.Money(EconomyConfig.BlobPrice)
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = pad
	prompt.Triggered:Connect(function(player)
		if PlotService.GetPlot(player) ~= plot then
			notify(player, "This isn't your plot! Use the pad on your own plot.", RED)
			return
		end
		tryBuy(player)
	end)
end

function ShopService.Init()
	for _, plot in PlotService.GetAllPlots() do
		setUpPad(plot)
	end
	BuyBlobRemote.OnServerEvent:Connect(tryBuy)
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return ShopService
]==])
writeScript(services, "ModuleScript", "FusionService", [==[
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
	local mutation = MutationConfig.Roll(rng)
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
]==])
writeScript(server, "Script", "GameServer", [==[
-- GameServer (Script)
-- Location: ServerScriptService > Server > GameServer
-- Starts the server side of the game and handles players joining and leaving.
-- Now: plots, wild blobs, discovery, cash, buying, the Fusion Lab and income.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local EconomyConfig = require(Shared:WaitForChild("EconomyConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))

local Services = script.Parent:WaitForChild("Services")
local PlotService = require(Services:WaitForChild("PlotService"))
local BlobService = require(Services:WaitForChild("BlobService"))
local DiscoveryService = require(Services:WaitForChild("DiscoveryService"))
local WildBlobService = require(Services:WaitForChild("WildBlobService"))
local FusionService = require(Services:WaitForChild("FusionService"))
local CurrencyService = require(Services:WaitForChild("CurrencyService"))
local IncomeService = require(Services:WaitForChild("IncomeService"))
local ShopService = require(Services:WaitForChild("ShopService"))

local TAG = "[Merge a Blob]"

-- TESTING ONLY (Studio): give every new player one of each of the 16
-- prototype species, so you can try fusions straight away.
local DEBUG_GIVE_PROTOTYPE_SPECIES = false

-- Run the recipe tests every time you press Play in Studio
if RunService:IsStudio() then
	local tests = script.Parent:FindFirstChild("Tests")
	local recipeTests = tests and tests:FindFirstChild("RecipeTests")
	if recipeTests then
		task.spawn(function()
			require(recipeTests).Run()
		end)
	end
end

PlotService.Init()
WildBlobService.Init()
ShopService.Init()
FusionService.Init()

local function onPlayerAdded(player: Player)
	local plot = PlotService.AssignPlot(player)
	if not plot then
		warn(TAG, "No free plot for", player.Name)
		player:Kick("Sorry, this server is full. Please join another server.")
		return
	end
	CurrencyService.InitPlayer(player) -- Phase 5 passes in saved cash
	DiscoveryService.InitPlayer(player)

	-- Phase 5 will load saved blobs here. New players start with
	-- EconomyConfig.StartingBlobs (empty by default: they catch wild blobs instead).
	local starting = EconomyConfig.StartingBlobs
	if DEBUG_GIVE_PROTOTYPE_SPECIES and RunService:IsStudio() then
		starting = BlobConfig.PrototypeSpecies
	end
	for _, speciesId in starting do
		if type(speciesId) == "string" then
			local _, problem = BlobService.SpawnBlob(player, speciesId)
			if problem then
				warn(TAG, "Could not give", player.Name, speciesId, problem)
			end
		end
	end

	print(TAG, string.format("%s owns %s with %d blob(s) and $%d.", player.Name, plot.Name, BlobService.CountBlobs(player), CurrencyService.Get(player)))
end

local function onPlayerRemoving(player: Player)
	BlobService.ClearPlayer(player)
	DiscoveryService.ClearPlayer(player)
	CurrencyService.ClearPlayer(player)
	PlotService.ReleasePlot(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
-- Players who joined before this script finished loading (common in Studio)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

WildBlobService.Start()
IncomeService.Start()

print(
	TAG,
	string.format(
		"Server ready: %d plots, %d foundation species, %d fusion recipes, %d wild blobs.",
		#PlotService.GetAllPlots(),
		#RecipeBook.GetFoundations(),
		RecipeBook.CountRecipes(),
		WildBlobService.Count()
	)
)
]==])
writeScript(controllers, "ModuleScript", "HudController", [==[
-- HudController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > HudController
-- A simple on-screen panel: cash, income per second, discoveries and title,
-- and a Buy Blob button. Phase 4 replaces it with the full main UI.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyConfig = require(Shared:WaitForChild("EconomyConfig"))
local Modules = Shared:WaitForChild("Modules")
local NumberFormat = require(Modules:WaitForChild("NumberFormat"))
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))
local BuyBlobRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BuyBlob") :: RemoteEvent

local HudController = {}

local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local DARK = Color3.fromRGB(25, 25, 35)

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number, color: Color3?)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = color or DARK
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = parent
end

local function label(parent: Instance, name: string, y: number, h: number, size: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position = UDim2.new(0, 14, 0, y)
	l.Size = UDim2.new(1, -28, 0, h)
	l.Font = FONT
	l.TextSize = size
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextColor3 = color
	stroke(l, 2)
	l.Parent = parent
	return l
end

function HudController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")

	local panel = Instance.new("Frame")
	panel.Name = "Stats"
	panel.AnchorPoint = Vector2.new(0, 0.5)
	panel.Position = UDim2.new(0, 12, 0.42, 0)
	panel.Size = UDim2.fromOffset(230, 176)
	panel.BackgroundColor3 = Color3.fromRGB(40, 40, 60)
	panel.BackgroundTransparency = 0.25
	corner(panel, 16)
	stroke(panel, 3)
	panel.Parent = gui

	-- Smaller on small screens (phones)
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function rescale()
		local camera = workspace.CurrentCamera
		local shortest = if camera then math.min(camera.ViewportSize.X, camera.ViewportSize.Y) else 800
		scale.Scale = math.clamp(shortest / 700, 0.65, 1)
	end
	rescale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end

	local cash = label(panel, "Cash", 10, 34, 30, Color3.fromRGB(120, 255, 120))
	local income = label(panel, "Income", 44, 22, 18, Color3.fromRGB(200, 255, 200))
	local discoveries = label(panel, "Discoveries", 70, 22, 17, Color3.fromRGB(255, 230, 140))
	local title = label(panel, "Title", 92, 22, 17, Color3.fromRGB(255, 200, 255))

	local buy = Instance.new("TextButton")
	buy.Name = "BuyBlob"
	buy.Position = UDim2.new(0, 12, 0, 122)
	buy.Size = UDim2.new(1, -24, 0, 44)
	buy.BackgroundColor3 = Color3.fromRGB(70, 200, 90)
	buy.Font = FONT
	buy.TextSize = 22
	buy.TextColor3 = Color3.new(1, 1, 1)
	buy.Text = "BUY BLOB  " .. NumberFormat.Money(EconomyConfig.BlobPrice)
	buy.AutoButtonColor = true
	corner(buy, 12)
	stroke(buy, 2)
	buy.Parent = panel
	buy.Activated:Connect(function()
		BuyBlobRemote:FireServer()
	end)

	local totalSpecies = RecipeBook.CountSpecies()
	local function refresh()
		local c = player:GetAttribute("Cash")
		local i = player:GetAttribute("IncomePerSecond")
		cash.Text = "💰 " .. NumberFormat.Money(if type(c) == "number" then c else 0)
		income.Text = "+" .. NumberFormat.Money(if type(i) == "number" then i else 0) .. " / sec"
		local d = player:GetAttribute("Discoveries")
		discoveries.Text = string.format("📖 %d / %d species", if type(d) == "number" then d else 0, totalSpecies)
		local t = player:GetAttribute("DiscoveryTitle")
		title.Text = "🏅 " .. (if type(t) == "string" then t else "Blob Beginner")
	end
	refresh()
	for _, name in { "Cash", "IncomePerSecond", "Discoveries", "DiscoveryTitle" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
end

return HudController
]==])
writeScript(controllers, "ModuleScript", "FusionController", [==[
-- FusionController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > FusionController
-- The Fusion Lab. Click or tap two blobs on your own plot to select them;
-- the panel shows what they would make (a mystery if you haven't discovered
-- it yet). Press FUSE! and the server does the rest.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local Modules = Shared:WaitForChild("Modules")
local NumberFormat = require(Modules:WaitForChild("NumberFormat"))
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local PreviewRemote = Remotes:WaitForChild("PreviewFusion") :: RemoteFunction
local FuseRemote = Remotes:WaitForChild("Fuse") :: RemoteFunction

local NotificationController = require(script.Parent:WaitForChild("NotificationController"))

local FusionController = {}

local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local DARK = Color3.fromRGB(25, 25, 35)
local RED = Color3.fromRGB(255, 120, 120)

type Pick = { Model: Model, Slot: number, Highlight: Highlight, Connection: RBXScriptConnection }

local picks: { Pick } = {}
local previewToken = 0
local fusing = false
local ui: { [string]: any } = {}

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

local function text(parent: Instance, name: string, pos: UDim2, size: UDim2, textSize: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Font = FONT
	l.TextSize = textSize
	l.TextColor3 = color
	l.TextWrapped = true
	stroke(l, 2)
	l.Parent = parent
	return l
end

local function button(parent: Instance, name: string, label: string, pos: UDim2, size: UDim2, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Position = pos
	b.Size = size
	b.BackgroundColor3 = color
	b.Font = FONT
	b.TextSize = 22
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = label
	corner(b, 12)
	stroke(b, 2)
	b.Parent = parent
	return b
end

local function myPlot(): Model?
	local map = workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, plot in plots:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			return plot :: Model
		end
	end
	return nil
end

local function speciesLabel(model: Model): string
	local species = RecipeBook.GetSpecies(model:GetAttribute("Species") or "")
	if not species then
		return "?"
	end
	return species.Emoji .. " " .. species.Name
end

local function refresh()
	local a, b = picks[1], picks[2]
	ui.SlotA.Text = if a then speciesLabel(a.Model) else "Tap a blob"
	ui.SlotB.Text = if b then speciesLabel(b.Model) else "Tap another blob"
	ui.Fuse.Visible = a ~= nil and b ~= nil
	ui.Clear.Visible = a ~= nil
	if not (a and b) then
		ui.Result.Text = "Tap two different blobs on your plot to fuse them"
		ui.Result.TextColor3 = Color3.fromRGB(220, 220, 240)
		return
	end

	-- Ask the server what they make
	previewToken += 1
	local token = previewToken
	ui.Result.Text = "..."
	task.spawn(function()
		local ok, info = pcall(PreviewRemote.InvokeServer, PreviewRemote, a.Slot, b.Slot)
		if token ~= previewToken then
			return -- the selection changed meanwhile
		end
		if not ok or type(info) ~= "table" then
			ui.Result.Text = "Couldn't check this fusion"
			ui.Result.TextColor3 = RED
			ui.Fuse.Visible = false
		elseif not info.Ok then
			ui.Result.Text = "✖ " .. tostring(info.Reason)
			ui.Result.TextColor3 = RED
			ui.Fuse.Visible = false
		else
			local rarity = BlobConfig.Rarities[info.Rarity]
			ui.Result.Text = string.format("= %s %s  (%s, %s/sec)", info.Emoji, info.Name, info.Rarity, NumberFormat.Money(info.Income))
			ui.Result.TextColor3 = if rarity then rarity.Color else Color3.new(1, 1, 1)
		end
	end)
end

local function unpick(index: number)
	local pick = table.remove(picks, index)
	if pick then
		pick.Connection:Disconnect()
		pick.Highlight:Destroy()
	end
end

local function clearPicks()
	while #picks > 0 do
		unpick(#picks)
	end
	refresh()
end

local function pick(model: Model)
	for index, existing in picks do
		if existing.Model == model then
			unpick(index) -- tapping a selected blob unselects it
			refresh()
			return
		end
	end
	if #picks >= 2 then
		unpick(2) -- replace the second pick
	end
	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.fromRGB(255, 240, 120)
	highlight.FillTransparency = 0.65
	highlight.OutlineColor = Color3.fromRGB(255, 230, 60)
	highlight.Adornee = model
	highlight.Parent = model
	local entry: Pick = {
		Model = model,
		Slot = model:GetAttribute("SlotIndex"),
		Highlight = highlight,
		Connection = nil :: any,
	}
	entry.Connection = model.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			for index, existing in picks do
				if existing == entry then
					unpick(index)
					refresh()
					break
				end
			end
		end
	end)
	table.insert(picks, entry)
	refresh()
end

-- Finds the player's own blob under a screen position
local function blobAt(screenPosition: Vector2): Model?
	local plot = myPlot()
	local blobs = plot and plot:FindFirstChild("Blobs")
	local camera = workspace.CurrentCamera
	if not (blobs and camera) then
		return nil
	end
	local ray = camera:ScreenPointToRay(screenPosition.X, screenPosition.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { blobs }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
	local model = hit and hit.Instance:FindFirstAncestorOfClass("Model")
	if model and model:GetAttribute("SlotIndex") then
		return model
	end
	return nil
end

local function onTap(screenPosition: Vector2)
	local model = blobAt(screenPosition)
	if model then
		pick(model)
	end
end

local function fuse()
	local a, b = picks[1], picks[2]
	if fusing or not (a and b) then
		return
	end
	fusing = true
	ui.Fuse.Text = "FUSING..."
	local ok, result = pcall(FuseRemote.InvokeServer, FuseRemote, a.Slot, b.Slot)
	fusing = false
	ui.Fuse.Text = "FUSE!"
	if not ok or type(result) ~= "table" then
		NotificationController.Show("Fusion failed. Try again.", RED)
	elseif not result.Ok then
		NotificationController.Show(tostring(result.Reason), RED)
	end
	clearPicks()
end

function FusionController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "FusionLab"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -14)
	panel.Size = UDim2.fromOffset(520, 150)
	panel.BackgroundColor3 = Color3.fromRGB(45, 35, 75)
	panel.BackgroundTransparency = 0.2
	corner(panel, 16)
	stroke(panel, 3)
	panel.Parent = gui

	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function rescale()
		local camera = workspace.CurrentCamera
		local width = if camera then camera.ViewportSize.X else 1000
		scale.Scale = math.clamp((width - 20) / 540, 0.55, 1)
	end
	rescale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end

	text(panel, "Title", UDim2.fromOffset(0, 6), UDim2.new(1, 0, 0, 26), 24, Color3.fromRGB(200, 170, 255)).Text = "🧪 FUSION LAB"
	ui.SlotA = text(panel, "SlotA", UDim2.fromOffset(10, 36), UDim2.new(0.5, -40, 0, 28), 18, Color3.new(1, 1, 1))
	text(panel, "Plus", UDim2.new(0.5, -30, 0, 36), UDim2.fromOffset(60, 28), 24, Color3.fromRGB(255, 230, 120)).Text = "+"
	ui.SlotB = text(panel, "SlotB", UDim2.new(0.5, 30, 0, 36), UDim2.new(0.5, -40, 0, 28), 18, Color3.new(1, 1, 1))
	ui.Result = text(panel, "Result", UDim2.fromOffset(10, 66), UDim2.new(1, -20, 0, 30), 18, Color3.new(1, 1, 1))
	ui.Fuse = button(panel, "Fuse", "FUSE!", UDim2.new(0.5, -150, 1, -48), UDim2.fromOffset(190, 40), Color3.fromRGB(170, 80, 255))
	ui.Clear = button(panel, "Clear", "Clear", UDim2.new(0.5, 50, 1, -48), UDim2.fromOffset(100, 40), Color3.fromRGB(110, 110, 130))
	ui.Fuse.Activated:Connect(fuse)
	ui.Clear.Activated:Connect(clearPicks)
	refresh()

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.UserInputType == Enum.UserInputType.MouseButton1 then
			onTap(Vector2.new(input.Position.X, input.Position.Y))
		end
	end)
	UserInputService.TouchTapInWorld:Connect(function(position, processed)
		if not processed then
			onTap(position)
		end
	end)
end

return FusionController
]==])
writeScript(client, "LocalScript", "ClientMain", [==[
-- ClientMain (LocalScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > ClientMain
-- Starts every client controller. Later phases add the UIController here.

local Controllers = script.Parent:WaitForChild("Controllers")
local BlobAnimator = require(Controllers:WaitForChild("BlobAnimator"))
local NotificationController = require(Controllers:WaitForChild("NotificationController"))
local HudController = require(Controllers:WaitForChild("HudController"))
local FusionController = require(Controllers:WaitForChild("FusionController"))

NotificationController.Start()
BlobAnimator.Start()
HudController.Start()
FusionController.Start()

print("[Merge a Blob] Client ready (Phase 3).")
]==])

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
print(TAG, "Done! Press Play to test.")
