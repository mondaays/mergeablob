# Merge a Blob! 🟢

A Roblox merge simulator built in Roblox Studio with Luau. Players explore biomes, catch cute blobs, fuse them into new species nobody has found yet, earn passive cash and upgrade their sanctuary. Full design: [docs/design.md](docs/design.md).

## Key numbers

- 64 foundation species in 8 categories, 2,016 fusion recipes (19 handcrafted, the rest procedural) and 2,077 species in total. A species can't fuse with itself and hybrids are final.
- Rarities and base income per second: Common $1, Uncommon $3, Rare $10, Epic $30, Legendary $100, Mythical $300, Divine $1,000. Hybrids earn (parent A + parent B) x 2.5.
- 8 players and 8 plots per server (Max Players is set on Creator Hub at the very end).
- Each plot starts with 16 slots and expands to 32, 48 and 64.
- New players start with $100 and no blobs. Wild blobs spawn around the island (rarer species much less often; only the 16 prototype species for now) and players collect them.
- 10 mutations on fusion: Normal 80% (1x), Shiny 10% (2x), Golden 5% (3x), Frozen 2% (5x), Rainbow 1.5% (8x), Glitched 0.8% (12x), Radioactive 0.4% (20x), Corrupted 0.2% (35x), Celestial 0.09% (50x), Divine 0.01% (100x).
- 12 discovery titles, from Blob Beginner (0) to Blob God (2,000).
- Blob models are placeholders for now.
- Offline earnings are capped at 4 hours.

## Build phases

Each phase is tested in Studio before the next one starts. The plan changed on 2026-12-14 (redesign #2: exploration, biomes, upgrades, Nursery); see `docs/design.md`.

| Phase | Scope | Status |
|---|---|---|
| 1 | Folder structure and map generation | Installed and Play-tested |
| 2 | Plots, species and recipes, placeholder models, wild blobs, discovery, fusion core | Installed and Play-tested |
| 3 | Cash, Fusion Lab panel and passive income | Installed and Play-tested |
| 4 | Cash upgrades and backpack (removes the $50 Buy Blob) | Installed and Play-tested |
| 5 | Biomes, biome spawn tables, new spawn rarities | Installed and Play-tested |
| 6 | Blob Nursery (breeds species on your plot) | Installed and Play-tested |
| 7 | Data saving and loading | Installed and Play-tested (save + rejoin) |
| 8 | Advanced fusion (generations 3–5, curated recipes, locks, history) | Installed and Play-tested |
| 9 | Blob Index UI, discovery rewards, mutation luck progression | Not started |
| 10 | Weather events | Installed and Play-tested |
| 11 | Quests and achievements | Not started |
| 12 | UI polish, mobile, monetisation (convenience and cosmetics only), final testing | Not started |

Blob Island redesign (island/README.md): steps 1-7 installed (place v30). Terrain, Meadows sanctuary, landmarks, barriers and the unlock screen, nests, biome lighting, world map and fast travel.

## Ranching and Fusion upgrade (current work)
The person's 14 Dec brief makes ranching the main loop: Explore, Capture (Blob Blaster), Ranch, Feed, Collect Gems, Sell, Fuse, Upgrade. The full plan, audit and migration are in **docs/ranching.md**. Phases 9, 11 and 12 above fold into it.

| Ranch phase | Scope | Status |
|---|---|---|
| 1 | Inspect and preserve existing systems (audit, recipe audit, v2 save plan) | Done |
| 2 | Living blobs and ranch habitats (4 pens, 5 habitats, roaming, care stats, save v2; place v33) | Done |
| 3 | Blob Blaster and inventory tanks (suck, fire into pens, tank; place v35) | Done |
| 4 | Food, feeding, Blob Gems, combined economy (place v37) | Done |
| 5 | Traditional, Gem and Advanced fusion, Gen 6, research (place v39) | Done |
| 6 | Mutations, mastery, Nursery (place v40) | Done |
| 7 | Island ecosystems, encyclopaedia, Index rewards (place v42) | Done |
| 8 | Titan Blobs, exploration rewards | Done |
| 9 | Automation, equipment, crafting | Done |
| 10 | Migration, multiplayer, balance, mobile | Done (8-player run to do) |

## Ranch base redesign (14 Dec, place v51)
Every plot is now a personal blob ranch (see **ranchbase/README.md**): rounded ranch house, plaza fountain, energy-wall corrals, Fusion Lab with two chambers, food garden, nursery, gem market, gate arch, landscaping. 8 ranches at 45° steps (entrance radius 190). Stages: Starter 64x64 (16 blobs, 2 corrals), Advanced 96x96 (32, 4 corrals + storage and silo), Expert 128x128 (48/64, 6/8 corrals + Workshop and habitat garden). Corrals are 8 slots each (8 corrals of 8). The central meadow grew from radius 262 to 350 and every biome moved 90 studs out. Max Players stays 8.

## World Expansion and Vehicle Update (14 Dec, current work)
See **expansion/README.md**. 6,000-stud world, 8 ranches with five tiers (Starter 4 / Expanded 8 / Advanced 12 / Expert 15 / Master Sanctuary 18 habitats, 4-8 blobs each), vehicles, Blob Exchange.

| Expansion phase | Scope | Status |
|---|---|---|
| 1 | World scale, terrain, ranch tiers and habitats, biome decor, waterfalls, caves (place v57) | Done |
| 2 | Roads, trails, bridges, tunnels, passes (place v59) | Done |
| 3 | Blob Exchange, valuation, selling UI, locks, daily contracts, economy | Next |
| 4 | Blob Buggy | To do |
| 5 | Hoverbike | To do |
| 6 | Blob Motors, vehicle upgrades, colours, garage, saving | To do |
| 7 | StreamingEnabled and performance | To do |

**Blob Island redesign (in progress, before Phase 9):** see `island/README.md`. Step 1 (terrain island and biome layout) installed.

## Repository layout

- `docs/design.md`: the full game design
- `phase1/` to `phase4/`: each has an install guide (`README.md`), a Command Bar installer and copies of the scripts it creates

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
