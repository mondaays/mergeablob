# Phase 8: Advanced fusion

Hybrids can now fuse further, but only through curated recipes (generations 3 to 5). Every fusion has a cash cost based on the result's rarity. Players can lock a blob so it can't be fused by accident, and the Fusion Lab keeps a saved history of the last 25 fusions.

Installed in Studio, Play-tested and saved as place v18 (2026-12-14).

## Files and where they go
| File | Location |
|---|---|
| FusionConfig.lua (new) | ReplicatedStorage > Shared |
| RecipeBook.lua (updated) | ReplicatedStorage > Shared > Modules |
| FusionService.lua (rewritten) | ServerScriptService > Server > Services |
| BlobService.lua (patched: `SetLocked`, `Locked` in Serialize) | ServerScriptService > Server > Services |
| DataService.lua (patched: saves locks and `FusionHistory`) | ServerScriptService > Server > Services |
| GameServer.server.lua (patched: FusionService InitPlayer/ClearPlayer) | ServerScriptService > Server |
| FusionController.lua (patched: cost, generation, lock button, history) | StarterPlayerScripts > Client > Controllers |

New remotes in ReplicatedStorage > Remotes: `ToggleLock` and `FusionHistory` (both RemoteFunction).

## Rules
- Generation 1 = wild species, generation 2 = two different foundations (the 2,016 procedural recipes).
- Generations 3 to 5 come only from `FusionConfig.Recipes` (16 now: 8 Gen 3, 5 Gen 4, 3 secret Gen 5 Divine). Any other hybrid combination says "No recipe for these two... yet!".
- Advanced species ids are `adv:<Id>`. Never rename or remove one once players may own it.
- Cost by result rarity: Common free, Uncommon $10, Rare $50, Epic $250, Legendary $1.5K, Mythical $10K, Divine $75K.
- Generation 3+ fusions are announced to the whole server.
- Locked blobs show a 🔒 above them and can't be fused. Locks are saved. Pick one blob in the Fusion Lab to see the Lock/Unlock button.
- 📜 button on the Fusion Lab opens the recent fusions list.

## Play-test results
- lemon+cat with sun made `adv:solar_lemon_cat` (Mythical, Gen 3) and charged $10,000; the second slot was freed.
- A locked blob was refused; unlocking worked; the lock icon appeared and disappeared.
- Hybrid + foundation with no recipe was refused; fusing with too little cash was refused ("costs $50").
- Stop and Play again restored the locked blob (with icon) and the history.
- The test account was put back afterwards (blobs, cash, discoveries, empty history).

## Deferred
Bulk fusion, recipe hints and discovery animations (later phases).
