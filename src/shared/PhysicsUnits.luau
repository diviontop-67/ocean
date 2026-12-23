--!strict
--[[
PhysicsUnits - one unit / gravity policy for TEMPEST TIDE (Path A).

Roblox's documented standard scale:
  1 stud   = 0.28 m
  1 RMU    = 21.952 kg
  water density = 1.0 RMU/stud^3
  real gravity  = 9.80665 m/s^2
  => g in studs/s^2 = 9.80665 / 0.28 ~= 35.02375

This module is pure data + pure functions.  It does NOT write Workspace.Gravity;
the deploy/server boot sets Workspace.Gravity = 35.02 to match Path A.

Legacy note: OceanWaves.luau and StormWaveSet.luau keep their original
GRAVITY = 35.0357 (9.81 / 0.28) so the already-calibrated spectrum, the
fast renderer path and tests/test_sea_state_system.luau stay bit-compatible.
That is a 0.034% difference (~0.017% period difference: 200 studs -> 5.989 s
vs 5.990 s), well inside the ~5.99 s target and visually identical.
New code (WaveMath.WaveDebug.WaveSpectrumBuilder) uses GravityStudsPerSecond2.
]]

local PhysicsUnits = {}

PhysicsUnits.MetersPerStud = 0.28
PhysicsUnits.StudsPerMeter = 1 / 0.28
PhysicsUnits.KilogramsPerRMU = 21.952
PhysicsUnits.WaterDensityRMUPerStud3 = 1.0
PhysicsUnits.RealGravityMetersPerSecond2 = 9.80665
PhysicsUnits.UseStandardRealisticScale = true
PhysicsUnits.GravityStudsPerSecond2 = PhysicsUnits.RealGravityMetersPerSecond2 / PhysicsUnits.MetersPerStud
PhysicsUnits.UnitPolicy = "A-standard-realistic"
-- Pre-existing wave-field gravity retained by OceanWaves/StormWaveSet.
PhysicsUnits.LegacyWaveGravityStudsPerSecond2 = 35.0357

local TWO_PI = 2.0 * math.pi

function PhysicsUnits.MetersToStuds(value: number): number
	return value * PhysicsUnits.StudsPerMeter
end

function PhysicsUnits.StudsToMeters(value: number): number
	return value * PhysicsUnits.MetersPerStud
end

function PhysicsUnits.MetersPerSecondToStudsPerSecond(value: number): number
	return value * PhysicsUnits.StudsPerMeter
end

-- Deep-water wavelength for a given period: lambda = g * T^2 / (2*pi).  The
-- gravity argument is in studs/s^2, so the result is already in studs (using
-- metres would only add two identical /0.28 conversions).
function PhysicsUnits.WavelengthStudsFromPeriod(periodSec: number, gravityStuds: number?): number
	local g = if gravityStuds ~= nil and gravityStuds > 0 then gravityStuds else PhysicsUnits.GravityStudsPerSecond2
	local t = math.max(periodSec, 0.0)
	return g * t * t / TWO_PI
end

function PhysicsUnits.DeepWaterAngularFrequency(wavelengthStuds: number, gravityStuds: number?): number
	local g = if gravityStuds ~= nil and gravityStuds > 0 then gravityStuds else PhysicsUnits.GravityStudsPerSecond2
	local lambda = math.max(wavelengthStuds, 1.0e-4)
	return math.sqrt(g * TWO_PI / lambda)
end

function PhysicsUnits.DeepWaterPeriod(wavelengthStuds: number, gravityStuds: number?): number
	local omega = PhysicsUnits.DeepWaterAngularFrequency(wavelengthStuds, gravityStuds)
	return TWO_PI / math.max(omega, 1.0e-9)
end

function PhysicsUnits.PhaseSpeed(wavelengthStuds: number, gravityStuds: number?): number
	local g = if gravityStuds ~= nil and gravityStuds > 0 then gravityStuds else PhysicsUnits.GravityStudsPerSecond2
	local lambda = math.max(wavelengthStuds, 1.0e-4)
	local k = TWO_PI / lambda
	return math.sqrt(g / k)
end

function PhysicsUnits.GroupSpeed(wavelengthStuds: number, gravityStuds: number?): number
	-- Deep-water group velocity is half the phase velocity.
	return 0.5 * PhysicsUnits.PhaseSpeed(wavelengthStuds, gravityStuds)
end

return PhysicsUnits
