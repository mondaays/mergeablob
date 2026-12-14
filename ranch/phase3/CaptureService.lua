-- CaptureService (ModuleScript)
-- Location: ServerScriptService > Server > Services > CaptureService
-- Ranch Phase 3: the Blob Blaster. Every player gets a "BlobBlaster" tool.
-- Hold to suck wild blobs into the tank (BackpackService), fire them into a
-- ranch pen. The client only asks; this server checks everything:
--   Remotes > BlasterSuck (RemoteFunction): (model) -> ok
--     the model must be a live wild blob within Blaster range (+ slack);
--     WildBlobService.Capture does the biome, tank and rare-cooldown checks.
--   Remotes > BlasterFire (RemoteFunction): (aimPosition) -> ok, message, landing
--     you must stand on your own plot; the blob goes into the pen you aim at
--     (or the best pen with room) at the spot you aimed.
--   Remotes > BlasterUnload (RemoteFunction): () -> moved
--     on your own plot, empties the whole tank into your ranch.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPack = game:GetService("StarterPack")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlasterConfig = require(Shared:WaitForChild("BlasterConfig"))
local HabitatConfig = require(Shared:WaitForChild("HabitatConfig"))

local Services = script.Parent
local PlotService = require(Services:WaitForChild("PlotService"))
local BlobService = require(Services:WaitForChild("BlobService"))
local BackpackService = require(Services:WaitForChild("BackpackService"))
local WildBlobService = require(Services:WaitForChild("WildBlobService"))
local RanchService = require(Services:WaitForChild("RanchService"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local NotifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent

local CaptureService = {}

local TOOL_NAME = "BlobBlaster"
local lastSuck: { [Player]: number } = {}
local lastFire: { [Player]: number } = {}

local function notify(player: Player, text: string, color: Color3?)
	NotifyRemote:FireClient(player, text, color)
end

local function getRemote(name: string): RemoteFunction
	local remote = Remotes:FindFirstChild(name)
	if not remote then
		remote = Instance.new("RemoteFunction")
		remote.Name = name
		remote.Parent = Remotes
	end
	return remote :: RemoteFunction
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

----------------------------------------------------------------------
-- The tool (placeholder look: a chunky green vacuum with a glass tank)
----------------------------------------------------------------------

local function buildTool(): Tool
	local tool = Instance.new("Tool")
	tool.Name = TOOL_NAME
	tool.ToolTip = "Blob Blaster: hold to suck up blobs, fire them into your pens"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.GripPos = Vector3.new(0, -0.2, 0.6)

	local function piece(name: string, size: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = name
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.Color = color
		p.Material = material
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		return p
	end

	local handle = piece("Handle", Vector3.new(0.7, 0.7, 2.6), Color3.fromRGB(90, 200, 110), Enum.Material.SmoothPlastic)
	handle.Parent = tool
	local function attach(p: Part, offset: CFrame)
		p.CFrame = handle.CFrame * offset
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = p
		weld.Parent = p
		p.Parent = tool
	end
	-- Nozzle (front is -Z), glass tank on top, grip underneath
	attach(piece("Nozzle", Vector3.new(0.5, 1.4, 1.4), Color3.fromRGB(255, 210, 80), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder), CFrame.new(0, 0, -1.4) * CFrame.Angles(0, math.rad(90), 0))
	attach(piece("Tank", Vector3.new(1.3, 1.3, 1.3), Color3.fromRGB(150, 230, 255), Enum.Material.Glass, Enum.PartType.Ball), CFrame.new(0, 0.75, 0.3))
	attach(piece("Grip", Vector3.new(0.35, 0.9, 0.45), Color3.fromRGB(60, 60, 75), Enum.Material.SmoothPlastic), CFrame.new(0, -0.6, 0.5))
	local tank = tool:FindFirstChild("Tank") :: Part
	tank.Transparency = 0.35
	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = Vector3.new(0, 0, -2.2)
	muzzle.Parent = handle
	return tool
end

local function giveTool(player: Player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return
	end
	if backpack:FindFirstChild(TOOL_NAME) or (player.Character and player.Character:FindFirstChild(TOOL_NAME)) then
		return
	end
	local template = StarterPack:FindFirstChild(TOOL_NAME)
	if template then
		template:Clone().Parent = backpack
	end
end

----------------------------------------------------------------------
-- Suck
----------------------------------------------------------------------

local function onSuck(player: Player, model: any): boolean
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return false
	end
	local now = os.clock()
	if lastSuck[player] and now - lastSuck[player] < BlasterConfig.SuckInterval * 0.6 then
		return false
	end
	lastSuck[player] = now
	local wildFolder = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("WildBlobs")
	if not (wildFolder and model:IsDescendantOf(wildFolder)) then
		return false
	end
	local root = rootOf(player)
	local base = model:GetAttribute("BaseCFrame")
	if not root or typeof(base) ~= "CFrame" then
		return false
	end
	local reach = BlasterConfig.GetRange(player:GetAttribute("CollectRange")) + BlasterConfig.ServerSlack
	if (root.Position - base.Position).Magnitude > reach then
		return false
	end
	return WildBlobService.Capture(player, model, reach)
end

----------------------------------------------------------------------
-- Fire
----------------------------------------------------------------------

-- Which pen (1-4) a world point is over on this plot, or nil
local function penAt(plot: Model, point: Vector3): number?
	local localPoint = plot:GetPivot():PointToObjectSpace(point)
	if math.abs(localPoint.X) > HabitatConfig.PenWidth / 2 + 2 then
		return nil
	end
	local firstEdge = HabitatConfig.FirstPenZ - HabitatConfig.PenDepth / 2
	local pen = math.floor((localPoint.Z - firstEdge) / HabitatConfig.PenDepth) + 1
	return if pen >= 1 and pen <= HabitatConfig.PenCount then pen else nil
end

-- A landing spot inside a pen, as close as possible to where they aimed
local function clampIntoPen(plot: Model, pen: number, point: Vector3): Vector3
	local pivot = plot:GetPivot()
	local centre, size = HabitatConfig.PenRect(pen)
	local localPoint = pivot:PointToObjectSpace(point)
	local x = math.clamp(localPoint.X, centre.X - size.X / 2 + 3, centre.X + size.X / 2 - 3)
	local z = math.clamp(localPoint.Z, centre.Z - size.Y / 2 + 2.5, centre.Z + size.Y / 2 - 2.5)
	return pivot:PointToWorldSpace(Vector3.new(x, centre.Y, z))
end

local function freeSlotInPen(player: Player, pen: number): number?
	local first, last = HabitatConfig.SlotRange(pen)
	for index = first, last do
		if BlobService.IsSlotFree(player, index) then
			return index
		end
	end
	return nil
end

local function onFire(player: Player, aim: any): (boolean, string?, Vector3?)
	local now = os.clock()
	if lastFire[player] and now - lastFire[player] < BlasterConfig.FireInterval * 0.6 then
		return false, nil
	end
	lastFire[player] = now
	if BackpackService.Count(player) == 0 then
		return false, "Your tank is empty. Suck up some wild blobs first!"
	end
	local plot = PlotService.GetPlot(player)
	local root = rootOf(player)
	if not (plot and root) then
		return false, nil
	end
	if not BackpackService.IsOnOwnPlot(player) then
		return false, "Fire blobs into your ranch pens from your own plot. 🏡"
	end
	local aimPoint = if typeof(aim) == "Vector3" and (aim - root.Position).Magnitude <= BlasterConfig.FireRange then aim else root.Position
	local item = BackpackService.TakeNext(player)
	if not item then
		return false, nil
	end

	-- The pen they aimed at, if it is open and has room; otherwise the best pen
	local pen = penAt(plot, aimPoint)
	local slot = if pen and RanchService.IsPenUnlocked(player, pen) then freeSlotInPen(player, pen) else nil
	slot = slot or RanchService.PickSlot(player, item.Species)
	if not slot then
		BackpackService.PutBack(player, item)
		return false, "Your ranch is full! Expand it at the Upgrades pad."
	end
	local record, problem = BlobService.SpawnBlob(player, item.Species, item.Mutation, slot)
	if not record then
		BackpackService.PutBack(player, item)
		return false, problem
	end
	local landing = clampIntoPen(plot, HabitatConfig.PenOfSlot(slot), aimPoint)
	if record.Model then
		record.Model:SetAttribute("SpawnAt", landing) -- the client starts the blob here
	end
	return true, nil, landing
end

local function onUnload(player: Player): number
	if not BackpackService.IsOnOwnPlot(player) then
		notify(player, "Go back to your plot to unload your tank. 🏡", Color3.fromRGB(255, 120, 120))
		return 0
	end
	return BackpackService.Unload(player)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

function CaptureService.Init()
	getRemote("BlasterSuck").OnServerInvoke = onSuck
	getRemote("BlasterFire").OnServerInvoke = onFire
	getRemote("BlasterUnload").OnServerInvoke = onUnload

	local old = StarterPack:FindFirstChild(TOOL_NAME)
	if old then
		old:Destroy()
	end
	buildTool().Parent = StarterPack
	-- Players already in the game (StarterPack only fills new characters)
	for _, player in Players:GetPlayers() do
		giveTool(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastSuck[player] = nil
		lastFire[player] = nil
	end)
end

return CaptureService
