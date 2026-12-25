# TEMPEST TIDE — Canonical World Network & State Contract (Part XII)

Date: 2026-12-25. One server-owned shared world, locally reconstructed presentation.

## Canonical time & identity
- Shared wave/weather/event timeline uses raw `Workspace:GetServerTimeNow()`. Local monotonic `os.clock()` is only for server input leases/throttles/profiling.
- Wave phase is never incremented from rendered `dt`.
- Server publishes identity attributes:
  - `TT_VoyageSessionId`, `TT_VoyagePhase`, `TT_VoyagePhaseRevision`, `TT_VoyageStartedAt`, `TT_VoyageSeed` — VoyageContextService.
  - `OceanWaveSeed`, `OceanWaveEpoch`, `OceanConfigVersion`, `OceanPresetRevision`, `StormOceanPresetName` — OceanStateProvider.
  - `StormWeatherStage`, `StormWeatherTargetStage`, `StormWeatherSeaState`, `StormWeatherStateStart`, `StormWeatherStateDuration`, `StormWeatherStateVersion`, `StormWeatherLightningMultiplier`, `StormWindGustPhase`, `StormFrontRevision` — StormWeatherDirector.
- Server singleton: `ServerScriptService.OceanStateProvider` supplies the single canonical `StormWaveSet` to StormOceanServer and ShipSystemServer. Clients reconstruct locally from snapshot values only.

## Remotes (ReplicatedStorage.TempestTide.Remotes)
| Remote | Class | Direction | Contract |
|---|---|---|---|
| `HelmInputState` | `UnreliableRemoteEvent` | client→server | `{InputEpoch, Sequence, Throttle, Rudder, SailTrim, Brake, Mode}`; latest state at 18 Hz, server epoch/sequence/rate/lease validated. |
| `HelmInputRelease` | `RemoteEvent` | client→server | reliable `epoch`; validated against current helm/epoch, re-issues epoch and neutralises controls. |
| `WorldStateSnapshotRequest` | `RemoteEvent` | client→server | bounded integer nonce; 0.5 s per-player rate limit. |
| `WorldStateSnapshot` | `RemoteEvent` | server→client | complete validated snapshot for one player. |
| `WorldStateChanged` | `RemoteEvent` | server→clients | monotonic durable StateRevision `{Kind, Payload}`; never per-frame. |
| `WorldEventScheduled` | `RemoteEvent` | server→clients | validated scheduled event descriptor `{EventId, SessionId, Type, Seed, StartTime, Position?, Direction?, Intensity?, Duration?, Revision?}`. |
| `StormWeatherSetStageRequest` | `RemoteEvent` | client→server | **Studio-only debug** (`RunService:IsStudio()`); no production handler is connected. |
| `StormOceanPreset` | `RemoteEvent` | client→server | **Studio-only debug** (`OceanPresetDebugAllowed`); production clients cannot mutate preset. |

## Snapshot packet (`WorldStateSnapshot`)
`{ Protocol=1, SessionId, SnapshotSequence, StateRevision, ServerTime, Voyage={Phase, PhaseRevision, StartedAt, Seed}, Ocean={ConfigVersion, Seed, Epoch, Preset, PresetRevision, SeaState, SeaStateRevision, WindRevision}, Weather={Stage, Revision, StartTime, Duration, TargetStage, GlobalWind, GustPhase}, WorldEvents={descriptor...} }`
- Validated by `ReplicatedStorage.OceanShared.WorldNetProtocol`. Unknown protocol/session, missing identity, non-finite numbers, invalid events are rejected.
- `WorldStateMirror` (`ReplicatedStorage.OceanShared.WorldStateMirror`) is the single client mirror: connects receivers before requesting, fails closed until session known, accepts newer snapshots, applies only consecutive revisions, requests fresh snapshot on revision gap, ignores stale/duplicate data, skips expired one-shots on late join.
- `ServerScriptService.GameplayServer.WorldEventSnapshotProvider` aggregates persistent events from registered server sources (monster encounter, ambient sea events). Any source failure fails closed (authority withholds snapshot / NetStateReady).

## Helm input authority
- Server owns `ShipInputLease` (`ReplicatedStorage.ShipShared.ShipInputLease`): epoch bumps on helm change/release/lease expiry; wrapping uint32 sequence; 25/s receiver limit; 0.35 s lease; explicit release re-issues epoch.
- Server validates helm occupant, seat, `VoyageMode == "Game"` and session match at receive time; client timestamps/positions never trusted.
- `ShipPhysicsCoordinator` (`ReplicatedStorage.ShipShared.ShipPhysicsCoordinator`) owns the one `PreSimulation` connection and passes one `{FrameId, Now, Dt, ProfileStartClock}` context per step to buoyancy and sailing; controllers run in `externalStep` mode.
- Network ownership remains server-owned (`allowHelmOwnership = false`).

## Deployment map (`tools/sync_storm_ocean.sh`)
- `src/shared/WorldNetProtocol.luau` → `ReplicatedStorage.OceanShared.WorldNetProtocol` (ModuleScript)
- `src/client/WorldStateMirror.luau` → `ReplicatedStorage.OceanShared.WorldStateMirror` (ModuleScript)
- `src/server/OceanStateProvider.luau` → `ServerScriptService.OceanStateProvider` (ModuleScript)
- `src/server/WorldNetworkAuthority.server.luau` → `ServerScriptService.WorldNetworkAuthority` (Script)
- `src/gameplay_server/*` → `ServerScriptService.GameplayServer.*` (auto glob; `.server.luau` Script, others ModuleScript)
- `src/ship/*` → `ReplicatedStorage.ShipShared.*` (auto glob)
- `src/gameplay_shared/*`, `src/gameplay_client/*`, `src/client/*`, `src/shared/*`, `src/water/*`, `src/storm/*` → existing explicit/glob mappings in sync script.
