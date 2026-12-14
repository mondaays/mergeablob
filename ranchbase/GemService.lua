-- GemService (ModuleScript)
-- Location: ServerScriptService > Server > Services > GemService
-- Ranch Phase 4: Blob Gems. Fed blobs drop gems into their pen's gem basket
-- (one basket at the east end of each pen). Collect a basket (prompt, or
-- "Collect all" in the Food & Gems panel) to move its gems into your gem
-- bag, then sell the bag for cash. Gems are kept per species; a gem's cash
-- value is GemConfig.ValueOf(species).
-- Remotes > GemAction (RemoteFunction):
--   { Action = "GetState" } -> { Total, Value, Piles = { count per pen } }
--   { Action = "CollectAll" } / { Action = "Collect", Pen = n }
--   { Action = "SellAll" }

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GemConfig = require(Shared:WaitForChild("GemConfig"))
local HabitatConfig = require(Shared:WaitForChild("HabitatConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))
local NumberFormat = require(Shared:WaitForChild("Modules"):WaitForChild("NumberFormat"))

local Services = script.Parent
local PlotService = require(Services:WaitForChild("PlotService"))
local CurrencyService = require(Services:WaitForChild("CurrencyService"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local NotifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent

local GemService = {}

type Bag = { [string]: number } -- species id -> gem count
type State = { Bag: Bag, Piles: { Bag } }

local states: { [Player]: State } = {}
local lastAction: { [Player]: number } = {}
local capacityConnections: { [Player]: RBXScriptConnection } = {}

-- Called with (player, pen, basketPart) for each basket built (FeedingService
-- adds its "Feed pen" prompt here)
GemService.OnBasketBuilt = nil :: ((Player, number, BasePart) -> ())?

-- Called with (player, cashEarned) after a sale (quests and stats can hook in)
GemService.OnSold = nil :: ((Player, number) -> ())?

-- Ranch Phase 9 (Workshop): gem sale multiplier and basket size per player
GemService.SellMultiplier = nil :: ((Player) -> number)?
GemService.PileCap = nil :: ((Player) -> number)?

local function notify(player: Player, text: string, color: Color3?)
	NotifyRemote:FireClient(player, text, color)
end

local function count(bag: Bag): number
	local n = 0
	for _, c in bag do
		n += c
	end
	return n
end

local function value(bag: Bag): number
	local v = 0
	for species, c in bag do
		v += GemConfig.ValueOf(species) * c
	end
	return v
end

local function sync(player: Player)
	local state = states[player]
	if not state then
		return
	end
	player:SetAttribute("Gems", count(state.Bag))
	player:SetAttribute("GemValue", value(state.Bag))
	local waiting = 0
	for _, pile in state.Piles do
		waiting += count(pile)
	end
	player:SetAttribute("GemsInPens", waiting)
end

----------------------------------------------------------------------
-- Gem baskets (one per pen)
----------------------------------------------------------------------

local function basketFolder(plot: Model): Folder
	local folder = plot:FindFirstChild("GemBaskets")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "GemBaskets"
		folder.Parent = plot
	end
	return folder :: Folder
end

local function updateBasket(player: Player, pen: number)
	local plot = PlotService.GetPlot(player)
	local state = states[player]
	if not (plot and state) then
		return
	end
	local basket = basketFolder(plot):FindFirstChild("Basket_" .. pen)
	if not basket then
		return
	end
	local n = count(state.Piles[pen] or {})
	local label = basket:FindFirstChild("Gui") and basket.Gui:FindFirstChild("Label")
	if label then
		label.Text = if n > 0 then "💎 " .. n else "💎"
	end
	-- crystals appear as the pile grows
	for i = 1, 6 do
		local crystal = basket:FindFirstChild("Crystal" .. i)
		if crystal then
			crystal.Transparency = if n >= (i - 1) * 4 + 1 then 0.1 else 1
		end
	end
end

-- Builds a basket at the east end of every unlocked pen. Prompt handlers
-- are set by FeedingService (Feed) and here (Collect).
function GemService.BuildBaskets(player: Player)
	local plot = PlotService.GetPlot(player)
	if not plot then
		return
	end
	local folder = basketFolder(plot)
	folder:ClearAllChildren()
	local pivot = plot:GetPivot()
	local pens = HabitatConfig.PensForCapacity(PlotService.GetCapacity(plot))
	for pen = 1, pens do
		local centre, size = HabitatConfig.PenRect(pen)
		-- front corner of the corral, on the side nearest the ranch's main path
		local side = if centre.X > 0 then -1 else 1
		local at = pivot * CFrame.new(centre.X + side * (size.X / 2 - 2.8), centre.Y + 0.8, centre.Z - size.Y / 2 + 2.8)
		local basket = Instance.new("Part")
		basket.Name = "Basket_" .. pen
		basket.Shape = Enum.PartType.Cylinder
		basket.Size = Vector3.new(1.4, 4, 4)
		basket.CFrame = at * CFrame.Angles(0, 0, math.rad(90))
		basket.Color = Color3.fromRGB(170, 120, 70)
		basket.Material = Enum.Material.WoodPlanks
		basket.Anchored = true
		basket.CanCollide = false
		basket:SetAttribute("Pen", pen)
		basket.Parent = folder
		for i = 1, 6 do
			local angle = i / 6 * math.pi * 2
			local crystal = Instance.new("Part")
			crystal.Name = "Crystal" .. i
			crystal.Size = Vector3.new(0.6, 1.4, 0.6)
			crystal.CFrame = at * CFrame.new(math.cos(angle) * 1, 1.1, math.sin(angle) * 1) * CFrame.Angles(math.rad(12), angle, 0)
			crystal.Color = Color3.fromHSV((i * 0.13) % 1, 0.45, 1)
			crystal.Material = Enum.Material.Neon
			crystal.Anchored = true
			crystal.CanCollide = false
			crystal.CanQuery = false
			crystal.Transparency = 1
			crystal.Parent = basket
		end
		local gui = Instance.new("BillboardGui")
		gui.Name = "Gui"
		gui.Size = UDim2.fromOffset(90, 34)
		gui.StudsOffset = Vector3.new(0, 3.5, 0)
		gui.MaxDistance = 90
		gui.Adornee = basket
		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextColor3 = Color3.fromRGB(190, 240, 255)
		label.Text = "💎"
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Parent = label
		label.Parent = gui
		gui.Parent = basket

		local collect = Instance.new("ProximityPrompt")
		collect.Name = "CollectPrompt"
		collect.ActionText = "Collect gems"
		collect.ObjectText = "Corral " .. pen
		collect.KeyboardKeyCode = Enum.KeyCode.E
		collect.HoldDuration = 0
		collect.MaxActivationDistance = 12
		collect.RequiresLineOfSight = false
		collect.Parent = basket
		collect.Triggered:Connect(function(who)
			if who == player then
				GemService.Collect(player, pen)
			end
		end)
		if GemService.OnBasketBuilt then
			GemService.OnBasketBuilt(player, pen, basket)
		end
		updateBasket(player, pen)
	end
end

----------------------------------------------------------------------
-- API
----------------------------------------------------------------------

-- Adds gems from a meal to a pen's basket
function GemService.AddToPile(player: Player, pen: number, speciesId: string, amount: number)
	local state = states[player]
	if not state or amount <= 0 then
		return
	end
	local pile = state.Piles[pen]
	if not pile then
		pile = {}
		state.Piles[pen] = pile
	end
	if count(pile) >= (if GemService.PileCap then GemService.PileCap(player) else GemConfig.MaxPile) then
		return
	end
	pile[speciesId] = (pile[speciesId] or 0) + amount
	updateBasket(player, pen)
	sync(player)
end

-- Moves a pen's gems into the player's gem bag. Returns how many moved.
function GemService.Collect(player: Player, pen: number, quiet: boolean?): number
	local state = states[player]
	local pile = state and state.Piles[pen]
	if not pile then
		return 0
	end
	local moved = 0
	for species, c in pile do
		state.Bag[species] = (state.Bag[species] or 0) + c
		moved += c
	end
	state.Piles[pen] = {}
	updateBasket(player, pen)
	sync(player)
	if moved > 0 and not quiet then
		notify(player, string.format("💎 Collected %d gem%s from corral %d!", moved, if moved == 1 then "" else "s", pen), Color3.fromRGB(150, 230, 255))
	end
	return moved
end

function GemService.CollectAll(player: Player, quiet: boolean?): number
	local total = 0
	for pen = 1, HabitatConfig.PenCount do
		local state = states[player]
		if state and state.Piles[pen] and count(state.Piles[pen]) > 0 then
			total += GemService.Collect(player, pen, quiet)
		end
	end
	return total
end

-- Sells every gem in the bag. Returns cash earned. `rate` (Auto Seller) pays a
-- share of the value and stays quiet when the bag is empty.
function GemService.SellAll(player: Player, rate: number?): number
	local state = states[player]
	if not state then
		return 0
	end
	local cash = math.floor(value(state.Bag) * (rate or 1) * (if GemService.SellMultiplier then GemService.SellMultiplier(player) else 1) + 0.5)
	local n = count(state.Bag)
	if n == 0 then
		if rate then
			return 0
		end
		notify(player, "Your gem bag is empty. Feed your blobs and collect their gems!", Color3.fromRGB(255, 200, 120))
		return 0
	end
	state.Bag = {}
	CurrencyService.Add(player, cash)
	sync(player)
	notify(player, string.format("💰 Sold %d gem%s for %s!", n, if n == 1 then "" else "s", NumberFormat.Money(cash)), Color3.fromRGB(120, 255, 140))
	if GemService.OnSold then
		GemService.OnSold(player, cash)
	end
	return cash
end

-- Ranch Phase 5 (Gem Fusion): gems of one species in the bag
function GemService.GetCount(player: Player, species: string): number
	local state = states[player]
	return if state then state.Bag[species] or 0 else 0
end

-- A copy of the gem bag (species id -> count)
function GemService.GetBag(player: Player): { [string]: number }
	local state = states[player]
	return if state then table.clone(state.Bag) else {}
end

-- Takes gems out of the bag. Returns false (and takes nothing) if there aren't enough.
function GemService.Spend(player: Player, species: string, amount: number): boolean
	local state = states[player]
	if not state or amount <= 0 or (state.Bag[species] or 0) < amount then
		return false
	end
	local left = state.Bag[species] - amount
	state.Bag[species] = if left > 0 then left else nil
	sync(player)
	return true
end

function GemService.GetState(player: Player)
	local state = states[player]
	if not state then
		return { Ok = false }
	end
	local piles = {}
	for pen = 1, HabitatConfig.PenCount do
		piles[pen] = count(state.Piles[pen] or {})
	end
	-- top gem kinds in the bag, for the panel
	local kinds = {}
	for species, c in state.Bag do
		local data = RecipeBook.GetSpecies(species)
		table.insert(kinds, { Name = data and data.Name or species, Emoji = data and data.Emoji or "💎", Count = c, Value = GemConfig.ValueOf(species) * c })
	end
	table.sort(kinds, function(a, b)
		return a.Value > b.Value
	end)
	while #kinds > 8 do
		table.remove(kinds)
	end
	return { Ok = true, Total = count(state.Bag), Value = value(state.Bag), Piles = piles, Kinds = kinds }
end

local function onAction(player: Player, request: any)
	if type(request) ~= "table" then
		return { Ok = false }
	end
	if request.Action ~= "GetState" then
		local now = os.clock()
		if lastAction[player] and now - lastAction[player] < 0.3 then
			return GemService.GetState(player)
		end
		lastAction[player] = now
	end
	if request.Action == "CollectAll" then
		GemService.CollectAll(player)
	elseif request.Action == "Collect" and type(request.Pen) == "number" then
		GemService.Collect(player, math.floor(request.Pen))
	elseif request.Action == "SellAll" then
		GemService.SellAll(player)
	end
	return GemService.GetState(player)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local function cleanBag(raw: any): Bag
	local bag = {}
	if type(raw) == "table" then
		for species, c in raw do
			if type(species) == "string" and RecipeBook.IsValid(species) and type(c) == "number" and c > 0 and c == c then
				bag[species] = math.floor(math.min(c, 1e9))
			end
		end
	end
	return bag
end

function GemService.Init()
	local remote = Remotes:FindFirstChild("GemAction")
	if not remote then
		remote = Instance.new("RemoteFunction")
		remote.Name = "GemAction"
		remote.Parent = Remotes
	end
	(remote :: RemoteFunction).OnServerInvoke = onAction
end

-- saved = { Bag = {...}, Piles = { {...}, ... } }
function GemService.InitPlayer(player: Player, saved: any)
	local state: State = { Bag = {}, Piles = {} }
	if type(saved) == "table" then
		state.Bag = cleanBag(saved.Bag)
		if type(saved.Piles) == "table" then
			local oldLayout = saved.Layout ~= HabitatConfig.Layout
			for pen = 1, HabitatConfig.PenCount do
				if oldLayout then
					-- old save: pen k's pile goes to corral 2k-1
					state.Piles[pen] = if pen % 2 == 1 then cleanBag(saved.Piles[(pen + 1) / 2]) else {}
				else
					state.Piles[pen] = cleanBag(saved.Piles[pen])
				end
			end
		end
	end
	states[player] = state
	GemService.BuildBaskets(player)
	sync(player)
	local plot = PlotService.GetPlot(player)
	if plot then
		capacityConnections[player] = plot:GetAttributeChangedSignal("Capacity"):Connect(function()
			if states[player] == state then
				GemService.BuildBaskets(player)
			end
		end)
	end
end

function GemService.Serialize(player: Player)
	local state = states[player]
	if not state then
		return nil
	end
	local piles = {}
	for pen = 1, HabitatConfig.PenCount do
		piles[pen] = table.clone(state.Piles[pen] or {})
	end
	return { Bag = table.clone(state.Bag), Piles = piles, Layout = HabitatConfig.Layout }
end

function GemService.ClearPlayer(player: Player)
	local plot = PlotService.GetPlot(player)
	local folder = plot and plot:FindFirstChild("GemBaskets")
	if folder then
		folder:ClearAllChildren()
	end
	if capacityConnections[player] then
		capacityConnections[player]:Disconnect()
		capacityConnections[player] = nil
	end
	states[player] = nil
	lastAction[player] = nil
end

return GemService
