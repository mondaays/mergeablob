-- BarrierBuilder (ModuleScript)
-- Location: ServerStorage > WorldTools > BarrierBuilder
-- Edit-mode tool for island step 4. Puts a natural barrier in each biome
-- entrance, in front of the (now nearly invisible) Gate part:
--   Fruit Paradise   bramble hedge with berries
--   Wild Jungle      curtain of hanging vines
--   Coral Coast      coral reef wall
--   Ember Valley     cracked lava-rock wall
--   Frozen Highlands ice wall with icicles
--   Candy Kingdom    wall of giant gumdrops
--   Cosmic Peaks     shimmering star veil
--
--   require(game.ServerStorage.WorldTools.BarrierBuilder).Build()
--
-- Each barrier is Workspace > Map > Biomes > <Id> > Barrier. Its parts have
-- no collision (the Gate part blocks the way); BiomeController hides the
-- barrier for players who have unlocked the biome, with an opening animation.
-- Run WorldBuilder.BuildEntrances() first: it rebuilds the entrances.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BiomeConfig = require(Shared:WaitForChild("BiomeConfig"))
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))

local BarrierBuilder = {}

local TAG = "[BarrierBuilder]"
local WHITE = Color3.new(1, 1, 1)

local rng = Random.new(WorldConfig.Seed + 23)

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?, transparency: number?): BasePart
	local p = Instance.new("Part")
	p.Name = name
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p:SetAttribute("BaseTransparency", p.Transparency)
	p.Parent = parent
	return p
end

local function ball(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, transparency: number?): BasePart
	return part(parent, name, size, cf, color, material or Enum.Material.SmoothPlastic, Enum.PartType.Ball, transparency)
end

-- base: the gate's centre at path height, X across the path, Z along it
local builders: { [string]: (Model, CFrame, number) -> () } = {}

builders.Fruit = function(m, base, width)
	local n = 8
	for row = 0, 2 do
		for i = 0, n - row - 1 do
			local x = -width / 2 + (i + 0.5 + row * 0.5) * width / n
			local size = rng:NextNumber(8, 10.5)
			ball(m, "Hedge", Vector3.new(size, size * 0.9, 7), base * CFrame.new(x, 4 + row * 6.5, rng:NextNumber(-0.6, 0.6)), Color3.fromRGB(70, 160, 60):Lerp(Color3.fromRGB(110, 190, 70), rng:NextNumber()), Enum.Material.Grass)
		end
	end
	for _ = 1, 22 do
		local colour = if rng:NextNumber() < 0.5 then Color3.fromRGB(230, 40, 70) else Color3.fromRGB(120, 60, 200)
		ball(m, "Berry", Vector3.one * 1.3, base * CFrame.new(rng:NextNumber(-width / 2 + 3, width / 2 - 3), rng:NextNumber(2, 16), -3.6), colour)
	end
end

builders.Jungle = function(m, base, width)
	local strips = 18
	for i = 0, strips - 1 do
		local x = -width / 2 + (i + 0.5) * width / strips
		local len = rng:NextNumber(16, 24)
		part(m, "Vine", Vector3.new(0.7, len, 0.7), base * CFrame.new(x, 25 - len / 2, rng:NextNumber(-1, 1)), Color3.fromRGB(50, 140, 50):Lerp(Color3.fromRGB(90, 170, 60), rng:NextNumber()), Enum.Material.Grass)
		if i % 2 == 0 then
			part(m, "Leaf", Vector3.new(2.2, 0.3, 1.4), base * CFrame.new(x, 25 - len * rng:NextNumber(0.3, 0.9), -0.8) * CFrame.Angles(math.rad(70), 0, rng:NextNumber(-0.6, 0.6)), Color3.fromRGB(80, 180, 70), Enum.Material.Grass)
		end
	end
	for i = 0, 6 do
		local x = -width / 2 + (i + 0.5) * width / 7
		ball(m, "Canopy", Vector3.new(8, 5, 6), base * CFrame.new(x, 24, 0), Color3.fromRGB(50, 140, 60), Enum.Material.Grass)
	end
	for i = 0, 4 do
		local x = -width / 2 + (i + 0.5) * width / 5
		ball(m, "Bush", Vector3.new(8, 6, 7), base * CFrame.new(x, 2, 0), Color3.fromRGB(60, 150, 60), Enum.Material.Grass)
	end
end

builders.Coral = function(m, base, width)
	for i = 0, 6 do
		local x = -width / 2 + (i + 0.5) * width / 7
		local h = rng:NextNumber(9, 13)
		ball(m, "Rock", Vector3.new(8, h, 7), base * CFrame.new(x, h / 2 - 1, 0), Color3.fromRGB(222, 168, 118):Lerp(Color3.fromRGB(200, 150, 110), rng:NextNumber()), Enum.Material.Sandstone)
		ball(m, "Rock", Vector3.new(6, h * 0.8, 6), base * CFrame.new(x + 2, h + 2, 0.5), Color3.fromRGB(210, 160, 115), Enum.Material.Sandstone)
	end
	local colours = { Color3.fromRGB(255, 110, 130), Color3.fromRGB(255, 160, 80), Color3.fromRGB(190, 110, 255), Color3.fromRGB(90, 220, 220) }
	for _ = 1, 16 do
		local x = rng:NextNumber(-width / 2 + 2, width / 2 - 2)
		local colour = colours[rng:NextInteger(1, #colours)]
		local h = rng:NextNumber(4, 8)
		local cf = base * CFrame.new(x, rng:NextNumber(14, 18), rng:NextNumber(-1, 1)) * CFrame.Angles(0, 0, rng:NextNumber(-0.5, 0.5))
		part(m, "Coral", Vector3.new(1.1, h, 1.1), cf * CFrame.new(0, h / 2, 0), colour, Enum.Material.SmoothPlastic)
		ball(m, "CoralTip", Vector3.one * 1.7, cf * CFrame.new(0, h, 0), colour:Lerp(WHITE, 0.3))
	end
end

builders.Volcanic = function(m, base, width)
	local n = 6
	for row = 0, 2 do
		for i = 0, n - 1 do
			local x = -width / 2 + (i + 0.5 + (row % 2) * 0.3) * width / n
			local cf = base * CFrame.new(x, 3.5 + row * 7, rng:NextNumber(-0.6, 0.6)) * CFrame.Angles(rng:NextNumber(-0.2, 0.2), rng:NextNumber(-0.3, 0.3), rng:NextNumber(-0.3, 0.3))
			part(m, "Rock", Vector3.new(width / n + 1.5, 7.5, 5), cf, Color3.fromRGB(60, 50, 52):Lerp(Color3.fromRGB(80, 64, 60), rng:NextNumber()), Enum.Material.Basalt)
		end
	end
	for _ = 1, 9 do
		local cf = base * CFrame.new(rng:NextNumber(-width / 2 + 3, width / 2 - 3), rng:NextNumber(2, 20), -2.7) * CFrame.Angles(0, 0, rng:NextNumber(-1.2, 1.2))
		part(m, "Crack", Vector3.new(rng:NextNumber(3, 7), 0.5, 0.4), cf, Color3.fromRGB(255, 110, 30), Enum.Material.Neon)
	end
end

builders.Frozen = function(m, base, width)
	local n = 7
	for i = 0, n - 1 do
		local x = -width / 2 + (i + 0.5) * width / n
		local h = rng:NextNumber(17, 25)
		part(m, "Ice", Vector3.new(width / n + 1, h, 4.5), base * CFrame.new(x, h / 2 - 1, rng:NextNumber(-0.5, 0.5)) * CFrame.Angles(0, 0, rng:NextNumber(-0.08, 0.08)), Color3.fromRGB(170, 230, 255), Enum.Material.Glass, nil, 0.25)
	end
	for _ = 1, 12 do
		local h = rng:NextNumber(2, 5)
		part(m, "Icicle", Vector3.new(0.7, h, 0.7), base * CFrame.new(rng:NextNumber(-width / 2, width / 2), 25 - h / 2, -1), Color3.fromRGB(210, 245, 255), Enum.Material.Glass, nil, 0.2)
	end
	for i = 0, 3 do
		ball(m, "Snow", Vector3.new(11, 4, 6), base * CFrame.new(-width / 2 + (i + 0.5) * width / 4, 0.5, -1), WHITE, Enum.Material.Snow)
	end
end

builders.Candy = function(m, base, width)
	local colours = { Color3.fromRGB(255, 110, 170), Color3.fromRGB(120, 210, 255), Color3.fromRGB(255, 220, 90), Color3.fromRGB(160, 120, 255), Color3.fromRGB(120, 230, 150) }
	for row = 0, 2 do
		local n = 6 - row
		for i = 0, n - 1 do
			local x = -width / 2 + (i + 0.5 + row * 0.5) * width / 6
			ball(m, "Gumdrop", Vector3.new(7.5, 8.5, 6), base * CFrame.new(x, 3.5 + row * 7, 0), colours[(i + row) % #colours + 1], Enum.Material.Glass, 0.1)
		end
	end
	for _, side in { -1, 1 } do
		for k = 0, 9 do
			local colour = if k % 2 == 0 then Color3.fromRGB(230, 40, 50) else WHITE
			part(m, "Cane", Vector3.new(2, 2.2, 2), base * CFrame.new(side * (width / 2 - 1.5), 1 + k * 2.2, -1.5), colour, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		end
	end
end

builders.Cosmic = function(m, base, width)
	part(m, "Veil", Vector3.new(width, 24, 0.4), base * CFrame.new(0, 12, 0), Color3.fromRGB(170, 120, 255), Enum.Material.Neon, nil, 0.55)
	part(m, "Veil", Vector3.new(width - 4, 20, 0.4), base * CFrame.new(0, 11, -0.8), Color3.fromRGB(120, 160, 255), Enum.Material.Neon, nil, 0.7)
	for _ = 1, 14 do
		local star = ball(m, "Star", Vector3.one * rng:NextNumber(0.8, 1.8), base * CFrame.new(rng:NextNumber(-width / 2 + 2, width / 2 - 2), rng:NextNumber(2, 22), -1.4), Color3.fromRGB(255, 240, 170), Enum.Material.Neon)
		star.Name = "Star"
	end
end

function BarrierBuilder.Build()
	local biomes = workspace:WaitForChild("Map"):WaitForChild("Biomes")
	local built = 0
	for _, biome in BiomeConfig.List do
		local model = biomes:FindFirstChild(biome.Id)
		local gate = model and model:FindFirstChild("Gate")
		local build = builders[biome.Id]
		if gate and gate:IsA("BasePart") and build then
			local old = model:FindFirstChild("Barrier")
			if old then
				old:Destroy()
			end
			local barrier = Instance.new("Model")
			barrier.Name = "Barrier"
			local base = gate.CFrame * CFrame.new(0, -gate.Size.Y / 2, 0)
			build(barrier, base, gate.Size.X)
			barrier.Parent = model
			-- the gate itself becomes a faint shimmer; the barrier is the look
			gate.Transparency = 0.85
			built += 1
		end
	end
	print(TAG, "Built", built, "biome barriers.")
	return built
end

return BarrierBuilder
