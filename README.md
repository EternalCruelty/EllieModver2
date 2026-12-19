# EllieModver2

This repository contains the original **Girlfriend Mod** and an **Ellie Overhaul** implementation for Project Zomboid Build 42.

## Repository layout

- `GirlfriendMod/42/` — original companion framework and its Lua code.
- `claude attempt/EllieOverhaul/Contents/mods/EllieOverhaul/42/` — Ellie-specific mod package.
- `claude attempt/EllieOverhaul/tools/` — local LLM bridge and launcher.
- `claude attempt/EllieOverhaul/README.txt` — installation, configuration and feature notes.

## Installation

1. Install and enable **Girlfriend Mod (In the Spirit of Kate)**.
2. Copy `claude attempt/EllieOverhaul/Contents/mods/EllieOverhaul` into `%USERPROFILE%/Zomboid/mods/`.
3. Enable **Ellie Overhaul** after the base mod.
4. Start with a backup or test save.

Ellie is treated as a 14-year-old companion. Interactions are strictly platonic; intimate actions are disabled. The mod includes bundled dialogue, an optional local LLM bridge, an F5 dialogue window and a wardrobe preview.

See the [Ellie Overhaul README](claude%20attempt/EllieOverhaul/README.txt) for setup details and known limitations.

## Testing status

Changes are reviewed statically. A successful launch and gameplay test in the target Project Zomboid Build 42 version is still required before considering the mod release-ready.
