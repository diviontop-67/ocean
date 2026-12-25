-- Pure Lune validation for OceanWaveTransport:
--   * deep-water Stokes drift formula, depth attenuation, cap, time scaling
--   * component naming conventions and direction normalisation
--   * finite-depth Stokes profile guards
--   * deterministic, bounded, depth-attenuated background current
--   * totalSurfaceDrift combination + bounded windage
-- Run: lune run tests/test_ocean_transport.luau

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
CFrame = roblox.CFrame
Color3 = roblox.Color3

local Transport = require("../src/shared/OceanWaveTransport")

local passed = 0
local failed = 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end
local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
local function near(a, b, eps)
	return finite(a) and finite(b) and math.abs(a - b) <= (eps or 1e-6)
end
local function finiteVec(v)
	return typeof(v) == "Vector3" and finite(v.X) and finite(v.Y) and finite(v.Z)
end
local function nearVec(a, b, eps)
	return finiteVec(a) and finiteVec(b) and (a - b).Magnitude <= (eps or 1e-5)
end

local G = Transport.GravityStudsPerSecond2
local TWO_PI = 2 * math.pi

-- Deep-water Stokes drift formula --------------------------------------------
local wavelength = 100
local amplitude = 2
local k = TWO_PI / wavelength
local omega = math.sqrt(G * k)
local waveX = {
	amplitude = amplitude,
	wavelength = wavelength,
	directionX = 1,
	directionZ = 0,
}
local drift = Transport.deepWaterStokesDrift({ waveX }, 0, 100, 1)
local expectedSpeed = amplitude * amplitude * omega * k
check(finiteVec(drift), "stokes drift finite")
check(near(drift.X, expectedSpeed, 1e-6), "stokes drift matches a^2*omega*k at surface")
check(near(drift.Y, 0, 1e-9), "stokes drift has zero vertical")
check(near(drift.Z, 0, 1e-9), "stokes drift follows +X direction")

-- depth attenuation exp(-2kd)
local depth1 = 1 / k -- 2kd = 2 -> exp(-2)
local driftDepth = Transport.deepWaterStokesDrift({ waveX }, depth1, 100, 1)
check(near(driftDepth.X, expectedSpeed * math.exp(-2), 1e-6), "stokes depth attenuation exp(-2kd)")
local driftDepth2 = Transport.deepWaterStokesDrift({ waveX }, 2 * depth1, 100, 1)
check(near(driftDepth2.X, expectedSpeed * math.exp(-4), 1e-6), "stokes deeper attenuation exp(-4kd)")
check(Transport.deepWaterStokesDrift({ waveX }, 1e6, 100, 1).Magnitude == 0, "very deep water -> zero drift")
check(nearVec(Transport.deepWaterStokesDrift({ waveX }, -5, 100, 1), drift, 1e-6), "negative depth clamps to surface (no amplification)")

-- timeScale multiplies omega
local driftFast = Transport.deepWaterStokesDrift({ waveX }, 0, 100, 2)
check(near(driftFast.X, expectedSpeed * 2, 1e-6), "timeScale scales omega")
check(Transport.deepWaterStokesDrift({ waveX }, 0, 100, 0).Magnitude == 0, "zero timeScale -> zero")
check(nearVec(Transport.deepWaterStokesDrift({ waveX }, 0, 100, -3), Vector3.new(0, 0, 0)), "negative timeScale -> zero")

-- maxSpeed cap
local capped = Transport.deepWaterStokesDrift({ waveX }, 0, 0.1, 1)
check(capped.Magnitude <= 0.100001, "stokes speed cap applied")
check(near(capped.Magnitude, 0.1, 1e-6), "stokes speed reaches cap")
check(Transport.deepWaterStokesDrift({ waveX }, 0, 0, 1).Magnitude == 0, "zero cap -> zero")
check(nearVec(Transport.deepWaterStokesDrift({ waveX }, 0, -1, 1), Vector3.new(0, 0, 0)), "negative cap -> zero")

-- Multiple components & vector directions
local waveZ = {
	Amplitude = 1,
	Wavelength = 50,
	Direction = Vector2.new(0, 1),
}
local kZ = TWO_PI / 50
local omegaZ = math.sqrt(G * kZ)
local multi = Transport.deepWaterStokesDrift({ waveX, waveZ }, 0, 100, 1)
check(near(multi.X, expectedSpeed, 1e-6), "multi component X sum")
check(near(multi.Z, 1 * 1 * omegaZ * kZ, 1e-6), "multi component Z sum")
local opposite = Transport.deepWaterStokesDrift({
	{ amplitude = 1, wavelength = 40, directionX = 1, directionZ = 0 },
	{ amplitude = 1, wavelength = 40, directionX = -1, directionZ = 0 },
}, 0, 100, 1)
check(opposite.Magnitude < 1e-6, "opposite components cancel")
local diagonal = Transport.deepWaterStokesDrift({
	{ amplitude = 1, wavelength = 80, directionX = 3, directionZ = 4 },
}, 0, 100, 1)
check(near(diagonal.X / diagonal.Z, 3 / 4, 1e-6), "direction normalized ratio preserved")
check(near(diagonal.Magnitude, 1 * 1 * math.sqrt(G * (TWO_PI / 80)) * (TWO_PI / 80), 1e-6), "direction normalized magnitude")

-- Config-style names + explicit angular frequency + k override
local configWave = {
	BaseAmplitude = 1.5,
	Wavelength = 60,
	AngularFrequency = 2.0,
	Direction = Vector2.new(1, 0),
}
local configExpected = 1.5 * 1.5 * 2.0 * (TWO_PI / 60)
check(near(Transport.deepWaterStokesDrift({ configWave }, 0, 100, 1).X, configExpected, 1e-6), "config fields and explicit omega")
local kOverride = { amplitude = 1, k = 0.5, angularFrequency = 1, directionX = 1, directionZ = 0 }
check(near(Transport.deepWaterStokesDrift({ kOverride }, 0, 100, 1).X, 1 * 1 * 1 * 0.5, 1e-6), "explicit k override")

-- Guards
check(finiteVec(Transport.deepWaterStokesDrift(nil, 0, 100, 1)), "nil components finite")
check(Transport.deepWaterStokesDrift({}, 0, 100, 1).Magnitude == 0, "empty components -> zero")
check(Transport.deepWaterStokesDrift({ { amplitude = 0, wavelength = 50 } }, 0, 100, 1).Magnitude == 0, "zero amplitude -> zero")
check(Transport.deepWaterStokesDrift({ { amplitude = 2, wavelength = 0 } }, 0, 100, 1).Magnitude == 0, "zero wavelength -> zero")
check(Transport.deepWaterStokesDrift({ { amplitude = 2, wavelength = 50, directionX = 0, directionZ = 0 } }, 0, 100, 1).Magnitude == 0, "zero direction skipped")
local nanComp = { amplitude = 0 / 0, wavelength = 50, directionX = 1, directionZ = 0 }
check(Transport.deepWaterStokesDrift({ nanComp }, 0, 100, 1).Magnitude == 0, "NaN amplitude skipped")
local goodThenBad = Transport.deepWaterStokesDrift({
	{ amplitude = 1, wavelength = 50, directionX = 1, directionZ = 0 },
	{ amplitude = 0 / 0, wavelength = 50, directionX = 1, directionZ = 0 },
}, 0, 100, 1)
check(finiteVec(goodThenBad) and goodThenBad.X > 0, "bad component does not poison sum")
check(finiteVec(Transport.deepWaterStokesDrift({ waveX }, 0 / 0, 100, 1)), "NaN depth finite")
check(finiteVec(Transport.deepWaterStokesDrift({ waveX }, 0, 0 / 0, 0 / 0)), "NaN cap/timescale finite")
-- Single component table (non-array)
check(near(Transport.deepWaterStokesDrift(waveX, 0, 100, 1).X, expectedSpeed, 1e-6), "single component table accepted")

-- Finite-depth Stokes drift ------------------------------------------------
local fdWave = { amplitude = 1, wavelength = 50, directionX = 1, directionZ = 0 }
local deepRef = Transport.deepWaterStokesDrift({ fdWave }, 0, 100, 1)
local shallowSurface = Transport.finiteDepthStokesDrift({ fdWave }, 10, 0, 100, 1)
check(finiteVec(shallowSurface), "finite-depth surface finite")
check(shallowSurface.X > deepRef.X, "shallow finite depth amplifies surface Stokes drift")
local shallowMid = Transport.finiteDepthStokesDrift({ fdWave }, 10, 5, 100, 1)
local shallowBottom = Transport.finiteDepthStokesDrift({ fdWave }, 10, 10, 100, 1)
check(shallowMid.X < shallowSurface.X and shallowMid.X > 0, "finite-depth mid-depth decays")
check(shallowBottom.X < shallowMid.X and shallowBottom.X > 0, "finite-depth bottom smaller but positive")
check(nearVec(Transport.finiteDepthStokesDrift({ fdWave }, 10, -5, 100, 1), shallowSurface, 1e-6), "negative depth clamps to surface in finite depth")
check(nearVec(Transport.finiteDepthStokesDrift({ fdWave }, 10, 999, 100, 1), shallowBottom, 1e-6), "depth beyond bottom clamps to bottom")
local deepWaterH = Transport.finiteDepthStokesDrift({ fdWave }, 1000, 0, 100, 1)
check(near(deepWaterH.X, deepRef.X, 1e-3), "large waterDepth approaches deep-water drift")
check(nearVec(Transport.finiteDepthStokesDrift({ fdWave }, 0, 0, 100, 1), deepRef, 1e-6), "zero waterDepth falls back to deep")
check(nearVec(Transport.finiteDepthStokesDrift({ fdWave }, math.huge, 0, 100, 1), deepRef, 1e-6), "infinite waterDepth falls back to deep")
check(finiteVec(Transport.finiteDepthStokesDrift({ fdWave }, -5, 3, 100, 1)), "negative waterDepth finite")
check(finiteVec(Transport.finiteDepthStokesDrift({ fdWave }, 1e-7, 0, 100, 1)), "tiny waterDepth shallow limit finite")
check(Transport.finiteDepthStokesDrift({ fdWave }, 10, 0, 0.01, 1).Magnitude <= 0.010001, "finite-depth cap applied")
check(finiteVec(Transport.finiteDepthStokesDrift({ fdWave }, 10, 0 / 0, 100, 1)), "finite-depth NaN depth finite")
check(Transport.finiteDepthStokesDrift({ fdWave }, 10, 0, 100, 0).Magnitude == 0, "finite-depth zero timeScale -> zero")

-- Background current ---------------------------------------------------------
local staticOpts = {
	current = Vector3.new(1.2, 0, 0),
	tidalAmplitude = 0,
	maxSpeed = 10,
}
local staticA = Transport.backgroundCurrent(10, 20, 5, 0, staticOpts)
local staticB = Transport.backgroundCurrent(10, 20, 5, 0, staticOpts)
check(finiteVec(staticA), "background current finite")
check(nearVec(staticA, staticB, 0), "background current deterministic")
check(nearVec(staticA, Vector3.new(1.2, 0, 0), 1e-6), "direct current vector returned")
check(near(staticA.Y, 0, 1e-9), "background current is horizontal")

local dirXOpts = { speed = 2, direction = Vector2.new(1, 0), tidalAmplitude = 0, maxSpeed = 10 }
check(nearVec(Transport.backgroundCurrent(0, 0, 0, 0, dirXOpts), Vector3.new(2, 0, 0), 1e-6), "direction Vector2 + speed")
local angleOpts = { speed = 2, direction = 0, tidalAmplitude = 0, maxSpeed = 10 }
check(nearVec(Transport.backgroundCurrent(0, 0, 0, 0, angleOpts), Vector3.new(2, 0, 0), 1e-6), "direction angle 0 -> +X")
local customXZ = { currentX = 0.4, currentZ = -0.8, tidalAmplitude = 0, maxSpeed = 10 }
check(nearVec(Transport.backgroundCurrent(0, 0, 0, 0, customXZ), Vector3.new(0.4, 0, -0.8), 1e-6), "currentX/currentZ direct")

-- Tidal spatial/temporal variation, smoothness and boundedness
local tidalOpts = {
	speed = 1.0,
	direction = Vector2.new(1, 0),
	tidalAmplitude = 0.4,
	tidalPeriod = 12,
	tidalWavelength = 160,
	maxSpeed = 2.0,
}
local p0 = Transport.backgroundCurrent(0, 0, 0, 0, tidalOpts)
local pT = Transport.backgroundCurrent(0, 0, 3, 0, tidalOpts)
local pX = Transport.backgroundCurrent(20, 0, 0, 0, tidalOpts)
local pX2 = Transport.backgroundCurrent(0.25, 0, 0, 0, tidalOpts)
check(p0 ~= pT, "background changes with time")
check(p0 ~= pX, "background changes with position")
check((p0 - pX2).Magnitude < 0.05, "background varies smoothly over short distance")
check(p0.X >= -2.000001 and p0.X <= 2.000001 and p0.Z >= -2.000001 and p0.Z <= 2.000001, "background components bounded")
for i = 0, 40 do
	local sample = Transport.backgroundCurrent(i * 3.1, -i * 2.3, i * 0.45, 0, tidalOpts)
	check(finiteVec(sample) and sample.Magnitude <= 2.000001, "background bounded across samples")
end
local tightCap = { speed = 5, tidalAmplitude = 5, tidalPeriod = 4, maxSpeed = 0.75 }
for i = 0, 20 do
	local sample = Transport.backgroundCurrent(i * 11, i * 7, i * 0.7, 0, tightCap)
	check(sample.Magnitude <= 0.750001, "background respects maxSpeed cap")
end
check(near(Transport.backgroundCurrent(0, 0, 0, 0, { speed = 5, tidalAmplitude = 0, maxSpeed = 0.5 }).Magnitude, 0.5, 1e-6), "prevailing speed capped")

-- Depth attenuation
local surf = Transport.backgroundCurrent(15, -8, 4, 0, tidalOpts)
local mid = Transport.backgroundCurrent(15, -8, 4, 24, tidalOpts)
local deep = Transport.backgroundCurrent(15, -8, 4, 240, tidalOpts)
check(mid.Magnitude < surf.Magnitude, "background attenuates with depth 24")
check(deep.Magnitude < mid.Magnitude, "background attenuates with depth 240")
check(deep.Magnitude < 1e-3, "deep background near zero")
check(nearVec(Transport.backgroundCurrent(15, -8, 4, -5, tidalOpts), surf, 1e-6), "negative depth clamps to surface")
check(Transport.backgroundCurrent(15, -8, 4, 10, { current = Vector3.new(1, 0, 0), tidalAmplitude = 0, depthScale = 0 }).Magnitude == 0, "depthScale 0 kills flow below surface")
check(Transport.backgroundCurrent(0, 0, 0, 0, { current = Vector3.new(1, 0, 0), tidalAmplitude = 0, maxSpeed = 0 }).Magnitude == 0, "background maxSpeed 0 -> zero")

-- Option aliases and 4th-arg opts convenience
local optsAsDepth = { currentZ = 1.5, tidalAmplitude = 0, maxSpeed = 4 }
check(nearVec(Transport.backgroundCurrent(0, 0, 0, optsAsDepth), Vector3.new(0, 0, 1.5), 1e-6), "opts accepted as 4th argument")
local prevailingAlias = { prevailing = Vector2.new(0, 2), tidalAmplitude = 0, maxSpeed = 4 }
check(nearVec(Transport.backgroundCurrent(0, 0, 0, 0, prevailingAlias), Vector3.new(0, 0, 2), 1e-6), "prevailing Vector2 alias")
local tsA = Transport.backgroundCurrent(5, 5, 1, 0, tidalOpts)
local tsB = Transport.backgroundCurrent(5, 5, 2, 0, {
	speed = tidalOpts.speed,
	direction = tidalOpts.direction,
	tidalAmplitude = tidalOpts.tidalAmplitude,
	tidalPeriod = tidalOpts.tidalPeriod,
	tidalWavelength = tidalOpts.tidalWavelength,
	maxSpeed = tidalOpts.maxSpeed,
	timeScale = 0.5,
})
check(nearVec(tsA, tsB, 1e-6), "background timeScale 0.5 at t=1 equals t=0.5")
check(finiteVec(Transport.backgroundCurrent(0 / 0, 0 / 0, 0 / 0, 0, nil)), "NaN coordinates fall back finite")
check(finiteVec(Transport.backgroundCurrent(1, 2, 3, 4, nil)), "default opts finite")
check(Transport.backgroundCurrent(1, 2, 3, 4, nil).Magnitude <= Transport.DEFAULT_BACKGROUND_MAX_SPEED + 1e-6, "default background bounded")

-- totalSurfaceDrift ----------------------------------------------------------
local comps = {
	{ amplitude = 1.5, wavelength = 80, directionX = 1, directionZ = 0.2 },
	{ Amplitude = 0.7, Wavelength = 35, Direction = Vector2.new(-0.3, 1) },
}
local comboOpts = {
	background = {
		current = Vector3.new(0.8, 0, -0.3),
		tidalAmplitude = 0.2,
		maxSpeed = 3,
	},
	maxStokesSpeed = 5,
	windVelocity = Vector3.new(20, 0, -10),
	windageFactor = 0.02,
	maxWindageSpeed = 1.0,
}
local x, z, t, depth = 12, -7, 4.2, 3
local bg = Transport.backgroundCurrent(x, z, t, depth, comboOpts.background)
local stm = Transport.deepWaterStokesDrift(comps, depth, comboOpts.maxStokesSpeed, 1)
local wind = Vector3.new(20, 0, -10) * 0.02 -- magnitude ~0.447 < cap 1
local total = Transport.totalSurfaceDrift(x, z, t, depth, comps, comboOpts)
check(finiteVec(total), "totalSurfaceDrift finite")
check(nearVec(total, bg + stm + wind, 1e-5), "total = background + stokes + windage")
check(near(total.Y, 0, 1e-9), "total drift horizontal")

local totalAgain = Transport.totalSurfaceDrift(x, z, t, depth, comps, comboOpts)
check(nearVec(total, totalAgain, 0), "totalSurfaceDrift deterministic")

-- Windage cap
local hugeWindOpts = {
	background = { current = Vector3.new(0, 0, 0), tidalAmplitude = 0 },
	maxStokesSpeed = 0,
	windVelocity = Vector3.new(500, 0, 500),
	windageFactor = 1,
	maxWindageSpeed = 1.25,
}
local cappedWind = Transport.totalSurfaceDrift(0, 0, 0, 0, nil, hugeWindOpts)
check(near(cappedWind.Magnitude, 1.25, 1e-5), "windage capped at maxWindageSpeed")
local directWind = Transport.totalSurfaceDrift(0, 0, 0, 0, nil, {
	background = { current = Vector3.new(0, 0, 0), tidalAmplitude = 0 },
	maxStokesSpeed = 0,
	windageVelocity = Vector3.new(3, 0, 4),
	maxWindageSpeed = 2,
})
check(near(directWind.Magnitude, 2, 1e-5), "direct windage velocity capped")
local dirSpeedWind = Transport.totalSurfaceDrift(0, 0, 0, 0, nil, {
	background = { current = Vector3.new(0, 0, 0), tidalAmplitude = 0 },
	maxStokesSpeed = 0,
	windDirection = 0,
	windSpeed = 10,
	windageFactor = 0.05,
	maxWindageSpeed = 5,
})
check(nearVec(dirSpeedWind, Vector3.new(0.5, 0, 0), 1e-6), "windDirection + windSpeed + factor")
local directWindageOpts = {
	background = { current = Vector3.new(0, 0, 0), tidalAmplitude = 0 },
	maxStokesSpeed = 0,
	windage = Vector3.new(0.2, 0, -0.4),
	maxWindageSpeed = 5,
}
check(nearVec(Transport.totalSurfaceDrift(0, 0, 0, 0, nil, directWindageOpts), Vector3.new(0.2, 0, -0.4), 1e-6), "windage Vector3 direct")
local windageTableOpts = {
	background = { current = Vector3.new(0, 0, 0), tidalAmplitude = 0 },
	maxStokesSpeed = 0,
	windage = 0.1,
	windVelocity = Vector3.new(4, 0, 0),
	maxWindageSpeed = 5,
}
check(nearVec(Transport.totalSurfaceDrift(0, 0, 0, 0, nil, windageTableOpts), Vector3.new(0.4, 0, 0), 1e-6), "numeric windage as factor")

-- Total cap and depth combination
local cappedTotal = Transport.totalSurfaceDrift(x, z, t, depth, comps, {
	background = { current = Vector3.new(2, 0, 0), tidalAmplitude = 0, maxSpeed = 10 },
	maxStokesSpeed = 10,
	windage = Vector3.new(2, 0, 0),
	maxWindageSpeed = 10,
	maxTotalSpeed = 0.5,
})
check(cappedTotal.Magnitude <= 0.500001, "maxTotalSpeed cap applied")
check(near(cappedTotal.Magnitude, 0.5, 1e-5), "maxTotalSpeed reached")

local nearSurfaceTotal = Transport.totalSurfaceDrift(15, -8, 4, 0, comps, tidalOpts)
local deepTotal = Transport.totalSurfaceDrift(15, -8, 4, 200, comps, tidalOpts)
check(finiteVec(deepTotal), "deep total finite")
check(deepTotal.Magnitude < nearSurfaceTotal.Magnitude + 1e-3, "depth attenuates total transport")

local noComponents = Transport.totalSurfaceDrift(15, -8, 4, 0, nil, tidalOpts)
check(nearVec(noComponents, Transport.backgroundCurrent(15, -8, 4, 0, tidalOpts), 1e-6), "nil components leaves background only")

local currentVectorOpts = {
	current = Vector3.new(0.9, 0, 0.1),
	tidalAmplitude = 0,
	maxStokesSpeed = 0,
	windage = Vector3.new(0, 0, 0),
	maxSpeed = 5,
}
check(
	nearVec(Transport.totalSurfaceDrift(0, 0, 0, 0, nil, currentVectorOpts), Vector3.new(0.9, 0, 0.1), 1e-6),
	"totalSurfaceDrift accepts current Vector3 directly"
)
check(finiteVec(Transport.totalSurfaceDrift(0 / 0, 0 / 0, 0 / 0, 0 / 0, comps, nil)), "totalSurfaceDrift NaN inputs finite")
check(finiteVec(Transport.totalSurfaceDrift(1, 2, 3, 4, {}, {})), "totalSurfaceDrift empty opts finite")

print(string.format("test_ocean_transport: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("test_ocean_transport failed: %d", failed))
end
