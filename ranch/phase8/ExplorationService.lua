-- ExplorationService (ModuleScript)
-- Location: ServerScriptService > Server > Services > ExplorationService
-- Ranch Phase 8: Titan Blobs, treasure chests, shrines and weather crystals
-- (numbers in ExplorationConfig). Everything is built at server start in
-- Workspace > Map > Exploration. Progress is per player and saved:
--   Exploration = { Titans = { [biome] = foods fed }, Chests = { names },
--                   Shrines = { [biome] = os.time when ready again } }
-- Player attributes: TitanBonus (gem bonus from awakened Titans),
-- BlessingUntil (os.time when the shrine blessing ends). FeedingService
-- reads both through ExplorationConfig.GemMultiplier.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ExplorationConfig = require(Shared:WaitForChild("ExplorationConfig"))
local EcosystemConfig = require(Shared:WaitForChild("EcosystemConfig"))
local FoodConfig = require(Shared:WaitForChild("FoodConfig"))
local SpeciesConfig = require(Shared:WaitForChild("SpeciesConfig"))
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))
local Modules = Shared:WaitForChild("Modules")
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))
local NumberFormat = require(Modules:WaitForChild("NumberFormat"))
local NotifyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local Services = script.Parent
local CurrencyService = require(Services:WaitForChild("CurrencyService"))
local FeedingService = require(Services:WaitForChild("FeedingService"))
local BiomeService = require(Services:WaitForChild("BiomeService"))
local EcosystemService = require(Services:WaitForChild("EcosystemService"))
local ResearchService = require(Services:WaitForChild("ResearchService"))
local SpawnRegionModule = Services:FindFirstChild("SpawnRegionService")
local SpawnRegionService = if SpawnRegionModule then require(SpawnRegionModule) else nil

local ExplorationService = {}

-- Called with (player, kind, biomeId) for "Titan", "Chest", "Shrine", "Crystal" (quests can hook in)
ExplorationService.OnExplore = nil :: ((Player, string, string) -> ())?

type State = {
	Titans: { [string]: number },
	Chests: { [string]: boolean },
	Shrines: { [string]: number },
	Crystal: number?, -- id of the weather crystal this player already took
}

local states: { [Player]: State } = {}
local busy: { [Player]: number } = {}
local rng = Random.new()
local folder: Folder
local crystalId = 0
local crystalModel: Model? = nil

local GOLD = Color3.fromRGB(255, 220, 110)
local RED = Color3.fromRGB(255, 140, 140)

local function notify(player: Player, text: string, color: Color3?)
	NotifyRemote:FireClient(player, text, color)
end

local function sync(player: Player)
	local state = states[player]
	if not state then
		return
	end
	local awake = 0
	for biomeId, fed in state.Titans do
		if fed >= ExplorationConfig.TitanFoodNeeded(biomeId) then
			awake += 1
		end
	end
	player:SetAttribute("TitansAwake", awake)
	player:SetAttribute("TitanBonus", awake * ExplorationConfig.TitanGemBonus)
	local opened = 0
	for _ in state.Chests do
		opened += 1
	end
	player:SetAttribute("ChestsOpened", opened)
end

local function cooldownOk(player: Player): boolean
	local now = os.clock()
	if busy[player] and now - busy[player] < 0.4 then
		return false
	end
	busy[player] = now
	return true
end

local function canUse(player: Player, biomeId: string): boolean
	if biomeId ~= "Meadows" and not BiomeService.IsUnlocked(player, biomeId) then
		notify(player, "🔒 Unlock this biome first.", RED)
		return false
	end
	return true
end

local function giveResources(player: Player, biomeId: string?, amount: number): string
	local given = {}
	for _ = 1, amount do
		local id
		if biomeId and EcosystemConfig.Biomes[biomeId] then
			id = EcosystemConfig.Biomes[biomeId].Resource
		else
			id = EcosystemConfig.ResourceOrder[rng:NextInteger(1, #EcosystemConfig.ResourceOrder)]
		end
		EcosystemService.AddResource(player, id, 1)
		given[id] = (given[id] or 0) + 1
	end
	local parts = {}
	for id, n in given do
		local r = EcosystemConfig.GetResource(id)
		table.insert(parts, string.format("%d %s", n, r and r.Emoji or id))
	end
	return table.concat(parts, " ")
end

----------------------------------------------------------------------
-- Actions
----------------------------------------------------------------------

function ExplorationService.FeedTitan(player: Player, biomeId: string): boolean
	local state = states[player]
	local speciesId = ExplorationConfig.Titans[biomeId]
	if not (state and speciesId and cooldownOk(player) and canUse(player, biomeId)) then
		return false
	end
	local need = ExplorationConfig.TitanFoodNeeded(biomeId)
	local fed = state.Titans[biomeId] or 0
	local species = RecipeBook.GetSpecies(speciesId)
	local name = species and species.Name or speciesId
	if fed >= need then
		notify(player, "🗿 The Titan " .. name .. " is already awake and happy!", GOLD)
		return false
	end
	local traits = SpeciesConfig.Get(speciesId)
	local foodId = traits and traits.FavouriteFood
	local food = foodId and FoodConfig.Get(foodId)
	local have = foodId and FeedingService.GetFood(player, foodId) or 0
	local step = math.min(ExplorationConfig.TitanFeedStep, need - fed, have)
	if step <= 0 then
		notify(player, string.format("🗿 The Titan only eats %s %s. Buy some at the 🍎 Food Stand or forage it.", food and food.Emoji or "", food and food.Name or tostring(foodId)), RED)
		return false
	end
	if not FeedingService.TakeFood(player, foodId, step) then
		return false
	end
	fed += step
	state.Titans[biomeId] = fed
	if fed < need then
		notify(player, string.format("🗿 Titan %s ate %d %s (%d / %d).", name, step, food and food.Emoji or "", fed, need), GOLD)
		return true
	end
	-- Awake!
	local tier = ExplorationConfig.TierOf(biomeId)
	local cash = ExplorationConfig.TitanCash[tier] or 0
	CurrencyService.Add(player, cash)
	local resources = giveResources(player, biomeId, ExplorationConfig.TitanResources)
	sync(player)
	notify(player, string.format("🗿✨ The Titan %s woke up! +%s, %s and +%d%% gems forever.", name, NumberFormat.Money(cash), resources, math.floor(ExplorationConfig.TitanGemBonus * 100)), GOLD)
	if ExplorationService.OnExplore then
		ExplorationService.OnExplore(player, "Titan", biomeId)
	end
	return true
end

function ExplorationService.OpenChest(player: Player, chestName: string, biomeId: string): boolean
	local state = states[player]
	if not (state and cooldownOk(player) and canUse(player, biomeId)) then
		return false
	end
	if state.Chests[chestName] then
		notify(player, "📦 You already opened this chest.", Color3.fromRGB(220, 220, 180))
		return false
	end
	state.Chests[chestName] = true
	local tier = ExplorationConfig.TierOf(biomeId)
	local cash = ExplorationConfig.ChestCash[tier] or 0
	CurrencyService.Add(player, cash)
	local foods = EcosystemConfig.Biomes[biomeId] and EcosystemConfig.Biomes[biomeId].Foods or FoodConfig.Order
	for _ = 1, ExplorationConfig.ChestFood do
		FeedingService.AddFood(player, foods[rng:NextInteger(1, #foods)], 1)
	end
	local amount = rng:NextInteger(ExplorationConfig.ChestResources[1], ExplorationConfig.ChestResources[2])
	local resources = giveResources(player, biomeId, amount)
	sync(player)
	notify(player, string.format("📦 Treasure! +%s, %d food and %s.", NumberFormat.Money(cash), ExplorationConfig.ChestFood, resources), GOLD)
	if ExplorationService.OnExplore then
		ExplorationService.OnExplore(player, "Chest", biomeId)
	end
	return true
end

function ExplorationService.Pray(player: Player, biomeId: string): boolean
	local state = states[player]
	if not (state and cooldownOk(player) and canUse(player, biomeId)) then
		return false
	end
	local now = os.time()
	local readyAt = state.Shrines[biomeId] or 0
	if now < readyAt then
		notify(player, string.format("⛩️ This shrine is resting. Come back in %d min.", math.ceil((readyAt - now) / 60)), Color3.fromRGB(220, 220, 180))
		return false
	end
	state.Shrines[biomeId] = now + ExplorationConfig.ShrineCooldown
	local current = player:GetAttribute("BlessingUntil")
	local base = if type(current) == "number" and current > now then current else now
	player:SetAttribute("BlessingUntil", math.min(base + ExplorationConfig.BlessingSeconds, now + ExplorationConfig.BlessingSeconds * 3))
	notify(player, string.format("⛩️ Blessed! Your blobs make x%.1f gems for %d minutes.", ExplorationConfig.BlessingGemMultiplier, ExplorationConfig.BlessingSeconds // 60), Color3.fromRGB(200, 170, 255))
	if ExplorationService.OnExplore then
		ExplorationService.OnExplore(player, "Shrine", biomeId)
	end
	return true
end

function ExplorationService.TakeCrystal(player: Player, id: number, biomeId: string): boolean
	local state = states[player]
	if not (state and cooldownOk(player)) or id ~= crystalId or not crystalModel then
		return false
	end
	if state.Crystal == id then
		notify(player, "💠 You already took this Weather Crystal.", Color3.fromRGB(220, 220, 180))
		return false
	end
	state.Crystal = id
	local resources = giveResources(player, nil, ExplorationConfig.CrystalResources)
	ResearchService.AddFreeHints(player, ExplorationConfig.CrystalHints)
	notify(player, string.format("💠 Weather Crystal! %s and %d free recipe hint.", resources, ExplorationConfig.CrystalHints), Color3.fromRGB(150, 220, 255))
	if ExplorationService.OnExplore then
		ExplorationService.OnExplore(player, "Crystal", biomeId)
	end
	return true
end

----------------------------------------------------------------------
-- World building
----------------------------------------------------------------------

local function groundAt(x: number, z: number): Vector3?
	local result = workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -900, 0))
	if not result or result.Instance ~= workspace.Terrain then
		return nil
	end
	if result.Material == Enum.Material.Water or result.Normal.Y < 0.75 then
		return nil
	end
	return result.Position
end

-- Open ground in a biome, tried in a ring around a point
local function findSpot(biomeId: string, x: number, z: number, seed: number, minR: number, maxR: number): Vector3?
	local placeRng = Random.new(seed)
	for _ = 1, 60 do
		local a = placeRng:NextNumber() * math.pi * 2
		local r = minR + placeRng:NextNumber() * (maxR - minR)
		local px, pz = x + math.cos(a) * r, z + math.sin(a) * r
		if WorldConfig.GetBiomeAt(px, pz) == biomeId then
			local ground = groundAt(px, pz)
			if ground then
				return ground
			end
		end
	end
	return nil
end

local function part(parent: Instance, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

local function tag(adornee: BasePart, text: string, offset: number, color: Color3, distance: number)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Tag"
	gui.Size = UDim2.fromOffset(260, 60)
	gui.StudsOffset = Vector3.new(0, offset, 0)
	gui.MaxDistance = distance
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.3
	label.Text = text
	label.Parent = gui
	gui.Parent = adornee
end

local function prompt(parent: BasePart, action: string, object: string, hold: number, distance: number, callback: (Player) -> ())
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = hold
	p.MaxActivationDistance = distance
	p.RequiresLineOfSight = false
	p.Parent = parent
	p.Triggered:Connect(callback)
end

local function buildTitan(biomeId: string, position: Vector3)
	local speciesId = ExplorationConfig.Titans[biomeId]
	local species = RecipeBook.GetSpecies(speciesId)
	if not species then
		return
	end
	local traits = SpeciesConfig.Get(speciesId)
	local food = traits and FoodConfig.Get(traits.FavouriteFood)
	local size = 6 * ExplorationConfig.TitanScale
	local model = Instance.new("Model")
	model.Name = "Titan_" .. biomeId
	local body = part(model, {
		Name = "Body",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(size, size * 0.85, size),
		Color = species.Color,
		Material = Enum.Material.SmoothPlastic,
		CFrame = CFrame.new(position + Vector3.new(0, size * 0.38, 0)),
	})
	model.PrimaryPart = body
	part(model, {
		Name = "Cap",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(size * 0.55, size * 0.3, size * 0.55),
		Color = species.Secondary,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CFrame = body.CFrame * CFrame.new(0, size * 0.4, 0),
	})
	-- face points towards the island centre
	local look = CFrame.lookAt(body.Position, Vector3.new(0, body.Position.Y, 0))
	for _, side in { -1, 1 } do
		part(model, {
			Name = "Eye",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(size * 0.14, size * 0.18, size * 0.14),
			Color = Color3.fromRGB(20, 20, 30),
			CanCollide = false,
			CFrame = look * CFrame.new(side * size * 0.17, size * 0.08, -size * 0.45),
		})
	end
	tag(body, string.format("🗿 TITAN %s %s\nLoves %s", species.Emoji, species.Name, food and (food.Emoji .. " " .. food.Name) or "?"), size * 0.75, Color3.fromRGB(255, 225, 120), 260)
	prompt(body, "Feed Titan", species.Name, 0.6, size * 0.75, function(player)
		ExplorationService.FeedTitan(player, biomeId)
	end)
	model:SetAttribute("Biome", biomeId)
	model.Parent = folder
end

local function buildShrine(biomeId: string, position: Vector3)
	local model = Instance.new("Model")
	model.Name = "Shrine_" .. biomeId
	local base = part(model, {
		Name = "Base",
		Size = Vector3.new(8, 1.2, 8),
		Color = Color3.fromRGB(150, 145, 160),
		Material = Enum.Material.Slate,
		CFrame = CFrame.new(position + Vector3.new(0, 0.6, 0)),
	})
	model.PrimaryPart = base
	part(model, {
		Name = "Pillar",
		Size = Vector3.new(2.4, 6, 2.4),
		Color = Color3.fromRGB(175, 170, 185),
		Material = Enum.Material.Slate,
		CFrame = base.CFrame * CFrame.new(0, 3.6, 0),
	})
	local orb = part(model, {
		Name = "Orb",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(2.6, 2.6, 2.6),
		Color = Color3.fromRGB(200, 150, 255),
		Material = Enum.Material.Neon,
		CanCollide = false,
		CFrame = base.CFrame * CFrame.new(0, 7.9, 0),
	})
	local light = Instance.new("PointLight")
	light.Color = orb.Color
	light.Range = 14
	light.Parent = orb
	tag(orb, "⛩️ Blob Shrine", 3, Color3.fromRGB(220, 190, 255), 160)
	prompt(base, "Pray", "Blob Shrine (x1.5 gems)", 1, 12, function(player)
		ExplorationService.Pray(player, biomeId)
	end)
	model.Parent = folder
end

local function buildChest(name: string, biomeId: string, position: Vector3)
	local model = Instance.new("Model")
	model.Name = name
	local box = part(model, {
		Name = "Box",
		Size = Vector3.new(3.4, 2.2, 2.4),
		Color = Color3.fromRGB(140, 90, 45),
		Material = Enum.Material.WoodPlanks,
		CFrame = CFrame.new(position + Vector3.new(0, 1.1, 0)) * CFrame.Angles(0, rng:NextNumber() * math.pi, 0),
	})
	model.PrimaryPart = box
	part(model, {
		Name = "Lid",
		Size = Vector3.new(3.6, 0.8, 2.6),
		Color = Color3.fromRGB(120, 75, 35),
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		CFrame = box.CFrame * CFrame.new(0, 1.5, 0),
	})
	part(model, {
		Name = "Lock",
		Size = Vector3.new(0.6, 0.7, 0.3),
		Color = Color3.fromRGB(255, 205, 60),
		Material = Enum.Material.Metal,
		CanCollide = false,
		CFrame = box.CFrame * CFrame.new(0, 0.9, -1.3),
	})
	prompt(box, "Open", "Treasure Chest", 0.8, 10, function(player)
		ExplorationService.OpenChest(player, name, biomeId)
	end)
	model:SetAttribute("Biome", biomeId)
	model.Parent = folder
end

local function removeCrystal()
	if crystalModel then
		crystalModel:Destroy()
		crystalModel = nil
	end
end

local function spawnCrystal()
	removeCrystal()
	if not SpawnRegionService then
		return
	end
	local spots = {}
	for biomeId, kinds in SpawnRegionService.GetAll() do
		for _, region in kinds.Nest or {} do
			table.insert(spots, { Biome = biomeId, Position = region.Position })
		end
	end
	if #spots == 0 then
		return
	end
	local spot = spots[rng:NextInteger(1, #spots)]
	local ground = groundAt(spot.Position.X, spot.Position.Z) or spot.Position
	crystalId += 1
	local id = crystalId
	local model = Instance.new("Model")
	model.Name = "WeatherCrystal"
	local crystal = part(model, {
		Name = "Crystal",
		Size = Vector3.new(2.5, 5, 2.5),
		Color = Color3.fromRGB(130, 210, 255),
		Material = Enum.Material.Neon,
		CanCollide = false,
		CFrame = CFrame.new(ground + Vector3.new(0, 3, 0)) * CFrame.Angles(0, 0, math.rad(12)),
	})
	model.PrimaryPart = crystal
	local light = Instance.new("PointLight")
	light.Color = crystal.Color
	light.Range = 20
	light.Brightness = 2
	light.Parent = crystal
	tag(crystal, "💠 Weather Crystal", 4, Color3.fromRGB(170, 230, 255), 400)
	prompt(crystal, "Take", "Weather Crystal", 0.5, 12, function(player)
		ExplorationService.TakeCrystal(player, id, spot.Biome)
	end)
	model:SetAttribute("Biome", spot.Biome)
	model.Parent = folder
	crystalModel = model
	local biomeName = spot.Biome
	local BiomeConfigModule = Shared:FindFirstChild("BiomeConfig")
	if BiomeConfigModule then
		local biome = require(BiomeConfigModule).Get(spot.Biome)
		biomeName = biome and biome.Name or spot.Biome
	end
	NotifyRemote:FireAllClients("💠 A Weather Crystal appeared in " .. biomeName .. "! Grab it before the weather ends.", Color3.fromRGB(150, 220, 255))
end

function ExplorationService.Init()
	local map = workspace:FindFirstChild("Map") or workspace
	local old = map:FindFirstChild("Exploration")
	if old then
		old:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "Exploration"
	folder.Parent = map

	for order, biomeId in EcosystemConfig.BiomeOrder do
		local layout = WorldConfig.GetLayout(biomeId)
		if not layout then
			continue
		end
		local centre = WorldConfig.GetCentre(biomeId)
		local titanSpot, shrineSpot
		if biomeId == "Meadows" then
			titanSpot = findSpot(biomeId, 0, 0, 9100, WorldConfig.SanctuaryRadius + 45, WorldConfig.SanctuaryRadius + 85)
			shrineSpot = findSpot(biomeId, 0, 0, 9200, WorldConfig.SanctuaryRadius + 30, WorldConfig.SanctuaryRadius + 70)
		else
			titanSpot = findSpot(biomeId, centre.X, centre.Y, 9100 + order, layout.Radius * 0.15, layout.Radius * 0.45)
			shrineSpot = findSpot(biomeId, centre.X, centre.Y, 9200 + order, layout.Radius * 0.3, layout.Radius * 0.6)
		end
		if titanSpot then
			buildTitan(biomeId, titanSpot)
		end
		if shrineSpot then
			buildShrine(biomeId, shrineSpot)
		end
	end

	-- one chest in every secret (Hidden) spawn spot
	if SpawnRegionService and next(SpawnRegionService.GetAll()) == nil then
		SpawnRegionService.Init()
	end
	if SpawnRegionService then
		for biomeId, kinds in SpawnRegionService.GetAll() do
			for index, region in kinds.Hidden or {} do
				local ground = groundAt(region.Position.X, region.Position.Z)
					or findSpot(biomeId, region.Position.X, region.Position.Z, 9300 + index, 2, region.Radius)
				if ground then
					buildChest("Chest_" .. biomeId .. "_" .. index, biomeId, ground)
				end
			end
		end
	end

	-- a Weather Crystal for every weather event
	workspace:GetAttributeChangedSignal("Weather"):Connect(function()
		if workspace:GetAttribute("Weather") then
			spawnCrystal()
		else
			removeCrystal()
		end
	end)
end

-- For tests and admin use
ExplorationService.SpawnCrystal = spawnCrystal

function ExplorationService.InitPlayer(player: Player, saved: any)
	local state: State = { Titans = {}, Chests = {}, Shrines = {} }
	if type(saved) == "table" then
		if type(saved.Titans) == "table" then
			for biomeId, fed in saved.Titans do
				if ExplorationConfig.Titans[biomeId] and type(fed) == "number" and fed == fed then
					state.Titans[biomeId] = math.clamp(math.floor(fed), 0, ExplorationConfig.TitanFoodNeeded(biomeId))
				end
			end
		end
		if type(saved.Chests) == "table" then
			for _, name in saved.Chests do
				if type(name) == "string" and #name < 64 then
					state.Chests[name] = true
				end
			end
		end
		if type(saved.Shrines) == "table" then
			for biomeId, t in saved.Shrines do
				if ExplorationConfig.Tiers[biomeId] and type(t) == "number" and t == t then
					state.Shrines[biomeId] = t
				end
			end
		end
		if type(saved.BlessingUntil) == "number" and saved.BlessingUntil > os.time() then
			player:SetAttribute("BlessingUntil", saved.BlessingUntil)
		end
	end
	states[player] = state
	sync(player)
end

function ExplorationService.Serialize(player: Player)
	local state = states[player]
	if not state then
		return nil
	end
	local chests = {}
	for name in state.Chests do
		table.insert(chests, name)
	end
	table.sort(chests)
	local blessing = player:GetAttribute("BlessingUntil")
	return {
		Titans = table.clone(state.Titans),
		Chests = chests,
		Shrines = table.clone(state.Shrines),
		BlessingUntil = if type(blessing) == "number" and blessing > os.time() then blessing else nil,
	}
end

function ExplorationService.ClearPlayer(player: Player)
	states[player] = nil
	busy[player] = nil
end

return ExplorationService
