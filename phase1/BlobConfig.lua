-- BlobConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > BlobConfig
-- Every blob level in the game. Change names, colours or income here and
-- every other script picks up the change automatically.

export type BlobLevel = {
	Level: number,
	Name: string,
	Emoji: string,
	Rarity: string,
	Income: number, -- cash per second, before mutations and multipliers
	Color: Color3, -- main body colour
	SecondaryColor: Color3, -- accents, highlights and particles
	Material: Enum.Material,
	Glow: boolean, -- adds a soft light and highlight
	Particles: boolean, -- adds sparkle particles
}

local BlobConfig = {}

BlobConfig.MaxLevel = 15

BlobConfig.RarityColors = {
	Common = Color3.fromRGB(200, 200, 200),
	Uncommon = Color3.fromRGB(90, 220, 110),
	Rare = Color3.fromRGB(70, 150, 255),
	Epic = Color3.fromRGB(180, 90, 255),
	Legendary = Color3.fromRGB(255, 190, 40),
	Mythical = Color3.fromRGB(255, 80, 160),
	Divine = Color3.fromRGB(255, 245, 190),
	Secret = Color3.fromRGB(40, 40, 40),
	Ultimate = Color3.fromRGB(255, 60, 60),
}

local function level(
	n: number,
	name: string,
	emoji: string,
	rarity: string,
	income: number,
	color: Color3,
	secondary: Color3,
	material: Enum.Material,
	glow: boolean,
	particles: boolean
): BlobLevel
	return {
		Level = n,
		Name = name,
		Emoji = emoji,
		Rarity = rarity,
		Income = income,
		Color = color,
		SecondaryColor = secondary,
		Material = material,
		Glow = glow,
		Particles = particles,
	}
end

local SMOOTH = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon
local GLASS = Enum.Material.Glass
local ICE = Enum.Material.Ice
local FOIL = Enum.Material.Foil

BlobConfig.Levels = {
	level(1, "Basic Blob", "🟢", "Common", 1, Color3.fromRGB(110, 220, 90), Color3.fromRGB(170, 255, 150), SMOOTH, false, false),
	level(2, "Aqua Blob", "🔵", "Common", 3, Color3.fromRGB(60, 150, 255), Color3.fromRGB(150, 210, 255), SMOOTH, false, false),
	level(3, "Lemon Blob", "🟡", "Uncommon", 9, Color3.fromRGB(255, 225, 60), Color3.fromRGB(255, 250, 170), SMOOTH, false, false),
	level(4, "Flame Blob", "🟠", "Uncommon", 27, Color3.fromRGB(255, 130, 40), Color3.fromRGB(255, 220, 90), SMOOTH, false, true),
	level(5, "Toxic Blob", "🟣", "Rare", 81, Color3.fromRGB(150, 60, 220), Color3.fromRGB(120, 255, 90), SMOOTH, false, true),
	level(6, "Frost Blob", "🧊", "Rare", 243, Color3.fromRGB(170, 235, 255), Color3.fromRGB(255, 255, 255), ICE, true, true),
	level(7, "Chocolate Blob", "🍫", "Epic", 729, Color3.fromRGB(120, 70, 40), Color3.fromRGB(240, 200, 160), SMOOTH, false, true),
	level(8, "Rainbow Blob", "🌈", "Epic", 2187, Color3.fromRGB(255, 90, 170), Color3.fromRGB(90, 200, 255), SMOOTH, true, true),
	level(9, "Royal Blob", "👑", "Legendary", 6561, Color3.fromRGB(240, 190, 40), Color3.fromRGB(130, 50, 200), FOIL, true, true),
	level(10, "Diamond Blob", "💎", "Legendary", 19683, Color3.fromRGB(80, 240, 255), Color3.fromRGB(230, 255, 255), GLASS, true, true),
	level(11, "Galaxy Blob", "🌌", "Mythical", 59049, Color3.fromRGB(70, 30, 130), Color3.fromRGB(200, 150, 255), SMOOTH, true, true),
	level(12, "Celestial Blob", "☀️", "Divine", 177147, Color3.fromRGB(255, 250, 235), Color3.fromRGB(255, 205, 70), SMOOTH, true, true),
	level(13, "Void Blob", "🕳️", "Secret", 531441, Color3.fromRGB(20, 15, 30), Color3.fromRGB(160, 60, 255), SMOOTH, true, true),
	level(14, "Cosmic Blob", "🪐", "Secret", 1594323, Color3.fromRGB(30, 40, 110), Color3.fromRGB(255, 120, 220), SMOOTH, true, true),
	level(15, "God Blob", "⚡", "Ultimate", 4782969, Color3.fromRGB(255, 215, 60), Color3.fromRGB(255, 255, 200), NEON, true, true),
}

-- Returns the config for a level, or nil if the level does not exist.
function BlobConfig.Get(levelNumber: number): BlobLevel?
	return BlobConfig.Levels[levelNumber]
end

-- Base income per second for a level (0 for an invalid level).
function BlobConfig.GetIncome(levelNumber: number): number
	local data = BlobConfig.Levels[levelNumber]
	return if data then data.Income else 0
end

-- True when the level is a real blob level.
function BlobConfig.IsValidLevel(levelNumber: any): boolean
	return type(levelNumber) == "number"
		and levelNumber == math.floor(levelNumber)
		and levelNumber >= 1
		and levelNumber <= BlobConfig.MaxLevel
end

-- True when two blobs of this level can merge (the top level cannot).
function BlobConfig.CanMerge(levelNumber: number): boolean
	return BlobConfig.IsValidLevel(levelNumber) and levelNumber < BlobConfig.MaxLevel
end

return BlobConfig
