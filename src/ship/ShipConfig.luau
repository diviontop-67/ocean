--!nonstrict
--[[
ShipConfig - single source of truth for TEMPEST TIDE ship / intro / sailing tuning.

Pure data + pure helper functions (no Instance access, no globals) so it can be
required both on server/client from ReplicatedStorage.ShipShared and from Lune
tests.  Units: 1 stud = 0.28 m, gravity 35.02 studs/s^2, water density 1 RMU/stud^3.

Coordinate convention (ship local space):
  forward = -Z, starboard = +X, up = +Y.
World intro layout: cave portal plane at (-420, 0, 270), outward normal (0,0,-1);
ship spawn root at (-420, 0.5, 398) facing -Z.
]]

local ShipConfig = {}

ShipConfig.Version = "1.0.0"

ShipConfig.Ship = {
	MinimumProbeCount = 8,
	RecommendedProbeCount = 10,
	MaxCrew = 4,
	VisualPartsMassless = true,
	Length = 56,
	Beam = 18,
	Height = 40,
	TargetDraft = 3.5, -- legacy alias; nominal waterline is now ProbePlaneY + TargetProbeDepth
	ProbePlaneY = -4.0, -- local Y of the buoyancy probe plane (never derived from target depth)
	TargetProbeDepth = 2.25, -- nominal probe-plane submergence at rest; waterline = -4.0 + 2.25 = -1.75
	UseExplicitWaterlineMarker = true,
	WaterlineAttachmentName = "ShipWaterline",
	WaterlineLocalY = -1.75,
	PlaceholderPartBudget = 150,
	SeatOrder = { "Helm", "Port", "Starboard", "Lookout" },
	SeatNames = {
		Helm = "HelmSeat",
		Port = "PortSeat",
		Starboard = "StarboardSeat",
		Lookout = "LookoutSeat",
	},
}

-- Collision groups registered centrally by ShipAssemblySetup.ensureCollisionGroups
ShipConfig.CollisionGroups = {
	ShipVisual = "ShipVisual",
	ShipCollision = "ShipCollision",
	ShipDeck = "ShipDeck",
	ShipRail = "ShipRail",
	Crew = "Crew",
	CrewSeated = "CrewSeated",
	TunnelCollision = "TunnelCollision",
	WaterfallVFX = "WaterfallVFX",
	Decorative = "Decorative",
}

ShipConfig.Buoyancy = {
	WaterDensity = 1.0,
	TargetDraft = 3.5, -- legacy alias (kept for old callers/tests)
	TargetProbeDepth = 2.25, -- nominal submergence of the probe plane; used to calibrate patch area
	VerticalDampingRatio = 2.0, -- ~1.0 critical heave damping: follows storm swell without porpoising
	LinearDrag = 0.16, -- 1/s (per unit DragArea share)
	QuadraticDrag = 0.010, -- 1/stud
	MaxBuoyancyMultiplier = 2.2, -- per-probe lift cap = AssemblyMass*g*this*AreaWeight
	MaxSubmergenceMultiplier = 1.7, -- MaxSubmergence = TargetProbeDepth * this
	MaxDragMultiplier = 0.65, -- total water drag capped at AssemblyMass*g*this
	BowImpactThreshold = 0.34,
	BowImpactCooldown = 0.9,
	BowImpactHullThreshold = 0.78,
	StatsPublishInterval = 0.1,
	-- Shared sample-time note: buoyancy and sailing each take the raw
	-- Workspace:GetServerTimeNow() once per physics step and pass it unscaled to
	-- WaterSurfaceSampler; wave timeScale is applied exactly once in OceanWaves.
	-- Keeping both on the raw clock gives parity without a shared-state object.
}

ShipConfig.Controls = {
	MaxForwardSpeed = 32,
	MaxReverseSpeed = 8,
	MaxAuxMotorAccel = 2.4, -- studs/s^2 at full throttle (relative to g-scaled mass)
	-- The wooden brigantine is sail-driven: throttle must not add hidden motor force.
	-- (Hem is exposed for tests/future powered vessels.)
	AuxMotorEnabled = false,
	-- Low-speed yaw assist is disabled in production (no propeller wash / no
	-- pivot-in-place). Kept as a config field only for compatibility helpers.
	LowSpeedYawAssist = 0.0,
	BrakeDecel = 3.2, -- studs/s^2 at full brake
	ThrottleResponse = 2.2,
	RudderResponse = 1.8,
	SailTrimResponse = 1.8,

	-- Sail model: F = q * SailArea * Cd * C(angle), q = 0.5 * AirDensity * |Va|^2.
	-- Drive/lateral accelerations are F / hullMass and hard-capped below; pure
	-- calls without a hullMass use SailReferenceMass (calibrated to the default
	-- 56x40 brigantine: beam reach at 22 studs/s, default trim ~= 2.8 studs/s^2).
	AirDensity = 1.0, -- RMU/stud^3 (game-scale air density)
	SailArea = 520, -- effective sail area (studs^2) of the 56x40 placeholder rig
	SailDragCoefficient = 0.10, -- calibrated drive coefficient (dimensionless)
	SailLateralCoefficient = 0.06, -- calibrated leeway/heel coefficient (restrained heel)
	SailReferenceMass = 2200, -- fallback hull mass (RMU) when caller omits mass
	SailMaxWindSpeed = 36.0, -- apparent-wind clamp before squaring (bounds q)
	SailMaxAccel = 15.0, -- hard cap on sail drive force / AssemblyMass (studs/s^2)
	SailLateralMaxAccel = 6.0, -- cap on sail lateral (leeway/heel) force / mass (locked cap; coefficient tuned)
	SailMinTrimScale = 0.22,
	SailDefaultTrim = 0.35, -- normalized input (-1 fold .. +1 full) when no helm input
	SailFurledAttribute = "SailFurled", -- boolean root attribute: fully furled sails
	SailReefAttribute = "ReefLevel", -- number 0..1 root attribute: 1 = fully furled
	SailUpwindDrive = 0.06,
	SailDefaultWind = { X = 22, Y = 0, Z = -10 },

	-- Keel lateral resistance at KeelForceReference
	KeelLinearAccel = 0.9, -- 1/s
	KeelQuadraticAccel = 0.16, -- 1/stud
	KeelMaxAccel = 7.5, -- cap force / mass

	-- Rudder lateral force at RudderForceReference (signed u*|u|, zero at zero flow)
	RudderAccel = 0.0020, -- force/mass = coeff * u * |u| (u = water-relative forward speed)
	RudderMaxAccel = 1.25, -- saturated only above ~25 studs/s forward flow
	RudderMaxAngleDeg = 24, -- visual/telemetry command scale
	RudderDeadzone = 0.06, -- normalized helm input deadzone
	RudderCurveExponent = 1.25, -- response curve after deadzone renormalization

	-- Yaw hydrodynamic damping about world +Y (dedicated YawHydrodynamicTorque)
	YawDampingLinear = 0.75, -- 1/s
	YawDampingQuadratic = 0.12, -- 1/s per rad/s
	YawSoftLimitStart = 0.16, -- rad/s; soft limiter engages above this yaw rate
	YawSoftLimitGain = 2.5, -- 1/s
	MaxNormalYawRate = 0.15, -- rad/s nominal normal steering rate

	-- Turn-induced hull drag opposite water-relative horizontal velocity
	RudderDragRatio = 0.18, -- drag accel = |rudder side accel| * ratio

	SpeedGovernorMargin = 4.0,
}

-- Weather-scaled handling: normal/Lull weather is forgiving, while rising storm
-- stages progressively reduce helm authority and sail power (auto weather
-- reefing to protect from capsize) and increase righting stability so heavy
-- weather is challenging to steer without making the ship sink/capsize easily.
ShipConfig.WeatherHandling = {
	Difficulty = {
		Lull = 0.0,
		EyeRelief = 0.15,
		StormBuilding = 0.35,
		FullStorm = 0.65,
		Squall = 0.85,
		Extreme = 1.0,
	},
	SeaStateDifficulty = {
		Calm = 0.0,
		Moderate = 0.20,
		Rough = 0.40,
		VeryRough = 0.65,
		Huge = 0.85,
		VeryHuge = 0.95,
		Phenomenal = 1.0,
	},
	PresetDifficulty = {
		calm = 0.05,
		normal = 0.30,
		stormy = 0.65,
	},
	DefaultDifficulty = 0.35,
	-- Linear interpolation from difficulty 0 (normal) to 1 (severe storm).
	RudderAuthorityNormal = 1.16,
	RudderAuthorityStorm = 0.82,
	RudderResponseNormal = 1.14,
	RudderResponseStorm = 0.86,
	YawDampingNormal = 1.00,
	YawDampingStorm = 0.92,
	KeelNormal = 1.00,
	KeelStorm = 0.86,
	SailLateralNormal = 1.00,
	SailLateralStorm = 0.55,
	SailDriveNormal = 1.00,
	SailDriveStorm = 0.82,
	StabilityNormal = 1.00,
	StabilityStorm = 1.35,
	TurnDragNormal = 1.00,
	TurnDragStorm = 1.12,
}

ShipConfig.Stability = {
	-- Seakeeping tune: robust passive righting so ordinary storm waves do not
	-- capsize the brigantine, while roll/pitch remain visible and wave-driven.
	RightingAccel = 11.0, -- scalar angular accel (rad/s^2) at sin(tilt)=1 (roll+pitch fallback)
	AngularDampingAccel = 7.5, -- scalar roll/pitch damping (1/s); yaw excluded in computeStabilityTorque
	-- Per-axis gains: roll rotates about ship forward; pitch about starboard.
	RollRightingAccel = 12.0,
	PitchRightingAccel = 10.0,
	RollAngularDamping = 8.0,
	PitchAngularDamping = 7.0,
	MaxTorqueAccel = 80.0, -- angular accel cap (rad/s^2)
	-- Progressive heel guard: normal wave roll below ~38 deg is untouched; beyond
	-- that righting ramps up to 3.5x by 80 deg so gusts/cross-seas cannot capsize
	-- the brigantine or leave it floating upside down.
	HeelGuardStartDeg = 38,
	HeelGuardMaxDeg = 80,
	HeelGuardGain = 2.5,
	CapsizeThresholdDeg = 105,
	CapsizeExitDeg = 55,
	CapsizeRecoveryAccel = 90.0,
	HeelWarnDeg = 16,
	HeelDangerDeg = 28,
	HeelCapsizeRiskDeg = 75,
}

-- Trial block for sea-keeping sweeps (master P1-A). Each per-axis gain may be
-- copied onto ShipConfig.Stability (RollRightingAccel / PitchRightingAccel /
-- RollAngularDamping / PitchAngularDamping) while staying inside RangeMin..Max.
ShipConfig.SeakeepingTest = {
	RangeMin = 3.0,
	RangeMax = 8.0,
	RollRightingAccel = 6.0,
	PitchRightingAccel = 6.0,
	RollAngularDamping = 5.0,
	PitchAngularDamping = 5.0,
}

ShipConfig.Intro = {
	BowContactTime = 6.0,
	MinBowContactTime = 5.0,
	MaxBowContactTime = 7.0,
	IntroSpeed = 16.5, -- studs/s | bow starts 100 studs from gate -> ~6.06 s
	IdleDelay = 0.8,
	ReadyFallbackDelay = 8.0,
	AllowHeave = true,
	AllowPitch = true,
	AllowRoll = true,
	KeepBuoyancyEnabled = true,
	CenterlineX = -420,
	LateralCorrectionGain = 0.55,
	LateralCorrectionMax = 5.0, -- studs/s target lateral velocity
	DriveAccelGain = 2.6, -- 1/s closed-loop horizontal velocity gain
	MaxIntroAccel = 4.5, -- studs/s^2
	DriveForceCapAccel = 6.0,
	CurtainDragDuration = 0.4,
	CurtainDragAccel = 2.6,
	WorldRevealDelay = 1.1,
	NormalSailingDelay = 1.5,
	Spawn = { X = -420, Y = 0.5, Z = 398 },
	Gate = { X = -420, Y = 0, Z = 270 },
	GateLook = { X = 0, Y = 0, Z = -1 },
}

ShipConfig.Tunnel = {
	SideClearanceMinimum = 4,
	SideClearanceRatio = 0.20,
	OverheadMinimum = 8,
	OverheadRatio = 0.20,
	VisualShellCollidable = false,
	Length = 230,
	PortalZ = 270,
	Origin = { X = -420, Y = 0, Z = 270 },
}

ShipConfig.Waterfall = {
	VisualCollidable = false,
	LensDuration = 2.0,
	SternClearMargin = 3,
	BowGap = 0,
}

ShipConfig.StormHandoff = {
	BlendDuration = 1.5,
	PreserveWavePhase = true,
}

ShipConfig.Crew = {
	UseJumpPower = false,
	JumpHeight = 7.32,
	SeatHoverStuds = 4.0,
	ReseatDelay = 0.25,
}

ShipConfig.Ownership = {
	MaxSpeed = 62,
	MaxAccel = 42,
	MaxAngularSpeed = 3.4,
	MaxPosDeltaPerSec = 80,
	SuspiciousWindow = 1.0,
	FlagsBeforeRecovery = 4,
	FlagLogInterval = 4.0,
	RecoveryCooldown = 1.5,
	RecoveryDampRate = 6.0,
	Bounds = { MinX = -950, MaxX = 750, MinZ = -650, MaxZ = 950, MinY = -40, MaxY = 160 },
}

ShipConfig.Camera = {
	BaseFOV = 68,
	WaterfallFOV = 76,
	FollowBack = 92,
	FollowUp = 34,
	LookAhead = 16,
	PositionSharpness = 2.4,
	LookSharpness = 4.5,
	FOVSharpness = 2.2,
	ShakeAmplitude = 0.55,
	ShakeFrequency = 26,
	ShakeDuration = 0.55,
	ReducedMotionScale = 0.15,
	IntroDistanceToGateFOV = 140, -- full widen by the time bow is this close
	OrbitMinPitchDeg = -55,
	OrbitMaxPitchDeg = 75,
}

ShipConfig.Hud = {
	MinimalOnReducedMotion = true,
	UpdateHz = 12,
}

ShipConfig.Wake = {
	MaxParticles = 80,
	BowSprayRate = 14,
	SideSprayRate = 8,
	WakeSpeedMin = 2.0,
	WakeSpeedMax = 28.0,
}

-- Audio IDs fall back to the existing uploaded wind/ocean/rain/foley loops so the
-- intro is never silent before a dedicated ship audio pack is deployed.  A
-- ReplicatedStorage.ShipShared.ShipAudioAssets module (if generated from
-- _asset_ids_ship_audio.json) overrides matching keys; see ShipAudioController.
ShipConfig.Audio = {
	Fallback = {
		WindLow = "127466661994811",
		WindHigh = "107522628617087",
		OceanBed = "87914915014687",
		RainFar = "125597653339706",
		RainNear = "71953586252213",
		InteriorRain = "139701914699375",
		HullCreak1 = "92978440202351",
		HullCreak2 = "132568377484653",
		Rigging1 = "105123656207763",
		Rigging2 = "74108230777455",
		WakeSlosh1 = "124550191786316",
		WakeSlosh2 = "132237471875621",
		WaveImpact1 = "106679641127094",
		WaveImpact2 = "125013212639986",
		WaveImpact3 = "85029127238101",
	},
	-- Optional direct overrides (populate from _asset_ids_ship_audio.json when available).
	CaveAmbience = nil,
	WaterfallRoar = nil,
	BowSplash = nil,
	HullWash = nil,
	SternClear = nil,
	MasterVolumeAttributes = {
		"TT_MasterVolume",
		"TT_AudioMasterVolume",
		"TT_SfxVolume",
	},
}

-- Polar / sail efficiency helpers (pure, exported for tests) -------------------
-- cosA = apparent-wind forward component / |Va_horizontal| in [-1, 1]:
--   +1 = dead following wind, 0 = beam reach, -1 = dead headwind (no-go).
local POLAR_POINTS = {
	{ -1.00, 0.06, 0.28 }, -- headwind / in-irons
	{ -0.75, 0.12, 0.36 }, -- no-go boundary
	{ -0.35, 0.62, 0.56 }, -- close reach
	{ 0.00, 1.00, 0.42 }, -- beam reach
	{ 0.45, 1.00, 0.22 }, -- broad reach
	{ 0.85, 0.80, 0.08 }, -- running
	{ 1.00, 0.66, 0.04 }, -- dead following wind (blanketed, controlled)
}

local function interp(x, c1, c2)
	if x <= POLAR_POINTS[1][1] then
		return POLAR_POINTS[1][c1], POLAR_POINTS[1][c2]
	end
	for i = 1, #POLAR_POINTS - 1 do
		local a = POLAR_POINTS[i]
		local b = POLAR_POINTS[i + 1]
		if x <= b[1] then
			local f = (x - a[1]) / (b[1] - a[1])
			return a[c1] + (b[c1] - a[c1]) * f, a[c2] + (b[c2] - a[c2]) * f
		end
	end
	local last = POLAR_POINTS[#POLAR_POINTS]
	return last[c1], last[c2]
end

--- Sail drive efficiency (0..1) for apparent-wind angle cosA relative to the bow.
function ShipConfig.sailDriveEfficiency(cosA)
	cosA = math.clamp(cosA, -1, 1)
	local drive = interp(cosA, 2, 3)
	return drive
end

--- Sail lateral (leeway/heel) coefficient (>=0) for apparent-wind angle cosA.
function ShipConfig.sailLateralCoefficient(cosA)
	cosA = math.clamp(cosA, -1, 1)
	local _, lateral = interp(cosA, 2, 3)
	return lateral
end

--- Normalized helm SailTrim input (-1 fully eased/furled .. +1 full sail) ->
-- effective sail-area scale. Exactly -1 (or ReefLevel >= 1 / SailFurled) gives
-- zero drive; partial reef multiplies the remaining scale linearly.
function ShipConfig.sailTrimToScale(trim, reefLevel)
	trim = math.clamp(if type(trim) == "number" and trim == trim then trim else 0, -1, 1)
	local reef = if type(reefLevel) == "number" and reefLevel == reefLevel then math.clamp(reefLevel, 0, 1) else 0
	if reef >= 1 or trim <= -1 + 1e-6 then
		return 0
	end
	local norm = (trim + 1) * 0.5
	local scale = ShipConfig.Controls.SailMinTrimScale + (1 - ShipConfig.Controls.SailMinTrimScale) * norm
	return scale * (1 - reef)
end

--- Compute buoyancy calibration shared by server controller + tests.
-- totalPatchArea = BaseMass / (rho * TargetProbeDepth)
function ShipConfig.calibratePatchArea(baseMass, waterDensity, targetDepth)
	local rho = waterDensity or ShipConfig.Buoyancy.WaterDensity
	local depth = targetDepth
	if depth == nil then
		depth = ShipConfig.Buoyancy.TargetProbeDepth or ShipConfig.Ship.TargetProbeDepth or ShipConfig.Buoyancy.TargetDraft
	end
	if type(baseMass) ~= "number" or baseMass ~= baseMass or baseMass <= 0 then
		return 0
	end
	if type(depth) ~= "number" or depth ~= depth or depth <= 0 then
		return 0
	end
	return baseMass / (rho * depth)
end

--- Default helm input payload (used when no helm operator is seated).
function ShipConfig.defaultInput()
	-- Base sail trim (SailDefaultTrim) is applied inside computeSailTrimScale;
	-- the helm input itself defaults to neutral so it is not counted twice.
	return { Throttle = 0, Rudder = 0, SailTrim = 0, Brake = 0 }
end

--- Expected bow contact travel time (QA helper).
function ShipConfig.expectedBowContactTime(spawnZ, bowLocalZ, gateZ, speed)
	local distance = math.abs(spawnZ + bowLocalZ - gateZ)
	return distance / math.max(0.01, speed or ShipConfig.Intro.IntroSpeed)
end

ShipConfig.Intro.states = {
	"CaveIdle",
	"TransitStarted",
	"BowEntersWaterfall",
	"HullInsideCurtain",
	"SternClearsWaterfall",
	"WorldReveal",
	"NormalSailing",
}

return ShipConfig
