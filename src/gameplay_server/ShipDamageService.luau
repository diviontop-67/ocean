--!strict
--[[
ShipDamageService - server-authoritative hull health, leaks and bilge water.
Repairs patch leaks; bilge pump removes accumulated water; sustained flooding or
zero hull triggers the ship-loss rescue outcome once per voyage.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ShipDamageService = {}
ShipDamageService.__index = ShipDamageService

local VALID_ZONES = {
	BowPort = true,
	BowStarboard = true,
	MidPort = true,
	MidStarboard = true,
	AftPort = true,
	AftStarboard = true,
}

function ShipDamageService.new(ctx: any)
	local self = setmetatable({}, ShipDamageService)
	self.Ctx = ctx
	self.State = { HullHealth = 100, BilgeWater = 0, Leaks = {} }
	self.MaxHull = 100
	self.LostFired = false
	self.CriticalSince = nil
	self.PublishAccum = 0
	self.Dirty = true
	self.LastPublished = ""
	self.Connection = nil
	self.RepairPulseToken = 0
	self.RepairActive = false
	return self
end

function ShipDamageService:ResetForVoyage()
	self.RepairPulseToken = (self.RepairPulseToken or 0) + 1
	self:_setRepairActive(false)
	self.State = { HullHealth = self.MaxHull, BilgeWater = 0, Leaks = {} }
	self.LostFired = false
	self.CriticalSince = nil
	self.Dirty = true
	self:_publish()
end

-- Server-authoritative repair activity for ShipPropRigController's repair-box
-- lid. Each successful repair pulses the flag briefly; token prevents an older
-- delayed clear from cancelling a newer repair pulse.
function ShipDamageService:_setRepairActive(active: boolean)
	self.RepairActive = active == true
	local root = nil
	if self.Ctx ~= nil and self.Ctx.ServiceUtil ~= nil and type(self.Ctx.ServiceUtil.getShipRoot) == "function" then
		local okRoot, resolved = pcall(self.Ctx.ServiceUtil.getShipRoot)
		if okRoot then
			root = resolved
		end
	end
	if root ~= nil then
		pcall(function()
			root:SetAttribute("TT_RepairActive", self.RepairActive)
			root:SetAttribute("ShipRepairing", self.RepairActive)
		end)
	end
	if self.Ctx ~= nil and self.Ctx.ServiceUtil ~= nil and type(self.Ctx.ServiceUtil.setDebugAttribute) == "function" then
		pcall(self.Ctx.ServiceUtil.setDebugAttribute, "ShipRepairing", self.RepairActive)
	end
end

function ShipDamageService:_pulseRepairActive()
	self.RepairPulseToken = (self.RepairPulseToken or 0) + 1
	local token = self.RepairPulseToken
	self:_setRepairActive(true)
	if type(task) == "table" and type(task.delay) == "function" then
		task.delay(1.25, function()
			if self.RepairPulseToken ~= token then
				return
			end
			self:_setRepairActive(false)
		end)
	else
		self:_setRepairActive(false)
	end
end

function ShipDamageService:IsCritical(): boolean
	return self.State.HullHealth <= 25 or self.State.BilgeWater >= 70
end

function ShipDamageService:GetLeakList()
	local out = {}
	for zoneId, leak in pairs(self.State.Leaks) do
		table.insert(out, { ZoneId = zoneId, Severity = leak.Severity, IsPatched = leak.IsPatched == true })
	end
	table.sort(out, function(a, b)
		return a.Severity > b.Severity
	end)
	return out
end

function ShipDamageService:_publish()
	local payload = {
		HullHealth = math.floor(self.State.HullHealth + 0.5),
		BilgeWater = math.floor(self.State.BilgeWater + 0.5),
		Leaks = self:GetLeakList(),
		Critical = self:IsCritical(),
	}
	local key = tostring(payload.HullHealth) .. ":" .. tostring(payload.BilgeWater) .. ":" .. tostring(#payload.Leaks)
	if key == self.LastPublished and not self.Dirty then
		return
	end
	self.LastPublished = key
	self.Dirty = false
	local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getShipRoot() or nil
	if root ~= nil then
		pcall(function()
			root:SetAttribute("ShipHullHealth", payload.HullHealth)
			root:SetAttribute("ShipBilgeWater", payload.BilgeWater)
			root:SetAttribute("ShipLeakCount", #payload.Leaks)
			root:SetAttribute("ShipCritical", payload.Critical)
		end)
	end
	local sessionId = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.SessionId or nil
	local crew = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getCrewPlayersInSession(sessionId) or {}
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.ShipCondition ~= nil then
		for _, player in ipairs(crew) do
			pcall(function()
				self.Ctx.Remotes.ShipCondition:FireClient(player, payload)
			end)
		end
	end
	if self.Ctx.ServiceUtil ~= nil then
		self.Ctx.ServiceUtil.setDebugAttribute("ShipConditionHull", payload.HullHealth)
		self.Ctx.ServiceUtil.setDebugAttribute("ShipConditionBilge", payload.BilgeWater)
		self.Ctx.ServiceUtil.setDebugAttribute("ShipConditionLeaks", #payload.Leaks)
	end
end

function ShipDamageService:AddLeak(zoneId: string, severity: number): boolean
	if not VALID_ZONES[zoneId] then
		return false
	end
	local add = math.clamp(tonumber(severity) or 0, 0, 1)
	if add <= 0 then
		return false
	end
	local zone = self.State.Leaks[zoneId] or { Severity = 0, IsPatched = false }
	zone.Severity = math.clamp(zone.Severity + add, 0, 1)
	zone.IsPatched = false
	self.State.Leaks[zoneId] = zone
	self.Dirty = true
	self:_publish()
	if self.Ctx.AudioEvent ~= nil then
		pcall(self.Ctx.AudioEvent, "Ship.Hull.Leak")
	end
	return true
end

function ShipDamageService:RepairLeak(zoneId: string, amount: number): boolean
	local zone = self.State.Leaks[zoneId]
	if zone == nil then
		return false
	end
	local reduce = math.clamp(tonumber(amount) or 0, 0, 1)
	zone.Severity = math.max(0, zone.Severity - reduce)
	if zone.Severity <= 0.05 then
		zone.Severity = 0
		zone.IsPatched = true
	end
	self.Dirty = true
	self:_publish()
	if reduce > 0 then
		self:_pulseRepairActive()
	end
	if self.Ctx.AudioEvent ~= nil then
		pcall(self.Ctx.AudioEvent, "Ship.Repair")
	end
	return true
end

function ShipDamageService:RepairWorstLeak(amount: number): string?
	return self:RepairWorstLeakForSide(nil, amount)
end

function ShipDamageService:RepairWorstLeakForSide(side: string?, amount: number): string?
	local wantSuffix = if side == "Port" then "Port" elseif side == "Starboard" then "Starboard" else nil
	local bestId, bestSeverity = nil, 0
	for zoneId, leak in pairs(self.State.Leaks) do
		if leak.IsPatched ~= true and leak.Severity > bestSeverity then
			if wantSuffix == nil or string.sub(zoneId, -#wantSuffix) == wantSuffix then
				bestId, bestSeverity = zoneId, leak.Severity
			end
		end
	end
	if bestId == nil then
		return nil
	end
	self:RepairLeak(bestId, amount)
	return bestId
end

--- Add bilge water (server-only; clamped 0..100). Used by deck downflood.
-- Publishes the existing condition snapshot without touching hull damage.
function ShipDamageService:AddBilgeWater(amount: number): number
	local add = tonumber(amount) or 0
	if add ~= add or add <= 0 then
		return 0
	end
	local before = self.State.BilgeWater
	local after = math.clamp(before + add, 0, 100)
	local added = after - before
	if added <= 0 then
		return 0
	end
	self.State.BilgeWater = after
	self.Dirty = true
	self:_publish()
	return added
end

function ShipDamageService:PumpBurst(amount: number): number
	local removed = math.clamp(tonumber(amount) or 6, 0, 40)
	local before = self.State.BilgeWater
	self.State.BilgeWater = math.max(0, before - removed)
	self.Dirty = true
	self:_publish()
	if self.Ctx.AudioEvent ~= nil then
		pcall(self.Ctx.AudioEvent, "Ship.BilgePump")
	end
	return before - self.State.BilgeWater
end

function ShipDamageService:TakeDamage(amount: number, zoneId: string?, leakSeverity: number?): ()
	local damage = math.max(0, tonumber(amount) or 0)
	if damage <= 0 then
		return
	end
	-- Hull Reinforcement refit modestly reduces incoming damage.
	local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getShipRoot() or nil
	local refitLevel = 0
	if root ~= nil then
		refitLevel = math.clamp(math.floor(tonumber(root:GetAttribute("Refit_HullLevel")) or 0), 0, 3)
	end
	local reduction = 1 - refitLevel * 0.08
	self.State.HullHealth = math.clamp(self.State.HullHealth - damage * reduction, 0, self.MaxHull)
	if zoneId ~= nil then
		self:AddLeak(zoneId, (tonumber(leakSeverity) or 0.4) * (1 - refitLevel * 0.08))
	end
	self.Dirty = true
	self:_publish()
	if self.Ctx.Tutorial ~= nil and next(self.State.Leaks) ~= nil then
		pcall(function()
			local sessionId = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.SessionId or nil
			for _, player in ipairs(self.Ctx.ServiceUtil.getCrewPlayersInSession(sessionId)) do
				self.Ctx.Tutorial:Show(player, "Repair")
			end
		end)
	end
	if self.State.HullHealth <= 0 then
		-- Sustained critical window (handled in Step) gives the crew a fair
		-- warning/recovery beat before rescue rather than instant sinking.
		self.Dirty = true
		self:_publish()
	end
end

function ShipDamageService:_triggerLost(reason: string)
	if self.LostFired then
		return
	end
	self.LostFired = true
	if self.Ctx.onShipLost ~= nil then
		pcall(self.Ctx.onShipLost, reason)
	end
end

function ShipDamageService:Step(dt: number)
	local phase = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase or "AwaitingValidatedPlayers"
	if phase ~= "ActiveVoyage" and phase ~= "MonsterEncounter" and phase ~= "ReturningToTunnel" then
		self.CriticalSince = nil
		return
	end
	local safeDt = math.clamp(tonumber(dt) or 0, 0, 0.5)
	local inflow = 0
	for _, leak in pairs(self.State.Leaks) do
		if leak.IsPatched ~= true then
			inflow += math.max(0, leak.Severity) * 1.2
		end
	end
	if inflow > 0 then
		self.State.BilgeWater = math.clamp(self.State.BilgeWater + inflow * safeDt, 0, 100)
		self.Dirty = true
	end
	local hullCritical = self.State.HullHealth <= 0
	local bilgeCritical = self.State.BilgeWater >= 100
	if hullCritical or bilgeCritical then
		if self.CriticalSince == nil then
			self.CriticalSince = Workspace:GetServerTimeNow()
		elseif Workspace:GetServerTimeNow() - self.CriticalSince >= 4 then
			self:_triggerLost(if hullCritical then "HullFailure" else "Flooded")
		end
	else
		self.CriticalSince = nil
	end
end

function ShipDamageService:Start()
	if self.Connection ~= nil then
		return
	end
	self.Connection = RunService.Heartbeat:Connect(function(dt)
		self:Step(dt)
		self.PublishAccum += math.clamp(dt, 0, 0.5)
		if self.PublishAccum >= 0.25 then
			self.PublishAccum = 0
			self:_publish()
		end
	end)
	self:_publish()
end

function ShipDamageService:Stop()
	self.RepairPulseToken = (self.RepairPulseToken or 0) + 1
	self:_setRepairActive(false)
	if self.Connection ~= nil then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
end

return ShipDamageService
