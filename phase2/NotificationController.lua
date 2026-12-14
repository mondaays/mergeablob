-- NotificationController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > NotificationController
-- Shows short messages at the top of the screen when the server sends them
-- through ReplicatedStorage > Remotes > Notify. Phase 4 restyles this.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local NotificationController = {}

local MAX_VISIBLE = 4
local SHOW_SECONDS = 3.5

local holder: Frame

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Notifications"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	holder = Instance.new("Frame")
	holder.Name = "Holder"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position = UDim2.new(0.5, 0, 0, 12)
	holder.Size = UDim2.new(0.9, 0, 0.4, 0)
	holder.Parent = gui

	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = Vector2.new(520, math.huge)
	constraint.Parent = holder

	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = holder
end

function NotificationController.Show(text: string, color: Color3?)
	if not holder then
		return
	end
	local toasts = {}
	for _, child in holder:GetChildren() do
		if child:IsA("TextLabel") then
			table.insert(toasts, child)
		end
	end
	if #toasts >= MAX_VISIBLE then
		toasts[1]:Destroy()
	end

	local toast = Instance.new("TextLabel")
	toast.Name = "Toast"
	toast.LayoutOrder = math.floor(os.clock() * 1000)
	toast.Size = UDim2.new(1, 0, 0, 44)
	toast.BackgroundColor3 = Color3.fromRGB(30, 30, 45)
	toast.BackgroundTransparency = 0.15
	toast.Font = Enum.Font.FredokaOne
	toast.TextScaled = true
	toast.Text = text
	toast.TextColor3 = color or Color3.new(1, 1, 1)
	toast.TextTransparency = 1

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = toast
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingBottom = UDim.new(0, 6)
	padding.Parent = toast
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = toast.TextColor3
	stroke.Thickness = 2
	stroke.Parent = toast

	toast.Parent = holder
	TweenService:Create(toast, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()
	task.delay(SHOW_SECONDS, function()
		if toast.Parent then
			local fade = TweenService:Create(toast, TweenInfo.new(0.4), { TextTransparency = 1, BackgroundTransparency = 1 })
			fade:Play()
			fade.Completed:Wait()
			toast:Destroy()
		end
	end)
end

function NotificationController.Start()
	build()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Notify") :: RemoteEvent
	remote.OnClientEvent:Connect(function(text, color)
		if type(text) == "string" then
			NotificationController.Show(text, if typeof(color) == "Color3" then color else nil)
		end
	end)
end

return NotificationController
