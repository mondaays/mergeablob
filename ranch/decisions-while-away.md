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
