# TEMPEST TIDE — Profile Persistence Staging & Release Gate

Date: 2026-12-25. Owner: `src/gameplay_server/PlayerDataService.luau` (all writes via `ProfileAdapter`; no gameplay service calls DataStoreService directly).

## Environment isolation
- Production store: `TempestTide_Player_v1`.
- Staging store prefix: `TempestTide_PlayerData_Staging_v1` (must be a **separate test experience/universe**; never point Studio DataStore access at live player data).
- `PlayerDataService.new({ storeName = ... })` is the only place a store name is chosen. Production and staging must never share keys.
- Studio Local Play defaults to the in-memory Studio mock (`StudioMock = RunService:IsStudio() and not useStudioDataStore`) to avoid accidental live writes. `useStudioDataStore = true` requires an explicit staging place.

## Atomic persistence rules
- Every permanent profile mutation goes through `PlayerDataService:Mutate` (serialized per player). Marks, XP/Rank, unlocks, processed settlement IDs and purchase idempotency records change atomically in one profile write.
- Settlement/purchase handlers must carry a durable receipt/idempotency key stored in the profile (`ProcessedSettlements`/`ProcessedSettlementOrder` / purchase records) and check it before applying; retries never double-debit or double-award.
- Profile lease/version protocol is preserved (`SessionLock` with token/jobId/expiresAt). On lease conflict the server fails closed and never overwrites another server's newer data.
- Saves use bounded exponential backoff with jitter and ordered per-key retries; autosave is staggered. No tight loops.
- Save failure must surface to the player as unsaved (never present unsaved Marks/unlocks as permanent).
- `BindToClose`/`PlayerRemoving` flush dirty profiles; `ProfileSchema.Reconcile` adds defaults and sanitizes older/malformed shapes idempotently.

## Schema migration contract (current `SchemaVersion = 3`)
- Version-2 shapes (Marks, CaptainXP/RankXP, Refits, PurchasedRefits, Atlas/Bestiary, SpecimensCollected, TrapSpecimen, LifetimeStats, ProcessedSettlements) migrate without loss.
- Version-3 adds `UnlockedCosmetics`, `EquippedCosmetics`, `ProgressionUnlocks`, `VoyageLogbook`, `Atlas.SurveyCompletions`.
- Reconcile is idempotent: `Reconcile(Reconcile(x)) == Reconcile(x)` by value for canonical profiles.
- Bounded histories: `ProcessedSettlements` max 50 newest; logbook bounded by `VoyageLogbook.Reconcile`; invalid IDs/NaN/negative counts are dropped/clamped.

## Verification matrix (must be run against staging place/experience)
| Case | Expected | Evidence |
|---|---|---|
| Initial load (new player) | Default profile v3, persisted envelope, token lease | staging log / `ProfileLoaded=true` |
| Returning-player load | Progress preserved, migration idempotent | fixture + staging log |
| Mutate purchase/settlement | Atomic write, receipt prevents duplicate on retry | `test_persistence_staging` + staging log |
| Autosave dirty profile | Saved within cadence; revision advances | staging log |
| Disconnect during dirty profile | PlayerRemoving flush saves; no loss | staging log |
| Server shutdown | BindToClose flush completes | staging log |
| Lease expiry / second server | Takeover only after expiry; no split write | 2-server staging run |
| Lease renewal failure | Existing writes fail closed; player notified | staging log |
| Transient DataStore error | Bounded backoff retry succeeds; no tight loop | staging log |
| DataStore outage | Unavailable state, purchases fail closed, no false success | staging log |

## Automated local coverage
- `tests/test_persistence_staging.luau` — version-2/partial/malformed fixtures, Reconcile idempotency, preservation of Marks/XP/refits/Atlas/Bestiary/specimens/cosmetics/lifetime stats, bounded settlement history, sanitization of NaN/negative/invalid values.
- `tests/test_cosmetics.luau`, `tests/test_asset_readiness.py`, `tests/test_voyage_health_snapshot.luau` — catalogue/unlock/QA snapshot gates.

## Live staging status
NOT YET RUN: published staging DataStore flows require a separate staging experience and run access. Local mock/schema tests run in `tools/validate.sh`; live staging evidence must be appended here after execution. Do not claim live DataStore QA until then.
