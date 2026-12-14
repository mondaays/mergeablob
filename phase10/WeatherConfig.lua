-- WeatherConfig (ModuleScript)
-- Location: ReplicatedStorage > Shared > WeatherConfig
-- Server-wide weather events. About every IntervalMin..IntervalMax seconds
-- one random event runs for Duration seconds.
--   SpawnBoost    { [speciesId or "category:<Category>"] = multiplier } for wild spawns.
--                 A species id wins over its category entry.
--   MutationBoost { [mutation name] = multiplier } for fusion mutation rolls.
--   Lighting      client visuals: Ambient / OutdoorAmbient / ColorShift_Top colours,
--                 Brightness, ClockTime (all optional)

export type Event = {
	Id: string,
	Name: string,
	Icon: string,
	Color: Color3,
	Description: string,
	SpawnBoost: { [string]: number },
	MutationBoost: { [string]: number },
	Lighting: { [string]: any },
}

local WeatherConfig = {}

WeatherConfig.Enabled = true
WeatherConfig.IntervalMin = 15 * 60 -- seconds between events (random in this range)
WeatherConfig.IntervalMax = 20 * 60
WeatherConfig.Duration = 3 * 60 -- seconds an event lasts
WeatherConfig.FirstDelayMin = 5 * 60 -- wait before the very first event after server start
WeatherConfig.FirstDelayMax = 8 * 60

WeatherConfig.Events = {
	{
		Id = "Rainstorm",
		Name = "Rainstorm",
		Icon = "🌧️",
		Color = Color3.fromRGB(90, 160, 255),
		Description = "More Aqua blobs and Frozen mutations!",
		SpawnBoost = { aqua = 6 },
		MutationBoost = { Frozen = 4 },
		Lighting = { Ambient = Color3.fromRGB(70, 90, 120), OutdoorAmbient = Color3.fromRGB(80, 100, 135), Brightness = 1.2 },
	},
	{
		Id = "MeteorShower",
		Name = "Meteor Shower",
		Icon = "☄️",
		Color = Color3.fromRGB(180, 120, 255),
		Description = "More Cosmic blobs are appearing!",
		SpawnBoost = { ["category:Cosmic"] = 6 },
		MutationBoost = {},
		Lighting = { Ambient = Color3.fromRGB(40, 35, 80), OutdoorAmbient = Color3.fromRGB(55, 50, 105), Brightness = 0.8, ClockTime = 0 },
	},
	{
		Id = "RainbowEvent",
		Name = "Rainbow Event",
		Icon = "🌈",
		Color = Color3.fromRGB(255, 120, 220),
		Description = "Rainbow mutations are much more likely!",
		SpawnBoost = {},
		MutationBoost = { Rainbow = 5 },
		Lighting = { Ambient = Color3.fromRGB(150, 130, 170), OutdoorAmbient = Color3.fromRGB(170, 150, 190) },
	},
	{
		Id = "BloodMoon",
		Name = "Blood Moon",
		Icon = "🌑",
		Color = Color3.fromRGB(220, 50, 60),
		Description = "More Ghost, Demon and Corrupted!",
		SpawnBoost = { ghost = 6, demon = 6 },
		MutationBoost = { Corrupted = 5 },
		Lighting = { Ambient = Color3.fromRGB(110, 25, 30), OutdoorAmbient = Color3.fromRGB(130, 30, 35), Brightness = 0.9, ClockTime = 0 },
	},
	{
		Id = "GoldenHour",
		Name = "Golden Hour",
		Icon = "🌇",
		Color = Color3.fromRGB(255, 205, 50),
		Description = "Golden mutations are much more likely!",
		SpawnBoost = {},
		MutationBoost = { Golden = 4 },
		Lighting = { Ambient = Color3.fromRGB(190, 150, 80), OutdoorAmbient = Color3.fromRGB(215, 170, 90), ClockTime = 17.5 },
	},
	{
		Id = "SuperBloom",
		Name = "Super Bloom",
		Icon = "🌸",
		Color = Color3.fromRGB(120, 230, 120),
		Description = "More fruit and nature blobs are appearing!",
		SpawnBoost = { ["category:Fruit"] = 3, ["category:Nature"] = 3 },
		MutationBoost = {},
		Lighting = { Ambient = Color3.fromRGB(120, 160, 120), OutdoorAmbient = Color3.fromRGB(140, 185, 140) },
	},
} :: { Event }

local byId: { [string]: Event } = {}
for _, event in WeatherConfig.Events do
	byId[event.Id] = event
end

function WeatherConfig.Get(id: any): Event?
	return if type(id) == "string" then byId[id] else nil
end

return WeatherConfig
