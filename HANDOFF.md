# HANDOFF — TEMPEST TIDE (Roblox storm ocean)

_Last updated: 2026-12-25 (Revision 4 ocean looks, living ocean, seakeeping/trap integration and full-game playtest; follow-up advisory fixes saved as **v295**). Studio place saved to **version 295** (place `98704929584390`, universe `10791409101`, Studio place name `Ocean in progress`)._

> **2026-12-25 addendum — read this first.** Section 0.D supersedes conflicting notes in Sections 0.A–0.C and below. GitHub repo: **https://github.com/diviontop-67/ocean.git** (branch `main`).

### 0.D 2026-12-25 Peak Ocean + Multiplayer Authority + Full-Game Expansion pass (local working tree; place v307)

**Implemented this pass (Parts I–XXVIII of the Peak Ocean/Multiplayer/Expansion master)**
- **Multiplayer authority:** `WorldNetProtocol`, server singleton `OceanStateProvider` (canonical `OceanWaveSeed/Epoch/PresetRevision`), `WorldNetworkAuthority.server.luau` (validated snapshot/changed/scheduled-event remotes, durable attr publication, late-join push), `WorldEventSnapshotProvider` (monster + sea-event sources), client `WorldStateMirror` (session/snapshot/revision/gap resync, retry, expired one-shot skip). Weather client stage mutation is Studio-only debug; `StormOceanServer` preset mutation is Studio-only debug; legacy lightning preset client hook removed. `VoyageContextService` publishes `TT_VoyageSeed`/`TT_VoyagePhaseRevision`; `StormWeatherDirector` publishes `StormWindGustPhase`/target stage. Helm netcode: `HelmInputState` UnreliableRemoteEvent + `HelmInputRelease`, `ShipInputLease` (epoch/sequence/0.35 s lease/25 Hz cap), client 18 Hz latest-state sender, server validation/neutralisation, `ShipPhysicsCoordinator` one PreSimulation context for buoyancy+sailing (external-step controllers).
- **Ocean physics/rendering/SFX:** 20-component partitioned `StormWaveSet` with partition variance, three packet trains/group speed/epoch continuity; `WaveMath.EffectivePeriod/GroupSpeed`, `OceanVisualSampling`, `OceanOpticsMath`, `OceanWaveEvents`, `OceanWaveTransport`; renderer visual filter policy + canonical `applyOceanIdentity`; Fresnel/glitter/lightning reflection response + fail-safe `OceanReflectionController`; typed ocean-event producer feeding pooled `StormFoamVfx`/`StormShoreVfx`/`StormSpray`/`StormFoley`; rain ripples/character water cues in the legacy `OceanSwim`/`OceanFoamOverlay` modules (not deployed/active); far/mid ring descriptors/diagnostics.
- **Ocean looks:** added fourth look **`Caustic`** (title-menu water look) with wave-following `WaterCausticsA` (`rbxassetid://121388592486030`) + `WaterCausticsB` (`rbxassetid://100144539724164`) Texture overlays on `OceanNear`, 44-stud tiling, caustic scroll/(205,222,232)/(214,255,248) palette, caustic wake/foam styling, Studio template and Ocean Look Lab button. V6, Abyssal Glass and Wind-Combed Steel preserved; Abyssal/Steel use V6 alpha-fleck overlay ColorMap + V6 roughness (navy fix). Screenshot proof: `assets/final/look_matrix_2026-12-25/Caustic_FullStorm_2026-12-25.png`.
- **Ship handling & survivability:** locked P0 handles (`LowSpeedYawAssist=0`, `RudderAccel=0.0020`, `RudderMaxAccel=1.25`, `RudderResponse=1.8`, yaw damping 0.75/0.12, soft limit 0.16/2.5, turn drag 0.18, dedicated `YawHydrodynamicTorque`, telemetry). Fixed buoyancy drag unit bug (mass/areaWeight), stability local-axis yaw leak, astern brake governor, trim double-count, sail-cap contract. Added weather-scaled handling (`StormWeatherStage`/`SeaState` difficulty: normal easier, storm less helm authority/sail lateral, stronger righting), anti-capsize heel guard, raised stability (roll 12/pitch 10, damping 8/7, cap 80, recovery 90), reduced green-water rail/inflow/default-downflood with weather scaling; leak inflow 0.45 and 12 s bilge loss grace; anchor compliant tether/scope; deck-water centroid weight. `ShipInputSetup` Enum.KeyCode fix + raw analog payload (server shapes once); camera yaw lag/wake curvature/audio turn feedback; Studio QA visualizer (`ShipHandlingDebug`, attr `EnableShipHandlingDebug`); Aero INPUT remotes help.
- **Gameplay expansion:** objectives (catalog/pacing/service/director/client, auto-accept, crew reward fallback, 3 new POIs LanternReef/DrownedAnchorage/NeedlePass); crew coordination (roles, station leases, task board, waypoints/contributions/disconnect recovery); cosmetics/unlocks services + controller + profile schema v3 migration + bounded voyage logbook; underwater survey/dive loop + client; monster pacing/telegraph modular rules; ship-condition rules/UI/chart/onboarding/analytics. Wired in `GameplayBootstrap`/`GameplayClient`; real-Player userdata bugs fixed across crew/director/objective; `VoyageHealthSnapshot` QA record.
- **Release tooling:** `tools/audit_assets.py` + `docs/ASSET_READINESS_REPORT.md`; `tools/validate.sh` + `.github/workflows/validate.yml` + `docs/QUALITY_GATES.md`; persistence staging tests/docs (`tests/test_persistence_staging.luau`, `docs/PERSISTENCE_STAGING.md`); `docs/MULTIPLAYER_RELEASE_MATRIX.md` (all rows PENDING, honest); `docs/WORLD_NETWORK_CONTRACT.md`; `docs/SHIP_HANDLING_MASTER.md`. `PlayerDataService` single-flight load + durable failed-release save queue; rate limits added to objective/survey/harpoon/verify/intro/continue handlers; multiplayer `RequestContinueVoyage` helm-gated when crew >1.

**Automated verification (latest local run)**
- `bash tools/validate.sh`: **66/66 Lune tests pass, 3/3 Python tests, 279 Luau files compiled with 0 syntax errors, 0 Luau SyntaxError diagnostics** (static diagnostics 10,849 pre-existing non-blocking; baseline policy documented in `docs/QUALITY_GATES.md`). New tests include `test_world_state_mirror`, `test_world_event_snapshot`, `test_ocean_state_provider`, `test_ship_physics_coordinator`, `test_ship_maneuvering`, `test_ship_feedback`, `test_ship_seakeeping`, `test_ship_weather_scaling`, `test_anchor_scope`, `test_persistence_staging`, `test_voyage_health_snapshot`, `test_voyage_director`, `test_crew_coordination`, `test_progression_services`, `test_underwater_survey`, `test_ocean_wave_packets`, `test_ocean_reflection_math`, `test_ocean_surface_interaction`.
- Final `bash tools/validate.sh` rerun after restoring the locked `SailLateralMaxAccel=6.0`: **PASS, 8/8 gates, Lune 66/66 tests, Python 3/3, 279 Luau files compiled, 0 syntax errors** (the only prior failure was `test_weather_extreme` pinning that cap; fixed).

**Studio verification (place v307, single-client Local Play)**
- No startup script errors from our modules; `NetStateReady=true`, `NetStateRevision` live, `WorldStateMirrorReady=true`, `OceanCanonicalIdentityApplied=true` with server seed 74021 and canonical epoch; `VoyageHealthSnapshot` published session/crew/event IDs.
- Ship survivability in **FullStorm/Huge** (neutral helm, ~58 s): `upY=0.86` (roll ≈27.6°, pitch ≈-1.6°), hull 100, leak count 0, bilge 0, deck water 4.45 stud³ with brief overtopping event, no capsize/foundering; `ShipWeatherDifficulty=0.65`, no auto-sink. (Before tuning the ship capsized within ~30 s.)
- **Caustic look** switched via real click in Ocean Look Lab (`Look:Caustic / stage:FullStorm`, `OceanLookActive=Caustic`, template maps `103460126307086 / 118584742704503 / 99490818682928`); caustic line network visibly rendered over the ocean and captured.
- Fixed sync-script duplication of `OceanStateProvider`/`WorldNetworkAuthority` (standalone scripts now destroyed before redeploy; place v305 repaired, v307 clean).

**Known limits / still unverified**
- Studio Team Test / 2–4 client reserved-server, latency/jitter matrix, live staging DataStore flows, and physical mobile/portrait passes were **not** executed (no multi-client tool path available in this session); `docs/MULTIPLAYER_RELEASE_MATRIX.md` rows remain PENDING and `docs/PERSISTENCE_STAGING.md` marks live staging NOT YET RUN.
- Ship handling Studio acceptance matrix (stationary full-rudder, 5/10/20/24/32 studs/s, 90°/180° turn timing, release/counter-rudder) is covered by pure math tests and a FullStorm survivability/stability observation, but the full timed Studio speed/turn matrix was not captured.
- Optional hero avatar/boat planar reflection remains feature-flagged fallback only (`OceanReflectionController` publishes fallback attrs; no ViewportFrame reflection claimed). Legacy `OceanSwim`/`OceanFoamOverlay`/OceanClient are not in the deployment manifest.
- 34 user-authored asset keys remain absent (reported honestly); Luau static diagnostics remain above the old 1,796 baseline (10,849 lines due to larger codebase, non-blocking policy).

> **2026-12-25 addendum — read this first.** Section 0.C supersedes conflicting notes in Sections 0.A–0.B and below. GitHub repo: **https://github.com/diviontop-67/ocean.git** (branch `main`).

### 0.C 2026-12-25 Revision 4 + living-ocean + full-game verification pass (place v288; follow-up v295)

**Implemented / integrated this pass**
- **Ocean looks (Rev4 §49–58):** `StormOceanLookProfiles` defines `NorthAtlanticV6`, `AbyssalGlass`, `WindCombedSteel`; generated 1024² Color/Normal/Roughness PBR packs (`assets/textures/ocean/abyssal_glass`, `.../wind_combed_steel`) uploaded via Open Cloud and recorded in `records/asset_ids/_asset_ids_ocean_looks.json` (map validation `tests/test_ocean_look_maps.py`: 87/87). Studio `ReplicatedStorage.TT_OceanLooks` holds the three `SurfaceAppearance` templates; `StormOceanRenderer:setLook` blends palette + scalars over 1.2 s, swaps template safely and never touches wave physics/mesh; `tests/test_ocean_look_invariance.luau` proves 15,240 sampler comparisons with max diff 0. `OceanLookComparisonController` mounts the Studio-only `OceanLookLabGui` (look/stage select, capture JSON record, Reset V6; production hidden by default).
- **Weather/live wind:** `StormWeatherDirector` calibrated wind profile (Lull 20 → StormBuilding 41 → FullStorm 59 → Squall 80 → Extreme 100 studs/s, heading preserved), deterministic wind gusts, Extreme rare-set window (`Telegraph 6s / Hold 8s / Recovery 14s`, boost 0.42) mirrored to clients; `SeaStateController` auto rare-escalation disabled by default and director-driven; `tests/test_weather_extreme.luau` 199 assertions, `test_front_timeline` 157.
- **Seakeeping, deck water & ship rig:** `ShipConfig`/`ShipSailingController` sail area/density/mass scaling, absolute wind (zero wind preserved), reef/furl zero-drive, optional per-axis stability and 180° recovery, motor-off bindings (`AuxMotorEnabled=false`); `ShipAssemblySetup` derived ballast Y, deck-water probes/scuppers, **hatches now default secured** (new voyage/session resets secured; opening hatch enables downflooding); `ShipDeckWaterController` conservation/flow/drain/downflood tuning; `ShipDamageService` repair pulse (`TT_RepairActive`/`ShipRepairing`) for the repair-box rig. Tests: `test_ship_physics` 203, `test_ship_drive` 149, `test_deck_water` 214.
- **Broken Fleet trap (server + UI + visual):** full rule/action/route/tension/specimen/cleanup integration in `MonsterEncounterService`, server-validated `BrokenFleetTrapRequest`/`State`/`Result` remotes, `ProgressionService:AwardTrapSpecimen`, profile specimen fields, hatch actions, client trap panel + visual state (`MonsterVisualController`/`GameplayOverlay`), countdown/tension/weak-point/route attributes. `tests/test_trap_server.luau` 105 checks; `test_broken_fleet_trap` 219.
- **Living ocean / surface events:** `SurfaceLifeDirector` (client ambient birds/timber/whale/distant schooner scheduler gated by voyage session/phase, monster-active suppression from ship root/PoolDebug, camera underwater/cave gating, pooled instances, missing-template reporting, **no procedural substitute geometry**); `SurfaceEventPresentation` floating-scene presentation; `EnvironmentAssetCatalog` Vector3/dotted-path validation fixes; `StormRockFormationCatalog` single source for island + 12 outcrops with `SeaStack_*` templates; `SurfaceLifeDirector` now reads player `VoyageSessionId` (Workspace mirror published by `VoyageContextService`). Tests: `test_surface_life` 106, `test_surface_events` 118, `test_rock_catalog` 766, `test_foam_look` 132.
- **Foam/wake/weather polish:** `StormFoamVfx` look multipliers + stage windrows + live wind advection; `ShipWakeController` look-specific tint/opacity/width/length/fragment with V6 invariance; `OceanLookActive` wiring; no new frame-time instance churn.
- **Ship Systems solo UX:** `GameplayOverlay` single panel covers trim/anchor/pump/repair/hatch/galley/chart/fishing/salvage/trap; `GALLEY FOOD` panel now also lists raw catch with **COOK** (30 s server cook) + **CLAIM** + cooked EAT rows (verified at helm: hunger 30→85); **FISHING RAIL** fires a client-local `FishingIntent` BindableEvent consumed by `FishingClient` to start the existing cast/minigame; **SEARCH NEAREST WRECK** + server helm reach check in `SalvageNodeService` (both request and tick) let a seated helmsman salvage from the ship; top-anchored HUD controls offset below the Roblox topbar inset and CHART/CREW PINGS/CREEL repositioned clear of the status strip.
- **Fishing fixes:** `FishCatalog`/`FishingInventory` now accept Roblox `Random:NextNumber()` (previously only Lune `:Next()` mocks, causing “Nothing is biting here” in Studio); `FishingService` fallback weight/bite random uses `NextNumber`; once-per-voyage starter bait restock in `FishingService` prevents permanent “Out of Worm” dead-end (starter 5).
- **Adversarial review fixes:** reverted unauthorized `MenuStormVfx` lightning changes to the approved baseline (freq/width/color/timing/thresholds restored); removed `SurfaceLifeDirector` procedural bird/timber fallbacks + catalog `fallbackAllowed` flags (missing keys stay explicit); fixed direct-gameplay boot to start surface life/look lab; fixed repair-box pulse; fixed `EnvironmentAssetCatalog` `type(Vector3) == "vector"` validation bug (real Studio templates were falsely `invalid_size`) and dotted `ReplicatedStorage.TempestTideAssets.Wrecks.Ship_Hull_A` resolution; `ServiceUtil`/`GreyboxWorld` EnvironmentAssetCatalog lookup and `GameplayClient` FishCatalog lookup fixed.

**Final verification evidence (2026-12-25)**
- **Lune suite:** **33/33 test files pass, 0 failed** (includes all new tests above; totals include `test_ocean_look_invariance` 846 with 15,240 sampler comparisons max diff 0; `test_ocean_look_profiles` 628; `test_ocean_look_switch_loop` 516; `test_deck_water` 214; `test_fishing_system` 1,921 assertions; `test_trap_server` 105; `test_ship_physics` 203; `test_ship_drive` 149; `test_weather_extreme` 199; `test_rock_catalog` 766; `test_gameplay_rules` 219).
- **Python checks:** `tests/test_ocean_look_maps.py` 87/87; `tests/test_wave_math.py` 19/19.
- **Luau static/compile:** 173 `src/**/*.luau` files analyzed with `luau-lsp analyze --platform=roblox --definitions globalTypes.d.luau`: **0 syntax/parse errors**; 1,796 pre-existing type/lint diagnostics remain (strict/nonstrict table/Instance typing debt; no parse failures).
- **Studio place v288 (saved):** real UI path title → **BEGIN VOYAGE → SOLO** reached `ActiveVoyage` / `NormalSailing` with GUID session, `TT_HatchesSecured=true`, hull 100/bilge 0; `OceanLookLabGui` switched **AbyssalGlass** and **WindCombedSteel** by real click (`OceanLookTransitioning true→false`, template applied) and reset to V6; `Ship Systems` opened by real click; **PUMP** reduced bilge; **PORT repair** set `TT_RepairActive=true`/`ShipRepairing=true`; **OPEN HATCH** toggled false; trim buttons set `StationSailTrim=0.5`; **LOWER ANCHOR** entered `Lowering`; **GALLEY FOOD → COOK (30 s) → CLAIM → EAT** worked (raw 1→0, cooked 0→1→0, hunger 30→85); **FISHING RAIL** cast from helm reached `FishingState=Waiting` with `FishingSessionId` and starter bait restock/consume (`Worm x1`); **SEARCH NEAREST WRECK** at Broken Fleet showed salvage progress and `QA_CargoItemsAdded=1`; Kraken clue/reveal via QA reached `MonsterEncounter`, trap lure deployed via UI (`QA_TrapSuccesses=1`), route active → `TrapWindow`; full trap restraint/specimen flow validated by `test_trap_server` (Lune).
- **Model readiness (runtime):** `ClientSurfaceLife` = `AssetReady_ShipVisualModel=true`, `Ship_Hull_A=true`, `Ship_Cooker_A=true`, `MenuLighthouseModel=true`, `MenuHutModel=true`, `MenuFrameModel=true`; summary `SurfaceAssetReady=11`, `SurfaceAssetMissing=34`, `SurfaceAssetTotal=46` (1 virtual `FishShoal_A`). 34 missing keys are user-authoring gaps (surface/wildlife/monster/sea-stack/supplied ship prop keys), reported honestly with no synthetic substitutes.
- **Screenshots (inspected, saved under `assets/final/`):** `final_gameplay_storm_sailing_2026-12-25.png` (clean v288 HUD, ship/wake/rain/Broken Fleet wrecks in storm), `final_look_abyssal_glass_2026-12-25.png`, `final_look_wind_combed_steel_2026-12-25.png`, `final_ship_tunnel_v6_2026-12-25.png`.

**Follow-up advisory fixes (post-v288, verified and saved as place v295)**
- **SurfaceEventPresentation no-fallback policy:** removed `_buildCargoFallback`/`_buildDistressFallback`/`_buildShoalFallback`/`makePart` and all synthetic event geometry. Missing templates now log once, set `Workspace.ClientSurfaceEvents.MissingCount/MissingKeys`, skip the client visual, and leave the server event cue/parts untouched (`FallbackCount=0`). Studio verified with `ForceEvent FloatingCargo`: `MissingCount=1`, `MissingKeys=Surface_CargoRaft_A`, `children=0`, server `AmbientEvents` retained (2 children), warning says “skipping client visual … no substitute geometry”.
- **Ocean look map verification/fix:** runtime check showed the cloned `OceanNear.OceanLookSurfaceAppearance` had maps, but PoolDebug `OceanLookTemplateColor/Normal/Roughness` were empty because the renderer's template property snapshot returned empty; `_publishVisualState` now falls back to the applied look profile's `Material` map metadata and `snapshotAppearanceMaps` handles string/Content values. Studio v295 verified: `NorthAtlanticV6` attrs = `103460126307086 / 118584742704503 / 99490818682928`; clicking **AbyssalGlass** changed both attrs and the actual `OceanNear` SurfaceAppearance to `138364821820287 / 75122607752023 / 84200227392951`.
- **HUD/topbar & responsive panels:** CreelButton placed at x=218 same inset row as Ship Systems/Atlas (no overlap); ChartButton/CrewSignalButton use `y=140+inset`; ContextualGuide side slot uses `54+inset`; GameplayOverlay modal scaling reserves top and bottom topbar-safe space (`ShipSystemsScale=0.606` at 1274×406 so Close sits at Abs y=15 and is clickable; verified real click closed the panel).
- **Fishing telemetry:** `FishingService` calls `updateQa()` when a session starts and when `sendIdle` ends one; `FishingActiveSessions` now reflects live sessions. Bait restock remains once-per-voyage on empty equipped starter bait; `FishingClient` already refreshed `FishingState/SessionId/PanelVisible` from `refreshPanelMode` on Casting/Waiting/BiteWindow/Fighting.
- **Rev4 comparison matrix (Studio v295, real clicks, 2026-12-25):** `OceanLookComparisonController` captured the full **3 looks × 4 stages** matrix (`Lull`, `FullStorm`, `Squall`, `EyeRelief` × `NorthAtlanticV6`, `AbyssalGlass`, `WindCombedSteel`) into `assets/final/look_matrix_2026-12-25/` (12 PNGs, `contact_sheet.png`, `comparison_records.json`, `README.md`). For matched conditions the ship was temporarily anchored at fixed open-ocean pose `(-300, 4, -120)` facing `-Z` (camera log in `camera_pose_log.json`: ship identical all 12, camera within 0.134 studs / 0.00076 look delta); every record confirms active look/stage/sea state/template maps, all 12 matched (`ALL_MATCHED true`), Reset returned to V6/FullStorm. Visual inspection: V6 cold navy/slate baseline; Abyssal Glass smoother glossier broad highlights/restrained foam; Wind-Combed Steel rougher dense wind-rippled ridges/stronger broken foam.
- **50-switch runtime leak check (Studio v295, real clicks):** two consecutive 50-switch loops (`switch_loop_evidence.json`) kept `OceanNear=1`, `SurfaceAppearance=1`, `TT_OceanLooks=3`, vertices=841/grid=28 and restored exact V6 maps; second loop Workspace children/descendants stayed 27/2472 with no added/removed children (0 click failures). First loop had one transient non-ocean Workspace child appear; look/mesh/template counts stayed fixed. Face/triangle count varied 1544–1556 with the dynamic cave-mask/region state, not a material/instance leak. Added `tests/test_ocean_look_switch_loop.luau` (516 pure checks).
- **Re-verified:** Lune **33/33 files pass**, Python map **87/87** + wave math **19/19**, 173 Luau files **0 syntax errors** / 1,796 pre-existing diagnostics; place saved **v295**.
- **Broken Fleet trap full UI chain (Studio v295, real clicks, 2026-12-25 follow-up):** after a fresh title → **BEGIN VOYAGE → SOLO** run, ship anchored near Broken Fleet via QA positioning (`SailFurled=true`, zero wind override), `ForceMonsterReveal Kraken` reached `TrapState=Ready`; opened Ship Systems by real click and completed **DEPLOY LURE → TrapWindow (approach) → RAISE PORT CHAIN → RAISE STBD CHAIN → Tensioning → WINCH ON → Restrained (1 s) → COLLECT SPECIMEN**. Final attributes: `TrapState=Resolved`, `TrapUsedThisVoyage=true`, `TrapSpecimenCollected=true`, `TrapLastFailure=""`, hull 100; `QA_TrapAttempts=5`, `QA_TrapSuccesses=5`, `QA_TrapFailures=nil`; phase returned to `ActiveVoyage` with player still seated in `HelmSeat` and no settlement. This closes the previous partial-UI limit for the solo trap chain.

**Known limits / unverified (honest)**
- User-supplied surface/wildlife/monster/sea-stack/ship-prop models mostly do not exist yet (34 missing keys); those systems skip/report missing rather than invent geometry. `Ship_HelmWheel_A`, `Ship_NavTable_A`, `Ship_CargoHatch_A`, `Ship_Lantern_A`, `Ship_Harpoon_A` are not supplied; physical station prompts for harpoons remain hidden by design. `Ship_RepairBox_A` is a single meshpart with no movable lid part, so only the server repair flag/pulse is verifiable until a rigged lid model is supplied.
- Finishing a full fishing fight (hook/fight/catch) through Studio UI was not completed in one uninterrupted real-click pass because of the 0.85 s hook window and held-reel timing across tool-call gaps; Lune fishing suite (1,921 assertions) covers the minigame and Studio verified Casting→Waiting and bait restock. Trap full solo UI chain is now Studio-verified above.
- Multiplayer 2–4 player reserved-server/published-place teleport and physical mobile/tablet/portrait testing were not performed (Studio single-client Local Play only). `tools/sync_storm_ocean.sh` remains the full deploy path.
- Luau static analysis still reports 1,796 pre-existing type/lint diagnostics (non-strict table/Instance typing); runtime tests/Studio show no script errors from those paths.
- The Studio MCP `user_keyboard_input` tool returned `Argument 2 missing or nil` for all action shapes; keyboard control was exercised through the server-validated `HelmInput` remote and UI buttons instead of synthetic key events.

### 0.A 2026-12-24 verified additions (place v228)

**Visual overhaul (gameplay)**
- Gameplay sky is now V6 skybox-only: `StormSkyConfig.SkyFaces` base/flash V6 2048px face sets; `SkyboxOnly=true`; `StormWeather.ensureBuilt()` now skips `StormCloudDeck.new` entirely under SkyboxOnly (no cloud card Parts, no hero mesh volumes, Terrain Clouds disabled). Runtime verified: `StormSkyboxOnly=true`, `StormCloudCards=0`, `StormHeroClouds=0`; screenshot `assets/final/gameplay_v6_skyboxonly_2026-12-24.png` shows clean V6 painted sky without blurry cloud cards. `StormSkyConfig.SkyFaces.flash` remains wired for lightning swaps.
- Water: cold North Atlantic palette in `StormOceanConfig.Palette` + real Blinn specular lobe in `StormOceanRenderer` using `SpecularPower/Strength/Threshold` (`ndh` half-vector, restrained max lerp 0.18).
- Waves: restrained cross-swell directional spread in `StormWaveSet`; all wave/sea-state tests pass. `tests/test_wave_system.luau` foam check now derives its compression lower bound from `foamThreshold`/`foamFalloff` instead of the old fixed 0.36.
- Foam/wake: `StormOceanConfig` crest foam tuned; `ShipWakeController` uses pooled alpha-textured sampler-conforming wake patches (`StormOcean_FoamLaceV4`), plus bow/stern foam mounds and side spray; runtime screenshot shows textured wake patch trailing the stern (no flat plates).
- Client HUD coordination: `GameplayHudCoordinator` shared state coordinates ShipHud/FishingClient/new gameplay overlay; responsive logic keys compact layout off viewport width `<900` (not short Studio window height), prompts hide for Helm/Fishing stations and render actionable buttons only.

**Core pre-model gameplay (new modules; all registered in `tools/sync_storm_ocean.sh`)**
- Shared pure rules (`src/gameplay_shared/`): `GameConfig`, `GameplayRemoteNames`, `FishCatalog`, `HungerRules`, `ItemCatalog`, `ProgressionConfig`, `ProfileSchema`, `POICatalog`, `MonsterCatalog`, `VoyageRules`, `RefitCatalog`, `RefitRules`, `SalvageLootTables`, `CargoRules`, `SettlementRules`, `CrewSignalCatalog`, `TutorialCatalog`, `NavigationMath`, `OceanConfig`.
- Server (`src/gameplay_server/`): `GameplayBootstrap.server` (single composition root + Studio QA hook `ServerScriptService.TT_GameplayQAHook`), `ServiceUtil`, `VoyageContextService`, `PlayerDataService` (DataStore lease/reconcile/autosave; StudioMock in Studio), `ProfileAdapter`, `HungerService`, `InventoryService`, `CookingService`, `CargoService`, `ProgressionService`, `POIService`, `SalvageNodeService`, `SeaEventDirector`, `MonsterEncounterService`, `ShipStationService`, `ShipDamageService`, `AnchorService`, `RefitService`, `CrewSignalService`, `TutorialService`, `VoyageSettlementService`, `GreyboxWorld`, `GameplayAnalytics`, `SessionCleanup`, `RateLimiter`.
- Client (`src/gameplay_client/`): `GameplayClient.client` boot, `GameplayOverlay` (status strip/readiness/station prompt/toast/monster HUD/salvage progress/cooking/refit/debrief), `NavigationHUD` (chart/waypoint), `CrewSignalClient` (ping wheel/marker/toast), `ContextualGuide` (tutorial cue), `GameplayHudCoordinator`.
- Helm input extended via Input Action System + touch controls in existing ship client/ship camera orbit/zoom/collision, preserving `HelmInput` payload/rate/seat rules. Audit `src/ship/ShipClient.luau`, `ShipSystemServer.luau`, `ShipCameraController.luau` for exact integration points.
- Tunnel refit loop: Greybox `TunnelRefitPoint`, walkable `TunnelDock` (collision group `ShipRail` so only standing `Crew` collide; ship hull/decks pass through, verified transit reaches `ActiveVoyage`), refit transaction (Marks debit, profile `PurchasedRefits`, ship `Refit_*` attrs, next-voyage application), and two-stage post-voyage flow:
  1. `VoyageDebrief` modal (Continue) → server `RequestContinueVoyage` first press moves `Debrief → Closed`, repairs ship condition (`Hull 100/Bilge 0`), docks ship for refitting/exploration; tunnel dock + `ShipCrewManager` recovery exemption (radius 30 around refit marker in docked phases) lets crew walk to the counter.
  2. At refit counter prompt: `OPEN REFITS` + `NEXT VOYAGE` (phase `Closed`); refit panel also has `NEXT VOYAGE`. Second `RequestContinueVoyage` starts a fresh session: new GUID `VoyageSessionId`, new seed, `Awaiting → TunnelPreparation → Departing → ActiveVoyage`, ship moved to `(-420,4.5,220)`, crew healed/placed on deck, cargo/inventory/hunger/salvage/monsters/events/settlement reset, profile Marks/refits preserved.
- Voyage phase fixes: `onPhaseChanged` only resets per-voyage resources when entering `ActiveVoyage` from a non-`MonsterEncounter` phase (stops monster/voyage reset loops); monster funnel count only on first spawn; `SeaEventDirector:Start()` actually called in bootstrap so ambient events tick/recover; `GameplayAnalytics.Increment` added and CargoService no longer calls a nonexistent `incrementCounter`; settlement apply/finalize wrapped in `pcall` with frozen retry; debrief summary built with `table.insert` (fixes nil hole/error on Returned outcome).

**Studio runtime evidence (single-player Studio Local Play, place v228)**
- Solo handoff from title: `VoyageMode=Game`, `VoyageRuntimeMode=Game`, tunnel transit reaches `ActiveVoyage/NormalSailing` after dock collision fix.
- HUD/prompt: status strip, rank/marks/hold/hunger/hull/bilge/anchor, chart and crew callout panels opened via real mouse clicks; crew ping `MonsterSighted` produced `QA_CrewSignalsSent=1`, marker visible, toast `Fury · MONSTER SIGHTED`.
- Cooking/eating: galley prompt → panel → `COOK` (8 s) → `EAT`; hunger 55→100, `QA_FishCooked=1`.
- Salvage: `BrokenFleet_Crate_02` prompt → `SEARCH` → cargo 0→16/100 (est 32 Marks), `QA_CargoItemsAdded=1`, node `OpenedBySession` set, toast + cargo HUD updated.
- Refit: at docked counter (`Closed`) prompt `OPEN REFITS`/`NEXT VOYAGE`; panel displayed 3 refits + NEXT VOYAGE; bought Hull Reinforcement (Marks 240→140, `RefitHullLevel=1`, ship `Refit_HullLevel=1`, `QA_RefitsPurchased=1`); `NEXT VOYAGE` started fresh session at ocean with Marks 140, `Refit_HullLevel=1`, hull100/bilge0, `QA_VoyagesStarted` incremented.
- Settlement/debrief: `ForceReturnSettlement` after 5 cargo units → `Debrief` phase, `QA_SettlementsReturned=1`, Marks 0→15, debrief visible with title `VOYAGE COMPLETE`, summary `Outcome: Returned | Marks earned: 15 · Captain XP: 50 | Cargo returned: 5/100 units (est. 15 Marks) | Monster: None | ...`; Continue → `Closed`, hull100/bilge0, hold reset. Lost path earlier verified title `RESCUED`, Lost summary, Continue dock/refit access.
- Monsters: `ForceMonsterReveal` → Kraken, phase `MonsterEncounter`, HUD `THE KRAKEN / APPROACHING`; `ForceMonsterResolve DrivenOff` → `ActiveVoyage`, marks +40, HUD hidden, `QA_VoyagesStarted` unchanged (no reset loop).
- Ambient: after `SeaEventDirector:Start` fix, `ForceEvent FloatingCargo` spawned near ship, ship overlap recovered it: cargo 0→5, `ActiveAmbientEvents=0`, parts destroyed, `QA_AmbientEventsSpawned=1`, `QA_CargoItemsAdded=1`.
- Navigation chart, crew wheel, refit panel, cooking panel, debrief panel and ocean skybox-only view verified by screenshots (viewport logical 1274×406, physical 1911×609).
- Full Lune suite: all 16 `tests/test_*.luau` pass (gameplay rules 87/87; wave system all pass; etc.). Compile check: 164 Luau files, 0 failed.

**Limits / still unverified**
- Published 2/4-player reserved-server/lobby flow and live DataStore saves not tested (existing Blocked/environment notes below; Studio uses ProfileAdapter StudioMock + solo same-place handoff).
- No physical mobile device test; responsive rules were verified only at the Studio 1274×406 short/wide window (compact logic now width-based).
- Studio place v228 saved; source/docs/tests/screenshot committed and pushed to `origin main` after this save. `dbg` wake texture warning for `rbxassetid://134499178161727` appeared in console ("No asset content representation found") while a wake still rendered from cached/fallback; verify asset in published place.
- The gameplay roadmap is launch-scope greybox/proxy systems, not final art/audio polish; existing ship features beyond this addendum remain as previously implemented in repo.

### 0.B 2026-12-24 final visual/gameplay pass (place v235; commit `c0bb128` on top of `cfb21f1`)

**Visual overhaul (`visuals.txt` implementation)**
- Single wake owner enforced: `StormOceanClient` no longer starts legacy `StormBoatVfx` (`ENABLE_LEGACY_BOAT_VFX=false`); `ShipWakeController` owns 10 pooled alpha-textured `FoamLaceV4` wake patches + bow/stern/side spray. Runtime: `ShipWakeSingleOwner=true`, `BoatVfx=false`, `StormBoatVfx` folder absent, `ShipWakeVfx` 14 children; screenshot `assets/final/final_gameplay_wake_single_2026-12-24.png`.
- Sky flash fix: `StormWeather.ensureActiveSky()` re-adopts the live `Lighting` Sky after `WorldRevealClient` replaces it, so lightning swaps now hit `ActiveTempestSky`. Forced `RareNearbyStrike` verified `SkyboxBk` base `133961409066263` → flash `115233124673754` → base; base/flash V6 faces wired, `SkyboxOnly=true`, `StormCloudCards=0`, `StormHeroClouds=0`, Terrain Clouds off.
- Ocean/waves: 28 desktop / 24 mobile cells kept after Studio 24-vs-28 measurement (spacing 10.21 vs 8.70; NearMs 8.96 vs 8.7–11.6; no consistent penalty; 32/26 not tested); 10-component wave bank with cross-swell; cold palette + live Blinn specular; `OceanDebugGridCells/Specular/ColorCorrection` debug switches. Foam tuned `birthScore=0.50`, `holdScore=0.36`, spawn 3.0/1.7; sampled active patches 0–1, total 10–18, `CrestSpray=true`.
- HUD: `ShipHud` fixed invalid `LastInputType` property (`GetLastInputType`), `ShipHudHelmActive` published on start/no-op updates; `InputActionSystemActive=true`, `InputActionTouchBindings=0`. Contextual fishing hint now only within ≤14 studs of rail/shore and hidden on helm/modal. Tutorial cue relocates to a left side slot beside centered modals (verified beside chart and debrief). Debrief adds next-refit availability, leak-location breach toast, and no longer overlaps modal text.
- Sky direction captures `assets/final/final_sky_*.png`; overall report/limits in `docs/VISUAL_OVERHAUL_REPORT.md`. Residual: straight-up V6 cubemap face-edge banding, sparse active crest-foam patches, no physical mobile/low-tier or per-map A/B capture.

**Gameplay correctness fixes**
- Ship world bounds wired from `ShipConfig.Bounds` into `ShipOwnershipController` (`-950..750`, `-650..950`), recovery turns runaway ship inward; runtime verified heading south at boundary recovered to heading north (`look.Z=+1`, velZ+14).
- Docked moored hold: `TT_Moored` set in `Debrief/RescuedAfterShipLoss/Closed`, cleared on `TunnelPreparation/Departing/ActiveVoyage/MonsterEncounter/ReturningToTunnel`; `ShipSailingController` zeroes propulsion and holds hull; `AnchorService` keeps Deployed while moored. Verified 6 s Debrief drift `vel=0.3`; Continue Closed keeps ship at dock; hull100/bilge0.
- `ShipClient` deck-riding clamp disabled while `TT_Moored=true`, allowing crew to walk off the ship to the tunnel refit counter; verified refit prompt (`Ship Refit Counter`, `OPEN REFITS`, `NEXT VOYAGE`) and panel open via real clicks.
- Refit server transaction verified via remotes: Marks 187→87, rank2, `Refit_HullLevel=1` on ship + profile; Next Voyage UI button starts new GUID session in open water with Marks/refit preserved and `TT_Moored=false`.
- Monster guarantee verified: reaching return zone with no spawn forces `AbyssalSerpent` `MonsterEncounter/Approaching`; DrivenOff/Escaped and ship-loss/debrief paths settle. Monster visuals/attack style/leak zones derived per species; solo scales telegraph/vulnerability/damage.
- Crew ping verified with real UI open+click in validated runtime (`VoyageRuntimeMode=Game` + active phase): `QA_CrewSignalsSent=1`, event marker shown.
- Hardening: `PlayerDataService` serializes saves, renews lease, retries release save if revision changed mid-write; per-session cleanup closures no-op if a new session has already started (prevents stale delayed cleanup wiping a fresh voyage); state-request throttle entries cleared on player removal; `SessionCleanup`/compact-bounds tests added.
- Full Lune suite passes: 16/16 files (`test_gameplay_rules` 219, `test_ship_physics` 141, fishing 1730 assertions, all wave/immersion/front/underwater/tunnel/lobby tests pass); compile check 164 files, 0 failed.

**Screenshots (all under `assets/final/`)**
`final_gameplay_wake_single_2026-12-24.png`, `final_sky_forward/left/right/back/up_2026-12-24.png`, `final_sky_right_lightning_2026-12-24.png`, `final_chart_modal_cue_2026-12-24.png`, `final_debrief_returned_2026-12-24.png`, `final_refit_prompt_2026-12-24.png`, `final_refit_panel_2026-12-24.png`.

**Still unverified / limits**
- Published 2/4-player reserved-server/lobby flow, live DataStore, physical mobile/tablet/portrait devices, low graphics tier profiling, per-map albedo/normal/roughness A/B; Studio FPS 13–17 at 1274×406 high tier (NearMs 8.7–11.6, ShadeMs 4.4–5.4). Straight-up V6 sky shows subtle cube-edge banding. `rbxassetid://134499178161727` logs a content-representation warning in Studio while textured wake/foam still render; re-upload/verify in published place.

This file is the single source of truth for continuing the project in a new chat. Read it fully first, then read the referenced docs/specs.

---

## 0. MANDATORY rules for the next AI

1. **ALWAYS use subagents** for non-trivial work. Split independent slices, spawn them in parallel (`task` tool, or `write agent://...` to revive idle agents), assign exact file ownership, and integrate/verify yourself. Do not grind through large multi-system changes solo when work can run in parallel.
2. **Do not redesign the UI.** Reuse the existing theme/fonts/palette/button styles (`src/menu/MenuUI.luau`, `MenuTheme.luau`). The user explicitly likes the current parchment + dark wood + brass/gold look.
3. **Never claim success without Studio evidence.** Start Play, query runtime attributes/logs, capture screenshots, actually view them. Be honest about limits, deviations, and skipped work.
4. **Deploy + save after edits.** Apply local edits to Studio, run Play verification, stop Play, then `mcp__roblox_studio_save_place`. The Studio MCP instance ID changes whenever Studio reopens — always call `mcp__roblox_studio_list_roblox_studios` first.
5. **No ship stuff has been implemented** from the master guide because the user has not added a ship model yet. Do not implement ship import/physics/buoyancy/sailing/tunnel transit/crossing unless the user supplies the ship and explicitly asks.
6. **Do not rewrite git history or commit junk.** The repo was initialized from the organized project files; local-only raw research lives in ignored `_local_research/`. Pull/push with normal `git`; never force-push.
7. **Clean throwaway files** (`_tmp*`, `_p*.json`, test crops) after use. Keep upload records/asset-ID JSONs.
8. **Be concrete and honest.** The user notices visual details (button fit, wordmark clipping, border placement, brightness, moon recognizability, jitter, foam) and reports exact issues. Verify visually at the actual viewport.

---

## 1. Project locations / repo layout / Studio

- Working directory: `C:/Users/divya/downloads/ocean`
- GitHub: `https://github.com/diviontop-67/ocean.git` (remote `origin`, branch `main`).
- Roblox Studio MCP commands are shell commands (`mcp__roblox_studio_*`, e.g. `mcp__roblox_studio_execute_luau --studio-id "$SID" --datamodel-type Client --code "$(cat file.luau)"`).
- Current place: `98704929584390` (`Ocean in progress`), universe `10791409101`.
- **Organized repo layout**:
  - `HANDOFF.md` — this file.
  - `README.md` — short entry point.
  - `src/` — all Luau source (`menu`, `storm`, `water`, `shared`, `client`, `server`, `voyage`).
  - `tools/` — deployment/upload scripts and asset generators.
  - `docs/` — subsystem implementation notes; `docs/research/` — early research/art-bible/prompt/notes markdown.
  - `assets/` — generated textures, sky, audio, menu, waterfall, lens, models, final screenshots; `assets/references/` — reference/contact-sheet images.
  - `blender/` — Blender source assets/scripts.
  - `tests/` — Lune wave/sea-state tests + Python wave test.
  - `archive/uploads/` — legacy upload/poll/debug logs split out of root.
  - `_asset_ids*.json`, `_asset_ids*.txt`, `*_uploads.jsonl` — kept at repo root deliberately because generators (`tools/gen_menu_assets_module.py`, `tools/build_menu_manifest.py`, `tools/gen_audio_overrides.py`, etc.) read/write them from the project root.
  - `_local_research/` — **gitignored local-only** raw reference material moved here: `.sotref/`, `skills/` (includes nested third-party git repo), raw `videos/` (~210 MB), `water_references/`, `water_references.zip`, `docs_cache/`, `claude-eyes/`. Not needed to run the project; kept on disk.
- **Auth/pushing**: git remote is HTTPS; Windows Git Credential Manager is configured (`credential.helper=manager`, `selected=wincred`). Local git identity is set for this repo (`diviontop-67` / `diviontop-67@users.noreply.github.com` if unset). If push fails auth, ask the user to authenticate GitHub (no credentials are stored in repo).
- Studio HTTP/Open Cloud asset upload: `bash tools/upload_menu_assets.sh <StudioID> "key|repo/relative/file.png|DisplayName|description|Image"`; set `OUT_FILE=...jsonl` to record. Uses MCP `open_cloud_invoke`. Retry once on transient `No Roblox Studio instances are connected`.
- **Deploy everything**: `STUDIO_ID=<sid> bash tools/sync_storm_ocean.sh [noplay|play|stop]`.
  - Stops play, cleans old scripts/folders, pushes all storm/menu/voyage/tunnel/tunnel-boot modules, resets SurfaceAppearance template to V6 water maps, forces `LightingStyle=Realistic`, optionally starts Play.
  - It **deletes/recreates** runtime Workspace systems (`StormIsland`, `StormBoat`, `StormRockFormations`, etc. rebuilt by `StormOceanServer`; `Workspace.Tunnel` rebuilt by `TunnelEnvironmentServer`). `Workspace.PoolDebug` / saved workspace props remain.
- **Selective pushes** are fine for 1–4 files: stop play, wait for `Current Studio Mode: Edit`, destroy old script and `multi_edit` with `old_string=""`. **Always wait/check Edit mode before pushing + restarting Play**; otherwise you may edit Edit while old Play keeps running and misread stale runtime state.
- Common issue: if `mcp__roblox_studio_*` reports no studio / old SID disconnected, call `mcp__roblox_studio_list_roblox_studios` and use the new ID. If a teleport test runs in Studio, Play may restart/close briefly.
- Current repo still has **most recent verified local changes saved to Studio v167**, including the resized Choose Voyage buttons. Repo push includes those sources and latest handoff.

---

## 2. What the game is / user's visual direction

TEMPEST TIDE is a stylized-but-realistic storm ocean experience:
- **Title/menu**: 3D night harbor scene with a dark storm ocean (animated waves + caustics/ripple layers), dock, ship silhouette, storm-cloud skybox with rain and lightning, and a faint **native Sky moon at 2.2°** (detailed lunar disc), with an upright 3D wooden fantasy map board (`HeroBoard`) carrying a parchment map and wordmark `TEMPEST TIDE`. 2D UI overlays the 3D board: title options (BEGIN VOYAGE / SETTINGS / CREDITS), coffee-stained parchment Settings & Credits panels, and voyage pages (Choose Voyage / Crew Lobbies / Create Crew / Crew Room / 15 s Countdown).
- **UI theme**: pale parchment, thick dark wood frame with brass/gold corner ornaments, aged-gold details, restrained serif typography. Reuse exact existing Theme fonts/palette. Never add modern neon/blue panels.
- **Title border rule**: **no full-screen border**. Ornate designed border (corner/bar/medallion assets) belongs **inside** Settings panel, Credits panel, and multiplayer voyage pages (Lobbies/Create/Crew/Countdown). **Choose Voyage page has NO extra designed border** (only the 3D board frame).
- **Buttons**: title options moved slightly down and stable (no jitter), 3D board straightened at source (roll 0, yaw −11.1°), buttons/pages unrotated. Choose Voyage buttons (SOLO/MULTIPLAYER/BACK) were reduced **only on that page** to height 42 / gap 6 so BACK fits inside the big board frame (verified v167).
- **Max Crew / Visibility** on Create Crew use themed brass/wood **arrow sprite buttons** flanking the value (`assets/menu/UIArrow_Left.png`, `UIArrow_Right.png`) — not dark pill buttons.
- **Menu wordmark**: complete `TEMPEST TIDE`; 3D SurfaceGui uses `ScaleType.Stretch` in an exact aspect-correct box because Roblox SurfaceGui `Fit` clipped the top of the letter T.
- **Title audio**: reduced ambience (bed gain .62, harbor .12, music .26) and three distinct uploaded wave loops Splash A/B/C; Wave Sound setting persists.
- **Gameplay**: dark storm ocean with multi-scale waves (small/medium/big/rare huge packets), V6 elongated-ripple PBR water (no gravel sparkle), real-time lighting/storm weather, rain cycle (wet 1–2 min → fade → dry 2.5–4 min → ramp), skybox-only clouds + subtle native Clouds, far Atmosphere fog, lightning (mostly cloud flashes, occasional thin branching near-white bolts), rocks/island with seabed bases + 12 ocean outcrops, server-simulated test boat, tunnel/waterfall/lens droplets.

---

## 3. MD files / research guides to read

### In repo
- `docs/MASTER_GUIDE_IMPLEMENTATION.md` — status, verification evidence, and honest deviations from the latest master guide.
- `docs/VOYAGE_UPGRADE_CONTRACT.md` — RemoteEvent names/payloads and file ownership for voyage UI/backend.
- `docs/VOYAGE_BACKEND.md` — server architecture, MemoryStore records, TTLs, teleport/failure handling, place deployment notes.
- `docs/STORM_OCEAN.md` — overall ocean/storm architecture and acceptance status (older pass).
- `docs/STORM_SKY.md`, `docs/STORM_SKY_FINAL.md`, `docs/STORM_SKY_AUDIT.md`, `docs/STORM_CLOUDS_BLENDER.md`, `docs/STORM_CLOUD_LOD.md` — sky/cloud history.
- `docs/MENU_SCENE.md`, `docs/MENU_UI.md`, `docs/MENU_ASSETS.md`, `docs/MENU_AUDIO.md` — title board/UI/audio details.
- `docs/WATER_SYSTEM.md`, `docs/BUBBLES.md`, `docs/STORM_AUDIO*.md`, `docs/STORM_FOLEY.md`, `docs/STORM_DESIGN.md` — subsystem notes.
- `docs/research/ANIME_WATER_DIRECTION.md`, `docs/research/ART_BIBLE.md`, `docs/research/PHASE0_RESEARCH.md`, `docs/research/REFERENCE_NOTES.md`, `docs/research/VIDEO_NOTES.md`, `docs/research/DOWNLOADS.md`, `docs/research/ORCHESTRATION.md`, `docs/research/anime_water_style_prompt_1.txt` — early art direction/reference notes (blue/illustrative refs were later superseded by user's dark storm direction).
- `CREDITS.md` — asset provenance/licensing; `_asset_ids_final.json` + other `_asset_ids*.json`/`*_uploads.jsonl` — uploaded asset IDs.
- `archive/uploads/` — old upload/poll/debug logs; not runtime inputs.

### In `C:/Users/divya/downloads/` (user-provided specs)
- **`Tempest_Tide_Master_Ship_Physics_Fog_Clouds_SeaStates_Guide_1.md`** — latest master spec (4209 lines). Ship sections are **skipped for now**; non-ship parts (fog Part XXVII lines 2625+, visibility/optimization Part XXVIII 2798+, sky-integrated clouds Part XXIX 2991+, sea states Part XXX 3175+, wave shape/breaking Part XXXII 3694+, weather director XXXIII 3918+, extras XXXIV 3962+, instruction/checklist 4010+) are implemented/deviation-documented.
- `Roblox_Lightning_Moon_Multiplayer_Lobby_Deep_Research_Guide_1.md` — lightning/moon/Solo-Multiplayer lobby spec (implemented; see §7–8 limits).
- Older guides for history: `Roblox_Storm_Ocean_Rock_Splash_Continuity_Optimization_Guide.md`, `Roblox_Unified_Cinematic_Loading_Title_Research_Guide_1.md`, `Roblox_Storm_AAA_SFX_Research_Implementation_Guide.md`, `Roblox_Terrifying_Storm_Sky_Research_Guide_1.md`, `Roblox_Storm_Ocean_Wave_Foam_Fix_Guide_1.md`, `Roblox_Storm_Ocean_Water_Deep_Research_Guide_1.md`, `Roblox_Stormy_Weather_Deep_Research_Guide_1.md`, `Roblox_AAA_Water_System_Deep_Research_2.md`.

### Important websites
- **Roblox Creator Docs**: Atmosphere https://create.roblox.com/docs/environment/atmosphere ; Dynamic Clouds https://create.roblox.com/docs/environment/clouds ; Global Wind https://create.roblox.com/docs/environment/global-wind ; Skyboxes https://create.roblox.com/docs/environment/skybox ; Sky API https://create.roblox.com/docs/reference/engine/classes/Sky ; Lighting https://create.roblox.com/docs/reference/engine/classes/Lighting ; SurfaceAppearance https://create.roblox.com/docs/reference/engine/classes/SurfaceAppearance ; EditableMesh https://create.roblox.com/docs/reference/engine/classes/EditableMesh ; Beams https://create.roblox.com/docs/effects/beams ; ParticleEmitters https://create.roblox.com/docs/reference/engine/classes/ParticleEmitter ; Teleport between places https://create.roblox.com/docs/projects/teleport ; Teleport to private servers https://create.roblox.com/docs/projects/teleport-private-servers ; TeleportOptions https://create.roblox.com/docs/reference/engine/classes/TeleportOptions ; Memory Stores https://create.roblox.com/docs/cloud-services/memory-stores ; MemoryStoreSortedMap https://create.roblox.com/docs/reference/engine/classes/MemoryStoreSortedMap ; MessagingService https://create.roblox.com/docs/cloud-services/cross-server-messaging ; Player:GetJoinData https://create.roblox.com/docs/reference/engine/classes/Player#GetJoinData ; Streaming https://create.roblox.com/docs/workspace/streaming ; Performance https://create.roblox.com/docs/performance-optimization/improve ; Duvall Drive lightning https://create.roblox.com/docs/resources/the-mystery-of-duvall-drive/develop-a-moving-world ; Roblox release notes 743 (legacy reserved server deprecation) https://create.roblox.com/docs/release-notes/release-notes-743
- **Meteorology / waves**: NOAA JetStream Ocean Waves https://www.noaa.gov/jetstream/ocean/waves ; NOAA lightning types https://www.nssl.noaa.gov/education/svrwx101/lightning/types/ ; NOAA thunder distance https://www.noaa.gov/jetstream/lightning/sound-of-thunder/learning-lesson-determining-distance-to-thunderstorm ; WMO marine/Douglas scale https://community.wmo.int/site/knowledge-hub/programmes-and-initiatives/marine-services/frequently-asked-questions ; NOAA NDBC wind sea/swell https://www.ndbc.noaa.gov/faq/windsea.shtml ; Met Office cumulonimbus https://weather.metoffice.gov.uk/learn-about/weather/types-of-weather/clouds/low-level-clouds ; NWS storm spotter glossary https://www.weather.gov/oun/spotterglossary ; TU Delft wave dispersion https://coastal.citg.tudelft.nl/book/2a_pre_knowledge_waves.html ; NVIDIA GPU Gems water https://developer.nvidia.com/gpugems/gpugems/part-i-natural-effects/chapter-1-effective-water-simulation-physical-models ; Self Shadow RNM blending https://blog.selfshadow.com/publications/blending-in-detail/ ; NASA CGI Moon Kit https://science.nasa.gov/svs/cgi-moon-kit/ ; Swinburne angular diameter https://astronomy.swin.edu.au/cosmos/A/Angular%2BDiameter
- **Tools/other**: Blender docs https://docs.blender.org/ ; Roblox physical units https://create.roblox.com/docs/physics/units

---

## 4. Architecture / important files

- `src/menu/`
  - `MenuExperience.client.luau` — builds scene/UI/audio, loading→title→voyage handoff, layout alignment to 3D board (`GuiService:GetGuiInset()` correction, throttled during reveal, frozen after reveal to prevent jitter), title clouds suppression, voyage mode handling (`player.VoyageMode`/Workspace attributes), QA events in `ReplicatedFirst.HandoffSignals` (`QABeginVoyage` with `Fire()` = open Choose page, `Fire(true)` = direct voyage; `QAOpenSettings`, `QAOpenCredits`).
  - `MenuSceneBuilder.luau` / `MenuSceneConfig.luau` / `MenuSceneController.luau` — 3D harbor, HeroBoard (straight: roll 0, yaw −11.1°), SurfaceGui board art (logo uses Stretch fix), native Sky moon (`MoonTextureId` 105054372040323, `MoonAngularSize` 2.2, `ClockTime` 5.3, `GeographicLatitude` 65), animated EditableMesh MenuWater waves + layered caustic/ripple textures, lighting spec, camera guard against respawn reset.
  - `MenuStormVfx.luau` — title storm skybox swaps (uses `SkyFacesTitle`), rain emitters, branching thin lightning pool (core+halo, 3 L1 + optional L2 fork, varied widths, pulses ≤0.4 s; ~70% cloud-only flash, 30% visible bolt; thunder pool; QA attrs `Workspace.MenuStormDebugBolt`, `MenuStormDebugHold`). Preserves moon props.
  - `MenuUI.luau` — all 2D UI: title options, Settings/Credits panels, voyage pages, slider (concentric gold knob, exact pointer mapping via inset `KnobTravel`), ornate sheet border helper (`addSheetBorder`/`layoutSheetBorders`), no full-screen border, page visibility root toggle, arrow selectors for Max Crew/Visibility, Choose buttons height 42/gap 6.
  - `MenuTheme.luau` / `MenuAssets.luau` / `MenuAudio.luau` — palette, fonts, whitelisted asset keys (includes `ui_border_*`, `ui_arrow_left/right`, `menu_logo`, `menu_panel_paper`), audio layers/gains/wave variants.
- `src/storm/`
  - `StormWeather.luau` — gameplay rain cycle, storm skybox/cloud state, rain/mist emitters; **no longer writes fog** (director owns it); rain curtain card counts set to 0; `setWindDirection`, `setRainIntensity`.
  - `StormPresets.luau` — calm/normal/stormy weather presets (no FogStart/FogEnd/FogColor).
  - `StormSkyConfig.luau` — `SkyboxOnly=true`, `SkyFacesTitle` & `SkyFaces` (all 6 face IDs; Bk = banded 139517683918168 / flash 129704328919694; other faces = isotropic 95741356720027 / flash 90641533445646; feathered 1024²).
  - `StormSkyMotion.luau` — sky card/curtain drift (curtain counts now 0) & fall direction.
  - `StormWeatherDirector.luau` — **central weather director** (fog + native Clouds + GlobalWind + sea-state/visibility pockets; see §5).
- `src/water/`
  - `StormOceanConfig.luau` — palettes, single warped grid (desktop cells 24, mobile 20, size 2000), V6 CausticOverlay IDs, `PresetOverrides` (storm targetHs 18, normal 12, calm 7), sea state defaults.
  - `StormOceanRenderer.luau` — EditableMesh ocean; per-frame geometry when affordable (budget share .45 / max 6.5 ms, adaptive spread), UV every 4 frames, single full color batch every 8 frames (every frame during flash), fast arrays + slow `sampleInto` shoal path; state sync with SeaStateController; stats/QA attrs.
  - `StormWaveSet.luau` — multi-layer component bank (long/cross/wind/chop/micro), classes small/medium/big/huge (10 waves in storm: 3 small, 4 medium, 2 big, 1 huge packet), phase-continuous sea-state scaling, rare escalation, foam threshold scaling.
  - `TunnelEnvironment.luau` — deterministic slate sea-cave builder + config (origin `(-420,4,420)`).
  - `StormWaterfallVfx.luau` — layered waterfall rig/controller (19 beams, 9 emitters, bounded bursts, API).
- `src/shared/`
  - `OceanWaves.luau` — wave math/sampler API (`getHeight/getNormal/getFlow/sampleInto/listWaves/clone/createWaveSet/newSampleTable/setDepthAt`), deep-water dispersion, breaking/foamMask fields.
  - `SeaStateProfiles.luau` / `SeaStateController.luau` — 7 sea states (Small→Phenomenal), shared-clock deterministic smooth transitions, rare escalation schedule, QA attrs.
  - `StormLightningData.luau` — lightning payload/sanitizer (MAX_BOLT_POINTS 16, MAX_BOLT_BRANCHES 4 incl Level 2, WidthProfile, Branches).
  - Legacy `OceanConfig/OceanRenderer/...` files remain but current stack uses `src/water` + `src/storm`.
- `src/client/`
  - `StormOceanClient.luau` — boots renderer/ocean VFX/director after menu handoff; `ENABLE_FOAM_QUADS=false` (detached StormFoamVfx quads disabled); V4_ASSETS points at V6 PBR; starts `DecorativeVfxCuller`; tags optional shore spray; sets SLIM LOD on rock formation models.
  - `StormLightningClient.luau` — thin near-white branching hero strikes from server payload; mostly cloud flashes; synchronized closest-segment thunder via StormAudio.
  - `WaterLensDroplets.luau` — local ScreenGui lens droplets (7 sprites, 3 layers, API + QA).
  - `TunnelClientBoot.luau` — tiny boot requiring WaterLensDroplets + StormWaterfallVfx.
  - `DecorativeVfxCuller.luau` — client-local distance culler with hysteresis (500/620).
  - Other VFX: `BubbleVfx`, `StormSpray`, `StormBoatVfx`, `StormShoreVfx`, `StormFoamVfx` (module retained, disabled).
- `src/server/`
  - `StormOceanServer.luau` — island slate top + 19 parts with bases to FLOOR_Y −150 + 12 `StormRockFormations` outcrops with seabed shafts, boat assembly `StormBoat` (test boat, server-owned, VectorForce/Torque buoyancy), preset relays, debug attrs.
  - `StormLightningServer.luau` — server event scheduler/payloads (internal cloud flash majority, C2C, rare CG; steers preset via Workspace.OceanPreset; does not yet read `StormLightningFrequencyMultiplier`).
  - `StormWeatherDirectorServer.luau` — bootstraps `StormWeatherDirector.getDefault()` server role.
  - `TunnelEnvironmentServer.luau` — builds `Workspace.Tunnel` + waterfall + `TunnelIntegration` BindableEvent/remote hooks + QA attrs.
- `src/voyage/`
  - `VoyageConfig.luau` — place IDs fallback all `98704929584390`, timers (15 s countdown, heartbeat 12 s, TTL 75 s), rate limits, MemoryStore names, remote names.
  - `VoyageData.luau` — validators/sanitizers/allowlists/session records.
  - `VoyageMenuServer.luau` — solo reserved GUID teleport, lobby directory listing/create/join atomic UpdateAsync, rollback/errors.
  - `VoyageLobbyServer.luau` — lobby arrival validation, roster/host transfer, 15 s server countdown, group TeleportAsync to reserved game server, heartbeats/TTL, retry/failure handling.
  - `VoyageGameValidator.luau` — validates Solo/Multiplayer arrival via GetJoinData + session record, sets `VoyageMode=Game`, `VoyageRuntimeMode=Game`.
- `tests/test_sea_state_system.luau` — Lune tests for sea states/wave field/sampler; `tests/test_wave_math.py`.
- `tools/`: `sync_storm_ocean.sh`, `upload_menu_assets.sh`, generators (`gen_storm_moon.py`, `gen_menu_panel_paper.py`, `gen_ui_border_ornament.py`, `gen_menu_wave_variants.py`, `gen_storm_water_v6.py`, `gen_waterfall_assets.py`, `gen_lens_droplets.py`, `gen_caustic_seabed.py`, `build_menu_manifest.py`, `gen_menu_assets_module.py`, etc.).
- `assets/`: generated textures, sky variants (`assets/sky_v3/hc2..hc6`), moon (`assets/sky_moon`), menu (`assets/menu`), waterfall (`assets/waterfall`), lens (`assets/lens`), reference images (`assets/references`), final screenshots (`assets/final/final_title_2026-12-23.png`, `final_gameplay_2026-12-23.png`, `choose_buttons_fixed_2026-12-23.png`, `lens_droplets_demo_2026-12-23.png`, `tunnel_waterfall_2026-12-23.png`).
- `blender/` — source Blender files/scripts (storm cloud assets etc.); note older Blender ocean tiles/LOD rings are not used by final build.

---

## 5. Fog system (user asked “why didn’t you work on it” — it IS implemented)

- **File**: `src/storm/StormWeatherDirector.luau` (`FOG_PROFILES`, Atmosphere apply/blend, lightning excluded) + `src/server/StormWeatherDirectorServer.luau` bootstrap + `src/client/StormOceanClient.luau` attaches the client director only after menu handoff.
- **One Atmosphere** under Lighting (`TempestAtmosphere`, reuses existing `MenuSceneConfig` Atmosphere on client; snapshots/restores on stop). No legacy FogStart/FogEnd/FogColor writes from gameplay weather/presets.
- **Profiles**: Lull `.09/.65/360`, StormBuilding `.11/.82/320`, **FullStorm `.13/1.0/280`**, Squall `.18/1.45/210`, Extreme `.22/1.8/160`, Eye `.10/.75/340`, Pocket `.11/.82/320`; Offset `.22` (Squall/Extreme `.25`), Glare 0, muted slate-grey Color/Decay. Transitions cancelable/smoothstep (Lull→Storm 10 s, Storm→Squall 6 s, Squall→Storm 14 s).
- **Title fog** is separate: `MenuSceneConfig.MenuLightingSpec` Atmosphere (Density .16, Haze .8, StartDistance 45) for the close harbor; gameplay fog is controlled by the WeatherDirector.
- **Verified final smoke**: gameplay Atmosphere `0.13/1.00/280`; PoolDebug attrs `StormFogDensity=0.13`, `StormFogHaze=1`, `StormFogStartDistance=280`. Fog is intentionally restrained per guide; if the user wants visibly heavier fog, tune `FOG_PROFILES` (e.g., FullStorm Density .15–.18 / Haze 1.15–1.4 / Start 220–260) and verify horizon remains readable.

---

## 6. Verified final state (2026-12-23, place v167)

- Title: `stage=title`, `MenuStormVfx=true`, native `Clouds` disabled on title (client), no full-screen border, lens GUI + tunnel + 19 waterfall beams present, 0 relevant script errors. Title screenshot shows complete wordmark, upright board, storm sky clouds, detailed native moon, readable harbor/water; settings/credits/voyage borders only in their panels/pages.
- Choose Voyage: buttons resized to 42 px / gap 6; measured `SoloButton y=120..153`, `Multiplayer y=155..187`, `Back y=190..222` inside 2D board `y=1..230` (BACK fits). Screenshot `assets/final/choose_buttons_fixed_2026-12-23.png`; saved into Studio v167 (was v165 before this fix; v166/167 save sequence from the new Studio session).
- Gameplay (after direct handoff `QABeginVoyage:Fire(true)`):
  - `Fps≈31–34`, `UpdateMs≈5.5–7.9 ms`, `GeoMs≈4–4.9`, `ShadeMs≈1.9–3.0`.
  - `SamplerOk=true`, `WaveCount=10`, `WaveHs≈21.96`, `SeaState=Huge`, `StormWeatherStage=FullStorm`, `StormFogDensity=.13`, `StormCloudCover=.28` (subtle native Clouds), `GlobalWind=(22,0,-10)`, `StormCloudCards=0`, `StormSkyboxOnly=true`, `BoatHeightError≈0.003–0.74`, `FoamVfx=false`.
  - Visual: clean banded storm skybox on forward face + isotropic side/up faces (no diagonal stripe artifacts after native Clouds softened), no floating foam sticker quads, V6 elongated-ripple water, multi-scale waves, 12 rock outcrops with seabed bases + island base, rain cycle.
- Lens droplets demo via server RemoteEvent: `ActiveDroplets=8`, `LastAction=Hull`; visible transparent beads around edges/center.
- Tunnel: `Workspace.Tunnel` 350+ parts, 19 waterfall beams; interior camera screenshot archived.
- Voyage UI: Choose → Lobby Browser → Create Crew (arrow selectors) → Crew Room → Countdown verified in Studio; Crew/Countdown triggered through real server `LobbyState` / `CountdownStarted` remote simulation (see limitations for real published teleport test).

---

## 7. NOT done / known limitations / TODO

### Blocked / environment
- **Dedicated Lobby Place & Game Place not created**: Open Cloud place-creation API returned **403** (`Resources not authorized`). `VoyageConfig` uses same-place fallback (`LobbyPlaceId=GamePlaceId=MenuPlaceId=98704929584390`) with fresh `TeleportOptions.ReservedServerId` GUIDs. To go production: create 2 places in universe `10791409101`, deploy `VoyageShared` + server scripts there, update `VoyageConfig.LobbyPlaceId` / `GamePlaceId`, publish, and run a real 2-client/4-client published test.
- **Published multi-client teleport test not done**: in Studio Local Play, TeleportAsync restarts/leaves the test session rather than exercising reserved-server `GetJoinData` arrival; server logic validated with Lune tests, UI via simulated remote events.
- **StreamingEnabled** left off (runtime-created Workspace systems: ocean, tunnel, boat, island, storm folders). `Model.LevelOfDetail=SLIM` set on rock formations, but SLIM/LOD streaming needs `Workspace.StreamingEnabled` after validating those runtime systems. Decorative VFX culler is active for tagged shore spray.

### Intentionally skipped (ship-dependent)
- Tripo ship import, collision proxy, RootPart/weld assembly, buoyancy Attachments/controller, heave/pitch/roll integration with ship, sailing controls/propulsion/wind/rudder, capsizing/righting, ship crest response, cave/transit 5–7 s approach path, bow/hull/stern waterfall crossing physics, crew seats, multiplayer ship ownership. **User has not added a ship model yet and explicitly said skip ship stuff.**
- When ship arrives: replace/remove the placeholder `StormBoat` in `StormOceanServer.luau` or integrate a real ship asset; revisit tunnel clearance using `GetBoundingBox()` (currently built for reference envelope 56L×18B×40H, clear passage 34×58); wire `TunnelIntegration` BindableEvent (`"bow"`, `"hull"`, `"stern"`, `"cascadeOn/off"`, `"lensDemo"`) and `TunnelWaterfallTrigger` / `TunnelLensDroplets` remotes.
- Tunnel cave is deterministic chunky slate assembly (no usable Blender cave GLB existed), non-collidable visible shell + 8 invisible collision proxies; no Blender organic cave mesh, no cave/waterfall audio; tunnel local plunge pool covers most of global ocean mesh underneath but a renderer exclusion mask is still needed to fully hide open-sea waves inside tunnel.

### Visual/technical debt
- Skybox art is procedural banded/isotropic storm clouds (seamless, readable) rather than a hand-painted single towering cumulonimbus/anvil composition described in guide §32.3; could be replaced later.
- Native `Clouds` values are intentionally below guide starting range (FullStorm `.28/.14` vs `.82/.62`) because heavier settings rendered as dark diagonal slabs covering the skybox/moon. Native Clouds are disabled locally during title menu; gameplay uses soft cover .28/density .14, color (132,142,156). Tune in `StormWeatherDirector.CLOUD_PROFILES` if user wants more cloud presence.
- `StormWeatherDirector` publishes `StormLightningFrequencyMultiplier`; `StormLightningServer` does not yet read it (it follows Workspace.OceanPreset changes: Lull→calm, StormBuilding/Eye→normal, FullStorm/Squall/Extreme→storm). Add multiplier read for exact squall frequency.
- Sea state Hs cap: Storm targetHs 18 mapped to VeryRough/Huge; Phenomenal ≈29.15 studs, not guide's >50 studs; huge moments come from rare escalation + huge packet. Escalation/weather auto events should be checked for desired frequency.
- StormFoamVfx detached quads remain in repo but disabled (`ENABLE_FOAM_QUADS=false` in StormOceanClient); re-enable only if surface-conforming foam is fixed.
- Character is the player's own Roblox avatar (no ship/character customization yet). The user's avatar appears in screenshots as the default orange/yellow character.
- Texture streaming delay after fresh Play start (~seconds to 20 s) can make water/sky look flat initially; wait/retry capture.
- `MenuBootLoader` sometimes logs 25 s preload timeout on first Play after many new assets; menu still loads after. Consider preloading only essential assets.
- Studio window/viewport size varies between captures (e.g. logical 1274×406 vs 803×406 vs 1911×609 physical); UI is responsive; re-run viewer checks at target aspect.
- `shared.TempestMenu` is not readable from `execute_luau` context; use UI mouse clicks / `ReplicatedFirst.HandoffSignals` BindableEvents (`QABeginVoyage`, `QAOpenSettings`, `QAOpenCredits`) or Server remote simulations.
- Mouse click via MCP `user_mouse_input` needs the correct action schema: `--actions '{"action":"mouseButtonClick","x":626,"y":93,"mouse_button":"left"}'` (coords are logical GUI pixels = AbsolutePosition space).
- `mcp__roblox_studio_screen_capture` camera args need JSON: `-j '{"camera_position":[-420,20,405],"look_at_position":[-420,18,275]}'`.
- Title screenshot in v167 came from a new Studio window at 1911×609 physical (logical ~1274×406): the 3D harbor board with ship/harbor/moon looks correct and Choose buttons fit, but always re-check at 16:9 if user changes aspect.

---

## 8. QA / testing commands

- Deploy + Play: `STUDIO_ID=<id> bash tools/sync_storm_ocean.sh play`
- Deploy only (Edit): `STUDIO_ID=<id> bash tools/sync_storm_ocean.sh noplay`
- Stop Play: `mcp__roblox_studio_start_stop_play --studio-id "<id>" --is-start=false`, sleep 4, check `get_studio_state` shows `Current Studio Mode: Edit`, then save: `mcp__roblox_studio_save_place "<id>"`.
- Lune sea-state tests: `cd C:/Users/divya/downloads/ocean && lune run tests/test_sea_state_system.luau` (Lune via installed tool shim/path).
- Luau syntax/analyze: `/c/Users/divya/.rokit/tool-storage/johnnymorganz/luau-lsp/1.70.1/luau-lsp.exe analyze --platform=roblox --definitions=skills/roblox-suite/types/globalTypes.None.d.luau <file>` (note `skills/` moved to `_local_research/skills/`; update path accordingly or use your own defs).
- Useful runtime QA:
  - Title: `workspace.PoolDebug:GetAttribute("MenuStage")`, `MenuStormVfx`; wait for `stage=title`; check `PlayerGui.MainMenuGui` buttons/board.
  - Gameplay: `PoolDebug` attrs listed in §6; logs via `mcp__roblox_studio_get_console_output "<sid>"`.
  - Voyage remotes: `ReplicatedStorage.VoyageRemotes` 13 RemoteEvents; trigger UI via `--actions` clicks, or server `execute_luau --datamodel-type Server` `LobbyState:FireAllClients({...})`, `CountdownStarted:FireAllClients(workspace:GetServerTimeNow()+15)`.
  - Lens demo: Server `ReplicatedStorage.TunnelLensDroplets:FireAllClients("Demo")`; query `WaterLensDropletsGui:GetAttribute("ActiveDroplets")`.
  - Tunnel: `workspace.Tunnel`; waterfall `Tunnel/WaterfallVfx`; QA attributes on Tunnel (`QA_WaterfallAction`, `QA_LensAction`).

---

## 9. Key asset IDs

Full lists: `_asset_ids_final.json`, `_asset_ids_tunnel_waterfall.json`, `_asset_ids.json`, `_asset_ids_menu*.json`, `_asset_ids_audio.json`, `*_uploads.jsonl`.
- Menu logo `108440394645802`; panel paper `84396112027140`; UI border corner/bar/medallion IDs + arrows `ui_arrow_left=92657394692247`, `ui_arrow_right=127699461413932`.
- Wave ambience loops: Splash A `102706135565369`, B `113554351451407`, C `133721476512033`.
- Moon: `105054372040323`; contrast v2 `115655491928216` (v1 wired).
- Storm skybox HC5/HC6: banded Bk base `139517683918168` / flash `129704328919694`; isotropic side/up/down base `95741356720027` / flash `90641533445646`.
- V6 water PBR: ColorMap `103460126307086`, NormalMap `118584742704503`, RoughnessMap `99490818682928` (sync script template updated; client V4_ASSETS updated).
- Waterfall (Curtain A/B/C, whitewater, foam, mist, spray) and lens sprites: IDs in `_asset_ids_tunnel_waterfall.json` and `_asset_ids_final.json`.
- Older sky/cloud/audio IDs remain in `_asset_ids.json`.

---

## 10. Suggested next steps (priority order)

1. **Ship arrival**: when user provides the Tripo ship model, implement the skipped master-guide ship sections (proxy/welds/attachments/buoyancy/sailing/transit/crossing) and revisit tunnel clearance; skip nothing else from the master guide.
2. **Published voyage testing**: create Lobby/Game places, update `VoyageConfig`, publish, and run real 2-player/4-player solo/lobby/countdown/group-teleport verification; fix any MemoryStore/Teleport issues found.
3. **Visual refinements**: improve skybox art to a coherent cumulonimbus/anvil if user wants; tune native Clouds Cover/Density above .28/.14 only if diagonal-slab artifact avoided; optionally enable `StormLightningFrequencyMultiplier` read in `StormLightningServer`; add cave/waterfall audio if assets supplied.
4. **Fog tuning if requested**: current fog values are implemented and verified (`FullStorm .13/1.0/280`); if user says it is still not visible enough, raise FullStorm density/haze/lower start distance in `StormWeatherDirector.FOG_PROFILES` and capture horizon screenshot.
5. **Performance/streaming**: validate and enable `Workspace.StreamingEnabled` safely, verify SLIM/streaming with runtime-created systems, monitor Studio FPS and `UpdateMs`.
6. **Polish**: add cave ocean exclusion mask, fix any lingering font/border/layout edge cases at 16:9, mobile/tablet test; update docs/changelog and save place after every verified pass.

---

## 11. Git workflow for next chat

- Repo: `https://github.com/diviontop-67/ocean.git` (`main`). Keep `src/`, `tools/`, `docs/`, `assets/`, `tests/` organized; put raw research/reference dumps in `docs/research/` or `assets/references/`, never dump temp logs in root. Keep `_asset_ids*.json` at root because generators read them there.
- `_local_research/` is gitignored; don't add it or raw video/skills directories.
- Before finishing substantial work: update this handoff and relevant `docs/`, `CREDITS.md` / `_asset_ids*.json` when uploading assets, save Studio place, commit with a clear message, and push to `origin main`. Never force-push.

## 12. Final reminders

- The user reads UI/visuals closely and reports exact issues (button fitting, wordmark clipping, border placement, brightness, moon recognizability, jitter, foam). Always verify visually with a screenshot at the actual viewport, not just code/metrics.
- Keep the current visual identity; use existing theme/fonts and procedural assets unless the user supplies new art.
- Always use subagents and parallelize independent work.
- Be honest: if something is a fallback, tuned differently, or untested in a published place, state it clearly.
