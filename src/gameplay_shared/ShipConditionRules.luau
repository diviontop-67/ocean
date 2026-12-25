--!strict
--[[
ShipConditionRules - pure derivation of readable hull / leak / bilge / deck
condition state from the existing ShipDamageService snapshot. Shared by the
server publisher, HUD status strip and Ship Systems panel so presentation and
server attributes never disagree. No services or Instances.
]]

local ShipConditionRules = {}

ShipConditionRules.HullThresholds = {
	Breached = 25,
	Strained = 50,
	Damaged = 75,
}

ShipConditionRules.BilgeThresholds = {
	Dry = 10,
	Low = 40,
	Rising = 70,
	Overflow = 100,
}

ShipConditionRules.ZoneLabels = {
	BowPort = "bow port",
	BowStarboard = "bow starboard",
	MidPort = "mid port",
	MidStarboard = "mid starboard",
	AftPort = "aft port",
	AftStarboard = "aft starboard",
}

local function finite(value: any, fallback: number): number
	local n = tonumber(value)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return fallback
	end
	return n
end

local function zoneLabel(zoneId: any): string
	if type(zoneId) ~= "string" or zoneId == "" then
		return "hull"
	end
	return ShipConditionRules.ZoneLabels[zoneId] or zoneId
end

local function sideOfZone(zoneId: any): string?
	if type(zoneId) ~= "string" then
		return nil
	end
	if string.sub(zoneId, -4) == "Port" then
		return "Port"
	end
	if string.sub(zoneId, -9) == "Starboard" then
		return "Starboard"
	end
	return nil
end

function ShipConditionRules.ZoneLabel(zoneId: string?): string
	return zoneLabel(zoneId)
end

function ShipConditionRules.RepairPointFor(zoneId: string?): string?
	local side = sideOfZone(zoneId)
	if side == "Port" then
		return "RepairPointPort"
	end
	if side == "Starboard" then
		return "RepairPointStarboard"
	end
	return nil
end

function ShipConditionRules.HullState(hull: any): string
	local h = math.clamp(finite(hull, 100), 0, 100)
	if h <= 0 then
		return "Foundering"
	elseif h <= ShipConditionRules.HullThresholds.Breached then
		return "Breached"
	elseif h <= ShipConditionRules.HullThresholds.Strained then
		return "Strained"
	elseif h <= ShipConditionRules.HullThresholds.Damaged then
		return "Damaged"
	end
	return "Intact"
end

function ShipConditionRules.BilgeState(bilge: any): string
	local b = math.clamp(finite(bilge, 0), 0, 100)
	if b < ShipConditionRules.BilgeThresholds.Dry then
		return "Dry"
	elseif b < ShipConditionRules.BilgeThresholds.Low then
		return "Low"
	elseif b < ShipConditionRules.BilgeThresholds.Rising then
		return "Rising"
	elseif b < ShipConditionRules.BilgeThresholds.Overflow then
		return "Flooding"
	end
	return "Overflow"
end

--- Matches existing critical thresholds (hull <= 25 or bilge >= 70).
function ShipConditionRules.IsCritical(hull: any, bilge: any): boolean
	local h = math.clamp(finite(hull, 100), 0, 100)
	local b = math.clamp(finite(bilge, 0), 0, 100)
	return h <= ShipConditionRules.HullThresholds.Breached or b >= ShipConditionRules.BilgeThresholds.Rising
end

--- Accepts either the remote array payload (Leaks = { { ZoneId, Severity, IsPatched } })
--- or the server map (Leaks = { MidPort = { Severity, IsPatched } }).
function ShipConditionRules.LeakSummary(leaks: any): any
	local total = 0
	local patchedCount = 0
	local worstSeverity = 0
	local worstZone: string? = nil
	local unpatched: { string } = {}
	local portAffected = false
	local starboardAffected = false
	if type(leaks) == "table" then
		for key, leak in pairs(leaks) do
			if type(leak) == "table" then
				local zoneId = if type(leak.ZoneId) == "string" then leak.ZoneId else tostring(key)
				local severity = math.clamp(finite(leak.Severity, 0), 0, 1)
				local isPatched = leak.IsPatched == true or severity <= 0.05
				total += 1
				if isPatched then
					patchedCount += 1
				else
					table.insert(unpatched, zoneId)
					if severity > worstSeverity then
						worstSeverity = severity
						worstZone = zoneId
					end
					local side = sideOfZone(zoneId)
					if side == "Port" then
						portAffected = true
					elseif side == "Starboard" then
						starboardAffected = true
					end
				end
			end
		end
	end
	table.sort(unpatched)
	local labels = {}
	for i, zoneId in ipairs(unpatched) do
		labels[i] = zoneLabel(zoneId)
	end
	return {
		Total = total,
		Unpatched = unpatched,
		UnpatchedCount = #unpatched,
		PatchedCount = patchedCount,
		WorstSeverity = worstSeverity,
		WorstZone = worstZone,
		PortAffected = portAffected,
		StarboardAffected = starboardAffected,
		ZoneText = table.concat(labels, ", "),
	}
end

function ShipConditionRules.RepairPrompt(leaks: any): string?
	local summary = ShipConditionRules.LeakSummary(leaks)
	if summary.UnpatchedCount <= 0 then
		return nil
	end
	local where: string
	if summary.PortAffected and summary.StarboardAffected then
		where = "port or starboard repair point"
	elseif summary.PortAffected then
		where = "port repair point"
	elseif summary.StarboardAffected then
		where = "starboard repair point"
	else
		where = "repair point"
	end
	return string.format("Leak at %s — patch at the %s (or SHIP SYSTEMS), then pump the bilge.", summary.ZoneText, where)
end

function ShipConditionRules.RepairHint(condition: any): string?
	local cond = if type(condition) == "table" then condition else {}
	local hull = finite(cond.HullHealth, 100)
	local bilge = finite(cond.BilgeWater, 0)
	local leakPrompt = ShipConditionRules.RepairPrompt(cond.Leaks)
	if leakPrompt ~= nil then
		return leakPrompt
	end
	if bilge >= ShipConditionRules.BilgeThresholds.Dry then
		if ShipConditionRules.IsCritical(hull, bilge) then
			return "Bilge flooding — pump the bilge immediately (BILGE PUMP or SHIP SYSTEMS)."
		end
		return "No open leaks — pump the bilge (BILGE PUMP or SHIP SYSTEMS)."
	end
	if bilge > 0 then
		return "Minor water in the bilge — pump when convenient."
	end
	if hull <= 0 then
		return "Hull breached — ship loss imminent."
	end
	return nil
end

function ShipConditionRules.DeckStatus(hatchSecured: any, bilge: any): any
	local secured = hatchSecured == true
	local b = math.clamp(finite(bilge, 0), 0, 100)
	local highRisk = (not secured) and b >= ShipConditionRules.BilgeThresholds.Low
	local text: string
	if secured then
		text = "Hatch SECURED — no downflooding."
	elseif highRisk then
		text = "Hatch OPEN with water aboard — downflooding risk! Secure it."
	else
		text = "Hatch OPEN — secure it before heavy seas."
	end
	return {
		HatchSecured = secured,
		Risk = not secured,
		HighRisk = highRisk,
		Text = text,
	}
end

--- Full presentation snapshot. Extra keys are additive; existing payload keys
--- (HullHealth, BilgeWater, Leaks, Critical) are preserved by the publisher.
function ShipConditionRules.Summarize(condition: any): any
	local cond = if type(condition) == "table" then condition else {}
	local hull = math.clamp(finite(cond.HullHealth, 100), 0, 100)
	local bilge = math.clamp(finite(cond.BilgeWater, 0), 0, 100)
	local hullState = ShipConditionRules.HullState(hull)
	local bilgeState = ShipConditionRules.BilgeState(bilge)
	local leaks = ShipConditionRules.LeakSummary(cond.Leaks)
	local critical = ShipConditionRules.IsCritical(hull, bilge)
	local hatchSecured = cond.HatchesSecured == true or cond.DeckHatchSecured == true or cond.HatchSecured == true
	local deck = ShipConditionRules.DeckStatus(hatchSecured, bilge)
	local hullText = string.format("HULL %d%s", math.floor(hull + 0.5), if hullState == "Intact" then "" else " " .. string.upper(hullState))
	local bilgeText = string.format("BILGE %d%s", math.floor(bilge + 0.5), if bilgeState == "Dry" then "" else " " .. string.upper(bilgeState))
	return {
		HullHealth = math.floor(hull + 0.5),
		BilgeWater = math.floor(bilge + 0.5),
		HullState = hullState,
		BilgeState = bilgeState,
		Critical = critical,
		UnpatchedCount = leaks.UnpatchedCount,
		PatchedCount = leaks.PatchedCount,
		UnpatchedZones = leaks.Unpatched,
		ZoneText = leaks.ZoneText,
		WorstZone = leaks.WorstZone,
		PortAffected = leaks.PortAffected,
		StarboardAffected = leaks.StarboardAffected,
		RepairHint = ShipConditionRules.RepairHint(cond),
		HatchesSecured = hatchSecured,
		DeckRisk = deck.Risk,
		DeckHighRisk = deck.HighRisk,
		DeckText = deck.Text,
		StatusText = hullText .. " · " .. bilgeText,
	}
end

return table.freeze({
	HullThresholds = table.freeze(ShipConditionRules.HullThresholds),
	BilgeThresholds = table.freeze(ShipConditionRules.BilgeThresholds),
	ZoneLabels = table.freeze(ShipConditionRules.ZoneLabels),
	ZoneLabel = ShipConditionRules.ZoneLabel,
	RepairPointFor = ShipConditionRules.RepairPointFor,
	HullState = ShipConditionRules.HullState,
	BilgeState = ShipConditionRules.BilgeState,
	IsCritical = ShipConditionRules.IsCritical,
	LeakSummary = ShipConditionRules.LeakSummary,
	RepairPrompt = ShipConditionRules.RepairPrompt,
	RepairHint = ShipConditionRules.RepairHint,
	DeckStatus = ShipConditionRules.DeckStatus,
	Summarize = ShipConditionRules.Summarize,
})
