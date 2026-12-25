--!strict
--[[
UnderwaterSurveyRules - pure rules for the optional underwater survey/dive
loop. Integrates with UnderwaterConfig (zones, exclusions, depth bands,
placement seeds), LanternReefConfig (via the LanternReef zone) and
ItemCatalog (reward item allowlist).

Owns:
  - dive-enabled zones (Lantern Reef + Drowned Wreck Pocket) and objective
    types with a server-side reward whitelist,
  - deterministic target placement from the zone placement seed + optional
    seed offset (stable instance ids, no RNG rerolls),
  - dive safety hooks (generous timer with warnings + self-recovery; no
    instant kill) and interaction validation (phase/session/ship/depth/range),
  - strict client payload sanitizers.

No Services and no live state; safe to require from Lune tests.
]]

local function requireModule(name: string, paths: { string }): any
	if script ~= nil and script.Parent ~= nil then
		local okParent, root = pcall(function()
			return script.Parent.Parent
		end)
		if okParent and root ~= nil then
			for _, folderName in ipairs({ "UnderwaterShared", "OceanShared", "GameplayShared" }) do
				local okFolder, folder = pcall(function()
					return root:FindFirstChild(folderName)
				end)
				if okFolder and folder ~= nil then
					local okChild, mod = pcall(function()
						return folder:FindFirstChild(name)
					end)
					if okChild and mod ~= nil then
						local okReq, result = pcall(require, mod)
						if okReq and result ~= nil then
							return result
						end
					end
				end
			end
		end
		local okSibling, sibling = pcall(function()
			return script.Parent:FindFirstChild(name)
		end)
		if okSibling and sibling ~= nil then
			local okReq, result = pcall(require, sibling)
			if okReq and result ~= nil then
				return result
			end
		end
	end
	for _, path in ipairs(paths) do
		local ok, result = pcall(require, path)
		if ok and result ~= nil then
			return result
		end
	end
	return nil
end

local UnderwaterConfig = requireModule("UnderwaterConfig", { "../underwater/UnderwaterConfig", "./../underwater/UnderwaterConfig" })
local ItemCatalog = requireModule("ItemCatalog", { "./ItemCatalog", "./ItemCatalog.luau", "../gameplay_shared/ItemCatalog" })

local Rules = {}

Rules.MeanWaterLevel = if UnderwaterConfig ~= nil and type(UnderwaterConfig.MeanWaterLevel) == "number" then UnderwaterConfig.MeanWaterLevel else 0

-- Dive-enabled zones. Allowed objective types are per-zone; reward values are
-- small and fixed so the loop complements (never replaces) cargo/salvage.
local DiveZones = {
	LanternReef = {
		ZoneId = "LanternReef",
		DisplayName = "Lantern Reef",
		TargetCount = 4,
		InteractRadius = 9,
		ApproachRadius = 55,
		MinTargetSpacing = 5,
		AllowedTypes = { "SurveyMarker", "SpeciesScan", "SalvageCache" },
		ItemIds = { "RecoveredCompass" },
	},
	DeepWreck = {
		ZoneId = "DeepWreck",
		DisplayName = "Drowned Wreck Pocket",
		TargetCount = 5,
		InteractRadius = 10,
		ApproachRadius = 80,
		MinTargetSpacing = 6,
		AllowedTypes = { "SurveyMarker", "EvidenceRecover", "SalvageCache" },
		ItemIds = { "CaptainLogPage" },
	},
}

local DiveZoneOrder = { "LanternReef", "DeepWreck" }

local ObjectiveTypes = {
	SurveyMarker = {
		Id = "SurveyMarker",
		DisplayName = "Survey Marker",
		Description = "Locate the marker and record its bearing.",
		Reward = { CaptainXP = 20, Marks = 10 },
		ItemReward = false,
	},
	SpeciesScan = {
		Id = "SpeciesScan",
		DisplayName = "Species Scan",
		Description = "Observe the reef species without disturbing it.",
		Reward = { CaptainXP = 15, Marks = 5 },
		ItemReward = false,
	},
	SalvageCache = {
		Id = "SalvageCache",
		DisplayName = "Salvage Cache",
		Description = "Recover one sealed cache from the sea floor.",
		Reward = { CaptainXP = 10, Marks = 20 },
		ItemReward = true,
	},
	EvidenceRecover = {
		Id = "EvidenceRecover",
		DisplayName = "Wreck Evidence",
		Description = "Recover one piece of wreck evidence for the chart.",
		Reward = { CaptainXP = 30, Marks = 25 },
		ItemReward = true,
	},
}

local ObjectiveTypeOrder = { "SurveyMarker", "SpeciesScan", "SalvageCache", "EvidenceRecover" }

local MaxRewardMarks = 200
local MaxRewardXP = 200
local MaxRewardItems = 3
local RewardKeyAllowlist = { Marks = true, CaptainXP = true, Items = true }

-- Safety: generous timer + warnings + self-recovery, never lethal.
local MaxDiveSeconds = 150
local WarningRemainingSeconds = 35
local CriticalRemainingSeconds = 15
local DepthTolerance = 2.5
local DeepHardDepth = 130
local MaxShipSpeed = 3.0
local InteractionPhase = "ActiveVoyage"

local SAFETY_MESSAGES = {
	Safe = "",
	Warning = "Dive time running low. Start heading back to the ship.",
	Critical = "Nearly out of dive time. Surface now.",
	Expired = "Dive time elapsed. Returning you safely to the surface.",
	TooDeep = "Too deep for this dive. Ascending to a safe depth.",
	OutsideZone = "You have drifted outside the survey zone. Follow the tether back.",
	InvalidDive = "Dive state unavailable.",
}

for _, zone in pairs(DiveZones) do
	table.freeze(zone.AllowedTypes)
	table.freeze(zone.ItemIds)
	table.freeze(zone)
end
for _, def in pairs(ObjectiveTypes) do
	table.freeze(def.Reward)
	table.freeze(def)
end

Rules.DiveZones = table.freeze(DiveZones)
Rules.DiveZoneOrder = table.freeze(DiveZoneOrder)
Rules.ObjectiveTypes = table.freeze(ObjectiveTypes)
Rules.ObjectiveTypeOrder = table.freeze(ObjectiveTypeOrder)
Rules.RewardKeyAllowlist = table.freeze(RewardKeyAllowlist)
Rules.SafetyMessages = table.freeze(SAFETY_MESSAGES)
Rules.MaxRewardMarks = MaxRewardMarks
Rules.MaxRewardXP = MaxRewardXP
Rules.MaxRewardItems = MaxRewardItems
Rules.MaxDiveSeconds = MaxDiveSeconds
Rules.WarningRemainingSeconds = WarningRemainingSeconds
Rules.CriticalRemainingSeconds = CriticalRemainingSeconds
Rules.DepthTolerance = DepthTolerance
Rules.DeepHardDepth = DeepHardDepth
Rules.MaxShipSpeed = MaxShipSpeed
Rules.InteractionPhase = InteractionPhase

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isFiniteInteger(value: any): boolean
	return isFiniteNumber(value) and value == math.floor(value)
end

local function isNonEmptyString(value: any, maxLength: number?): boolean
	if type(value) ~= "string" or #value == 0 then
		return false
	end
	if maxLength ~= nil and #value > maxLength then
		return false
	end
	return true
end

local function isValidPlayerId(value: any): boolean
	if isNonEmptyString(value, 64) then
		return true
	end
	return isFiniteInteger(value) and value > 0
end

function Rules.IsDiveZone(zoneId: any): boolean
	return type(zoneId) == "string" and DiveZones[zoneId] ~= nil
end

function Rules.GetDiveZone(zoneId: any): any?
	if type(zoneId) ~= "string" then
		return nil
	end
	return DiveZones[zoneId]
end

function Rules.IsObjectiveType(typeId: any): boolean
	return type(typeId) == "string" and ObjectiveTypes[typeId] ~= nil
end

function Rules.GetObjectiveType(typeId: any): any?
	if type(typeId) ~= "string" then
		return nil
	end
	return ObjectiveTypes[typeId]
end

function Rules.GetUnderwaterZone(zoneId: any): any?
	if UnderwaterConfig == nil or type(UnderwaterConfig.getZone) ~= "function" then
		return nil
	end
	return UnderwaterConfig.getZone(zoneId)
end

function Rules.GetRewardItem(itemId: any): any?
	if ItemCatalog == nil then
		return nil
	end
	if type(itemId) ~= "string" then
		return nil
	end
	if type(ItemCatalog.Get) == "function" then
		return ItemCatalog.Get(itemId)
	end
	if type(ItemCatalog.Items) == "table" then
		return ItemCatalog.Items[itemId]
	end
	return nil
end

-- Deterministic Lehmer PRNG (exact integer range < 2^53).
local function seedRng(seed: any): number
	local n = if isFiniteNumber(seed) then math.floor(seed) else 1
	n = n % 2147483647
	if n <= 0 then
		n += 1
	end
	return n
end

local function nextRng(state: number): (number, number)
	local nextState = (state * 48271) % 2147483647
	if nextState <= 0 then
		nextState += 1
	end
	return nextState, nextState / 2147483647
end

local function computeSeed(zoneId: string, seedOffset: any): number
	local uwZone = Rules.GetUnderwaterZone(zoneId)
	local base = if uwZone ~= nil and isFiniteNumber(uwZone.PlacementSeed) then uwZone.PlacementSeed else 1
	local offset = if isFiniteInteger(seedOffset) then seedOffset else 0
	return seedRng(base + offset)
end

-- Deterministic target layout for a dive zone. Same zone seed + offset always
-- yields identical ids/positions/depths/types; no live RNG state.
function Rules.GenerateTargets(zoneId: any, opts: any?): { any }
	if not Rules.IsDiveZone(zoneId) then
		return {}
	end
	local diveDef = DiveZones[zoneId]
	local uwZone = Rules.GetUnderwaterZone(zoneId)
	if uwZone == nil or type(uwZone.Center) ~= "table" then
		return {}
	end
	local settings = if type(opts) == "table" then opts else {}
	local seedOffset = if isFiniteInteger(settings.SeedOffset) then settings.SeedOffset else 0
	local count = if isFiniteInteger(settings.Count) then math.clamp(settings.Count, 1, 8) else diveDef.TargetCount
	local seed = computeSeed(zoneId, seedOffset)
	local state = seed

	local centerX = tonumber(uwZone.Center.X) or 0
	local centerZ = tonumber(uwZone.Center.Z) or 0
	local radius = math.max(1, tonumber(uwZone.Radius) or 1)
	local meanWater = Rules.MeanWaterLevel
	local minDepth = (tonumber(uwZone.MinDepth) or 1) + 1
	local maxBand = if uwZone.MaxDepth == math.huge then (tonumber(uwZone.TargetDepth) or minDepth) + 8 else math.min(uwZone.MaxDepth - 1, (tonumber(uwZone.TargetDepth) or (uwZone.MaxDepth - 1)) + 4)
	if maxBand < minDepth then
		maxBand = minDepth
	end
	local minSpacing = diveDef.MinTargetSpacing

	local function isPlaceable(x: number, z: number, placed: { any }): boolean
		if UnderwaterConfig ~= nil then
			if type(UnderwaterConfig.isInZoneBounds) == "function" and not UnderwaterConfig.isInZoneBounds(uwZone, x, z, 2) then
				return false
			end
			if type(UnderwaterConfig.isExcluded) == "function" then
				local excluded = UnderwaterConfig.isExcluded(x, z, 2)
				if excluded then
					return false
				end
			end
		end
		for _, other in ipairs(placed) do
			local dx = other.X - x
			local dz = other.Z - z
			if dx * dx + dz * dz < minSpacing * minSpacing then
				return false
			end
		end
		return true
	end

	local placed = {}
	local targets = {}
	local allowedTypes = diveDef.AllowedTypes
	for index = 1, count do
		local typeId = allowedTypes[((index - 1) % #allowedTypes) + 1]
		local x, z = centerX, centerZ
		local found = false
		for _ = 1, 400 do
			local stateAfterAngle, angleRoll = nextRng(state)
			local stateAfterDist, distRoll = nextRng(stateAfterAngle)
			state = stateAfterDist
			local angle = angleRoll * math.pi * 2
			local dist = math.sqrt(math.max(0, distRoll)) * radius * 0.82
			local candX = centerX + math.cos(angle) * dist
			local candZ = centerZ + math.sin(angle) * dist
			if isPlaceable(candX, candZ, placed) then
				x, z = candX, candZ
				found = true
				break
			end
		end
		if not found then
			-- Deterministic ring fallback guarantees TargetCount placements.
			local ringRadius = radius * 0.5
			local angle = ((index - 1) / count) * math.pi * 2
			x = centerX + math.cos(angle) * ringRadius
			z = centerZ + math.sin(angle) * ringRadius
		end
		local rDepth, depthRoll = nextRng(state)
		state = rDepth
		local depth = minDepth + depthRoll * (maxBand - minDepth)
		local y = meanWater - depth

		local species = nil
		local itemId = nil
		local typeDef = ObjectiveTypes[typeId]
		if typeId == "SpeciesScan" then
			local rSpecies, speciesRoll = nextRng(state)
			state = rSpecies
			local speciesList = if type(uwZone.Species) == "table" and #uwZone.Species > 0 then uwZone.Species else { "ReefFish" }
			local pick = math.clamp(math.floor(speciesRoll * #speciesList) + 1, 1, #speciesList)
			species = speciesList[pick]
		elseif typeDef ~= nil and typeDef.ItemReward == true then
			local rItem, itemRoll = nextRng(state)
			state = rItem
			local items = diveDef.ItemIds
			local pick = math.clamp(math.floor(itemRoll * #items) + 1, 1, #items)
			itemId = items[pick]
		end

		local target = {
			Id = string.format("%s_Survey_%02d", zoneId, index),
			Index = index,
			ZoneId = zoneId,
			Type = typeId,
			Name = string.format("%s_Survey_%02d_%s", zoneId, index, typeId),
			X = x,
			Y = y,
			Z = z,
			Depth = depth,
			Radius = diveDef.InteractRadius,
			Species = species,
			ItemId = itemId,
			Seed = seed,
		}
		table.freeze(target)
		table.insert(placed, { X = x, Z = z })
		table.insert(targets, target)
	end
	return table.freeze(targets)
end

function Rules.Layout(zoneId: any, opts: any?): any?
	if not Rules.IsDiveZone(zoneId) then
		return nil
	end
	local diveDef = DiveZones[zoneId]
	local settings = if type(opts) == "table" then opts else {}
	local seedOffset = if isFiniteInteger(settings.SeedOffset) then settings.SeedOffset else 0
	return {
		ZoneId = zoneId,
		DisplayName = diveDef.DisplayName,
		Seed = computeSeed(zoneId, seedOffset),
		SeedOffset = seedOffset,
		Targets = Rules.GenerateTargets(zoneId, opts),
	}
end

function Rules.GetTargetById(targets: any, targetId: any): any?
	if type(targets) ~= "table" or type(targetId) ~= "string" then
		return nil
	end
	for _, target in ipairs(targets) do
		if type(target) == "table" and target.Id == targetId then
			return target
		end
	end
	return nil
end

function Rules.CloneTarget(target: any): any?
	if type(target) ~= "table" then
		return nil
	end
	return {
		Id = target.Id,
		Index = target.Index,
		ZoneId = target.ZoneId,
		Type = target.Type,
		Name = target.Name,
		X = target.X,
		Y = target.Y,
		Z = target.Z,
		Depth = target.Depth,
		Radius = target.Radius,
		Species = target.Species,
		ItemId = target.ItemId,
		Seed = target.Seed,
	}
end

function Rules.GetObjectiveSummary(targets: any, completedSet: any?): any
	local summary = { Total = 0, Completed = 0, Remaining = 0, ByType = {} }
	if type(targets) ~= "table" then
		return summary
	end
	local completed = if type(completedSet) == "table" then completedSet else {}
	for _, target in ipairs(targets) do
		if type(target) == "table" and type(target.Id) == "string" then
			summary.Total += 1
			local isDone = completed[target.Id] == true
			if isDone then
				summary.Completed += 1
			end
			local typeKey = tostring(target.Type)
			local bucket = summary.ByType[typeKey]
			if bucket == nil then
				bucket = { Total = 0, Completed = 0 }
				summary.ByType[typeKey] = bucket
			end
			bucket.Total += 1
			if isDone then
				bucket.Completed += 1
			end
		end
	end
	summary.Remaining = summary.Total - summary.Completed
	return summary
end

-- Dive safety -----------------------------------------------------------------

function Rules.StartDive(playerId: any, zoneId: any, now: any): (boolean, any)
	if not isValidPlayerId(playerId) then
		return false, "InvalidPlayer"
	end
	if not Rules.IsDiveZone(zoneId) then
		return false, "InvalidZone"
	end
	if not isFiniteNumber(now) then
		return false, "InvalidTime"
	end
	return true, {
		PlayerId = playerId,
		ZoneId = zoneId,
		StartedAt = now,
		MaxSeconds = MaxDiveSeconds,
	}
end

local function invalidSafety(reason: string): any
	return {
		Valid = false,
		Status = "Invalid",
		Reason = reason,
		RemainingSeconds = 0,
		ElapsedSeconds = 0,
		Warning = false,
		Critical = false,
		Expired = false,
		ForceSurface = false,
		SelfRecover = false,
		Lethal = false,
		InZone = true,
		DepthOk = true,
	}
end

function Rules.EvaluateDive(dive: any, now: any, depth: any?, x: any?, z: any?): any
	if type(dive) ~= "table" or not Rules.IsDiveZone(dive.ZoneId) then
		return invalidSafety("InvalidDive")
	end
	if not isFiniteNumber(dive.StartedAt) or not isFiniteNumber(dive.MaxSeconds) or dive.MaxSeconds <= 0 then
		return invalidSafety("InvalidDive")
	end
	if not isFiniteNumber(now) then
		return invalidSafety("InvalidTime")
	end
	local uwZone = Rules.GetUnderwaterZone(dive.ZoneId)
	local elapsed = math.max(0, now - dive.StartedAt)
	local remaining = math.max(0, dive.MaxSeconds - elapsed)
	local expired = remaining <= 0

	local depthOk = true
	local tooDeep = false
	if depth ~= nil then
		if not isFiniteNumber(depth) or depth < -1 then
			return invalidSafety("InvalidDepth")
		end
		local hardLimit = if uwZone ~= nil and isFiniteNumber(uwZone.MaxDepth) then uwZone.MaxDepth + DepthTolerance else DeepHardDepth
		if depth > hardLimit then
			tooDeep = true
			depthOk = false
		end
	end

	local inZone = true
	if x ~= nil or z ~= nil then
		if not isFiniteNumber(x) or not isFiniteNumber(z) then
			return invalidSafety("InvalidPosition")
		end
		if uwZone ~= nil and UnderwaterConfig ~= nil and type(UnderwaterConfig.isInZoneBounds) == "function" then
			inZone = UnderwaterConfig.isInZoneBounds(uwZone, x, z, 5) == true
		end
	end

	local status = "Safe"
	local reason: string? = nil
	if expired then
		status = "Expired"
		reason = "DiveTimeExpired"
	elseif tooDeep then
		status = "TooDeep"
		reason = "TooDeep"
	elseif remaining <= CriticalRemainingSeconds then
		status = "Critical"
		reason = "DiveTimeCritical"
	elseif remaining <= WarningRemainingSeconds then
		status = "Warning"
		reason = "DiveTimeLow"
	elseif not inZone then
		status = "OutsideZone"
		reason = "OutsideSurveyZone"
	end
	local forceSurface = expired or tooDeep
	return {
		Valid = true,
		Status = status,
		Reason = reason,
		Message = SAFETY_MESSAGES[status] or "",
		RemainingSeconds = remaining,
		ElapsedSeconds = elapsed,
		Warning = status ~= "Safe",
		Critical = expired or tooDeep or remaining <= CriticalRemainingSeconds,
		Expired = expired,
		ForceSurface = forceSurface,
		SelfRecover = forceSurface,
		Lethal = false,
		InZone = inZone,
		DepthOk = depthOk,
	}
end

function Rules.GetSafetyMessage(status: any): string
	if type(status) == "string" then
		return SAFETY_MESSAGES[status] or ""
	end
	return ""
end

function Rules.SelectDiveZone(x: any, z: any): string?
	if not isFiniteNumber(x) or not isFiniteNumber(z) then
		return nil
	end
	local bestId = nil
	local bestDist = math.huge
	for _, zoneId in ipairs(DiveZoneOrder) do
		local uwZone = Rules.GetUnderwaterZone(zoneId)
		if uwZone ~= nil and type(uwZone.Center) == "table" then
			local dx = x - (tonumber(uwZone.Center.X) or 0)
			local dz = z - (tonumber(uwZone.Center.Z) or 0)
			local dist = math.sqrt(dx * dx + dz * dz)
			if dist <= DiveZones[zoneId].ApproachRadius and dist < bestDist then
				bestDist = dist
				bestId = zoneId
			end
		end
	end
	return bestId
end

function Rules.EvaluateShipSafety(zoneId: any, shipX: any, shipZ: any, shipSpeed: any, anchored: any): (boolean, string?)
	if not Rules.IsDiveZone(zoneId) then
		return false, "InvalidZone"
	end
	if not isFiniteNumber(shipX) or not isFiniteNumber(shipZ) then
		return false, "InvalidPosition"
	end
	local speed = if shipSpeed == nil then 0 else shipSpeed
	if not isFiniteNumber(speed) then
		return false, "InvalidSpeed"
	end
	local uwZone = Rules.GetUnderwaterZone(zoneId)
	if uwZone == nil or type(uwZone.Center) ~= "table" then
		return false, "InvalidZone"
	end
	local dx = shipX - (tonumber(uwZone.Center.X) or 0)
	local dz = shipZ - (tonumber(uwZone.Center.Z) or 0)
	local approach = DiveZones[zoneId].ApproachRadius
	if dx * dx + dz * dz > approach * approach then
		return false, "ShipOutsideApproachZone"
	end
	if anchored ~= true and speed > MaxShipSpeed then
		return false, "ShipUnderway"
	end
	return true, nil
end

function Rules.ValidateInteraction(request: any, target: any, context: any): (boolean, string?)
	if type(request) ~= "table" or type(target) ~= "table" or type(context) ~= "table" then
		return false, "InvalidRequest"
	end
	if not isNonEmptyString(target.Id, 64) or not Rules.IsDiveZone(target.ZoneId) then
		return false, "InvalidTarget"
	end
	if target.Type ~= nil and not Rules.IsObjectiveType(target.Type) then
		return false, "InvalidTarget"
	end
	if not isFiniteNumber(target.X) or not isFiniteNumber(target.Z) or not isFiniteNumber(target.Depth) then
		return false, "InvalidTarget"
	end
	local uwZone = Rules.GetUnderwaterZone(target.ZoneId)
	local diveDef = DiveZones[target.ZoneId]
	if uwZone ~= nil then
		local maxDepth = if isFiniteNumber(uwZone.MaxDepth) then uwZone.MaxDepth + DepthTolerance else math.huge
		if target.Depth < (tonumber(uwZone.MinDepth) or 0) - DepthTolerance or target.Depth > maxDepth then
			return false, "InvalidTarget"
		end
	end
	if context.Phase ~= InteractionPhase then
		return false, "InvalidPhase"
	end
	if not isNonEmptyString(context.SessionId, 64) then
		return false, "InvalidSession"
	end
	if context.ShipSafe ~= true then
		return false, "ShipNotSafe"
	end
	local completed = context.CompletedTargets
	if type(completed) ~= "table" then
		return false, "InvalidRequest"
	end
	if completed[target.Id] == true then
		return false, "AlreadyCompleted"
	end
	if not isFiniteNumber(context.Now) then
		return false, "InvalidTime"
	end
	if type(request.Dive) ~= "table" or request.Dive.ZoneId ~= target.ZoneId then
		return false, "WrongZone"
	end
	if not isFiniteNumber(request.PlayerDepth) or request.PlayerDepth < -1 then
		return false, "InvalidDepth"
	end
	if not isFiniteNumber(request.PlayerX) or not isFiniteNumber(request.PlayerZ) then
		return false, "InvalidPosition"
	end
	local safety = Rules.EvaluateDive(request.Dive, context.Now, request.PlayerDepth, request.PlayerX, request.PlayerZ)
	if safety.Valid ~= true then
		return false, tostring(safety.Reason or "InvalidDive")
	end
	if safety.Expired then
		return false, "DiveExpired"
	end
	if safety.ForceSurface then
		return false, tostring(safety.Reason or "TooDeep")
	end
	if not safety.InZone then
		return false, "OutsideZone"
	end
	local dx = request.PlayerX - target.X
	local dz = request.PlayerZ - target.Z
	local dy = request.PlayerDepth - target.Depth
	local radius = if isFiniteNumber(target.Radius) then target.Radius else diveDef.InteractRadius
	if (dx * dx + dz * dz + dy * dy) > radius * radius then
		return false, "OutOfRange"
	end
	return true, nil
end

-- Reward whitelist ------------------------------------------------------------

function Rules.ValidateReward(reward: any): (boolean, string?)
	if type(reward) ~= "table" then
		return false, "Reward must be a table."
	end
	local hasValue = false
	for key, value in pairs(reward) do
		if not RewardKeyAllowlist[key] then
			return false, "Reward key is not allowlisted: " .. tostring(key)
		end
		if key == "Marks" or key == "CaptainXP" then
			local maxValue = if key == "Marks" then MaxRewardMarks else MaxRewardXP
			if not isFiniteInteger(value) or value < 0 or value > maxValue then
				return false, "Reward amount is invalid for key: " .. tostring(key)
			end
			if value > 0 then
				hasValue = true
			end
		elseif key == "Items" then
			if type(value) ~= "table" then
				return false, "Reward Items must be a table."
			end
			local itemCount = 0
			for _, itemId in ipairs(value) do
				itemCount += 1
				if itemCount > MaxRewardItems then
					return false, "Too many reward items."
				end
				if not isNonEmptyString(itemId, 48) or Rules.GetRewardItem(itemId) == nil then
					return false, "Reward item is not allowlisted: " .. tostring(itemId)
				end
				hasValue = true
			end
		end
	end
	if not hasValue then
		return false, "Reward must grant at least one value."
	end
	return true, nil
end

function Rules.GetReward(target: any): any?
	if type(target) ~= "table" then
		return nil
	end
	local typeDef = ObjectiveTypes[target.Type]
	if typeDef == nil then
		return nil
	end
	local reward = {
		Marks = typeDef.Reward.Marks or 0,
		CaptainXP = typeDef.Reward.CaptainXP or 0,
		Items = {},
	}
	if typeDef.ItemReward == true and type(target.ItemId) == "string" and Rules.GetRewardItem(target.ItemId) ~= nil then
		reward.Items = { target.ItemId }
	end
	local ok = Rules.ValidateReward(reward)
	if not ok then
		return nil
	end
	return reward
end

function Rules.CompletionKey(sessionId: any, targetId: any): string?
	if not isNonEmptyString(sessionId, 64) or not isNonEmptyString(targetId, 64) then
		return nil
	end
	return sessionId .. ":" .. targetId
end

-- Strict client payload allowlist ---------------------------------------------
local RequestFields = { Action = true, ZoneId = true, TargetId = true }

function Rules.SanitizeRequest(payload: any): any?
	if type(payload) ~= "table" then
		return nil
	end
	for key in pairs(payload) do
		if not RequestFields[key] then
			return nil
		end
	end
	local action = payload.Action
	if action == "Interact" then
		if payload.ZoneId ~= nil then
			return nil
		end
		if not isNonEmptyString(payload.TargetId, 64) then
			return nil
		end
		return { Action = "Interact", TargetId = payload.TargetId }
	elseif action == "BeginDive" then
		if payload.TargetId ~= nil then
			return nil
		end
		if payload.ZoneId ~= nil and not Rules.IsDiveZone(payload.ZoneId) then
			return nil
		end
		return { Action = "BeginDive", ZoneId = payload.ZoneId }
	elseif action == "EndDive" or action == "State" then
		if payload.TargetId ~= nil or payload.ZoneId ~= nil then
			return nil
		end
		return { Action = action }
	end
	return nil
end

return table.freeze(Rules)
