--!strict
--[[
	StormSkyMotion — single centralized client motion controller for every
	storm-sky card (cloud layers, storm wall, shelf, mammatus, scud, dark rain
	cores and rain-curtain billboards) plus the shared wind sampler.

	Design rules:
	  * ONE update() pass per frame over one flat list of sky cards; no per-mesh
	    loops, no per-frame instance creation and no per-frame table allocation.
	  * Motion is a closed-form function of server time (the caller passes
	    `time` = Workspace:GetServerTimeNow() - sessionStart, and `driftClock` =
	    the integral of the gusting wind speed over server-time deltas since
	    session start). Nothing is step-accumulated from frame dt, so the storm
	    rhythm is deterministic from the server clock and cannot drift; because
	    the clock starts at 0 each session the composed azimuths (wall focus,
	    shelf arc, mammatus patch) stay where the builder put them.
	  * windClockBetween() is the analytic integral of the preset's gusting
	    wind speed (same wave used by StormWeather's wind hints / GlobalWind),
	    evaluated per server-time delta so preset blends stay continuous, and
	    every layer's speed follows the wind vector that also drives rain.
	  * Layers have independent drift rates and directions-of-weight
	    (ceiling < canopy < wall < shelf < scud), scaled by preset wind speed
	    and cloud.driftSpeed; gusts add radial/vertical sway and roll.
	  * Lightning reveals cloud volume through existing StormLightningFlash /
	    StormSheetFlash values passed in as boltEnv / sheetEnv: bolts lift
	    every card, sheet flashes lift the storm-wall side facing the flash.
	  * Update tiers: slow high layers can refresh CFrames every 2nd/3rd frame
	    on medium/low quality without visible stepping (updateEvery).
]]

local StormSkyConfig = require(script.Parent.StormSkyConfig)

export type WindLike = {
	direction: Vector3,
	speed: number,
	storminess: number,
	gustAmplitude: number,
}

export type CloudLike = {
	coverage: number,
	cardTint: Color3,
	driftSpeed: number,
	breathAmplitude: number,
	breathSpeed: number,
}

export type RainLike = {
	slant: number,
	farRate: number,
}

export type MotionPreset = {
	cloud: CloudLike,
	wind: WindLike,
	rain: RainLike,
}

export type WindSample = {
	direction: Vector3,
	speed: number,
	storminess: number,
	gust: number,
}

export type SkyCard = {
	part: BasePart,
	gui: SurfaceGui,
	label: ImageLabel,
	kind: string,
	layer: string,
	azimuth: number,
	radius: number,
	centerY: number,
	threshold: number,
	baseOpacity: number,
	driftRate: number,
	spin: number,
	bobAmp: number,
	bobSpeed: number,
	bobPhase: number,
	swayAmp: number,
	swayY: number,
	rollBase: number,
	rollAmp: number,
	rollRate: number,
	rollPhase: number,
	tilt: number,
	isCeiling: boolean,
	isCurtain: boolean,
	rainCoupled: boolean,
	usePresetTint: boolean,
	tintMul: Color3,
	flashWeight: number,
	sheetWeight: number,
	updateEvery: number,
	frameOffset: number,
	-- cached visual state (avoids redundant property writes)
	lastTransparency: number,
	lastBrightness: number,
	lastTintR: number,
	lastTintG: number,
	lastTintB: number,
}

export type CardInit = {
	part: BasePart,
	gui: SurfaceGui,
	label: ImageLabel,
	kind: string,
	layer: string,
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
	phase: number?,
	isCeiling: boolean?,
	isCurtain: boolean?,
	rainCoupled: boolean?,
	usePresetTint: boolean?,
	updateEvery: number?,
	frameOffset: number?,
}

local REFERENCE_WIND_SPEED = StormSkyConfig.ReferenceWindSpeed
local GLOBAL_GAIN = StormSkyConfig.Flash.GlobalGain
local CARD_BOOST = StormSkyConfig.Flash.CardBoost
local CURTAIN_BOOST = StormSkyConfig.Flash.CurtainBoost
local SHEET_GAIN = StormSkyConfig.Flash.SheetFacingGain

local function gustWave(time: number): number
	return 0.6 * math.sin(time * 0.72) + 0.4 * math.sin(time * 1.93 + 1.3)
end

local function smoothstep01(value: number): number
	local t = math.clamp(value, 0, 1)
	return t * t * (3 - 2 * t)
end

local function coverageAlpha(coverage: number, threshold: number): number
	local band = (coverage - threshold + 0.12) / 0.24
	return smoothstep01(band)
end

local function flatWind(direction: Vector3): Vector3
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.001 then
		return Vector3.new(22, 0, -10).Unit
	end
	return flat.Unit
end

-- Deterministic gusting wind sample at server time `time` (same formula the
-- controller has always used for hints / GlobalWind).
local function sampleWind(preset: MotionPreset, time: number): WindSample
	local wind = preset.wind
	local wave = gustWave(time)
	local flat = flatWind(wind.direction)
	local direction = CFrame.Angles(0, math.rad(5.5) * wave, 0):VectorToWorldSpace(flat)
	local speed = math.max(0, wind.speed * (1 + wind.gustAmplitude * wave))
	return {
		direction = direction,
		speed = speed,
		storminess = wind.storminess,
		gust = wave,
	}
end

-- Antiderivative of wind.speed * (1 + gustAmplitude * gustWave) with respect
-- to local time, normalised to "reference wind-seconds" and scaled by
-- cloud.driftSpeed. Units: drift-seconds (multiply by a layer's drift rate
-- (rad/s) to get radians; multiply by cloud spin for ceiling yaw).
local function windClock(preset: MotionPreset, time: number): number
	local wind = preset.wind
	local amp = wind.gustAmplitude
	local integrated = time
		- amp * (0.6 / 0.72 * math.cos(time * 0.72) + 0.4 / 1.93 * math.cos(time * 1.93 + 1.3))
	local driftSpeed = preset.cloud.driftSpeed
	return integrated * (wind.speed / REFERENCE_WIND_SPEED) * driftSpeed
end

-- Exact wind-clock advance between two local server times under one preset.
-- Used incrementally by the controller so a preset blend changes the drift
-- speed smoothly instead of re-scaling an absolute clock.
local function windClockBetween(preset: MotionPreset, time0: number, time1: number): number
	return windClock(preset, time1) - windClock(preset, time0)
end

-- Single source of truth for rain/sheet/curtain lean (matches preset wind).
local function fallDirection(preset: MotionPreset, windDirectionOverride: Vector3?): Vector3
	-- Optional override lets StormWeatherDirector align rain/curtain lean with
	-- the blended Workspace.GlobalWind vector (no separate wind source).
	local dir = if windDirectionOverride ~= nil then windDirectionOverride else preset.wind.direction
	local flat = flatWind(dir)
	local slant = preset.rain.slant
	local fall = Vector3.new(flat.X * slant, -1, flat.Z * slant)
	return fall.Unit
end

local function makeCard(init: CardInit): SkyCard
	local layerMotion: StormSkyConfig.LayerMotion = (StormSkyConfig.Layers :: any)[init.layer] or StormSkyConfig.Layers.canopy
	local phase = init.phase or 0
	return {
		part = init.part,
		gui = init.gui,
		label = init.label,
		kind = init.kind,
		layer = init.layer,
		azimuth = init.azimuth,
		radius = init.radius,
		centerY = init.centerY,
		threshold = init.threshold,
		baseOpacity = init.baseOpacity,
		driftRate = init.driftRate or layerMotion.drift,
		spin = init.spin or 0,
		bobAmp = init.bobAmp or layerMotion.bobAmp,
		bobSpeed = layerMotion.bobSpeed,
		bobPhase = phase,
		swayAmp = layerMotion.swayAmp,
		swayY = layerMotion.swayY,
		rollBase = init.rollBase or 0,
		rollAmp = init.rollAmp or layerMotion.rollAmp,
		rollRate = layerMotion.rollRate,
		rollPhase = phase * 1.7 + 0.6,
		tilt = init.tilt or 0,
		isCeiling = init.isCeiling == true,
		isCurtain = init.isCurtain == true,
		rainCoupled = init.rainCoupled == true,
		usePresetTint = init.usePresetTint ~= false,
		tintMul = init.tintMul,
		flashWeight = init.flashWeight,
		sheetWeight = init.sheetWeight,
		updateEvery = math.max(1, init.updateEvery or 1),
		frameOffset = init.frameOffset or 0,
		lastTransparency = -1,
		lastBrightness = -1,
		lastTintR = -1,
		lastTintG = -1,
		lastTintB = -1,
	}
end

-- ---------------------------------------------------------------------------
-- Centralized update: every sky card CFrame + visual state in one pass.
-- ---------------------------------------------------------------------------
local function update(
	cards: { SkyCard },
	cameraPosition: Vector3,
	time: number,
	driftClock: number,
	preset: MotionPreset,
	frame: number,
	boltEnv: number,
	sheetEnv: number,
	sheetAzimuth: number,
	visualDirty: boolean,
	rainCycle: number?
): number
	local clock = driftClock
	local gust = gustWave(time)
	local coverage = preset.cloud.coverage
	local cardTint = preset.cloud.cardTint
	-- Curtain visibility follows the storm's rain intensity (preset farRate)
	-- multiplied by the rain cycle factor, so curtains disappear completely
	-- during the dry pause and return with the ramp. Independent of the
	-- particle-rate quality scale, so every tier keeps the rain silhouettes.
	-- Storm farRate=140 -> full curtain opacity.
	local rainFactor = math.clamp(preset.rain.farRate / 140, 0, 1)
	if rainCycle ~= nil then
		rainFactor = rainFactor * math.clamp(rainCycle, 0, 1)
	end
	local fall = fallDirection(preset)
	local sin = math.sin
	local cos = math.cos
	local camX = cameraPosition.X
	local camY = cameraPosition.Y
	local camZ = cameraPosition.Z
	local published = 0

	for _, card in cards do
		local updateNow = card.updateEvery <= 1 or ((frame + card.frameOffset) % card.updateEvery) == 0
		if updateNow then
			published += 1
			local angle = card.azimuth - clock * card.driftRate
			local breath = sin(time * card.bobSpeed + card.bobPhase) * card.bobAmp
			if card.isCeiling then
				local alt = card.centerY + breath + gust * card.swayY
				card.part.CFrame = CFrame.new(camX, camY + alt, camZ)
					* CFrame.Angles(0, card.azimuth - clock * card.spin, 0)
			else
				local radial = card.radius
					+ sin(time * card.bobSpeed * 0.62 + card.bobPhase) * card.bobAmp * 1.5
					+ gust * card.swayAmp
				if radial < 40 then
					radial = 40
				end
				local px = camX + cos(angle) * radial
				local pz = camZ + sin(angle) * radial
				local py = card.centerY + breath + gust * card.swayY
				if card.isCurtain then
					-- Camera-facing rain shaft leaned onto the shared fall vector.
					local cf = CFrame.lookAt(Vector3.new(px, py, pz), Vector3.new(camX, py, camZ))
					local roll = math.atan2(fall:Dot(cf.RightVector), -fall:Dot(cf.UpVector))
					card.part.CFrame = cf * CFrame.Angles(0, 0, roll)
				else
					local cf = CFrame.lookAt(Vector3.new(px, py, pz), cameraPosition)
					local roll = card.rollBase + sin(time * card.rollRate + card.rollPhase) * card.rollAmp
					if card.tilt ~= 0 or roll ~= 0 then
						cf = cf * CFrame.Angles(card.tilt, 0, roll)
					end
					card.part.CFrame = cf
				end
			end
		end

		if visualDirty then
			local alpha = coverageAlpha(coverage, card.threshold) * card.baseOpacity
			if card.rainCoupled then
				alpha *= rainFactor
			end
			if alpha < 0.01 then
				if card.lastTransparency ~= 1 then
					card.label.ImageTransparency = 1
					card.lastTransparency = 1
				end
				if card.lastBrightness ~= 1 then
					card.gui.Brightness = 1
					card.lastBrightness = 1
				end
			else
				local localLift = boltEnv * GLOBAL_GAIN * card.flashWeight
				if sheetEnv > 0.0005 then
					local angle = card.azimuth - clock * card.driftRate
					local facing = if card.isCeiling then 0.45 else 0.5 + 0.5 * cos(angle - sheetAzimuth)
					localLift += sheetEnv * facing * facing * card.sheetWeight * SHEET_GAIN
				end

				local transparency = 1 - alpha
				if math.abs(transparency - card.lastTransparency) >= 0.004 then
					card.label.ImageTransparency = transparency
					card.lastTransparency = transparency
				end

				local tr: number
				local tg: number
				local tb: number
				if card.usePresetTint then
					tr = math.min(cardTint.R * card.tintMul.R, 1)
					tg = math.min(cardTint.G * card.tintMul.G, 1)
					tb = math.min(cardTint.B * card.tintMul.B, 1)
				else
					tr = card.tintMul.R
					tg = card.tintMul.G
					tb = card.tintMul.B
				end
				if
					math.abs(tr - card.lastTintR) >= 0.004
					or math.abs(tg - card.lastTintG) >= 0.004
					or math.abs(tb - card.lastTintB) >= 0.004
				then
					card.lastTintR = tr
					card.lastTintG = tg
					card.lastTintB = tb
					card.label.ImageColor3 = Color3.new(tr, tg, tb)
				end

				local boost = if card.isCurtain then CURTAIN_BOOST else CARD_BOOST
				local brightness = 1 + math.clamp(localLift, 0, 1.2) * boost
				if math.abs(brightness - card.lastBrightness) >= 0.004 then
					card.gui.Brightness = brightness
					card.lastBrightness = brightness
				end
			end
		end
	end
	return published
end

local StormSkyMotion = {
	gustWave = gustWave,
	sampleWind = sampleWind,
	windClock = windClock,
	windClockBetween = windClockBetween,
	fallDirection = fallDirection,
	coverageAlpha = coverageAlpha,
	makeCard = makeCard,
	update = update,
}

return StormSkyMotion
