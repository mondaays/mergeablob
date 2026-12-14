-- BlobModelGenerator (ModuleScript)
-- Location: ReplicatedStorage > Shared > Modules > BlobModelGenerator
-- PLACEHOLDER models for every species: a rounded body in the species'
-- main colour, a cap in its second colour (for hybrids, the other parent's
-- colour), a cute face, a name tag and mutation effects. Real per-species
-- designs (ears, tails, toppings...) replace the cap later.
--
-- Build(speciesId, mutation) returns a Model at the origin; move it with
-- model:PivotTo(cframe). Only the Body is anchored; everything else is welded.

local Shared = script.Parent.Parent
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))
local RecipeBook = require(script.Parent:WaitForChild("RecipeBook"))

local BlobModelGenerator = {}

local FACE_DARK = Color3.fromRGB(25, 25, 35)
local WHITE = Color3.new(1, 1, 1)

-- Width of a blob: rarer species are a little bigger
function BlobModelGenerator.GetDiameter(speciesId: string): number
	local species = RecipeBook.GetSpecies(speciesId)
	local rarityIndex = if species then BlobConfig.GetRarityIndex(species.Rarity) else 1
	return 4 + (rarityIndex - 1) * 0.35
end

-- Distance from the blob's centre down to the ground it sits on
function BlobModelGenerator.GetHalfHeight(speciesId: string): number
	return BlobModelGenerator.GetDiameter(speciesId) * 0.85 / 2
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

local function makeRound(p: BasePart)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
end

function BlobModelGenerator.Build(speciesId: string, mutation: string?): Model
	local species = RecipeBook.GetSpecies(speciesId)
	assert(species, "BlobModelGenerator: unknown species " .. tostring(speciesId))
	mutation = if MutationConfig.IsValid(mutation) then mutation else MutationConfig.Default

	local d = BlobModelGenerator.GetDiameter(speciesId)
	local a, b = d / 2, d * 0.85 / 2 -- horizontal and vertical radius
	local s = d / 20 -- face features are designed for a blob 20 studs wide

	local model = Instance.new("Model")
	model.Name = species.Name:gsub(" ", "")
	model:SetAttribute("Species", species.Id)
	model:SetAttribute("Mutation", mutation)

	-- Mutation changes to the body
	local bodyColor, bodyMaterial, capColor = species.Color, Enum.Material.SmoothPlastic, species.Secondary
	if mutation == "Golden" then
		bodyColor, capColor, bodyMaterial = bodyColor:Lerp(Color3.fromRGB(255, 200, 40), 0.7), capColor:Lerp(Color3.fromRGB(255, 220, 80), 0.7), Enum.Material.Foil
	elseif mutation == "Frozen" then
		bodyColor, bodyMaterial = bodyColor:Lerp(Color3.fromRGB(190, 240, 255), 0.6), Enum.Material.Ice
	elseif mutation == "Glitched" then
		bodyColor, bodyMaterial = bodyColor:Lerp(Color3.fromRGB(0, 255, 140), 0.4), Enum.Material.Neon
	elseif mutation == "Radioactive" then
		bodyColor = bodyColor:Lerp(Color3.fromRGB(150, 255, 50), 0.5)
	elseif mutation == "Corrupted" then
		bodyColor, capColor = bodyColor:Lerp(Color3.fromRGB(60, 10, 90), 0.65), capColor:Lerp(Color3.fromRGB(130, 40, 200), 0.5)
	elseif mutation == "Divine" then
		bodyColor, capColor, bodyMaterial = bodyColor:Lerp(WHITE, 0.75), capColor:Lerp(WHITE, 0.6), Enum.Material.Neon
	end

	local body = newPart("Body", Vector3.new(d, b * 2, d), bodyColor, bodyMaterial)
	body.Anchored = true
	body.CanQuery = true -- so players can click or tap blobs
	makeRound(body)
	body.Parent = model
	model.PrimaryPart = body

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

	local function onFront(x: number, y: number, lift: number): Vector3
		local t = math.max(1 - (x * x) / (a * a) - (y * y) / (b * b), 0)
		return Vector3.new(x, y, -(a * math.sqrt(t) + lift))
	end

	-- Cap in the second colour (placeholder for species features)
	local cap = add("Cap", Vector3.new(d * 0.78, b * 0.9, d * 0.78), CFrame.new(0, b * 0.62, d * 0.04), capColor, bodyMaterial)
	makeRound(cap)

	-- Face
	for _, side in { -1, 1 } do
		local ex, ey = 3.4 * s * side, 1.2 * s
		ball("EyeWhite", 4.4 * s, onFront(ex, ey, -1.4 * s), WHITE)
		ball("Pupil", 2.6 * s, onFront(ex, ey - 0.2 * s, -0.3 * s), FACE_DARK)
		ball("Shine", 0.9 * s, onFront(ex + 0.6 * s, ey + 0.5 * s, 0.35 * s), WHITE, Enum.Material.Neon)
		ball("Cheek", 2.4 * s, onFront(5.4 * s * side, -2 * s, -0.7 * s), Color3.fromRGB(255, 130, 160), nil, 0.25)
	end
	for i = -3, 3 do
		ball("Smile", 0.9 * s, onFront(i * s, (-3.4 + 0.09 * i * i) * s, -0.25 * s), FACE_DARK)
	end

	-- Hybrids get a small badge so they stand out from foundation species
	if species.IsHybrid then
		ball("HybridGem", d * 0.12, Vector3.new(0, b * 1.08, 0), WHITE, Enum.Material.Neon)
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

	local function glowRing(color: Color3)
		local ring = add("GlowRing", Vector3.new(0.1, d * 1.3, d * 1.3), CFrame.new(0, -b + 0.06, 0) * CFrame.Angles(0, 0, math.rad(90)), color, Enum.Material.Neon, 0.3)
		ring.Shape = Enum.PartType.Cylinder
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 10
		light.Brightness = 1
		light.Parent = body
	end

	-- Rarity glow for the rarest species
	local rarityIndex = BlobConfig.GetRarityIndex(species.Rarity)
	if rarityIndex >= 5 and mutation == MutationConfig.Default then
		glowRing(BlobConfig.Rarities[species.Rarity].Color)
	end

	-- Mutation overlays
	local mutationData = MutationConfig.Get(mutation :: string)
	if mutation == "Shiny" then
		sparkles("ShinySparkles", WHITE, 8, 0.35)
	elseif mutation == "Golden" then
		sparkles("GoldenSparkles", Color3.fromRGB(255, 220, 80), 8, 0.35)
	elseif mutation == "Frozen" then
		sparkles("Snow", WHITE, 6, 0.3)
	elseif mutation == "Rainbow" then
		model:SetAttribute("Rainbow", true) -- the client cycles the colours
		sparkles("RainbowSparkles", Color3.fromRGB(255, 150, 230), 6, 0.3)
	elseif mutation == "Glitched" then
		model:SetAttribute("Glitch", true) -- the client makes it flicker
		sparkles("GlitchBits", Color3.fromRGB(0, 255, 140), 10, 0.3)
	elseif mutation == "Radioactive" then
		glowRing(Color3.fromRGB(150, 255, 50))
		sparkles("Radiation", Color3.fromRGB(150, 255, 50), 10, 0.35)
	elseif mutation == "Corrupted" then
		glowRing(Color3.fromRGB(130, 40, 200))
		sparkles("CorruptEnergy", Color3.fromRGB(130, 40, 200), 12, 0.6)
	elseif mutation == "Celestial" then
		for i = 1, 12 do
			local angle = (i / 12) * math.pi * 2
			ball("Halo", d * 0.07, Vector3.new(math.cos(angle) * d * 0.28, b * 1.35, math.sin(angle) * d * 0.28), Color3.fromRGB(255, 220, 110), Enum.Material.Neon)
		end
		sparkles("Stars", Color3.fromRGB(255, 240, 160), 8, 0.35)
	elseif mutation == "Divine" then
		glowRing(WHITE)
		sparkles("DivineLight", WHITE, 14, 0.5)
	end

	-- Name tag
	local tag = Instance.new("BillboardGui")
	tag.Name = "InfoGui"
	tag.Size = UDim2.fromScale(8, 1.8)
	tag.StudsOffsetWorldSpace = Vector3.new(0, b + 1.6, 0)
	tag.MaxDistance = 60
	tag.LightInfluence = 0
	tag.Adornee = body
	tag.Parent = body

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

	local rarityColor = BlobConfig.Rarities[species.Rarity].Color
	if mutation ~= MutationConfig.Default then
		tagLine("MutationLabel", "✨ " .. mutation, mutationData and mutationData.Color or WHITE, 0, 0.4)
		tagLine("NameLabel", species.Name, rarityColor, 0.42, 0.58)
	else
		tagLine("NameLabel", species.Name, rarityColor, 0.3, 0.7)
	end

	return model
end

return BlobModelGenerator
