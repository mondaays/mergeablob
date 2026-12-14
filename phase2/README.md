# Merge a Blob: Phase 2 (plots, species, wild blobs, discovery and fusion core)

Phase 2 gives every player their own plot, puts their name on the sign and sends them to their plot when they spawn. It also adds the species system: 64 foundation species, 2,016 fusion recipes, 10 mutations, discovery titles, placeholder blob models and wild blobs.

**Wild blobs:** players start with **no blobs**. Wild blobs keep appearing on the open grass around the island. Walk up to one and press **E** (or tap **Collect** on mobile) to send it to the first free slot on your plot. Rarer species spawn far less often. Rare or rarer spawns are announced to the whole server. For now only the 16 prototype species spawn.

**Discovery:** the first time you own a species you get a "NEW DISCOVERY!" message and your count goes up (out of 2,077). Titles go from Blob Beginner to Blob God.

**Fusion:** the server code is in (`FusionService`), but there is no button yet. Phase 3 adds the Fusion Lab, cash and buying.

## Files

| File | Roblox location | Type |
|---|---|---|
| `Phase2_Install_CommandBar.lua` | **Paste this into the Command Bar.** It creates or updates everything below. | – |
| `RecipeBook.lua` | ReplicatedStorage > Shared > Modules > RecipeBook | ModuleScript |
| `BlobModelGenerator.lua` | ReplicatedStorage > Shared > Modules > BlobModelGenerator | ModuleScript |
| `SpawnConfig.lua`, `RecipeConfig.lua`, `DiscoveryConfig.lua` | ReplicatedStorage > Shared (created if missing) | ModuleScript |
| `PlotService.lua`, `BlobService.lua`, `WildBlobService.lua`, `DiscoveryService.lua`, `FusionService.lua` | ServerScriptService > Server > Services | ModuleScript |
| `RecipeTests.lua` | ServerScriptService > Server > Tests > RecipeTests | ModuleScript |
| `GameServer.server.lua` | ServerScriptService > Server > GameServer (replaces Phase 1's) | Script |
| `BlobAnimator.lua`, `NotificationController.lua` | StarterPlayer > StarterPlayerScripts > Client > Controllers | ModuleScript |
| `ClientMain.client.lua` | StarterPlayer > StarterPlayerScripts > Client > ClientMain (replaces Phase 1's) | LocalScript |

`BlobConfig.lua` and `MutationConfig.lua` (the 64 species and 10 mutations) are in `phase1/`.

## Install

1. Phase 1 must already be installed (the `Shared`, `Server` and `Client` folders and `Workspace > Map`).
2. Open `Phase2_Install_CommandBar.lua`, select all and copy.
3. Paste it into the **Command Bar** in edit mode and press **Enter**.
4. In Output you should see `Created` / `Updated` lines and `Done! Press Play to test.` The installer also adds the `Remotes > Notify` RemoteEvent and changes `EconomyConfig.StartingBlobs` to `{}` (no starting blobs).
5. Save (Ctrl+S).

The installer **replaces** the non-config scripts every time it runs. Config scripts (BlobConfig, MutationConfig, SpawnConfig, RecipeConfig, DiscoveryConfig, EconomyConfig) are only replaced if they are still the old 15-level version, so your own changes there are kept.

## Testing checklist

**Press Play:**

- [ ] Output shows `[RecipeTests] PASSED: 64 foundation species, 2016 recipes, 2013 hybrids, 2077 species in total.`
- [ ] Then `Server ready: 8 plots, 64 foundation species, 2016 fusion recipes, 10 wild blobs.`, `<you> owns Plot1 with 0 blob(s).` and `Client ready (Phase 2).`
- [ ] You appear at the front of your plot. Your sign says `<your name>'s Sanctuary`, and your plot starts empty.
- [ ] Wild blobs bounce on the grass between and behind the plots, each with a name tag (Cat Blob, Banana Blob...). Most are Common species.
- [ ] Walk up to one and press E. You see "You caught a Cat Blob! 🐱" and "NEW DISCOVERY! Cat Blob 🐱 (1/2077)", and the blob appears on your plot.
- [ ] Catch the same species again: no new discovery message.
- [ ] Reset your character (Esc > Reset). You respawn at your plot.

**Try fusion before Phase 3 (optional):** in `GameServer`, set `DEBUG_GIVE_PROTOTYPE_SPECIES = true` and press Play: you get one of each of the 16 prototype species. Set it back to `false` afterwards.

## If something goes wrong

| Problem | Fix |
|---|---|
| `Missing Shared` / `Missing Server` / `Map is missing` | Phase 1 isn't installed in this place. Run the Phase 1 scripts first. |
| `PlotService: Workspace > Map > Plots is missing` | The map was deleted or renamed. Run the Phase 1 map script again. |
| You spawn at the centre and stay there | Check that every plot in `Map > Plots` has its `PlotSpawn` part. Running the map script again restores it. |
| `Requested module experienced an error while loading` | Open the module it names and look at the red error line in Output. Usually a config script was edited and has a typo. Delete the broken config script and run the Phase 1 setup again to restore it. |
| Blobs appear but don't bounce | `ClientMain` must be a **LocalScript** inside `StarterPlayerScripts > Client`. Run the installer again. |
| `Sorry, this server is full` | More than 8 players joined. Each server has 8 plots. |
| No wild blobs appear | Check `SpawnConfig.Enabled = true`, and that `ReplicatedStorage > Remotes > Notify` exists (run the installer again). |
| "Your plot is full!" | All 16 unlocked slots are taken. Fusing (Phase 3) and plot expansion (Phase 6) make room. |
| `[RecipeTests] FAIL: ...` | A recipe in `RecipeConfig` names a species that doesn't exist, or two species share a name. The message says which. |
| Rare blobs are too rare or too common | Change `SpawnWeight` in `BlobConfig.Rarities`, or one species in `SpawnConfig.WeightOverrides`. A bigger number means more common. |

## How it fits together (for later phases)

- `RecipeBook` builds every species from `BlobConfig` and `RecipeConfig`: `GetSpecies(id)`, `IsValid`, `IsFoundation`, `GetResult(a, b)` (nil if they can't fuse), `CountRecipes`, `CountSpecies`. Hybrid ids are the two parent ids joined by `+`, in `BlobConfig` order (`lemon+cat`).
- `PlotService` assigns plots (`AssignPlot`, `ReleasePlot`, `GetPlot`, `GetSlot`, `TeleportToPlot`).
- `BlobService` keeps each player's blobs: `{ Id, Species, Mutation, SlotIndex, Model }`. `SpawnBlob(player, speciesId, mutation?, slot?)`, `RemoveBlob`, `GetBlob`, `GetBlobs`, `GetFreeSlotIndex`, `Serialize`. It calls `OnBlobAdded(player, record)` for every new blob.
- `DiscoveryService` records discoveries (`Record`, `HasDiscovered`, `GetCount`, `Serialize`) and sets player attributes `Discoveries`, `DiscoveryTitle` and `DiscoveryLevel`.
- `FusionService.Preview(player, slotA, slotB)` and `Fuse(...)` check the rules on the server, roll the mutation and put the result on slot A.
- `WildBlobService.SpawnOne(speciesId?)` is handy for testing.
- `Remotes > Notify` (RemoteEvent): the server sends `(text, color)` and `NotificationController` shows it.
- Blob models carry `Species`, `Mutation`, `BlobId`, `SlotIndex`, `OwnerUserId` and `BaseCFrame`. Only `Body` is anchored.
