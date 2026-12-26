# TEMPEST TIDE — Visual Overhaul Verification Report (2026-12-24)

> Historical original Ocean reference (pre-cleanup). Later V1.2-only setup is [README](../README.md); any listed legacy asset paths and deployment commands belong to the preserved previous commit, not the active game. Title media provenance remains relevant only where used.


Source spec: `C:/Users/divya/downloads/visuals.txt` (Version 2, audited commit `245c30f`).
Baseline edited: repo commit `cfb21f1` plus the visual/gameplay pass committed as **`c0bb128`** (parent `cfb21f1`).
Studio place: `98704929584390` ("Ocean in progress"), saved version **235**.
Verification environment: Roblox Studio Local Play, single client, logical viewport **1274×406** (physical capture **1911×609**), quality tier `high`, storm preset. No physical mobile device or published-server run was available.

## What was implemented

- **Sky (P0)** — `src/storm/StormSkyConfig.luau`: V6 2048px base/flash face sets, `SkyboxOnly=true`, `HeroClouds.Enabled=false`. `src/storm/StormWeather.luau`: re-adopts the live `Lighting` Sky after `WorldRevealClient` replaces it, so lightning base/flash face swaps actually target the visible sky; world-reveal gate preserved.
- **Water (P1)** — `src/water/StormOceanConfig.luau` + `StormOceanRenderer.luau`: cold North Atlantic palette (troughs `3,9,17` → lit shoulders `151,171,181`), real Blinn half-vector specular lobe using `SpecPower/SpecStrength/SpecThreshold`, dielectric PBR map IDs (`Color DetailV3`, `NormalV6`, `RoughnessV6`, Metalness empty), `EnvironmentSpecularScale=0.50`. `OceanDebugSpecular` and `OceanDebugColorCorrection` A/B switches added in `StormOceanClient.luau`.
- **Waves (P2)** — `StormOceanConfig.luau`: grid first-test tier **desktop 28 / mobile 24**, nearest-neighbour center spacing measured in-engine (`GridCenterSpacing=8.70` at 28; `10.21` at 24). `StormWaveSet` keeps the 10-component bank with restrained cross-swell offsets (-36°/+32°, long swell 5°/13°, wind/chop ±14°); 3 small / 4 medium / 2 big / 1 huge; no phase or amplitude inflation.
- **Foam (P3)** — `src/client/StormFoamVfx.luau`: reused existing pooled SurfaceGui foam; tuned `birthScore 0.58→0.50`, `holdScore 0.40→0.36`, `spawnRateDesktop 2.2→3.0`, `spawnRateMobile 1.35→1.7`; pool caps unchanged (16 desktop / 10 mobile).
- **Wake (P3)** — `src/ship/ShipWakeController.luau`: replaced pale untextured quads with 10 pooled alpha-textured `SurfaceGui`/`FoamLaceV4` patches (feathered texture, conform to sampler height/normal, advect with sampled Velocity + decaying lateral drift, monotonic fade, varied width/length/life/rotation); bow/stern/side spray switched to hidden particle hosts; QA stats `ShipWakeActivePatches/Pool/Owner/SingleOwner/Texture`. `src/client/StormOceanClient.luau`: legacy `StormBoatVfx` startup disabled (`ENABLE_LEGACY_BOAT_VFX=false`) so `ShipWakeController` is the single wake owner.
- **HUD (P4)** — `src/ship/ShipHud.luau`, `src/gameplay_client/GameplayHudCoordinator.luau`, `GameplayOverlay.luau`, `ContextualGuide.luau`, `NavigationHUD.luau`, `src/client/FishingClient.client.luau`: shared coordinator attributes, width-based compact logic, contextual fishing hint (rail radius ≤14, hidden at helm and on modals), tutorial cue moves to a side slot beside centred modals (chart/refit/debrief/cooking) instead of covering modal text, debrief adds next-refit guidance, leak-location breach toast, responsive HUD scaling.

## Verification evidence (Studio v235)

| Area | Result | Evidence |
|---|---|---|
| Skybox-only | **Pass** | `StormSkyboxOnly=true`, `StormCloudCards=0`, `StormHeroClouds=0`, `StormSkyLit=false` at rest, Terrain Clouds disabled. |
| Flash faces | **Pass (telemetry)** | Forced `RareNearbyStrike` on `StormLightningEvent`: active Sky `SkyboxBk` changed `rbxassetid://133961409066263` → `rbxassetid://115233124673754` (flash) → base; `maxBolt=0.97`. Natural lightning bolt also captured in `final_sky_right_lightning_2026-12-24.png`. |
| Sky directions | **Pass with residual** | Captures forward/left/right/back/up saved under `assets/final/final_sky_*_2026-12-24.png`; no cloud cards or meshes. Straight-up capture shows subtle cubemap face-edge banding from the V6 top/side texture boundary (unresolved asset-side seam). |
| Water shading | **Pass (visual); map A/B partial** | Renderer specular lobe is active; screenshots show dark navy troughs, steel-slate faces, cold silver highlights, no turquoise/powder; non-metal maps unchanged. Debug toggles exist (`OceanDebugSpecular`, `OceanDebugColorCorrection`) but per-map albedo/normal/roughness isolation captures were not run. |
| Wave resolution | **Pass (28 kept)** | 24-cell run: `GridCenterSpacing=10.21`, `NearMs=8.96`, `UpdateMs=9.39`, `Fps=13`. 28-cell runs: spacing `8.70`, `NearMs=8.71–11.64`, `UpdateMs=9.25–12.09`, `Fps=14–17`. No measurable consistent cost penalty vs 24 in Studio; 32/26 not attempted. |
| Wave spectrum | **Pass** | `WaveComponentCount=10`, `WaveSmall=3`, `WaveMedium=4`, `WaveBig=2`, `WaveHuge=1`, `SeaState=Huge`, `WaveHs≈21.97` during FullStorm. |
| Crest foam | **Pass with residual** | Tuned pool active; sampled `FoamPatchesActive=0–1`, `FoamTotalSpawned=10–18`, `CrestSpray=true`, `StormActiveParticles≈341`. Foam keeps to breaking/compressed samples; visible whitewater in captures comes mostly from renderer vertex/texture foam plus these patches. Sparse active patch count remains a tuning residual. |
| Wake | **Pass** | Textured broken wake trail visible behind stern in `final_gameplay_wake_single_2026-12-24.png`. `ShipWakeOwner=ShipWakeController`, `ShipWakeSingleOwner=true`, `BoatVfx=false`, `StormBoatVfx` folder absent, `ShipWakeVfx` folder has 14 pooled children. |
| HUD/screens | **Pass at 1274×406** | `final_gameplay_wake_single_2026-12-24.png`, `final_chart_modal_cue_2026-12-24.png` (tutorial cue in left slot beside chart), `final_debrief_returned_2026-12-24.png` (cue beside debrief, no overlap, next-refit line visible), `final_refit_prompt_2026-12-24.png`, `final_refit_panel_2026-12-24.png`. |
| Performance | **Studio only** | High tier, 1274×406: `Fps=13–17`, `NearMs=8.7–11.6 ms`, `ShadeMs=4.4–5.4 ms`, `UvMs≈0.6 ms`, `GeoChunkMs≈3.7–4.1 ms`, `GeoSnapshotMs≈9.3–12.5 ms`, `OceanFaceCount≈1557`. Pooled VFX do not create instances per frame. Physical mobile FPS / low-tier profiling not run. |

## Files changed in this pass

`src/ship/ShipClient.luau`, `src/ship/ShipSailingController.luau`, `src/ship/ShipOwnershipController.luau`, `src/ship/ShipWakeController.luau`, `src/ship/ShipHud.luau`, `src/ship/ShipAudioController.luau`, `src/client/FishingClient.client.luau`, `src/client/StormOceanClient.luau`, `src/client/StormFoamVfx.luau`, `src/storm/StormSkyConfig.luau`, `src/storm/StormWeather.luau`, `src/water/StormOceanConfig.luau`, `src/water/StormOceanRenderer.luau`, `src/water/StormWaveSet.luau`, `src/gameplay_client/*`, `src/gameplay_shared/*`, `src/gameplay_server/*`, `src/fishing/FishCatalog.luau`, `src/server/FishingService.server.luau`, `tests/test_*.luau` (see `HANDOFF.md` §0.B and git diff for the full 41-file list).

## Unresolved / limits

- Physical mobile / tablet / phone-portrait device testing was not possible; responsive logic was exercised only in the Studio 1274×406 short-wide viewport. Low graphics tier was not profiled.
- Grid 32/26 was not profiled; 28/24 was kept after the 24-vs-28 measurement above.
- Albedo/normal/roughness-only isolation captures were not produced; default combined PBR look is verified.
- V6 sky straight-up view retains subtle cubemap face-edge banding; straight-ahead/left/right/back views are clean.
- Active crest-foam patch count remains low at sampled instants; renderer foam and wake carry most of the visible whitewater. Further foam tuning should be data-driven against `FoamPatchesActive` / `WaveDebug`.
- Published-server / multi-client behavior was not tested here (single-client Studio Local Play).

---

## Revision 4 + living-ocean + full-game pass — 2026-12-25 (place v288; follow-up fixes saved as v295)

Spec sources: `Tempest_Tide_Ultimate_Visual_Water_Weather_And_Models_Implementation_Master2.md` (Rev4 controlling), plus the 2026-12-25 full-game playtest/fix pass documented in `HANDOFF.md` §0.C.

### What changed this pass

- **Three real ocean looks:** `NorthAtlanticV6`, `AbyssalGlass`, `WindCombedSteel` in `StormOceanLookProfiles`; generated 1024² PBR Color/Normal/Roughness packs uploaded (`records/asset_ids/_asset_ids_ocean_looks.json`); Studio `ReplicatedStorage.TT_OceanLooks` templates; 1.2 s renderer palette/scalar blend; look-specific foam/wake style; Studio-only `OceanLookLabGui` comparison controller.
- **Weather / live wind:** calibrated stage wind, deterministic gust timeline, Extreme rare-set lifecycle, Lull→calm mapping; no changes to approved skybox/cloud/lightning (unauthorized `MenuStormVfx` edits reverted to baseline).
- **Seakeeping / green water:** sail physics/reef/furl/motor-off, derived ballast, deck-water probes/scuppers, hatches default secured (reset per voyage), tuned conservation/downflood/drainage, repair telemetry pulse.
- **Living ocean / Broken Fleet:** `SurfaceLifeDirector` ambient scheduler with session reseeding + monster suppression + truthful missing-model states (no procedural substitute geometry); `SurfaceEventPresentation` floating scenes; rock catalog unification; full Broken Fleet trap server/UI/visual integration (lure, approach route, chains, tension, specimen, cleanup).
- **Solo helm UX / bug fixes:** Galley Food raw-cook/claim/eat, Fishing Rail cast intent + bait restock + `Random:NextNumber` fix, salvage nearest-wreck with helm ship reach (request + tick), topbar-inset HUD layout (Ship Systems/Atlas/Creel/Chart/Crew Pings clear of status strip), EnvironmentAssetCatalog Vector3/dotted-path validation fixes.

### Evidence highlights (v288)

| Check | Result | Evidence |
|---|---|---|
| Ocean looks / PBR maps | **Pass** | `test_ocean_look_maps.py` 87/87; `test_ocean_look_profiles` 628; `test_ocean_look_invariance` 846 (15,240 sampler comparisons, max diff 0). Studio: AbyssalGlass + WindCombedSteel switched by real UI click (`OceanLookTransitioning true→false`, template applied), reset V6. |
| Real solo flow | **Pass** | Title → BEGIN VOYAGE → SOLO by real clicks → `TunnelPreparation` → `ActiveVoyage/NormalSailing`, GUID session, `TT_HatchesSecured=true`, hull 100/bilge 0. |
| Ship Systems solo access | **Pass** | Real UI clicks: pump/repair pulse/hatch toggle/trim/anchor; Galley raw→COOK 30s→CLAIM→EAT (hunger 30→85); Fishing Rail cast → Waiting + session + bait restock; SEARCH NEAREST WRECK at Broken Fleet → salvage progress + `QA_CargoItemsAdded=1`. |
| Broken Fleet trap | **Pass (rules + full solo UI)** | Studio real-click chain: Deploy Lure → TrapWindow → Raise Port/Stbd Chain → Winch On → Restrained → Collect Specimen; `TrapState=Resolved`, `TrapUsedThisVoyage=true`, `TrapSpecimenCollected=true`, 5/5 trap actions accepted, hull 100, returned to ActiveVoyage. Server rules/cleanup covered by `test_trap_server` 105 + `test_broken_fleet_trap` 219 checks. |
| Lune suite | **Pass** | 33/33 files, 0 failed (`test_ocean_look_switch_loop` 516, `test_deck_water` 214, `test_fishing_system` 1,921 assertions, `test_ship_physics` 203, `test_ship_drive` 149, `test_weather_extreme` 199, `test_rock_catalog` 766, `test_foam_look` 132, etc.). |
| Static analysis | **Pass (syntax)** | `luau-lsp analyze` on 173 src files: 0 syntax/parse errors; 1,796 pre-existing type/lint diagnostics remain. |
| HUD layout | **Pass at 1274×406** | Final capture `assets/final/final_gameplay_storm_sailing_2026-12-25.png` shows clean top-left tabs, Creel, status strip, Chart/Crew Pings and bottom ship HUD without overlap. |
| Model readiness | **11 ready / 34 missing / 1 virtual** | `ClientSurfaceLife` readiness attrs: Cooker, Anchor, Cannon, Hull, MenuLighthouse/Hut/Frame/Pier/Ship + ShipVisualModel ready; missing keys are user-authoring gaps, reported honestly. |

### Screenshots (inspected)

- `assets/final/final_gameplay_storm_sailing_2026-12-25.png`
- `assets/final/final_look_abyssal_glass_2026-12-25.png`
- `assets/final/final_look_wind_combed_steel_2026-12-25.png`
- `assets/final/final_ship_tunnel_v6_2026-12-25.png`

### Remaining limits

- 34 user-authored model keys are still absent (surface/wildlife/monsters/sea-stacks/supplied prop keys: HelmWheel, NavTable, CargoHatch, Lantern, Harpoon). Missing keys are skipped/reported, not replaced with procedural art. `Ship_RepairBox_A` is a single MeshPart without a separate lid, so only the repair-active pulse is verified until a rigged model is supplied.
- Physical mobile/portrait, published 2–4 player reserved-server teleport, and low-tier profiling remain untested; Studio validation used one client at 1274×406.
- Studio MCP `user_keyboard_input` returned `Argument 2 missing or nil`; keyboard control paths were verified via real UI buttons and the validated `HelmInput` remote instead.
- 1,796 pre-existing Luau type/lint diagnostics remain (non-strict table/Instance typing); 0 syntax errors and no runtime script errors observed in the tested flows.

### Follow-up review fixes — place v295

- `SurfaceEventPresentation` no longer generates procedural cargo/distress/shoal substitutes; missing templates set `MissingCount/MissingKeys`, skip the client visual and keep the server cue/parts. Studio verified `MissingCount=1`, `children=0`, `FallbackCount=0` for `Surface_CargoRaft_A`.
- PBR look verification: `OceanLookTemplateColor/Normal/Roughness` now publish from applied profile material metadata when template snapshot is empty; Studio verified `NorthAtlanticV6` maps and a real click to **AbyssalGlass** updated both attrs and `OceanNear.OceanLookSurfaceAppearance` to `138364821820287 / 75122607752023 / 84200227392951`.
- HUD: Creel at x=218 on the inset row; Chart/Crew Pings at y=140+inset; ContextualGuide side slot at y=54+inset; modals scaled into topbar-safe height (`ShipSystemsScale=0.606` at 1274×406, real Close click verified).
- Fishing QA telemetry updates on session start/idle; starter bait restock once per voyage; Lune **33/33**, Python **87/87 + 19/19**, Luau **173 files / 0 syntax errors**, place saved **v295**.
- **Matched 3×4 ocean-look matrix captured (Studio v295):** `assets/final/look_matrix_2026-12-25/` contains Lull/FullStorm/Squall/EyeRelief × NorthAtlanticV6/AbyssalGlass/WindCombedSteel PNGs, `contact_sheet.png`, `comparison_records.json` and `README.md`; all 12 captures used the same anchored ship pose (`-300,4,-120`, `camera_pose_log.json`: identical ship; camera within 0.134 studs) and matched look/stage/template-map records; Reset returned V6/FullStorm. Visual inspection confirmed clear V6 vs Abyssal Glass vs Wind-Combed Steel differences in all four stages.
- **50-switch leak evidence:** `switch_loop_evidence.json` records two 50-switch real-click loops; one OceanNear, one SurfaceAppearance, three templates, 841 vertices and exact V6 restoration throughout; second loop Workspace counts unchanged (27/2472); `tests/test_ocean_look_switch_loop.luau` adds 516 pure stability checks.
- **Full solo Broken Fleet trap UI chain verified in Studio (real clicks):** Deploy Lure → approach → Raise Port/Starboard Chain → Winch On → Restrained → Collect Specimen ended in `TrapState=Resolved`, `TrapUsedThisVoyage=true`, `TrapSpecimenCollected=true`, 5/5 accepted actions, hull 100, phase `ActiveVoyage`, helm seat retained. Full fishing fight via Studio UI remains a documented timing limit; minigame covered by Lune.
