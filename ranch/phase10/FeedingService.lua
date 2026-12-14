-- FeedingService (ModuleScript)
-- Location: ServerScriptService > Server > Services > FeedingService
-- Ranch Phase 4: food and feeding.
--   Food bag: how many of each food the player holds (saved, max 99 each).
--   Food Stand: buy any food for cash (FoodConfig prices).
--   Food Garden: 3 beds at the back of the ranch grow a chosen crop for free
--     (one every 20 s, up to 12 waiting). Prompts: Harvest (E), Change crop (R).
--   Feeding: "Feed pen" at a pen's gem basket (or Feed all in the panel). Each
--     blob whose meal timer is up eats one food of its diet (favourite first)
--     and drops gems in the basket (GemService); favourite food = double gems.
-- Remotes > FoodAction (RemoteFunction):
--   { Action = "GetState" } / { Action = "Buy", Food = id, Amount = 1|10 }
--   { Action = "FeedAll" } / { Action = "FeedPen", Pen = n }
--   { Action = "HarvestAll" } / { Action = "SetCrop", Bed = n, Crop = id }

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FoodConfig = require(Shared:WaitForChild("FoodConfig"))
local MasteryConfig = require(Shared:WaitForChild("MasteryConfig"))
local ExplorationConfig = require(Shared:WaitForChild("ExplorationConfig"))
local GemConfig = require(Shared:WaitForChild("GemConfig"))
local HabitatConfig = require(Shared:WaitForChild("HabitatConfig"))
local SpeciesConfig = require(Shared:WaitForChild("SpeciesConfig"))
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))

local Services = script.Parent
local PlotService = require(Services:WaitForChild("PlotService"))
local BlobService = require(Services:WaitForChild("BlobService"))
local CurrencyService = require(Services:WaitForChild("CurrencyService"))
local GemService = require(Services:WaitForChild("GemService"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local NotifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent

local FeedingService = {}

type Bed = { Crop: string, Last: number }
type State = { Food: { [string]: number }, Beds: { Bed } }

local states: { [Player]: State } = {}
local lastAction: { [Player]: number } = {}

-- Called with (player, record, foodId, gems) after every meal (mastery hooks in)
FeedingService.OnMeal = nil :: ((Player, any, string, number) -> ())?

local GREEN = Color3.fromRGB(150, 255, 150)
local ORANGE = Color3.fromRGB(255, 200, 120)

local function notify(player: Player, text: string, color: Color3?)
	NotifyRemote:FireClient(player, text, color)
end

local function syncFood(player: Player)
	local state = states[player]
	if not state then
		return
	end
	local total = 0
	for _, c in state.Food do
		total += c
	end
	player:SetAttribute("FoodCount", total)
end

----------------------------------------------------------------------
-- Food bag
----------------------------------------------------------------------

function FeedingService.GetFood(player: Player, foodId: string): number
	local state = states[player]
	return state and state.Food[foodId] or 0
end

-- Adds food (capped at MaxPerFood). Returns how many were added.
function FeedingService.AddFood(player: Player, foodId: string, amount: number): number
	local state = states[player]
	if not state or not FoodConfig.Get(foodId) then
		return 0
	end
	local have = state.Food[foodId] or 0
	local added = math.clamp(amount, 0, FoodConfig.MaxPerFood - have)
	if added > 0 then
		state.Food[foodId] = have + added
		syncFood(player)
	end
	return added
end

-- Ranch Phase 8: takes `amount` of one food (Titans). False, and takes nothing, if short.
function FeedingService.TakeFood(player: Player, foodId: string, amount: number): boolean
	local state = states[player]
	local have = state and state.Food[foodId] or 0
	if not state or amount <= 0 or have < amount then
		return false
	end
	state.Food[foodId] = if have - amount > 0 then have - amount else nil
	syncFood(player)
	return true
end

local function takeFood(state: State, foodId: string): boolean
	local have = state.Food[foodId] or 0
	if have <= 0 then
		return false
	end
	state.Food[foodId] = if have == 1 then nil else have - 1
	return true
end

-- The food a blob will eat: its favourite if we have it, else the food of its
-- diet we have most of. nil when none.
-- Ranch Phase 6 (Nursery food costs): how much food of one diet the player has
function FeedingService.CountDiet(player: Player, diet: string): number
	local state = states[player]
	local n = 0
	if state then
		for foodId, c in state.Food do
			local food = FoodConfig.Get(foodId)
			if food and food.Diet == diet then
				n += c
			end
		end
	end
	return n
end

-- Takes `amount` food of one diet (biggest stacks first). False, and takes
-- nothing, if there isn't enough.
function FeedingService.TakeDietFood(player: Player, diet: string, amount: number): boolean
	local state = states[player]
	if not state or FeedingService.CountDiet(player, diet) < amount then
		return false
	end
	local left = amount
	while left > 0 do
		local best, bestCount = nil, 0
		for foodId, c in state.Food do
			local food = FoodConfig.Get(foodId)
			if food and food.Diet == diet and c > bestCount then
				best, bestCount = foodId, c
			end
		end
		if not best then
			break
		end
		local take = math.min(left, bestCount)
		state.Food[best] = if bestCount - take > 0 then bestCount - take else nil
		left -= take
	end
	syncFood(player)
	return true
end

local function chooseFood(state: State, traits: any): (string?, boolean)
	if (state.Food[traits.FavouriteFood] or 0) > 0 then
		return traits.FavouriteFood, true
	end
	local best, bestCount = nil, 0
	for foodId, c in state.Food do
		local food = FoodConfig.Get(foodId)
		if food and food.Diet == traits.Diet and c > bestCount then
			best, bestCount = foodId, c
		end
	end
	return best, false
end

----------------------------------------------------------------------
-- Feeding
----------------------------------------------------------------------

local function mealPop(model: Model?, text: string)
	if not (model and model.PrimaryPart) then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "MealPop"
	gui.Size = UDim2.fromOffset(70, 34)
	gui.StudsOffset = Vector3.new(0, 3.5, 0)
	gui.MaxDistance = 70
	gui.Adornee = model.PrimaryPart
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = text
	label.Parent = gui
	gui.Parent = model
	Debris:AddItem(gui, 1.6)
end

-- Feeds every hungry blob in one pen. Returns meals eaten and hungry blobs
-- that had no food of their diet.
function FeedingService.FeedPen(player: Player, pen: number): (number, number, { [string]: boolean })
	local state = states[player]
	if not state then
		return 0, 0, {}
	end
	local now = os.clock()
	local meals, unfed = 0, 0
	local missingDiets = {}
	local first, last = HabitatConfig.SlotRange(pen)
	for index = first, last do
		local record = BlobService.GetBlob(player, index)
		if not record or (record.NextMeal and now < record.NextMeal) then
			continue
		end
		local traits = SpeciesConfig.Get(record.Species)
		if not traits then
			continue
		end
		local foodId, favourite = chooseFood(state, traits)
		if not foodId or not takeFood(state, foodId) then
			unfed += 1
			missingDiets[traits.Diet] = true
			continue
		end
		record.NextMeal = now + traits.FeedCooldown
		record.Fullness = math.min(100, (record.Fullness or 0) + FoodConfig.Meal.Fullness)
		record.Happiness = math.min(100, (record.Happiness or 70) + FoodConfig.Meal.Happiness)
		local gems = GemConfig.GemsPerMeal(MutationConfig.GetMultiplier(record.Mutation) * MasteryConfig.GemMultiplier(record.Level) * ExplorationConfig.GemMultiplier(player), favourite, record.Happiness)
		GemService.AddToPile(player, pen, record.Species, gems)
		local food = FoodConfig.Get(foodId)
		mealPop(record.Model, (if favourite then "😍" else "😋") .. food.Emoji)
		if record.Model then
			record.Model:SetAttribute("Fullness", math.floor(record.Fullness / 5 + 0.5) * 5)
			record.Model:SetAttribute("Hungry", nil)
		end
		meals += 1
		if FeedingService.OnMeal then
			FeedingService.OnMeal(player, record, foodId, gems)
		end
	end
	syncFood(player)
	return meals, unfed, missingDiets
end

local function feedReport(player: Player, meals: number, unfed: number, missing: { [string]: boolean })
	if meals > 0 then
		notify(player, string.format("🍽️ Fed %d blob%s! Their gems are in the baskets.", meals, if meals == 1 then "" else "s"), GREEN)
	end
	if unfed > 0 then
		local diets = {}
		for diet in missing do
			table.insert(diets, diet)
		end
		table.sort(diets)
		notify(player, string.format("%d hungry blob%s need %s food. Buy some at the Food Stand 🍎", unfed, if unfed == 1 then "" else "s", table.concat(diets, ", ")), ORANGE)
	elseif meals == 0 then
		notify(player, "Nobody is hungry right now. Come back soon!", ORANGE)
	end
end

function FeedingService.FeedAll(player: Player)
	local meals, unfed, missing = 0, 0, {}
	for pen = 1, HabitatConfig.PenCount do
		local m, u, d = FeedingService.FeedPen(player, pen)
		meals += m
		unfed += u
		for diet in d do
			missing[diet] = true
		end
	end
	feedReport(player, meals, unfed, missing)
end

-- Marks hungry blobs (meal timer up) so clients can show it; run every few seconds
local function markHungry(player: Player)
	local now = os.clock()
	for _, record in BlobService.GetBlobs(player) do
		if record.Model then
			local hungry = record.NextMeal == nil or now >= record.NextMeal
			if record.Model:GetAttribute("Hungry") ~= (hungry or nil) then
				record.Model:SetAttribute("Hungry", hungry or nil)
			end
		end
	end
end

----------------------------------------------------------------------
-- Food Garden
----------------------------------------------------------------------

local function bedReady(bed: Bed): number
	local grown = math.floor((os.time() - bed.Last) / FoodConfig.Garden.GrowSeconds)
	return math.clamp(grown, 0, FoodConfig.Garden.MaxStored)
end

local function updateBedLabel(player: Player, index: number)
	local plot = PlotService.GetPlot(player)
	local state = states[player]
	local garden = plot and plot:FindFirstChild("Garden")
	local bedPart = garden and garden:FindFirstChild("Bed_" .. index)
	local bed = state and state.Beds[index]
	if not (bedPart and bed) then
		return
	end
	local food = FoodConfig.Get(bed.Crop)
	local ready = bedReady(bed)
	local label = bedPart:FindFirstChild("Gui") and bedPart.Gui:FindFirstChild("Label")
	if label then
		label.Text = string.format("%s %s  %d/%d", food.Emoji, food.Name, ready, FoodConfig.Garden.MaxStored)
	end
	for i = 1, 6 do
		local sprout = bedPart:FindFirstChild("Sprout" .. i)
		if sprout then
			sprout.Transparency = if ready >= i * 2 - 1 then 0 else 1
		end
	end
	local harvest = bedPart:FindFirstChild("HarvestPrompt")
	if harvest then
		harvest.ObjectText = string.format("%s x%d", food.Name, ready)
	end
end

function FeedingService.Harvest(player: Player, index: number): number
	local state = states[player]
	local bed = state and state.Beds[index]
	if not bed then
		return 0
	end
	local ready = bedReady(bed)
	if ready <= 0 then
		return 0
	end
	local added = FeedingService.AddFood(player, bed.Crop, ready)
	if added > 0 then
		-- keep the part-grown progress for any food that didn't fit
		bed.Last = os.time() - (ready - added) * FoodConfig.Garden.GrowSeconds
		local food = FoodConfig.Get(bed.Crop)
		notify(player, string.format("🌱 Harvested %d %s %s", added, food.Name, food.Emoji), GREEN)
	else
		notify(player, "Your food bag is full of that food!", ORANGE)
	end
	updateBedLabel(player, index)
	return added
end

function FeedingService.SetCrop(player: Player, index: number, crop: string): boolean
	local state = states[player]
	local bed = state and state.Beds[index]
	local food = FoodConfig.Get(crop)
	if not (bed and food and food.Garden) or bed.Crop == crop then
		return false
	end
	FeedingService.Harvest(player, index) -- don't lose what has grown
	bed.Crop = crop
	bed.Last = os.time()
	updateBedLabel(player, index)
	return true
end

local function nextCrop(current: string): string
	local list = FoodConfig.GardenCrops
	for i, id in list do
		if id == current then
			return list[i % #list + 1]
		end
	end
	return list[1]
end

function FeedingService.BuildGarden(player: Player)
	local plot = PlotService.GetPlot(player)
	local state = states[player]
	if not (plot and state) then
		return
	end
	local old = plot:FindFirstChild("Garden")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Garden"
	local pivot = plot:GetPivot()
	for index = 1, FoodConfig.Garden.Beds do
		local x = (index - 2) * 26
		local at = pivot * CFrame.new(x, HabitatConfig.FloorY + 0.3, 43)
		local bed = Instance.new("Part")
		bed.Name = "Bed_" .. index
		bed.Size = Vector3.new(18, 0.8, 6)
		bed.CFrame = at
		bed.Color = Color3.fromRGB(110, 75, 45)
		bed.Material = Enum.Material.Ground
		bed.Anchored = true
		bed.CanCollide = false
		bed.Parent = folder
		for i = 1, 6 do
			local sprout = Instance.new("Part")
			sprout.Name = "Sprout" .. i
			sprout.Shape = Enum.PartType.Ball
			sprout.Size = Vector3.new(1.3, 1.3, 1.3)
			sprout.CFrame = at * CFrame.new(-7.5 + (i - 1) * 3, 0.9, 0)
			sprout.Color = Color3.fromRGB(90, 190, 70)
			sprout.Material = Enum.Material.Grass
			sprout.Anchored = true
			sprout.CanCollide = false
			sprout.CanQuery = false
			sprout.Transparency = 1
			sprout.Parent = bed
		end
		local gui = Instance.new("BillboardGui")
		gui.Name = "Gui"
		gui.Size = UDim2.fromOffset(200, 32)
		gui.StudsOffset = Vector3.new(0, 3, 0)
		gui.MaxDistance = 80
		gui.Adornee = bed
		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextColor3 = Color3.new(1, 1, 1)
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Parent = label
		label.Parent = gui
		gui.Parent = bed

		local harvest = Instance.new("ProximityPrompt")
		harvest.Name = "HarvestPrompt"
		harvest.ActionText = "Harvest"
		harvest.KeyboardKeyCode = Enum.KeyCode.E
		harvest.HoldDuration = 0
		harvest.MaxActivationDistance = 12
		harvest.RequiresLineOfSight = false
		harvest.Parent = bed
		harvest.Triggered:Connect(function(who)
			if who == player then
				FeedingService.Harvest(player, index)
			end
		end)
		local change = Instance.new("ProximityPrompt")
		change.Name = "CropPrompt"
		change.ActionText = "Change crop"
		change.ObjectText = "Food Garden"
		change.KeyboardKeyCode = Enum.KeyCode.R
		change.GamepadKeyCode = Enum.KeyCode.ButtonY
		change.HoldDuration = 0.4
		change.MaxActivationDistance = 12
		change.RequiresLineOfSight = false
		change.UIOffset = Vector2.new(0, 80)
		change.Parent = bed
		change.Triggered:Connect(function(who)
			if who == player then
				local bedState = states[player] and states[player].Beds[index]
				if bedState then
					FeedingService.SetCrop(player, index, nextCrop(bedState.Crop))
				end
			end
		end)
	end
	folder.Parent = plot
	for index = 1, FoodConfig.Garden.Beds do
		updateBedLabel(player, index)
	end
end

----------------------------------------------------------------------
-- Food Stand (buying)
----------------------------------------------------------------------

function FeedingService.Buy(player: Player, foodId: string, amount: number): (boolean, string?)
	local food = FoodConfig.Get(foodId)
	if not food or (amount ~= 1 and amount ~= 10) then
		return false, "Bad request."
	end
	local room = FoodConfig.MaxPerFood - FeedingService.GetFood(player, foodId)
	amount = math.min(amount, room)
	if amount <= 0 then
		return false, "You can't carry any more " .. food.Name .. "."
	end
	if not CurrencyService.TrySpend(player, food.Price * amount) then
		return false, "Not enough cash."
	end
	FeedingService.AddFood(player, foodId, amount)
	return true, nil
end

function FeedingService.GetState(player: Player)
	local state = states[player]
	if not state then
		return { Ok = false }
	end
	local beds = {}
	for index, bed in state.Beds do
		beds[index] = { Crop = bed.Crop, Ready = bedReady(bed) }
	end
	-- hungry blobs per pen
	local hungry = {}
	local now = os.clock()
	for index, record in BlobService.GetBlobs(player) do
		if record.NextMeal == nil or now >= record.NextMeal then
			local pen = HabitatConfig.PenOfSlot(index)
			hungry[pen] = (hungry[pen] or 0) + 1
		end
	end
	return { Ok = true, Food = table.clone(state.Food), Beds = beds, Hungry = hungry, Gems = GemService.GetState(player) }
end

local function onAction(player: Player, request: any)
	if type(request) ~= "table" then
		return { Ok = false }
	end
	local message
	if request.Action ~= "GetState" then
		local now = os.clock()
		if lastAction[player] and now - lastAction[player] < 0.25 then
			local state = FeedingService.GetState(player)
			state.Message = "Slow down a little."
			return state
		end
		lastAction[player] = now
	end
	if request.Action == "Buy" and type(request.Food) == "string" and type(request.Amount) == "number" then
		local ok, problem = FeedingService.Buy(player, request.Food, request.Amount)
		message = if ok then nil else problem
	elseif request.Action == "FeedAll" then
		FeedingService.FeedAll(player)
	elseif request.Action == "FeedPen" and type(request.Pen) == "number" then
		local m, u, d = FeedingService.FeedPen(player, math.floor(request.Pen))
		feedReport(player, m, u, d)
	elseif request.Action == "HarvestAll" then
		for index = 1, FoodConfig.Garden.Beds do
			FeedingService.Harvest(player, index)
		end
	elseif request.Action == "SetCrop" and type(request.Bed) == "number" and type(request.Crop) == "string" then
		FeedingService.SetCrop(player, math.floor(request.Bed), request.Crop)
	end
	local state = FeedingService.GetState(player)
	state.Message = message
	return state
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

function FeedingService.Init()
	local remote = Remotes:FindFirstChild("FoodAction")
	if not remote then
		remote = Instance.new("RemoteFunction")
		remote.Name = "FoodAction"
		remote.Parent = Remotes
	end
	(remote :: RemoteFunction).OnServerInvoke = onAction

	-- "Feed pen" prompt on each gem basket
	GemService.OnBasketBuilt = function(player: Player, pen: number, basket: BasePart)
		local feed = Instance.new("ProximityPrompt")
		feed.Name = "FeedPrompt"
		feed.ActionText = "Feed pen"
		feed.ObjectText = "Pen " .. pen
		feed.KeyboardKeyCode = Enum.KeyCode.R
		feed.GamepadKeyCode = Enum.KeyCode.ButtonY
		feed.HoldDuration = 0
		feed.MaxActivationDistance = 12
		feed.RequiresLineOfSight = false
		feed.UIOffset = Vector2.new(0, 80)
		feed.Parent = basket
		feed.Triggered:Connect(function(who)
			if who == player then
				local m, u, d = FeedingService.FeedPen(player, pen)
				feedReport(player, m, u, d)
			end
		end)
	end
end

-- saved = { Food = { id = count }, Beds = { { Crop, Last }, ... } }
function FeedingService.InitPlayer(player: Player, saved: any)
	local state: State = { Food = {}, Beds = {} }
	if type(saved) == "table" then
		if type(saved.Food) == "table" then
			for foodId, c in saved.Food do
				if FoodConfig.Get(foodId) and type(c) == "number" and c > 0 and c == c then
					state.Food[foodId] = math.floor(math.min(c, FoodConfig.MaxPerFood))
				end
			end
		end
		if type(saved.Beds) == "table" then
			for index = 1, FoodConfig.Garden.Beds do
				local bed = saved.Beds[index]
				if type(bed) == "table" and FoodConfig.Get(bed.Crop) and FoodConfig.Get(bed.Crop).Garden and type(bed.Last) == "number" then
					state.Beds[index] = { Crop = bed.Crop, Last = math.min(bed.Last, os.time()) }
				end
			end
		end
	end
	if type(saved) ~= "table" then
		-- Ranch Phase 10: welcome pack for new and migrated players (no food saved
		-- yet): the cheapest food of every diet, so any blob can be fed
		local given = {}
		for _, foodId in FoodConfig.Order do
			local food = FoodConfig.Get(foodId)
			if food and not given[food.Diet] then
				given[food.Diet] = true
				state.Food[foodId] = 10
			end
		end
	end
	for index = 1, FoodConfig.Garden.Beds do
		if not state.Beds[index] then
			state.Beds[index] = { Crop = FoodConfig.Garden.DefaultCrops[index] or "carrot", Last = os.time() }
		end
	end
	states[player] = state
	syncFood(player)
	FeedingService.BuildGarden(player)
end

function FeedingService.Serialize(player: Player)
	local state = states[player]
	if not state then
		return nil
	end
	local beds = {}
	for index, bed in state.Beds do
		beds[index] = { Crop = bed.Crop, Last = bed.Last }
	end
	return { Food = table.clone(state.Food), Beds = beds }
end

function FeedingService.ClearPlayer(player: Player)
	local plot = PlotService.GetPlot(player)
	local garden = plot and plot:FindFirstChild("Garden")
	if garden then
		garden:Destroy()
	end
	states[player] = nil
	lastAction[player] = nil
end

function FeedingService.Start()
	task.spawn(function()
		while true do
			task.wait(3)
			for _, player in Players:GetPlayers() do
				if states[player] then
					pcall(markHungry, player)
					for index = 1, FoodConfig.Garden.Beds do
						pcall(updateBedLabel, player, index)
					end
				end
			end
		end
	end)
end

return FeedingService
