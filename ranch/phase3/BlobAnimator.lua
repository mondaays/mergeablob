-- BlobAnimator (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > BlobAnimator
-- Brings blobs to life on each player's own computer (costs the server nothing).
--   Ranch blobs (Ranch Phase 2) wander around their pen, hop, glide or float
--   by species, face where they go, blink, and curl up asleep with 💤 when the
--   server says State = "Sleep".
--   Wild blobs bounce and sway on the spot as before.
-- Also runs the Rainbow and Glitched mutation effects.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HabitatConfig = require(Shared:WaitForChild("HabitatConfig"))
local SpeciesConfig = require(Shared:WaitForChild("SpeciesConfig"))

local BlobAnimator = {}

local MAX_DISTANCE = 140 -- blobs further away than this stay still
local BOUNCE_HEIGHT = 0.5
local BOUNCE_SPEED = 2.4
local EDGE_MARGIN_X = 3
local EDGE_MARGIN_Z = 2.5

type RanchState = {
	Plot: Model,
	Pos: Vector3,
	Target: Vector3?,
	WaitUntil: number,
	Yaw: number,
	Move: any,
	Mood: any,
	Eyes: { BasePart },
	NextBlink: number,
	BlinkUntil: number,
	Zzz: BillboardGui?,
	Moving: boolean,
	Phase: number,
}

local wild: { [Model]: number } = {} -- model -> random phase
local ranch: { [Model]: RanchState } = {}
local random = Random.new()

local function yawOf(cf: CFrame): number
	local look = cf.LookVector
	return math.atan2(-look.X, -look.Z)
end

local function isRanchBlob(model: Model): (boolean, Model?)
	local folder = model.Parent
	local plot = folder and folder.Parent
	if folder and folder.Name == "Blobs" and plot and plot:IsA("Model") and plot:GetAttribute("PlotId") then
		return true, plot :: Model
	end
	return false, nil
end

local function resetToBase(model: Model, state: RanchState)
	local base = model:GetAttribute("BaseCFrame")
	if typeof(base) == "CFrame" then
		state.Pos = base.Position + Vector3.new(0, HabitatConfig.BlobLift, 0)
		state.Yaw = yawOf(base)
		state.Target = nil
		state.WaitUntil = os.clock() + random:NextNumber(0.5, 3)
	end
end

local function track(instance: Instance)
	if not (instance:IsA("Model") and instance:GetAttribute("BlobId")) then
		return
	end
	local model = instance :: Model
	if ranch[model] or wild[model] then
		return
	end
	local isRanch, plot = isRanchBlob(model)
	if not isRanch then
		wild[model] = random:NextNumber(0, math.pi * 2)
		return
	end
	local move, mood = SpeciesConfig.GetMotion(model:GetAttribute("Species") or "basic")
	local eyes = {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and (child.Name == "Pupil" or child.Name == "Shine" or child.Name == "EyeWhite") then
			table.insert(eyes, child)
		end
	end
	local state: RanchState = {
		Plot = plot :: Model,
		Pos = Vector3.zero,
		Target = nil,
		WaitUntil = 0,
		Yaw = 0,
		Move = move,
		Mood = mood,
		Eyes = eyes,
		NextBlink = os.clock() + random:NextNumber(1, 5),
		BlinkUntil = 0,
		Zzz = nil,
		Moving = false,
		Phase = random:NextNumber(0, math.pi * 2),
	}
	resetToBase(model, state)
	ranch[model] = state
	-- Ranch Phase 3: a blob fired from the Blaster starts where it landed
	local function landAt()
		local spot = model:GetAttribute("SpawnAt")
		local s = ranch[model]
		if s and typeof(spot) == "Vector3" then
			s.Pos = Vector3.new(spot.X, s.Pos.Y, spot.Z)
			s.Target = nil
		end
	end
	landAt()
	model:GetAttributeChangedSignal("SpawnAt"):Connect(landAt)
	-- The server moves a blob to another slot (auto-sort): start again there
	model:GetAttributeChangedSignal("BaseCFrame"):Connect(function()
		local s = ranch[model]
		if s then
			resetToBase(model, s)
		end
	end)
end

local function untrack(instance: Instance)
	wild[instance :: Model] = nil
	local state = ranch[instance :: Model]
	if state and state.Zzz then
		state.Zzz:Destroy()
	end
	ranch[instance :: Model] = nil
end

-- A random point inside the blob's pen, at the blob's own height
local function randomPenPoint(model: Model, state: RanchState): Vector3
	local slotIndex = model:GetAttribute("SlotIndex") or 1
	local centre, size = HabitatConfig.PenRect(HabitatConfig.PenOfSlot(slotIndex))
	local x = centre.X + random:NextNumber(-size.X / 2 + EDGE_MARGIN_X, size.X / 2 - EDGE_MARGIN_X)
	local z = centre.Z + random:NextNumber(-size.Y / 2 + EDGE_MARGIN_Z, size.Y / 2 - EDGE_MARGIN_Z)
	local world = state.Plot:GetPivot():PointToWorldSpace(Vector3.new(x, 0, z))
	return Vector3.new(world.X, state.Pos.Y, world.Z)
end

local function setEyes(state: RanchState, closed: boolean)
	for _, eye in state.Eyes do
		eye.LocalTransparencyModifier = if closed then 1 else 0
	end
end

local function setZzz(model: Model, state: RanchState, on: boolean)
	if on and not state.Zzz then
		local gui = Instance.new("BillboardGui")
		gui.Name = "Zzz"
		gui.Size = UDim2.fromOffset(40, 40)
		gui.StudsOffset = Vector3.new(1.5, 3, 0)
		gui.MaxDistance = 80
		gui.Adornee = model.PrimaryPart
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.TextScaled = true
		label.Text = "💤"
		label.Parent = gui
		gui.Parent = model
		state.Zzz = gui
	elseif not on and state.Zzz then
		state.Zzz:Destroy()
		state.Zzz = nil
	end
end

local function stepRanch(model: Model, state: RanchState, now: number, dt: number, wave: number)
	local asleep = model:GetAttribute("State") == "Sleep"
	local move, mood = state.Move, state.Mood
	local hop = 0
	local tilt = 0

	if asleep then
		state.Target = nil
		state.Moving = false
		tilt = math.rad(18)
		hop = math.sin(now * 1.2 + wave) * 0.06 -- slow breathing
	else
		if not state.Target and now >= state.WaitUntil then
			if random:NextNumber() < mood.Wander then
				state.Target = randomPenPoint(model, state)
			else
				state.WaitUntil = now + random:NextNumber(2, 4.5)
			end
		end
		local target = state.Target
		if target then
			local offset = target - state.Pos
			local flat = Vector3.new(offset.X, 0, offset.Z)
			local distance = flat.Magnitude
			local speed = move.Speed * mood.Speed
			if distance < 0.3 then
				state.Target = nil
				state.Moving = false
				state.WaitUntil = now + random:NextNumber(1.5, 5) / mood.Wander
			else
				local stepLength = math.min(distance, speed * dt)
				state.Pos += flat.Unit * stepLength
				state.Moving = true
				-- turn smoothly toward where it is going
				local want = math.atan2(-flat.X, -flat.Z)
				local diff = (want - state.Yaw + math.pi) % (math.pi * 2) - math.pi
				state.Yaw += diff * math.min(1, dt * 8)
			end
		end
		if state.Moving then
			hop = math.abs(math.sin(now * move.HopRate * math.pi + wave)) * move.HopHeight
		else
			hop = math.abs(math.sin(now * BOUNCE_SPEED + wave)) * 0.25
		end
	end
	if move.Hover then
		hop += move.Hover + math.sin(now * 1.5 + wave) * 0.3
	end

	-- Blinking (and closed eyes while asleep)
	if not asleep and now >= state.NextBlink then
		state.BlinkUntil = now + 0.13
		state.NextBlink = now + random:NextNumber(2.5, 6)
	end
	setEyes(state, asleep or now < state.BlinkUntil)
	setZzz(model, state, asleep)

	model:PivotTo(CFrame.new(state.Pos + Vector3.new(0, hop, 0)) * CFrame.Angles(0, state.Yaw, 0) * CFrame.Angles(0, 0, tilt))
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local camPos = camera.CFrame.Position
	local now = os.clock()
	local rainbow = Color3.fromHSV((now * 0.15) % 1, 0.55, 1)
	dt = math.min(dt, 0.1)

	local function effects(model: Model, body: BasePart)
		if model:GetAttribute("Rainbow") then
			body.Color = rainbow
		end
		if model:GetAttribute("Glitch") then
			body.Transparency = if random:NextNumber() < 0.04 then 0.6 else 0
		end
	end

	for model, phase in wild do
		local base = model:GetAttribute("BaseCFrame")
		local body = model.PrimaryPart
		if typeof(base) ~= "CFrame" or not body or model:GetAttribute("BeingSucked") then
			continue
		end
		if (base.Position - camPos).Magnitude > MAX_DISTANCE then
			continue
		end
		local wave = now * BOUNCE_SPEED + phase
		local hop = math.abs(math.sin(wave)) * BOUNCE_HEIGHT
		local sway = math.sin(wave * 0.5) * math.rad(6)
		model:PivotTo(base * CFrame.new(0, hop, 0) * CFrame.Angles(0, sway, 0))
		effects(model, body)
	end

	for model, state in ranch do
		local body = model.PrimaryPart
		if not body or (state.Pos - camPos).Magnitude > MAX_DISTANCE then
			continue
		end
		stepRanch(model, state, now, dt, state.Phase)
		effects(model, body)
	end
end

function BlobAnimator.Start()
	local map = workspace:WaitForChild("Map")
	-- Blobs on plots, and wild blobs around the island
	for _, container in { map:WaitForChild("Plots"), map:WaitForChild("WildBlobs") } do
		for _, descendant in container:GetDescendants() do
			track(descendant)
		end
		container.DescendantAdded:Connect(function(instance)
			if not instance:IsA("Model") then
				return
			end
			if instance:GetAttribute("BlobId") then
				track(instance)
			else
				-- Blob attributes can arrive a moment after the model itself
				instance:GetAttributeChangedSignal("BlobId"):Once(function()
					track(instance)
				end)
			end
		end)
		container.DescendantRemoving:Connect(untrack)
	end
	RunService.RenderStepped:Connect(step)
end

return BlobAnimator
