-- WorldBuilder (ModuleScript)
-- Location: ServerStorage > WorldTools > WorldBuilder
-- Edit-mode tool that turns the old map into Blob Island. Run from the
-- command bar, in this order:
--
--   local B = require(game.ServerStorage.WorldTools.WorldBuilder)
--   B.RemoveOldMap()      -- old biome islands, the square main island part, stray trees
--   require(game.ServerStorage.WorldTools.WorldGenerator).Generate()
--   B.BuildEntrances()    -- one entrance per biome where its path enters it
--   B.SnapDecorations()   -- sits the sanctuary trees on the terrain
--
-- Nothing here runs during play.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))
local BiomeConfig = require(Shared:WaitForChild("BiomeConfig"))
local NumberFormat = require(Shared:WaitForChild("Modules"):WaitForChild("NumberFormat"))
local WorldGenerator = require(script.Parent:WaitForChild("WorldGenerator"))

local WorldBuilder = {}

local TAG = "[WorldBuilder]"
local KEEP_TREES_WITHIN = 255 -- old main-island trees further out than this are removed

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		if key ~= "Parent" then
			(p :: any)[key] = value
		end
	end
	p.Parent = props.Parent
	return p
end

-- Removes the Phase 5 islands and the flat 640-stud main island part.
function WorldBuilder.RemoveOldMap()
	local map = workspace:WaitForChild("Map")
	local removed = 0
	local biomes = map:FindFirstChild("Biomes")
	if biomes then
		biomes:Destroy()
		removed += 1
	end
	local ground = map:FindFirstChild("Ground")
	local grass = ground and ground:FindFirstChild("Grass")
	if grass then
		grass:Destroy()
		removed += 1
	end
	local decorations = map:FindFirstChild("Decorations")
	if decorations then
		for _, item in decorations:GetChildren() do
			local pos = if item:IsA("Model") then item:GetPivot().Position elseif item:IsA("BasePart") then item.Position else nil
			if pos and Vector2.new(pos.X, pos.Z).Magnitude > KEEP_TREES_WITHIN then
				item:Destroy()
				removed += 1
			end
		end
	end
	print(TAG, "Removed", removed, "old map pieces.")
	return removed
end

-- Builds a stone archway with a glowing seal across each biome's path,
-- where the path crosses into the biome. Gate, LockGui and the LockedText
-- attribute are what BiomeService and BiomeController look for.
function WorldBuilder.BuildEntrances()
	local map = workspace:WaitForChild("Map")
	local old = map:FindFirstChild("Biomes")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Biomes"
	local width = WorldConfig.PathHalfWidth * 2 + 18
	local built = 0
	for _, biome in BiomeConfig.List do
		local entrance = if biome.Id ~= BiomeConfig.Start then WorldConfig.GetEntrance(biome.Id) else nil
		if entrance then
			local model = Instance.new("Model")
			model.Name = biome.Id
			model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- clients always have it, so gates open correctly
			local pos2 = entrance.Position
			local y = WorldGenerator.HeightAt(pos2.X, pos2.Y)
			local base = CFrame.lookAt(Vector3.new(pos2.X, y, pos2.Y), Vector3.new(pos2.X + entrance.Direction.X, y, pos2.Y + entrance.Direction.Y))
			local stone = biome.Accent:Lerp(Color3.fromRGB(90, 90, 100), 0.55)
			for _, side in { -1, 1 } do
				part({ Name = "Pillar", Size = Vector3.new(5, 30, 5), CFrame = base * CFrame.new(side * (width / 2 + 2.5), 13, 0), Color = stone, Material = Enum.Material.Slate, Parent = model })
				part({ Name = "PillarCap", Shape = Enum.PartType.Ball, Size = Vector3.one * 7, CFrame = base * CFrame.new(side * (width / 2 + 2.5), 29, 0), Color = biome.Accent, Material = Enum.Material.Neon, Parent = model })
			end
			part({ Name = "Arch", Size = Vector3.new(width + 12, 4, 6), CFrame = base * CFrame.new(0, 27, 0), Color = stone, Material = Enum.Material.Slate, Parent = model })
			local gate = part({
				Name = "Gate",
				Size = Vector3.new(width, 25, 1.5),
				CFrame = base * CFrame.new(0, 12.5, 0),
				Color = biome.Accent,
				Material = Enum.Material.ForceField,
				Transparency = 0.35,
				CanCollide = true,
				Parent = model,
			})
			gate:SetAttribute("LockedText", string.format("🔒 %s %s  %s", biome.Icon, biome.Name, NumberFormat.Money(biome.Cost)))
			local gui = Instance.new("BillboardGui")
			gui.Name = "LockGui"
			gui.Size = UDim2.fromOffset(300, 46)
			gui.StudsOffset = Vector3.new(0, 18, 0)
			gui.MaxDistance = 220
			gui.AlwaysOnTop = false
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Size = UDim2.fromScale(1, 1)
			label.Font = Enum.Font.FredokaOne
			label.TextScaled = true
			label.TextColor3 = Color3.fromRGB(255, 230, 120)
			label.TextStrokeTransparency = 0.2
			label.Text = gate:GetAttribute("LockedText")
			label.Parent = gui
			gui.Parent = gate
			model.PrimaryPart = gate
			model.Parent = folder
			built += 1
		end
	end
	folder.Parent = map
	-- Steep ridges between biomes can't be walked up, so paths are the way in
	StarterPlayer.CharacterMaxSlopeAngle = 50
	print(TAG, "Built", built, "biome entrances.")
	return built
end

-- Moves every sanctuary tree so it sits on the terrain
function WorldBuilder.SnapDecorations()
	local map = workspace:WaitForChild("Map")
	local decorations = map:FindFirstChild("Decorations")
	if not decorations then
		return 0
	end
	local moved = 0
	for _, item in decorations:GetChildren() do
		if item:IsA("Model") then
			local cf, size = item:GetBoundingBox()
			local ground = WorldGenerator.HeightAt(cf.X, cf.Z)
			local bottom = cf.Y - size.Y / 2
			if math.abs(bottom - ground) > 0.5 then
				item:PivotTo(item:GetPivot() + Vector3.new(0, ground - bottom, 0))
				moved += 1
			end
		end
	end
	print(TAG, "Snapped", moved, "decorations.")
	return moved
end

return WorldBuilder
