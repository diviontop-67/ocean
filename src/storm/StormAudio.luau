--!nonstrict
--[[
	StormAudio
	Layered storm-ocean soundscape controller (client). Owns:
	  - Continuous 2D beds: wind_low, wind_high, storm_rumble, rain_far,
	    rain_near, ocean_bed (+ optional interior_rain). Gust variation,
	    preset crossfades, underwater / muffle attenuation.
	  - Distance-delayed thunder playback in three categories (close / mid /
	    distant) with no-repeat variant selection, pitch/volume randomisation,
	    a direct 2D AudioPlayer -> AudioFader -> AudioDeviceOutput thunder bus
	    (independent of AudioListener / AudioEmitter availability) and subtle
	    bed ducking on high-priority thunder onset.
	  - Semantic asset table support: pass the SoundLibrary
	    `_asset_ids_audio.json` map (semantic key -> asset id) via
	    `StormAudio.new({ assets = ... })` or `StormAudio.setDefaultAssets(...)`.
	    Synthesized fallbacks (tools/gen_storm_audio.py) are used only for keys
	    the override does not provide.

	Audio API:
	  Prefers the modern Audio API (AudioPlayer / AudioDeviceOutput / Wire /
	  AudioFader / AudioCompressor) and is fully feature-detected with pcall.
	  If those classes or properties are missing it falls back to a pooled
	  legacy Sound / SoundGroup rig. Thunder is always 2D: on the modern path
	  each pooled AudioPlayer is wired to a dedicated "ThunderBus" AudioFader
	  (master * boost) -> AudioDeviceOutput; it never depends on an
	  AudioListener / AudioEmitter graph being present or correctly wired.
	  Missing / empty asset IDs simply skip that layer — the module never
	  errors on missing assets.

	This module does NOT compute lightning geometry or thunder delay; the
	caller (StormLightningClient) passes the already network-adjusted delay
	(`delay = seconds until the sound should start`).
]]

local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local StormAudio = {}
StormAudio.__index = StormAudio

-- ---------------------------------------------------------------------------
-- Semantic asset keys + synthesized fallbacks
-- (IDs uploaded with Open Cloud as account 2891065471, 2026-12-21.
--  SoundLibrary licensed recordings override these via options.assets.)
-- ---------------------------------------------------------------------------

local SYNTH_ASSETS = {
	wind_low = "rbxassetid://72664540414115", -- assets/audio/synth/wind_bed.wav
	wind_high = "rbxassetid://72664540414115", -- same loop, higher speed layer
	wind_gust = "", -- optional accent one-shot
	storm_rumble = "rbxassetid://74737324681705", -- rumble_loop.wav
	rain_far = "rbxassetid://75697259622564", -- rain_bed.wav
	rain_near = "rbxassetid://75697259622564", -- same loop, brighter speed layer
	ocean_bed = "rbxassetid://88266003347472", -- surf_bed.wav
	thunder_close_1 = "rbxassetid://84198463508203", -- thunder_near_1.wav
	thunder_close_2 = "rbxassetid://134514352078486", -- thunder_near_2.wav
	thunder_mid_1 = "rbxassetid://134514352078486", -- thunder_near_2 (fallback)
	thunder_mid_2 = "rbxassetid://92779888263479", -- thunder_far_1 (fallback)
	thunder_far_1 = "rbxassetid://92779888263479", -- thunder_far_1.wav
	thunder_far_2 = "rbxassetid://78826967648300", -- thunder_far_2.wav
	thunder_far_3 = "rbxassetid://78826967648300", -- thunder_far_2 pitched down
	interior_rain = "",
}

local SEMANTIC_KEYS = {
	"wind_low",
	"wind_high",
	"wind_gust",
	"storm_rumble",
	"rain_far",
	"rain_near",
	"ocean_bed",
	"wave_impact_1",
	"wave_impact_2",
	"wave_impact_3",
	"rock_impact_1",
	"rock_impact_2",
	"hull_creak_1",
	"hull_creak_2",
	"rigging_1",
	"rigging_2",
	"thunder_close_1",
	"thunder_close_2",
	"thunder_mid_1",
	"thunder_mid_2",
	"thunder_far_1",
	"thunder_far_2",
	"thunder_far_3",
	"interior_rain",
}

StormAudio.SYNTH_ASSET_IDS = SYNTH_ASSETS
StormAudio.SEMANTIC_KEYS = SEMANTIC_KEYS

-- Base thunder category mix (mirrors StormLightningData.THUNDER_CATEGORIES
-- so StormAudio works even if the shared data module is absent).
local THUNDER_CATEGORIES = {
	close = {
		assetKeys = { "thunder_close_1", "thunder_close_2" },
		baseVolume = 1.0,
		speedMin = 0.96,
		speedMax = 1.05,
		duck = 1.0,
	},
	mid = {
		assetKeys = { "thunder_mid_1", "thunder_mid_2" },
		baseVolume = 0.90,
		speedMin = 0.92,
		speedMax = 1.03,
		duck = 0.45,
	},
	distant = {
		assetKeys = { "thunder_far_1", "thunder_far_2", "thunder_far_3" },
		baseVolume = 0.82,
		speedMin = 0.86,
		speedMax = 1.04,
		duck = 0.0,
	},
}

local BED_LAYERS = {
	{ layer = "wind_low", assetKey = "wind_low", pitch = 0.90, group = "wind", quality = "low" },
	{ layer = "wind_high", assetKey = "wind_high", pitch = 1.28, group = "wind", quality = "low" },
	{ layer = "storm_rumble", assetKey = "storm_rumble", pitch = 0.86, group = "rumble", quality = "low" },
	{ layer = "rain_far", assetKey = "rain_far", pitch = 0.94, group = "rain", quality = "low" },
	{ layer = "rain_near", assetKey = "rain_near", pitch = 1.07, group = "rain", quality = "high" },
	{ layer = "ocean_bed", assetKey = "ocean_bed", pitch = 0.96, group = "surf", quality = "low" },
	{ layer = "interior_rain", assetKey = "interior_rain", pitch = 0.90, group = "rain", quality = "high" },
	-- Subtle underwater bubble / detritus texture. Reuses existing licensed
	-- short water assets (never a second ocean/wind bed) and is only audible
	-- while submerged (see computeEnvironmentMix).
	{
		layer = "bubble_detritus",
		assetKey = "underwater_bubble",
		fallbackKeys = { "wake_slosh_1", "wake_slosh_2", "ocean_bed" },
		pitch = 1.85,
		group = "surf",
		quality = "low",
	},
}

-- Target linear gains (before master volume ~0.68 and headroom compressor).
local PRESET_GAINS = {
	calm = {
		wind_low = 0.30,
		wind_high = 0.06,
		storm_rumble = 0.03,
		rain_far = 0.02,
		rain_near = 0.0,
		ocean_bed = 0.40,
		interior_rain = 0.0,
		wind_gust = 0.0,
		gustStrength = 0.25,
	},
	overcast = {
		wind_low = 0.38,
		wind_high = 0.14,
		storm_rumble = 0.12,
		rain_far = 0.22,
		rain_near = 0.10,
		ocean_bed = 0.44,
		interior_rain = 0.08,
		wind_gust = 0.10,
		gustStrength = 0.55,
	},
	storm = {
		wind_low = 0.52,
		wind_high = 0.28,
		storm_rumble = 0.28,
		rain_far = 0.40,
		rain_near = 0.24,
		ocean_bed = 0.48,
		interior_rain = 0.20,
		wind_gust = 0.30,
		gustStrength = 1.0,
	},
}

local MASTER_DEFAULT = 0.68
local UPDATE_INTERVAL = 0.125 -- 8 Hz controller tick (not per-frame)
local THUNDER_POOL_SIZE = 6
local THUNDER_RATE_WINDOW = 10.0
local THUNDER_RATE_MAX = 36 -- ~3 new strikes/s sustained (matches server ceiling + clusters)
local MAX_THUNDER_DELAY = 15.0
local THUNDER_BUS_BOOST = 1.25 -- extra thunder headroom relative to bed master (0.68 * 1.25 = 0.85)
local THUNDER_PLAY_RETRIES = 8
local THUNDER_RETRY_INTERVAL = 0.12
local DUCK_DEPTH = 0.34 -- max bed duck fraction on close thunder
local DUCK_HOLD = 0.55
-- Environment transitions: exp time constant 0.17s reaches ~95% in ~0.51s,
-- inside the required 0.35-0.7s window.
local ENV_SMOOTH_TAU = 0.17
local ENV_DEFAULT = {
	underwater = false,
	indoorFactor = 0,
	rainExposure = 1,
	intensity = 1,
}
StormAudio.ENV_SMOOTH_TAU = ENV_SMOOTH_TAU

local function clampNumber(value: any, lo: number, hi: number, fallback: number): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	if value < lo then
		return lo
	elseif value > hi then
		return hi
	end
	return value
end

-- Accepts {underwater, indoorFactor, rainExposure, intensity} (all optional)
-- and returns a sanitized copy layered on top of `base`.
function StormAudio.sanitizeEnvironment(opts: any, base: any): any
	local out = {
		underwater = if type(base) == "table" and type(base.underwater) == "boolean" then base.underwater else false,
		indoorFactor = clampNumber(if type(base) == "table" then base.indoorFactor else nil, 0, 1, 0),
		rainExposure = clampNumber(if type(base) == "table" then base.rainExposure else nil, 0, 1, 1),
		intensity = clampNumber(if type(base) == "table" then base.intensity else nil, 0, 2, 1),
	}
	if type(opts) ~= "table" then
		return out
	end
	if type(opts.underwater) == "boolean" then
		out.underwater = opts.underwater
	elseif type(opts.underwater) == "number" then
		out.underwater = opts.underwater >= 0.5
	end
	if opts.indoorFactor ~= nil then
		out.indoorFactor = clampNumber(opts.indoorFactor, 0, 1, out.indoorFactor)
	end
	if opts.rainExposure ~= nil then
		out.rainExposure = clampNumber(opts.rainExposure, 0, 1, out.rainExposure)
	end
	if opts.intensity ~= nil then
		out.intensity = clampNumber(opts.intensity, 0, 2, out.intensity)
	end
	return out
end

-- Pure mix helper: smoothed environment -> per-layer attenuation multipliers,
-- equalizer gains (dB) and reverb send. Underwater suppresses high wind/rain
-- and lifts low rumble while keeping low/mid ocean + thunder; indoor/cave cuts
-- highs/rain/wind and adds a short reverb. `rainExposure` scales rain only.
local function computeEnvironmentMixRaw(
	under: number,
	indoor: number,
	exposure: number,
	intensity: number
): any
	under = clampNumber(under, 0, 1, 0)
	indoor = clampNumber(indoor, 0, 1, 0)
	exposure = clampNumber(exposure, 0, 1, 1)
	intensity = clampNumber(intensity, 0, 2, 1)
	local weather = 0.55 + 0.45 * intensity

	local windLowCut = math.clamp(1 - 0.32 * under - 0.45 * indoor, 0, 1.5) * weather
	local windHighCut = math.clamp(1 - 0.85 * under - 0.75 * indoor, 0, 1.5) * weather
	local rainFarCut = math.clamp(1 - 0.55 * under - 0.55 * indoor, 0, 1) * exposure
	local rainNearCut = math.clamp(1 - 0.88 * under - 0.85 * indoor, 0, 1) * exposure
	local oceanCut = math.clamp(1 - 0.28 * under - 0.30 * indoor, 0, 1.5)
	local rumbleCut = math.clamp(1 + 0.18 * under - 0.10 * indoor, 0, 1.5) * weather
	local interiorCut = math.clamp(1 - 0.35 * under, 0, 1) * weather

	local lowGainDb = 4.5 * under + 1.0 * indoor
	local midGainDb = -5.0 * under - 3.0 * indoor
	local highGainDb = -18.0 * under - 10.0 * indoor
	local reverbWet = math.clamp(0.12 * under + 0.24 * indoor, 0, 0.4)
	local reverbDecay = if indoor > 0.01 then (0.55 + 0.55 * (1 - indoor)) * (0.6 + 0.4 * indoor) else 1.4
	if under > 0.01 and indoor <= 0.01 then
		reverbDecay = 1.1
	end
	local eqBypass = under < 0.01 and indoor < 0.01
	local bubble = under * (0.55 + 0.45 * (1 - indoor))

	return {
		underwater = under,
		indoorFactor = indoor,
		rainExposure = exposure,
		intensity = intensity,
		windLowCut = windLowCut,
		windHighCut = windHighCut,
		rainFarCut = rainFarCut,
		rainNearCut = rainNearCut,
		oceanCut = oceanCut,
		rumbleCut = rumbleCut,
		interiorCut = interiorCut,
		bubbleGain = bubble,
		lowGainDb = math.clamp(lowGainDb, -6, 8),
		midGainDb = math.clamp(midGainDb, -12, 4),
		highGainDb = math.clamp(highGainDb, -24, 4),
		reverbWet = reverbWet,
		reverbDecay = reverbDecay,
		eqBypass = eqBypass,
	}
end

-- Pure mix helper: environment -> per-layer attenuation multipliers,
-- equalizer gains (dB) and reverb send. Underwater suppresses high wind/rain
-- and lifts low rumble while keeping low/mid ocean + thunder; indoor/cave cuts
-- highs/rain/wind and adds a short reverb. `rainExposure` scales rain only.
function StormAudio.computeEnvironmentMix(env: any): any
	local e = StormAudio.sanitizeEnvironment(env, nil)
	local under = if e.underwater then 1 else 0
	return computeEnvironmentMixRaw(under, e.indoorFactor, e.rainExposure, e.intensity)
end

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

local function resolvePresetName(name: any): string
	if type(name) ~= "string" then
		return "storm"
	end
	local lower = string.lower(name)
	if lower == "calm" then
		return "calm"
	elseif lower == "normal" or lower == "overcast" then
		return "overcast"
	elseif lower == "storm" or lower == "stormy" then
		return "storm"
	end
	return "storm"
end

local function normalizeAssetId(value: any): string
	if type(value) == "number" then
		if value == value and value > 0 and value ~= math.huge then
			return "rbxassetid://" .. tostring(math.floor(value))
		end
		return ""
	end
	if type(value) == "string" then
		local trimmed = value:match("^%s*(.-)%s*$") or ""
		if trimmed == "" then
			return ""
		end
		if trimmed:match("^rbxassetid://%d+") then
			return trimmed
		end
		if trimmed:match("^%d+$") then
			return "rbxassetid://" .. trimmed
		end
		if trimmed:match("^%d+%.0+$") then
			return "rbxassetid://" .. trimmed:match("^(%d+)")
		end
		return ""
	end
	if type(value) == "table" then
		if value.assetId ~= nil then
			return normalizeAssetId(value.assetId)
		elseif value.AssetId ~= nil then
			return normalizeAssetId(value.AssetId)
		elseif value.Asset ~= nil then
			return normalizeAssetId(value.Asset)
		end
	end
	return ""
end

-- Accepts a raw table (e.g. decoded _asset_ids_audio.json: semantic key ->
-- numeric id / string id / { assetId = ... }) and returns normalised
-- { [lowercaseKey] = "rbxassetid://..." } entries (empty values dropped).
function StormAudio.normalizeAssets(raw: any): { [string]: string }
	local out: { [string]: string } = {}
	if type(raw) ~= "table" then
		return out
	end
	for key, value in pairs(raw) do
		if type(key) == "string" then
			local lowerKey = string.lower(key)
			local id = normalizeAssetId(value)
			if id ~= "" then
				out[lowerKey] = id
			end
		end
	end
	return out
end

local moduleDefaultAssets: { [string]: string } = {}

function StormAudio.setDefaultAssets(raw: any): { [string]: string }
	local normalized = StormAudio.normalizeAssets(raw)
	for key, id in pairs(normalized) do
		moduleDefaultAssets[key] = id
	end
	return normalized
end

-- Active controller created by StormAudio.new() (cleared in destroy()).
-- Lets other client modules (e.g. StormOceanClient) forward environment
-- snapshots without holding a handle: StormAudio.getActiveInstance().
function StormAudio.getActiveInstance(): any
	return StormAudio._activeInstance
end

local function buildAssetTable(options: any): { [string]: string }
	local merged: { [string]: string } = {}
	for key, id in pairs(SYNTH_ASSETS) do
		if id ~= "" then
			merged[key] = id
		end
	end
	for key, id in pairs(moduleDefaultAssets) do
		if id ~= "" then
			merged[key] = id
		end
	end
	if type(options) == "table" and type(options.assets) == "table" then
		for key, id in pairs(StormAudio.normalizeAssets(options.assets)) do
			if id ~= "" then
				merged[key] = id
			end
		end
	end
	return merged
end

local function detectModernAudioApi(): boolean
	local ok = pcall(function()
		local player = Instance.new("AudioPlayer")
		local output = Instance.new("AudioDeviceOutput")
		local fader = Instance.new("AudioFader")
		local wire = Instance.new("Wire")
		if type(player.Play) ~= "function" or type(player.Stop) ~= "function" then
			error("AudioPlayer methods missing")
		end
		player.Volume = 0
		player.Looping = false
		player.PlaybackSpeed = 1
		pcall(function()
			player.AutoLoad = true
		end)
		local _asset = player.Asset
		fader.Volume = 1
		wire.SourceInstance = player
		wire.TargetInstance = fader
		player:Destroy()
		fader:Destroy()
		output:Destroy()
		wire:Destroy()
	end)
	return ok
end

local function makeWire(parent: Instance, source: Instance, target: Instance): any
	local wire: any = nil
	local ok = pcall(function()
		local w = Instance.new("Wire")
		w.Name = source.Name .. "_To_" .. target.Name
		-- Pin names first, then parent before Source/Target so Wire.Connected is
		-- evaluated inside the DataModel (matches Roblox's Wire code samples).
		w.SourceName = "Output"
		w.TargetName = "Input"
		w.Parent = parent
		w.SourceInstance = source
		w.TargetInstance = target
		wire = w
	end)
	if not ok or wire == nil then
		if wire ~= nil then
			pcall(function()
				wire:Destroy()
			end)
		end
		return nil
	end
	-- Wire.Connected must be true for audio to flow; if the engine exposes the
	-- property and reports false, treat wiring as failed so callers can fall
	-- back to the legacy Sound path instead of silently outputting nothing.
	local okConnected, connected = pcall(function()
		return wire.Connected
	end)
	if okConnected and connected == false then
		pcall(function()
			wire:Destroy()
		end)
		return nil
	end
	return wire
end

-- ---------------------------------------------------------------------------
-- Construction
-- ---------------------------------------------------------------------------

function StormAudio.new(options: any)
	local opts = if type(options) == "table" then options else {}
	local self = setmetatable({}, StormAudio)

	self._destroyed = false
	self._started = false
	self._preset = resolvePresetName(opts.preset)
	self._masterVolume = MASTER_DEFAULT
	if type(opts.masterVolume) == "number" and opts.masterVolume == opts.masterVolume then
		self._masterVolume = math.clamp(opts.masterVolume, 0, 1.5)
	end
	self._quality = if opts.quality == "low" then "low" else "high"
	self._assets = buildAssetTable(opts)
	self._seed = if type(opts.seed) == "number" then math.floor(opts.seed) else 20261221
	self._rng = Random.new(self._seed)
	self._mode = "legacy"
	self._layerNodes = {}
	self._pendingDucks = {}
	self._thunderTimes = {}
	self._lastVariant = {}
	self._stats = {
		thunderScheduled = 0,
		thunderPlayed = 0,
		thunderDropped = 0,
		thunderFallbacks = 0,
		thunderFailed = 0,
		byCategory = { close = 0, mid = 0, distant = 0 },
		lastCategory = "",
		lastDelay = 0,
		lastAssetId = "",
		lastSlot = 0,
		lastVolume = 0,
		lastPlayerVolume = 0,
	}
	self._invalidAssets = {}
	self._duckUntil = 0
	self._duckDepth = 0
	self._currentDuck = 1
	self._gustCooldown = 0
	self._prevGust = 0
	self._time = 0
	self._runId = 0
	self._thunderCount = 0
	self._thunderMode = "2d"
	self._thunderBus = nil
	self._thunderFader = nil
	self._envTarget = table.clone(ENV_DEFAULT)
	self._envCurrent = { underwater = 0, indoorFactor = 0, rainExposure = 1, intensity = 1 }
	self._envMix = computeEnvironmentMixRaw(0, 0, 1, 1)
	self._envEq = nil
	self._envReverb = nil
	self._legacyEnvGroup = nil
	self._legacyEnvEq = nil
	self._legacyEnvReverb = nil
	self._envLastApplied = nil
	StormAudio._activeInstance = self

	-- Clean stale rig from a previous destroyed/abandoned instance.
	local oldRig = SoundService:FindFirstChild("StormAudioRig")
	if oldRig ~= nil then
		oldRig:Destroy()
	end
	local rig = Instance.new("Folder")
	rig.Name = "StormAudioRig"
	rig.Parent = SoundService
	self._rig = rig

	local modernAvailable = opts.enableModernApi ~= false and detectModernAudioApi()
	if modernAvailable then
		local ok, err = pcall(function()
			self:_buildModern(rig)
		end)
		if ok and self._mode == "modern" then
			-- built successfully
		else
			-- roll back partial modern objects and fall back to legacy Sound API.
			for _, child in ipairs(rig:GetChildren()) do
				child:Destroy()
			end
			self._output = nil
			self._busFader = nil
			self._compressor = nil
			self._thunderFader = nil
			self._thunderBus = nil
			self._envEq = nil
			self._envReverb = nil
			self._mode = "legacy"
			if not ok then
				warn("[StormAudio] modern Audio API setup failed, using legacy fallback: " .. tostring(err))
			end
		end
	end
	if self._mode ~= "modern" then
		self:_buildLegacy(rig)
	end

	return self
end

function StormAudio:_preload(instances: { Instance }): ()
	if #instances == 0 then
		return
	end
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(instances)
		end)
	end)
end

-- Resolve a bed layer's asset id, honouring optional fallback keys (used by
-- the underwater bubble/detritus layer so it reuses existing assets).
function StormAudio:_resolveLayerAsset(def: any): string?
	local id = self._assets[def.assetKey]
	if type(id) == "string" and id ~= "" then
		return id
	end
	if type(def.fallbackKeys) == "table" then
		for _, key in ipairs(def.fallbackKeys) do
			local fid = self._assets[key]
			if type(fid) == "string" and fid ~= "" then
				return fid
			end
		end
	end
	return nil
end

-- ---------------------------------------------------------------------------
-- Modern Audio API rig
-- ---------------------------------------------------------------------------

function StormAudio:_buildModern(rig: Folder): ()
	-- 2D hardware output for beds (and 2D thunder fallback).
	local output = Instance.new("AudioDeviceOutput")
	output.Name = "StormAudioOutput"
	output.Parent = rig
	self._output = output

	-- Bed bus: AudioFader (master * duck) -> optional AudioCompressor -> output.
	local bus = Instance.new("AudioFader")
	bus.Name = "BedBus"
	bus.Volume = 1
	bus.Parent = rig
	self._busFader = bus

	-- Dedicated environmental EQ + reverb on the bed chain only (thunder has
	-- its own direct bus; UI/music never pass through this graph).
	local tail: Instance = bus
	local eqOk = pcall(function()
		local eq = Instance.new("AudioEqualizer")
		eq.Name = "EnvironmentEqualizer"
		eq.LowGain = 0
		eq.MidGain = 0
		eq.HighGain = 0
		pcall(function()
			eq.MidRange = NumberRange.new(500, 2400)
		end)
		pcall(function()
			eq.Bypass = true
		end)
		eq.Parent = rig
		if makeWire(rig, tail, eq) == nil then
			eq:Destroy()
			error("bed bus -> environment equalizer wire failed")
		end
		self._envEq = eq
		tail = eq
	end)
	if not eqOk then
		self._envEq = nil
	end
	local reverbOk = pcall(function()
		local reverb = Instance.new("AudioReverb")
		reverb.Name = "EnvironmentReverb"
		pcall(function()
			reverb.DecayTime = 1.0
		end)
		pcall(function()
			reverb.Density = 0.55
		end)
		pcall(function()
			reverb.Diffusion = 0.6
		end)
		pcall(function()
			reverb.DryLevel = 0
		end)
		pcall(function()
			reverb.WetLevel = -40
		end)
		pcall(function()
			reverb.Bypass = true
		end)
		reverb.Parent = rig
		if makeWire(rig, tail, reverb) == nil then
			reverb:Destroy()
			error("environment equalizer -> reverb wire failed")
		end
		self._envReverb = reverb
		tail = reverb
	end)
	if not reverbOk then
		self._envReverb = nil
	end

	local compressorOk = pcall(function()
		local comp = Instance.new("AudioCompressor")
		comp.Name = "HeadroomCompressor"
		comp.Threshold = -9
		comp.Ratio = 3.2
		comp.Attack = 0.015
		comp.Release = 0.32
		comp.MakeupGain = 1.2
		comp.Parent = rig
		self._compressor = comp
		if makeWire(rig, tail, comp) == nil then
			error("bed bus -> compressor wire failed")
		end
		tail = comp
	end)
	if not compressorOk then
		tail = if self._envReverb ~= nil then self._envReverb elseif self._envEq ~= nil then self._envEq else bus
		self._compressor = nil
	end
	if makeWire(rig, tail, output) == nil then
		error("bed bus -> output wire failed")
	end

	-- Interior / muffle uses a separate simple path? interior_rain is a bed layer.

	-- Continuous 2D beds.
	local preloadList: { Instance } = {}
	local totalLayers = 0
	for _, def in ipairs(BED_LAYERS) do
		local assetId = self:_resolveLayerAsset(def)
		if assetId ~= nil and assetId ~= "" and not (self._quality == "low" and def.quality == "high") then
			local player = Instance.new("AudioPlayer")
			player.Name = "Bed_" .. def.layer
			player.Asset = assetId
			player.Looping = true
			player.Volume = 0
			player.PlaybackSpeed = def.pitch
			player.Parent = rig
			if makeWire(rig, player, bus) == nil then
				player:Destroy()
				return
			end
			self._layerNodes[def.layer] = {
				inst = player,
				isModern = true,
				basePitch = def.pitch,
				currentVol = 0,
				targetVol = 0,
				currentPitch = def.pitch,
				assetId = assetId,
			}
			table.insert(preloadList, player)
			totalLayers += 1
		end
	end
	if totalLayers == 0 then
		-- No assets at all: avoid silent failure, still allow module to work if assets are set later.
		self._bedBusEmpty = true
	end

	-- Optional wind_gust one-shot routed through bed bus (respects duck/master).
	local gustId = self._assets.wind_gust
	if gustId ~= nil and gustId ~= "" then
		local gustPlayer = Instance.new("AudioPlayer")
		gustPlayer.Name = "WindGust"
		gustPlayer.Asset = gustId
		gustPlayer.Looping = false
		gustPlayer.Volume = 0
		gustPlayer.Parent = rig
		if makeWire(rig, gustPlayer, bus) ~= nil then
			self._gustNode = { inst = gustPlayer, isModern = true }
			table.insert(preloadList, gustPlayer)
		else
			gustPlayer:Destroy()
		end
	end

	-- Thunder bus: dedicated 2D AudioFader (master * thunder boost) wired
	-- straight to the device output. Thunder never depends on a spatial
	-- AudioListener / AudioEmitter graph, which can be silent if a listener is
	-- missing, adopted without an output wire, or parented outside a
	-- Camera / Attachment / PVInstance.
	local thunderFader = Instance.new("AudioFader")
	thunderFader.Name = "ThunderBus"
	thunderFader.Volume = math.clamp(self._masterVolume * THUNDER_BUS_BOOST, 0, 1.5)
	thunderFader.Parent = rig
	self._thunderFader = thunderFader
	self._thunderBus = thunderFader
	if makeWire(rig, thunderFader, output) == nil then
		thunderFader:Destroy()
		self._thunderFader = nil
		self._thunderBus = nil
	end

	-- Thunder pool: AudioPlayer -> Wire -> ThunderBus (or direct to output).
	local thunderTarget: Instance = if self._thunderFader ~= nil then self._thunderFader else output
	local slots = {}
	for i = 1, THUNDER_POOL_SIZE do
		local player = Instance.new("AudioPlayer")
		player.Name = "ThunderPlayer_" .. tostring(i)
		player.Looping = false
		player.Volume = 0
		pcall(function()
			player.AutoLoad = true
		end)
		player.Parent = rig

		local wire = makeWire(rig, player, thunderTarget)
		if wire == nil then
			error("thunder player -> output wire failed")
		end

		slots[i] = {
			player = player,
			wire = wire,
			directToOutput = self._thunderFader == nil,
			assetId = nil,
			key = nil,
			busyUntil = 0,
			token = 0,
			lastVolume = 0,
		}
	end
	self._thunderSlots = slots
	self._thunderSpatial = false
	self._thunderMode = if self._thunderFader ~= nil then "2d-bus" else "2d-direct"
	self._mode = "modern"

	self:_preload(preloadList)
	self:_publishDebug()
end

-- Apply master/duck gains to the modern fader buses immediately.
function StormAudio:_applyFaderVolumes(): ()
	if self._mode ~= "modern" then
		return
	end
	if self._busFader ~= nil then
		pcall(function()
			self._busFader.Volume = math.clamp(self._masterVolume * self._currentDuck, 0, 1.5)
		end)
	end
	if self._thunderFader ~= nil then
		pcall(function()
			self._thunderFader.Volume = math.clamp(self._masterVolume * THUNDER_BUS_BOOST, 0, 1.5)
		end)
	end
end

-- Apply the smoothed environmental mix to the feature-detected EQ/reverb
-- nodes (modern AudioEqualizer/AudioReverb or legacy SoundGroup effects).
function StormAudio:_applyEnvironmentMix(mix: any): ()
	if self._envEq ~= nil then
		local eq = self._envEq
		pcall(function()
			local okBypass = pcall(function()
				eq.Bypass = mix.eqBypass
			end)
			if not okBypass then
				eq.LowGain = mix.lowGainDb
				eq.MidGain = mix.midGainDb
				eq.HighGain = mix.highGainDb
			end
			eq.LowGain = mix.lowGainDb
			eq.MidGain = mix.midGainDb
			eq.HighGain = mix.highGainDb
		end)
	end
	if self._envReverb ~= nil then
		local reverb = self._envReverb
		pcall(function()
			pcall(function()
				reverb.Bypass = mix.reverbWet < 0.005
			end)
			pcall(function()
				reverb.DecayTime = mix.reverbDecay
			end)
			pcall(function()
				reverb.Density = 0.55 + 0.25 * math.min(1, mix.reverbWet * 2.5)
			end)
			pcall(function()
				reverb.Diffusion = 0.6
			end)
		end)
		local wetNorm = math.clamp(mix.reverbWet / 0.4, 0, 1)
		local wetDb = if wetNorm > 0.01 then -60 + 38 * wetNorm else -80
		if not pcall(function()
			reverb.WetLevel = wetDb
		end) then
			pcall(function()
				reverb.WetLevel = mix.reverbWet
			end)
		end
	end
	if self._legacyEnvEq ~= nil then
		local eq = self._legacyEnvEq
		pcall(function()
			eq.LowGain = mix.lowGainDb
			eq.MidGain = mix.midGainDb
			eq.HighGain = mix.highGainDb
		end)
	end
	if self._legacyEnvReverb ~= nil then
		local reverb = self._legacyEnvReverb
		local wetNorm = math.clamp(mix.reverbWet / 0.4, 0, 1)
		local wetDb = if wetNorm > 0.01 then -42 + 32 * wetNorm else -80
		pcall(function()
			reverb.DecayTime = mix.reverbDecay
			reverb.Density = 0.55 + 0.25 * math.min(1, mix.reverbWet * 2.5)
			reverb.Diffusion = 0.6
			reverb.DryLevel = 0
			reverb.WetLevel = wetDb
		end)
	end
end

-- Publish runtime-verification attributes (thunder count/mode, per-slot state).
function StormAudio:_publishDebug(): ()
	pcall(function()
		Workspace:SetAttribute("StormAudioThunderCount", self._thunderCount)
		Workspace:SetAttribute("StormAudioThunderScheduled", self._stats.thunderScheduled)
		Workspace:SetAttribute("StormAudioThunderDropped", self._stats.thunderDropped)
		Workspace:SetAttribute("StormAudioThunderFailed", self._stats.thunderFailed)
		Workspace:SetAttribute("StormAudioThunderFallbacks", self._stats.thunderFallbacks)
		Workspace:SetAttribute("StormAudioThunderMode", self._thunderMode)
		Workspace:SetAttribute("StormAudioThunderLastAssetId", self._stats.lastAssetId)
		Workspace:SetAttribute("StormAudioThunderLastCategory", self._stats.lastCategory)
		Workspace:SetAttribute("StormAudioThunderLastSlot", self._stats.lastSlot)
		Workspace:SetAttribute("StormAudioThunderLastDelay", self._stats.lastDelay)
		Workspace:SetAttribute("StormAudioThunderLastVolume", self._stats.lastVolume)
		Workspace:SetAttribute("StormAudioThunderMasterVolume", self._masterVolume)
		Workspace:SetAttribute("StormAudioThunderDuck", self._currentDuck)
		local envCur = self._envCurrent or { underwater = 0, indoorFactor = 0, rainExposure = 1, intensity = 1 }
		Workspace:SetAttribute("StormAudioEnvironmentUnderwater", envCur.underwater >= 0.5)
		Workspace:SetAttribute("StormAudioUnderwaterMix", envCur.underwater)
		Workspace:SetAttribute("StormAudioIndoorFactor", envCur.indoorFactor)
		Workspace:SetAttribute("StormAudioRainExposure", envCur.rainExposure)
		Workspace:SetAttribute("StormAudioIntensity", envCur.intensity)
		local eqMode = "none"
		if self._envEq ~= nil then
			eqMode = "modern-equalizer"
		elseif self._legacyEnvEq ~= nil then
			eqMode = "legacy-effect"
		end
		local reverbMode = "none"
		if self._envReverb ~= nil then
			reverbMode = "modern-reverb"
		elseif self._legacyEnvReverb ~= nil then
			reverbMode = "legacy-effect"
		end
		Workspace:SetAttribute("StormAudioEnvEqMode", eqMode)
		Workspace:SetAttribute("StormAudioEnvReverbMode", reverbMode)
		local thunderBusVolume = 0
		if self._thunderFader ~= nil then
			pcall(function()
				thunderBusVolume = self._thunderFader.Volume
			end)
		end
		Workspace:SetAttribute("StormAudioThunderBusVolume", thunderBusVolume)
		local slots = self._thunderSlots
		if slots ~= nil then
			for i, slot in ipairs(slots) do
				local inst = if slot.player ~= nil then slot.player else slot.inst
				local playing = false
				local ready = false
				local volume = slot.lastVolume or 0
				if inst ~= nil then
					pcall(function()
						playing = inst.IsPlaying == true
					end)
					pcall(function()
						volume = inst.Volume
					end)
					if slot.player ~= nil then
						pcall(function()
							ready = inst.IsReady == true
						end)
					end
				end
				slot.lastPlaying = playing
				slot.lastReady = ready
				local prefix = "StormAudioThunderSlot" .. tostring(i)
				Workspace:SetAttribute(prefix .. "Playing", playing)
				Workspace:SetAttribute(prefix .. "Ready", ready)
				Workspace:SetAttribute(prefix .. "AssetId", if type(slot.assetId) == "string" then slot.assetId else "")
				Workspace:SetAttribute(prefix .. "Volume", volume)
				Workspace:SetAttribute(prefix .. "Category", if type(slot.lastCategory) == "string" then slot.lastCategory else "")
			end
		end
	end)
end

-- Resolve a semantic thunder key to a usable asset id. Falls back to the
-- built-in synth id when the override id was marked invalid/unplayable.
function StormAudio:_resolveThunderAsset(key: string): (string?, boolean)
	local id = self._assets[key]
	local invalid = type(id) == "string" and self._invalidAssets[id] == true
	if type(id) == "string" and id ~= "" and not invalid then
		return id, false
	end
	local synth = SYNTH_ASSETS[key]
	if type(synth) == "string" and synth ~= "" and self._invalidAssets[synth] ~= true then
		return synth, true
	end
	return nil, false
end

-- Preload/validate thunder assets once after start(). A Sound probe is used
-- because ContentProvider:PreloadAsync is reliable for Sound instances; a
-- Failure status demotes that id to its synth fallback.
function StormAudio:_validateThunderAssets(): ()
	if self._destroyed then
		return
	end
	local probeIds: { [string]: { string } } = {}
	local probes: { Instance } = {}
	local rig = self._rig
	if rig == nil then
		return
	end
	for _, cat in pairs(THUNDER_CATEGORIES) do
		for _, key in ipairs(cat.assetKeys) do
			local id = self._assets[key]
			if type(id) == "string" and id ~= "" and self._invalidAssets[id] ~= true and probeIds[id] == nil then
				local sound = Instance.new("Sound")
				sound.Name = "ThunderProbe"
				sound.SoundId = id
				sound.Parent = rig
				probeIds[id] = { key }
				table.insert(probes, sound)
			elseif type(id) == "string" and probeIds[id] ~= nil then
				table.insert(probeIds[id], key)
			end
		end
	end
	if #probes == 0 then
		return
	end
	local ok = pcall(function()
		ContentProvider:PreloadAsync(probes, function(contentId: string, status: Enum.AssetFetchStatus)
			if status ~= Enum.AssetFetchStatus.Failure then
				return
			end
			for id, keys in pairs(probeIds) do
				if contentId == id or string.find(tostring(contentId), id, 1, true) ~= nil then
					self._invalidAssets[id] = true
					for _, key in ipairs(keys) do
						local synth = SYNTH_ASSETS[key]
						if type(synth) == "string" and synth ~= "" and synth ~= id and self._invalidAssets[synth] ~= true then
							if self._assets[key] == id then
								self._assets[key] = synth
								self._stats.thunderFallbacks += 1
							end
						end
					end
				end
			end
			self:_publishDebug()
		end)
	end)
	for _, probe in ipairs(probes) do
		pcall(function()
			probe:Destroy()
		end)
	end
	if not ok then
		-- Preload itself is best-effort; playback still retries/falls back.
		return
	end
end

-- ---------------------------------------------------------------------------
-- Legacy Sound / SoundGroup fallback rig
-- ---------------------------------------------------------------------------

function StormAudio:_buildLegacy(rig: Folder): ()
	self._mode = "legacy"
	self._legacyGroups = {}

	local function makeGroup(name: string)
		local group = Instance.new("SoundGroup")
		group.Name = name
		group.Volume = 1
		group.Parent = rig
		self._legacyGroups[name] = group
		return group
	end

	-- Dedicated environmental SoundGroup: EqualizerSoundEffect +
	-- ReverbSoundEffect feature-detected (legacy fallback for the modern
	-- AudioEqualizer/AudioReverb chain). Thunder keeps its own dry group.
	local envGroup = makeGroup("StormAudioEnv")
	self._legacyEnvGroup = envGroup
	pcall(function()
		local eq = Instance.new("EqualizerSoundEffect")
		eq.Name = "EnvironmentEqualizer"
		eq.LowGain = 0
		eq.MidGain = 0
		eq.HighGain = 0
		eq.Priority = 1
		eq.Parent = envGroup
		self._legacyEnvEq = eq
	end)
	pcall(function()
		local reverb = Instance.new("ReverbSoundEffect")
		reverb.Name = "EnvironmentReverb"
		pcall(function()
			reverb.DecayTime = 0.8
		end)
		pcall(function()
			reverb.Density = 0.55
		end)
		pcall(function()
			reverb.Diffusion = 0.6
		end)
		pcall(function()
			reverb.DryLevel = 0
		end)
		pcall(function()
			reverb.WetLevel = -80
		end)
		reverb.Priority = 2
		reverb.Parent = envGroup
		self._legacyEnvReverb = reverb
	end)

	local thunderGroup = makeGroup("StormAudioThunder")
	local groups = {
		env = envGroup,
		wind = envGroup,
		rain = envGroup,
		surf = envGroup,
		rumble = envGroup,
		thunder = thunderGroup,
	}

	local preloadList: { Instance } = {}
	for _, def in ipairs(BED_LAYERS) do
		local assetId = self:_resolveLayerAsset(def)
		if assetId ~= nil and assetId ~= "" and not (self._quality == "low" and def.quality == "high") then
			local sound = Instance.new("Sound")
			sound.Name = "Bed_" .. def.layer
			sound.SoundId = assetId
			sound.Looped = true
			sound.Volume = 0
			sound.PlaybackSpeed = def.pitch
			sound.SoundGroup = groups[def.group] or groups.wind
			sound.Parent = rig
			self._layerNodes[def.layer] = {
				inst = sound,
				isModern = false,
				basePitch = def.pitch,
				currentVol = 0,
				targetVol = 0,
				currentPitch = def.pitch,
				assetId = assetId,
			}
			table.insert(preloadList, sound)
		end
	end

	local gustId = self._assets.wind_gust
	if gustId ~= nil and gustId ~= "" then
		local gustSound = Instance.new("Sound")
		gustSound.Name = "WindGust"
		gustSound.SoundId = gustId
		gustSound.Looped = false
		gustSound.Volume = 0
		gustSound.SoundGroup = groups.wind
		gustSound.Parent = rig
		self._gustNode = { inst = gustSound, isModern = false }
		table.insert(preloadList, gustSound)
	end

	local slots = {}
	for i = 1, THUNDER_POOL_SIZE do
		local sound = Instance.new("Sound")
		sound.Name = "Thunder_" .. tostring(i)
		sound.Looped = false
		sound.Volume = 0
		sound.SoundGroup = groups.thunder
		sound.Parent = rig
		slots[i] = {
			inst = sound,
			isModern = false,
			busyUntil = 0,
			token = 0,
			assetId = nil,
			key = nil,
			lastVolume = 0,
		}
	end
	self._thunderSlots = slots
	self._thunderSpatial = false
	self._thunderMode = "2d-legacy"
	self._preload(preloadList)
	self:_publishDebug()
end

-- ---------------------------------------------------------------------------
-- Asset table updates
-- ---------------------------------------------------------------------------

function StormAudio:setAssets(raw: any): { [string]: string }
	local updated = StormAudio.normalizeAssets(raw)
	for key, id in pairs(updated) do
		if id ~= "" then
			self._assets[key] = id
			self._invalidAssets[id] = nil
		end
	end
	-- Apply to live bed players when swapped after construction.
	for layer, node in pairs(self._layerNodes) do
		for _, def in ipairs(BED_LAYERS) do
			if def.layer == layer then
				local newId = self._assets[def.assetKey]
				if newId ~= nil and newId ~= "" and newId ~= node.assetId then
					node.assetId = newId
					local ok = pcall(function()
						if node.isModern then
							node.inst.Asset = newId
						else
							node.inst.SoundId = newId
						end
					end)
					if ok and self._started and self._mode == "modern" then
						pcall(function()
							node.inst:Play()
						end)
					end
				end
				break
			end
		end
	end
	return updated
end

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

function StormAudio:start(): ()
	if self._destroyed or self._started then
		return
	end
	self._started = true
	self._runId += 1
	local runId = self._runId

	if self._mode == "modern" then
		self:_applyFaderVolumes()
		self:_applyEnvironmentMix(self._envMix or computeEnvironmentMixRaw(0, 0, 1, 1))
		for _, node in pairs(self._layerNodes) do
			pcall(function()
				node.inst:Play()
			end)
		end
	else
		for _, node in pairs(self._layerNodes) do
			pcall(function()
				node.inst:Play()
			end)
		end
	end

	pcall(function()
		Workspace:SetAttribute("StormAudioStarted", true)
		Workspace:SetAttribute("StormAudioMode", self._mode)
		Workspace:SetAttribute("StormAudioThunderMode", self._thunderMode)
		Workspace:SetAttribute("StormAudioPreset", self._preset)
	end)
	self:_publishDebug()

	-- Warm the thunder assets and demote any unplayable override to its synth
	-- fallback (best-effort, never blocks playback).
	task.spawn(function()
		pcall(function()
			self:_validateThunderAssets()
		end)
	end)

	task.spawn(function()
		local last = os.clock()
		while not self._destroyed and self._started and self._runId == runId do
			local now = os.clock()
			local dt = math.clamp(now - last, 0.01, 0.5)
			last = now
			local ok, err = pcall(function()
				self:_update(dt)
			end)
			if not ok then
				warn("[StormAudio] update error: " .. tostring(err))
			end
			task.wait(UPDATE_INTERVAL)
		end
	end)
end

function StormAudio:stop(): ()
	if self._destroyed then
		return
	end
	self._started = false
	if self._mode == "modern" then
		for _, node in pairs(self._layerNodes) do
			pcall(function()
				node.inst:Stop()
			end)
		end
		if self._gustNode ~= nil then
			pcall(function()
				self._gustNode.inst:Stop()
			end)
		end
		if self._thunderSlots ~= nil then
			for _, slot in ipairs(self._thunderSlots) do
				pcall(function()
					slot.player:Stop()
				end)
				slot.token = (slot.token or 0) + 1
			end
		end
		self._runId += 1
	else
		for _, node in pairs(self._layerNodes) do
			pcall(function()
				node.inst:Stop()
			end)
		end
		if self._gustNode ~= nil then
			pcall(function()
				self._gustNode.inst:Stop()
			end)
		end
		if self._thunderSlots ~= nil then
			for _, slot in ipairs(self._thunderSlots) do
				pcall(function()
					slot.inst:Stop()
				end)
				slot.token = (slot.token or 0) + 1
			end
		end
		self._runId += 1
	end
	table.clear(self._pendingDucks)
	self._duckUntil = 0
	self._duckDepth = 0
	self._currentDuck = 1
	self:_applyFaderVolumes()
	self:_publishDebug()
	pcall(function()
		Workspace:SetAttribute("StormAudioStarted", false)
	end)
end

function StormAudio:destroy(): ()
	if self._destroyed then
		return
	end
	self:_stopInternal()
	self._destroyed = true
	if self._rig ~= nil then
		pcall(function()
			self._rig:Destroy()
		end)
		self._rig = nil
	end
	self._layerNodes = {}
	self._thunderSlots = nil
	self._gustNode = nil
	self._pendingDucks = {}
	self._thunderFader = nil
	self._thunderBus = nil
	self._envEq = nil
	self._envReverb = nil
	self._legacyEnvGroup = nil
	self._legacyEnvEq = nil
	self._legacyEnvReverb = nil
	if StormAudio._activeInstance == self then
		StormAudio._activeInstance = nil
	end
end

function StormAudio:_stopInternal(): ()
	self._started = false
	self._runId += 1
	if self._thunderSlots ~= nil then
		for _, slot in ipairs(self._thunderSlots) do
			local inst = if slot.player ~= nil then slot.player else slot.inst
			if inst ~= nil then
				pcall(function()
					inst:Stop()
				end)
			end
			slot.token = (slot.token or 0) + 1
		end
	end
	for _, node in pairs(self._layerNodes or {}) do
		pcall(function()
			node.inst:Stop()
		end)
	end
	if self._gustNode ~= nil then
		pcall(function()
			self._gustNode.inst:Stop()
		end)
	end
end

-- ---------------------------------------------------------------------------
-- Public controls
-- ---------------------------------------------------------------------------

function StormAudio:setPreset(name: any): ()
	local resolved = resolvePresetName(name)
	if resolved == self._preset then
		return
	end
	self._preset = resolved
	pcall(function()
		Workspace:SetAttribute("StormAudioPreset", self._preset)
	end)
end

function StormAudio:getPreset(): string
	return self._preset
end

function StormAudio:setMasterVolume(volume: number): ()
	if type(volume) ~= "number" or volume ~= volume then
		return
	end
	self._masterVolume = math.clamp(volume, 0, 1.5)
	self:_applyFaderVolumes()
	self:_publishDebug()
end

function StormAudio:getMasterVolume(): number
	return self._masterVolume
end

-- Public environment control (controller method; also callable on the module
-- table via `StormAudio:setEnvironment(opts)` to reach the active instance).
-- opts = { underwater:boolean?, indoorFactor:number?, rainExposure:number?,
--          intensity:number? }
-- Unspecified fields keep their previous target. Values are smoothed over
-- ~0.5s (ENV_SMOOTH_TAU) inside _update.
function StormAudio:setEnvironment(opts: any): any
	if self == StormAudio then
		local inst = StormAudio._activeInstance
		if inst ~= nil and inst ~= StormAudio then
			return inst:setEnvironment(opts)
		end
		return self
	end
	if opts == nil and type(self) == "table" and self._envTarget == nil then
		-- Dot-call on the module table: StormAudio.setEnvironment(opts).
		local inst = StormAudio._activeInstance
		if inst ~= nil then
			return inst:setEnvironment(self)
		end
		return self
	end
	if type(opts) ~= "table" then
		return self
	end
	if self._destroyed then
		return self
	end
	self._envTarget = StormAudio.sanitizeEnvironment(opts, self._envTarget)
	pcall(function()
		Workspace:SetAttribute("StormAudioEnvUnderwaterTarget", self._envTarget.underwater)
		Workspace:SetAttribute("StormAudioEnvIndoorTarget", self._envTarget.indoorFactor)
		Workspace:SetAttribute("StormAudioEnvRainExposureTarget", self._envTarget.rainExposure)
		Workspace:SetAttribute("StormAudioEnvIntensityTarget", self._envTarget.intensity)
	end)
	return self
end

function StormAudio:getEnvironment(): any
	local out: any = {
		underwater = self._envCurrent.underwater >= 0.5,
		indoorFactor = self._envCurrent.indoorFactor,
		rainExposure = self._envCurrent.rainExposure,
		intensity = self._envCurrent.intensity,
	}
	if type(self._envTarget) == "table" then
		out.target = table.clone(self._envTarget)
	end
	return out
end

-- Play a distance-delayed thunder event.
-- spec = {
--   category = "close" | "mid" | "distant",
--   delay = seconds from now until sound onset (already network-adjusted,
--           computed from listener -> lightning polyline distance),
--   position = Vector3? (nearest point on the lightning path; informational,
--           thunder playback is 2D on a dedicated bus),
--   intensity = number? (0..1.5),
--   seed = number?,
--   eventId = any?,
-- }
-- Returns true when a sound was scheduled.

-- Retry Play until the AudioPlayer is actually playing; if the override asset
-- never becomes playable, demote it and replay the synth fallback so a strike
-- is never silently lost.
function StormAudio:_verifyThunderPlay(slot: any, token: number, category: string, key: string, usedFallback: boolean, assetId: string): ()
	task.spawn(function()
		local player = slot.player
		if player == nil or self._mode ~= "modern" then
			return
		end
		local playing = false
		for _ = 1, THUNDER_PLAY_RETRIES do
			task.wait(THUNDER_RETRY_INTERVAL)
			if self._destroyed or not self._started or slot.token ~= token then
				return
			end
			local ok, isPlaying = pcall(function()
				return player.IsPlaying
			end)
			if ok and isPlaying == true then
				playing = true
				break
			end
			pcall(function()
				player:Play()
			end)
		end
		if playing then
			slot.lastPlaying = true
			self:_publishDebug()
			return
		end

		-- Override asset did not play: mark invalid and retry with synth asset.
		local synth = SYNTH_ASSETS[key]
		if not usedFallback and type(assetId) == "string" and self._invalidAssets[assetId] ~= true then
			self._invalidAssets[assetId] = true
			if type(synth) == "string" and synth ~= "" and synth ~= assetId and self._invalidAssets[synth] ~= true then
				self._assets[key] = synth
				self._stats.thunderFallbacks += 1
				slot.assetId = synth
				slot.lastCategory = category
				self._stats.lastAssetId = synth
				local okAsset = pcall(function()
					player.Asset = synth
				end)
				if okAsset then
					pcall(function()
						player.TimePosition = 0
					end)
					pcall(function()
						player:Play()
					end)
					for _ = 1, THUNDER_PLAY_RETRIES do
						task.wait(THUNDER_RETRY_INTERVAL)
						local ok, isPlaying = pcall(function()
							return player.IsPlaying
						end)
						if ok and isPlaying == true then
							self._publishDebug()
							return
						end
						pcall(function()
							player:Play()
						end)
					end
				end
			end
		end
		self._stats.thunderFailed += 1
		slot.lastPlaying = false
		self:_publishDebug()
	end)
end

function StormAudio:playThunder(spec: any): boolean
	if self._destroyed or not self._started or type(spec) ~= "table" then
		return false
	end
	local category = spec.category
	if type(category) ~= "string" or THUNDER_CATEGORIES[category] == nil then
		category = "distant"
	end
	local catSpec = THUNDER_CATEGORIES[category]

	-- Resolve available variants (semantic key -> usable assetId, with synth
	-- fallback when an override id was validated as unplayable).
	local variants: { { key: string, id: string, fallback: boolean } } = {}
	for _, key in ipairs(catSpec.assetKeys) do
		local id, isFallback = self:_resolveThunderAsset(key)
		if id ~= nil and id ~= "" then
			table.insert(variants, { key = key, id = id, fallback = isFallback })
		end
	end
	if #variants == 0 then
		self._stats.thunderFailed += 1
		self:_publishDebug()
		return false
	end

	-- Rate limit thunder scheduling (generous: server ceiling 48/min + clusters).
	local now = os.clock()
	for i = #self._thunderTimes, 1, -1 do
		if now - self._thunderTimes[i] > THUNDER_RATE_WINDOW then
			table.remove(self._thunderTimes, i)
		end
	end
	if #self._thunderTimes >= THUNDER_RATE_MAX then
		self._stats.thunderDropped += 1
		self:_publishDebug()
		return false
	end
	table.insert(self._thunderTimes, now)

	-- No-repeat variant selection.
	local chosenIndex = self._rng:NextInteger(1, #variants)
	if #variants > 1 and chosenIndex == self._lastVariant[category] then
		chosenIndex = (chosenIndex % #variants) + 1
	end
	self._lastVariant[category] = chosenIndex
	local chosen = variants[chosenIndex]
	local key = chosen.key
	local assetId = chosen.id
	local usedFallback = chosen.fallback

	local delay = spec.delay
	if type(delay) ~= "number" or delay ~= delay then
		delay = 0
	end
	delay = math.clamp(delay, 0, MAX_THUNDER_DELAY)

	local intensity = spec.intensity
	if type(intensity) ~= "number" or intensity ~= intensity then
		intensity = 0.8
	end
	intensity = math.clamp(intensity, 0.1, 1.5)
	local intensityScale = 0.80 + 0.20 * math.min(intensity, 1.25)
	local speed = catSpec.speedMin + self._rng:NextNumber() * (catSpec.speedMax - catSpec.speedMin)
	-- Player/bus split: modern bus applies master*boost on ThunderBus; direct
	-- output and legacy multiply master (and legacy also duck) per player.
	local playerVolume = math.clamp(catSpec.baseVolume * intensityScale, 0, 2)

	-- Pick the least-busy pool slot.
	local slots = self._thunderSlots
	if slots == nil or #slots == 0 then
		return false
	end
	local bestIndex = 1
	local bestBusy = math.huge
	for i = 1, #slots do
		local busy = slots[i].busyUntil or 0
		if busy < bestBusy then
			bestBusy = busy
			bestIndex = i
		end
	end
	local slot = slots[bestIndex]
	local estDuration = if category == "close" then 6.5 elseif category == "mid" then 7.0 else 7.5
	slot.busyUntil = now + delay + estDuration
	slot.token = (slot.token or 0) + 1
	local token = slot.token
	slot.lastCategory = category
	slot.lastVolume = playerVolume

	-- Drop any stale pending duck tied to this slot's previous schedule.
	for i = #self._pendingDucks, 1, -1 do
		if self._pendingDucks[i].slot == slot then
			table.remove(self._pendingDucks, i)
		end
	end

	-- Assign asset / playback params immediately so the asset has the whole
	-- delay window to load (AutoLoad=true on modern players).
	if self._mode == "modern" then
		local player: AudioPlayer = slot.player
		pcall(function()
			player.Looping = false
		end)
		pcall(function()
			player.PlaybackSpeed = speed
		end)
		local modernVolume = playerVolume
		if slot.directToOutput then
			modernVolume = math.clamp(playerVolume * self._masterVolume, 0, 2)
		end
		pcall(function()
			player.Volume = modernVolume
		end)
		slot.lastVolume = modernVolume
		if assetId ~= slot.assetId then
			local okAsset = pcall(function()
				player.Asset = assetId
			end)
			if okAsset then
				slot.assetId = assetId
			else
				-- Asset assignment rejected: try the synth fallback immediately.
				local synth = SYNTH_ASSETS[key]
				if not usedFallback and type(synth) == "string" and synth ~= "" then
					local okSynth = pcall(function()
						player.Asset = synth
					end)
					if okSynth then
						slot.assetId = synth
						assetId = synth
						usedFallback = true
						self._stats.thunderFallbacks += 1
					end
				end
			end
		end
		slot.key = key
	else
		local sound: Sound = slot.inst
		local legacyVolume = math.clamp(playerVolume * self._masterVolume * self._currentDuck, 0, 10)
		pcall(function()
			sound.SoundId = assetId
		end)
		pcall(function()
			sound.Volume = legacyVolume
		end)
		pcall(function()
			sound.PlaybackSpeed = speed
		end)
		slot.assetId = assetId
		slot.key = key
		slot.lastVolume = legacyVolume
	end

	-- Duck beds on high-priority onset (at the actual onset time).
	if catSpec.duck > 0 then
		table.insert(self._pendingDucks, { at = now + delay, depth = catSpec.duck, slot = slot, token = token })
	end

	self._stats.thunderScheduled += 1
	self._stats.lastCategory = category
	self._stats.lastDelay = delay
	self._stats.lastAssetId = assetId
	self._stats.lastSlot = bestIndex
	self._stats.lastVolume = slot.lastVolume or 0
	self._stats.lastPlayerVolume = playerVolume
	self._publishDebug()

	local function fire()
		if self._destroyed or not self._started then
			return
		end
		if slot.token ~= token then
			return -- slot was rescheduled for a newer strike
		end
		self._stats.byCategory[category] = (self._stats.byCategory[category] or 0) + 1
		self._thunderCount += 1

		local inst = if self._mode == "modern" then slot.player else slot.inst
		if inst == nil then
			self._stats.thunderFailed += 1
			self:_publishDebug()
			return
		end

		-- Set volume at fire time so master/duck changes during the delay apply.
		if self._mode == "modern" then
			local fireVolume = playerVolume
			if slot.directToOutput then
				fireVolume = math.clamp(playerVolume * self._masterVolume, 0, 2)
			end
			pcall(function()
				inst.Volume = fireVolume
			end)
			slot.lastVolume = fireVolume
		else
			local fireVolume = math.clamp(playerVolume * self._masterVolume * self._currentDuck, 0, 10)
			pcall(function()
				inst.Volume = fireVolume
			end)
			slot.lastVolume = fireVolume
		end

		-- Each step in its own pcall: a TimePosition failure must never skip Play.
		pcall(function()
			inst:Stop()
		end)
		pcall(function()
			inst.TimePosition = 0
		end)
		local okPlay, playErr = pcall(function()
			inst:Play()
		end)
		if not okPlay then
			warn("[StormAudio] thunder Play failed: " .. tostring(playErr))
		end

		self._stats.thunderPlayed += 1
		self._stats.lastCategory = category
		self._stats.lastDelay = delay
		self._stats.lastAssetId = assetId
		self._stats.lastSlot = bestIndex
		self._stats.lastVolume = slot.lastVolume or 0
		self:_publishDebug()

		if self._mode == "modern" then
			self:_verifyThunderPlay(slot, token, category, key, usedFallback, assetId)
		end
	end

	if delay > 0.02 then
		task.delay(delay, fire)
	else
		fire()
	end
	return true
end

function StormAudio:getDebugState(): any
	local layers = {}
	for layer, node in pairs(self._layerNodes) do
		layers[layer] = node.currentVol
	end
	local thunderSlots = {}
	if self._thunderSlots ~= nil then
		for i, slot in ipairs(self._thunderSlots) do
			local inst = if slot.player ~= nil then slot.player else slot.inst
			local playing = false
			local ready = false
			if inst ~= nil then
				pcall(function()
					playing = inst.IsPlaying == true
				end)
				if slot.player ~= nil then
					pcall(function()
						ready = inst.IsReady == true
					end)
				end
			end
			thunderSlots[i] = {
				playing = playing,
				ready = ready,
				assetId = slot.assetId or "",
				key = slot.key or "",
				volume = slot.lastVolume or 0,
				busyUntil = slot.busyUntil or 0,
			}
		end
	end
	return {
		mode = self._mode,
		preset = self._preset,
		started = self._started,
		destroyed = self._destroyed,
		masterVolume = self._masterVolume,
		duck = self._currentDuck,
		duckUntil = self._duckUntil,
		duckDepth = self._duckDepth,
		pendingDucks = #self._pendingDucks,
		spatialThunder = false,
		thunderMode = self._thunderMode,
		thunderBusVolume = if self._thunderFader ~= nil then self._thunderFader.Volume else 0,
		thunderSlots = thunderSlots,
		layers = layers,
		thunderScheduled = self._stats.thunderScheduled,
		thunderPlayed = self._stats.thunderPlayed,
		thunderDropped = self._stats.thunderDropped,
		thunderFailed = self._stats.thunderFailed,
		thunderFallbacks = self._stats.thunderFallbacks,
		thunderByCategory = self._stats.byCategory,
		lastCategory = self._stats.lastCategory,
		lastDelay = self._stats.lastDelay,
		lastAssetId = self._stats.lastAssetId,
		lastSlot = self._stats.lastSlot,
		lastVolume = self._stats.lastVolume,
		compressor = self._compressor ~= nil,
		environment = {
			underwater = self._envCurrent.underwater,
			indoorFactor = self._envCurrent.indoorFactor,
			rainExposure = self._envCurrent.rainExposure,
			intensity = self._envCurrent.intensity,
			target = table.clone(self._envTarget),
			eq = self._envMix.lowGainDb ~= nil and {
				low = self._envMix.lowGainDb,
				mid = self._envMix.midGainDb,
				high = self._envMix.highGainDb,
				bypass = self._envMix.eqBypass,
			} or nil,
			reverbWet = self._envMix.reverbWet,
			reverbDecay = self._envMix.reverbDecay,
			bubbleGain = self._envMix.bubbleGain,
			eqMode = if self._envEq ~= nil then "modern-equalizer" elseif self._legacyEnvEq ~= nil then "legacy-effect" else "none",
			reverbMode = if self._envReverb ~= nil then "modern-reverb" elseif self._legacyEnvReverb ~= nil then "legacy-effect" else "none",
		},
	}
end

-- ---------------------------------------------------------------------------
-- Controller tick (8 Hz)
-- ---------------------------------------------------------------------------

function StormAudio:_update(dt: number): ()
	if self._destroyed or not self._started then
		return
	end
	self._time += dt
	local t = self._time
	local gains = PRESET_GAINS[self._preset] or PRESET_GAINS.storm
	local gs = gains.gustStrength or 1

	-- Environment (setEnvironment + StormAudioMuffle / underwater attr hooks).
	-- Smoothed with ENV_SMOOTH_TAU (~0.5s settle) so transitions never pop.
	local muffle = Workspace:GetAttribute("StormAudioMuffle")
	if type(muffle) ~= "number" or muffle ~= muffle then
		muffle = 0
	end
	muffle = math.clamp(muffle, 0, 1)
	local poolDebug = Workspace:FindFirstChild("PoolDebug")
	local poolUnderwater = false
	if poolDebug ~= nil and poolDebug:GetAttribute("Underwater") == true then
		poolUnderwater = true
	end
	if Workspace:GetAttribute("OceanCameraUnderwater") == true then
		poolUnderwater = true
	end
	local envTarget = self._envTarget or ENV_DEFAULT
	local targetUnder = if envTarget.underwater or poolUnderwater then 1 else 0
	local targetIndoor = math.max(clampNumber(envTarget.indoorFactor, 0, 1, 0), muffle)
	local targetRain = clampNumber(envTarget.rainExposure, 0, 1, 1)
	local targetIntensity = clampNumber(envTarget.intensity, 0, 2, 1)

	local envCur = self._envCurrent
	local envAlpha = 1 - math.exp(-dt / ENV_SMOOTH_TAU)
	envCur.underwater += (targetUnder - envCur.underwater) * envAlpha
	envCur.indoorFactor += (targetIndoor - envCur.indoorFactor) * envAlpha
	envCur.rainExposure += (targetRain - envCur.rainExposure) * envAlpha
	envCur.intensity += (targetIntensity - envCur.intensity) * envAlpha
	if math.abs(envCur.underwater - targetUnder) < 0.002 then
		envCur.underwater = targetUnder
	end
	if math.abs(envCur.indoorFactor - targetIndoor) < 0.002 then
		envCur.indoorFactor = targetIndoor
	end
	if math.abs(envCur.rainExposure - targetRain) < 0.002 then
		envCur.rainExposure = targetRain
	end
	if math.abs(envCur.intensity - targetIntensity) < 0.002 then
		envCur.intensity = targetIntensity
	end
	local mix = computeEnvironmentMixRaw(envCur.underwater, envCur.indoorFactor, envCur.rainExposure, envCur.intensity)
	self._envMix = mix
	self:_applyEnvironmentMix(mix)
	local under = mix.underwater

	-- Smooth pseudo-random gust signal in [0, 1] (no allocation).
	local n1 = math.noise(t * 0.13 + 11.3, 4.2)
	local n2 = math.noise(t * 0.31 + 27.9, 9.1)
	local gust = math.clamp(0.5 + 0.62 * (0.64 * n1 + 0.36 * n2), 0, 1)
	local howl = gust * gust
	local slow = math.clamp(0.5 + 0.5 * math.noise(t * 0.07 + 5.1, 2.3), 0, 1)
	local swell = math.clamp(0.5 + 0.5 * math.noise(t * 0.09 + 17.7, 6.4), 0, 1)

	local windCut = mix.windLowCut
	local windHighCut = mix.windHighCut
	local rainCut = mix.rainFarCut
	local rainNearCut = mix.rainNearCut
	local oceanCut = mix.oceanCut
	local rumbleCut = mix.rumbleCut
	local interiorGain = math.clamp(mix.interiorCut * (mix.indoorFactor * 0.9 + 0.1 * under), 0, 1)

	-- Target volume/pitch per bed layer.
	local function target(layer: string): (number, number)
		if layer == "wind_low" then
			local v = (gains.wind_low or 0) * (0.76 + 0.42 * gs * gust) * windCut
			local p = 0.95 + 0.11 * gs * gust - 0.06 * under
			return v, p
		elseif layer == "wind_high" then
			local v = (gains.wind_high or 0) * (0.28 + 1.05 * gs * howl) * windHighCut
			local p = 0.97 + 0.17 * gs * gust
			return v, p
		elseif layer == "storm_rumble" then
			local v = (gains.storm_rumble or 0) * (0.82 + 0.30 * slow) * rumbleCut
			local p = 0.94 + 0.08 * slow - 0.08 * under
			return v, p
		elseif layer == "rain_far" then
			local v = (gains.rain_far or 0) * (0.88 + 0.20 * gs * gust) * rainCut
			local p = 0.97 + 0.05 * gs * gust
			return v, p
		elseif layer == "rain_near" then
			local v = (gains.rain_near or 0) * (0.82 + 0.28 * gs * gust) * rainNearCut
			return v, 1.0
		elseif layer == "ocean_bed" then
			local v = (gains.ocean_bed or 0) * (0.84 + 0.26 * swell) * oceanCut
			local p = 0.95 + 0.08 * swell - 0.12 * under
			return v, p
		elseif layer == "interior_rain" then
			local v = (gains.interior_rain or 0) * interiorGain * 0.8
			return v, 1.0
		elseif layer == "bubble_detritus" then
			-- Subtle underwater bubble / detritus shimmer; silent above water.
			local v = 0.16 * mix.bubbleGain * (0.72 + 0.28 * swell)
			local p = 1.0 + 0.10 * swell
			return v, p
		end
		return 0, 1
	end

	-- Ducking state from scheduled thunder onsets.
	local now = os.clock()
	if #self._pendingDucks > 0 then
		for i = #self._pendingDucks, 1, -1 do
			local entry = self._pendingDucks[i]
			-- Drop ducks whose scheduled strike was superseded or is ancient.
			local stale = entry.slot ~= nil and entry.slot.token ~= entry.token
			if stale or now - entry.at > 5.0 then
				table.remove(self._pendingDucks, i)
			elseif now >= entry.at then
				self._duckUntil = math.max(self._duckUntil, now + DUCK_HOLD + entry.depth * 0.35)
				self._duckDepth = math.max(self._duckDepth, entry.depth)
				table.remove(self._pendingDucks, i)
			end
		end
	end
	local targetDuck = 1
	if now < self._duckUntil then
		targetDuck = 1 - DUCK_DEPTH * self._duckDepth
	else
		self._duckDepth = 0
		self._duckUntil = 0
	end
	local duckAlpha
	if targetDuck < self._currentDuck then
		duckAlpha = 1 - math.exp(-dt * 9.0)
	else
		duckAlpha = 1 - math.exp(-dt * 1.1)
	end
	self._currentDuck += (targetDuck - self._currentDuck) * duckAlpha
	-- Snap the small residual so the bed bus always returns fully to 1.0.
	if math.abs(self._currentDuck - targetDuck) < 0.002 then
		self._currentDuck = targetDuck
	end
	self._currentDuck = math.clamp(self._currentDuck, 0, 1)

	-- Bed bus gain (master * duck); legacy multiplies per-sound instead.
	local bedGain = self._masterVolume * self._currentDuck
	if self._mode == "modern" then
		if self._busFader ~= nil then
			pcall(function()
				self._busFader.Volume = bedGain
			end)
		end
		if self._thunderFader ~= nil then
			pcall(function()
				self._thunderFader.Volume = math.clamp(self._masterVolume * THUNDER_BUS_BOOST, 0, 1.5)
			end)
		end
	end

	-- Apply smoothed layer volumes / pitches.
	local volAlpha = 1 - math.exp(-dt * 1.6)
	local pitchAlpha = 1 - math.exp(-dt * 0.8)
	for layer, node in pairs(self._layerNodes) do
		local targetVol, targetPitchMul = target(layer)
		if self._mode ~= "modern" or self._busFader == nil then
			targetVol *= bedGain
		end
		node.currentVol += (targetVol - node.currentVol) * volAlpha
		local targetPitch = node.basePitch * targetPitchMul
		node.currentPitch += (targetPitch - node.currentPitch) * pitchAlpha

		if node.isModern then
			if math.abs(node.currentVol - (node.appliedVol or -1)) > 0.0025 then
				node.appliedVol = node.currentVol
				pcall(function()
					node.inst.Volume = math.clamp(node.currentVol, 0, 10)
				end)
			end
			if math.abs(node.currentPitch - (node.appliedPitch or -1)) > 0.003 then
				node.appliedPitch = node.currentPitch
				pcall(function()
					node.inst.PlaybackSpeed = math.clamp(node.currentPitch, 0.2, 3)
				end)
			end
		else
			if math.abs(node.currentVol - (node.appliedVol or -1)) > 0.0025 then
				node.appliedVol = node.currentVol
				pcall(function()
					node.inst.Volume = math.clamp(node.currentVol, 0, 10)
				end)
			end
			if math.abs(node.currentPitch - (node.appliedPitch or -1)) > 0.003 then
				node.appliedPitch = node.currentPitch
				pcall(function()
					node.inst.PlaybackSpeed = math.clamp(node.currentPitch, 0.2, 3)
				end)
			end
		end
	end

	-- Optional wind gust accent one-shot on rising gust peaks.
	self._gustCooldown = math.max(0, self._gustCooldown - dt)
	if self._gustNode ~= nil and gs > 0.35 and self._prevGust < 0.80 and gust >= 0.80 and self._gustCooldown <= 0 then
		local gustGain = (gains.wind_gust or 0) * (0.75 + 0.5 * self._rng:NextNumber()) * windHighCut
		if gustGain > 0.02 then
			local node = self._gustNode
			pcall(function()
				node.inst.Volume = math.clamp(gustGain, 0, 10)
				node.inst.PlaybackSpeed = 0.9 + self._rng:NextNumber() * 0.22
				node.inst.TimePosition = 0
				node.inst:Play()
			end)
			self._gustCooldown = 4.0 + self._rng:NextNumber() * 5.0
		end
	end
	self._prevGust = gust
	self:_publishDebug()
end

return StormAudio
