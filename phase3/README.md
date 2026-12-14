# Merge a Blob: Phase 3 (cash, buying, the Fusion Lab and passive income)

Phase 3 makes the game playable end to end:

- **Cash.** You start with $100. Your cash shows on the leaderboard and in a panel on the left of the screen, with your income per second, discoveries and title.
- **Passive income.** Every blob on your plot earns its species' income each second, times its mutation multiplier (Shiny 2x ... Divine 100x).
- **Buying.** Press **BUY BLOB $50** on screen, or stand on the green pad on your plot and press **E**. You get a random species from the wild pool, with the same rarity odds as wild spawns.
- **Fusion Lab.** Click or tap two blobs on your own plot (they glow yellow). The panel at the bottom shows what they make: the name if you've discovered it, or "??? New species" with its rarity if you haven't. Press **FUSE!**: both blobs are replaced by the result on the first blob's slot, and the server rolls a mutation.

Rules: a species can't fuse with itself, and hybrids can't be fused again.

## Files

| File | Roblox location | Type |
|---|---|---|
| `Phase3_Install_CommandBar.lua` | **Paste this into the Command Bar.** It creates or updates everything below. | – |
| `NumberFormat.lua` | ReplicatedStorage > Shared > Modules > NumberFormat | ModuleScript |
| `CurrencyService.lua`, `IncomeService.lua`, `ShopService.lua` | ServerScriptService > Server > Services | ModuleScript |
| `FusionService.lua` | ServerScriptService > Server > Services > FusionService (replaces Phase 2's) | ModuleScript |
| `GameServer.server.lua` | ServerScriptService > Server > GameServer (replaces Phase 2's) | Script |
| `HudController.lua`, `FusionController.lua` | StarterPlayer > StarterPlayerScripts > Client > Controllers | ModuleScript |
| `ClientMain.client.lua` | StarterPlayer > StarterPlayerScripts > Client > ClientMain (replaces Phase 2's) | LocalScript |

The installer also adds three remotes to `ReplicatedStorage > Remotes`: `BuyBlob` (RemoteEvent), `PreviewFusion` and `Fuse` (RemoteFunctions).

## Install

1. Phases 1 and 2 must already be installed.
2. Open `Phase3_Install_CommandBar.lua`, select all and copy.
3. Paste it into the **Command Bar** in edit mode and press **Enter**.
4. Output shows `Created` / `Updated` lines and `Done! Press Play to test.`
5. Save (Ctrl+S).

## Testing checklist

- [ ] Press Play. Output shows `<you> owns Plot1 with 0 blob(s) and $100.` and `Client ready (Phase 3).`
- [ ] The left panel shows 💰 $100, +$0 / sec, 📖 0 / 2077 species and 🏅 Blob Beginner. The leaderboard (top right) shows Cash 100.
- [ ] Press **BUY BLOB $50** twice. Each time a blob appears on your plot with a "You bought a ..." message, and cash drops by $50.
- [ ] Press it a third time with less than $50: "Not enough cash!".
- [ ] Income shows +$2 / sec (two Common blobs) and cash goes up every second.
- [ ] Walk onto the green pad on your plot: a **Buy Blob $50** prompt appears.
- [ ] Click two different blobs on your plot. They glow yellow and the Fusion Lab shows "= ❓ ??? New species (Uncommon, $5/sec)".
- [ ] Press **FUSE!**. Both blobs disappear, the hybrid appears on the first slot, and you see "Fused a ...!" and "NEW DISCOVERY!". Income goes up.
- [ ] Click two blobs of the same species: "✖ A species can't fuse with itself". Click a hybrid and another blob: "✖ Hybrids can't be fused again".
- [ ] Click a selected blob again to unselect it. **Clear** unselects both.

To try lots of fusions quickly, set `DEBUG_GIVE_PROTOTYPE_SPECIES = true` in `GameServer` (you get all 16 prototype species), then set it back to `false`.

## If something goes wrong

| Problem | Fix |
|---|---|
| `Missing Remotes` / `Missing FusionService` | Install Phases 1 and 2 first. |
| `Infinite yield possible on ... Remotes:WaitForChild("BuyBlob")` | The remotes are missing. Run the Phase 3 installer again. |
| Clicking blobs does nothing | You can only select blobs on **your own** plot. Click the blob's body, not its name tag. |
| The panels cover too much on a phone | They shrink on small screens. Phase 4 replaces them with the full main UI. |
| Cash resets when you rejoin | Expected for now: saving arrives in Phase 5. |

## How it fits together (for later phases)

- `CurrencyService`: `InitPlayer(player, savedCash?)`, `Get`, `Add`, `TrySpend`. Sets the player attribute `Cash` and `leaderstats > Cash`.
- `IncomeService`: `GetIncome(player)`, `GetBlobIncome(species, mutation)`. Pays every `EconomyConfig.IncomeTickSeconds` and sets the player attribute `IncomePerSecond`. It already reads a `Rebirths` player attribute for Phase 7.
- `ShopService.BuyBlob(player)`: checks plot, free slot and cash, refunds if spawning fails. Rate-limited by `EconomyConfig.RequestCooldown`.
- `FusionService.Init()` connects `PreviewFusion` (returns `{Ok, Known, Name, Emoji, Rarity, Income}` or `{Ok=false, Reason}`) and `Fuse`. The server checks every slot number it gets from the client.
