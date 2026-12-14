-- WeatherService (ModuleScript)
-- Location: ServerScriptService > Server > Services > WeatherService
-- Runs the server-wide weather events (see WeatherConfig). Sets the
-- workspace attributes Weather (event Id, or nil) and WeatherEndsAt (server
-- time) which WeatherController reads. Other services ask it for spawn and
-- mutation multipliers. It must NOT require WildBlobService (no cycle):
-- WildBlobService requires this module instead.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local WeatherConfig = require(Shared:WaitForChild("WeatherConfig"))
local NotifyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local WeatherService = {}

local rng = Random.new()
local current: WeatherConfig.Event? = nil
local token = 0 -- changes whenever an event starts or stops, so old timers do nothing
local running = false
local categoryOf: { [string]: string } = {}
for _, f in BlobConfig.Foundations do
	categoryOf[f.Id] = f.Category
end

function WeatherService.Init()
	workspace:SetAttribute("Weather", nil)
	workspace:SetAttribute("WeatherEndsAt", nil)
end

function WeatherService.GetCurrent(): WeatherConfig.Event?
	return current
end

-- Spawn chance multiplier for a species right now (1 when no event applies).
function WeatherService.GetSpawnMultiplier(speciesId: string): number
	if not current then
		return 1
	end
	local boost = current.SpawnBoost
	local direct = boost[speciesId]
	if direct then
		return direct
	end
	local category = categoryOf[speciesId]
	return (category and boost["category:" .. category]) or 1
end

-- { [mutation name] = multiplier } for fusion rolls (empty table when no event).
function WeatherService.GetMutationMultipliers(): { [string]: number }
	return if current then current.MutationBoost else {}
end

function WeatherService.StopEvent()
	if not current then
		return
	end
	local ended = current
	current = nil
	token += 1
	workspace:SetAttribute("Weather", nil)
	workspace:SetAttribute("WeatherEndsAt", nil)
	NotifyRemote:FireAllClients(string.format("%s %s has ended.", ended.Icon, ended.Name), ended.Color)
end

-- Starts an event by Id (testing: call from the command bar). Returns true on success.
function WeatherService.StartEvent(id: string): boolean
	local event = WeatherConfig.Get(id)
	if not event then
		return false
	end
	if current then
		WeatherService.StopEvent()
	end
	current = event
	token += 1
	local mine = token
	workspace:SetAttribute("Weather", event.Id)
	workspace:SetAttribute("WeatherEndsAt", workspace:GetServerTimeNow() + WeatherConfig.Duration)
	NotifyRemote:FireAllClients(string.format("%s %s! %s", event.Icon, string.upper(event.Name), event.Description), event.Color)
	task.delay(WeatherConfig.Duration, function()
		if token == mine then
			WeatherService.StopEvent()
		end
	end)
	return true
end

function WeatherService.Start()
	if running or not WeatherConfig.Enabled then
		return
	end
	running = true
	task.spawn(function()
		task.wait(rng:NextNumber(WeatherConfig.FirstDelayMin, WeatherConfig.FirstDelayMax))
		while running do
			local list = WeatherConfig.Events
			if not current then
				WeatherService.StartEvent(list[rng:NextInteger(1, #list)].Id)
			end
			task.wait(WeatherConfig.Duration)
			task.wait(rng:NextNumber(WeatherConfig.IntervalMin, WeatherConfig.IntervalMax) - WeatherConfig.Duration)
		end
	end)
end

return WeatherService
