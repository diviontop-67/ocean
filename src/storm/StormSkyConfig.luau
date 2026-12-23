--!strict
--[[
	StormSkyConfig — data-only configuration for the layered storm-sky
	composition and its centralized motion (StormSkyMotion / StormWeather).
	No services, no side effects.

	Wind: WindHeading is the canonical horizontal wind direction shared with
	the ocean wave set, foam advection and rain (wind blows TOWARD
	(+22, 0, -10), matching Workspace.GlobalWind); StormPresets and
	StormWeatherDirector use the same heading so sky drift, rain fall
	direction, rain curtains and GlobalWind all lean the same way.

	Assets: approved soft V2 cloud card defaults (StormSkyConfig.Assets) feed the
	partial CloudCards deck built by StormWeather; StormWeather uses these ids
	only when the caller does not pass a matching texture key; passing ""
	disables a layer. The skybox itself is only a clean open-sky gradient.
]]

export type SkyLayerName =
	"ceiling"
	| "canopy"
	| "horizon"
	| "wall"
	| "anvil"
	| "shelf"
	| "mammatus"
	| "scud"
	| "core"
	| "curtain"
	| "farCurtain"

export type LayerMotion = {
	drift: number, -- rad per drift-second (wind-clock seconds); ring cards drift with the wind sense
	bobAmp: number, -- vertical breathing amplitude in studs
	bobSpeed: number, -- rad/sec breathing frequency
	swayAmp: number, -- radial gust sway in studs
	swayY: number, -- vertical gust sway in studs
	rollAmp: number, -- rad baseline roll sway
	rollRate: number, -- rad/sec roll frequency
}

export type LayersMap = {
	ceiling: LayerMotion,
	canopy: LayerMotion,
	horizon: LayerMotion,
	wall: LayerMotion,
	anvil: LayerMotion,
	shelf: LayerMotion,
	mammatus: LayerMotion,
	scud: LayerMotion,
	core: LayerMotion,
	curtain: LayerMotion,
	farCurtain: LayerMotion,
}

export type HeroCloudMeshDef = {
	MeshId: string,
	BaseSize: Vector3, -- design size in studs (imported MeshPart size x 3.5)
}

export type HeroCloudGroup = {
	Name: string,
	mesh: string,
	layer: string,
	orient: "wall" | "ceiling",
	azimuth: number,
	radius: number,
	y: number, -- wall: base Y; ceiling: underside Y; mammatus: top attachment Y
	scale: number,
	minTier: number, -- 1 low, 2 medium, 3 high
	tint: Color3, -- base character tint (multiplied by preset cardTint)
	flashWeight: number,
	sheetWeight: number,
	driftMul: number?,
	rollBase: number?,
	rollAmpMul: number?,
	bobMul: number?,
	tilt: number?,
	spin: number?,
}

export type HeroCloudsConfig = {
	Enabled: boolean,
	TextureId: string,
	FlashColor: Color3,
	Meshes: { [string]: HeroCloudMeshDef },
	Groups: { HeroCloudGroup },
}

export type SkyFaceSet = {
	Rt: string,
	Lf: string,
	Up: string,
	Dn: string,
	Bk: string,
	Ft: string,
}

export type StormSkyConfigShape = {
	WindHeading: Vector3,
	ReferenceWindSpeed: number,
	SkyboxOnly: boolean, -- true: no cloud cards (skybox-only); false: partial CloudCards deck
	SkyFaces: {
		base: SkyFaceSet,
		flash: SkyFaceSet,
	},
	CaveSkyFace: string,
	Assets: { [string]: string },
	Flash: {
		CardBoost: number,
		CurtainBoost: number,
		GlobalGain: number,
		SheetFacingGain: number,
	},
	Limits: {
		CardWidthMax: number,
		CardHeightMax: number,
	},
	Layers: LayersMap,
	HeroClouds: HeroCloudsConfig,
}

local StormSkyConfig: StormSkyConfigShape = {
	WindHeading = Vector3.new(22, 0, -10).Unit, -- canonical wind heading (matches WeatherDirector GlobalWind)
	ReferenceWindSpeed = 30,

	-- User-directed sky approach: clean open-sky gradient backdrop (plain
	-- StormGrey sky textures; no cloud images painted onto the skybox) plus a
	-- PARTIAL deck of soft painted CloudCards clustered in storm sectors
	-- (StormWeather buildCloudDeck). No 3D hero cloud meshes.
	SkyboxOnly = false,
	-- Plain gradient StormGrey skybox (sides/up/down) from _asset_ids.json:
	-- sides (Rt/Lf/Bk/Ft) = StormGrey_skySide 88441351756671,
	-- Up = StormGrey_skyUp 80154768900085, Dn = StormGrey_skyDown 130165588077738.
	-- Base and flash use the SAME plain gradient faces (no skybox cloud images
	-- or swap that reads as a painted cloud picture); lightning flashes through
	-- Lighting + CloudCards + beams. Title menu uses the same set.
	SkyFacesTitle = {
		base = {
			Rt = "rbxassetid://88441351756671",
			Lf = "rbxassetid://88441351756671",
			Up = "rbxassetid://80154768900085",
			Dn = "rbxassetid://130165588077738",
			Bk = "rbxassetid://88441351756671",
			Ft = "rbxassetid://88441351756671",
		},
		flash = {
			Rt = "rbxassetid://88441351756671",
			Lf = "rbxassetid://88441351756671",
			Up = "rbxassetid://80154768900085",
			Dn = "rbxassetid://130165588077738",
			Bk = "rbxassetid://88441351756671",
			Ft = "rbxassetid://88441351756671",
		},
	},
	SkyFaces = {
		base = {
			Rt = "rbxassetid://88441351756671",
			Lf = "rbxassetid://88441351756671",
			Up = "rbxassetid://80154768900085",
			Dn = "rbxassetid://130165588077738",
			Bk = "rbxassetid://88441351756671",
			Ft = "rbxassetid://88441351756671",
		},
		flash = {
			Rt = "rbxassetid://88441351756671",
			Lf = "rbxassetid://88441351756671",
			Up = "rbxassetid://80154768900085",
			Dn = "rbxassetid://130165588077738",
			Bk = "rbxassetid://88441351756671",
			Ft = "rbxassetid://88441351756671",
		},
	},
	-- Dark, low-detail unused-by-gaps cave sky face (WorldRevealClient cave
	-- template uses this on all six faces with celestial bodies disabled).
	CaveSkyFace = "rbxassetid://74824568540475",

	-- Sparse painted CloudCards deck: approved high-res soft V2 storm art
	-- (assets/sky_v2, Approved in _asset_ids.json) only. No StormGrey low-res
	-- cloud textures and no cloud images on the skybox.
	Assets = {
		canopyCeiling = "rbxassetid://79569834969344", -- StormSkyV2_Canopy_A
		canopyAlt = "rbxassetid://86398411790655", -- StormSkyV2_Canopy_B
		stormTower = "rbxassetid://72743609054169", -- StormSkyV2_Tower
		stormAnvil = "rbxassetid://85200644667976", -- StormSkyV2_Anvil
		shelfCloud = "rbxassetid://76429580408721", -- StormSkyV2_Shelf
		mammatus = "rbxassetid://122186625716945", -- StormSkyV2_Mammatus
		scudRagged = "rbxassetid://81462545643466", -- StormSkyV2_Scud_A
		scudRaggedB = "rbxassetid://133983600267275", -- StormSkyV2_Scud_B
		rainCurtainWide = "rbxassetid://109414703704387", -- StormSkyV2_RainCurtain
	},

	-- Shared with StormWeather's lightning-driven card Brightness lift.
	Flash = {
		CardBoost = 1.15,
		CurtainBoost = 0.55,
		GlobalGain = 0.34, -- bolt lift multiplier on card brightness
		SheetFacingGain = 0.62, -- sheet-flash multiplier for the camera-facing side
	},

	-- Roblox Part size limit is 2048 studs per axis; keep a small margin.
	Limits = {
		CardWidthMax = 2000,
		CardHeightMax = 1400,
	},

	-- Motion hierarchy (slow high canopy -> faster low scud) for the storm
	-- reference wind speed (ReferenceWindSpeed). Shorter/longer is scaled by
	-- preset wind speed and cloud.driftSpeed inside StormSkyMotion.windClock.
	Layers = {
		ceiling = { drift = 0.0010, bobAmp = 2.2, bobSpeed = 0.20, swayAmp = 0, swayY = 8, rollAmp = 0, rollRate = 0 },
		canopy = { drift = 0.0017, bobAmp = 3.6, bobSpeed = 0.25, swayAmp = 7, swayY = 5, rollAmp = 0.020, rollRate = 0.09 },
		horizon = { drift = 0.0035, bobAmp = 2.4, bobSpeed = 0.30, swayAmp = 3, swayY = 1.5, rollAmp = 0.006, rollRate = 0.10 },
		wall = { drift = 0.0024, bobAmp = 3.2, bobSpeed = 0.27, swayAmp = 5, swayY = 3, rollAmp = 0.030, rollRate = 0.08 },
		anvil = { drift = 0.0021, bobAmp = 3.8, bobSpeed = 0.23, swayAmp = 6, swayY = 2, rollAmp = 0.022, rollRate = 0.07 },
		shelf = { drift = 0.0050, bobAmp = 4.4, bobSpeed = 0.36, swayAmp = 10, swayY = 6, rollAmp = 0.034, rollRate = 0.12 },
		mammatus = { drift = 0.0016, bobAmp = 2.0, bobSpeed = 0.24, swayAmp = 4, swayY = 2, rollAmp = 0.012, rollRate = 0.07 },
		scud = { drift = 0.0135, bobAmp = 5.5, bobSpeed = 0.52, swayAmp = 16, swayY = 10, rollAmp = 0.050, rollRate = 0.22 },
		core = { drift = 0.0030, bobAmp = 1.4, bobSpeed = 0.26, swayAmp = 5, swayY = 0, rollAmp = 0, rollRate = 0 },
		curtain = { drift = 0.0055, bobAmp = 2.2, bobSpeed = 0.35, swayAmp = 12, swayY = 2, rollAmp = 0, rollRate = 0 },
		farCurtain = { drift = 0.0030, bobAmp = 1.8, bobSpeed = 0.28, swayAmp = 9, swayY = 1, rollAmp = 0, rollRate = 0 },
	},

	-- Sculpted 3D storm cloud volumes (low-poly LODs of the in-house Blender
	-- cloud rig, single shared 1024 albedo). Unlike cutout cards these are
	-- opaque lit geometry: they give real depth, parallax and lightning response
	-- to the overhead ceiling, storm wall, anvil, shelf front, billows, scud
	-- and one restrained mammatus patch. Cards remain for soft distant fill and
	-- rain curtains. Tiers: 1=low (10 volumes), 2=medium (+6), 3=high (+3).
	HeroClouds = {
		Enabled = false, -- 3D cloud volumes disabled by user request; clouds are painted CloudCards only
		TextureId = "rbxassetid://77144676795949", -- StormCloud_Albedo (embedded on import)
		FlashColor = Color3.fromRGB(226, 236, 246),
		-- MeshId values are read-only at runtime: templates live in
		-- ReplicatedStorage.StormCloudTemplates (cloned by buildHeroClouds).
		-- UV-dense LODs (2.8x texel density, assets/models/lod/*_LOD_UV3.glb).
		Meshes = {
			tower = { MeshId = "rbxassetid://103521059295618", BaseSize = Vector3.new(220, 110, 140) }, -- pivot bottom-center
			anvil = { MeshId = "rbxassetid://102346099242193", BaseSize = Vector3.new(420, 70, 180) }, -- bottom-center
			base = { MeshId = "rbxassetid://121343129309371", BaseSize = Vector3.new(480, 50, 160) }, -- bottom-center
			billows = { MeshId = "rbxassetid://116510529732615", BaseSize = Vector3.new(200, 70, 90) }, -- bottom-center
			mammatus = { MeshId = "rbxassetid://125925211517604", BaseSize = Vector3.new(160, 35, 80) }, -- top-center
		},
		Groups = {
			-- Overhead canopy: huge broad bases forming an enclosing dark ceiling.
			{ Name = "CanopyZenithCenter", mesh = "base", layer = "canopy", orient = "ceiling", azimuth = -1.57, radius = 0, y = 840, scale = 4.4, minTier = 1, tint = Color3.new(0.62, 0.69, 0.78), flashWeight = 1.00, sheetWeight = 0.85, spin = 0.0009, driftMul = 0.55, rollBase = 0.02, rollAmpMul = 0.5, bobMul = 0.7 },
			{ Name = "CanopyZenithA", mesh = "base", layer = "canopy", orient = "ceiling", azimuth = -0.10, radius = 520, y = 620, scale = 4.3, minTier = 1, tint = Color3.new(0.76, 0.82, 0.90), flashWeight = 0.95, sheetWeight = 0.82, spin = 0.0011, driftMul = 0.8, rollBase = -0.035, rollAmpMul = 0.8, bobMul = 0.9 },
			{ Name = "CanopyZenithB", mesh = "base", layer = "canopy", orient = "ceiling", azimuth = 1.47, radius = 560, y = 650, scale = 4.2, minTier = 1, tint = Color3.new(0.72, 0.78, 0.86), flashWeight = 0.95, sheetWeight = 0.82, spin = 0.0008, driftMul = 0.8, rollBase = 0.03, rollAmpMul = 0.8, bobMul = 0.9 },
			{ Name = "CanopyZenithC", mesh = "base", layer = "canopy", orient = "ceiling", azimuth = 3.04, radius = 540, y = 630, scale = 4.1, minTier = 1, tint = Color3.new(0.68, 0.74, 0.83), flashWeight = 0.95, sheetWeight = 0.82, spin = 0.0010, driftMul = 0.8, rollBase = -0.025, rollAmpMul = 0.8, bobMul = 0.9 },
			{ Name = "CanopyZenithD", mesh = "base", layer = "canopy", orient = "ceiling", azimuth = 4.61, radius = 570, y = 660, scale = 4.0, minTier = 2, tint = Color3.new(0.76, 0.82, 0.90), flashWeight = 0.95, sheetWeight = 0.82, spin = 0.0009, driftMul = 0.8, rollBase = 0.02, rollAmpMul = 0.8, bobMul = 0.9 },

			-- Distant cumulonimbus wall: towering volumes around the horizon.
			{ Name = "WallTowerMain", mesh = "tower", layer = "wall", orient = "wall", azimuth = -1.57, radius = 1040, y = 10, scale = 4.0, minTier = 1, tint = Color3.new(0.95, 0.98, 1.00), flashWeight = 1.35, sheetWeight = 1.15, driftMul = 1.0, rollBase = 0.025, rollAmpMul = 0.8, tilt = 0.025, bobMul = 1.0 },
			{ Name = "WallTowerLeft", mesh = "tower", layer = "wall", orient = "wall", azimuth = -2.42, radius = 1140, y = 0, scale = 3.4, minTier = 1, tint = Color3.new(0.80, 0.86, 0.94), flashWeight = 1.15, sheetWeight = 1.05, driftMul = 1.05, rollBase = -0.03, rollAmpMul = 0.8, tilt = -0.03, bobMul = 1.0 },
			{ Name = "WallTowerRight", mesh = "tower", layer = "wall", orient = "wall", azimuth = -0.72, radius = 1160, y = -5, scale = 3.3, minTier = 1, tint = Color3.new(0.81, 0.87, 0.95), flashWeight = 1.15, sheetWeight = 1.05, driftMul = 0.95, rollBase = 0.035, rollAmpMul = 0.8, tilt = 0.02, bobMul = 1.0 },
			{ Name = "WallTowerRear", mesh = "tower", layer = "wall", orient = "wall", azimuth = 2.20, radius = 1180, y = -10, scale = 3.0, minTier = 2, tint = Color3.new(0.62, 0.68, 0.77), flashWeight = 1.05, sheetWeight = 0.95, driftMul = 1.1, rollBase = -0.02, rollAmpMul = 0.8, tilt = -0.02, bobMul = 1.0 },
			{ Name = "WallTowerFarRight", mesh = "tower", layer = "wall", orient = "wall", azimuth = 0.35, radius = 1240, y = -15, scale = 2.8, minTier = 3, tint = Color3.new(0.68, 0.74, 0.83), flashWeight = 1.0, sheetWeight = 0.92, driftMul = 1.0, rollBase = 0.02, rollAmpMul = 0.8, tilt = 0.025, bobMul = 1.0 },

			-- Broad anvils capping the wall, massed ahead/left of default view.
			{ Name = "AnvilMain", mesh = "anvil", layer = "anvil", orient = "wall", azimuth = -1.57, radius = 1100, y = 360, scale = 4.0, minTier = 1, tint = Color3.new(0.97, 1.00, 1.00), flashWeight = 1.25, sheetWeight = 1.15, driftMul = 1.0, rollBase = 0.015, rollAmpMul = 0.7, tilt = 0.02, bobMul = 1.0 },
			{ Name = "AnvilLeft", mesh = "anvil", layer = "anvil", orient = "wall", azimuth = -2.55, radius = 1240, y = 390, scale = 3.4, minTier = 2, tint = Color3.new(0.78, 0.84, 0.92), flashWeight = 1.15, sheetWeight = 1.05, driftMul = 1.08, rollBase = -0.02, rollAmpMul = 0.7, tilt = -0.02, bobMul = 1.0 },
			{ Name = "AnvilRight", mesh = "anvil", layer = "anvil", orient = "wall", azimuth = -0.60, radius = 1220, y = 380, scale = 3.2, minTier = 3, tint = Color3.new(0.80, 0.86, 0.94), flashWeight = 1.1, sheetWeight = 1.0, driftMul = 0.95, rollBase = 0.02, rollAmpMul = 0.7, tilt = 0.02, bobMul = 1.0 },

			-- Low shelf/gust front pushing across the horizon.
			{ Name = "ShelfFront", mesh = "base", layer = "shelf", orient = "wall", azimuth = -1.72, radius = 760, y = 110, scale = 4.8, minTier = 1, tint = Color3.new(0.84, 0.90, 0.97), flashWeight = 0.94, sheetWeight = 0.88, driftMul = 0.95, rollBase = -0.015, rollAmpMul = 0.7, tilt = -0.015, bobMul = 1.0 },
			{ Name = "ShelfLeft", mesh = "base", layer = "shelf", orient = "wall", azimuth = -2.55, radius = 880, y = 140, scale = 3.7, minTier = 2, tint = Color3.new(0.66, 0.72, 0.81), flashWeight = 0.85, sheetWeight = 0.78, driftMul = 1.05, rollBase = 0.02, rollAmpMul = 0.7, tilt = 0.015, bobMul = 1.0 },

			-- Top-lit boiling billows + low ragged scud shreds.
			{ Name = "CrownBillows", mesh = "billows", layer = "canopy", orient = "wall", azimuth = -1.45, radius = 960, y = 300, scale = 3.4, minTier = 2, tint = Color3.new(0.98, 1.00, 1.00), flashWeight = 1.30, sheetWeight = 1.15, driftMul = 0.9, rollBase = 0.03, rollAmpMul = 0.8, tilt = 0.02, bobMul = 1.1 },
			{ Name = "ScudLowA", mesh = "billows", layer = "scud", orient = "wall", azimuth = -1.10, radius = 560, y = 180, scale = 1.8, minTier = 2, tint = Color3.new(0.52, 0.57, 0.64), flashWeight = 0.55, sheetWeight = 0.42, driftMul = 1.45, rollBase = -0.05, rollAmpMul = 1.2, tilt = -0.04, bobMul = 1.3 },
			{ Name = "ScudLowB", mesh = "billows", layer = "scud", orient = "wall", azimuth = -2.10, radius = 640, y = 205, scale = 1.6, minTier = 3, tint = Color3.new(0.56, 0.61, 0.68), flashWeight = 0.55, sheetWeight = 0.42, driftMul = 1.6, rollBase = 0.05, rollAmpMul = 1.2, tilt = 0.045, bobMul = 1.3 },

			-- One restrained mammatus patch under the left anvil portion.
			{ Name = "MammatusPatch", mesh = "mammatus", layer = "mammatus", orient = "wall", azimuth = -2.25, radius = 860, y = 520, scale = 4.4, minTier = 1, tint = Color3.new(0.74, 0.80, 0.88), flashWeight = 1.05, sheetWeight = 0.92, driftMul = 0.9, rollBase = 0.02, rollAmpMul = 0.6, tilt = -0.02, bobMul = 1.0 },
		},
	},
}

return StormSkyConfig
