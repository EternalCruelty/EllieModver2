Girlfriend Mod (In the Spirit of Kate) - Build 42.23 compatibility branch
Version: 1.1.3
Target: Project Zomboid Build 42.23 Stable

WHAT CHANGED
- Updated mod metadata to target Build 42.23.
- Kept the existing mod ID, GirlfriendMod. It contains only letters and is valid for
  Build 42.23 ModStorage. Do not rename it casually: the ID is also the storage namespace.
- The companion's persistent gameplay state remains in the player's/world's ModData.
  Build 42.23 ModStorage is for mod-owned files; it is not a replacement for the
  companion state already stored in the save.
- The optional developer test harness uses getFileReader/getFileWriter for its
  test control and result files. Build 42.23 routes mod file access through the
  mod's storage area. The test harness is developer tooling, not required for
  normal companion gameplay.
- No getModFileWriter calls were found in the original mod Lua files.
- Added CI syntax checks for the original mod's Lua files.

INSTALL
Copy the folder containing mod.info (this 42 folder) into:
  %USERPROFILE%/Zomboid/mods/GirlfriendMod/
Enable "Girlfriend Mod (In the Spirit of Kate)" in the in-game mod manager.
The mod requires Build 42.23 or later.

TESTING
The CI check verifies Lua 5.1 syntax. It does not emulate Project Zomboid's
Java/Kahlua API or prove that every animation, timed action, vehicle, UI or
companion behavior works in-game. Test on a copied save first.

Recommended smoke test:
1. Enable only this mod on a fresh Build 42.23 save.
2. Confirm Emily/Daniel spawns and follows.
3. Test K and controller radial menus, dialogue, appearance, clothing and inventory.
4. Test weapon handoff, combat, chores, vehicle entry/exit and a vehicle collision.
5. Save, quit, reload, and confirm companion identity, position, outfit, inventory,
   house/task settings and vehicle safety restore correctly.
6. Repeat with the other mods you normally use, especially Companion Dogs.

If an error occurs, capture console.txt and note the exact action and whether it
happens on a fresh save or an existing save.
