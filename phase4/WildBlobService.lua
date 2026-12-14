-- WildBlobService (ModuleScript)
-- Location: ServerScriptService > Server > Services > WildBlobService
-- Spawns wild blobs on open grass around the island (never on plots, the
-- plaza or paths). Players walk up and press the prompt to collect one;
-- it goes into their backpack (BackpackService) until they go home.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local SpawnConfig = require(Shared:WaitForChild("SpawnConfig"))
local Modules = Shared:WaitForChild("Modules")
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))
local BlobModelGenerator = require(Modules:WaitForChild("BlobModelGenerator"))
local NotifyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local BackpackService = require(script.Parent:WaitForChild("BackpackService"))
local DiscoveryService = require(script.Parent:WaitForChild("DiscoveryService"))

local WildBlobService = {}

type Box = { CFrame: CFrame, Half: Vector3 }
type Circle = { Position: Vector3, Radius: number }

local rng = Random.new()
local folder: Folder
local wild: { [Model]: { Species: string } } = {}
local blockedBoxes: { Box } = {}
local blockedCircles: { Circle } = {}
local groundTop = 0
local groundHalf = 300
local running = false

local function notify(player: Player?, text: string, color: Color3?)
	if player then
		NotifyRemote:FireClient(player, text, color)
	else
		NotifyRemote:FireAllClients(text, color)
	end
end

local function addBox(part: BasePart, margin: number)
	table.insert(blockedBoxes, { CFrame = part.CFrame, Half = part.Size / 2 + Vector3.new(margin, 0, margin) })
end

-- Reads the map once to learn where blobs must not spawn.
function WildBlobService.Init()
	local map = workspace:WaitForChild("Map")
	folder = map:FindFirstChild("WildBlobs") :: Folder
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "WildBlobs"
		folder.Parent = map
	end

	local grass = map:WaitForChild("Ground"):FindFirstChild("Grass")
	if grass and grass:IsA("BasePart") then
		groundTop = grass.Position.Y + grass.Size.Y / 2
		groundHalf = math.min(grass.Size.X, grass.Size.Z) / 2 - 12
	end

	table.clear(blockedBoxes)
	table.clear(blockedCircles)
	-- Plots (with room for their fences) and paths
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
	-- Central plaza
	local plaza = map.Ground:FindFirstChild("Plaza")
	local plazaRadius = if plaza and plaza:IsA("BasePart") then plaza.Size.Y / 2 else 60
	table.insert(blockedCircles, { Position = Vector3.zero, Radius = plazaRadius + 8 })
	-- Trees and decorative giant blobs
	for _, decoration in map:WaitForChild("Decorations"):GetChildren() do
		if decoration:IsA("Model") then
			local cf, size = decoration:GetBoundingBox()
			table.insert(blockedCircles, { Position = cf.Position, Radius = math.max(size.X, size.Z) / 2 + 3 })
		end
	end
end

local function isOpenGround(pos: Vector3): boolean
	for _, circle in blockedCircles do
		local flat = Vector3.new(pos.X - circle.Position.X, 0, pos.Z - circle.Position.Z)
		if flat.Magnitude < circle.Radius then
			return false
		end
	end
	for _, box in blockedBoxes do
		local localPos = box.CFrame:PointToObjectSpace(pos)
		if math.abs(localPos.X) <= box.Half.X and math.abs(localPos.Z) <= box.Half.Z then
			return false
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

local function findSpot(): Vector3?
	for _ = 1, 40 do
		local pos = Vector3.new(rng:NextNumber(-groundHalf, groundHalf), groundTop, rng:NextNumber(-groundHalf, groundHalf))
		if isOpenGround(pos) then
			return pos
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

local function collect(player: Player, model: Model)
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
	end
end

-- Spawns one wild blob. Returns the model, or nil if no open spot was found.
function WildBlobService.SpawnOne(speciesId: string?): Model?
	local chosen = speciesId or SpawnConfig.RollSpecies(rng)
	local spot = findSpot()
	if not spot then
		return nil
	end
	local data = RecipeBook.GetSpecies(chosen)
	if not data then
		return nil
	end

	local model = BlobModelGenerator.Build(chosen)
	model.Name = "Wild_" .. data.Name:gsub(" ", "")
	model:SetAttribute("BlobId", "Wild_" .. HttpService:GenerateGUID(false))
	model:SetAttribute("Wild", true)
	local base = CFrame.new(spot + Vector3.new(0, BlobModelGenerator.GetHalfHeight(chosen), 0))
		* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	model:PivotTo(base)
	model:SetAttribute("BaseCFrame", base)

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

	wild[model] = { Species = chosen }
	model.Parent = folder

	task.delay(SpawnConfig.Lifetime, function()
		if wild[model] then
			removeWild(model)
		end
	end)

	if BlobConfig.GetRarityIndex(data.Rarity) >= BlobConfig.GetRarityIndex(SpawnConfig.AnnounceFromRarity) then
		notify(nil, "A wild " .. data.Rarity .. " " .. data.Name .. " " .. data.Emoji .. " appeared somewhere on the island!", BlobConfig.Rarities[data.Rarity].Color)
	end
	return model
end

function WildBlobService.Count(): number
	local count = 0
	for _ in wild do
		count += 1
	end
	return count
end

-- Starts the spawn loop. Fills half the island straight away.
function WildBlobService.Start()
	if running or not SpawnConfig.Enabled then
		return
	end
	running = true
	for _ = 1, math.floor(SpawnConfig.MaxWildBlobs / 2) do
		WildBlobService.SpawnOne()
	end
	task.spawn(function()
		while running do
			task.wait(SpawnConfig.SpawnInterval)
			if #Players:GetPlayers() > 0 and WildBlobService.Count() < SpawnConfig.MaxWildBlobs then
				WildBlobService.SpawnOne()
			end
		end
	end)
end

return WildBlobService
