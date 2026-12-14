-- BlobAnimator (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > BlobAnimator
-- Makes every blob near the camera gently bounce and sway. Also runs the
-- Rainbow and Glitched mutation effects. Runs only on
-- each player's own computer, so it costs the server nothing.

local RunService = game:GetService("RunService")

local BlobAnimator = {}

local MAX_DISTANCE = 140 -- blobs further away than this stay still
local BOUNCE_HEIGHT = 0.5
local BOUNCE_SPEED = 2.4

local blobs: { [Model]: number } = {} -- model -> random phase so blobs don't bounce in sync

local function track(instance: Instance)
	if instance:IsA("Model") and instance:GetAttribute("BlobId") then
		blobs[instance] = math.random() * math.pi * 2
	end
end

local function untrack(instance: Instance)
	blobs[instance :: Model] = nil
end

local function step()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local camPos = camera.CFrame.Position
	local t = os.clock()
	local rainbow = Color3.fromHSV((t * 0.15) % 1, 0.55, 1)

	for model, phase in blobs do
		local base = model:GetAttribute("BaseCFrame")
		local body = model.PrimaryPart
		if typeof(base) ~= "CFrame" or not body then
			continue
		end
		if (base.Position - camPos).Magnitude > MAX_DISTANCE then
			continue
		end
		local wave = t * BOUNCE_SPEED + phase
		local hop = math.abs(math.sin(wave)) * BOUNCE_HEIGHT
		local sway = math.sin(wave * 0.5) * math.rad(6)
		model:PivotTo(base * CFrame.new(0, hop, 0) * CFrame.Angles(0, sway, 0))

		if model:GetAttribute("Rainbow") then
			body.Color = rainbow
		end
		if model:GetAttribute("Glitch") then
			body.Transparency = if math.random() < 0.04 then 0.6 else 0
		end
	end
end

function BlobAnimator.Start()
	local map = workspace:WaitForChild("Map")
	-- Blobs on plots, and wild blobs around the island
	for _, container in { map:WaitForChild("Plots"), map:WaitForChild("WildBlobs") } do
		for _, descendant in container:GetDescendants() do
			track(descendant)
		end
		container.DescendantAdded:Connect(track)
		container.DescendantRemoving:Connect(untrack)
		-- Blob attributes can arrive a moment after the model itself
		container.DescendantAdded:Connect(function(instance)
			if instance:IsA("Model") and not instance:GetAttribute("BlobId") then
				instance:GetAttributeChangedSignal("BlobId"):Once(function()
					track(instance)
				end)
			end
		end)
	end
	RunService.RenderStepped:Connect(step)
end

return BlobAnimator
