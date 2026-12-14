# Merge a Blob! 🟢

A Roblox merge simulator built in Roblox Studio with Luau. Players buy cute blobs, merge two of the same level into the next level, earn passive cash and expand their plot. Full design: [docs/design.md](docs/design.md).

## Key numbers

- 15 blob levels, from Basic Blob ($1/sec) to God Blob ($4,782,969/sec). Each level earns 3x the one before.
- 8 players and 8 plots per server (Max Players is set on Creator Hub at the very end).
- Each plot starts with 16 slots and expands to 32, 48 and 64.
- New players start with $100 and no blobs. Wild blobs spawn around the island (rarer levels much less often, see `SpawnConfig`) and players collect them. A Level 1 blob also costs $50 to buy.
- Mutations on merge: Normal 90% (1x), Shiny 6% (2x), Golden 3% (5x), Glitched 0.9% (10x), Corrupted 0.1% (25x).
- Offline earnings are capped at 4 hours.

## Build phases

Each phase is confirmed working in Studio before the next one starts.

| Phase | Scope | Status |
|---|---|---|
| 1 | Folder structure and map generation | Installed in Studio and Play-tested with 8 plots |
| 2 | Plot ownership, blob models, blob spawning and wild blobs | Installed in Studio and Play-tested |
| 3 | Cash, purchasing, merging and passive income | Not started |
| 4 | Main UI and mobile controls | Not started |
| 5 | Secure data saving and loading | Not started |
| 6 | Mutations, Blob Index and plot expansion | Not started |
| 7 | Rebirths, offline earnings and daily rewards | Not started |
| 8 | Monetisation, effects, optimisation and final testing | Not started |

## Repository layout

- `docs/design.md`: the full game design
- `phase1/`, `phase2/`: each has an install guide (`README.md`), a Command Bar installer and copies of the scripts it creates

## Roblox structure (after Phase 1)

```
ReplicatedStorage/Shared/        BlobConfig, EconomyConfig, MutationConfig (ModuleScripts), Modules/
ReplicatedStorage/Remotes/       RemoteEvents (Phase 2+)
ServerScriptService/Server/      GameServer (Script), Services/
ServerStorage/BlobAssets/
StarterPlayerScripts/Client/     ClientMain (LocalScript), Controllers/
Workspace/Map/                   Ground, Plots (Plot1-8), Center, Decorations
```

Plots carry attributes `PlotId`, `OwnerUserId`, `Capacity` and `MaxCapacity`. Slots `Slot_01`–`Slot_64` carry `SlotIndex`, `Tier`, `Unlocked` and `Occupied`, and unlock in rows of 16.
