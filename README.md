# TEMPEST TIDE

Roblox storm-ocean experience: 3D storm harbor title menu, multi-scale Gerstner/FastNoise wave ocean with realistic PBR water, weather director (fog/clouds/rain/lightning), sea states, rocks/island, test boat, tunnel/waterfall/lens droplets, and a Solo/Multiplayer Voyage lobby flow.

- **Start here:** [`HANDOFF.md`](HANDOFF.md) — complete project state, file map, verification evidence, known limitations, next steps, and working rules.
- **Latest spec:** `C:/Users/divya/downloads/Tempest_Tide_Master_Ship_Physics_Fog_Clouds_SeaStates_Guide_1.md` (ship sections intentionally skipped until a ship model exists).
- **Source:** `src/` (Luau modules), `tools/` (deploy/upload/generators), `docs/` (implementation notes), `tests/` (Lune tests).
- **Assets:** `assets/` (generated textures, sky, audio, menu, waterfall, lens, final screenshots); records in `_asset_ids*.json` and `*_uploads.jsonl`.
- **Deploy:** `STUDIO_ID=<studio-id> bash tools/sync_storm_ocean.sh play` then save the Studio place (`mcp__roblox_studio_save_place <id>`).
