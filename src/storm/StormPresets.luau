--!strict
--[[
	StormPresets
	Data-only preset table for StormWeather. No services, no side effects.

	Palette anchors (must stay in sync with docs/STORM_DESIGN.md):
	  cloud shadows   #111D30, #1C2B40 (deep charcoal navy)
	  cloud mids      #35485F .. #52677D (slate grey-blue, palette band 3 = #3D5068)
	  cloud highlights #91A9BE .. #C2D2DF (cold silver-blue rims)
	  cloud openings  #DCEAF3 (pale grey-white gaps)
	  rain            near #C6CAD0, mid #B0B6BE, far sheet #8A8B8B,
	                  splash #DCDFE0, mist #B2B6BA, curtain card #767A7E
	                  (all neutral cool grey; preset colors compensate the blue
	                  tint baked into rain_streak/rain_sheet/rain_splash RGB and
	                  LightInfluence > 0.8 lets the scene light them neutrally)
	  water           light cyan #8FD3FF, mid blue #3D8BFF, deep blue #1F5FD0,
	                  deepest navy #0A2A78, turquoise #4FD9E0, foam #F4FBFF

	Direction (2026-12 storm-sky rework): a REALISTIC oppressive grey-blue
	storm — seamless skybox storm cloud bands (see StormSkyConfig.SkyFaces)
	over a heavy Atmosphere/fog haze, plus near/far rain-curtain shafts whose
	horizon dissolves into haze. Storm lighting is dark but detailed (ambient
	lift, no flat black), cold and desaturated, with near-invisible baseline
	bloom, no sun rays/stars/sun disc and heavy fog; calm stays a bright blue
	day, overcast a lighter grey-blue deck. Coverage is 0.84 in storm / 0.72
	overcast. StormWeatherDirector stage mapping: Lull -> calm (the calm preset
	is reachable through the Lull stage), StormBuilding/EyeRelief -> overcast
	(EyeRelief is a storm lull with lingering long swell, so it never becomes
	clear calm), FullStorm/Squall/Extreme -> storm. Preset numeric values below
	are the approved Rev3 36.2/37.3 values and stay unchanged.

	Rain is layered (near streaks / mid streaks / far sheet sprites) plus flat
	splash rings, low mist, and rain-curtain cards. StormWeather cycles rain
	deterministically on server time: wet 60-120 s -> 12-18 s fade -> dry
	150-240 s -> 10-18 s ramp, scaling these preset rates by the cycle factor.
	Every layer's rate is capped per emitter inside StormWeather (engine limit
	400/s desktop, ~100/s mobile; quality tiers scale the rates further).
	`bands` are the five cloud bands; distant horizon shades and canopy shades
	are derived in code from these bands so preset blending only has to
	interpolate one palette.
]]

export type PresetName = "calm" | "overcast" | "storm"

export type CloudPreset = {
	coverage: number, -- 0..1, gates which cloud cards/lobes are visible
	bands: { Color3 }, -- 5 bands: [1] deep shadow .. [5] pale opening/highlight
	cardTint: Color3, -- multiplicative tint on painted cloud card textures (neutral grey-blue, raised toward white during flashes)
	driftSpeed: number, -- multiplier on bank angular drift
	breathAmplitude: number, -- studs of vertical breathing
	breathSpeed: number, -- radians/sec of breathing cycle
}

export type LightingPreset = {
	clockTime: number,
	brightness: number,
	exposureCompensation: number,
	ambient: Color3,
	outdoorAmbient: Color3,
	colorShiftTop: Color3,
	colorShiftBottom: Color3,
	environmentDiffuseScale: number,
	environmentSpecularScale: number,
	shadowSoftness: number,
	globalShadows: boolean,
	-- Legacy Lighting.FogStart/FogEnd/FogColor removed: far fog is owned by the
	-- single Atmosphere profile in StormWeatherDirector (Atmosphere hides legacy fog).
}

export type AtmospherePreset = {
	density: number,
	offset: number,
	color: Color3,
	decay: Color3,
	glare: number,
	haze: number,
	startDistance: number,
}

export type BloomPreset = {
	intensity: number,
	size: number,
	threshold: number,
}

export type ColorCorrectionPreset = {
	brightness: number,
	contrast: number,
	saturation: number,
	tint: Color3,
}

export type SunRaysPreset = {
	enabled: boolean,
	intensity: number,
	spread: number,
}

export type DepthOfFieldPreset = {
	enabled: boolean,
	farIntensity: number,
	focusDistance: number,
	inFocusRadius: number,
	nearIntensity: number,
}

export type SkyPreset = {
	starCount: number,
	celestialBodiesShown: boolean,
	sunAngularSize: number,
	moonAngularSize: number,
}

export type WindPreset = {
	direction: Vector3, -- horizontal unit vector, direction the wind blows toward
	speed: number, -- studs/sec at the base gust level
	storminess: number, -- 0..1 hint for ocean/wave systems
	gustAmplitude: number, -- 0..1 relative gust swing around speed
}

export type RainPreset = {
	-- near layer: fast, long thin streaks around the camera
	rate: number, -- particles/sec (capped per emitter by quality tier)
	speed: number, -- studs/sec along the fall direction
	lifetimeMin: number,
	lifetimeMax: number,
	size: number, -- near streak base size (width before negative Squash)
	squash: number, -- negative: shrinks width and stretches along velocity (VelocityParallel)
	transparency: number, -- 0 opaque .. 1 invisible, for the streak body
	color: Color3,
	-- mid layer: smaller, denser, fainter streaks further out
	midRate: number,
	midSpeed: number,
	midLifetimeMin: number,
	midLifetimeMax: number,
	midSize: number,
	midSquash: number,
	midTransparency: number,
	midColor: Color3,
	-- far layer: multi-streak rain curtain sprites (rain_sheet.png) at distance
	farRate: number,
	farSpeed: number,
	farLifetimeMin: number,
	farLifetimeMax: number,
	farSize: number, -- sprite card size in studs when rainFar texture is supplied
	farTransparency: number,
	farColor: Color3,
	-- shared
	spreadDegrees: number,
	slant: number, -- horizontal studs per vertical stud of fall
	-- sea-surface splash rings (flat discs via VelocityPerpendicular)
	splashRate: number, -- total particles/sec across the 4 pooled splash pads
	splashLifetimeMin: number,
	splashLifetimeMax: number,
	splashSize: number, -- peak ring diameter in studs
	splashTransparency: number,
	splashColor: Color3,
	-- low drifting mist low over the water (optional layer)
	mistRate: number,
	mistSize: number,
	mistTransparency: number,
	mistColor: Color3,
}

export type LightningPreset = {
	enabled: boolean,
	minGap: number, -- seconds between scheduled main strikes
	maxGap: number,
	sheetChance: number, -- 0..1 chance to insert a distant sheet flash between strikes
	energy: number, -- scales bolt flash + beam intensity
	sheetEnergy: number, -- scales sheet flash brightness
	branchesMin: number,
	branchesMax: number,
	boltDistanceMin: number, -- studs from camera along chosen direction
	boltDistanceMax: number,
	boltAngleJitterDeg: number, -- max yaw offset from camera look direction
}

export type OceanPreset = {
	tint: Color3, -- hint colour for the ocean tint response
	tintStrength: number,
	foamBoost: number,
	waveBoost: number,
}

export type Preset = {
	name: PresetName,
	label: string,
	cloud: CloudPreset,
	lighting: LightingPreset,
	atmosphere: AtmospherePreset,
	bloom: BloomPreset,
	colorCorrection: ColorCorrectionPreset,
	sunRays: SunRaysPreset,
	depthOfField: DepthOfFieldPreset,
	sky: SkyPreset,
	wind: WindPreset,
	rain: RainPreset,
	lightning: LightningPreset,
	ocean: OceanPreset,
}

export type PresetsMap = {
	calm: Preset,
	overcast: Preset,
	storm: Preset,
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local presets: PresetsMap = {
	calm = {
		name = "calm",
		label = "Calm Break",
		cloud = {
			coverage = 0.42,
			bands = {
				rgb(74, 95, 120), -- #4A5F78 cool slate shadow
				rgb(108, 130, 153), -- #6C8299 grey-blue base
				rgb(156, 176, 194), -- #9CB0C2 mid slate
				rgb(198, 213, 225), -- #C6D5E1 cold silver highlight
				rgb(236, 243, 248), -- #ECF3F8 pale opening
			},
			cardTint = rgb(240, 243, 246), -- #F0F3F6: neutral light cards after the storm
			driftSpeed = 0.55,
			breathAmplitude = 1.1,
			breathSpeed = 0.28,
		},
		lighting = {
			clockTime = 14.0,
			brightness = 2.15,
			exposureCompensation = 0.0,
			ambient = rgb(122, 143, 163), -- #7A8FA3
			outdoorAmbient = rgb(178, 196, 210), -- #B2C4D2
			colorShiftTop = rgb(218, 230, 240), -- #DAE6F0
			colorShiftBottom = rgb(45, 67, 87), -- #2D4357
			environmentDiffuseScale = 0.48,
			environmentSpecularScale = 0.62,
			shadowSoftness = 0.24,
			globalShadows = true,
		},
		atmosphere = {
			-- Guide Lull profile (WeatherDirector is authoritative for Atmosphere).
			density = 0.09,
			offset = 0.22,
			color = rgb(112, 122, 130),
			decay = rgb(54, 63, 72),
			glare = 0,
			haze = 0.65,
			startDistance = 360,
		},
		bloom = {
			intensity = 0.12,
			size = 18,
			threshold = 1.70,
		},
		colorCorrection = {
			brightness = 0.01,
			contrast = 0.05,
			saturation = -0.02,
			tint = rgb(236, 243, 248), -- #ECF3F8
		},
		sunRays = {
			enabled = true,
			intensity = 0.02,
			spread = 0.95,
		},
		depthOfField = {
			enabled = false,
			farIntensity = 0.0,
			focusDistance = 120,
			inFocusRadius = 200,
			nearIntensity = 0.0,
		},
		sky = {
			starCount = 0,
			celestialBodiesShown = false,
			sunAngularSize = 0,
			moonAngularSize = 0,
		},
		wind = {
			direction = Vector3.new(22, 0, -10).Unit, -- aligned with WeatherDirector GlobalWind
			speed = 10,
			storminess = 18 / 100,
			gustAmplitude = 0.12,
		},
		rain = {
			rate = 0,
			speed = 155,
			lifetimeMin = 0.40,
			lifetimeMax = 0.52,
			size = 0.38,
			squash = -6.2,
			transparency = 0.72,
			color = rgb(214, 220, 226), -- renders neutral cool grey (~#C4C9D0)
			midRate = 0,
			midSpeed = 150,
			midLifetimeMin = 0.46,
			midLifetimeMax = 0.60,
			midSize = 0.32,
			midSquash = -6.4,
			midTransparency = 0.78,
			midColor = rgb(188, 196, 204), -- renders neutral (~#B0B6BE)
			farRate = 0,
			farSpeed = 145,
			farLifetimeMin = 0.55,
			farLifetimeMax = 0.70,
			farSize = 11,
			farTransparency = 0.88,
			farColor = rgb(208, 214, 220), -- renders neutral grey (~#8A8B8B)
			spreadDegrees = 1.4,
			slant = 0.14,
			splashRate = 0,
			splashLifetimeMin = 0.34,
			splashLifetimeMax = 0.46,
			splashSize = 0.85,
			splashTransparency = 0.58,
			splashColor = rgb(226, 234, 240), -- renders neutral (~#DCDFE0)
			mistRate = 0,
			mistSize = 8,
			mistTransparency = 0.95,
			mistColor = rgb(178, 182, 186), -- neutral grey, no blue cast
		},
		lightning = {
			enabled = false,
			minGap = 38,
			maxGap = 70,
			sheetChance = 0.30,
			energy = 0.75,
			sheetEnergy = 0.50,
			branchesMin = 2,
			branchesMax = 3,
			boltDistanceMin = 320,
			boltDistanceMax = 640,
			boltAngleJitterDeg = 40,
		},
		ocean = {
			tint = rgb(164, 184, 197),
			tintStrength = 0.035,
			foamBoost = 0.90,
			waveBoost = 0.82,
		},
	},

	overcast = {
		name = "overcast",
		label = "Heavy Overcast",
		cloud = {
			coverage = 0.72,
			bands = {
				rgb(26, 39, 55), -- #1A2737 cold shadow
				rgb(44, 61, 82), -- #2C3D52 base
				rgb(82, 102, 124), -- #52667C slate mid
				rgb(148, 168, 187), -- #94A8BB cold highlight
				rgb(212, 224, 234), -- #D4E0EA pale opening
			},
			cardTint = rgb(222, 227, 232), -- #DEE3E8 neutral grey-blue
			driftSpeed = 0.80,
			breathAmplitude = 1.9,
			breathSpeed = 0.36,
		},
		lighting = {
			clockTime = 15.2,
			brightness = 1.80,
			exposureCompensation = -0.02,
			ambient = rgb(62, 75, 89), -- #3E4B59
			outdoorAmbient = rgb(102, 118, 133), -- #667685
			colorShiftTop = rgb(140, 154, 168), -- #8C9AA8
			colorShiftBottom = rgb(28, 40, 52), -- #1C2834
			environmentDiffuseScale = 0.30,
			environmentSpecularScale = 0.36,
			shadowSoftness = 0.30,
			globalShadows = true,
		},
		atmosphere = {
			-- Guide storm-building profile (WeatherDirector is authoritative for Atmosphere).
			density = 0.11,
			offset = 0.22,
			color = rgb(108, 119, 128),
			decay = rgb(51, 60, 70),
			glare = 0,
			haze = 0.82,
			startDistance = 320,
		},
		bloom = {
			intensity = 0.045,
			size = 18,
			threshold = 2.20,
		},
		colorCorrection = {
			brightness = 0.0,
			contrast = 0.10,
			saturation = -0.07,
			tint = rgb(234, 239, 243), -- #EAEFF3
		},
		sunRays = {
			enabled = false,
			intensity = 0.0,
			spread = 0.90,
		},
		depthOfField = {
			enabled = false,
			farIntensity = 0.0,
			focusDistance = 100,
			inFocusRadius = 180,
			nearIntensity = 0.0,
		},
		sky = {
			starCount = 0,
			celestialBodiesShown = false,
			sunAngularSize = 0,
			moonAngularSize = 0,
		},
		wind = {
			-- Aligned with WeatherDirector GlobalWind (22, 0, -10).
			direction = Vector3.new(22, 0, -10).Unit,
			speed = 20,
			storminess = 0.52,
			gustAmplitude = 0.26,
		},
		rain = {
			rate = 90,
			speed = 172,
			lifetimeMin = 0.36,
			lifetimeMax = 0.50,
			size = 0.40,
			squash = -6.4,
			transparency = 0.66,
			color = rgb(214, 220, 226), -- neutral cool grey after texture multiply
			midRate = 140,
			midSpeed = 166,
			midLifetimeMin = 0.44,
			midLifetimeMax = 0.58,
			midSize = 0.34,
			midSquash = -6.6,
			midTransparency = 0.72,
			midColor = rgb(188, 196, 204),
			farRate = 50,
			farSpeed = 155,
			farLifetimeMin = 0.54,
			farLifetimeMax = 0.68,
			farSize = 12,
			farTransparency = 0.86,
			farColor = rgb(208, 214, 220),
			spreadDegrees = 1.2,
			slant = 0.26,
			splashRate = 16,
			splashLifetimeMin = 0.34,
			splashLifetimeMax = 0.46,
			splashSize = 0.9,
			splashTransparency = 0.52,
			splashColor = rgb(226, 234, 240),
			mistRate = 4,
			mistSize = 15,
			mistTransparency = 0.92,
			mistColor = rgb(178, 182, 186),
		},
		lightning = {
			enabled = true,
			minGap = 26,
			maxGap = 50,
			sheetChance = 0.72,
			energy = 0.84,
			sheetEnergy = 0.78,
			branchesMin = 2,
			branchesMax = 3,
			boltDistanceMin = 310,
			boltDistanceMax = 650,
			boltAngleJitterDeg = 48,
		},
		ocean = {
			tint = rgb(151, 169, 181),
			tintStrength = 0.025,
			foamBoost = 1.15,
			waveBoost = 1.15,
		},
	},

	-- Storm: oppressive dark cold blue-grey composition. Skybox-only mode:
	-- clouds come from StormSkyConfig.SkyFaces + Atmosphere/fog (no painted
	-- cloud cards). Lighting is dark but readable (near ship/waves/HUD still
	-- visible), stronger contrast, lower exposure and darker ambient/cloud
	-- bases; the horizon dissolves into heavy cold grey-slate fog and
	-- Atmosphere haze, sun/stars are off, and baseline bloom is near-invisible
	-- (strikes lift it). Rain is layered near/mid/far streaks + splashes + two
	-- mist layers; numbers here are pre-quality-cap rates.
	-- Lightning is irregular: regular visible cloud-to-sea strikes (3-7.5 s
	-- main gaps in StormLightningServer) plus sheet/cloud-to-cloud flashes.
	storm = {
		name = "storm",
		label = "Full Storm",
		cloud = {
			coverage = 0.84,
			bands = {
				rgb(6, 11, 18), -- #060B12 near-black storm shadow
				rgb(15, 24, 36), -- #0F1824 dark blue-grey base / cloud volume
				rgb(38, 52, 70), -- #263446 slate mid-tone
				rgb(104, 124, 146), -- #687C92 cold silver upper highlight
				rgb(164, 180, 196), -- #A4B4C4 pale grey rims / openings
			},
			cardTint = rgb(184, 194, 206), -- #B8C2CE cool grey-blue, darker hostile deck
			driftSpeed = 1.0,
			breathAmplitude = 2.8,
			breathSpeed = 0.46,
		},
		lighting = {
			clockTime = 16.2, -- neutral diffuse late-afternoon storm light; no sun disc
			-- Dark hostile storm that stays readable against the plain open sky:
			-- dimmer than the old bright pass, but not pitch black.
			brightness = 1.75,
			exposureCompensation = -0.10,
			ambient = rgb(34, 42, 52), -- #222A34 deep neutral storm fill
			outdoorAmbient = rgb(55, 67, 80), -- #374350
			colorShiftTop = rgb(103, 114, 125), -- #67727D muted cold sky fill
			colorShiftBottom = rgb(17, 25, 35), -- #111923 deep ocean bounce
			environmentDiffuseScale = 0.22,
			environmentSpecularScale = 0.46,
			shadowSoftness = 0.36,
			globalShadows = true,
		},
		atmosphere = {
			-- Cold fog/haze profile (WeatherDirector is authoritative).
			density = 0.14,
			offset = 0.22,
			color = rgb(132, 141, 150),
			decay = rgb(64, 73, 84),
			glare = 0.02,
			haze = 0.95,
			startDistance = 260,
		},
		bloom = {
			intensity = 0.025, -- near-invisible baseline; lightning lifts it
			size = 18,
			threshold = 2.80,
		},
		colorCorrection = {
			brightness = -0.01,
			contrast = 0.13, -- hostile contrast without crushing shadows to black
			saturation = -0.18, -- restrained desaturated storm grade
			tint = rgb(229, 235, 240), -- #E5EBF0 cold silver-neutral grade
		},
		sunRays = {
			enabled = false, -- no visible sun shafts in the storm
			intensity = 0.0,
			spread = 0.70,
		},
		depthOfField = {
			enabled = false,
			farIntensity = 0.0,
			focusDistance = 80,
			inFocusRadius = 160,
			nearIntensity = 0.0,
		},
		sky = {
			starCount = 0,
			celestialBodiesShown = false,
			sunAngularSize = 0,
			moonAngularSize = 0,
		},
		wind = {
			-- Aligned with StormWeatherDirector GlobalWind (22, 0, -10): drives
			-- rain, sheets, curtains and the StormSkyMotion wind clock.
			direction = Vector3.new(22, 0, -10).Unit,
			speed = 30,
			storminess = 0.92,
			gustAmplitude = 0.38,
		},
		rain = {
			rate = 200,
			speed = 200,
			lifetimeMin = 0.34,
			lifetimeMax = 0.48,
			size = 0.44,
			squash = -6.5,
			transparency = 0.60,
			color = rgb(214, 220, 226), -- neutral cool grey after texture multiply
			midRate = 280,
			midSpeed = 190,
			midLifetimeMin = 0.44,
			midLifetimeMax = 0.58,
			midSize = 0.38,
			midSquash = -6.6,
			midTransparency = 0.68,
			midColor = rgb(188, 196, 204),
			farRate = 140,
			farSpeed = 175,
			farLifetimeMin = 0.55,
			farLifetimeMax = 0.72,
			farSize = 14,
			farTransparency = 0.78,
			farColor = rgb(208, 214, 220),
			spreadDegrees = 1.0,
			slant = 0.34,
			splashRate = 44,
			splashLifetimeMin = 0.36,
			splashLifetimeMax = 0.52,
			splashSize = 1.15,
			splashTransparency = 0.42,
			splashColor = rgb(226, 234, 240),
			mistRate = 12, -- far haze mist (+ 1.5x near gust-driven mist emitter)
			mistSize = 20,
			mistTransparency = 0.90,
			mistColor = rgb(178, 182, 186),
		},
		lightning = {
			enabled = true,
			minGap = 3.0, -- irregular: regular visible strikes + sheet flashes
			maxGap = 7.5,
			sheetChance = 0.34, -- in-cloud sheet flashes between visible bolts
			energy = 1.0,
			sheetEnergy = 0.90,
			branchesMin = 2,
			branchesMax = 4,
			boltDistanceMin = 280,
			boltDistanceMax = 680,
			boltAngleJitterDeg = 56,
		},
		ocean = {
			tint = rgb(133, 151, 163),
			tintStrength = 0.015,
			foamBoost = 1.50,
			waveBoost = 1.35,
		},
	},
}

local defaultPreset: PresetName = "storm"
local order: { PresetName } = { "calm", "overcast", "storm" }

-- Timing/rarity data for the StormWeatherDirector squall-front prelude and
-- rare EyeRelief calm event. Data-only; the director owns all runtime state.
local frontTimeline = {
	WarningEnd = 0.30, -- progress fraction: warning -> wind shift
	WindShiftEnd = 0.72, -- progress fraction: wind shift -> arrival (storm hits)
	DefaultDuration = 16,
	MinDuration = 10,
	MaxDuration = 22,
	MinStrength = 0.75,
	MaxStrength = 1.0,
	DirectionJitterDeg = 24,
	HandoffDuration = 6, -- existing Storm -> Squall transition after arrival
}

local eyeReliefTimeline = {
	IntervalMin = 300, -- seconds between EyeRelief opportunities (rare)
	IntervalMax = 540,
	Rarity = 0.45, -- probability an eligible opportunity actually fires
	Rise = 5,
	HoldMin = 16,
	HoldMax = 26,
	Fall = 8,
	MinWindSeaScale = 0.12, -- WindSea+Chop fade; LongSwell/CrossSwell preserved
	RetrySeconds = 20, -- re-check delay when not eligible (front/Squall/transition)
}

local StormPresets = {
	DefaultPreset = defaultPreset,
	DefaultSeed = 314159,
	Order = order,
	Presets = presets,
	Front = frontTimeline,
	EyeRelief = eyeReliefTimeline,
}

return StormPresets
