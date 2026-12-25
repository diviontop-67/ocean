--!nonstrict
--[[
VoyageHealthSnapshot - server-only allowlisted QA record (Part XIV 14.1).

Summarises one server's authoritative voyage state for multiplayer release QA:
expected/arrived/connected crew, phase, helm, ship authority, ocean/weather
revision, active encounter/event IDs and settlement status. Purely a diagnostic
snapshot: no remote accepts these fields from clients and no gameplay decisions
read them.
]]

local VoyageHealthSnapshot = {}

local function toNumberSet(playerIds)
	local out = {}
	if type(playerIds) ~= "table" then
		return out
	end
	for _, id in ipairs(playerIds) do
		if type(id) == "number" and id == math.floor(id) and id > 0 then
			out[#out + 1] = id
		end
	end
	table.sort(out)
	return out
end

local function safeCall(fn, ...)
	if type(fn) ~= "function" then
		return nil
	end
	local ok, a, b = pcall(fn, ...)
	if ok then
		return a, b
	end
	return nil
end

--- Build the allowlisted health snapshot. `env` supplies live owners:
---   Env.Players, Env.Workspace, Env.Ctx (optional)
---   Env.ConnectedUserIds: () -> {number} (optional; defaults to Players:GetPlayers)
--- Returns a fresh plain table with fixed fields only.
function VoyageHealthSnapshot.build(env: any): any
	env = if type(env) == "table" then env else {}
	local ctx = env.Ctx
	local voyage = if type(ctx) == "table" then ctx.Voyage else nil
	local playersService = env.Players
	local workspace = env.Workspace

	local expectedIds = {}
	local arrivedIds = {}
	local connectedIds = {}
	local sessionId = nil
	local phase = nil

	if type(voyage) == "table" then
		sessionId = if type(voyage.SessionId) == "string" then voyage.SessionId else nil
		phase = if type(voyage.Phase) == "string" then voyage.Phase else nil
		if type(voyage.Players) == "table" then
			for player, accepted in pairs(voyage.Players) do
				if accepted == true and player ~= nil then
					local userId = tonumber(player.UserId)
					if userId ~= nil then
						table.insert(expectedIds, userId)
						table.insert(arrivedIds, userId)
					end
				end
			end
		end
	end
	table.sort(expectedIds)
	table.sort(arrivedIds)

	if playersService ~= nil then
		local connected = safeCall(function()
			return playersService:GetPlayers()
		end)
		if type(connected) == "table" then
			for _, player in ipairs(connected) do
				if player ~= nil then
					local mode = safeCall(function() return player:GetAttribute("VoyageMode") end)
					local pSession = safeCall(function() return player:GetAttribute("VoyageSessionId") end)
					local uid = tonumber(player.UserId)
					if uid ~= nil and (sessionId == nil or (mode == "Game" and pSession == sessionId)) then
						table.insert(connectedIds, uid)
					end
				end
			end
		elseif type(env.ConnectedUserIds) == "table" then
			connectedIds = env.ConnectedUserIds
		end
	end
	if #connectedIds == 0 and type(env.ConnectedUserIds) == "table" then
		connectedIds = env.ConnectedUserIds
	end
	connectedIds = toNumberSet(connectedIds)

	local helmUserId = nil
	if type(ctx) == "table" and ctx.Monsters ~= nil and type(ctx.Ship) == "table" and type(ctx.Ship.crew) == "table" then
		-- optional explicit helm source
	end
	if type(env.HelmUserId) == "number" then
		helmUserId = env.HelmUserId
	elseif type(ctx) == "table" and type(ctx.Crew) == "table" and type(ctx.Crew.getHelmPlayer) == "function" then
		local helm = safeCall(ctx.Crew.getHelmPlayer, ctx.Crew)
		if helm ~= nil then
			local uid = tonumber(helm.UserId)
			helmUserId = uid
		end
	end

	local function attr(name)
		if workspace == nil then
			return nil
		end
		return safeCall(function()
			return workspace:GetAttribute(name)
		end)
	end

	local activeEncounterId = nil
	if type(ctx) == "table" and ctx.Monsters ~= nil then
		local active = safeCall(ctx.Monsters.IsEncounterActive, ctx.Monsters)
		if active == true then
			activeEncounterId = tostring(safeCall(function()
				return ctx.Monsters.EncounterId
			end) or attr("TT_MonsterEncounterId") or "")
			if activeEncounterId == "" then
				activeEncounterId = nil
			end
		end
	else
		local monsterPhase = attr("TT_MonsterPhase")
		if type(monsterPhase) == "string" and monsterPhase ~= "" and monsterPhase ~= "Dormant" and monsterPhase ~= "Resolved" then
			activeEncounterId = tostring(attr("TT_MonsterEncounterId") or nil)
		end
	end

	local activeEventIds = {}
	if type(ctx) == "table" and type(ctx.Events) == "table" and type(ctx.Events.ActiveEvents) == "table" then
		for _, entry in ipairs(ctx.Events.ActiveEvents) do
			local id = if type(entry) == "table" then entry.EventId else nil
			if id ~= nil then
				table.insert(activeEventIds, tostring(id))
			end
		end
	end
	table.sort(activeEventIds)

	local settlementStatus = "none"
	if type(ctx) == "table" and ctx.Settlement ~= nil then
		local status = safeCall(function()
			return ctx.Settlement.Status or ctx.Settlement.State or ctx.Settlement.LastStatus
		end)
		if type(status) == "string" and status ~= "" then
			settlementStatus = status
		elseif type(ctx.Settlement.HasSettled) == "function" then
			local settled = safeCall(ctx.Settlement.HasSettled, ctx.Settlement, sessionId)
			settlementStatus = if settled == true then "settled" else "pending"
		end
	end

	local shipOwner = "server"
	if type(env.ShipAuthority) == "string" then
		shipOwner = env.ShipAuthority
	end

	return {
		SessionId = sessionId,
		Phase = phase,
		ExpectedCrewIds = expectedIds,
		ArrivedCrewIds = arrivedIds,
		ConnectedCrewIds = connectedIds,
		HelmUserId = helmUserId,
		ShipAuthority = shipOwner,
		OceanRevision = attr("OceanPresetRevision"),
		OceanSeed = attr("OceanWaveSeed"),
		OceanEpoch = attr("OceanWaveEpoch"),
		WeatherRevision = attr("StormWeatherStateVersion"),
		WeatherStage = attr("StormWeatherStage"),
		ActiveEncounterId = activeEncounterId,
		ActiveEventIds = activeEventIds,
		SettlementStatus = settlementStatus,
		UpdatedAt = if workspace ~= nil then safeCall(function() return workspace:GetServerTimeNow() end) else nil,
	}
end

--- Publish the allowlisted fields as attributes on Workspace.PoolDebug. No
--- client-facing remote is created.
function VoyageHealthSnapshot.publish(workspace: any, env: any): any
	local snapshot = VoyageHealthSnapshot.build(env)
	if workspace == nil then
		return snapshot
	end
	local folder = workspace:FindFirstChild("PoolDebug")
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = "PoolDebug"
		folder.Parent = workspace
	end
	local function set(name, value)
		pcall(function()
			folder:SetAttribute(name, value)
		end)
	end
	set("VoyageHealthSessionId", snapshot.SessionId)
	set("VoyageHealthPhase", snapshot.Phase)
	set("VoyageHealthExpectedCrew", table.concat(snapshot.ExpectedCrewIds, ","))
	set("VoyageHealthArrivedCrew", table.concat(snapshot.ArrivedCrewIds, ","))
	set("VoyageHealthConnectedCrew", table.concat(snapshot.ConnectedCrewIds, ","))
	set("VoyageHealthHelmUserId", snapshot.HelmUserId)
	set("VoyageHealthShipAuthority", snapshot.ShipAuthority)
	set("VoyageHealthOceanRevision", snapshot.OceanRevision)
	set("VoyageHealthOceanSeed", snapshot.OceanSeed)
	set("VoyageHealthOceanEpoch", snapshot.OceanEpoch)
	set("VoyageHealthWeatherRevision", snapshot.WeatherRevision)
	set("VoyageHealthWeatherStage", snapshot.WeatherStage)
	set("VoyageHealthActiveEncounterId", snapshot.ActiveEncounterId)
	set("VoyageHealthActiveEventIds", table.concat(snapshot.ActiveEventIds, ","))
	set("VoyageHealthSettlementStatus", snapshot.SettlementStatus)
	set("VoyageHealthUpdatedAt", snapshot.UpdatedAt)
	return snapshot
end

return VoyageHealthSnapshot
