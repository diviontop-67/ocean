--!nonstrict
--[[
	StormWeatherDirector — single source of truth for Tempest Tide gameplay weather.

	Owns:
	  * ONE Atmosphere under Lighting (far-fog system; legacy FogStart/FogEnd/FogColor
	    are never written) with per-stage profiles and cancelable smooth transitions.
	  * ONE native Clouds instance under Workspace.Terrain (Cover / Density / Color),
	    tweened with the same stage transitions and briefly pulse-lifted by lightning
	    then restored to the exact baseline colour.
	  * Workspace.GlobalWind as a smoothly blended vector (~Vector3(22, 0, -10) in
	    FullStorm); StormWeather rain/mist/curtains follow its normalised direction.
	  * Stage state machine (Lull / StormBuilding / FullStorm / Squall / EyeRelief /
	    optional Extreme), optional rare squall escalation, rare storm visibility pockets.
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
		Density = 0.13,
		Haze = 0.90,
		StartDistance = 270,
		Offset = 0.22,
		Glare = 0.02,
		Color = rgb(166, 169, 168),
		Decay = rgb(91, 96, 100),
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
	-- Restrained native dynamic Clouds (38.9.5): cover 0.65-0.78, density
	-- 0.30-0.45, neutral storm grey. The skybox carries the storm structure.
	Lull = { Cover = 0.58, Density = 0.24, Color = rgb(118, 119, 118) },
	StormBuilding = { Cover = 0.64, Density = 0.28, Color = rgb(112, 113, 112) },
	FullStorm = { Cover = 0.72, Density = 0.38, Color = rgb(104, 105, 103) },
	Squall = { Cover = 0.78, Density = 0.44, Color = rgb(92, 94, 94) },
	Extreme = { Cover = 0.80, Density = 0.46, Color = rgb(86, 88, 89) },
	Eye = { Cover = 0.55, Density = 0.22, Color = rgb(120, 121, 120) },
	Pocket = { Cover = 0.62, Density = 0.28, Color = rgb(112, 113, 112) },
}

-- Wind vectors (studs/sec); all stages share the GlobalWind heading ~ (22, 0, -10).
local WIND_PROFILES = {
	Lull = Vector3.new(10, 0, -4.55),
	StormBuilding = Vector3.new(16, 0, -7.27),
	FullStorm = Vector3.new(22, 0, -10),
	Squall = Vector3.new(34, 0, -15.45),
	Extreme = Vector3.new(40, 0, -18.18),
	Eye = Vector3.new(14, 0, -6.36),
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
		StormPreset = "overcast",
		FarVisibility = 1600,
		TransitionDefault = 10,
	},
	StormBuilding = {
		Name = "StormBuilding",
		Label = "Storm Building",
		Fog = {
			Density = 0.11,
			Haze = 0.82,
			StartDistance = 315,
			Offset = 0.22,
			Glare = 0.02,
			Color = rgb(148, 153, 154),
			Decay = rgb(82, 88, 93),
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
		SeaState = "VeryHuge",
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
			if type(mod.setState) == "function" or type(mod.SetState) == "function" then
				return mod
			end
			if type(mod.new) == "function" then
				local instance = mod.new()
				if instance ~= nil and (type(instance.setState) == "function" or type(instance.SetState) == "function") then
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
	-- Returns effective fog table, cloud table, pocket amount. When the pocket is
	-- inactive the preallocated base tables are returned directly.
	local amount = self._pocketAmount
	if amount <= 0.0001 then
		return self._fogNow, self._cloudsNow, 0
	end
	local e = smoothstep01(amount)
	local fog = self._fogEffective or newFog()
	local clouds = self._cloudsEffective or newClouds()
	self._fogEffective = fog
	self._cloudsEffective = clouds
	blendFogInto(fog, self._fogNow, FOG_PROFILES.Pocket, e)
	blendCloudsInto(clouds, self._cloudsNow, CLOUD_PROFILES.Pocket, e)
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
		-- World reveal gate: keep native Clouds off until this client's local
		-- reveal opens (WorldRevealClient owns the pre-reveal sky/cloud state).
		local blockClouds = Workspace:GetAttribute("LocalSkyOwner") == "WorldReveal"
			and Workspace:GetAttribute("WorldRevealed") ~= true
		clouds.Enabled = not blockClouds
		clouds.Cover = cloudEff.Cover
		clouds.Density = cloudEff.Density
		local lift = math.clamp(flashEnv, 0, 1.5)
		if lift > 0.005 then
			clouds.Color = cloudEff.Color:Lerp(FLASH_CLOUD_COLOR, math.clamp(lift * 0.58, 0, 0.62))
			self._cloudFlashActive = true
		else
			-- Exact baseline restore (including after lightning pulses).
			clouds.Color = cloudEff.Color
			self._cloudFlashActive = false
		end
	end
end

function DirectorInstance:_pushWindToStorm(): ()
	local storm = self.StormWeather
	if storm == nil then
		return
	end
	local now = self:_now()
	local flat = Vector3.new(self._windNow.X, 0, self._windNow.Z)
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
	set("StormWindX", self._windNow.X)
	set("StormWindY", self._windNow.Y)
	set("StormWindZ", self._windNow.Z)
	set("StormWindSpeed", self._windNow.Magnitude)
	set("StormLightningFrequencyMultiplier", self._lightningMultiplier)
	set("StormWeatherRainIntensity", self._rainIntensity)
	set("StormWeatherVisibilityPocket", self._pocketAmount > 0.01)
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
	if cache._workspaceLightningMultiplier ~= self._lightningMultiplier then
		cache._workspaceLightningMultiplier = self._lightningMultiplier
		Workspace:SetAttribute("StormLightningFrequencyMultiplier", self._lightningMultiplier)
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
	}
	Workspace:SetAttribute("StormWeatherStage", stageName)
	Workspace:SetAttribute("StormWeatherSeaState", seaName)
	Workspace:SetAttribute("StormWeatherStateStart", startTime)
	Workspace:SetAttribute("StormWeatherStateDuration", duration)
	Workspace:SetAttribute("StormWeatherLightningMultiplier", def.LightningMultiplier)
	Workspace:SetAttribute("StormWeatherStateVersion", version)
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
	if self.AutoEvents == false then
		self._nextSquallAt = 0
		return
	end
	self._nextSquallAt = now + self._rng:NextNumber(150, 260)
	self._pocketActive = false
	self._nextPocketAt = now + self._rng:NextNumber(75, 165)
end

function DirectorInstance:_serverStep(dt: number): ()
	local now = self:_now()
	local changed = self:_advanceVisuals(now)
	if changed then
		Workspace.GlobalWind = self._windNow
	end
	if self._windBlendDuration == 0 and self._lastWindWritten ~= self._windNow then
		-- Initial write / exact target sync.
		Workspace.GlobalWind = self._windNow
	end
	self._lastWindWritten = self._windNow

	-- Optional rare squall every several minutes while in FullStorm.
	if self.AutoEvents ~= false and now >= self._nextSquallAt and self._nextSquallAt > 0 then
		if self._targetStage == "FullStorm" and not self._transitioning then
			local hold = self._rng:NextNumber(8, 14)
			self:_setServerStage("Squall", 6, { Kind = "AutoSquall" })
			self._squallHoldUntil = now + 6 + hold
			self._nextSquallAt = now + self._rng:NextNumber(150, 260)
		else
			self._nextSquallAt = now + 20
		end
	end
	if self._targetStage == "Squall" and self._squallHoldUntil > 0 and now >= self._squallHoldUntil then
		local back = if STAGES[self._stageBeforeSquall] ~= nil and self._stageBeforeSquall ~= "Squall" then self._stageBeforeSquall else "FullStorm"
		self._squallHoldUntil = 0
		self:_setServerStage(back, 14, { Kind = "SquallEnd" })
	end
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
	self:_beginTransition(stageName, duration, startTime, { SeaState = self._seaState })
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
	self:_beginTransition(stageName, duration, startTime, { SeaState = self._seaState })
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
	local changed = self:_advanceVisuals(now)
	if not self._windApplied then
		changed = true
		self._windApplied = true
	end

	-- Client-local fallback state machine (used only when no server state exists).
	if not self._serverAuthoritative then
		if self.AutoEvents ~= false and now >= self._nextSquallAt and self._nextSquallAt > 0 then
			if self._targetStage == "FullStorm" and not self._transitioning then
				local hold = self._rng:NextNumber(8, 14)
				self._stageBeforeSquall = "FullStorm"
				self:_beginTransition("Squall", 6, now, { Kind = "AutoSquall" })
				self._squallHoldUntil = now + 6 + hold
				self._nextSquallAt = now + self._rng:NextNumber(150, 260)
			else
				self._nextSquallAt = now + 20
			end
		end
		if self._targetStage == "Squall" and self._squallHoldUntil > 0 and now >= self._squallHoldUntil then
			local back = if STAGES[self._stageBeforeSquall] ~= nil and self._stageBeforeSquall ~= "Squall" then self._stageBeforeSquall else "FullStorm"
			self._squallHoldUntil = 0
			self:_beginTransition(back, 14, now, { Kind = "SquallEnd" })
		end
	end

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
	if changed then
		Workspace.GlobalWind = self._windNow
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
	-- Wait for authoritative state if present; else local fallback.
	local synced = self:_syncFromAttributes()
	if not synced then
		self._serverAuthoritative = false
		local startStage = resolveStage(self.StartStage) or DEFAULT_STAGE
		local def = STAGES[startStage]
		self._nextSquallAt = now + self._rng:NextNumber(150, 260)
		self._nextPocketAt = now + self._rng:NextNumber(75, 165)
		self:_beginTransition(startStage, 0, now, { SeaState = def.SeaState })
	end
	-- If menu gate is active, visuals are applied as soon as it releases.
	if not self:_isMenuBlocked() then
		self:_applyVisuals(0)
		Workspace.GlobalWind = self._windNow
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
	self._pocketActive = false
	self._nextPocketAt = now + self._rng:NextNumber(75, 165)
	self._stage = nil
	self:_publishServerState(startStage, 0, now, { SeaState = def.SeaState, Kind = "Initial" })
	self:_applyVisuals(0)
	self:_startServerAutoEvents(now)
	if self._remoteRequest ~= nil then
		table.insert(self._connections, self._remoteRequest.OnServerEvent:Connect(function(_player, payload)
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
				local hold = tonumber(payload.Duration) or 10
				local fromStage = self._targetStage
				if fromStage ~= "Squall" then
					self._stageBeforeSquall = fromStage
				end
				local kind = if type(payload.Kind) == "string" then payload.Kind else "HeavyRain"
				self:_setServerStage("Squall", 6, { Kind = kind })
				self._squallHoldUntil = self:_now() + 6 + math.clamp(hold, 2, 60)
			elseif action == "SetSeaState" then
				local seaName = resolveSeaState(payload.SeaState)
				if seaName ~= nil then
					self:_applySeaState(seaName, tonumber(payload.Duration) or 0)
					Workspace:SetAttribute("StormWeatherSeaState", seaName)
				end
			end
		end))
	end
	Workspace.GlobalWind = self._windNow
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
	-- Client with a live server: ask the server to change the shared state.
	if self:_clientRequest({ Action = "SetStormStage", Stage = resolved, Duration = duration }) then
		return true
	end
	local now = self:_now()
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
	local now = self:_now()
	if self._targetStage ~= "Squall" then
		self._stageBeforeSquall = self._targetStage
	end
	self._squallKind = squallKind
	self._nextPocketAt = now + self._rng:NextNumber(75, 165)
	if self.Role == "server" then
		self:_setServerStage("Squall", 6, { Kind = squallKind })
		self._squallHoldUntil = now + 6 + hold
	else
		self:_beginTransition("Squall", 6, now, { Kind = squallKind })
		self._squallHoldUntil = now + 6 + hold
	end
	return true
end

function DirectorInstance:GetCurrentWind(): Vector3
	return self._windNow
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

return StormWeatherDirector
