-- ClientMain (LocalScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > ClientMain
-- Starts every client controller. Later phases add the UIController here.

local Controllers = script.Parent:WaitForChild("Controllers")
local BlobAnimator = require(Controllers:WaitForChild("BlobAnimator"))
local NotificationController = require(Controllers:WaitForChild("NotificationController"))
local HudController = require(Controllers:WaitForChild("HudController"))
local FusionController = require(Controllers:WaitForChild("FusionController"))
local UpgradeController = require(Controllers:WaitForChild("UpgradeController"))
local BiomeController = require(Controllers:WaitForChild("BiomeController"))
local WeatherController = require(Controllers:WaitForChild("WeatherController"))
local NurseryController = require(Controllers:WaitForChild("NurseryController"))
local MeadowsController = require(Controllers:WaitForChild("MeadowsController"))

NotificationController.Start()
BlobAnimator.Start()
UpgradeController.Start()
HudController.Start()
FusionController.Start()
BiomeController.Start()
WeatherController.Start()
NurseryController.Start()
MeadowsController.Start()

print("[Merge a Blob] Client ready (Blob Island).")
