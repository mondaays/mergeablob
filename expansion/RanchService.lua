-- RanchService (ModuleScript)
-- Location: ServerScriptService > Server > Services > RanchService
-- Ranch Phase 2. Turns each plot into a ranch of corrals (8 corrals of 8 blobs
-- since the ranch base redesign; BaseService builds the rest of the ranch).
-- Capacity upgrades unlock pens; each pen has a habitat the player can
-- change. Builds the pen floors, fences, decorations and signs, puts new
-- blobs in the pen that suits them best, and handles Remotes > RanchAction:
--   { Action = "GetState" }
--   { Action = "SetHabitat", Pen = 1..4, Habitat = "Aquatic" }
--   { Action = "AutoSort" }
-- Every request is checked here: owner, pen unlocked, enough cash.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HabitatConfig = require(Shared:WaitForChild("HabitatConfig"))
local SpeciesConfig = require(Shared:WaitForChild("SpeciesConfig"))
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))

local Services = script.Parent
local PlotService = require(Services:WaitForChild("PlotService"))
local BlobService = require(Services:WaitForChild("BlobService"))
local CurrencyService = require(Services:WaitForChild("CurrencyService"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local NotifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent

local RanchService = {}

type Ranch = { Pens: { string }, Layout: number? }

local ranches: { [Player]: Ranch } = {}
local capacityConnections: { [Player]: RBXScriptConnection } = {}
local lastAction: { [Player]: number } = {}

local function notify(player: Player, text: string, color: Color3?)
	NotifyRemote:FireClient(player, text, color)
end

local function penCount(player: Player): number
	local plot = PlotService.GetPlot(player)
	return if plot then HabitatConfig.PensForPlot(plot) else 1
end

-- Open slots in each habitat (Habitat Size upgrade, 4 to 8)
local function penSize(player: Player): number
	local plot = PlotService.GetPlot(player)
	return if plot then HabitatConfig.SizeForPlot(plot) else 4
end

function RanchService.GetPenHabitat(player: Player, pen: number): string
	local ranch = ranches[player]
	return ranch and ranch.Pens[pen] or "Standard"
end

function RanchService.IsPenUnlocked(player: Player, pen: number): boolean
	return pen >= 1 and pen <= penCount(player)
end

-- Comfort (0..1) of a species in a pen of this player's ranch
function RanchService.GetComfort(player: Player, speciesId: string, pen: number): number
	local traits = SpeciesConfig.Get(speciesId)
	return HabitatConfig.GetComfort(traits and traits.Habitat or "Standard", RanchService.GetPenHabitat(player, pen))
end

----------------------------------------------------------------------
-- Pen visuals
----------------------------------------------------------------------

local function part(props: { [string]: any }, parent: Instance): BasePart
	local p = Instance.new(props.ClassName or "Part")
	props.ClassName = nil
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	p.Parent = parent
	return p
end

-- Small decorations along the back edge of a pen, by habitat
local function decorate(habitat: string, folder: Instance, at: (number, number, number) -> CFrame, depth: number, width: number)
	local def = HabitatConfig.Habitats[habitat]
	local rng = Random.new(#habitat * 7)
	local edgeZ = depth / 2 - 1.6
	if habitat == "Standard" then
		for i = 1, 6 do
			local x = -width / 2 + 4 + (i - 1) * (width - 8) / 5
			part({ Name = "Flower", Shape = Enum.PartType.Ball, Size = Vector3.new(0.9, 0.9, 0.9), Color = if i % 2 == 0 then def.Accent else Color3.fromRGB(255, 140, 190), Material = Enum.Material.SmoothPlastic, CFrame = at(x, 0.5, edgeZ) }, folder)
			part({ Name = "Stem", Size = Vector3.new(0.2, 0.8, 0.2), Color = Color3.fromRGB(70, 150, 60), CFrame = at(x, 0.05, edgeZ) }, folder)
		end
	elseif habitat == "Aquatic" then
		for i = 1, 5 do
			local x = -width / 2 + 6 + (i - 1) * (width - 12) / 4
			part({ Name = "LilyPad", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.15, 2.6, 2.6), Color = Color3.fromRGB(90, 180, 80), CFrame = at(x + rng:NextNumber(-2, 2), 0.12, rng:NextNumber(-depth / 3, depth / 3)) * CFrame.Angles(0, 0, math.rad(90)) }, folder)
		end
		for _, side in { -1, 1 } do
			part({ Name = "Sand", Size = Vector3.new(2.5, 0.14, depth - 1), Color = def.Accent, Material = Enum.Material.Sand, CFrame = at(side * (width / 2 - 1.5), 0.04, 0) }, folder)
		end
	elseif habitat == "Volcanic" then
		for i = 1, 5 do
			local x = -width / 2 + 6 + (i - 1) * (width - 12) / 4
			part({ Name = "Rock", Size = Vector3.new(2.6, 1.8, 2.2), Color = Color3.fromRGB(45, 38, 38), Material = Enum.Material.Basalt, CFrame = at(x, 0.8, edgeZ) * CFrame.Angles(0, rng:NextNumber(0, 3), 0) }, folder)
			part({ Name = "Vent", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 1.6, 1.6), Color = def.Accent, Material = Enum.Material.Neon, CFrame = at(x + 3, 0.08, edgeZ - 2.5) * CFrame.Angles(0, 0, math.rad(90)) }, folder)
		end
	elseif habitat == "Frozen" then
		for i = 1, 6 do
			local x = -width / 2 + 4 + (i - 1) * (width - 8) / 5
			part({ Name = "SnowMound", Shape = Enum.PartType.Ball, Size = Vector3.new(2.8, 2.8, 2.8), Color = Color3.new(1, 1, 1), Material = Enum.Material.Snow, CFrame = at(x, -0.4, edgeZ) }, folder)
			part({ Name = "Icicle", Size = Vector3.new(0.6, 2.4, 0.6), Color = def.Accent, Material = Enum.Material.Ice, Transparency = 0.2, CFrame = at(x + 1.6, 1.1, edgeZ - 0.6) * CFrame.Angles(0, 0, math.rad(12)) }, folder)
		end
	elseif habitat == "Shadow" then
		for i = 1, 5 do
			local x = -width / 2 + 6 + (i - 1) * (width - 12) / 4
			local crystal = part({ Name = "Crystal", Size = Vector3.new(0.9, 2.8, 0.9), Color = def.Accent, Material = Enum.Material.Neon, CFrame = at(x, 1.3, edgeZ) * CFrame.Angles(0, math.rad(45), math.rad(rng:NextNumber(-12, 12))) }, folder)
			if i % 2 == 1 then
				local light = Instance.new("PointLight")
				light.Color = def.Accent
				light.Range = 12
				light.Brightness = 1.2
				light.Parent = crystal
			end
		end
	end
end

local function countInPen(player: Player, pen: number): (number, number)
	local count, happy = 0, 0
	local first, last = HabitatConfig.SlotRange(pen)
	for index, record in BlobService.GetBlobs(player) do
		if index >= first and index <= last then
			count += 1
			happy += record.Happiness or 70
		end
	end
	return count, if count > 0 then happy / count else 0
end

local function signText(player: Player, pen: number): string
	if not RanchService.IsPenUnlocked(player, pen) then
		return "🔒 Habitat " .. pen .. " · Expand your ranch at the blue pad"
	end
	local def = HabitatConfig.Habitats[RanchService.GetPenHabitat(player, pen)]
	local count = countInPen(player, pen)
	return string.format("%s %s · %d/%d", def.Emoji, def.Name, count, penSize(player))
end

-- Rebuilds every pen of a player's plot
function RanchService.BuildPens(player: Player)
	local plot = PlotService.GetPlot(player)
	if not plot then
		return
	end
	local old = plot:FindFirstChild("Ranch")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Ranch"
	local pivot = plot:GetPivot()
	local unlocked = penCount(player)
	local habitats = HabitatConfig.PensForPlot(plot)

	for pen = 1, HabitatConfig.PenCount do
		if not HabitatConfig.PenVisible(pen, habitats) then
			continue
		end
		local centre, size = HabitatConfig.PenRect(pen)
		local penFolder = Instance.new("Model")
		penFolder.Name = "Pen_" .. pen
		penFolder:SetAttribute("Pen", pen)
		local function at(x: number, y: number, z: number): CFrame
			return pivot * CFrame.new(centre.X + x, centre.Y + y, centre.Z + z)
		end
		local isOpen = pen <= unlocked
		local habitat = RanchService.GetPenHabitat(player, pen)
		local def = HabitatConfig.Habitats[habitat]
		penFolder:SetAttribute("Habitat", habitat)
		penFolder:SetAttribute("Unlocked", isOpen)

		part({
			Name = "Floor",
			Size = Vector3.new(size.X - 0.4, 0.12, size.Y - 0.4),
			Color = if isOpen then def.Floor else Color3.fromRGB(150, 150, 155),
			Material = if isOpen then def.Material else Enum.Material.Slate,
			Transparency = if isOpen and habitat == "Aquatic" then 0.25 else 0,
			CFrame = at(0, 0.02, 0),
		}, penFolder)

		-- Energy walls (walk-through, so players can reach blobs) with rounded
		-- orange corner posts, as in the ranch concept art
		local hx, hz = size.X / 2, size.Y / 2
		local wallColor = if isOpen then Color3.fromRGB(120, 220, 255) else Color3.fromRGB(170, 175, 185)
		local postColor = if isOpen then Color3.fromRGB(255, 150, 60) else Color3.fromRGB(150, 150, 155)
		for _, wall in {
			{ Vector3.new(size.X - 1.6, 2.2, 0.25), Vector3.new(0, 1.2, -hz) },
			{ Vector3.new(size.X - 1.6, 2.2, 0.25), Vector3.new(0, 1.2, hz) },
			{ Vector3.new(0.25, 2.2, size.Y - 1.6), Vector3.new(-hx, 1.2, 0) },
			{ Vector3.new(0.25, 2.2, size.Y - 1.6), Vector3.new(hx, 1.2, 0) },
		} do
			part({ Name = "EnergyWall", Size = wall[1], Color = wallColor, Material = Enum.Material.ForceField, Transparency = if isOpen then 0.1 else 0.4, CFrame = at(wall[2].X, wall[2].Y, wall[2].Z) }, penFolder)
			part({ Name = "WallBase", Size = Vector3.new(math.max(wall[1].X, 0.6), 0.3, math.max(wall[1].Z, 0.6)), Color = Color3.fromRGB(250, 236, 205), Material = Enum.Material.SmoothPlastic, CFrame = at(wall[2].X, 0.15, wall[2].Z) }, penFolder)
		end
		for _, corner in { { -hx, -hz }, { hx, -hz }, { -hx, hz }, { hx, hz } } do
			part({ Name = "Post", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.8, 1.3, 1.3), Color = postColor, Material = Enum.Material.SmoothPlastic, CFrame = at(corner[1], 1.4, corner[2]) * CFrame.Angles(0, 0, math.rad(90)) }, penFolder)
			part({ Name = "PostCap", Shape = Enum.PartType.Ball, Size = Vector3.new(1.4, 1.4, 1.4), Color = if isOpen then Color3.fromRGB(255, 235, 170) else postColor, Material = if isOpen then Enum.Material.Neon else Enum.Material.SmoothPlastic, CFrame = at(corner[1], 3, corner[2]) }, penFolder)
		end

		if isOpen then
			decorate(habitat, penFolder, at, size.Y, size.X)
		end

		-- Sign floating over the corral's front wall
		local anchor = part({ Name = "SignAnchor", Size = Vector3.new(0.2, 0.2, 0.2), Transparency = 1, CFrame = at(0, 4.4, -hz) }, penFolder)
		local gui = Instance.new("BillboardGui")
		gui.Name = "PenSign"
		gui.Size = UDim2.fromScale(14, 1.8)
		gui.MaxDistance = 120
		gui.LightInfluence = 0
		gui.Adornee = anchor
		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextColor3 = if isOpen then Color3.new(1, 1, 1) else Color3.fromRGB(210, 210, 215)
		label.Text = signText(player, pen)
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Color = Color3.fromRGB(25, 25, 35)
		stroke.Parent = label
		label.Parent = gui
		gui.Parent = anchor

		penFolder.Parent = folder
	end
	folder.Parent = plot
end

-- Updates only the sign text (cheap; called by BlobBehaviourService)
function RanchService.RefreshSigns(player: Player)
	local plot = PlotService.GetPlot(player)
	local folder = plot and plot:FindFirstChild("Ranch")
	if not folder then
		return
	end
	for pen = 1, HabitatConfig.PenCount do
		local penModel = folder:FindFirstChild("Pen_" .. pen)
		local anchor = penModel and penModel:FindFirstChild("SignAnchor")
		local gui = anchor and anchor:FindFirstChild("PenSign")
		local label = gui and gui:FindFirstChild("Label")
		if label then
			local text = signText(player, pen)
			if label.Text ~= text then
				label.Text = text
			end
		end
	end
end

----------------------------------------------------------------------
-- Slots
----------------------------------------------------------------------

-- Best free slot for a new blob: a pen with the highest comfort, then the
-- lowest pen number. nil when every unlocked slot is taken.
function RanchService.PickSlot(player: Player, speciesId: string): number?
	local best, bestComfort = nil, -1
	for pen = 1, penCount(player) do
		local comfort = RanchService.GetComfort(player, speciesId, pen)
		if comfort > bestComfort then
			local first, last = HabitatConfig.SlotRange(pen)
			for index = first, last do
				if BlobService.IsSlotFree(player, index) then
					best, bestComfort = index, comfort
					break
				end
			end
		end
	end
	return best
end

-- Moves every blob to the pen that suits it best (rarest blobs choose first).
-- Returns how many blobs changed pen.
function RanchService.AutoSort(player: Player): number
	local pens = penCount(player)
	local items = {}
	for index, record in BlobService.GetBlobs(player) do
		table.insert(items, { From = index, Species = record.Species })
	end
	table.sort(items, function(a, b)
		local ra = BlobConfig.GetRarityIndex((RecipeBook.GetSpecies(a.Species) or {}).Rarity or "Common")
		local rb = BlobConfig.GetRarityIndex((RecipeBook.GetSpecies(b.Species) or {}).Rarity or "Common")
		if ra ~= rb then
			return ra > rb
		end
		return a.From < b.From
	end)
	local used = {}
	local free = {}
	local size = penSize(player)
	for pen = 1, pens do
		free[pen] = size
	end
	local penOf = {}
	for _, item in items do
		local bestPen, bestComfort = nil, -1
		local currentPen = HabitatConfig.PenOfSlot(item.From)
		for pen = 1, pens do
			if free[pen] > 0 then
				local comfort = RanchService.GetComfort(player, item.Species, pen)
				-- prefer staying put when it is just as comfortable
				if comfort > bestComfort or (comfort == bestComfort and pen == currentPen) then
					bestPen, bestComfort = pen, comfort
				end
			end
		end
		bestPen = bestPen or currentPen
		free[bestPen] -= 1
		penOf[item.From] = bestPen
	end
	-- Blobs already in their chosen pen keep their slot; the rest fill gaps
	local moves = {}
	for _, item in items do
		if HabitatConfig.PenOfSlot(item.From) == penOf[item.From] then
			used[item.From] = true
		end
	end
	local changed = 0
	for _, item in items do
		if not used[item.From] or HabitatConfig.PenOfSlot(item.From) ~= penOf[item.From] then
			local first = HabitatConfig.SlotRange(penOf[item.From])
			for index = first, first + size - 1 do
				if not used[index] then
					used[index] = true
					moves[item.From] = index
					changed += 1
					break
				end
			end
		end
	end
	if changed > 0 then
		changed = BlobService.Relocate(player, moves)
	end
	RanchService.RefreshSigns(player)
	return changed
end

----------------------------------------------------------------------
-- Remote
----------------------------------------------------------------------

function RanchService.GetState(player: Player)
	local pens = {}
	for pen = 1, HabitatConfig.PenCount do
		local count, happy = countInPen(player, pen)
		pens[pen] = {
			Habitat = RanchService.GetPenHabitat(player, pen),
			Unlocked = RanchService.IsPenUnlocked(player, pen),
			Count = count,
			Happiness = math.floor(happy + 0.5),
		}
	end
	return { Ok = true, Pens = pens, SlotsPerPen = penSize(player) }
end

local function setHabitat(player: Player, pen: any, habitat: any): (boolean, string)
	local ranch = ranches[player]
	if not ranch then
		return false, "Your ranch isn't ready yet."
	end
	if type(pen) ~= "number" or pen % 1 ~= 0 or not RanchService.IsPenUnlocked(player, pen) then
		return false, "That pen is locked."
	end
	local def = type(habitat) == "string" and HabitatConfig.Habitats[habitat]
	if not def then
		return false, "Unknown habitat."
	end
	if ranch.Pens[pen] == habitat then
		return false, "This pen is already a " .. def.Name .. "."
	end
	if def.Cost > 0 and not CurrencyService.TrySpend(player, def.Cost) then
		return false, "Not enough cash."
	end
	for i = #ranch.Pens + 1, pen - 1 do
		ranch.Pens[i] = "Standard"
	end
	ranch.Pens[pen] = habitat
	RanchService.BuildPens(player)
	notify(player, def.Emoji .. " Pen " .. pen .. " is now a " .. def.Name .. "!", Color3.fromRGB(120, 230, 140))
	return true, "ok"
end

local function onAction(player: Player, request: any)
	if type(request) ~= "table" then
		return { Ok = false, Message = "Bad request." }
	end
	local now = os.clock()
	if request.Action ~= "GetState" then
		if lastAction[player] and now - lastAction[player] < 0.4 then
			return { Ok = false, Message = "Slow down a little." }
		end
		lastAction[player] = now
	end
	if request.Action == "GetState" then
		return RanchService.GetState(player)
	elseif request.Action == "SetHabitat" then
		local ok, message = setHabitat(player, request.Pen, request.Habitat)
		local state = RanchService.GetState(player)
		state.Ok, state.Message = ok, message
		return state
	elseif request.Action == "AutoSort" then
		local moved = RanchService.AutoSort(player)
		notify(player, if moved > 0 then string.format("🏡 Moved %d blob(s) to better corrals.", moved) else "🏡 Every blob is already in its best corral.", Color3.fromRGB(255, 230, 120))
		local state = RanchService.GetState(player)
		state.Moved = moved
		return state
	end
	return { Ok = false, Message = "Unknown action." }
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

function RanchService.Init()
	local remote = Remotes:FindFirstChild("RanchAction")
	if not remote then
		remote = Instance.new("RemoteFunction")
		remote.Name = "RanchAction"
		remote.Parent = Remotes
	end
	(remote :: RemoteFunction).OnServerInvoke = onAction

	-- Every plot is a ranch: the slot discs are hidden (pens replace them)
	for _, plot in PlotService.GetAllPlots() do
		plot:SetAttribute("RanchMode", true)
		-- The island's grass blades poke through the pen floors: under each
		-- plot use leafy grass, which looks the same but has no blades
		local base = plot:FindFirstChild("Base")
		if base and base:IsA("BasePart") then
			local half = (base.CFrame - base.Position):VectorToWorldSpace(base.Size / 2)
			half = Vector3.new(math.abs(half.X), 4, math.abs(half.Z))
			local region = Region3.new(base.Position - half, base.Position + half):ExpandToGrid(4)
			pcall(function()
				workspace.Terrain:ReplaceMaterial(region, 4, Enum.Material.Grass, Enum.Material.LeafyGrass)
			end)
		end
		local slots = plot:FindFirstChild("Slots")
		if slots then
			for _, slot in slots:GetChildren() do
				if slot:IsA("BasePart") then
					slot.Transparency = 1
				end
			end
		end
	end
	BlobService.PickSlot = RanchService.PickSlot
end

function RanchService.InitPlayer(player: Player, saved: any)
	local pens = {}
	local savedPens = type(saved) == "table" and saved.Pens
	if type(savedPens) == "table" and saved.Layout ~= HabitatConfig.Layout then
		-- old save: 4 pens of 16 slots become 8 corrals of 8
		savedPens = HabitatConfig.MigratePens(savedPens)
	end
	for pen = 1, HabitatConfig.PenCount do
		local habitat = type(savedPens) == "table" and savedPens[pen]
		pens[pen] = if type(habitat) == "string" and HabitatConfig.Habitats[habitat] then habitat else "Standard"
	end
	ranches[player] = { Pens = pens }
	RanchService.BuildPens(player)

	-- Rebuild when the player buys more space
	local plot = PlotService.GetPlot(player)
	if plot then
		capacityConnections[player] = plot:GetAttributeChangedSignal("Capacity"):Connect(function()
			RanchService.BuildPens(player)
		end)
	end
end

function RanchService.Serialize(player: Player): Ranch?
	local ranch = ranches[player]
	return if ranch then { Pens = table.clone(ranch.Pens), Layout = HabitatConfig.Layout } else nil
end

function RanchService.ClearPlayer(player: Player)
	if capacityConnections[player] then
		capacityConnections[player]:Disconnect()
		capacityConnections[player] = nil
	end
	local plot = PlotService.GetPlot(player)
	local folder = plot and plot:FindFirstChild("Ranch")
	if folder then
		folder:Destroy()
	end
	ranches[player] = nil
	lastAction[player] = nil
end

return RanchService
