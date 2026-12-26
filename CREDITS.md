# Credits & Licenses — Tempest Tide title and historical provenance

Historical original project credits are preserved for attribution, including assets no longer deployed in the V1.2-only branch. They do not authorize reuse/upload or identify a deployment target. Existing title source media remains subject to its actual license and permissions.

**Last verified:** 2026-12-20. Primary license sources were read from each project's `LICENSE` file (raw GitHub / local clone) and Roblox Creator docs. If any MIT-licensed code, text, or whole files are redistributed, keep its copyright and permission notice with it.

---

## 1. Tools used to build and verify this project

| Tool | Version | License | Required credit / notice | Source |
|---|---|---|---|---|
| **Roblox Studio** + built-in **Studio MCP** | place *"Ocean in progress"* (placeId 98704929584390) | Proprietary — Roblox Terms of Use | "Roblox Studio and the Roblox engine © Roblox Corporation. Used under the Roblox Terms of Use." | [Terms of Use](https://en.help.roblox.com/hc/en-us/articles/115004647846-Roblox-Terms-of-Use) |
| **Blender** | 5.3.0 (build 2026-11-10), at `C:/Program Files/Blender Foundation/Blender 5.3` | GNU GPL v3 ("Blender as a whole is licensed under the GNU General Public License, Version 3"; individual files may carry compatible licenses) | "Blender © Blender Foundation and contributors — GNU General Public License v3." | [blender/blender README](https://github.com/blender/blender/blob/main/README.md), [license page](https://www.blender.org/about/license/) |
| **FFmpeg** | 9.1 full build (gyan.dev) | FFmpeg is LGPL-2.1-or-later by default; optional parts are GPL-2.0-or-later, and a build enabling them becomes GPL (`[INFERENCE]` the gyan.dev "full" build includes GPL parts) | "FFmpeg © FFmpeg developers — licensed under LGPL-2.1+/GPL-2.0+ (see ffmpeg.org/legal)." | [ffmpeg.org/legal.html](https://www.ffmpeg.org/legal.html) |
| **Claude Eyes** local skill (`claude-eyes/SKILL.md`, method by fwjelaa, FWJ STUDIOS) | workspace copy | No license file in workspace; internal use only | "Claude Eyes method by fwjelaa / FWJ STUDIOS. Used locally; not redistributed." | `claude-eyes/SKILL.md` |

---

## 2. Skill repositories in `skills/` (cloned; unmodified)

| Repository | License | Required credit line | Notes |
|---|---|---|---|
| [nonlooped/roblox-suite](https://github.com/nonlooped/roblox-suite) | MIT | "Roblox Suite © 2026 nonlooped — MIT License." | 17 vanilla Roblox skills. `roblox-vfx` consulted for effect/mobile budgets. License text: `skills/roblox-suite/LICENSE`. |
| [m4bwav/roblox-agent](https://github.com/m4bwav/roblox-agent) | MIT | "roblox-agent © 2026 Mark Rogers — MIT License." | v0.1.11; five skills (`roblox-agent-workflow` etc.). Workflow rules consulted. License text: `skills/roblox-agent/LICENSE`. |
| [proyecto26/blender-ai-plugin](https://github.com/proyecto26/blender-ai-plugin) | MIT | "Blender AI Plugin © 2026 Proyecto 26 — MIT License." | v2.0.0; targets Blender 5.2+ and the official Blender Lab MCP server. License text: `skills/blender-ai-plugin/LICENSE`. |

---

## 3. Official Roblox / Blender resources

| Resource | License | Credit line / note | Source |
|---|---|---|---|
| [Roblox/roblox-studio-agent-plugin](https://github.com/Roblox/roblox-studio-agent-plugin) | MIT | "Roblox Studio Agent Plugin © 2026 Roblox Corporation — MIT License." | [LICENSE](https://github.com/Roblox/roblox-studio-agent-plugin/blob/main/LICENSE) |
| [Roblox/libmp](https://github.com/Roblox/libmp) | MIT | "libmp © 2026 Roblox Corporation — MIT License." | [LICENSE](https://github.com/Roblox/libmp/blob/main/LICENSE) |
| **Blender Lab MCP server** (official, optional) | License text not fetched (projects.blender.org blocked automated access); likely GPL-3.0-or-later as a Blender add-on `[INFERENCE]` — verify before redistribution | "Blender Lab MCP Server © Blender Foundation / Blender Lab." | [projects.blender.org/lab/blender_mcp](https://projects.blender.org/lab/blender_mcp), [blender.org/lab/mcp-server](https://www.blender.org/lab/mcp-server/) |
| [ahujasid/blender-mcp](https://github.com/ahujasid/blender-mcp) (unofficial) | GPL-3.0 | **Not installed, not used.** "Blender MCP (community) © ahujasid and contributors — GPL-3.0." | [LICENSE](https://github.com/ahujasid/blender-mcp/blob/main/LICENSE) |

---

## 4. Evaluated reference repositories (user's 10-repo list)

**None of these runs inside Roblox**; they were evaluated as offline tools or references. Material Maker and meshoptimizer have offline roles; FastNoiseLite can be ported to Luau. Keep these notices if any code or files from them are reused.

| Repository | License | Required credit line | Role |
|---|---|---|---|
| [turanszkij/WickedEngine](https://github.com/turanszkij/WickedEngine) | MIT | "WickedEngine © 2026 Turánszki János — MIT License." | Offline reference only (native C++ engine) |
| [jrouwe/JoltPhysics](https://github.com/jrouwe/JoltPhysics) | MIT | "JoltPhysics © 2021 Jorrit Rouwe — MIT License." | Not used (C++ physics; Roblox cannot load it) |
| [effekseer/Effekseer](https://github.com/effekseer/Effekseer) | MIT (project; bundled third-party components retain their own licenses) | "Effekseer © 2011 Effekseer Project — MIT License." | Offline reference only |
| [TokisanGames/Terrain3D](https://github.com/TokisanGames/Terrain3D) | MIT | "Terrain3D © 2023-2026 Cory Petkovsek, Roope Palmroos, and Contributors — MIT License." | Not used (Godot 4 addon) |
| [Zylann/godot_voxel](https://github.com/Zylann/godot_voxel) | MIT | "godot_voxel © 2016-2024 Marc Gilleron — MIT License." | Not used (Godot module) |
| [RodZill4/material-maker](https://github.com/RodZill4/material-maker) | MIT | "Material Maker © 2018-present Rodolphe Suescun and contributors — MIT License." | **Offline texture authoring** (planned/optional, v1.8 Windows build); outputs are our own PNG maps |
| [recastnavigation/recastnavigation](https://github.com/recastnavigation/recastnavigation) | Zlib | "Recast & Detour © 2009 Mikko Mononen (memon@inside.org) — Zlib License." | Not used (C++ navmesh; Roblox uses `PathfindingService`) |
| [guillaumeblanc/ozz-animation](https://github.com/guillaumeblanc/ozz-animation) | MIT per `LICENSE.md` (GitHub API reports `NOASSERTION`) | "ozz-animation © 2020 Guillaume Blanc — MIT License." | Not used at runtime |
| [zeux/meshoptimizer](https://github.com/zeux/meshoptimizer) | MIT | "meshoptimizer © 2016-2026 Arseny Kapoulkine — MIT License." | **Offline mesh optimization** (planned/optional) |
| [Auburn/FastNoiseLite](https://github.com/Auburn/FastNoiseLite) | MIT | "FastNoiseLite © 2020 Jordan Peck and contributors — MIT License." | Algorithm may be ported to Luau for wave/caustic noise |

---

## 5. Evaluated and NOT used / NOT recommended

| Item | License / status | Reason not used |
|---|---|---|
| [yorusd1/yoruskills](https://github.com/yorusd1/yoruskills) — `niagara-to-roblox` | Repo API `NOASSERTION`; [SOURCES.md](https://github.com/yorusd1/yoruskills/blob/main/SOURCES.md) and [LICENSE.md](https://github.com/yorusd1/yoruskills/blob/main/LICENSE.md) state **no reuse license** for `niagara-to-roblox` (also none for `uv-guided-texturing`, `video-to-roblox-mocap`); copied third-party skills are MIT; low-poly tree kit is PolyForm Noncommercial 1.0.0 + CC BY-NC-SA 4.0 | No explicit license to reuse/redistribute; tested only on UE 5.8; no Unreal installed; not needed for a from-scratch ocean |
| **Unreal Engine 5.9** (released 2026-12-10) | Proprietary — Epic Games EULA (not open source) | Not installed; optional lookdev only; UE materials/shaders cannot be imported into Roblox |
| Web-search skill candidates | See [PHASE0_RESEARCH.md](PHASE0_RESEARCH.md) §6: Rainnystone/websearch-enhanced (Apache-2.0, 1★), arterm-sedov/web-search-skill (**no license**, 0★), firecrawl/skills (ISC, needs paid API key), mvanhorn/last30days-skill (MIT; social/recency search), xinghe-labs/easy-websearch (MIT, 23★), hec-ovi/websearch-skill (MIT, 13★) | **Nothing installed.** Built-in `web_search` tool already available; no candidate met safe + maintained + licensed + no-paid-API |

---

## 6. Copy-paste attribution block

```text
Roblox Studio — © Roblox Corporation (Roblox Terms of Use).
Blender 5.3 — © Blender Foundation and contributors, GNU GPL v3.
FFmpeg 9.1 — © FFmpeg developers, LGPL-2.1+/GPL-2.0+ (ffmpeg.org/legal.html).
Roblox Suite — © 2026 nonlooped, MIT License.
roblox-agent — © 2026 Mark Rogers, MIT License.
Blender AI Plugin — © 2026 Proyecto 26, MIT License.
Roblox Studio Agent Plugin / libmp — © 2026 Roblox Corporation, MIT License.
Material Maker 1.8 — © 2018-present Rodolphe Suescun and contributors, MIT License.
meshoptimizer — © 2016-2026 Arseny Kapoulkine, MIT License.
FastNoiseLite — © 2020 Jordan Peck and contributors, MIT License.
```

---

## 7. Storm-ocean pass (2026-12-21)

All textures and code under `src/water/`, `src/storm/` storm edits, `src/client/StormSpray.luau`, `src/client/StormOceanClient.luau`, `tools/gen_storm_*.py`, `tools/build_final_water_overlay.py` were authored in-house for this project (generated PNGs uploaded to the user's Roblox account as Image assets). Research references used for palette/lighting/foam/rain decisions:

- Rare, *The Technical Art of Sea of Thieves*, SIGGRAPH 2018 — https://history.siggraph.org/wp-content/uploads/2022/09/2018-Talks-Ang_The-Technical-Art-of-Sea-of-Thieves.pdf
- Tessendorf, *Simulating Ocean Water* — https://paperswelove.org/papers/simulating-ocean-water-4b0ac3c0/
- NVIDIA GPU Gems 2, ch. 18 — https://developer.nvidia.com/gpugems/gpugems2/part-ii-shading-lighting-and-shadows/chapter-18-using-vertex-texture-displacement
- Gilligan et al., *Foam, Splash, and Rippling for Spectrum-Based Ocean Surfaces* — https://jtessen.people.clemson.edu/gilligan/html/foamsplash.pdf
- Roblox Lighting / SurfaceAppearance / EditableMesh / ParticleEmitter docs — https://create.roblox.com/docs/reference/engine/classes/Lighting , https://create.roblox.com/docs/art/modeling/surface-appearance , https://create.roblox.com/docs/reference/engine/classes/EditableMesh , https://create.roblox.com/docs/effects/particle-emitters
- Roblox weather-island rain reference — https://github.com/Roblox/resources/blob/main/experiences/weather-island/src/ServerScriptService/WeatherSystem/RainField.luau (Roblox sample repository terms)
- Rockstar/Ubisoft/Blizzard procedural ocean shader studies via Shader Battle (foam/haze), https://shaderbattle.com/learn/ocean-4-foam-fine-ripples-and-haze

Asset IDs for uploaded storm textures are recorded in `_asset_ids.json`; generated PNGs live in `assets/textures/`, `assets/storm_brighter/`, and `assets/storm_grey/`.

---

## 8. TEMPEST TIDE menu, sky, audio and v6 pass (2026-12-22)

All Wordmark/emblem/parchment/cartography/compass/route art under
`assets/menu/` was generated in-house for this project (procedural Python/
PIL + authored vector shapes, uploaded to the user's Roblox account as Image
assets via Open Cloud). All menu 3D harbour/board/ship/crag geometry is built
at runtime in `src/menu/MenuSceneBuilder.luau` from Roblox Parts; no external
models were imported in this pass. Menu audio beds, UI foley, thunder
categories, storm ambience and localized foley were synthesized in-house as
WAVs under `assets/menu/` / `assets/audio/` and uploaded as Roblox Audio
assets. Water V5b maps (`StormOcean_NormalV5b` 89497433873843,
`StormOcean_RoughnessV5b` 94781486775244) were generated by
`tools/gen_storm_water_v5b.py`. Storm sky card art under `assets/sky/` remains
in-house generated. Tooling attribution remains as in §1 and §6.

---

## 9. Terrifying storm sky V2 pass (2026-12-22)

All V2 sky art under `assets/sky_v2/` (`StormSkyV2_SkyUp/Side/Down`, `Canopy_A/B`,
`Tower`, `Anvil`, `Shelf`, `Mammatus`, `Scud_A/B`, `RainCurtain`, plus brighter skybox
variants and the horizon-darkened side face) was generated in-house with numpy/PIL by
`tools/gen_storm_sky_v2.py` and uploaded as Roblox Image assets to the user's account
(userId 2891065471). Cloud hero volumes are in-house LOD/UV-dense derivatives of the
project's own Blender storm-cloud modules (`assets/models/lod/*_LOD_UV3.glb`), produced by
`blender/build_storm_clouds_lod.py` (preserving the original Blender sources); the shared
`StormCloud_Albedo` was authored in-house in `blender/build_storm_clouds.py`. Roblox
MicroProfiler/LibMP (Roblox Corporation) was used only for local performance measurement
(`assets/sky_evidence/microprofiler_{high,low}.txt`). Existing cloud/rain/lightning texture
assets and all third-party tool attributions from §1–§7 remain in force.

Research references used in the implementation/audit:
- Roblox — The Mystery of Duvall Drive: Develop a Moving World (layered cloud meshes, local
  cloud motion, pooled Beam lightning, server event payloads) — https://create.roblox.com/docs/resources/the-mystery-of-duvall-drive/develop-a-moving-world
- Roblox — Dynamic Clouds / Global Wind / Skyboxes / Atmosphere / Lighting / Post-processing / Beam / ParticleEmitter / MicroProfiler / Task Scheduler — https://create.roblox.com/docs/environment/clouds , https://create.roblox.com/docs/environment/global-wind , https://create.roblox.com/docs/environment/skybox , https://create.roblox.com/docs/environment/atmosphere , https://create.roblox.com/docs/environment/lighting , https://create.roblox.com/docs/environment/post-processing-effects , https://create.roblox.com/docs/performance-optimization/microprofiler
- NOAA JetStream — Types of Thunderstorms / Weather Glossary: Cumulonimbus — https://www.noaa.gov/jetstream/tstrmtypes , https://www.noaa.gov/jetstream/appendix/weather-glossary-c
- NWS — Cloud Chart — https://www.weather.gov/media/lmk/soo/cloudchart.pdf
- Bureau of Meteorology — Storm Spotters Handbook — https://www.bom.gov.au/storm_spotters/handbook/dont_be_deceived.shtml

---

## 10. Storm/menu/voyage + master-guide pass (2026-12-23)

All assets added in this pass are original in-house procedural outputs:
- Menu UI: `menu_panel_paper` coffee parchment (tools/gen_menu_panel_paper.py), ornate 2D border
  corner/bar/medallion sprites (tools/gen_ui_border_ornament.py), themed brass/wood arrow
  sprites (UIArrow_Left/Right, Python/PIL), refreshed complete TEMPEST TIDE wordmark upload,
  three regenerated wave ambience loops (tools/gen_menu_wave_variants.py; uploaded Audio IDs
  102706135565369 / 113554351451407 / 133721476512033).
- Moon: procedural 1024² RGBA lunar disc (tools/gen_storm_moon.py), uploaded as Image 105054372040323.
- Storm sky: procedural/derived 1024² seamless-feathered storm cloud cubemap faces
  (assets/sky_v3/hc4-hc6; banded forward face 139517683918168 + isotropic faces
  95741356720027, lightning-lit 129704328919694 / 90641533445646).
- Water PBR V6: elongated ripple normal + roughness generated by tools/gen_storm_water_v6.py
  (NormalMap 118584742704503, RoughnessMap 99490818682928; ColorMap V3 103460126307086).
- Tunnel/waterfall: generated textures tools/gen_waterfall_assets.py (Curtain A/B/C, Whitewater,
  Foam, Mist, Spray; IDs in `_asset_ids_tunnel_waterfall.json`).
- Lens droplets: transparent droplet sprites generated by tools/gen_lens_droplets.py (7 sprites;
  IDs in `_asset_ids_tunnel_waterfall.json`).
- All IDs are also summarized in `_asset_ids_final.json`. No external art, audio or models were
  imported in this pass; sky/moon/waterfall/droplet/UI assets were uploaded to the user's Roblox
  account (userId 2891065471) via Open Cloud.
