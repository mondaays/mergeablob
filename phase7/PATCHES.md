# Phase 7 patches
Full patched copies sit next to this file (same file names). Each pair: `old` occurs exactly once in the newest copy; skip a pair if `new` is already present.

## GameServer.server.lua (base: phase5/GameServer.server.lua)

### Pair 1
OLD
```lua
local BiomeService = require(Services:WaitForChild("BiomeService"))

```
NEW
```lua
local BiomeService = require(Services:WaitForChild("BiomeService"))
local DataService = require(Services:WaitForChild("DataService"))
local NurseryModule = Services:FindFirstChild("NurseryService") -- optional (written separately)
local NurseryService = if NurseryModule then require(NurseryModule) else nil

```

### Pair 2
OLD
```lua
	CurrencyService.InitPlayer(player) -- Phase 7 passes in saved cash
	UpgradeService.InitPlayer(player) -- and saved upgrade levels
	BackpackService.InitPlayer(player)
	BiomeService.InitPlayer(player) -- and saved biomes
	DiscoveryService.InitPlayer(player)

	-- Phase 7 will load saved blobs here. New players start with
	-- EconomyConfig.StartingBlobs (empty by default: they catch wild blobs instead).
	local starting = EconomyConfig.StartingBlobs
	if DEBUG_GIVE_PROTOTYPE_SPECIES and RunService:IsStudio() then
		starting = BlobConfig.PrototypeSpecies
	end
	for _, speciesId in starting do
		if type(speciesId) == "string" then
			local _, problem = BlobService.SpawnBlob(player, speciesId)
			if problem then
				warn(TAG, "Could not give", player.Name, speciesId, problem)
			end
		end
	end

```
NEW
```lua

	-- Load saved data (yields). If the player leaves meanwhile, DataService has
	-- already given the lock back and we stop: nothing is initialised or saved.
	local saved, status = DataService.Load(player)
	if player.Parent ~= Players then
		return
	end
	-- status "disabled" (Studio without API access) or "failed" (load error)
	-- leaves saved = nil: the player plays with fresh defaults and is not saved.
	saved = saved or {}

	CurrencyService.InitPlayer(player, saved.Cash)
	UpgradeService.InitPlayer(player, saved.Upgrades)
	BackpackService.InitPlayer(player, saved.Backpack)
	BiomeService.InitPlayer(player, saved.Biomes)
	DiscoveryService.InitPlayer(player, saved.Discoveries) -- before blobs, so restoring them stays silent
	if NurseryService then
		NurseryService.InitPlayer(player, saved.Nursery)
	end

	if status == "ok" and not saved.IsNewPlayer then
		DataService.RestoreBlobs(player, saved.Blobs)
	else
		-- New players start with EconomyConfig.StartingBlobs (empty by default:
		-- they catch wild blobs instead).
		local starting = EconomyConfig.StartingBlobs
		if DEBUG_GIVE_PROTOTYPE_SPECIES and RunService:IsStudio() then
			starting = BlobConfig.PrototypeSpecies
		end
		for _, speciesId in starting do
			if type(speciesId) == "string" then
				local _, problem = BlobService.SpawnBlob(player, speciesId)
				if problem then
					warn(TAG, "Could not give", player.Name, speciesId, problem)
				end
			end
		end
	end

```

### Pair 3
OLD
```lua
local function onPlayerRemoving(player: Player)
	BlobService.ClearPlayer(player)
```
NEW
```lua
local function onPlayerRemoving(player: Player)
	-- SAVE FIRST: the snapshot is taken right here, before any ClearPlayer wipes
	-- state. (Players who left while still loading have no session: not saved.)
	DataService.SaveOnLeave(player)

	if NurseryService then
		NurseryService.ClearPlayer(player)
	end
	BlobService.ClearPlayer(player)
```

### Pair 4
OLD
```lua
WildBlobService.Start()
IncomeService.Start()
```
NEW
```lua
WildBlobService.Start()
DataService.Start() -- autosave + BindToClose
IncomeService.Start()
```

## DiscoveryService.lua (base: phase2/DiscoveryService.lua)

### Pair 1
OLD
```lua
function DiscoveryService.InitPlayer(player: Player)
	updateAttributes(player, getData(player))
end
```
NEW
```lua
-- saved (Phase 7) is what Serialize returned: { [speciesId] = { mutation names } }.
-- It is loaded silently: no notifications and no title messages.
function DiscoveryService.InitPlayer(player: Player, saved: { [string]: { string } }?)
	local data: Discoveries = { Species = {}, Count = 0 }
	if type(saved) == "table" then
		for speciesId, mutations in saved do
			if type(speciesId) == "string" and RecipeBook.GetSpecies(speciesId) then
				local set = {}
				if type(mutations) == "table" then
					for _, mutation in mutations do
						if type(mutation) == "string" then
							set[mutation] = true
						end
					end
				end
				data.Species[speciesId] = set
				data.Count += 1
			end
		end
	end
	byPlayer[player] = data
	updateAttributes(player, data)
end
```

## BackpackService.lua (base: phase4/BackpackService.lua)

### Pair 1
OLD
```lua
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))

```
NEW
```lua
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))
local MutationConfig = require(Shared:WaitForChild("MutationConfig"))
local RecipeBook = require(Shared:WaitForChild("Modules"):WaitForChild("RecipeBook"))

```

### Pair 2
OLD
```lua
function BackpackService.InitPlayer(player: Player)
	getList(player)
	sync(player)
end
```
NEW
```lua
-- saved (Phase 7) is what Serialize returned: { { Species, Mutation }, ... }
function BackpackService.InitPlayer(player: Player, saved: { Item }?)
	local list: { Item } = {}
	if type(saved) == "table" then
		for _, item in saved do
			if type(item) == "table" and type(item.Species) == "string" and RecipeBook.IsValid(item.Species) then
				table.insert(list, {
					Species = item.Species,
					Mutation = if MutationConfig.IsValid(item.Mutation) then item.Mutation else MutationConfig.Default,
				})
			end
		end
	end
	contents[player] = list
	warnedFull[player] = nil
	sync(player)
end
```

## DataService.lua
New file, no patch: copy to ServerScriptService > Server > Services > DataService.
