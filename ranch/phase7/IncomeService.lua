-- IncomeService (ModuleScript)
-- Location: ServerScriptService > Server > Services > IncomeService
-- Every blob on a plot earns its species' income per second, times its
-- mutation multiplier (and later the rebirth bonus). Paid once a second.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyConfig = require(Shared:WaitForChild("EconomyConfig"))
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))
local HabitatConfig = require(Shared:WaitForChild("HabitatConfig"))
local MasteryConfig = require(Shared:WaitForChild("MasteryConfig"))

-- Ranch Phase 4: passive income scales with happiness, from 60% (miserable)
-- to 100% (perfectly happy). Gems (GemService) are the main income now.
local function careFactor(record: any): number
	if not HabitatConfig.Care.CareAffectsIncome then
		return 1
	end
	local happiness = if type(record.Happiness) == "number" then record.Happiness else 70
	return 0.6 + 0.4 * math.clamp(happiness, 0, 100) / 100
end

local BlobService = require(script.Parent:WaitForChild("BlobService"))
local CurrencyService = require(script.Parent:WaitForChild("CurrencyService"))

local IncomeService = {}

local running = false

-- Income of one blob per second
function IncomeService.GetBlobIncome(speciesId: string, mutation: string?): number
	local species = RecipeBook.GetSpecies(speciesId)
	if not species then
		return 0
	end
	return species.Income * MutationConfig.GetIncomeMultiplier(mutation) -- Ranch Phase 6: capped share
end

-- A player's total income per second
function IncomeService.GetIncome(player: Player): number
	local total = 0
	for _, record in BlobService.GetBlobs(player) do
		total += IncomeService.GetBlobIncome(record.Species, record.Mutation) * careFactor(record) * MasteryConfig.IncomeMultiplier(record.Level)
	end
	local indexBoost = player:GetAttribute("IndexBoost") -- Ranch Phase 7: Index milestone rewards
	if type(indexBoost) == "number" and indexBoost > 0 then
		total *= 1 + indexBoost
	end
	local rebirths = player:GetAttribute("Rebirths")
	return total * EconomyConfig.GetRebirthMultiplier(if type(rebirths) == "number" then rebirths else 0)
end

function IncomeService.Start()
	if running then
		return
	end
	running = true
	task.spawn(function()
		while running do
			local tick = EconomyConfig.IncomeTickSeconds
			task.wait(tick)
			for _, player in Players:GetPlayers() do
				local income = IncomeService.GetIncome(player)
				player:SetAttribute("IncomePerSecond", income)
				if income > 0 then
					CurrencyService.Add(player, income * tick)
				end
			end
		end
	end)
end

return IncomeService
