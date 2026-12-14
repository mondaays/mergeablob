# Merge a Blob: Ranching and Fusion upgrade

This is the plan for the person's "Complete Ranching and Fusion System" brief (14 Dec 2026). Ranching becomes the main loop:

**Explore → Capture → Ranch → Feed → Collect Gems → Sell → Fuse → Upgrade → Explore**

Merging, passive income, mutations, discovery titles, the Blob Index and simulator progression all stay, as supporting systems. Slime Rancher 2 is inspiration only: every creature, tool, place and term here is original.

Work goes one phase at a time. Each phase is installed in Studio, Play-tested, saved and pushed before the next one starts.

---

## Phase 1: what exists today and how it is kept (done)

Audited in the live place (place v30) on 14 Dec 2026.

### Existing systems and where they go

| Today (script) | What it does now | In the ranch game |
|---|---|---|
| BlobConfig (Shared) | 64 foundation species, 8 categories, 7 rarities, income per rarity | **Kept.** Ids never change. Phase 2 adds `SpeciesConfig` alongside it for ranch data (diet, habitat, behaviour, gem, ability), so BlobConfig stays as it is |
| RecipeConfig + RecipeBook | 2,016 order-independent pair recipes (19 handcrafted, the rest procedural) | **Kept unchanged.** Same ids (`"a+b"` sorted), same results. Gem Fusion (Phase 5) reads the same table, so both methods always give the same species |
| FusionConfig | 16 curated Gen 3-5 recipes (`adv:<Id>`) | **Kept.** Phase 5 adds Gen 6 (Primordial) and special-resource ingredients |
| FusionService + FusionController | Two living blobs → result; cost; locks; history; mutation carry-over | **Kept.** Becomes "Traditional Fusion" in the Fusion Laboratory |
| MutationConfig | 10 mutations, base chances, luck, multipliers | **Kept**, same chances. Phase 6 splits the multiplier: full on gem value, smaller capped bonus on passive income |
| DiscoveryConfig + DiscoveryService | Discovered species, 12 titles | **Kept.** Phase 7 expands the Index into the encyclopaedia (diet, habitat, known recipes, milestones) |
| CurrencyService + IncomeService | Cash, passive income per second, offline earnings | **Kept.** Passive income is retuned to ~15% of earnings (Phase 4) |
| PlotService + BlobService | 8 plots, 16-64 display slots, blob records | **Converted.** A plot becomes a ranch; slots become habitat capacity (Phase 2). Plot ownership and assignment stay |
| UpgradeConfig + UpgradeService | Plot size, luck, backpack, income upgrades | **Kept.** Plot Size becomes Ranch Expansion. Blaster upgrades are added in Phase 3 |
| BackpackService | Carries caught wild blobs home | **Becomes** the Blob Blaster's blob tank (Phase 3). The old prompt-collect stays as the fallback |
| WildBlobService + SpawnConfig + SpawnRegionService | Biome spawns, rarity weights, nests, hidden spots, weather multipliers | **Kept.** Phase 3 swaps the collect prompt for suction, and Phase 7 adds food and resource spawns |
| NurseryConfig + NurseryService | Breed species on your plot, timers saved | **Kept.** Phase 6 adds food costs and mutation-duplication limits |
| WeatherService | Weather events every 15-20 min | **Kept.** Phase 8 adds weather-only discoveries |
| BiomeConfig + BiomeService + island tools | 8 biomes, prices, barriers, unlock screen | **Kept.** Prices match the brief already |
| FastTravelService + WorldMapController | Map, fog of war, fast travel | **Kept** |
| DataService | Saves everything in DataStore `MergeABlob_v1`, session locks, Version field = 1 | **Extended** with a versioned migration to v2 (below) |
| LeaderboardService | Top collectors | **Kept** |

### Recipe audit

- 2,016 foundation pairs (64 × 63 / 2). Every pair has exactly one recipe.
- **2,013 pairs make a unique hybrid** (Gen 2). No two pairs make the same hybrid.
- **3 pairs make an existing foundation species.** They are an alternative way to get that species and are not counted as new species:
  - Basic + Aqua → Frost
  - Basic + Flame → Lava
  - Void + Sun → Eclipse
- 16 curated advanced recipes (Gen 3-5).
- **Unique species today: 2,093** (64 foundation + 2,013 hybrids + 16 advanced). RecipeTests checks this every time the server starts.
- Target after Phase 5: 2,093 plus the new curated Gen 3-6 recipes. Each one is added to FusionConfig, and RecipeTests rejects duplicates or loops (a result can never be an ingredient of its own recipe chain).

### Save data and migration (v1 → v2)

The v1 save holds Cash, Blobs (Species, Mutation, SlotIndex, Locked), Discoveries, Upgrades, Backpack, Biomes, FusionHistory, Nursery, MapDiscovery, TotalPlayTime and FirstJoin.

v2 adds the ranch data in `DataService.Migrate` (`if version < 2`):

- **Each blob gains** Habitat (which pen), Fullness, Happiness, Energy, XP and Level. Old blobs are moved into a Standard Corral with full care stats at Level 1, so nobody loses a blob.
- **New player fields:** Ranch (owned habitats and buildings), Tanks (Blob Blaster contents), Food, Gems, Research, Titans and Exploration.
- Old fields are never deleted. A v1 server reading a v2 save ignores the new fields, because Migrate copies unknown keys through.

### Decisions made for the brief (change any of them)

- **Mastery on fusion:** the new blob starts at Level 1, plus a "legacy" bonus of 25% of both parents' total XP, capped at Level 10. It has its own fresh care stats. Mastery never changes species, rarity, generation or mutation.
- **Mutations on fusion:** already in place. The result keeps the better parent mutation, and the server roll can only upgrade it. The roll happens once, when the server accepts the fusion, so cancelling and retrying can't reroll it.
- **Offline care:** care stats are frozen while you are offline. Offline earnings stay as they are now (50% passive income, 4 h cap). Blobs never die; a hungry blob just produces less.
- **Economy target:** about 70% from gems, 15% passive, 15% exploration, quests and discovery rewards. All values live in config and get tuned in Phase 10.
- **Monetisation:** convenience and cosmetics only (storage, decorations, skins, extra nursery chambers, optional boosts). No paid random items, so the paid-random-item rules don't apply. All standard species can be earned for free.

### What Claude can't make

- **Front and rear artwork images for each species, and real 3D meshes.** Each species gets a name, a look description and an AI generation prompt in SpeciesConfig. In-game blobs stay as the generated placeholder models (body plus accessory, coloured from config) until meshes are imported.
- **Audio ids and Robux product ids.** These come from the Creator Store and Creator Hub. Config slots are left for them.

---

## The phases

| # | Phase | Main new pieces | Status |
|---|---|---|---|
| 1 | Inspect and preserve existing systems | This audit and the migration plan | Done |
| 2 | Living blobs and ranch habitats | SpeciesConfig (diet, habitat, behaviour, gem, ability for all 64; hybrids inherit), HabitatConfig, RanchService (4 pens of 16, habitat change, auto-sort, RanchAction remote), BlobBehaviourService (energy, sleep, happiness from comfort), client BlobAnimator (wander, hop/glide/float, blink, sleep), RanchController panel, DataService v2. Installed and tested, place v33 | Done |
| 3 | Blob Blaster and inventory tanks | CaptureService (BlobBlaster tool, BlasterSuck/BlasterFire/BlasterUnload remotes, server range checks), BlasterConfig, BlasterController (hold to suck, F/FIRE to shoot into the aimed pen, mobile buttons), BackpackService as the tank, upgrades renamed. Installed and tested, place v35 | Done |
| 4 | Food, feeding, Blob Gems and the economy | FoodConfig, food gardens, FeedingService (cooldowns, favourite food gives double gems), GemService, gem sell point, EconomyService (70/15/15 targets) | Done (place v37) |
| 5 | Fusion methods | Traditional (existing), Gem Fusion (research unlock), Advanced and Gen 6, mystery silhouettes, recipe hints, discovery animation | Done (place v39) |
| 6 | Mutations, mastery and Nursery | MasteryService (levels 1-50, production bonus, cosmetics), mutation overlays, Nursery food costs and duplication limits | Done (place v40) |
| 7 | Island ecosystems | Biome food sources and resources, encyclopaedia Index, milestone rewards | Done (place v42) |
| 8 | Titan Blobs and exploration | TitanService, puzzles, chests, caves, shrines, weather discoveries, saved progress | Done |
| 9 | Automation and crafting | Auto feeders, gem collectors, silos, auto-sell, equipment upgrades, crafting | Done |
| 10 | Migration, multiplayer, balance and mobile | Full v1 → v2 save tests, 8-player test, economy tuning, mobile performance | Done (8-player run left for the owner) |

## Phase 2 notes (done 14 Dec, place v33)
- Code: `ranch/phase2/`. Screens: `ranch/screens/phase2-*.jpg`.
- Pens: plot slots 1-64 = 4 pens of 16 (two grid rows each). Capacity 16/32/48/64 unlocks pens 1-4. Slot discs hidden (`RanchMode`). Pen floors sit at plot-local y 2.0 because the island terrain covers the plot base; terrain under plots is LeafyGrass (no blades), set in RanchService.Init.
- Habitats: Standard free, Aquatic $5K, Volcanic $25K, Frozen $100K, Shadow $500K. Comfort 1.0 home, 0.85 Standard blob anywhere, 0.7 special blob in Standard, 0.4 wrong special.
- Behaviour: server sets State/Happiness/Energy/Fullness/Comfort attributes every 5 s (only on change); each client animates wandering in the pen. Fullness decay and care-to-income are off until Phase 4 (HabitatConfig.Care flags).
- Save v2: blobs carry `Care {Fullness, Happiness, Energy, XP, Level}`; player has `Ranch {Pens}`. v1 saves migrate to one Standard pen. Tested save, rejoin and restore.
- New hooks: `BlobService.PickSlot`, `BlobService.SetCare`, `BlobService.Relocate(player, {from=to})`.

## Phase 3 notes (done 14 Dec, place v35)
- Code: `ranch/phase3/`. Screens: `ranch/screens/phase3-*.jpg`.
- Tank = BackpackService (FIFO, saved). `AUTO_UNLOAD = false`. Player attribute `TankNext` shows the next blob.
- Blaster reach = CollectRange x 2.5 (BlasterConfig). Server allows +10 studs slack and rate-limits suck/fire.
- Fire needs the player on their own plot; the blob goes into the aimed pen if open with room, else RanchService.PickSlot. Model attribute `SpawnAt` tells clients where it landed.
- WildBlobService.Capture(player, model, maxDistance) wraps the old collect checks (biome unlocked, tank full, rare cooldown).

## Phase 4 notes (done 14 Dec, place v37)
- Code: `ranch/phase4/`. Screens: `ranch/screens/phase4-*.jpg`.
- FoodConfig: 33 foods over 6 diets with Food Stand prices; garden of 3 beds (20 s growth, max 12 each).
- GemConfig: gem value = species income x feed cooldown x 70/15, so a well-fed ranch earns ~70% from gems vs ~15% passive. Favourite food x2, happy (80+) x1.25, unhappy (<40) x0.75, mutation multiplier applies.
- GemService: one basket per unlocked pen (E collect, R feed pen), pile cap 500, sell anywhere from the Food & Gems panel.
- FeedingService: food bag (99 each), FeedPen/FeedAll pick favourite food first, garden harvest and crop change. Hunger ticks only while online.
- IncomeService: passive income x (0.6 + 0.4 x happiness/100).
- Save: snapshot gains `Feeding {Food, Beds}` and `Gems {Bag, Piles}`.

## Phase 5 notes (done 14 Dec, place v39)
- Code: `ranch/phase5/`. Screens: `ranch/screens/phase5-*.jpg`.
- ResearchConfig + ResearchService (remote `ResearchAction`, saved as `Research {Done, Hints}`): Recipe Scanner, Gem Fusion, Efficient Reactor, Primordial Lab.
- FusionService: `PreviewGem`/`GemFuse`/`GemOptions` (remote `GemFusion`), Gen 6 gate, reactor discount, `GetCost(player, species)`. History entries can carry `Gem = true`.
- GemService: `GetCount`, `GetBag`, `Spend`.
- FusionConfig: 3 Gen 6 Primordial recipes, `GenerationCost[6] = 1M`, `GetCost(rarity, generation)`. 2,096 species total.
- DiscoveryService fires remote `Discovery` (hybrids, Epic+); DiscoveryController plays the animation.
- FusionController: silhouette, 🔬 Research and 💡 Hint, 💎 Gem Fuse lists.
- Test note: Studio's mouse tool clicks use viewport coordinates; aim at `WorldToScreenPoint` to pick blobs.

## Phase 6 notes (done 14 Dec, place v40)
- Code: `ranch/phase6/`. Screen: `ranch/screens/phase6-mastery.jpg`.
- MasteryConfig + MasteryService: XP per meal via `FeedingService.OnMeal` (chained), levels 1-50 from cumulative `XPForLevel`, badge on `NameLabel` (base text kept in its `BaseName` attribute), model attribute `Level`. `Legacy()` called from FusionService.Fuse/GemFuse.
- MutationConfig.GetIncomeMultiplier (IncomeShare 0.25, IncomeCap 6) used by IncomeService.GetBlobIncome; gems still use GetMultiplier x MasteryConfig.GemMultiplier.
- FeedingService.CountDiet / TakeDietFood. NurseryConfig.FoodCost, InheritChance 0.3, MaxInheritMultiplier 8. Nursery entries save `Mutation`.
- "Mutation overlays" (visual) are left for the art pass; the mutation tag line already shows on each blob.

## Phase 7 notes (done 14 Dec, place v42)
- Code: `ranch/phase7/`. Screens: `ranch/screens/phase7-*.jpg`.
- EcosystemConfig + EcosystemService: plants in `Map.Ecosystem` (fixed seed per biome, terrain raycast, not water, slope ok), ForagePrompt (E, 0.5 s), per-player 120 s cooldown, resources saved as `Ecosystem {Resources}`; `AddResource`/`SpendResource` for Phase 9; `OnForage` hook for quests.
- IndexConfig + IndexService (remote `IndexAction`, saved `Index {Claimed}`), attributes `IndexBoost` (IncomeService multiplies) and `IndexRewardsReady`. ResearchService gained `FreeHints` (saved) and `AddFreeHints`.
- IndexController: 📖 at (0,12,1,-288), panel 720x520 with UIScale, 60 rows per page.

## Phase 8 notes (place v43)

- ExplorationConfig (Shared) + ExplorationService build Map.Exploration: one Titan and one Shrine per biome, a chest at every Hidden spawn region, and a Weather Crystal at a random nest while a weather event runs.
- Titans: feed 20 x tier food (5 per press). Waking one gives cash (2K ... 30M), 5 resources and +3% gems for every awake Titan (saved, permanent).
- Chests open once per player: cash (500 ... 6M), 5 food, 1-2 resources. Shrines: 10-minute x1.5 gem blessing, 1 hour cooldown, stacking up to 30 minutes.
- Weather crystals: 3 resources + 1 free recipe hint. Locked biomes refuse everything except Meadows.
- Saved as Exploration {Titans, Chests, Shrines, BlessingUntil}. FeedingService.TakeFood added; gem output x ExplorationConfig.GemMultiplier(player).
- Caves and puzzles are not separate geometry yet: chests in hidden spots stand in. Titan models are placeholders.

## Phase 9 notes (place v45)

- WorkshopConfig (Shared), WorkshopService, WorkshopController (🔨 button next to 📖). Remote WorkshopAction (GetState / Craft / ToggleSeller). Saved as Workshop {Machines, Gear, AutoSell}.
- Machines, 3 levels each, run every second-tick while you play: Auto Feeder (45/20/8 s, FeedingService.FeedPen on every pen), Gem Collector (60/30/10 s, quiet CollectAll), Gem Silo (basket cap 1,000/2,500/6,000), Auto Seller (120/60/30 s at 80/90/100% value, switchable so gems can be kept for Gem Fusion).
- Gear (one-time): Forager Gloves (+2 forage food), Jet Boots (+4 speed), Vac Nozzle (+5 Blaster range), Big Tank (+4 tank), Lucky Charm (+0.5 luck), Gem Polisher (+15% gem sale value).
- Costs = cash + biome resources; later levels need later-biome resources.
- Patches: UpgradeService.Bonus hook + Refresh (values include gear); GemService.PileCap / SellMultiplier hooks, Collect/CollectAll quiet flag, SellAll(rate). UpgradeService live source is the Phase 4 file plus Phase9_Patches_CommandBar.lua.
- Machines do not run while offline (same as care being frozen offline).

## Phase 10 notes (place v46)

- Migration test: a hand-made v1 save (old blobs with no care stats, a slot past capacity, a bad slot, a removed species, an old "Mystic" biome, tank blob, upgrades) was written to the owner's DataStore key, loaded and saved again. Result: 5 blobs restored with default care, removed species dropped with a warning, Mystic became Frozen, tank and upgrades kept, every ranch system started at defaults, and the record was re-saved as v2 with all new sections. The owner's real save was backed up first and restored afterwards (checked by loading it).
- Trick used: Studio refuses DataStore writes from Edit, so the test record was written from a Play server with a foreign session lock that expires about 40 seconds later. That stops the Play session's own save on Stop from overwriting it.
- Fix: FeedingService gives a welcome food pack (10 of the cheapest food for every diet) when a player has no Feeding save yet (new or migrated players).
- Balance: FusionConfig.GenerationCost floors Gen 3 $50K, Gen 4 $500K, Gen 5 $5M, Gen 6 $50M. Gen 5 used to cost $75K but earns about $80K/s with gems, so the new prices pay back in 1-3 minutes. Averages per generation (passive / gem $/s if always fed): G1 44/203, G2 218/1015, G3 216/1008, G4 1.5K/6.9K, G5 14K/66K, G6 57K/266K.
- Mobile: MobileLayoutController scales the side buttons, Blaster buttons and banners with screen height (reference 700 px, min 0.55). Below 520 px the 📖 🔨 🍎 🏠 🗺️ buttons move into one row at the bottom-left, and the Fusion Lab bar is kept short. Desktop is unchanged.
- Multiplayer: the server holds 60 fps (worst frame 25 ms) with one player and about 7,300 parts. A real 8-player run needs Studio Test > Clients and Servers (8 players), which these tools can't start: left for the owner.
