# Phase 10 patches

Each section: base copy is the newest copy before phase 10. Full patched copies are in this folder. Anchors are single lines where possible. A pair is skipped if NEW is already present.


## SpawnConfig.lua (base: phase5/SpawnConfig.lua)

OLD
```lua
function SpawnConfig.RollSpecies(rng: Random?, biomeId: string?): string?
```
NEW
```lua
function SpawnConfig.RollSpecies(rng: Random?, biomeId: string?, weightFn: ((string) -> number)?): string?
```

OLD
```lua
	local entries = SpawnConfig.GetBiomeTable(biomeId or BiomeConfig.Start)
	local roll = random:NextNumber() * 100
	local running = 0
	for _, entry in entries do
		running += entry.Chance

```
NEW
```lua
(see full file: weighted chances, total, roll = NextNumber() * (weightFn and total or 100))
```

Note: the RollSpecies body is replaced as a whole; take it from the full patched copy.


## WildBlobService.lua (base: phase5/WildBlobService.lua)

OLD
```lua
local BiomeService = require(Services:WaitForChild("BiomeService"))
```
NEW
```lua
local BiomeService = require(Services:WaitForChild("BiomeService"))
local WeatherService = require(Services:WaitForChild("WeatherService"))
```

OLD
```lua
SpawnConfig.RollSpecies(rng, biome)
```
NEW
```lua
SpawnConfig.RollSpecies(rng, biome, WeatherService.GetSpawnMultiplier)
```


## MutationConfig.lua (base: phase4/MutationConfig.lua)

OLD
```lua
function MutationConfig.GetChances(luck: number?): { [string]: number }
```
NEW
```lua
function MutationConfig.GetChances(luck: number?, boosts: { [string]: number }?): { [string]: number }
```

OLD
```lua
			chances[mutation.Name] = mutation.Chance * multiplier

```
NEW
```lua
			local boost = if boosts then boosts[mutation.Name] else nil
			local base = mutation.Chance * (if type(boost) == "number" and boost == boost and boost >= 0 then boost else 1)
			chances[mutation.Name] = base * multiplier

```

OLD
```lua
function MutationConfig.Roll(rng: Random?, luck: number?): string
```
NEW
```lua
function MutationConfig.Roll(rng: Random?, luck: number?, boosts: { [string]: number }?): string
```

OLD
```lua
local chances = MutationConfig.GetChances(luck)
```
NEW
```lua
local chances = MutationConfig.GetChances(luck, boosts)
```


## FusionService.lua (base: phase4/FusionService.lua)

OLD
```lua
local DiscoveryService = require(script.Parent:WaitForChild("DiscoveryService"))
```
NEW
```lua
local DiscoveryService = require(script.Parent:WaitForChild("DiscoveryService"))
local WeatherService = require(script.Parent:WaitForChild("WeatherService"))
```

OLD
```lua
MutationConfig.Roll(rng, player:GetAttribute("Luck"))
```
NEW
```lua
MutationConfig.Roll(rng, player:GetAttribute("Luck"), WeatherService.GetMutationMultipliers())
```


## GameServer.server.lua (base: phase5/GameServer.server.lua)

OLD
```lua
local BiomeService = require(Services:WaitForChild("BiomeService"))
```
NEW
```lua
local BiomeService = require(Services:WaitForChild("BiomeService"))
local WeatherService = require(Services:WaitForChild("WeatherService"))
```

OLD
```lua
FusionService.Init()
```
NEW
```lua
FusionService.Init()
WeatherService.Init()
```

OLD
```lua
BiomeService.Start()
```
NEW
```lua
BiomeService.Start()
WeatherService.Start()
```

Note: `FusionService.Init()` and `BiomeService.Start()` each occur once. WeatherService.Init() must run before WildBlobService.Start() (it does, as Init is at the top).


## ClientMain.client.lua (base: phase5/ClientMain.client.lua)

OLD
```lua
local BiomeController = require(Controllers:WaitForChild("BiomeController"))
```
NEW
```lua
local BiomeController = require(Controllers:WaitForChild("BiomeController"))
local WeatherController = require(Controllers:WaitForChild("WeatherController"))
```

OLD
```lua
BiomeController.Start()
```
NEW
```lua
BiomeController.Start()
WeatherController.Start()
```
