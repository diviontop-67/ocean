--!nonstrict
--[[
StormWaveSet - shared deterministic storm-sea spectrum builder with island
bathymetry and rare localized rogue-wave packets.

Used by BOTH StormOceanRenderer (client visuals), StormOceanClient (swimming /
spray / shore VFX), StormShoreVfx, StormFoamVfx and StormOceanServer (boat
buoyancy + height parity) so every system samples the exact same surface.

Spectrum model (config.Spectrum):
  * Stable component bank of 10 deliberate components per storm preset mapped to
    five frequency layers (LongSwell, CrossSwell, WindSea, ShortChop,
    MicroDetail) and multi-scale classes small/medium/big/huge:
      - long swell (big + rare huge packet), cross swell (medium),
        wind sea (medium), short chop + micro detail (small).
  * Every component has its own fixed wavelength, direction, phase and
    deep-water dispersion omega = sqrt(g*k) (1 stud = 0.28 m); phases never
    reset when the sea state changes.
  * SeaStateController layer multipliers scale amplitudes; the foldover guard
    sum(Q*k*A) is allocated per layer within the current profile budget
    (<= 0.85) so huge seas stay broad without folding.
  * The single huge component rides a rare moving Gaussian envelope (packet).
  * Rare 2-3 long-swell escalation is applied as a phase-continuous amplitude
    boost driven by SeaStateController's deterministic shared-clock schedule.
]]

local StormWaveSet = {}

export type IslandConfig = {
	Enabled: boolean,
	X: number,
	Z: number,
	Radius: number,
	Slope: number,
	ShoreDepth: number,
	ShoalTransition: number,
	MaxShoalGain: number,
	ShoalSteepnessBoost: number,
	ShoreFoamWidth: number,
}

local GRAVITY = 35.0357
local TWO_PI = 2.0 * math.pi
local WAVE_PRESET_ALIAS = { dusk = "normal" }

local function clamp(v, lo, hi)
	if v < lo then return lo elseif v > hi then return hi end
	return v
end

function StormWaveSet.depthAt(config, x, z)
	local island = config.Island
	local seaDepth = config.SeaDepth or 1000
	if island == nil or island.Enabled == false then
		return seaDepth
	end
	local dx = x - island.X
	local dz = z - island.Z
	local r = math.sqrt(dx * dx + dz * dz)
	if r <= island.Radius then
		return island.ShoreDepth or 0.12
	end
	local d = (r - island.Radius) * (island.Slope or 0.8) + (island.ShoreDepth or 0.12)
	if d > seaDepth then
		return seaDepth
	end
	return d
end

-- Max depth at which the longest kept wave feels the bottom.  Contact around
-- rocks is handled by local foam quads/spray instead of modifying the global
-- wave displacement near obstacles, so shoaling is disabled by default.
function StormWaveSet.shoalCutoff(waveSet)
	local cfg = waveSet.config
	if cfg.IslandShoalEnabled == false or cfg.depthFunction == nil then
		return 0
	end
	local waves = waveSet._waves
	local minK = math.huge
	for i = 1, #waves do
		local w = waves[i]
		if w.amplitude > 1.0e-6 and w.steepness > 0 and w.wavenumber < minK then
			minK = w.wavenumber
		end
	end
	if minK == math.huge then
		return 0
	end
	return (cfg.shoalTransition or 2.0) / minK
end

function StormWaveSet.computeWaveMetrics(waveSet)
	local waves = waveSet._waves
	local sumVar, baseVar, maxA, minW, maxW, steepSum, totalAmp = 0, 0, 0, math.huge, 0, 0, 0
	local classCounts, classAmplitudes = {}, {}
	for i = 1, #waves do
		local w = waves[i]
		local a = w.amplitude
		sumVar += a * a
		if w.packet == nil and w.group ~= "rogue" then
			baseVar += a * a
		end
		totalAmp += a
		if a > maxA then maxA = a end
		if w.wavelength < minW then minW = w.wavelength end
		if w.wavelength > maxW then maxW = w.wavelength end
		steepSum += w.steepness
		local cls = w.Class or w.group or "other"
		classCounts[cls] = (classCounts[cls] or 0) + 1
		local prevAmp = classAmplitudes[cls]
		if prevAmp == nil or a > prevAmp then
			classAmplitudes[cls] = a
		end
	end
	waveSet.waveCount = #waves
	waveSet.maxAmplitude = maxA
	waveSet.minWavelength = if #waves > 0 then minW else 0
	waveSet.maxWavelength = maxW
	waveSet.steepnessSum = steepSum
	waveSet.totalAmplitude = totalAmp
	-- spectrumHs covers the full multi-scale population (including the huge
	-- packet amplitude); baseHs covers the non-packet sea state.
	waveSet.spectrumHs = 4.0 * math.sqrt(0.5 * sumVar)
	waveSet.baseHs = 4.0 * math.sqrt(0.5 * baseVar)
	waveSet.classCounts = classCounts
	waveSet.classAmplitudes = classAmplitudes
	local cfg = waveSet.config
	cfg.waveCount = #waves
	cfg.maxAmplitude = maxA
	cfg.minWavelength = if #waves > 0 then minW else 0
	cfg.maxWavelength = maxW
	cfg.actualSteepnessSum = steepSum
	cfg.targetHs = waveSet.spectrumHs
	return waveSet
end

local LAYER_ORDER = { "LongSwell", "CrossSwell", "WindSea", "ShortChop", "MicroDetail" }
local CLASS_INDEX = { small = 1, medium = 2, big = 3, huge = 4 }
local STATE_TICK = 0.05
-- Fallback headings when config.Spectrum.LayerBaseHeading is absent:
-- local wind sea follows Workspace.GlobalWind (22, 0, -10); old swell keeps +Z.
local DEFAULT_WIND_HEADING = math.atan2(-10, 22)
local DEFAULT_SWELL_HEADING = math.pi * 0.5

-- Local wind-generated layers follow a squall front; older swell stays put.
-- Cross swell only leans slightly toward the new fetch.
local WIND_SHIFT_LAYER_WEIGHT = {
	LongSwell = 0.0,
	CrossSwell = 0.12,
	WindSea = 1.0,
	ShortChop = 1.0,
	MicroDetail = 1.0,
}
-- Matches StormWeatherDirector FrontTimeline fractions (warning end / wind-shift end).
local FRONT_WARNING_END = 0.30
local FRONT_WIND_SHIFT_END = 0.72

local function wrapAngle(a)
	a = (a + math.pi) % (2.0 * math.pi) - math.pi
	return a
end

local function smoothstep01(x)
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

--- Phase compensation at fixed world reference pRef so rotating a component's
-- direction never pops its crest/trough phase there:
--   correction = k * (baseDir - currentDir) · pRef
function StormWaveSet.phaseCompensation(wave, dirX, dirZ, refX, refZ)
	local bx = wave.baseDirectionX or wave.directionX
	local bz = wave.baseDirectionZ or wave.directionZ
	local k = wave.wavenumber or 0
	return k * ((bx - dirX) * (refX or 0) + (bz - dirZ) * (refZ or 0))
end

--- Apply a wind-direction blend to a wave set in place (pure math, no services).
-- `blend` is 0..1 raw; this function applies smoothstep. `strength` (optional,
-- default 1) scales the eased blend after smoothing so
-- smoothstep(blend) * strength matches the FrontTimeline wind envelope.
-- LongSwell keeps direction and phase; WindSea/ShortChop/MicroDetail rotate fully;
-- CrossSwell rotates only ~12%. All components keep unit directions.
function StormWaveSet.applyWindShift(waveSet, targetX, targetZ, blend, refX, refZ, strength)
	local waves = waveSet._waves or {}
	local tx, tz = tonumber(targetX) or 0, tonumber(targetZ) or 0
	local tmag = math.sqrt(tx * tx + tz * tz)
	if tmag < 1e-6 then
		return 0
	end
	tx /= tmag
	tz /= tmag
	local alpha = smoothstep01(tonumber(blend) or 0)
	if strength ~= nil then
		alpha *= clamp(tonumber(strength) or 1, 0, 1)
	end
	local targetWindAngle = math.atan2(tz, tx)
	waveSet._windShiftBlend = alpha
	for i = 1, #waves do
		local wave = waves[i]
		local weight = WIND_SHIFT_LAYER_WEIGHT[wave.Layer or "LongSwell"] or 0
		if wave.baseDirectionX == nil then
			wave.baseDirectionX = wave.directionX
			wave.baseDirectionZ = wave.directionZ
			wave.baseDirectionAngle = wave.directionAngle
		end
		if weight > 0 and alpha > 0 then
			local baseAngle = wave.baseDirectionAngle or wave.directionAngle
			local targetAngle = targetWindAngle + (wave.directionOffset or 0)
			local delta = wrapAngle(targetAngle - baseAngle)
			local angle = baseAngle + delta * alpha * weight
			local dx, dz = math.cos(angle), math.sin(angle)
			wave.directionX = dx
			wave.directionZ = dz
			wave.directionAngle = angle
			wave.phaseCorrection = StormWaveSet.phaseCompensation(wave, dx, dz, refX, refZ)
		else
			wave.directionX = wave.baseDirectionX or wave.directionX
			wave.directionZ = wave.baseDirectionZ or wave.directionZ
			wave.directionAngle = wave.baseDirectionAngle or wave.directionAngle
			wave.phaseCorrection = 0
		end
	end
	return alpha
end

--- Read replicated StormFront* attributes and update local wind-generated wave
-- directions. Call on the shared state tick; reference point is world origin
-- so server and every client reconstruct the identical phase field.
function StormWaveSet.refreshWindShift(waveSet, refX, refZ)
	local ok, active, progress, strength, dirX, dirZ, stage = pcall(function()
		local ws = workspace
		if ws == nil then
			return false, 0, 0, 0, 0, 0, ""
		end
		return ws:GetAttribute("StormFrontActive") == true,
			tonumber(ws:GetAttribute("StormFrontProgress")) or 0,
			math.clamp(tonumber(ws:GetAttribute("StormFrontStrength")) or 1, 0, 1),
			tonumber(ws:GetAttribute("StormFrontDirX")) or 0,
			tonumber(ws:GetAttribute("StormFrontDirZ")) or -1,
			tostring(ws:GetAttribute("StormFrontStage") or "")
	end)
	if not ok then
		return 0
	end
	-- Arrival handoff marker: the front completes with Active=false,
	-- Stage="Arrival", Progress=1 while DirX/DirZ retain the front heading.
	-- Keep the rotated wind-sea/chop directions there; reset only on explicit
	-- cancel (Stage="Idle" / no active front and no arrival marker).
	local completeHandoff = active ~= true and stage == "Arrival" and progress >= 0.999
	if active ~= true and not completeHandoff then
		return StormWaveSet.applyWindShift(waveSet, 0, 1, 0, refX or 0, refZ or 0)
	end
	local raw = 1
	if not completeHandoff then
		local span = math.max(1e-4, FRONT_WIND_SHIFT_END - FRONT_WARNING_END)
		raw = math.clamp((progress - FRONT_WARNING_END) / span, 0, 1)
	end
	return StormWaveSet.applyWindShift(waveSet, dirX, dirZ, raw, refX or 0, refZ or 0, strength)
end

local FALLBACK_BASELINE = {
	LongSwell = 1.00,
	CrossSwell = 0.48,
	WindSea = 0.70,
	Chop = 0.28,
	Foam = 1.00,
	BreakThreshold = 0.74,
	WindMultiplier = 0.90,
	SteepnessBudget = 0.68,
	MaxComponentSteepness = 0.68,
}

local function resolveSeaStateModules(config)
	local profiles = config and config.SeaStateProfiles
	local controller = config and config.SeaStateController
	if (profiles == nil or controller == nil) and script ~= nil and script.Parent ~= nil then
		if profiles == nil then
			pcall(function()
				local mod = require(script.Parent:WaitForChild("SeaStateProfiles", 2))
				if type(mod) == "table" then
					profiles = mod
				end
			end)
		end
		if controller == nil then
			pcall(function()
				local mod = require(script.Parent:WaitForChild("SeaStateController", 2))
				if type(mod) == "table" then
					controller = mod
				end
			end)
		end
	end
	return profiles, controller
end

local function clamp01(v)
	if v < 0 then return 0 elseif v > 1 then return 1 end
	return v
end

-- Apply a sea-state snapshot to a wave set in place.  Phases, wavelengths,
-- directions and angular frequencies never change; only layer amplitudes,
-- foldover (Q*k*A) allocation and foam thresholds are updated.
function StormWaveSet.applySeaState(waveSet, state, _t)
	local cfg = waveSet.config
	local waves = waveSet._waves or {}
	local layerProfileKeys = waveSet.layerProfileKeys or {}
	local layerSteepnessShare = waveSet.layerSteepnessShare or {}
	local layerSteepnessCap = waveSet.layerSteepnessCap or {}
	local layerOrder = waveSet.layerOrder or LAYER_ORDER
	local spectrumCfg = waveSet.spectrumCfg or {}

	local rareStrength = clamp01(tonumber(state.RareStrength) or 0.0)
	local rareBoost = math.max(tonumber(state.RareBoost) or 0.0, 0.0)

	local function layerMultiplier(layer)
		local key = layerProfileKeys[layer] or layer
		local value = state[key]
		if type(value) ~= "number" or value ~= value then
			value = 1.0
		end
		return value
	end

	for i = 1, #waves do
		local w = waves[i]
		local base = w.baseAmplitude or w.amplitude
		w.baseAmplitude = base
		local mul = layerMultiplier(w.Layer or "LongSwell")
		local esc = 1.0 + rareStrength * rareBoost * (w.escalationWeight or 0.0)
		w.amplitude = math.max(base * mul * esc, 0.0)
		w.steepness = 0.0
		w.Q = 0.0
	end

	-- Foldover guard: distribute the state's global sum(Q*k*A) budget across
	-- layers, then across components proportional to physical steepness k*A.
	local totalBudget = clamp(
		tonumber(state.SteepnessBudget) or tonumber(spectrumCfg.SteepnessBudget) or 0.68,
		0.05,
		0.85
	)
	for li = 1, #layerOrder do
		local layer = layerOrder[li]
		local indices = {}
		for i = 1, #waves do
			if waves[i].Layer == layer then
				indices[#indices + 1] = i
			end
		end
		if #indices > 0 then
			local layerBudget = totalBudget * (tonumber(layerSteepnessShare[layer]) or 0.0)
			local cap = clamp(tonumber(layerSteepnessCap[layer]) or 0.16, 0.02, 0.30)
			local assigned = {}
			for k = 1, #indices do
				assigned[k] = 0.0
			end
			local remaining = layerBudget
			for _ = 1, 8 do
				if remaining <= 1.0e-6 then break end
				local uncapped, physSum = {}, 0.0
				for k = 1, #indices do
					local w = waves[indices[k]]
					if assigned[k] < cap - 1.0e-6 then
						local phys = w.wavenumber * w.amplitude
						if phys > 1.0e-9 then
							uncapped[#uncapped + 1] = k
							physSum += phys
						end
					end
				end
				if #uncapped == 0 or physSum <= 1.0e-12 then break end
				local added = 0.0
				for _, k in ipairs(uncapped) do
					local w = waves[indices[k]]
					local phys = w.wavenumber * w.amplitude
					local add = math.min(remaining * phys / physSum, cap - assigned[k])
					assigned[k] += add
					added += add
				end
				remaining -= added
				if added <= 1.0e-8 then break end
			end
			for k = 1, #indices do
				local w = waves[indices[k]]
				w.steepness = assigned[k]
				local phys = w.wavenumber * w.amplitude
				w.Q = if phys > 1.0e-12 then assigned[k] / phys else 0.0
			end
		end
	end

	-- BreakThreshold from the profile maps to the Jacobian foam threshold
	-- (higher BreakThreshold = harder to break = sparser foam).
	local breakThreshold = tonumber(state.BreakThreshold) or 0.74
	local foamThreshold = clamp(0.70 - (breakThreshold - 0.74) * 0.50, 0.50, 0.80)
	local foamMultiplier = math.max(tonumber(state.Foam) or 1.0, 0.0)
	cfg.foamThreshold = foamThreshold
	if cfg.foamFalloff == nil then
		cfg.foamFalloff = waveSet.foamFalloffBase or 0.28
	end
	cfg.foamMultiplier = foamMultiplier
	cfg.maxSteepness = 0.85

	waveSet.foamMultiplier = foamMultiplier
	waveSet.breakThreshold = breakThreshold
	waveSet.foamThreshold = foamThreshold
	waveSet.stateSteepnessBudget = totalBudget
	waveSet.seaStateName = state.StateName or waveSet.seaStateName
	waveSet.seaStateTarget = state.TargetState or waveSet.seaStateTarget
	waveSet.seaStateTransitioning = state.Transitioning == true
	waveSet.rareStrength = rareStrength
	waveSet.rareActive = state.RareActive == true
	waveSet.rareBoost = rareBoost
	waveSet.rareSource = state.RareSource
	waveSet.layerMultipliers = {
		LongSwell = state.LongSwell,
		CrossSwell = state.CrossSwell,
		WindSea = state.WindSea,
		Chop = state.Chop,
		Foam = state.Foam,
		BreakThreshold = state.BreakThreshold,
		WindMultiplier = state.WindMultiplier,
	}
	waveSet._stateVersion = (waveSet._stateVersion or 0) + 1
	StormWaveSet.computeWaveMetrics(waveSet)
	return waveSet._stateVersion
end

-- Create the multi-layer wave set from the stable component bank.
local function constructSpectrum(waveSet, config, presetName)
	local spectrum = config.Spectrum
	if spectrum == nil or spectrum.ComponentBank == nil then
		return waveSet
	end
	local presetCfg = (config.PresetOverrides and config.PresetOverrides[presetName]) or {}
	local keys = presetCfg.ComponentKeys
	if keys == nil or #keys == 0 then
		return waveSet
	end
	local bankByKey = {}
	for i = 1, #spectrum.ComponentBank do
		local def = spectrum.ComponentBank[i]
		bankByKey[def.Key] = def
	end

	local profiles, controller = resolveSeaStateModules(config)
	local baselineName = (config.SeaState and config.SeaState.DefaultState) or "VeryRough"
	local baselineProfile = if profiles ~= nil then (profiles[baselineName] or profiles.VeryRough) else nil
	if baselineProfile == nil then
		baselineProfile = FALLBACK_BASELINE
	end
	local layerProfileKeys = spectrum.LayerProfileKeys or {}
	local function baselineMul(layer)
		local key = layerProfileKeys[layer] or layer
		local v = baselineProfile[key]
		if type(v) ~= "number" then
			v = 1.0
		end
		return v
	end

	local windAngle = tonumber(config.WindDirection) or DEFAULT_WIND_HEADING
	local swellAngle = tonumber(config.SwellDirection) or DEFAULT_SWELL_HEADING
	local layerBaseHeading = spectrum.LayerBaseHeading or {}
	local targetHs = math.max(tonumber(presetCfg.targetHs) or tonumber(spectrum.TargetHs) or 18.0, 0.01)
	local timeScale = math.max(tonumber(presetCfg.timeScale) or tonumber(config.TimeScale) or 1.0, 0.05)
	local peakWavelength = math.max(tonumber(spectrum.PeakWavelength) or 85.0, 1.0)
	local omegaRef = math.sqrt(GRAVITY * TWO_PI / peakWavelength)

	-- Active components in preset order + calibrated base amplitudes.
	local active = {}
	local rawEffectiveVar = 0.0
	for i = 1, #keys do
		local key = keys[i]
		local def = bankByKey[key]
		if def ~= nil then
			local mult = baselineMul(def.Layer)
			rawEffectiveVar += (def.NominalAmplitude * mult) ^ 2
			active[#active + 1] = def
		end
	end
	if rawEffectiveVar <= 1.0e-12 then
		waveSet._waves = {}
		return StormWaveSet.computeWaveMetrics(waveSet)
	end
	local targetVariance = targetHs * targetHs / 8.0
	local scaleA = math.sqrt(targetVariance / rawEffectiveVar)

	-- Class weights + rare long-swell escalation weights (2-3 largest long swells).
	local classWeights = {}
	local classCfg = presetCfg.WaveClasses
	if classCfg ~= nil then
		local sum = 0.0
		for cls in pairs(CLASS_INDEX) do
			local w = classCfg[cls] and tonumber(classCfg[cls].weight) or 0.0
			classWeights[cls] = w
			sum += w
		end
		if sum > 1.0e-9 then
			for cls in pairs(CLASS_INDEX) do
				classWeights[cls] = (classWeights[cls] or 0.0) / sum
			end
		end
	else
		local cw = spectrum.ClassWeights or {}
		for cls in pairs(CLASS_INDEX) do
			classWeights[cls] = tonumber(cw[cls]) or 0.0
		end
	end
	local longKeys = {}
	for i = 1, #active do
		if active[i].Layer == "LongSwell" then
			longKeys[#longKeys + 1] = active[i].Key
		end
	end
	local ESC_WEIGHTS = { 1.0, 0.84, 0.68 }
	local escalationWeights = {}
	for i = 1, #longKeys do
		escalationWeights[longKeys[i]] = ESC_WEIGHTS[math.min(i, #ESC_WEIGHTS)]
	end

	local envelopeCfg = spectrum.Envelope or {}
	local allWaves = {}
	local groupCounts = { 0, 0, 0, 0 }
	local now = 0.0
	pcall(function()
		now = workspace:GetServerTimeNow()
	end)

	for i = 1, #active do
		local def = active[i]
		local wavelength = math.max(tonumber(def.Wavelength) or 50.0, 2.0)
		local k = TWO_PI / wavelength
		local omega = math.sqrt(GRAVITY * k) -- == sqrt(g_m*k_m), 1 stud = 0.28 m
		local offset = math.rad(tonumber(def.DirectionOffsetDeg) or 0.0)
		local baseHeading = tonumber(layerBaseHeading[def.Layer])
		if baseHeading == nil then
			baseHeading = if def.Layer == "LongSwell" or def.Layer == "CrossSwell" then swellAngle else windAngle
		end
		local angle = baseHeading + offset
		local dx, dz = math.cos(angle), math.sin(angle)
		local baseAmp = math.max(tonumber(def.NominalAmplitude) or 1.0, 0.0) * scaleA
		local cls = def.Class or "medium"
		local isPacket = def.Envelope == true or type(def.Envelope) == "table"
		local w = {
			index = 0,
			Key = def.Key,
			Layer = def.Layer or "LongSwell",
			group = if isPacket then "rogue" else cls,
			groupIndex = CLASS_INDEX[cls] or 2,
			slot = i,
			wavelength = wavelength,
			wavenumber = k,
			frequencyRatio = omega / omegaRef,
			amplitude = baseAmp,
			baseAmplitude = baseAmp,
			directionX = dx,
			directionZ = dz,
			directionAngle = angle,
			baseDirectionX = dx,
			baseDirectionZ = dz,
			baseDirectionAngle = angle,
			phaseCorrection = 0,
			directionOffset = offset,
			spreadS = 0,
			phase = tonumber(def.Phase) or (i * 1.37),
			angularFrequency = omega,
			period = TWO_PI / omega,
			spectralWeight = 1.0,
			Q = 0.0,
			steepness = 0.0,
			packet = nil,
			Class = cls,
			classIndex = CLASS_INDEX[cls] or 2,
			classWeight = classWeights[cls] or 0.0,
			classAmplitude = tonumber(def.NominalAmplitude) or 1.0,
			escalationWeight = escalationWeights[def.Key] or 0.0,
		}
		if isPacket then
			local env = if type(def.Envelope) == "table" then def.Envelope else envelopeCfg
			local gs = (omega / (2.0 * k)) * (tonumber(env.groupSpeedScale) or 1.0)
			local wrapLen = math.max(tonumber(env.wrapLength) or 3200.0, 1.0)
			local realPeriod = wrapLen / math.max(gs * timeScale, 0.01)
			local tRef = math.floor(now / realPeriod) * realPeriod
			w.packet = {
				s0 = tonumber(env.s0) or 0.0,
				u0 = tonumber(env.u0) or 0.0,
				groupSpeed = gs,
				sigmaAlong = tonumber(env.sigmaAlong) or 230.0,
				sigmaCross = tonumber(env.sigmaCross) or 150.0,
				wrapLength = wrapLen,
				referenceTime = tRef,
			}
		end
		groupCounts[CLASS_INDEX[cls] or 2] = (groupCounts[CLASS_INDEX[cls] or 2] or 0) + 1
		allWaves[#allWaves + 1] = w
	end

	for i = 1, #allWaves do
		allWaves[i].index = i
	end
	waveSet._waves = allWaves
	waveSet.classWeights = classWeights
	waveSet.spectrumCfg = spectrum
	waveSet.layerOrder = LAYER_ORDER
	waveSet.layerProfileKeys = layerProfileKeys
	waveSet.layerSteepnessShare = spectrum.LayerSteepnessShare or {}
	waveSet.layerSteepnessCap = spectrum.LayerSteepnessCap or {}
	waveSet.seaStateBaseline = baselineProfile
	waveSet.seaStateBaselineName = baselineName
	waveSet.seaStateProfiles = profiles
	waveSet.seaStateController = controller
	waveSet.foamFalloffBase = tonumber(config.FoamSourceFalloff) or 0.28
	waveSet.config.groupCounts = groupCounts

	waveSet.stateSync = function(t, force)
		if waveSet._stateSyncLocked and not force then
			return waveSet._stateVersion or 0
		end
		local tick = math.floor((tonumber(t) or 0.0) / STATE_TICK)
		if not force and waveSet._stateTick == tick then
			return waveSet._stateVersion or 0
		end
		local state = nil
		local ctrl = waveSet.seaStateController
		if ctrl ~= nil and type(ctrl.getStateAt) == "function" then
			local ok, res = pcall(ctrl.getStateAt, t)
			if ok and type(res) == "table" then
				state = res
			end
		end
		if state == nil then
			state = table.clone(waveSet.seaStateBaseline or FALLBACK_BASELINE)
			state.RareStrength = 0.0
			state.RareBoost = 0.0
			state.StateName = waveSet.seaStateBaselineName or baselineName
			state.TargetState = state.StateName
		end
		waveSet._stateTick = tick
		StormWaveSet.applySeaState(waveSet, state, t)
		StormWaveSet.refreshWindShift(waveSet, 0, 0)
		return waveSet._stateVersion or 0
	end

	local initialState = nil
	if controller ~= nil and type(controller.getStateAt) == "function" then
		local ok, res = pcall(controller.getStateAt, now)
		if ok and type(res) == "table" then
			initialState = res
		end
	end
	if initialState == nil then
		initialState = table.clone(baselineProfile)
		initialState.RareStrength = 0.0
		initialState.RareBoost = 0.0
		initialState.StateName = baselineName
		initialState.TargetState = baselineName
	end
	waveSet._stateTick = math.floor(now / STATE_TICK)
	StormWaveSet.applySeaState(waveSet, initialState, now)
	StormWaveSet.refreshWindShift(waveSet, 0, 0)
	return waveSet
end

function StormWaveSet.create(OceanWaves, config, presetName)
	local wavePreset = presetName or config.WavePreset or "stormy"
	local lookupPreset = WAVE_PRESET_ALIAS[wavePreset] or wavePreset
	local presetOverrides = (config.PresetOverrides and config.PresetOverrides[lookupPreset]) or {}
	local overrides = {}
	for k, v in pairs(config.WaveOverrides or {}) do
		overrides[k] = v
	end
	for k, v in pairs(presetOverrides) do
		overrides[k] = v
	end
	overrides.seed = config.Seed
	overrides.windDirection = config.WindDirection
	overrides.windSpeed = config.WindSpeed
	overrides.waveCount = 10
	overrides.seaDepth = config.SeaDepth
	overrides.foamThreshold = config.FoamSourceThreshold
	overrides.foamFalloff = config.FoamSourceFalloff
	overrides.steepness = tonumber(presetOverrides.steepness) or tonumber(config.SteepnessBudget) or 0.68
	overrides.maxSteepness = 0.97
	overrides.perWaveSteepnessCap = 0.25
	overrides.timeScale = tonumber(presetOverrides.timeScale) or tonumber(config.TimeScale) or 1.0
	overrides.amplitudeScale = 1.0

	local island = config.Island
	if island ~= nil and island.Enabled ~= false and config.IslandShoalEnabled ~= false then
		overrides.depthFunction = function(x, z)
			return StormWaveSet.depthAt(config, x, z)
		end
		overrides.shoalTransition = island.ShoalTransition or 0.85
		overrides.maxShoalGain = island.MaxShoalGain or 1.7
		overrides.shoalSteepnessBoost = island.ShoalSteepnessBoost or 0.55
	end
	overrides.islandShoalEnabled = config.IslandShoalEnabled ~= false

	local waves = OceanWaves.createWaveSet(lookupPreset, overrides)
	if config.Spectrum ~= nil and config.Spectrum.ComponentBank ~= nil then
		waves = constructSpectrum(waves, config, lookupPreset)
	else
		-- Legacy fallback: filter unresolved wavelengths and redistribute steepness.
		local minLen = config.FilterWavelength or 0
		if minLen > 0 then
			local kept = {}
			for _, w in ipairs(waves._waves or {}) do
				if w.wavelength >= minLen and w.amplitude > 1.0e-6 then
					kept[#kept + 1] = w
				end
			end
			waves._waves = kept
		end
		waves = StormWaveSet.computeWaveMetrics(waves)
	end
	return waves
end

return StormWaveSet
