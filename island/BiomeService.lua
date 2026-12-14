-- BiomeService (ModuleScript)
-- Location: ServerScriptService > Server > Services > BiomeService
-- Which biomes each player has unlocked. Unlock a biome by holding E at its
-- entrance (on the path from the sanctuary) or with Remotes > UnlockBiome.
-- Unlocked biomes are player attributes "Biome_<Id>" = true; the client uses
-- them to open the entrances for that player only. Which biome a position is
-- in comes from WorldConfig (the island layout), and the server sends anyone
-- who gets into a locked biome back to their plot.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BiomeConfig = require(Shared:WaitForChild("BiomeConfig"))
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))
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
local running = false

local function notify(player: Player, text: string, color: Color3?)
	NotifyRemote:FireClient(player, text, color)
end

-- The biome at a world position, or nil out at sea (see WorldConfig)
function BiomeService.GetBiomeAt(position: Vector3): string?
	return WorldConfig.GetBiomeAt(position.X, position.Z)
end

-- Old island maps had a Ground part per biome. Blob Island is terrain, so
-- there is none; kept so older callers still work.
function BiomeService.GetGround(_biomeId: string): BasePart?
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
			if type(id) == "string" then
				id = BiomeConfig.Renamed[id] or id -- e.g. Mystic Realm became Frozen Highlands
				if BiomeConfig.Get(id) then
					mine[id] = true
				end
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
	prompt.MaxActivationDistance = 20 -- the gate is tall; reach the path below it
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = gate
	-- The client opens the unlock screen (BiomeController); buying goes
	-- through the UnlockBiome remote, which BiomeService.Unlock checks.
end

function BiomeService.Init()
	local map = workspace:WaitForChild("Map")
	local biomes = map:FindFirstChild("Biomes")
	if not biomes then
		warn("[Merge a Blob] Workspace > Map > Biomes is missing. Run the island WorldBuilder.")
	else
		for _, biome in BiomeConfig.List do
			local model = biomes:FindFirstChild(biome.Id)
			local gate = model and model:FindFirstChild("Gate")
			if gate and gate:IsA("BasePart") then
				setUpGate(biome, gate)
			elseif biome.Id ~= BiomeConfig.Start then
				warn("[Merge a Blob] Biome entrance missing:", biome.Id)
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
