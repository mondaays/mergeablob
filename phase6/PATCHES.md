# Phase 6 patches

Each pair: `old` occurs exactly once in the newest copy. Full patched copies are in this folder.

## GameServer.server.lua (base: phase5)

OLD
```lua
local BiomeService = require(Services:WaitForChild("BiomeService"))
```
NEW
```lua
local BiomeService = require(Services:WaitForChild("BiomeService"))
local NurseryService = require(Services:WaitForChild("NurseryService"))
```

OLD
```lua
FusionService.Init()
```
NEW
```lua
FusionService.Init()
NurseryService.Init()
```

OLD
```lua
	DiscoveryService.InitPlayer(player)
```
NEW
```lua
	DiscoveryService.InitPlayer(player)
	NurseryService.InitPlayer(player) -- Phase 7 passes in saved breedings
```

OLD
```lua
	BiomeService.ClearPlayer(player)
```
NEW
```lua
	BiomeService.ClearPlayer(player)
	NurseryService.ClearPlayer(player)
```

## ClientMain.client.lua (base: phase5)

OLD
```lua
local BiomeController = require(Controllers:WaitForChild("BiomeController"))
```
NEW
```lua
local BiomeController = require(Controllers:WaitForChild("BiomeController"))
local NurseryController = require(Controllers:WaitForChild("NurseryController"))
```

OLD
```lua
BiomeController.Start()
```
NEW
```lua
BiomeController.Start()
NurseryController.Start()
```

## HudController.lua (base: phase4)

OLD
```lua
local UpgradeController = require(script.Parent:WaitForChild("UpgradeController"))
```
NEW
```lua
local UpgradeController = require(script.Parent:WaitForChild("UpgradeController"))
local NurseryController = require(script.Parent:WaitForChild("NurseryController"))
```

OLD
```lua
panel.Size = UDim2.fromOffset(230, 198)```
NEW
```lua
panel.Size = UDim2.fromOffset(230, 248)```

OLD
```lua
	buy.Activated:Connect(UpgradeController.Toggle)
```
NEW
```lua
	buy.Activated:Connect(UpgradeController.Toggle)

	local nursery = Instance.new("TextButton")
	nursery.Name = "Nursery"
	nursery.Position = UDim2.new(0, 12, 0, 194)
	nursery.Size = UDim2.new(1, -24, 0, 44)
	nursery.BackgroundColor3 = Color3.fromRGB(110, 200, 150)
	nursery.Font = FONT
	nursery.TextSize = 22
	nursery.TextColor3 = Color3.new(1, 1, 1)
	nursery.Text = "🥚 NURSERY"
	nursery.AutoButtonColor = true
	corner(nursery, 12)
	stroke(nursery, 2)
	nursery.Parent = panel
	nursery.Activated:Connect(NurseryController.Toggle)
```

