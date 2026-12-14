-- BlobModelGenerator (ModuleScript)
-- Location: ReplicatedStorage > Shared > Modules > BlobModelGenerator
-- Builds a cute blob model for any level and mutation, using only Roblox parts.
-- The model is built at the origin: move it with model:PivotTo(cframe).
-- Only the Body part is anchored; every other part is welded to it, so moving
-- the Body (or calling PivotTo) moves the whole blob.

local Shared = script.Parent.Parent
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))

local BlobModelGenerator = {}

local FACE_DARK = Color3.fromRGB(25, 25, 35)
local WHITE = Color3.new(1, 1, 1)

-- Width of a blob at this level (higher levels are a little bigger).
function BlobModelGenerator.GetDiameter(level: number): number
	return 4 + (level - 1) * 0.17
end

-- Distance from the blob's centre down to the ground it sits on.
function BlobModelGenerator.GetHalfHeight(level: number): number
	return BlobModelGenerator.GetDiameter(level) * 0.85 / 2
end

local function newPart(name: string, size: Vector3, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanTouch = false
	return p
end

-- A squashed sphere (ellipsoid) the exact size of the part
local function makeRound(p: BasePart)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
end

function BlobModelGenerator.Build(level: number, mutation: string?): Model
	local data = BlobConfig.Get(level)
	assert(data, "BlobModelGenerator: invalid level " .. tostring(level))
	mutation = if MutationConfig.IsValid(mutation) then mutation else MutationConfig.Default

	local d = BlobModelGenerator.GetDiameter(level)
	local a, b = d / 2, d * 0.85 / 2 -- horizontal and vertical radius
	local s = d / 20 -- face features are designed for a blob 20 studs wide

	local model = Instance.new("Model")
	model.Name = "Blob_Lv" .. level
	model:SetAttribute("Level", level)
	model:SetAttribute("Mutation", mutation)

	-- Body colour and material, adjusted by mutation
	local bodyColor, bodyMaterial = data.Color, data.Material
	if mutation == "Golden" then
		bodyColor, bodyMaterial = bodyColor:Lerp(Color3.fromRGB(255, 200, 40), 0.65), Enum.Material.Foil
	elseif mutation == "Glitched" then
		bodyColor, bodyMaterial = bodyColor:Lerp(Color3.fromRGB(0, 255, 140), 0.4), Enum.Material.Neon
	elseif mutation == "Corrupted" then
		bodyColor = bodyColor:Lerp(Color3.fromRGB(90, 0, 20), 0.6)
	end

	local body = newPart("Body", Vector3.new(d, b * 2, d), bodyColor, bodyMaterial)
	body.Anchored = true
	body.CanQuery = true -- so players can click or tap blobs in later phases
	makeRound(body)
	body.Parent = model
	model.PrimaryPart = body

	-- Adds a part welded to the body. localCF is relative to the blob's centre.
	local function add(name: string, size: Vector3, localCF: CFrame, color: Color3, material: Enum.Material?, transparency: number?, round: boolean?): Part
		local p = newPart(name, size, color, material)
		p.Anchored = false
		p.Massless = true
		p.CanQuery = false
		p.CastShadow = false
		p.Transparency = transparency or 0
		if round then
			p.Shape = Enum.PartType.Ball
			p.Size = size
		end
		p.CFrame = localCF
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = body
		weld.Part1 = p
		weld.Parent = p
		p.Parent = model
		return p
	end

	local function ball(name: string, diameter: number, pos: Vector3, color: Color3, material: Enum.Material?, transparency: number?): Part
		return add(name, Vector3.new(diameter, diameter, diameter), CFrame.new(pos), color, material, transparency, true)
	end

	-- Point on the front (-Z) of the body, pushed out by lift
	local function onFront(x: number, y: number, lift: number): Vector3
		local t = math.max(1 - (x * x) / (a * a) - (y * y) / (b * b), 0)
		return Vector3.new(x, y, -(a * math.sqrt(t) + lift))
	end

	-- Face
	for _, side in { -1, 1 } do
		local ex, ey = 3.4 * s * side, 1.6 * s
		ball("EyeWhite", 4.4 * s, onFront(ex, ey, -1.4 * s), WHITE)
		ball("Pupil", 2.6 * s, onFront(ex, ey - 0.2 * s, -0.3 * s), FACE_DARK)
		ball("Shine", 0.9 * s, onFront(ex + 0.6 * s, ey + 0.5 * s, 0.35 * s), WHITE, Enum.Material.Neon)
		ball("Cheek", 2.4 * s, onFront(5.4 * s * side, -1.6 * s, -0.7 * s), Color3.fromRGB(255, 130, 160), nil, 0.25)
	end
	for i = -3, 3 do
		ball("Smile", 0.9 * s, onFront(i * s, (-3.2 + 0.09 * i * i) * s, -0.25 * s), FACE_DARK)
	end
	ball("Highlight", 2.6 * s, onFront(-4.2 * s, 4.4 * s, -0.9 * s), WHITE, nil, 0.45)

	-- Accessory helpers. "top" is the height of the top of the head.
	local top = b
	local accessoryHeight = 0

	local function ringOfBalls(name: string, count: number, radius: number, height: number, size: number, color: Color3, tilt: number?)
		local tiltCF = CFrame.Angles(math.rad(tilt or 0), 0, 0)
		for i = 1, count do
			local angle = (i / count) * math.pi * 2
			local pos = (tiltCF * CFrame.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)).Position
			ball(name, size, pos + Vector3.new(0, height, 0), color, Enum.Material.Neon)
		end
	end

	local function crown(color: Color3, gem: Color3)
		local radius = d * 0.2
		for i = 1, 6 do
			local angle = (i / 6) * math.pi * 2
			local x, z = math.cos(angle) * radius, math.sin(angle) * radius
			add("Crown", Vector3.new(d * 0.14, d * 0.2, d * 0.08), CFrame.new(x, top + d * 0.06, z) * CFrame.Angles(0, -angle + math.pi / 2, 0), color, Enum.Material.Foil)
			ball("CrownTip", d * 0.07, Vector3.new(x, top + d * 0.18, z), color, Enum.Material.Foil)
		end
		ball("CrownGem", d * 0.1, Vector3.new(0, top + d * 0.08, -radius), gem, Enum.Material.Neon)
		accessoryHeight = math.max(accessoryHeight, d * 0.22)
	end

	local function halo(color: Color3)
		ringOfBalls("Halo", 14, d * 0.28, top + d * 0.32, d * 0.07, color)
		accessoryHeight = math.max(accessoryHeight, d * 0.36)
	end

	if level == 2 then -- Aqua: a little water droplet curl
		ball("Droplet", d * 0.18, Vector3.new(0, top, 0), Color3.fromRGB(150, 210, 255), Enum.Material.Glass, 0.2)
		ball("Droplet", d * 0.11, Vector3.new(0.02 * d, top + d * 0.12, 0), Color3.fromRGB(150, 210, 255), Enum.Material.Glass, 0.2)
		accessoryHeight = d * 0.18
	elseif level == 3 then -- Lemon: a leaf
		add("Leaf", Vector3.new(d * 0.32, d * 0.05, d * 0.16), CFrame.new(d * 0.1, top + d * 0.02, 0) * CFrame.Angles(0, 0, math.rad(25)), Color3.fromRGB(90, 190, 70))
		accessoryHeight = d * 0.12
	elseif level == 4 then -- Flame: flickering tuft
		ball("Flame", d * 0.3, Vector3.new(0, top + d * 0.02, 0), Color3.fromRGB(255, 120, 30), Enum.Material.Neon)
		ball("Flame", d * 0.2, Vector3.new(0, top + d * 0.18, 0), Color3.fromRGB(255, 180, 40), Enum.Material.Neon)
		ball("Flame", d * 0.1, Vector3.new(0, top + d * 0.3, 0), Color3.fromRGB(255, 240, 120), Enum.Material.Neon)
		accessoryHeight = d * 0.35
	elseif level == 5 then -- Toxic: bubbling top
		ball("Bubble", d * 0.16, Vector3.new(-d * 0.12, top - d * 0.02, 0), data.SecondaryColor, Enum.Material.Neon, 0.1)
		ball("Bubble", d * 0.11, Vector3.new(d * 0.1, top + d * 0.02, d * 0.05), data.SecondaryColor, Enum.Material.Neon, 0.1)
		ball("Bubble", d * 0.07, Vector3.new(0, top + d * 0.14, -d * 0.04), data.SecondaryColor, Enum.Material.Neon, 0.1)
		accessoryHeight = d * 0.18
	elseif level == 6 then -- Frost: ice spikes
		for i = 1, 5 do
			local angle = (i / 5) * math.pi * 2
			add("IceSpike", Vector3.new(d * 0.09, d * 0.28, d * 0.09), CFrame.new(math.cos(angle) * d * 0.14, top + d * 0.04, math.sin(angle) * d * 0.14) * CFrame.Angles(math.sin(angle) * 0.4, 0, -math.cos(angle) * 0.4), WHITE, Enum.Material.Ice)
		end
		accessoryHeight = d * 0.2
	elseif level == 7 then -- Chocolate: cream and a cherry
		add("Cream", Vector3.new(d * 0.08, d * 0.5, d * 0.5), CFrame.new(0, top - d * 0.03, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 245, 230)).Shape = Enum.PartType.Cylinder
		ball("Cherry", d * 0.16, Vector3.new(0, top + d * 0.08, 0), Color3.fromRGB(220, 30, 50))
		add("Stem", Vector3.new(d * 0.03, d * 0.14, d * 0.03), CFrame.new(d * 0.03, top + d * 0.2, 0) * CFrame.Angles(0, 0, math.rad(-20)), Color3.fromRGB(90, 140, 50))
		accessoryHeight = d * 0.26
	elseif level == 8 then -- Rainbow: colours cycle on the client
		model:SetAttribute("Rainbow", true)
		ball("Cloud", d * 0.18, Vector3.new(-d * 0.08, top + d * 0.02, 0), WHITE)
		ball("Cloud", d * 0.22, Vector3.new(d * 0.06, top + d * 0.04, 0), WHITE)
		accessoryHeight = d * 0.18
	elseif level == 9 then -- Royal: golden crown
		crown(Color3.fromRGB(255, 200, 50), data.SecondaryColor)
	elseif level == 10 then -- Diamond: floating gem
		add("Gem", Vector3.new(d * 0.2, d * 0.2, d * 0.2), CFrame.new(0, top + d * 0.2, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)), Color3.fromRGB(150, 250, 255), Enum.Material.Glass, 0.1)
		accessoryHeight = d * 0.34
	elseif level == 11 then -- Galaxy: orbiting stars
		ringOfBalls("Star", 5, a * 1.25, 0, d * 0.06, WHITE, 20)
	elseif level == 12 then -- Celestial: golden halo
		halo(Color3.fromRGB(255, 215, 90))
	elseif level == 13 then -- Void: purple halo of darkness
		ringOfBalls("VoidRing", 10, a * 1.35, b * 0.1, d * 0.07, data.SecondaryColor, 10)
	elseif level == 14 then -- Cosmic: planet ring
		ringOfBalls("PlanetRing", 22, a * 1.35, 0, d * 0.07, data.SecondaryColor, 18)
	elseif level == 15 then -- God: crown and halo
		crown(Color3.fromRGB(255, 230, 120), WHITE)
		halo(Color3.fromRGB(255, 250, 200))
	end

	-- Glow: a glowing ring under the blob and a soft light
	if data.Glow then
		local ring = add("GlowRing", Vector3.new(0.1, d * 1.25, d * 1.25), CFrame.new(0, -b + 0.06, 0) * CFrame.Angles(0, 0, math.rad(90)), data.SecondaryColor, Enum.Material.Neon, 0.35)
		ring.Shape = Enum.PartType.Cylinder
		local light = Instance.new("PointLight")
		light.Color = data.SecondaryColor
		light.Range = 8 + level * 0.4
		light.Brightness = 0.8
		light.Parent = body
	end

	local function sparkles(name: string, color: Color3, rate: number, size: number)
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = name
		emitter.Color = ColorSequence.new(color)
		emitter.Rate = rate
		emitter.Lifetime = NumberRange.new(1, 1.6)
		emitter.Speed = NumberRange.new(0.5, 1.5)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.LightEmission = 0.6
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
		emitter.Parent = body
	end

	if data.Particles then
		sparkles("Sparkles", data.SecondaryColor, 2 + level * 0.3, 0.25)
	end
	if mutation == "Shiny" then
		sparkles("ShinySparkles", WHITE, 8, 0.35)
	elseif mutation == "Golden" then
		sparkles("GoldenSparkles", Color3.fromRGB(255, 220, 80), 8, 0.35)
	elseif mutation == "Glitched" then
		model:SetAttribute("Glitch", true)
		sparkles("GlitchBits", Color3.fromRGB(0, 255, 140), 10, 0.3)
	elseif mutation == "Corrupted" then
		sparkles("CorruptSmoke", Color3.fromRGB(200, 20, 60), 12, 0.6)
	end

	-- Name tag
	local tag = Instance.new("BillboardGui")
	tag.Name = "InfoGui"
	tag.Size = UDim2.fromScale(7, 1.8)
	tag.StudsOffsetWorldSpace = Vector3.new(0, b + accessoryHeight + 1.4, 0)
	tag.MaxDistance = 60
	tag.LightInfluence = 0
	tag.Adornee = body
	tag.Parent = body

	local rarityColor = BlobConfig.RarityColors[data.Rarity] or WHITE
	local function tagLine(name: string, text: string, color: Color3, y: number, h: number)
		local label = Instance.new("TextLabel")
		label.Name = name
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, h)
		label.Position = UDim2.fromScale(0, y)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.Text = text
		label.TextColor3 = color
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Color = FACE_DARK
		stroke.Parent = label
		label.Parent = tag
	end

	if mutation ~= MutationConfig.Default then
		local mutationData = MutationConfig.Get(mutation :: string)
		tagLine("MutationLabel", "✨ " .. mutation, mutationData and mutationData.Color or WHITE, 0, 0.4)
		tagLine("NameLabel", "Lv." .. level .. " " .. data.Name, rarityColor, 0.42, 0.58)
	else
		tagLine("NameLabel", "Lv." .. level .. " " .. data.Name, rarityColor, 0.3, 0.7)
	end

	return model
end

return BlobModelGenerator
