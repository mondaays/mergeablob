-- EcosystemService (ModuleScript)
-- Location: ServerScriptService > Server > Services > EcosystemService
-- Ranch Phase 7: wild food plants in every biome (see EcosystemConfig).
-- Hold E on a plant to forage 2-4 of its food. Sometimes the biome's
-- resource drops too (saved; used for crafting in Ranch Phase 9).
-- Plants are placed once at server start on open terrain, the same spots
-- every time (fixed random seed per biome). Each player has their own
-- regrow timer per plant. Plants in locked biomes can't be foraged.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EcosystemConfig = require(Shared:WaitForChild("EcosystemConfig"))
local FoodConfig = require(Shared:WaitForChild("FoodConfig"))
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))
local NotifyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local Services = script.Parent
local FeedingService = require(Services:WaitForChild("FeedingService"))
local BiomeService = require(Services:WaitForChild("BiomeService"))

local EcosystemService = {}

-- Called with (player, biomeId, foodId, amount, resourceId?) after foraging (quests can hook in)
EcosystemService.OnForage = nil :: ((Player, string, string, number, string?) -> ())?

type State = { Resources: { [string]: number }, Cooldowns: { [number]: number } }

local states: { [Player]: State } = {}
local rng = Random.new()
local plantCount = 0
local GREEN = Color3.fromRGB(150, 240, 120)

local function notify(player: Player, text: string, color: Color3?)
	NotifyRemote:FireClient(player, text, color)
end

local function sync(player: Player)
	local state = states[player]
	if not state then
		return
	end
	local parts = {}
	for _, id in EcosystemConfig.ResourceOrder do
		local n = state.Resources[id]
		if n and n > 0 then
			table.insert(parts, id .. "=" .. n)
		end
	end
	player:SetAttribute("Resources", table.concat(parts, ","))
end

function EcosystemService.GetResources(player: Player): { [string]: number }
	local state = states[player]
	return if state then table.clone(state.Resources) else {}
end

function EcosystemService.AddResource(player: Player, id: string, amount: number): boolean
	local state = states[player]
	if not state or not EcosystemConfig.GetResource(id) then
		return false
	end
	state.Resources[id] = math.clamp((state.Resources[id] or 0) + amount, 0, EcosystemConfig.MaxResource)
	if state.Resources[id] == 0 then
		state.Resources[id] = nil
	end
	sync(player)
	return true
end

-- Takes resources (Phase 9 crafting). False, and takes nothing, if short.
function EcosystemService.SpendResource(player: Player, id: string, amount: number): boolean
	local state = states[player]
	if not state or (state.Resources[id] or 0) < amount then
		return false
	end
	return EcosystemService.AddResource(player, id, -amount)
end

local function forage(player: Player, index: number, biomeId: string, foodId: string)
	local state = states[player]
	if not state then
		return
	end
	if not BiomeService.IsUnlocked(player, biomeId) then
		notify(player, "🔒 Unlock this biome to forage here.", Color3.fromRGB(255, 140, 140))
		return
	end
	local now = os.clock()
	local readyAt = state.Cooldowns[index]
	if readyAt and now < readyAt then
		notify(player, string.format("🌱 This plant is regrowing (%ds).", math.ceil(readyAt - now)), Color3.fromRGB(220, 220, 180))
		return
	end
	state.Cooldowns[index] = now + EcosystemConfig.Cooldown
	local amount = rng:NextInteger(EcosystemConfig.ForageMin, EcosystemConfig.ForageMax)
	local added = FeedingService.AddFood(player, foodId, amount)
	local food = FoodConfig.Get(foodId)
	local text = string.format("🌿 Foraged %d %s %s!", added, food and food.Emoji or "", food and food.Name or foodId)
	if added < amount then
		text ..= " (food bag full for this food)"
	end
	local biome = EcosystemConfig.Biomes[biomeId]
	local resourceId: string? = nil
	if biome and rng:NextNumber() < EcosystemConfig.ResourceChance then
		resourceId = biome.Resource
		EcosystemService.AddResource(player, biome.Resource, 1)
		local resource = EcosystemConfig.GetResource(biome.Resource)
		text ..= string.format(" Found a %s %s!", resource.Emoji, resource.Name)
	end
	notify(player, text, GREEN)
	if EcosystemService.OnForage then
		EcosystemService.OnForage(player, biomeId, foodId, added, resourceId)
	end
end

-- Finds open ground: the first thing a ray from the sky hits must be terrain (not water)
local function groundAt(x: number, z: number): Vector3?
	local result = workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -900, 0))
	if not result or result.Instance ~= workspace.Terrain then
		return nil
	end
	if result.Material == Enum.Material.Water or result.Normal.Y < 0.8 then
		return nil
	end
	return result.Position
end

local function buildPlant(folder: Folder, index: number, biomeId: string, foodId: string, position: Vector3)
	local biome = EcosystemConfig.Biomes[biomeId]
	local food = FoodConfig.Get(foodId)
	local model = Instance.new("Model")
	model.Name = "Plant_" .. biomeId .. "_" .. index
	local bush = Instance.new("Part")
	bush.Name = "Bush"
	bush.Shape = Enum.PartType.Ball
	bush.Size = Vector3.new(5, 5, 5)
	bush.Color = biome.Color
	bush.Material = Enum.Material.Grass
	bush.Anchored = true
	bush.CanCollide = false
	bush.CastShadow = false
	bush.CFrame = CFrame.new(position + Vector3.new(0, 1.8, 0))
	bush.Parent = model
	model.PrimaryPart = bush
	for i = 1, 3 do
		local berry = Instance.new("Part")
		berry.Name = "Fruit"
		berry.Shape = Enum.PartType.Ball
		berry.Size = Vector3.new(1.1, 1.1, 1.1)
		berry.Color = Color3.fromHSV((index * 0.13 + i * 0.07) % 1, 0.7, 1)
		berry.Material = Enum.Material.SmoothPlastic
		berry.Anchored = true
		berry.CanCollide = false
		local angle = math.rad(i * 120 + index * 17)
		berry.CFrame = bush.CFrame * CFrame.new(math.cos(angle) * 2.2, 0.8, math.sin(angle) * 2.2)
		berry.Parent = model
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "Tag"
	gui.Size = UDim2.fromOffset(46, 46)
	gui.StudsOffset = Vector3.new(0, 4.2, 0)
	gui.MaxDistance = 90
	gui.AlwaysOnTop = false
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextScaled = true
	label.Text = food and food.Emoji or "🌿"
	label.Parent = gui
	gui.Parent = bush
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ForagePrompt"
	prompt.ActionText = "Forage"
	prompt.ObjectText = "Wild " .. (food and food.Name or foodId)
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = bush
	prompt.Triggered:Connect(function(player)
		forage(player, index, biomeId, foodId)
	end)
	model:SetAttribute("Biome", biomeId)
	model:SetAttribute("Food", foodId)
	model.Parent = folder
end

-- Places every plant. Call once from GameServer.
function EcosystemService.Init()
	local map = workspace:FindFirstChild("Map") or workspace
	local old = map:FindFirstChild("Ecosystem")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Ecosystem"
	folder.Parent = map
	local index = 0
	for order, biomeId in EcosystemConfig.BiomeOrder do
		local biome = EcosystemConfig.Biomes[biomeId]
		local layout = WorldConfig.GetLayout(biomeId)
		if not (biome and layout) then
			continue
		end
		local centre = WorldConfig.GetCentre(biomeId)
		local placeRng = Random.new(7000 + order) -- same spots every server
		local placed, tries = 0, 0
		while placed < biome.Plants and tries < biome.Plants * 30 do
			tries += 1
			local angle = placeRng:NextNumber() * math.pi * 2
			local distance
			if biomeId == "Meadows" then
				distance = WorldConfig.SanctuaryRadius + 30 + placeRng:NextNumber() * 60 -- ring outside the plots
			else
				distance = placeRng:NextNumber() * layout.Radius * 0.6
			end
			local x, z = centre.X + math.cos(angle) * distance, centre.Y + math.sin(angle) * distance
			if WorldConfig.GetBiomeAt(x, z) ~= biomeId then
				continue
			end
			local ground = groundAt(x, z)
			if ground then
				placed += 1
				index += 1
				local foodId = biome.Foods[(placed - 1) % #biome.Foods + 1]
				buildPlant(folder, index, biomeId, foodId, ground)
			end
		end
	end
	plantCount = index
end

function EcosystemService.CountPlants(): number
	return plantCount
end

-- saved = { Resources = { [id] = n } }
function EcosystemService.InitPlayer(player: Player, saved: any)
	local state: State = { Resources = {}, Cooldowns = {} }
	if type(saved) == "table" and type(saved.Resources) == "table" then
		for id, n in saved.Resources do
			if EcosystemConfig.GetResource(id) and type(n) == "number" and n == n and n > 0 then
				state.Resources[id] = math.floor(math.min(n, EcosystemConfig.MaxResource))
			end
		end
	end
	states[player] = state
	sync(player)
end

function EcosystemService.Serialize(player: Player)
	local state = states[player]
	if not state then
		return nil
	end
	return { Resources = table.clone(state.Resources) }
end

function EcosystemService.ClearPlayer(player: Player)
	states[player] = nil
end

return EcosystemService
