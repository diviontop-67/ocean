--!strict
--[[
	WaterConfig — single source of truth for the calm pool water surface.
	Full guide: docs/WATER_SYSTEM.md

	LAYER STACK (bottom -> top, Texture objects with Face = Top, children of
	Workspace.WaterSystem.WaterSurface):
	  1. BaseTexture      opaque turquoise base + blurred irregular cells
	  2. ShimmerTexture   soft cyan shimmer pools (transparent, slow drift)
	  3. CausticsATexture bright caustic network A (transparent, drift 0.45 st/s)
	  4. CausticsBTexture secondary network B (transparent, drift 0.30 st/s)

	LIVE ATTRIBUTES on Workspace.WaterSystem.WaterSurface (all optional; the
	defaults below apply when an attribute is absent or has the wrong type):
	  WaterBaseColor      Color3    tint for BaseTexture (default BaseColorTint)
	  CausticBrightness   number    0..1   caustic highlight strength
	  CausticTransparency number    0..1   caustic fade-out
	  ReflectionThickness number    0.5..2 caustic StudsPerTile multiplier
	  AnimationSpeed      number    -3..3  global drift-speed multiplier
	  AnimationDirectionU number    optional global drift direction override
	  AnimationDirectionV number    (both must be set, magnitude > 0)
	  GlowIntensity       number    0..1   shimmer opacity scale

	Asset IDs were baked from _asset_ids.json upload results. Set an ID to ""
	(the PENDING value) only if an upload must be temporarily unlinked — the
	client then keeps whatever texture the Part already has (or hides that
	layer).
]]

local WaterConfig = {
	-- =========================================================================
	-- 1. ASSET IDS
	-- =========================================================================
	BaseTextureId = "rbxassetid://134733341959617", -- WaterSurface_BaseColor
	ShimmerTextureId = "rbxassetid://88484149929334", -- WaterSurface_SoftShimmer
	CausticsATextureId = "rbxassetid://121388592486030", -- WaterSurface_CausticsA
	CausticsBTextureId = "rbxassetid://100144539724164", -- WaterSurface_CausticsB
	RippleTextureId = "rbxassetid://130284779784755", -- WaterSurface_RippleRing

	-- Underwater bubble particles. WaterSurface_BubbleFlipbook is a 1024x1024
	-- sheet (4x4 frames of 256x256) -> Grid4x4 flipbook. Other uploaded bubble
	-- sprites available if you prefer a static sprite: WaterSurface_BubbleSprite
	-- = rbxassetid://131166863400033 (256x256, set BubbleSpriteGrid4x4 = false),
	-- WaterSurface_BubbleCluster = rbxassetid://136758576054978,
	-- WaterSurface_BubbleRing = rbxassetid://81167842591398. Set BubbleSpriteId
	-- = "" for an untemplated ParticleEmitter.
	BubbleSpriteId = "rbxassetid://131166863400033", -- WaterSurface_BubbleSprite (detailed single bubble)
	BubbleSpriteGrid4x4 = false,

	-- Passed straight to StormWeather.new({ textures = ... }); empty strings
	-- are filtered out by WaterClient so StormWeather's own fallbacks apply.
	StormTextures = {
		rain = "rbxassetid://96239191594774",
		rainFar = "rbxassetid://113339478225988",
		rainCurtain = "rbxassetid://112563208831085", -- StormGrey_rainCurtain
		splash = "rbxassetid://109512877850536",
		cloudBank = "rbxassetid://110612097648761", -- StormGrey_cloudBank
		cloudPuff = "rbxassetid://73255385541025", -- StormGrey_cloudPuff
		cloudWisp = "rbxassetid://88741848256677", -- StormGrey_cloudWisp
		cloudCeiling = "rbxassetid://121313455807034", -- StormGrey_cloudCeiling
		skySide = "rbxassetid://88441351756671", -- StormGrey_skySide
		skyUp = "rbxassetid://80154768900085", -- StormGrey_skyUp
		skyDown = "rbxassetid://130165588077738", -- StormGrey_skyDown
		lightningCore = "rbxassetid://140500783287783",
		lightningGlow = "rbxassetid://110529699924620",
	},

	-- =========================================================================
	-- 2. NAMES (Explorer layout written by the scene builder / client)
	-- =========================================================================
	Names = {
		SharedFolder = "OceanShared",
		WaterSystem = "WaterSystem",
		Surface = "WaterSurface",
		BaseTexture = "BaseTexture",
		ShimmerTexture = "ShimmerTexture",
		CausticsATexture = "CausticsATexture",
		CausticsBTexture = "CausticsBTexture",
		RippleGui = "RippleGui",
		RippleLabelPrefix = "Ripple_",
		DebugFolder = "PoolDebug",
		BubbleRig = "WaterBubbleRig",
		UnderwaterTint = "WaterUnderwaterTint",
		StormModule = "OceanWeather",
	},

	-- Live attributes read from Workspace.WaterSystem.WaterSurface (see header).
	AttributeNames = {
		WaterBaseColor = "WaterBaseColor",
		CausticBrightness = "CausticBrightness",
		CausticTransparency = "CausticTransparency",
		ReflectionThickness = "ReflectionThickness",
		AnimationSpeed = "AnimationSpeed",
		AnimationDirectionU = "AnimationDirectionU",
		AnimationDirectionV = "AnimationDirectionV",
		GlowIntensity = "GlowIntensity",
	},

	-- =========================================================================
	-- 3. SURFACE
	-- =========================================================================
	Surface = {
		Size = 300, -- studs, X and Z (300 x 300 playable pool surface)
		Lift = 0.0, -- studs above part top face (client reads Part position/size)
		Face = Enum.NormalId.Top,
		ZIndex = {
			Base = 1,
			Shimmer = 2,
			CausticsA = 3,
			CausticsB = 4,
		},
	},

	-- =========================================================================
	-- 4. LAYER COLOR / TRANSPARENCY / BRIGHTNESS
	-- =========================================================================
	-- Base: opaque layer. Final Color3 = BaseColorTint * BaseBrightness.
	BaseColorTint = Color3.fromRGB(255, 255, 255),
	BaseBrightness = 1.0,
	BaseTransparency = 0.0,

	-- Shimmer: soft cyan pools. opacity = (1 - ShimmerTransparency) * GlowIntensity
	ShimmerColorTint = Color3.fromRGB(255, 255, 255),
	ShimmerTransparency = 0.58, -- 0..1, transparency at GlowIntensity = 1
	ShimmerBrightness = 1.0,

	-- Caustics: transparent bright networks.
	-- opacity = CausticBrightness * LayerBrightness * (1 - CausticTransparency)
	--           * (1 - LayerExtraTransparency)
	CausticsAColor = Color3.fromRGB(232, 255, 250),
	CausticsABrightness = 1.0,
	CausticsAExtraTransparency = 0.0,

	CausticsBColor = Color3.fromRGB(214, 255, 248),
	CausticsBBrightness = 0.85,
	CausticsBExtraTransparency = 0.12,

	-- Defaults for the live attributes (see header). Types are validated by the
	-- client; out-of-range numbers are clamped.
	CausticBrightness = 1.0, -- 0..1
	CausticTransparency = 0.22, -- 0..1
	ReflectionThickness = 1.0, -- 0.5..2.0, multiplies caustic StudsPerTile
	AnimationSpeed = 1.0, -- -3..3 multiplier on all drift speeds
	GlowIntensity = 0.55, -- 0..1 multiplier on shimmer opacity

	Limits = {
		CausticBrightnessMin = 0.0,
		CausticBrightnessMax = 1.0,
		CausticTransparencyMin = 0.0,
		CausticTransparencyMax = 1.0,
		ReflectionThicknessMin = 0.5,
		ReflectionThicknessMax = 2.0,
		AnimationSpeedMin = -3.0,
		AnimationSpeedMax = 3.0,
		GlowIntensityMin = 0.0,
		GlowIntensityMax = 1.0,
	},

	-- =========================================================================
	-- 5. TEXTURE TILING (StudsPerTileU / StudsPerTileV; textures are square)
	-- =========================================================================
	-- Caustics tiles are multiplied by ReflectionThickness before use.
	Tiling = {
		Base = 86,
		Shimmer = 64,
		CausticsA = 54,
		CausticsB = 36,
		MinStudsPerTile = 4,
	},

	-- =========================================================================
	-- 6. SLOW ANIMATION (drift + wobble + gentle pulsing)
	-- =========================================================================
	-- Direction is normalized by the client, so Speed is always studs/s.
	-- Wobble is a small sinusoidal offset (studs) added on top of the drift so
	-- the surface never reads as a linear conveyor belt.
	Animation = {
		CausticsA = {
			Speed = 0.45,
			Direction = Vector2.new(0.8, 0.25),
			Wobble = { Amplitude = 0.40, SpeedU = 0.11, SpeedV = 0.14, PhaseU = 0.0, PhaseV = 1.3 },
		},
		CausticsB = {
			Speed = 0.30,
			Direction = Vector2.new(-0.45, 0.75),
			Wobble = { Amplitude = 0.32, SpeedU = 0.09, SpeedV = 0.12, PhaseU = 2.1, PhaseV = 0.4 },
		},
		Shimmer = {
			Speed = 0.18,
			Direction = Vector2.new(0.35, -0.55),
			Wobble = { Amplitude = 0.55, SpeedU = 0.06, SpeedV = 0.08, PhaseU = 4.0, PhaseV = 2.6 },
		},
		-- Subtle opacity/colour breathing (fraction of base value).
		CausticPulse = { Amplitude = 0.05, Speed = 0.37, PhaseA = 0.0, PhaseB = 1.9 },
		GlowPulse = { Amplitude = 0.07, Speed = 0.53, Phase = 0.7 },
	},

	-- =========================================================================
	-- 7. WAVE FIELD (calm pool; deterministic analytic function of x, z, t)
	-- =========================================================================
	WaveField = {
		Seed = 20261221, -- phases derived deterministically from this seed
		Gravity = 35.0357, -- studs/s^2 (deep-water omega = sqrt(g * k))
		SteepnessQ = 0.05, -- tiny Gerstner horizontal displacement (H = Q * A)
		TimeScale = 1.0, -- multiplies omega
		-- 5 gentle components: wavelengths 58..18 studs, amplitude sum = 0.100
		-- studs (<= ~0.12). DirectionDeg: 0 = +X, 90 = +Z.
		Components = {
			{ Wavelength = 58, Amplitude = 0.030, DirectionDeg = 12 },
			{ Wavelength = 44, Amplitude = 0.026, DirectionDeg = 52 },
			{ Wavelength = 32, Amplitude = 0.020, DirectionDeg = -28 },
			{ Wavelength = 24, Amplitude = 0.014, DirectionDeg = 128 },
			{ Wavelength = 18, Amplitude = 0.010, DirectionDeg = 76 },
		},
		MaxTotalAmplitude = 0.12, -- documented budget checked by selfTest warning
	},

	-- =========================================================================
	-- 8. RIPPLES (WaveField radial events + pooled SurfaceGui ImageLabels)
	-- =========================================================================
	Ripple = {
		-- WaveField ripple-event envelope defaults (see docs/WATER_SYSTEM.md)
		MaxEvents = 32,
		EventLifetime = 6.0, -- seconds; events older than this contribute ~0
		RingWidthFactor = 0.85, -- gaussian packet width = factor * wavelength
		FadeInTime = 0.14, -- seconds smooth start so there is no pop at t0
		DefaultAmplitude = 0.03,
		DefaultSpeed = 9.0, -- studs/s outward wavefront speed
		DefaultWavelength = 4.5, -- studs
		DefaultDamping = 1.35, -- 1/s exponential decay

		-- Visual ring sprite pool (SurfaceGui on top face)
		RingColor = Color3.fromRGB(232, 255, 252),
		MaxRings = 8,
		RingLifetime = 1.2, -- seconds, expand + fade
		RingStartSizeStuds = 4.0, -- ring diameter when spawned
		RingEndSizeStuds = 30.0, -- ring diameter when faded out
		RingStartTransparency = 0.25,
		RingEndTransparency = 1.0,
		RingAmbientTransparencyOffset = 0.25, -- ambient rings are fainter
		CanvasSize = 512, -- SurfaceGui fixed canvas (px, square)
		ZOffset = 0.03, -- studs above the face to avoid z-fighting

		-- WaveField events spawned by the local character / ambience
		EnterAmplitude = 0.035,
		EnterSpeed = 9.5,
		EnterWavelength = 4.2,
		EnterDamping = 1.25,
		SwimAmplitude = 0.018,
		SwimSpeed = 7.0,
		SwimWavelength = 3.4,
		SwimDamping = 1.6,
		SwimInterval = 0.65, -- seconds between wake rings while swimming
		SwimRingMaxDepth = 1.6, -- only ring while near the surface
		AmbientEnabled = true,
		AmbientInterval = 3.8, -- seconds between seeded ambient rings
		AmbientAmplitude = 0.012,
		AmbientSpeed = 6.5,
		AmbientWavelength = 5.0,
		AmbientDamping = 1.1,
		AmbientMargin = 0.12, -- fraction of surface kept away from edges
	},

	-- =========================================================================
	-- 9. CUSTOM SWIMMING (local client, root depth vs WaveField.Height)
	-- =========================================================================
	Swimming = {
		Enabled = true,
		EnterDepth = 1.1, -- root below surface by more than this -> swim
		ExitDepth = 0.2, -- root within this of surface -> exit
		SurfaceEscapeDepth = 0.95, -- pressing Space this close to surface exits
		RestDepth = 0.45, -- buoyancy target depth (root below surface)
		Speed = 9.0, -- studs/s horizontal swim speed
		VerticalSpeed = 6.5, -- studs/s swim up/down speed
		BuoyancyStiffness = 3.0, -- 1/s pull toward RestDepth
		MaxRiseSpeed = 5.0,
		MaxSinkSpeed = 2.0,
		HorizontalResponse = 6.0, -- 1/s velocity smoothing
		VerticalResponse = 7.0, -- 1/s velocity smoothing
		ExitImpulse = 15.0, -- studs/s upward hop when exiting via Space
		JumpRequestHoldTime = 0.16, -- seconds JumpRequest counts as "up" (mobile)
		MoveDeadzone = 0.05,
		MaxDeltaTime = 0.1, -- clamp dt spikes
		MaxSurfaceMargin = 1.5, -- studs outside the part bounds where swim still applies
	},

	-- =========================================================================
	-- 10. UNDERWATER LOOK (camera ColorCorrectionEffect + bubble ParticleEmitter)
	-- =========================================================================
	Underwater = {
		-- Bright blue-teal tint, never dark.
		TintColor = Color3.fromRGB(128, 236, 244),
		Brightness = 0.10,
		Contrast = 0.05,
		Saturation = 0.10,
		SurfaceOffset = 0.05, -- camera must be this far below surface

		BubbleRate = 26,
		BubbleLifetimeMin = 1.5,
		BubbleLifetimeMax = 3.0,
		BubbleSize = {
			{ t = 0.0, size = 0.15 },
			{ t = 0.45, size = 0.42 },
			{ t = 0.8, size = 0.5 },
			{ t = 1.0, size = 0.3 },
		},
		BubbleSpeedMin = 0.15,
		BubbleSpeedMax = 0.55,
		BubbleSpreadAngle = Vector2.new(180, 180),
		BubbleRiseAcceleration = 4.2, -- studs/s^2 upward
		BubbleWobbleAcceleration = 0.9, -- studs/s^2 slow horizontal sway
		BubbleWobbleSpeed = 1.6, -- rad/s
		BubbleDrag = 0.8,
		BubbleLightEmission = 0.35,
		BubbleRotSpeedMin = -20,
		BubbleRotSpeedMax = 20,
		BubbleColorStart = Color3.fromRGB(238, 255, 255),
		BubbleColorMid = Color3.fromRGB(200, 250, 250),
		BubbleColorEnd = Color3.fromRGB(170, 242, 246),
		BubbleTransparencyStart = 0.15,
		BubbleTransparencyMid = 0.35,
		BubbleTransparencyEnd = 1.0,

		-- Optional 4x4 flipbook settings (used only when BubbleSpriteId ~= ""
		-- and BubbleSpriteGrid4x4 == true).
		BubbleFlipbookFramerateMin = 8,
		BubbleFlipbookFramerateMax = 12,

		-- Camera-following emitter rig.
		RigSize = Vector3.new(10, 7, 8),
		RigForwardOffset = 3.5,
		RigParkPosition = Vector3.new(0, -500, 0),
	},

	-- =========================================================================
	-- 11. OPTIONAL STORM INTEGRATION (StormWeather under ReplicatedStorage)
	-- =========================================================================
	-- When ReplicatedStorage.OceanShared.OceanWeather exists, WaterClient starts
	-- it (pcall-wrapped) with these options. Set Enabled = false to let a
	-- separate starter own the storm.
	StormIntegration = {
		Enabled = true,
		Preset = "storm",
		Seed = 314159,
		TransitionTime = 3,
		AutoUpdate = true,
		SeaLevel = 0,
		Quality = "medium",
		WaitSeconds = 10, -- how long the spawned task waits for the module
	},

	-- =========================================================================
	-- 12. DEBUG
	-- =========================================================================
	Debug = {
		Enabled = true,
		UpdateInterval = 0.1, -- seconds between PoolDebug attribute writes
	},
}

return WaterConfig
