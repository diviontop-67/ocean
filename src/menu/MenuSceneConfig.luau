--!strict
--[[
MenuSceneConfig - single source of truth for the TEMPEST TIDE loading / title 3D set.

Owned by: MenuScene3D (files: src/menu/MenuSceneConfig.luau, MenuSceneBuilder.luau,
MenuSceneController.luau and docs/MENU_SCENE.md).

Contents
- Palette: strict project tokens only (no off-palette colors).
- ORIGIN: isolated world origin. Every layout coordinate below is LOCAL to ORIGIN.
- Board: HeroBoard uses the ornate frame model cloned from ReplicatedStorage.MenuFrameModel
  (frame.glb, scaled to 19.186 x 14.0 studs, opening 15.526 x 9.567 studs) around a Parchment
  part + SurfaceGui whose art is the wide 2048 x 1262 frame_parchment_wide /
  frame_cartography_wide pair, with the TitleLogo/Emblem placed in the opening's
  upper-centre band.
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

-- Board space: origin at the outer frame centre, front (parchment) side faces -Z.
local BOARD_CF = CFrame.new(ORIGIN + BOARD_CENTER_LOCAL)
	* CFrame.Angles(math.rad(BOARD_PITCH_DEGREES), math.rad(BOARD_YAW_DEGREES), math.rad(BOARD_ROLL_DEGREES))

-- Ornate frame model (ReplicatedStorage.MenuFrameModel, imported from frame.glb).
-- Measured in model space (front face +Z, so the board rotates it 180 deg around Y):
--   bounds  x [-0.500799, 0.500697]  y [-0.365213, 0.365571]  z [-0.062622, 0.063109]
--   opening x [-0.404917, 0.405531]  y [-0.266501, 0.232906]
-- Model units -> studs: keep the outer board height at 14.0 studs so the current
-- vertical UI/camera layout is preserved.
local FRAME_MODEL_SIZE = Vector3.new(1.0014963, 0.7307837, 0.1257309)
local FRAME_SCALE = 14.0 / 0.7307837 -- 19.1575
local BOARD_WIDTH = FRAME_MODEL_SIZE.X * FRAME_SCALE -- 19.186
local BOARD_HEIGHT = FRAME_MODEL_SIZE.Y * FRAME_SCALE -- 14.0
local FRAME_THICKNESS = FRAME_MODEL_SIZE.Z * FRAME_SCALE -- 2.409

-- Opening width/height (model units 0.810448 x 0.499408) and its centre offset in
-- board space after the 180 deg Y rotation (x flips sign; the opening sits lower
-- than the outer centre because the top border is thicker than the bottom).
local ART_WIDTH = 0.810448 * FRAME_SCALE -- 15.526
local ART_HEIGHT = 0.499408 * FRAME_SCALE -- 9.567
local OPENING_CENTER = Vector2.new(-0.000307 * FRAME_SCALE, -0.016797 * FRAME_SCALE) -- (-0.0059, -0.3218)
local ART_PLANE_Z = -0.30 -- board-local Z of the parchment's visible front face
local ART_CENTER_CF = BOARD_CF * CFrame.new(Vector3.new(OPENING_CENTER.X, OPENING_CENTER.Y, ART_PLANE_Z))
local ART_CENTER_LOCAL = ART_CENTER_CF.Position - ORIGIN

-- Ornate frame placement: frame front-most point sits 0.45 studs in front of the
-- parchment plane, so its back spans to +1.66 in board-local Z (easel sits behind).
local FRAME_FRONT_Z = ART_PLANE_Z - 0.45 -- -0.75
local FRAME_CENTER_Z = FRAME_FRONT_Z + 0.063109 * FRAME_SCALE -- 0.459 (model +Z half depth, rotated)
local FRAME_BACK_Z = FRAME_CENTER_Z + 0.062622 * FRAME_SCALE -- 1.659

-- Parchment SurfaceGui: art PNGs are 2048 x 1262 (aspect 1.6228); 100 px/stud over
-- the real opening gives a ~1553 x 957 canvas.
local SURFACE_PIXELS_W = 1553
local SURFACE_PIXELS_H = 957
local LOGO_ASPECT = 3600 / 531 -- TEMPEST_TIDE_Logo.png (MenuArtAssets), ~6.78:1

-- Fractions of the art canvas (top-left origin).
-- Vertical budget for the 9.567-stud-tall opening:
--   emblem: 0.033 .. 0.099  (64 px square, centred y 0.066)
--   gap:    0.020
--   logo:   0.119 .. 0.271  (9.8 studs wide -> 1.4455 tall, 6.78:1 exact box; centred y 0.195)
--   menu options (2D overlay) start at board y 0.40, just below the logo/divider.
local LOGO_WIDTH = 9.8 / ART_WIDTH -- 0.6312
local LOGO_HEIGHT = LOGO_WIDTH * (SURFACE_PIXELS_W / SURFACE_PIXELS_H) / LOGO_ASPECT -- 0.1511
local LOGO_CENTER = Vector2.new(0.500, 0.195)

local EMBLEM_PIXELS = 64
local EMBLEM_SIZE = EMBLEM_PIXELS / SURFACE_PIXELS_W -- 0.0412 wide; * (W/H) = 0.0669 tall
local EMBLEM_CENTER = Vector2.new(0.500, 0.066)

--------------------------------------------------------------------------------
-- Camera markers
--------------------------------------------------------------------------------
-- Close-up: camera sits on the board's front normal, up aligned to the board, so the
-- board reads as a centred, unrotated rectangle. Visible height at the art plane = 16.8
-- studs -> the 19.19 x 14.0 ornate frame spans 64.2% width x 83.3% height, centred on
-- the opening; harbor slivers (lantern post right, hoist/pulley left, ship stern/mizzen
-- right) fill the margins.
local CLOSE_FOV = 35.0
-- 16.8 studs visible height covers the 14.0-stud outer frame (top border is thicker,
-- so the frame sits 0.32 studs above the opening centre) with ~6% top margin.
local CLOSE_VISIBLE_HEIGHT = 16.8
local CLOSE_DISTANCE = CLOSE_VISIBLE_HEIGHT / (2 * math.tan(math.rad(CLOSE_FOV * 0.5))) -- 26.64
local CLOSE_POSITION = ART_CENTER_CF.Position + BOARD_CF.LookVector * CLOSE_DISTANCE
local CLOSE_CF = CFrame.lookAt(CLOSE_POSITION, ART_CENTER_CF.Position, BOARD_CF.UpVector)

-- Reveal: pulled back ~10 studs to a near-frontal harbour view. Board frame spans roughly
-- x 0.265..0.705, y 0.14..0.72 (art x 0.30..0.67, y 0.18..0.68) of the 16:9 frame; ship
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
local SHIP_CENTER_LOCAL = Vector3.new(-38.0, -3.2, 16.0) -- on the water, moored off the dock's right side
-- Ship space: +Z = bow, +Y = up. Camera is at local (6.8, 13.6, -30.5), so yaw
-- 132 keeps the bow mostly toward the reveal camera while swinging the stern to
-- screen right (world -X is screen right from the reveal camera).
local SHIP_YAW_DEGREES = 132.0
local SHIP_CF = CFrame.new(ORIGIN + SHIP_CENTER_LOCAL) * CFrame.Angles(0, math.rad(SHIP_YAW_DEGREES), 0)
local SHIP_LANTERN_LOCAL = Vector3.new(0, 8.55, -14.6) -- glass centre in ship space (stern lantern)
local WATER_TOP_Y = -3.2
local WATER_CENTER_LOCAL = Vector3.new(0, WATER_TOP_Y - 2.65, 55.0) -- deep textured body plane below the wave troughs
local WATER_SIZE = Vector3.new(360, 0.5, 280)
-- Animated EditableMesh wave surface: mean sits at the waterline and the summed wave
-- amplitudes (1.15 + 0.55 + 0.22 + 0.10 = 2.02) keep crests around y = -1.2 (well
-- below the dock deck / underside at y >= -0.85) while troughs reach y = -5.2, still
-- above the body plane's top face at y = -5.6 so no flat sheet clips through.
local WATER_WAVE_CENTER_LOCAL = Vector3.new(0, WATER_TOP_Y, 55.0)
local WATER_WAVE_GRID = { CellsX = 88, CellsZ = 68 } -- 89 x 69 = 6141 verts, ~4.1-stud cells

-- Warm dock lantern (key) hangs from the arm of the post to the board's -X side.
local KEY_LANTERN_LOCAL = Vector3.new(-8.5, 10.2, -2.6)
local KEY_LANTERN_HOOK_LOCAL = Vector3.new(-8.5, 11.32, -2.6) -- sway pivot (under the arm)
local MOON_FILL_LOCAL = Vector3.new(15.5, 21.0, -11.0) -- cool fill from the opposite (camera-side) flank

-- User-supplied Tripo title-menu wooden pier (ReplicatedStorage.MenuPierModel,
-- imported from titlemenuwoodenpier.zip / titlemenuwoodenpier.glb; Model asset
-- 114067308603493).  Original glTF mesh bounds 0.48472 x 0.70667 x 1.0 (Y up,
-- long axis Z); deck plank top sits at normalized height 0.328 from the bottom,
-- lantern hangs near model (-0.11, 0.585, +0.31 Blender Y).  Rotated 90 deg so
-- the long axis runs along world X; scaled 38x (deck ~33.3 x 18.0 studs, lantern
-- post ~14.4 studs above the y=0 deck) to replace the old procedural dock.
local PIER_MODEL_NAME = "MenuPierModel"
local PIER_ORIGINAL_SIZE = Vector3.new(0.4847179, 0.7066695, 1.0)
local PIER_SCALE = 38.0
local PIER_YAW_DEGREES = 90
local PIER_DECK_HEIGHT_NORM = 0.328
local PIER_CENTER_Y = (PIER_ORIGINAL_SIZE.Y * 0.5 - PIER_DECK_HEIGHT_NORM) * PIER_SCALE
local PIER_CENTER_LOCAL = Vector3.new(2.0, PIER_CENTER_Y, 2.0)
-- Exact Roblox-space lantern-cage centroid measured from the imported mesh
-- (imported local offset (+0.1074, +0.2917, +0.3055) * 38, rotated by the
-- pier's +90 deg yaw around its centre).
local PIER_LANTERN_LOCAL = Vector3.new(13.69, 11.26, -2.05)

-- Second copy of the same Tripo pier placed to the left of the main pier
-- (screen-left = +X), rotated vertically (long axis along Z; yaw 0). The user's
-- hut.glb sits on top of this pier. The lighthouse has been removed from the
-- scene by request (source GLB/template kept for later use).
local PIER2_CENTER_LOCAL = Vector3.new(27.8, PIER_CENTER_Y, 9.5)
local PIER2_YAW_DEGREES = 0
-- Same imported-mesh lantern offset with yaw 0: centre + (+4.05, +10.30, +11.69).
local PIER2_LANTERN_LOCAL = Vector3.new(31.85, 11.26, 21.19)
local HUT_MODEL_NAME = "MenuHutModel"
local HUT_ORIGINAL_SIZE = Vector3.new(1.0, 0.5415809, 0.8806378)
local HUT_SCALE = 30.0
local HUT_CENTER_LOCAL = Vector3.new(27.8, HUT_ORIGINAL_SIZE.Y * 0.5 * HUT_SCALE, 12.2)
local HUT_YAW_DEGREES = 55.0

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
		OpeningCenter = OPENING_CENTER, -- board-plane offset of the opening centre (x, y) from the outer frame centre
		Width = BOARD_WIDTH,
		Height = BOARD_HEIGHT,
		-- Ornate frame template + placement (cloned from ReplicatedStorage.MenuFrameModel).
		FrameModelName = "MenuFrameModel",
		FrameModelSize = FRAME_MODEL_SIZE,
		FrameScale = FRAME_SCALE,
		FrameThickness = FRAME_THICKNESS,
		FrameCenterZ = FRAME_CENTER_Z,
		FrameFrontZ = FRAME_FRONT_Z,
		FrameBackZ = FRAME_BACK_Z,
		BackingDepth = 0.30,
		ParchmentThickness = 0.12,
		SurfaceCanvas = Vector2.new(SURFACE_PIXELS_W, SURFACE_PIXELS_H),
		PixelsPerStud = 100, -- 15.526 x 9.567 studs -> ~1553 x 957 canvas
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
		Inset = 0.022, -- fraction of canvas for the inner ink border
		EdgeVignette = { Horizontal = 0.045, Vertical = 0.052 },
		CartographyTransparency = 0.12, -- faded map markings under the logo
		OrnamentSize = Vector2.new(0.09, 0.09 * (SURFACE_PIXELS_W / SURFACE_PIXELS_H)), -- ~140x140 px square
		FallbackWordmark = {
			Center = Vector2.new(0.500, 0.195),
			Size = Vector2.new(0.62, 0.151),
			RuleCenterY = 0.287,
			RuleWidth = 0.30,
			SubtitleCenter = Vector2.new(0.500, 0.315),
			SubtitleSize = Vector2.new(0.34, 0.048),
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
		-- New wooden Tripo sailing ship (ReplicatedStorage.MenuShipModel, 56-stud
		-- source scaled to 0.78 for the title harbor; visual bow is +Z on the
		-- Roblox mesh, so Yaw 132 = SHIP_YAW_DEGREES keeps the bow mostly toward
		-- the camera/dock with the stern swung to screen right. CenterLocal.Y
		-- puts the hull waterline on WATER_TOP_Y; controller adds live wave
		-- heave/tilt.
		-- ColorMap is the contrast-corrected base color (2d image asset); the
		-- imported normal/roughness/metal maps were failing to render on the
		-- cloned hull SurfaceAppearance, so they are cleared explicitly.
		ShipModel = {
			ModelName = "MenuShipModel",
			Scale = 0.78,
			YawDegrees = SHIP_YAW_DEGREES,
			CenterLocal = Vector3.new(-38.0, 8.38, 23.0),
			TintColor = Color3.fromRGB(236, 234, 230),
			ColorMap = "rbxassetid://117194370379758",
			ClearDetailMaps = true,
		},
		-- V1.2 hero art only. Existing board, camera, water, pier transforms,
		-- palette and old ship/hut remain byte-for-byte unchanged above/below.
		OverhaulHeroes = {
			Guppy = { ModelName = "MenuGuppyModel", CenterXZ = Vector3.new(-38,0,23), BottomY = WATER_TOP_Y - 2.0, TargetSize = Vector3.new(27,14,17), YawDegrees = 42 },
			Aquarium = { ModelName = "MenuAquariumModel", CenterXZ = Vector3.new(HUT_CENTER_LOCAL.X,0,HUT_CENTER_LOCAL.Z), BottomY = 0, TargetSize = Vector3.new(22,14,14), YawDegrees = HUT_YAW_DEGREES },
		},
		Pier = {
			ModelName = PIER_MODEL_NAME,
			OriginalSize = PIER_ORIGINAL_SIZE,
			Scale = PIER_SCALE,
			YawDegrees = PIER_YAW_DEGREES,
			CenterLocal = PIER_CENTER_LOCAL,
			LanternLocal = PIER_LANTERN_LOCAL,
			UseModelLantern = true,
			-- Darker warm timber: multiplies the Tripo ColorMap so the pier
			-- sits in warm lantern light instead of washing out pale grey.
			TintColor = Color3.fromRGB(145, 120, 98),
		},
		Pier2 = {
			ModelName = PIER_MODEL_NAME,
			OriginalSize = PIER_ORIGINAL_SIZE,
			Scale = PIER_SCALE,
			YawDegrees = PIER2_YAW_DEGREES,
			CenterLocal = PIER2_CENTER_LOCAL,
			LanternLocal = PIER2_LANTERN_LOCAL,
			TintColor = Color3.fromRGB(145, 120, 98),
			LightColor = Color3.fromRGB(255, 214, 172),
			LightBrightness = 0.95,
			LightRange = 22,
		},
		Hut = {
			ModelName = HUT_MODEL_NAME,
			OriginalSize = HUT_ORIGINAL_SIZE,
			Scale = HUT_SCALE,
			YawDegrees = HUT_YAW_DEGREES,
			CenterLocal = HUT_CENTER_LOCAL,
			-- Cool-neutral multiply knocks back the Tripo hut's intense orange
			-- roof/wall tones while keeping the warm pier lantern readable.
			TintColor = Color3.fromRGB(190, 199, 210),
		},
		KeyLantern = {
			PositionLocal = KEY_LANTERN_LOCAL,
			HookLocal = KEY_LANTERN_HOOK_LOCAL,
			Color = Color3.fromRGB(255, 178, 96),
			Brightness = 1.55,
			Range = 26,
		},
		ShipLantern = {
			Brightness = 1.5,
			Range = 19,
		},
		MoonFill = {
			PositionLocal = MOON_FILL_LOCAL,
			TargetLocal = ART_CENTER_LOCAL,
			Brightness = 3.8,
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
			-- 45 Hz keeps crests smooth at 60 fps (bucket-driven, server-time derived).
			WaveUpdateHz = 45, -- max vertex refresh rate
			-- Wave mesh appearance: dark slate/storm-teal body with restrained crest tint so
			-- the deformation reads under cloud/moon light without glowing cyan.
			WaveTransparency = 0.22,
			WaveReflectance = 0.16,
			WaveTroughColor = Color3.fromRGB(8, 22, 34), -- submerged trough (Midnight/DeepTeal)
			WaveCrestColor = Color3.fromRGB(26, 62, 82), -- lit storm-teal crest
			WaveHighlightColor = Color3.fromRGB(44, 82, 96), -- restrained cool sheen on top crests
			-- Wave-following caustic outline overlay (MenuWaterCaustics MeshPart with a legacy
			-- Texture child; the base part is Transparency=1 so only the Texture renders).
			CausticTileStuds = 44, -- Texture StudsPerTile, ~1.4 repeats across visible harbor
			CausticScrollSpeed = Vector2.new(0.045, -0.028), -- tile offsets per second
			CausticUpdateHz = 12, -- offset refresh rate (slow drift, cheap)
			CausticLift = 0.06, -- studs above the wave mesh to avoid z-fighting
			CausticTransparency = 0.26, -- Texture.Transparency: subtle pale outlines, not neon
			CausticColor = Color3.fromRGB(205, 222, 232), -- pale cool silver-white
			Waves = {
				-- Dir = horizontal travel direction (XZ, normalised at runtime), Length in studs,
				-- Amplitude in studs, Speed in studs/sec, Phase in radians. Sum of amplitudes
				-- (2.02) must stay under the crest / trough clearance documented at WATER_WAVE_*.
				-- Wavelengths >= ~15 studs resolve against the ~4.1-stud grid cells.
				{ Dir = Vector2.new(0.92, 0.39), Length = 68.0, Amplitude = 1.15, Speed = 10.5, Phase = 0.0 },
				{ Dir = Vector2.new(-0.36, 0.93), Length = 38.0, Amplitude = 0.55, Speed = 8.0, Phase = 1.7 },
				{ Dir = Vector2.new(0.55, -0.84), Length = 23.0, Amplitude = 0.22, Speed = 6.0, Phase = 4.1 },
				{ Dir = Vector2.new(-0.78, -0.62), Length = 15.0, Amplitude = 0.10, Speed = 4.8, Phase = 2.6 },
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
			-- Plain gradient storm backdrop (no painted sky clouds) no longer
			-- supplies the old bright skybox environment light, so lift the
			-- title-scene fill/exposure to keep the harbor, ship and board
			-- readable under the dark open sky (clouds come from CloudCards).
			-- Kept a little lower than the first pass so the dark timber pier
			-- stays moody under the warm lantern instead of washing out.
			Brightness = 2.75,
			Ambient = Color3.fromRGB(96, 116, 136),
			OutdoorAmbient = Color3.fromRGB(134, 152, 168),
			EnvironmentDiffuseScale = 0.95,
			EnvironmentSpecularScale = 0.45,
			ExposureCompensation = 0.55,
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
			MoonAngularSize = 2.6, -- cinematic closer moon so maria/crater detail reads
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
				Intensity = 1.05,
				Size = 32,
				Threshold = 0.95,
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
