# Blob Island redesign

The person's open-world island brief, built in sub-steps. Phase 9 (Index UI) is on hold until the island is done.

| Step | What | Status |
|---|---|---|
| 1 | Island terrain, coastline, elevation and biome layout | Installed and Play-tested (place v20) |
| 2 | Blob Meadows and the player sanctuaries | Installed and Play-tested (place v22) |
| 3 | Natural pathways and remaining biome terrain | Installed (place v24): landmarks + scenery in all 7 biomes |
| 4 | Secure biome unlocking (natural barriers, unlock screen) and saving | Installed and Play-tested (place v26) |
| 5 | Biome-specific wild blob spawning | Installed and tested (place v27): nests + hidden spots |
| 6 | Decoration, lighting and sound | Installed (place v28); ambient sound ids still to choose |
| 7 | World map, secrets and fast travel | Map, fog of war and fast travel installed (place v30); secrets (chests, shrines, caves) move to Ranch Phase 8 |
| 8 | Performance and multiplayer testing | Not started |

## Step 1: what was built
- **Terrain island** about 2,000 studs across in a 2,400-stud ocean (StreamingEnabled is on). Irregular coastline, beaches, sea cliffs under the high biomes, underwater shelf.
- **Layout** (WorldConfig, shared by server and client): Blob Meadows in the middle with the flat sanctuary (radius 262, height 0) where the 8 plots already sit. The other biomes ring it, each reached by a winding path that leaves the sanctuary through a gap between plots:
  Jungle ESE (22.5°), Coral Coast SSE (67.5°), Fruit Paradise WSW (157.5°), Candy Kingdom WNW (202.5°), Frozen Highlands NNW (247.5°), Cosmic Peaks NNE (292.5°, highest, ~140+ studs), Ember Valley ENE (337.5°, with a volcano and lava crater).
- **Borders**: wobbly boundaries with rock ridges between biomes; paths cut canyons through them. Character max slope is 50° so the ridges can't be climbed.
- **Biomes renamed/re-priced** (BiomeConfig): Fruit $2.5K, Jungle $15K, Coral Coast $75K, Ember Valley $250K, Frozen Highlands $1M (new, replaces Mystic Realm; saved "Mystic" unlocks become Frozen), Candy $5M, Cosmic Peaks $25M. All 64 foundation species are still placed, one biome each.
- **BiomeService** now asks WorldConfig which biome a position is in (sends players out of locked biomes as before). **WildBlobService** picks spawn spots inside each biome on dry, gentle terrain by raycast.
- Old floating biome islands, the square main-island part and 42 stray trees were removed.

## Files
| File | Location |
|---|---|
| WorldConfig.lua (new) | ReplicatedStorage > Shared |
| BiomeConfig.lua (replaced) | ReplicatedStorage > Shared |
| WorldGenerator.lua (new, edit tool) | ServerStorage > WorldTools |
| WorldBuilder.lua (new, edit tool) | ServerStorage > WorldTools |
| BiomeService.lua (patched) | ServerScriptService > Server > Services |
| WildBlobService.lua (patched) | ServerScriptService > Server > Services |

Rebuild the island after changing WorldConfig (Edit mode, command bar):
```lua
local B = require(game.ServerStorage.WorldTools.WorldBuilder)
require(game.ServerStorage.WorldTools.WorldGenerator).Generate()
B.BuildEntrances()
```
Studio caches required modules in the command bar: after editing a module, replace the instance (clone + destroy) before requiring it again.

## Tests (step 1)
- 4 of 4 spawn attempts succeeded in every biome, at believable heights (Meadows ~4, Coral ~0, Cosmic 150+).
- Teleporting into locked Jungle sent the player home; unlocked Fruit Paradise was allowed and the biome label showed it.
- No errors in Output.

## Step 2: Blob Meadows and sanctuary (place v22)
- MeadowsBuilder (ServerStorage.WorldTools): paths from the plaza to every biome, 4 ponds and a waterfall, trees, boulders, mushrooms, flowers, signposts.
- Sanctuary buildings: Fusion Lab dome, Blob Nursery egg hut, Upgrade Shop (was Blob Shop), Travel Gate (fast travel, coming in step 7), How to Play board, global leaderboard.
- MeadowsController (client) opens the Nursery and Upgrade windows from their prompts. LeaderboardService keeps the top collectors in an OrderedDataStore.

## Fusion fix: mutations carry over (fusionfix/FusionService.lua)
A fused blob keeps the best mutation of its two parents. The fusion roll can upgrade it, never downgrade it (Shiny + Normal is always at least Shiny).

## Step 3: biome landmarks and scenery (place v24)
BiomeBuilder (ServerStorage.WorldTools) dresses each outer biome with a landmark at its centre and themed scenery, keeping paths, gates, beaches and water clear. Output: Workspace.Map.BiomeDecor.<BiomeId>, about 3,650 parts in all.

| Biome | Landmark | Scenery |
|---|---|---|
| Fruit Paradise | The Great Fruit Tree | fruit trees, giant fruit, fruit crates |
| Wild Jungle | Temple of the Ancients | tall jungle trees with vines, ferns, bushes, mossy ruins |
| Coral Coast | Coral Lighthouse | palms, coral, shells, starfish |
| Ember Valley | The Ember Forge + lava glow and smoke in the volcano crater | basalt pillars, obsidian spikes, lava rocks, dead trees |
| Frozen Highlands | The Frost Spire | snowy pines, ice crystals, snowmen |
| Candy Kingdom | Gingerbread Castle | lollipops, candy canes, gumdrops, chocolate |
| Cosmic Peaks | Star Observatory | crystal clusters, floating rocks, star orbs |

WildBlobService now treats scenery as a blocker, so wild blobs never spawn inside trees or landmarks.

## Step 4: secure unlocking (place v26)
- BarrierBuilder (WorldTools) puts a natural barrier in every entrance: bramble hedge (Fruit), vine curtain (Jungle), coral reef wall (Coral), lava-rock wall (Ember Valley), ice wall (Frozen), gumdrop wall (Candy), star veil (Cosmic).
- BiomeController (client): press E at a gate to open the unlock screen (picture card, description, blob families, landmark, cost, live cash, Unlock button). When a biome unlocks, its barrier sinks away with a chime and sparkles, on that player's screen only.
- Server: BiomeService.Unlock still checks everything and takes the cash (UnlockBiome remote, rate limited); unlocks are saved by DataService; anyone inside a locked biome is sent home.

## Step 5: spawn regions (place v27)
- SpawnRegionBuilder (WorldTools) places 3 Blob Nests per biome (twig nest with eggs, "🪺 Blob Nest" label) and 1 hidden spot behind each landmark (behind the waterfall in Blob Meadows): Workspace.Map.SpawnRegions.
- SpawnRegionService: 35% of a biome's spawns go to a nest, where Rare+ blobs are twice as likely; 8% go to the hidden spot, where Epic+ are 4x as likely and Commons half as likely. Weather multipliers still apply on top. Wild blobs carry a SpawnRegion attribute.
- Tested: 4,000 Fruit rolls per kind: Rare 17% normally, 28% at a nest; 30 Meadows spawns gave 18 plain, 10 nest, 2 hidden.

## Step 6: biome lighting and ambience (place v28)
EnvironmentController (client) tweens Lighting, Atmosphere and a BiomeColor colour correction to each biome's mood over 3 s when you enter it (warm gold in Fruit Paradise, humid green Jungle, turquoise Coral Coast, smoky orange Ember Valley, icy blue Frozen Highlands, pastel Candy Kingdom, violet Cosmic Peaks). A camera-following emitter adds light particles (snow, embers, sparkles, fireflies, petals, sprinkles, bubbles). Weather events keep control of lighting while they run. Ambient loops: paste Creator Store audio ids into SOUND_IDS at the top of the module.

## Step 7: world map and fast travel (place v30)
- WorldMapController (client): press M or the map button (bottom left) for the island map: biome colours, paths, fog of war, your position and facing, other players, biome labels with lock and price. Tap an unlocked biome to fast travel; Home button goes to your plot.
- FastTravelService (server): validates the destination (known, unlocked, alive, 8 s cooldown) and lands you 40 studs in front of the biome's landmark. Discovery is a 64x64 grid (150-stud reveal radius) saved by DataService as MapDiscovery (hex string).
- Secrets (treasure chests, shrines, hidden caves, Titan Blobs) are now part of the Ranching plan, Phase 8.
