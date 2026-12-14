-- ClientMain (LocalScript)
-- Location: StarterPlayer > StarterPlayerScripts > Client > ClientMain
-- Phase 1 version: confirms the client can read the shared configs.
-- Later phases start the UIController and other client controllers from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlobConfig = require(Shared:WaitForChild("BlobConfig"))

print("[Merge a Blob] Client ready. It can see " .. #BlobConfig.Foundations .. " foundation species.")
