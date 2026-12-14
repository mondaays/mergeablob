-- MeadowsController (ModuleScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > Controllers > MeadowsController
-- The buildings around the Blob Meadows plaza: the Blob Nursery hut opens
-- the Nursery, the Upgrade Shop opens Upgrades and the Fusion Lab dome
-- explains fusing. (The prompts are built by the island MeadowsBuilder.)

local ProximityPromptService = game:GetService("ProximityPromptService")

local Controllers = script.Parent
local NotificationController = require(Controllers:WaitForChild("NotificationController"))
local NurseryController = require(Controllers:WaitForChild("NurseryController"))
local UpgradeController = require(Controllers:WaitForChild("UpgradeController"))

local MeadowsController = {}

local LAB_COLOUR = Color3.fromRGB(200, 170, 255)

function MeadowsController.Start()
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == "NurseryPrompt" then
			NurseryController.Open()
		elseif prompt.Name == "UpgradeShopPrompt" then
			UpgradeController.Open()
		elseif prompt.Name == "FusionLabPrompt" then
			NotificationController.Show("🧪 Tap two different blobs on your plot, then press FUSE! in the Fusion Lab panel.", LAB_COLOUR)
			task.delay(2.5, function()
				NotificationController.Show("🧬 Some hybrids fuse again into rare Generation 3, 4 and 5 blobs. Experiment!", LAB_COLOUR)
			end)
		end
	end)
end

return MeadowsController
