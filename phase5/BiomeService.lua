-- BiomeService (ModuleScript)
-- Location: ServerScriptService > Server > Services > BiomeService
-- Which biomes each player has unlocked. Unlock a biome by holding E at its
-- gate (end of the bridge) or with Remotes > UnlockBiome. Unlocked biomes
-- are player attributes "Biome_<Id>" = true; the client uses them to open
-- the gates for that player only. The server also sends anyone who gets
-- into a locked biome back to their plot.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BiomeConfig = require(Shared:WaitForChild("BiomeConfig"))
local NumberFormat = require(Shared:WaitForChild("Modules"):WaitForChild("NumberFormat"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local NotifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent
local UnlockRemote = Remotes:WaitForChild("UnlockBiome") :: RemoteFunction

local Services = script.Parent
local PlotService = require(Services:WaitForChild("PlotService"))
local CurrencyService = require(Services:WaitForChild("CurrencyService"))

local BiomeService = {}

local RED = Color3.fromRGB(255, 120, 120)
local unlocked: { [Player]: { [string]: boolean } } = {}
local lastRequest: { [Player]: number } = {}
local regions: { { Id: string, Part: BasePart } } = {}
local mainGround: BasePart? = nil
local running = false

local function notify(player: Player, text: string, color: Color3?)
	NotifyRemote:FireClient(player, text, color)
end

local function inside(part: BasePart, position: Vector3, margin: number): boolean
	local p = part.CFrame:PointToObjectSpace(position)
	return math.abs(p.X) <= part.Size.X / 2 + margin and math.abs(p.Z) <= part.Size.Z / 2 + margin and p.Y > -30 and p.Y < 80
end

-- The biome at a world position, or nil (bridges and the sky count as none)
function BiomeService.GetBiomeAt(position: Vector3): string?
	for _, region in regions do
		if inside(region.Part, position, 0) then
			return region.Id
		end
	end
	if mainGround and inside(mainGround, position, 0) then
		return BiomeConfig.Start
	end
	return nil
end

-- The Ground part of a biome island (nil for the starting island)
function BiomeService.GetGround(biomeId: string): BasePart?
	for _, region in regions do
		if region.Id == biomeId then
			return region.Part
		end
	end
	return nil
end

function BiomeService.IsUnlocked(player: Player, biomeId: string): boolean
	if biomeId == BiomeConfig.Start then
		return true
	end
	local mine = unlocked[player]
	return mine ~= nil and mine[biomeId] == true
end

local function sync(player: Player)
	for _, biome in BiomeConfig.List do
		player:SetAttribute("Biome_" .. biome.Id, BiomeService.IsUnlocked(player, biome.Id))
	end
end

-- Buys a biome. Returns true, or false and a reason.
function BiomeService.Unlock(player: Player, biomeId: any): (boolean, string?)
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < 0.3 then
		return false, nil
	end
	lastRequest[player] = now
	local biome = if type(biomeId) == "string" then BiomeConfig.Get(biomeId) else nil
	if not biome or not unlocked[player] then
		return false, "Unknown biome"
	end
	if BiomeService.IsUnlocked(player, biome.Id) then
		return false, biome.Name .. " is already unlocked!"
	end
	if not CurrencyService.TrySpend(player, biome.Cost) then
		return false, "Not enough cash! " .. biome.Name .. " costs " .. NumberFormat.Money(biome.Cost) .. "."
	end
	unlocked[player][biome.Id] = true
	sync(player)
	notify(player, string.format("%s %s unlocked! New blobs await.", biome.Icon, biome.Name), biome.Accent)
	return true, nil
end

-- Sets up a joining player. Phase 7 passes in their saved biome list.
function BiomeService.InitPlayer(player: Player, saved: { string }?)
	local mine = { [BiomeConfig.Start] = true }
	if type(saved) == "table" then
		for _, id in saved do
			if type(id) == "string" and BiomeConfig.Get(id) then
				mine[id] = true
			end
		end
	end
	unlocked[player] = mine
	sync(player)
end

-- Plain data for saving (Phase 7): list of unlocked biome ids
function BiomeService.Serialize(player: Player): { string }
	local list = {}
	for id, isUnlocked in unlocked[player] or {} do
		if isUnlocked then
			table.insert(list, id)
		end
	end
	return list
end

function BiomeService.ClearPlayer(player: Player)
	unlocked[player] = nil
	lastRequest[player] = nil
end

local function setUpGate(biome: BiomeConfig.Biome, gate: BasePart)
	if gate:FindFirstChild("UnlockPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "UnlockPrompt"
	prompt.ActionText = "Unlock " .. NumberFormat.Money(biome.Cost)
	prompt.ObjectText = biome.Icon .. " " .. biome.Name
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0.6
	prompt.Parent = gate
	prompt.Triggered:Connect(function(player)
		local ok, problem = BiomeService.Unlock(player, biome.Id)
		if not ok and problem then
			notify(player, problem, RED)
		end
	end)
end

function BiomeService.Init()
	local map = workspace:WaitForChild("Map")
	local grass = map:WaitForChild("Ground"):FindFirstChild("Grass")
	mainGround = if grass and grass:IsA("BasePart") then grass else nil
	table.clear(regions)
	local biomes = map:FindFirstChild("Biomes")
	if not biomes then
		warn("[Merge a Blob] Workspace > Map > Biomes is missing. Run the Phase 5 biome map script.")
	else
		for _, biome in BiomeConfig.List do
			local model = biomes:FindFirstChild(biome.Id)
			local ground = model and model:FindFirstChild("Ground")
			if ground and ground:IsA("BasePart") then
				table.insert(regions, { Id = biome.Id, Part = ground })
				local gate = model:FindFirstChild("Gate")
				if gate and gate:IsA("BasePart") then
					setUpGate(biome, gate)
				end
			elseif biome.Id ~= BiomeConfig.Start then
				warn("[Merge a Blob] Biome island missing:", biome.Id)
			end
		end
	end

	UnlockRemote.OnServerInvoke = function(player: Player, biomeId: any)
		local ok, problem = BiomeService.Unlock(player, biomeId)
		return { Ok = ok, Reason = problem }
	end
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

-- Once a second: note which biome each player is in, and send anyone in a
-- biome they haven't unlocked back to their plot.
function BiomeService.Start()
	if running then
		return
	end
	running = true
	task.spawn(function()
		while running do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") and unlocked[player] then
					local biomeId = BiomeService.GetBiomeAt(root.Position)
					player:SetAttribute("CurrentBiome", biomeId)
					if biomeId and not BiomeService.IsUnlocked(player, biomeId) then
						local biome = BiomeConfig.Get(biomeId) :: BiomeConfig.Biome
						notify(player, "Unlock " .. biome.Name .. " at its gate first!", RED)
						PlotService.TeleportToPlot(player)
					end
				end
			end
		end
	end)
end

return BiomeService
