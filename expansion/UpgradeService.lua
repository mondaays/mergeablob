-- UpgradeService (ModuleScript)
-- Location: ServerScriptService > Server > Services > UpgradeService
-- Cash upgrades (see UpgradeConfig). Buy from the UPGRADES window
-- (Remotes > BuyUpgrade) or expand your ranch from the blue pad.
-- Each upgrade's level is the player attribute "Upgrade_<Id>", and its
-- current value is set as an attribute too (BackpackCapacity, Luck,
-- WalkSpeed, CollectRange) so other scripts and the UI can read it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BaseConfig = require(Shared:WaitForChild("BaseConfig"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))
local NumberFormat = require(Shared:WaitForChild("Modules"):WaitForChild("NumberFormat"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local NotifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent
local BuyUpgradeRemote = Remotes:WaitForChild("BuyUpgrade") :: RemoteFunction

local Services = script.Parent
local PlotService = require(Services:WaitForChild("PlotService"))
local CurrencyService = require(Services:WaitForChild("CurrencyService"))

local UpgradeService = {}

-- Ranch Phase 9: extra value per upgrade from Workshop gear (player, id) -> number
UpgradeService.Bonus = nil :: ((Player, string) -> number)?

local levels: { [Player]: { [string]: number } } = {}
local lastRequest: { [Player]: number } = {}

-- Player attribute that holds each upgrade's current value
local VALUE_ATTRIBUTE = {
	Backpack = "BackpackCapacity",
	Luck = "Luck",
	WalkSpeed = "WalkSpeed",
	CollectRange = "CollectRange",
	PlotCapacity = "RanchHabitats",
	HabitatSize = "HabitatSize",
}

function UpgradeService.GetLevel(player: Player, id: string): number
	local mine = levels[player]
	return (mine and mine[id]) or 1
end

function UpgradeService.GetValue(player: Player, id: string): number
	local base = UpgradeConfig.GetValue(id, UpgradeService.GetLevel(player, id))
	return if UpgradeService.Bonus then base + UpgradeService.Bonus(player, id) else base
end

local function applyWalkSpeed(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = UpgradeService.GetValue(player, "WalkSpeed")
	end
end

-- Updates the blue expand pad on the player's ranch
local function updateExpandPad(player: Player)
	local plot = PlotService.GetPlot(player)
	local pad = plot and plot:FindFirstChild("ExpandButton")
	if not pad then
		return
	end
	local level = UpgradeService.GetLevel(player, "PlotCapacity")
	local current = UpgradeConfig.GetValue("PlotCapacity", level)
	local cost = UpgradeConfig.GetCost("PlotCapacity", level)
	local nextStage = BaseConfig.Stages[BaseConfig.StageFor(UpgradeConfig.GetValue("PlotCapacity", level + 1))]
	local text = if cost
		then string.format("EXPAND RANCH\n%s · %d habitats  %s", nextStage.Name, UpgradeConfig.GetValue("PlotCapacity", level + 1), NumberFormat.Money(cost))
		else string.format("RANCH MAXED\n%d habitats", current)
	local gui = pad:FindFirstChild("ExpandGui")
	local label = gui and gui:FindFirstChildWhichIsA("TextLabel")
	if label then
		label.Text = text
	end
	pad:SetAttribute("NextCapacity", if cost then UpgradeConfig.GetValue("PlotCapacity", level + 1) else nil)
end

local function apply(player: Player)
	for _, upgrade in UpgradeConfig.List do
		local level = UpgradeService.GetLevel(player, upgrade.Id)
		player:SetAttribute("Upgrade_" .. upgrade.Id, level)
		player:SetAttribute(VALUE_ATTRIBUTE[upgrade.Id] or upgrade.Id, UpgradeService.GetValue(player, upgrade.Id))
	end
	applyWalkSpeed(player)
	local plot = PlotService.GetPlot(player)
	if plot then
		-- hard maximums: 18 habitats of 8 blobs, whatever gear or passes add
		PlotService.SetLayout(
			plot,
			math.min(UpgradeService.GetValue(player, "PlotCapacity"), BaseConfig.MaxHabitats),
			math.min(UpgradeService.GetValue(player, "HabitatSize"), BaseConfig.SlotsPerHabitat)
		)
		updateExpandPad(player)
	end
end

-- Re-applies values (after gear changes)
function UpgradeService.Refresh(player: Player)
	if levels[player] then
		apply(player)
	end
end

-- Buys the next level of an upgrade. Returns true, or false and a reason.
function UpgradeService.Buy(player: Player, id: any): (boolean, string?)
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < 0.2 then
		return false, "Slow down!"
	end
	lastRequest[player] = now

	if type(id) ~= "string" or not UpgradeConfig.Get(id) or not levels[player] then
		return false, "Unknown upgrade"
	end
	local level = UpgradeService.GetLevel(player, id)
	local cost = UpgradeConfig.GetCost(id, level)
	if not cost then
		return false, "Already maxed!"
	end
	if not CurrencyService.TrySpend(player, cost) then
		return false, "Not enough cash! You need " .. NumberFormat.Money(cost) .. "."
	end
	levels[player][id] = level + 1
	apply(player)

	local upgrade = UpgradeConfig.Get(id) :: UpgradeConfig.Upgrade
	NotifyRemote:FireClient(
		player,
		string.format("%s %s upgraded to level %d!", upgrade.Icon, upgrade.Name, level + 1),
		Color3.fromRGB(150, 255, 150)
	)
	return true, nil
end

-- Sets up a joining player. Phase 7 passes in saved levels.
function UpgradeService.InitPlayer(player: Player, savedLevels: { [string]: number }?)
	local mine = {}
	for _, upgrade in UpgradeConfig.List do
		local saved = savedLevels and savedLevels[upgrade.Id]
		mine[upgrade.Id] = if type(saved) == "number" then math.clamp(math.floor(saved), 1, #upgrade.Values) else 1
	end
	-- Saves from before habitats had a size: the old top Ranch Size (64 blobs)
	-- maps to 15 habitats, so add a Habitat Size level to keep at least 64 spaces
	if savedLevels and savedLevels.HabitatSize == nil and (savedLevels.PlotCapacity or 1) >= 4 then
		mine.HabitatSize = math.max(mine.HabitatSize, 2)
	end
	levels[player] = mine
	apply(player)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Humanoid", 10)
		applyWalkSpeed(player)
	end)
end

-- Plain data for saving (Phase 7)
function UpgradeService.Serialize(player: Player): { [string]: number }
	return table.clone(levels[player] or {})
end

function UpgradeService.ClearPlayer(player: Player)
	levels[player] = nil
	lastRequest[player] = nil
end

local function setUpPads(plot: Model)
	-- Gold pad: opens the Upgrades window on the client
	local upgradesPad = plot:FindFirstChild("BuyButton")
	if upgradesPad and upgradesPad:IsA("BasePart") then
		local old = upgradesPad:FindFirstChild("BuyPrompt")
		if old then
			old:Destroy()
		end
		if not upgradesPad:FindFirstChild("UpgradesPrompt") then
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "UpgradesPrompt"
			prompt.ActionText = "Upgrades"
			prompt.ObjectText = "Ranch"
			prompt.MaxActivationDistance = 10
			prompt.RequiresLineOfSight = false
			prompt.HoldDuration = 0
			prompt.Parent = upgradesPad
		end
	end
	-- Blue pad: buys the next ranch expansion
	local expandPad = plot:FindFirstChild("ExpandButton")
	if expandPad and expandPad:IsA("BasePart") and not expandPad:FindFirstChild("ExpandPrompt") then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "ExpandPrompt"
		prompt.ActionText = "Expand Ranch"
		prompt.ObjectText = "Ranch Size"
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.HoldDuration = 0.5
		prompt.Parent = expandPad
		prompt.Triggered:Connect(function(player)
			if PlotService.GetPlot(player) ~= plot then
				NotifyRemote:FireClient(player, "This isn't your ranch!", Color3.fromRGB(255, 120, 120))
				return
			end
			local ok, problem = UpgradeService.Buy(player, "PlotCapacity")
			if not ok and problem then
				NotifyRemote:FireClient(player, problem, Color3.fromRGB(255, 120, 120))
			end
		end)
	end
end

function UpgradeService.Init()
	for _, plot in PlotService.GetAllPlots() do
		setUpPads(plot)
	end
	BuyUpgradeRemote.OnServerInvoke = function(player: Player, id: any)
		local ok, problem = UpgradeService.Buy(player, id)
		return { Ok = ok, Reason = problem }
	end
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return UpgradeService
