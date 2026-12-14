-- ShopService (ModuleScript)
-- Location: ServerScriptService > Server > Services > ShopService
-- Buying blobs. Players buy from the green BUY BLOB pad on their own plot
-- or the Buy Blob button on screen (Remotes > BuyBlob). Each purchase gives
-- a random species from the wild spawn pool, using the same rarity odds.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))
local EconomyConfig = require(Shared:WaitForChild("EconomyConfig"))
local SpawnConfig = require(Shared:WaitForChild("SpawnConfig"))
local Modules = Shared:WaitForChild("Modules")
local RecipeBook = require(Modules:WaitForChild("RecipeBook"))
local NumberFormat = require(Modules:WaitForChild("NumberFormat"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local NotifyRemote = Remotes:WaitForChild("Notify") :: RemoteEvent
local BuyBlobRemote = Remotes:WaitForChild("BuyBlob") :: RemoteEvent

local Services = script.Parent
local PlotService = require(Services:WaitForChild("PlotService"))
local BlobService = require(Services:WaitForChild("BlobService"))
local CurrencyService = require(Services:WaitForChild("CurrencyService"))

local ShopService = {}

local RED = Color3.fromRGB(255, 120, 120)
local rng = Random.new()
local lastRequest: { [Player]: number } = {}

local function notify(player: Player, text: string, color: Color3?)
	NotifyRemote:FireClient(player, text, color)
end

-- Buys one blob for the player. Returns true, or false and a reason.
function ShopService.BuyBlob(player: Player): (boolean, string?)
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < EconomyConfig.RequestCooldown then
		return false, nil -- too fast: ignore quietly
	end
	lastRequest[player] = now

	if not PlotService.GetPlot(player) then
		return false, "You don't have a plot yet"
	end
	if not BlobService.GetFreeSlotIndex(player) then
		return false, "Your plot is full! Fuse blobs to make room."
	end
	local price = EconomyConfig.BlobPrice
	if not CurrencyService.TrySpend(player, price) then
		return false, "Not enough cash! A blob costs " .. NumberFormat.Money(price) .. "."
	end

	local speciesId = SpawnConfig.RollSpecies(rng)
	local record, problem = BlobService.SpawnBlob(player, speciesId)
	if not record then
		CurrencyService.Add(player, price) -- refund
		return false, problem
	end
	local species = RecipeBook.GetSpecies(speciesId)
	if species then
		notify(player, "You bought a " .. species.Name .. "! " .. species.Emoji, BlobConfig.Rarities[species.Rarity].Color)
	end
	return true, nil
end

local function tryBuy(player: Player)
	local ok, problem = ShopService.BuyBlob(player)
	if not ok and problem then
		notify(player, problem, RED)
	end
end

local function setUpPad(plot: Model)
	local pad = plot:FindFirstChild("BuyButton")
	if not (pad and pad:IsA("BasePart")) or pad:FindFirstChild("BuyPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BuyPrompt"
	prompt.ActionText = "Buy Blob"
	prompt.ObjectText = NumberFormat.Money(EconomyConfig.BlobPrice)
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = pad
	prompt.Triggered:Connect(function(player)
		if PlotService.GetPlot(player) ~= plot then
			notify(player, "This isn't your plot! Use the pad on your own plot.", RED)
			return
		end
		tryBuy(player)
	end)
end

function ShopService.Init()
	for _, plot in PlotService.GetAllPlots() do
		setUpPad(plot)
	end
	BuyBlobRemote.OnServerEvent:Connect(tryBuy)
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return ShopService
