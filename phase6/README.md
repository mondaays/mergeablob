# Phase 6: Blob Nursery

Breed a species you have already discovered, for cash and time.

## Files
| File | Goes to |
|---|---|
| NurseryConfig.lua | ReplicatedStorage > Shared |
| NurseryService.lua | ServerScriptService > Server > Services |
| NurseryController.lua | StarterPlayerScripts > Client > Controllers |
| GameServer.server.lua | full patched copy (base phase5) |
| ClientMain.client.lua | full patched copy (base phase5) |
| HudController.lua | full patched copy (base phase4): adds the "🥚 NURSERY" button, panel height 198 -> 248 |

PATCHES.md lists the edits. GameServer also needs `NurseryService.Init()` (registers remote handlers) next to `FusionService.Init()`.

## Remotes to create (ReplicatedStorage > Remotes, all RemoteFunction)
NurseryStart (speciesId), NurseryClaim (slot index), NurseryState (returns { Ok, Now, MaxSlots, Slots, Discovered }).
No new map parts.

## Design guesses
- Cost = 60 s of species income, min $25 (NurseryConfig.CostSeconds / MinCost). Slots = 2.
- BlobConfig has no "Secret" rarity yet; NurseryConfig has the time (3600 s) and a fallback income (5000) ready for it.
- Serialize returns a compact list `{ {Species, ReadyAt} }` (os.time() absolute). Phase 7 should pass it back to `NurseryService.InitPlayer(player, saved)`.
- Claim places on the plot, else backpack, else refuses (entry kept). Blobs are Normal mutation.
- The client reads the discovered list via NurseryState, refreshed on open, on new discoveries and after each action.

## Play-test
1. Discover a species (catch a wild blob), give yourself cash if needed.
2. Click "🥚 NURSERY", search, press BREED: cash drops, a slot shows a countdown.
3. After the time, CLAIM: blob appears on the plot. Fill the plot to test the backpack path; fill both to see the refusal.
4. Try breeding with 0 cash, with both slots busy, and claiming early: each gives a red notify.

## Change (2026-12-14, requested)
The Nursery only breeds species that are **currently on your plot**, not anything in your Index. This is checked on the server in `NurseryService.Start`.
