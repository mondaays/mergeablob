-- MobileLayoutController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > MobileLayoutController
-- Ranch Phase 10: small screens (phones). The side buttons, Blaster buttons
-- and banners are fixed pixel sizes, which crowd a phone screen. This scales
-- them with the screen height and, on short screens, moves the side buttons
-- (📖 🔨 🍎 🏠 🗺️) into one row along the bottom-left so they don't sit on
-- top of the stats panel. Windows (Index, Workshop, ...) already scale.
-- Desktop screens 700+ pixels tall are left exactly as they were.

local Players = game:GetService("Players")

local MobileLayoutController = {}

local player = Players.LocalPlayer

local SIDE_BUTTONS = {
	{ "BlobIndex", "IndexButton" },
	{ "Workshop", "WorkshopButton" },
	{ "FoodGui", "FoodButton" },
	{ "RanchGui", "RanchButton" },
	{ "WorldMap", "TextButton" },
}
-- every unscaled element in these is scaled with the screen
local SCALED_GUIS = { "BlasterGui", "BiomeGui", "WeatherGui" }

local REFERENCE_HEIGHT = 700
local MIN_SCALE = 0.55
local COMPACT_HEIGHT = 520 -- below this the side buttons go into a row

local original: { [GuiObject]: UDim2 } = {}

local function scaleOf(object: GuiObject): UIScale
	local s = object:FindFirstChild("MobileScale")
	if not s then
		s = Instance.new("UIScale")
		s.Name = "MobileScale"
		s.Parent = object
	end
	return s :: UIScale
end

local function remember(object: GuiObject): UDim2
	if not original[object] then
		original[object] = object.Position
	end
	return original[object]
end

local function place(object: GuiObject, position: UDim2, s: number)
	object.Position = position
	scaleOf(object).Scale = s
end

local function scaled(position: UDim2, s: number): UDim2
	return UDim2.new(position.X.Scale, position.X.Offset * s, position.Y.Scale, position.Y.Offset * s)
end

-- testHeight: pretend the screen is this tall (for checking the phone layout in Studio)
function MobileLayoutController.Apply(testHeight: number?)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local height = testHeight or camera.ViewportSize.Y
	local s = math.clamp(height / REFERENCE_HEIGHT, MIN_SCALE, 1)
	local compact = height < COMPACT_HEIGHT
	local gui = player:FindFirstChild("PlayerGui")
	if not gui then
		return
	end
	player:SetAttribute("CompactLayout", compact or nil)

	for i, entry in SIDE_BUTTONS do
		local screen = gui:FindFirstChild(entry[1])
		local button = screen and screen:FindFirstChild(entry[2])
		if button and button:IsA("GuiObject") then
			local home = remember(button)
			if compact then
				place(button, UDim2.new(0, math.floor(12 + (i - 1) * 66 * s), 1, math.floor(-84 * s)), s)
			else
				place(button, scaled(home, s), s)
			end
		end
	end

	for _, name in SCALED_GUIS do
		local screen = gui:FindFirstChild(name)
		if screen then
			for _, child in screen:GetChildren() do
				if child:IsA("GuiObject") and (not child:FindFirstChildOfClass("UIScale") or child:FindFirstChild("MobileScale")) then
					place(child, scaled(remember(child), s), s)
				end
			end
		end
	end

	-- the Fusion Lab bar only scales with screen width; keep it short too
	local fusion = gui:FindFirstChild("FusionLab")
	local panel = fusion and fusion:FindFirstChild("Panel")
	local fusionScale = panel and panel:FindFirstChildOfClass("UIScale")
	if fusionScale and fusionScale.Name ~= "MobileScale" and compact then
		fusionScale.Scale = math.min(fusionScale.Scale, s)
	end
end

function MobileLayoutController.Start()
	local function later()
		task.defer(MobileLayoutController.Apply, nil) -- after the other controllers' own rescale
	end
	task.delay(1, MobileLayoutController.Apply, nil) -- once every controller has built its UI
	task.delay(4, MobileLayoutController.Apply, nil)
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(later)
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		if workspace.CurrentCamera then
			workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(later)
			later()
		end
	end)
end

return MobileLayoutController
