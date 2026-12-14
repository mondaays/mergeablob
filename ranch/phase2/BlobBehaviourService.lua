-- BlobBehaviourService (ModuleScript)
-- Location: ServerScriptService > Server > Services > BlobBehaviourService
-- Ranch Phase 2. Looks after every ranch blob's care stats and mood:
--   Energy drains while awake and refills while asleep; tired blobs nap.
--   Happiness drifts toward how comfortable the blob is in its pen.
--   Fullness only drops once food exists (HabitatConfig.Care.FullnessDecay).
-- Blobs never die and nothing gets worse while the player is offline.
-- The server never moves blobs: it sets attributes on each model and every
-- player's computer animates the walking (BlobAnimator).
-- Model attributes: State ("Idle" or "Sleep"), Happiness, Energy, Fullness,
-- Comfort (0-100), Home (habitat id), Personality, Movement.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HabitatConfig = require(Shared:WaitForChild("HabitatConfig"))
local SpeciesConfig = require(Shared:WaitForChild("SpeciesConfig"))

local Services = script.Parent
local BlobService = require(Services:WaitForChild("BlobService"))
local RanchService = require(Services:WaitForChild("RanchService"))

local BlobBehaviourService = {}

local Care = HabitatConfig.Care

-- Sets an attribute only when the shown value changes (saves network traffic)
local function setIfChanged(model: Model, name: string, value: any)
	if model:GetAttribute(name) ~= value then
		model:SetAttribute(name, value)
	end
end

local function updateBlob(player: Player, record: any, dtMinutes: number)
	local traits = SpeciesConfig.Get(record.Species)
	if not traits then
		return
	end
	local mood = SpeciesConfig.Personalities[traits.Personality] or SpeciesConfig.Personalities.Gentle
	local pen = HabitatConfig.PenOfSlot(record.SlotIndex)
	local comfort = HabitatConfig.GetComfort(traits.Habitat, RanchService.GetPenHabitat(player, pen))

	record.Energy = record.Energy or 100
	record.Happiness = record.Happiness or 70
	record.Fullness = record.Fullness or 100
	record.Asleep = record.Asleep or false

	-- Sleep and energy (sleepy personalities tire faster)
	if record.Asleep then
		record.Energy = math.min(100, record.Energy + Care.EnergyGainPerMinute * dtMinutes)
		if record.Energy >= Care.WakeAtEnergy then
			record.Asleep = false
		end
	else
		record.Energy = math.max(0, record.Energy - Care.EnergyDrainPerMinute * mood.Nap * dtMinutes)
		if record.Energy <= Care.SleepBelowEnergy then
			record.Asleep = true
		end
	end

	-- Fullness (off until food arrives in Ranch Phase 4)
	if Care.FullnessDecay then
		record.Fullness = math.max(0, record.Fullness - Care.FullnessDecayPerMinute * dtMinutes)
	end

	-- Happiness drifts toward comfort, held back a little when hungry
	local target = comfort * 100
	if Care.FullnessDecay and record.Fullness < 30 then
		target *= 0.6
	end
	local step = Care.HappinessStepPerMinute * dtMinutes
	if record.Happiness < target then
		record.Happiness = math.min(target, record.Happiness + step)
	else
		record.Happiness = math.max(target, record.Happiness - step)
	end

	local model = record.Model
	if model then
		setIfChanged(model, "State", if record.Asleep then "Sleep" else "Idle")
		setIfChanged(model, "Happiness", math.floor(record.Happiness + 0.5))
		setIfChanged(model, "Energy", math.floor(record.Energy / 5 + 0.5) * 5)
		setIfChanged(model, "Fullness", math.floor(record.Fullness / 5 + 0.5) * 5)
		setIfChanged(model, "Comfort", math.floor(comfort * 100 + 0.5))
		setIfChanged(model, "Home", traits.Habitat)
		setIfChanged(model, "Personality", traits.Personality)
		setIfChanged(model, "Movement", traits.Movement)
	end
end

-- One care update for one player (exposed for tests)
function BlobBehaviourService.Tick(player: Player, dtSeconds: number)
	local dtMinutes = dtSeconds / 60
	for _, record in BlobService.GetBlobs(player) do
		updateBlob(player, record, dtMinutes)
	end
	RanchService.RefreshSigns(player)
end

function BlobBehaviourService.Start()
	task.spawn(function()
		while true do
			task.wait(Care.TickSeconds)
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(BlobBehaviourService.Tick, player, Care.TickSeconds)
				if not ok then
					warn("[BlobBehaviour]", err)
				end
			end
		end
	end)
end

return BlobBehaviourService
