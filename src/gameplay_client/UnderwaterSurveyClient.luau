--!strict
--[[
UnderwaterSurveyClient - read-only client presentation model for the
underwater survey/dive loop: survey targets/objectives, dive safety HUD
(oxygen/depth/time warnings come from shared UnderwaterSurveyRules), tether
wayfinding back to the ship/surface and interaction prompts. Never rolls
rewards, never mutates profile state and never decides completion truth.
]]

local function requireSibling(name: string): any
	if script ~= nil and script.Parent ~= nil then
		local ok, mod = pcall(function()
			return require(script.Parent:FindFirstChild(name))
		end)
		if ok and mod ~= nil then
			return mod
		end
	end
	-- Roblox live layout: client modules live in ReplicatedStorage.GameplayClient
	-- while shared rules/catalogs live in ReplicatedStorage.GameplayShared.
	pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		local shared = rs:FindFirstChild("GameplayShared")
		local mod = shared and shared:FindFirstChild(name)
		if mod ~= nil then
			local ok, result = pcall(require, mod)
			if ok and result ~= nil then
				return result
			end
		end
	end)
	for _, path in ipairs({ "./" .. name, "./" .. name .. ".luau", "../gameplay_shared/" .. name }) do
		local ok, mod = pcall(require, path)
		if ok and mod ~= nil then
			return mod
		end
	end
	return nil
end

local UnderwaterSurveyClient = {}
UnderwaterSurveyClient.__index = UnderwaterSurveyClient

local function readVec(value: any): any?
	if value == nil then
		return nil
	end
	local okX, x = pcall(function()
		return value.X
	end)
	local okY, y = pcall(function()
		return value.Y
	end)
	local okZ, z = pcall(function()
		return value.Z
	end)
	if okX and okY and okZ and type(x) == "number" and type(y) == "number" and type(z) == "number" and x == x and y == y and z == z then
		return { X = x, Y = y, Z = z }
	end
	return nil
end

function UnderwaterSurveyClient.new(ctx: any?)
	ctx = if type(ctx) == "table" then ctx else {}
	local self = setmetatable({}, UnderwaterSurveyClient)
	self.Ctx = ctx
	self.Rules = if ctx.UnderwaterSurveyRules ~= nil then ctx.UnderwaterSurveyRules else requireSibling("UnderwaterSurveyRules")
	self.Snapshot = nil
	self.LastSafety = nil
	return self
end

function UnderwaterSurveyClient:SetSnapshot(snapshot: any): boolean
	if type(snapshot) ~= "table" or self.Rules == nil then
		return false
	end
	local zones = {}
	local targetsById = {}
	if type(snapshot.Zones) == "table" then
		for _, zone in ipairs(snapshot.Zones) do
			if type(zone) == "table" and self.Rules.IsDiveZone(zone.ZoneId) then
				local targets = {}
				if type(zone.Targets) == "table" then
					for _, target in ipairs(zone.Targets) do
						local copy = self.Rules.CloneTarget(target)
						if copy ~= nil then
							copy.Completed = target.Completed == true
							targetsById[copy.Id] = copy
							table.insert(targets, copy)
						end
					end
				end
				table.insert(zones, {
					ZoneId = zone.ZoneId,
					DisplayName = if type(zone.DisplayName) == "string" then zone.DisplayName else zone.ZoneId,
					Targets = targets,
				})
			end
		end
	end
	local dive = nil
	if type(snapshot.Dive) == "table" and self.Rules.IsDiveZone(snapshot.Dive.ZoneId) and type(snapshot.Dive.StartedAt) == "number" then
		dive = {
			PlayerId = snapshot.Dive.PlayerId,
			ZoneId = snapshot.Dive.ZoneId,
			StartedAt = snapshot.Dive.StartedAt,
			MaxSeconds = snapshot.Dive.MaxSeconds,
		}
	end
	self.Snapshot = {
		SessionId = snapshot.SessionId,
		Phase = snapshot.Phase,
		ServerTime = if type(snapshot.ServerTime) == "number" then snapshot.ServerTime else 0,
		Zones = zones,
		TargetsById = targetsById,
		Dive = dive,
	}
	self.LastSafety = nil
	return true
end

function UnderwaterSurveyClient:Reset()
	self.Snapshot = nil
	self.LastSafety = nil
end

function UnderwaterSurveyClient:_zoneList(): { any }
	if self.Snapshot == nil then
		return {}
	end
	return self.Snapshot.Zones
end

function UnderwaterSurveyClient:GetTargets(zoneId: any?): { any }
	local out = {}
	for _, zone in ipairs(self:_zoneList()) do
		if zoneId == nil or zone.ZoneId == zoneId then
			for _, target in ipairs(zone.Targets) do
				table.insert(out, target)
			end
		end
	end
	return out
end

local function completedSet(targets: { any }): { [string]: boolean }
	local out = {}
	for _, target in ipairs(targets) do
		if target.Completed == true then
			out[target.Id] = true
		end
	end
	return out
end

function UnderwaterSurveyClient:GetObjectiveSummary(zoneId: any?): any
	if self.Rules == nil then
		return { Total = 0, Completed = 0, Remaining = 0, ByType = {} }
	end
	if zoneId ~= nil then
		for _, zone in ipairs(self:_zoneList()) do
			if zone.ZoneId == zoneId then
				return self.Rules.GetObjectiveSummary(zone.Targets, completedSet(zone.Targets))
			end
		end
		return { Total = 0, Completed = 0, Remaining = 0, ByType = {} }
	end
	local all = self:GetTargets(nil)
	return self.Rules.GetObjectiveSummary(all, completedSet(all))
end

function UnderwaterSurveyClient:GetMarkers(zoneId: any?): { any }
	local markers = {}
	if self.Rules == nil then
		return markers
	end
	for _, zone in ipairs(self:_zoneList()) do
		if zoneId == nil or zone.ZoneId == zoneId then
			for _, target in ipairs(zone.Targets) do
				local typeDef = self.Rules.GetObjectiveType(target.Type)
				table.insert(markers, {
					Id = target.Id,
					Name = target.Name,
					ZoneId = zone.ZoneId,
					ZoneDisplayName = zone.DisplayName,
					Type = target.Type,
					Label = if typeDef ~= nil then typeDef.DisplayName else tostring(target.Type),
					Description = if typeDef ~= nil then typeDef.Description else "",
					Completed = target.Completed == true,
					Position = { X = target.X, Y = target.Y, Z = target.Z },
					Depth = target.Depth,
					Radius = target.Radius,
					Species = target.Species,
				})
			end
		end
	end
	return markers
end

-- Safety hooks ----------------------------------------------------------------

function UnderwaterSurveyClient:UpdateSafety(now: any, depth: any?, x: any?, z: any?): any?
	if self.Rules == nil or self.Snapshot == nil or self.Snapshot.Dive == nil then
		self.LastSafety = nil
		return nil
	end
	local safety = self.Rules.EvaluateDive(self.Snapshot.Dive, now, depth, x, z)
	safety.ZoneId = self.Snapshot.Dive.ZoneId
	safety.Message = self.Rules.GetSafetyMessage(safety.Status)
	self.LastSafety = safety
	return safety
end

function UnderwaterSurveyClient:GetSafetyHud(): any?
	local safety = self.LastSafety
	if safety == nil then
		return nil
	end
	return {
		Status = safety.Status,
		Visible = safety.Valid == true,
		RemainingSeconds = safety.RemainingSeconds,
		Warning = safety.Warning == true,
		Critical = safety.Critical == true,
		Expired = safety.Expired == true,
		SelfRecover = safety.SelfRecover == true,
		Message = safety.Message or "",
	}
end

-- Tether wayfinding: always returns a readable vector back to the ship (or
-- straight up to the surface when no ship position is supplied).
function UnderwaterSurveyClient:GetWaypoint(playerPosition: any, shipPosition: any?): any?
	local player = readVec(playerPosition)
	if player == nil then
		return nil
	end
	local meanWater = if self.Rules ~= nil then self.Rules.MeanWaterLevel else 0
	local ship = readVec(shipPosition)
	local depth = math.max(0, meanWater - player.Y)
	local dx, dy, dz = 0, meanWater - player.Y, 0
	local targetKind = "Surface"
	if ship ~= nil then
		dx = ship.X - player.X
		dy = ship.Y - player.Y
		dz = ship.Z - player.Z
		targetKind = "Ship"
	end
	local horizontal = math.sqrt(dx * dx + dz * dz)
	local distance = math.sqrt(dx * dx + dy * dy + dz * dz)
	local direction = { X = 0, Y = 0, Z = 0 }
	if distance > 1e-6 then
		direction = { X = dx / distance, Y = dy / distance, Z = dz / distance }
	end
	return {
		Target = targetKind,
		Position = { X = player.X + dx, Y = player.Y + dy, Z = player.Z + dz },
		SurfaceY = meanWater,
		Depth = depth,
		HorizontalDistance = horizontal,
		Distance = distance,
		Direction = direction,
		BearingRad = math.atan2(dx, dz),
	}
end

function UnderwaterSurveyClient:GetDivePrompt(shipPosition: any, shipSpeed: any?, anchored: any?): any
	if self.Rules == nil then
		return { Visible = false }
	end
	local ship = readVec(shipPosition)
	if ship == nil then
		return { Visible = false }
	end
	local zoneId = self.Rules.SelectDiveZone(ship.X, ship.Z)
	if zoneId == nil then
		return { Visible = false }
	end
	local safe, reason = self.Rules.EvaluateShipSafety(zoneId, ship.X, ship.Z, if shipSpeed == nil then 0 else shipSpeed, anchored == true)
	local def = self.Rules.GetDiveZone(zoneId)
	if not safe then
		return {
			Visible = true,
			Enabled = false,
			Label = "DIVE",
			ZoneId = zoneId,
			ZoneDisplayName = if def ~= nil then def.DisplayName else zoneId,
			Reason = reason,
		}
	end
	return {
		Visible = true,
		Enabled = true,
		Label = "DIVE",
		ZoneId = zoneId,
		ZoneDisplayName = if def ~= nil then def.DisplayName else zoneId,
	}
end

function UnderwaterSurveyClient:GetInteractionPrompt(depth: any?, x: any?, z: any?): any
	if self.Rules == nil or self.Snapshot == nil or self.Snapshot.Dive == nil then
		return { Visible = false }
	end
	if self.LastSafety == nil or self.LastSafety.Valid ~= true or self.LastSafety.Expired == true or self.LastSafety.ForceSurface == true then
		return { Visible = false }
	end
	if type(depth) ~= "number" or type(x) ~= "number" or type(z) ~= "number" then
		return { Visible = false }
	end
	local diveZone = self.Snapshot.Dive.ZoneId
	local best = nil
	local bestDist = math.huge
	for _, target in ipairs(self:GetTargets(diveZone)) do
		if target.Completed ~= true then
			local dx = x - target.X
			local dz = z - target.Z
			local dy = depth - target.Depth
			local distSq = dx * dx + dz * dz + dy * dy
			local radius = if type(target.Radius) == "number" then target.Radius else 9
			if distSq <= radius * radius and distSq < bestDist then
				bestDist = distSq
				best = target
			end
		end
	end
	if best == nil then
		return { Visible = false }
	end
	local typeDef = self.Rules.GetObjectiveType(best.Type)
	local label = "INTERACT"
	if best.Type == "SalvageCache" or best.Type == "EvidenceRecover" then
		label = "RECOVER"
	elseif best.Type == "SpeciesScan" then
		label = "SCAN"
	elseif best.Type == "SurveyMarker" then
		label = "SURVEY"
	end
	return {
		Visible = true,
		Enabled = true,
		Label = label,
		TargetId = best.Id,
		Type = best.Type,
		DisplayName = if typeDef ~= nil then typeDef.DisplayName else tostring(best.Type),
	}
end

function UnderwaterSurveyClient:Tick(now: any, depth: any?, x: any?, z: any?, playerPosition: any?, shipPosition: any?): any
	local safety = self:UpdateSafety(now, depth, x, z)
	return {
		Safety = safety,
		SafetyHud = self:GetSafetyHud(),
		ObjectiveSummary = self:GetObjectiveSummary(),
		Waypoint = if playerPosition ~= nil then self:GetWaypoint(playerPosition, shipPosition) else nil,
		InteractionPrompt = self:GetInteractionPrompt(depth, x, z),
	}
end

return UnderwaterSurveyClient
