# TEMPEST TIDE — Visual Overhaul Verification Report (2026-12-24)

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
