# Decisions made while you were away (from 8:34 PM, Dec 14)

## Ranch Phase 2 (living blobs and habitats)
1. The 64 slots become 4 pens of 16 (two rows each). The existing capacity upgrades (16/32/48/64) now unlock pens, so no new upgrade was needed.
2. Habitat prices (placeholders, easy to change in HabitatConfig): Standard free, Aquatic $5K, Volcanic $25K, Frozen $100K, Shadow $500K. Changing a pen's habitat later costs the same again.
3. Each foundation species got a home habitat from its category (Aquatic → Aquatic, Fantasy/Cosmic dark ones → Shadow, fire ones → Volcanic, ice ones → Frozen, the rest Standard). Hybrids take the first special habitat of their parents.
4. Comfort: right habitat 100%, Standard pen for a special species 70%, wrong special habitat 40%. Happiness drifts toward comfort.
5. Blob wandering is worked out on each player's own computer (no network cost); the server only decides care stats and states like sleeping. Different players may see a blob in slightly different spots, which is only cosmetic.
6. Care stats are saved but don't change income yet; that switches on in Phase 4 with food and gems.

## Ranch Phase 3 (Blob Blaster and tanks)
7. The old backpack became the Blaster's tank (same upgrade, renamed "Blob Tank"); "Collect Range" is now "Blaster Range" and the Blaster reaches 2.5x that value (25 studs at start, 62 at max).
8. Blobs no longer unload by themselves when you walk home. You fire them into the pen you aim at (or press UNLOAD). One switch in BackpackService turns the old auto-unload back on.
9. Controls: hold left click (or the SUCK button) to suck, F (or FIRE) to shoot, UNLOAD to empty the tank at home. Phones get the same three buttons and aim with the camera centre.
10. The tank fires blobs first-in, first-out. The old "Collect" prompt on wild blobs stays as a fallback.
11. The Blaster model is a simple placeholder (green body, yellow nozzle, glass tank) until you do the art pass.
12. Gem value = species income x feed cooldown x 70/15, so gems make about 70% of earnings and passive income about 15%. Favourite food doubles gems; happy blobs (80+) give x1.25, unhappy (<40) x0.75.
13. Each pen has a gem basket at its east end: press E to collect, R to feed that pen. Baskets hold up to 500 gems.
14. Gems can be sold anywhere from the 🍎 Food & Gems panel (no need to walk to a sell point).
15. Food Stand sells 33 foods across 6 diets; prices scale with rarity of the diet. Feed all uses favourite food first, then the food you have most of.
16. Every plot has a garden of 3 beds (carrot, apple, lettuce by default; R to change crop), growing every 20 s up to 12 each.
17. Passive income now scales from 60% to 100% with blob happiness.
18. Hunger only goes down while you are online, so nobody comes back to starving blobs.
19. Gem Fusion: one blob + gems of another species makes exactly what fusing the two blobs would. Gems needed by the gem species' rarity (Common 10 up to Divine 140); the normal cash fusion cost still applies. The mutation of the blob is kept.
20. Research lives in the Fusion Lab (🔬 button): Recipe Scanner $10K (hints half price), Gem Fusion $25K, Efficient Reactor $150K (fusions 25% cheaper), Primordial Lab $5M (needs Gem Fusion, unlocks Gen 6).
21. Generation 6 = 3 Primordial recipes made from pairs of the Gen 5 blobs (Divine rarity, at least $1M to fuse). Their income is (parents) x2 because Gen 5 blobs already earn a lot; x8 gave one blob $345K/sec.
22. 💡 Hints cost cash by the picked blob's generation ($500 for wild up to $500K for Gen 6) and point to a partner you've already found when possible. Hints are saved in the Research list.
23. The fusion preview shows a small silhouette: black with "?" for an undiscovered result, coloured once you know it.
24. The big NEW DISCOVERY animation plays for new hybrids and new Epic-or-rarer wild species only (common catches just get the usual banner). Tap to skip.
25. Mutations now count in full for gems, but only a quarter of the bonus counts for passive income, capped at x6 (Shiny x1.25, Rainbow x2.75, Divine x6). This lowers passive income for players who already own big mutations, on purpose, so gems stay the main income.
26. Mastery: every meal gives 10 XP (20 with favourite food). Levels 1-50; Lv 10 takes about 80 meals, Lv 50 about 4,000. Each level gives +2% gems per meal and +1% passive income (Lv 50: x1.98 gems, x1.49 income).
27. Mastery badge sits on the blob's name tag: ⭐ from Lv 2, 🌟 from 10, 💫 from 25, 👑 at 50 (e.g. "Fox Blob ⭐6").
28. Fused blobs keep 25% of both parents' XP, capped at Lv 10 (as planned in Phase 1). Gem Fusion uses only the blob's XP.
29. Nursery breeding now also costs food of the species' diet (Common 2 up to Divine 25), on top of the cash cost.
30. Nursery babies copy their parent's mutation only 30% of the time, and only up to Rainbow. Glitched and rarer mutations are never copied, so they can't be farmed.
31. Every biome has wild food plants (6 in Meadows around the sanctuary, 8 in each other biome, 62 total). Hold E to forage 2-4 of that biome's foods; each plant regrows for you after 2 minutes. Plants in locked biomes can't be used.
32. Each biome has one resource that drops 20% of the time when foraging (Lucky Clover, Sun Pollen, Jungle Vine, Pearl, Magma Shard, Frost Crystal, Sugar Gem, Stardust Core). They're saved and will be used for crafting in Phase 9.
33. The 📖 Index button opens the Blob Encyclopaedia: tabs for all 8 categories plus Hybrids and Advanced, search (only finds species you've discovered, so no spoilers), diet, favourite food, habitat, gem, mutations found and the recipe for hybrids. Undiscovered wild species say which biome they live in.
34. Index milestone rewards at 10, 25, 50, 100, 200, 400, 700, 1,000, 1,500 and all 2,096 species: cash, food, free recipe hints and permanent income boosts (+52% in total). A red "!" shows on the 📖 button when one is ready. Your account has the 10-species reward waiting to claim.
35. Every biome has a sleeping Titan Blob (Meadows bear, Fruit pineapple, Jungle tiger, Coral octopus, Ember dragon, Frozen crystal, Candy candy, Cosmic galaxy). Feed it 20 x the biome's tier in food to wake it: a big cash reward, 5 resources and a permanent +3% gems per awake Titan.
36. Treasure chests sit at the hidden spots in each biome. Each player can open each one once (cash, food, resources).
37. Each biome has a shrine: pray for a 10-minute x1.5 gem blessing, once an hour, stacking up to 30 minutes.
38. During weather events a glowing Weather Crystal appears at a random nest; grabbing it gives 3 resources and a free recipe hint.
39. Caves and puzzles weren't built as new terrain yet; hidden chests stand in for them. Titan models are placeholder balls like the other blobs.
40. Automation and crafting live in a 🔨 Workshop panel (button next to the 📖 Index) rather than a building, so it works anywhere and on mobile.
41. Four machines with 3 levels each: Auto Feeder, Gem Collector, Gem Silo (bigger baskets) and Auto Seller. The Auto Seller pays 80%/90%/100% of gem value by level and has an ON/OFF switch so you can keep gems for Gem Fusion.
42. Six pieces of gear, crafted once and always on: Forager Gloves, Jet Boots, Vac Nozzle, Big Tank, Lucky Charm, Gem Polisher. Gear stacks on top of cash upgrades.
43. Everything costs cash plus biome resources; higher levels need resources from later biomes, so exploring unlocks better automation.
44. Machines only run while you're in the game (offline progress stays frozen, like blob care).
45. To test old-save migration for real, I wrote a fake old save to your Studio test account, loaded it, then put your own save back. I checked it afterwards: your account has your 2 blobs and your cash as before.
46. New players, and players coming from old saves, get a welcome food pack: 10 of the cheapest food for every diet, so they can feed whatever they catch.
47. Later fusions cost more: Gen 3 $50K, Gen 4 $500K, Gen 5 $5M, Gen 6 $50M (Gen 5 cost $75K before but earns about $80K a second, so it paid for itself in a second).
48. On phones the side buttons, Blaster buttons and banners shrink with the screen, and on short screens the side buttons move into one row along the bottom-left. Desktop looks the same as before.
49. A real 8-player test needs Studio's Test > Clients and Servers with 8 players, which I can't start from here, so that one is for you. With one player the server runs at a steady 60 fps.

## Ranch base redesign (14 Dec, place v51)
50. 8 ranches (your final call), at 45° steps around the meadow, gates facing the middle at 190 studs out. Max Players stays 8: set it on Creator Hub before launch.
51. Stages are Starter 64x64, Advanced 96x96 and Expert 128x128 (Master removed as you asked). They follow Ranch Size: Advanced at 32 blobs, Expert at 48.
52. To fit 128-stud ranches, the central meadow grew from 262 to 350 studs and every biome moved 90 studs further out; the island is now 1,050 studs across (radius) instead of 960. Terrain was regenerated.
53. Corrals are 8 blobs each, so 8 corrals in total (2 / 4 / 6 / 8 open at 16 / 32 / 48 / 64). Old saves with 4 pens of 16 move over automatically: each old pen's habitat goes to the 2 corrals that replace it, and its gem pile to the first of them. Your own save already moved over.
54. The gold Upgrades pad and blue Expand pad sit either side of the house. "Plot Size" is now called "Ranch Size".
55. The Gem Market machine sells your whole gem bag (only at your own ranch). The Nursery hut and Fusion Lab console open the same windows as the meadow ones, and the Workshop building opens the Workshop.
56. Most buildings are solid; fences, paths, flowers and corral energy walls are walk-through so you can always reach your blobs.
57. Unclaimed ranches show a Starter ranch with 2 empty corrals and a "Free Ranch" sign.

World expansion (Phase 1)
58. Island is about 5,600 studs across (ocean to 6,300). The hub and plaza stay in the middle; the 8 ranches sit around it with their gates 640 studs out; biomes are about 2,000 studs out and each is roughly 1,400 studs wide.
59. Each ranch has room for a 400 x 400 Master Sanctuary from the start, so growing never moves anything. Tiers: Starter 4 habitats, Expanded 8, Advanced 12, Expert 15, Master Sanctuary 18 (never more). Ranch Size costs $2.5K / $75K / $2.5M / $25M (placeholders).
60. New "Habitat Size" upgrade: 4 -> 8 blobs per habitat for $10K / $100K / $1M / $10M (placeholders). Max is 18 x 8 = 144 blobs.
61. Old saves: Ranch Size levels carry over (old 16/32/48 blobs = 4/8/12 habitats of 4). The old top level (64 blobs) becomes 15 habitats plus a free Habitat Size level, so nobody loses space. Your save is now an Expanded Ranch (8 habitats of 4).
62. Every ranch now has a garage (with the pad vehicles will appear on); Advanced adds the Blob Exchange terminal and a second garden; Master adds a grand fountain.
63. Bigger biomes got about 4.5x more trees and props, 8 nests each (was 3), and more wild blobs at once (Meadows 30, others 24).
64. Added 5 waterfalls (where each river starts), a crystal cave in every biome and 10 forest groves in the outer meadow. They're placeholder art like everything else.
65. Wild blobs never spawn inside a ranch.
66. The world map now covers the whole bigger island. Old map exploration progress is kept but lines up with the new, bigger grid, so a few squares may show as explored in the wrong place.
67. Road network: a cream ring road round the hub, one main road from the ring into each of the 7 locked biomes, a big loop road round the outer meadow, a loop inside each biome and dirt trails to each cave. Ranches connect to the ring by short wide roads.
68. Roads and trails never cut through the ridges between biomes, so nobody (or their vehicle later) can skip a locked gate.
69. Bridges and tunnels are placed automatically wherever a road meets water or a steep hill (9 bridges, 22 tunnels right now). Steep mountain sections get guard rails.
70. Roads are painted into the terrain itself (not parts), which keeps the part count down for streaming later.
