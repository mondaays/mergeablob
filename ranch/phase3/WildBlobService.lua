-- WildBlobService (ModuleScript)
-- Location: ServerScriptService > Server > Services > WildBlobService
-- Spawns wild blobs in every biome. Each biome spawns its own species (see
-- BiomeConfig and SpawnConfig) up to its MaxWild. A biome only spawns while
-- someone in the server has unlocked it. Spots are picked inside the biome
-- (WorldConfig) on dry, gently sloping terrain, away from decorations; in
-- Blob Meadows never on plots, the plaza or paths.
-- Players walk up and press the prompt to collect one; it goes into their
-- backpack (BackpackService) until they go home.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local BiomeConfig = require(Shared:WaitForChild("BiomeConfig"))
local SpawnConfig = require(Shared:WaitForChild("SpawnConfig"))
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))
local Modules = Shared:WaitForChild("Modules")
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))
local BlobModelGenerator = require(Modules:WaitForChild("BlobModelGenerator"))
local NotifyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local Services = script.Parent
local BackpackService = require(Services:WaitForChild("BackpackService"))
local DiscoveryService = require(Services:WaitForChild("DiscoveryService"))
local BiomeService = require(Services:WaitForChild("BiomeService"))
local WeatherService = require(Services:WaitForChild("WeatherService"))
local SpawnRegionService = require(Services:WaitForChild("SpawnRegionService"))

local WildBlobService = {}

type Box = { CFrame: CFrame, Half: Vector3 }
type Circle = { Position: Vector3, Radius: number }
type Area = {
	Main: boolean, -- Blob Meadows (plots, plaza and paths are off limits)
	Circles: { Circle },
}

local RED = Color3.fromRGB(255, 120, 120)
local MIN_UP = 0.8 -- ground must be flatter than about 37 degrees

local rng = Random.new()
local folder: Folder
local wild: { [Model]: { Species: string, Biome: string, Rarity: string } } = {}
local areas: { [string]: Area } = {}
local blockedBoxes: { Box } = {} -- main island only
local lastRareCatch: { [Player]: number } = {}
local running = false

local function notify(player: Player?, text: string, color: Color3?)
	if player then
		NotifyRemote:FireClient(player, text, color)
	else
		NotifyRemote:FireAllClients(text, color)
	end
end

local function isRare(rarity: string): boolean
	return BlobConfig.GetRarityIndex(rarity) >= BlobConfig.GetRarityIndex(SpawnConfig.AnnounceFromRarity)
end

local function addBox(part: BasePart, margin: number)
	table.insert(blockedBoxes, { CFrame = part.CFrame, Half = part.Size / 2 + Vector3.new(margin, 0, margin) })
end

local function decorationCircles(decorations: Instance?): { Circle }
	local circles = {}
	if not decorations then
		return circles
	end
	for _, decoration in decorations:GetChildren() do
		if decoration:IsA("Model") then
			local cf, size = decoration:GetBoundingBox()
			table.insert(circles, { Position = cf.Position, Radius = math.max(size.X, size.Z) / 2 + 3 })
		elseif decoration:IsA("BasePart") then
			table.insert(circles, { Position = decoration.Position, Radius = math.max(decoration.Size.X, decoration.Size.Z) / 2 + 3 })
		end
	end
	return circles
end

-- Reads the map once to learn where blobs may spawn.
function WildBlobService.Init()
	local map = workspace:WaitForChild("Map")
	folder = map:FindFirstChild("WildBlobs") :: Folder
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "WildBlobs"
		folder.Parent = map
	end

	-- Main island: plots (with room for their fences), paths, plaza, trees
	table.clear(blockedBoxes)
	for _, plot in map:WaitForChild("Plots"):GetChildren() do
		local base = plot:FindFirstChild("Base")
		if base and base:IsA("BasePart") then
			addBox(base, 6)
		end
	end
	for _, part in map.Ground:GetChildren() do
		if part:IsA("BasePart") and part.Name:match("^Path") then
			addBox(part, 3)
		end
	end
	local plaza = map.Ground:FindFirstChild("Plaza")
	local plazaRadius = if plaza and plaza:IsA("BasePart") then plaza.Size.Y / 2 else 60
	local mainCircles = decorationCircles(map:WaitForChild("Decorations"))
	table.insert(mainCircles, { Position = Vector3.zero, Radius = plazaRadius + 8 })

	table.clear(areas)
	areas[BiomeConfig.Start] = { Main = true, Circles = mainCircles }
	local biomes = map:FindFirstChild("Biomes")
	for _, biome in BiomeConfig.List do
		if biome.Id ~= BiomeConfig.Start and WorldConfig.GetLayout(biome.Id) then
			local model = biomes and biomes:FindFirstChild(biome.Id)
			areas[biome.Id] = { Main = false, Circles = decorationCircles(model and model:FindFirstChild("Decorations")) }
		end
	end
	SpawnRegionService.Init()
end

local function isOpen(area: Area, pos: Vector3): boolean
	for _, circle in area.Circles do
		local flat = Vector3.new(pos.X - circle.Position.X, 0, pos.Z - circle.Position.Z)
		if flat.Magnitude < circle.Radius then
			return false
		end
	end
	if area.Main then
		for _, box in blockedBoxes do
			local localPos = box.CFrame:PointToObjectSpace(pos)
			if math.abs(localPos.X) <= box.Half.X and math.abs(localPos.Z) <= box.Half.Z then
				return false
			end
		end
	end
	for model in wild do
		local base = model:GetAttribute("BaseCFrame")
		if typeof(base) == "CFrame" and (Vector3.new(base.X, pos.Y, base.Z) - pos).Magnitude < 8 then
			return false
		end
	end
	return true
end

-- A spot in the biome; with a region (nest or hidden spot), near it first
local function findSpot(biomeId: string, region: SpawnRegionService.Region?): Vector3?
	local area = areas[biomeId]
	if not area then
		return nil
	end
	local layout = WorldConfig.GetLayout(biomeId)
	if not layout then
		return nil
	end
	local centre = WorldConfig.GetCentre(biomeId)
	local reach = layout.Radius * 1.5
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	-- scenery counts too, so blobs never spawn inside a tree or a landmark
	local map = workspace:FindFirstChild("Map")
	local blockers: { Instance } = { workspace.Terrain }
	for _, name in { "BiomeDecor", "Meadows" } do
		local f = map and map:FindFirstChild(name)
		if f then
			table.insert(blockers, f)
		end
	end
	params.FilterDescendantsInstances = blockers
	for attempt = 1, 40 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = reach * math.sqrt(rng:NextNumber())
		local x, z = centre.X + math.cos(angle) * dist, centre.Y + math.sin(angle) * dist
		if region and attempt <= 15 then
			local p = SpawnRegionService.RandomPoint(region)
			x, z = p.X, p.Y
		end
		if WorldConfig.GetBiomeAt(x, z) == biomeId then
			local hit = workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -800, 0), params)
			if hit and hit.Instance == workspace.Terrain and hit.Material ~= Enum.Material.Water and hit.Normal.Y >= MIN_UP and hit.Position.Y > WorldConfig.SeaLevel + 0.5 then
				local pos = hit.Position
				if isOpen(area, pos) then
					return pos
				end
			end
		end
	end
	return nil
end

local function removeWild(model: Model)
	wild[model] = nil
	if model.Parent then
		model:Destroy()
	end
end

local function collect(player: Player, model: Model, maxDistance: number?)
	local info = wild[model]
	if not info then
		return -- someone else got it first, or it already disappeared
	end
	-- Check the player is really standing next to it
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local base = model:GetAttribute("BaseCFrame")
	if not (root and root:IsA("BasePart") and typeof(base) == "CFrame") then
		return
	end
	local range = player:GetAttribute("CollectRange")
	if (root.Position - base.Position).Magnitude > (maxDistance or ((if type(range) == "number" then range else SpawnConfig.CollectDistance) + 6)) then
		return
	end
	if not BiomeService.IsUnlocked(player, info.Biome) then
		local biome = BiomeConfig.Get(info.Biome)
		notify(player, "Unlock " .. (if biome then biome.Name else "this biome") .. " first!", RED)
		return
	end
	if BackpackService.IsFull(player) then
		notify(player, "Your Blaster tank is full! Fire blobs into your ranch pens to empty it. 🌀", RED)
		return
	end
	local rare = isRare(info.Rarity)
	if rare and lastRareCatch[player] then
		local wait = SpawnConfig.RareCooldown - (os.clock() - lastRareCatch[player])
		if wait > 0 then
			notify(player, string.format("Give others a chance! You can catch another %s+ blob in %ds.", SpawnConfig.AnnounceFromRarity, math.ceil(wait)), RED)
			return
		end
	end

	removeWild(model) -- remove first so nobody else can collect it
	if not BackpackService.Add(player, info.Species, "Normal") then
		return
	end
	if rare then
		lastRareCatch[player] = os.clock()
	end
	DiscoveryService.Record(player, info.Species, "Normal")
	local species = RecipeBook.GetSpecies(info.Species)
	if species then
		notify(
			player,
			string.format("You caught a %s! %s  🌀 %d/%d", species.Name, species.Emoji, BackpackService.Count(player), BackpackService.GetCapacity(player)),
			BlobConfig.Rarities[species.Rarity].Color
		)
		if rare then
			notify(nil, string.format("%s caught the %s %s %s!", player.DisplayName, species.Rarity, species.Name, species.Emoji), BlobConfig.Rarities[species.Rarity].Color)
		end
	end
end

-- Ranch Phase 3: the Blob Blaster catches through this. maxDistance is the
-- Blaster's reach (CaptureService checks it too). Returns true when caught.
function WildBlobService.Capture(player: Player, model: Model, maxDistance: number): boolean
	if not wild[model] then
		return false
	end
	collect(player, model, maxDistance)
	return wild[model] == nil
end

-- Rarer wild blobs are easier to spot: sparkles from Rare, a light beam from Legendary
local function addAura(model: Model, rarity: string)
	local body = model.PrimaryPart
	local index = BlobConfig.GetRarityIndex(rarity)
	if not body or index < 3 then
		return
	end
	local color = BlobConfig.Rarities[rarity].Color
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "RarityAura"
	emitter.Color = ColorSequence.new(color)
	emitter.Rate = 2 + index * 2
	emitter.Lifetime = NumberRange.new(1, 2)
	emitter.Speed = NumberRange.new(1, 3)
	emitter.SpreadAngle = Vector2.new(30, 30)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.LightEmission = 0.8
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
	emitter.Parent = body
	if index >= 5 then
		local beam = Instance.new("Part")
		beam.Name = "RarityBeam"
		beam.Shape = Enum.PartType.Cylinder
		beam.Size = Vector3.new(60, 2, 2)
		beam.CFrame = CFrame.new(body.Position + Vector3.new(0, 31, 0)) * CFrame.Angles(0, 0, math.rad(90))
		beam.Material = Enum.Material.Neon
		beam.Color = color
		beam.Transparency = 0.55
		beam.Anchored = true
		beam.CanCollide = false
		beam.CanQuery = false
		beam.CanTouch = false
		beam.CastShadow = false
		beam.Parent = model
	end
end

-- Spawns one wild blob in a biome (a random species of that biome unless
-- speciesId is given). Returns the model, or nil if no open spot was found.
function WildBlobService.SpawnOne(speciesId: string?, biomeId: string?): Model?
	local biome = biomeId or (speciesId and BiomeConfig.GetBiomeOf(speciesId)) or BiomeConfig.Start
	-- Nests and hidden spots favour rarer blobs (SpawnRegionService)
	local region = if speciesId then nil else SpawnRegionService.Pick(biome)
	local weight = if region then SpawnRegionService.Weight(region, WeatherService.GetSpawnMultiplier) else WeatherService.GetSpawnMultiplier
	local chosen = speciesId or SpawnConfig.RollSpecies(rng, biome, weight)
	if not chosen then
		return nil
	end
	local data = RecipeBook.GetSpecies(chosen)
	local spot = findSpot(biome, region)
	if not data or not spot then
		return nil
	end

	local model = BlobModelGenerator.Build(chosen)
	model.Name = "Wild_" .. data.Name:gsub(" ", "")
	model:SetAttribute("BlobId", "Wild_" .. HttpService:GenerateGUID(false))
	model:SetAttribute("Wild", true)
	model:SetAttribute("Biome", biome)
	model:SetAttribute("Rarity", data.Rarity)
	model:SetAttribute("SpawnRegion", if region then region.Kind else nil)
	local base = CFrame.new(spot + Vector3.new(0, BlobModelGenerator.GetHalfHeight(chosen), 0))
		* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	model:PivotTo(base)
	model:SetAttribute("BaseCFrame", base)
	addAura(model, data.Rarity)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CollectPrompt"
	prompt.ActionText = "Collect"
	prompt.ObjectText = data.Name
	prompt.MaxActivationDistance = SpawnConfig.CollectDistance
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = model.PrimaryPart
	prompt.Triggered:Connect(function(player)
		collect(player, model)
	end)

	local rare = isRare(data.Rarity)
	wild[model] = { Species = chosen, Biome = biome, Rarity = data.Rarity }
	model.Parent = folder

	local lifetime = if rare then SpawnConfig.RareLifetime else SpawnConfig.Lifetime
	model:SetAttribute("DespawnAt", workspace:GetServerTimeNow() + lifetime)
	task.delay(lifetime, function()
		if wild[model] then
			removeWild(model)
		end
	end)

	if rare then
		local biomeData = BiomeConfig.Get(biome)
		notify(
			nil,
			string.format(
				"🌟 %s BLOB SPAWNED! A %s %s has appeared in %s! Despawns in %02d:%02d",
				string.upper(data.Rarity),
				data.Name,
				data.Emoji,
				if biomeData then biomeData.Icon .. " " .. biomeData.Name else biome,
				lifetime // 60,
				lifetime % 60
			),
			BlobConfig.Rarities[data.Rarity].Color
		)
	end
	return model
end

function WildBlobService.Count(biomeId: string?): number
	local count = 0
	for _, info in wild do
		if not biomeId or info.Biome == biomeId then
			count += 1
		end
	end
	return count
end

-- A biome spawns blobs while anyone in the server has unlocked it
local function isActive(biomeId: string): boolean
	if biomeId == BiomeConfig.Start then
		return true
	end
	for _, player in Players:GetPlayers() do
		if BiomeService.IsUnlocked(player, biomeId) then
			return true
		end
	end
	return false
end

-- Starts the spawn loop. Fills half of the main island straight away, then
-- adds up to one blob per active biome every SpawnInterval seconds.
function WildBlobService.Start()
	if running or not SpawnConfig.Enabled then
		return
	end
	running = true
	local start = BiomeConfig.Get(BiomeConfig.Start)
	for _ = 1, math.floor((if start then start.MaxWild else 10) / 2) do
		WildBlobService.SpawnOne(nil, BiomeConfig.Start)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastRareCatch[player] = nil
	end)
	task.spawn(function()
		while running do
			task.wait(SpawnConfig.SpawnInterval)
			if #Players:GetPlayers() > 0 then
				for _, biome in BiomeConfig.List do
					if areas[biome.Id] and isActive(biome.Id) and WildBlobService.Count(biome.Id) < biome.MaxWild then
						WildBlobService.SpawnOne(nil, biome.Id)
					end
				end
			end
		end
	end)
end

return WildBlobService
