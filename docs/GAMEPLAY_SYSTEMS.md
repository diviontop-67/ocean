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

- Lune: all 16 `tests/test_*.luau` pass; `test_gameplay_rules.luau` covers rules/settlements/phase transitions.
- Studio Local Play single player (place v228): solo handoff → ActiveVoyage; chart/crew ping; cooking/eating; salvage + cargo; refit purchase and next-voyage reset; Returned and Lost debrief; monster reveal/resolve + HUD; ambient event spawn/recover; tunnel dock walk-up and next-voyage loop. Details/evidence in `HANDOFF.md` §0.A.
- Unverified: published 2/4-player reserved-server/lobby + live DataStore; physical mobile devices; final art/audio polish. Greybox markers/proxies stand in for final models by design.
