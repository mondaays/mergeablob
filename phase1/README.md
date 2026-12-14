# Merge a Blob: Phase 1 (folders and map)

Phase 1 sets up the project's folders, the three config scripts (blob levels, money, mutations) and the whole map. Nothing is playable yet. You can walk around the map, and the Output window confirms that everything is in place.

You only need to paste **two scripts** into Studio. The other files are copies, so you can read them or paste them in by hand.

| File | What it is |
|---|---|
| `1_SetupFolders_CommandBar.lua` | **Paste this first.** It creates all folders and scripts. |
| `2_GenerateMap_CommandBar.lua` | **Paste this second.** It builds the map. |
| `BlobConfig.lua` | Copy of the 15 blob levels (made by step 1) |
| `EconomyConfig.lua` | Copy of the money and progression numbers (made by step 1) |
| `MutationConfig.lua` | Copy of the mutation chances (made by step 1) |
| `GameServer.server.lua` | Copy of the Phase 1 server check script (made by step 1) |
| `ClientMain.client.lua` | Copy of the Phase 1 client check script (made by step 1) |

---

## Before you start

1. Open Roblox Studio and create a new place from the **Baseplate** template (or open the place you already made for this game).
2. Open these windows from the **View** tab (or the **Window** menu in newer Studio):
   - **Explorer**, which shows everything in the game
   - **Output**, where the scripts print messages
   - **Command Bar**, a one-line box at the bottom of Studio where you can run code
3. Make sure you are **not** playtesting. The Play button should not be active.

---

## Step 1: Create the folders and config scripts

1. Open `1_SetupFolders_CommandBar.lua` in any text editor (Notepad, TextEdit or VS Code).
2. Select all (Ctrl+A, or Cmd+A on Mac) and copy (Ctrl+C).
3. Click in the **Command Bar**, paste (Ctrl+V) and press **Enter**.
4. In **Output** you should see several `Created ...` lines, then:
   `[Merge a Blob setup] Done. Created ... new items ... Next: run GenerateMap.`

The script creates this structure (check it in Explorer):

```
ReplicatedStorage
├── Shared                (Folder)
│   ├── BlobConfig        (ModuleScript)  15 blob levels
│   ├── EconomyConfig     (ModuleScript)  prices, slots, rebirth numbers
│   ├── MutationConfig    (ModuleScript)  mutation chances
│   └── Modules           (Folder)        BlobModelGenerator arrives in Phase 2
└── Remotes               (Folder)        RemoteEvents arrive in Phase 2/3
ServerScriptService
└── Server                (Folder)
    ├── GameServer        (Script)        Phase 1 checks
    └── Services          (Folder)        DataService, PlotService... later
ServerStorage
└── BlobAssets            (Folder)
StarterPlayer
└── StarterPlayerScripts
    └── Client            (Folder)
        ├── ClientMain    (LocalScript)   Phase 1 check
        └── Controllers   (Folder)        UIController... later
```

You can run Step 1 again safely. It **never overwrites** a script that already exists, so your own edits to the configs are kept.

## Step 2: Build the map

1. Open `2_GenerateMap_CommandBar.lua`, select all and copy.
2. Click in the **Command Bar**, paste and press **Enter**. It takes a second or two.
3. In **Output** you should see:
   `[Merge a Blob map] Done! Built 8 plots with 64 slots each (16 unlocked), ... parts total.`

The script removes the template's grey Baseplate and its SpawnLocation, because the map brings its own. Everything it builds goes into **Workspace > Map**. Running it again deletes the old Map and builds a new one. **Ctrl+Z** (Cmd+Z) undoes it.

> ⚠️ Don't add your own parts inside `Workspace > Map`. They are deleted when you run the map script again. Put your own builds in a different folder.

## Step 3: Save

**File > Save to Roblox** (or Ctrl+S). Publishing isn't needed until Phase 5 (saving player data).

---

## Testing checklist

**In edit mode (after Step 2):**

- [ ] Explorer shows the folders from the tree in Step 1.
- [ ] Double-click `BlobConfig`. It lists 15 blobs, from Basic Blob ($1) to God Blob ($4,782,969).
- [ ] Workspace has a `Map` folder with `Ground`, `Plots`, `Center` and `Decorations` inside.
- [ ] `Map > Plots` has `Plot1` to `Plot8`.
- [ ] Open `Plot1 > Slots`. It has `Slot_01` to `Slot_64`.
- [ ] Click `Slot_01` and look at **Properties > Attributes**: `Unlocked` is ticked. `Slot_17` has it unticked.
- [ ] In the 3D view, each plot has 2 bright rows of slots (16 unlocked) and 6 faded grey rows (locked).
- [ ] Each plot has a coloured sign that says "Unclaimed Plot / PLOT n", a green **BUY BLOB $50** pad and a blue **EXPAND PLOT** pad.
- [ ] The middle of the map has a spawn pad, a giant smiling green blob, a striped **BLOB SHOP**, a purple **REBIRTH** portal with particles and a **TOP COLLECTORS** board.
- [ ] There are trees between and behind the plots, plus three big coloured blobs.

**In Play mode (press Play / F5):**

- [ ] You spawn in the middle, near the giant blob.
- [ ] Output shows (green or white text, no orange warnings):
  - `[Merge a Blob] Phase 1 OK: 15 blob levels, 5 mutations, 8 plots with 16/64 slots. Top blob: God Blob ($4782969/sec).`
  - `[Merge a Blob] Client ready. It can see 15 blob levels.`
  - `[Merge a Blob] <your name> joined. Plots and blobs arrive in Phase 2.`
- [ ] You can walk along the paths into every plot through the gap in its front fence.
- [ ] The text on signs, pads, the shop, the portal and the leaderboard faces you as you walk from the middle.
- [ ] Press **Stop** when done.

**Optional:** **Test > Clients and Servers**, set 2 players and press **Start**. Both players should spawn and print the messages above.

---

## If something goes wrong

| Problem | Fix |
|---|---|
| Nothing happens when you press Enter | Click inside the Command Bar first. Make sure you pasted the **whole** file, from the first `--[[` to the last line. |
| `Stop the playtest first` | You were in Play mode. Press Stop, then run the script again. |
| Red error mentioning `Source` or `UpdateSourceAsync` | Collaborative editing (Team Create) may be blocking it. Create the scripts by hand: add the ModuleScript, Script or LocalScript in the place shown in the tree, name it exactly as shown, and paste in the matching file (`BlobConfig.lua` and so on). |
| `Set Max Players to 8 yourself` | Not an error. Studio won't let scripts change it. Before launch, set Max Players to 8 on Creator Hub (your place > Configure). |
| `PROBLEM: Workspace > Map is missing` in Play mode | Run Step 2 in edit mode, then press Play again. |
| `PROBLEM: Found 0 plots` or a slot count is wrong | Someone renamed or moved things inside `Map`. Run Step 2 again. |
| `Infinite yield possible on ... Shared` | Step 1 hasn't been run in this place, or `Shared` was renamed. Run Step 1. |
| Spawn happens somewhere odd | There is another SpawnLocation in Workspace (for example from a toolbox model). Delete it, or keep only the one in `Map > Center`. |
| Studio feels slow | The map has about 1,500 simple parts, which is normal. Close other places, or lower Studio's graphics quality in Studio Settings. |
| You edited a config and want the default back | Delete that ModuleScript and run Step 1 again. Only the missing script is recreated. |

---

## Notes for later phases (nothing to do now)

- Each plot has attributes the later scripts use: `PlotId`, `OwnerUserId` (0 = free), `Capacity` (16) and `MaxCapacity` (64).
- Each slot has `SlotIndex`, `Tier` (1–4), `Unlocked` and `Occupied`. Slots unlock in rows of 16: 1–16, 17–32, 33–48, 49–64.
- `BuyButton`, `ExpandButton`, `PlotSpawn`, `Sign > Board > SignGui > OwnerLabel`, `BlobShop > ShopTrigger`, `RebirthPortal` and `GlobalLeaderboard > Screen > LeaderboardGui > Entries` are named so later phases can find them.
- Expansion costs and rebirth numbers in `EconomyConfig` are placeholders to tune after playtesting.

**When everything above checks out, say "Phase 1 works" and Phase 2 can begin:** plot ownership, blob models and blob spawning.
