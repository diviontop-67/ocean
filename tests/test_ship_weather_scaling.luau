-- Pure tests for weather-scaled ship handling and survivable green-water scaling.
local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
CFrame = roblox.CFrame
Color3 = roblox.Color3
game = { GetService = function(_, _name) return {} end }
script = {}

local ShipConfig = require("../src/ship/ShipConfig")
local ShipSailingController = require("../src/ship/ShipSailingController")
local ShipDeckWaterController = require("../src/ship/ShipDeckWaterController")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then passed += 1 else failed += 1; print("FAIL: " .. msg) end
end
local function near(a, b, eps)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-6)
end

local function env(attrs)
	return { GetAttribute = function(_, name) return attrs[name] end }
end

-- 1. Difficulty rises monotonically with weather stage / sea state / preset.
local S = ShipSailingController
local dLull = S.resolveWeatherDifficulty(env({ StormWeatherStage = "Lull" }))
local dBuilding = S.resolveWeatherDifficulty(env({ StormWeatherStage = "StormBuilding" }))
local dFull = S.resolveWeatherDifficulty(env({ StormWeatherStage = "FullStorm" }))
local dSquall = S.resolveWeatherDifficulty(env({ StormWeatherStage = "Squall" }))
local dExtreme = S.resolveWeatherDifficulty(env({ StormWeatherStage = "Extreme" }))
check(dLull == 0, "Lull difficulty 0")
check(dLull < dBuilding and dBuilding < dFull and dFull < dSquall and dSquall < dExtreme,
	"difficulty rises progressively Lull < StormBuilding < FullStorm < Squall < Extreme")
check(dExtreme == 1, "Extreme difficulty 1")

local seaCalm = S.resolveWeatherDifficulty(env({ StormWeatherSeaState = "Calm" }))
local seaRough = S.resolveWeatherDifficulty(env({ StormWeatherSeaState = "Rough" }))
local seaHuge = S.resolveWeatherDifficulty(env({ StormWeatherSeaState = "Huge" }))
local seaVeryHuge = S.resolveWeatherDifficulty(env({ StormWeatherSeaState = "VeryHuge" }))
check(seaCalm < seaRough and seaRough < seaHuge and seaHuge < seaVeryHuge, "sea-state fallback difficulty monotonic")

local preCalm = S.resolveWeatherDifficulty(env({ StormOceanPresetName = "calm" }))
local preNormal = S.resolveWeatherDifficulty(env({ StormOceanPresetName = "normal" }))
local preStorm = S.resolveWeatherDifficulty(env({ StormOceanPresetName = "stormy" }))
check(preCalm < preNormal and preNormal < preStorm, "legacy preset fallback difficulty monotonic")

local dDefault = S.resolveWeatherDifficulty(env({}))
check(dDefault >= 0 and dDefault <= 1, "missing weather attrs yield bounded default")
check(S.resolveWeatherDifficulty(nil) >= 0, "nil workspace safe")

-- 2. Normal weather is easier: more rudder authority/response; storm harder:
-- less authority and sail lateral, but stronger righting to avoid capsize.
local f0 = S.weatherHandlingFactors(0)
local fMid = S.weatherHandlingFactors(0.65)
local f1 = S.weatherHandlingFactors(1)
check(f0.RudderAuthority > fMid.RudderAuthority and fMid.RudderAuthority > f1.RudderAuthority,
	"rudder authority decreases as weather worsens")
check(f0.RudderResponse > fMid.RudderResponse and fMid.RudderResponse > f1.RudderResponse,
	"helm response slows as weather worsens")
check(f0.SailLateral > f1.SailLateral and f1.SailLateral >= 0.5, "storm weather auto-reefs sail lateral load")
check(f0.SailDrive > f1.SailDrive and f1.SailDrive >= 0.75, "storm weather slightly reduces sail drive")
check(f1.Stability > fMid.Stability and fMid.Stability > f0.Stability, "righting stability rises in storm")
check(f1.Stability <= 1.4 and f1.RudderAuthority >= 0.75, "weather factors stay within controllable bounds")
check(f1.YawDamping <= f0.YawDamping and f1.YawDamping >= 0.8, "yaw damping eases slightly in storm but never vanishes")
check(f1.Keel < f0.Keel and f1.Keel >= 0.8, "keel lateral resistance eases in storm (more leeway)")
check(f1.TurnDrag > f0.TurnDrag and f1.TurnDrag <= 1.2, "hard turns cost more speed in storm")
for _, key in ipairs({ "RudderAuthority", "RudderResponse", "YawDamping", "Keel", "SailLateral", "SailDrive", "Stability", "TurnDrag" }) do
	local v = f1[key]
	check(type(v) == "number" and v == v and v > 0 and v < math.huge, "factor finite positive: " .. key)
end
-- Halfway factors sit between endpoints.
check(fMid.RudderAuthority > f1.RudderAuthority and fMid.RudderAuthority < f0.RudderAuthority, "mid difficulty interpolates authority")
check(S.weatherHandlingFactors(-5).Difficulty == 0 and S.weatherHandlingFactors(5).Difficulty == 1, "difficulty clamp 0..1")
check(S.weatherHandlingFactors(0 / 0).Difficulty == S.weatherHandlingFactors(0 / 0).Difficulty, "NaN difficulty safe")

-- 3. Rudder authority scaling through computeRudderAccel.
local C = ShipConfig.Controls
local normalAccel = S.computeRudderAccel(1, 20, C, f0.RudderAuthority)
local stormAccel = S.computeRudderAccel(1, 20, C, f1.RudderAuthority)
check(normalAccel < 0 and stormAccel < 0, "full starboard rudder pushes stern to port in both weather")
check(math.abs(normalAccel) > math.abs(stormAccel), "normal weather has stronger rudder authority at same speed")
check(S.computeRudderAccel(1, 0, C, f0.RudderAuthority) == 0, "zero forward flow -> zero rudder force normal")
check(S.computeRudderAccel(1, 0, C, f1.RudderAuthority) == 0, "zero forward flow -> zero rudder force storm")
check(S.computeRudderAccel(1, -10, C, f0.RudderAuthority) > 0, "astern flow reverses rudder sign")
check(near(S.computeRudderAccel(1, 20, C), S.computeRudderAccel(1, 20, C, 1), 1e-12), "default authority scale preserves P0 behavior")

-- 4. Stability config is robust enough for storm waves and within trial range.
local st = ShipConfig.Stability
local trial = ShipConfig.SeakeepingTest
check(st.RollRightingAccel ~= nil and st.RollRightingAccel >= 8 and st.RollRightingAccel <= 20,
	"roll righting strong enough to resist storm gusts/sails")
check(st.PitchRightingAccel ~= nil and st.PitchRightingAccel >= 8 and st.PitchRightingAccel <= 20,
	"pitch righting strong enough for storm seas")
check(st.RollAngularDamping ~= nil and st.RollAngularDamping >= 6 and st.RollAngularDamping <= 14,
	"roll damping settles heavy turns/rolls")
check(st.PitchAngularDamping ~= nil and st.PitchAngularDamping >= 6 and st.PitchAngularDamping <= 14,
	"pitch damping settles heavy pitch")
check(st.MaxTorqueAccel >= 60 and st.CapsizeRecoveryAccel >= 70 and st.CapsizeExitDeg >= 45,
	"stability caps/capsize recovery remain robust")
check(st.HeelGuardStartDeg ~= nil and st.HeelGuardStartDeg >= 30 and st.HeelGuardGain ~= nil and st.HeelGuardGain >= 1.5,
	"progressive heel guard prevents capsize without stiffening normal roll")
local guardTorque = S.computeStabilityTorque(
	Vector3.new(math.sin(math.rad(70)), math.cos(math.rad(70)), 0), Vector3.zero, 1000, st, nil,
	Vector3.new(0, 0, -1), Vector3.xAxis
)
local baseTorque = S.computeStabilityTorque(
	Vector3.new(math.sin(math.rad(25)), math.cos(math.rad(25)), 0), Vector3.zero, 1000, st, nil,
	Vector3.new(0, 0, -1), Vector3.xAxis
)
check(guardTorque.Magnitude > baseTorque.Magnitude * 3, "heel guard ramps righting strongly at dangerous heel")
check(S.computeStabilityTorque(Vector3.new(math.sin(math.rad(25)), math.cos(math.rad(25)), 0), Vector3.zero, 1000, st, nil, Vector3.new(0, 0, -1), Vector3.xAxis).Magnitude
	>= 0.9 * 12.0 * 1000 * math.sin(math.rad(25)), "ordinary roll below heel knee keeps natural righting")

-- 5. Deck-water weather scaling: normal weather admits almost no water; storm
-- can exceed drainage only under sustained severe overtopping; storm drains faster.
local WD = ShipDeckWaterController
local scaleLull = WD.weatherInflowScale(env({ StormWeatherStage = "Lull" }))
local scaleBuilding = WD.weatherInflowScale(env({ StormWeatherStage = "StormBuilding" }))
local scaleFull = WD.weatherInflowScale(env({ StormWeatherStage = "FullStorm" }))
local scaleSquall = WD.weatherInflowScale(env({ StormWeatherStage = "Squall" }))
check(scaleLull <= 0.08 and scaleLull < scaleBuilding and scaleBuilding < scaleFull and scaleFull < scaleSquall,
	"deck-water inflow scales progressively with weather")
check(WD.weatherInflowScale(env({ StormWeatherSeaState = "Huge" })) > 0.7, "sea-state fallback admits storm overtopping")
check(WD.weatherInflowScale(env({})) == 1.0, "missing weather attributes preserve legacy full scale")
check(WD.weatherInflowScale(nil) == 1.0, "nil workspace preserves legacy full scale")

local D = WD.DEFAULTS
local area = 56 * 18 * D.DeckFill / 4
-- Normal weather: even max-score continuous overtopping stays well below drain rate.
local lullInflowRate = WD.computeInflow(area, 1, D.MaxInwardSpeed, 1, D) * scaleLull
check(lullInflowRate < D.DrainRate * 0.35, "normal weather inflow cannot overwhelm scuppers")
-- FullStorm: sustained severe overtopping can exceed drainage (hard but survivable).
local stormInflowRate = WD.computeInflow(area, 1, D.MaxInwardSpeed, 1, D) * scaleFull
check(stormInflowRate > D.DrainRate, "storm severe overtopping can exceed drainage")
check(stormInflowRate < D.DrainRate * 2.5, "storm inflow remains bounded/recoverable, not instant flooding")
check(near(WD.drainVolume(100, 1, D.DrainRate, { Depth = 1, StormDrainMultiplier = D.StormDrainMultiplier }),
	100 - D.DrainRate * D.StormDrainMultiplier, 1e-9), "storm drainage multiplier remains bounded")
check(D.RailHeightHeightFactor >= 0.06, "effective bulwark/reail height raised to reduce green water")
check(D.MaxEventVolume <= 12, "per-event green-water ingress reduced below legacy 15")
check(D.OvertoppedDepth >= 0.08, "must exceed rail by a clear margin before overtopping")

print(string.format("test_ship_weather_scaling: %d passed, %d failed", passed, failed))
if failed > 0 then error("Ship weather scaling assertions failed") end
