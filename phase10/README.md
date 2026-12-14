# Phase 10: Weather events

Every 15-20 min (first one 5-8 min after server start) a random server-wide event runs for 3 min: Rainstorm, Meteor Shower, Rainbow Event, Blood Moon, Golden Hour, Super Bloom. Banner under the biome label (y=42, 30 px) with icon, name, description and mm:ss countdown.

## Files and where they go
| File | Location |
|---|---|
| WeatherConfig.lua (new) | ReplicatedStorage > Shared |
| WeatherService.lua (new) | ServerScriptService > Server > Services |
| WeatherController.lua (new) | StarterPlayerScripts > Client > Controllers |
| SpawnConfig.lua (patched, from phase5) | ReplicatedStorage > Shared |
| WildBlobService.lua (patched, from phase5) | Server > Services |
| MutationConfig.lua (patched, from phase4) | ReplicatedStorage > Shared |
| FusionService.lua (patched, from phase4) | Server > Services |
| GameServer.server.lua, ClientMain.client.lua (patched, phase5) | require, Init, Start lines only |

## Remotes / Instances
None new. Uses existing Remotes.Notify. Sets workspace attributes `Weather` (event Id or nil) and `WeatherEndsAt` (server time). The client creates a `WeatherEffects` folder in workspace and a `WeatherTint` ColorCorrectionEffect in Lighting while events run. No map parts.

## Design notes / guesses
- Boost values (x3 to x6 spawns, x4 to x5 mutations) are guesses; tune in WeatherConfig. Spawn keys: species id (wins) or `category:<Category>`.
- "Aqua" = species `aqua`; "Cosmic" = category Cosmic; Super Bloom = categories Fruit and Nature.
- WeatherService does not require WildBlobService (WildBlobService requires it). No cycle.
- Mutation/Spawn hooks are unchanged with no boosts; verified with /tmp/luau/luau (old vs new GetChances over several luck values, Roll, RollSpecies). All files pass luau-compile.
- Phase 6+ may have a newer MutationConfig/FusionService/SpawnConfig: rebase PATCHES.md pairs if so.

## Play-test
1. Install files, apply patches, press Play. Command bar (server): `require(game.ServerScriptService.Server.Services.WeatherService).StartEvent("Rainstorm")`
2. Check banner, countdown, lighting fade, rain; try MeteorShower (meteors), BloodMoon (red tint), then `.StopEvent()` and confirm lighting/effects restore.
3. During Rainstorm wild spawns should show many Aqua blobs in Blob Meadows; fuse repeatedly to see more Frozen.

## Note on GameServer and ClientMain
`GameServer.server.lua` and `ClientMain.client.lua` in this folder are the **integrated** versions now installed. They combine Phases 6, 7 and 10. Use these copies, not the ones in phase6/ or phase7/.
