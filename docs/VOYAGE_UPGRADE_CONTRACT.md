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

Server → client:
- `LobbyList` — player, { { LobbyId, HostDisplayName, MemberCount, Capacity, State, Visibility, CreatedAt } }
  (sanitized; never include ReservedLobbyServerId / ReservedGameServerId)
- `LobbyState` — player, { LobbyId, HostUserId, HostDisplayName, Capacity, MemberCount,
  Members = { { UserId, DisplayName, IsHost } }, State, Visibility, InviteCode,
  LaunchAt (number? server clock), SessionId (string?), Message (string?) }
- `CountdownStarted` — player, launchAt (number; Workspace:GetServerTimeNow() clock)
- `VoyageError` — player, message (string)
- `VoyagePreparing` — player, message (string)

Clients compute remaining seconds with `math.max(0, math.ceil(launchAt - workspace:GetServerTimeNow()))`.
Server never sends per-second ticks.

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
