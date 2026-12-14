--[[
	Merge a Blob — Phase 1, Step 2: Map generator
	HOW TO USE: View > Command Bar, paste ALL of this, press Enter (edit mode, not Play).
	Safe to run again: it deletes the old Workspace > Map and builds a fresh one.
	Undo with Ctrl+Z (Cmd+Z on Mac) if you don't like the result.

	What it builds (everything lives in Workspace > Map):
	  Ground      grass, central plaza and paths
	  Plots       Plot1..Plot8, each with 64 slots (16 unlocked), sign, buy pad, expand pad, fences
	  Center      spawn, blob shop, rebirth portal, leaderboard board, giant blob
	  Decorations trees and giant decorative blobs
]]

local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

local TAG = "[Merge a Blob map]"

-- Layout settings (studs). Match EconomyConfig if you change slot counts.
local PLOT_COUNT = 8
local PLOT_RADIUS = 180 -- distance from map centre to each plot centre
local PLOT_WIDTH = 84
local PLOT_DEPTH = 96
local SLOT_COLUMNS = 8
local SLOT_ROWS = 8 -- 8 x 8 = 64 slots
local SLOT_SPACING = 9
local SLOT_SIZE = 7
local STARTING_SLOTS = 16
local SLOTS_PER_TIER = 16
local BLOB_PRICE = 50
local PLAZA_RADIUS = 60
local GROUND_SIZE = 640

local PLOT_COLORS = {
	Color3.fromRGB(255, 110, 110), -- red
	Color3.fromRGB(255, 170, 70), -- orange
	Color3.fromRGB(255, 220, 80), -- yellow
	Color3.fromRGB(110, 220, 110), -- green
	Color3.fromRGB(90, 170, 255), -- blue
	Color3.fromRGB(190, 120, 255), -- purple
	Color3.fromRGB(255, 130, 200), -- pink
	Color3.fromRGB(70, 210, 200), -- teal
}

local rng = Random.new(2026) -- fixed seed: same map every time

if RunService:IsRunning() then
	warn(TAG, "Stop the playtest first. Run this in edit mode.")
	return
end

local recording = ChangeHistoryService:TryBeginRecording("Generate Merge a Blob map")

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function part(props: { [string]: any }): BasePart
	local className = props.ClassName or "Part"
	local p = Instance.new(className) :: BasePart
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	-- Shape and Size first, so the shape change cannot resize the part afterwards
	if props.Shape then
		(p :: any).Shape = props.Shape
	end
	if props.Size then
		p.Size = props.Size
	end
	for key, value in props do
		if key ~= "Parent" and key ~= "ClassName" and key ~= "Shape" and key ~= "Size" then
			(p :: any)[key] = value
		end
	end
	p.Parent = props.Parent
	return p
end

local function folder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function model(name: string, parent: Instance): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

local function addStroke(label: GuiObject, thickness: number)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = thickness
	stroke.Color = Color3.fromRGB(30, 30, 40)
	stroke.Parent = label
end

local function textLabel(props: { [string]: any }): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Size = UDim2.fromScale(1, 1)
	local parent = props.Parent
	for key, value in props do
		if key ~= "Parent" then
			(label :: any)[key] = value
		end
	end
	label.Parent = parent
	return label
end

-- Floating text above a part
local function billboard(adornee: BasePart, name: string, text: string, color: Color3, height: number, width: number)
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Size = UDim2.fromScale(width, width * 0.4)
	-- The offset is measured in the part's own axes, so convert "straight up"
	-- into them (pads are tipped-over cylinders whose own up is sideways).
	gui.StudsOffsetWorldSpace = adornee.CFrame:VectorToObjectSpace(Vector3.new(0, height, 0))
	gui.AlwaysOnTop = false
	gui.MaxDistance = 150
	gui.LightInfluence = 0
	gui.Adornee = adornee
	gui.Parent = adornee
	local label = textLabel({ Name = "Label", Text = text, TextColor3 = color, Parent = gui })
	addStroke(label, 3)
	return gui
end

-- A SurfaceGui on the Front face (the side facing the map centre)
local function surfaceGui(target: BasePart, pixelsPerStud: number): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pixelsPerStud
	gui.LightInfluence = 0
	gui.MaxDistance = 200
	gui.Parent = target
	return gui
end

-- Flat disc lying on the ground (Roblox cylinders point along X, so tip it up)
local function disc(name: string, parent: Instance, position: Vector3, diameter: number, thickness: number, color: Color3, material: Enum.Material?): BasePart
	return part({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(thickness, diameter, diameter),
		CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Parent = parent,
	})
end

-- Point on the front of a sphere of radius r (front = -Z in the blob's own space)
local function onSphere(x: number, y: number, r: number, lift: number): Vector3
	local z = math.sqrt(math.max(r * r - x * x - y * y, 0))
	return Vector3.new(x, y, -(z + lift))
end

-- Cute decorative blob: body, eyes with shine, smile, cheeks and highlight.
-- cf: centre of the body, facing the way the face should look.
local function makeBlob(name: string, parent: Instance, cf: CFrame, size: number, color: Color3): Model
	local blob = model(name, parent)
	local r = size / 2
	local s = size / 20 -- face features are designed for a size 20 blob

	local body = part({
		Name = "Body",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(size, size, size),
		CFrame = cf,
		Color = color,
		Parent = blob,
	})
	blob.PrimaryPart = body

	local function feature(featureName: string, localPos: Vector3, d: number, featureColor: Color3, material: Enum.Material?, transparency: number?)
		part({
			Name = featureName,
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(d, d, d),
			CFrame = cf * CFrame.new(localPos),
			Color = featureColor,
			Material = material or Enum.Material.SmoothPlastic,
			Transparency = transparency or 0,
			CanCollide = false,
			CastShadow = false,
			Parent = blob,
		})
	end

	for _, side in { -1, 1 } do
		local ex, ey = 3.4 * s * side, 1.8 * s
		feature("EyeWhite", onSphere(ex, ey, r, -1.4 * s), 4.4 * s, Color3.new(1, 1, 1))
		feature("Pupil", onSphere(ex, ey - 0.2 * s, r, -0.3 * s), 2.6 * s, Color3.fromRGB(25, 25, 35))
		feature("Shine", onSphere(ex + 0.6 * s, ey + 0.5 * s, r, 0.35 * s), 0.9 * s, Color3.new(1, 1, 1), Enum.Material.Neon)
		feature("Cheek", onSphere(5.6 * s * side, -1.6 * s, r, -0.7 * s), 2.4 * s, Color3.fromRGB(255, 130, 160), nil, 0.25)
	end

	for i = -3, 3 do
		local x = i * s
		local y = (-3.4 + 0.09 * i * i) * s
		feature("Smile", onSphere(x, y, r, -0.25 * s), 0.9 * s, Color3.fromRGB(25, 25, 35))
	end

	feature("Highlight", onSphere(-4.2 * s, 5.2 * s, r, -0.9 * s), 2.6 * s, Color3.new(1, 1, 1), nil, 0.45)
	return blob
end

local function makeTree(parent: Instance, position: Vector3, scale: number)
	local tree = model("Tree", parent)
	local trunkHeight = 8 * scale
	part({
		Name = "Trunk",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(trunkHeight, 1.8 * scale, 1.8 * scale),
		CFrame = CFrame.new(position + Vector3.new(0, trunkHeight / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(130, 85, 55),
		Parent = tree,
	})
	local green = Color3.fromHSV(rng:NextNumber(0.25, 0.36), 0.6, rng:NextNumber(0.65, 0.85))
	local top = position + Vector3.new(0, trunkHeight + 1.5 * scale, 0)
	local leaves = {
		{ Vector3.zero, 8 },
		{ Vector3.new(2.5, -1.2, 1), 5.5 },
		{ Vector3.new(-2.2, -1, -1.5), 5.5 },
		{ Vector3.new(0, 2.8, 0), 5 },
	}
	for _, leaf in leaves do
		local d = leaf[2] * scale
		part({
			Name = "Leaves",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(d, d, d),
			Position = top + leaf[1] * scale,
			Color = green,
			CanCollide = false,
			Parent = tree,
		})
	end
	return tree
end

-- Fence between two world points: posts about every 8 studs plus two rails
local function fenceLine(parent: Instance, a: Vector3, b: Vector3, color: Color3)
	local length = (b - a).Magnitude
	local posts = math.max(1, math.floor(length / 8))
	for i = 0, posts do
		local p = a:Lerp(b, i / posts)
		part({
			Name = "FencePost",
			Size = Vector3.new(1, 4.4, 1),
			Position = p + Vector3.new(0, 2.2, 0),
			Color = Color3.new(1, 1, 1),
			Parent = parent,
		})
	end
	for _, height in { 1.8, 3.4 } do
		local mid = (a + b) / 2 + Vector3.new(0, height, 0)
		part({
			Name = "FenceRail",
			Size = Vector3.new(0.4, 0.6, length),
			CFrame = CFrame.lookAt(mid, b + Vector3.new(0, height, 0)),
			Color = color,
			Parent = parent,
		})
	end
end

---------------------------------------------------------------------------
-- Clean up
---------------------------------------------------------------------------

local oldMap = workspace:FindFirstChild("Map")
if oldMap then
	oldMap:Destroy()
	print(TAG, "Removed the old Map.")
end

-- The Baseplate template's own baseplate and spawn would clash with this map.
local templateBaseplate = workspace:FindFirstChild("Baseplate")
if templateBaseplate and templateBaseplate:IsA("BasePart") then
	templateBaseplate:Destroy()
	print(TAG, "Removed the template Baseplate.")
end
local templateSpawn = workspace:FindFirstChild("SpawnLocation")
if templateSpawn and templateSpawn:IsA("SpawnLocation") then
	templateSpawn:Destroy()
	print(TAG, "Removed the template SpawnLocation.")
end

local map = folder("Map", workspace)
local groundFolder = folder("Ground", map)
local plotsFolder = folder("Plots", map)
local centerFolder = folder("Center", map)
local decorFolder = folder("Decorations", map)

---------------------------------------------------------------------------
-- Ground, plaza and paths
---------------------------------------------------------------------------

part({
	Name = "Grass",
	Size = Vector3.new(GROUND_SIZE, 4, GROUND_SIZE),
	Position = Vector3.new(0, -2, 0),
	Color = Color3.fromRGB(120, 210, 100),
	Material = Enum.Material.Grass,
	Parent = groundFolder,
})

disc("Plaza", groundFolder, Vector3.new(0, 0.5, 0), PLAZA_RADIUS * 2, 1, Color3.fromRGB(235, 225, 205), Enum.Material.SmoothPlastic)
disc("PlazaRing", groundFolder, Vector3.new(0, 0.45, 0), PLAZA_RADIUS * 2 + 6, 0.9, Color3.fromRGB(255, 190, 90))

local pathStart = PLAZA_RADIUS - 2
local pathEnd = PLOT_RADIUS - PLOT_DEPTH / 2
for i = 1, PLOT_COUNT do
	local angle = math.rad((i - 1) * 360 / PLOT_COUNT)
	local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local mid = dir * ((pathStart + pathEnd) / 2) + Vector3.new(0, 0.2, 0)
	part({
		Name = "Path" .. i,
		Size = Vector3.new(12, 0.4, pathEnd - pathStart),
		CFrame = CFrame.lookAt(mid, Vector3.new(0, 0.2, 0)),
		Color = Color3.fromRGB(225, 200, 160),
		Parent = groundFolder,
	})
end

---------------------------------------------------------------------------
-- Plots
---------------------------------------------------------------------------

local slotsPerRow = SLOT_COLUMNS
local maxSlots = SLOT_COLUMNS * SLOT_ROWS

for plotId = 1, PLOT_COUNT do
	local angle = math.rad((plotId - 1) * 360 / PLOT_COUNT)
	local centre = Vector3.new(math.cos(angle), 0, math.sin(angle)) * PLOT_RADIUS
	-- The plot's front (-Z) faces the map centre.
	local plotCF = CFrame.lookAt(centre, Vector3.zero)
	local accent = PLOT_COLORS[(plotId - 1) % #PLOT_COLORS + 1]

	local plot = model("Plot" .. plotId, plotsFolder)
	plot:SetAttribute("PlotId", plotId)
	plot:SetAttribute("OwnerUserId", 0) -- 0 = nobody owns it yet (Phase 2)
	plot:SetAttribute("Capacity", STARTING_SLOTS)
	plot:SetAttribute("MaxCapacity", maxSlots)

	local base = part({
		Name = "Base",
		Size = Vector3.new(PLOT_WIDTH, 1, PLOT_DEPTH),
		CFrame = plotCF * CFrame.new(0, 0.5, 0),
		Color = Color3.fromRGB(250, 240, 220),
		Parent = plot,
	})
	plot.PrimaryPart = base

	-- Coloured trim around the edge
	local trim = folder("Trim", plot)
	local halfW, halfD = PLOT_WIDTH / 2, PLOT_DEPTH / 2
	local trimPieces = {
		{ Vector3.new(0, 1.1, -halfD + 0.75), Vector3.new(PLOT_WIDTH, 0.3, 1.5) },
		{ Vector3.new(0, 1.1, halfD - 0.75), Vector3.new(PLOT_WIDTH, 0.3, 1.5) },
		{ Vector3.new(-halfW + 0.75, 1.1, 0), Vector3.new(1.5, 0.3, PLOT_DEPTH) },
		{ Vector3.new(halfW - 0.75, 1.1, 0), Vector3.new(1.5, 0.3, PLOT_DEPTH) },
	}
	for _, piece in trimPieces do
		part({ Name = "Trim", Size = piece[2], CFrame = plotCF * CFrame.new(piece[1]), Color = accent, Parent = trim })
	end

	-- Fences on the sides and back, with an opening at the front
	local fences = folder("Fences", plot)
	local function w(x: number, z: number): Vector3
		return (plotCF * CFrame.new(x, 1, z)).Position
	end
	fenceLine(fences, w(-halfW, -halfD), w(-halfW, halfD), accent)
	fenceLine(fences, w(halfW, -halfD), w(halfW, halfD), accent)
	fenceLine(fences, w(-halfW, halfD), w(halfW, halfD), accent)
	fenceLine(fences, w(-halfW, -halfD), w(-30, -halfD), accent)
	fenceLine(fences, w(30, -halfD), w(halfW, -halfD), accent)

	-- 64 slots in an 8 x 8 grid. Rows nearest the front unlock first:
	-- slots 1-16 start unlocked, then 17-32, 33-48, 49-64 with each expansion.
	local slots = folder("Slots", plot)
	local gridWidth = (SLOT_COLUMNS - 1) * SLOT_SPACING
	local firstRowZ = -halfD + 18
	for index = 1, maxSlots do
		local row = math.floor((index - 1) / slotsPerRow) + 1
		local column = (index - 1) % slotsPerRow + 1
		local tier = math.floor((index - 1) / SLOTS_PER_TIER) + 1
		local unlocked = index <= STARTING_SLOTS
		local x = -gridWidth / 2 + (column - 1) * SLOT_SPACING
		local z = firstRowZ + (row - 1) * SLOT_SPACING

		local slot = part({
			Name = string.format("Slot_%02d", index),
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.4, SLOT_SIZE, SLOT_SIZE),
			CFrame = plotCF * CFrame.new(x, 1.2, z) * CFrame.Angles(0, 0, math.rad(90)),
			Color = if unlocked then accent:Lerp(Color3.new(1, 1, 1), 0.45) else Color3.fromRGB(170, 170, 175),
			Transparency = if unlocked then 0 else 0.55,
			Material = if unlocked then Enum.Material.SmoothPlastic else Enum.Material.Slate,
			Parent = slots,
		})
		slot:SetAttribute("SlotIndex", index)
		slot:SetAttribute("Tier", tier)
		slot:SetAttribute("Unlocked", unlocked)
		slot:SetAttribute("Occupied", false)
	end

	-- Owner sign at the front left, facing the centre
	local signModel = model("Sign", plot)
	for _, px in { -31, -15 } do
		part({
			Name = "SignPost",
			Size = Vector3.new(1, 9, 1),
			CFrame = plotCF * CFrame.new(px, 5.5, -halfD + 5),
			Color = Color3.fromRGB(130, 85, 55),
			Parent = signModel,
		})
	end
	local board = part({
		Name = "Board",
		Size = Vector3.new(20, 6, 1),
		CFrame = plotCF * CFrame.new(-23, 8, -halfD + 4.4),
		Color = accent,
		Parent = signModel,
	})
	local signGui = surfaceGui(board, 40)
	signGui.Name = "SignGui"
	local ownerLabel = textLabel({
		Name = "OwnerLabel",
		Text = "Unclaimed Plot",
		Size = UDim2.fromScale(0.94, 0.6),
		Position = UDim2.fromScale(0.03, 0.08),
		Parent = signGui,
	})
	addStroke(ownerLabel, 4)
	local plotLabel = textLabel({
		Name = "PlotLabel",
		Text = "PLOT " .. plotId,
		Size = UDim2.fromScale(0.94, 0.28),
		Position = UDim2.fromScale(0.03, 0.68),
		TextColor3 = Color3.fromRGB(255, 255, 230),
		Parent = signGui,
	})
	addStroke(plotLabel, 3)

	-- Buy Blob pad
	local buyPad = disc("BuyButton", plot, (plotCF * CFrame.new(8, 1.25, -halfD + 7)).Position, 9, 0.5, Color3.fromRGB(70, 230, 90), Enum.Material.Neon)
	buyPad:SetAttribute("Price", BLOB_PRICE)
	billboard(buyPad, "PriceGui", "BUY BLOB\n$" .. BLOB_PRICE, Color3.fromRGB(150, 255, 150), 5, 9)

	-- Expand Plot pad
	local expandPad = disc("ExpandButton", plot, (plotCF * CFrame.new(24, 1.25, -halfD + 7)).Position, 9, 0.5, Color3.fromRGB(80, 170, 255), Enum.Material.Neon)
	expandPad:SetAttribute("NextCapacity", STARTING_SLOTS + SLOTS_PER_TIER)
	billboard(expandPad, "ExpandGui", "EXPAND PLOT\n16 → 32", Color3.fromRGB(170, 220, 255), 5, 9)

	-- Where the owner is teleported to (used in Phase 2)
	local spawnPoint = part({
		Name = "PlotSpawn",
		Size = Vector3.new(4, 1, 4),
		CFrame = plotCF * CFrame.new(0, 3, -halfD + 7),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = plot,
	})
	spawnPoint:SetAttribute("PlotId", plotId)
end

---------------------------------------------------------------------------
-- Centre: spawn, shop, rebirth portal, leaderboard, giant blob
---------------------------------------------------------------------------

local function centrePoint(angleDeg: number, radius: number, y: number): CFrame
	local a = math.rad(angleDeg)
	local pos = Vector3.new(math.cos(a) * radius, y, math.sin(a) * radius)
	return CFrame.lookAt(pos, Vector3.new(0, y, 0))
end

-- Spawn (between two paths; paths run every 45 degrees)
local spawnCF = centrePoint(67.5, 32, 1.5)
local spawn = part({
	ClassName = "SpawnLocation",
	Name = "SpawnLocation",
	Size = Vector3.new(14, 1, 14),
	CFrame = spawnCF,
	Color = Color3.fromRGB(255, 255, 255),
	Parent = centerFolder,
}) :: SpawnLocation
spawn.Neutral = true
spawn.Duration = 0

-- Giant blob on a pedestal in the very middle, looking at the spawn
disc("GiantBlobPedestal", centerFolder, Vector3.new(0, 2, 0), 26, 3, Color3.fromRGB(255, 200, 90))
local giantPos = Vector3.new(0, 12.5, 0)
makeBlob("GiantBlob", centerFolder, CFrame.lookAt(giantPos, Vector3.new(spawnCF.Position.X, giantPos.Y, spawnCF.Position.Z)), 20, Color3.fromRGB(110, 220, 90))

-- Blob shop
do
	local shop = model("BlobShop", centerFolder)
	local cf = centrePoint(22.5, 44, 1)
	local function at(x: number, y: number, z: number): CFrame
		return cf * CFrame.new(x, y, z)
	end
	part({ Name = "Floor", Size = Vector3.new(24, 1, 16), CFrame = at(0, 0.5, 0), Color = Color3.fromRGB(240, 220, 190), Parent = shop })
	part({ Name = "BackWall", Size = Vector3.new(24, 12, 1), CFrame = at(0, 7, 7.5), Color = Color3.fromRGB(255, 160, 190), Parent = shop })
	local counter = part({ Name = "Counter", Size = Vector3.new(20, 4, 3), CFrame = at(0, 3, -4), Color = Color3.fromRGB(255, 255, 255), Parent = shop })
	for _, x in { -11, 11 } do
		for _, z in { -7, 7 } do
			part({ Name = "Post", Size = Vector3.new(1, 13, 1), CFrame = at(x, 7, z), Color = Color3.fromRGB(255, 255, 255), Parent = shop })
		end
	end
	-- Striped awning roof
	for i = 0, 7 do
		part({
			Name = "Awning",
			Size = Vector3.new(3.25, 1, 18),
			CFrame = at(-11.375 + i * 3.25, 13.5, 0),
			Color = if i % 2 == 0 then Color3.fromRGB(255, 90, 130) else Color3.fromRGB(255, 255, 255),
			Parent = shop,
		})
	end
	local signBoard = part({ Name = "SignBoard", Size = Vector3.new(18, 4, 0.6), CFrame = at(0, 16, -8.5), Color = Color3.fromRGB(255, 90, 130), Parent = shop })
	local shopGui = surfaceGui(signBoard, 40)
	addStroke(textLabel({ Name = "Title", Text = "🛒 BLOB SHOP", Parent = shopGui }), 4)
	-- Little display blobs on the counter
	local displayColors = { Color3.fromRGB(110, 220, 90), Color3.fromRGB(60, 150, 255), Color3.fromRGB(255, 225, 60) }
	for i, color in displayColors do
		local pos = (at(-6 + (i - 1) * 6, 6.6, -4)).Position
		makeBlob("DisplayBlob", shop, CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)), 3.2, color)
	end
	-- Invisible box for the shop prompt in a later phase
	part({
		Name = "ShopTrigger",
		Size = Vector3.new(20, 6, 6),
		CFrame = at(0, 3, -8),
		Transparency = 1,
		CanCollide = false,
		Parent = shop,
	})
	shop.PrimaryPart = counter
end

-- Rebirth portal
do
	local portal = model("RebirthPortal", centerFolder)
	local cf = centrePoint(157.5, 44, 1)
	disc("Platform", portal, cf.Position + Vector3.new(0, 0.5, 0), 26, 1, Color3.fromRGB(90, 60, 140))
	local ringRadius = 10
	local ringCentre = cf * CFrame.new(0, ringRadius + 3, 0)
	local pieces = 24
	for i = 1, pieces do
		local t = (i / pieces) * math.pi * 2
		part({
			Name = "Ring",
			Size = Vector3.new(3.2, 2.8, 2.4),
			CFrame = ringCentre * CFrame.new(math.cos(t) * ringRadius, math.sin(t) * ringRadius, 0) * CFrame.Angles(0, 0, t + math.pi / 2),
			Color = if i % 2 == 0 then Color3.fromRGB(170, 90, 255) else Color3.fromRGB(120, 60, 220),
			Material = Enum.Material.Neon,
			Parent = portal,
		})
	end
	local swirl = part({
		Name = "PortalCore",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, ringRadius * 2 - 1, ringRadius * 2 - 1),
		CFrame = ringCentre * CFrame.Angles(0, math.rad(90), 0),
		Color = Color3.fromRGB(200, 140, 255),
		Material = Enum.Material.Neon,
		Transparency = 0.35,
		CanCollide = false,
		Parent = portal,
	})
	local particles = Instance.new("ParticleEmitter")
	particles.Rate = 25
	particles.Lifetime = NumberRange.new(1.5, 2.5)
	particles.Speed = NumberRange.new(1, 3)
	particles.SpreadAngle = Vector2.new(180, 180)
	particles.LightEmission = 1
	particles.Color = ColorSequence.new(Color3.fromRGB(220, 170, 255), Color3.fromRGB(120, 60, 255))
	particles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0) })
	particles.Parent = swirl
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(180, 110, 255)
	light.Range = 24
	light.Brightness = 2
	light.Parent = swirl
	billboard(swirl, "TitleGui", "🔄 REBIRTH", Color3.fromRGB(230, 190, 255), ringRadius + 4, 12)
	portal.PrimaryPart = swirl
end

-- Global leaderboard
do
	local board = model("GlobalLeaderboard", centerFolder)
	local cf = centrePoint(247.5, 44, 1)
	for _, x in { -11, 11 } do
		part({ Name = "Post", Size = Vector3.new(1.5, 20, 1.5), CFrame = cf * CFrame.new(x, 10, 0.8), Color = Color3.fromRGB(80, 80, 100), Parent = board })
	end
	local screen = part({
		Name = "Screen",
		Size = Vector3.new(24, 16, 1),
		CFrame = cf * CFrame.new(0, 12, 0),
		Color = Color3.fromRGB(40, 45, 70),
		Parent = board,
	})
	board.PrimaryPart = screen
	local gui = surfaceGui(screen, 30)
	gui.Name = "LeaderboardGui"
	addStroke(textLabel({
		Name = "Title",
		Text = "🏆 TOP COLLECTORS",
		Size = UDim2.fromScale(0.94, 0.15),
		Position = UDim2.fromScale(0.03, 0.03),
		TextColor3 = Color3.fromRGB(255, 215, 80),
		Parent = gui,
	}), 3)
	local entries = Instance.new("Frame")
	entries.Name = "Entries"
	entries.BackgroundTransparency = 1
	entries.Size = UDim2.fromScale(0.9, 0.76)
	entries.Position = UDim2.fromScale(0.05, 0.21)
	entries.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0.01, 0)
	layout.Parent = entries
	for rank = 1, 10 do
		local row = textLabel({
			Name = "Rank" .. rank,
			Text = rank .. ".  ---",
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.fromScale(1, 0.09),
			LayoutOrder = rank,
			Parent = entries,
		})
		addStroke(row, 2)
	end
end

---------------------------------------------------------------------------
-- Decorations: trees and giant blobs
---------------------------------------------------------------------------

for i = 1, PLOT_COUNT do
	-- Clusters of trees in the gaps between plots
	local gapAngle = math.rad((i - 0.5) * 360 / PLOT_COUNT)
	for _, radius in { 120, 165, 205, 245 } do
		local jitter = Vector3.new(rng:NextNumber(-6, 6), 0, rng:NextNumber(-6, 6))
		local pos = Vector3.new(math.cos(gapAngle), 0, math.sin(gapAngle)) * radius + jitter
		makeTree(decorFolder, pos, rng:NextNumber(0.9, 1.4))
	end
	-- Outer ring of trees behind each plot
	local plotAngle = math.rad((i - 1) * 360 / PLOT_COUNT)
	for k = -2, 2 do
		local a = plotAngle + math.rad(k * 7)
		local pos = Vector3.new(math.cos(a), 0, math.sin(a)) * rng:NextNumber(262, 292)
		makeTree(decorFolder, pos, rng:NextNumber(1, 1.6))
	end
end

-- Giant decorative blobs between some plots
local giantColors = {
	Color3.fromRGB(60, 150, 255), -- Aqua
	Color3.fromRGB(255, 130, 40), -- Flame
	Color3.fromRGB(150, 60, 220), -- Toxic
}
for i, color in giantColors do
	local a = math.rad((2 * i - 1.5) * 360 / PLOT_COUNT)
	local size = 12
	local pos = Vector3.new(math.cos(a), 0, math.sin(a)) * 142 + Vector3.new(0, size / 2 - 0.5, 0)
	makeBlob("GiantDecorBlob", decorFolder, CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)), size, color)
end

---------------------------------------------------------------------------
-- Bright, sunny lighting
---------------------------------------------------------------------------

Lighting.ClockTime = 14
Lighting.Brightness = 3
Lighting.Ambient = Color3.fromRGB(110, 110, 120)
Lighting.OutdoorAmbient = Color3.fromRGB(150, 150, 160)
Lighting.GlobalShadows = true
if not Lighting:FindFirstChildOfClass("Atmosphere") then
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.25
	atmosphere.Haze = 0.5
	atmosphere.Color = Color3.fromRGB(200, 225, 255)
	atmosphere.Decay = Color3.fromRGB(150, 200, 255)
	atmosphere.Parent = Lighting
end

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end

local partCount = 0
for _, d in map:GetDescendants() do
	if d:IsA("BasePart") then
		partCount += 1
	end
end
print(TAG, string.format("Done! Built %d plots with %d slots each (%d unlocked), %d parts total.", PLOT_COUNT, maxSlots, STARTING_SLOTS, partCount))
