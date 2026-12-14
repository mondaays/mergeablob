# Merge a Blob: Phase 2 (plots, blob models and spawning)

Phase 2 gives every player their own plot, puts their name on the sign, sends them to their plot when they spawn, and places their two starting Level 1 blobs. It also adds the blob model generator, which builds all 15 blob designs from simple parts, and a client script that makes blobs bounce.

Buying, merging and cash arrive in Phase 3. For now each new player gets two Level 1 blobs and nothing else happens.

## Files

| File | Roblox location | Type |
|---|---|---|
| `Phase2_Install_CommandBar.lua` | **Paste this into the Command Bar.** It creates or updates everything below. | – |
| `BlobModelGenerator.lua` | ReplicatedStorage > Shared > Modules > BlobModelGenerator | ModuleScript |
| `PlotService.lua` | ServerScriptService > Server > Services > PlotService | ModuleScript |
| `BlobService.lua` | ServerScriptService > Server > Services > BlobService | ModuleScript |
| `GameServer.server.lua` | ServerScriptService > Server > GameServer (replaces Phase 1's) | Script |
| `BlobAnimator.lua` | StarterPlayer > StarterPlayerScripts > Client > Controllers > BlobAnimator | ModuleScript |
| `ClientMain.client.lua` | StarterPlayer > StarterPlayerScripts > Client > ClientMain (replaces Phase 1's) | LocalScript |

## Install

1. Phase 1 must already be installed (the `Shared`, `Server` and `Client` folders and `Workspace > Map`).
2. Open `Phase2_Install_CommandBar.lua`, select all and copy.
3. Paste it into the **Command Bar** in edit mode and press **Enter**.
4. In Output you should see six `Created` / `Updated` lines and `Done! Press Play to test.`
5. Save (Ctrl+S).

The installer **replaces** the six scripts above every time it runs, so keep your own changes in the config scripts (BlobConfig, EconomyConfig, MutationConfig), which it never touches.

## Testing checklist

**Press Play:**

- [ ] Output shows `Phase 2 server ready: 8 plots.`, then `<you> owns Plot1 with 2 blob(s).`, then `Client ready (Phase 2).`
- [ ] You appear at the front of your plot, facing your slots (not at the centre spawn).
- [ ] Your plot's sign says `<your name>'s Sanctuary`. The other seven say "Unclaimed Plot".
- [ ] Two green Basic Blobs sit on the first two slots, facing the map centre, with a `Lv.1 Basic Blob` tag above them.
- [ ] The blobs bounce and sway gently.
- [ ] Reset your character (Esc > Reset). You respawn at your plot again.
- [ ] Stop.

**See every blob design:**

1. Open `ServerScriptService > Server > GameServer`.
2. Change `local DEBUG_SHOW_ALL_BLOBS = false` to `true`.
3. Press Play. Your plot shows all 15 blobs: crowns, halos, flames, ice spikes, a rainbow blob that changes colour, glowing rings on the rare ones, and so on.
4. Stop, then set it back to `false`.

**Two players:** Test > Clients and Servers > 2 players > Start. Each player gets a different plot with their own name and blobs. Close one player's window: their sign goes back to "Unclaimed Plot" and their blobs disappear.

## If something goes wrong

| Problem | Fix |
|---|---|
| `Missing Shared` / `Missing Server` / `Map is missing` | Phase 1 isn't installed in this place. Run the Phase 1 scripts first. |
| `PlotService: Workspace > Map > Plots is missing` | The map was deleted or renamed. Run the Phase 1 map script again. |
| You spawn at the centre and stay there | Check that every plot in `Map > Plots` has its `PlotSpawn` part. Running the map script again restores it. |
| `Requested module experienced an error while loading` | Open the module it names and look at the red error line in Output. Usually a config script was edited and has a typo. Delete the broken config script and run the Phase 1 setup again to restore it. |
| Blobs appear but don't bounce | `ClientMain` must be a **LocalScript** inside `StarterPlayerScripts > Client`. Run the installer again. |
| `Sorry, this server is full` | More than 8 players joined. Each server has 8 plots. |

## How it fits together (for later phases)

- `PlotService` assigns plots (`AssignPlot`, `ReleasePlot`, `GetPlot`, `GetSlot`, `TeleportToPlot`). It sets the plot attribute `OwnerUserId` and the player attribute `PlotId`.
- `BlobService` keeps the server's list of blobs per player: `{ Id, Level, Mutation, SlotIndex, Model }`. Use `SpawnBlob(player, level, mutation?, slot?)`, `RemoveBlob(player, slot)`, `GetBlobs`, `GetFreeSlotIndex` and `Serialize` (for saving in Phase 5). Slots get `Occupied` and `BlobId` attributes.
- Blob models carry the attributes `BlobId`, `Level`, `Mutation`, `SlotIndex`, `OwnerUserId` and `BaseCFrame`. Only the `Body` part is anchored, and everything else is welded to it.
- `BlobModelGenerator.Build(level, mutation)` already shows mutation effects (Shiny, Golden, Glitched, Corrupted), ready for Phase 6.
