-- CurrencyService (ModuleScript)
-- Location: ServerScriptService > Server > Services > CurrencyService
-- Each player's cash. Only the server changes it. Shown on the leaderboard
-- (leaderstats > Cash) and as the player attribute "Cash" for the HUD.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EconomyConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("EconomyConfig"))

local CurrencyService = {}

local cashByPlayer: { [Player]: number } = {}

local function sync(player: Player)
	local cash = cashByPlayer[player] or 0
	player:SetAttribute("Cash", cash)
	local leaderstats = player:FindFirstChild("leaderstats")
	local value = leaderstats and leaderstats:FindFirstChild("Cash")
	if value and value:IsA("NumberValue") then
		value.Value = math.floor(cash)
	end
end

-- Sets up a joining player's cash. Phase 5 passes in their saved cash.
function CurrencyService.InitPlayer(player: Player, savedCash: number?)
	local leaderstats = player:FindFirstChild("leaderstats") or Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	if not leaderstats:FindFirstChild("Cash") then
		local value = Instance.new("NumberValue")
		value.Name = "Cash"
		value.Parent = leaderstats
	end
	leaderstats.Parent = player

	local start = if type(savedCash) == "number" and savedCash == savedCash then savedCash else EconomyConfig.StartingCash
	cashByPlayer[player] = math.max(start, 0)
	sync(player)
end

function CurrencyService.Get(player: Player): number
	return cashByPlayer[player] or 0
end

-- Gives cash. amount must be a positive number.
function CurrencyService.Add(player: Player, amount: number)
	if cashByPlayer[player] == nil or type(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return
	end
	cashByPlayer[player] += amount
	sync(player)
end

-- Takes cash if the player has enough. Returns true if it was taken.
function CurrencyService.TrySpend(player: Player, amount: number): boolean
	local cash = cashByPlayer[player]
	if cash == nil or type(amount) ~= "number" or amount ~= amount or amount < 0 or cash < amount then
		return false
	end
	cashByPlayer[player] = cash - amount
	sync(player)
	return true
end

function CurrencyService.ClearPlayer(player: Player)
	cashByPlayer[player] = nil
end

return CurrencyService
