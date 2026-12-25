--!nonstrict
--[[
SeaStateController - shared deterministic sea-state transitions + rare
wave-set escalation for the storm ocean.

API:
  SeaStateController.setState(name, duration?, startTime?)
  SeaStateController.getCurrent()
  SeaStateController.getStateName()
  SeaStateController.getTargetStateName()
  SeaStateController.getStateAt(now?)       -- pure snapshot at shared time
  SeaStateController.update(now?) / step(now?)
  SeaStateController.getTransitionInfo()
  SeaStateController.getEscalationAt(now?)  -- rare long-swell set envelope
  SeaStateController.triggerRareSet(opts?)
  SeaStateController.clearRareSet()
  SeaStateController.setEscalationConfig(opts)
  SeaStateController.getEscalationConfig()
  SeaStateController.setWindSeaScale(scale, duration?)  -- transient 0..1.5 WindSea+Chop scale
  SeaStateController.clearWindSeaScale(duration?)       -- smooth back to 1.0
  SeaStateController.getWindSeaScale(now?)              -- pure effective scale at time
  SeaStateController.getWindSeaScaleTarget()
  SeaStateController.setClock(fn)           -- deterministic tests
  SeaStateController.setProfiles(table)     -- Lune / explicit injection
  SeaStateController.defaultDuration(from, to)

State transitions are anchored to a shared-clock timestamp (quantised to
0.05 s) and interpolated analytically, so server and clients evaluating the
same shared time get identical multipliers.  Component phases/wavelengths
never change here; only layer amplitudes/foam/steepness multipliers move.
The transient wind-sea scale multiplies only the WindSea and Chop profile
values (long/cross swell amplitudes and all phases stay untouched) and
composes multiplicatively with the active state transition.
]]

local SeaStateController = {}

local DEFAULT_STATE = "VeryRough"
local STATE_QUANTUM = 0.05

local TRANSITION_KEYS = {
	"LongSwell",
	"CrossSwell",
	"WindSea",
	"Chop",
	"Foam",
	"BreakThreshold",
	"WindMultiplier",
	"SteepnessBudget",
	"MaxComponentSteepness",
}

local ORDER = { "Small", "Moderate", "Rough", "VeryRough", "Huge", "VeryHuge", "Phenomenal" }
local ORDER_INDEX = {}
for i = 1, #ORDER do
	ORDER_INDEX[ORDER[i]] = i
end

local ALIASES = {
	small = "Small",
	slight = "Small",
	moderate = "Moderate",
	rough = "Rough",
	strong = "Rough",
	veryrough = "VeryRough",
	very_rough = "VeryRough",
	very_rough_ = "VeryRough",
	["very rough"] = "VeryRough",
	huge = "Huge",
	high = "Huge",
	veryhuge = "VeryHuge",
	very_huge = "VeryHuge",
	["very huge"] = "VeryHuge",
	very_high = "VeryHuge",
	phenomenal = "Phenomenal",
}

-- Guide transition durations (seconds) for adjacent upward steps; broad/squall
-- jumps use 6-12 s; downward easing uses 18-30 s.
local ADJACENT_UP = {
	Moderate = 20,
	Rough = 24,
	VeryRough = 28,
	Huge = 30,
	VeryHuge = 38,
	Phenomenal = 44,
}

local Profiles = nil
local clockFn = nil

if script ~= nil and script.Parent ~= nil then
	pcall(function()
		local mod = require(script.Parent:WaitForChild("SeaStateProfiles", 2))
		if type(mod) == "table" then
			Profiles = mod
		end
	end)
end

local function resolveClock()
	if clockFn ~= nil then
		local ok, v = pcall(clockFn)
		if ok and type(v) == "number" and v == v then
			return v
		end
	end
	local ok, v = pcall(function()
		return workspace:GetServerTimeNow()
	end)
	if ok and type(v) == "number" and v == v then
		return v
	end
	return 0.0
end

local function quantize(t)
	local q = tonumber(t)
	if q == nil or q ~= q then
		q = resolveClock()
	end
	return math.floor(q / STATE_QUANTUM) * STATE_QUANTUM
end

local function smoothstep(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3.0 - 2.0 * x)
end

local function ensureProfiles()
	if Profiles == nil then
		error("SeaStateController: SeaStateProfiles not loaded (inject with setProfiles in tests)")
	end
	return Profiles
end

local function normalizeName(name)
	if type(name) ~= "string" then
		return nil
	end
	if ORDER_INDEX[name] ~= nil then
		return name
	end
	local lower = string.lower(name)
	if ALIASES[lower] ~= nil then
		return ALIASES[lower]
	end
	local compact = string.gsub(lower, "[%s_%-]+", "")
	for i = 1, #ORDER do
		if string.lower(ORDER[i]) == compact then
			return ORDER[i]
		end
	end
	return nil
end

local function copyProfile(profile)
	local out = {}
	for _, key in ipairs(TRANSITION_KEYS) do
		out[key] = profile[key]
	end
	out.HsMinMeters = profile.HsMinMeters
	out.HsMaxMeters = profile.HsMaxMeters
	return out
end

local function defaultDuration(fromName, toName)
	local a = ORDER_INDEX[fromName] or 4
	local b = ORDER_INDEX[toName] or 4
	if a == b then
		return 0.0
	end
	if b > a then
		if b == a + 1 then
			return ADJACENT_UP[toName] or 24
		end
		-- Sudden squall / multi-step jump: 6-12 s, still smoothly interpolated.
		return math.clamp(7.0 + 1.5 * (b - a), 6.0, 12.0)
	end
	return math.clamp(18.0 + 3.0 * (a - b), 18.0, 30.0)
end

-- ---------------------------------------------------------------------------
-- Rare wave-set escalation (deterministic shared-clock schedule)
-- Auto escalation is DISABLED by default so no sea state fires unrequested
-- long-swell sets anywhere in normal play. StormWeatherDirector owns the one
-- bounded Extreme rare set and drives it through triggerRareSet(); tests and
-- QA may opt into the deterministic auto schedule via setEscalationConfig.
-- ---------------------------------------------------------------------------
local DEFAULT_ESCALATION = {
	Enabled = false,
	CooldownSeconds = 180.0,
	JitterSeconds = 45.0,
	Rarity = 0.65,
	AttackSeconds = 6.0,
	HoldSeconds = 8.0,
	ReleaseSeconds = 14.0,
	Boost = 0.42,
}

local escalationConfig = table.clone(DEFAULT_ESCALATION)
local manualRare = nil -- { startTime, attack, hold, release, boost }

local function hash01(cycle, salt)
	local x = math.sin((cycle + salt * 17.13) * 12.9898 + salt * 78.233) * 43758.5453
	return x - math.floor(x)
end

local function envelopeAt(now, startT, attack, hold, release)
	local dur = math.max(attack, 0.0) + math.max(hold, 0.0) + math.max(release, 0.0)
	if dur <= 1.0e-6 then
		return 0.0
	end
	if now < startT or now > startT + dur then
		return 0.0
	end
	local x = now - startT
	if attack > 1.0e-6 and x < attack then
		return smoothstep(x / attack)
	end
	if x <= attack + hold then
		return 1.0
	end
	if release > 1.0e-6 then
		return smoothstep((startT + dur - now) / release)
	end
	return 0.0
end

local function autoEscalationAt(now)
	local cfg = escalationConfig
	if not cfg.Enabled or cfg.Rarity <= 0 or cfg.CooldownSeconds <= 0 then
		return 0.0, nil
	end
	local period = math.max(cfg.CooldownSeconds, 5.0)
	local jitter = math.clamp(cfg.JitterSeconds, 0.0, period * 0.5)
	local k = math.floor(now / period)
	local bestStrength = 0.0
	local bestInfo = nil
	for cycle = k - 1, k + 1 do
		if cycle >= 0 and hash01(cycle, 1.0) < cfg.Rarity then
			local startT = cycle * period + hash01(cycle, 2.0) * jitter
			local dur = cfg.AttackSeconds + cfg.HoldSeconds + cfg.ReleaseSeconds
			if now >= startT and now <= startT + dur then
				local s = envelopeAt(now, startT, cfg.AttackSeconds, cfg.HoldSeconds, cfg.ReleaseSeconds)
				if s > bestStrength then
					bestStrength = s
					bestInfo = {
						startTime = startT,
						endTime = startT + dur,
						cycle = cycle,
						source = "auto",
					}
				end
			end
		end
	end
	return bestStrength, bestInfo
end

local function manualEscalationAt(now)
	if manualRare == nil then
		return 0.0, nil
	end
	local m = manualRare
	local s = envelopeAt(now, m.startTime, m.attack, m.hold, m.release)
	if s <= 0 then
		return 0.0, nil
	end
	local dur = m.attack + m.hold + m.release
	return s, {
		startTime = m.startTime,
		endTime = m.startTime + dur,
		source = "manual",
	}
end

function SeaStateController.getEscalationAt(now)
	local t = quantize(now)
	local aStrength, aInfo = autoEscalationAt(t)
	local mStrength, mInfo = manualEscalationAt(t)
	if mStrength >= aStrength and mStrength > 0 then
		return {
			active = true,
			strength = mStrength,
			boost = escalationConfig.Boost,
			source = "manual",
			startTime = mInfo.startTime,
			endTime = mInfo.endTime,
		}
	end
	if aStrength > 0 then
		return {
			active = true,
			strength = aStrength,
			boost = escalationConfig.Boost,
			source = "auto",
			cycle = aInfo.cycle,
			startTime = aInfo.startTime,
			endTime = aInfo.endTime,
		}
	end
	return {
		active = false,
		strength = 0.0,
		boost = escalationConfig.Boost,
		source = "none",
	}
end

function SeaStateController.getNextEscalation(now)
	local t = quantize(now)
	local cfg = escalationConfig
	if not cfg.Enabled or cfg.Rarity <= 0 or cfg.CooldownSeconds <= 0 then
		return nil
	end
	local period = math.max(cfg.CooldownSeconds, 5.0)
	local jitter = math.clamp(cfg.JitterSeconds, 0.0, period * 0.5)
	local k = math.floor(t / period)
	local dur = cfg.AttackSeconds + cfg.HoldSeconds + cfg.ReleaseSeconds
	for cycle = math.max(0, k - 1), k + 96 do
		if hash01(cycle, 1.0) < cfg.Rarity then
			local startT = cycle * period + hash01(cycle, 2.0) * jitter
			if startT + dur >= t then
				return startT
			end
		end
	end
	return nil
end

function SeaStateController.triggerRareSet(opts)
	local now = resolveClock()
	if type(opts) == "number" then
		opts = { hold = opts }
	end
	opts = opts or {}
	local startT = quantize(opts.startTime or now)
	manualRare = {
		startTime = startT,
		attack = math.max(tonumber(opts.attack) or 2.0, 0.0),
		hold = math.max(tonumber(opts.hold) or 10.0, 0.0),
		release = math.max(tonumber(opts.release) or 10.0, 0.0),
	}
	return SeaStateController.getEscalationAt(startT + manualRare.attack + manualRare.hold * 0.5)
end

function SeaStateController.clearRareSet()
	manualRare = nil
end

function SeaStateController.setEscalationConfig(opts)
	if type(opts) ~= "table" then
		return SeaStateController.getEscalationConfig()
	end
	for key, value in pairs(opts) do
		if type(value) == "number" then
			escalationConfig[key] = value
		elseif type(value) == "boolean" then
			escalationConfig[key] = value
		end
	end
	escalationConfig.CooldownSeconds = math.max(escalationConfig.CooldownSeconds, 5.0)
	escalationConfig.Rarity = math.clamp(escalationConfig.Rarity, 0.0, 1.0)
	escalationConfig.Boost = math.clamp(escalationConfig.Boost, 0.0, 0.85)
	return SeaStateController.getEscalationConfig()
end

function SeaStateController.getEscalationConfig()
	return table.clone(escalationConfig)
end

-- ---------------------------------------------------------------------------
-- Transient wind-sea scale (eerie calm): multiplies ONLY WindSea + Chop.
-- Starts smoothly from the current effective scale so repeated calls and
-- mid-transition retargets never jump; phases are untouched because the
-- wave set only consumes layer multipliers.
-- ---------------------------------------------------------------------------
local WIND_SEA_SCALE_MIN = 0.0
local WIND_SEA_SCALE_MAX = 1.5
local WIND_SEA_SCALE_DEFAULT_DURATION = 4.0

local windSeaScaleFrom = 1.0
local windSeaScaleTo = 1.0
local windSeaScaleTarget = 1.0
local windSeaScaleStartTime = 0.0
local windSeaScaleDuration = 0.0

local function clampWindSeaScale(scale)
	if type(scale) ~= "number" or scale ~= scale then
		return nil
	end
	return math.clamp(scale, WIND_SEA_SCALE_MIN, WIND_SEA_SCALE_MAX)
end

local function windSeaScaleAt(t)
	if windSeaScaleDuration <= 1.0e-6 then
		return windSeaScaleTo
	end
	local alpha = smoothstep((t - windSeaScaleStartTime) / windSeaScaleDuration)
	return windSeaScaleFrom + (windSeaScaleTo - windSeaScaleFrom) * alpha
end

local function applyWindSeaScale(values, t)
	local scale = windSeaScaleAt(t)
	if scale ~= 1.0 then
		local wind = tonumber(values.WindSea)
		local chop = tonumber(values.Chop)
		if wind ~= nil then
			values.WindSea = math.max(wind * scale, 0.0)
		end
		if chop ~= nil then
			values.Chop = math.max(chop * scale, 0.0)
		end
	end
	return scale
end

local function resetWindSeaScale()
	windSeaScaleFrom = 1.0
	windSeaScaleTo = 1.0
	windSeaScaleTarget = 1.0
	windSeaScaleStartTime = 0.0
	windSeaScaleDuration = 0.0
end

function SeaStateController.setWindSeaScale(scale, duration)
	local clamped = clampWindSeaScale(scale)
	if clamped == nil then
		return windSeaScaleTarget
	end
	local now = quantize(resolveClock())
	local from = windSeaScaleAt(now)
	local dur = tonumber(duration)
	if dur == nil or dur ~= dur then
		dur = WIND_SEA_SCALE_DEFAULT_DURATION
	end
	dur = math.max(dur, 0.0)
	windSeaScaleFrom = from
	windSeaScaleTo = clamped
	windSeaScaleTarget = clamped
	windSeaScaleStartTime = now
	windSeaScaleDuration = dur
	return clamped
end

function SeaStateController.clearWindSeaScale(duration)
	return SeaStateController.setWindSeaScale(1.0, duration)
end

function SeaStateController.getWindSeaScale(now)
	return windSeaScaleAt(quantize(now or resolveClock()))
end

function SeaStateController.getWindSeaScaleTarget()
	return windSeaScaleTarget
end

-- ---------------------------------------------------------------------------
-- Transition state
-- ---------------------------------------------------------------------------
local current = nil
local startValues = nil
local targetValues = nil
local currentName = DEFAULT_STATE
local targetName = DEFAULT_STATE
local transitionStartTime = 0.0
local transitionDuration = 0.0
local transitioning = false
local lastRareStrength = 0.0
local lastRareActive = false
local lastRareSource = "none"

local function transitionValuesAt(t)
	local values = {}
	if not transitioning then
		local p = ensureProfiles()[currentName] or ensureProfiles()[DEFAULT_STATE]
		for _, key in ipairs(TRANSITION_KEYS) do
			values[key] = p[key]
		end
		return values, 1.0, currentName
	end
	if transitionDuration <= 1.0e-6 then
		values = table.clone(targetValues)
		return values, 1.0, targetName
	end
	local alpha = smoothstep((t - transitionStartTime) / transitionDuration)
	for _, key in ipairs(TRANSITION_KEYS) do
		values[key] = startValues[key] + (targetValues[key] - startValues[key]) * alpha
	end
	return values, alpha, if alpha >= 1.0 then targetName else currentName
end

function SeaStateController.setState(name, duration, startTime)
	local profiles = ensureProfiles()
	local resolved = normalizeName(name)
	if resolved == nil or profiles[resolved] == nil then
		error("SeaStateController: unknown sea state '" .. tostring(name) .. "'")
	end
	local t = quantize(startTime or resolveClock())
	local fromName = if transitioning then targetName else currentName
	if resolved == targetName then
		-- Already this state (or already transitioning to it): keep the current
		-- clip / transition without restarting or snapping.
		if not transitioning then
			current = copyProfile(profiles[resolved])
			current.StateName = resolved
			current.TargetState = resolved
			current.RareStrength = lastRareStrength
			current.RareActive = lastRareActive
			current.RareBoost = escalationConfig.Boost
		end
		return false
	end

	-- Cancel/retarget: start from the current interpolated values, no snap.
	local fromValues = transitionValuesAt(t)
	startValues = {}
	for _, key in ipairs(TRANSITION_KEYS) do
		startValues[key] = fromValues[key]
	end
	local profile = profiles[resolved]
	targetValues = {}
	for _, key in ipairs(TRANSITION_KEYS) do
		targetValues[key] = profile[key]
	end
	local dur = tonumber(duration)
	if dur == nil then
		dur = defaultDuration(fromName, resolved)
	end
	dur = math.max(dur, 0.0)
	currentName = fromName
	targetName = resolved
	transitionStartTime = t
	transitionDuration = dur
	transitioning = dur > 1.0e-6

	current = copyProfile(profile)
	for _, key in ipairs(TRANSITION_KEYS) do
		current[key] = fromValues[key]
	end
	current.StateName = currentName
	current.TargetState = targetName
	current.RareStrength = lastRareStrength
	current.RareActive = lastRareActive
	current.RareBoost = escalationConfig.Boost
	if not transitioning then
		currentName = resolved
		current = copyProfile(profile)
		current.StateName = resolved
		current.TargetState = resolved
		current.RareStrength = lastRareStrength
		current.RareActive = lastRareActive
		current.RareBoost = escalationConfig.Boost
	end
	return true
end

function SeaStateController.update(now)
	local t = quantize(now or resolveClock())
	local values, alpha = transitionValuesAt(t)
	local windSeaScale = applyWindSeaScale(values, t)
	if alpha >= 1.0 and transitioning then
		currentName = targetName
		transitioning = false
		transitionDuration = 0.0
	end
	local rare = SeaStateController.getEscalationAt(t)
	lastRareStrength = rare.strength
	lastRareActive = rare.active
	lastRareSource = rare.source

	local out = {}
	for _, key in ipairs(TRANSITION_KEYS) do
		out[key] = values[key]
	end
	local profile = ensureProfiles()[targetName] or ensureProfiles()[DEFAULT_STATE]
	out.HsMinMeters = profile.HsMinMeters
	out.HsMaxMeters = profile.HsMaxMeters
	out.StateName = currentName
	out.TargetState = targetName
	out.WindSeaScale = windSeaScale
	out.RareStrength = rare.strength
	out.RareActive = rare.active
	out.RareBoost = rare.boost
	out.RareSource = rare.source
	current = out
	return current
end

SeaStateController.step = SeaStateController.update

function SeaStateController.getCurrent()
	return SeaStateController.update()
end

function SeaStateController.getStateName()
	SeaStateController.update()
	return currentName
end

function SeaStateController.getTargetStateName()
	return targetName
end

function SeaStateController.getStateAt(now)
	local t = quantize(now or resolveClock())
	local values, alpha = transitionValuesAt(t)
	local windSeaScale = applyWindSeaScale(values, t)
	if alpha >= 1.0 and transitioning then
		-- pure read: report the completed target name
	end
	local rare = SeaStateController.getEscalationAt(t)
	local activeName = if transitioning and alpha < 1.0 then currentName else targetName
	local profile = ensureProfiles()[targetName] or ensureProfiles()[DEFAULT_STATE]
	local out = {}
	for _, key in ipairs(TRANSITION_KEYS) do
		out[key] = values[key]
	end
	out.HsMinMeters = profile.HsMinMeters
	out.HsMaxMeters = profile.HsMaxMeters
	out.StateName = activeName
	out.TargetState = targetName
	out.Transitioning = transitioning and alpha < 1.0
	out.TransitionAlpha = alpha
	out.TransitionDuration = transitionDuration
	out.WindSeaScale = windSeaScale
	out.RareStrength = rare.strength
	out.RareActive = rare.active
	out.RareBoost = rare.boost
	out.RareSource = rare.source
	out.RareNext = SeaStateController.getNextEscalation(t)
	return out
end

function SeaStateController.getTransitionInfo()
	local t = quantize(resolveClock())
	local alpha = 1.0
	if transitioning and transitionDuration > 1.0e-6 then
		alpha = smoothstep((t - transitionStartTime) / transitionDuration)
	end
	return {
		from = currentName,
		to = targetName,
		transitioning = transitioning,
		duration = transitionDuration,
		startTime = transitionStartTime,
		alpha = alpha,
		elapsed = math.max(0, t - transitionStartTime),
		windSeaScale = windSeaScaleAt(t),
		windSeaScaleTarget = windSeaScaleTarget,
		rareActive = lastRareActive,
		rareStrength = lastRareStrength,
		rareSource = lastRareSource,
	}
end

function SeaStateController.setClock(fn)
	clockFn = fn
	return SeaStateController
end

function SeaStateController.setProfiles(table_)
	if type(table_) ~= "table" then
		error("SeaStateController.setProfiles expects a table")
	end
	Profiles = table_
	resetWindSeaScale()
	local p = Profiles[DEFAULT_STATE] or Profiles.VeryRough
	if p ~= nil then
		current = copyProfile(p)
		current.StateName = DEFAULT_STATE
		current.TargetState = DEFAULT_STATE
		current.RareStrength = 0.0
		current.RareActive = false
		current.RareBoost = escalationConfig.Boost
		startValues = table.clone(current)
		targetValues = table.clone(current)
		currentName = DEFAULT_STATE
		targetName = DEFAULT_STATE
		transitioning = false
		transitionDuration = 0.0
	end
	return SeaStateController
end

function SeaStateController.getProfiles()
	return Profiles
end

function SeaStateController.defaultDuration(from, to)
	local a = normalizeName(from) or from
	local b = normalizeName(to) or to
	return defaultDuration(a, b)
end

-- initialize from the guide default state
Profiles = Profiles
if Profiles ~= nil then
	local p = Profiles[DEFAULT_STATE] or Profiles.VeryRough
	current = copyProfile(p)
	current.StateName = DEFAULT_STATE
	current.TargetState = DEFAULT_STATE
	current.RareStrength = 0.0
	current.RareActive = false
	current.RareBoost = escalationConfig.Boost
	startValues = table.clone(current)
	targetValues = table.clone(current)
else
	current = {
		LongSwell = 1.0,
		CrossSwell = 0.48,
		WindSea = 0.70,
		Chop = 0.28,
		Foam = 1.0,
		BreakThreshold = 0.74,
		WindMultiplier = 0.90,
		SteepnessBudget = 0.68,
		MaxComponentSteepness = 0.68,
		HsMinMeters = 4.0,
		HsMaxMeters = 6.0,
		StateName = DEFAULT_STATE,
		TargetState = DEFAULT_STATE,
		RareStrength = 0.0,
		RareActive = false,
		RareBoost = escalationConfig.Boost,
	}
	startValues = table.clone(current)
	targetValues = table.clone(current)
end

return SeaStateController
