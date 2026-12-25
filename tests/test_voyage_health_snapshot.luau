-- Pure tests for VoyageHealthSnapshot allowlisted multiplayer QA record.
local Health = require("../src/gameplay_server/VoyageHealthSnapshot")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

local function mockPlayer(uid, mode, session)
	return {
		UserId = uid,
		GetAttribute = function(_self, name)
			if name == "VoyageMode" then return mode end
			if name == "VoyageSessionId" then return session end
			return nil
		end,
	}
end

local p1 = mockPlayer(101, "Game", "sess-1")
local p2 = mockPlayer(102, "Game", "sess-1")
local p3 = mockPlayer(103, "Menu", nil)
local p4 = mockPlayer(104, "Game", "other")
local players = { p1, p2, p3, p4 }
local playersService = { GetPlayers = function() return players end }

local attrs = {
	OceanPresetRevision = 4, OceanWaveSeed = 74021, OceanWaveEpoch = 1234.5,
	StormWeatherStateVersion = 9, StormWeatherStage = "FullStorm",
}

local publishedAttrs = {}
local poolDebug = {
	SetAttribute = function(_self, name, value) publishedAttrs[name] = value end,
}
local workspace = {
	GetAttribute = function(_self, name) return attrs[name] end,
	GetServerTimeNow = function() return 555.5 end,
	FindFirstChild = function(_self, name) return if name == "PoolDebug" then poolDebug else nil end,
}

local ctx = {
	Voyage = {
		SessionId = "sess-1",
		Phase = "ActiveVoyage",
		Players = { [p1] = true, [p2] = true },
	},
	Crew = { getHelmPlayer = function() return p1 end },
	Monsters = {
		IsEncounterActive = function() return true end,
		EncounterId = "enc-77",
	},
	Events = {
		ActiveEvents = {
			{ EventId = "Event_2" },
			{ EventId = "Event_1" },
			{ bad = true },
		},
	},
	Settlement = { Status = "pending" },
}

local snap = Health.build({ Ctx = ctx, Players = playersService, Workspace = workspace })
check(snap.SessionId == "sess-1" and snap.Phase == "ActiveVoyage", "session and phase captured")
check(#snap.ExpectedCrewIds == 2 and snap.ExpectedCrewIds[1] == 101 and snap.ExpectedCrewIds[2] == 102, "expected crew ids sorted")
check(#snap.ArrivedCrewIds == 2, "arrived crew ids captured")
check(#snap.ConnectedCrewIds == 2 and snap.ConnectedCrewIds[1] == 101 and snap.ConnectedCrewIds[2] == 102,
	"connected crew filtered by session/mode")
check(snap.HelmUserId == 101, "helm user id captured")
check(snap.ShipAuthority == "server", "ship authority default server")
check(snap.OceanRevision == 4 and snap.OceanSeed == 74021 and snap.OceanEpoch == 1234.5, "ocean revision/identity captured")
check(snap.WeatherRevision == 9 and snap.WeatherStage == "FullStorm", "weather revision/stage captured")
check(snap.ActiveEncounterId == "enc-77", "active encounter id captured")
check(#snap.ActiveEventIds == 2 and snap.ActiveEventIds[1] == "Event_1" and snap.ActiveEventIds[2] == "Event_2",
	"active event ids sorted and invalid entries skipped")
check(snap.SettlementStatus == "pending", "settlement status captured")
check(snap.UpdatedAt == 555.5, "server time captured")

-- Fixed allowlist: only known fields.
local allowed = {
	SessionId = true, Phase = true, ExpectedCrewIds = true, ArrivedCrewIds = true,
	ConnectedCrewIds = true, HelmUserId = true, ShipAuthority = true,
	OceanRevision = true, OceanSeed = true, OceanEpoch = true, WeatherRevision = true,
	WeatherStage = true, ActiveEncounterId = true, ActiveEventIds = true,
	SettlementStatus = true, UpdatedAt = true,
}
for key in pairs(snap) do
	check(allowed[key] == true, "unexpected snapshot field rejected: " .. tostring(key))
end

-- Inactive encounter and empty session fail safe.
local snap2 = Health.build({
	Ctx = { Monsters = { IsEncounterActive = function() return false end }, Events = { ActiveEvents = {} } },
	Players = { GetPlayers = function() return {} end },
	Workspace = workspace,
	ShipAuthority = "client",
	HelmUserId = 202,
})
check(snap2.ActiveEncounterId == nil, "inactive monster has no active id")
check(#snap2.ActiveEventIds == 0 and snap2.SessionId == nil, "empty server snapshot safe")
check(snap2.HelmUserId == 202 and snap2.ShipAuthority == "client", "explicit helm/authority env overrides accepted")

-- publish writes only the allowlisted attribute names.
local pub = Health.publish(workspace, { Ctx = ctx, Players = playersService, Workspace = workspace })
check(pub.SessionId == "sess-1", "publish returns snapshot")
check(publishedAttrs.VoyageHealthSessionId == "sess-1", "session attr published")
check(publishedAttrs.VoyageHealthConnectedCrew == "101,102", "connected crew attr published")
check(publishedAttrs.VoyageHealthActiveEventIds == "Event_1,Event_2", "event ids attr published")
check(publishedAttrs.VoyageHealthWeatherRevision == 9, "weather revision attr published")
for name in pairs(publishedAttrs) do
	check(string.sub(name, 1, 12) == "VoyageHealth", "only VoyageHealth attrs published: " .. name)
end

-- No mutation of input ctx.
check(#ctx.Events.ActiveEvents == 3, "build does not mutate active events")

print(string.format("test_voyage_health_snapshot: %d passed, %d failed", passed, failed))
if failed > 0 then error("VoyageHealthSnapshot assertions failed") end
