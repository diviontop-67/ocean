# TEMPEST TIDE

Roblox storm-ocean experience: 3D storm harbor title menu, multi-scale Gerstner/FastNoise wave ocean with V6 PBR water and skybox-only storm sky, weather director (fog/rain/lightning), sea states, rocks/island, imported ship with sailing/buoyancy/wake, tunnel/waterfall/lens droplets, and a Solo/Multiplayer Voyage flow.

- **Gameplay layer (2026-12-24):** server-authoritative launch-scope gameplay — Hunger/Inventory/Cooking, Cargo/Progression/Atlas, POIs + salvage, ambient sea events, guaranteed Kraken/Abyssal Serpent encounters, ship stations/damage/bilge/anchor, tunnel refit counter + dock, post-voyage debrief and next-voyage loop, nautical chart, crew signals, tutorial cues, and Input Action System helm/touch controls. See [`docs/GAMEPLAY_SYSTEMS.md`](docs/GAMEPLAY_SYSTEMS.md).
- **Start here:** [`HANDOFF.md`](HANDOFF.md) — complete project state, file map, verification evidence, known limitations, next steps, and working rules.
- **Latest spec:** `C:/Users/divya/downloads/Tempest_Tide_Master_Ship_Physics_Fog_Clouds_SeaStates_Guide_1.md`.
- **Source:** `src/` (Luau modules), `tools/` (deploy/upload/generators), `docs/` (implementation notes), `tests/` (Lune tests).
- **Assets:** `assets/` (generated textures, sky, audio, menu, waterfall, lens, final screenshots); records in `_asset_ids*.json` and `*_uploads.jsonl`.
- **Deploy:** `STUDIO_ID=<studio-id> bash tools/sync_storm_ocean.sh play` then save the Studio place (`mcp__roblox_studio_save_place <id>`).
