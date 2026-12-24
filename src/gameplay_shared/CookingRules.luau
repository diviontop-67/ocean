--!strict
--[[
CookingRules - pure constants, phase/id guards, and snapshot/rejection builders
shared by CookingService and Lune tests. No Roblox services are touched here.
]]

local CookingRules = {}

CookingRules.StationId = "GalleyCooker"
CookingRules.CookSeconds = 30
CookingRules.GraceSeconds = 180
CookingRules.GraceRecheckSeconds = 5
CookingRules.RateLimitSeconds = 0.35
CookingRules.MaxIdLength = 64

CookingRules.ActivePhases = table.freeze({
	ActiveVoyage = true,
	MonsterEncounter = true,
})

CookingRules.Reasons = table.freeze({
	NotAtSea = "NotAtSea",
	TooFar = "TooFar",
	CookerBusy = "CookerBusy",
	FishNotFound = "FishNotFound",
	NotOwner = "NotOwner",
	NotReady = "NotReady",
	InvalidCook = "InvalidCook",
	InventoryFull = "InventoryFull",
	RateLimited = "RateLimited",
	StaleCook = "StaleCook",
})

function CookingRules.IsActivePhase(phase: any): boolean
	return type(phase) == "string" and CookingRules.ActivePhases[phase] == true
end

function CookingRules.IsValidId(value: any): boolean
	return type(value) == "string" and #value >= 1 and #value <= CookingRules.MaxIdLength
end

function CookingRules.IsReady(now: number, finishAt: number): boolean
	return type(now) == "number" and type(finishAt) == "number" and now >= finishAt
end

function CookingRules.IsGraceElapsed(now: number, finishAt: number): boolean
	return type(now) == "number" and type(finishAt) == "number" and now >= finishAt + CookingRules.GraceSeconds
end

function CookingRules.MakeCookId(ownerUserId: number, revision: number): string
	return string.format("cook_%s_%s", tostring(ownerUserId), tostring(revision))
end

function CookingRules.IdleSnapshot(revision: number, event: string?, extra: any?): any
	local snapshot: any = {
		State = "Idle",
		StationId = CookingRules.StationId,
		CookSeconds = CookingRules.CookSeconds,
		Revision = revision,
	}
	if event ~= nil then
		snapshot.Event = event
	end
	if type(extra) == "table" then
		for key, value in pairs(extra) do
			if value ~= nil then
				snapshot[key] = value
			end
		end
	end
	return snapshot
end

function CookingRules.CookSnapshot(state: string, cook: any, revision: number, event: string?, extra: any?): any
	local fish = cook.Fish or {}
	local snapshot: any = {
		State = state,
		CookId = cook.CookId,
		StationId = CookingRules.StationId,
		CookOwner = cook.OwnerUserId,
		CookOwnerName = tostring(cook.OwnerName or tostring(cook.OwnerUserId)),
		SpeciesId = tostring(fish.SpeciesId or "Unknown"),
		DisplayName = tostring(fish.DisplayName or fish.SpeciesId or "Fish"),
		FishRarity = tostring(fish.Rarity or "Common"),
		WeightKg = tonumber(fish.WeightKg) or 1,
		StartedAt = cook.StartedAt,
		FinishAt = cook.FinishAt,
		CookSeconds = CookingRules.CookSeconds,
		Revision = revision,
	}
	if event ~= nil then
		snapshot.Event = event
	end
	if type(extra) == "table" then
		for key, value in pairs(extra) do
			if value ~= nil then
				snapshot[key] = value
			end
		end
	end
	return snapshot
end

function CookingRules.Rejection(state: string, reason: string, cookId: string?, revision: number): any
	local payload: any = {
		Event = "Rejected",
		State = state,
		Reason = reason,
		Revision = revision,
	}
	if cookId ~= nil then
		payload.CookId = cookId
	end
	return payload
end

return table.freeze(CookingRules)
