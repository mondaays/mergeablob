# Phase 5: Biomes

Seven new islands ring the main island (Blob Meadows). Each one is reached by a bridge with a glowing gate. Hold **E** at a gate to unlock that biome with cash. After that the gate opens for you, but stays closed for players who haven't unlocked it.

| Biome | Cost | Species |
|---|---|---|
| 🌼 Blob Meadows | free | basic, aqua, cat, dog, bunny, fox, bear, wind |
| 🍓 Fruit Paradise | $2.5K | apple, banana, strawberry, watermelon, lemon, blueberry, pineapple, cherry |
| 🌴 Wild Jungle | $15K | monkey, tiger, panda, mushroom, bamboo, leaf, moss, flower, cactus |
| 🐚 Coral Kingdom | $75K | shark, octopus, dolphin, turtle, jellyfish, crab, axolotl, whale |
| 🌋 Volcanic Valley | $250K | flame, lava, lightning, earth, dragon, phoenix |
| 🍭 Candy Kingdom | $1M | chocolate, donut, pizza, cookie, icecream, honey, marshmallow, candy |
| 🔮 Mystic Realm | $10M | unicorn, ghost, demon, angel, fairy, slimeking, crystal, frost |
| 🌌 Cosmic Dimension | $100M | moon, sun, star, galaxy, void, cosmic, meteor, eclipse, cloud |

## Spawning

- Every biome spawns its own species, up to its `MaxWild` (Meadows 14, the others 8). A biome only spawns while someone in the server has unlocked it.
- Each spawn rolls a rarity first: Common 50%, Uncommon 25%, Rare 15%, Epic 7%, Legendary 2%, Mythical 0.8%, Divine 0.19%, Secret 0.01%. It then picks one of the biome's species of that rarity.
  - If a biome has no species of the rolled rarity, the chance goes to the nearest more common rarity it does have.
  - Rarities rarer than the biome's rarest species are left out.
- Rare+ wild blobs sparkle, and Legendary+ ones also get a light beam.
- When a Legendary+ blob spawns, the whole server is told the biome and that it despawns in 2:00. Other blobs last 90 seconds.
- After catching a Legendary+ blob, a player waits 60 seconds before they can catch another one.
- If you get into a biome you haven't unlocked, you are sent home.

## Files

| File | Where |
|---|---|
| BiomeConfig.lua | ReplicatedStorage > Shared |
| SpawnConfig.lua (replaced) | ReplicatedStorage > Shared |
| BiomeService.lua | ServerScriptService > Server > Services |
| WildBlobService.lua (replaced) | ServerScriptService > Server > Services |
| BiomeController.lua | StarterPlayerScripts > Client > Controllers |
| GameServer / ClientMain | small edits |
| BiomeMap_CommandBar.lua | builds Workspace > Map > Biomes (the installer runs it) |

Install: paste `Phase5_Install_CommandBar.lua` into the Command Bar in edit mode.
