# TEMPEST TIDE — Gameplay Systems (2026-12-24)

Launch-scope greybox/proxy gameplay layer built on the existing ship, ocean, fishing, audio, and Solo/Multiplayer voyage handoff. Everything is server-authoritative; the client renders UI and sends intent only.

## Module map

- `src/gameplay_shared/` — pure data/rules (usable from Lune tests): `GameConfig`, `GameplayRemoteNames`, `Courier`-free catalogs (`FishCatalog`, `ItemCatalog`, `POICatalog`, `MonsterCatalog`, `RefitCatalog`, `CrewSignalCatalog`, `TutorialCatalog`), math/rules (`HungerRules`, `ProgressionConfig`, `ProfileSchema`, `VoyageRules`, `RefitRules`, `SalvageLootTables`, `CargoRules`, `SettlementRules`, `NavigationMath`, `OceanConfig`).
- `src/gameplay_server/` — services, composed in `GameplayBootstrap.server.luau`:
  - session/profile: `VoyageContextService`, `PlayerDataService` (UpdateAsync lease + reconcile + autosave; StudioMock in Studio), `ProfileAdapter`.
  - survival/economy: `HungerService`, `InventoryService` (fed by existing FishingService catch BindableEvent), `CookingService`, `CargoService`, `ProgressionService` (Marks/CaptainXP/Rank/Atlas/Bestiary).
  - world/exploration: `POIService`, `SalvageNodeService`, `SeaEventDirector`, `MonsterEncounterService`, `GreyboxWorld` (Starting Tunnel refit point + walkable `TunnelDock` + return zone, Broken Fleet wrecks/salvage nodes, Lantern House).
  - ship/interactions: `ShipStationService` (13 tagged stations on ship), `ShipDamageService`, `AnchorService`, `RefitService`, `ShipStationService` handlers/reuse existing ship controllers.
  - comms/UX/telemetry: `CrewSignalService`, `TutorialService`, `VoyageSettlementService`, `GameplayAnalytics`, `SessionCleanup`, `RateLimiter`, `ServiceUtil`.
- `src/gameplay_client/` — `GameplayClient.client` boot; `GameplayOverlay` (top-right status, center toast, pre-departure readiness, station prompt, salvage progress, cooking/refit/debrief modals, monster HUD); `NavigationHUD` (nautical chart/waypoint/compass); `CrewSignalClient` (ping wheel/marker/toast); `ContextualGuide` (10 s tutorial cues); `GameplayHudCoordinator` (shared HUD visibility/compact state); `ShipInputSetup` (Input Action System + touch bindings feeding existing `HelmInput`).
- `src/ship/ShipCameraController.luau` — orbit/look/zoom/pitch clamps + raycast collision, preserving intro camera; touch-region filter from `ShipHud:isCameraTouchAllowed`.

## RemoteEvents (`ReplicatedStorage.TempestTide.Remotes`, names in `GameplayRemoteNames`)

Crew: `CrewSignalRequest` → `CrewSignalBroadcast` (strict allowlist, 5 per 10 s, session-scoped).
Tutorial: `TutorialCue`, `TutorialDismiss`.
Refit: `RequestRefitPurchase`, `RefitPurchaseResult`, `RequestRefitInfo`, `RefitState`.
Salvage: `RequestSalvageSearch`, `SalvageSearchState`, `SalvageSearchResult`.
Debrief/dock/next: `VoyageDebrief`, `RequestContinueVoyage`.
Stations/ship: `RequestStationAction`, `StationState`, `StationResult`, `ShipCondition`, `AnchorRequest`, `AnchorState`, `HarpoonRequest`, `HarpoonResult`.
Food: `HungerUpdate`, `InventoryUpdate`, `CookingState`, `RequestCookFish`, `RequestEatFish`, `EatResult`.
State/events: `RequestGameplayState`, `CargoUpdate`, `ProfileUpdate`, `VoyagePhaseChanged`, `SeaEventNotice`, `MonsterNotice`, `StationPrompt` (name reserved).
Fishing remotes remain owned by existing `FishingService`.

## Voyage state machine

`AwaitingValidatedPlayers → TunnelPreparation → Departing → ActiveVoyage ⇄ MonsterEncounter → ReturningToTunnel → Debrief → Closed → (next session) Awaiting…`; ship loss takes `RescuedAfterShipLoss → Debrief`.

- `ActiveVoyage` starts only when validated `VoyageMode == "Game"` and `ShipIntroState == "NormalSailing"`.
- Per-voyage resets run only when entering `ActiveVoyage` from a non-`MonsterEncounter` phase (prevents monster/voyage reset loops).
- Settlement (`VoyageSettlementService`) freezes rewards, applies `SettlementRules.Apply` in the same profile mutation as Marks/XP, and is idempotent per `VoyageSessionId`. Cargo banks on `Returned`, is lost on `Lost`; permanent rank/refits/Atlas remain.
- Post-voyage two-stage flow (`RequestContinueVoyage`):
  1. From `Debrief`: transition to `Closed`, repair ship condition to full (tunnel dock), keep old session alive for refitting.
  2. From `Closed`: generate new session GUID, reset per-voyage resources, move ship to open water `(-420, 4.5, 220)`, heal/place crew, enter new `ActiveVoyage`.
- Tunnel dock at Starting Tunnel (`TT_Greybox.TunnelDock`) uses collision group `ShipRail` (Crew-only); ship hull/deck pass through, so transit/return never block.
- `ShipCrewManager` recovery exempts characters within 30 studs of the refit marker while phase is `ReturningToTunnel/Debrief/Closed/TunnelPreparation/Departing`, allowing crew to step onto the dock and use the refit counter.

## Studio QA hook

Server-only BindableEvent `ServerScriptService.TT_GameplayQAHook` (`Fire(action, payload)`); never exposed to clients. Last result exposed on `Workspace.PoolDebug` as `QA_LastHookAction`, `QA_LastHookError`, plus `QA_*` counters.

Actions: `GetDebugState`, `ForcePOI`, `ForceEvent` (`FloatingCargo|FishShoal|DistressLight`), `ForceMonsterClue`, `ForceMonsterReveal`, `ForceMonsterResolve` (`Defeated|DrivenOff|Escaped`), `ForceReturnSettlement`, `ForceShipLoss`, `GrantRawFish`, `AddMarks`, `ForceHunger`, `TeleportShipToReturnZone`, `TeleportPlayerToRefit`, `TeleportPlayerToWreck`, `TeleportShipToOpenOcean`, `SetAnchor`, `DamageShip`.

## Verification summary

- Lune: all 16 `tests/test_*.luau` pass (`test_gameplay_rules` 219/219, `test_ship_physics` 141/141, fishing core 1730 assertions, wave system all pass). Added coverage for navigation marker visibility, fish-shoal species weights, monster species/attack-style/leak-zone data, compact ship bounds, and `SessionCleanup`.
- Studio Local Play single player (place v235, final pass):
  - Solo handoff (`VoyageMode=Game`, `VoyageRuntimeMode=Game`) → tunnel transit → `ActiveVoyage/NormalSailing`; ship stays inside configured compact bounds, and boundary recovery turns the ship back inward instead of teleport-looping.
  - Helm/IAS: real `X` press leaves the helm (`ShipHelmActive=false`, `ShipHudHelmActive=false`, hint switches to walk-the-deck); wheel zoom changes orbit distance `74→81`; `InputActionSystemActive=true`; contextual fishing hint/touch controls hide at helm (`FishingIdleHint=false`).
  - Crew ping: real UI open + click sent `QA_CrewSignalsSent=1` (requires validated `VoyageRuntimeMode=Game` and sea phase) and showed the event marker.
  - Guaranteed monster: reaching the return zone before any spawn forced a guaranteed `AbyssalSerpent` encounter (`MonsterEncounter/Approaching`); resolve then return settlement produced Returned debrief; ship-loss path also settled Lost/Debrief.
  - Debrief + moored dock: Debrief marks ship `TT_Moored=true` (verified drift `vel≈0.3` over 6 s); Continue → Closed resets hull 100 / bilge 0, anchor Deployed; walk-off to refit counter shows `Ship Refit Counter` prompt (`OPEN REFITS`, `NEXT VOYAGE`); refit panel opens by real click; server refit purchase debits Marks and sets profile/ship attributes atomically; Next Voyage starts a new GUID session in open water with refits preserved and moored cleared.
  - Tutorial cue overlap fixed: tutorial cue relocates to the left of centered modals (verified beside chart and beside Returned debrief); debrief includes next-refit availability line; leak location toast added.
  - Visual telemetry: `StormSkyboxOnly=true`, `StormCloudCards=0`, `StormHeroClouds=0`; forced lightning swapped `SkyboxBk` base→flash→base; `ShipWakeSingleOwner=true`, `StormBoatVfx` not started, `ShipWakeVfx` has 14 pooled children; see `docs/VISUAL_OVERHAUL_REPORT.md` for screenshots/perf.
  - Profile save/release race hardened (serialized saves, revision-aware retry before release, lease renewal) and stale per-session cleanup guarded against racing a newly started voyage.
- Unverified: published 2/4-player reserved-server/lobby + live DataStore; physical mobile/phone-portrait device; low-graphics tier profiling; full albedo/normal/roughness-only material A/B. Greybox markers/proxies stand in for final models by design.
