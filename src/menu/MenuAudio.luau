--!nonstrict
--[[
	MenuAudio - unified loading -> title -> Begin Voyage audio controller (client).

	One continuous audio identity across the 2D loading screen, the title-screen
	camera reveal and the 2D -> 3D handoff:

	  * wave splash bed    continuous 26-30 s seamless looping wave ambience, chosen
	                        from MenuAudio.WAVE_VARIANTS: Splash A (calm lapping,
	                        default), Splash B (rolling harbor breakers) or Splash C
	                        (lively choppy water). Starts once in startLoading() and
	                        is NEVER restarted or faded at startMenuReveal() / the
	                        title reveal; setWaveVariant() swaps the live bed asset
	                        in place. If Splash A's asset is missing the old
	                        menu_amb_wind_surf 32 s bed is used as fallback.
	  * menu_amb_harbor     24 s title ambience layer (lapping water, wood creaks,
	                        lantern tinks). Fades in softly on startMenuReveal().
	  * menu_music_loop     36 s restrained nautical cue (strings, horn, pluck,
	                        frame drum). Fades in slightly behind harbor ambience.
	  * UI one-shots        ui_select / ui_confirm / ui_panel_open / ui_panel_close /
	                        ui_slider / ui_skip, played from a pre-created pool.
	  * voyage_transition   1.9 s map-fold + route-wipe + soft swell cue. beginVoyage()
	                        plays it while all menu beds/music fade out over 1.2-1.8 s,
	                        then invokes onFadeComplete so the caller can start the
	                        gameplay StormAudio beds without a hard cut.

	Audio API:
	  Prefers the modern Audio API (AudioPlayer -> AudioFader category buses ->
	  AudioFader master -> optional AudioEqualizer -> AudioDeviceOutput, all joined
	  with Wire and feature-detected with pcall). This module is intentionally 2D:
	  it does NOT create an AudioListener / AudioEmitter and therefore never steals
	  or duplicates StormAudio / StormFoley's spatial listener. If the modern API
	  or graph wiring is unavailable it falls back to legacy Sound / SoundGroup;
	  if even that fails it runs silently while keeping state/callbacks intact.
	  Missing / empty / malformed asset IDs simply skip that sound - the module
	  never errors because an asset or class is missing.

	Singleton:
	  Only one controller may be active per client. MenuAudio.new() destroys any
	  previously active controller first. MenuAudio.getActive() returns it.

	Public API:
	  local audio = MenuAudio.new({
	      assets = manifest_or_semantic_to_asset_id,
	      volume = 0.85,                 -- master 0..1 (default 0.85)
	      reducedMotion = false,         -- disables pitch / gain micro-variation
	      -- optional:
	      loadFadeDuration = 1.6,
	      revealDuration = 2.4,
	      voyageFadeDuration = 1.5,      -- clamped 1.2..1.8
	      categories = { music = 1, effects = 1, ambience = 1 },
	      enableModernApi = true,
	  })
	  audio:startLoading()               -- starts continuous bed once (fade in)
	  audio:setWaveVariant(name)         -- "Splash A" | "Splash B" | "Splash C";
	                                     -- swaps the live bed asset in place (keeps
	                                     -- playing state + volume); invalid names are
	                                     -- ignored and keep the current variant
	  audio:getWaveVariant()             -- current wave variant name
	  audio:startMenuReveal(duration?)   -- fades in harbor layer + music; bed untouched
	  audio:setInteractive(bool)         -- gates playUi (default true after reveal)
	  audio:playUi("select" | "hover" | "confirm" | "begin" | "panel_open" |
	               "panel_close" | "slider" | "skip" | "voyage_transition" | semanticKey,
	               { force = bool })     -- returns boolean (played or not)
	  audio:beginVoyage(onFadeComplete)  -- transition cue + fade all menu audio -> 0;
	                                     -- onFadeComplete() runs once at fade end
	  audio:setVolumeCategory("music" | "effects" | "ambience" | "master", 0..1)
	  audio:destroy()                    -- stops/disconnects/destroys rig; cancels callbacks

	Diagnostics / test helpers:
	  MenuAudio.BUILTIN_ASSETS, MenuAudio.SEMANTIC_KEYS, MenuAudio.CUE_KEYS
	  MenuAudio.WAVE_VARIANTS, MenuAudio.WAVE_DEFAULT
	  MenuAudio.normalizeAssets(raw) -> { semanticKey = "rbxassetid://..." }
	  MenuAudio.getActive()
	  audio:getState(), audio:isModern(), audio:getDebugState(), audio:setMasterVolume(v)

	Workspace attributes (for integration / QA):
	  MenuAudioActive (bool), MenuAudioState ("idle" | "loading" | "menu" | "voyage" |
	  "gameplay" | "destroyed"), MenuAudioMode ("modern" | "legacy" | "silent"),
	  MenuAudioInteractive (bool)
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local MenuAudio = {}
MenuAudio.__index = MenuAudio

-- ---------------------------------------------------------------------------
-- Semantic asset IDs (filled from _asset_ids_menu_audio.json after upload).
-- Empty string = asset unavailable -> that layer/cue stays silent.
-- ---------------------------------------------------------------------------

local BUILTIN_ASSETS = {
	-- Distinct title wave beds (uploaded 2026-12-22):
	menu_amb_wave_splash_a = "rbxassetid://102706135565369", -- assets/menu_audio/wave_variants/wave_splash_a.wav (26 s loop, slow calm swells, default bed)
	menu_amb_wave_splash_b = "rbxassetid://113554351451407", -- assets/menu_audio/wave_variants/wave_splash_b.wav (30 s loop, big rolling breakers with quiet gaps)
	menu_amb_wave_splash_c = "rbxassetid://133721476512033", -- assets/menu_audio/wave_variants/wave_splash_c.wav (22 s loop, brisk choppy splashes)
	menu_amb_wind_surf = "rbxassetid://93393539976415", -- assets/menu_audio/menu_amb_wind_surf.wav (32 s loop, fallback bed)
	menu_amb_harbor = "rbxassetid://100971866390981", -- assets/menu_audio/menu_amb_harbor.wav (24 s loop)
	menu_music_loop = "rbxassetid://101627463299383", -- assets/menu_audio/menu_music_loop.wav (36 s loop)
	ui_select = "rbxassetid://80757028949005", -- assets/menu_audio/ui_select.wav
	ui_confirm = "rbxassetid://96728942563940", -- assets/menu_audio/ui_confirm.wav
	ui_panel_open = "rbxassetid://91556178056703", -- assets/menu_audio/ui_panel_open.wav
	ui_panel_close = "rbxassetid://136112473625529", -- assets/menu_audio/ui_panel_close.wav
	ui_slider = "rbxassetid://134233496706391", -- assets/menu_audio/ui_slider.wav
	ui_skip = "rbxassetid://88573908330109", -- assets/menu_audio/ui_skip.wav
	voyage_transition = "rbxassetid://124286743921218", -- assets/menu_audio/voyage_transition.wav
}

local SEMANTIC_KEYS = {
	"menu_amb_wave_splash_a",
	"menu_amb_wave_splash_b",
	"menu_amb_wave_splash_c",
	"menu_amb_wind_surf",
	"menu_amb_harbor",
	"menu_music_loop",
	"ui_select",
	"ui_confirm",
	"ui_panel_open",
	"ui_panel_close",
	"ui_slider",
	"ui_skip",
	"voyage_transition",
}

MenuAudio.BUILTIN_ASSETS = BUILTIN_ASSETS
MenuAudio.SEMANTIC_KEYS = SEMANTIC_KEYS

-- Title-screen wave ambience variants (Settings -> WaveSound). Names are the
-- contract values stored in settings; assetKey maps into the asset table.
local WAVE_VARIANTS = {
	{ name = "Splash A", assetKey = "menu_amb_wave_splash_a" },
	{ name = "Splash B", assetKey = "menu_amb_wave_splash_b" },
	{ name = "Splash C", assetKey = "menu_amb_wave_splash_c" },
}
local WAVE_DEFAULT = "Splash A"

local WAVE_BY_NAME: { [string]: any } = {}
local WAVE_BY_LOWER_NAME: { [string]: any } = {}
for _, spec in ipairs(WAVE_VARIANTS) do
	WAVE_BY_NAME[spec.name] = spec
	WAVE_BY_LOWER_NAME[string.lower(spec.name)] = spec
	WAVE_BY_LOWER_NAME[string.lower(spec.assetKey)] = spec
end

MenuAudio.WAVE_VARIANTS = WAVE_VARIANTS
MenuAudio.WAVE_DEFAULT = WAVE_DEFAULT

local function findWaveVariant(name: any): any
	if type(name) ~= "string" then
		return nil
	end
	local trimmed = name:match("^%s*(.-)%s*$") or name
	return WAVE_BY_NAME[trimmed] or WAVE_BY_LOWER_NAME[string.lower(trimmed)]
end

-- ---------------------------------------------------------------------------
-- Tuning
-- ---------------------------------------------------------------------------

local RIG_NAME = "MenuAudioRig"
local UPDATE_HZ = 30
local UPDATE_INTERVAL = 1 / UPDATE_HZ
local POOL_SIZE = 8
local DEFAULT_VOLUME = 0.85
local DEFAULT_LOAD_FADE = 1.6
local DEFAULT_REVEAL_DURATION = 2.4
local DEFAULT_VOYAGE_FADE = 1.5
local VOYAGE_FADE_MIN = 1.2
local VOYAGE_FADE_MAX = 1.8
local SHOT_END_GUARD = 0.03

local CATEGORY_NAMES = { "ambience", "music", "effects" }

local CATEGORY_ALIASES = {
	ambience = "ambience",
	ambient = "ambience",
	amb = "ambience",
	music = "music",
	effects = "effects",
	effect = "effects",
	sfx = "effects",
	ui = "effects",
	master = "master",
	all = "master",
}

-- Loop layers. Gains match assets/menu_audio/menu_audio_manifest.json "gain".
local LOOP_LAYERS = {
	bed = {
		assetKey = "menu_amb_wave_splash_a",
		fallbackAssetKey = "menu_amb_wind_surf",
		category = "ambience",
		gain = 0.62,
		volume = 0.62,
	},
	harbor = { assetKey = "menu_amb_harbor", category = "ambience", gain = 0.12 },
	music = { assetKey = "menu_music_loop", category = "music", gain = 0.26 },
}

-- UI one-shot cues. gain mirrors the manifest's recommended mix gain.
local UI_CUES = {
	ui_select = {
		assetKey = "ui_select",
		gain = 0.42,
		pitchMin = 0.985,
		pitchMax = 1.015,
		minInterval = 0.035,
		maxDuration = 0.25,
		aliases = { "select", "hover" },
	},
	ui_confirm = {
		assetKey = "ui_confirm",
		gain = 0.52,
		pitchMin = 0.996,
		pitchMax = 1.004,
		minInterval = 0.25,
		maxDuration = 1.8,
		aliases = { "confirm", "begin", "begin_voyage", "play" },
	},
	ui_panel_open = {
		assetKey = "ui_panel_open",
		gain = 0.46,
		pitchMin = 0.99,
		pitchMax = 1.01,
		minInterval = 0.10,
		maxDuration = 0.7,
		aliases = { "panel_open", "open" },
	},
	ui_panel_close = {
		assetKey = "ui_panel_close",
		gain = 0.46,
		pitchMin = 0.99,
		pitchMax = 1.01,
		minInterval = 0.10,
		maxDuration = 0.7,
		aliases = { "panel_close", "close" },
	},
	ui_slider = {
		assetKey = "ui_slider",
		gain = 0.30,
		pitchMin = 0.96,
		pitchMax = 1.04,
		minInterval = 0.025,
		maxDuration = 0.14,
		aliases = { "slider", "tick" },
	},
	ui_skip = {
		assetKey = "ui_skip",
		gain = 0.42,
		pitchMin = 0.99,
		pitchMax = 1.01,
		minInterval = 0.20,
		maxDuration = 0.35,
		aliases = { "skip" },
	},
	voyage_transition = {
		assetKey = "voyage_transition",
		gain = 0.72,
		pitchMin = 1.0,
		pitchMax = 1.0,
		minInterval = 0.50,
		maxDuration = 2.2,
		aliases = { "transition", "voyage" },
	},
}

local ALIAS_TO_CUE = {}
for cueKey, spec in pairs(UI_CUES) do
	ALIAS_TO_CUE[cueKey] = cueKey
	for _, alias in ipairs(spec.aliases) do
		ALIAS_TO_CUE[alias] = cueKey
	end
end
MenuAudio.CUE_KEYS = ALIAS_TO_CUE

-- ---------------------------------------------------------------------------
-- Small defensive helpers
-- ---------------------------------------------------------------------------

local function clamp(v: number, lo: number, hi: number): number
	if v ~= v then
		return lo
	end
	if v < lo then
		return lo
	elseif v > hi then
		return hi
	end
	return v
end

local function smoothStep(x: number): number
	local c = clamp(x, 0, 1)
	return c * c * (3 - 2 * c)
end

local function safeSet(instance: any, property: string, value: any): boolean
	if instance == nil then
		return false
	end
	local ok = pcall(function()
		instance[property] = value
	end)
	return ok
end

local function destroyInstance(instance: any): ()
	if instance ~= nil then
		pcall(function()
			instance:Destroy()
		end)
	end
end

local function classAvailable(className: string): boolean
	local ok, inst = pcall(Instance.new, className)
	if ok and inst ~= nil then
		pcall(function()
			inst:Destroy()
		end)
		return true
	end
	return false
end

local function makeWire(parent: Instance, name: string, source: Instance, target: Instance): any
	local wire = nil
	local ok = pcall(function()
		local w = Instance.new("Wire")
		w.Name = name
		w.Parent = parent
		local okSource = pcall(function()
			w.SourceInstance = source
		end)
		if not okSource then
			error("Wire.SourceInstance failed")
		end
		w.TargetInstance = target
		wire = w
	end)
	if not ok then
		destroyInstance(wire)
		return nil
	end
	return wire
end

local function detectModernAudioApi(): boolean
	local ok = pcall(function()
		local player = Instance.new("AudioPlayer")
		local output = Instance.new("AudioDeviceOutput")
		local wire = Instance.new("Wire")
		if player.Asset == nil then
			error("AudioPlayer.Asset missing")
		end
		if player.Play == nil or player.Stop == nil then
			error("AudioPlayer playback methods missing")
		end
		player.Looping = false
		player.Volume = 0
		player.PlaybackSpeed = 1
		wire.SourceInstance = player
		wire.TargetInstance = output
		player:Destroy()
		output:Destroy()
		wire:Destroy()
	end)
	return ok
end

-- ---------------------------------------------------------------------------
-- Asset normalization (accepts numeric IDs, strings, or manifest entries)
-- ---------------------------------------------------------------------------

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
		for _, field in ipairs({ "assetId", "AssetId", "assetID", "id", "rbxAssetId", "asset", "Asset" }) do
			local inner = value[field]
			if inner ~= nil then
				local id = normalizeAssetId(inner)
				if id ~= "" then
					return id
				end
			end
		end
	end
	return ""
end

-- Accepts raw _asset_ids_menu_audio.json (semantic -> {assetId=..., ...}),
-- a flat semantic -> id map under "assetIds"/"ids"/"assets", or a direct
-- semantic -> id table. Returns lowercase semantic key -> "rbxassetid://...".
function MenuAudio.normalizeAssets(raw: any): { [string]: string }
	local out: { [string]: string } = {}
	if type(raw) ~= "table" then
		return out
	end
	local function ingest(tbl: any, allowNested: boolean)
		for key, value in pairs(tbl) do
			if type(key) == "string" then
				local lower = string.lower(key)
				if allowNested and (lower == "assets" or lower == "assetids" or lower == "ids") and type(value) == "table" then
					ingest(value, false)
				else
					local id = normalizeAssetId(value)
					if id ~= "" then
						out[lower] = id
					end
				end
			end
		end
	end
	ingest(raw, true)
	return out
end

local function buildAssetTable(raw: any): { [string]: string }
	local merged: { [string]: string } = {}
	for key, id in pairs(BUILTIN_ASSETS) do
		if type(id) == "string" and id ~= "" then
			merged[key] = id
		end
	end
	for key, id in pairs(MenuAudio.normalizeAssets(raw)) do
		if id ~= "" then
			merged[key] = id
		end
	end
	return merged
end

-- ---------------------------------------------------------------------------
-- Construction
-- ---------------------------------------------------------------------------

MenuAudio._active = nil

function MenuAudio.getActive(): any
	return MenuAudio._active
end

function MenuAudio.new(options: any)
	local opts = if type(options) == "table" then options else {}

	-- Single centralized controller per client.
	local previous = MenuAudio._active
	if previous ~= nil then
		pcall(function()
			previous:destroy()
		end)
		MenuAudio._active = nil
	end

	local self = setmetatable({}, MenuAudio)
	self._destroyed = false
	self._state = "idle"
	self._mode = "legacy"
	self._interactive = false
	self._reducedMotion = opts.reducedMotion == true
	self._assets = buildAssetTable(opts.assets)
	self._waveVariant = WAVE_DEFAULT
	if opts.waveVariant ~= nil then
		local initialVariant = findWaveVariant(opts.waveVariant)
		if initialVariant ~= nil then
			self._waveVariant = initialVariant.name
		end
	end
	self._rng = Random.new(if type(opts.seed) == "number" then math.floor(opts.seed) else 20261221)

	self._masterVolume = DEFAULT_VOLUME
	if type(opts.volume) == "number" and opts.volume == opts.volume then
		self._masterVolume = clamp(opts.volume, 0, 1)
	elseif type(opts.masterVolume) == "number" and opts.masterVolume == opts.masterVolume then
		self._masterVolume = clamp(opts.masterVolume, 0, 1)
	end

	self._categoryVolumes = { ambience = 1, music = 1, effects = 1 }
	if type(opts.categories) == "table" then
		for name, value in pairs(opts.categories) do
			if type(name) == "string" and type(value) == "number" and value == value then
				local canonical = CATEGORY_ALIASES[string.lower(name)]
				if canonical ~= nil and canonical ~= "master" then
					self._categoryVolumes[canonical] = clamp(value, 0, 1)
				end
			end
		end
	end

	self._loadFadeDuration = clamp(tonumber(opts.loadFadeDuration) or DEFAULT_LOAD_FADE, 0.1, 8)
	self._revealDuration = clamp(tonumber(opts.revealDuration) or DEFAULT_REVEAL_DURATION, 0.3, 8)
	self._voyageFadeDuration = clamp(tonumber(opts.voyageFadeDuration) or DEFAULT_VOYAGE_FADE, VOYAGE_FADE_MIN, VOYAGE_FADE_MAX)

	self._layers = {}
	self._pool = {}
	self._lastPlayed = {}
	self._voyageCallbacks = {}
	self._voyageActive = false
	self._voyageDone = false
	self._voyageStart = 0
	self._voyageDuration = self._voyageFadeDuration
	self._tickRunning = false
	self._stats = { uiPlayed = 0, uiRejected = 0, fadeCompleted = 0 }

	-- Modern-rig handles
	self._output = nil
	self._eq = nil
	self._masterFader = nil
	self._categoryFaders = {}
	self._useFaders = false

	-- Legacy-rig handles
	self._legacyGroups = {}
	self._legacyUseGroups = false

	-- Clean a stale rig from a previous crashed/abandoned controller.
	local oldRig = SoundService:FindFirstChild(RIG_NAME)
	if oldRig ~= nil then
		destroyInstance(oldRig)
	end
	local rig = Instance.new("Folder")
	rig.Name = RIG_NAME
	rig.Parent = SoundService
	self._rig = rig

	local modernAvailable = opts.enableModernApi ~= false and detectModernAudioApi()
	if modernAvailable then
		local ok, err = pcall(function()
			self:_buildModern(rig)
		end)
		if not ok or self._mode ~= "modern" then
			for _, child in ipairs(rig:GetChildren()) do
				destroyInstance(child)
			end
			self._layers = {}
			self._pool = {}
			self._output = nil
			self._eq = nil
			self._masterFader = nil
			self._categoryFaders = {}
			self._useFaders = false
			self._mode = "legacy"
			if not ok then
				warn("[MenuAudio] modern Audio API setup failed, using legacy fallback: " .. tostring(err))
			end
		end
	end

	if self._mode ~= "modern" then
		local ok, err = pcall(function()
			self:_buildLegacy(rig)
		end)
		if not ok then
			for _, child in ipairs(rig:GetChildren()) do
				destroyInstance(child)
			end
			self._layers = {}
			self._pool = {}
			self._legacyGroups = {}
			self._legacyUseGroups = false
			self._mode = "silent"
			warn("[MenuAudio] legacy Sound setup failed; running silent: " .. tostring(err))
		elseif self._mode == "legacy" and #self._pool == 0 and next(self._layers) == nil then
			-- Sound class missing: stay silent without throwing.
			self._mode = "silent"
			warn("[MenuAudio] legacy Sound class unavailable; running silent")
		end
	end

	MenuAudio._active = self
	self:_setAttributes()
	self:_preload()
	return self
end

-- Resolve which asset a loop layer should use. For the wave bed this honours
-- the selected wave variant and falls back to menu_amb_wind_surf when the
-- selected variant's asset ID is missing.
function MenuAudio:_resolveLayerAssets(layerId: string, def: any): (string, string)
	if layerId == "bed" then
		local spec = WAVE_BY_NAME[self._waveVariant] or WAVE_BY_NAME[WAVE_DEFAULT]
		if spec ~= nil then
			local id = self._assets[spec.assetKey]
			if type(id) == "string" and id ~= "" then
				return spec.assetKey, id
			end
		end
		local fallbackKey = def.fallbackAssetKey
		if fallbackKey ~= nil then
			local fallbackId = self._assets[fallbackKey]
			if type(fallbackId) == "string" and fallbackId ~= "" then
				return fallbackKey, fallbackId
			end
		end
	end
	local id = self._assets[def.assetKey]
	if type(id) == "string" and id ~= "" then
		return def.assetKey, id
	end
	return def.assetKey, ""
end

-- ---------------------------------------------------------------------------
-- Rig construction: modern Audio API
-- ---------------------------------------------------------------------------

function MenuAudio:_buildModern(rig: Folder): ()
	self._mode = "modern"

	local output = Instance.new("AudioDeviceOutput")
	output.Name = "MenuAudioOutput"
	output.Parent = rig
	safeSet(output, "Player", Players.LocalPlayer)
	self._output = output

	-- Optional gentle warm tone shaping on the master bus (feature-detected).
	local eq: any = nil
	if classAvailable("AudioEqualizer") then
		local ok, inst = pcall(Instance.new, "AudioEqualizer")
		if ok and inst ~= nil then
			inst.Name = "MenuToneEQ"
			safeSet(inst, "LowGain", 0)
			safeSet(inst, "MidGain", 0)
			safeSet(inst, "HighGain", -1.2)
			safeSet(inst, "MidRange", NumberRange.new(500, 1500))
			safeSet(inst, "Bypass", false)
			inst.Parent = rig
			eq = inst
		end
	end

	-- Fader graph: source -> category AudioFader -> master AudioFader -> [EQ] -> output.
	local useFaders = classAvailable("AudioFader")
	local masterFader: any = nil
	local categoryFaders: { [string]: any } = {}
	if useFaders then
		local ok = pcall(function()
			local mf = Instance.new("AudioFader")
			mf.Name = "MasterFader"
			mf.Volume = self._masterVolume
			mf.Parent = rig
			masterFader = mf
			for _, cat in ipairs(CATEGORY_NAMES) do
				local f = Instance.new("AudioFader")
				f.Name = "Fader_" .. cat
				f.Volume = self._categoryVolumes[cat] or 1
				f.Parent = rig
				categoryFaders[cat] = f
			end
		end)
		if not ok then
			useFaders = false
			destroyInstance(masterFader)
			masterFader = nil
			for _, f in pairs(categoryFaders) do
				destroyInstance(f)
			end
			categoryFaders = {}
		end
	end

	if useFaders then
		local wires: { any } = {}
		local tail: Instance = masterFader
		if eq ~= nil then
			local w = makeWire(rig, "Wire_MasterToEQ", masterFader, eq)
			if w ~= nil then
				table.insert(wires, w)
				tail = eq
			else
				destroyInstance(eq)
				eq = nil
				tail = masterFader
			end
		end

		local outWire = makeWire(rig, "Wire_MasterToOutput", tail, output)
		if outWire == nil then
			useFaders = false
		else
			table.insert(wires, outWire)
			for _, cat in ipairs(CATEGORY_NAMES) do
				local fader = categoryFaders[cat]
				local w = if fader ~= nil then makeWire(rig, "Wire_" .. cat .. "ToMaster", fader, masterFader) else nil
				if w == nil then
					useFaders = false
					break
				end
				table.insert(wires, w)
			end
		end

		if not useFaders then
			for _, w in ipairs(wires) do
				destroyInstance(w)
			end
			for _, f in pairs(categoryFaders) do
				destroyInstance(f)
			end
			destroyInstance(masterFader)
			destroyInstance(eq)
			categoryFaders = {}
			masterFader = nil
			eq = nil
		end
	else
		-- Equalizer only exists on the fader chain; drop it if faders are absent.
		destroyInstance(eq)
		eq = nil
	end

	self._useFaders = useFaders
	self._masterFader = masterFader
	self._categoryFaders = categoryFaders
	self._eq = eq

	local function sourceTarget(category: string): Instance
		if self._useFaders then
			local fader = self._categoryFaders[category]
			if fader ~= nil then
				return fader
			end
			if self._masterFader ~= nil then
				return self._masterFader
			end
		end
		return self._output
	end

	local preloadList: { Instance } = {}

	-- Continuous loop layers. Missing asset => layer simply absent.
	for layerId, def in pairs(LOOP_LAYERS) do
		local assetKey, assetId = self:_resolveLayerAssets(layerId, def)
		if assetId ~= "" then
			local player = Instance.new("AudioPlayer")
			player.Name = "Layer_" .. layerId
			safeSet(player, "Asset", assetId)
			safeSet(player, "Looping", true)
			safeSet(player, "Volume", 0)
			safeSet(player, "PlaybackSpeed", 1)
			player.Parent = rig
			local wire = makeWire(rig, "Wire_Layer_" .. layerId, player, sourceTarget(def.category))
			if wire ~= nil then
				self._layers[layerId] = {
					id = layerId,
					assetKey = assetKey,
					assetId = assetId,
					category = def.category,
					baseGain = clamp(def.gain, 0, 2),
					player = player,
					isModern = true,
					wire = wire,
					level = 0,
					currentApplied = -1,
					playing = false,
					fade = nil,
				}
				table.insert(preloadList, player)
			else
				destroyInstance(player)
			end
		end
	end

	-- Pooled one-shot players wired to the effects bus (2D, non-spatial).
	for i = 1, POOL_SIZE do
		local okPlayer, player = pcall(Instance.new, "AudioPlayer")
		if not okPlayer or player == nil then
			break
		end
		player.Name = "UiShot_" .. tostring(i)
		safeSet(player, "Looping", false)
		safeSet(player, "Volume", 0)
		safeSet(player, "PlaybackSpeed", 1)
		player.Parent = rig
		local wire = makeWire(rig, "Wire_UiShot_" .. tostring(i), player, sourceTarget("effects"))
		if wire == nil then
			destroyInstance(player)
			break
		end
		local slot = {
			index = i,
			player = player,
			isModern = true,
			wire = wire,
			active = false,
			cue = "",
			baseGain = 0,
			startedAt = 0,
			busyUntil = 0,
			endedConn = nil,
		}
		local okConn, conn = pcall(function()
			return player.Ended:Connect(function()
				if slot.active and (os.clock() - slot.startedAt) >= SHOT_END_GUARD then
					self:_releaseSlot(slot)
				end
			end)
		end)
		if okConn and conn ~= nil then
			slot.endedConn = conn
		end
		table.insert(self._pool, slot)
		table.insert(preloadList, player)
	end

	self._preloadList = preloadList
end

-- ---------------------------------------------------------------------------
-- Rig construction: legacy Sound / SoundGroup fallback
-- ---------------------------------------------------------------------------

function MenuAudio:_buildLegacy(rig: Folder): ()
	self._mode = "legacy"
	self._legacyGroups = {}

	local groupsOk = pcall(function()
		for _, cat in ipairs(CATEGORY_NAMES) do
			local group = Instance.new("SoundGroup")
			group.Name = "Menu_" .. cat
			group.Volume = clamp((self._categoryVolumes[cat] or 1) * self._masterVolume, 0, 10)
			group.Parent = rig
			self._legacyGroups[cat] = group
		end
	end)
	self._legacyUseGroups = groupsOk and next(self._legacyGroups) ~= nil
	if not self._legacyUseGroups then
		self._legacyGroups = {}
	end

	local preloadList: { Instance } = {}

	for layerId, def in pairs(LOOP_LAYERS) do
		local assetKey, assetId = self:_resolveLayerAssets(layerId, def)
		if assetId ~= "" then
			local okSound, sound = pcall(Instance.new, "Sound")
			if okSound and sound ~= nil then
				sound.Name = "Layer_" .. layerId
				sound.SoundId = assetId
				sound.Looped = true
				sound.Volume = 0
				sound.PlaybackSpeed = 1
				if self._legacyUseGroups then
					safeSet(sound, "SoundGroup", self._legacyGroups[def.category])
				end
				sound.Parent = rig
				self._layers[layerId] = {
					id = layerId,
					assetKey = assetKey,
					assetId = assetId,
					category = def.category,
					baseGain = clamp(def.gain, 0, 2),
					player = sound,
					isModern = false,
					level = 0,
					currentApplied = -1,
					playing = false,
					fade = nil,
				}
				table.insert(preloadList, sound)
			end
		end
	end

	for i = 1, POOL_SIZE do
		local okSound, sound = pcall(Instance.new, "Sound")
		if not okSound or sound == nil then
			break
		end
		sound.Name = "UiShot_" .. tostring(i)
		sound.Looped = false
		sound.Volume = 0
		sound.PlaybackSpeed = 1
		if self._legacyUseGroups then
			safeSet(sound, "SoundGroup", self._legacyGroups.effects)
		end
		sound.Parent = rig
		local slot = {
			index = i,
			player = sound,
			isModern = false,
			active = false,
			cue = "",
			baseGain = 0,
			startedAt = 0,
			busyUntil = 0,
			endedConn = nil,
		}
		local okConn, conn = pcall(function()
			return sound.Ended:Connect(function()
				if slot.active and (os.clock() - slot.startedAt) >= SHOT_END_GUARD then
					self:_releaseSlot(slot)
				end
			end)
		end)
		if okConn and conn ~= nil then
			slot.endedConn = conn
		end
		table.insert(self._pool, slot)
		table.insert(preloadList, sound)
	end

	self._preloadList = preloadList
end

function MenuAudio:_preload(): ()
	local list = self._preloadList
	if type(list) ~= "table" or #list == 0 then
		return
	end
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(list)
		end)
	end)
end

-- ---------------------------------------------------------------------------
-- Volume routing
-- ---------------------------------------------------------------------------

function MenuAudio:_applyLayerVolume(layer: any): ()
	if layer == nil or layer.player == nil then
		return
	end
	local raw = layer.baseGain * clamp(layer.level, 0, 1)
	local out = raw
	if self._mode == "modern" then
		if not self._useFaders then
			out = raw * (self._categoryVolumes[layer.category] or 1) * self._masterVolume
		end
	elseif self._mode == "legacy" then
		if not self._legacyUseGroups then
			out = raw * (self._categoryVolumes[layer.category] or 1) * self._masterVolume
		end
	else
		out = 0
	end
	out = clamp(out, 0, 10)
	local prev = layer.currentApplied
	if prev ~= nil and math.abs(out - prev) < 0.00025 then
		return
	end
	layer.currentApplied = out
	safeSet(layer.player, "Volume", out)
end

function MenuAudio:_applySlotVolume(slot: any): ()
	if slot == nil or slot.player == nil then
		return
	end
	local raw = clamp(slot.baseGain, 0, 2)
	local out = raw
	if self._mode == "modern" then
		if not self._useFaders then
			out = raw * (self._categoryVolumes.effects or 1) * self._masterVolume
		end
	elseif self._mode == "legacy" then
		if not self._legacyUseGroups then
			out = raw * (self._categoryVolumes.effects or 1) * self._masterVolume
		end
	else
		out = 0
	end
	safeSet(slot.player, "Volume", clamp(out, 0, 10))
end

function MenuAudio:_pushBusGains(): ()
	if self._mode == "modern" then
		if self._useFaders then
			safeSet(self._masterFader, "Volume", clamp(self._masterVolume, 0, 10))
			for _, cat in ipairs(CATEGORY_NAMES) do
				local fader = self._categoryFaders[cat]
				if fader ~= nil then
					safeSet(fader, "Volume", clamp(self._categoryVolumes[cat] or 1, 0, 10))
				end
			end
		else
			for _, layer in pairs(self._layers) do
				layer.currentApplied = -1
				self:_applyLayerVolume(layer)
			end
			for _, slot in ipairs(self._pool) do
				if slot.active then
					self:_applySlotVolume(slot)
				end
			end
		end
	elseif self._mode == "legacy" then
		if self._legacyUseGroups then
			for _, cat in ipairs(CATEGORY_NAMES) do
				local group = self._legacyGroups[cat]
				if group ~= nil then
					safeSet(group, "Volume", clamp((self._categoryVolumes[cat] or 1) * self._masterVolume, 0, 10))
				end
			end
		else
			for _, layer in pairs(self._layers) do
				layer.currentApplied = -1
				self:_applyLayerVolume(layer)
			end
			for _, slot in ipairs(self._pool) do
				if slot.active then
					self:_applySlotVolume(slot)
				end
			end
		end
	end
end

function MenuAudio:setVolumeCategory(name: any, value: any): any
	if self._destroyed then
		return self
	end
	if type(name) ~= "string" or type(value) ~= "number" or value ~= value then
		return self
	end
	local canonical = CATEGORY_ALIASES[string.lower(name:match("^%s*(.-)%s*$") or name)]
	if canonical == nil then
		return self
	end
	local clamped = clamp(value, 0, 1)
	if canonical == "master" then
		self._masterVolume = clamped
	else
		self._categoryVolumes[canonical] = clamped
	end
	self:_pushBusGains()
	return self
end

function MenuAudio:setMasterVolume(value: any): any
	return self:setVolumeCategory("master", value)
end

function MenuAudio:getVolumeCategory(name: any): number
	if type(name) == "string" then
		local canonical = CATEGORY_ALIASES[string.lower(name)]
		if canonical == "master" then
			return self._masterVolume
		elseif canonical ~= nil then
			return self._categoryVolumes[canonical] or 1
		end
	end
	return self._masterVolume
end

-- ---------------------------------------------------------------------------
-- Layer fades + centralized tick (no per-frame node creation)
-- ---------------------------------------------------------------------------

function MenuAudio:_startLayer(layerId: string, fadeDuration: number, delay: number): ()
	local layer = self._layers[layerId]
	if layer == nil or layer.player == nil then
		return
	end
	if not layer.playing then
		local ok = pcall(function()
			layer.player:Play()
		end)
		if not ok then
			return
		end
		layer.playing = true
	end
	local now = os.clock()
	local from = layer.level
	if from >= 0.999 and (delay or 0) <= 0 and layer.fade == nil then
		return
	end
	layer.fade = {
		from = from,
		to = 1,
		startAt = now,
		delay = math.max(0, delay or 0),
		duration = math.max(0.05, fadeDuration or 0.05),
	}
end

function MenuAudio:_hasTickWork(): boolean
	if self._voyageActive then
		return true
	end
	for _, layer in pairs(self._layers) do
		if layer.fade ~= nil then
			return true
		end
	end
	return false
end

function MenuAudio:_ensureTick(): ()
	if self._tickRunning or self._destroyed then
		return
	end
	self._tickRunning = true
	task.spawn(function()
		while not self._destroyed and self:_hasTickWork() do
			local ok, err = pcall(function()
				self:_tick()
			end)
			if not ok then
				warn("[MenuAudio] update error: " .. tostring(err))
			end
			task.wait(UPDATE_INTERVAL)
		end
		self._tickRunning = false
		if not self._destroyed and self:_hasTickWork() then
			self:_ensureTick()
		end
	end)
end

function MenuAudio:_tick(): ()
	local now = os.clock()

	for _, layer in pairs(self._layers) do
		local fade = layer.fade
		if fade ~= nil then
			local elapsed = now - fade.startAt - (fade.delay or 0)
			local level = fade.to
			local finished = false
			if elapsed <= 0 then
				level = fade.from
			elseif elapsed >= fade.duration then
				level = fade.to
				layer.fade = nil
				finished = true
			else
				level = fade.from + (fade.to - fade.from) * smoothStep(elapsed / fade.duration)
			end
			if finished or math.abs(level - layer.level) > 0.0003 then
				layer.level = level
				self:_applyLayerVolume(layer)
			end
		end
	end

	if self._voyageActive and (now - self._voyageStart) >= self._voyageDuration then
		self:_completeVoyage()
	end
end

function MenuAudio:_completeVoyage(): ()
	if not self._voyageActive then
		return
	end
	self._voyageActive = false
	self._voyageDone = true
	self._state = "gameplay"
	self._interactive = false
	self._stats.fadeCompleted += 1

	for _, layer in pairs(self._layers) do
		layer.fade = nil
		layer.level = 0
		self:_applyLayerVolume(layer)
		if layer.playing then
			pcall(function()
				layer.player:Stop()
			end)
			layer.playing = false
		end
	end

	self:_setAttributes()

	local callbacks = self._voyageCallbacks
	self._voyageCallbacks = {}
	for _, callback in ipairs(callbacks) do
		task.spawn(function()
			if self._destroyed then
				return
			end
			local ok, err = pcall(callback)
			if not ok then
				warn("[MenuAudio] onFadeComplete error: " .. tostring(err))
			end
		end)
	end
end

-- ---------------------------------------------------------------------------
-- UI one-shot pool
-- ---------------------------------------------------------------------------

function MenuAudio:_releaseSlot(slot: any): ()
	if slot == nil then
		return
	end
	slot.active = false
	slot.cue = ""
	slot.baseGain = 0
	slot.busyUntil = 0
	safeSet(slot.player, "Volume", 0)
end

function MenuAudio:_acquireSlot(now: number): any
	local pool = self._pool
	if #pool == 0 then
		return nil
	end
	local oldest = nil
	for _, slot in ipairs(pool) do
		if slot.active and now >= slot.busyUntil then
			self:_releaseSlot(slot)
		end
		if not slot.active then
			return slot
		end
		if oldest == nil or slot.busyUntil < oldest.busyUntil then
			oldest = slot
		end
	end
	-- All slots busy: steal the one closest to finishing.
	if oldest ~= nil then
		pcall(function()
			oldest.player:Stop()
		end)
		self:_releaseSlot(oldest)
	end
	return oldest
end

function MenuAudio:_playCue(cueKey: string, opts: any): boolean
	if self._destroyed then
		return false
	end
	local spec = UI_CUES[cueKey]
	if spec == nil then
		return false
	end
	local assetId = self._assets[spec.assetKey]
	if assetId == nil or assetId == "" or #self._pool == 0 then
		return false
	end
	local now = os.clock()
	local bypassDebounce = type(opts) == "table" and opts.bypassDebounce == true
	if not bypassDebounce then
		local last = self._lastPlayed[cueKey]
		if last ~= nil and (now - last) < spec.minInterval then
			return false
		end
	end

	local slot = self:_acquireSlot(now)
	if slot == nil then
		return false
	end

	local pitch = 1
	if not self._reducedMotion and spec.pitchMax > spec.pitchMin then
		pitch = spec.pitchMin + self._rng:NextNumber() * (spec.pitchMax - spec.pitchMin)
	end
	local gainVar = 1
	if not self._reducedMotion then
		gainVar = 0.94 + self._rng:NextNumber() * 0.06
	end

	local setupOk = pcall(function()
		if slot.isModern then
			slot.player.Asset = assetId
			slot.player.Looping = false
		else
			slot.player.SoundId = assetId
			slot.player.Looped = false
		end
		safeSet(slot.player, "PlaybackSpeed", pitch)
		safeSet(slot.player, "TimePosition", 0)
	end)
	if not setupOk then
		self:_releaseSlot(slot)
		return false
	end

	slot.active = true
	slot.cue = cueKey
	slot.baseGain = clamp(spec.gain * gainVar, 0, 2)
	slot.startedAt = now
	slot.busyUntil = now + (spec.maxDuration / math.max(pitch, 0.1)) + 0.12
	self:_applySlotVolume(slot)

	local playOk = pcall(function()
		slot.player:Play()
	end)
	if not playOk then
		self:_releaseSlot(slot)
		return false
	end

	self._lastPlayed[cueKey] = now
	self._stats.uiPlayed += 1
	return true
end

-- ---------------------------------------------------------------------------
-- Public lifecycle / menu API
-- ---------------------------------------------------------------------------

function MenuAudio:getWaveVariant(): string
	return self._waveVariant or WAVE_DEFAULT
end

-- Switch the title-screen wave loop in place. Stores the choice for future
-- _startLayer calls and, when the bed AudioPlayer/Sound is already live, swaps
-- its Asset/SoundId without rebuilding the rig, preserving volume, fade level
-- and playing state. Invalid names keep the current variant.
function MenuAudio:setWaveVariant(name: string): any
	if self._destroyed then
		return self
	end
	local spec = findWaveVariant(name)
	if spec == nil then
		return self
	end
	self._waveVariant = spec.name
	self:_setAttributes()

	local layer = self._layers.bed
	if layer == nil or layer.player == nil then
		return self
	end
	local assetKey, assetId = self:_resolveLayerAssets("bed", LOOP_LAYERS.bed)
	if assetId == "" then
		return self
	end
	if layer.assetId == assetId then
		layer.assetKey = assetKey
		return self
	end

	local wasPlaying = layer.playing == true
	local swapped
	if layer.isModern then
		swapped = safeSet(layer.player, "Asset", assetId)
	else
		swapped = safeSet(layer.player, "SoundId", assetId)
	end
	if not swapped then
		return self
	end
	layer.assetKey = assetKey
	layer.assetId = assetId

	-- Changing Sound.SoundId stops a playing Sound; AudioPlayer.Asset may keep
	-- playing. Resume only when the layer was already playing so fades and
	-- volumes continue untouched.
	if wasPlaying then
		local okPlay = pcall(function()
			if layer.isModern and layer.player.IsPlaying == true then
				return
			end
			layer.player:Play()
		end)
		layer.playing = okPlay
	else
		layer.playing = false
	end
	-- If the bed was already requested to fade in (state loading/menu) but its
	-- player stopped during the asset swap, restart the layer fade logic.
	if wasPlaying and not layer.playing and (self._state == "loading" or self._state == "menu") then
		self:_startLayer("bed", 0.25, 0)
		self:_ensureTick()
	end
	return self
end

function MenuAudio:startLoading(): any
	if self._destroyed then
		return self
	end
	if self._state ~= "idle" then
		return self
	end
	self._state = "loading"
	self._interactive = false
	self._voyageActive = false
	self._voyageDone = false
	self:_setAttributes()
	self:_startLayer("bed", self._loadFadeDuration, 0)
	self:_ensureTick()
	return self
end

function MenuAudio:startMenuReveal(duration: any): any
	if self._destroyed then
		return self
	end
	if self._state == "voyage" or self._state == "gameplay" then
		return self
	end
	if self._state == "menu" then
		return self
	end
	if self._state == "idle" then
		self:startLoading()
	end

	local reveal = duration
	if type(reveal) ~= "number" or reveal ~= reveal then
		reveal = self._revealDuration
	end
	reveal = clamp(reveal, 0.3, 8)

	self._state = "menu"
	self._interactive = true
	self:_setAttributes()

	-- The loading bed is deliberately untouched: same AudioPlayer/Sound, same
	-- volume, no restart -> no audible seam at the 2D loading -> title reveal.
	self:_startLayer("harbor", reveal, 0)
	self:_startLayer("music", reveal * 1.15, math.min(0.45, reveal * 0.2))
	self:_ensureTick()
	return self
end

function MenuAudio:setInteractive(interactive: any): any
	if self._destroyed then
		return self
	end
	local nextValue = interactive == true
	if self._interactive ~= nextValue then
		self._interactive = nextValue
		self:_setAttributes()
	end
	return self
end

function MenuAudio:playUi(name: any, opts: any): boolean
	if self._destroyed then
		return false
	end
	if not self._interactive and not (type(opts) == "table" and opts.force == true) then
		self._stats.uiRejected += 1
		return false
	end
	if self._state == "voyage" or self._state == "gameplay" then
		self._stats.uiRejected += 1
		return false
	end
	if type(name) ~= "string" then
		self._stats.uiRejected += 1
		return false
	end
	local trimmed = string.lower(name:match("^%s*(.-)%s*$") or name)
	local cueKey = ALIAS_TO_CUE[trimmed]
	if cueKey == nil then
		self._stats.uiRejected += 1
		return false
	end
	local played = self:_playCue(cueKey, opts)
	if not played then
		self._stats.uiRejected += 1
	end
	return played
end

function MenuAudio:beginVoyage(onFadeComplete: any): any
	if self._destroyed then
		return self
	end

	local hasCallback = type(onFadeComplete) == "function"
	if self._state == "voyage" then
		if hasCallback then
			-- Coalesce duplicate confirm presses into the same handoff.
			local already = false
			for _, cb in ipairs(self._voyageCallbacks) do
				if cb == onFadeComplete then
					already = true
					break
				end
			end
			if not already then
				table.insert(self._voyageCallbacks, onFadeComplete)
			end
		end
		return self
	end
	if self._state == "gameplay" then
		-- Handoff already finished: invoke the caller immediately (next resumption).
		if hasCallback then
			task.spawn(function()
				if self._destroyed then
					return
				end
				local ok, err = pcall(onFadeComplete)
				if not ok then
					warn("[MenuAudio] onFadeComplete error: " .. tostring(err))
				end
			end)
		end
		return self
	end

	if self._state == "idle" then
		self:startLoading()
	end

	if hasCallback then
		table.insert(self._voyageCallbacks, onFadeComplete)
	end

	local now = os.clock()
	self._state = "voyage"
	self._interactive = false
	self._voyageActive = true
	self._voyageDone = false
	self._voyageStart = now
	self._voyageDuration = clamp(self._voyageFadeDuration, VOYAGE_FADE_MIN, VOYAGE_FADE_MAX)
	self:_setAttributes()

	-- Fade every active menu layer to zero together over 1.2-1.8 s.
	for _, layer in pairs(self._layers) do
		if layer.playing then
			layer.fade = {
				from = layer.level,
				to = 0,
				startAt = now,
				delay = 0,
				duration = self._voyageDuration,
			}
		end
	end

	-- Map fold / page turn / route wipe cue starts immediately, overlapping the fade.
	self:_playCue("voyage_transition", { bypassDebounce = true })
	self:_ensureTick()
	return self
end

function MenuAudio:destroy(): ()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._voyageActive = false
	self._voyageCallbacks = {}
	self._state = "destroyed"
	self._interactive = false

	for _, layer in pairs(self._layers) do
		layer.fade = nil
		layer.level = 0
		pcall(function()
			layer.player:Stop()
		end)
		layer.playing = false
	end

	for _, slot in ipairs(self._pool) do
		if slot.endedConn ~= nil then
			pcall(function()
				slot.endedConn:Disconnect()
			end)
			slot.endedConn = nil
		end
		pcall(function()
			slot.player:Stop()
		end)
		slot.active = false
		slot.baseGain = 0
	end

	self._layers = {}
	self._pool = {}
	self._lastPlayed = {}
	self._categoryFaders = {}
	self._legacyGroups = {}
	self._masterFader = nil
	self._eq = nil
	self._output = nil
	self._useFaders = false
	self._legacyUseGroups = false

	if self._rig ~= nil then
		destroyInstance(self._rig)
		self._rig = nil
	end

	if MenuAudio._active == self then
		MenuAudio._active = nil
		pcall(function()
			Workspace:SetAttribute("MenuAudioActive", false)
			Workspace:SetAttribute("MenuAudioState", "destroyed")
			Workspace:SetAttribute("MenuAudioInteractive", false)
		end)
	end
end

-- ---------------------------------------------------------------------------
-- State / diagnostics
-- ---------------------------------------------------------------------------

function MenuAudio:_setAttributes(): ()
	if MenuAudio._active ~= nil and MenuAudio._active ~= self then
		return
	end
	pcall(function()
		Workspace:SetAttribute("MenuAudioState", self._state)
		Workspace:SetAttribute("MenuAudioMode", self._mode)
		Workspace:SetAttribute("MenuAudioInteractive", self._interactive)
		Workspace:SetAttribute("MenuAudioWaveVariant", self._waveVariant)
		local active = self._state == "loading" or self._state == "menu" or self._state == "voyage"
		Workspace:SetAttribute("MenuAudioActive", active)
	end)
end

function MenuAudio:getState(): string
	return self._state
end

function MenuAudio:isModern(): boolean
	return self._mode == "modern"
end

function MenuAudio:getDebugState(): any
	local layers = {}
	for layerId, layer in pairs(self._layers) do
		layers[layerId] = {
			assetKey = layer.assetKey,
			assetId = layer.assetId,
			hasAsset = layer.assetId ~= "",
			level = math.floor(layer.level * 1000 + 0.5) / 1000,
			playing = layer.playing,
			fading = layer.fade ~= nil,
			volume = layer.currentApplied,
		}
	end
	local poolActive = 0
	for _, slot in ipairs(self._pool) do
		if slot.active then
			poolActive += 1
		end
	end
	local assets = {}
	for key, id in pairs(self._assets) do
		assets[key] = id
	end
	return {
		state = self._state,
		mode = self._mode,
		waveVariant = self._waveVariant,
		destroyed = self._destroyed,
		interactive = self._interactive,
		reducedMotion = self._reducedMotion,
		masterVolume = self._masterVolume,
		categoryVolumes = {
			music = self._categoryVolumes.music,
			effects = self._categoryVolumes.effects,
			ambience = self._categoryVolumes.ambience,
		},
		useFaders = self._useFaders,
		useLegacyGroups = self._legacyUseGroups,
		voyageActive = self._voyageActive,
		voyageDone = self._voyageDone,
		layers = layers,
		poolSize = #self._pool,
		poolActive = poolActive,
		uiPlayed = self._stats.uiPlayed,
		uiRejected = self._stats.uiRejected,
		fadeCompleted = self._stats.fadeCompleted,
		assets = assets,
	}
end

return MenuAudio
