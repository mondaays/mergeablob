--[[
	EnvironmentController (client)
	Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > EnvironmentController

	Gives each biome its own mood, on the local client only:
	  1. Lighting, Atmosphere and a "BiomeColor" ColorCorrectionEffect tween to a per-biome profile.
	  2. One camera-following emitter swaps between light ambient particles per biome.
	  3. One looped ambient Sound per biome crossfades (only if an id is pasted into SOUND_IDS).
	Reacts to the player's "CurrentBiome" attribute. While workspace attribute "Weather" is a
	non-empty string the lighting tween is skipped (WeatherController owns the look) and the biome
	look is re-applied once the weather clears. Meadows uses the values found in Lighting at Start.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local EnvironmentController = {}

local FADE_TIME: number = 3
local SOUND_FADE_TIME: number = 2
local SOUND_MAX_VOLUME: number = 0.35
local DEFAULT_BIOME: string = "Meadows"
local EMITTER_HEIGHT: number = 18

-- DEVELOPER: paste Creator Store audio asset ids here, e.g. "rbxassetid://123456789".
-- Empty strings are skipped, so the game stays silent (and safe) until real ids are supplied.
local SOUND_IDS: {[string]: string} = {
	Meadows = "",
	Fruit = "",
	Jungle = "",
	Coral = "",
	Volcanic = "",
	Frozen = "",
	Candy = "",
	Cosmic = "",
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Lighting profiles. Meadows is filled from the live Lighting values in Start().
-- A = Ambient, O = OutdoorAmbient, S = ColorShift_Top, F = FogColor, At = Atmosphere, C = ColorCorrection.
local PROFILES: {[string]: any} = {
	Fruit = {
		A = rgb(150, 130, 105), O = rgb(190, 160, 120), S = rgb(255, 215, 140), F = rgb(255, 232, 190),
		At = {Density = 0.28, Offset = 0.1, Color = rgb(255, 224, 170), Decay = rgb(255, 190, 120), Glare = 0.1, Haze = 0.6},
		C = {Tint = rgb(255, 244, 220), Saturation = 0.1, Contrast = 0.03, Brightness = 0.02},
	},
	Jungle = {
		A = rgb(105, 140, 105), O = rgb(130, 175, 125), S = rgb(190, 255, 170), F = rgb(190, 225, 175),
		At = {Density = 0.34, Offset = 0.05, Color = rgb(185, 225, 175), Decay = rgb(110, 170, 100), Glare = 0, Haze = 1.2},
		C = {Tint = rgb(230, 255, 230), Saturation = 0.1, Contrast = 0.03, Brightness = 0},
	},
	Coral = {
		A = rgb(105, 150, 160), O = rgb(130, 195, 205), S = rgb(170, 245, 255), F = rgb(185, 240, 245),
		At = {Density = 0.26, Offset = 0.1, Color = rgb(180, 240, 245), Decay = rgb(90, 200, 215), Glare = 0.15, Haze = 0.5},
		C = {Tint = rgb(225, 252, 255), Saturation = 0.15, Contrast = 0.02, Brightness = 0.02},
	},
	Volcanic = {
		A = rgb(150, 110, 95), O = rgb(190, 130, 105), S = rgb(255, 160, 110), F = rgb(215, 160, 130),
		At = {Density = 0.38, Offset = 0, Color = rgb(215, 160, 135), Decay = rgb(220, 90, 55), Glare = 0.1, Haze = 1.8},
		C = {Tint = rgb(255, 232, 215), Saturation = 0.08, Contrast = 0.06, Brightness = -0.01},
	},
	Frozen = {
		A = rgb(130, 150, 175), O = rgb(165, 190, 220), S = rgb(210, 235, 255), F = rgb(225, 240, 255),
		At = {Density = 0.3, Offset = 0.15, Color = rgb(225, 240, 255), Decay = rgb(160, 200, 240), Glare = 0, Haze = 1},
		C = {Tint = rgb(232, 244, 255), Saturation = -0.03, Contrast = 0.02, Brightness = 0.03},
	},
	Candy = {
		A = rgb(165, 130, 150), O = rgb(215, 165, 195), S = rgb(255, 205, 235), F = rgb(255, 225, 240),
		At = {Density = 0.25, Offset = 0.1, Color = rgb(255, 215, 235), Decay = rgb(255, 160, 205), Glare = 0.05, Haze = 0.4},
		C = {Tint = rgb(255, 238, 248), Saturation = 0.12, Contrast = 0, Brightness = 0.02},
	},
	Cosmic = {
		A = rgb(90, 80, 135), O = rgb(115, 100, 175), S = rgb(190, 160, 255), F = rgb(165, 145, 215),
		At = {Density = 0.32, Offset = 0.05, Color = rgb(170, 150, 225), Decay = rgb(110, 70, 190), Glare = 0.2, Haze = 0.8},
		C = {Tint = rgb(238, 228, 255), Saturation = 0.1, Contrast = 0.05, Brightness = -0.04},
	},
}

-- Particle profiles. Rate 0 (or a missing entry) means the emitter is off.
local PARTICLES: {[string]: any} = {
	Frozen = {
		Rate = 22, Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = rgb(255, 255, 255),
		Size = 0.45, Life = {7, 9}, Speed = {2, 4}, Light = 0.2, Transp = 0.15,
		Accel = Vector3.new(0, -1, 0), Down = true, Spread = 25,
	},
	Volcanic = {
		Rate = 14, Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = rgb(255, 130, 40),
		Size = 0.35, Life = {5, 8}, Speed = {1, 3}, Light = 1, Transp = 0.1,
		Accel = Vector3.new(1, 2, 0), Down = false, Spread = 60,
	},
	Cosmic = {
		Rate = 10, Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = rgb(210, 180, 255),
		Size = 0.6, Life = {5, 8}, Speed = {0.3, 1}, Light = 1, Transp = 0.2,
		Accel = Vector3.zero, Down = true, Spread = 180,
	},
	Jungle = {
		Rate = 4, Texture = "rbxasset://textures/particles/sparkles_main.dds", Color = rgb(215, 255, 90),
		Size = 0.3, Life = {6, 9}, Speed = {0.3, 1}, Light = 1, Transp = 0.2,
		Accel = Vector3.new(0, -0.1, 0), Down = true, Spread = 180,
	},
	Fruit = {
		Rate = 5, Texture = "", Color = rgb(255, 170, 190),
		Size = 0.4, Life = {8, 10}, Speed = {1, 2}, Light = 0, Transp = 0.1,
		Accel = Vector3.new(1, -0.5, 0), Down = true, Spread = 40,
	},
	Candy = {
		Rate = 12, Texture = "", Color = rgb(255, 120, 190),
		Size = 0.3, Life = {7, 9}, Speed = {2, 3}, Light = 0.1, Transp = 0,
		Accel = Vector3.new(0, -2, 0), Down = true, Spread = 20,
	},
	Coral = {
		Rate = 4, Texture = "rbxasset://textures/particles/smoke_main.dds", Color = rgb(215, 250, 255),
		Size = 0.5, Life = {5, 7}, Speed = {1, 2}, Light = 0.3, Transp = 0.6,
		Accel = Vector3.new(0, 0.5, 0), Down = false, Spread = 30,
	},
}

local currentBiome: string = DEFAULT_BIOME
local activeTweens: {Tween} = {}
local atmosphere: Atmosphere? = nil
local colorCorrection: ColorCorrectionEffect? = nil
local emitter: ParticleEmitter? = nil
local emitterPart: Part? = nil
local sounds: {[string]: Sound} = {}
local started: boolean = false

local function tweenObject(object: Instance, time: number, goals: {[string]: any})
	local tween = TweenService:Create(object, TweenInfo.new(time, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), goals)
	tween:Play()
	return tween
end

local function weatherActive(): boolean
	local weather = workspace:GetAttribute("Weather")
	return type(weather) == "string" and weather ~= ""
end

local function readDefaultProfile()
	local profile: any = {
		A = Lighting.Ambient, O = Lighting.OutdoorAmbient, S = Lighting.ColorShift_Top, F = Lighting.FogColor,
		At = {Density = 0.3, Offset = 0, Color = rgb(199, 199, 199), Decay = rgb(106, 112, 125), Glare = 0, Haze = 0},
		C = {Tint = rgb(255, 255, 255), Saturation = 0, Contrast = 0, Brightness = 0},
	}
	if atmosphere then
		profile.At = {
			Density = atmosphere.Density, Offset = atmosphere.Offset, Color = atmosphere.Color,
			Decay = atmosphere.Decay, Glare = atmosphere.Glare, Haze = atmosphere.Haze,
		}
	end
	PROFILES[DEFAULT_BIOME] = profile
end

local function setupLighting()
	local existing = Lighting:FindFirstChildOfClass("Atmosphere")
	if not existing then
		existing = Instance.new("Atmosphere")
		existing.Parent = Lighting
	end
	atmosphere = existing

	local cc = Lighting:FindFirstChild("BiomeColor")
	if not (cc and cc:IsA("ColorCorrectionEffect")) then
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "BiomeColor"
		cc.Parent = Lighting
	end
	colorCorrection = cc :: ColorCorrectionEffect
end

local function applyLighting(biomeId: string, instant: boolean?)
	if weatherActive() then
		return
	end
	local profile = PROFILES[biomeId] or PROFILES[DEFAULT_BIOME]
	if not profile then
		return
	end
	for _, tween in activeTweens do
		tween:Cancel()
	end
	table.clear(activeTweens)

	local time = if instant then 0 else FADE_TIME
	local function go(object: Instance?, goals: {[string]: any})
		if object then
			table.insert(activeTweens, tweenObject(object, time, goals))
		end
	end
	go(Lighting, {Ambient = profile.A, OutdoorAmbient = profile.O, ColorShift_Top = profile.S, FogColor = profile.F})
	go(atmosphere, profile.At)
	go(colorCorrection, {
		TintColor = profile.C.Tint, Saturation = profile.C.Saturation,
		Contrast = profile.C.Contrast, Brightness = profile.C.Brightness,
	})
end

local function setupEmitter()
	local part = Instance.new("Part")
	part.Name = "BiomeParticleAnchor"
	part.Size = Vector3.new(60, 1, 60)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = workspace

	local pe = Instance.new("ParticleEmitter")
	pe.Name = "BiomeParticles"
	pe.Shape = Enum.ParticleEmitterShape.Box
	pe.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	pe.Rate = 0
	pe.Enabled = false
	pe.LockedToPart = false
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-40, 40)
	pe.Parent = part

	emitterPart = part
	emitter = pe

	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if camera and part.Parent then
			part.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, EMITTER_HEIGHT, 0))
		end
	end)
end

local function applyParticles(biomeId: string)
	local pe = emitter
	if not pe then
		return
	end
	local cfg = PARTICLES[biomeId]
	if not cfg or cfg.Rate <= 0 then
		pe.Enabled = false
		pe.Rate = 0
		return
	end
	pe.Texture = cfg.Texture
	pe.Color = ColorSequence.new(cfg.Color)
	pe.Size = NumberSequence.new(cfg.Size)
	pe.Lifetime = NumberRange.new(cfg.Life[1], cfg.Life[2])
	pe.Speed = NumberRange.new(cfg.Speed[1], cfg.Speed[2])
	pe.LightEmission = cfg.Light
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, cfg.Transp),
		NumberSequenceKeypoint.new(0.85, cfg.Transp),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.Acceleration = cfg.Accel
	pe.SpreadAngle = Vector2.new(cfg.Spread, cfg.Spread)
	pe.EmissionDirection = if cfg.Down then Enum.NormalId.Bottom else Enum.NormalId.Top
	pe.Rate = math.min(cfg.Rate, 25)
	pe.Enabled = true
end

local function applySound(biomeId: string)
	for id, sound in sounds do
		if id ~= biomeId then
			tweenObject(sound, SOUND_FADE_TIME, {Volume = 0})
		end
	end
	local soundId = SOUND_IDS[biomeId]
	if not soundId or soundId == "" then
		return
	end
	local sound = sounds[biomeId]
	if not sound then
		sound = Instance.new("Sound")
		sound.Name = "BiomeAmbience_" .. biomeId
		sound.SoundId = soundId
		sound.Looped = true
		sound.Volume = 0
		sound.Parent = SoundService
		sounds[biomeId] = sound
	end
	if not sound.IsPlaying then
		sound:Play()
	end
	tweenObject(sound, SOUND_FADE_TIME, {Volume = SOUND_MAX_VOLUME})
end

local function applyBiome(biomeId: string?, instant: boolean?)
	local id: string = if type(biomeId) == "string" and biomeId ~= "" then biomeId else DEFAULT_BIOME
	currentBiome = id
	pcall(applyLighting, id, instant)
	pcall(applyParticles, id)
	pcall(applySound, id)
end

function EnvironmentController.Start()
	if started then
		return
	end
	started = true

	local player = Players.LocalPlayer
	while not player do
		task.wait()
		player = Players.LocalPlayer
	end

	pcall(setupLighting)
	pcall(readDefaultProfile)
	pcall(setupEmitter)

	player:GetAttributeChangedSignal("CurrentBiome"):Connect(function()
		applyBiome(player:GetAttribute("CurrentBiome"))
	end)

	workspace:GetAttributeChangedSignal("Weather"):Connect(function()
		if not weatherActive() then
			pcall(applyLighting, currentBiome)
		end
	end)

	applyBiome(player:GetAttribute("CurrentBiome"), true)
end

return EnvironmentController
