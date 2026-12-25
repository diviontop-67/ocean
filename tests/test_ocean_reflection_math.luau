-- Pure Lune validation for ocean reflection / glitter / lightning response,
-- visual ring anti-aliasing policy and the fail-safe OceanReflectionController.
-- Run: lune run tests/test_ocean_reflection_math.luau

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
CFrame = roblox.CFrame
game = { GetService = function() return {} end }
script = {}

local OceanRenderer = require("../src/water/StormOceanRenderer")
local OceanOptics = require("../src/shared/OceanOpticsMath")
local OceanVisualSampling = require("../src/shared/OceanVisualSampling")
local StormOceanConfig = require("../src/water/StormOceanConfig")
local OceanReflectionController = require("../src/client/OceanReflectionController")

local passed, failed = 0, 0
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
local function finiteCFrame(cf)
	if typeof(cf) ~= "CFrame" then
		return false
	end
	return finiteVec(cf.Position) and finiteVec(cf.RightVector) and finiteVec(cf.UpVector) and finiteVec(cf.LookVector)
end

-- 1. Physical Fresnel response --------------------------------------------------
local grazing = OceanRenderer.fresnelReflectionScalar(0.05, 0.10, 0.5, 1.0)
local facing = OceanRenderer.fresnelReflectionScalar(0.9, 0.10, 0.5, 1.0)
check(finite(grazing) and grazing > facing and facing >= 0, "Fresnel rises toward grazing angle")
check(grazing <= 0.10 + 1e-9, "Fresnel bounded by FresnelStrength at grazing")
check(OceanRenderer.fresnelReflectionScalar(0.5, 0.10, 0.5, 1.0) <= OceanRenderer.fresnelReflectionScalar(0.5, 0.10, 0.5, 0.0),
	"physical Schlick is dimmer than legacy cubic at mid angle")
check(OceanRenderer.fresnelReflectionScalar(0.9, 0.10, 0.5, 1.0) >= OceanRenderer.fresnelReflectionScalar(0.9, 0.10, 0.5, 0.0),
	"physical Schlick has a higher F0 floor near normal incidence")
check(OceanRenderer.fresnelReflectionScalar(0.5, 0.1, 1) > OceanRenderer.fresnelReflectionScalar(0.5, 0.1, 0),
	"height term bounded and monotonic")
check(OceanRenderer.fresnelReflectionScalar(0 / 0, 0 / 0, 0 / 0, 1) >= 0, "Fresnel guards NaN")
check(OceanRenderer.fresnelReflectionScalar(1, 100, 1, 1) <= 1, "Fresnel strength clamps output")
check(near(OceanOptics.fresnelSchlick(0.5), 0.020373 + (1 - 0.020373) * 0.5 ^ 5, 1e-5), "shared optics Fresnel intact")

-- 2. Roughness-controlled glitter -------------------------------------------------
local normal = Vector3.new(0, 1, 0)
local light = Vector3.new(-0.2, 0.95, 0.25).Unit
local viewGrazing = Vector3.new(0.7, 0.35, 0.25).Unit
local g = OceanRenderer.glitterResponse(normal, viewGrazing, light, 0.35, 1.0, 0.16, 0.20)
check(finite(g) and g >= 0 and g <= 0.20 + 1e-9, "glitter bounded by cap")
local gZeroStrength = OceanRenderer.glitterResponse(normal, viewGrazing, light, 0.35, 1.0, 0.0, 0.20)
check(gZeroStrength == 0, "zero glitter strength -> 0")
local alignedNormal = OceanOptics.halfVector(viewGrazing, light)
local gAligned = OceanRenderer.glitterResponse(alignedNormal, viewGrazing, light, 0.2, 1.0, 0.16, 0.20)
check(gAligned >= g, "aligned normal increases glitter")
check(OceanRenderer.glitterResponse(normal, viewGrazing, Vector3.new(0, -1, 0), 0.35, 1.0, 0.16, 0.20) == 0,
	"backlit light produces no glitter")
check(OceanRenderer.glitterResponse(nil, viewGrazing, light, 0.35, 1.0, 0.16, 0.20) == 0, "nil normal guarded")
check(OceanRenderer.glitterWeightScalar(0, 1, 0, 0.1, 0.2, 0.3, 0.2, 0.9, 0.1, 0 / 0, 1) >= 0,
	"scalar glitter guards NaN roughness")
for _, roughness in ipairs({ 0.08, 0.25, 0.5, 0.85 }) do
	local w = OceanRenderer.glitterResponse(alignedNormal, viewGrazing, light, roughness, 1.0, 0.16, 0.20)
	check(finite(w) and w >= 0 and w <= 0.20 + 1e-9, "glitter bounded across roughness " .. tostring(roughness))
end

-- 3. Lightning reflection pulse + local lane falloff -----------------------------
local p0 = OceanRenderer.lightningPulse(0, 1.0, 0.016, 0.38)
check(near(p0, 1.0, 1e-9), "lightning pulse attacks immediately")
local p1 = OceanRenderer.lightningPulse(p0, 0, 0.1, 0.38)
check(p1 > 0 and p1 < p0, "lightning pulse decays")
check(near(p1, math.exp(-0.1 / 0.38), 1e-9), "lightning pulse exponential decay")
local p2 = OceanRenderer.lightningPulse(p1, 0, 0.1, 0.10)
check(p2 < p1, "shorter decay tail decays faster")
check(OceanRenderer.lightningPulse(0.6, 0.9, 0.016, 0.38) == 0.9, "stronger flash replaces previous pulse")
check(OceanRenderer.lightningPulse(0.6, 0, 0, 0.38) == 0.6, "zero dt holds pulse")
check(finite(OceanRenderer.lightningPulse(0 / 0, 0 / 0, 0 / 0, -1)), "lightning pulse guards invalid inputs")
check(OceanRenderer.lightningPulse(1, 5, 0.016, 0.38) <= 1.25, "lightning pulse bounded")

local camX, camZ, dirX, dirZ, range, sigma = 10, -20, 1, 0, 420, 190
local atLane = OceanRenderer.lightningLocalGain(camX + range, camZ, camX, camZ, dirX, dirZ, range, sigma)
check(near(atLane, 1.0, 1e-9), "lightning local gain peaks along bolt direction lane")
local offLane = OceanRenderer.lightningLocalGain(camX + range, camZ + sigma, camX, camZ, dirX, dirZ, range, sigma)
check(offLane < 0.5 and offLane > 0, "lightning local gain falls off away from lane")
local behind = OceanRenderer.lightningLocalGain(camX - range, camZ, camX, camZ, dirX, dirZ, range, sigma)
check(behind < atLane, "lightning gain lower behind camera")
check(OceanRenderer.lightningLocalGain(camX, camZ, camX, camZ, 0, 0, range, sigma) == 0, "zero bolt direction -> 0")
local gainFin = OceanRenderer.lightningLocalGain(0 / 0, 0, camX, camZ, dirX, dirZ, 0 / 0, 0 / 0)
check(finite(gainFin) and gainFin >= 0 and gainFin <= 1, "lightning gain guards invalid inputs")

-- 4. Visual ring filter policy ----------------------------------------------------
local waves = {}
for i = 1, 20 do
	local wavelength = 10 + (i - 1) * 12
	waves[i] = { Key = "w" .. i, wavelength = wavelength, amplitude = 1 + (20 - i) * 0.1, Layer = "WindSea" }
end
local specs = OceanRenderer.visualRingSpecs(StormOceanConfig, false)
check(#specs == 3, "near/mid/far visual ring plan exists")
check(specs[1].name == "OceanNear" and specs[1].visible == true, "OceanNear is the single visible surface")
check(specs[2].visible == false and specs[3].visible == false, "mid/far rings are policy descriptors")
local mobileSpecs = OceanRenderer.visualRingSpecs(StormOceanConfig, true)
check(mobileSpecs[1].cells == 24, "mobile near ring uses mobile LOD cells")

local nearEval = OceanRenderer.evaluateVisualRing(waves, specs[1])
local midEval = OceanRenderer.evaluateVisualRing(waves, specs[2])
local farEval = OceanRenderer.evaluateVisualRing(waves, specs[3])
check(nearEval.effectiveComponents > midEval.effectiveComponents, "near ring keeps more components than mid")
check(midEval.effectiveComponents >= farEval.effectiveComponents, "mid keeps >= far components")
check(nearEval.filterMinWavelength > 0 and nearEval.filterMinWavelength >= specs[1].filterWavelength, "near filter wavelength reported")
check(nearEval.effectiveComponents >= 1 and nearEval.effectiveComponents < #waves, "near ring filters short waves")
check(OceanRenderer.visualFilterWeight({ wavelength = 100, amplitude = 1 }, { spacing = 10, minSamples = 4, fullSamples = 6 }) == 1,
	"6 samples -> full weight 1")
check(OceanRenderer.visualFilterWeight({ wavelength = 40, amplitude = 1 }, { spacing = 10, minSamples = 4, fullSamples = 6 }) == 0,
	"4 samples -> weight 0")
check(near(OceanRenderer.visualFilterWeight({ wavelength = 50, amplitude = 1 }, { spacing = 10, minSamples = 4, fullSamples = 6 }), 0.5),
	"5 samples -> weight 0.5")
check(OceanRenderer.visualFilterWeight({ wavelength = 20, amplitude = 1 }, { spacing = 10, filterWavelength = 30, minSamples = 4, fullSamples = 6 }) == 0,
	"hard filter wavelength floor applies")
check(OceanRenderer.visualFilterWeight({ wavelength = 50, amplitude = 1 }, { spacing = 10, useGeometryWeight = false }) == 1,
	"geometry filter can be disabled for legacy fast path")

local nearRaw = OceanVisualSampling.geometryWeight(100, 10, 4, 6)
check(near(nearRaw, OceanRenderer.visualFilterWeight({ wavelength = 100, amplitude = 1 }, { spacing = 10, minSamples = 4, fullSamples = 6 }), 1e-9),
	"renderer policy reuses OceanVisualSampling weight")

-- 5. Canonical wave identity helper ----------------------------------------------
local defaults = { Seed = 74021, Epoch = 1000, Preset = "stormy", PresetRevision = 1, ConfigVersion = 2 }
local idA = OceanRenderer.normalizeWaveIdentity({ seed = 77, epoch = 800, preset = "normal", presetRevision = 4, configVersion = 3 }, defaults)
check(idA.Seed == 77 and idA.Epoch == 800 and idA.Preset == "normal" and idA.PresetRevision == 4 and idA.ConfigVersion == 3,
	"identity normalizes authoritative snapshot inputs")
local idB = OceanRenderer.normalizeWaveIdentity(nil, defaults)
check(idB.Seed == 74021 and idB.Epoch == 1000 and idB.Preset == "stormy", "identity preserves defaults when opts absent")
local idC = OceanRenderer.normalizeWaveIdentity({ seed = 0 / 0, epoch = math.huge, preset = "" }, defaults)
check(idC.Seed == 74021 and idC.Epoch == 1000 and idC.Preset == "stormy", "identity guards invalid values")
check(idA.IdentityHash ~= idB.IdentityHash, "identity hash changes with inputs")
check(finite(idA.ConfigVersion) and idA.ConfigVersion >= 1, "configVersion >= 1")
local idD = OceanRenderer.normalizeWaveIdentity({ Seed = "bad", ConfigVersion = -5, PresetRevision = -2 }, defaults)
check(idD.Seed == defaults.Seed and idD.ConfigVersion == 1 and idD.PresetRevision == 0, "identity clamps bad numeric fields")

-- 6. Reflection controller pure helpers -------------------------------------------
local wsMock = { attrs = {} }
function wsMock:GetAttribute(n) return self.attrs[n] end
function wsMock:SetAttribute(n, v)
	if v == nil then self.attrs[n] = nil else self.attrs[n] = v end
end
function wsMock:FindFirstChild(_n) return nil end
function wsMock:GetServerTimeNow() return 1000.0 end

check(OceanReflectionController.resolveFeatureEnabled(wsMock, "OceanHeroReflections", nil) == false, "flag default off")
wsMock:SetAttribute("OceanHeroReflections", true)
check(OceanReflectionController.resolveFeatureEnabled(wsMock, "OceanHeroReflections", nil) == true, "flag attribute enables")
check(OceanReflectionController.resolveFeatureEnabled(wsMock, "OceanHeroReflections", false) == false, "explicit false overrides attr")
check(OceanReflectionController.resolveFeatureEnabled(nil, "OceanHeroReflections", true) == true, "explicit true works")
wsMock:SetAttribute("OceanHeroReflections", nil)

for _, tier in ipairs({ "low", "medium", "high", "bogus" }) do
	local q = OceanReflectionController.qualityConfig(tier)
	check(q.maxDistance > q.avatarMaxDistance and q.avatarMaxDistance > 0, "tier distances bounded " .. tier)
	check(q.refreshHz >= 8 and q.refreshHz <= 20, "tier cadence bounded " .. tier)
	check(q.fallbackStrength > 0 and q.fallbackStrength <= 0.5, "tier strength bounded " .. tier)
end

local face = OceanReflectionController.fallbackReflectionResponse({
	cosTheta = 0.9, distance = 5, maxDistance = 60, roughness = 0.42, foam = 0, strength = 0.2,
})
local grazingR = OceanReflectionController.fallbackReflectionResponse({
	cosTheta = 0.1, distance = 5, maxDistance = 60, roughness = 0.42, foam = 0, strength = 0.2,
})
check(finite(face) and face > 0 and grazingR > face, "fallback reflection stronger at grazing angle")
check(OceanReflectionController.fallbackReflectionResponse({
	cosTheta = 0.5, distance = 59, maxDistance = 60, roughness = 0.4, foam = 0, strength = 0.2,
}) < OceanReflectionController.fallbackReflectionResponse({
	cosTheta = 0.5, distance = 5, maxDistance = 60, roughness = 0.4, foam = 0, strength = 0.2,
}), "fallback reflection fades with distance")
check(OceanReflectionController.fallbackReflectionResponse({
	cosTheta = 0.5, distance = 5, maxDistance = 60, roughness = 0.9, foam = 0, strength = 0.2,
}) < OceanReflectionController.fallbackReflectionResponse({
	cosTheta = 0.5, distance = 5, maxDistance = 60, roughness = 0.1, foam = 0, strength = 0.2,
}), "fallback reflection breaks up with roughness")
check(OceanReflectionController.fallbackReflectionResponse({
	cosTheta = 0.5, distance = 5, maxDistance = 60, roughness = 0.4, foam = 1, strength = 0.2,
}) < OceanReflectionController.fallbackReflectionResponse({
	cosTheta = 0.5, distance = 5, maxDistance = 60, roughness = 0.4, foam = 0, strength = 0.2,
}), "foam attenuates fallback reflection")
check(OceanReflectionController.fallbackReflectionResponse({
	cosTheta = 0.5, distance = 500, maxDistance = 60, roughness = 0.4, foam = 0, strength = 0.2,
}) == 0, "out-of-range target produces zero response")
check(OceanReflectionController.fallbackReflectionResponse({
	cosTheta = 0.5, distance = 5, maxDistance = 60, roughness = 0.4, foam = 0, strength = 100,
}) <= 0.5, "fallback response bounded <= 0.5")
check(OceanReflectionController.fallbackReflectionResponse({
	cosTheta = 0 / 0, distance = 5, maxDistance = 60, roughness = 0 / 0, foam = 0 / 0, strength = 0 / 0,
}) == 0, "fallback response guards NaN")
check(OceanReflectionController.fallbackReflectionResponse(nil) == 0, "fallback response nil guard")

local srcCF = CFrame.lookAt(Vector3.new(4, 6, 8), Vector3.new(0, 1, 0), Vector3.new(0, 1, 0))
local planeP = Vector3.new(0, 1.2, 0)
local planeN = Vector3.new(0.15, 1, 0.1).Unit
local mirror = OceanReflectionController.computeMirrorCamera(srcCF, planeP, planeN)
local expectedMirror = OceanOptics.mirroredCameraCFrame(srcCF, planeP, planeN)
check(finiteCFrame(mirror), "mirror camera finite")
check((mirror.Position - expectedMirror.Position).Magnitude < 1e-4, "mirror camera matches OceanOpticsMath")
check((mirror.LookVector - expectedMirror.LookVector).Magnitude < 1e-4, "mirror look matches OceanOpticsMath")
check(finiteCFrame(OceanReflectionController.computeMirrorCamera(srcCF, planeP, Vector3.new(0, 0, 0))),
	"degenerate plane returns safe camera")
check(finiteCFrame(OceanReflectionController.computeMirrorCamera(nil, planeP, planeN)), "nil camera returns finite fallback")

local planePoint, planeNormal, foam, planeValid = OceanReflectionController.samplePlane({
	sample = function(_, _pos, _t)
		return { Height = 2.5, Normal = Vector3.new(0.2, 1, 0), FoamMask = 0.4, Valid = true }
	end,
}, 10, 20, 1000)
check(planeValid == true and near(planePoint.Y, 2.5, 1e-9), "samplePlane uses sampler height")
check(finiteVec(planeNormal) and near(planeNormal.Magnitude, 1, 1e-6), "samplePlane normal normalized")
check(near(foam, 0.4, 1e-9), "samplePlane reports foam")
local fallbackPlane, fallbackNormal, fallbackFoam, fallbackValid = OceanReflectionController.samplePlane(nil, 3, 4, 0)
check(fallbackValid == false and finiteVec(fallbackPlane) and near(fallbackNormal.Y, 1) and fallbackFoam == 0,
	"samplePlane nil sampler safe fallback")

local camGood = { CFrame = CFrame.lookAt(Vector3.new(0, 8, 20), Vector3.new(0, 1, 0)) }
check(OceanReflectionController.validateEnvironment(nil, wsMock) == false, "nil camera invalid")
check(OceanReflectionController.validateEnvironment({}, wsMock) == false, "camera without CFrame invalid")
check(OceanReflectionController.validateEnvironment(camGood, wsMock) == true, "valid camera accepted")
wsMock:SetAttribute("OceanCameraUnderwater", true)
check(OceanReflectionController.validateEnvironment(camGood, wsMock) == false, "underwater camera invalid")
wsMock:SetAttribute("OceanCameraUnderwater", nil)
wsMock:SetAttribute("OceanCameraInCave", true)
check(OceanReflectionController.validateEnvironment(camGood, wsMock) == false, "cave camera invalid")
wsMock:SetAttribute("OceanCameraInCave", nil)

-- 7. Reflection controller lifecycle / feature flag / fail-safe -------------------
local rootCF = CFrame.new(6, 2, 18)
local character = {
	FindFirstChild = function(_self, name)
		if name == "HumanoidRootPart" then
			return { CFrame = rootCF }
		end
		return nil
	end,
}
local playerMock = { Character = character }
local poolDebug = { attrs = {}, SetAttribute = wsMock.SetAttribute, GetAttribute = wsMock.GetAttribute }
local cameraMock = { CFrame = camGood.CFrame }

-- Off by default -> Disabled, no attributes written, no ViewportFrames/clones.
local offController = OceanReflectionController.new({
	player = playerMock,
	cameraProvider = function() return cameraMock end,
	workspace = wsMock,
	poolDebug = poolDebug,
})
check(offController:start() == "Disabled", "controller start with flag off -> Disabled")
check(wsMock:GetAttribute("OceanHeroReflectionState") == nil,
	"disabled controller publishes nothing")
offController:update(1)
local offStats = offController:getStats()
check(offStats.mode == "EnvironmentSpecularFallback" and offStats.viewportFrames == 0 and offStats.clones == 0,
	"fallback mode creates no viewport/clone instances")
offController:destroy()

-- Attribute-gated start -> Running fallback response with bounded weight.
wsMock:SetAttribute("OceanHeroReflections", true)
local controller = OceanReflectionController.new({
	player = playerMock,
	cameraProvider = function() return cameraMock end,
	waveSampler = {
		sample = function(_, _pos, _t)
			return { Height = 1.4, Normal = Vector3.new(0.05, 1, -0.04).Unit, FoamMask = 0.1, Valid = true }
		end,
	},
	workspace = wsMock,
	poolDebug = poolDebug,
	qualityTier = "medium",
})
local status = controller:start()
check(status == "Running", "attribute-enabled start -> Running fallback, got " .. tostring(status))
local stats = controller:getStats()
check(stats.enabled == true and stats.status == "Running", "stats report enabled/running")
check(stats.target == "Avatar", "avatar target resolved, got " .. tostring(stats.target))
check(stats.weight > 0 and stats.weight <= 0.5, "fallback weight bounded in (0, 0.5]")
check(stats.mirrorOk == true and finiteCFrame(stats.mirrorCFrame), "mirror camera diagnostic valid")
check(wsMock:GetAttribute("OceanHeroReflectionState") == "Running", "Running state published")
check(wsMock:GetAttribute("OceanHeroReflectionMode") == "EnvironmentSpecularFallback", "fallback mode published")
check(finite(wsMock:GetAttribute("OceanHeroReflectionWeight")), "weight attribute published")
check(wsMock:GetAttribute("OceanHeroReflectionTarget") == "Avatar", "target attribute published")
check(stats.viewportFrames == 0 and stats.clones == 0, "no viewport/clone created")

controller:setQualityTier("low")
check(controller:getStats().tier == "low" and controller:getStats().refreshHz == 10, "quality tier switch applies")

-- Underwater camera -> FailedValidation and cleared weight.
wsMock:SetAttribute("OceanCameraUnderwater", true)
controller._accum = 1
controller:update(0.001)
local failStats = controller:getStats()
check(failStats.status == "FailedValidation" and failStats.weight == 0, "underwater validation failure disables response")
check(wsMock:GetAttribute("OceanHeroReflectionWeight") == 0, "failed validation publishes zero weight")
wsMock:SetAttribute("OceanCameraUnderwater", nil)

-- Disable via setEnabled(false): clears attributes, Disabled, no further updates.
controller:setEnabled(false)
check(controller:getStats().status == "Disabled", "setEnabled(false) -> Disabled")
check(wsMock:GetAttribute("OceanHeroReflectionState") == nil, "disabling clears published attributes")

-- Explicit enable overrides disabled attribute and resumes.
wsMock:SetAttribute("OceanHeroReflections", false)
controller:setEnabled(true)
check(controller:getStats().status == "Running", "explicit enable starts fallback")
controller:stop()
check(controller:getStats().status == "Disabled" and controller:getStats().running == false, "stop -> Disabled")
check(wsMock:GetAttribute("OceanHeroReflectionState") == nil, "stop clears attributes")
controller:destroy()
check(controller:getStats().connectionCount == 0 and controller:getStats().viewportFrames == 0, "destroy safe")

-- 8. Config contract --------------------------------------------------------------
check(StormOceanConfig.Reflections ~= nil and StormOceanConfig.Reflections.Enabled ~= false, "reflection config present")
check(StormOceanConfig.Reflections.GlitterCap <= 0.25, "glitter cap art-directed and bounded")
check(StormOceanConfig.Reflections.LightningPulseDecaySeconds > 0 and StormOceanConfig.Reflections.LightningPulseDecaySeconds < 1,
	"lightning pulse decay quick")
check(StormOceanConfig.VisualRings ~= nil and #StormOceanConfig.VisualRings.Rings == 3, "three visual ring descriptors configured")
check(StormOceanConfig.VisualRings.HardFilterWavelength > 0, "hard filter wavelength configured")

print(string.format("test_ocean_reflection_math: %d passed, %d failed", passed, failed))
if failed > 0 then
	error("test_ocean_reflection_math failed: " .. tostring(failed))
end
