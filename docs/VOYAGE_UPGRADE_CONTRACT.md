# TEMPEST TIDE — Voyage upgrade contract (main + subagents)

Date: 2026-12-22. Preserve the existing parchment board, dark wood frame, gold ornaments,
"TEMPEST TIDE" wordmark, serif button typography and night harbor scene. Do not redesign.

## Remote contract (ReplicatedStorage.VoyageRemotes folder of RemoteEvents)

Client → server:
- `RequestSoloVoyage` — player, no args
- `RequestLobbyList` — player, no args
- `CreateLobby` — player, capacity (integer 1..4), visibility ("Public" | "InviteOnly")
- `JoinLobby` — player, lobbyId (string only; NEVER a reserved server id)
- `LeaveLobby` — player, no args
- `StartCountdown` — player, no args (host only)
- `CancelCountdown` — player, no args (host only)
- `SetLobbyVisibility` — player, visibility ("Public" | "InviteOnly")
- `RequestInviteList` — player, no args. Host of an active InviteOnly lobby only; other callers
  receive an empty list.
- `InvitePlayer` — player, targetUserId (number; must be a Player in the same server). Host only.
- `RespondInvite` — player, inviteId (string), accept (boolean). Target of the pending invite only.
- `KickPlayer` — player, targetUserId (number). Host only; not self. Works in local menu lobbies
  and (best-effort) reserved lobby servers.

Server → client:
- `LobbyList` — player, { { LobbyId, HostDisplayName, MemberCount, Capacity, State, Visibility, CreatedAt } }
  (sanitized; never include ReservedLobbyServerId / ReservedGameServerId). Menu UI polls roughly every
  `VoyageConfig.LobbyBrowserRefreshSeconds` (2 s) — there is no Refresh button.
- `LobbyState` — player, { LobbyId, HostUserId, HostDisplayName, Capacity, MemberCount,
  Members = { { UserId, DisplayName, IsHost } }, State, Visibility, InviteCode,
  LaunchAt (number? server clock), SessionId (string?), Message (string?) }
- `CountdownStarted` — player, launchAt (number; Workspace:GetServerTimeNow() clock)
- `VoyageError` — player, message (string)
- `VoyagePreparing` — player, message (string)
- `InvitePlayerList` — player, { { UserId, DisplayName } }. Answer to `RequestInviteList`, sent to the
  requester only: Players in this server who are not in any lobby (local or reserved/teleporting),
  not already pending-invited by any crew, and not the requester. Empty list when the requester is
  not the host of a local lobby.
- `LobbyInvite` — player (invite target), { InviteId, FromUserId, FromDisplayName, LobbyId,
  Capacity, MemberCount, TimeoutSeconds (6), ExpiresAt (server clock = now + 6) }. Target UI
  auto-hides after `TimeoutSeconds`.
- `InviteResult` — player (the inviter), { InviteId, TargetUserId, TargetDisplayName, Accepted,
  Reason = "joined" | "declined" | "expired" | "full" | "unavailable" }. Pending invites expire on
  the server after `VoyageConfig.InviteTimeoutSeconds` (6 s) and send `Accepted = false, Reason = "expired"`.
- `LobbyExited` — player, { Reason = "left" | "kicked" | "closed", Message (string) }. Tells a player
  they are no longer in the crew (voluntary leave, kick, lobby closed). Clients clear lobby state and
  countdown and return to Crew Lobbies with `Message`.

Clients compute remaining seconds with `math.max(0, math.ceil(launchAt - workspace:GetServerTimeNow()))`.
Server never sends per-second ticks.

## In-place InviteOnly crews (local lobby)

`CreateLobby(capacity, "InviteOnly")` in the Menu runtime does NOT write the lobby directory and does
NOT teleport. The Menu server creates an in-menu local lobby hosted by that server; the host is
automatically a member and immediately receives `LobbyState` (no `VoyagePreparing`), so Menu UI moves
from Create A Crew to Your Crew in place. Multiple invite-only crews may coexist in the same Menu
server (keyed by `LobbyId`); a player can only be in one crew at a time, so `CreateLobby` creates a
new crew whenever the requester is not already in one. All member/invite/kick/leave/countdown
actions resolve the acting player's current local crew from the server-side player→lobby map.

- `InvitePlayer(targetUserId)` — host only, Open state only. Creates a 6-second pending invite (one
  pending invite per target across all crews) and sends `LobbyInvite` to the target. Targets already
  in any local crew, busy/teleporting to a reserved lobby, or pending-invited are rejected.
- `RespondInvite(inviteId, accept)` — target only, must match their pending invite. Expired invites are
  rejected and notify the inviter (`Reason = "expired"`). Decline sends `Reason = "declined"`. Accept
  re-validates lobby state/occupancy/capacity and adds the target as a member, then publishes
  `LobbyState` to all members (including the target) and sends `InviteResult(Accepted=true, Reason="joined")`
  to the inviter. Full/unavailable sends `Accepted=false` with `Reason="full"|"unavailable"`.
- `KickPlayer(targetUserId)` — host only, not self. Removes the target from the host's crew, sends them
  `LobbyExited(Reason="kicked", Message="The captain removed you from the crew.")`, publishes
  `LobbyState` to the remaining members. Reserved lobby servers implement the same plus a return
  teleport to the Menu place with the error message.
- `LeaveLobby` — member leaves: removed, gets `LobbyExited(Reason="left", Message="You left the crew.")`.
  If the host leaves, the next member (join order) is promoted to host and receives `LobbyState`; the
  departing host's pending invites are cancelled. If no members remain, only that crew is closed. A
  crew's launch failure or cancellation only affects that crew.
- `StartCountdown` — host only, launches that crew after `VoyageConfig.LaunchCountdownSeconds` (5 s):
  transition Open → Countdown, `LobbyState` with `LaunchAt`, and `CountdownStarted(launchAt)` to every
  member. At launch the server writes a MemoryStore voyage session record
  (`Mode="Multiplayer"`, `LobbyId`, `GameServerId`, `PlaceId=Config.GamePlaceId`,
  `ExpectedUserIds`, `HostUserId`, `State="Launching"`), publishes `LobbyState` (State=Launching), and
  calls `TeleportAsync` for the whole crew to `Config.GamePlaceId` with
  `TeleportOptions.ReservedServerId = GameServerId` and
  `TeleportData = VoyageData.gameTeleportData(lobbyId, sessionId)`. On failure (pcall error,
  `TeleportInitFailed`, or launch watchdog) that lobby reverts to Open, publishes `LobbyState` without
  `LaunchAt`, and notifies its members with `VoyageError`.
- `CancelCountdown` — host only; reverts that lobby to Open and publishes `LobbyState` without `LaunchAt`.

Public `CreateLobby` keeps the directory + reserved Lobby server teleport flow unchanged, and every
lobby countdown (menu local or reserved) is 5 s. `VoyageGameValidator` accepts `SourcePlaceId` equal to
`Config.LobbyPlaceId` or `Config.MenuPlaceId` for Multiplayer arrivals so menu-launched invite crews
verify normally.

Reserved lobby servers (`VoyageLobbyServer`) expose the same remotes via `ensureRemotes`:
`RequestInviteList` answers `{}`, `InvitePlayer` / `RespondInvite` answer with `VoyageError`, and
`KickPlayer` removes the member, sends `LobbyExited("kicked")`, returns them to the Menu place with
the error message, updates the directory roster and publishes `LobbyState` to the rest of the crew.

## Runtime modes (single-place Studio fallback and three-place production)

`TeleportData` shape: `{ mode = "Solo" | "MultiplayerLobby" | "Multiplayer", lobbyId?, sessionId?, version = 1 }`.

- Menu place: runs menu server + MenuExperience title pages.
- Lobby place: `MultiplayerLobby` reserved server; server sets player attribute `VoyageMode = "Lobby"`
  after validating; menu client opens the Crew Lobby page directly.
- Game place: `Solo` or `Multiplayer` reserved server; server validates arrival and sets
  player attribute `VoyageMode = "Game"` (plus `VoyageSessionId`); menu client skips title and calls
  the existing voyage handoff into gameplay.

Place IDs live in `src/voyage/VoyageConfig.luau`. Production defaults should use a dedicated Lobby
place and Game place when configured; if those IDs are not available in the universe, both fall back
to the current place ID (98704929584390) so reserved-server routing still works end-to-end via unique
`TeleportOptions.ReservedServerId` GUIDs. Never use deprecated ReserveServer/ReservedServerAccessCode.

## Test hooks / attributes

- Workspace attributes: `VoyageRuntimeMode` ("Menu" | "Lobby" | "Game"), `VoyageLastError`
- Player attributes: `VoyageMode`, `VoyageLobbyId`, `VoyageSessionId`
- PoolDebug attributes where useful for QA: `VoyageState`, `VoyageHostUserId`, `VoyageMemberCount`,
  `VoyageCountdownRemaining`.

## File ownership (do not edit outside your slice)

- Lightning agent: `src/menu/MenuStormVfx.luau`, `src/client/StormLightningClient.luau`,
  `src/server/StormLightningServer.luau`, `src/shared/StormLightningData.luau`, lightning-only
  sections of `src/storm/StormWeather.luau`.
- Moon/sky/water agent: `src/menu/MenuSceneBuilder.luau`, `MenuSceneConfig.luau`,
  `MenuSceneController.luau`, `src/storm/StormSkyConfig.luau`, moon/sky generators & assets.
- Menu UI agent: `src/menu/MenuUI.luau`, `MenuExperience.client.luau`, `MenuTheme.luau`,
  `MenuAssets.luau`, `MenuAudio.luau`, panel-paper / UI-border generators & assets.
- Voyage backend agent: `src/voyage/*.luau` (config, data, menu server, lobby server, game validator).
- Main agent: integration, uploads coordination, Studio sync/play verification, docs/_asset_ids.
