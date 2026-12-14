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

## Phase 2: roads (place v59)
- RoadBuilder (new, ServerStorage.WorldTools): `require(RoadBuilder).Build()` paints roads into terrain (Asphalt main roads 32 wide, Ground trails 14 wide, ranch spokes 28). Builds the hub ring (r 608), 7 biome main roads (ring -> GetPath -> biome centre), a meadow loop (r 1290, split so it never leaves Meadows), a loop in each biome and trails to the caves. Bridges over water (deck +2.7), tunnels where the grade is 16+ below the hill (portals + lights), guard rails on passes, ring lamps, biome signposts. Props within 5 studs of a road are removed. Road polylines saved as JSON in Map.Roads.RoadData (for vehicles/map later).
- Grading uses WorldGenerator.HeightAt (natural height), so re-running gives the same result. The road surface is 2.5 studs above the graded line so it always wins over the old ground material.
- Trails never cut the ridge between two biomes (locked biomes can't be bypassed).
- WorldGenerator.Generate(bounds?) regenerates only a box of terrain (used to repair).
- WorldConfig: Asphalt colour (cream).
- Result: 28 roads, 9 bridges, 22 tunnels. Play test: walking on the ring and Fruit road reports FloorMaterial Asphalt; no errors.

Next: Phase 3 Blob Exchange.
