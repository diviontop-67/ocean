# TEMPEST TIDE — Multiplayer Release Matrix (Part XIV 14.1)

> Historical original Ocean reference (pre-cleanup). Later V1.2-only setup is [README](../README.md); any listed legacy asset paths and deployment commands belong to the preserved previous commit, not the active game. Title media provenance remains relevant only where used.


Date: 2026-12-25. One shared server world, local smoothed presentation. Fill evidence links only from actual runs; never fabricate row results.

## Environment contract
- Menu/Lobby/Game places: current single-place reserved-server fallback (`VoyageConfig.MenuPlaceId = LobbyPlaceId = GamePlaceId = 98704929584390`) remains for development; dedicated places are configurable and must not be hardcoded into unrelated modules.
- Test modes: Studio Test (>=2 clients) and Team Test (4 clients) with actual `TeleportAsync()` flows where available; Studio test-mode IDs differ from production — do not assert test-only ID equality.
- Persistence staging: use a separate test experience/store prefix (`docs/PERSISTENCE_STAGING.md`).
- Server QA record: `VoyageHealthSnapshot` publishes allowlisted fields under `Workspace.PoolDebug.VoyageHealth*` every 2 s (`SessionId`, expected/arrived/connected crew IDs, phase, helm user, ship authority, ocean/weather revisions, active encounter/event IDs, settlement status). Server-only; no remote setter.

## Matrix (status must be updated from real evidence)
| # | Scenario | Min clients | Expected | Evidence |
|---|---|---|---|---|
| 1 | Solo title → Solo voyage → tunnel → ActiveVoyage | 1 | Same session everywhere; ship/weather/ocean canonical; helm input accepted | PENDING |
| 2 | Studio Test 2 clients: helm + crew | 2 | Both see one ship trajectory, same headings, same waves; helm release neutralises | PENDING |
| 3 | Team Test 4 clients: full crew stations | 4 | One Game server, same VoyageSessionId, all teleport, station leases/crew tasks work | PENDING |
| 4 | Public crew join / invite-only crew / full crew reject | 2-4 | Lobby roster authoritative; full/invalid invite recoverable | PENDING |
| 5 | Host departure | 2+ | Host transfers or returns cleanly; no unusable lobby | PENDING |
| 6 | One player departure mid-voyage | 2+ | Voyage continues for survivors; profile saved; seat/lease released | PENDING |
| 7 | Helm player disconnect mid-turn | 2+ | Server bumps epoch; controls neutral; yaw decays; no latched rudder/throttle | PENDING |
| 8 | Helm transfer while moving | 2+ | New operator starts neutral; no yaw impulse; old epoch rejected | PENDING |
| 9 | Mid-voyage reconnect / late join | 2+ | Snapshot applied from current session/seed/epoch/revisions; no weather reset; expired events skipped | PENDING |
| 10 | Teleport failure / expired invite / stale directory | 2+ | User-facing recoverable return-to-menu; no half-loaded voyage | PENDING |
| 11 | Server shutdown with dirty profile | 2+ | BindToClose flush; no profile loss; settlement/purchase receipt idempotent | PENDING |
| 12 | Same-session late arrival | 2+ | If unsupported, clean reject + return path (no half-loaded state) | PENDING |
| 13 | Network imperfection (latency/jitter/loss) | 2+ | No split-world divergence; HelmInputState lease expires; resync snapshot on revision gap | PENDING |
| 14 | Ship handling shared-world check | 2+ | Both clients observe same heading/turn trajectory; no client physics ownership | PENDING |

## Required server assertions per run
- Exactly one authoritative ship assembly, one weather director, one major-monster state machine, one settlement transaction per session.
- All connected Game clients share `TT_VoyageSessionId`, `OceanWaveSeed/Epoch/PresetRevision`, `StormWeatherStateVersion`.
- No network-ownership handoff of `ShipRoot` mid-voyage (`allowHelmOwnership = false`).
- VoyageHealthSnapshot expected/arrived/connected crew sets match the actual run; no client remote can set health fields.

## Current status
Local protocol/mirror/lease/provider tests pass (`test_world_net_protocol`, `test_world_state_mirror`, `test_world_event_snapshot`, `test_helm_netcode`, `test_voyage_health_snapshot`, `test_ship_physics_coordinator`). Live Studio Test / Team Test / published staging rows are NOT YET EXECUTED. Do not mark any row PASS without logs/captures.
