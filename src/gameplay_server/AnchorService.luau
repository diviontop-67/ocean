--!strict
--[[
AnchorService - server-side anchor state machine (Raised/Lowering/Deployed/
Dragging/Raising) with speed checks, deployment timers and continuous anchor
load estimation.

Dragging is no longer a binary storm-name flag. Every heartbeat the service
estimates a continuous 0..1 load from wind (Workspace.GlobalWind), sea state
(Workspace.StormWeatherSeaState / preset fallback -> Hs) and ship speed /
current-relative flow, then runs a hysteresis + threshold persistence window
(high threshold must hold for HighPersistSeconds before Dragging latches; low
threshold must hold for LowPersistSeconds before returning to Deployed).
Published on ShipRoot: TT_AnchorState, TT_AnchorDeployed, TT_AnchorHolding,
TT_AnchorLoad, TT_AnchorLoadHigh. The existing stable speed-damping hold
(TT_AnchorHolding) and Raise/Lower validation are unchanged.

Pure helpers exported for Lune tests:
  AnchorService.computeAnchorLoad(input, config?)
  AnchorService.updateAnchorLoadState(state, rawLoad, dt, config?)
  AnchorService.seaStateHs(name)
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AnchorService = {}
AnchorService.__index = AnchorService

AnchorService.States = {
	Raised = "Raised",
	Lowering = "Lowering",
	Deployed = "Deployed",
	Dragging = "Dragging",
	Raising = "Raising",
}

AnchorService.LowerDuration = 2.0
AnchorService.RaiseDuration = 1.5
AnchorService.MaxLowerSpeed = 6.0

local SEA_STATE_HS = {
	small = 0.8,
	lull = 0.8,
	calm = 0.8,
	moderate = 1.8,
	rough = 3.2,
	veryrough = 5.2,
	huge = 7.2,
	veryhuge = 10.0,
	phenomenal = 14.0,
	extreme = 11.0,
}

local PRESET_TO_SEA_STATE = {
	calm = "Small",
	normal = "Rough",
	stormy = "VeryRough",
}

local DEFAULT_LOAD_CONFIG = {
	WindWeight = 0.34,
	WindScale = 55.0,
	SeaWeight = 0.42,
	SeaScale = 9.0,
	SpeedWeight = 0.42,
	SpeedScale = 14.0,
	CurrentWeight = 0.16,
	CurrentScale = 20.0,
	HighThreshold = 0.62,
	LowThreshold = 0.42,
	HighPersistSeconds = 0.5,
	LowPersistSeconds = 1.0,
	Smoothing = 2.5, -- 1/s exponential filter; <= 0 disables smoothing
}

AnchorService.DefaultLoadConfig = table.freeze(DEFAULT_LOAD_CONFIG)

local function safeNonNeg(value: any): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge or value < 0 then
		return 0
	end
	return value
end

local function safePositive(value: any, fallback: number): number
	local v = safeNonNeg(value)
	if v <= 0 then
		return fallback
	end
	return v
end

local function roundLoad(value: number): number
	return math.floor(math.clamp(value, 0, 1) * 1000 + 0.5) / 1000
end

local function normalizeKey(value: any): string?
	if type(value) ~= "string" then
		return nil
	end
	local key = string.lower(value)
	key = string.gsub(key, "[%s_%-]", "")
	if key == "" then
		return nil
	end
	return key
end

function AnchorService.seaStateHs(name: any): number
	local key = normalizeKey(name)
	if key == nil then
		return 0
	end
	if SEA_STATE_HS[key] ~= nil then
		return SEA_STATE_HS[key]
	end
	local mapped = PRESET_TO_SEA_STATE[key]
	if mapped ~= nil then
		return SEA_STATE_HS[string.lower(mapped)] or 0
	end
	return 0
end

-- Continuous 0..1 anchor load estimate. Inputs are all optional and
-- non-finite/negative values count as zero:
--   WindSpeed     horizontal wind magnitude (studs/s)
--   SeaState      sea-state or ocean-preset name (mapped to Hs)
--   SeaStateHs    explicit significant wave height (overrides SeaState)
--   ShipSpeed     water-relative / current-relative horizontal ship speed
--   CurrentSpeed  horizontal current speed
function AnchorService.computeAnchorLoad(input: any, config: any?): number
	if type(input) ~= "table" then
		return 0
	end
	local cfg = if type(config) == "table" then config else DEFAULT_LOAD_CONFIG
	local windSpeed = safeNonNeg(input.WindSpeed or input.windSpeed)
	local shipSpeed = safeNonNeg(input.ShipSpeed or input.shipSpeed)
	local currentSpeed = safeNonNeg(input.CurrentSpeed or input.currentSpeed)
	local hs = safeNonNeg(input.SeaStateHs or input.Hs)
	if hs <= 0 and input.SeaState ~= nil then
		hs = AnchorService.seaStateHs(input.SeaState)
	end
	local windTerm = math.clamp(windSpeed / safePositive(cfg.WindScale, DEFAULT_LOAD_CONFIG.WindScale), 0, 2) * safeNonNeg(cfg.WindWeight or DEFAULT_LOAD_CONFIG.WindWeight)
	local seaTerm = math.clamp(hs / safePositive(cfg.SeaScale, DEFAULT_LOAD_CONFIG.SeaScale), 0, 2) * safeNonNeg(cfg.SeaWeight or DEFAULT_LOAD_CONFIG.SeaWeight)
	local speedTerm = math.clamp(shipSpeed / safePositive(cfg.SpeedScale, DEFAULT_LOAD_CONFIG.SpeedScale), 0, 2) * safeNonNeg(cfg.SpeedWeight or DEFAULT_LOAD_CONFIG.SpeedWeight)
	local currentTerm = math.clamp(currentSpeed / safePositive(cfg.CurrentScale, DEFAULT_LOAD_CONFIG.CurrentScale), 0, 2) * safeNonNeg(cfg.CurrentWeight or DEFAULT_LOAD_CONFIG.CurrentWeight)
	return math.clamp(windTerm + seaTerm + speedTerm + currentTerm, 0, 1)
end

-- Advance the load latch: exponential smoothing of rawLoad plus asymmetric
-- hysteresis thresholds and persistence windows. Returns a fresh state table
-- { Smoothed, High, HighTimer, LowTimer }; never mutates the input.
function AnchorService.updateAnchorLoadState(state: any, rawLoad: any, dt: any, config: any?): any
	local cfg = if type(config) == "table" then config else DEFAULT_LOAD_CONFIG
	local raw = math.clamp(safeNonNeg(rawLoad), 0, 1)
	local step = 0
	if type(dt) == "number" and dt == dt and dt > 0 then
		step = math.min(dt, 0.5)
	end
	local prev = if type(state) == "table" then state else nil
	local smoothing = safeNonNeg(if cfg.Smoothing ~= nil then cfg.Smoothing else DEFAULT_LOAD_CONFIG.Smoothing)
	local smoothed: number
	if prev == nil or type(prev.Smoothed) ~= "number" then
		smoothed = raw
	elseif smoothing <= 0 or step <= 0 then
		smoothed = if smoothing <= 0 then raw else prev.Smoothed
	else
		local alpha = 1 - math.exp(-smoothing * step)
		smoothed = prev.Smoothed + (raw - prev.Smoothed) * alpha
	end

	local highThreshold = safeNonNeg(if cfg.HighThreshold ~= nil then cfg.HighThreshold else DEFAULT_LOAD_CONFIG.HighThreshold)
	local lowThreshold = safeNonNeg(if cfg.LowThreshold ~= nil then cfg.LowThreshold else DEFAULT_LOAD_CONFIG.LowThreshold)
	if lowThreshold > highThreshold then
		lowThreshold = highThreshold
	end
	local highPersist = safeNonNeg(if cfg.HighPersistSeconds ~= nil then cfg.HighPersistSeconds else DEFAULT_LOAD_CONFIG.HighPersistSeconds)
	local lowPersist = safeNonNeg(if cfg.LowPersistSeconds ~= nil then cfg.LowPersistSeconds else DEFAULT_LOAD_CONFIG.LowPersistSeconds)

	local wasHigh = prev ~= nil and prev.High == true
	local highTimer = if prev ~= nil and type(prev.HighTimer) == "number" then math.max(0, prev.HighTimer) else 0
	local lowTimer = if prev ~= nil and type(prev.LowTimer) == "number" then math.max(0, prev.LowTimer) else 0
	local isHigh = wasHigh

	if wasHigh then
		if smoothed <= lowThreshold then
			lowTimer += step
			if lowTimer >= lowPersist then
				isHigh = false
				lowTimer = 0
				highTimer = 0
			end
		else
			lowTimer = 0
		end
	else
		if smoothed >= highThreshold then
			highTimer += step
			if highTimer >= highPersist then
				isHigh = true
				highTimer = 0
				lowTimer = 0
			end
		else
			highTimer = 0
		end
	end

	return {
		Smoothed = smoothed,
		High = isHigh,
		HighTimer = highTimer,
		LowTimer = lowTimer,
	}
end

local function resetLatch(state: any, keepSmoothed: boolean): any
	local smoothed = if keepSmoothed and type(state) == "table" and type(state.Smoothed) == "number" then state.Smoothed else 0
	return { Smoothed = smoothed, High = false, HighTimer = 0, LowTimer = 0 }
end

function AnchorService.new(ctx: any)
	local self = setmetatable({}, AnchorService)
	self.Ctx = ctx
	self.Phase = "Raised"
	self.PhaseEndsAt = 0
	self.LastRequest = {}
	self.Connection = nil
	self.RaisedAtAttr = false
	self.LoadConfig = if ctx ~= nil and type(ctx.AnchorLoadConfig) == "table" then ctx.AnchorLoadConfig else DEFAULT_LOAD_CONFIG
	self.LoadState = resetLatch(nil, false)
	self.LastLoad = 0
	self.LastPublishedLoad = -1
	self.LastPublishedHigh = nil
	self.LastLoadInput = nil
	return self
end

function AnchorService:_getRoot(): BasePart?
	if self.Ctx ~= nil and self.Ctx.ServiceUtil ~= nil then
		local ok, root = pcall(function()
			return self.Ctx.ServiceUtil.getShipRoot()
		end)
		if ok then
			return root
		end
	end
	return nil
end

function AnchorService:_publish()
	local root = self:_getRoot()
	local moored = root ~= nil and root:GetAttribute("TT_Moored") == true
	local holdActive = self.Phase == "Deployed" or (moored and self.Phase == "Dragging")
	local load = roundLoad(self.LoadState.Smoothed)
	local loadHigh = self.LoadState.High == true
	if root ~= nil then
		pcall(function()
			root:SetAttribute("TT_AnchorDeployed", self.Phase == "Deployed" or self.Phase == "Dragging")
			root:SetAttribute("TT_AnchorHolding", holdActive)
			root:SetAttribute("TT_AnchorState", self.Phase)
			root:SetAttribute("TT_AnchorLoad", load)
			root:SetAttribute("TT_AnchorLoadHigh", loadHigh)
		end)
	end
	self.LastPublishedLoad = load
	self.LastPublishedHigh = loadHigh
	local sessionId = self.Ctx ~= nil and self.Ctx.Voyage ~= nil and self.Ctx.Voyage.SessionId or nil
	local crew = self.Ctx ~= nil and self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getCrewPlayersInSession(sessionId) or {}
	if self.Ctx ~= nil and self.Ctx.Remotes ~= nil and self.Ctx.Remotes.AnchorState ~= nil then
		for _, player in ipairs(crew) do
			pcall(function()
				self.Ctx.Remotes.AnchorState:FireClient(player, { State = self.Phase })
			end)
		end
	end
	if self.Ctx ~= nil and self.Ctx.ServiceUtil ~= nil then
		pcall(function()
			self.Ctx.ServiceUtil.setDebugAttribute("ShipAnchorState", self.Phase)
			self.Ctx.ServiceUtil.setDebugAttribute("ShipAnchorLoad", load)
			self.Ctx.ServiceUtil.setDebugAttribute("ShipAnchorLoadHigh", loadHigh)
		end)
	end
end

function AnchorService:_publishLoad()
	local load = roundLoad(self.LoadState.Smoothed)
	self.LastLoad = load
	local high = self.LoadState.High == true
	local changed = self.LastPublishedHigh ~= high or math.abs(load - self.LastPublishedLoad) >= 0.004
	if changed then
		self.LastPublishedLoad = load
		self.LastPublishedHigh = high
		local root = self:_getRoot()
		if root ~= nil then
			pcall(function()
				root:SetAttribute("TT_AnchorLoad", load)
				root:SetAttribute("TT_AnchorLoadHigh", high)
			end)
		end
		if self.Ctx ~= nil and self.Ctx.ServiceUtil ~= nil then
			pcall(function()
				self.Ctx.ServiceUtil.setDebugAttribute("ShipAnchorLoad", load)
				self.Ctx.ServiceUtil.setDebugAttribute("ShipAnchorLoadHigh", high)
			end)
		end
	end
end

function AnchorService:GetState(): string
	return self.Phase
end

function AnchorService:GetLoad(): number
	return roundLoad(self.LoadState.Smoothed)
end

function AnchorService:GetLoadHigh(): boolean
	return self.LoadState.High == true
end

function AnchorService:_shipSpeed(): number
	local root = self:_getRoot()
	if root == nil then
		return 0
	end
	local ok, vel = pcall(function()
		return root.AssemblyLinearVelocity
	end)
	if ok and typeof(vel) == "Vector3" then
		return Vector3.new(vel.X, 0, vel.Z).Magnitude
	end
	return 0
end

function AnchorService:_seaStateName(): string?
	local okSea, seaState = pcall(function()
		return Workspace:GetAttribute("StormWeatherSeaState")
	end)
	if okSea and type(seaState) == "string" and seaState ~= "" then
		return seaState
	end
	local okPreset, preset = pcall(function()
		return Workspace:GetAttribute("StormOceanPresetName")
	end)
	if okPreset and type(preset) == "string" then
		local mapped = PRESET_TO_SEA_STATE[string.lower(preset)]
		if mapped ~= nil then
			return mapped
		end
		return preset
	end
	return nil
end

function AnchorService:_readCurrentVector(): Vector3?
	local okWs, wsVal = pcall(function()
		return Workspace:GetAttribute("OceanCurrent")
	end)
	if okWs and typeof(wsVal) == "Vector3" then
		return wsVal
	end
	local okWs2, wsVal2 = pcall(function()
		return Workspace:GetAttribute("TT_OceanCurrent")
	end)
	if okWs2 and typeof(wsVal2) == "Vector3" then
		return wsVal2
	end
	local root = self:_getRoot()
	if root ~= nil then
		local okRoot, rootVal = pcall(function()
			return root:GetAttribute("TT_OceanCurrent")
		end)
		if okRoot and typeof(rootVal) == "Vector3" then
			return rootVal
		end
	end
	return nil
end

function AnchorService:_readLoadInput(): any
	local windSpeed = 0
	local okWind, wind = pcall(function()
		return Workspace:GetAttribute("GlobalWind")
	end)
	if okWind and typeof(wind) == "Vector3" then
		windSpeed = Vector3.new(wind.X, 0, wind.Z).Magnitude
	else
		local okGlobal, globalWind = pcall(function()
			return Workspace.GlobalWind
		end)
		if okGlobal and typeof(globalWind) == "Vector3" then
			windSpeed = Vector3.new(globalWind.X, 0, globalWind.Z).Magnitude
		end
	end
	local shipSpeed = 0
	local currentSpeed = 0
	local root = self:_getRoot()
	if root ~= nil then
		local okVel, vel = pcall(function()
			return root.AssemblyLinearVelocity
		end)
		if okVel and typeof(vel) == "Vector3" then
			local horizontal = Vector3.new(vel.X, 0, vel.Z)
			local current = self:_readCurrentVector()
			if current ~= nil then
				local currentHorizontal = Vector3.new(current.X, 0, current.Z)
				currentSpeed = currentHorizontal.Magnitude
				shipSpeed = (horizontal - currentHorizontal).Magnitude
			else
				shipSpeed = horizontal.Magnitude
			end
		end
	end
	return {
		WindSpeed = windSpeed,
		SeaState = self:_seaStateName(),
		ShipSpeed = shipSpeed,
		CurrentSpeed = currentSpeed,
	}
end

function AnchorService:_updateLoad(dt: number)
	local input = self:_readLoadInput()
	self.LastLoadInput = input
	local raw = AnchorService.computeAnchorLoad(input, self.LoadConfig)
	local active = self.Phase == "Deployed" or self.Phase == "Dragging"
	local root = self:_getRoot()
	local moored = root ~= nil and root:GetAttribute("TT_Moored") == true
	local nextState
	if active and not moored then
		nextState = AnchorService.updateAnchorLoadState(self.LoadState, raw, dt, self.LoadConfig)
	else
		-- Outside deployed states (or while moored) keep the smoothed estimate
		-- current but do not latch dragging.
		local tracked = AnchorService.updateAnchorLoadState(resetLatch(self.LoadState, true), raw, dt, self.LoadConfig)
		nextState = resetLatch(tracked, true)
	end
	self.LoadState = nextState
	self:_publishLoad()
end

function AnchorService:RequestToggle(player: Player?): (boolean, string)
	if player ~= nil then
		if self.Ctx == nil or self.Ctx.ServiceUtil == nil or self.Ctx.ServiceUtil.getPlayerSessionId(player) == nil then
			return false, "NoActiveVoyage"
		end
		local now = os.clock()
		if now - (self.LastRequest[player] or 0) < 0.6 then
			return false, "Cooldown"
		end
		self.LastRequest[player] = now
	end
	if self.Phase == "Raised" then
		local speed = self._shipSpeed(self)
		if speed > AnchorService.MaxLowerSpeed then
			return false, "ShipMovingTooFast"
		end
		self.Phase = "Lowering"
		self.PhaseEndsAt = os.clock() + AnchorService.LowerDuration
		self.LoadState = resetLatch(self.LoadState, true)
		self:_publish()
		if self.Ctx ~= nil and self.Ctx.AudioEvent ~= nil then
			pcall(self.Ctx.AudioEvent, "Ship.Anchor.Lower")
		end
		return true, "Lowering"
	elseif self.Phase == "Deployed" or self.Phase == "Dragging" then
		self.Phase = "Raising"
		self.PhaseEndsAt = os.clock() + AnchorService.RaiseDuration
		self.LoadState = resetLatch(self.LoadState, true)
		self:_publish()
		if self.Ctx ~= nil and self.Ctx.AudioEvent ~= nil then
			pcall(self.Ctx.AudioEvent, "Ship.Anchor.Raise")
		end
		return true, "Raising"
	end
	return false, "Busy"
end

function AnchorService:SetState(state: string): boolean
	if AnchorService.States[state] == nil then
		return false
	end
	self.Phase = state
	self.PhaseEndsAt = 0
	if state == "Dragging" then
		self.LoadState.High = true
		self.LoadState.HighTimer = 0
		self.LoadState.LowTimer = 0
	else
		self.LoadState = resetLatch(self.LoadState, true)
	end
	self:_publish()
	return true
end

function AnchorService:Step(dt: number?)
	local now = os.clock()
	local stepDt = if type(dt) == "number" and dt == dt and dt > 0 then math.min(dt, 0.25) else 0.1
	self:_updateLoad(stepDt)
	if self.Phase == "Lowering" then
		if now >= self.PhaseEndsAt then
			self.Phase = "Deployed"
			self.LoadState = resetLatch(self.LoadState, true)
			self:_publish()
		end
	elseif self.Phase == "Raising" then
		if now >= self.PhaseEndsAt then
			self.Phase = "Raised"
			self.LoadState = resetLatch(self.LoadState, true)
			self:_publish()
		end
	elseif self.Phase == "Deployed" or self.Phase == "Dragging" then
		local root = self:_getRoot()
		if root ~= nil and root:GetAttribute("TT_Moored") == true then
			if self.Phase ~= "Deployed" then
				self.Phase = "Deployed"
				self:_publish()
			end
			return
		end
		if self.LoadState.High and self.Phase ~= "Dragging" then
			self.Phase = "Dragging"
			self:_publish()
		elseif not self.LoadState.High and self.Phase ~= "Deployed" then
			self.Phase = "Deployed"
			self:_publish()
		end
	end
end

function AnchorService:ResetForVoyage()
	self.Phase = "Raised"
	self.PhaseEndsAt = 0
	self.LoadState = resetLatch(nil, false)
	self.LastLoad = 0
	self.LastPublishedLoad = -1
	self.LastPublishedHigh = nil
	self:_publish()
end

function AnchorService:Start()
	if self.Connection ~= nil then
		return
	end
	if self.Ctx ~= nil and self.Ctx.Remotes ~= nil and self.Ctx.Remotes.AnchorRequest ~= nil then
		self.Ctx.Remotes.AnchorRequest.OnServerEvent:Connect(function(player, action)
			if type(action) ~= "string" or (action ~= "Toggle" and action ~= "Lower" and action ~= "Raise") then
				return
			end
			pcall(function()
				local phase = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase or "AwaitingValidatedPlayers"
				if phase ~= "ActiveVoyage" and phase ~= "MonsterEncounter" then
					return
				end
				if self.Ctx.Stations ~= nil and type(self.Ctx.Stations.IsNearStation) == "function" and not self.Ctx.Stations:IsNearStation(player, "AnchorWindlass") then
					return
				end
				if action == "Lower" and self.Phase == "Deployed" then
					return
				end
				if action == "Raise" and self.Phase == "Raised" then
					return
				end
				self:RequestToggle(player)
			end)
		end)
	end
	self.Connection = RunService.Heartbeat:Connect(function(dt)
		self:Step(dt)
	end)
	self:_publish()
end

function AnchorService:Stop()
	if self.Connection ~= nil then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
end

function AnchorService:RemovePlayer(player: Player)
	self.LastRequest[player] = nil
end

return AnchorService
