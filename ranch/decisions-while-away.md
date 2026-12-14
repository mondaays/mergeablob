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
