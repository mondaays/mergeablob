# Ranch base redesign

Installed and Play-tested 14 Dec 2026, place v51 (Team Create).

Each player plot is a personal blob ranch built from `BaseConfig` by `BaseService`:

| Stage | Ranch Size | Footprint | Adds |
|---|---|---|---|
| Starter | 16 | 64 x 64 | House, plaza fountain, corrals 1-2, Fusion Lab, food garden, nursery, gem market, gate arch, upgrade/expand pads |
| Advanced | 32 | 96 x 96 | Corrals 3-4 behind the house, storage shed, silo, ring path |
| Expert | 48 / 64 | 128 x 128 | Corrals 5-8 along the back (7-8 unlock at 64), Workshop, habitat garden |

Owned ranches show the next stage as glowing locked platforms with a hologram sign. Unclaimed ranches show a Starter ranch with two empty corrals.

## Layout
- 8 ranches at angles 0, 45, ... 315. Plot pivot (its `Base`, now 128 x 1 x 128 and invisible) is the Expert centre at radius 254; local -Z faces the map centre; the gate is at local z -64 (radius 190).
- Corrals 22 x 18 studs, 8 slots each (4 x 2). `HabitatConfig.PenCount = 8`, `SlotsPerPen = 8`; pens unlock 2 / 4 / 6 / 8 with capacity 16 / 32 / 48 / 64.
- Biome paths leave the meadow through the gaps between ranches (22.5 + 45k degrees).

## Files
| File | Where | Change |
|---|---|---|
| BaseConfig.lua | ReplicatedStorage.Shared | New: stages, corrals, building spots, slot positions |
| HabitatConfig.lua | ReplicatedStorage.Shared | 8 corrals of 8, PenRect/PenAt/PenVisible/GardenBed/MigratePens, Layout = 2 |
| BaseService.lua | ServerScriptService.Server.Services | New: builds each ranch (RanchBase folder), moves slots/pads/spawn, Gem Market prompt sells gems |
| RanchService.lua | Services | Only builds corrals of the current stage; energy walls + orange posts; old 4-pen saves migrate (pen k -> corrals 2k-1, 2k) |
| GemService.lua | Services | Basket in each corral's front corner; old piles migrate (pile k -> corral 2k-1) |
| CaptureService.lua | Services | penAt uses HabitatConfig.PenAt |
| FeedingService.lua | Services | Garden beds inside the garden plot |
| UpgradeService.lua | Services | "EXPAND RANCH" / "RANCH MAXED" text |
| PlotService.lua | Services | Sign text "Free Ranch" / "<name>'s Ranch" |
| UpgradeConfig.lua | Shared | Plot Size -> Ranch Size |
| RanchController.lua | Client controllers | 8 rows, "Corral" wording |
| WorkshopController.lua | Client controllers | Workshop building prompt opens the panel |
| GameServer.server.lua | ServerScriptService.Server | Requires and inits BaseService |
| world/WorldConfig.lua | Shared | Sanctuary 262 -> 350, biomes +90 studs, island 1050, ocean 1300 |
| world/MeadowsBuilder.lua, world/SpawnRegionBuilder.lua | ServerStorage.WorldTools | Ponds/flowers/nests moved out for the bigger meadow, ranch footprints kept clear |

Edit-time changes (already saved in the place): Plot1-8 re-pivoted to `BaseConfig.PlotCFrame(n)`, Base resized, Trim and Fences removed, Ground paths extended to radius 192, terrain regenerated with the new WorldConfig.

## Tests run
- Capacity 16 / 32 / 48 / 64 / back to 32: stage 1/2/3/3/2, corrals 2/4/8/8, unlocked 2/4/6/8, baskets 2/4/6/8, locked platforms 4/6/0/0, prompts present (Workshop only at Expert).
- HabitatConfig.PenAt finds corrals 1-8 at their centres and nil on the path.
- Owner's save loaded (13 blobs) into corrals 1-2 and saved again as layout 2. No errors in the output.
