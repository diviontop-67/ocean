--!strict
--[[
	StormWeather — client-side cosmetic storm system.

	Open-sky gradient backdrop + sparse CloudCards: the skybox in
	StormSkyConfig.SkyFaces (in the Lighting Sky) is a clean plain StormGrey
	gradient (no cloud images). Storm clouds come from the shared sparse
	StormCloudDeck module: the same 6 soft V2 camera-facing cards as the title
	menu (open centre/zenith/opposite sky), hidden until
	Workspace.WorldRevealed == true and visible for NormalSailing. No dense
	full-ring card deck and no 3D hero cloud volumes are ever built
	(StormSkyConfig.HeroClouds.Enabled = false). Workspace storm folders
	contain `CloudCards/` (sparse deck), and `Weather/` (rain emitters,
	splashes, mist, lightning, thunder). Deterministic multi-stage lightning
	with branching bolts and sheet flashes, camera-local rain with flat
	sea-surface splash rings and two mist layers, and smoothly blended
	Lighting / Atmosphere / post-processing presets. Native Roblox instances
	only: no EditableMesh, EditableImage, custom shaders, uploads, or server
	logic are required.

	RAIN CYCLE (server-clock deterministic, seeded by `seed`):
		wet 60-120 s (1-2 min, randomized each cycle) -> fade-out 12-18 s ->
		dry 150-240 s (2.5-4 min) -> ramp-in 10-18 s -> repeat. During dry:
		all rain/splash/mist emitter rates are 0 and disabled, and rain
		curtains are hidden; sky/lightning continue. Current phase / factor /
		seconds remaining are exposed as Workspace and PoolDebug attributes
		`StormRainPhase`, `StormRainFactor`, `StormRainRemaining`,
		`StormRainCycle` and in `:getStats()` as `rainPhase`, `rainFactor`,
		`rainTimeRemaining`, `rainCycleIndex`.

	QUICK START (LocalScript in StarterPlayerScripts or StarterGui):

		local StormWeather = require(game.ReplicatedStorage.OceanShared.StormWeather)

		local storm = StormWeather.new(workspace, {
			preset = "storm",          -- "calm" | "overcast" | "storm" (default "storm")
			seed = 314159,             -- same value on every client => synced strike timing
			transitionTime = 2.4,      -- seconds for preset blends
			autoUpdate = true,         -- false lets you drive :update(dt) yourself
			quality = "auto",          -- "auto" | "high" | "medium" | "low" (card tiers + particle rates)
			-- textures = {             -- all optional; generated PNGs must be uploaded first
			--     rain = "rbxassetid://...",          -- assets/storm/rain_streak.png
			--     rainFar = "rbxassetid://...",       -- assets/storm/rain_sheet.png
			--     splash = "rbxassetid://...",        -- assets/storm/rain_splash.png
			--     rainCurtain = "rbxassetid://...",   -- assets/storm_grey/rain_curtain.png (near curtain cards)
			--     cloudBank = "rbxassetid://...",     -- assets/storm_brighter/cloud_strip.png
			--     cloudPuff = "rbxassetid://...",     -- assets/storm_brighter/cloud_puff.png
			--     cloudWisp = "rbxassetid://...",     -- assets/storm_brighter/cloud_wisp.png
			--     cloudCeiling = "rbxassetid://...",  -- assets/storm_brighter/cloud_ceiling.png (fallback ceiling)
			--     skySide = "rbxassetid://...",       -- assets/storm_brighter/sky_side.png
			--     skyUp = "rbxassetid://...",         -- assets/storm_brighter/sky_up.png
			--     skyDown = "rbxassetid://...",       -- assets/storm_brighter/sky_down.png
			--     lightningCore = "rbxassetid://...", -- assets/storm/lightning_core.png
			--     lightningGlow = "rbxassetid://...", -- assets/storm/lightning_glow.png
			--     -- atmospheric-composition layers (assets/sky):
			--     -- nil => built-in StormSkyConfig.Assets id, "" => disable that layer
			--     canopyCeiling = "rbxassetid://...", -- sky_canopy_ceiling.png (overhead canopy sheet)
			--     stormTower = "rbxassetid://...",    -- sky_stormwall_tower.png (cumulonimbus tower)
			--     stormAnvil = "rbxassetid://...",    -- sky_stormwall_anvil.png (anvil / incus top)
			--     shelfCloud = "rbxassetid://...",    -- sky_shelf_wedge.png (shelf / gust front)
			--     mammatus = "rbxassetid://...",      -- sky_mammatus.png (restrained mammatus patch)
			--     scudRagged = "rbxassetid://...",    -- sky_scud_ragged.png (ragged fractus)
			--     rainCurtainWide = "rbxassetid://...", -- sky_rain_curtain_wide.png (far rain shafts / cores)
			-- },
			-- cloudsEnabled = false,     -- legacy dense ring deck option (retired; ignored)
			-- thunderClose = "",         -- optional SoundId: near thunder (<= 420 studs), delayed by distance / 1225 studs/s
			-- thunderFar = "",           -- optional SoundId: far thunder (> 420 studs); both empty => no audio is created
			-- onOceanHint = function(hint) print(hint.tint, hint.waveBoost) end,
		})

		storm:start()
		-- storm:setPreset("overcast")
		-- storm:triggerLightning()            -- local demo strike in front of the camera
		-- storm:triggerLightning(Vector3.new(0, 1, -420))
		-- storm:stop()                        -- restores lighting/attributes, hides deck; reusable
		-- storm:destroy()                     -- restores + destroys every instance it created
		-- storm:getStats()                    -- card counts + per-emitter Rate/Lifetime/active estimates

	TEXTURE WIRING:
		Without cloud textures the sky is still the clean gradient skybox +
		Atmosphere. Cloud card keys (cloudBank/cloudPuff/cloudWisp/cloudCeiling
		and the canopy/tower/anvil/shelf/mammatus/scud layer keys) default to
		approved V2/StormGrey soft textures in StormSkyConfig.Assets; passing ""
		disables a layer. Cloud cards are only built while
		StormSkyConfig.SkyboxOnly is false. Without rain textures the emitters
		use Roblox's default sparkle squashed into streaks. Without a
		lightningGlow / lightningCore texture the wide halo beam is disabled so
		it can never show a hard-edged quad. Skybox faces come from
		StormSkyConfig.SkyFaces (plain gradient base = flash; lightning flashes
		through Lighting + CloudCards + beams).
		Optional thunderClose / thunderFar SoundIds play local delayed thunder
		(distance / 1225 studs/s) through a small pooled Sound rig; when both are
		empty no audio is created.

	MOTION:
		All rain curtain cards are moved in ONE pass per frame by
		StormSkyMotion.update(), driven by a closed-form function of
		Workspace:GetServerTimeNow() and the analytic integral of the preset's
		gusting wind speed, so different layers drift at different speeds without
		accumulated client phase drift and without any server replication. With
		autoUpdate=false the dt passed to :update(dt) advances motion instead.

	WIND:
		Rain/mist/rain-curtain lean follows StormWeatherDirector's blended wind
		direction (same vector as Workspace.GlobalWind). StormWeather no longer
		writes Workspace.GlobalWind or Lighting.FogStart/FogEnd/FogColor and no
		longer edits the Atmosphere (owned by StormWeatherDirector), except when
		the optional legacy manageAtmosphere=true flag is passed.

	SYNC CONTRACT:
		Scheduled strike times are derived only from Workspace:GetServerTimeNow(),
		the module's fixed schedule block grid, and the seed. Every client running
		the same preset and seed therefore fires at the same server timestamps
		with no server script. Strike POSITION is camera-framed (within
		+-boltAngleJitterDeg of the camera's horizontal look direction) so each
		player sees it in front of them.

	OWNERSHIP:
		Every scene instance created by this module lives under a folder named
		"StormWeather_<id>" (tagged "StormWeather"). Owned Lighting children
		(Atmosphere / BloomEffect / ColorCorrectionEffect / DepthOfFieldEffect and,
		only when skybox textures are supplied and no Sky exists, a Sky) are also
		tagged "StormWeather"; they are parented to Lighting only while the
		controller is running and detached (Parent = nil) while stopped. Existing
		Lighting instances and Workspace attributes are snapshotted on start and
		restored on stop/destroy. Only instances this module created are destroyed.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Presets = require(script.Parent.StormPresets)
local StormCloudDeck = require(script.Parent.StormCloudDeck)
local StormSkyConfig = require(script.Parent.StormSkyConfig)
local StormSkyMotion = require(script.Parent.StormSkyMotion)
type PresetName = Presets.PresetName
type Preset = Presets.Preset
type LightningPreset = Presets.LightningPreset
type RainPreset = Presets.RainPreset
type WindPreset = Presets.WindPreset
type SkyCard = StormSkyMotion.SkyCard
type CardInit = StormSkyMotion.CardInit

-- ---------------------------------------------------------------------------
-- Public API types
-- ---------------------------------------------------------------------------

export type QualityName = "auto" | "high" | "medium" | "low"

export type TextureOptions = {
	-- rain
	rain: string?, -- near + mid streak sprite (assets/storm/rain_streak.png)
	rainFar: string?, -- far multi-streak sheet sprite (assets/storm/rain_sheet.png)
	splash: string?, -- sea splash ring (assets/storm/rain_splash.png)
	rainCurtain: string?, -- distant vertical rain-curtain card (assets/storm_grey/rain_curtain.png)
	-- clouds
	cloudBank: string?, -- horizon ring strip (assets/storm/cloud_strip.png)
	cloudPuff: string?, -- billowing cumulus cluster (assets/storm/cloud_puff.png)
	cloudWisp: string?, -- foreground scud wisp (assets/storm/cloud_wisp.png)
	cloudCeiling: string?, -- overhead ceiling sheet (assets/storm/cloud_ceiling.png)
	-- optional skybox (all three required to apply)
	skySide: string?, -- assets/storm/sky_side.png (used for all 4 side faces)
	skyUp: string?, -- assets/storm/sky_up.png
	skyDown: string?, -- assets/storm/sky_down.png
	-- lightning
	lightningCore: string?, -- assets/storm/lightning_core.png
	lightningGlow: string?, -- assets/storm/lightning_glow.png
	-- atmospheric composition layers (assets/sky). nil => StormSkyConfig.Assets
	-- default (uploaded); "" => disable the layer.
	canopyCeiling: string?, -- overhead canopy underside sheet
	canopyAlt: string?, -- second soft canopy sheet (variety for canopy ring)
	stormTower: string?, -- cumulonimbus storm-wall tower
	stormAnvil: string?, -- anvil / incus top segment
	shelfCloud: string?, -- broad low shelf / gust-front wedge
	mammatus: string?, -- restrained mammatus patch
	scudRagged: string?, -- ragged fractus scud shreds
	scudRaggedB: string?, -- alternate ragged scud shreds
	rainCurtainWide: string?, -- far rain shafts / storm-wall rain cores
}

export type EmitterStat = {
	rate: number,
	lifetime: number, -- mean Lifetime in seconds
	active: number, -- expected live particles = rate * lifetime (0 when disabled)
}

export type RainPhaseName = "wet" | "fading" | "dry" | "ramping"

export type StormStats = {
	quality: QualityTierName,
	cards: number, -- sky/curtain card Parts (curtains only in skybox-only mode)
	cloudCards: number, -- painted cloud card Parts (0 in skybox-only mode)
	curtainCards: number, -- rain curtain card Parts
	emitters: { [string]: EmitterStat },
	totalActiveParticles: number,
	rainPhase: RainPhaseName,
	rainFactor: number, -- 1 = full wet, 0 = dry pause
	rainTimeRemaining: number, -- seconds left in the current rain phase
	rainCycleIndex: number, -- deterministic cycle counter since session start
}

export type OceanHint = {
	preset: PresetName,
	tint: Color3,
	tintStrength: number,
	foamBoost: number,
	waveBoost: number,
	windDirection: Vector3,
	windSpeed: number,
	storminess: number,
}

export type WindSample = {
	direction: Vector3,
	speed: number,
	storminess: number,
	gust: number,
}

export type StormOptions = {
	preset: PresetName?,
	seed: number?,
	transitionTime: number?,
	autoUpdate: boolean?,
	seaLevel: number?,
	quality: QualityName?,
	cloudsEnabled: boolean?, -- legacy dense ring deck option (retired); sparse StormCloudDeck is always built
	manageAtmosphere: boolean?, -- default false: StormWeatherDirector owns the single Atmosphere; true keeps legacy preset-atmosphere fallback (never touched by flashes)
	thunderClose: string?, -- optional SoundId played for near strikes (<= 420 studs)
	thunderFar: string?, -- optional SoundId played for far strikes (> 420 studs)
	textures: TextureOptions?,
	onOceanHint: ((OceanHint) -> ())?,
}

export type StormController = {
	start: (self: StormController) -> boolean,
	stop: (self: StormController) -> (),
	setPreset: (self: StormController, presetName: PresetName, blendTime: number?) -> boolean,
	update: (self: StormController, dt: number) -> (),
	triggerLightning: (self: StormController, target: Vector3?) -> boolean,
	getWind: (self: StormController) -> WindSample,
	setWindDirection: (self: StormController, direction: Vector3?) -> (),
	setRainIntensity: (self: StormController, multiplier: number) -> (),
	getPreset: (self: StormController) -> PresetName,
	isRunning: (self: StormController) -> boolean,
	getStats: (self: StormController) -> StormStats,
	destroy: (self: StormController) -> (),
}

-- ---------------------------------------------------------------------------
-- Internal types
-- ---------------------------------------------------------------------------

type QualityTier = "high" | "medium" | "low"
type QualityTierName = "auto" | "high" | "medium" | "low"

type QualityConfig = {
	name: QualityTier,
	horizonCards: number,
	wallTowers: number,
	wallAnvils: number,
	wallCores: number,
	canopyCards: number,
	ceilingCards: number,
	shelfCards: number,
	mammatusCards: number,
	scudCards: number,
	rainCurtains: number, -- near translucent curtain cards
	farCurtains: number, -- distant rain-curtain regions
	rateScale: number,
	maxEmitterRate: number,
	enableFarSheet: boolean,
	enableMist: boolean,
	farUpdateEvery: number, -- CFrame refresh cadence for high/slow layers
	midUpdateEvery: number, -- CFrame refresh cadence for shelf/mammatus/curtains
}

type DeckTextures = {
	bank: string,
	puff: string,
	wisp: string,
	ceilingOld: string,
	canopyCeiling: string,
	canopyAlt: string,
	tower: string,
	anvil: string,
	shelf: string,
	mammatus: string,
	scudRagged: string,
	scudRaggedB: string,
	curtainNear: string,
	curtainWide: string,
}

type ThunderPool = {
	folder: Folder,
	sounds: { Sound },
	nextIndex: number,
}

type PendingThunder = {
	delay: number,
	soundId: string,
	volume: number,
	speed: number,
}

type RainRig = {
	part: Part,
	emitter: ParticleEmitter,
	forwardOffset: number,
	yOffset: number,
	isSheet: boolean,
}

type BeamSet = {
	core: Beam,
	mid: Beam,
	halo: Beam,
	a0: number,
	a1: number,
}

type LightningPool = {
	folder: Folder,
	anchor: Part,
	points: { Attachment },
	segments: { BeamSet },
	lightPart: Part,
	light: PointLight,
	hasHalo: boolean,
}

type SegmentDef = {
	a: number,
	b: number,
	s0: number,
	s1: number,
}

type ActiveBolt = {
	elapsed: number,
	energy: number,
	beamSegments: { BeamSet },
	beamsHidden: boolean,
	external: boolean?,
}

type ActiveSheet = {
	elapsed: number,
	energy: number,
	azimuth: number,
}

type HeroCloudState = {
	part: MeshPart,
	def: StormSkyConfig.HeroCloudGroup,
	layerMotion: StormSkyConfig.LayerMotion,
	phase: number,
	baseTint: Color3,
	lastTintR: number,
	lastTintG: number,
	lastTintB: number,
	lastTransparency: number,
	updateEvery: number,
	frameOffset: number,
}

type LightningKind = "bolt" | "sheet"

type LightningEvent = {
	time: number,
	kind: LightningKind,
	energy: number,
	seed: number,
}

type Transition = {
	from: Preset,
	to: Preset,
	elapsed: number,
	duration: number,
}

type PropertySnapshot = {
	instance: Instance,
	property: string,
	value: any,
}

type AttributeSnapshot = {
	existed: boolean,
	value: any,
}

type EnvelopeKey = {
	t: number,
	v: number,
}

-- ---------------------------------------------------------------------------
-- Constants
-- ---------------------------------------------------------------------------

local STORM_TAG = "StormWeather"
local MAX_POINTS = 26
local MAX_SEGMENTS = 24
local SPLASH_POOL_SIZE = 4
local SPLASH_PAD_SIZE = 72
local SPLASH_PAD_OFFSETS: { Vector3 } = {
	Vector3.new(-30, 0, 34),
	Vector3.new(30, 0, 34),
	Vector3.new(-30, 0, -6),
	Vector3.new(30, 0, -6),
}
local SCHEDULE_BLOCK_SECONDS = 120
local OCEAN_HINT_INTERVAL = 0.1

local BOLT_TOTAL_TIME = 0.68
local BOLT_BEAM_VISIBLE_TIME = 0.52
local SHEET_TOTAL_TIME = 0.96

local CORE_WIDTH = 6.4
local MID_WIDTH = 19.0
local HALO_WIDTH = 46.0

local CORE_COLOR = Color3.fromRGB(242, 251, 255)
local MID_COLOR = Color3.fromRGB(143, 211, 255)
local HALO_COLOR = Color3.fromRGB(61, 139, 255)

local FLASH_AMBIENT = Color3.fromRGB(196, 222, 255)
local FLASH_OUTDOOR = Color3.fromRGB(237, 247, 255)
local FLASH_TOP = Color3.fromRGB(244, 250, 255)

-- Distant rain cards: near curtains + far rain regions + dark storm-wall rain
-- cores. All are unlit painted tints (LightInfluence 0 = deterministic under
-- the storm Lighting preset) drawn from white-alpha rain-curtain textures.
local CURTAIN_COLOR = Color3.fromRGB(150, 156, 164) -- #969CA4 near curtain tint (old white-alpha streak sheet)
local CURTAIN_FAR_COLOR = Color3.fromRGB(176, 188, 204) -- #B0BCCC cool grey-blue (V2 far rain shafts)
local RAIN_CORE_COLOR = Color3.fromRGB(96, 116, 140) -- #60748C slate rain core under wall
local CURTAIN_LIGHT_INFLUENCE = 0
local CURTAIN_CANVAS = Vector2.new(256, 512)

-- Rain light response: neutral, lit by the scene instead of self-glowing.
-- (LightEmission low + LightInfluence high, per Roblox rain guidance.)
local RAIN_LIGHT_EMISSION = 0.05
local RAIN_LIGHT_INFLUENCE = 0.85

-- Clockwise tilt (degrees from vertical) of the streak lines baked into
-- assets/storm/rain_sheet.png. The far-sheet emitter subtracts this from the
-- screen-projected fall slant so the baked lines line up with the real 3D
-- rain direction and the distant curtains at every camera angle.
local SHEET_TEXTURE_TILT_DEG = 16.5

-- Optional local thunder audio (pooled Sounds under <root>/Weather/ThunderAudio)
local THUNDER_SPEED_STUDS_PER_SEC = 1225 -- ~343 m/s at 20 studs/m
local THUNDER_POOL_SIZE = 4
local THUNDER_NEAR_MAX_DISTANCE = 420
local THUNDER_MAX_PENDING = 8

-- Workspace.GlobalWind is owned by StormWeatherDirector (blended vector).

-- Rain volume boxes (local X = width, Y = height, Z = thickness along fall).
-- Forward offsets keep the nearest rain face well clear of the camera near
-- plane (near box starts ~22 studs ahead, mid ~34, far ~54) so close drops
-- never blow up into huge bars across the lens.
local NEAR_RAIN_SIZE = Vector3.new(120, 84, 16)
local NEAR_RAIN_FORWARD = 30
local NEAR_RAIN_HEIGHT = 26
local MID_RAIN_SIZE = Vector3.new(220, 120, 28)
local MID_RAIN_FORWARD = 48
local MID_RAIN_HEIGHT = 32
local FAR_RAIN_SIZE = Vector3.new(300, 150, 40)
local FAR_RAIN_FORWARD = 74
local FAR_RAIN_HEIGHT = 36
local MIST_BOX_SIZE = Vector3.new(180, 2, 180)
local MIST_NEAR_RATE_SCALE = 1.5 -- extra near-camera wind-blown mist emitter on the same host part
local MIST_NEAR_LIFETIME_MIN = 1.2
local MIST_NEAR_LIFETIME_MAX = 2.0
local MIST_NEAR_DEFAULT_SIZE = 11

-- SurfaceGui canvas sizes per card silhouette (kept small to bound render
-- targets). Each canvas roughly matches its card's width:height aspect so the
-- painted texture is not squeezed into a square.
local CANVAS_WIDE_STRIP = Vector2.new(1024, 256) -- 4:1 horizon strips
local CANVAS_WIDE = Vector2.new(768, 384) -- 2:1 canopy sheets
local CANVAS_CEILING = Vector2.new(768, 512) -- 3:2 mid-aspect sheets
local CANVAS_CANOPY_CEILING = Vector2.new(1024, 1024) -- 1:1 overhead canopy underside
local CANVAS_TOWER = Vector2.new(512, 1024) -- 1:2 tall storm-wall towers
local CANVAS_ANVIL = Vector2.new(1024, 384) -- 8:3 anvil tops
local CANVAS_SHELF = Vector2.new(1536, 512) -- 3:1 shelf / gust-front wedges
local CANVAS_MAMMATUS = Vector2.new(1024, 512) -- 2:1 mammatus patch
local CANVAS_RAGGED = Vector2.new(1024, 256) -- 4:1 ragged scud shreds
local CANVAS_CURTAIN_WIDE = Vector2.new(512, 1024) -- 1:2 far rain-curtain regions

-- Storm-sky placement bands in studs from the camera. Cards are anchored,
-- camera-following billboard parts, so these radii ARE the apparent distance.
-- Everything sits far beyond the ~200-stud playable ocean. Partial-sky
-- composition: the storm wall + shelf + mammatus are massed around
-- WALL_FOCUS_AZ (in front of the default -Z view), a secondary low bank sits
-- around SECONDARY_FOCUS_AZ, and the rest of the dome stays open gradient sky.
local CLOUD_HORIZON_RADIUS_MIN = 1240
local CLOUD_HORIZON_RADIUS_MAX = 1500
local CLOUD_TOWER_RADIUS_MIN = 1060
local CLOUD_TOWER_RADIUS_MAX = 1320
local CLOUD_ANVIL_RADIUS_MIN = 1150
local CLOUD_ANVIL_RADIUS_MAX = 1420
local CLOUD_CORE_RADIUS_MIN = 900
local CLOUD_CORE_RADIUS_MAX = 1080
local CLOUD_CANOPY_RADIUS_MIN = 660
local CLOUD_CANOPY_RADIUS_MAX = 900
local CLOUD_SHELF_RADIUS_MIN = 760
local CLOUD_SHELF_RADIUS_MAX = 960
local CLOUD_MAMMATUS_RADIUS_MIN = 820
local CLOUD_MAMMATUS_RADIUS_MAX = 960
local CLOUD_SCUD_RADIUS_MIN = 540
local CLOUD_SCUD_RADIUS_MAX = 760
local CLOUD_CEILING_ALTITUDE_MIN = 800
local CLOUD_CEILING_ALTITUDE_STEP = 110
local CURTAIN_NEAR_RADIUS_MIN = 300
local CURTAIN_NEAR_RADIUS_MAX = 460
local CURTAIN_FAR_RADIUS_MIN = 620
local CURTAIN_FAR_RADIUS_MAX = 900

-- Card-ring azimuths (x = cos, z = sin). -pi/2 faces world -Z, the default
-- camera look direction.
-- Partial-coverage sky: clouds are clustered in the primary storm-wall sector
-- ahead (-Z) plus one secondary side/back bank; most of the dome (zenith,
-- centre, opposite sector) stays open gradient sky.
local WALL_FOCUS_AZ = -math.pi * 0.5 -- primary storm wall / tower / anvil sector (-Z)
local SECONDARY_FOCUS_AZ = WALL_FOCUS_AZ + 2.2 -- secondary side/back bank (~right-rear flank)
local SHELF_FOCUS_AZ = -math.pi * 0.5 - 0.15 -- broad shelf arcs across the primary view
local MAMMATUS_AZ = -math.pi * 0.5 - 0.85 -- one restrained mammatus patch, upper-left of wall
local LOW_GAP_AZ = 0.95 -- lower/right sector: wall thins, far rain + haze swallow the horizon

-- Three quick restrikes, then a bounded fade. Consumed for both the Lighting
-- flash and the bolt/beam pulse so geometry and light always agree.
local BOLT_ENVELOPE: { EnvelopeKey } = {
	{ t = 0.000, v = 1.00 },
	{ t = 0.045, v = 0.55 },
	{ t = 0.075, v = 0.34 },
	{ t = 0.105, v = 0.94 },
	{ t = 0.155, v = 0.48 },
	{ t = 0.190, v = 0.18 },
	{ t = 0.225, v = 0.74 },
	{ t = 0.290, v = 0.36 },
	{ t = 0.380, v = 0.14 },
	{ t = 0.520, v = 0.00 },
}

-- Softer, slower double swell used for distant in-cloud sheet lightning.
local SHEET_ENVELOPE: { EnvelopeKey } = {
	{ t = 0.00, v = 0.00 },
	{ t = 0.07, v = 1.00 },
	{ t = 0.16, v = 0.36 },
	{ t = 0.25, v = 0.82 },
	{ t = 0.43, v = 0.30 },
	{ t = 0.90, v = 0.00 },
}

-- Quality tiers: partial-sky card counts, CFrame update cadence and particle
-- shaping. Clouds are clustered in 2 sectors (primary storm wall ahead + one
-- secondary side/back bank) with clear gaps; no overhead ceiling sheet and no
-- full 360-degree ring, so most of the sky stays open gradient (~50-70% open).
-- "auto" picks medium on touch-only devices, high otherwise.
local QUALITY: { [string]: QualityConfig } = {
	high = {
		name = "high",
		horizonCards = 2, -- 1 primary bank + 1 secondary bank
		wallTowers = 2, -- clustered across the primary storm wall
		wallAnvils = 1,
		wallCores = 2, -- rain feet under the wall only
		canopyCards = 2, -- upper-left / upper-right flanks of the wall
		ceilingCards = 0, -- no overhead ceiling sheet (open zenith)
		shelfCards = 1,
		mammatusCards = 1,
		scudCards = 2, -- 1 primary + 1 secondary
		rainCurtains = 0,
		farCurtains = 0,
		rateScale = 0.82,
		maxEmitterRate = 320,
		enableFarSheet = true,
		enableMist = true,
		farUpdateEvery = 2,
		midUpdateEvery = 2,
	},
	medium = {
		name = "medium",
		horizonCards = 1, -- primary bank only
		wallTowers = 1,
		wallAnvils = 1,
		wallCores = 1,
		canopyCards = 1,
		ceilingCards = 0,
		shelfCards = 1,
		mammatusCards = 0,
		scudCards = 1,
		rainCurtains = 0,
		farCurtains = 0,
		rateScale = 0.45,
		maxEmitterRate = 100,
		enableFarSheet = true,
		enableMist = true,
		farUpdateEvery = 3,
		midUpdateEvery = 2,
	},
	low = {
		name = "low",
		horizonCards = 1,
		wallTowers = 1,
		wallAnvils = 1,
		wallCores = 1,
		canopyCards = 1,
		ceilingCards = 0,
		shelfCards = 1,
		mammatusCards = 0,
		scudCards = 0,
		rainCurtains = 0,
		farCurtains = 0,
		rateScale = 0.25,
		maxEmitterRate = 80,
		enableFarSheet = false,
		enableMist = false,
		farUpdateEvery = 4,
		midUpdateEvery = 3,
	},
}

local instanceSerial = 0

-- ---------------------------------------------------------------------------
-- Math / utility helpers
-- ---------------------------------------------------------------------------

local function safeSet(instance: Instance, property: string, value: any): boolean
	local ok = pcall(function()
		(instance :: any)[property] = value
	end)
	return ok
end

local function safeGet(instance: Instance, property: string): boolean
	local ok = pcall(function()
		return (instance :: any)[property]
	end)
	return ok
end

local function resolvePreset(name: any): Preset?
	if name == "calm" then
		return Presets.Presets.calm
	elseif name == "overcast" then
		return Presets.Presets.overcast
	elseif name == "storm" then
		return Presets.Presets.storm
	end
	return nil
end

local function resolveQuality(name: any): QualityConfig
	if name == "high" or name == "medium" or name == "low" then
		return QUALITY[name]
	end
	-- "auto" or invalid: touch-only devices get the medium tier.
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return QUALITY.medium
	end
	return QUALITY.high
end

local function smoothstep01(value: number): number
	local t = math.clamp(value, 0, 1)
	return t * t * (3 - 2 * t)
end

local function sampleEnvelope(keys: { EnvelopeKey }, time: number): number
	local first = keys[1]
	if time <= first.t then
		return first.v
	end
	for i = 1, #keys - 1 do
		local a = keys[i]
		local b = keys[i + 1]
		if time < b.t then
			local u = (time - a.t) / (b.t - a.t)
			return a.v + (b.v - a.v) * u
		end
	end
	return keys[#keys].v
end

-- Deterministic integer seed from (seed, index) using exact <= 2^53 arithmetic.
local function seedFor(seed: number, index: number): number
	local x = bit32.bxor(bit32.band(seed, 0x7FFFFFFF), bit32.band(index, 0x7FFFFFFF), 0x9E3779B9)
	x = bit32.band(x * 48271, 0x7FFFFFFF)
	x = bit32.bxor(x, bit32.rshift(x, 13))
	x = bit32.band(x * 16807, 0x7FFFFFFF)
	x = bit32.bxor(x, bit32.rshift(x, 7))
	return math.max(1, x)
end

local function getCamera(): Camera?
	local cam: Camera? = Workspace.CurrentCamera
	return cam
end

local function cameraForward(cframe: CFrame): Vector3
	local look = cframe.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.05 then
		return Vector3.new(0, 0, -1)
	end
	return flat.Unit
end

local function cameraRight(cframe: CFrame): Vector3
	local forward = cameraForward(cframe)
	return Vector3.new(-forward.Z, 0, forward.X)
end

-- Rain fall direction is shared with the sky module so rain streaks, far
-- sheets, rain curtains and drifting cloud layers all lean with the same wind.
local function rainFallDirection(preset: Preset, windDirectionOverride: Vector3?): Vector3
	return StormSkyMotion.fallDirection(preset :: any, windDirectionOverride)
end

local function beamTransparency(base: number): NumberSequence
	local clampedBase = math.clamp(base, 0, 0.94)
	local topEdge = math.clamp(clampedBase + 0.16, 0, 1)
	local bottomEdge = math.clamp(clampedBase + 0.12, 0, 1)
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, topEdge),
		NumberSequenceKeypoint.new(0.08, clampedBase),
		NumberSequenceKeypoint.new(0.92, clampedBase),
		NumberSequenceKeypoint.new(1, bottomEdge),
	})
end

local function visibilitySequence(base: number): NumberSequence
	local body = math.clamp(base, 0, 1)
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, math.clamp(body + 0.30, 0, 1)),
		NumberSequenceKeypoint.new(0.10, body),
		NumberSequenceKeypoint.new(0.78, body),
		NumberSequenceKeypoint.new(1, 1),
	})
end

local function blendBands(a: { Color3 }, b: { Color3 }, t: number): { Color3 }
	local out: { Color3 } = {}
	for i = 1, 5 do
		local ca = a[i] or a[#a]
		local cb = b[i] or b[#b]
		table.insert(out, ca:Lerp(cb, t))
	end
	return out
end

local function blendPresets(a: Preset, b: Preset, rawT: number): Preset
	local t = math.clamp(rawT, 0, 1)
	local s = smoothstep01(t)
	local function n(x: number, y: number): number
		return x + (y - x) * s
	end
	local function c(x: Color3, y: Color3): Color3
		return x:Lerp(y, s)
	end
	local useB = t >= 0.5
	local windDir = a.wind.direction:Lerp(b.wind.direction, s)
	if windDir.Magnitude < 0.001 then
		windDir = b.wind.direction
	else
		windDir = windDir.Unit
	end

	return {
		name = if useB then b.name else a.name,
		label = if useB then b.label else a.label,
		cloud = {
			coverage = n(a.cloud.coverage, b.cloud.coverage),
			bands = blendBands(a.cloud.bands, b.cloud.bands, s),
			cardTint = c(a.cloud.cardTint, b.cloud.cardTint),
			driftSpeed = n(a.cloud.driftSpeed, b.cloud.driftSpeed),
			breathAmplitude = n(a.cloud.breathAmplitude, b.cloud.breathAmplitude),
			breathSpeed = n(a.cloud.breathSpeed, b.cloud.breathSpeed),
		},
		lighting = {
			clockTime = n(a.lighting.clockTime, b.lighting.clockTime),
			brightness = n(a.lighting.brightness, b.lighting.brightness),
			exposureCompensation = n(a.lighting.exposureCompensation, b.lighting.exposureCompensation),
			ambient = c(a.lighting.ambient, b.lighting.ambient),
			outdoorAmbient = c(a.lighting.outdoorAmbient, b.lighting.outdoorAmbient),
			colorShiftTop = c(a.lighting.colorShiftTop, b.lighting.colorShiftTop),
			colorShiftBottom = c(a.lighting.colorShiftBottom, b.lighting.colorShiftBottom),
			environmentDiffuseScale = n(a.lighting.environmentDiffuseScale, b.lighting.environmentDiffuseScale),
			environmentSpecularScale = n(a.lighting.environmentSpecularScale, b.lighting.environmentSpecularScale),
			shadowSoftness = n(a.lighting.shadowSoftness, b.lighting.shadowSoftness),
			globalShadows = if useB then b.lighting.globalShadows else a.lighting.globalShadows,
		},
		atmosphere = {
			density = n(a.atmosphere.density, b.atmosphere.density),
			offset = n(a.atmosphere.offset, b.atmosphere.offset),
			color = c(a.atmosphere.color, b.atmosphere.color),
			decay = c(a.atmosphere.decay, b.atmosphere.decay),
			glare = n(a.atmosphere.glare, b.atmosphere.glare),
			haze = n(a.atmosphere.haze, b.atmosphere.haze),
			startDistance = n(a.atmosphere.startDistance, b.atmosphere.startDistance),
		},
		bloom = {
			intensity = n(a.bloom.intensity, b.bloom.intensity),
			size = n(a.bloom.size, b.bloom.size),
			threshold = n(a.bloom.threshold, b.bloom.threshold),
		},
		colorCorrection = {
			brightness = n(a.colorCorrection.brightness, b.colorCorrection.brightness),
			contrast = n(a.colorCorrection.contrast, b.colorCorrection.contrast),
			saturation = n(a.colorCorrection.saturation, b.colorCorrection.saturation),
			tint = c(a.colorCorrection.tint, b.colorCorrection.tint),
		},
		sunRays = {
			enabled = if useB then b.sunRays.enabled else a.sunRays.enabled,
			intensity = n(a.sunRays.intensity, b.sunRays.intensity),
			spread = n(a.sunRays.spread, b.sunRays.spread),
		},
		depthOfField = {
			enabled = if useB then b.depthOfField.enabled else a.depthOfField.enabled,
			farIntensity = n(a.depthOfField.farIntensity, b.depthOfField.farIntensity),
			focusDistance = n(a.depthOfField.focusDistance, b.depthOfField.focusDistance),
			inFocusRadius = n(a.depthOfField.inFocusRadius, b.depthOfField.inFocusRadius),
			nearIntensity = n(a.depthOfField.nearIntensity, b.depthOfField.nearIntensity),
		},
		sky = {
			starCount = n(a.sky.starCount, b.sky.starCount),
			celestialBodiesShown = if useB then b.sky.celestialBodiesShown else a.sky.celestialBodiesShown,
			sunAngularSize = n(a.sky.sunAngularSize, b.sky.sunAngularSize),
			moonAngularSize = n(a.sky.moonAngularSize, b.sky.moonAngularSize),
		},
		wind = {
			direction = windDir,
			speed = n(a.wind.speed, b.wind.speed),
			storminess = n(a.wind.storminess, b.wind.storminess),
			gustAmplitude = n(a.wind.gustAmplitude, b.wind.gustAmplitude),
		},
		rain = {
			rate = n(a.rain.rate, b.rain.rate),
			speed = n(a.rain.speed, b.rain.speed),
			lifetimeMin = n(a.rain.lifetimeMin, b.rain.lifetimeMin),
			lifetimeMax = n(a.rain.lifetimeMax, b.rain.lifetimeMax),
			size = n(a.rain.size, b.rain.size),
			squash = n(a.rain.squash, b.rain.squash),
			transparency = n(a.rain.transparency, b.rain.transparency),
			color = c(a.rain.color, b.rain.color),
			midRate = n(a.rain.midRate, b.rain.midRate),
			midSpeed = n(a.rain.midSpeed, b.rain.midSpeed),
			midLifetimeMin = n(a.rain.midLifetimeMin, b.rain.midLifetimeMin),
			midLifetimeMax = n(a.rain.midLifetimeMax, b.rain.midLifetimeMax),
			midSize = n(a.rain.midSize, b.rain.midSize),
			midSquash = n(a.rain.midSquash, b.rain.midSquash),
			midTransparency = n(a.rain.midTransparency, b.rain.midTransparency),
			midColor = c(a.rain.midColor, b.rain.midColor),
			farRate = n(a.rain.farRate, b.rain.farRate),
			farSpeed = n(a.rain.farSpeed, b.rain.farSpeed),
			farLifetimeMin = n(a.rain.farLifetimeMin, b.rain.farLifetimeMin),
			farLifetimeMax = n(a.rain.farLifetimeMax, b.rain.farLifetimeMax),
			farSize = n(a.rain.farSize, b.rain.farSize),
			farTransparency = n(a.rain.farTransparency, b.rain.farTransparency),
			farColor = c(a.rain.farColor, b.rain.farColor),
			spreadDegrees = n(a.rain.spreadDegrees, b.rain.spreadDegrees),
			slant = n(a.rain.slant, b.rain.slant),
			splashRate = n(a.rain.splashRate, b.rain.splashRate),
			splashLifetimeMin = n(a.rain.splashLifetimeMin, b.rain.splashLifetimeMin),
			splashLifetimeMax = n(a.rain.splashLifetimeMax, b.rain.splashLifetimeMax),
			splashSize = n(a.rain.splashSize, b.rain.splashSize),
			splashTransparency = n(a.rain.splashTransparency, b.rain.splashTransparency),
			splashColor = c(a.rain.splashColor, b.rain.splashColor),
			mistRate = n(a.rain.mistRate, b.rain.mistRate),
			mistSize = n(a.rain.mistSize, b.rain.mistSize),
			mistTransparency = n(a.rain.mistTransparency, b.rain.mistTransparency),
			mistColor = c(a.rain.mistColor, b.rain.mistColor),
		},
		lightning = {
			enabled = if useB then b.lightning.enabled else a.lightning.enabled,
			minGap = n(a.lightning.minGap, b.lightning.minGap),
			maxGap = n(a.lightning.maxGap, b.lightning.maxGap),
			sheetChance = n(a.lightning.sheetChance, b.lightning.sheetChance),
			energy = n(a.lightning.energy, b.lightning.energy),
			sheetEnergy = n(a.lightning.sheetEnergy, b.lightning.sheetEnergy),
			branchesMin = if useB then b.lightning.branchesMin else a.lightning.branchesMin,
			branchesMax = if useB then b.lightning.branchesMax else a.lightning.branchesMax,
			boltDistanceMin = n(a.lightning.boltDistanceMin, b.lightning.boltDistanceMin),
			boltDistanceMax = n(a.lightning.boltDistanceMax, b.lightning.boltDistanceMax),
			boltAngleJitterDeg = n(a.lightning.boltAngleJitterDeg, b.lightning.boltAngleJitterDeg),
		},
		ocean = {
			tint = c(a.ocean.tint, b.ocean.tint),
			tintStrength = n(a.ocean.tintStrength, b.ocean.tintStrength),
			foamBoost = n(a.ocean.foamBoost, b.ocean.foamBoost),
			waveBoost = n(a.ocean.waveBoost, b.ocean.waveBoost),
		},
	}
end

-- ---------------------------------------------------------------------------
-- Deterministic lightning schedule (server-time based, no server required)
-- ---------------------------------------------------------------------------

local function generateBlockEvents(blockIndex: number, preset: Preset, baseSeed: number): { LightningEvent }
	local cfg = preset.lightning
	local events: { LightningEvent } = {}
	if not cfg.enabled then
		return events
	end
	local blockStart = blockIndex * SCHEDULE_BLOCK_SECONDS
	local blockEnd = blockStart + SCHEDULE_BLOCK_SECONDS
	local rng = Random.new(seedFor(baseSeed, blockIndex + 101))
	local t = blockStart + rng:NextNumber(0, cfg.minGap)
	local guard = 0
	while t < blockEnd and guard < 96 do
		guard += 1
		local boltSeed = rng:NextInteger(1, 2147483646)
		local energy = rng:NextNumber(0.78, 1.0)
		local kind: LightningKind = "bolt"
		table.insert(events, { time = t, kind = kind, energy = energy, seed = boltSeed })
		local gap = rng:NextNumber(cfg.minGap, cfg.maxGap)
		if gap >= 5.2 and rng:NextNumber() < cfg.sheetChance then
			local sheetTime = t + gap * rng:NextNumber(0.32, 0.68)
			if sheetTime > t + 1.8 and sheetTime < t + gap - 1.2 and sheetTime < blockEnd then
				local sheetKind: LightningKind = "sheet"
				table.insert(events, {
					time = sheetTime,
					kind = sheetKind,
					energy = rng:NextNumber(0.65, 1.0),
					seed = rng:NextInteger(1, 2147483646),
				})
			end
		end
		t += gap
	end
	table.sort(events, function(a, b)
		return a.time < b.time
	end)
	return events
end

-- ---------------------------------------------------------------------------
-- Instance builders (native Parts / SurfaceGuis / Meshes / Beams / Particles)
-- ---------------------------------------------------------------------------

local function newHostPart(parent: Instance, name: string, size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = size
	part.CFrame = CFrame.new(0, 40, 0)
	part.Parent = parent
	return part
end

local function newCardPart(parent: Instance, textureId: string, canvas: Vector2, face: Enum.NormalId): (Part, SurfaceGui, ImageLabel)
	local part = Instance.new("Part")
	part.Name = "CloudCard"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = Vector3.new(100, 50, 0.2)

	local gui = Instance.new("SurfaceGui")
	gui.Name = "CardGui"
	gui.Face = face
	gui.AlwaysOnTop = false
	gui.ClipsDescendants = false
	gui.LightInfluence = 0
	gui.Brightness = 1
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = canvas
	gui.MaxDistance = 0
	safeSet(gui, "PixelsPerStud", 1)
	gui.Parent = part

	local label = Instance.new("ImageLabel")
	label.Name = "Art"
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Size = UDim2.fromScale(1, 1)
	label.Position = UDim2.fromScale(0, 0)
	label.Image = textureId
	label.ImageColor3 = Color3.new(1, 1, 1)
	label.ImageTransparency = 1
	label.ScaleType = Enum.ScaleType.Stretch
	safeSet(label, "ResampleMode", Enum.ResamplerMode.Default)
	label.ZIndex = 1
	label.Parent = gui

	part.Parent = parent
	return part, gui, label
end

local function newEmitterBase(part: Part, name: string): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.Acceleration = Vector3.zero
	emitter.Drag = 0
	emitter.Rotation = NumberRange.new(0, 0)
	emitter.RotSpeed = NumberRange.new(0, 0)
	emitter.ZOffset = 0
	emitter.LockedToPart = false
	emitter.WindAffectsDrag = false
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	emitter.LightEmission = RAIN_LIGHT_EMISSION
	emitter.LightInfluence = RAIN_LIGHT_INFLUENCE
	emitter.Parent = part
	return emitter
end

local function buildStreakRig(
	folder: Folder,
	name: string,
	size: Vector3,
	forwardOffset: number,
	yOffset: number,
	textureId: string
): RainRig
	local part = newHostPart(folder, name, size)
	local emitter = newEmitterBase(part, name .. "Emitter")
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	emitter.Squash = NumberSequence.new(-6.5)
	emitter.SpreadAngle = Vector2.new(1.0, 1.0)
	emitter.Lifetime = NumberRange.new(0.34, 0.48)
	emitter.Speed = NumberRange.new(184, 216)
	-- Warm-neutral multiplier cancels the blue cast baked into rain_streak.png
	-- (RGB ~226,228,255) so the rendered streak is cool-neutral grey.
	emitter.Color = ColorSequence.new(Color3.fromRGB(214, 220, 226))
	emitter.Size = NumberSequence.new(0.42)
	emitter.Transparency = visibilitySequence(0.62)
	if textureId ~= "" then
		emitter.Texture = textureId
	end
	emitter.Parent = part
	return {
		part = part,
		emitter = emitter,
		forwardOffset = forwardOffset,
		yOffset = yOffset,
		isSheet = false,
	}
end

local function buildSheetRig(
	folder: Folder,
	size: Vector3,
	forwardOffset: number,
	yOffset: number,
	textureId: string,
	fallbackTextureId: string
): RainRig
	local part = newHostPart(folder, "RainSheet", size)
	local emitter = newEmitterBase(part, "RainSheetEmitter")
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.SpreadAngle = Vector2.new(1.0, 1.0)
	emitter.Lifetime = NumberRange.new(0.55, 0.70)
	emitter.Speed = NumberRange.new(164, 186)
	-- Warm-neutral multiplier cancels the blue-grey cast baked into
	-- rain_sheet.png so the far sheet renders neutral grey.
	emitter.Color = ColorSequence.new(Color3.fromRGB(208, 214, 220))
	emitter.Size = NumberSequence.new(14)
	emitter.Transparency = visibilitySequence(0.80)
	if textureId ~= "" then
		-- Camera-facing sheet keeps its multi-streak sprite; Rotation is
		-- updated every frame to subtract the baked line tilt so the streaks
		-- sit on the same slant as the real fall vector.
		emitter.Orientation = Enum.ParticleOrientation.FacingCamera
		emitter.Squash = NumberSequence.new(0)
		emitter.Rotation = NumberRange.new(-SHEET_TEXTURE_TILT_DEG, -SHEET_TEXTURE_TILT_DEG)
		emitter.Texture = textureId
	else
		-- Fallback: streak-shaped sprites instead of multi-line sheet cards.
		emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
		emitter.Squash = NumberSequence.new(-6.6)
		emitter.Size = NumberSequence.new(0.36)
		if fallbackTextureId ~= "" then
			emitter.Texture = fallbackTextureId
		end
	end
	emitter.Parent = part
	return {
		part = part,
		emitter = emitter,
		forwardOffset = forwardOffset,
		yOffset = yOffset,
		isSheet = textureId ~= "",
	}
end

local function buildSplashPool(folder: Folder, textureId: string): ({ Part }, { ParticleEmitter })
	local rigs: { Part } = {}
	local emitters: { ParticleEmitter } = {}
	for i = 1, SPLASH_POOL_SIZE do
		local pad = newHostPart(folder, "SplashPad_" .. tostring(i), Vector3.new(SPLASH_PAD_SIZE, 0.2, SPLASH_PAD_SIZE))
		pad.CFrame = CFrame.new(0, 0.25, 0)
		local emitter = newEmitterBase(pad, "SplashEmitter")
		emitter.EmissionDirection = Enum.NormalId.Top
		-- VelocityPerpendicular + upward speed = flat particle plane on the sea.
		emitter.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		emitter.Squash = NumberSequence.new(0)
		emitter.SpreadAngle = Vector2.new(1, 1)
		emitter.Lifetime = NumberRange.new(0.36, 0.52)
		emitter.Speed = NumberRange.new(0.3, 0.8)
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.LightEmission = RAIN_LIGHT_EMISSION
		emitter.LightInfluence = RAIN_LIGHT_INFLUENCE
		-- Warm-neutral multiplier cancels the cyan tint of rain_splash.png.
		emitter.Color = ColorSequence.new(Color3.fromRGB(226, 234, 240))
		emitter.Size = NumberSequence.new(1.0)
		emitter.Transparency = NumberSequence.new(0.5)
		if textureId ~= "" then
			emitter.Texture = textureId
		end
		emitter.Parent = pad
		table.insert(rigs, pad)
		table.insert(emitters, emitter)
	end
	return rigs, emitters
end

local function buildMistRig(folder: Folder): (Part, ParticleEmitter, ParticleEmitter)
	local part = newHostPart(folder, "MistVolume", MIST_BOX_SIZE)
	part.CFrame = CFrame.new(0, 3, 0)
	local emitter = newEmitterBase(part, "MistEmitter")
	-- Host part is rotated so Front points along the preset wind direction;
	-- mist drifts horizontally with the same wind as the rain (no random spin).
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.Orientation = Enum.ParticleOrientation.FacingCamera
	emitter.Squash = NumberSequence.new(0)
	emitter.SpreadAngle = Vector2.new(1.2, 1.2)
	emitter.Lifetime = NumberRange.new(3.6, 5.4)
	emitter.Speed = NumberRange.new(1.0, 2.0)
	emitter.Acceleration = Vector3.zero
	emitter.Rotation = NumberRange.new(0, 0)
	emitter.RotSpeed = NumberRange.new(0, 0)
	emitter.LightEmission = RAIN_LIGHT_EMISSION
	emitter.LightInfluence = RAIN_LIGHT_INFLUENCE
	emitter.Color = ColorSequence.new(Color3.fromRGB(178, 182, 186))
	emitter.Size = NumberSequence.new(9)
	emitter.Transparency = NumberSequence.new(0.94)
	emitter.Parent = part

	-- Near-camera wind-driven mist/spindrift: faster, smaller, more opaque and
	-- gust-responsive; shares the host part so it follows the same wind heading.
	local near = newEmitterBase(part, "MistNearEmitter")
	near.EmissionDirection = Enum.NormalId.Front
	near.Orientation = Enum.ParticleOrientation.FacingCamera
	near.Squash = NumberSequence.new(0)
	near.SpreadAngle = Vector2.new(4.5, 4.5)
	near.Lifetime = NumberRange.new(MIST_NEAR_LIFETIME_MIN, MIST_NEAR_LIFETIME_MAX)
	near.Speed = NumberRange.new(9.0, 14.0)
	near.Acceleration = Vector3.zero
	near.Rotation = NumberRange.new(-8, 8)
	near.RotSpeed = NumberRange.new(-6, 6)
	near.LightEmission = RAIN_LIGHT_EMISSION
	near.LightInfluence = RAIN_LIGHT_INFLUENCE
	near.Color = ColorSequence.new(Color3.fromRGB(182, 186, 192))
	near.Size = NumberSequence.new(MIST_NEAR_DEFAULT_SIZE)
	near.Transparency = NumberSequence.new(0.92)
	near.Parent = part
	return part, emitter, near
end

-- Shortest signed angular difference a - b in (-pi, pi]; used to weight the
-- storm wall composition around WALL_FOCUS_AZ.
local function angleDelta(a: number, b: number): number
	return (a - b + math.pi) % (math.pi * 2) - math.pi
end

-- Deterministic texture picker over a weighted candidate list. Empty ids are
-- skipped so a deck without one texture key simply draws from the others.
local function pickCardTexture(rng: Random, candidates: { string }): string
	local count = 0
	for _, id in candidates do
		if id ~= "" then
			count += 1
		end
	end
	if count == 0 then
		return ""
	end
	local pick = rng:NextInteger(1, count)
	local seen = 0
	for _, id in candidates do
		if id ~= "" then
			seen += 1
			if seen == pick then
				return id
			end
		end
	end
	return ""
end

-- Canvas resolution that best matches a card's width:height aspect.
local function cardCanvas(aspect: number): Vector2
	if aspect >= 3.2 then
		return CANVAS_WIDE_STRIP
	elseif aspect >= 1.8 then
		return CANVAS_WIDE
	elseif aspect >= 1.0 then
		return CANVAS_CEILING
	end
	return CANVAS_WIDE
end

type CardSpec = {
	kind: string,
	layer: string,
	texId: string,
	canvas: Vector2,
	partName: string,
	width: number,
	height: number,
	azimuth: number,
	radius: number,
	centerY: number,
	threshold: number,
	baseOpacity: number,
	tintMul: Color3,
	flashWeight: number,
	sheetWeight: number,
	driftRate: number?,
	spin: number?,
	bobAmp: number?,
	rollBase: number?,
	rollAmp: number?,
	tilt: number?,
	isCeiling: boolean?,
	isCurtain: boolean?,
	rainCoupled: boolean?,
	usePresetTint: boolean?,
	updateEvery: number?,
}

-- Builds the layered storm-sky card deck as ONE flat list of SkyCards for
-- StormSkyMotion.update(). With SkyboxOnly=true the cloud sections are skipped
-- and only the rain-curtain sections are created; in the partial-sky mode
-- (SkyboxOnly=false) clouds are built ONLY in the primary WALL_FOCUS_AZ sector
-- and one secondary SECONDARY_FOCUS_AZ bank, leaving most of the dome open
-- gradient sky (no overhead ceiling, no full ring).
local function buildCloudDeck(
	cloudFolder: Folder?,
	curtainFolder: Folder,
	rng: Random,
	quality: QualityConfig,
	tex: DeckTextures,
	skyboxOnly: boolean
): ({ SkyCard }, number, number)
	local cards: { SkyCard } = {}
	local cloudCount = 0
	local curtainCount = 0

	local function rr(a: number, b: number): number
		return rng:NextNumber(a, b)
	end

	local function layerOf(name: string): StormSkyConfig.LayerMotion
		return (StormSkyConfig.Layers :: any)[name] or StormSkyConfig.Layers.canopy
	end

	-- Per-card multiplier on the preset's cloud.cardTint: scales the painted
	-- art darker/cooler for depth (cardTint itself stays neutral so lightning
	-- flash lifts behave consistently across every layer).
	local function tintMulFor(scale: number, cool: number): Color3
		local s = math.clamp(scale + rr(-0.025, 0.025), 0.40, 1.0)
		local c = math.clamp(cool, 0, 1.4)
		return Color3.new(
			math.clamp(s * (1 - 0.06 * c), 0, 1),
			math.clamp(s * (1 - 0.015 * c), 0, 1),
			math.clamp(s * (1 + 0.05 * c), 0, 1)
		)
	end

	local function addCard(spec: CardSpec): ()
		if spec.texId == "" then
			return
		end
		local isCurtain = spec.isCurtain == true
		if skyboxOnly and not isCurtain then
			return -- skybox-only: never create painted cloud card Parts
		end
		local isCeiling = spec.isCeiling == true
		local parent: Instance
		if isCurtain then
			parent = curtainFolder
		else
			local folder = cloudFolder
			if folder == nil then
				return
			end
			parent = folder
		end
		local face = if isCeiling then Enum.NormalId.Bottom else Enum.NormalId.Front
		local part, gui, label = newCardPart(parent, spec.texId, spec.canvas, face)
		part.Name = spec.partName
		if isCeiling then
			part.Size = Vector3.new(spec.width, 0.2, spec.height)
			part.CFrame = CFrame.new(0, spec.centerY, 0)
		else
			part.Size = Vector3.new(spec.width, spec.height, 0.2)
			part.CFrame = CFrame.new(0, spec.centerY, -spec.radius)
		end
		if isCurtain then
			gui.Name = "CurtainGui"
			gui.LightInfluence = CURTAIN_LIGHT_INFLUENCE
			gui.Brightness = 1
		end
		local init: CardInit = {
			part = part,
			gui = gui,
			label = label,
			kind = spec.kind,
			layer = spec.layer,
			azimuth = spec.azimuth,
			radius = spec.radius,
			centerY = spec.centerY,
			threshold = spec.threshold,
			baseOpacity = spec.baseOpacity,
			tintMul = spec.tintMul,
			flashWeight = spec.flashWeight,
			sheetWeight = spec.sheetWeight,
			driftRate = spec.driftRate,
			spin = spec.spin,
			bobAmp = spec.bobAmp,
			rollBase = spec.rollBase,
			rollAmp = spec.rollAmp,
			tilt = spec.tilt,
			phase = rr(0, math.pi * 2),
			isCeiling = isCeiling,
			isCurtain = isCurtain,
			rainCoupled = spec.rainCoupled == true,
			usePresetTint = spec.usePresetTint ~= false,
			updateEvery = spec.updateEvery or 1,
			frameOffset = rng:NextInteger(0, 2),
		}
		table.insert(cards, StormSkyMotion.makeCard(init))
		if isCurtain then
			curtainCount += 1
		else
			cloudCount += 1
		end
	end

	-- 1) Overhead canopy: two huge dark underside sheets (800-910 studs up)
	--    that close the zenith and feel low/immense without becoming a near
	--    slab. New canopyCeiling texture when supplied, else the existing
	--    cloud_ceiling card (preserved fallback).
	local ceilingTex = if tex.canopyCeiling ~= "" then tex.canopyCeiling elseif tex.ceilingOld ~= "" then tex.ceilingOld else tex.bank
	if ceilingTex ~= "" and quality.ceilingCards > 0 then
		local baseAlt = rr(760, 830)
		local ceilings = {
			{ width = 1900, depth = 1900, alt = baseAlt, opacity = 0.80, threshold = 0.34, spin = 0.0007, scale = 0.66, cool = 0.85, rot = rr(-0.15, 0.15) },
		}
		local ceilingMotion = layerOf("ceiling")
		for i = 1, quality.ceilingCards do
			local spec = ceilings[i]
			if spec ~= nil then
				addCard({
					kind = "canopyCeiling",
					layer = "ceiling",
					texId = ceilingTex,
					canvas = CANVAS_CANOPY_CEILING,
					partName = "CanopyCeiling_" .. tostring(i),
					width = spec.width,
					height = spec.depth,
					azimuth = spec.rot + rr(-0.15, 0.15),
					radius = 0,
					centerY = spec.alt,
					threshold = spec.threshold,
					baseOpacity = spec.opacity,
					tintMul = tintMulFor(rr(0.86, 0.96), spec.cool),
					flashWeight = 0.95,
					sheetWeight = 0.55,
					spin = spec.spin,
					bobAmp = ceilingMotion.bobAmp * rr(0.8, 1.2),
					rollBase = 0,
					rollAmp = 0,
					tilt = 0,
					isCeiling = true,
					isCurtain = false,
					rainCoupled = false,
					usePresetTint = false, -- V2 art is already authored in dark storm values
					updateEvery = quality.farUpdateEvery,
				})
			end
		end
	end

	-- 2) Distant horizon bank: 1-2 wide strips in the primary storm sector and
	--    one secondary side/back sector only. The rest of the horizon stays
	--    open gradient sky (no full 360-degree ring).
	if quality.horizonCards > 0 then
		local n = quality.horizonCards
		local motion = layerOf("horizon")
		for i = 1, n do
			local az = if i % 2 == 1
				then WALL_FOCUS_AZ + rr(-0.38, 0.38)
				else SECONDARY_FOCUS_AZ + rr(-0.32, 0.32)
			local texture = pickCardTexture(rng, { tex.bank, tex.bank, tex.bank, tex.puff, tex.wisp })
			local width = rr(1000, 1400)
			local aspect = rr(3.0, 4.0)
			local height = width / aspect
			addCard({
				kind = "horizon",
				layer = "horizon",
				texId = texture,
				canvas = cardCanvas(aspect),
				partName = "HorizonBank",
				width = width,
				height = height,
				azimuth = az,
				radius = rr(CLOUD_HORIZON_RADIUS_MIN, CLOUD_HORIZON_RADIUS_MAX),
				centerY = rr(-8, 14) + height * 0.5,
				threshold = rr(0.06, 0.16),
				baseOpacity = rr(0.94, 1.0),
				tintMul = tintMulFor(rr(0.76, 0.86), 0.6),
				flashWeight = 0.80,
				sheetWeight = 0.55,
				driftRate = motion.drift * rr(0.85, 1.15),
				bobAmp = motion.bobAmp * rr(0.7, 1.3),
				rollBase = rr(-0.03, 0.03),
				rollAmp = rr(0.004, 0.010),
				tilt = rr(-0.02, 0.02),
				updateEvery = quality.farUpdateEvery,
			})
		end
	end

	-- 3) Storm wall: tall cumulonimbus towers rising off the horizon, clustered
	--    across the primary WALL_FOCUS_AZ sector (no full ring).
	local towerTex = if tex.tower ~= "" then tex.tower elseif tex.puff ~= "" then tex.puff else tex.bank
	if towerTex ~= "" and quality.wallTowers > 0 then
		local n = quality.wallTowers
		local motion = layerOf("wall")
		for i = 1, n do
			local t = if n > 1 then (i - (n + 1) * 0.5) / (n - 1) else 0
			local az = WALL_FOCUS_AZ + t * 0.95 + rr(-0.10, 0.10)
			local focus = math.exp(-((angleDelta(az, WALL_FOCUS_AZ) / 1.15) ^ 2))
			local weight = 0.55 + 0.45 * focus
			local width = rr(560, 760) * (0.85 + 0.30 * weight)
			local height = width * rr(1.35, 1.60) * (0.92 + 0.20 * weight)
			addCard({
				kind = "wallTower",
				layer = "wall",
				texId = towerTex,
				canvas = if tex.tower ~= "" then CANVAS_TOWER else cardCanvas(width / height),
				partName = "StormWallTower",
				width = width,
				height = height,
				azimuth = az,
				radius = rr(1340, 1500) - focus * 40,
				centerY = rr(-5, 12) + height * 0.5,
				threshold = rr(0.18, 0.30),
				baseOpacity = rr(0.78, 0.90),
				tintMul = if tex.tower ~= ""
					then tintMulFor(rr(0.86, 0.98), 0.95)
					else tintMulFor(rr(0.66, 0.78) + focus * 0.05, 0.95),
				usePresetTint = tex.tower == "",
				flashWeight = 1.20,
				sheetWeight = 1.05,
				driftRate = motion.drift * rr(0.85, 1.15),
				bobAmp = motion.bobAmp * rr(0.7, 1.3),
				rollBase = rr(-0.05, 0.05),
				rollAmp = motion.rollAmp * rr(0.6, 1.2),
				tilt = rr(-0.06, 0.06),
				updateEvery = quality.farUpdateEvery,
			})
		end
	end

	-- 4) Anvils / incus tops capping the wall arc around WALL_FOCUS_AZ.
	local anvilTex = if tex.anvil ~= "" then tex.anvil elseif tex.bank ~= "" then tex.bank else towerTex
	if anvilTex ~= "" and quality.wallAnvils > 0 then
		local n = quality.wallAnvils
		local motion = layerOf("anvil")
		for i = 1, n do
			local t = if n > 1 then (i - 0.5) / n - 0.5 else 0
			local az = WALL_FOCUS_AZ + t * 1.15 + rr(-0.12, 0.12)
			local focus = math.exp(-((angleDelta(az, WALL_FOCUS_AZ) / 1.1) ^ 2))
			local width = rr(950, 1300) * (0.94 + 0.12 * focus)
			local height = width * 0.375
			addCard({
				kind = "wallAnvil",
				layer = "anvil",
				texId = anvilTex,
				canvas = if tex.anvil ~= "" then CANVAS_ANVIL else cardCanvas(width / height),
				partName = "StormWallAnvil",
				width = width,
				height = height,
				azimuth = az + rr(-0.05, 0.05),
				radius = rr(1360, 1500),
				centerY = rr(600, 720) + focus * 60,
				threshold = rr(0.24, 0.36),
				baseOpacity = rr(0.82, 0.92),
				tintMul = if tex.anvil ~= "" then tintMulFor(rr(0.86, 0.98), 0.85) else tintMulFor(rr(0.78, 0.90), 0.85),
				usePresetTint = tex.anvil == "",
				flashWeight = 1.20,
				sheetWeight = 1.12,
				driftRate = motion.drift * rr(0.85, 1.15),
				bobAmp = motion.bobAmp * rr(0.7, 1.3),
				rollBase = rr(-0.04, 0.04),
				rollAmp = motion.rollAmp * rr(0.6, 1.2),
				tilt = rr(-0.04, 0.04),
				updateEvery = quality.farUpdateEvery,
			})
		end
	end

	-- 5) Dark rain cores hanging beneath the wall: wide curtain cards tinted
	--    deep slate-blue (unlit) so the wall has visible rain feet / dark
	--    bases. Clustered under the primary storm wall, lean onto the same
	--    rain fall vector as every streak.
	local wideCurtainTex = if tex.curtainWide ~= "" then tex.curtainWide else tex.curtainNear
	if wideCurtainTex ~= "" and quality.wallCores > 0 then
		local n = quality.wallCores
		local motion = layerOf("core")
		for i = 1, n do
			local t = if n > 1 then (i - (n + 1) * 0.5) / (n - 1) else 0
			local az = WALL_FOCUS_AZ + t * 0.72 + rr(-0.10, 0.10)
			local height = rr(360, 600)
			addCard({
				kind = "rainCore",
				layer = "core",
				texId = wideCurtainTex,
				canvas = CANVAS_CURTAIN_WIDE,
				partName = "StormWallRainCore",
				width = rr(170, 340),
				height = height,
				azimuth = az,
				radius = rr(CLOUD_CORE_RADIUS_MIN, CLOUD_CORE_RADIUS_MAX),
				centerY = rr(-4, 12) + height * 0.5,
				threshold = rr(0.20, 0.32),
				baseOpacity = rr(0.46, 0.64),
				tintMul = RAIN_CORE_COLOR:Lerp(Color3.fromRGB(96, 112, 132), rr(0, 0.5)),
				flashWeight = 0.45,
				sheetWeight = 0.35,
				driftRate = motion.drift * rr(0.85, 1.15),
				bobAmp = motion.bobAmp * rr(0.7, 1.3),
				isCurtain = true,
				rainCoupled = true,
				usePresetTint = false,
				updateEvery = quality.midUpdateEvery,
			})
		end
	end

	-- 6) Canopy flank masses: huge dark masses 720-980 studs out whose bases
	--    sit 380-470 up, flanking the wall left/right only (no full ring and
	--    no overhead ceiling; the zenith and centre stay open).
	if quality.canopyCards > 0 then
		local n = quality.canopyCards
		local motion = layerOf("canopy")
		for i = 1, n do
			local t = if n > 1 then (i - (n + 1) * 0.5) / (n - 1) else 0
			local az = WALL_FOCUS_AZ + t * 2.0 + rr(-0.16, 0.16)
			local texture = pickCardTexture(rng, { tex.canopyCeiling, tex.canopyAlt, tex.canopyCeiling, tex.bank })
			if texture ~= "" then
				local isV2Canopy = texture == tex.canopyCeiling or texture == tex.canopyAlt
				local width = rr(1150, 1500)
				local aspect = rr(1.6, 2.1)
				local height = width / aspect
				addCard({
					kind = "canopy",
					layer = "canopy",
					texId = texture,
					canvas = cardCanvas(width / height),
					partName = "CanopyMass",
					width = width,
					height = height,
					azimuth = az,
					radius = rr(760, 980),
					centerY = rr(380, 470) + height * 0.5,
					threshold = rr(0.30, 0.42),
					baseOpacity = rr(0.76, 0.90),
					tintMul = if isV2Canopy then tintMulFor(rr(0.82, 0.95), 1.05) else tintMulFor(rr(0.60, 0.72), 1.05),
					usePresetTint = not isV2Canopy,
					flashWeight = 1.00,
					sheetWeight = 0.82,
					driftRate = motion.drift * rr(0.85, 1.15),
					bobAmp = motion.bobAmp * rr(0.7, 1.3),
					rollBase = rr(-0.08, 0.08),
					rollAmp = motion.rollAmp * rr(0.7, 1.3),
					tilt = rr(-0.08, 0.08),
					updateEvery = quality.farUpdateEvery,
				})
			end
		end
	end

	-- 7) Broad low shelf / gust front: wedge(s) arcing across the primary
	--    view only, low over the horizon with ragged undersides.
	local shelfTex = tex.shelf
	if shelfTex == "" then
		shelfTex = tex.bank
	end
	if shelfTex ~= "" and quality.shelfCards > 0 then
		local n = quality.shelfCards
		local arc = 1.4
		local motion = layerOf("shelf")
		for i = 1, n do
			local width = math.min(rr(1300, 1600), StormSkyConfig.Limits.CardWidthMax)
			local height = width / 3.0 * rr(0.92, 1.08)
			addCard({
				kind = "shelf",
				layer = "shelf",
				texId = shelfTex,
				canvas = if tex.shelf ~= "" then CANVAS_SHELF else cardCanvas(width / height),
				partName = "ShelfFront",
				width = width,
				height = height,
				azimuth = SHELF_FOCUS_AZ - arc * 0.5 + (i - 0.5) / n * arc + rr(-0.10, 0.10),
				radius = rr(1000, 1100),
				centerY = rr(120, 190) + height * 0.5,
				threshold = rr(0.30, 0.42),
				baseOpacity = rr(0.78, 0.88),
				tintMul = if tex.shelf ~= "" then tintMulFor(rr(0.82, 0.95), 0.9) else tintMulFor(rr(0.60, 0.72), 0.9),
				usePresetTint = tex.shelf == "",
				flashWeight = 0.95,
				sheetWeight = 0.88,
				driftRate = motion.drift * rr(0.88, 1.12),
				bobAmp = motion.bobAmp * rr(0.7, 1.3),
				rollBase = rr(-0.025, 0.025),
				rollAmp = motion.rollAmp * rr(0.7, 1.3),
				tilt = rr(-0.03, 0.03),
				updateEvery = quality.midUpdateEvery,
			})
		end
	end

	-- 8) Restrained mammatus patch: 1-2 cards in one sector only.
	if tex.mammatus ~= "" and quality.mammatusCards > 0 then
		local n = quality.mammatusCards
		local motion = layerOf("mammatus")
		for i = 1, n do
			local offset = if n > 1 then i - (n + 1) * 0.5 else 0
			local width = rr(950, 1250)
			local height = width * 0.5 * rr(0.95, 1.05)
			addCard({
				kind = "mammatus",
				layer = "mammatus",
				texId = tex.mammatus,
				canvas = CANVAS_MAMMATUS,
				partName = "MammatusPatch",
				width = width,
				height = height,
				azimuth = MAMMATUS_AZ + offset * 0.62 + rr(-0.08, 0.08),
				radius = rr(CLOUD_MAMMATUS_RADIUS_MIN, CLOUD_MAMMATUS_RADIUS_MAX),
				centerY = rr(560, 690),
				threshold = rr(0.42, 0.52),
				baseOpacity = rr(0.78, 0.90),
				tintMul = tintMulFor(rr(0.74, 0.86), 0.85),
				flashWeight = 1.05,
				sheetWeight = 0.92,
				driftRate = motion.drift * rr(0.85, 1.15),
				bobAmp = motion.bobAmp * rr(0.7, 1.3),
				rollBase = rr(-0.04, 0.04),
				rollAmp = motion.rollAmp * rr(0.6, 1.2),
				tilt = rr(-0.05, 0.05),
				updateEvery = quality.farUpdateEvery,
			})
		end
	end

	-- 9) Ragged fractus scud: fastest low shreds racing under the storm mass
	--    (primary sector + secondary bank only, no ring).
	if quality.scudCards > 0 then
		local n = quality.scudCards
		local motion = layerOf("scud")
		for i = 1, n do
			local texture = pickCardTexture(rng, { tex.scudRagged, tex.scudRaggedB, tex.scudRagged })
			if texture ~= "" then
				local az = if i % 2 == 1
					then WALL_FOCUS_AZ + rr(-0.50, 0.50)
					else SECONDARY_FOCUS_AZ + rr(-0.38, 0.38)
				local width = rr(520, 780)
				local aspect = rr(3.4, 4.2)
				local height = width / aspect
				local isRagged = texture == tex.scudRagged or texture == tex.scudRaggedB
				addCard({
					kind = "scud",
					layer = "scud",
					texId = texture,
					canvas = if isRagged then CANVAS_RAGGED else cardCanvas(aspect),
					partName = "ScudRagged",
					width = width,
					height = height,
					azimuth = az,
					radius = rr(540, 720),
					centerY = rr(150, 250),
					threshold = rr(0.34, 0.46),
					baseOpacity = rr(0.68, 0.82),
					tintMul = if isRagged then tintMulFor(rr(0.82, 0.96), 0.8) else tintMulFor(rr(0.62, 0.74), 0.8),
					usePresetTint = not isRagged,
					flashWeight = 0.55,
					sheetWeight = 0.42,
					driftRate = motion.drift * rr(0.85, 1.2),
					bobAmp = motion.bobAmp * rr(0.7, 1.3),
					rollBase = rr(-0.06, 0.06),
					rollAmp = motion.rollAmp * rr(0.7, 1.3),
					tilt = rr(-0.07, 0.07),
					updateEvery = 1,
				})
			end
		end
	end

	-- 10) Near rain curtains: 300-460 studs out, translucent grey squall
	--     shafts rolled onto the shared rain slant.
	if tex.curtainNear ~= "" and quality.rainCurtains > 0 then
		local n = quality.rainCurtains
		local motion = layerOf("curtain")
		for i = 1, n do
			local height = rr(150, 260)
			local bottom = rr(0, 16)
			if bottom + height > 220 then
				bottom = math.max(0, 220 - height)
			end
			addCard({
				kind = "rainCurtain",
				layer = "curtain",
				texId = tex.curtainNear,
				canvas = CURTAIN_CANVAS,
				partName = "RainCurtain",
				width = rr(70, 140),
				height = height,
				azimuth = (i - 1) / n * math.pi * 2 + rr(-0.35, 0.35),
				radius = rr(CURTAIN_NEAR_RADIUS_MIN, CURTAIN_NEAR_RADIUS_MAX),
				centerY = bottom + height * 0.5,
				threshold = rr(0.28, 0.42),
				baseOpacity = rr(0.36, 0.52),
				tintMul = CURTAIN_COLOR,
				flashWeight = 0.50,
				sheetWeight = 0.40,
				driftRate = motion.drift * rr(0.85, 1.15),
				bobAmp = motion.bobAmp * rr(0.7, 1.3),
				isCurtain = true,
				rainCoupled = true,
				usePresetTint = false,
				updateEvery = quality.midUpdateEvery,
			})
		end
	end

	-- 11) Far rain-curtain regions: 620-900 studs out, several distinct
	--     squall shafts of varied width/opacity ringing the horizon (widest
	--     near LOW_GAP_AZ where the horizon is meant to disappear).
	if wideCurtainTex ~= "" and quality.farCurtains > 0 then
		local n = quality.farCurtains
		local motion = layerOf("farCurtain")
		for i = 1, n do
			local az = LOW_GAP_AZ + (i - 0.5) / n * math.pi * 2 + rr(-0.26, 0.26)
			local width = rr(90, 260)
			if i % 2 == 0 then
				width *= 0.6
			end
			local height = rr(220, 400) * (0.85 + 0.25 * (width / 260))
			addCard({
				kind = "farCurtain",
				layer = "farCurtain",
				texId = wideCurtainTex,
				canvas = CANVAS_CURTAIN_WIDE,
				partName = "FarRainCurtain",
				width = width,
				height = height,
				azimuth = az,
				radius = rr(CURTAIN_FAR_RADIUS_MIN, CURTAIN_FAR_RADIUS_MAX),
				centerY = rr(0, 10) + height * 0.5,
				threshold = rr(0.18, 0.30),
				baseOpacity = rr(0.40, 0.66),
				tintMul = CURTAIN_FAR_COLOR:Lerp(CURTAIN_COLOR, rr(0, 0.6)),
				flashWeight = 0.65,
				sheetWeight = 0.55,
				driftRate = motion.drift * rr(0.85, 1.15),
				bobAmp = motion.bobAmp * rr(0.7, 1.3),
				isCurtain = true,
				rainCoupled = true,
				usePresetTint = false,
				updateEvery = quality.midUpdateEvery,
			})
		end
	end

	return cards, cloudCount, curtainCount
end

-- ---------------------------------------------------------------------------
-- Sculpted 3D hero clouds (opaque lit MeshParts from StormSkyConfig.HeroClouds)
-- ---------------------------------------------------------------------------

local HERO_MESH_TRIS: { [string]: number } = {
	tower = 5400,
	anvil = 5500,
	base = 5500,
	billows = 5200,
	mammatus = 2900,
}

local function buildHeroClouds(parent: Instance, qualityName: string, quality: QualityConfig): ({ HeroCloudState }, number, number)
	local cfg = StormSkyConfig.HeroClouds
	if cfg == nil or cfg.Enabled == false then
		return {}, 0, 0
	end
	local tier = if qualityName == "high" then 3 elseif qualityName == "medium" then 2 else 1
	local templates = ReplicatedStorage:FindFirstChild("StormCloudTemplates")
	if templates == nil then
		warn("[StormWeather] ReplicatedStorage.StormCloudTemplates missing; hero cloud meshes skipped")
		return {}, 0, 0
	end
	local folder = Instance.new("Folder")
	folder.Name = "HeroCloudMeshes"
	folder.Parent = parent
	local out: { HeroCloudState } = {}
	local count = 0
	local tris = 0
	for i, def in ipairs(cfg.Groups) do
		if def.minTier <= tier then
			local meshDef = cfg.Meshes[def.mesh]
			local template = templates:FindFirstChild(def.mesh)
			if meshDef ~= nil and template ~= nil and template:IsA("MeshPart") then
				local ok, partOrErr = pcall(function()
					-- MeshId is read-only at runtime, so clone the pre-installed
					-- template (ReplicatedStorage.StormCloudTemplates) and adjust
					-- only runtime-safe transform/appearance properties.
					local part = template:Clone() :: MeshPart
					part.Name = def.Name
					part.Anchored = true
					part.CanCollide = false
					part.CanQuery = false
					part.CanTouch = false
					part.CastShadow = false
					part.Massless = true
					part.TextureID = cfg.TextureId
					part.Material = Enum.Material.Concrete
					part.Size = meshDef.BaseSize * def.scale
					part.Color = def.tint
					part.Transparency = 0
					part.Parent = folder
					return part
				end)
				if ok and partOrErr ~= nil then
					local part = partOrErr :: MeshPart
					local layerMotion: StormSkyConfig.LayerMotion = (StormSkyConfig.Layers :: any)[def.layer] or StormSkyConfig.Layers.canopy
					local updateEvery = quality.farUpdateEvery
					if def.layer == "scud" then
						updateEvery = 1
					elseif def.layer == "shelf" or def.layer == "mammatus" then
						updateEvery = quality.midUpdateEvery
					end
					table.insert(out, {
						part = part,
						def = def,
						layerMotion = layerMotion,
						phase = (i * 1.61803398875) % (math.pi * 2),
						baseTint = def.tint,
						lastTintR = -1,
						lastTintG = -1,
						lastTintB = -1,
						lastTransparency = -1,
						updateEvery = math.max(1, updateEvery),
						frameOffset = i % math.max(1, updateEvery),
					})
					count += 1
					tris += HERO_MESH_TRIS[def.mesh] or 0
				else
					warn("[StormWeather] hero cloud mesh failed for " .. tostring(def.Name) .. ": " .. tostring(partOrErr))
				end
			end
		end
	end
	return out, count, tris
end

-- Single centralized pass for all hero cloud CFrames + lightning tint. Card
-- motion remains in StormSkyMotion.update; both are called from updateSky().
local function updateHeroClouds(
	heroClouds: { HeroCloudState },
	cameraPosition: Vector3,
	time: number,
	driftClock: number,
	preset: Preset,
	frame: number,
	boltEnv: number,
	sheetEnv: number,
	sheetAzimuth: number,
	visualDirty: boolean
): number
	if #heroClouds == 0 then
		return 0
	end
	local clock = driftClock
	local gust = StormSkyMotion.gustWave(time)
	local coverage = preset.cloud.coverage
	local cardTint = preset.cloud.cardTint
	local visibility = math.clamp((coverage - 0.36) / 0.26, 0, 1)
	local flashColor = StormSkyConfig.HeroClouds.FlashColor
	local camX, camY, camZ = cameraPosition.X, cameraPosition.Y, cameraPosition.Z
	local published = 0
	for _, hero in ipairs(heroClouds) do
		local def = hero.def
		local motion = hero.layerMotion
		local firstFrame = hero.lastTintR < 0
		local updateCFrame = firstFrame or (frame % hero.updateEvery) == hero.frameOffset
		local updateVisual = visualDirty or firstFrame or math.abs((1 - visibility) - hero.lastTransparency) >= 0.012
		if updateCFrame or updateVisual then
			if updateCFrame then
				published += 1
			end
			local angle = def.azimuth - clock * motion.drift * (def.driftMul or 1)
			local breath = math.sin(time * motion.bobSpeed + hero.phase) * motion.bobAmp * (def.bobMul or 1)
			local radial = def.radius
				+ math.sin(time * motion.bobSpeed * 0.62 + hero.phase * 1.3) * motion.bobAmp * 1.2
				+ gust * motion.swayAmp
			if radial < 30 then
				radial = 30
			end
			local px = camX + math.cos(angle) * radial
			local pz = camZ + math.sin(angle) * radial
			local py = def.y + breath + gust * motion.swayY * 0.6
			if updateCFrame then
				local roll = (def.rollBase or 0)
					+ math.sin(time * motion.rollRate + hero.phase * 1.7 + 0.6) * motion.rollAmp * (def.rollAmpMul or 1)
				local tilt = def.tilt or 0
				local cf: CFrame
				if def.orient == "ceiling" then
					-- Horizontal cloud base overhead: broad ragged underside spans the sky.
					cf = CFrame.new(px, py, pz) * CFrame.Angles(0, angle + (def.spin or 0) * clock, 0)
					if roll ~= 0 then
						cf = cf * CFrame.Angles(roll * 0.7, 0, tilt)
					end
				else
					-- Vertical sculpted cloud facing the camera. Imported mesh front is
					-- local +Z, so rotate 180 deg after lookAt (which aligns -Z).
					local center = Vector3.new(camX, py, camZ)
					cf = CFrame.lookAt(Vector3.new(px, py, pz), center) * CFrame.Angles(0, math.pi, 0)
					if tilt ~= 0 or roll ~= 0 then
						cf = cf * CFrame.Angles(tilt, 0, roll)
					end
				end
				hero.part.CFrame = cf
			end

			if updateVisual then
				-- Character tint = preset cardTint * layer tint; lightning lifts the
				-- selected storm-facing volumes toward cold silver-white.
				local br = hero.baseTint.R * cardTint.R
				local bg = hero.baseTint.G * cardTint.G
				local bb = hero.baseTint.B * cardTint.B
				local facing = 0.5 + 0.5 * math.cos(angle - sheetAzimuth)
				local lift = boltEnv * def.flashWeight
				if sheetEnv > 0.0005 then
					lift += sheetEnv * facing * facing * def.sheetWeight * 0.62
				end
				local flashAmt = math.clamp(lift * 0.78, 0, 0.86)
				local tr = br + (flashColor.R - br) * flashAmt
				local tg = bg + (flashColor.G - bg) * flashAmt
				local tb = bb + (flashColor.B - bb) * flashAmt
				if tr > 1 then tr = 1 elseif tr < 0 then tr = 0 end
				if tg > 1 then tg = 1 elseif tg < 0 then tg = 0 end
				if tb > 1 then tb = 1 elseif tb < 0 then tb = 0 end
				if
					math.abs(tr - hero.lastTintR) >= 0.004
					or math.abs(tg - hero.lastTintG) >= 0.004
					or math.abs(tb - hero.lastTintB) >= 0.004
				then
					hero.lastTintR = tr
					hero.lastTintG = tg
					hero.lastTintB = tb
					hero.part.Color = Color3.new(tr, tg, tb)
				end

				local transparency = math.clamp(1 - visibility, 0, 1)
				if math.abs(transparency - hero.lastTransparency) >= 0.012 then
					hero.lastTransparency = transparency
					hero.part.Transparency = transparency
				end
			end
		end
	end
	return published
end

local function buildThunderPool(folder: Folder, hasAudio: boolean): ThunderPool?
	if not hasAudio then
		return nil
	end
	local audioFolder = Instance.new("Folder")
	audioFolder.Name = "ThunderAudio"
	audioFolder.Parent = folder
	local sounds: { Sound } = {}
	for i = 1, THUNDER_POOL_SIZE do
		local sound = Instance.new("Sound")
		sound.Name = "Thunder" .. tostring(i)
		sound.SoundId = ""
		sound.Volume = 1
		sound.Looped = false
		sound.PlayOnRemove = false
		sound.Parent = audioFolder
		table.insert(sounds, sound)
	end
	return { folder = audioFolder, sounds = sounds, nextIndex = 1 }
end

local function buildLightningPool(folder: Folder, textureCore: string, textureGlow: string): LightningPool
	local poolFolder = Instance.new("Folder")
	poolFolder.Name = "Lightning"
	poolFolder.Parent = folder

	local anchor = newHostPart(poolFolder, "BoltAnchor", Vector3.new(1, 1, 1))
	anchor.CFrame = CFrame.new()

	local points: { Attachment } = {}
	for i = 1, MAX_POINTS do
		local attachment = Instance.new("Attachment")
		attachment.Name = "P" .. tostring(i)
		attachment.Position = Vector3.zero
		attachment.Visible = false
		attachment.Parent = anchor
		points[i] = attachment
	end

	local hasCore = textureCore ~= ""
	local hasGlow = textureGlow ~= ""
	local coreTexture = if hasCore then textureCore elseif hasGlow then textureGlow else ""
	local midTexture = if hasGlow then textureGlow elseif hasCore then textureCore else ""
	local haloTexture = if hasGlow then textureGlow elseif hasCore then textureCore else ""

	local function makeBeam(
		name: string,
		color: Color3,
		width: number,
		transparency: number,
		textureId: string
	): Beam
		local beam = Instance.new("Beam")
		beam.Name = name
		beam.Enabled = false
		beam.Color = ColorSequence.new(color)
		beam.Transparency = NumberSequence.new(transparency)
		beam.Width0 = width
		beam.Width1 = width
		beam.CurveSize0 = 0
		beam.CurveSize1 = 0
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Segments = 1
		beam.TextureSpeed = 0
		beam.TextureLength = 1
		beam.TextureMode = Enum.TextureMode.Stretch
		beam.ZOffset = 0
		if textureId ~= "" then
			beam.Texture = textureId
		end
		beam.Parent = anchor
		return beam
	end

	local segments: { BeamSet } = {}
	for i = 1, MAX_SEGMENTS do
		segments[i] = {
			core = makeBeam("Core", CORE_COLOR, CORE_WIDTH, 0.02, coreTexture),
			mid = makeBeam("Mid", MID_COLOR, MID_WIDTH, 0.36, midTexture),
			halo = makeBeam("Halo", HALO_COLOR, HALO_WIDTH, 0.72, haloTexture),
			a0 = 1,
			a1 = 1,
		}
	end

	local lightPart = newHostPart(poolFolder, "StrikeLight", Vector3.new(1, 1, 1))
	lightPart.CFrame = CFrame.new(0, -500, 0)

	local light = Instance.new("PointLight")
	light.Name = "StrikePointLight"
	light.Color = CORE_COLOR
	light.Range = 240
	light.Brightness = 0
	light.Enabled = false
	light.Shadows = false
	light.Parent = lightPart

	return {
		folder = poolFolder,
		anchor = anchor,
		points = points,
		segments = segments,
		lightPart = lightPart,
		light = light,
		-- Halo/mid beams only glow softly when a gradient texture is provided;
		-- without one the wide halo is disabled instead of drawing a hard quad.
		hasHalo = haloTexture ~= "",
	}
end

local function prewarmEmitter(emitter: ParticleEmitter, seconds: number, fallbackCount: number): ()
	if not emitter.Enabled then
		return
	end
	local ok = pcall(function()
		emitter:FastForward(seconds)
	end)
	if not ok then
		local count = math.clamp(math.floor(fallbackCount), 0, 80)
		if count > 0 then
			pcall(function()
				emitter:Emit(count)
			end)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Module factory
-- ---------------------------------------------------------------------------

local function new(parent: Instance, options: StormOptions?): StormController
	local opts: StormOptions = if options ~= nil then options else {}

	local chosenPreset: Preset = Presets.Presets.storm
	local chosenName: PresetName = "storm"
	if opts.preset ~= nil then
		local resolvedPreset = resolvePreset(opts.preset)
		if resolvedPreset ~= nil then
			chosenPreset = resolvedPreset
			chosenName = resolvedPreset.name
		end
	end

	local seedValue: number = Presets.DefaultSeed
	if type(opts.seed) == "number" and opts.seed == opts.seed and opts.seed ~= math.huge and opts.seed ~= -math.huge then
		seedValue = math.floor(opts.seed)
	end

	local defaultBlend: number = 2.4
	if type(opts.transitionTime) == "number" and opts.transitionTime == opts.transitionTime and opts.transitionTime >= 0 then
		defaultBlend = opts.transitionTime
	end

	local autoUpdate: boolean = opts.autoUpdate ~= false
	local seaLevel: number = 0
	if type(opts.seaLevel) == "number" and opts.seaLevel == opts.seaLevel then
		seaLevel = opts.seaLevel
	end

	local quality: QualityConfig = resolveQuality(opts.quality)
	local cloudsEnabled: boolean = opts.cloudsEnabled ~= false

	local textureOptions: TextureOptions = if opts.textures ~= nil then opts.textures else {}
	local function textureId(value: string?): string
		if type(value) == "string" and value ~= "" then
			return value
		end
		return ""
	end
	local texRain = textureId(textureOptions.rain)
	local texRainFar = textureId(textureOptions.rainFar)
	local texSplash = textureId(textureOptions.splash)
	local texRainCurtain = textureId(textureOptions.rainCurtain)
	-- Atmospheric/card composition layers: nil => built-in approved default from
	-- StormSkyConfig.Assets; "" => explicitly disabled; non-empty => override.
	local function skyTexture(key: string, value: string?): string
		if value ~= nil then
			if value == "" then
				return ""
			end
			return value
		end
		local defaultId: string? = (StormSkyConfig.Assets :: any)[key]
		if type(defaultId) == "string" then
			return defaultId
		end
		return ""
	end
	local texBank = skyTexture("cloudBank", textureOptions.cloudBank)
	local texPuffRaw = skyTexture("cloudPuff", textureOptions.cloudPuff)
	local texWispRaw = skyTexture("cloudWisp", textureOptions.cloudWisp)
	local texCeilingRaw = skyTexture("cloudCeiling", textureOptions.cloudCeiling)
	local texPuff = if texPuffRaw ~= "" then texPuffRaw else texBank
	local texWisp = if texWispRaw ~= "" then texWispRaw elseif texPuff ~= "" then texPuff else texBank
	local texCeilingOld = if texCeilingRaw ~= "" then texCeilingRaw else texBank
	local deckTextures: DeckTextures = {
		bank = texBank,
		puff = texPuff,
		wisp = texWisp,
		ceilingOld = texCeilingOld,
		canopyCeiling = skyTexture("canopyCeiling", textureOptions.canopyCeiling),
		canopyAlt = skyTexture("canopyAlt", textureOptions.canopyAlt),
		tower = skyTexture("stormTower", textureOptions.stormTower),
		anvil = skyTexture("stormAnvil", textureOptions.stormAnvil),
		shelf = skyTexture("shelfCloud", textureOptions.shelfCloud),
		mammatus = skyTexture("mammatus", textureOptions.mammatus),
		scudRagged = skyTexture("scudRagged", textureOptions.scudRagged),
		scudRaggedB = skyTexture("scudRaggedB", textureOptions.scudRaggedB),
		curtainNear = texRainCurtain,
		curtainWide = skyTexture("rainCurtainWide", textureOptions.rainCurtainWide),
	}
	local skyBaseFaces = StormSkyConfig.SkyFaces.base
	local skyFlashFaces = StormSkyConfig.SkyFaces.flash
	local function facesComplete(f: StormSkyConfig.SkyFaceSet): boolean
		return f.Rt ~= "" and f.Lf ~= "" and f.Up ~= "" and f.Dn ~= "" and f.Bk ~= "" and f.Ft ~= ""
	end
	local hasSkyTextures = facesComplete(skyBaseFaces)
	local hasSkyFlash = facesComplete(skyFlashFaces)
	local texCore = textureId(textureOptions.lightningCore)
	local texGlow = textureId(textureOptions.lightningGlow)
	local texThunderClose = textureId(opts.thunderClose)
	local texThunderFar = textureId(opts.thunderFar)
	local hasThunderAudio = texThunderClose ~= "" or texThunderFar ~= ""

	local oceanCallback: ((OceanHint) -> ())? = opts.onOceanHint
	local oceanCallbackFailed = false

	-- lifecycle state
	local destroyed = false
	local built = false
	local running = false
	local envResolved = false
	local heartbeatConnection: RBXScriptConnection? = nil

	-- preset state
	local currentPreset: Preset = chosenPreset
	local targetPreset: Preset = chosenPreset
	local targetPresetName: PresetName = chosenName
	local transition: Transition? = nil
	-- WeatherDirector-owned inputs: blended wind direction (keeps rain/mist/curtain
	-- lean on the same vector as Workspace.GlobalWind) and rain intensity multiplier.
	local externalWindDirection: Vector3? = nil
	local rainIntensityMultiplier = 1

	-- animation clocks. Sky motion is derived from server time in autoUpdate
	-- mode; manualClock (dt summation) is used only when autoUpdate == false.
	local manualClock = 0
	local sessionEpoch = 0 -- Workspace:GetServerTimeNow() at session start
	local lastMotionTime = 0 -- previous refresh's local motion time
	local motionNow = 0
	local motionAvgDt = 1 / 60
	local motionFrameCounter = 0
	local perfSkyMs, perfRainMs, perfHintMs, perfTotalMs = 0, 0, 0, 0 -- current motion time for this refresh (local seconds since session start)
	local skyClock = 0 -- integral of gusting wind speed over server-time deltas (drift-seconds)
	local frameCounter = 0
	local hintTimer = 0
	local lastFlashLift = 0
	local lastBoltAttr = -1
	local lastSheetAttr = -1
	local envApplied = false
	local rainApplied = false
	local splashApplied = false
	local emitterWasOn: { [ParticleEmitter]: boolean } = {}

	-- Storm rain cycle (deterministic from seeded server-clock time, runs
	-- across preset changes): wet 60-120 s (1-2 min) -> fade-out 12-18 s ->
	-- dry 150-240 s (2.5-4 min) -> ramp-in 10-18 s -> repeat. During the dry
	-- phase the factor is 0, which zeros every rain/splash/mist emitter rate
	-- and hides rain curtains; sky/fog/lightning continue.
	local RAIN_CYCLE_SALT = 0x5261696E
	local RAIN_WET_MIN = 60
	local RAIN_WET_MAX = 120
	local RAIN_FADE_OUT_MIN = 12
	local RAIN_FADE_OUT_MAX = 18
	local RAIN_DRY_MIN = 150
	local RAIN_DRY_MAX = 240
	local RAIN_FADE_IN_MIN = 10
	local RAIN_FADE_IN_MAX = 18
	local rainCycleIndex = 0
	local rainCycleIndexStart = 0 -- session server seconds at start of current cycle
	local rainCyclePhase: RainPhaseName = "wet"
	local rainCycleTimer = 0 -- seconds elapsed inside the current phase
	local rainCyclePhaseDuration = 60
	local rainCycleRemainingSeconds = 60
	local rainCycleFactor = 1
	local rainCycleLastApplied = -1
	local rainCycleLastPublished = -1
	local rainCycleLastPublishedPhase = ""
	local rainCycleLastPublishedRemaining = -1
	local rainCycleLastPublishedIndex = -1
	-- Cached durations for the current cycle (recomputed only on cycle change;
	-- avoids per-frame Random allocation).
	local rainCycleCacheIndex = -1
	local rainCycleCacheWet = RAIN_WET_MIN
	local rainCycleCacheFadeOut = RAIN_FADE_OUT_MIN
	local rainCycleCacheDry = RAIN_DRY_MIN
	local rainCycleCacheFadeIn = RAIN_FADE_IN_MIN

	local function rainCycleDurations(index: number): (number, number, number, number)
		if index ~= rainCycleCacheIndex then
			rainCycleCacheIndex = index
			local rng = Random.new(seedFor(seedValue, RAIN_CYCLE_SALT + index * 4))
			rainCycleCacheWet = rng:NextNumber(RAIN_WET_MIN, RAIN_WET_MAX)
			rainCycleCacheFadeOut = rng:NextNumber(RAIN_FADE_OUT_MIN, RAIN_FADE_OUT_MAX)
			rainCycleCacheDry = rng:NextNumber(RAIN_DRY_MIN, RAIN_DRY_MAX)
			rainCycleCacheFadeIn = rng:NextNumber(RAIN_FADE_IN_MIN, RAIN_FADE_IN_MAX)
		end
		return rainCycleCacheWet, rainCycleCacheFadeOut, rainCycleCacheDry, rainCycleCacheFadeIn
	end

	-- Closed-form evaluation of the rain cycle at `elapsed` seconds of session
	-- clock time. Cycle N durations are seeded from (seed, N), so timing is
	-- deterministic and never drifts with frame rate or skipped refreshes.
	local function evaluateRainCycle(elapsed: number): ()
		local t = math.max(0, elapsed)
		if t < rainCycleIndexStart then
			rainCycleIndex = 0
			rainCycleIndexStart = 0
		end
		for _ = 1, 4096 do
			local wet, fadeOut, dry, fadeIn = rainCycleDurations(rainCycleIndex)
			local cycleLength = wet + fadeOut + dry + fadeIn
			if cycleLength <= 0 then
				cycleLength = 1
			end
			local localT = t - rainCycleIndexStart
			if localT < cycleLength then
				if localT < wet then
					rainCyclePhase = "wet"
					rainCycleTimer = localT
					rainCyclePhaseDuration = wet
					rainCycleFactor = 1
				elseif localT < wet + fadeOut then
					local u = math.clamp((localT - wet) / fadeOut, 0, 1)
					rainCyclePhase = "fading"
					rainCycleTimer = localT - wet
					rainCyclePhaseDuration = fadeOut
					rainCycleFactor = 1 - smoothstep01(u)
				elseif localT < wet + fadeOut + dry then
					rainCyclePhase = "dry"
					rainCycleTimer = localT - wet - fadeOut
					rainCyclePhaseDuration = dry
					rainCycleFactor = 0
				else
					local u = math.clamp((localT - wet - fadeOut - dry) / fadeIn, 0, 1)
					rainCyclePhase = "ramping"
					rainCycleTimer = localT - wet - fadeOut - dry
					rainCyclePhaseDuration = fadeIn
					rainCycleFactor = smoothstep01(u)
				end
				rainCycleRemainingSeconds = math.max(0, rainCyclePhaseDuration - rainCycleTimer)
				return
			end
			rainCycleIndex += 1
			rainCycleIndexStart += cycleLength
		end
		-- Extreme elapsed-time guard (thousands of cycles): saturate wet.
		rainCycleIndex = 0
		rainCycleIndexStart = t
		rainCyclePhase = "wet"
		rainCycleTimer = 0
		rainCyclePhaseDuration = RAIN_WET_MIN
		rainCycleRemainingSeconds = RAIN_WET_MIN
		rainCycleFactor = 1
	end

	-- owned scene objects (one flat sky-card list drives all cloud + curtain
	-- motion through StormSkyMotion.update)
	local rootFolder: Folder? = nil
	local skyCards: { SkyCard } = {}
	local cloudDeck: any = nil
	local heroClouds: { HeroCloudState } = {}
	local cloudCardCount = 0
	local heroCloudCount = 0
	local heroTriCount = 0
	local curtainCardCount = 0
	local thunderPool: ThunderPool? = nil
	local pendingThunder: { PendingThunder } = {}
	local rainNear: RainRig? = nil
	local rainMid: RainRig? = nil
	local rainFar: RainRig? = nil
	local lastSheetRotationDeg = math.huge -- forces the first frame to apply sheet Rotation
	local splashRigs: { Part } = {}
	local splashEmitters: { ParticleEmitter } = {}
	local mistRig: Part? = nil
	local mistEmitter: ParticleEmitter? = nil
	local mistNearEmitter: ParticleEmitter? = nil
	local lightningPool: LightningPool? = nil
	local ownedEffects: { Instance } = {}

	-- environment binding
	local atmoRef: Atmosphere? = nil
	local atmoOwned = false
	local bloomRef: BloomEffect? = nil
	local bloomOwned = false
	local ccRef: ColorCorrectionEffect? = nil
	local ccOwned = false
	local sunRaysRef: SunRaysEffect? = nil
	local dofRef: DepthOfFieldEffect? = nil
	local dofOwned = false
	local skyRef: Sky? = nil
	local skyOwned = false
	local skyLitActive: boolean? = nil

	-- deterministic schedule
	local nextEvent: LightningEvent? = nil
	local scheduleBlock = -1
	local scheduleEvents: { LightningEvent } = {}
	local scheduleIndex = 0
	local manualCounter = 0
	local activeBolt: ActiveBolt? = nil
	local activeSheet: ActiveSheet? = nil

	-- Unified lightning: when the authoritative server scheduler is present
	-- (ReplicatedStorage.StormLightningEvent), it becomes the single source of
	-- lightning timing; its payloads drive these cloud/lighting flash envelopes
	-- while StormLightningClient renders hero/distant bolts and thunder audio.
	-- The legacy local schedule below remains only as an offline fallback.
	local externalLightningConn: RBXScriptConnection? = nil
	local externalLightningMode = false
	local externalLightningQueue: { { payload: any, triggerAt: number, arrivedAt: number } } = {}
	local externalLightningSeen = 0
	local externalLightningFired = 0

	-- snapshots
	local snapshots: { PropertySnapshot } = {}
	local snapshotIndex: { [Instance]: { [string]: boolean } } = {}
	local attributeSnapshots: { [string]: AttributeSnapshot } = {}
	local attributeOrder: { string } = {}

	-- ----------------------------------------------------------------
	-- Property snapshot + apply helpers
	-- ----------------------------------------------------------------

	local function captureProp(instance: Instance, property: string): ()
		local seen = snapshotIndex[instance]
		if seen ~= nil and seen[property] == true then
			return
		end
		local ok, value = pcall(function()
			return (instance :: any)[property]
		end)
		if not ok then
			return
		end
		if seen == nil then
			seen = {}
			snapshotIndex[instance] = seen
		end
		seen[property] = true
		table.insert(snapshots, { instance = instance, property = property, value = value })
	end

	local function restoreSnapshots(): ()
		for i = #snapshots, 1, -1 do
			local entry = snapshots[i]
			safeSet(entry.instance, entry.property, entry.value)
		end
		table.clear(snapshots)
		table.clear(snapshotIndex)
	end

	local function setEnv(instance: Instance, property: string, value: any, owned: boolean): ()
		if owned then
			safeSet(instance, property, value)
		else
			captureProp(instance, property)
			safeSet(instance, property, value)
		end
	end

	-- ----------------------------------------------------------------
	-- Workspace attribute helpers (snapshotted + restored)
	-- ----------------------------------------------------------------

	local function rememberAttribute(name: string): ()
		if attributeSnapshots[name] ~= nil then
			return
		end
		local current = Workspace:GetAttribute(name)
		attributeSnapshots[name] = { existed = current ~= nil, value = current }
		table.insert(attributeOrder, name)
	end

	local function setWorkspaceAttribute(name: string, value: any): ()
		rememberAttribute(name)
		Workspace:SetAttribute(name, value)
	end

	local function restoreAttributes(): ()
		for _, name in attributeOrder do
			local snapshot = attributeSnapshots[name]
			if snapshot ~= nil then
				Workspace:SetAttribute(name, if snapshot.existed then snapshot.value else nil)
			end
		end
		table.clear(attributeSnapshots)
		table.clear(attributeOrder)
	end

	-- ----------------------------------------------------------------
	-- Environment discovery & session capture
	-- ----------------------------------------------------------------

	local function resolveEnvironment(): ()
		if envResolved then
			return
		end
		envResolved = true

		if opts.manageAtmosphere == true then
			local existingAtmo = Lighting:FindFirstChildOfClass("Atmosphere")
			if existingAtmo ~= nil then
				atmoRef = existingAtmo :: Atmosphere
				atmoOwned = false
			else
				local atmo = Instance.new("Atmosphere")
				atmo.Name = "StormWeather_Atmosphere"
				atmoRef = atmo
				atmoOwned = true
				CollectionService:AddTag(atmo, STORM_TAG)
				table.insert(ownedEffects, atmo)
			end
		else
			-- StormWeatherDirector owns the single Atmosphere (far-fog system).
			atmoRef = nil
			atmoOwned = false
		end

		local existingBloom = Lighting:FindFirstChildOfClass("BloomEffect")
		if existingBloom ~= nil then
			bloomRef = existingBloom :: BloomEffect
			bloomOwned = false
		else
			local bloom = Instance.new("BloomEffect")
			bloom.Name = "StormWeather_Bloom"
			bloom.Enabled = false
			bloomRef = bloom
			bloomOwned = true
			CollectionService:AddTag(bloom, STORM_TAG)
			table.insert(ownedEffects, bloom)
		end

		local existingCc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
		if existingCc ~= nil then
			ccRef = existingCc :: ColorCorrectionEffect
			ccOwned = false
		else
			local cc = Instance.new("ColorCorrectionEffect")
			cc.Name = "StormWeather_ColorCorrection"
			cc.Enabled = false
			ccRef = cc
			ccOwned = true
			CollectionService:AddTag(cc, STORM_TAG)
			table.insert(ownedEffects, cc)
		end

		local existingDof = Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
		if existingDof ~= nil then
			dofRef = existingDof :: DepthOfFieldEffect
			dofOwned = false
		else
			local dof = Instance.new("DepthOfFieldEffect")
			dof.Name = "StormWeather_DepthOfField"
			dof.Enabled = false
			dofRef = dof
			dofOwned = true
			CollectionService:AddTag(dof, STORM_TAG)
			table.insert(ownedEffects, dof)
		end

		-- SunRays is only touched when the place already provides one.
		local existingSunRays = Lighting:FindFirstChildOfClass("SunRaysEffect")
		if existingSunRays ~= nil then
			sunRaysRef = existingSunRays :: SunRaysEffect
		end

		local existingSky = Lighting:FindFirstChildOfClass("Sky")
		if existingSky ~= nil then
			skyRef = existingSky :: Sky
			skyOwned = false
		elseif hasSkyTextures then
			local sky = Instance.new("Sky")
			sky.Name = "StormWeather_Sky"
			skyRef = sky
			skyOwned = true
			CollectionService:AddTag(sky, STORM_TAG)
			table.insert(ownedEffects, sky)
		end
	end

	local function ensureBuilt(): ()
		if built then
			return
		end
		built = true

		-- Skybox-only guard: remove any legacy painted-cloud folders left under
		-- stale StormWeather roots (saved place / previous controller) so no
		-- cloud card Parts can remain in Workspace storm folders.
		for _, child in ipairs(Workspace:GetChildren()) do
			if child:IsA("Folder")
				and string.sub(child.Name, 1, 13) == "StormWeather_"
				and CollectionService:HasTag(child, STORM_TAG)
			then
				for _, folderName in ipairs({ "CloudCards", "CloudVolumes", "HeroCloudMeshes" }) do
					local stale = child:FindFirstChild(folderName)
					if stale ~= nil then
						stale:Destroy()
					end
				end
			end
		end

		instanceSerial += 1
		local stamp = math.floor(Workspace:GetServerTimeNow()) % 100000000
		local root = Instance.new("Folder")
		root.Name = string.format("StormWeather_%d_%d", instanceSerial, stamp)
		rootFolder = root
		CollectionService:AddTag(root, STORM_TAG)

		local weather = Instance.new("Folder")
		weather.Name = "Weather"
		weather.Parent = root

		local buildRng = Random.new(seedFor(seedValue, 9001))
		-- Dense full-ring card deck retired: gameplay uses the shared sparse
		-- StormCloudDeck (same 6 soft V2 cards as the title menu), hidden
		-- behind the WorldReveal gate until Workspace.WorldRevealed == true.
		-- No rain-curtain card regions are configured in the quality table.
		skyCards = {}
		cloudCardCount = 0
		curtainCardCount = 0
		if StormSkyConfig.SkyboxOnly == true then
			cloudDeck = nil
			cloudCardCount = 0
		else
			cloudDeck = StormCloudDeck.new(root, {
				visible = false,
				worldFixed = true,
				referenceForward = Vector3.new(0, 0, -1),
				-- Same distances/sizes as the title menu (340-740 studs) so the
				-- cards stay inside the fog range and read like the title sky;
				-- world-fixed so turning the camera does not drag clouds with it.
				radiusScale = 1.0,
				sizeScale = 1.0,
				yScale = 1.0,
			})
			cloudCardCount = cloudDeck:getCardCount()
		end
		if StormSkyConfig.HeroClouds.Enabled == true then
			heroClouds, heroCloudCount, heroTriCount = buildHeroClouds(root, quality.name, quality)
		end

		thunderPool = buildThunderPool(weather, hasThunderAudio)

		rainNear = buildStreakRig(weather, "RainNear", NEAR_RAIN_SIZE, NEAR_RAIN_FORWARD, NEAR_RAIN_HEIGHT, texRain)
		rainMid = buildStreakRig(weather, "RainMid", MID_RAIN_SIZE, MID_RAIN_FORWARD, MID_RAIN_HEIGHT, texRain)
		rainFar = buildSheetRig(weather, FAR_RAIN_SIZE, FAR_RAIN_FORWARD, FAR_RAIN_HEIGHT, texRainFar, texRain)
		splashRigs, splashEmitters = buildSplashPool(weather, texSplash)
		mistRig, mistEmitter, mistNearEmitter = buildMistRig(weather)
		-- External authoritative lightning owns visible beams when its remote
		-- exists; do not allocate the legacy local beam pool in that case.
		if ReplicatedStorage:FindFirstChild("StormLightningEvent") == nil then
			lightningPool = buildLightningPool(weather, texCore, texGlow)
		else
			lightningPool = nil
		end

		resolveEnvironment()
	end

	local function beginSessionEnvironment(): ()
		table.clear(snapshots)
		table.clear(snapshotIndex)

		local styleEnum: any = (Enum :: any).LightingStyle
		if styleEnum ~= nil and styleEnum.Realistic ~= nil and safeGet(Lighting, "LightingStyle") then
			captureProp(Lighting, "LightingStyle")
			safeSet(Lighting, "LightingStyle", styleEnum.Realistic)
		end
		if safeGet(Lighting, "PrioritizeLightingQuality") then
			captureProp(Lighting, "PrioritizeLightingQuality")
			safeSet(Lighting, "PrioritizeLightingQuality", true)
		end

		local atmo = atmoRef
		local bloom = bloomRef
		local cc = ccRef
		local dof = dofRef
		if atmoOwned and atmo ~= nil then
			atmo.Parent = Lighting
		end
		if bloomOwned and bloom ~= nil then
			bloom.Parent = Lighting
		end
		if ccOwned and cc ~= nil then
			cc.Parent = Lighting
		end
		if dofOwned and dof ~= nil then
			dof.Parent = Lighting
		end
		if skyOwned and skyRef ~= nil then
			(skyRef :: Sky).Parent = Lighting
		end

		if skyRef == nil then
			local existingSky = Lighting:FindFirstChildOfClass("Sky")
			if existingSky ~= nil then
				skyRef = existingSky :: Sky
			end
		end
	end

	local function endSessionEnvironment(): ()
		restoreSnapshots()
		local atmo = atmoRef
		local bloom = bloomRef
		local cc = ccRef
		local dof = dofRef
		if atmoOwned and atmo ~= nil then
			atmo.Parent = nil
		end
		if bloomOwned and bloom ~= nil then
			bloom.Parent = nil
		end
		if ccOwned and cc ~= nil then
			cc.Parent = nil
		end
		if dofOwned and dof ~= nil then
			dof.Parent = nil
		end
		if skyOwned and skyRef ~= nil then
			(skyRef :: Sky).Parent = nil
		end
	end

	-- ----------------------------------------------------------------
	-- Environment application (base preset + lightning flash lift)
	-- ----------------------------------------------------------------

	-- WorldRevealClient replaces the local Sky at handoff; if that happens after
	-- StormWeather captured its reference, re-adopt the live Lighting Sky so
	-- preset sky props and lightning base/flash swaps target the visible sky.
	local function ensureActiveSky(): Sky?
		if Workspace:GetAttribute("LocalSkyOwner") == "WorldReveal"
			and Workspace:GetAttribute("WorldRevealed") ~= true
		then
			return nil
		end
		local current = skyRef
		if current ~= nil and current.Parent == Lighting then
			return current
		end
		local existing = Lighting:FindFirstChildOfClass("Sky")
		if existing ~= nil then
			skyRef = existing
			skyOwned = false
			skyLitActive = nil
			return existing
		end
		if not hasSkyTextures then
			return nil
		end
		local created = Instance.new("Sky")
		created.Name = "StormWeather_Sky"
		created.Parent = Lighting
		skyRef = created
		skyOwned = true
		skyLitActive = nil
		return created
	end

	local function applySkyFaces(lift: number): ()
		-- World reveal gate: WorldRevealClient owns the local Sky (CaveSky) from
		-- gameplay handoff until this player's reveal opens. Do not overwrite the
		-- cave skybox faces during that window.
		if Workspace:GetAttribute("LocalSkyOwner") == "WorldReveal"
			and Workspace:GetAttribute("WorldRevealed") ~= true
		then
			return
		end
		local sky = ensureActiveSky()
		if sky == nil or not hasSkyTextures then
			return
		end
		local wantLit = lift > 0.035 and hasSkyFlash
		if skyLitActive == wantLit then
			return
		end
		skyLitActive = wantLit
		local faces = if wantLit then skyFlashFaces else skyBaseFaces
		setEnv(sky, "SkyboxRt", faces.Rt, skyOwned)
		setEnv(sky, "SkyboxLf", faces.Lf, skyOwned)
		setEnv(sky, "SkyboxUp", faces.Up, skyOwned)
		setEnv(sky, "SkyboxDn", faces.Dn, skyOwned)
		setEnv(sky, "SkyboxBk", faces.Bk, skyOwned)
		setEnv(sky, "SkyboxFt", faces.Ft, skyOwned)
	end

	local function applyEnvironment(state: Preset, flashLift: number, flashOnly: boolean?): ()
		local light = state.lighting
		local lift = math.max(flashLift, 0)

		if flashOnly == true then
			-- Lightning envelope only: update the properties that actually vary
			-- during a flash; constant baseline properties were applied already.
			applySkyFaces(lift)
			setEnv(Lighting, "Brightness", light.brightness + lift * 2.6, false)
			setEnv(Lighting, "Ambient", light.ambient:Lerp(FLASH_AMBIENT, math.clamp(lift * 0.78, 0, 0.92)), false)
			setEnv(Lighting, "OutdoorAmbient", light.outdoorAmbient:Lerp(FLASH_OUTDOOR, math.clamp(lift * 0.88, 0, 0.96)), false)
			setEnv(Lighting, "ColorShift_Top", light.colorShiftTop:Lerp(FLASH_TOP, math.clamp(lift * 0.70, 0, 0.90)), false)
			-- Fog/Atmosphere is owned by StormWeatherDirector and is never touched
			-- during lightning flashes (lightning uses its own short flash envelope).
			local bloomFast = bloomRef
			if bloomFast ~= nil then
				local preset = state.bloom
				setEnv(bloomFast, "Intensity", preset.intensity + lift * 1.6, bloomOwned)
				setEnv(bloomFast, "Threshold", math.max(0.55, preset.threshold - lift * 0.75), bloomOwned)
			end
			local ccFast = ccRef
			if ccFast ~= nil then
				local preset = state.colorCorrection
				setEnv(ccFast, "Brightness", preset.brightness + lift * 0.17, ccOwned)
				setEnv(ccFast, "TintColor", preset.tint:Lerp(FLASH_TOP, math.clamp(lift * 0.35, 0, 0.60)), ccOwned)
			end
			return
		end

		setEnv(Lighting, "ClockTime", light.clockTime, false)
		setEnv(Lighting, "Brightness", light.brightness + lift * 2.6, false)
		if light.exposureCompensation ~= nil then
			setEnv(Lighting, "ExposureCompensation", light.exposureCompensation, false)
		end
		setEnv(Lighting, "Ambient", light.ambient:Lerp(FLASH_AMBIENT, math.clamp(lift * 0.78, 0, 0.92)), false)
		setEnv(Lighting, "OutdoorAmbient", light.outdoorAmbient:Lerp(FLASH_OUTDOOR, math.clamp(lift * 0.88, 0, 0.96)), false)
		setEnv(Lighting, "ColorShift_Top", light.colorShiftTop:Lerp(FLASH_TOP, math.clamp(lift * 0.70, 0, 0.90)), false)
		setEnv(Lighting, "ColorShift_Bottom", light.colorShiftBottom, false)
		setEnv(Lighting, "GlobalShadows", light.globalShadows, false)
		setEnv(Lighting, "EnvironmentDiffuseScale", light.environmentDiffuseScale, false)
		setEnv(Lighting, "EnvironmentSpecularScale", light.environmentSpecularScale, false)
		setEnv(Lighting, "ShadowSoftness", light.shadowSoftness, false)

		-- Legacy Lighting.FogStart/FogEnd/FogColor are intentionally never written:
		-- the single Atmosphere under Lighting is the far-fog system.
		local atmo = atmoRef
		if atmo ~= nil then
			-- Legacy fallback (manageAtmosphere=true): smooth preset values only; no flash.
			local preset = state.atmosphere
			setEnv(atmo, "Density", preset.density, atmoOwned)
			setEnv(atmo, "Offset", preset.offset, atmoOwned)
			setEnv(atmo, "Color", preset.color, atmoOwned)
			setEnv(atmo, "Decay", preset.decay, atmoOwned)
			setEnv(atmo, "Glare", preset.glare, atmoOwned)
			setEnv(atmo, "Haze", preset.haze, atmoOwned)
			setEnv(atmo, "StartDistance", preset.startDistance, atmoOwned)
		end

		local bloom = bloomRef
		if bloom ~= nil then
			local preset = state.bloom
			setEnv(bloom, "Enabled", true, bloomOwned)
			setEnv(bloom, "Intensity", preset.intensity + lift * 1.6, bloomOwned)
			setEnv(bloom, "Size", preset.size, bloomOwned)
			-- Idle bloom stays above the water highlights (threshold ~1.55 in storm);
			-- during a strike the threshold drops so bolts and flash-lifted clouds glow.
			setEnv(bloom, "Threshold", math.max(0.55, preset.threshold - lift * 0.75), bloomOwned)
		end

		local cc = ccRef
		if cc ~= nil then
			local preset = state.colorCorrection
			setEnv(cc, "Enabled", true, ccOwned)
			setEnv(cc, "Brightness", preset.brightness + lift * 0.17, ccOwned)
			setEnv(cc, "Contrast", preset.contrast, ccOwned)
			setEnv(cc, "Saturation", preset.saturation, ccOwned)
			setEnv(cc, "TintColor", preset.tint:Lerp(FLASH_TOP, math.clamp(lift * 0.35, 0, 0.60)), ccOwned)
		end

		local rays = sunRaysRef
		if rays ~= nil then
			local preset = state.sunRays
			setEnv(rays, "Enabled", preset.enabled, false)
			setEnv(rays, "Intensity", preset.intensity + lift * 0.04, false)
			setEnv(rays, "Spread", preset.spread, false)
		end

		local dof = dofRef
		if dof ~= nil then
			-- Revision 3 Sec 36: depth of field is off in every gameplay preset.
			local preset = state.depthOfField
			setEnv(dof, "Enabled", false, dofOwned)
			setEnv(dof, "FarIntensity", 0, dofOwned)
			setEnv(dof, "FocusDistance", preset.focusDistance, dofOwned)
			setEnv(dof, "InFocusRadius", preset.inFocusRadius, dofOwned)
			setEnv(dof, "NearIntensity", 0, dofOwned)
		end

		local sky = ensureActiveSky()
		if sky ~= nil then
			local preset = state.sky
			setEnv(sky, "StarCount", preset.starCount, skyOwned)
			setEnv(sky, "CelestialBodiesShown", preset.celestialBodiesShown, skyOwned)
			setEnv(sky, "SunAngularSize", preset.sunAngularSize, skyOwned)
			setEnv(sky, "MoonAngularSize", preset.moonAngularSize, skyOwned)
			applySkyFaces(lift)
		end
	end

	-- ----------------------------------------------------------------
	-- Sky motion: ONE centralized pass (StormSkyMotion.update) moves every
	-- cloud card + rain curtain, derives drift from server time and the
	-- analytic wind clock, and applies lightning flash lift through the
	-- existing StormLightningFlash / StormSheetFlash envelope values.
	-- ----------------------------------------------------------------

	local function updateSky(
		camCFrame: CFrame,
		motionTime: number,
		visualDirty: boolean,
		boltEnv: number,
		sheetEnv: number,
		sheetAzimuth: number,
		rainCycle: number
	): ()
		debug.profilebegin("StormWeather.Sky")
		local camPos = camCFrame.Position
		if #skyCards > 0 then
			StormSkyMotion.update(
				skyCards,
				camPos,
				motionTime,
				skyClock,
				currentPreset :: any,
				motionFrameCounter,
				boltEnv,
				sheetEnv,
				sheetAzimuth,
				visualDirty,
				rainCycle
			)
		end
		if #heroClouds > 0 then
			updateHeroClouds(
				heroClouds,
				camPos,
				motionTime,
				skyClock,
				currentPreset,
				motionFrameCounter,
				boltEnv,
				sheetEnv,
				sheetAzimuth,
				visualDirty
			)
		end
		debug.profileend()
	end

	-- ----------------------------------------------------------------
	-- Rain, splash and mist updates
	-- ----------------------------------------------------------------

	local function enableEmitter(emitter: ParticleEmitter, enabled: boolean, prewarmSeconds: number, fallbackCount: number): ()
		local was = emitterWasOn[emitter] == true
		if enabled then
			emitter.Enabled = true
			if not was then
				emitterWasOn[emitter] = true
				prewarmEmitter(emitter, prewarmSeconds, fallbackCount)
			end
		else
			emitter.Enabled = false
			if was then
				emitterWasOn[emitter] = false
				emitter:Clear()
			end
		end
	end

	local function scaledRate(rate: number): number
		return math.clamp(rate * quality.rateScale, 0, quality.maxEmitterRate)
	end

	local function configureStreakRig(
		rig: RainRig,
		enabledRate: number,
		speed: number,
		lifetimeMin: number,
		lifetimeMax: number,
		size: number,
		squash: number,
		transparency: number,
		color: Color3
	): ()
		local emitter = rig.emitter
		local enabled = enabledRate > 0.5
		emitter.Rate = enabledRate
		emitter.Lifetime = NumberRange.new(math.min(lifetimeMin, lifetimeMax), math.max(lifetimeMin, lifetimeMax))
		emitter.Speed = NumberRange.new(math.max(1, speed * 0.92), math.max(1.1, speed * 1.08))
		emitter.SpreadAngle = Vector2.new(currentPreset.rain.spreadDegrees, currentPreset.rain.spreadDegrees)
		emitter.Squash = NumberSequence.new(squash)
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, size * 1.06),
			NumberSequenceKeypoint.new(0.35, size),
			NumberSequenceKeypoint.new(1, size * 0.82),
		})
		emitter.Transparency = visibilitySequence(transparency)
		emitter.Color = ColorSequence.new(color)
		enableEmitter(emitter, enabled, 0.5, math.floor(enabledRate * math.max(lifetimeMin, lifetimeMax)))
	end

	local function configureSheetRig(rig: RainRig, enabledRate: number, speed: number, transparency: number, color: Color3): ()
		local emitter = rig.emitter
		local rain = currentPreset.rain
		local enabled = enabledRate > 0.5
		local lifeMin = math.min(rain.farLifetimeMin, rain.farLifetimeMax)
		local lifeMax = math.max(rain.farLifetimeMin, rain.farLifetimeMax)
		emitter.Rate = enabledRate
		emitter.Lifetime = NumberRange.new(lifeMin, lifeMax)
		emitter.Speed = NumberRange.new(math.max(1, speed * 0.94), math.max(1.1, speed * 1.06))
		emitter.SpreadAngle = Vector2.new(rain.spreadDegrees, rain.spreadDegrees)
		emitter.Transparency = visibilitySequence(transparency)
		emitter.Color = ColorSequence.new(color)
		if rig.isSheet then
			emitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, rain.farSize * 0.94),
				NumberSequenceKeypoint.new(0.5, rain.farSize),
				NumberSequenceKeypoint.new(1, rain.farSize * 1.05),
			})
		else
			emitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, rain.midSize * 1.06),
				NumberSequenceKeypoint.new(1, rain.midSize * 0.84),
			})
		end
		enableEmitter(emitter, enabled, 0.6, math.floor(enabledRate * lifeMax))
	end

	local function applyRainState(): ()
		local rain = currentPreset.rain
		local nearRig = rainNear
		local midRig = rainMid
		local farRig = rainFar

		if nearRig ~= nil then
			configureStreakRig(
				nearRig,
				scaledRate(rain.rate) * rainCycleFactor * rainIntensityMultiplier,
				rain.speed,
				rain.lifetimeMin,
				rain.lifetimeMax,
				rain.size,
				rain.squash,
				rain.transparency,
				rain.color
			)
		end
		if midRig ~= nil then
			configureStreakRig(
				midRig,
				scaledRate(rain.midRate) * rainCycleFactor * rainIntensityMultiplier,
				rain.midSpeed,
				rain.midLifetimeMin,
				rain.midLifetimeMax,
				rain.midSize,
				rain.midSquash,
				rain.midTransparency,
				rain.midColor
			)
		end
		if farRig ~= nil then
			local farRate = if quality.enableFarSheet then scaledRate(rain.farRate) * rainCycleFactor * rainIntensityMultiplier else 0
			configureSheetRig(farRig, farRate, rain.farSpeed, rain.farTransparency, rain.farColor)
		end
	end

	local function applySplashState(): ()
		local count = #splashEmitters
		if count == 0 then
			return
		end
		local rain = currentPreset.rain
		local totalRate = scaledRate(rain.splashRate) * rainCycleFactor * rainIntensityMultiplier
		local enabled = totalRate > 0.5
		local perEmitter = totalRate / count
		local base = math.clamp(rain.splashTransparency, 0, 1)
		local lifeMin = math.min(rain.splashLifetimeMin, rain.splashLifetimeMax)
		local lifeMax = math.max(rain.splashLifetimeMin, rain.splashLifetimeMax)

		for _, emitter in splashEmitters do
			emitter.Rate = perEmitter
			emitter.Lifetime = NumberRange.new(lifeMin, lifeMax)
			emitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, rain.splashSize * 0.34),
				NumberSequenceKeypoint.new(0.32, rain.splashSize * 0.72),
				NumberSequenceKeypoint.new(0.78, rain.splashSize * 1.04),
				NumberSequenceKeypoint.new(1, rain.splashSize * 1.10),
			})
			emitter.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, math.clamp(base + 0.12, 0, 1)),
				NumberSequenceKeypoint.new(0.18, base),
				NumberSequenceKeypoint.new(0.62, math.clamp(base + 0.32, 0, 1)),
				NumberSequenceKeypoint.new(1, 1),
			})
			emitter.Color = ColorSequence.new(rain.splashColor)
			enableEmitter(emitter, enabled, 0.35, 3)
		end
	end

	local function applyMistState(): ()
		local rain = currentPreset.rain
		local emitter = mistEmitter
		if emitter ~= nil then
			local rate = if quality.enableMist then scaledRate(rain.mistRate) * rainCycleFactor * rainIntensityMultiplier else 0
			local enabled = rate > 0.25
			local base = math.clamp(rain.mistTransparency, 0, 1)
			emitter.Rate = rate
			emitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, rain.mistSize * 0.55),
				NumberSequenceKeypoint.new(0.35, rain.mistSize),
				NumberSequenceKeypoint.new(1, rain.mistSize * 1.35),
			})
			emitter.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.18, base),
				NumberSequenceKeypoint.new(0.76, math.clamp(base + 0.02, 0, 1)),
				NumberSequenceKeypoint.new(1, 1),
			})
			emitter.Color = ColorSequence.new(rain.mistColor)
			enableEmitter(emitter, enabled, 1.2, 4)
		end

		-- Near-camera gust-driven mist/spindrift (enhanced rain/mist layer):
		-- smaller, faster, more opaque wisps racing along the wind vector.
		local near = mistNearEmitter
		if near ~= nil then
			local nearRate = if quality.enableMist then scaledRate(rain.mistRate * MIST_NEAR_RATE_SCALE) * rainCycleFactor * rainIntensityMultiplier else 0
			local nearEnabled = nearRate > 0.25
			local nearBase = math.clamp(rain.mistTransparency + 0.02, 0, 0.96)
			local nearSize = math.max(MIST_NEAR_DEFAULT_SIZE, rain.mistSize * 0.62)
			near.Rate = nearRate
			near.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, nearSize * 0.45),
				NumberSequenceKeypoint.new(0.30, nearSize),
				NumberSequenceKeypoint.new(1, nearSize * 1.55),
			})
			near.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.22, nearBase),
				NumberSequenceKeypoint.new(0.70, math.clamp(nearBase + 0.04, 0, 1)),
				NumberSequenceKeypoint.new(1, 1),
			})
			near.Color = ColorSequence.new(rain.mistColor:Lerp(Color3.fromRGB(198, 204, 210), 0.35))
			enableEmitter(near, nearEnabled, 0.8, 6)
		end
	end

	local function updateRainAndSplash(camCFrame: CFrame, applyProps: boolean): ()
		local camPos = camCFrame.Position
		local forward = cameraForward(camCFrame)
		local right = cameraRight(camCFrame)
		local fall = rainFallDirection(currentPreset, externalWindDirection)

		local nearRig = rainNear
		if nearRig ~= nil then
			local center = camPos + forward * nearRig.forwardOffset + Vector3.new(0, nearRig.yOffset, 0)
			nearRig.part.CFrame = CFrame.lookAt(center, center + fall)
		end
		local midRig = rainMid
		if midRig ~= nil then
			local center = camPos + forward * midRig.forwardOffset + Vector3.new(0, midRig.yOffset, 0)
			midRig.part.CFrame = CFrame.lookAt(center, center + fall)
		end
		local farRig = rainFar
		if farRig ~= nil then
			local center = camPos + forward * farRig.forwardOffset + Vector3.new(0, farRig.yOffset, 0)
			farRig.part.CFrame = CFrame.lookAt(center, center + fall)
		end

		-- Far sheet sprite: rotate the camera-facing quad so the streak lines
		-- baked into rain_sheet.png (16.5 deg clockwise) land on the exact
		-- screen-projected slant of the fall vector; same angle as curtains.
		local farSheet = rainFar
		if farSheet ~= nil and farSheet.isSheet then
			local camRight = camCFrame.RightVector
			local camUp = camCFrame.UpVector
			local slantDeg = math.deg(math.atan2(-fall:Dot(camRight), -fall:Dot(camUp))) - SHEET_TEXTURE_TILT_DEG
			if slantDeg > 180 then
				slantDeg -= 360
			elseif slantDeg < -180 then
				slantDeg += 360
			end
			if math.abs(slantDeg - lastSheetRotationDeg) > 0.25 then
				lastSheetRotationDeg = slantDeg
				farSheet.emitter.Rotation = NumberRange.new(slantDeg, slantDeg)
			end
		end

		for i, pad in splashRigs do
			local offset = SPLASH_PAD_OFFSETS[i]
			local px = camPos.X + forward.X * offset.Z + right.X * offset.X
			local pz = camPos.Z + forward.Z * offset.Z + right.Z * offset.X
			pad.CFrame = CFrame.new(px, seaLevel + 0.24, pz)
		end

		local mist = mistRig
		if mist ~= nil then
			local windDir = if externalWindDirection ~= nil then externalWindDirection else currentPreset.wind.direction
			local windFlat = Vector3.new(windDir.X, 0, windDir.Z)
			if windFlat.Magnitude < 0.001 then
				windFlat = Vector3.new(22, 0, -10).Unit
			else
				windFlat = windFlat.Unit
			end
			-- Small gust-driven lateral drift of the mist rig itself so the
			-- cloud of near/far mist banks with the wind instead of hovering.
			local gust = StormSkyMotion.gustWave(motionNow)
			local drift = windFlat * (gust * 10.0)
			local center = Vector3.new(camPos.X + drift.X, seaLevel + 3.0, camPos.Z + drift.Z)
			mist.CFrame = CFrame.lookAt(center, center + windFlat)
		end

		if applyProps then
			rainApplied = true
			splashApplied = true
			rainCycleLastApplied = rainCycleFactor
			applyRainState()
			applySplashState()
			applyMistState()
		end
	end

	-- ----------------------------------------------------------------
	-- Lightning: beam pool control, bolts, sheet flashes
	-- ----------------------------------------------------------------

	local function hideBolt(): ()
		local pool = lightningPool
		if pool ~= nil then
			for _, segment in pool.segments do
				segment.core.Enabled = false
				segment.mid.Enabled = false
				segment.halo.Enabled = false
				segment.core.Attachment0 = nil
				segment.core.Attachment1 = nil
				segment.mid.Attachment0 = nil
				segment.mid.Attachment1 = nil
				segment.halo.Attachment0 = nil
				segment.halo.Attachment1 = nil
			end
			pool.light.Enabled = false
			pool.light.Brightness = 0
		end
		activeBolt = nil
	end

	local function applyBoltPulse(bolt: ActiveBolt, envelope: number, pool: LightningPool?): ()
		local env = math.clamp(envelope, 0, 1)
		for _, segment in bolt.beamSegments do
			segment.core.Transparency = beamTransparency(0.02 + (1 - env) * 0.55)
			segment.mid.Transparency = beamTransparency(0.30 + (1 - env) * 0.44)
			segment.halo.Transparency = beamTransparency(0.62 + (1 - env) * 0.26)
		end
		if pool ~= nil then
			pool.light.Brightness = 16 * env * bolt.energy
		end
	end

	-- ----------------------------------------------------------------
	-- Optional local thunder audio (empty SoundIds => completely skipped)
	-- ----------------------------------------------------------------

	local function scheduleThunder(position: Vector3, energy: number): ()
		if thunderPool == nil or (texThunderClose == "" and texThunderFar == "") then
			return
		end
		local cam = getCamera()
		local listenerPos = if cam ~= nil then cam.CFrame.Position else Vector3.new(0, 20, 28)
		local distance = (position - listenerPos).Magnitude
		local useClose = texThunderClose ~= "" and (distance <= THUNDER_NEAR_MAX_DISTANCE or texThunderFar == "")
		local soundId = if useClose then texThunderClose else texThunderFar
		if soundId == "" then
			soundId = if texThunderClose ~= "" then texThunderClose else texThunderFar
		end
		if soundId == "" then
			return
		end
		-- Distance rolloff: full near strikes, quieter distant rolls; never silent.
		local distanceRolloff = math.clamp(1.05 - (distance / 950) * 0.78, 0.22, 1.0)
		local energyRolloff = 0.85 + 0.15 * math.clamp(energy, 0, 1)
		if #pendingThunder >= THUNDER_MAX_PENDING then
			table.remove(pendingThunder, 1)
		end
		table.insert(pendingThunder, {
			delay = distance / THUNDER_SPEED_STUDS_PER_SEC,
			soundId = soundId,
			volume = distanceRolloff * energyRolloff,
			speed = if distance > THUNDER_NEAR_MAX_DISTANCE then 0.94 else 1.0,
		})
	end

	local function updatePendingThunder(dt: number): ()
		if #pendingThunder == 0 then
			return
		end
		local pool = thunderPool
		if pool == nil then
			table.clear(pendingThunder)
			return
		end
		local soundCount = #pool.sounds
		if soundCount == 0 then
			table.clear(pendingThunder)
			return
		end
		for i = #pendingThunder, 1, -1 do
			local entry = pendingThunder[i]
			entry.delay -= dt
			if entry.delay <= 0 then
				table.remove(pendingThunder, i)
				local sound: Sound? = pool.sounds[pool.nextIndex]
				pool.nextIndex = (pool.nextIndex % soundCount) + 1
				if sound ~= nil then
					sound.SoundId = entry.soundId
					sound.Volume = entry.volume
					sound.PlaybackSpeed = entry.speed
					sound.TimePosition = 0
					local ok, played = pcall(function()
						return SoundService:PlayLocalSound(sound)
					end)
					if not ok or played == false then
						pcall(function()
							sound:Play()
						end)
					end
				end
			end
		end
	end

	local function stopThunder(): ()
		table.clear(pendingThunder)
		local pool = thunderPool
		if pool ~= nil then
			for _, sound in pool.sounds do
				sound:Stop()
			end
			pool.nextIndex = 1
		end
	end

	local function startBolt(boltSeed: number, energyScale: number, targetOverride: Vector3?): ()
		local pool = lightningPool
		if pool == nil then
			return
		end
		hideBolt()

		local cfg = targetPreset.lightning
		local energy = math.max(0.25, energyScale * cfg.energy)
		local rng = Random.new(seedFor(boltSeed, 1))

		local cam = getCamera()
		local camCFrame: CFrame
		if cam ~= nil then
			camCFrame = cam.CFrame
		else
			camCFrame = CFrame.lookAt(Vector3.new(0, 20, 28), Vector3.new(0, 12, 0))
		end
		local camPos = camCFrame.Position
		local forward = cameraForward(camCFrame)

		local target: Vector3
		if targetOverride ~= nil then
			target = targetOverride
		else
			local yaw = math.rad(rng:NextNumber(-cfg.boltAngleJitterDeg, cfg.boltAngleJitterDeg))
			local direction = CFrame.Angles(0, yaw, 0):VectorToWorldSpace(forward)
			local distance = rng:NextNumber(cfg.boltDistanceMin, cfg.boltDistanceMax)
			target = Vector3.new(
				camPos.X + direction.X * distance,
				seaLevel + rng:NextNumber(0.3, 3.2),
				camPos.Z + direction.Z * distance
			)
		end

		local flat = Vector3.new(target.X - camPos.X, 0, target.Z - camPos.Z)
		local targetDistance = flat.Magnitude
		local flatDirection = if targetDistance > 0.01 then flat / targetDistance else forward
		local perp = Vector3.new(-flatDirection.Z, 0, flatDirection.X)

		-- Cloud start sits inside the cloud deck ring and slants down to the target.
		local startRadius = math.clamp(targetDistance, 290, 440) + rng:NextNumber(-24, 24)
		if targetDistance < 220 then
			startRadius = targetDistance
		end
		local cloudBaseY = 340 + rng:NextNumber(0, 120)
		if cloudBaseY < target.Y + 80 then
			cloudBaseY = target.Y + 80
		end
		if cloudBaseY > 480 then
			cloudBaseY = 480
		end
		local cloudStart = Vector3.new(
			camPos.X + flatDirection.X * startRadius + perp.X * rng:NextNumber(-32, 32),
			cloudBaseY,
			camPos.Z + flatDirection.Z * startRadius + perp.Z * rng:NextNumber(-32, 32)
		)

		local points: { Vector3 } = { cloudStart }
		local mainSegments = 9 + rng:NextInteger(0, 2)
		local verticalSpan = math.max(cloudStart.Y - target.Y, 30)
		for i = 1, mainSegments - 1 do
			local f = i / mainSegments
			local base = cloudStart:Lerp(target, f)
			local taper = (1 - f) ^ 1.15
			local amplitude = 5 + verticalSpan * 0.34 * taper
			local zig = if i % 2 == 0 then 1 else -1
			local lateral = amplitude * (zig * (0.52 + rng:NextNumber() * 0.48) + rng:NextNumber(-0.34, 0.34))
			local vertical = amplitude * rng:NextNumber(-0.16, 0.16) * taper
			local along = amplitude * rng:NextNumber(-0.22, 0.22)
			table.insert(points, base + perp * lateral + flatDirection * along + Vector3.new(0, vertical, 0))
		end
		table.insert(points, target)

		local segmentDefs: { SegmentDef } = {}
		for i = 0, mainSegments - 1 do
			local f0 = i / mainSegments
			local f1 = (i + 1) / mainSegments
			table.insert(segmentDefs, {
				a = i + 1,
				b = i + 2,
				s0 = 1.0 - 0.28 * f0,
				s1 = 1.0 - 0.28 * f1,
			})
		end

		local minBranches = math.floor(math.clamp(cfg.branchesMin, 0, 4))
		local maxBranches = math.floor(math.clamp(cfg.branchesMax, 0, 4))
		local branchCount = maxBranches
		if minBranches <= maxBranches then
			branchCount = rng:NextInteger(minBranches, maxBranches)
		else
			branchCount = minBranches
		end
		local branchesAdded = 0
		local attempts = 0
		local usedForks: { [number]: boolean } = {}
		while
			branchesAdded < branchCount
			and #points + 3 <= MAX_POINTS
			and #segmentDefs + 3 <= MAX_SEGMENTS
			and attempts < 20
		do
			attempts += 1
			local forkIndex = rng:NextInteger(2, math.max(2, mainSegments - 2))
			if usedForks[forkIndex] ~= true then
				usedForks[forkIndex] = true
				local fork = points[forkIndex]
				local side = if rng:NextNumber() < 0.5 then -1 else 1
				local remainingY = math.max(fork.Y - target.Y, 20)
				local branchRise = remainingY * rng:NextNumber(0.22, 0.42)
				local branchOut = rng:NextNumber(35, 95) * side
				local branchForward = rng:NextNumber(8, 36)
				local endPoint = fork + perp * branchOut + flatDirection * branchForward - Vector3.new(0, branchRise, 0)
				endPoint = Vector3.new(endPoint.X, math.max(endPoint.Y, target.Y + 6), endPoint.Z)

				local branchSegments = 3
				local branchAmp = math.clamp(branchRise * 0.28, 9, 26)
				local localPoints: { Vector3 } = {}
				for j = 1, branchSegments - 1 do
					local f = j / branchSegments
					local base = fork:Lerp(endPoint, f)
					local amp = branchAmp * (1 - f * 0.55)
					local zig = if j % 2 == 0 then 1 else -1
					local lateral = amp * (zig * (0.45 + rng:NextNumber() * 0.45) + rng:NextNumber(-0.30, 0.30))
					local vertical = amp * rng:NextNumber(-0.25, 0.25)
					table.insert(
						localPoints,
						base + perp * lateral + flatDirection * rng:NextNumber(-10, 10) + Vector3.new(0, vertical, 0)
					)
				end

				local previousIndex = forkIndex
				for j = 1, branchSegments - 1 do
					table.insert(points, localPoints[j])
					local newIndex = #points
					local t0 = (j - 1) / branchSegments
					local t1 = j / branchSegments
					table.insert(segmentDefs, {
						a = previousIndex,
						b = newIndex,
						s0 = 0.56 * (1 - 0.55 * t0),
						s1 = 0.56 * (1 - 0.55 * t1),
					})
					previousIndex = newIndex
				end
				table.insert(points, endPoint)
				local endIndex = #points
				local lastT = (branchSegments - 1) / branchSegments
				table.insert(segmentDefs, {
					a = previousIndex,
					b = endIndex,
					s0 = 0.56 * (1 - 0.55 * lastT),
					s1 = 0.56 * (1 - 0.55),
				})
				branchesAdded += 1
			end
		end

		-- Position pooled attachments at world-space points (anchor sits at origin).
		local pointCount = math.min(#points, MAX_POINTS)
		for i = 1, pointCount do
			pool.points[i].Position = points[i]
		end

		local widthScale = math.clamp(targetDistance / 430, 0.5, 1.4) * (0.82 + 0.28 * energyScale)
		local activeSegments: { BeamSet } = {}
		local usedCount = math.min(#segmentDefs, MAX_SEGMENTS)
		for i = 1, usedCount do
			local def = segmentDefs[i]
			local segment = pool.segments[i]
			segment.a0 = def.a
			segment.a1 = def.b
			local startAttachment = pool.points[def.a]
			local endAttachment = pool.points[def.b]

			local core = segment.core
			core.Attachment0 = startAttachment
			core.Attachment1 = endAttachment
			core.Width0 = CORE_WIDTH * widthScale * def.s0
			core.Width1 = CORE_WIDTH * widthScale * def.s1
			core.Transparency = beamTransparency(0.02)
			core.Enabled = true

			local mid = segment.mid
			mid.Attachment0 = startAttachment
			mid.Attachment1 = endAttachment
			mid.Width0 = MID_WIDTH * widthScale * def.s0
			mid.Width1 = MID_WIDTH * widthScale * def.s1
			mid.Transparency = beamTransparency(0.30)
			mid.Enabled = true

			local halo = segment.halo
			halo.Attachment0 = startAttachment
			halo.Attachment1 = endAttachment
			halo.Width0 = HALO_WIDTH * widthScale * def.s0
			halo.Width1 = HALO_WIDTH * widthScale * def.s1
			halo.Transparency = beamTransparency(0.62)
			halo.Enabled = pool.hasHalo

			table.insert(activeSegments, segment)
		end
		for i = usedCount + 1, MAX_SEGMENTS do
			local segment = pool.segments[i]
			segment.core.Enabled = false
			segment.mid.Enabled = false
			segment.halo.Enabled = false
		end

		pool.lightPart.CFrame = CFrame.new(target + Vector3.new(0, 10, 0))
		pool.light.Enabled = true
		pool.light.Brightness = 16 * energy

		local bolt: ActiveBolt = {
			elapsed = 0,
			energy = energy,
			beamSegments = activeSegments,
			beamsHidden = false,
		}
		activeBolt = bolt
		applyBoltPulse(bolt, 1, pool)
		scheduleThunder(target, energy)
	end

	local function startSheet(sheetSeed: number, energyScale: number): ()
		local rng = Random.new(seedFor(sheetSeed, 2))
		local cam = getCamera()
		local baseAzimuth = 0
		if cam ~= nil then
			local forward = cameraForward(cam.CFrame)
			baseAzimuth = math.atan2(forward.Z, forward.X)
		end
		local energy = math.max(0.2, energyScale * targetPreset.lightning.sheetEnergy)
		activeSheet = {
			elapsed = 0,
			energy = energy,
			azimuth = baseAzimuth + math.rad(rng:NextNumber(-80, 80)),
		}
	end

	-- ----------------------------------------------------------------
	-- Deterministic schedule cursor
	-- ----------------------------------------------------------------

	local function primeSchedule(now: number): ()
		local blockLen = SCHEDULE_BLOCK_SECONDS
		local startBlock = math.floor(now / blockLen)
		for offset = 0, 3 do
			local block = startBlock + offset
			local events = generateBlockEvents(block, targetPreset, seedValue)
			for i = 1, #events do
				local event = events[i]
				if event.time > now + 0.02 then
					scheduleBlock = block
					scheduleEvents = events
					scheduleIndex = i
					nextEvent = event
					return
				end
			end
		end
		scheduleBlock = -1
		scheduleEvents = {}
		scheduleIndex = 0
		nextEvent = nil
	end

	local function popNextScheduledEvent(now: number): ()
		for i = scheduleIndex + 1, #scheduleEvents do
			local event = scheduleEvents[i]
			if event.time > now + 0.02 then
				scheduleIndex = i
				nextEvent = event
				return
			end
		end
		local blockLen = SCHEDULE_BLOCK_SECONDS
		local firstBlock = math.max(scheduleBlock + 1, math.floor((now + 0.02) / blockLen))
		for block = firstBlock, firstBlock + 3 do
			local events = generateBlockEvents(block, targetPreset, seedValue)
			for i = 1, #events do
				local event = events[i]
				if event.time > now + 0.02 then
					scheduleBlock = block
					scheduleEvents = events
					scheduleIndex = i
					nextEvent = event
					return
				end
			end
		end
		scheduleBlock = -1
		scheduleEvents = {}
		scheduleIndex = 0
		nextEvent = nil
	end

	-- ----------------------------------------------------------------
	-- Hint attributes + callback
	-- ----------------------------------------------------------------

	local hintCache = {
		preset = "",
		currentPreset = "",
		sunX = math.huge,
		sunY = math.huge,
		sunZ = math.huge,
		shadowSoftness = math.huge,
		wx = math.huge,
		wy = math.huge,
		wz = math.huge,
		speed = math.huge,
		storminess = math.huge,
		tintR = math.huge,
		tintStrength = math.huge,
		foamBoost = math.huge,
		waveBoost = math.huge,
	}

	local function pushHints(preset: Preset, presetName: PresetName): ()
		local wind = StormSkyMotion.sampleWind(preset :: any, motionNow)
		if externalWindDirection ~= nil then
			wind = {
				direction = Vector3.new(externalWindDirection.X, 0, externalWindDirection.Z),
				speed = wind.speed,
				storminess = wind.storminess,
				gust = wind.gust,
			}
		end
		local ocean = preset.ocean
		local wd = wind.direction
		if presetName ~= hintCache.preset then
			hintCache.preset = presetName
			setWorkspaceAttribute("StormPreset", presetName)
		end
		if math.abs(wd.X - hintCache.wx) + math.abs(wd.Y - hintCache.wy) + math.abs(wd.Z - hintCache.wz) > 0.002 then
			hintCache.wx, hintCache.wy, hintCache.wz = wd.X, wd.Y, wd.Z
			setWorkspaceAttribute("StormWindDir", wd)
		end
		if math.abs(wind.speed - hintCache.speed) > 0.05 then
			hintCache.speed = wind.speed
			setWorkspaceAttribute("StormWindSpeed", wind.speed)
		end
		if math.abs(wind.storminess - hintCache.storminess) > 0.002 then
			hintCache.storminess = wind.storminess
			setWorkspaceAttribute("Storminess", wind.storminess)
		end
		if math.abs(ocean.tint.R - hintCache.tintR) > 0.003 then
			hintCache.tintR = ocean.tint.R
			setWorkspaceAttribute("StormOceanTint", ocean.tint)
		end
		if math.abs(ocean.tintStrength - hintCache.tintStrength) > 0.002 then
			hintCache.tintStrength = ocean.tintStrength
			setWorkspaceAttribute("StormOceanTintStrength", ocean.tintStrength)
		end
		if math.abs(ocean.foamBoost - hintCache.foamBoost) > 0.01 then
			hintCache.foamBoost = ocean.foamBoost
			setWorkspaceAttribute("StormFoamBoost", ocean.foamBoost)
		end
		if math.abs(ocean.waveBoost - hintCache.waveBoost) > 0.01 then
			hintCache.waveBoost = ocean.waveBoost
			setWorkspaceAttribute("StormWaveBoost", ocean.waveBoost)
		end

		-- QA attributes (Revision 3 Sec 36): applied preset, sun direction and
		-- shadow softness, cheap and diff-cached alongside the ocean hints.
		if preset.name ~= hintCache.currentPreset then
			hintCache.currentPreset = preset.name
			setWorkspaceAttribute("StormCurrentPreset", preset.name)
		end
		if math.abs(preset.lighting.shadowSoftness - hintCache.shadowSoftness) > 0.001 then
			hintCache.shadowSoftness = preset.lighting.shadowSoftness
			setWorkspaceAttribute("StormShadowSoftness", preset.lighting.shadowSoftness)
		end
		local sunOk, sunDir = pcall(function()
			return (Lighting :: any):GetSunDirection()
		end)
		if sunOk and typeof(sunDir) == "Vector3" then
			if
				math.abs(sunDir.X - hintCache.sunX)
					+ math.abs(sunDir.Y - hintCache.sunY)
					+ math.abs(sunDir.Z - hintCache.sunZ)
				> 0.002
			then
				hintCache.sunX, hintCache.sunY, hintCache.sunZ = sunDir.X, sunDir.Y, sunDir.Z
				setWorkspaceAttribute("StormSunDirection", sunDir)
			end
		end

		-- Workspace.GlobalWind is owned by StormWeatherDirector (blended vector).

		if oceanCallback ~= nil and not oceanCallbackFailed then
			local callback = oceanCallback
			local hint: OceanHint = {
				preset = presetName,
				tint = ocean.tint,
				tintStrength = ocean.tintStrength,
				foamBoost = ocean.foamBoost,
				waveBoost = ocean.waveBoost,
				windDirection = wd,
				windSpeed = wind.speed,
				storminess = wind.storminess,
			}
			local ok, err = pcall(function(): string?
				callback(hint)
				return nil
			end)
			if not ok then
				oceanCallbackFailed = true
				warn("[StormWeather] onOceanHint callback failed and was disabled: " .. tostring(err))
			end
		end
	end

	local function updateFlashAttributes(boltEnv: number, sheetEnv: number, force: boolean): ()
		local boltValue = math.clamp(boltEnv, 0, 1.5)
		local sheetValue = math.clamp(sheetEnv, 0, 1.5)
		if force or math.abs(boltValue - lastBoltAttr) >= 0.003 or (boltValue == 0 and lastBoltAttr ~= 0) then
			setWorkspaceAttribute("StormLightningFlash", boltValue)
			lastBoltAttr = boltValue
		end
		if force or math.abs(sheetValue - lastSheetAttr) >= 0.003 or (sheetValue == 0 and lastSheetAttr ~= 0) then
			setWorkspaceAttribute("StormSheetFlash", sheetValue)
			lastSheetAttr = sheetValue
		end
	end

	-- ----------------------------------------------------------------
	-- Core per-frame refresh
	-- ----------------------------------------------------------------

	local function ensureExternalLightning(): boolean
		if externalLightningConn ~= nil then
			return externalLightningMode
		end
		local remote = ReplicatedStorage:FindFirstChild("StormLightningEvent")
		if remote == nil or not remote:IsA("RemoteEvent") then
			return false
		end
		externalLightningMode = true
		externalLightningConn = remote.OnClientEvent:Connect(function(raw: any)
			if type(raw) ~= "table" then
				return
			end
			local rawStart = tonumber(raw.StartTime)
			local startT: number = if rawStart ~= nil and rawStart == rawStart then rawStart else Workspace:GetServerTimeNow()
			externalLightningSeen += 1
			local entry = {
				payload = raw,
				triggerAt = startT,
				arrivedAt = Workspace:GetServerTimeNow(),
			}
			table.insert(externalLightningQueue, entry)
			if #externalLightningQueue > 16 then
				table.remove(externalLightningQueue, 1)
			end
		end)
		return true
	end

	local function disconnectExternalLightning(): ()
		if externalLightningConn ~= nil then
			externalLightningConn:Disconnect()
			externalLightningConn = nil
		end
		externalLightningMode = false
		table.clear(externalLightningQueue)
	end

	local function applyExternalLightning(raw: any, age: number): ()
		local kind = tostring(raw.Type or "InternalCloudFlash")
		local energy = math.clamp(tonumber(raw.Intensity) or 0.7, 0.2, 1.4)
		local dir = raw.Direction
		local az = math.pi * 0.5 -- +Z, matches StormOceanConfig.WindDirection
		if typeof(dir) == "Vector3" and dir.Magnitude > 1e-4 then
			az = math.atan2(dir.Z, dir.X)
		else
			local cam = getCamera()
			if cam ~= nil then
				local forward = cameraForward(cam.CFrame)
				az = math.atan2(forward.Z, forward.X)
			end
		end
		if kind == "RareNearbyStrike" or kind == "VisibleBolt" then
			-- Fast multi-pulse bolt envelope lights the cloud deck and sea;
			-- the visible beams + point light come from StormLightningClient.
			activeBolt = {
				elapsed = math.clamp(age, 0, 0.2),
				energy = math.max(0.25, energy * targetPreset.lightning.energy),
				beamSegments = {},
				beamsHidden = true,
				external = true,
			}
		else
			-- Internal cloud flash / distant cloud-to-cloud: broad sheet swell
			-- from the event's world direction, revealing cloud layers unequally.
			local mult = if kind == "DistantCloudToCloud" then 1.22 else 1.0
			activeSheet = {
				elapsed = math.clamp(age, 0, 0.3),
				energy = math.max(0.25, energy * targetPreset.lightning.sheetEnergy * mult),
				azimuth = az,
			}
		end
		externalLightningFired += 1
	end

	local function consumeExternalLightning(now: number): ()
		local i = 1
		while i <= #externalLightningQueue do
			local entry = externalLightningQueue[i]
			if now >= entry.triggerAt then
				table.remove(externalLightningQueue, i)
				local age = now - entry.triggerAt
				if age <= 1.2 then
					applyExternalLightning(entry.payload, age)
				end
			elseif now - entry.arrivedAt > 3.0 then
				table.remove(externalLightningQueue, i)
			else
				i += 1
			end
		end
	end

	local function refresh(dt: number, force: boolean): ()
		if destroyed then
			return
		end
		if not running and not force then
			return
		end
		debug.profilebegin("StormWeather.Refresh")
		local step = math.clamp(dt, 0, 0.1)
		local perfStart = os.clock()
		frameCounter += 1
		motionAvgDt = motionAvgDt * 0.9 + step * 0.1
		if not autoUpdate and running then
			manualClock += step
		end
		-- Motion time: local server seconds since startSession (autoUpdate), or
		-- the dt-summed manual clock (autoUpdate=false). Never decreases.
		local candidateTime: number
		if autoUpdate then
			candidateTime = Workspace:GetServerTimeNow() - sessionEpoch
		else
			candidateTime = manualClock
		end
		if candidateTime < lastMotionTime then
			candidateTime = lastMotionTime
		end

		-- Blend preset transitions using smoothstep (no exponential lag).
		local transitioning = false
		local presetJustFinished = false
		local activeTransition = transition
		if activeTransition ~= nil then
			activeTransition.elapsed += step
			local raw = if activeTransition.duration <= 0.0001 then 1 else math.clamp(activeTransition.elapsed / activeTransition.duration, 0, 1)
			if raw >= 1 then
				currentPreset = activeTransition.to
				transition = nil
				presetJustFinished = true
			else
				currentPreset = blendPresets(activeTransition.from, activeTransition.to, raw)
				transitioning = true
			end
		end

		-- Advance the shared sky drift clock by the exact integral of this
		-- refresh's gusting wind speed over the server-time delta. Because it
		-- integrates increments, preset blends change drift speed smoothly.
		if running then
			skyClock += StormSkyMotion.windClockBetween(currentPreset :: any, lastMotionTime, candidateTime)
		end
		lastMotionTime = candidateTime
		motionNow = candidateTime

		-- Rain cycle: deterministic function of session clock time, so it
		-- advances identically regardless of frame rate and continues across
		-- calm / overcast / storm preset switches.
		if running then
			evaluateRainCycle(candidateTime)
			if math.abs(rainCycleFactor - rainCycleLastPublished) >= 0.008 then
				rainCycleLastPublished = rainCycleFactor
				setWorkspaceAttribute("StormRainFactor", rainCycleFactor)
			end
			if rainCyclePhase ~= rainCycleLastPublishedPhase then
				rainCycleLastPublishedPhase = rainCyclePhase
				setWorkspaceAttribute("StormRainPhase", rainCyclePhase)
			end
			if rainCycleIndex ~= rainCycleLastPublishedIndex then
				rainCycleLastPublishedIndex = rainCycleIndex
				setWorkspaceAttribute("StormRainCycle", rainCycleIndex)
			end
			local remainingHalf = math.floor(rainCycleRemainingSeconds * 2 + 0.5) * 0.5
			if remainingHalf ~= rainCycleLastPublishedRemaining then
				rainCycleLastPublishedRemaining = remainingHalf
				setWorkspaceAttribute("StormRainRemaining", remainingHalf)
			end
		end

		-- 1) Fire scheduled lightning from server-clock timestamps.
		local externalLightning = false
		if running then
			externalLightning = ensureExternalLightning()
			if externalLightning then
				consumeExternalLightning(Workspace:GetServerTimeNow())
				nextEvent = nil
				scheduleBlock = -1
				scheduleEvents = {}
				scheduleIndex = 0
			elseif targetPreset.lightning.enabled then
				local now = Workspace:GetServerTimeNow()
				if nextEvent == nil then
					primeSchedule(now)
				end
				local safety = 0
				while nextEvent ~= nil and now >= (nextEvent :: LightningEvent).time and safety < 3 do
					safety += 1
					local event: LightningEvent = nextEvent :: LightningEvent
					if now - event.time <= 1.6 then
						if event.kind == "bolt" then
							startBolt(event.seed, event.energy, nil)
						else
							startSheet(event.seed, event.energy)
						end
					end
					popNextScheduledEvent(now)
				end
			elseif nextEvent ~= nil or scheduleBlock ~= -1 then
				nextEvent = nil
				scheduleBlock = -1
				scheduleEvents = {}
				scheduleIndex = 0
			end
		end

		-- 2) Advance active bolt with multi-stage flicker envelope.
		local boltEnv = 0
		local activeBoltSnapshot = activeBolt
		local pool = lightningPool
		if activeBoltSnapshot ~= nil then
			activeBoltSnapshot.elapsed += step
			if activeBoltSnapshot.elapsed >= BOLT_TOTAL_TIME then
				hideBolt()
			else
				local norm = sampleEnvelope(BOLT_ENVELOPE, activeBoltSnapshot.elapsed)
				boltEnv = norm * activeBoltSnapshot.energy
				if activeBoltSnapshot.external then
					-- Beams + point light are owned by StormLightningClient.
				elseif activeBoltSnapshot.elapsed >= BOLT_BEAM_VISIBLE_TIME then
					if not activeBoltSnapshot.beamsHidden then
						for _, segment in activeBoltSnapshot.beamSegments do
							segment.core.Enabled = false
							segment.mid.Enabled = false
							segment.halo.Enabled = false
						end
						activeBoltSnapshot.beamsHidden = true
						if pool ~= nil then
							pool.light.Brightness = 16 * boltEnv
						end
					end
				else
					applyBoltPulse(activeBoltSnapshot, norm, pool)
				end
			end
		end

		-- 3) Advance optional distant sheet flash.
		local sheetEnv = 0
		local sheetAzimuth = 0
		local sheetSnapshot = activeSheet
		if sheetSnapshot ~= nil then
			sheetSnapshot.elapsed += step
			if sheetSnapshot.elapsed >= SHEET_TOTAL_TIME then
				activeSheet = nil
			else
				local norm = sampleEnvelope(SHEET_ENVELOPE, sheetSnapshot.elapsed)
				sheetEnv = norm * sheetSnapshot.energy
				sheetAzimuth = sheetSnapshot.azimuth
			end
		end

		local flashLift = math.clamp(boltEnv + sheetEnv * 0.75, 0, 1.6)
		local flashDirty = flashLift > 0.0005 or lastFlashLift > 0.0005
		local presetDirty = force or transitioning or presetJustFinished
		local visualDirty = presetDirty or flashDirty

		-- 4) Apply environment + clouds + rain.
		if presetDirty or not envApplied then
			applyEnvironment(currentPreset, flashLift)
			envApplied = true
		elseif flashDirty then
			applyEnvironment(currentPreset, flashLift, true)
		end

		local camCFrame: CFrame
		local cam = getCamera()
		if cam ~= nil then
			camCFrame = cam.CFrame
		else
			camCFrame = CFrame.lookAt(Vector3.new(0, 20, 28), Vector3.new(0, 12, 0))
		end

		-- Sparse gameplay CloudCards deck: hidden through the cave intro until
		-- WorldRevealClient publishes WorldRevealed=true, then visible for
		-- NormalSailing; cloud-flash brightening follows the same envelope.
		if cloudDeck ~= nil then
			cloudDeck:setVisible(Workspace:GetAttribute("WorldRevealed") == true)
			cloudDeck:setFlash(math.clamp(flashLift, 0, 1))
		end

		-- Adaptive motion cadence: clouds/rain rigs move very slowly, so when the
		-- client is below ~33 FPS only refresh their CFrames on alternate frames
		-- (lightning brightness/flash updates still run every frame via
		-- visualDirty).  Restores full-rate motion automatically when FPS recovers.
		local motionFrame = force or visualDirty or motionAvgDt <= 0.030 or (frameCounter % 2) == 0
		if motionFrame then
			motionFrameCounter += 1
			local rainCycleDirty = math.abs(rainCycleFactor - rainCycleLastApplied) > 0.003
				or (rainCycleFactor <= 0 and rainCycleLastApplied > 0)
				or (rainCycleFactor >= 1 and rainCycleLastApplied < 1)
			local pSky = os.clock()
			updateSky(camCFrame, motionNow, visualDirty or rainCycleDirty, boltEnv, sheetEnv, sheetAzimuth, rainCycleFactor)
			if cloudDeck ~= nil then
				cloudDeck:update(step, cam)
			end
			local pRain = os.clock()
			updateRainAndSplash(camCFrame, presetDirty or rainCycleDirty or not rainApplied or not splashApplied)
			local pEnd = os.clock()
			perfSkyMs = perfSkyMs * 0.8 + (pRain - pSky) * 1000 * 0.2
			perfRainMs = perfRainMs * 0.8 + (pEnd - pRain) * 1000 * 0.2
		end
		if running then
			updatePendingThunder(step)
		end

		if running then
			updateFlashAttributes(boltEnv, sheetEnv, force)
			hintTimer += step
			if force or hintTimer >= OCEAN_HINT_INTERVAL then
				hintTimer = 0
				local pHint = os.clock()
				pushHints(currentPreset, targetPresetName)
				perfHintMs = perfHintMs * 0.8 + (os.clock() - pHint) * 1000 * 0.2
			end
		end
		perfTotalMs = perfTotalMs * 0.9 + (os.clock() - perfStart) * 1000 * 0.1
		if running and frameCounter % 15 == 0 then
			local dbg = Workspace:FindFirstChild("PoolDebug")
			if dbg ~= nil then
				dbg:SetAttribute("StormRefreshMs", perfTotalMs)
				dbg:SetAttribute("StormSkyMs", perfSkyMs)
				dbg:SetAttribute("StormRainMs", perfRainMs)
				dbg:SetAttribute("StormHintMs", perfHintMs)
				dbg:SetAttribute("StormLightningMode", if externalLightningMode then "external" else "internal")
				dbg:SetAttribute("StormLightningSeen", externalLightningSeen)
				dbg:SetAttribute("StormLightningConsumed", externalLightningFired)
				dbg:SetAttribute("StormCards", #skyCards + cloudCardCount)
				dbg:SetAttribute("StormCloudCards", cloudCardCount)
				dbg:SetAttribute("StormCurtainCards", curtainCardCount)
				dbg:SetAttribute("StormHeroClouds", heroCloudCount)
				dbg:SetAttribute("StormHeroTris", heroTriCount)
				dbg:SetAttribute("StormQuality", quality.name)
				dbg:SetAttribute("StormRainPhase", rainCyclePhase)
				dbg:SetAttribute("StormRainFactor", rainCycleFactor)
				dbg:SetAttribute("StormRainRemaining", rainCycleRemainingSeconds)
				dbg:SetAttribute("StormRainCycle", rainCycleIndex)
				dbg:SetAttribute("StormSkyLit", skyLitActive == true)
				dbg:SetAttribute("StormSkyboxOnly", StormSkyConfig.SkyboxOnly == true)
				local activeParticles = 0
				local function addActive(emitter: ParticleEmitter?)
					if emitter ~= nil and emitter.Enabled then
						activeParticles += emitter.Rate * ((emitter.Lifetime.Min + emitter.Lifetime.Max) * 0.5)
					end
				end
				if rainNear ~= nil then addActive(rainNear.emitter) end
				if rainMid ~= nil then addActive(rainMid.emitter) end
				if rainFar ~= nil then addActive(rainFar.emitter) end
				for _, emitter in splashEmitters do addActive(emitter) end
				addActive(mistEmitter)
				addActive(mistNearEmitter)
				dbg:SetAttribute("StormActiveParticles", activeParticles)
			end
		end

		lastFlashLift = flashLift
		debug.profileend()
	end

	-- ----------------------------------------------------------------
	-- Session control
	-- ----------------------------------------------------------------

	local function clearEmitters(): ()
		for _, rig in { rainNear, rainMid, rainFar } do
			if rig ~= nil then
				rig.emitter.Enabled = false
				rig.emitter:Clear()
			end
		end
		for _, splashEm in splashEmitters do
			splashEm.Enabled = false
			splashEm:Clear()
		end
		local mistEm = mistEmitter
		if mistEm ~= nil then
			mistEm.Enabled = false
			mistEm:Clear()
		end
		local mistNear = mistNearEmitter
		if mistNear ~= nil then
			mistNear.Enabled = false
			mistNear:Clear()
		end
		table.clear(emitterWasOn)
	end

	local function startSession(): boolean
		if destroyed then
			return false
		end
		if running then
			return true
		end
		ensureBuilt()
		local root = rootFolder
		if root == nil then
			return false
		end

		beginSessionEnvironment()

		manualClock = 0
		sessionEpoch = Workspace:GetServerTimeNow()
		lastMotionTime = 0
		motionNow = 0
		skyClock = 0
		frameCounter = 0
		hintTimer = 0
		lastFlashLift = 0
		lastBoltAttr = -1
		lastSheetAttr = -1
		envApplied = false
		rainApplied = false
		splashApplied = false
		skyLitActive = nil
		rainCycleIndex = 0
		rainCycleIndexStart = 0
		rainCyclePhase = "wet"
		rainCycleTimer = 0
		rainCyclePhaseDuration = RAIN_WET_MIN
		rainCycleRemainingSeconds = RAIN_WET_MIN
		rainCycleFactor = 1
		rainCycleLastApplied = -1
		rainCycleLastPublished = -1
		rainCycleLastPublishedPhase = ""
		rainCycleLastPublishedRemaining = -1
		rainCycleLastPublishedIndex = -1
		table.clear(emitterWasOn)
		activeBolt = nil
		activeSheet = nil
		table.clear(externalLightningQueue)
		externalLightningFired = 0
		externalLightningSeen = 0
		nextEvent = nil
		scheduleBlock = -1
		scheduleEvents = {}
		scheduleIndex = 0
		currentPreset = targetPreset
		transition = nil

		root.Parent = parent
		running = true

		refresh(0, true)

		if autoUpdate then
			heartbeatConnection = RunService.Heartbeat:Connect(function(deltaTime: number)
				if running and not destroyed then
					refresh(deltaTime, false)
				end
			end)
		end
		return true
	end

	local function stopSession(): ()
		if destroyed or not running then
			return
		end
		running = false
		local connection = heartbeatConnection
		if connection ~= nil then
			heartbeatConnection = nil
			connection:Disconnect()
		end

		hideBolt()
		activeSheet = nil
		table.clear(externalLightningQueue)
		clearEmitters()
		stopThunder()

		local pool = lightningPool
		if pool ~= nil then
			pool.light.Enabled = false
			pool.light.Brightness = 0
		end

		endSessionEnvironment()
		restoreAttributes()

		local root = rootFolder
		if root ~= nil then
			root.Parent = nil
		end

		envApplied = false
		rainApplied = false
		splashApplied = false
		lastFlashLift = 0
		lastBoltAttr = -1
		lastSheetAttr = -1
		currentPreset = targetPreset
		transition = nil
		nextEvent = nil
		scheduleBlock = -1
		scheduleEvents = {}
		scheduleIndex = 0
		manualClock = 0
		lastMotionTime = 0
		motionNow = 0
		skyClock = 0
		frameCounter = 0
		hintTimer = 0
	end

	local function destroyController(): ()
		if destroyed then
			return
		end
		stopSession()
		disconnectExternalLightning()
		restoreSnapshots()
		restoreAttributes()

		local root = rootFolder
		if root ~= nil then
			root:Destroy()
		end
		rootFolder = nil
		if cloudDeck ~= nil then
			pcall(function()
				cloudDeck:destroy()
			end)
			cloudDeck = nil
		end
		for _, effect in ownedEffects do
			effect:Destroy()
		end
		table.clear(ownedEffects)
		table.clear(skyCards)
		table.clear(heroClouds)
		cloudCardCount = 0
		heroCloudCount = 0
		heroTriCount = 0
		curtainCardCount = 0
		table.clear(pendingThunder)
		table.clear(splashRigs)
		table.clear(splashEmitters)
		table.clear(emitterWasOn)
		thunderPool = nil
		rainNear = nil
		rainMid = nil
		rainFar = nil
		mistRig = nil
		mistEmitter = nil
		mistNearEmitter = nil
		lightningPool = nil
		atmoRef = nil
		bloomRef = nil
		ccRef = nil
		dofRef = nil
		sunRaysRef = nil
		skyRef = nil
		activeBolt = nil
		activeSheet = nil
		destroyed = true
		built = false
	end

	local function setPreset(presetName: PresetName, blendTime: number?): boolean
		if destroyed then
			return false
		end
		local nextPreset = resolvePreset(presetName)
		if nextPreset == nil then
			return false
		end
		local nextName: PresetName = nextPreset.name
		if nextName == targetPresetName then
			return true
		end

		local duration = defaultBlend
		if type(blendTime) == "number" and blendTime == blendTime and blendTime >= 0 then
			duration = blendTime
		end

		targetPreset = nextPreset
		targetPresetName = nextName

		-- Recompute the schedule from the new preset's timing on the next refresh.
		nextEvent = nil
		scheduleBlock = -1
		scheduleEvents = {}
		scheduleIndex = 0

		if not running then
			currentPreset = nextPreset
			transition = nil
			return true
		end

		if duration <= 0 then
			currentPreset = nextPreset
			transition = nil
		else
			transition = {
				from = currentPreset,
				to = nextPreset,
				elapsed = 0,
				duration = duration,
			}
		end
		return true
	end

	local function triggerLightning(target: Vector3?): boolean
		if destroyed or not running or lightningPool == nil then
			return false
		end
		local validTarget: Vector3? = nil
		if target ~= nil then
			if target.X == target.X and target.Y == target.Y and target.Z == target.Z then
				validTarget = target
			end
		end
		manualCounter += 1
		startBolt(seedFor(seedValue, 700000 + manualCounter), 1.0, validTarget)
		return true
	end

	local function getWind(): WindSample
		if destroyed then
			return {
				direction = Vector3.new(22, 0, -10).Unit,
				speed = 0,
				storminess = 0,
				gust = 0,
			}
		end
		local sample = StormSkyMotion.sampleWind(currentPreset :: any, motionNow)
		if externalWindDirection ~= nil then
			sample = {
				direction = Vector3.new(externalWindDirection.X, 0, externalWindDirection.Z),
				speed = sample.speed,
				storminess = sample.storminess,
				gust = sample.gust,
			}
		end
		return sample
	end

	local function setWindDirection(direction: Vector3?): ()
		if destroyed then
			return
		end
		if typeof(direction) == "Vector3" then
			local flat = Vector3.new(direction.X, 0, direction.Z)
			if flat.Magnitude > 0.001 then
				externalWindDirection = flat.Unit
				return
			end
		end
		externalWindDirection = nil
	end

	local function setRainIntensity(multiplier: number): ()
		if destroyed then
			return
		end
		if type(multiplier) ~= "number" or multiplier ~= multiplier then
			return
		end
		local clamped = math.clamp(multiplier, 0, 2.5)
		if math.abs(clamped - rainIntensityMultiplier) > 0.005 then
			rainIntensityMultiplier = clamped
			rainApplied = false
			splashApplied = false
		end
	end

	local function getStats(): StormStats
		local emitters: { [string]: EmitterStat } = {}
		local total = 0
		local function addEmitter(name: string, emitter: ParticleEmitter?)
			if emitter == nil then
				return
			end
			local life = (emitter.Lifetime.Min + emitter.Lifetime.Max) * 0.5
			local active = if emitter.Enabled then emitter.Rate * life else 0
			total += active
			emitters[name] = {
				rate = emitter.Rate,
				lifetime = life,
				active = active,
			}
		end
		if rainNear ~= nil then
			addEmitter("rainNear", rainNear.emitter)
		end
		if rainMid ~= nil then
			addEmitter("rainMid", rainMid.emitter)
		end
		if rainFar ~= nil then
			addEmitter("rainFar", rainFar.emitter)
		end
		for i, emitter in splashEmitters do
			addEmitter("splash_" .. tostring(i), emitter)
		end
		addEmitter("mistFar", mistEmitter)
		addEmitter("mistNear", mistNearEmitter)
		return {
			quality = quality.name,
			cards = #skyCards + cloudCardCount,
			cloudCards = cloudCardCount,
			curtainCards = curtainCardCount,
			emitters = emitters,
			totalActiveParticles = total,
			rainPhase = rainCyclePhase,
			rainFactor = rainCycleFactor,
			rainTimeRemaining = rainCycleRemainingSeconds,
			rainCycleIndex = rainCycleIndex,
		}
	end

	local controller = {} :: StormController

	controller.start = function(_self: StormController): boolean
		return startSession()
	end

	controller.stop = function(_self: StormController): ()
		stopSession()
	end

	controller.setPreset = function(_self: StormController, presetName: PresetName, blendTime: number?): boolean
		return setPreset(presetName, blendTime)
	end

	controller.update = function(_self: StormController, dt: number): ()
		if destroyed or not running then
			return
		end
		if type(dt) ~= "number" or dt ~= dt then
			return
		end
		refresh(dt, false)
	end

	controller.triggerLightning = function(_self: StormController, target: Vector3?): boolean
		return triggerLightning(target)
	end

	controller.getWind = function(_self: StormController): WindSample
		return getWind()
	end

	controller.setWindDirection = function(_self: StormController, direction: Vector3?): ()
		setWindDirection(direction)
	end

	controller.setRainIntensity = function(_self: StormController, multiplier: number): ()
		setRainIntensity(multiplier)
	end

	controller.getPreset = function(_self: StormController): PresetName
		return targetPresetName
	end

	controller.isRunning = function(_self: StormController): boolean
		return running and not destroyed
	end

	controller.getStats = function(_self: StormController): StormStats
		return getStats()
	end

	controller.destroy = function(_self: StormController): ()
		destroyController()
	end

	return controller
end

local StormWeather = {
	new = new,
}

return StormWeather
