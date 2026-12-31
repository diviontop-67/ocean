# TEMPEST TIDE — Voyage backend (server-authoritative)

> **Historical legacy backend document.** The remainder below records the
> original sailing-game voyage implementation and its place-creation history.
> It is not the current Tempest Tide V1.2 deployment contract. Do not deploy
> or publish V1.2 using the historical place IDs or instructions below.
>
> For V1.2, current routing is derived in src/voyage/VoyageConfig.luau by
> ResolveRouting from the explicitly selected private place and universe and the
> SubmarineV12 Workspace experience marker. The former Ocean place and universe
> are deliberately blocked. Within an allowed private identity, Menu/Lobby/Game
> use the same selected place, MaxCrew and DefaultCapacity are six, the launch
> countdown is five seconds, and lobby browser refresh is two seconds.
> Store names are scoped to the selected V1.2 place. Missing or invalid identity
> or experience marker does not select the former Ocean defaults.
> The verified 8aa25a9e651630c1492b22dc92bd9723620894ae source checkpoint reran
> the private routing fixture (55 checks); that is not live teleport, MemoryStore,
> Studio publication, or multiplayer confirmation.
>
> Current private setup: see [Native V1.2 import / private playtest handoff](overhaul/NATIVE_IMPORT_HANDOFF.md)
> and the [source quality gates](QUALITY_GATES.md). Current source is authoritative
> for all remaining remote contracts and timers. The legacy values below are retained
> as historical evidence only.

Owner: VoyageBackend. Files live under `src/voyage/` and follow
`docs/VOYAGE_UPGRADE_CONTRACT.md` exactly for remote names and payload shapes.
No menu UI files, scene files or storm files were modified.

## Files

| File | Role |
|---|---|
| `src/voyage/VoyageConfig.luau` | Place IDs, crew limits, timers, rate limits, state/visibility enums, MemoryStore names, remote names, payload limits. |
| `src/voyage/VoyageData.luau` | Shared types, remote creation (`ensureRemotes`), payload validators/sanitizers (allowlist-only public summaries and LobbyState), teleport-data contract, record builders, pcall + bounded-backoff MemoryStore helpers. Pure functions are Lune-testable. |
| `src/voyage/VoyageMenuServer.luau` | Menu-place server `Script`: reserved-server detection, rate limits, solo teleport, lobby browser cache, create/join with atomic reservation + rollback, graceful errors for lobby-only remotes. |
| `src/voyage/VoyageLobbyServer.luau` | Reserved lobby server `Script`: arrival validation, roster/host/order, heartbeat, countdown/cancel, visibility, launch session + crew teleport, `TeleportInitFailed` retry path. |
| `src/voyage/VoyageGameValidator.luau` | Reserved game server `Script`: Solo/Multiplayer arrival validation, session claim, player/Workspace attributes for gameplay handoff, graceful rejection back to menu. |

## Runtime placement (Studio / Rojo)

```
ReplicatedStorage/
  VoyageShared/                 -- ModuleScripts (siblings; VoyageData auto-requires VoyageConfig)
    VoyageConfig
    VoyageData
ServerScriptService/
  VoyageMenuServer              -- Script
  VoyageLobbyServer             -- Script
  VoyageGameValidator           -- Script
```

All three server scripts run in every place. Each script calls
`VoyageData.ensureRemotes()` to create/reuse
`ReplicatedStorage.VoyageRemotes` with exactly these `RemoteEvent`s:

* Client → server: `RequestSoloVoyage`, `RequestLobbyList`, `CreateLobby`, `JoinLobby`,
  `LeaveLobby`, `StartCountdown`, `CancelCountdown`, `SetLobbyVisibility`
* Server → client: `LobbyList`, `LobbyState`, `CountdownStarted`, `VoyageError`, `VoyagePreparing`

## Config values used (`VoyageConfig.luau`)

* `UniverseId = 10791409101`
* `MenuPlaceId = 98704929584390`
* `LobbyPlaceId = 98704929584390` (single-place reserved-server fallback)
* `GamePlaceId = 98704929584390` (single-place reserved-server fallback)
* `MinCrew = 1`, `MaxCrew = 4`, `DefaultCapacity = 4`
* `LaunchCountdownSeconds = 15`, `LobbyBrowserRefreshSeconds = 5`,
  `LobbyHeartbeatSeconds = 12`, `LobbyDirectoryTTLSeconds = 75`
* `VoyageSessionTTLSeconds = 180`, `SoloSessionTTLSeconds = 120`
* `MaxCreateRequestsPerMinute = 3`, `MaxJoinRequestsPerSecond = 1`,
  `GeneralRequestCooldownSeconds = 0.25`
* `AutoStartWhenFull = false`
* `States = { Open, Countdown, Launching, Closed }`
* `Visibilities = { Public, InviteOnly }`
* MemoryStore maps: `TempestTide_LobbyDirectory_v1`, `TempestTide_VoyageSessions_v1`
* Payload caps: lobby/session id 64 chars (`^[%w_%-]+$`), message 160 chars,
  display name 50 chars, invite code 6 chars.
* Bounds: `MemoryStoreMaxAttempts = 3` with 0.25 s exponential backoff (cap 4 s);
  `LaunchMaxAutoRetries = 2` with 1 s exponential backoff; launch watchdog 8 s.

## Historical place IDs and place-creation result (obsolete for V1.2)

Current universe `10791409101`, current place `98704929584390` (`Ocean in progress`).
Inspection via Studio MCP Open Cloud:

* `GET /cloud/v2/universes/10791409101/places/98704929584390` → 200 (place metadata).
* Listing endpoints (`GET /cloud/v2/universes/.../places`,
  `GET /legacy-develop/v1/universes/.../places`) returned 404/not available, so the
  universe could only be inspected for the known place.
* Dedicated place creation was attempted with the documented endpoint:
  `POST /universes/v1/user/universes/10791409101/places` with
  `{"templatePlaceId":98704929584390,"anyLatestVersion":true}` and scope
  `universe.place:write` → **403 Forbidden ("Resources not authorized.")**.
  The token lacks resource permission for place creation, so **no places were created**.

Therefore `LobbyPlaceId` and `GamePlaceId` both default to `98704929584390`
(single-place reserved-server fallback). Routing is still isolated by fresh
`HttpService:GenerateGUID(false)` values in `TeleportOptions.ReservedServerId`;
Menu, Lobby and Game reserved servers are distinguished by
`player:GetJoinData().TeleportData.mode`. Details are recorded in
`_asset_ids_voyage.json`.

### Historical manual production steps — do not execute for V1.2

1. In Creator Dashboard (or Studio) create two new places in universe `10791409101`
   (e.g. copy the current place): `Tempest Tide - Voyage Lobby` and
   `Tempest Tide - Voyage Game`. Give each a server size of at least `MaxCrew` (4).
2. Deploy `ServerScriptService/VoyageMenuServer`, `VoyageLobbyServer`,
   `VoyageGameValidator` and `ReplicatedStorage/VoyageShared/{VoyageConfig,VoyageData}`
   to all three places (same code everywhere). Do not place the server scripts in
   `ReplicatedStorage`.
3. Edit `VoyageConfig.LobbyPlaceId` and `VoyageConfig.GamePlaceId` in the shared
   `VoyageConfig` deployed to **all** places:
   * `MenuPlaceId = 98704929584390`
   * `LobbyPlaceId = <new lobby place id>`
   * `GamePlaceId = <new game place id>`
4. Publish/save all three places. No extra universe settings are required;
   reserved-server teleports work within the universe.
5. Keep the fallback IDs only when you want single-place routing. Recommended
   production layout is three distinct places (`MenuPlaceId`, `LobbyPlaceId`,
   `GamePlaceId`); the single-place fallback sets all three equal. Any place that
   serves more than one role (including the fallback or a shared Lobby/Game place)
   automatically resolves its runtime mode from the arrival `TeleportData`.

## Runtime modes

`VoyageData.defaultModeForPlace()` resolves a place to `"Menu"`, `"Lobby"` or
`"Game"` when that place has exactly one configured role, and returns `nil` when
the place has multiple roles (single-place fallback or a shared reserved place).
In the `nil` case each script resolves the mode from the first arrival's
`GetJoinData().TeleportData` (`parseTeleportData`: mode `Solo`,
`MultiplayerLobby` or `Multiplayer`, `version = 1`), then stays locked to that
mode.

* **Menu**: only `VoyageMenuServer` acts. `Workspace.VoyageRuntimeMode = "Menu"`.
  A player returning from a rejected lobby/game arrives with TeleportData
  `{ version = 1, error = "..." }` (no `mode`); the menu server sets
  `player.VoyageError` and fires `VoyageError` after 0.75 s.
* **Lobby** (reserved `MultiplayerLobby`): only `VoyageLobbyServer` acts after
  validation. On accept: `player:SetAttribute("VoyageMode", "Lobby")`,
  `VoyageLobbyId`, `Workspace.VoyageRuntimeMode = "Lobby"`.
* **Game** (reserved `Solo`/`Multiplayer`): only `VoyageGameValidator` acts after
  validation. On accept: `player:SetAttribute("VoyageMode", "Game")`,
  `VoyageSessionId`, `Workspace.VoyageRuntimeMode = "Game"`. Existing
  `StormOceanServer` / `StormLightningServer` gameplay continues untouched.

QA/PoolDebug attributes: `Workspace.VoyageRuntimeMode`, `VoyageLastError`,
`VoyageState`, `VoyageHostUserId`, `VoyageMemberCount`,
`VoyageCountdownRemaining`; player `VoyageMode`, `VoyageLobbyId`,
`VoyageSessionId`, `VoyageError`.

## Data model & flows

### Directory record (`TempestTide_LobbyDirectory_v1`, key = `lobbyId`, sortKey = `CreatedAt`)

`LobbyId, HostUserId, HostDisplayName, ReservedLobbyServerId, PlaceId, Capacity,
MemberCount, MemberUserIds, PendingUserIds, State, Visibility, InviteCode,
CreatedAt, LastHeartbeat, Expiry, LaunchAt?, SessionId?, Version`

* `MemberCount` is the active member count (`#MemberUserIds`).
* Capacity uses `#MemberUserIds + #PendingUserIds`; the host is written as
  pending (`MemberCount = 0`) in `CreateLobby` and e.g. completes pending → active
  atomically when they arrive in the lobby server.
* Public `LobbyList` items contain only `{ LobbyId, HostDisplayName, MemberCount,
  Capacity, State, Visibility, CreatedAt }`, filtered to `Visibility == "Public"`,
  state `Open`/`Countdown`, fresh heartbeat/TTL, sorted newest first.
  Reserved IDs, invite codes, member ID lists and internal fields are never sent.
* `LobbyState` is built from an explicit allowlist and only includes
  `InviteCode` when sent to accepted members (`includeInviteCode = true` in the
  lobby server).

### Menu server

* Per-player guard: `busy` in-flight teleport flag, sliding-window create quota
  (3/60 s), join interval (1 s), general cooldown (0.25 s). Guards clean up on
  `PlayerRemoving`; `TeleportInitFailed` clears busy/pending and rolls back.
* `CreateLobby` rejects an already-active hosted lobby by checking the local
  guard and scanning the directory for a fresh non-closed record with the same
  host. `lobbyId` and `lobbyServerId` are independent GUIDs.
* `RequestSoloVoyage` creates fresh GUIDs (`sessionId`, reserved game server id),
  optionally writes a TTL-bounded solo session record, then one
  `TeleportAsync(GamePlaceId, { player }, options)` with
  `ReservedServerId` + `TeleportData { mode = "Solo", sessionId, version = 1 }`.
* `CreateLobby` writes the directory record, then `TeleportAsync(LobbyPlaceId,
  { player }, options)` with mode `MultiplayerLobby`; teleport failure/init failure
  removes the record and sends `VoyageError`.
* `JoinLobby` accepts only a public `lobbyId`, atomically reserves a pending slot
  with `UpdateAsync(lobbyId, callback)` (checks exists, `State == Open`, fresh
  heartbeat, member+pending < capacity, not already reserved), then teleports with
  the record's `ReservedLobbyServerId`. Failure rolls back the pending entry.
  Duplicate joins are rejected.
* `RequestLobbyList` caches per server for `LobbyBrowserRefreshSeconds` (5 s),
  retries `GetRangeAsync(Descending, 50)` up to 3 times with backoff. On
  MemoryStore failure it sends the cached list (or `{}`), **and** a `VoyageError`
  ("last known crews" / "temporarily unavailable") — never silent.
* `LeaveLobby`, `StartCountdown`, `CancelCountdown`, `SetLobbyVisibility` received
  in Menu mode are rejected with graceful `VoyageError`s (lobby server is
  authoritative). Lobby-mode/game-mode servers ignore menu remotes.

### Lobby server

* Arrival requires `TeleportData.mode == "MultiplayerLobby"`, version 1, valid
  `lobbyId`, `SourcePlaceId == MenuPlaceId` (same-place fallback allowed),
  fresh directory record, and UserId in `PendingUserIds` or `MemberUserIds`.
  Pending → active conversion is atomic and enforces capacity; invalid arrivals
  get player attribute `VoyageError`, `VoyageError` remote, and a server
  `TeleportAsync` back to `MenuPlaceId` with `{ version = 1, error = "..." }`
  (one delayed retry if the return teleport call throws).
* Local roster is derived from accepted `Players` present, ordered by oldest
  accepted join. Host is `HostUserId`; host transfer to the oldest remaining
  member happens on leave (Open, Countdown, or failed launch). Empty lobby closes
  and removes the directory record. Capacity is 1..4; excess arrivals are rejected.
* Heartbeat updates the directory record every 12 s (TTL 75 s) preserving pending
  reservations while `Open`; removal on close. All MemoryStore calls are
  pcall-wrapped with bounded retries/backoff; failures set `VoyageLastError`.
* `StartCountdown` (host only, `Open`, crew 1..4): atomically sets
  `State = Countdown`, `LaunchAt = Workspace:GetServerTimeNow() + 15`, clears
  pending reservations; broadcasts one `LobbyState` and one `CountdownStarted`
  per member. No per-second remote events — the countdown worker only updates the
  `VoyageCountdownRemaining` QA attribute until `LaunchAt` (generation-checked).
* `CancelCountdown` (host only, before launch; also allowed from failed-launch
  retry state): atomically reverts to `Open`, clears `LaunchAt`/session fields,
  generation bump stops the old worker; on MemoryStore failure the countdown is
  restored and an error is sent.
* `SetLobbyVisibility` (host only, `Open` only): validates the explicit
  `Public`/`InviteOnly` allowlist, atomically updates the record, republishes
  `LobbyState`.
* Launch (`beginLaunch`): generates `sessionId` and `gameServerId` once, writes
  `TempestTide_VoyageSessions_v1` (TTL 180 s) with `ExpectedUserIds`, `LobbyId`,
  `PlaceId = GamePlaceId`, `State = "Launching"`, updates directory to
  `Launching`, sends `VoyagePreparing`, then a single
  `TeleportService:TeleportAsync(GamePlaceId, crew, options)` with
  `ReservedServerId = gameServerId` and
  `TeleportData { mode = "Multiplayer", lobbyId, sessionId, version = 1 }`.
  `TeleportInitFailed` and pcall/8 s watchdog failures set a retry state
  (`VoyageError` "Voyage could not begin — retry"); up to 2 automatic retries with
  1 s/2 s backoff, then the host can fire `StartCountdown` again; retries reuse
  the same `sessionId`/`gameServerId` (no duplicate sessions). On success the
  directory record is removed when the crew leaves. `VoyageState` stays
  `Launching` while waiting to retry (hidden from browser, joins locked).

### Game validator

* **Solo**: requires mode `Solo`, valid `sessionId` string, version 1,
  `SourcePlaceId == MenuPlaceId` (same-place fallback allowed), and at most one
  solo session/user per server (a second arrival is rejected). Optional
  `TempestTide_VoyageSessions_v1` record: if present, validates `Mode == Solo`,
  not `Closed`, not expired, UserId in `ExpectedUserIds`, atomically marks
  `ArrivedUserIds` / `State = Active`.
* **Multiplayer**: requires mode `Multiplayer`, valid `lobbyId` + `sessionId`,
  version 1, `SourcePlaceId == LobbyPlaceId` (same-place fallback allowed), and a
  fresh `TempestTide_VoyageSessions_v1` record that is not closed/expired, matches
  `LobbyId`/`PlaceId`, and contains the UserId in `ExpectedUserIds`. Atomically
  appends `ArrivedUserIds`, sets `State = Active`, refreshes heartbeat/expiry.
* On success sets `VoyageMode`, `VoyageSessionId`, `Workspace.VoyageRuntimeMode`.
* On failure sets attributes/error remote and teleports back to `MenuPlaceId`
  with error TeleportData when possible (delayed retry once if the call throws).

## Security / anti-abuse summary

* All client input is validated server-side: capacity integer 1..4, visibility
  explicit allowlist, lobbyId UUID-ish length-capped string, message truncation,
  display-name sanitization. Unknown/malformed payloads are rejected or ignored.
* Clients never receive `ReservedLobbyServerId` / `ReservedGameServerId` /
  `InviteCode` (except `InviteCode` inside member-only `LobbyState`) /
  `PendingUserIds` / `MemberUserIds`.
* Clients cannot supply reserved server IDs; the only join credential is the
  public `lobbyId`, which is still checked against MemoryStore membership and
  capacity atomically by the lobby server.
* Every MemoryStore and TeleportService call is pcall-wrapped; rollbacks exist for
  solo/create/join teleport failures and lobby launch failures.
* Uses modern `TeleportOptions.ReservedServerId` + `TeleportAsync`; no deprecated
  `ReserveServer` / `ReservedServerAccessCode`.
* Rate limits are per player per server, with in-flight guards preventing
  duplicate lobby/solo/join requests.

## Known limitations / notes

* Dedicated place creation was not permitted by the current Open Cloud token
  (403); single-place reserved-server fallback is active and fully routed by GUID.
* The contract has no join-by-invite-code remote; `InviteOnly` lobbies are hidden
  from `LobbyList`, and joining requires the `LobbyId` (which members receive via
  `LobbyState.LobbyId`). `InviteCode` is visible to members only.
* A pending reservation whose teleport fails silently (no `TeleportInitFailed`)
  can occupy a capacity slot until the 75 s directory TTL/rollback.
* Multiplayer session records expire after 180 s; a player arriving in the game
  server after expiry is rejected back to the menu.
* If MemoryStore is unavailable, solo launches still proceed (pending solo record
  is optional); lobby browser returns cached/empty + error; create/join fail with
  `VoyageError`.
* Studio reserved-server teleports require real-client / published-place testing
  (Studio playtest teleport behavior is restricted); no Studio play was run here.

## Verification performed

* `luau-lsp analyze --platform=roblox --definitions=skills/roblox-suite/types/globalTypes.None.d.luau`
  on all five files → **0 diagnostics**.
* `lune` `luau.compile` on all five files → all `COMPILE_OK`.
* Lune pure-helper test pass (temp script removed) covering: all config values,
  capacity/visibility/id validation, message truncation, display names, invite
  codes, TeleportData parse/build, freshness, public summary filtering and exact
  7-field allowlist (no reserved IDs/invite code), lobby list filter/sort,
  LobbyState allowlist + member-only InviteCode, record builders, and
  `defaultModeForPlace` fallback/dedicated modes → **ALL_PASS**.
* No `Studio play`/sync scripts were run; Main handles deployment and runtime QA.
