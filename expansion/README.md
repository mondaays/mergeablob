# World Expansion and Vehicle Update

Brief: person's "World Expansion and Vehicle Update" + "Ranch Capacity and Blob Exchange Update" (Dec 14).

## Phase 1: world scale and ranch allocation (done, place v57)

Done (place v55):
- WorldConfig / WorldGenerator (ServerStorage.WorldTools): island radius 2800, ocean 3152 (multiple of 4), sanctuary 1120, biomes moved out to ~2000 studs, rivers (WorldConfig.Rivers), strip-based generation with `WorldGenProgress` attribute.
- BaseConfig: 8 ranches, gate at radius 640, plot pivot at radius 840, 400 x 400 Master footprint. Five tiers Starter 4 / Expanded 8 / Advanced 12 / Expert 15 / Master 18 habitats (hard max 18). 144 slots, slot i in habitat ceil(i/8).
- PlotService.SetLayout(plot, habitats, size): attributes Habitats, HabitatSize, Capacity (= habitats x size), MaxCapacity 144; clamps to 18 and 8.
- UpgradeConfig: Ranch Size = habitats {4,8,12,15,18}; new Habitat Size {4..8}. EconomyConfig.RanchTierCosts / HabitatSizeCosts, MaxSlots 144.
- UpgradeService: SetLayout with hard caps; old saves at the old top Ranch Size get Habitat Size level 2 (keeps >= 64 spaces).
- HabitatConfig: PenCount 18, PensForPlot / SizeForPlot. RanchService, GemService, RanchController (scrolling 18 rows) use them.
- BaseService: five tiers, garage with VehicleSpawn pad, Exchange terminal (Advanced), second garden, grand fountain (Master), procedural landscaping.
- Studio-only one-line edits: BlobService MaxCapacity default 144, FusionService slot check <= 144.
- Edit-time: plots re-pivoted to r 840, Base 400x1x400, Slot_65..Slot_144 cloned, hub paths extended to the gates.

Tested in Play: tiers 1-5 give 4/8/12/15/18 habitats, open slots = habitats x size, baskets per habitat, locked next-tier platforms; owner's save loaded (13 blobs).

World content (place v57):
- MeadowsBuilder: scatter in the hub ring (160-600) and outer meadow at the old density, ranch footprints kept clear.
- BiomeBuilder: prop counts x max(1, (Radius/260)^2 x 0.6).
- SpawnRegionBuilder NESTS_PER_BIOME 8 (64 nests + 8 hidden). BiomeConfig MaxWild 30 / 24.
- NatureBuilder (new, WorldTools): waterfalls at river sources, a crystal cave per biome, 10 groves.
- WorldBuilder.BuildEntrances, BarrierBuilder rebuilt. FastTravelService / WorldMapController WORLD_HALF 3152.
- WildBlobService: insideRanch() check, wild blobs never spawn in a ranch footprint.

Next: Phase 2 roads.
