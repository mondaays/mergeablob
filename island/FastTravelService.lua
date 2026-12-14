--[[
	FastTravelService
	Location: ServerScriptService > Server > Services > FastTravelService
	Validates and performs fast travel (Home or any unlocked biome landmark) and
	tracks per-player map discovery (64x64 cell bitset) for the world map's fog of war.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))
local BiomeConfig = require(Shared:WaitForChild("BiomeConfig"))

local PlotService = require(script.Parent:WaitForChild("PlotService"))
local BiomeService = require(script.Parent:WaitForChild("BiomeService"))

local FastTravelService = {}

local GRID = 64
local WORLD_HALF = 1200
local CELL = (WORLD_HALF * 2) / GRID -- 37.5 studs
local REVEAL_RADIUS = 150
local SANCTUARY_REVEAL = 300
local COOLDOWN = 8
local FRONT_OFFSET = 40 -- landmarks are up to ~30 studs across

local LANDMARKS = {
	Fruit = "GreatFruitTree",
	Jungle = "TempleOfTheAncients",
	Coral = "Lighthouse",
	Volcanic = "EmberForge",
	Frozen = "FrostSpire",
	Candy = "GingerbreadCastle",
	Cosmic = "StarObservatory",
}
local BYTES = (GRID * GRID) / 8 -- 512

type State = { Bits: { [number]: number }, Pending: { number } }

local states: { [Player]: State } = {}
local lastTravel: { [Player]: number } = {}
local discoveryRemote: RemoteEvent
local travelRemote: RemoteFunction

local function getRemotes(): Folder
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	return remotes :: Folder
end

local function ensureRemote(className: string, name: string): Instance
	local remotes = getRemotes()
	local existing = remotes:FindFirstChild(name)
	if existing then
		return existing
	end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = remotes
	return inst
end

local function notify(player: Player, text: string)
	local remote = getRemotes():FindFirstChild("Notify")
	if remote and remote:IsA("RemoteEvent") then
		remote:FireClient(player, text, Color3.fromRGB(255, 120, 120))
	end
end

-- Bitset helpers (cell index is 0-based: row * GRID + column).
local function cellIndex(x: number, z: number): number?
	local cx = math.floor((x + WORLD_HALF) / CELL)
	local cz = math.floor((z + WORLD_HALF) / CELL)
	if cx < 0 or cz < 0 or cx >= GRID or cz >= GRID then
		return nil
	end
	return cz * GRID + cx
end

local function setCell(state: State, index: number): boolean
	local byteIndex = bit32.rshift(index, 3)
	local mask = bit32.lshift(1, index % 8)
	local current = state.Bits[byteIndex] or 0
	if bit32.band(current, mask) ~= 0 then
		return false
	end
	state.Bits[byteIndex] = bit32.bor(current, mask)
	table.insert(state.Pending, index)
	return true
end

local function reveal(state: State, x: number, z: number, radius: number)
	local minCx = math.max(0, math.floor((x - radius + WORLD_HALF) / CELL))
	local maxCx = math.min(GRID - 1, math.floor((x + radius + WORLD_HALF) / CELL))
	local minCz = math.max(0, math.floor((z - radius + WORLD_HALF) / CELL))
	local maxCz = math.min(GRID - 1, math.floor((z + radius + WORLD_HALF) / CELL))
	for cz = minCz, maxCz do
		for cx = minCx, maxCx do
			local centreX = -WORLD_HALF + (cx + 0.5) * CELL
			local centreZ = -WORLD_HALF + (cz + 0.5) * CELL
			local dx, dz = centreX - x, centreZ - z
			if dx * dx + dz * dz <= radius * radius then
				setCell(state, cz * GRID + cx)
			end
		end
	end
end

local function encode(state: State): string
	local parts = table.create(BYTES)
	for i = 0, BYTES - 1 do
		parts[i + 1] = string.format("%02x", state.Bits[i] or 0)
	end
	return table.concat(parts)
end

local function decode(state: State, hex: string)
	if #hex ~= BYTES * 2 then
		return
	end
	for i = 0, BYTES - 1 do
		local value = tonumber(string.sub(hex, i * 2 + 1, i * 2 + 2), 16)
		if value then
			state.Bits[i] = value
		end
	end
end

function FastTravelService.InitPlayer(player: Player, saved: string?)
	local state: State = { Bits = {}, Pending = {} }
	if type(saved) == "string" then
		decode(state, saved)
	end
	reveal(state, 0, 0, SANCTUARY_REVEAL)
	state.Pending = {}
	states[player] = state
	discoveryRemote:FireClient(player, encode(state))
end

function FastTravelService.Serialize(player: Player): string
	local state = states[player]
	if not state then
		return string.rep("0", BYTES * 2)
	end
	return encode(state)
end

function FastTravelService.ClearPlayer(player: Player)
	states[player] = nil
	lastTravel[player] = nil
end

local function groundAt(x: number, z: number): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local result = workspace:Raycast(Vector3.new(x, 800, z), Vector3.new(0, -1000, 0), params)
	if result then
		return result.Position
	end
	return Vector3.new(x, 4, z)
end

local function findLandmark(biomeId: string): Instance?
	local map = workspace:FindFirstChild("Map")
	local decor = map and map:FindFirstChild("BiomeDecor")
	local folder = decor and decor:FindFirstChild(biomeId)
	if not folder then
		return nil
	end
	return folder:FindFirstChild(LANDMARKS[biomeId] or "")
end

-- Returns the landing position and the point to face.
local function destinationFor(biomeId: string): (Vector3, Vector3)
	local landmark = findLandmark(biomeId)
	local target: Vector3
	if landmark and landmark:IsA("Model") then
		target = landmark:GetPivot().Position
	else
		local centre = WorldConfig.GetCentre(biomeId)
		target = Vector3.new(centre.X, 0, centre.Y)
	end
	local flat = Vector3.new(target.X, 0, target.Z)
	local toSanctuary = -flat
	local dir = if toSanctuary.Magnitude > 1 then toSanctuary.Unit else Vector3.new(0, 0, 1)
	local spot = flat + dir * FRONT_OFFSET
	local ground = groundAt(spot.X, spot.Z)
	return ground, Vector3.new(target.X, ground.Y + 4, target.Z)
end

local function getRoot(player: Player): (Model?, BasePart?)
	local character = player.Character
	if not character then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil
	end
	return character, root
end

local function handleTravel(player: Player, destination: any)
	if type(destination) ~= "string" or #destination > 32 then
		return { Ok = false, Reason = "Invalid destination." }
	end
	local isHome = destination == "Home"
	if not isHome then
		if not BiomeConfig.Get(destination) then
			return { Ok = false, Reason = "Unknown place." }
		end
		if not BiomeService.IsUnlocked(player, destination) then
			return { Ok = false, Reason = "That biome is still locked." }
		end
	end
	local character, root = getRoot(player)
	if not character or not root then
		return { Ok = false, Reason = "You can't travel right now." }
	end
	local now = os.clock()
	local last = lastTravel[player]
	if last and now - last < COOLDOWN then
		return { Ok = false, Reason = string.format("Wait %d s to travel again.", math.ceil(COOLDOWN - (now - last))) }
	end
	lastTravel[player] = now

	if isHome then
		local ok = pcall(function()
			PlotService.TeleportToPlot(player)
		end)
		if not ok then
			lastTravel[player] = nil
			return { Ok = false, Reason = "Couldn't find your plot." }
		end
		return { Ok = true }
	end

	local ground, faceAt = destinationFor(destination)
	local position = ground + Vector3.new(0, 4, 0)
	pcall(function()
		player:RequestStreamAroundAsync(position, 5)
	end)
	-- Re-check that the character survived the (yielding) stream request.
	character, root = getRoot(player)
	if not character then
		lastTravel[player] = nil
		return { Ok = false, Reason = "You can't travel right now." }
	end
	character:PivotTo(CFrame.lookAt(position, faceAt))
	return { Ok = true }
end

function FastTravelService.Init()
	discoveryRemote = ensureRemote("RemoteEvent", "MapDiscovery") :: RemoteEvent
	travelRemote = ensureRemote("RemoteFunction", "FastTravel") :: RemoteFunction
	travelRemote.OnServerInvoke = handleTravel
	-- GameServer calls ClearPlayer after DataService has saved the discovery
end

function FastTravelService.Start()
	task.spawn(function()
		while true do
			task.wait(1)
			for player, state in states do
				local _, root = getRoot(player)
				if root then
					local p = root.Position
					reveal(state, p.X, p.Z, REVEAL_RADIUS)
				end
				if #state.Pending > 0 then
					local batch = state.Pending
					state.Pending = {}
					discoveryRemote:FireClient(player, batch)
				end
			end
		end
	end)
end

return FastTravelService
