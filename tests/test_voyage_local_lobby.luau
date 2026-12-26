-- Pure Lune checks for the voyage invite/local-lobby contract helpers.
-- Run: lune run tests/test_voyage_local_lobby.luau

local VoyageConfig = require("../src/voyage/VoyageConfig")
local VoyageData = require("../src/voyage/VoyageData")
VoyageData.configure(VoyageConfig)

local passed = 0
local failed = 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

-- Config contract ------------------------------------------------------------
local clientRemotes = {}
for _, name in ipairs(VoyageConfig.ClientToServerRemotes) do
	clientRemotes[name] = true
end
local serverRemotes = {}
for _, name in ipairs(VoyageConfig.ServerToClientRemotes) do
	serverRemotes[name] = true
end
for _, name in ipairs({ "InvitePlayer", "RespondInvite", "KickPlayer", "RequestInviteList" }) do
	check(clientRemotes[name] == true, "client remote present: " .. name)
end
for _, name in ipairs({ "InvitePlayerList", "LobbyInvite", "InviteResult", "LobbyExited" }) do
	check(serverRemotes[name] == true, "server remote present: " .. name)
end
check(VoyageConfig.LaunchCountdownSeconds == 5, "launch countdown is 5s")
check(VoyageConfig.LobbyBrowserRefreshSeconds == 2, "lobby browser refresh is 2s")
check(VoyageConfig.InviteTimeoutSeconds == 6, "invite timeout is 6s")

-- Validators -----------------------------------------------------------------
check(VoyageData.validateUserId(12345) == 12345, "positive integer userId accepted")
check(VoyageData.validateUserId(0) == nil, "zero userId rejected")
check(VoyageData.validateUserId(-5) == nil, "negative userId rejected")
check(VoyageData.validateUserId(1.5) == nil, "fractional userId rejected")
check(VoyageData.validateUserId("123") == nil, "string userId rejected")
check(VoyageData.validateUserId(math.huge) == nil, "infinite userId rejected")
check(VoyageData.validateUserId(0 / 0) == nil, "NaN userId rejected")
check(VoyageData.validateInviteId("guid-like_Invite-1") == "guid-like_Invite-1", "inviteId accepted")
check(VoyageData.validateInviteId("") == nil, "empty inviteId rejected")
check(VoyageData.validateInviteId("bad id") == nil, "inviteId with space rejected")
check(VoyageData.validateInviteId(string.rep("a", 65)) == nil, "oversized inviteId rejected")

check(VoyageData.normalizeCapacity(1) == 1, "capacity 1 accepted")
check(VoyageData.normalizeCapacity(4) == 4, "capacity 4 accepted")
check(VoyageData.normalizeCapacity(0) == nil, "capacity 0 rejected")
check(VoyageData.normalizeCapacity(5) == 5, "capacity 5 accepted in V1.2")
check(VoyageData.normalizeCapacity(6) == 6, "capacity 6 accepted in V1.2")
check(VoyageData.normalizeCapacity(7) == nil, "capacity 7 rejected")
check(VoyageData.normalizeCapacity(2.5) == nil, "fractional capacity rejected")
check(VoyageData.validateVisibility("InviteOnly") == "InviteOnly", "InviteOnly visibility accepted")
check(VoyageData.validateVisibility("Public") == "Public", "Public visibility accepted")
check(VoyageData.validateVisibility("Friends") == nil, "unknown visibility rejected")

-- LobbyInvite payload --------------------------------------------------------
local invite = VoyageData.buildLobbyInvite({
	InviteId = "invite-1",
	FromUserId = 10,
	FromDisplayName = "  Captain\x1f  ",
	LobbyId = "lobby-1",
	Capacity = 99,
	MemberCount = 99,
	TimeoutSeconds = 999,
	ExpiresAt = 100.5,
})
check(invite.InviteId == "invite-1", "invite id preserved")
check(invite.FromUserId == 10, "invite from user id")
check(invite.FromDisplayName == "Captain", "display name sanitized")
check(invite.LobbyId == "lobby-1", "invite lobby id")
check(invite.Capacity == VoyageConfig.MaxCrew, "invite capacity clamped")
check(invite.MemberCount == invite.Capacity, "invite member count clamped to capacity")
check(invite.TimeoutSeconds == 60, "invite timeout clamped")
check(invite.ExpiresAt == 100.5, "invite expiry preserved")

-- InviteResult payload -------------------------------------------------------
local joined = VoyageData.buildInviteResult({
	InviteId = "invite-1",
	TargetUserId = 20,
	TargetDisplayName = "Sailor",
	Accepted = true,
	Reason = "joined",
})
check(joined.Accepted == true and joined.Reason == "joined", "invite result joined")
check(joined.TargetUserId == 20, "invite result target id")
local bogus = VoyageData.buildInviteResult({ InviteId = "x", Accepted = "yes", Reason = "hacked" })
check(bogus.Accepted == false, "non-boolean Accepted becomes false")
check(bogus.Reason == "unavailable", "unknown reason falls back to unavailable")
local expired = VoyageData.buildInviteResult({
	InviteId = "invite-2",
	TargetUserId = 20,
	TargetDisplayName = "Sailor",
	Accepted = false,
	Reason = "expired",
})
check(expired.Reason == "expired", "invite result expired")

-- LobbyExited payload --------------------------------------------------------
local kicked = VoyageData.buildLobbyExited("kicked", "")
check(kicked.Reason == "kicked", "LobbyExited kicked reason")
check(kicked.Message == "The captain removed you from the crew.", "LobbyExited kicked default message")
check(VoyageData.buildLobbyExited("left", "You left the crew.").Reason == "left", "LobbyExited left reason")
check(VoyageData.buildLobbyExited("closed", "Bye").Reason == "closed", "LobbyExited closed reason")
check(VoyageData.buildLobbyExited("bogus", "x").Reason == "left", "unknown LobbyExited reason falls back")

-- InvitePlayerList payload ---------------------------------------------------
local candidates = VoyageData.buildInviteCandidateList({
	{ UserId = 30, DisplayName = "C" },
	{ UserId = 20, DisplayName = "B" },
	{ UserId = 20, DisplayName = "B duplicate" },
	{ UserId = "bad", DisplayName = "X" },
	{ UserId = 40.5, DisplayName = "Y" },
})
check(#candidates == 2, "candidate list deduped and filtered")
check(candidates[1].UserId == 20 and candidates[2].UserId == 30, "candidate list sorted by UserId")
check(VoyageData.buildInviteCandidateList({ { UserId = 0 } })[1] == nil, "invalid candidate dropped")
check(#VoyageData.buildInviteCandidateList(nil) == 0, "nil candidate input -> empty")

-- LobbyState still allowlists members for InviteOnly ------------------------
local state = VoyageData.buildLobbyState({
	LobbyId = "lobby-1",
	HostUserId = 10,
	HostDisplayName = "Captain",
	Capacity = 4,
	Members = {
		{ UserId = 10, DisplayName = "Captain", IsHost = true },
		{ UserId = 20, DisplayName = "Sailor", IsHost = false },
	},
	State = "Open",
	Visibility = "InviteOnly",
	InviteCode = "ABC234",
}, true)
check(state.MemberCount == 2, "LobbyState member count")
check(state.Members[1].IsHost == true and state.Members[2].IsHost == false, "LobbyState host flags")
check(state.Visibility == "InviteOnly", "LobbyState visibility")
check(state.State == "Open", "LobbyState state")
check(state.InviteCode == "ABC234", "LobbyState includes invite code for members")

-- Teleport data round trip for menu-launched multiplayer --------------------
local teleport = VoyageData.gameTeleportData("lobby-1", "session-1")
local parsed = VoyageData.parseTeleportData(teleport)
check(parsed ~= nil and parsed.mode == "Multiplayer", "game teleport data parses")
check(parsed.lobbyId == "lobby-1" and parsed.sessionId == "session-1", "teleport ids round trip")

print(string.format("test_voyage_local_lobby: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d voyage local lobby checks failed", failed))
end
