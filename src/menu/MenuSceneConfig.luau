--!strict
--[[
MenuSceneConfig - single source of truth for the TEMPEST TIDE loading / title 3D set.

Owned by: MenuScene3D (files: src/menu/MenuSceneConfig.luau, MenuSceneBuilder.luau,
MenuSceneController.luau and docs/MENU_SCENE.md).

Contents
- Palette: strict project tokens only (no off-palette colors).
- ORIGIN: isolated world origin. Every layout coordinate below is LOCAL to ORIGIN.
- Board: HeroBoard (16 x 12 stud parchment art in an 18 x 14 stud layered frame) + SurfaceGui
  layout measured against MenuArtAssets' TitleScreenMockup_16x9.png / ParchmentCloseup.png.
- Camera: MapCloseCamera / MenuRevealCamera / MenuLookAt CFrames, FOVs and motion tuning.
- Assets: semantic keys consumed from MenuArtAssets' manifest (+ reused storm texture).
- MenuLightingSpec: snapshot/restore payload for MenuSceneController (builder never touches Lighting).
- Motion: deterministic (Workspace:GetServerTimeNow) flicker / sway / water drift tuning.
]]

export type Palette = {
	Midnight: Color3,
	DeepTeal: Color3,
	DarkWood: Color3,
	SecondaryWood: Color3,
	ParchmentShadow: Color3,
	ParchmentBase: Color3,
	ParchmentHighlight: Color3,
	MainInk: Color3,
	MutedInk: Color3,
	AgedGold: Color3,
	LightAntiqueGold: Color3,
	WarmAmber: Color3,
	CoolMoonTeal: Color3,
}

local Palette: Palette = {
	Midnight = Color3.fromRGB(7, 26, 32), -- #071A20
	DeepTeal = Color3.fromRGB(16, 43, 49), -- #102B31
	DarkWood = Color3.fromRGB(36, 27, 24), -- #241B18
	SecondaryWood = Color3.fromRGB(73, 51, 41), -- #493329
	ParchmentShadow = Color3.fromRGB(143, 124, 91), -- #8F7C5B
	ParchmentBase = Color3.fromRGB(216, 200, 164), -- #D8C8A4
	ParchmentHighlight = Color3.fromRGB(231, 217, 185), -- #E7D9B9
	MainInk = Color3.fromRGB(41, 34, 27), -- #29221B
	MutedInk = Color3.fromRGB(91, 76, 56), -- #5B4C38
	AgedGold = Color3.fromRGB(154, 112, 47), -- #9A702F
	LightAntiqueGold = Color3.fromRGB(214, 179, 108), -- #D6B36C
	WarmAmber = Color3.fromRGB(200, 120, 62), -- #C8783E
	CoolMoonTeal = Color3.fromRGB(102, 139, 149), -- #668B95
}

-- Isolated origin: the set floats far above the y=0 ocean so nothing collides.
local ORIGIN = Vector3.new(0, 3000, 0)

--------------------------------------------------------------------------------
-- HeroBoard geometry
--------------------------------------------------------------------------------
local BOARD_CENTER_LOCAL = Vector3.new(0.8, 12.4, 0.0)
local BOARD_YAW_DEGREES = -11.1 -- square to the reveal camera so the frame is straight
local BOARD_ROLL_DEGREES = 0.0 -- upright 90-degree stand, no crooked lean
local BOARD_PITCH_DEGREES = 0.0

-- Board space: origin at the board centre, front (parchment) side faces -Z.
local BOARD_CF = CFrame.new(ORIGIN + BOARD_CENTER_LOCAL)
	* CFrame.Angles(math.rad(BOARD_PITCH_DEGREES), math.rad(BOARD_YAW_DEGREES), math.rad(BOARD_ROLL_DEGREES))

local ART_WIDTH = 16.0
local ART_HEIGHT = 12.0 -- 4:3, exact aspect of ParchmentBase.png / CartographyOverlay.png (2048x1536)
local FRAME_BORDER = 1.0
local BOARD_WIDTH = ART_WIDTH + FRAME_BORDER * 2 -- 18.0
local BOARD_HEIGHT = ART_HEIGHT + FRAME_BORDER * 2 -- 14.0
local ART_PLANE_Z = -0.30 -- board-local Z of the parchment's visible front face
local ART_CENTER_CF = BOARD_CF * CFrame.new(Vector3.new(0, 0, ART_PLANE_Z))
local ART_CENTER_LOCAL = ART_CENTER_CF.Position - ORIGIN

local SURFACE_PIXELS_W = 1600
local SURFACE_PIXELS_H = 1200
local LOGO_ASPECT = 3600 / 531 -- TEMPEST_TIDE_Logo.png (MenuArtAssets), ~6.78:1

-- Fractions of the 1600x1200 art canvas, measured from TitleScreenMockup_16x9.png:
-- logo spans ~41% of the 16:9 frame = ~69% of the 4:3 art width; emblem sits above it.
-- Vertical budget (art canvas fractions, top -> bottom):
--   emblem: 0.0248 .. 0.1222  (size 0.073 x 0.0973, centred y 0.0735, stays below the 0.02 ink border)
--   gap:    0.0118            (clear separation; logo never covers the compass emblem)
--   logo:   0.1340 .. 0.2560  (height 0.122, width 0.6203, centred y 0.195)
local LOGO_HEIGHT = 0.122
local LOGO_WIDTH = LOGO_HEIGHT * (SURFACE_PIXELS_H / SURFACE_PIXELS_W) * LOGO_ASPECT -- ~0.6203 (9.93 studs on the 16-stud art width)
local LOGO_CENTER = Vector2.new(0.500, 0.195) -- upper-centre, below the emblem; the 2D options start at board y 0.335

local EMBLEM_SIZE = 0.073 -- square in pixels (116.8 px on 1600x1200), slightly smaller compass disc
local EMBLEM_CENTER = Vector2.new(0.500, 0.0735) -- nudged up so the logo clears it

--------------------------------------------------------------------------------
-- Camera markers
--------------------------------------------------------------------------------
-- Close-up: camera sits on the board's front normal, up aligned to the board, so the
-- board reads as a centred, unrotated rectangle matching MenuArtAssets ParchmentCloseup.png
-- (measured there: outer frame x 0.179..0.820, y 0.063..0.906 of the 16:9 frame; logo
-- upper-centre, quiet lower/central route area). Visible height at the art plane = 16.0
-- studs -> the 18 x 14 frame spans 63.3% width x 87.5% height, centred; harbor slivers
-- (lantern post right, hoist/pulley left, ship stern/mizzen right) fill the margins.
local CLOSE_FOV = 35.0
local CLOSE_VISIBLE_HEIGHT = 16.0
local CLOSE_DISTANCE = CLOSE_VISIBLE_HEIGHT / (2 * math.tan(math.rad(CLOSE_FOV * 0.5))) -- 25.3728
local CLOSE_POSITION = ART_CENTER_CF.Position + BOARD_CF.LookVector * CLOSE_DISTANCE
local CLOSE_CF = CFrame.lookAt(CLOSE_POSITION, ART_CENTER_CF.Position, BOARD_CF.UpVector)

-- Reveal: pulled back ~10 studs to a near-frontal harbour view. Board frame spans roughly
-- x 0.27..0.69, y 0.14..0.72 (art x 0.31..0.665, y 0.18..0.68) of the 16:9 frame; ship
-- revealed on the right (x 0.75..0.87), lantern post between board and ship, hoist /
-- hanging cargo / foreground piling cropping the left, lighthouse and easel legs below.
local LOOK_AT_LOCAL = Vector3.new(0.1, 10.6, 0.4)
-- Pulled ~7% closer than the original (6.8, 13.6, -30.5) so the board reads ~7% larger
-- on screen while keeping the same harbour/dock/ship composition and UI overlay alignment.
local REVEAL_POSITION_LOCAL = Vector3.new(6.8, 13.6, -30.5)
local REVEAL_FOV = 44.0
local LOOK_AT_CF = CFrame.new(ORIGIN + LOOK_AT_LOCAL)
local REVEAL_CF = CFrame.lookAt(ORIGIN + REVEAL_POSITION_LOCAL, LOOK_AT_CF.Position)

--------------------------------------------------------------------------------
-- Ship + props anchors shared by builder and docs
--------------------------------------------------------------------------------
local SHIP_CENTER_LOCAL = Vector3.new(-27.0, -3.2, 16.0) -- on the water, moored off the dock's left side
local SHIP_YAW_DEGREES = 155.0 -- ship space: +Z = bow, +Y = up; bow points toward camera / dock
local SHIP_CF = CFrame.new(ORIGIN + SHIP_CENTER_LOCAL) * CFrame.Angles(0, math.rad(SHIP_YAW_DEGREES), 0)
local SHIP_LANTERN_LOCAL = Vector3.new(0, 8.55, -14.6) -- glass centre in ship space (stern lantern)
local WATER_TOP_Y = -3.2
local WATER_CENTER_LOCAL = Vector3.new(0, WATER_TOP_Y - 1.39, 55.0) -- deep textured body plane below the wave troughs
local WATER_SIZE = Vector3.new(360, 0.5, 280)
-- Animated EditableMesh wave surface: mean sits 0.55 studs below the old waterline and the
-- summed wave amplitudes (0.34 + 0.14 + 0.04 = 0.52) keep every crest at or below
-- WATER_TOP_Y while still reading clearly against the dock / ship.
local WATER_WAVE_CENTER_LOCAL = Vector3.new(0, WATER_TOP_Y - 0.55, 55.0)
local WATER_WAVE_GRID = { CellsX = 36, CellsZ = 28 } -- 37 x 29 = 1073 verts, 2016 tris

-- Warm dock lantern (key) hangs from the arm of the post to the board's -X side.
local KEY_LANTERN_LOCAL = Vector3.new(-8.5, 10.2, -2.6)
local KEY_LANTERN_HOOK_LOCAL = Vector3.new(-8.5, 11.32, -2.6) -- sway pivot (under the arm)
local MOON_FILL_LOCAL = Vector3.new(15.5, 21.0, -11.0) -- cool fill from the opposite (camera-side) flank

local MenuSceneConfig = {
	ORIGIN = ORIGIN,
	FolderName = "MenuScene",
	Palette = Palette,

	Budget = {
		MaxParts = 180,
		TargetPartsMin = 80,
		TargetPartsMax = 140,
	},

	Assets = {
		-- Semantic keys read from MenuArtAssets' manifest (assets table parameter).
		ParchmentBase = "menu_parchment_base",
		Cartography = "menu_cartography",
		Logo = "menu_logo",
		Emblem = "menu_emblem",
		FrameOrnament = "menu_frame_ornament",
		-- Optional override for the water overlay texture.
		WaterOverlay = "menu_water_overlay",
		-- Keys documented for completeness; this scene does not consume them.
		NotConsumed = {
			"menu_route_line",
			"menu_compass_marker",
			"menu_loading_seal",
			"menu_button_divider",
			"menu_button_selection",
			"menu_closeup_bg",
			"menu_vignette",
		},
	},
	ReusedTextures = {
		-- Realistic storm-water layers already uploaded for the gameplay ocean:
		-- the earlier caustic shimmer pair plus the current realistic ripple overlay.
		WaterOverlay = "rbxassetid://89785697193816",
		WaterCausticsA = "rbxassetid://121388592486030",
		WaterCausticsB = "rbxassetid://100144539724164",
		WaterDetailV3 = "rbxassetid://103460126307086",
	},

	Board = {
		Center = BOARD_CENTER_LOCAL,
		YawDegrees = BOARD_YAW_DEGREES,
		RollDegrees = BOARD_ROLL_DEGREES,
		PitchDegrees = BOARD_PITCH_DEGREES,
		CFrame = BOARD_CF,
		ArtCFrame = ART_CENTER_CF,
		ArtWidth = ART_WIDTH,
		ArtHeight = ART_HEIGHT,
		ArtPlaneZ = ART_PLANE_Z,
		FrameBorder = FRAME_BORDER,
		Width = BOARD_WIDTH,
		Height = BOARD_HEIGHT,
		BackingDepth = 0.34,
		RailDepth = 0.46,
		RailFrontZ = -0.38, -- front face of the layered rails in board-local Z
		ParchmentThickness = 0.12,
		InnerFilletWidth = 0.12,
		CornerBlockSize = 1.3,
		OuterTrimWidth = 0.25,
		NailDiameter = 0.26,
		NailDepth = 0.10,
		CornerBossDiameter = 0.46,
		CornerBossDepth = 0.14,
		SurfaceCanvas = Vector2.new(SURFACE_PIXELS_W, SURFACE_PIXELS_H),
		PixelsPerStud = 100, -- 16 x 12 studs -> 1600 x 1200 canvas
		SurfaceLightInfluence = 0.25,
	},

	Surface = {
		Logo = {
			Center = LOGO_CENTER,
			Width = LOGO_WIDTH,
			Height = LOGO_HEIGHT,
			Aspect = LOGO_ASPECT,
		},
		Emblem = {
			Center = EMBLEM_CENTER,
			Size = Vector2.new(EMBLEM_SIZE, EMBLEM_SIZE * (SURFACE_PIXELS_W / SURFACE_PIXELS_H)),
		},
		Inset = 0.02, -- fraction of canvas for the inner ink border
		EdgeVignette = { Horizontal = 0.05, Vertical = 0.055 },
		CartographyTransparency = 0.12, -- faded map markings under the logo
		OrnamentSize = Vector2.new(0.15, 0.15 * (SURFACE_PIXELS_W / SURFACE_PIXELS_H)), -- 240x240 px square
		FallbackWordmark = {
			Center = Vector2.new(0.500, 0.195),
			Size = Vector2.new(0.62, 0.120),
			RuleCenterY = 0.276,
			RuleWidth = 0.30,
			SubtitleCenter = Vector2.new(0.500, 0.302),
			SubtitleSize = Vector2.new(0.34, 0.042),
		},
		ZIndex = {
			Root = 1,
			Base = 2,
			FallbackInk = 3,
			Cartography = 4,
			Emblem = 5,
			Logo = 6,
			Border = 7,
			Vignette = 8,
			Ornament = 9,
		},
	},

	Camera = {
		CloseFOV = CLOSE_FOV,
		RevealFOV = REVEAL_FOV,
		CloseVisibleHeight = CLOSE_VISIBLE_HEIGHT,
		CloseDistance = CLOSE_DISTANCE,
		CloseCFrame = CLOSE_CF,
		RevealCFrame = REVEAL_CF,
		LookAtCFrame = LOOK_AT_CF,
		RevealDuration = 3.2, -- seconds, close -> reveal smoothstep
		ReducedMotionDuration = 0.0, -- cut straight to reveal
		GameplayDefaultFOV = 70, -- used only if no camera snapshot / snapshot has no FOV
		Idle = {
			-- Very small "breathing" while parked on close/reveal. Disabled in reduced motion.
			PositionAmplitude = 0.045, -- studs
			YawDegrees = 0.16,
			PitchDegrees = 0.13,
			RollDegrees = 0.07,
			PositionSpeed = 0.31,
			RotationSpeed = 0.34,
		},
	},

	Layout = {
		DeckTopY = 0.0,
		WaterTopY = WATER_TOP_Y,
		Water = {
			CenterLocal = WATER_CENTER_LOCAL,
			Size = WATER_SIZE,
			WaveCenterLocal = WATER_WAVE_CENTER_LOCAL,
			WaveGrid = WATER_WAVE_GRID,
		},
		Ship = {
			CenterLocal = SHIP_CENTER_LOCAL,
			YawDegrees = SHIP_YAW_DEGREES,
			CFrame = SHIP_CF,
			LanternLocal = SHIP_LANTERN_LOCAL,
		},
		KeyLantern = {
			PositionLocal = KEY_LANTERN_LOCAL,
			HookLocal = KEY_LANTERN_HOOK_LOCAL,
			Brightness = 2.7,
			Range = 30,
		},
		ShipLantern = {
			Brightness = 1.3,
			Range = 17,
		},
		MoonFill = {
			PositionLocal = MOON_FILL_LOCAL,
			TargetLocal = ART_CENTER_LOCAL,
			Brightness = 5.2,
			Range = 125,
			Angle = 95,
		},
		-- The moon is rendered natively by the skybox (MenuLightingSpec.Sky.MoonTextureId +
		-- ClockTime/GeographicLatitude); there is no 3D moon part in the scene.
	},

	Motion = {
		Flicker = {
			BaseFrequency = 2.7,
			SecondaryFrequency = 6.1,
			TertiaryFrequency = 11.3,
			PrimaryWeight = 0.6,
			SecondaryWeight = 0.3,
			TertiaryWeight = 0.1,
			KeyPhase = 0.0,
			ShipPhase = 1.9,
			KeyAmplitude = 0.085, -- +/- 8.5% brightness
			ShipAmplitude = 0.11,
		},
		Water = {
			OffsetSpeed = Vector2.new(0.018, 0.011), -- tile offsets per second
			StudsPerTile = Vector2.new(22, 22),
			Transparency = 0.2,
			TextureColor = Palette.CoolMoonTeal,
			-- Animated wave mesh (EditableMesh): values mirror Motion.Water.Waves amplitudes.
			WaveUpdateHz = 30, -- max vertex refresh rate
			Waves = {
				-- Dir = horizontal travel direction (XZ, normalised at runtime), Length in studs,
				-- Amplitude in studs, Speed in studs/sec, Phase in radians.
				{ Dir = Vector2.new(0.92, 0.39), Length = 44.0, Amplitude = 0.48, Speed = 4.3, Phase = 0.0 },
				{ Dir = Vector2.new(-0.36, 0.93), Length = 27.0, Amplitude = 0.22, Speed = 3.5, Phase = 1.7 },
				{ Dir = Vector2.new(0.55, -0.84), Length = 18.0, Amplitude = 0.07, Speed = 2.8, Phase = 4.1 },
			},
		},
		Sway = {
			Flag = { YawDegrees = 10, RollDegrees = 4, Frequency = 0.55, Phase = 0.3 },
			Cargo = { PitchDegrees = 1.9, RollDegrees = 1.2, Frequency = 0.36, Phase = 1.1 },
			DockLantern = { PitchDegrees = 1.5, RollDegrees = 1.1, Frequency = 0.41, Phase = 2.2 },
		},
	},

	-- Applied and restored by MenuSceneController (snapshot/restore). Palette tokens only;
	-- colors are lerps of documented tokens. See docs/MENU_SCENE.md for rationale.
	MenuLightingSpec = {
		Properties = {
			-- Skybox visibility constraint (verified in Studio runtime): Roblox's basic time cycle
			-- fades the Sky faces to black at night (tested black at 0/5.3/5.9/18.35, visible at 12
			-- and 17.4 with this Atmosphere + fog). ClockTime 17.4 / GeographicLatitude 60 keeps the
			-- storm skybox visible with dark storm clouds. Sun direction = (-0.794, 0.126, 0.595)
			-- (low sunset glow at upper-right); SunAngularSize 0 hides the oversized default sun
			-- disc. Moon direction = (0.794, -0.126, 0.595) (below horizon here; moon rises at
			-- ClockTime > 18 where the engine fades the skybox, so the native moon is wired via
			-- Sky.MoonTextureId / MoonAngularSize and appears whenever the engine renders it).
			-- Alternative moon-facing values (skybox faded): ClockTime 5.3 / lat 77.5 ->
			-- moon (-0.578, 0.107, 0.809), ~upper-right at reveal.
			ClockTime = 5.3,
			GeographicLatitude = 65,
			Brightness = 2.25,
			Ambient = Color3.fromRGB(76, 98, 122),
			OutdoorAmbient = Color3.fromRGB(114, 136, 158),
			EnvironmentDiffuseScale = 0.62,
			EnvironmentSpecularScale = 0.28,
			ExposureCompensation = 0.42,
			GlobalShadows = false,
			-- Storm distance haze that still lets the seamless skybox clouds read.
			FogStart = 110,
			FogEnd = 1800,
			FogColor = Color3.fromRGB(44, 62, 84),
		},
		-- Native skybox moon. MenuSceneController.applyLighting reuses the existing Sky (or
		-- creates ONE "MenuStormSky") and sets these, restoring them on restoreLighting().
		-- MenuStormVfx later swaps only the six sky faces on the same Sky instance.
		Sky = {
			MoonTextureId = "rbxassetid://105054372040323", -- assets/sky_moon/StormMoon_1024.png (detailed RGBA lunar disc)
			MoonAngularSize = 2.2, -- cinematic closer moon so maria/crater detail reads
			SunAngularSize = 0, -- hide the oversized default sunset sun disc at ClockTime 17.4
			CelestialBodiesShown = true,
		},
		Effects = {
			Atmosphere = {
				Density = 0.16,
				Offset = 0.08,
				Color = Color3.fromRGB(72, 94, 118),
				Decay = Color3.fromRGB(28, 42, 62),
				Glare = 0.04,
				Haze = 0.8,
				StartDistance = 45,
			},
			BloomEffect = {
				Intensity = 0.7,
				Size = 26,
				Threshold = 1.15,
				Enabled = true,
			},
			ColorCorrectionEffect = {
				Brightness = 0.01,
				Contrast = 0.08,
				Saturation = -0.05,
				TintColor = Color3.new(1, 1, 1):Lerp(Palette.CoolMoonTeal, 0.06),
				Enabled = true,
			},
		},
		DisableEffects = { "SunRaysEffect", "DepthOfFieldEffect" },
	},
}

return MenuSceneConfig
