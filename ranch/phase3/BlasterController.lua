-- BlasterController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > BlasterController
-- Ranch Phase 3: drives the Blob Blaster tool on this player's computer.
--   Equip it (hotbar 1). Hold the mouse button, or the SUCK button, to pull
--   in wild blobs you aim at. Press F, or the FIRE button, to shoot the next
--   tank blob into the ranch pen you aim at. UNLOAD empties the tank at home.
-- The server (CaptureService) checks every catch and shot; this script only
-- aims and plays the effects.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlasterConfig = require(Shared:WaitForChild("BlasterConfig"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SuckRemote = Remotes:WaitForChild("BlasterSuck") :: RemoteFunction
local FireRemote = Remotes:WaitForChild("BlasterFire") :: RemoteFunction
local UnloadRemote = Remotes:WaitForChild("BlasterUnload") :: RemoteFunction

local player = Players.LocalPlayer

local BlasterController = {}

local TOOL_NAME = "BlobBlaster"
local FONT = Enum.Font.FredokaOne

local tool: Tool? = nil
local equipped = false
local sucking = false
local firing = false
local lastSuck = 0
local lastFire = 0
local pulling: { [Model]: boolean } = {}

local gui: ScreenGui
local tankLabel: TextLabel
local hintLabel: TextLabel
local beam: Part

----------------------------------------------------------------------
-- Aiming
----------------------------------------------------------------------

local function rootPart(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function muzzlePosition(): Vector3?
	local handle = tool and tool:FindFirstChild("Handle")
	local muzzle = handle and handle:FindFirstChild("Muzzle")
	if muzzle and muzzle:IsA("Attachment") then
		return muzzle.WorldPosition
	end
	local root = rootPart()
	return root and root.Position
end

-- Ray from the camera through the mouse (desktop) or the screen centre (touch)
local function aimRay(): Ray
	local camera = workspace.CurrentCamera
	local touchOnly = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
	local point = if touchOnly then camera.ViewportSize / 2 else UserInputService:GetMouseLocation()
	return camera:ViewportPointToRay(point.X, point.Y)
end

local function aimPoint(): Vector3
	local ray = aimRay()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character, beam }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	return if hit then hit.Position else ray.Origin + ray.Direction * 300
end

----------------------------------------------------------------------
-- Effects
----------------------------------------------------------------------

local function showBeam(on: boolean)
	if not on then
		beam.Parent = nil
		return
	end
	local from = muzzlePosition()
	if not from then
		return
	end
	local range = BlasterConfig.GetRange(player:GetAttribute("CollectRange"))
	local direction = (aimPoint() - from)
	if direction.Magnitude < 0.1 then
		return
	end
	local length = math.min(direction.Magnitude, range)
	beam.Size = Vector3.new(length, 2.2 + math.sin(os.clock() * 12) * 0.3, 2.2)
	beam.CFrame = CFrame.lookAt(from, from + direction) * CFrame.new(0, 0, -length / 2) * CFrame.Angles(0, math.rad(90), 0)
	beam.Parent = workspace
end

local function pullIn(model: Model)
	pulling[model] = true
	model:SetAttribute("BeingSucked", true) -- BlobAnimator leaves it alone (local only)
	local start = model:GetPivot()
	local startTime = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = math.min(1, (os.clock() - startTime) / BlasterConfig.PullTime)
		local target = muzzlePosition() or start.Position
		if model.Parent then
			pcall(function()
				model:ScaleTo(math.max(0.25, 1 - t * 0.75))
			end)
			model:PivotTo(CFrame.new(start.Position:Lerp(target, t * t)) * start.Rotation)
		end
		if t >= 1 then
			connection:Disconnect()
		end
	end)
	task.spawn(function()
		local ok, caught = pcall(function()
			return SuckRemote:InvokeServer(model)
		end)
		task.wait(BlasterConfig.PullTime)
		if not (ok and caught) and model.Parent then
			-- not caught (tank full, locked biome...): put it back
			pcall(function()
				model:ScaleTo(1)
			end)
			model:SetAttribute("BeingSucked", nil)
		end
		pulling[model] = nil
	end)
end

local function shootBall(from: Vector3, to: Vector3)
	local ball = Instance.new("Part")
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(1.6, 1.6, 1.6)
	ball.Color = Color3.fromRGB(120, 230, 140)
	ball.Material = Enum.Material.Neon
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.Position = from
	ball.Parent = workspace
	local tween = TweenService:Create(ball, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = to, Size = Vector3.new(0.6, 0.6, 0.6) })
	tween:Play()
	tween.Completed:Once(function()
		ball:Destroy()
	end)
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxasset://sounds/swoosh.wav"
	sound.Volume = 0.6
	sound.PlayOnRemove = true
	sound.Parent = workspace.CurrentCamera
	sound:Destroy()
end

----------------------------------------------------------------------
-- Actions
----------------------------------------------------------------------

local function findTarget(): Model?
	local root = rootPart()
	local folder = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("WildBlobs")
	if not (root and folder) then
		return nil
	end
	local range = BlasterConfig.GetRange(player:GetAttribute("CollectRange"))
	local from = muzzlePosition() or root.Position
	local aimDirection = (aimPoint() - from).Unit
	local cosLimit = math.cos(math.rad(BlasterConfig.ConeAngle))
	local best, bestDistance = nil, math.huge
	for _, model in folder:GetChildren() do
		if not model:IsA("Model") or pulling[model] then
			continue
		end
		local base = model:GetAttribute("BaseCFrame")
		if typeof(base) ~= "CFrame" then
			continue
		end
		local offset = base.Position - from
		local distance = offset.Magnitude
		if distance <= range and distance < bestDistance and (distance < 6 or offset.Unit:Dot(aimDirection) >= cosLimit) then
			best, bestDistance = model, distance
		end
	end
	return best
end

local function trySuck()
	local now = os.clock()
	if now - lastSuck < BlasterConfig.SuckInterval then
		return
	end
	local count, capacity = player:GetAttribute("BackpackCount") or 0, player:GetAttribute("BackpackCapacity") or 3
	if count >= capacity then
		return
	end
	local target = findTarget()
	if target then
		lastSuck = now
		pullIn(target)
	end
end

local function tryFire()
	local now = os.clock()
	if now - lastFire < BlasterConfig.FireInterval then
		return
	end
	lastFire = now
	local from = muzzlePosition()
	local aim = aimPoint()
	task.spawn(function()
		local ok, fired, message, landing = pcall(function()
			return FireRemote:InvokeServer(aim)
		end)
		if ok and fired and typeof(landing) == "Vector3" and from then
			shootBall(from, landing)
		elseif ok and type(message) == "string" then
			hintLabel.Text = message
		end
	end)
end

----------------------------------------------------------------------
-- UI
----------------------------------------------------------------------

local function makeButton(text: string, colour: Color3, position: UDim2): TextButton
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(92, 92)
	b.Position = position
	b.AnchorPoint = Vector2.new(1, 1)
	b.BackgroundColor3 = colour
	b.Font = FONT
	b.TextSize = 18
	b.TextColor3 = Color3.new(1, 1, 1)
	b.TextWrapped = true
	b.Text = text
	b.Parent = gui
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = b
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(25, 25, 35)
	stroke.Parent = b
	return b
end

local function refreshTank()
	local count, capacity = player:GetAttribute("BackpackCount") or 0, player:GetAttribute("BackpackCapacity") or 3
	local nextBlob = player:GetAttribute("TankNext")
	tankLabel.Text = string.format("🌀 Tank %d / %d%s", count, capacity, if type(nextBlob) == "string" and nextBlob ~= "" then "  ·  Next: " .. nextBlob else "")
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "BlasterGui"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.DisplayOrder = 12
	gui.Parent = player:WaitForChild("PlayerGui")

	tankLabel = Instance.new("TextLabel")
	tankLabel.AnchorPoint = Vector2.new(0.5, 1)
	tankLabel.Position = UDim2.new(0.5, 0, 1, -206)
	tankLabel.Size = UDim2.fromOffset(460, 34)
	tankLabel.BackgroundColor3 = Color3.fromRGB(30, 34, 48)
	tankLabel.BackgroundTransparency = 0.15
	tankLabel.Font = FONT
	tankLabel.TextSize = 20
	tankLabel.TextColor3 = Color3.fromRGB(170, 235, 255)
	tankLabel.Parent = gui
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 12)
	c.Parent = tankLabel

	hintLabel = Instance.new("TextLabel")
	hintLabel.AnchorPoint = Vector2.new(0.5, 1)
	hintLabel.Position = UDim2.new(0.5, 0, 1, -172)
	hintLabel.Size = UDim2.fromOffset(520, 28)
	hintLabel.BackgroundTransparency = 1
	hintLabel.Font = FONT
	hintLabel.TextSize = 16
	hintLabel.TextColor3 = Color3.new(1, 1, 1)
	hintLabel.TextStrokeTransparency = 0.4
	hintLabel.Parent = gui

	local suck = makeButton("🌀\nSUCK", Color3.fromRGB(70, 160, 230), UDim2.new(1, -16, 1, -120))
	local fire = makeButton("💥\nFIRE", Color3.fromRGB(240, 120, 60), UDim2.new(1, -116, 1, -24))
	local unload = makeButton("⬇️\nUNLOAD", Color3.fromRGB(110, 190, 100), UDim2.new(1, -16, 1, -24))
	unload.Size = UDim2.fromOffset(92, 92)
	suck.MouseButton1Down:Connect(function()
		sucking = true
	end)
	suck.MouseButton1Up:Connect(function()
		sucking = false
	end)
	suck.MouseLeave:Connect(function()
		sucking = false
	end)
	fire.MouseButton1Down:Connect(function()
		firing = true
		tryFire()
	end)
	fire.MouseButton1Up:Connect(function()
		firing = false
	end)
	fire.MouseLeave:Connect(function()
		firing = false
	end)
	unload.Activated:Connect(function()
		task.spawn(function()
			pcall(function()
				UnloadRemote:InvokeServer()
			end)
		end)
	end)

	beam = Instance.new("Part")
	beam.Name = "BlasterBeam"
	beam.Shape = Enum.PartType.Cylinder
	beam.Material = Enum.Material.Neon
	beam.Color = Color3.fromRGB(120, 210, 255)
	beam.Transparency = 0.78
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.CastShadow = false

	for _, name in { "BackpackCount", "BackpackCapacity", "TankNext" } do
		player:GetAttributeChangedSignal(name):Connect(refreshTank)
	end
	refreshTank()
end

local function setEquipped(on: boolean)
	equipped = on
	gui.Enabled = on
	if on then
		local touchOnly = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
		hintLabel.Text = if touchOnly then "Aim with the camera · hold SUCK · tap FIRE at a pen" else "Hold click to suck up blobs · F to fire into a pen"
	else
		sucking, firing = false, false
		showBeam(false)
	end
end

local function watchTool(newTool: Instance)
	if not (newTool:IsA("Tool") and newTool.Name == TOOL_NAME) then
		return
	end
	tool = newTool
	newTool.Equipped:Connect(function()
		tool = newTool
		setEquipped(true)
	end)
	newTool.Unequipped:Connect(function()
		setEquipped(false)
	end)
end

local function watchCharacter(character: Model)
	setEquipped(false)
	for _, child in character:GetChildren() do
		watchTool(child)
	end
	local backpack = player:WaitForChild("Backpack")
	for _, child in backpack:GetChildren() do
		watchTool(child)
	end
	backpack.ChildAdded:Connect(watchTool)
end

function BlasterController.Start()
	build()
	if player.Character then
		watchCharacter(player.Character)
	end
	player.CharacterAdded:Connect(watchCharacter)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not equipped or processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			sucking = true
		elseif input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonR2 then
			firing = true
			tryFire()
		elseif input.KeyCode == Enum.KeyCode.ButtonL2 then
			sucking = true
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonL2 then
			sucking = false
		elseif input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonR2 then
			firing = false
		end
	end)

	RunService.RenderStepped:Connect(function()
		if not equipped then
			return
		end
		showBeam(sucking)
		if sucking then
			trySuck()
		end
		if firing then
			tryFire()
		end
	end)
end

return BlasterController
