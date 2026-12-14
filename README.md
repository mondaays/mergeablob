# Merge a Blob! 🟢

A Roblox merge simulator built in Roblox Studio with Luau. Players catch cute blobs around the island, fuse two different species into new hybrids, discover all 2,077 species, earn passive cash and expand their plot. Full design: [docs/design.md](docs/design.md).

## Key numbers

- 64 foundation species in 8 categories, 2,016 fusion recipes (19 handcrafted, the rest procedural) and 2,077 species in total. A species can't fuse with itself and hybrids are final.
- Rarities and base income per second: Common $1, Uncommon $3, Rare $10, Epic $30, Legendary $100, Mythical $300, Divine $1,000. Hybrids earn (parent A + parent B) x 2.5.
- 8 players and 8 plots per server (Max Players is set on Creator Hub at the very end).
- Each plot starts with 16 slots and expands to 32, 48 and 64.
- New players start with $100 and no blobs. Wild blobs spawn around the island (rarer species much less often; only the 16 prototype species for now) and players collect them. A random species also costs $50 to buy.
- 10 mutations on fusion: Normal 80% (1x), Shiny 10% (2x), Golden 5% (3x), Frozen 2% (5x), Rainbow 1.5% (8x), Glitched 0.8% (12x), Radioactive 0.4% (20x), Corrupted 0.2% (35x), Celestial 0.09% (50x), Divine 0.01% (100x).
- 12 discovery titles, from Blob Beginner (0) to Blob God (2,000).
- Blob models are placeholders for now.
- Offline earnings are capped at 4 hours.

## Build phases

Each phase is confirmed working in Studio before the next one starts.

| Phase | Scope | Status |
|---|---|---|
| 1 | Folder structure and map generation | Installed in Studio and Play-tested with 8 plots |
| 2 | Plot ownership, species and recipes, placeholder models, wild blobs, discovery and the fusion core | Installed in Studio and Play-tested |
| 3 | Cash, purchasing, Fusion Lab and passive income | Installed in Studio and Play-tested |
| 4 | Main UI and mobile controls | Not started |
| 5 | Secure data saving and loading | Not started |
| 6 | Mutations, Blob Index and plot expansion | Not started |
| 7 | Rebirths, offline earnings and daily rewards | Not started |
| 8 | Monetisation, effects, optimisation and final testing | Not started |

## Repository layout

- `docs/design.md`: the full game design
- `phase1/`, `phase2/`, `phase3/`: each has an install guide (`README.md`), a Command Bar installer and copies of the scripts it creates

## Roblox structure (after Phase 3)

```
ReplicatedStorage/Shared/        BlobConfig, EconomyConfig, MutationConfig, SpawnConfig, RecipeConfig, DiscoveryConfig, Modules/ (RecipeBook, BlobModelGenerator, NumberFormat)
ReplicatedStorage/Remotes/       Notify, BuyBlob (RemoteEvents), PreviewFusion, Fuse (RemoteFunctions)
ServerScriptService/Server/      GameServer (Script), Services/, Tests/ (RecipeTests)
ServerStorage/BlobAssets/
StarterPlayerScripts/Client/     ClientMain (LocalScript), Controllers/
Workspace/Map/                   Ground, Plots (Plot1-8), Center, Decorations
```

Plots carry attributes `PlotId`, `OwnerUserId`, `Capacity` and `MaxCapacity`. Slots `Slot_01`–`Slot_64` carry `SlotIndex`, `Tier`, `Unlocked` and `Occupied`, and unlock in rows of 16.
