# Merge a Blob: Phase 4 (cash upgrades and the backpack)

Part of redesign #2 (see `docs/design.md`). Cash now has a purpose, and the $50 Buy Blob is gone: blobs come from the wild and from fusion (and later the Nursery).

- **Backpack.** Wild blobs you collect go into your backpack (3 to start). Walk back onto your own plot and they unload onto free slots by themselves. If your plot is full they wait in the backpack. You still get the "NEW DISCOVERY!" message the moment you catch a new species.
- **Upgrades window.** Press **⬆️ UPGRADES** on the left panel, or stand on the gold pad on your plot and press **E**.

| Upgrade | Levels | Costs (provisional) |
|---|---|---|
| 🏡 Plot Size | 16 → 32 → 48 → 64 slots | $2,500 / $75,000 / $2.5M |
| 🎒 Backpack | 3 → 5 → 8 → 12 → 16 → 20 blobs | $500 / $2,500 / $10K / $50K / $250K |
| 🍀 Mutation Luck | 1x → 1.25x → 1.5x → 2x → 3x → 5x | $1,000 / $10K / $100K / $1M / $25M |
| 👟 Walk Speed | 16 → 18 → 20 → 23 → 26 → 30 | $300 / $2,000 / $12K / $60K / $300K |
| 🧲 Collect Range | 10 → 13 → 16 → 20 → 25 studs | $800 / $6,000 / $40K / $200K |

- **Plot expansion.** The blue pad on your plot now works: hold **E** to buy the next 16 slots. Its sign shows the next size and price.
- **Mutation luck.** Luck multiplies every non-Normal mutation chance, and Normal gets what is left: 2x luck gives Normal 60%, Shiny 20% and Divine 0.02%; 5x gives Normal 0%, Shiny 50% and Divine 0.05%.

## Files

| File | Roblox location | What happens |
|---|---|---|
| `Phase4_Install_CommandBar.lua` | **Paste this into the Command Bar.** | Does everything below |
| `UpgradeConfig.lua` | ReplicatedStorage > Shared > UpgradeConfig | New (kept if it exists) |
| `BackpackService.lua`, `UpgradeService.lua` | ServerScriptService > Server > Services | New |
| `UpgradeController.lua` | StarterPlayerScripts > Client > Controllers | New |
| `MutationConfig.lua`, `EconomyConfig.lua` | ReplicatedStorage > Shared | Small edits (luck; no $50 price) |
| `PlotService.lua`, `WildBlobService.lua`, `FusionService.lua` | ServerScriptService > Server > Services | Small edits |
| `GameServer.server.lua`, `ClientMain.client.lua`, `HudController.lua` | as before | Small edits |

The installer only changes the lines it needs in existing scripts, so your other edits are kept. It removes `ShopService` and `Remotes > BuyBlob`, adds `Remotes > BuyUpgrade`, and relabels the gold pad on each plot as UPGRADES. The `.lua` files here are full copies of every script after the install.

## Install

1. Phases 1 to 3 must be installed.
2. Copy all of `Phase4_Install_CommandBar.lua`, paste it into the **Command Bar** in edit mode and press **Enter**.
3. Output shows `Created` / `Updated` lines and `Done! Press Play to test.`
4. Save (Ctrl+S).

## Testing checklist

- [ ] Press Play. Output shows `Client ready (Phase 4).` The left panel shows 🎒 0 / 3 and a ⬆️ UPGRADES button. There is no Buy Blob button.
- [ ] Collect a wild blob: "You caught a Cat Blob! 🐱 🎒 1/3". It does **not** appear on your plot yet.
- [ ] Collect 3, then try a 4th: "Your backpack is full!".
- [ ] Walk back onto your plot: "Unloaded 3 blobs onto your plot! 🏡" and they appear on the slots.
- [ ] Open ⬆️ UPGRADES. Buy 👟 Walk Speed ($300): you walk faster straight away. Too little cash shows "Not enough cash!".
- [ ] Buy 🎒 Backpack ($500): the panel shows 🎒 0 / 5.
- [ ] Buy 🧲 Collect Range: the Collect prompt on wild blobs appears from further away.
- [ ] With $2,500, hold E on the blue pad: 16 more slots light up and the sign changes to "EXPAND PLOT 32 → 48 $75K".
- [ ] Reset your character: walk speed stays upgraded.

## If something goes wrong

| Problem | Fix |
|---|---|
| `couldn't find the text to change` | That script was edited by hand or Phases 2/3 aren't fully installed. Run the Phase 2 and Phase 3 installers again, then this one. |
| `Missing CurrencyService` / `Missing NumberFormat` | Install Phase 3 first. |
| Blobs stay in the backpack | Stand on your own plot's grass (not the path). If your plot is full, fuse blobs or expand it. |
| Upgrades vanish when you rejoin | Expected for now: saving comes in Phase 7. |
