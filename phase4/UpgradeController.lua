-- UpgradeController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > UpgradeController
-- The UPGRADES window (see UpgradeConfig). Opens from the button on the
-- left panel or the gold pad on your plot. Also applies your Collect Range
-- upgrade to the Collect prompts on wild blobs.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))
local NumberFormat = require(Shared:WaitForChild("Modules"):WaitForChild("NumberFormat"))
local BuyUpgradeRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BuyUpgrade") :: RemoteFunction

local NotificationController = require(script.Parent:WaitForChild("NotificationController"))

local UpgradeController = {}

local player = Players.LocalPlayer
local FONT = Enum.Font.FredokaOne
local DARK = Color3.fromRGB(25, 25, 35)
local ROW_HEIGHT = 64

local window: Frame? = nil
local rows: { [string]: { Info: TextLabel, Button: TextButton } } = {}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = DARK
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = parent
end

local function text(parent: Instance, value: string, pos: UDim2, size: UDim2, textSize: number, color: Color3, align: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size
	l.Font = FONT
	l.TextSize = textSize
	l.TextColor3 = color
	l.TextXAlignment = align or Enum.TextXAlignment.Center
	l.Text = value
	stroke(l, 2)
	l.Parent = parent
	return l
end

local function formatValue(upgrade: UpgradeConfig.Upgrade, value: number): string
	return (if value % 1 == 0 then tostring(value) else string.format("%.2f", value):gsub("0+$", "")) .. upgrade.Unit
end

local function refreshRow(upgrade: UpgradeConfig.Upgrade)
	local row = rows[upgrade.Id]
	if not row then
		return
	end
	local level = player:GetAttribute("Upgrade_" .. upgrade.Id)
	level = if type(level) == "number" then level else 1
	local current = UpgradeConfig.GetValue(upgrade.Id, level)
	local cost = UpgradeConfig.GetCost(upgrade.Id, level)
	if cost then
		row.Info.Text = string.format("Lv %d/%d   %s → %s", level, #upgrade.Values, formatValue(upgrade, current), formatValue(upgrade, UpgradeConfig.GetValue(upgrade.Id, level + 1)))
		row.Button.Text = NumberFormat.Money(cost)
		local cash = player:GetAttribute("Cash")
		local affordable = type(cash) == "number" and cash >= cost
		row.Button.BackgroundColor3 = if affordable then Color3.fromRGB(60, 190, 90) else Color3.fromRGB(120, 120, 135)
		row.Button.AutoButtonColor = affordable
	else
		row.Info.Text = string.format("Lv %d/%d   %s", level, #upgrade.Values, formatValue(upgrade, current))
		row.Button.Text = "MAX"
		row.Button.BackgroundColor3 = Color3.fromRGB(240, 170, 40)
		row.Button.AutoButtonColor = false
	end
end

local function refreshAll()
	for _, upgrade in UpgradeConfig.List do
		refreshRow(upgrade)
	end
end

function UpgradeController.Open()
	if window then
		refreshAll()
		window.Visible = true
	end
end

function UpgradeController.Close()
	if window then
		window.Visible = false
	end
end

function UpgradeController.Toggle()
	if window then
		if window.Visible then
			UpgradeController.Close()
		else
			UpgradeController.Open()
		end
	end
end

-- Collect Range: wild blob prompts work from further away for this player
local function applyCollectRange()
	local range = player:GetAttribute("CollectRange")
	if type(range) ~= "number" then
		return
	end
	local map = workspace:FindFirstChild("Map")
	local wild = map and map:FindFirstChild("WildBlobs")
	if wild then
		for _, prompt in wild:GetDescendants() do
			if prompt:IsA("ProximityPrompt") and prompt.Name == "CollectPrompt" then
				prompt.MaxActivationDistance = range
			end
		end
	end
end

function UpgradeController.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Upgrades"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")

	local list = UpgradeConfig.List
	local frame = Instance.new("Frame")
	frame.Name = "Window"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.47)
	frame.Size = UDim2.fromOffset(460, 62 + #list * (ROW_HEIGHT + 8) + 8)
	frame.BackgroundColor3 = Color3.fromRGB(40, 35, 65)
	frame.Visible = false
	corner(frame, 18)
	stroke(frame, 4)
	frame.Parent = gui
	window = frame

	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local function rescale()
		local camera = workspace.CurrentCamera
		local size = if camera then camera.ViewportSize else Vector2.new(1000, 800)
		scale.Scale = math.clamp(math.min((size.X - 20) / 480, (size.Y - 40) / frame.Size.Y.Offset), 0.5, 1)
	end
	rescale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end

	text(frame, "⬆️ UPGRADES", UDim2.fromOffset(0, 12), UDim2.new(1, 0, 0, 34), 28, Color3.fromRGB(255, 220, 120))

	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -10, 0, 10)
	close.Size = UDim2.fromOffset(36, 36)
	close.BackgroundColor3 = Color3.fromRGB(230, 80, 80)
	close.Font = FONT
	close.TextSize = 22
	close.TextColor3 = Color3.new(1, 1, 1)
	close.Text = "X"
	corner(close, 10)
	stroke(close, 2)
	close.Parent = frame
	close.Activated:Connect(UpgradeController.Close)

	local busy = false
	for index, upgrade in list do
		local row = Instance.new("Frame")
		row.Name = upgrade.Id
		row.Position = UDim2.fromOffset(12, 58 + (index - 1) * (ROW_HEIGHT + 8))
		row.Size = UDim2.new(1, -24, 0, ROW_HEIGHT)
		row.BackgroundColor3 = Color3.fromRGB(60, 55, 90)
		corner(row, 12)
		row.Parent = frame

		text(row, upgrade.Icon .. " " .. upgrade.Name, UDim2.fromOffset(12, 4), UDim2.new(1, -150, 0, 24), 20, Color3.new(1, 1, 1), Enum.TextXAlignment.Left)
		local info = text(row, "", UDim2.fromOffset(12, 28), UDim2.new(1, -150, 0, 18), 15, Color3.fromRGB(200, 255, 200), Enum.TextXAlignment.Left)
		text(row, upgrade.Description, UDim2.fromOffset(12, 45), UDim2.new(1, -150, 0, 15), 12, Color3.fromRGB(200, 200, 220), Enum.TextXAlignment.Left)

		local button = Instance.new("TextButton")
		button.Name = "Buy"
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -10, 0.5, 0)
		button.Size = UDim2.fromOffset(120, 44)
		button.Font = FONT
		button.TextSize = 22
		button.TextColor3 = Color3.new(1, 1, 1)
		corner(button, 12)
		stroke(button, 2)
		button.Parent = row
		button.Activated:Connect(function()
			if busy then
				return
			end
			busy = true
			local ok, result = pcall(BuyUpgradeRemote.InvokeServer, BuyUpgradeRemote, upgrade.Id)
			busy = false
			if not ok or type(result) ~= "table" then
				NotificationController.Show("Couldn't buy that. Try again.", Color3.fromRGB(255, 120, 120))
			elseif not result.Ok and result.Reason then
				NotificationController.Show(tostring(result.Reason), Color3.fromRGB(255, 120, 120))
			end
			refreshAll()
		end)
		rows[upgrade.Id] = { Info = info, Button = button }
		player:GetAttributeChangedSignal("Upgrade_" .. upgrade.Id):Connect(function()
			refreshRow(upgrade)
		end)
	end
	refreshAll()
	player:GetAttributeChangedSignal("Cash"):Connect(function()
		if frame.Visible then
			refreshAll()
		end
	end)

	-- The gold pad on your own plot opens the window
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name ~= "UpgradesPrompt" then
			return
		end
		local plot = prompt:FindFirstAncestorOfClass("Model")
		if plot and plot:GetAttribute("OwnerUserId") == player.UserId then
			UpgradeController.Open()
		end
	end)

	-- Collect Range
	applyCollectRange()
	player:GetAttributeChangedSignal("CollectRange"):Connect(applyCollectRange)
	task.spawn(function()
		local map = workspace:WaitForChild("Map")
		local wild = map:WaitForChild("WildBlobs", 30)
		if wild then
			applyCollectRange()
			wild.DescendantAdded:Connect(function(descendant)
				if descendant:IsA("ProximityPrompt") and descendant.Name == "CollectPrompt" then
					local range = player:GetAttribute("CollectRange")
					if type(range) == "number" then
						descendant.MaxActivationDistance = range
					end
				end
			end)
		end
	end)
end

return UpgradeController
