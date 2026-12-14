-- MasteryService (ModuleScript)
-- Location: ServerScriptService > Server > Services > MasteryService
-- Ranch Phase 6: blob mastery (see MasteryConfig). Blobs gain XP from every
-- meal (FeedingService.OnMeal) and level up from 1 to 50. XP and Level live
-- on the blob record and are saved with it (BlobService Care data).
-- Each blob's name tag shows its level badge, e.g. "Fox Blob 🌟12".
-- FusionService calls Legacy() so a fused blob keeps a little of its
-- parents' experience.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MasteryConfig = require(Shared:WaitForChild("MasteryConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))
local SpeciesConfig = require(Shared:WaitForChild("SpeciesConfig"))
local NotifyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent

local Services = script.Parent
local BlobService = require(Services:WaitForChild("BlobService"))
local PlotService = require(Services:WaitForChild("PlotService"))
local FeedingService = require(Services:WaitForChild("FeedingService"))

local MasteryService = {}

local connections: { [Player]: RBXScriptConnection } = {}
local GOLD = Color3.fromRGB(255, 220, 110)

-- Puts the level badge on the blob's name tag and sets the Level attribute
function MasteryService.Refresh(record: any)
	local model = record and record.Model
	if not model then
		return
	end
	local level = math.clamp(math.floor(record.Level or 1), 1, MasteryConfig.MaxLevel)
	model:SetAttribute("Level", level)
	local label = model:FindFirstChild("NameLabel", true)
	if label and label:IsA("TextLabel") then
		local base = label:GetAttribute("BaseName")
		if not base then
			base = label.Text
			label:SetAttribute("BaseName", base)
		end
		local tag = MasteryConfig.Tag(level)
		label.Text = if tag == "" then base else base .. " " .. tag
	end
end

-- Adds XP to a blob. Levels up (and tells the player) when it crosses a level.
function MasteryService.AddXP(player: Player, record: any, amount: number, silent: boolean?)
	if not record or type(amount) ~= "number" or amount <= 0 then
		return
	end
	local oldLevel = math.floor(record.Level or 1)
	record.XP = math.floor((record.XP or 0) + amount)
	local newLevel = math.max(oldLevel, MasteryConfig.LevelFromXP(record.XP))
	if newLevel ~= oldLevel then
		record.Level = newLevel
		MasteryService.Refresh(record)
		if not silent then
			local species = RecipeBook.GetSpecies(record.Species)
			local name = if species then species.Name else record.Species
			local tag = MasteryConfig.Tag(newLevel)
			NotifyRemote:FireClient(player, string.format("%s %s reached Mastery Lv %d!", tag:match("^[^%d]+") or "⭐", name, newLevel), GOLD)
		end
	end
end

-- A fused blob gets LegacyShare of its parents' XP, up to LegacyMaxLevel
function MasteryService.Legacy(player: Player, record: any, parentXP: number)
	if not record or type(parentXP) ~= "number" or parentXP <= 0 then
		return
	end
	local cap = MasteryConfig.TotalXPFor(MasteryConfig.LegacyMaxLevel)
	local xp = math.min(math.floor(parentXP * MasteryConfig.LegacyShare), cap)
	MasteryService.AddXP(player, record, xp, true)
end

local function onMeal(player: Player, record: any, foodId: string, _gems: number)
	local traits = SpeciesConfig.Get(record.Species)
	local xp = MasteryConfig.MealXP
	if traits and traits.FavouriteFood == foodId then
		xp *= MasteryConfig.FavouriteXPMultiplier
	end
	MasteryService.AddXP(player, record, xp)
end

function MasteryService.Init()
	local previous = FeedingService.OnMeal
	FeedingService.OnMeal = function(player, record, foodId, gems)
		if previous then
			previous(player, record, foodId, gems)
		end
		onMeal(player, record, foodId, gems)
	end
end

-- Keeps name tags in step as blob models appear on the plot
function MasteryService.InitPlayer(player: Player)
	local plot = PlotService.GetPlot(player)
	local blobs = plot and plot:FindFirstChild("Blobs")
	if not blobs then
		return
	end
	if connections[player] then
		connections[player]:Disconnect()
	end
	connections[player] = blobs.ChildAdded:Connect(function(model)
		task.defer(function()
			local slot = model:GetAttribute("SlotIndex")
			local record = slot and BlobService.GetBlob(player, slot)
			if record and record.Model == model then
				MasteryService.Refresh(record)
			end
		end)
	end)
	for _, record in BlobService.GetBlobs(player) do
		MasteryService.Refresh(record)
	end
end

function MasteryService.ClearPlayer(player: Player)
	if connections[player] then
		connections[player]:Disconnect()
		connections[player] = nil
	end
end

return MasteryService
