# Phase 7: data saving and loading

## What's new
`DataService` saves and loads progress with DataStoreService (no libraries).
Store "MergeABlob_v1", key "Player_<UserId>", `Version = 1` plus a `Migrate` function that fills missing/bad fields and keeps unknown ones.

Saved: Cash, plot Blobs (species, mutation, slot), Discoveries, Upgrades, Backpack, Biomes, Nursery (only if a NurseryService ModuleScript exists next to DataService), TotalPlayTime, FirstJoin.

- Load on join through UpdateAsync, which also takes the session lock (`SessionJobId` + `LockTime`; a lock older than 30 min is stale). 3 tries, backoff 2 s / 4 s (6 s when another server holds the lock). On failure the session is marked not saveable (nothing is ever written) and the player gets a notification.
- Save through UpdateAsync (aborts if another server holds a fresh lock). Autosave every 120 s, save on PlayerRemoving (releases the lock), BindToClose saves everyone in parallel and waits up to 25 s.
- Players who leave while loading are never saved; their lock is released.
- Studio with API access off: DataStore errors are caught, one warning is printed, and the game plays without saving.

## Files and where they go
| File | Destination |
|---|---|
| DataService.lua | ServerScriptService > Server > Services > DataService (new ModuleScript) |
| GameServer.server.lua | replaces Server > GameServer (patched phase5 copy) |
| DiscoveryService.lua | replaces Services > DiscoveryService (InitPlayer now takes saved data, silently) |
| BackpackService.lua | replaces Services > BackpackService (InitPlayer now takes saved data) |

PATCHES.md has the same changes as OLD/NEW pairs. No new Remotes, Instances or map parts. It uses the existing `Notify` remote.

## Enable Studio API access
Game Settings > Security > turn on "Enable Studio Access to API Services" (the place must be published/saved to a Roblox game). Without it you get one warning in Output and the game works without saving.

## Play-test steps
1. Enable API access, then Play (or Local Server with 1 player). Output should show no DataService warnings.
2. Earn cash, catch/fuse some blobs, buy an upgrade, unlock a biome, put a blob in your backpack (carry it away from your plot), discover a new species.
3. Stop the session (or leave). Wait for the save to finish.
4. Play again: cash, plot blobs on the same slots, upgrades, biomes, backpack, discovery count and title must all be restored, with no "NEW DISCOVERY" popups for old species.
5. Disable API access and Play: expect one warning and normal play.
6. Optional: join, then leave within a second or two of loading, then rejoin: data must be intact.

## Notes and guesses
- A brand new record is detected by "no stored data" and gets `EconomyConfig.StartingBlobs` and starting cash. Players with disabled/failed saves also start from defaults.
- If a saved blob's slot is now taken or does not exist it goes to a free slot, then to the backpack. Unknown species are dropped with a warning.
- If saved blobs contain a species missing from the saved Discoveries, a discovery notification will fire (only for old or hand-edited data).
- Another PATCH to DiscoveryService (Phase 6) or GameServer must be merged with these; the patches touch only InitPlayer, the require lines, onPlayerAdded and onPlayerRemoving.
- Unit tests of Migrate, lock logic, save/load round trip and the Studio-disabled path were run with stubs and passed (not shipped; needs Roblox for the real thing).
