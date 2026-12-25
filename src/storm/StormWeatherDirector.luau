--!nonstrict
--[[
	StormWeatherDirector — single source of truth for Tempest Tide gameplay weather.

	Owns:
	  * ONE Atmosphere under Lighting (far-fog system; legacy FogStart/FogEnd/FogColor
	    are never written) with per-stage profiles and cancelable smooth transitions.
	  * Native Terrain Clouds kept OFF (Enabled=false, Cover=0, Density=0): the
	    storm sky is the plain gradient backdrop + sparse StormCloudDeck cards.
	  * Workspace.GlobalWind as a smoothly blended vector (~Vector3(53.7, 0, -24.4)
	    in FullStorm, calibrated to master addendum 4.2 targets) multiplied by a
	    bounded deterministic gust envelope (WindTimeline: 0.075 Hz slow +
	    0.23 Hz medium, shared server-time phase). Rain/mist/curtains follow its
	    normalised direction; StormWindGustFactor is published for QA.
	  * Stage state machine (Lull / StormBuilding / FullStorm / Squall / EyeRelief /
	    Extreme), optional rare squall escalation, rare storm visibility pockets.
	  * Extreme rare set: sustained VeryHuge baseline with a bounded telegraphed
	    long-swell escalation (Telegraph -> Hold -> Recovery) triggered on stage
	    entry and repeated on a deterministic interval while Extreme holds. Drives
	    SeaStateController.triggerRareSet() on server + mirrored clients (auto
	    escalation stays globally disabled) and publishes Window/telegraph attrs.
	  * Lull maps to the calm StormPreset (making "calm" reachable); EyeRelief
	    stays "overcast" because it is a storm lull, not clear weather.
	  * Synchronized squall-front prelude (Warning -> WindShift -> Arrival) before
	    the existing FullStorm -> Squall transition, replicated through Workspace
	    StormFront* attributes and reconstructed from server time on late join.
	  * Rare EyeRelief calm event (Entering/Holding/Returning) that fades only
	    WindSea+Chop through SeaStateController.setWindSeaScale so long swell
	    persists; QA attrs under Workspace/PoolDebug StormEyeRelief*.
	  * Sea state handoff to ReplicatedStorage.OceanShared.SeaStateController (if present)
	    via setState(name, duration) / getCurrent(); graceful local fallback.
	  * Rain intensity + StormWeather preset per stage; lightning frequency multiplier
	    attribute (StormLightningServer scheduler remains authoritative).
	  * Visibility profile + PoolDebug/Workspace attributes for QA.
	  * State replication: server role writes Workspace attributes + fires ONE RemoteEvent
	    (ReplicatedStorage.StormWeatherStateChanged) per state change; client role applies
	    the transition locally from state + timestamp/duration (no per-frame remotes).
	    If no server state exists, a client-local deterministic fallback still runs so
	    single-place playtests work without extra server wiring.

	Menu gate: when Workspace:GetAttribute("StormMenuActive") == true this module does
	not touch Lighting/Atmosphere/Clouds/Terrain/GlobalWind; the title menu keeps its
	own SkyFacesTitle sky and lighting. Gameplay uses StormSkyConfig.SkyFaces.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local REMOTE_STATE_NAME = "StormWeatherStateChanged"
local REMOTE_REQUEST_NAME = "StormWeatherSetStageRequest"
local DirectorInstance = {}
DirectorInstance.__index = DirectorInstance

local FLASH_CLOUD_COLOR = Color3.fromRGB(214, 222, 232)

-- ---------------------------------------------------------------------------
-- Profiles (guide Parts XXVII + XXIX)
-- ---------------------------------------------------------------------------

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local FOG_PROFILES = {
	-- Second-pass cinematic storm grade (guide 38.10): restrained slate-grey
	-- aerial perspective, near ship/waves crisp; heavy squall fog is temporary.
	Lull = {
		Density = 0.09,
		Haze = 0.72,
		StartDistance = 340,
		Offset = 0.22,
		Glare = 0.02,
		Color = rgb(122, 128, 133),
		Decay = rgb(62, 69, 75),
	},
	Storm = {
		-- Cold slate haze that swallows the far horizon while near ship,
		-- waves and sky cloud cards stay readable; lightning reads against it.
		Density = 0.14,
		Haze = 0.95,
		StartDistance = 260,
		Offset = 0.22,
		Glare = 0.02,
		Color = rgb(132, 141, 150),
		Decay = rgb(64, 73, 84),
	},
	Squall = {
		Density = 0.18,
		Haze = 1.35,
		StartDistance = 205,
		Offset = 0.24,
		Glare = 0.02,
		Color = rgb(128, 133, 136),
		Decay = rgb(70, 76, 82),
	},
	Extreme = {
		Density = 0.21,
		Haze = 1.62,
		StartDistance = 165,
		Offset = 0.25,
		Glare = 0.02,
		Color = rgb(116, 121, 125),
		Decay = rgb(62, 68, 74),
	},
	-- Storm visibility pocket: only lightens the storm-grey atmosphere slightly
	-- (never clear blue).
	Pocket = {
		Density = 0.11,
		Haze = 0.80,
		StartDistance = 310,
		Offset = 0.22,
		Glare = 0.02,
		Color = rgb(142, 146, 147),
		Decay = rgb(77, 83, 88),
	},
	Eye = {
		Density = 0.10,
		Haze = 0.74,
		StartDistance = 330,
		Offset = 0.22,
		Glare = 0.02,
		Color = rgb(144, 148, 149),
		Decay = rgb(79, 85, 90),
	},
}

local CLOUD_PROFILES = {
	-- Native dynamic Clouds are DISABLED for gameplay (Cover 0, Density 0) to
	-- match the title sky: plain StormGrey gradient backdrop + the sparse
	-- StormCloudDeck cards. Keeping the profiles zeroed makes every blend /
	-- squall-front overlay / pocket stay cloud-free; Atmosphere/fog and
	-- lightning flashes remain active.
	Lull = { Cover = 0.0, Density = 0.0, Color = rgb(118, 119, 118) },
	StormBuilding = { Cover = 0.0, Density = 0.0, Color = rgb(112, 113, 112) },
	FullStorm = { Cover = 0.0, Density = 0.0, Color = rgb(78, 86, 96) },
	Squall = { Cover = 0.0, Density = 0.0, Color = rgb(92, 94, 94) },
	Extreme = { Cover = 0.0, Density = 0.0, Color = rgb(86, 88, 89) },
	Eye = { Cover = 0.0, Density = 0.0, Color = rgb(120, 121, 120) },
	Pocket = { Cover = 0.0, Density = 0.0, Color = rgb(112, 113, 112) },
}

-- Wind vectors (studs/sec). Every stage preserves the canonical GlobalWind
-- heading (22, 0, -10) and is scaled to the master addendum 4.2 starting
-- targets once the deterministic gust envelope (mean ~0.87, peak ~1.02) is
-- applied:
--   Lull 20          -> mean ~17.4   (target 14-21)
--   StormBuilding 41 -> mean ~35.7   (target 29-43)
--   FullStorm 59     -> mean ~51.3   (target 46-61)
--   Squall 80        -> mean ~69.6   (target 64-82 sustained)
--   Extreme 100      -> gust peak ~102 (target 86-107)
--   Eye 32           -> relief wind between Lull and StormBuilding
local WIND_HEADING_X = 22
local WIND_HEADING_Z = -10
local WIND_HEADING_LEN = math.sqrt(WIND_HEADING_X * WIND_HEADING_X + WIND_HEADING_Z * WIND_HEADING_Z)
local function windVector(magnitude: number): Vector3
	return Vector3.new(
		(WIND_HEADING_X / WIND_HEADING_LEN) * magnitude,
		0,
		(WIND_HEADING_Z / WIND_HEADING_LEN) * magnitude
	)
end

local WIND_PROFILES = {
	Lull = windVector(20),
	StormBuilding = windVector(41),
	FullStorm = windVector(59),
	Squall = windVector(80),
	Extreme = windVector(100),
	Eye = windVector(32),
}

local STAGES = {
	Lull = {
		Name = "Lull",
		Label = "Lull",
		Fog = FOG_PROFILES.Lull,
		Clouds = CLOUD_PROFILES.Lull,
		Wind = WIND_PROFILES.Lull,
		SeaState = "Rough",
		RainIntensity = 0.45,
		LightningMultiplier = 0.45,
		-- P1-7: the calm preset is reachable through the Lull stage.
		StormPreset = "calm",
		FarVisibility = 1600,
		TransitionDefault = 10,
	},
	StormBuilding = {
		Name = "StormBuilding",
		Label = "Storm Building",
		Fog = {
			Density = 0.12,
			Haze = 0.88,
			StartDistance = 290,
			Offset = 0.22,
			Glare = 0.02,
			Color = rgb(132, 141, 150),
			Decay = rgb(70, 79, 90),
		},
		Clouds = CLOUD_PROFILES.StormBuilding,
		Wind = WIND_PROFILES.StormBuilding,
		SeaState = "VeryRough",
		RainIntensity = 0.75,
		LightningMultiplier = 0.75,
		StormPreset = "overcast",
		FarVisibility = 1400,
		TransitionDefault = 11,
	},
	FullStorm = {
		Name = "FullStorm",
		Label = "Full Storm",
		Fog = FOG_PROFILES.Storm,
		Clouds = CLOUD_PROFILES.FullStorm,
		Wind = WIND_PROFILES.FullStorm,
		SeaState = "Huge",
		RainIntensity = 1.0,
		LightningMultiplier = 1.0,
		StormPreset = "storm",
		FarVisibility = 1200,
		TransitionDefault = 12,
	},
	Squall = {
		Name = "Squall",
		Label = "Heavy Squall",
		Fog = FOG_PROFILES.Squall,
		Clouds = CLOUD_PROFILES.Squall,
		Wind = WIND_PROFILES.Squall,
		SeaState = "VeryHuge",
		RainIntensity = 1.45,
		LightningMultiplier = 1.45,
		StormPreset = "storm",
		FarVisibility = 900,
		TransitionDefault = 6,
	},
	Extreme = {
		Name = "Extreme",
		Label = "Extreme Event",
		Fog = FOG_PROFILES.Extreme,
		Clouds = CLOUD_PROFILES.Extreme,
		Wind = WIND_PROFILES.Extreme,
		-- Master policy: sustained VeryHuge mean sea (recoverable), dramatic
		-- signature comes from rare bounded long-swell sets / telegraphed gusts
		-- rather than a permanently Phenomenal baseline.
		SeaState = "VeryHuge",
		ExtremePolicy = "VeryHugeSustained+RareSet",
		RareSetTelegraphSeconds = 6,
		RareSetHoldSeconds = 8,
		RareSetRecoverySeconds = 14,
		RareSetBoost = 0.42,
		RareSetIntervalSeconds = 40, -- quiescent gap after Recovery before the next set
		RainIntensity = 1.7,
		LightningMultiplier = 1.7,
		StormPreset = "storm",
		FarVisibility = 700,
		TransitionDefault = 5,
	},
	EyeRelief = {
		Name = "EyeRelief",
		Label = "Eye Relief",
		Fog = FOG_PROFILES.Eye,
		Clouds = CLOUD_PROFILES.Eye,
		Wind = WIND_PROFILES.Eye,
		SeaState = "VeryRough",
		RainIntensity = 0.5,
		LightningMultiplier = 0.5,
		-- EyeRelief stays overcast: a storm lull with lingering long swell, never clear calm.
		StormPreset = "overcast",
		FarVisibility = 1300,
		TransitionDefault = 8,
	},
}

local DEFAULT_STAGE = "FullStorm"
local STAGE_ALIASES = {
	Lull = "Lull",
	lull = "Lull",
	Calm = "Lull",
	calm = "Lull",
	StormBuilding = "StormBuilding",
	stormbuilding = "StormBuilding",
	Building = "StormBuilding",
	Storm = "FullStorm",
	FullStorm = "FullStorm",
	fullstorm = "FullStorm",
	storm = "FullStorm",
	Squall = "Squall",
	squall = "Squall",
	HeavyRain = "Squall",
	EyeRelief = "EyeRelief",
	eye = "EyeRelief",
	Eye = "EyeRelief",
	Extreme = "Extreme",
	extreme = "Extreme",
}

local SEA_STATE_ALIASES = {
	Small = "Small",
	small = "Small",
	Moderate = "Moderate",
	moderate = "Moderate",
	Rough = "Rough",
	rough = "Rough",
	VeryRough = "VeryRough",
	veryrough = "VeryRough",
	Huge = "Huge",
	huge = "Huge",
	VeryHuge = "VeryHuge",
	veryhuge = "VeryHuge",
	Phenomenal = "Phenomenal",
	phenomenal = "Phenomenal",
}

local DEFAULT_VFX_ENABLE_DISTANCE = 500
local DEFAULT_VFX_DISABLE_DISTANCE = 620

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

local function resolveStage(name: any): string?
	if type(name) ~= "string" then
		return nil
	end
	local resolved = STAGE_ALIASES[name]
	if resolved ~= nil then
		return resolved
	end
	if STAGES[name] ~= nil then
		return name
	end
	return nil
end

local function resolveSeaState(name: any): string?
	if type(name) ~= "string" then
		return nil
	end
	return SEA_STATE_ALIASES[name] or (if STAGES[name] ~= nil then STAGES[name].SeaState else nil)
end

local function smoothstep01(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Optional shared timing data (same folder in Roblox; absent in bare Lune stubs).
local PresetTimeline: any = nil
if script ~= nil and script.Parent ~= nil then
	pcall(function()
		local ok, mod = pcall(require, script.Parent:WaitForChild("StormPresets", 2))
		if ok and type(mod) == "table" then
			PresetTimeline = mod
		end
	end)
end

local FRONT_WARNING_END = 0.30
local FRONT_WIND_SHIFT_END = 0.72
local FRONT_MIN_DURATION = 10
local FRONT_MAX_DURATION = 22
local FRONT_MIN_STRENGTH = 0.75
local FRONT_MAX_STRENGTH = 1.0
local FRONT_DIR_JITTER_DEG = 24
local FRONT_HANDOFF_DURATION = 6
local EYE_INTERVAL_MIN = 300
local EYE_INTERVAL_MAX = 540
local EYE_RARITY = 0.45
local EYE_RISE = 5
local EYE_HOLD_MIN = 16
local EYE_HOLD_MAX = 26
local EYE_FALL = 8
local EYE_MIN_WIND_SEA_SCALE = 0.12
local EYE_RETRY_SECONDS = 20
if PresetTimeline ~= nil then
	local f = PresetTimeline.Front
	if type(f) == "table" then
		FRONT_WARNING_END = tonumber(f.WarningEnd) or FRONT_WARNING_END
		FRONT_WIND_SHIFT_END = tonumber(f.WindShiftEnd) or FRONT_WIND_SHIFT_END
		FRONT_MIN_DURATION = tonumber(f.MinDuration) or FRONT_MIN_DURATION
		FRONT_MAX_DURATION = tonumber(f.MaxDuration) or FRONT_MAX_DURATION
		FRONT_MIN_STRENGTH = tonumber(f.MinStrength) or FRONT_MIN_STRENGTH
		FRONT_MAX_STRENGTH = tonumber(f.MaxStrength) or FRONT_MAX_STRENGTH
		FRONT_DIR_JITTER_DEG = tonumber(f.DirectionJitterDeg) or FRONT_DIR_JITTER_DEG
		FRONT_HANDOFF_DURATION = tonumber(f.HandoffDuration) or FRONT_HANDOFF_DURATION
	end
	local e = PresetTimeline.EyeRelief
	if type(e) == "table" then
		EYE_INTERVAL_MIN = tonumber(e.IntervalMin) or EYE_INTERVAL_MIN
		EYE_INTERVAL_MAX = tonumber(e.IntervalMax) or EYE_INTERVAL_MAX
		EYE_RARITY = tonumber(e.Rarity) or EYE_RARITY
		EYE_RISE = tonumber(e.Rise) or EYE_RISE
		EYE_HOLD_MIN = tonumber(e.HoldMin) or EYE_HOLD_MIN
		EYE_HOLD_MAX = tonumber(e.HoldMax) or EYE_HOLD_MAX
		EYE_FALL = tonumber(e.Fall) or EYE_FALL
		EYE_MIN_WIND_SEA_SCALE = tonumber(e.MinWindSeaScale) or EYE_MIN_WIND_SEA_SCALE
		EYE_RETRY_SECONDS = tonumber(e.RetrySeconds) or EYE_RETRY_SECONDS
	end
end

-- ---------------------------------------------------------------------------
-- Pure front / eye-relief timeline helpers (exported for Lune tests)
-- ---------------------------------------------------------------------------

local FrontTimeline = {}
FrontTimeline.WarningEnd = FRONT_WARNING_END
FrontTimeline.WindShiftEnd = FRONT_WIND_SHIFT_END
FrontTimeline.ArrivalStart = FRONT_WIND_SHIFT_END

function FrontTimeline.progress(startTime: number?, duration: number?, now: number?): number
	local st = tonumber(startTime) or 0
	local dur = tonumber(duration) or 0
	local n = tonumber(now) or st
	if n ~= n then
		n = st
	end
	if dur ~= dur or dur <= 0.0001 then
		return if n >= st then 1 else 0
	end
	return math.clamp((n - st) / dur, 0, 1)
end

function FrontTimeline.smooth(progress: number?): number
	return smoothstep01(tonumber(progress) or 0)
end

function FrontTimeline.stage(progress: number?): string
	local p = math.clamp(tonumber(progress) or 0, 0, 1)
	if p < FRONT_WARNING_END then
		return "Warning"
	elseif p < FRONT_WIND_SHIFT_END then
		return "WindShift"
	end
	return "Arrival"
end

function FrontTimeline.windBlend(progress: number?): number
	local p = math.clamp(tonumber(progress) or 0, 0, 1)
	if p <= FRONT_WARNING_END then
		return 0
	end
	return smoothstep01((p - FRONT_WARNING_END) / math.max(0.0001, FRONT_WIND_SHIFT_END - FRONT_WARNING_END))
end

function FrontTimeline.rainBlend(progress: number?): number
	return smoothstep01(tonumber(progress) or 0)
end

function FrontTimeline.timeToArrival(startTime: number?, duration: number?, now: number?): number
	local st = tonumber(startTime) or 0
	local dur = math.max(0, tonumber(duration) or 0)
	local n = tonumber(now) or st
	local arrivalAt = st + dur * FRONT_WIND_SHIFT_END
	return math.max(0, arrivalAt - n)
end

function FrontTimeline.windSpeed(progress: number?, baseSpeed: number?, targetSpeed: number?, strength: number?): number
	local base = math.max(0, tonumber(baseSpeed) or 0)
	local target = math.max(0, tonumber(targetSpeed) or base)
	local str = math.clamp(tonumber(strength) or 1, 0, 1)
	return base + (target - base) * FrontTimeline.windBlend(progress) * str
end

function FrontTimeline.direction(baseX: number?, baseZ: number?, dirX: number?, dirZ: number?, blend: number?): (number, number)
	local bx = tonumber(baseX) or 0
	local bz = tonumber(baseZ) or 0
	local dx = tonumber(dirX) or bx
	local dz = tonumber(dirZ) or bz
	local t = math.clamp(tonumber(blend) or 0, 0, 1)
	local x = bx + (dx - bx) * t
	local z = bz + (dz - bz) * t
	local mag = math.sqrt(x * x + z * z)
	if mag < 0.0001 then
		mag = math.sqrt(bx * bx + bz * bz)
		x = bx
		z = bz
		if mag < 0.0001 then
			return 0, -1
		end
	end
	return x / mag, z / mag
end

-- No-retrigger guard: one front at a time, never during a transition, an
-- active Squall, or an EyeRelief calm.
function FrontTimeline.canStart(state: any?): boolean
	if type(state) ~= "table" then
		return false
	end
	if state.FrontActive == true or state.Active == true then
		return false
	end
	if state.Transitioning == true or state.Transition == true then
		return false
	end
	local stage = state.Stage or state.TargetStage
	if stage == "Squall" then
		return false
	end
	if state.EyeReliefActive == true or state.EyeRelief == true then
		return false
	end
	return true
end

-- Reconstruct front progress purely from replicated Workspace attributes and
-- the shared server clock (late-join safe; stored Progress is never trusted).
function FrontTimeline.reconstruct(attrs: any?, now: number?): any
	local src = if type(attrs) == "table" then attrs else {}
	local active = (src.StormFrontActive == true) or (src.StormFrontActive == nil and src.Active == true)
	local revision = tonumber(src.StormFrontRevision) or 0
	local startTime = tonumber(src.StormFrontStartTime) or 0
	local duration = math.max(0, tonumber(src.StormFrontDuration) or 0)
	local dirX = tonumber(src.StormFrontDirX) or 0
	local dirZ = tonumber(src.StormFrontDirZ) or -1
	local strength = math.clamp(tonumber(src.StormFrontStrength) or 0, 0, 1)
	-- Persisted arrival marker (Active false, Stage Arrival, Progress 1) lets a
	-- late joiner still adopt the arrival wind/profile at handoff.
	local storedStage = src.StormFrontStage
	local storedProgress = tonumber(src.StormFrontProgress) or 0
	local completeMarker = not active and storedStage == "Arrival" and storedProgress >= 0.999
	local p = if active then FrontTimeline.progress(startTime, duration, now) elseif completeMarker then 1 else 0
	local complete = completeMarker or (active and (duration <= 0.0001 or p >= 1))
	if complete then
		active = false
	end
	local stage = if active or complete then FrontTimeline.stage(p) else "Idle"
	local timeToArrival = if active then FrontTimeline.timeToArrival(startTime, duration, now) else 0
	local windBlend = if active then FrontTimeline.windBlend(p) * strength else 0
	local rainBlend = if active then FrontTimeline.rainBlend(p) * strength else 0
	return {
		Active = active,
		Complete = complete,
		Revision = revision,
		StartTime = startTime,
		Duration = duration,
		DirX = dirX,
		DirZ = dirZ,
		Strength = strength,
		Progress = if active or complete then p else 0,
		SmoothProgress = if active or complete then FrontTimeline.smooth(p) else 0,
		Stage = stage,
		TimeToArrival = timeToArrival,
		WindBlend = windBlend,
		RainBlend = rainBlend,
	}
end

local EyeReliefTimeline = {}
EyeReliefTimeline.IntervalMin = EYE_INTERVAL_MIN
EyeReliefTimeline.IntervalMax = EYE_INTERVAL_MAX
EyeReliefTimeline.Rarity = EYE_RARITY
EyeReliefTimeline.Rise = EYE_RISE
EyeReliefTimeline.HoldMin = EYE_HOLD_MIN
EyeReliefTimeline.HoldMax = EYE_HOLD_MAX
EyeReliefTimeline.Fall = EYE_FALL
EyeReliefTimeline.MinWindSeaScale = EYE_MIN_WIND_SEA_SCALE
EyeReliefTimeline.RetrySeconds = EYE_RETRY_SECONDS

function EyeReliefTimeline.stage(elapsed: number?, rise: number?, hold: number?, fall: number?): string
	local e = tonumber(elapsed) or 0
	local r = math.max(0, tonumber(rise) or 0)
	local h = math.max(0, tonumber(hold) or 0)
	local f = math.max(0, tonumber(fall) or 0)
	if e < 0 then
		return "Idle"
	elseif e < r then
		return "Entering"
	elseif e < r + h then
		return "Holding"
	elseif e < r + h + f then
		return "Returning"
	end
	return "Idle"
end

function EyeReliefTimeline.totalDuration(rise: number?, hold: number?, fall: number?): number
	return math.max(0, tonumber(rise) or 0) + math.max(0, tonumber(hold) or 0) + math.max(0, tonumber(fall) or 0)
end

function EyeReliefTimeline.envelope(elapsed: number?, rise: number?, hold: number?, fall: number?): number
	local e = tonumber(elapsed) or 0
	local r = math.max(0.0001, tonumber(rise) or 0)
	local h = math.max(0, tonumber(hold) or 0)
	local f = math.max(0.0001, tonumber(fall) or 0)
	if e <= 0 or e >= r + h + f then
		return 0
	elseif e < r then
		return smoothstep01(e / r)
	elseif e < r + h then
		return 1
	end
	return 1 - smoothstep01((e - r - h) / f)
end

-- 1 = full storm wind-sea; MinWindSeaScale = glassy chop with long swell intact.
function EyeReliefTimeline.windSeaScale(envelope: number?, minScale: number?): number
	local env = math.clamp(tonumber(envelope) or 0, 0, 1)
	local m = math.clamp(tonumber(minScale) or EYE_MIN_WIND_SEA_SCALE, 0, 1)
	return 1 + (m - 1) * env
end

function EyeReliefTimeline.shouldStart(now: number?, nextAt: number?, roll: number?, rarity: number?): boolean
	local n = tonumber(now) or 0
	local at = tonumber(nextAt) or 0
	local r = tonumber(roll) or 1
	local chance = tonumber(rarity) or EYE_RARITY
	if at <= 0 or n < at then
		return false
	end
	return r >= 0 and r < chance
end

function EyeReliefTimeline.nextInterval(roll: number?, minSeconds: number?, maxSeconds: number?): number
	local t = math.clamp(tonumber(roll) or 0, 0, 1)
	local lo = tonumber(minSeconds) or EYE_INTERVAL_MIN
	local hi = math.max(lo, tonumber(maxSeconds) or EYE_INTERVAL_MAX)
	return lo + (hi - lo) * t
end

-- ---------------------------------------------------------------------------
-- Deterministic gust envelope (master addendum 4.2) + Extreme rare-set timeline
-- Pure functions shared by server, clients and Lune tests.
-- ---------------------------------------------------------------------------
local WindTimeline = {}
WindTimeline.SlowHz = 0.075
WindTimeline.MediumHz = 0.23
WindTimeline.DefaultSeedPhase = 0.37
WindTimeline.MinGain = 0.65
WindTimeline.MaxGain = 1.05
WindTimeline.MeanGain = 0.87 -- 0.72 + 0.20*0.5 + 0.10*0.5

function WindTimeline.gustFactor(serverTime: number?, seedPhase: number?): number
	local t = tonumber(serverTime) or 0
	if t ~= t or t == math.huge or t == -math.huge then
		t = 0
	end
	local phase = tonumber(seedPhase) or WindTimeline.DefaultSeedPhase
	if phase ~= phase then
		phase = WindTimeline.DefaultSeedPhase
	end
	local slow = 0.5 + 0.5 * math.sin(t * WindTimeline.SlowHz + phase)
	local medium = 0.5 + 0.5 * math.sin(t * WindTimeline.MediumHz + phase * 1.7)
	return math.clamp(0.72 + 0.20 * slow + 0.10 * medium, WindTimeline.MinGain, WindTimeline.MaxGain)
end

function WindTimeline.apply(wind: any, serverTime: number?, seedPhase: number?): any
	if wind == nil or type(wind.X) ~= "number" or type(wind.Z) ~= "number" then
		return wind
	end
	local g = WindTimeline.gustFactor(serverTime, seedPhase)
	local y = type(wind.Y) == "number" and wind.Y or 0
	return Vector3.new(wind.X * g, y * g, wind.Z * g)
end

local RareSetTimeline = {}
RareSetTimeline.Quantum = 0.05

function RareSetTimeline.quantize(t: number?): number
	local q = tonumber(t) or 0
	if q ~= q or q == math.huge or q == -math.huge then
		q = 0
	end
	return math.floor(q / RareSetTimeline.Quantum) * RareSetTimeline.Quantum
end

function RareSetTimeline.totalDuration(attack: number?, hold: number?, release: number?): number
	return math.max(tonumber(attack) or 0, 0) + math.max(tonumber(hold) or 0, 0) + math.max(tonumber(release) or 0, 0)
end

-- elapsed < 0 -> Idle; [0, attack) Telegraph; [attack, attack+hold) Hold;
-- [attack+hold, total) Recovery; >= total -> Idle.
function RareSetTimeline.stageAt(now: number?, startTime: number?, attack: number?, hold: number?, release: number?): string
	local startT = tonumber(startTime) or 0
	local a = math.max(tonumber(attack) or 0, 0)
	local h = math.max(tonumber(hold) or 0, 0)
	local r = math.max(tonumber(release) or 0, 0)
	local total = a + h + r
	local elapsed = (tonumber(now) or 0) - startT
	if total <= 1.0e-6 or elapsed < 0 or elapsed >= total then
		return "Idle"
	end
	if elapsed < a then
		return "Telegraph"
	end
	if elapsed < a + h then
		return "Hold"
	end
	return "Recovery"
end

-- Same smoothstep envelope as SeaStateController.getEscalationAt: rises during
-- Telegraph, holds at 1, eases out during Recovery, 0 outside the window.
function RareSetTimeline.strengthAt(now: number?, startTime: number?, attack: number?, hold: number?, release: number?): number
	local startT = tonumber(startTime) or 0
	local a = math.max(tonumber(attack) or 0, 0)
	local h = math.max(tonumber(hold) or 0, 0)
	local r = math.max(tonumber(release) or 0, 0)
	local total = a + h + r
	local t = tonumber(now) or 0
	if total <= 1.0e-6 or t < startT or t > startT + total then
		return 0
	end
	local x = t - startT
	if a > 1.0e-6 and x < a then
		return smoothstep01(x / a)
	end
	if x <= a + h then
		return 1
	end
	if r > 1.0e-6 then
		return smoothstep01((startT + total - t) / r)
	end
	return 0
end

function RareSetTimeline.timeToPeak(now: number?, startTime: number?, attack: number?): number
	local startT = tonumber(startTime) or 0
	local a = math.max(tonumber(attack) or 0, 0)
	return math.max(0, startT + a - (tonumber(now) or 0))
end

function RareSetTimeline.timeToEnd(now: number?, startTime: number?, attack: number?, hold: number?, release: number?): number
	local startT = tonumber(startTime) or 0
	return math.max(0, startT + RareSetTimeline.totalDuration(attack, hold, release) - (tonumber(now) or 0))
end

function RareSetTimeline.nextStartTime(startTime: number?, attack: number?, hold: number?, release: number?, interval: number?): number
	local startT = tonumber(startTime) or 0
	local gap = math.max(tonumber(interval) or 0, 0)
	return startT + RareSetTimeline.totalDuration(attack, hold, release) + gap
end

function RareSetTimeline.shouldAutoStart(now: number?, nextStartTime: number?, active: boolean?, stageName: string?): boolean
	if stageName ~= "Extreme" or active == true then
		return false
	end
	local nextAt = tonumber(nextStartTime) or 0
	return nextAt > 0 and (tonumber(now) or 0) >= nextAt
end

-- Full window snapshot mirrored into Workspace StormWeatherRareSetWindow and
-- PoolDebug. Active/Stage/Strength are derived from shared server time so
-- server and clients agree without per-frame remotes.
function RareSetTimeline.windowSnapshot(
	now: number?,
	startTime: number?,
	attack: number?,
	hold: number?,
	release: number?,
	opts: any?
): any
	local o = if type(opts) == "table" then opts else {}
	local startT = tonumber(startTime) or 0
	local a = math.max(tonumber(attack) or 0, 0)
	local h = math.max(tonumber(hold) or 0, 0)
	local r = math.max(tonumber(release) or 0, 0)
	local total = a + h + r
	local t = tonumber(now) or 0
	local stage = RareSetTimeline.stageAt(t, startT, a, h, r)
	return {
		Telegraph = a,
		Hold = h,
		Recovery = r,
		Boost = tonumber(o.Boost) or 0.42,
		StartTime = startT,
		TelegraphEnd = if startT > 0 then startT + a else 0,
		HoldEnd = if startT > 0 then startT + a + h else 0,
		ReleaseEnd = if startT > 0 then startT + total else 0,
		Active = stage ~= "Idle",
		Stage = stage,
		Strength = RareSetTimeline.strengthAt(t, startT, a, h, r),
		TimeToPeak = if startT > 0 then RareSetTimeline.timeToPeak(t, startT, a) else 0,
		TimeToEnd = if startT > 0 then RareSetTimeline.timeToEnd(t, startT, a, h, r) else 0,
		Revision = tonumber(o.Revision) or 0,
		Source = tostring(o.Source or "none"),
		NextStartTime = tonumber(o.NextStartTime) or 0,
	}
end

local function copyFogInto(out, src: any): ()
	out.Density = src.Density
	out.Haze = src.Haze
	out.StartDistance = src.StartDistance
	out.Offset = src.Offset
	out.Glare = src.Glare
	out.Color = src.Color
	out.Decay = src.Decay
end

local function copyCloudsInto(out, src: any): ()
	out.Cover = src.Cover
	out.Density = src.Density
	out.Color = src.Color
end

local function blendFogInto(out, a: any, b: any, t: number): ()
	out.Density = a.Density + (b.Density - a.Density) * t
	out.Haze = a.Haze + (b.Haze - a.Haze) * t
	out.StartDistance = a.StartDistance + (b.StartDistance - a.StartDistance) * t
	out.Offset = a.Offset + (b.Offset - a.Offset) * t
	out.Glare = a.Glare + (b.Glare - a.Glare) * t
	out.Color = a.Color:Lerp(b.Color, t)
	out.Decay = a.Decay:Lerp(b.Decay, t)
end

local function blendCloudsInto(out, a: any, b: any, t: number): ()
	out.Cover = a.Cover + (b.Cover - a.Cover) * t
	out.Density = a.Density + (b.Density - a.Density) * t
	out.Color = a.Color:Lerp(b.Color, t)
end

local function newFog(): any
	return {
		Density = 0,
		Haze = 0,
		StartDistance = 0,
		Offset = 0,
		Glare = 0,
		Color = Color3.new(0, 0, 0),
		Decay = Color3.new(0, 0, 0),
	}
end

local function newClouds(): any
	return { Cover = 0, Density = 0, Color = Color3.new(0, 0, 0) }
end

local function transitionDurationFor(fromStage: string?, toStage: string, explicit: number?): number
	if type(explicit) == "number" and explicit == explicit and explicit >= 0 then
		return math.clamp(explicit, 0, 60)
	end
	if toStage == "Squall" or fromStage == "Squall" then
		if toStage == "Squall" then
			return 6 -- Storm -> Squall: 4-8 s
		end
		return 14 -- Squall -> Storm: 10-20 s
	end
	if fromStage == "Lull" and (toStage == "StormBuilding" or toStage == "FullStorm") then
		return 10 -- Lull -> Storm: 8-15 s
	end
	local def = STAGES[toStage]
	return if def ~= nil then def.TransitionDefault else 10
end

local function ensureFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

-- ---------------------------------------------------------------------------
-- Director
-- ---------------------------------------------------------------------------

local StormWeatherDirector = {}

export type StageName =
	"Lull"
	| "StormBuilding"
	| "FullStorm"
	| "Squall"
	| "EyeRelief"
	| "Extreme"

export type DirectorOptions = {
	role: string?,
	stormWeather: any?,
	startStage: string?,
	autoEvents: boolean?,
	seed: number?,
	menuGate: boolean?,
	gustSeedPhase: number?,
}

export type VisibilityProfile = {
	Stage: string,
	SeaState: string,
	FogDensity: number,
	FogHaze: number,
	FogStartDistance: number,
	CloudCover: number,
	CloudDensity: number,
	FarVisibilityStuds: number,
	DecorativeVfxEnableDistance: number,
	DecorativeVfxDisableDistance: number,
}

local function new(parent: Instance?, options: DirectorOptions?)
	local opts: DirectorOptions = if options ~= nil then options else {}
	local root = parent or Workspace
	local role: string = if opts.role == "server" then "server" elseif opts.role == "client" then "client" elseif RunService:IsServer() then "server" else "client"

	local self = setmetatable({}, DirectorInstance)
	self.Parent = root
	self.Role = role
	self.StormWeather = opts.stormWeather
	self.StartStage = resolveStage(opts.startStage) or DEFAULT_STAGE
	self.AutoEvents = opts.autoEvents ~= false
	self.Seed = tonumber(opts.seed) or 20261222
	self.MenuGate = opts.menuGate ~= false
	self._lastPocketApplied = 0
	self._visualsApplied = false
	self._windApplied = false

	self._started = false
	self._destroyed = false
	self._heartbeat = nil
	self._connections = {}
	self._rng = Random.new(math.floor(self.Seed))

	-- current/target state
	self._stage = nil
	self._targetStage = DEFAULT_STAGE
	self._seaState = STAGES[DEFAULT_STAGE].SeaState
	self._lightningMultiplier = STAGES[DEFAULT_STAGE].LightningMultiplier
	self._rainIntensity = STAGES[DEFAULT_STAGE].RainIntensity
	self._stageBeforeSquall = DEFAULT_STAGE
	self._squallHoldUntil = 0
	self._squallKind = ""

	-- fog/clouds/wind concrete values (preallocated, mutated in place)
	self._fogNow = newFog()
	self._fogFrom = newFog()
	self._fogTo = newFog()
	self._cloudsNow = newClouds()
	self._cloudsFrom = newClouds()
	self._cloudsTo = newClouds()
	self._windFrom = STAGES[DEFAULT_STAGE].Wind
	self._windTo = STAGES[DEFAULT_STAGE].Wind
	self._windNow = STAGES[DEFAULT_STAGE].Wind
	self._windBlendStart = 0
	self._windBlendDuration = 0
	-- Shared deterministic gust envelope phase (same value on server and client).
	self._windGustPhase = tonumber(opts.gustSeedPhase) or WindTimeline.DefaultSeedPhase
	self._windGustFactor = 1.0
	self._lastWindWritten = nil
	self._lastWindWriteAt = 0

	self._transitionStart = 0
	self._transitionDuration = 0
	self._transitioning = false
	self._targetProfile = STAGES[DEFAULT_STAGE]

	-- visibility pocket (client-local visual overlay)
	self._pocketActive = false
	self._pocketAmount = 0
	self._pocketElapsed = 0
	self._pocketRise = 5
	self._pocketHold = 8
	self._pocketFall = 7
	self._nextPocketAt = 0

	-- synchronized squall-front prelude (FullStorm -> Squall)
	self._front = {
		Active = false,
		Revision = 0,
		StartTime = 0,
		Duration = 0,
		DirX = 0,
		DirZ = -1,
		Strength = 1,
		Kind = "",
		Hold = 10,
		Progress = 0,
		SmoothProgress = 0,
		Stage = "Idle",
		TimeToArrival = 0,
		BaseRain = STAGES[DEFAULT_STAGE].RainIntensity,
		BaseWind = STAGES[DEFAULT_STAGE].Wind,
		LastRainApplied = -1,
	}
	self._frontBlend = 0
	self._frontOutputWind = STAGES[DEFAULT_STAGE].Wind
	self._frontLastAttrsAt = 0
	self._frontPollAt = 0
	self._eyePollAt = 0
	self._frontFog = newFog()
	self._frontClouds = newClouds()
	self._frontFogEffective = newFog()
	self._frontCloudsEffective = newClouds()

	-- rare EyeRelief calm event (wind-sea/chop fade, long swell preserved)
	self._eyeRelief = {
		Active = false,
		StartTime = 0,
		Rise = EYE_RISE,
		Hold = EYE_HOLD_MIN,
		Fall = EYE_FALL,
		Envelope = 0,
		Stage = "Idle",
		ReturnStarted = false,
		Scale = 1,
	}
	self._eyeReliefScaleApplied = nil
	self._eyeReliefLastAttrsAt = 0
	self._nextEyeReliefAt = 0

	-- Extreme rare-set window (bounded long-swell escalation; VeryHuge baseline)
	self._rareSet = {
		Active = false,
		Revision = 0,
		StartTime = 0,
		Attack = 0,
		Hold = 0,
		Release = 0,
		Boost = tonumber(STAGES.Extreme.RareSetBoost) or 0.42,
		NextStartTime = 0,
		Source = "none",
		Stage = "Idle",
		LastAttrsAt = -math.huge,
	}

	-- lightning cloud pulse
	self._cloudFlashActive = false

	-- replicated/remote state
	self._remoteState = nil
	self._remoteRequest = nil
	self._serverAuthoritative = false
	self._lastServerVersion = -1
	self._stateVersion = 0
	self._serverStartTime = 0
	self._serverDuration = 0

	-- instances + snapshots
	self._atmosphere = nil
	self._atmosphereCreated = false
	self._atmosphereSnap = nil
	self._clouds = nil
	self._cloudsCreated = false
	self._cloudsSnap = nil
	self._globalWindSnap = nil
	self._globalWindCaptured = false
	self._menuBlocked = false
	self._lastWindPushed = nil
	self._lastWindPushAt = 0
	self._lastDebugAt = 0
	self._debugCache = {}
	self._nextSquallAt = 0

	-- sea state controller (resolved lazily; graceful fallback)
	self._seaController = nil
	self._seaControllerChecked = false
	self._visibility = {
		Stage = DEFAULT_STAGE,
		SeaState = self._seaState,
		FogDensity = STAGES[DEFAULT_STAGE].Fog.Density,
		FogHaze = STAGES[DEFAULT_STAGE].Fog.Haze,
		FogStartDistance = STAGES[DEFAULT_STAGE].Fog.StartDistance,
		CloudCover = STAGES[DEFAULT_STAGE].Clouds.Cover,
		CloudDensity = STAGES[DEFAULT_STAGE].Clouds.Density,
		FarVisibilityStuds = STAGES[DEFAULT_STAGE].FarVisibility,
		DecorativeVfxEnableDistance = DEFAULT_VFX_ENABLE_DISTANCE,
		DecorativeVfxDisableDistance = DEFAULT_VFX_DISABLE_DISTANCE,
	}

	return self
end

-- ---------------------------------------------------------------------------
-- Services / helpers bound to instance
-- ---------------------------------------------------------------------------

function DirectorInstance:_now(): number
	return Workspace:GetServerTimeNow()
end

function DirectorInstance:_isMenuBlocked(): boolean
	if self.Role == "server" or self.MenuGate == false then
		return false
	end
	return Workspace:GetAttribute("StormMenuActive") == true
end

function DirectorInstance:_resolveSeaController(): any
	if self._seaController ~= nil then
		return self._seaController
	end
	local ok, controller = pcall(function()
		local shared = ReplicatedStorage:FindFirstChild("OceanShared")
		if shared == nil then
			return nil
		end
		local module = shared:FindFirstChild("SeaStateController")
		if module == nil then
			return nil
		end
		local mod = require(module :: any)
		if type(mod) == "table" or type(mod) == "userdata" then
			local hasState = type(mod.setState) == "function" or type(mod.SetState) == "function"
			local hasScale = type(mod.setWindSeaScale) == "function" or type(mod.clearWindSeaScale) == "function"
			if hasState or hasScale then
				return mod
			end
			if type(mod.new) == "function" then
				local instance = mod.new()
				if instance ~= nil and (type(instance.setState) == "function" or type(instance.SetState) == "function" or type(instance.setWindSeaScale) == "function") then
					return instance
				end
			end
		end
		return nil
	end)
	if ok and controller ~= nil then
		self._seaController = controller
		return controller
	end
	return nil
end

function DirectorInstance:_callSeaMethod(methodName: string, arg: any?): boolean
	local controller = self:_resolveSeaController()
	if controller == nil then
		return false
	end
	local fn = controller[methodName]
	if type(fn) ~= "function" then
		return false
	end
	local ok = pcall(fn, arg)
	if ok then
		return true
	end
	local ok2 = pcall(function()
		controller[methodName](controller, arg)
	end)
	return ok2
end

function DirectorInstance:_applyWindSeaScale(scale: number): ()
	if type(scale) ~= "number" or scale ~= scale then
		return
	end
	local clamped = math.clamp(scale, 0, 4)
	local last = self._eyeReliefScaleApplied
	if last ~= nil and math.abs(clamped - last) < 0.005 then
		return
	end
	self._eyeReliefScaleApplied = clamped
	self:_callSeaMethod("setWindSeaScale", clamped)
end

function DirectorInstance:_clearWindSeaScale(): ()
	if self._eyeReliefScaleApplied == nil then
		return
	end
	self._eyeReliefScaleApplied = nil
	self:_callSeaMethod("clearWindSeaScale", nil)
end

function DirectorInstance:_applySeaState(name: string, duration: number): ()
	self._seaState = name
	local controller = self:_resolveSeaController()
	if controller ~= nil then
		local ok = pcall(function()
			if type(controller.setState) == "function" then
				controller:setState(name, duration)
			elseif type(controller.SetState) == "function" then
				controller:SetState(name, duration)
			end
		end)
		if not ok then
			pcall(function()
				if type(controller.setState) == "function" then
					controller.setState(name, duration)
				elseif type(controller.SetState) == "function" then
					controller.SetState(name, duration)
				end
			end)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Extreme rare set (bounded long-swell escalation on a VeryHuge baseline)
-- ---------------------------------------------------------------------------

function DirectorInstance:_canPublishRareSetAttrs(): boolean
	return self.Role == "server" or not self._serverAuthoritative
end

function DirectorInstance:_rareSetBoost(): number
	local r = self._rareSet
	if r ~= nil then
		local b = tonumber(r.Boost)
		if b ~= nil then
			return b
		end
	end
	return tonumber(STAGES.Extreme.RareSetBoost) or 0.42
end

function DirectorInstance:_rareSetSnapshot(now: number?): any
	local r = self._rareSet
	local t = tonumber(now) or self:_now()
	return RareSetTimeline.windowSnapshot(t, r.StartTime, r.Attack, r.Hold, r.Release, {
		Revision = r.Revision or 0,
		Source = r.Source or "none",
		Boost = self:_rareSetBoost(),
		NextStartTime = r.NextStartTime or 0,
	})
end

function DirectorInstance:_publishRareSetAttrs(force: boolean): ()
	if not self:_canPublishRareSetAttrs() then
		return
	end
	local r = self._rareSet
	local now = self:_now()
	if not force and (now - (r.LastAttrsAt or -math.huge)) < 0.1 then
		return
	end
	r.LastAttrsAt = now
	local snap = self:_rareSetSnapshot(now)
	Workspace:SetAttribute("StormWeatherRareSetRevision", snap.Revision)
	Workspace:SetAttribute("StormWeatherRareSetActive", snap.Active)
	Workspace:SetAttribute("StormWeatherRareSetStage", snap.Stage)
	Workspace:SetAttribute("StormWeatherRareSetStrength", snap.Strength)
	Workspace:SetAttribute("StormWeatherRareSetStartTime", snap.StartTime)
	Workspace:SetAttribute("StormWeatherRareSetAttack", snap.Telegraph)
	Workspace:SetAttribute("StormWeatherRareSetHold", snap.Hold)
	Workspace:SetAttribute("StormWeatherRareSetRelease", snap.Recovery)
	Workspace:SetAttribute("StormWeatherRareSetBoost", snap.Boost)
	Workspace:SetAttribute("StormWeatherRareSetTelegraphEnd", snap.TelegraphEnd)
	Workspace:SetAttribute("StormWeatherRareSetHoldEnd", snap.HoldEnd)
	Workspace:SetAttribute("StormWeatherRareSetReleaseEnd", snap.ReleaseEnd)
	Workspace:SetAttribute("StormWeatherRareSetTimeToPeak", snap.TimeToPeak)
	Workspace:SetAttribute("StormWeatherRareSetTimeToEnd", snap.TimeToEnd)
	Workspace:SetAttribute("StormWeatherRareSetNextStartTime", snap.NextStartTime)
	Workspace:SetAttribute("StormWeatherRareSetSource", snap.Source)
	local inExtreme = self._targetStage == "Extreme" and (snap.Revision or 0) > 0
	Workspace:SetAttribute("StormWeatherRareSetWindow", if inExtreme then snap else nil)
end

function DirectorInstance:_triggerRareSet(startTime: number, source: string): ()
	local def = STAGES.Extreme
	local attack = math.max(tonumber(def.RareSetTelegraphSeconds) or 6, 0)
	local hold = math.max(tonumber(def.RareSetHoldSeconds) or 8, 0)
	local release = math.max(tonumber(def.RareSetRecoverySeconds) or 14, 0)
	local boost = math.clamp(tonumber(def.RareSetBoost) or 0.42, 0, 0.85)
	local startT = RareSetTimeline.quantize(startTime)
	local r = self._rareSet
	r.Revision = (r.Revision or 0) + 1
	r.StartTime = startT
	r.Attack = attack
	r.Hold = hold
	r.Release = release
	r.Boost = boost
	r.Source = source
	r.NextStartTime = 0
	r.Stage = RareSetTimeline.stageAt(self:_now(), startT, attack, hold, release)
	r.Active = r.Stage ~= "Idle"
	-- Global auto escalation stays disabled; drive one bounded manual set.
	self:_callSeaMethod("setEscalationConfig", { Enabled = false, Boost = boost })
	self:_callSeaMethod("triggerRareSet", { startTime = startT, attack = attack, hold = hold, release = release })
	if self:_canPublishRareSetAttrs() then
		self:_publishRareSetAttrs(true)
	end
	self:_publishDebug(true)
end

function DirectorInstance:_clearRareSet(reason: string?): ()
	local r = self._rareSet
	local had = (r.StartTime or 0) > 0 or r.Active == true or (r.NextStartTime or 0) > 0
	r.Revision = (r.Revision or 0)
	r.Active = false
	r.StartTime = 0
	r.Attack = 0
	r.Hold = 0
	r.Release = 0
	r.Stage = "Idle"
	r.Source = if type(reason) == "string" and reason ~= "" then "cleared:" .. reason else "none"
	r.NextStartTime = 0
	if self.Role == "server" or not self._serverAuthoritative then
		self:_callSeaMethod("clearRareSet", nil)
	end
	if self:_canPublishRareSetAttrs() then
		self:_publishRareSetAttrs(true)
	end
	self:_publishDebug(true)
end

function DirectorInstance:_serverPrepareStageRareSet(stageName: string, startTime: number): ()
	if self.Role ~= "server" then
		return
	end
	local r = self._rareSet
	if stageName == "Extreme" then
		local wasExtreme = self._stage == "Extreme"
		if not wasExtreme or (r.StartTime or 0) <= 0 then
			-- Entering Extreme: arm the first bounded rare set immediately
			-- (Telegraph 6 s -> Hold 8 s -> Recovery 14 s, then VeryHuge baseline).
			self:_triggerRareSet(startTime, if self._stage == nil then "initial" else "stage")
		end
	elseif self._stage == "Extreme" or (r.StartTime or 0) > 0 or r.Active == true then
		self:_clearRareSet("stage")
	else
		-- Keep scalar QA attrs and Window consistent on non-Extreme stages.
		r.Source = "none"
		self:_publishRareSetAttrs(true)
	end
end

function DirectorInstance:_advanceRareSet(now: number): ()
	local canLocalDrive = self.Role == "server" or (self.Role == "client" and not self._serverAuthoritative)
	if not canLocalDrive then
		-- Server-authoritative client mirrors the set from replicated attrs/payload.
		return
	end
	local r = self._rareSet
	if self._targetStage ~= "Extreme" then
		if (r.StartTime or 0) > 0 then
			self:_clearRareSet("stage")
		end
		return
	end
	if (r.StartTime or 0) <= 0 then
		return
	end
	local snap = self:_rareSetSnapshot(now)
	local prevStage = r.Stage or "Idle"
	r.Stage = snap.Stage
	r.Active = snap.Active
	if snap.Stage == "Idle" then
		-- Recovery finished: escalation envelope is 0 (back to VeryHuge baseline).
		-- Schedule the next bounded set deterministically while Extreme holds.
		if self.AutoEvents ~= false and (r.NextStartTime or 0) <= 0 then
			local def = STAGES.Extreme
			local interval = tonumber(def.RareSetIntervalSeconds) or 40
			r.NextStartTime = RareSetTimeline.nextStartTime(r.StartTime, r.Attack, r.Hold, r.Release, interval)
			self:_publishRareSetAttrs(true)
		end
		if RareSetTimeline.shouldAutoStart(now, r.NextStartTime, false, self._targetStage) then
			self:_triggerRareSet(now, "auto")
			return
		end
	else
		self:_publishRareSetAttrs(false)
	end
	if r.Stage ~= prevStage then
		self:_publishRareSetAttrs(true)
	end
end

function DirectorInstance:_applyRareSetSnapshot(snap: any): boolean
	if type(snap) ~= "table" then
		return false
	end
	if self.Role ~= "client" or not self._serverAuthoritative then
		return false
	end
	local r = self._rareSet
	local revision = tonumber(snap.Revision) or 0
	local startT = tonumber(snap.StartTime) or 0
	local attack = math.max(tonumber(snap.Telegraph) or tonumber(snap.Attack) or 0, 0)
	local hold = math.max(tonumber(snap.Hold) or 0, 0)
	local release = math.max(tonumber(snap.Recovery) or tonumber(snap.Release) or 0, 0)
	local boost = math.clamp(tonumber(snap.Boost) or self:_rareSetBoost(), 0, 0.85)
	local active = snap.Active == true
	local changed = revision ~= (r.Revision or 0)
		or startT ~= (r.StartTime or 0)
		or attack ~= (r.Attack or 0)
		or hold ~= (r.Hold or 0)
		or release ~= (r.Release or 0)
		or active ~= (r.Active == true)
	r.Revision = revision
	r.StartTime = startT
	r.Attack = attack
	r.Hold = hold
	r.Release = release
	r.Boost = boost
	r.Source = tostring(snap.Source or "none")
	r.NextStartTime = tonumber(snap.NextStartTime) or 0
	r.Active = active
	r.Stage = tostring(snap.Stage or "Idle")
	-- Mirror the server's bounded manual set into this client's shared controller.
	-- Auto escalation stays disabled here too so no other stage can fire a set.
	self:_callSeaMethod("setEscalationConfig", { Enabled = false, Boost = boost })
	if self._targetStage == "Extreme" and startT > 0 and revision > 0 and active then
		self:_callSeaMethod("triggerRareSet", {
			startTime = RareSetTimeline.quantize(startT),
			attack = attack,
			hold = hold,
			release = release,
		})
	else
		self:_callSeaMethod("clearRareSet", nil)
	end
	if changed then
		self:_publishDebug(true)
	end
	return changed
end

function DirectorInstance:_syncRareSetFromAttributes(): ()
	if self.Role ~= "client" or not self._serverAuthoritative then
		return
	end
	local r = self._rareSet
	if self._targetStage ~= "Extreme" then
		if (r.StartTime or 0) > 0 or r.Active == true then
			r.Revision = (r.Revision or 0)
			r.Active = false
			r.StartTime = 0
			r.Attack = 0
			r.Hold = 0
			r.Release = 0
			r.Stage = "Idle"
			r.Source = "none"
			r.NextStartTime = 0
			self:_callSeaMethod("clearRareSet", nil)
			self:_publishDebug(true)
		end
		return
	end
	local snap = {
		Revision = tonumber(Workspace:GetAttribute("StormWeatherRareSetRevision")) or 0,
		StartTime = tonumber(Workspace:GetAttribute("StormWeatherRareSetStartTime")) or 0,
		Active = Workspace:GetAttribute("StormWeatherRareSetActive") == true,
		Stage = Workspace:GetAttribute("StormWeatherRareSetStage"),
		Source = Workspace:GetAttribute("StormWeatherRareSetSource"),
		Telegraph = tonumber(Workspace:GetAttribute("StormWeatherRareSetAttack")) or 0,
		Hold = tonumber(Workspace:GetAttribute("StormWeatherRareSetHold")) or 0,
		Recovery = tonumber(Workspace:GetAttribute("StormWeatherRareSetRelease")) or 0,
		Boost = tonumber(Workspace:GetAttribute("StormWeatherRareSetBoost")),
		NextStartTime = tonumber(Workspace:GetAttribute("StormWeatherRareSetNextStartTime")) or 0,
	}
	local window = Workspace:GetAttribute("StormWeatherRareSetWindow")
	if type(window) == "table" then
		if snap.Telegraph <= 0 then snap.Telegraph = tonumber(window.Telegraph) or 0 end
		if snap.Hold <= 0 then snap.Hold = tonumber(window.Hold) or 0 end
		if snap.Recovery <= 0 then snap.Recovery = tonumber(window.Recovery) or 0 end
		snap.Boost = snap.Boost or tonumber(window.Boost)
		if snap.StartTime <= 0 then snap.StartTime = tonumber(window.StartTime) or 0 end
		if snap.Revision <= 0 then snap.Revision = tonumber(window.Revision) or 0 end
		if snap.NextStartTime <= 0 then snap.NextStartTime = tonumber(window.NextStartTime) or 0 end
	end
	if snap.Revision <= 0 and snap.StartTime <= 0 then
		return
	end
	self:_applyRareSetSnapshot(snap)
end

function DirectorInstance:_ensureAtmosphere(): Atmosphere?
	if self._atmosphere ~= nil and self._atmosphere.Parent ~= nil then
		return self._atmosphere
	end
	local existing = Lighting:FindFirstChildOfClass("Atmosphere")
	if existing ~= nil then
		self._atmosphere = existing :: Atmosphere
		self._atmosphereCreated = false
		if self._atmosphereSnap == nil then
			self._atmosphereSnap = {
				Density = (existing :: Atmosphere).Density,
				Haze = (existing :: Atmosphere).Haze,
				StartDistance = (existing :: any).StartDistance,
				Offset = (existing :: Atmosphere).Offset,
				Glare = (existing :: Atmosphere).Glare,
				Color = (existing :: Atmosphere).Color,
				Decay = (existing :: Atmosphere).Decay,
			}
		end
	else
		local atmo = Instance.new("Atmosphere")
		atmo.Name = "TempestAtmosphere"
		atmo.Parent = Lighting
		self._atmosphere = atmo
		self._atmosphereCreated = true
		self._atmosphereSnap = nil
	end
	return self._atmosphere
end

function DirectorInstance:_ensureClouds(): Clouds?
	local terrain = Workspace.Terrain
	if self._clouds ~= nil and self._clouds.Parent ~= nil then
		return self._clouds
	end
	local existing = terrain:FindFirstChildOfClass("Clouds")
	if existing ~= nil then
		self._clouds = existing :: Clouds
		self._cloudsCreated = false
		if self._cloudsSnap == nil then
			self._cloudsSnap = {
				Enabled = (existing :: Clouds).Enabled,
				Cover = (existing :: Clouds).Cover,
				Density = (existing :: Clouds).Density,
				Color = (existing :: Clouds).Color,
			}
		end
	else
		local clouds = Instance.new("Clouds")
		clouds.Name = "StormCloudLayer"
		clouds.Parent = terrain
		self._clouds = clouds
		self._cloudsCreated = true
		self._cloudsSnap = nil
	end
	return self._clouds
end

function DirectorInstance:_effectiveProfile(): (any, any, number)
	-- Returns effective fog table, cloud table, pocket amount. When neither the
	-- squall-front overlay nor the pocket is active the preallocated base tables
	-- are returned directly.
	local baseFog = self._fogNow
	local baseClouds = self._cloudsNow
	local front = self._front
	if front.Active then
		local visualBlend = math.clamp((front.SmoothProgress or 0) * (front.Strength or 1), 0, 1)
		if visualBlend > 0.0001 then
			blendFogInto(self._frontFog, baseFog, FOG_PROFILES.Squall, visualBlend)
			blendCloudsInto(self._frontClouds, baseClouds, CLOUD_PROFILES.Squall, visualBlend)
			baseFog = self._frontFog
			baseClouds = self._frontClouds
		end
	end
	local amount = self._pocketAmount
	if amount <= 0.0001 then
		return baseFog, baseClouds, 0
	end
	local e = smoothstep01(amount)
	local fog = self._fogEffective or newFog()
	local clouds = self._cloudsEffective or newClouds()
	self._fogEffective = fog
	self._cloudsEffective = clouds
	blendFogInto(fog, baseFog, FOG_PROFILES.Pocket, e)
	blendCloudsInto(clouds, baseClouds, CLOUD_PROFILES.Pocket, e)
	return fog, clouds, e
end

function DirectorInstance:_applyVisuals(flashEnv: number): ()
	local atmo = self:_ensureAtmosphere()
	if atmo ~= nil then
		local fog = self:_effectiveProfile()
		atmo.Density = fog.Density
		atmo.Haze = fog.Haze
		atmo.Offset = fog.Offset
		atmo.Glare = fog.Glare
		atmo.Color = fog.Color
		atmo.Decay = fog.Decay
		pcall(function()
			atmo.StartDistance = fog.StartDistance
		end)
	end
	local clouds = self:_ensureClouds()
	if clouds ~= nil then
		local _, cloudEff = self:_effectiveProfile()
		-- Native Terrain Clouds are disabled for the whole experience (title
		-- and gameplay): dense procedural clouds blanket the clean gradient
		-- sky. Keep Enabled=false / Cover=0 / Density=0 every frame so no
		-- stage, squall-front overlay or pocket can re-enable them.
		clouds.Enabled = false
		clouds.Cover = 0
		clouds.Density = 0
		clouds.Color = cloudEff.Color
		self._cloudFlashActive = false
	end
end

function DirectorInstance:_outputWind(): Vector3
	local base = if self._front.Active then (self._frontOutputWind or self._windNow) else self._windNow
	local now = self:_now()
	local gain = WindTimeline.gustFactor(now, self._windGustPhase)
	self._windGustFactor = gain
	return Vector3.new(base.X * gain, base.Y * gain, base.Z * gain)
end

function DirectorInstance:_pushWindToStorm(): ()
	local storm = self.StormWeather
	if storm == nil then
		return
	end
	local now = self:_now()
	local windOut = self:_outputWind()
	local flat = Vector3.new(windOut.X, 0, windOut.Z)
	if flat.Magnitude < 0.001 then
		return
	end
	flat = flat.Unit
	local last = self._lastWindPushed
	if last == nil or (flat - last).Magnitude > 0.004 or (now - self._lastWindPushAt) > 1.0 then
		self._lastWindPushed = flat
		self._lastWindPushAt = now
		pcall(function()
			if type(storm.setWindDirection) == "function" then
				storm:setWindDirection(flat)
			end
		end)
	end
end

function DirectorInstance:_applyStormStage(stageName: string, duration: number, immediate: boolean): ()
	local def = STAGES[stageName]
	if def == nil then
		return
	end
	local storm = self.StormWeather
	if storm == nil then
		self._rainIntensity = math.clamp(def.RainIntensity, 0, 2.5)
		return
	end
	local presetDuration = if immediate then 0 else math.clamp(duration, 0.3, 6)
	pcall(function()
		if type(storm.setPreset) == "function" then
			storm:setPreset(def.StormPreset, presetDuration)
		end
	end)
	local clampedRain = math.clamp(def.RainIntensity, 0, 2.5)
	if immediate then
		pcall(function()
			if type(storm.setRainIntensity) == "function" then
				storm:setRainIntensity(clampedRain)
			end
		end)
	else
		-- Fade rain intensity over the weather transition using a short task loop
		-- (cancelable by token so rapid stage changes never fight).
		self._rainToken = (self._rainToken or 0) + 1
		local token = self._rainToken
		local fromRain = self._rainIntensity
		local targetRain = clampedRain
		task.spawn(function()
			local steps = 12
			for i = 1, steps do
				if self._destroyed or self._rainToken ~= token then
					return
				end
				task.wait(math.max(0.05, duration / steps))
				if self._destroyed or self._rainToken ~= token then
					return
				end
				local t = smoothstep01(i / steps)
				local value = fromRain + (targetRain - fromRain) * t
				self._rainIntensity = value
				if self._rainToken ~= token then
					return
				end
				pcall(function()
					if type(storm.setRainIntensity) == "function" then
						storm:setRainIntensity(value)
					end
				end)
			end
		end)
	end
	self._rainIntensity = clampedRain
end

-- ---------------------------------------------------------------------------
-- Squall-front prelude + rare EyeRelief calm (inside the single director loop)
-- ---------------------------------------------------------------------------

function DirectorInstance:_canPublishFrontAttrs(): boolean
	return self.Role == "server" or not self._serverAuthoritative
end

function DirectorInstance:_setRainIntensityHook(value: number): ()
	local storm = self.StormWeather
	if storm == nil then
		return
	end
	local clamped = math.clamp(value, 0, 2.5)
	pcall(function()
		if type(storm.setRainIntensity) == "function" then
			storm:setRainIntensity(clamped)
		end
	end)
end

function DirectorInstance:_frontWindAt(progress: number): Vector3
	local f = self._front
	local base = if typeof(f.BaseWind) == "Vector3" then f.BaseWind else self._windNow
	local baseSpeed = base.Magnitude
	local targetSpeed = WIND_PROFILES.Squall.Magnitude
	local speed = FrontTimeline.windSpeed(progress, baseSpeed, targetSpeed, f.Strength)
	local wb = FrontTimeline.windBlend(progress) * f.Strength
	local dx, dz = FrontTimeline.direction(base.X, base.Z, f.DirX, f.DirZ, wb)
	return Vector3.new(dx * speed, 0, dz * speed)
end

function DirectorInstance:_publishFrontAttrs(force: boolean): ()
	if not self:_canPublishFrontAttrs() then
		return
	end
	local now = self:_now()
	if not force and (now - self._frontLastAttrsAt) < 0.12 then
		return
	end
	self._frontLastAttrsAt = now
	local f = self._front
	local windOut = self:_outputWind()
	Workspace:SetAttribute("StormFrontActive", f.Active == true)
	Workspace:SetAttribute("StormFrontRevision", f.Revision or 0)
	Workspace:SetAttribute("StormFrontStartTime", f.StartTime or 0)
	Workspace:SetAttribute("StormFrontDuration", f.Duration or 0)
	Workspace:SetAttribute("StormFrontDirX", f.DirX or 0)
	Workspace:SetAttribute("StormFrontDirZ", f.DirZ or -1)
	Workspace:SetAttribute("StormFrontStrength", f.Strength or 0)
	Workspace:SetAttribute("StormFrontProgress", f.Progress or 0)
	Workspace:SetAttribute("StormFrontStage", f.Stage or "Idle")
	Workspace:SetAttribute("StormFrontTimeToArrival", f.TimeToArrival or 0)
	Workspace:SetAttribute("StormFrontWindSpeed", windOut.Magnitude)
end

function DirectorInstance:_tryStartFront(kind: string?, hold: number?, durationOverride: number?, strengthOverride: number?): boolean
	local now = self:_now()
	local state = {
		FrontActive = self._front.Active,
		Transitioning = self._transitioning,
		Stage = self._targetStage,
		EyeReliefActive = self._eyeRelief.Active,
	}
	if self._targetStage ~= "FullStorm" or not FrontTimeline.canStart(state) then
		return false
	end
	if self:_isMenuBlocked() then
		return false
	end
	local dur = tonumber(durationOverride)
	if dur == nil or dur ~= dur then
		dur = self._rng:NextNumber(FRONT_MIN_DURATION, FRONT_MAX_DURATION)
	end
	dur = math.clamp(dur, 6, 40)
	local str = tonumber(strengthOverride)
	if str == nil or str ~= str then
		str = self._rng:NextNumber(FRONT_MIN_STRENGTH, FRONT_MAX_STRENGTH)
	end
	str = math.clamp(str, 0.1, 1)
	-- Approach direction tracks the squall wind heading with bounded jitter.
	local sx = WIND_PROFILES.Squall.X
	local sz = WIND_PROFILES.Squall.Z
	local sm = math.max(0.0001, math.sqrt(sx * sx + sz * sz))
	sx /= sm
	sz /= sm
	local ang = math.rad(self._rng:NextNumber(-FRONT_DIR_JITTER_DEG, FRONT_DIR_JITTER_DEG))
	local ca, sa = math.cos(ang), math.sin(ang)
	local dirX = sx * ca - sz * sa
	local dirZ = sx * sa + sz * ca
	local f = self._front
	f.Active = true
	f.Revision = (f.Revision or 0) + 1
	f.StartTime = now
	f.Duration = dur
	f.DirX = dirX
	f.DirZ = dirZ
	f.Strength = str
	f.Kind = if type(kind) == "string" and kind ~= "" then kind else "HeavyRain"
	f.Hold = if type(hold) == "number" and hold == hold then math.clamp(hold, 2, 60) else 10
	f.Progress = 0
	f.SmoothProgress = 0
	f.Stage = "Warning"
	f.TimeToArrival = dur * FRONT_WIND_SHIFT_END
	f.BaseRain = self._rainIntensity
	f.BaseWind = self._windNow
	f.LastRainApplied = -1
	f.WindSpeed = self._windNow.Magnitude
	self._frontBlend = 0
	self._frontOutputWind = self._windNow
	-- Cancel any in-flight rain tween so it never fights the front blend.
	self._rainToken = (self._rainToken or 0) + 1
	self:_publishFrontAttrs(true)
	self:_publishDebug(true)
	return true
end

function DirectorInstance:_cancelFront(reason: string?): ()
	local f = self._front
	if not f.Active then
		return
	end
	f.Active = false
	f.Progress = 0
	f.SmoothProgress = 0
	f.Stage = "Idle"
	f.TimeToArrival = 0
	f.Kind = ""
	f.LastRainApplied = -1
	self._frontBlend = 0
	self._frontOutputWind = self._windNow
	self._rainToken = (self._rainToken or 0) + 1
	local def = STAGES[self._targetStage]
	local baseRain = if def ~= nil then def.RainIntensity else STAGES.FullStorm.RainIntensity
	self._rainIntensity = baseRain
	self:_setRainIntensityHook(baseRain)
	if self:_canPublishFrontAttrs() then
		f.Revision = (f.Revision or 0) + 1
		self:_publishFrontAttrs(true)
	end
	self:_publishDebug(true)
end

function DirectorInstance:_completeFront(now: number): ()
	local f = self._front
	if not f.Active then
		return
	end
	-- Bake the arrival look into the base profile so the handoff to the
	-- existing Squall transition never snaps (fog/cloud/wind all continuous).
	local strength = f.Strength or 1
	blendFogInto(self._frontFog, self._fogNow, FOG_PROFILES.Squall, math.clamp(strength, 0, 1))
	blendCloudsInto(self._frontClouds, self._cloudsNow, CLOUD_PROFILES.Squall, math.clamp(strength, 0, 1))
	copyFogInto(self._fogNow, self._frontFog)
	copyCloudsInto(self._cloudsNow, self._frontClouds)
	local endWind = self:_frontWindAt(1)
	self._windNow = endWind
	self._windFrom = endWind
	self._windBlendDuration = 0
	self._frontOutputWind = endWind
	local kind = if type(f.Kind) == "string" and f.Kind ~= "" then f.Kind else "HeavyRain"
	local hold = f.Hold or 10
	f.Active = false
	f.Progress = 1
	f.SmoothProgress = 1
	f.Stage = "Arrival"
	f.TimeToArrival = 0
	f.WindSpeed = endWind.Magnitude
	self._frontBlend = 0
	if self:_canPublishFrontAttrs() then
		f.Revision = (f.Revision or 0) + 1
	end
	self:_publishFrontAttrs(true)
	if self.Role == "server" then
		self:_setServerStage("Squall", FRONT_HANDOFF_DURATION, { Kind = kind, SkipFront = true })
		self._squallHoldUntil = now + FRONT_HANDOFF_DURATION + hold
	else
		self._stageBeforeSquall = "FullStorm"
		self:_beginTransition("Squall", FRONT_HANDOFF_DURATION, now, { Kind = kind })
		self._squallHoldUntil = now + FRONT_HANDOFF_DURATION + hold
	end
end

function DirectorInstance:_advanceFront(now: number): boolean
	local f = self._front
	if not f.Active then
		if self._frontBlend ~= 0 then
			self._frontBlend = 0
			self._frontOutputWind = self._windNow
			return true
		end
		return false
	end
	local p = FrontTimeline.progress(f.StartTime, f.Duration, now)
	f.Progress = p
	f.SmoothProgress = FrontTimeline.smooth(p)
	f.Stage = FrontTimeline.stage(p)
	f.TimeToArrival = FrontTimeline.timeToArrival(f.StartTime, f.Duration, now)
	self._frontBlend = FrontTimeline.windBlend(p) * (f.Strength or 1)
	local windOut = self:_frontWindAt(p)
	f.WindSpeed = windOut.Magnitude
	self._frontOutputWind = windOut
	local baseRain = if type(f.BaseRain) == "number" then f.BaseRain else STAGES.FullStorm.RainIntensity
	local targetRain = STAGES.Squall.RainIntensity
	local rain = baseRain + (targetRain - baseRain) * FrontTimeline.rainBlend(p) * (f.Strength or 1)
	if math.abs(rain - (f.LastRainApplied or -999)) > 0.004 then
		f.LastRainApplied = rain
		self._rainIntensity = rain
		self:_setRainIntensityHook(rain)
	end
	if p >= 1 then
		if self.Role ~= "server" and self._serverAuthoritative then
			-- Wait for the server's completion attrs / Squall state handoff.
			return true
		end
		self:_completeFront(now)
		return true
	end
	self:_publishFrontAttrs(false)
	return true
end

function DirectorInstance:_syncFrontFromAttributes(force: boolean?): ()
	if self.Role == "server" or not self._serverAuthoritative then
		return
	end
	local activeAttr = Workspace:GetAttribute("StormFrontActive") == true
	local rev = tonumber(Workspace:GetAttribute("StormFrontRevision")) or 0
	local f = self._front
	if not force and rev == (f.Revision or 0) and activeAttr == (f.Active == true) then
		return
	end
	local attrs = {
		StormFrontActive = activeAttr,
		StormFrontRevision = rev,
		StormFrontStartTime = Workspace:GetAttribute("StormFrontStartTime"),
		StormFrontDuration = Workspace:GetAttribute("StormFrontDuration"),
		StormFrontDirX = Workspace:GetAttribute("StormFrontDirX"),
		StormFrontDirZ = Workspace:GetAttribute("StormFrontDirZ"),
		StormFrontStrength = Workspace:GetAttribute("StormFrontStrength"),
		StormFrontStage = Workspace:GetAttribute("StormFrontStage"),
		StormFrontProgress = Workspace:GetAttribute("StormFrontProgress"),
	}
	local state = FrontTimeline.reconstruct(attrs, self:_now())
	local wasActive = f.Active == true
	local hadProgress = (f.Progress or 0) > 0
	f.Revision = state.Revision
	f.StartTime = state.StartTime
	f.Duration = state.Duration
	f.DirX = state.DirX
	f.DirZ = state.DirZ
	f.Strength = state.Strength
	f.Active = state.Active
	if state.Active then
		if not wasActive then
			f.BaseRain = self._rainIntensity
			f.BaseWind = self._windNow
			f.LastRainApplied = -1
			self._rainToken = (self._rainToken or 0) + 1
		end
		f.Progress = state.Progress
		f.SmoothProgress = state.SmoothProgress
		f.Stage = state.Stage
		f.TimeToArrival = state.TimeToArrival
		self._frontBlend = state.WindBlend
	else
		local completed = state.Complete or (wasActive and hadProgress and state.Stage == "Arrival")
		if completed then
			-- Late-join / handoff: adopt the arrival wind so the incoming Squall
			-- transition starts from the same vector the server used. Skip if a
			-- transition is already running (duplicate delayed attr delivery).
			if not self._transitioning then
				if f.BaseWind == nil then
					f.BaseWind = self._windNow
				end
				local endWind = self:_frontWindAt(1)
				self._windNow = endWind
				self._frontOutputWind = endWind
			end
		elseif wasActive then
			-- Interrupted/cancelled: restore base wind and rain immediately.
			self._frontBlend = 0
			self._frontOutputWind = self._windNow
			local def = STAGES[self._targetStage]
			local baseRain = if def ~= nil then def.RainIntensity else STAGES.FullStorm.RainIntensity
			self._rainIntensity = baseRain
			self:_setRainIntensityHook(baseRain)
			f.LastRainApplied = -1
		end
		f.Progress = if state.Complete then 1 else 0
		f.SmoothProgress = if state.Complete then 1 else 0
		f.Stage = state.Stage
		f.TimeToArrival = 0
		f.Kind = ""
		if completed then
			f.LastRainApplied = -1
		end
		self._frontBlend = 0
	end
end

function DirectorInstance:_publishEyeReliefAttrs(force: boolean): ()
	if not self:_canPublishFrontAttrs() then
		return
	end
	local now = self:_now()
	if not force and (now - self._eyeReliefLastAttrsAt) < 0.15 then
		return
	end
	self._eyeReliefLastAttrsAt = now
	local e = self._eyeRelief
	Workspace:SetAttribute("StormEyeReliefActive", e.Active == true)
	Workspace:SetAttribute("StormEyeReliefStartTime", e.StartTime or 0)
	Workspace:SetAttribute("StormEyeReliefRise", e.Rise or EYE_RISE)
	Workspace:SetAttribute("StormEyeReliefHold", e.Hold or EYE_HOLD_MIN)
	Workspace:SetAttribute("StormEyeReliefFall", e.Fall or EYE_FALL)
	Workspace:SetAttribute("StormEyeReliefStage", e.Stage or "Idle")
	Workspace:SetAttribute("StormEyeReliefProgress", e.Envelope or 0)
	Workspace:SetAttribute("StormEyeReliefWindSeaScale", e.Scale or 1)
end

function DirectorInstance:_startEyeRelief(): boolean
	local now = self:_now()
	local e = self._eyeRelief
	if e.Active or self._front.Active or self._transitioning or self._targetStage ~= "FullStorm" then
		return false
	end
	if self:_isMenuBlocked() then
		return false
	end
	e.Active = true
	e.StartTime = now
	e.Rise = EYE_RISE
	e.Hold = self._rng:NextNumber(EYE_HOLD_MIN, EYE_HOLD_MAX)
	e.Fall = EYE_FALL
	e.Envelope = 0
	e.Stage = "Entering"
	e.ReturnStarted = false
	e.Scale = 1
	self._eyeReliefScaleApplied = nil
	-- Keep the current sea state (long swell) and fade only WindSea+Chop.
	local sea = self._seaState or STAGES.FullStorm.SeaState
	local extra = { Kind = "EyeRelief", SeaState = sea }
	self:_publishEyeReliefAttrs(true)
	if self.Role == "server" then
		self:_setServerStage("EyeRelief", e.Rise, extra)
	else
		self:_beginTransition("EyeRelief", e.Rise, now, extra)
	end
	self:_publishEyeReliefAttrs(true)
	self:_publishDebug(true)
	return true
end

function DirectorInstance:_stopEyeRelief(reason: string?): ()
	local e = self._eyeRelief
	if not e.Active and self._eyeReliefScaleApplied == nil then
		return
	end
	e.Active = false
	e.Envelope = 0
	e.Stage = "Idle"
	e.ReturnStarted = false
	e.Scale = 1
	self:_clearWindSeaScale()
	self:_publishEyeReliefAttrs(true)
end

function DirectorInstance:_advanceEyeRelief(now: number): ()
	if self.Role ~= "server" and self._serverAuthoritative then
		if (now - self._eyePollAt) >= 0.1 then
			self._eyePollAt = now
			self:_syncEyeReliefFromAttributes(false)
		end
		return
	end
	local e = self._eyeRelief
	if not e.Active then
		return
	end
	local elapsed = now - e.StartTime
	local env = EyeReliefTimeline.envelope(elapsed, e.Rise, e.Hold, e.Fall)
	local stage = EyeReliefTimeline.stage(elapsed, e.Rise, e.Hold, e.Fall)
	e.Envelope = env
	e.Stage = stage
	local scale = EyeReliefTimeline.windSeaScale(env, EYE_MIN_WIND_SEA_SCALE)
	e.Scale = scale
	self:_applyWindSeaScale(scale)
	if not e.ReturnStarted and elapsed >= e.Rise + e.Hold then
		e.ReturnStarted = true
		local extra = { Kind = "EyeReliefEnd", SeaState = self._seaState }
		if self.Role == "server" then
			self:_setServerStage("FullStorm", e.Fall, extra)
		else
			self:_beginTransition("FullStorm", e.Fall, now, extra)
		end
	end
	if elapsed >= EyeReliefTimeline.totalDuration(e.Rise, e.Hold, e.Fall) then
		e.Active = false
		e.Envelope = 0
		e.Stage = "Idle"
		e.Scale = 1
		self:_clearWindSeaScale()
		if self.AutoEvents ~= false then
			self._nextEyeReliefAt = now + self._rng:NextNumber(EYE_INTERVAL_MIN, EYE_INTERVAL_MAX)
		end
		self:_publishEyeReliefAttrs(true)
		return
	end
	self:_publishEyeReliefAttrs(false)
end

function DirectorInstance:_syncEyeReliefFromAttributes(force: boolean?): ()
	if self.Role == "server" or not self._serverAuthoritative then
		return
	end
	local e = self._eyeRelief
	local activeAttr = Workspace:GetAttribute("StormEyeReliefActive") == true
	if activeAttr then
		local startTime = tonumber(Workspace:GetAttribute("StormEyeReliefStartTime")) or 0
		local rise = tonumber(Workspace:GetAttribute("StormEyeReliefRise")) or EYE_RISE
		local hold = tonumber(Workspace:GetAttribute("StormEyeReliefHold")) or EYE_HOLD_MIN
		local fall = tonumber(Workspace:GetAttribute("StormEyeReliefFall")) or EYE_FALL
		e.Active = true
		e.StartTime = startTime
		e.Rise = rise
		e.Hold = hold
		e.Fall = fall
		local elapsed = self:_now() - startTime
		local env = EyeReliefTimeline.envelope(elapsed, rise, hold, fall)
		e.Envelope = env
		e.Stage = EyeReliefTimeline.stage(elapsed, rise, hold, fall)
		local scale = EyeReliefTimeline.windSeaScale(env, EYE_MIN_WIND_SEA_SCALE)
		e.Scale = scale
		self:_applyWindSeaScale(scale)
	else
		if e.Active or self._eyeReliefScaleApplied ~= nil then
			e.Active = false
			e.Envelope = 0
			e.Stage = "Idle"
			e.Scale = 1
			self:_clearWindSeaScale()
		end
	end
end

function DirectorInstance:_beginTransition(stageName: string, duration: number?, startTime: number?, options: any?): ()
	local def = STAGES[stageName]
	if def == nil then
		return
	end
	local now = self:_now()
	local tStart = if type(startTime) == "number" then startTime else now
	local prevStage = self._stage
	local dur = transitionDurationFor(prevStage, stageName, duration)
	if prevStage == nil then
		dur = 0
	end
	local immediate = dur <= 0.0001

	-- Cancel any in-flight tween by capturing the current concrete values.
	copyFogInto(self._fogFrom, self._fogNow)
	copyCloudsInto(self._cloudsFrom, self._cloudsNow)
	self._windFrom = self._windNow

	copyFogInto(self._fogTo, def.Fog)
	copyCloudsInto(self._cloudsTo, def.Clouds)
	self._windTo = def.Wind

	self._transitionStart = tStart
	self._transitionDuration = dur
	self._transitioning = not immediate
	self._targetStage = stageName
	self._targetProfile = def
	self._stage = stageName

	local windDur = if immediate then 0 else math.clamp(dur > 0 and dur or 6, 2.5, 8)
	self._windBlendStart = tStart
	self._windBlendDuration = windDur

	if immediate then
		copyFogInto(self._fogNow, def.Fog)
		copyCloudsInto(self._cloudsNow, def.Clouds)
		self._windNow = def.Wind
	else
		local alpha = math.clamp((now - tStart) / dur, 0, 1)
		if alpha > 0 then
			local s = smoothstep01(alpha)
			blendFogInto(self._fogNow, self._fogFrom, self._fogTo, s)
			blendCloudsInto(self._cloudsNow, self._cloudsFrom, self._cloudsTo, s)
			local windAlpha = math.clamp((now - self._windBlendStart) / math.max(0.001, windDur), 0, 1)
			self._windNow = self._windFrom:Lerp(self._windTo, smoothstep01(windAlpha))
		end
	end

	self._lightningMultiplier = def.LightningMultiplier
	local seaName = if options ~= nil and type(options.SeaState) == "string" then options.SeaState else def.SeaState
	self:_applySeaState(seaName, dur)
	self:_applyStormStage(stageName, dur, immediate)
	-- Client-local fallback (no server state): drive the Extreme rare set locally.
	-- Server role arms it in _publishServerState; server-authoritative clients
	-- mirror the replicated snapshot instead.
	if self.Role ~= "server" and not self._serverAuthoritative then
		if stageName == "Extreme" and prevStage ~= "Extreme" then
			self:_triggerRareSet(tStart, if prevStage == nil then "initial" else "stage")
		elseif stageName ~= "Extreme" and prevStage == "Extreme" then
			self:_clearRareSet("stage")
		end
	end
	self:_pushWindToStorm()
	self:_publishDebug(true)
end

function DirectorInstance:_advanceVisuals(now: number): ()
	local changed = false
	if self._transitioning then
		local alpha = math.clamp((now - self._transitionStart) / math.max(0.0001, self._transitionDuration), 0, 1)
		local s = smoothstep01(alpha)
		blendFogInto(self._fogNow, self._fogFrom, self._fogTo, s)
		blendCloudsInto(self._cloudsNow, self._cloudsFrom, self._cloudsTo, s)
		if alpha >= 1 then
			copyFogInto(self._fogNow, self._fogTo)
			copyCloudsInto(self._cloudsNow, self._cloudsTo)
			self._transitioning = false
		end
		changed = true
	end
	-- GlobalWind blends over several seconds independently of the fog tween.
	if self._windBlendDuration > 0 then
		local wa = math.clamp((now - self._windBlendStart) / self._windBlendDuration, 0, 1)
		self._windNow = self._windFrom:Lerp(self._windTo, smoothstep01(wa))
		if wa >= 1 then
			self._windNow = self._windTo
			self._windBlendDuration = 0
		end
		changed = true
	end
	-- Synchronized squall-front prelude overlay (wind/rain/fog/clouds toward Squall).
	if self:_advanceFront(now) then
		changed = true
	end
	return changed
end

function DirectorInstance:_readFlashEnv(): number
	local bolt = tonumber(Workspace:GetAttribute("StormLightningFlash")) or 0
	local sheet = tonumber(Workspace:GetAttribute("StormSheetFlash")) or 0
	local clientBolt = tonumber(Workspace:GetAttribute("StormLightningBoltFlash")) or 0
	return math.max(0, bolt, sheet * 0.75, clientBolt * 0.9)
end

function DirectorInstance:_readPocketAmount(now: number, dt: number): number
	-- Rare storm visibility pockets: only while FullStorm and not in a transition.
	if self._stage ~= "FullStorm" or self._transitioning then
		if self._pocketAmount > 0 then
			self._pocketAmount = math.max(0, self._pocketAmount - dt / 3)
		end
		self._pocketActive = false
		return self._pocketAmount
	end
	if self.AutoEvents ~= false then
		if not self._pocketActive and now >= self._nextPocketAt and self._nextPocketAt > 0 then
			self._pocketActive = true
			self._pocketElapsed = 0
			self._pocketRise = 5
			self._pocketHold = self._rng:NextNumber(8, 14)
			self._pocketFall = 7
		end
		if self._pocketActive then
			self._pocketElapsed += dt
			local t = self._pocketElapsed
			if t < self._pocketRise then
				self._pocketAmount = t / self._pocketRise
			elseif t < self._pocketRise + self._pocketHold then
				self._pocketAmount = 1
			elseif t < self._pocketRise + self._pocketHold + self._pocketFall then
				self._pocketAmount = 1 - (t - self._pocketRise - self._pocketHold) / self._pocketFall
			else
				self._pocketActive = false
				self._pocketAmount = 0
				self._nextPocketAt = now + self._rng:NextNumber(75, 165)
			end
			return math.clamp(self._pocketAmount, 0, 1)
		end
	end
	return 0
end

function DirectorInstance:_publishDebug(force: boolean): ()
	local now = self:_now()
	if not force and (now - self._lastDebugAt) < 0.2 then
		return
	end
	self._lastDebugAt = now
	local fog, clouds = self:_effectiveProfile()
	local profile = self._visibility
	profile.Stage = self._targetStage
	profile.SeaState = self._seaState
	profile.FogDensity = fog.Density
	profile.FogHaze = fog.Haze
	profile.FogStartDistance = fog.StartDistance
	profile.CloudCover = clouds.Cover
	profile.CloudDensity = clouds.Density
	profile.FarVisibilityStuds = if self._targetProfile ~= nil then self._targetProfile.FarVisibility else 1200
	profile.DecorativeVfxEnableDistance = DEFAULT_VFX_ENABLE_DISTANCE
	profile.DecorativeVfxDisableDistance = DEFAULT_VFX_DISABLE_DISTANCE

	local dbg = self.Parent:FindFirstChild("PoolDebug")
	if dbg == nil then
		dbg = ensureFolder(self.Parent, "PoolDebug")
	end
	local cache = self._debugCache
	local function set(key: string, value: any)
		if cache[key] ~= value then
			cache[key] = value
			dbg:SetAttribute(key, value)
		end
	end
	set("StormWeatherStage", self._targetStage)
	set("StormWeatherTargetStage", self._targetStage)
	set("StormWeatherSeaState", self._seaState)
	set("StormFogDensity", fog.Density)
	set("StormFogHaze", fog.Haze)
	set("StormFogStartDistance", fog.StartDistance)
	set("StormFogOffset", fog.Offset)
	set("StormCloudCover", clouds.Cover)
	set("StormCloudDensity", clouds.Density)
	set("StormCloudColorR", clouds.Color.R)
	set("StormCloudColorG", clouds.Color.G)
	set("StormCloudColorB", clouds.Color.B)
	local windOut = self:_outputWind()
	set("StormWindX", windOut.X)
	set("StormWindY", windOut.Y)
	set("StormWindZ", windOut.Z)
	set("StormWindSpeed", windOut.Magnitude)
	set("StormWindGustFactor", self._windGustFactor or 1)
	set("StormLightningFrequencyMultiplier", self._lightningMultiplier)
	set("StormWeatherRainIntensity", self._rainIntensity)
	set("StormWeatherVisibilityPocket", self._pocketAmount > 0.01)
	set("StormFrontActive", self._front.Active == true)
	set("StormFrontStage", self._front.Stage or "Idle")
	set("StormFrontProgress", self._front.Progress or 0)
	set("StormFrontTimeToArrival", self._front.TimeToArrival or 0)
	set("StormFrontWindSpeed", windOut.Magnitude)
	set("StormEyeReliefActive", self._eyeRelief.Active == true)
	set("StormEyeReliefStage", self._eyeRelief.Stage or "Idle")
	set("StormEyeReliefEnvelope", self._eyeRelief.Envelope or 0)
	set("StormEyeReliefWindSeaScale", self._eyeRelief.Scale or 1)
	local rareSnap = self:_rareSetSnapshot(now)
	set("StormWeatherRareSetActive", rareSnap.Active)
	set("StormWeatherRareSetStage", rareSnap.Stage)
	set("StormWeatherRareSetStrength", rareSnap.Strength)
	set("StormWeatherRareSetStartTime", rareSnap.StartTime)
	set("StormWeatherRareSetTelegraph", rareSnap.Telegraph)
	set("StormWeatherRareSetHold", rareSnap.Hold)
	set("StormWeatherRareSetRecovery", rareSnap.Recovery)
	set("StormWeatherRareSetTimeToPeak", rareSnap.TimeToPeak)
	set("StormWeatherRareSetTimeToEnd", rareSnap.TimeToEnd)
	set("StormWeatherRareSetNextStartTime", rareSnap.NextStartTime)
	set("StormWeatherRareSetRevision", rareSnap.Revision)
	set("StormWeatherRareSetSource", rareSnap.Source)
	set("StormWeatherExtremePolicy", if self._targetStage == "Extreme" then (STAGES.Extreme.ExtremePolicy or "") else "")
	set("StormWeatherDirectorRole", self.Role)
	set("StormWeatherVisibilityProfile", string.format(
		"%s | sea=%s | fog=%.2f/%.2f/start%d | clouds=%.2f/%.2f | far=%d",
		self._targetStage,
		self._seaState,
		fog.Density,
		fog.Haze,
		math.floor(fog.StartDistance + 0.5),
		clouds.Cover,
		clouds.Density,
		profile.FarVisibilityStuds
	))
	local mult = tonumber(self._lightningMultiplier) or 1
	if mult ~= mult then
		mult = 1
	end
	mult = math.clamp(mult, 0.5, 1.5)
	if cache._workspaceLightningMultiplier ~= mult then
		cache._workspaceLightningMultiplier = mult
		Workspace:SetAttribute("StormLightningFrequencyMultiplier", mult)
	end
	if self:_canPublishRareSetAttrs() then
		local gust = self._windGustFactor or 1
		if cache._workspaceGustFactor ~= gust then
			cache._workspaceGustFactor = gust
			Workspace:SetAttribute("StormWindGustFactor", gust)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Replication (server role)
-- ---------------------------------------------------------------------------

function DirectorInstance:_ensureRemote(name: string): RemoteEvent?
	local existing = ReplicatedStorage:FindFirstChild(name)
	if existing ~= nil and existing:IsA("RemoteEvent") then
		return existing
	end
	if existing ~= nil then
		return nil
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = ReplicatedStorage
	return remote
end

function DirectorInstance:_publishServerState(stageName: string, duration: number, startTime: number, extra: any?): ()
	local def = STAGES[stageName]
	if def == nil then
		return
	end
	self._targetStage = stageName
	-- Entering/leaving Extreme arms/clears the bounded rare set and publishes
	-- StormWeatherRareSetWindow (Telegraph/Hold/Recovery + runtime window).
	self:_serverPrepareStageRareSet(stageName, startTime)
	self._stateVersion += 1
	local version = self._stateVersion
	local seaName = if extra ~= nil and type(extra.SeaState) == "string" then extra.SeaState else def.SeaState
	local payload = {
		Stage = stageName,
		SeaState = seaName,
		StartTime = startTime,
		Duration = duration,
		StormPreset = def.StormPreset,
		RainIntensity = def.RainIntensity,
		LightningMultiplier = def.LightningMultiplier,
		Wind = def.Wind,
		Version = version,
		Kind = if extra ~= nil and type(extra.Kind) == "string" then extra.Kind else "",
		RareSet = self:_rareSetSnapshot(self:_now()),
	}
	Workspace:SetAttribute("StormWeatherStage", stageName)
	Workspace:SetAttribute("StormWeatherTargetStage", stageName)
	Workspace:SetAttribute("StormWeatherSeaState", seaName)
	Workspace:SetAttribute("StormWeatherStateStart", startTime)
	Workspace:SetAttribute("StormWindGustPhase", tonumber(self._windGustPhase) or 0)
	Workspace:SetAttribute("StormWeatherStateDuration", duration)
	Workspace:SetAttribute("StormWeatherLightningMultiplier", def.LightningMultiplier)
	Workspace:SetAttribute("StormWeatherStateVersion", version)
	Workspace:SetAttribute("StormWeatherExtremePolicy", if stageName == "Extreme" then (def.ExtremePolicy or "VeryHugeSustained+RareSet") else "")
	-- Existing StormLightningServer scheduler remains authoritative; steer its
	-- frequency through the preset attribute it already listens to (calm 42-95s,
	-- overcast 14-34s, storm 3-8.5s). The finer Stage.LightningMultiplier is
	-- published as StormLightningFrequencyMultiplier / StormWeatherLightningMultiplier.
	local lightningPreset = if stageName == "Lull"
		then "calm"
		elseif stageName == "StormBuilding" or stageName == "EyeRelief" then "normal"
		else "storm"
	Workspace:SetAttribute("StormOceanPreset", lightningPreset)
	local remote = self._remoteState or self:_ensureRemote(REMOTE_STATE_NAME)
	self._remoteState = remote
	if remote ~= nil then
		remote:FireAllClients(payload)
	end
	-- Server role also applies authoritative GlobalWind smoothly in its own step.
	self:_beginTransition(stageName, duration, startTime, extra)
end

function DirectorInstance:_setServerStage(stageName: string, duration: number?, extra: any?): boolean
	if self.Role ~= "server" then
		return false
	end
	local def = STAGES[stageName]
	if def == nil then
		return false
	end
	local now = self:_now()
	local fromStage = self._targetStage
	local skipFront = extra ~= nil and (extra.SkipFront == true or extra.Kind == "SquallPreCommit")
	if stageName == "Squall" and not skipFront then
		if self._front.Active or self._transitioning or fromStage == "Squall" then
			return false
		end
	end
	if stageName == "Squall" and fromStage == "FullStorm" and not skipFront then
		-- FullStorm -> Squall always runs the synchronized squall-front prelude.
		if self._eyeRelief.Active then
			return false
		end
		local kind = if extra ~= nil and type(extra.Kind) == "string" then extra.Kind else "HeavyRain"
		local hold = if extra ~= nil then tonumber(extra.Hold) else nil
		local frontDuration = if extra ~= nil then tonumber(extra.FrontDuration) else nil
		return self:_tryStartFront(kind, hold, frontDuration)
	end
	-- Any other stage change interrupts/cancels an in-flight prelude.
	if self._front.Active then
		self:_cancelFront("Interrupted")
	end
	local isEyeStage = stageName == "EyeRelief"
	local isEyeEnd = extra ~= nil and extra.Kind == "EyeReliefEnd"
	if self._eyeRelief.Active and not isEyeStage and not isEyeEnd then
		self:_stopEyeRelief("Interrupted")
	end
	local dur = transitionDurationFor(fromStage, stageName, duration)
	if stageName ~= "Squall" then
		self._squallHoldUntil = 0
		self._squallKind = ""
	end
	if stageName == "Squall" and fromStage ~= "Squall" then
		self._stageBeforeSquall = fromStage
	end
	self._targetStage = stageName
	self:_publishServerState(stageName, dur, now, extra)
	return true
end

function DirectorInstance:_startServerAutoEvents(now: number): ()
	self._pocketActive = false
	self._nextPocketAt = now + self._rng:NextNumber(75, 165)
	if self.AutoEvents == false then
		self._nextSquallAt = 0
		self._nextEyeReliefAt = 0
		return
	end
	self._nextSquallAt = now + self._rng:NextNumber(150, 260)
	self._nextEyeReliefAt = now + self._rng:NextNumber(EYE_INTERVAL_MIN, EYE_INTERVAL_MAX)
end

function DirectorInstance:_serverStep(dt: number): ()
	local now = self:_now()
	local changed = self:_advanceVisuals(now)
	local windOut = self:_outputWind()
	-- Gust envelope changes continuously: publish at a slow 10 Hz cadence (plus
	-- immediately on stage/front changes). Deterministic from shared server time.
	if (changed or self._lastWindWritten == nil or (now - (self._lastWindWriteAt or 0)) >= 0.1)
		and self._lastWindWritten ~= windOut then
		Workspace.GlobalWind = windOut
		self._lastWindWritten = windOut
		self._lastWindWriteAt = now
	end

	-- Optional rare squall every several minutes while in FullStorm.
	-- The front prelude runs first and commits the existing Squall transition.
	if self.AutoEvents ~= false and now >= self._nextSquallAt and self._nextSquallAt > 0 then
		if self._targetStage == "FullStorm"
			and not self._transitioning
			and not self._front.Active
			and not self._eyeRelief.Active then
			local hold = self._rng:NextNumber(8, 14)
			if self:_tryStartFront("AutoSquall", hold) then
				self._nextSquallAt = now + self._rng:NextNumber(150, 260)
			else
				self._nextSquallAt = now + EYE_RETRY_SECONDS
			end
		else
			self._nextSquallAt = now + EYE_RETRY_SECONDS
		end
	end
	-- Rare EyeRelief calm event while in FullStorm (never during front/Squall).
	if self.AutoEvents ~= false
		and self._nextEyeReliefAt > 0
		and now >= self._nextEyeReliefAt
		and not self._eyeRelief.Active then
		if self._targetStage == "FullStorm"
			and not self._transitioning
			and not self._front.Active then
			local roll = self._rng:NextNumber()
			if EyeReliefTimeline.shouldStart(now, self._nextEyeReliefAt, roll, EYE_RARITY) then
				if not self:_startEyeRelief() then
					self._nextEyeReliefAt = now + EYE_RETRY_SECONDS
				end
			else
				self._nextEyeReliefAt = now + self._rng:NextNumber(EYE_INTERVAL_MIN, EYE_INTERVAL_MAX)
			end
		else
			self._nextEyeReliefAt = now + EYE_RETRY_SECONDS
		end
	end
	self:_advanceEyeRelief(now)
	self:_advanceRareSet(now)
	if self._targetStage == "Squall" and self._squallHoldUntil > 0 and now >= self._squallHoldUntil then
		local back = if STAGES[self._stageBeforeSquall] ~= nil and self._stageBeforeSquall ~= "Squall" then self._stageBeforeSquall else "FullStorm"
		self._squallHoldUntil = 0
		self:_setServerStage(back, 14, { Kind = "SquallEnd" })
	end
	self:_publishFrontAttrs(false)
	self:_publishDebug(false)
end

-- ---------------------------------------------------------------------------
-- Client application
-- ---------------------------------------------------------------------------

function DirectorInstance:_syncFromAttributes(): boolean
	local stageName = resolveStage(Workspace:GetAttribute("StormWeatherStage"))
	if stageName == nil then
		return false
	end
	local version = tonumber(Workspace:GetAttribute("StormWeatherStateVersion")) or 0
	if version <= self._lastServerVersion then
		return true
	end
	self._lastServerVersion = version
	self._serverAuthoritative = true
	local startTime = tonumber(Workspace:GetAttribute("StormWeatherStateStart")) or self:_now()
	local duration = tonumber(Workspace:GetAttribute("StormWeatherStateDuration")) or 0
	local seaName = resolveSeaState(Workspace:GetAttribute("StormWeatherSeaState"))
	local mult = tonumber(Workspace:GetAttribute("StormWeatherLightningMultiplier"))
	local def = STAGES[stageName]
	self._seaState = seaName or def.SeaState
	self._lightningMultiplier = mult or def.LightningMultiplier
	self._pocketActive = false
	self._pocketAmount = 0
	self._nextPocketAt = self:_now() + self._rng:NextNumber(75, 165)
	-- Apply from exact server timestamp/duration; late joiners jump to the
	-- current interpolated pose automatically (alpha clamped 0..1).
	self:_syncFrontFromAttributes(true)
	self:_beginTransition(stageName, duration, startTime, { SeaState = self._seaState })
	self:_syncEyeReliefFromAttributes(true)
	self:_syncRareSetFromAttributes()
	return true
end

function DirectorInstance:_handleReplicatedPayload(payload: any): ()
	if type(payload) ~= "table" then
		return
	end
	local version = tonumber(payload.Version) or 0
	if version < self._lastServerVersion then
		return
	end
	local stageName = resolveStage(payload.Stage)
	if stageName == nil then
		return
	end
	if version == self._lastServerVersion and self._serverAuthoritative then
		return
	end
	self._lastServerVersion = version
	self._serverAuthoritative = true
	local startTime = tonumber(payload.StartTime) or self:_now()
	local duration = tonumber(payload.Duration) or 0
	local seaName = resolveSeaState(payload.SeaState)
	local def = STAGES[stageName]
	self._seaState = seaName or def.SeaState
	local mult = tonumber(payload.LightningMultiplier)
	self._lightningMultiplier = mult or def.LightningMultiplier
	self._pocketActive = false
	self._pocketAmount = 0
	self._nextPocketAt = self:_now() + self._rng:NextNumber(75, 165)
	self:_syncFrontFromAttributes(true)
	self:_beginTransition(stageName, duration, startTime, { SeaState = self._seaState })
	self:_syncEyeReliefFromAttributes(true)
	if type(payload.RareSet) == "table" then
		self:_applyRareSetSnapshot(payload.RareSet)
	else
		self:_syncRareSetFromAttributes()
	end
	if payload.Kind == "SquallEnd" then
		self._squallHoldUntil = 0
	elseif stageName == "Squall" then
		self._squallHoldUntil = startTime + duration + 10 -- display only; server ends it
	end
end

function DirectorInstance:_clientStep(dt: number): ()
	if self:_isMenuBlocked() then
		self._visualsApplied = false
		self._windApplied = false
		return
	end
	if not self._visualsApplied then
		self:_applyVisuals(self:_readFlashEnv())
		self._visualsApplied = true
	end
	local now = self:_now()
	if self._serverAuthoritative and (now - self._frontPollAt) >= 0.1 then
		self._frontPollAt = now
		self:_syncFrontFromAttributes(false)
	end
	local changed = self:_advanceVisuals(now)
	if not self._windApplied then
		changed = true
		self._windApplied = true
	end

	-- Client-local fallback state machine (used only when no server state exists).
	if not self._serverAuthoritative then
		-- Rare EyeRelief calm event (server mirrors the same event on clients).
		if self.AutoEvents ~= false
			and self._nextEyeReliefAt > 0
			and now >= self._nextEyeReliefAt
			and not self._eyeRelief.Active then
			if self._targetStage == "FullStorm"
				and not self._transitioning
				and not self._front.Active then
				local roll = self._rng:NextNumber()
				if EyeReliefTimeline.shouldStart(now, self._nextEyeReliefAt, roll, EYE_RARITY) then
					if not self:_startEyeRelief() then
						self._nextEyeReliefAt = now + EYE_RETRY_SECONDS
					end
				else
					self._nextEyeReliefAt = now + self._rng:NextNumber(EYE_INTERVAL_MIN, EYE_INTERVAL_MAX)
				end
			else
				self._nextEyeReliefAt = now + EYE_RETRY_SECONDS
			end
		end
		if self.AutoEvents ~= false and now >= self._nextSquallAt and self._nextSquallAt > 0 then
			if self._targetStage == "FullStorm"
				and not self._transitioning
				and not self._front.Active
				and not self._eyeRelief.Active then
				local hold = self._rng:NextNumber(8, 14)
				self._stageBeforeSquall = "FullStorm"
				if self:_tryStartFront("AutoSquall", hold) then
					self._nextSquallAt = now + self._rng:NextNumber(150, 260)
				else
					self._nextSquallAt = now + EYE_RETRY_SECONDS
				end
			else
				self._nextSquallAt = now + EYE_RETRY_SECONDS
			end
		end
		if self._targetStage == "Squall" and self._squallHoldUntil > 0 and now >= self._squallHoldUntil then
			local back = if STAGES[self._stageBeforeSquall] ~= nil and self._stageBeforeSquall ~= "Squall" then self._stageBeforeSquall else "FullStorm"
			self._squallHoldUntil = 0
			self:_beginTransition(back, 14, now, { Kind = "SquallEnd" })
		end
	end
	self:_advanceEyeRelief(now)
	self:_advanceRareSet(now)

	-- Storm visibility pockets (client-local visual overlay, FullStorm only).
	local pocket = self:_readPocketAmount(now, dt)
	if math.abs(pocket - self._lastPocketApplied) > 0.0005 then
		self._lastPocketApplied = pocket
		changed = true
	end

	local flashEnv = self:_readFlashEnv()
	if flashEnv > 0.005 or self._cloudFlashActive then
		changed = true
	end
	if changed then
		self:_applyVisuals(flashEnv)
	end
	-- Deterministic gust envelope from shared server time. Only the client-local
	-- fallback writes Workspace.GlobalWind; when a server director is authoritative
	-- its replicated GlobalWind is the single source of truth (no double-apply).
	local windOut = self:_outputWind()
	if self.Role ~= "client" or not self._serverAuthoritative then
		if (changed or self._lastWindWritten == nil or (now - (self._lastWindWriteAt or 0)) >= 0.1)
			and self._lastWindWritten ~= windOut then
			Workspace.GlobalWind = windOut
			self._lastWindWritten = windOut
			self._lastWindWriteAt = now
		end
	end
	self:_pushWindToStorm()
	self:_publishDebug(false)
end

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

function DirectorInstance:_startClient(now: number): ()
	local ok, remote = pcall(function()
		return ReplicatedStorage:FindFirstChild(REMOTE_STATE_NAME)
	end)
	if ok and remote ~= nil and remote:IsA("RemoteEvent") then
		self._remoteState = remote
		table.insert(self._connections, remote.OnClientEvent:Connect(function(payload)
			self:_handleReplicatedPayload(payload)
		end))
	end
	for _, attr in ipairs({
		"StormWeatherStateVersion",
		"StormWeatherStage",
		"StormWeatherStateStart",
		"StormWeatherStateDuration",
		"StormWeatherSeaState",
	}) do
		table.insert(self._connections, Workspace:GetAttributeChangedSignal(attr):Connect(function()
			self:_syncFromAttributes()
		end))
	end
	for _, attr in ipairs({
		"StormFrontRevision",
		"StormFrontActive",
		"StormEyeReliefActive",
		"StormEyeReliefStartTime",
	}) do
		table.insert(self._connections, Workspace:GetAttributeChangedSignal(attr):Connect(function()
			self:_syncFrontFromAttributes(false)
			self:_syncEyeReliefFromAttributes(false)
		end))
	end
	for _, attr in ipairs({
		"StormWeatherRareSetRevision",
		"StormWeatherRareSetActive",
		"StormWeatherExtremePolicy",
	}) do
		table.insert(self._connections, Workspace:GetAttributeChangedSignal(attr):Connect(function()
			self:_syncRareSetFromAttributes()
		end))
	end
	-- Wait for authoritative state if present; else local fallback.
	local synced = self:_syncFromAttributes()
	if not synced then
		self._serverAuthoritative = false
		local startStage = resolveStage(self.StartStage) or DEFAULT_STAGE
		local def = STAGES[startStage]
		self._nextSquallAt = now + self._rng:NextNumber(150, 260)
		self._nextPocketAt = now + self._rng:NextNumber(75, 165)
		self._nextEyeReliefAt = now + self._rng:NextNumber(EYE_INTERVAL_MIN, EYE_INTERVAL_MAX)
		self:_beginTransition(startStage, 0, now, { SeaState = def.SeaState })
	else
		-- Late join: reconstruct any active prelude / calm from replicated attrs.
		self:_syncFrontFromAttributes(true)
		self:_syncEyeReliefFromAttributes(true)
		self:_syncRareSetFromAttributes()
	end
	-- If menu gate is active, visuals are applied as soon as it releases.
	if not self:_isMenuBlocked() then
		self:_applyVisuals(0)
		if self.Role ~= "client" or not self._serverAuthoritative then
			local w = self:_outputWind()
			Workspace.GlobalWind = w
			self._lastWindWritten = w
			self._lastWindWriteAt = now
		else
			-- Server-authoritative client: server-replicated GlobalWind stays the
			-- single source of truth; only mirror the deterministic gust factor.
			self:_outputWind()
		end
		self._visualsApplied = true
		self._windApplied = true
	end
	self:_pushWindToStorm()
end

function DirectorInstance:_startServer(now: number): ()
	self._remoteState = self:_ensureRemote(REMOTE_STATE_NAME)
	self._remoteRequest = self:_ensureRemote(REMOTE_REQUEST_NAME)
	-- Ensure the single Atmosphere and Clouds exist (server side defaults; clients
	-- tween their local replicas from replicated state).
	self:_ensureAtmosphere()
	self:_ensureClouds()
	self:_captureGlobalWind()
	local startStage = resolveStage(self.StartStage) or DEFAULT_STAGE
	local def = STAGES[startStage]
	self._stateVersion = 0
	self._serverAuthoritative = true
	pcall(function()
		Workspace:SetAttribute("StormWindGustPhase", tonumber(self._windGustPhase) or 0)
	end)
	-- Only the Extreme stage may drive rare long-swell sets; keep SeaStateController's
	-- built-in auto schedule off globally.
	self:_callSeaMethod("setEscalationConfig", { Enabled = false })
	self._pocketActive = false
	self._nextPocketAt = now + self._rng:NextNumber(75, 165)
	self._stage = nil
	self:_publishServerState(startStage, 0, now, { SeaState = def.SeaState, Kind = "Initial" })
	self:_applyVisuals(0)
	self:_startServerAutoEvents(now)
	self:_publishFrontAttrs(true)
	self:_publishEyeReliefAttrs(true)
	-- Client stage requests are a Studio-only debug route. Production weather is
	-- owned by server-only services (StormWeatherDirector server API / voyage
	-- director) and replicated outward; clients cannot mutate global weather.
	local allowDebugRequest = RunService:IsStudio() == true
		and Workspace:GetAttribute("StormWeatherSetStageDebugAllowed") ~= false
	if allowDebugRequest and self._remoteRequest ~= nil then
		local requestTimes = {}
		table.insert(self._connections, self._remoteRequest.OnServerEvent:Connect(function(player, payload)
			if RunService:IsStudio() ~= true or Workspace:GetAttribute("StormWeatherSetStageDebugAllowed") == false then
				return
			end
			local now = os.clock()
			if requestTimes[player] ~= nil and now - requestTimes[player] < 0.25 then
				return
			end
			requestTimes[player] = now
			if type(payload) ~= "table" then
				return
			end
			local action = payload.Action
			if action == "SetStormStage" then
				local stageName = resolveStage(payload.Stage)
				if stageName ~= nil then
					self:_setServerStage(stageName, tonumber(payload.Duration))
				end
			elseif action == "SetSquall" then
				local hold = math.clamp(tonumber(payload.Duration) or 10, 2, 60)
				local fromStage = self._targetStage
				if fromStage ~= "Squall" then
					self._stageBeforeSquall = fromStage
				end
				local kind = if type(payload.Kind) == "string" then payload.Kind else "HeavyRain"
				local accepted = self:_setServerStage("Squall", 6, { Kind = kind, Hold = hold })
				if accepted and not self._front.Active then
					self._squallHoldUntil = self:_now() + 6 + hold
				end
			elseif action == "SetSeaState" then
				local seaName = resolveSeaState(payload.SeaState)
				if seaName ~= nil then
					self:_applySeaState(seaName, tonumber(payload.Duration) or 0)
					Workspace:SetAttribute("StormWeatherSeaState", seaName)
				end
			end
		end))
		table.insert(self._connections, Players.PlayerRemoving:Connect(function(player)
			requestTimes[player] = nil
		end))
	end
	local initialWind = self:_outputWind()
	Workspace.GlobalWind = initialWind
	self._lastWindWritten = initialWind
	self._lastWindWriteAt = now
end

function DirectorInstance:_captureGlobalWind(): ()
	if not self._globalWindCaptured then
		local ok, value = pcall(function()
			return Workspace.GlobalWind
		end)
		if ok then
			self._globalWindSnap = value
			self._globalWindCaptured = true
		end
	end
end

function DirectorInstance:start(): boolean
	if self._destroyed then
		return false
	end
	if self._started then
		return true
	end
	self._started = true
	local now = self:_now()
	if self.Role == "server" then
		self:_startServer(now)
	else
		self:_startClient(now)
	end
	self._heartbeat = RunService.Heartbeat:Connect(function(dt: number)
		if self._destroyed then
			return
		end
		if self.Role == "server" then
			self:_serverStep(dt)
		else
			self:_clientStep(dt)
		end
	end)
	return true
end

function DirectorInstance:stop(): ()
	if self._heartbeat ~= nil then
		self._heartbeat:Disconnect()
		self._heartbeat = nil
	end
	for _, conn in ipairs(self._connections) do
		conn:Disconnect()
	end
	table.clear(self._connections)
	self._started = false
	if self._front.Active then
		self:_cancelFront("Stop")
	end
	if self._eyeRelief.Active then
		self:_stopEyeRelief("Stop")
	end
	self:_clearWindSeaScale()
	if self._rareSet.Active or (self._rareSet.StartTime or 0) > 0 then
		self:_callSeaMethod("clearRareSet", nil)
		self._rareSet.Active = false
		self._rareSet.StartTime = 0
		self._rareSet.Stage = "Idle"
		self._rareSet.NextStartTime = 0
		self._rareSet.Source = "none"
	end
	if self.Role == "client" then
		if self._atmosphereCreated and self._atmosphere ~= nil then
			self._atmosphere:Destroy()
		elseif self._atmosphere ~= nil and self._atmosphereSnap ~= nil then
			local snap = self._atmosphereSnap
			self._atmosphere.Density = snap.Density
			self._atmosphere.Haze = snap.Haze
			self._atmosphere.Offset = snap.Offset
			self._atmosphere.Glare = snap.Glare
			self._atmosphere.Color = snap.Color
			self._atmosphere.Decay = snap.Decay
			pcall(function()
				self._atmosphere.StartDistance = snap.StartDistance
			end)
		end
		self._atmosphere = nil
		if self._cloudsCreated and self._clouds ~= nil then
			self._clouds:Destroy()
		elseif self._clouds ~= nil and self._cloudsSnap ~= nil then
			local snap = self._cloudsSnap
			self._clouds.Enabled = snap.Enabled
			self._clouds.Cover = snap.Cover
			self._clouds.Density = snap.Density
			self._clouds.Color = snap.Color
		end
		self._clouds = nil
		if self._globalWindCaptured and self._globalWindSnap ~= nil then
			pcall(function()
				Workspace.GlobalWind = self._globalWindSnap
			end)
		end
	else
		if self._globalWindCaptured and self._globalWindSnap ~= nil then
			pcall(function()
				Workspace.GlobalWind = self._globalWindSnap
			end)
		end
	end
end

function DirectorInstance:destroy(): ()
	if self._destroyed then
		return
	end
	self:stop()
	self._destroyed = true
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

function DirectorInstance:_clientRequest(payload: any): boolean
	if self.Role ~= "client" then
		return false
	end
	-- Only Studio's comparison/debug tooling may send stage requests. A production
	-- client mirrors authoritative state and never asks to mutate the shared cycle.
	if RunService:IsStudio() ~= true then
		return false
	end
	if self._remoteRequest == nil or self._remoteRequest.Parent == nil then
		local existing = ReplicatedStorage:FindFirstChild(REMOTE_REQUEST_NAME)
		if existing ~= nil and existing:IsA("RemoteEvent") then
			self._remoteRequest = existing
		end
	end
	if self._remoteRequest ~= nil and self._remoteRequest.Parent ~= nil then
		pcall(function()
			self._remoteRequest:FireServer(payload)
		end)
		return true
	end
	return false
end

function DirectorInstance:SetStormStage(stageName: string, duration: number?): boolean
	if self._destroyed then
		return false
	end
	local resolved = resolveStage(stageName)
	if resolved == nil then
		return false
	end
	if self.Role == "server" then
		return self:_setServerStage(resolved, duration)
	end
	-- Client with a live server: Studio debug may ask the server; production
	-- clients are mirrors and must never start a private weather transition.
	if self:_clientRequest({ Action = "SetStormStage", Stage = resolved, Duration = duration }) then
		return true
	end
	if self._serverAuthoritative then
		return false
	end
	local now = self:_now()
	if resolved == "Squall" then
		if self._front.Active or self._transitioning or self._eyeRelief.Active or self._targetStage == "Squall" then
			return false
		end
		if self._targetStage == "FullStorm" then
			self._stageBeforeSquall = "FullStorm"
			self._nextPocketAt = now + self._rng:NextNumber(75, 165)
			return self:_tryStartFront("HeavyRain", 10, duration)
		end
	end
	if self._front.Active then
		self:_cancelFront("Interrupted")
	end
	if self._eyeRelief.Active and resolved ~= "EyeRelief" then
		self:_stopEyeRelief("Interrupted")
	end
	if resolved ~= "Squall" then
		self._squallHoldUntil = 0
		self._squallKind = ""
	end
	if resolved == "Squall" and self._targetStage ~= "Squall" then
		self._stageBeforeSquall = self._targetStage
	end
	self._nextPocketAt = now + self._rng:NextNumber(75, 165)
	self:_beginTransition(resolved, duration, now)
	return true
end

function DirectorInstance:SetSeaState(seaName: string, duration: number?): boolean
	if self._destroyed then
		return false
	end
	local resolved = resolveSeaState(seaName)
	if resolved == nil then
		return false
	end
	if self:_clientRequest({ Action = "SetSeaState", SeaState = resolved, Duration = duration }) then
		return true
	end
	if self._serverAuthoritative then
		return false
	end
	self:_applySeaState(resolved, tonumber(duration) or 0)
	Workspace:SetAttribute("StormWeatherSeaState", resolved)
	self:_publishDebug(true)
	return true
end

function DirectorInstance:SetSquall(kind: string?, duration: number?): boolean
	if self._destroyed then
		return false
	end
	local hold = if type(duration) == "number" and duration == duration then math.clamp(duration, 2, 60) else 10
	local squallKind = if type(kind) == "string" and kind ~= "" then kind else "HeavyRain"
	if self:_clientRequest({ Action = "SetSquall", Kind = squallKind, Duration = hold }) then
		return true
	end
	if self._serverAuthoritative then
		return false
	end
	local now = self:_now()
	if self._targetStage ~= "Squall" then
		self._stageBeforeSquall = self._targetStage
	end
	self._squallKind = squallKind
	self._nextPocketAt = now + self._rng:NextNumber(75, 165)
	if self.Role == "server" then
		local accepted = self:_setServerStage("Squall", 6, { Kind = squallKind, Hold = hold })
		if accepted and not self._front.Active then
			self._squallHoldUntil = now + 6 + hold
		end
		return accepted
	end
	if self._front.Active or self._transitioning or self._eyeRelief.Active or self._targetStage == "Squall" then
		return false
	end
	if self._targetStage == "FullStorm" then
		return self:_tryStartFront(squallKind, hold)
	end
	self:_beginTransition("Squall", 6, now, { Kind = squallKind })
	self._squallHoldUntil = now + 6 + hold
	return true
end

function DirectorInstance:GetCurrentWind(): Vector3
	return self:_outputWind()
end

function DirectorInstance:GetCurrentSeaState(): string
	local controller = self:_resolveSeaController()
	if controller ~= nil then
		local ok, value = pcall(function()
			if type(controller.getCurrent) == "function" then
				return controller:getCurrent()
			elseif type(controller.GetCurrent) == "function" then
				return controller:GetCurrent()
			end
			return nil
		end)
		if ok and type(value) == "string" and value ~= "" then
			return value
		end
	end
	return self._seaState
end

function DirectorInstance:GetCurrentVisibilityProfile(): VisibilityProfile
	local fog, clouds = self:_effectiveProfile()
	local def = self._targetProfile or STAGES[self._targetStage]
	return {
		Stage = self._targetStage,
		SeaState = self:GetCurrentSeaState(),
		FogDensity = fog.Density,
		FogHaze = fog.Haze,
		FogStartDistance = fog.StartDistance,
		CloudCover = clouds.Cover,
		CloudDensity = clouds.Density,
		FarVisibilityStuds = if def ~= nil then def.FarVisibility else 1200,
		DecorativeVfxEnableDistance = DEFAULT_VFX_ENABLE_DISTANCE,
		DecorativeVfxDisableDistance = DEFAULT_VFX_DISABLE_DISTANCE,
	}
end

-- ---------------------------------------------------------------------------
-- Module-level singleton helpers (mirror the API for callers without an instance)
-- ---------------------------------------------------------------------------

local defaultInstance: any = nil

function StormWeatherDirector.getDefault(): any
	if defaultInstance == nil or defaultInstance._destroyed then
		defaultInstance = new(Workspace, {
			role = if RunService:IsServer() then "server" else "client",
		})
		defaultInstance:start()
	end
	return defaultInstance
end

function StormWeatherDirector.SetStormStage(stageName: string, duration: number?): boolean
	return StormWeatherDirector.getDefault():SetStormStage(stageName, duration)
end

function StormWeatherDirector.SetSeaState(seaName: string, duration: number?): boolean
	return StormWeatherDirector.getDefault():SetSeaState(seaName, duration)
end

function StormWeatherDirector.SetSquall(kind: string?, duration: number?): boolean
	return StormWeatherDirector.getDefault():SetSquall(kind, duration)
end

function StormWeatherDirector.GetCurrentWind(): Vector3
	return StormWeatherDirector.getDefault():GetCurrentWind()
end

function StormWeatherDirector.GetCurrentSeaState(): string
	return StormWeatherDirector.getDefault():GetCurrentSeaState()
end

function StormWeatherDirector.GetCurrentVisibilityProfile(): VisibilityProfile
	return StormWeatherDirector.getDefault():GetCurrentVisibilityProfile()
end

StormWeatherDirector.new = new
StormWeatherDirector.FogProfiles = FOG_PROFILES
StormWeatherDirector.CloudProfiles = CLOUD_PROFILES
StormWeatherDirector.Stages = STAGES
StormWeatherDirector.DefaultStage = DEFAULT_STAGE
StormWeatherDirector.FrontTimeline = FrontTimeline
StormWeatherDirector.EyeReliefTimeline = EyeReliefTimeline
StormWeatherDirector.WindTimeline = WindTimeline
StormWeatherDirector.RareSetTimeline = RareSetTimeline

return StormWeatherDirector
