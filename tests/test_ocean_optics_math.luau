-- Pure Lune validation for OceanOpticsMath (IOR/F0, Fresnel, reflection,
-- half vectors, specular lobe, mirror camera and temporal highlight filter).
-- Run: lune run tests/test_ocean_optics_math.luau

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
CFrame = roblox.CFrame
Vector2 = roblox.Vector2
Color3 = roblox.Color3

local Optics = require("../src/shared/OceanOpticsMath")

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
local function finiteCFrame(cf)
	if typeof(cf) ~= "CFrame" then
		return false
	end
	for _, v in ipairs({ cf.Position, cf.RightVector, cf.UpVector, cf.LookVector }) do
		if not finiteVec(v) then
			return false
		end
	end
	return true
end
local function unit(v)
	return v / v.Magnitude
end

-- Constants ------------------------------------------------------------------
check(Optics.AIR_IOR == 1.0, "AIR_IOR == 1.0")
check(Optics.WATER_IOR == 1.333, "WATER_IOR == 1.333")
local expectedF0 = ((1.333 - 1.0) / (1.333 + 1.0)) ^ 2
check(near(Optics.F0, expectedF0, 1e-9), "F0 matches ((n2-n1)/(n2+n1))^2")
check(Optics.F0 > 0.02 and Optics.F0 < 0.021, "water F0 near 0.0204")

-- fresnelSchlick -------------------------------------------------------------
check(near(Optics.fresnelSchlick(1.0), Optics.F0, 1e-9), "fresnel normal incidence == F0")
check(near(Optics.fresnelSchlick(0.0), 1.0, 1e-9), "fresnel grazing == 1")
check(Optics.fresnelSchlick(0.5) > Optics.F0, "fresnel rises away from normal")
check(Optics.fresnelSchlick(0.0) > Optics.fresnelSchlick(0.5), "fresnel monotonic toward grazing")
check(near(Optics.fresnelSchlick(-2.0), 1.0, 1e-9), "negative cos clamps to grazing")
check(near(Optics.fresnelSchlick(5.0), Optics.F0, 1e-9), "cos > 1 clamps to normal")
check(near(Optics.fresnelSchlick(0 / 0), Optics.F0, 1e-9), "fresnel NaN -> F0")
check(Optics.fresnelSchlick(math.huge) == Optics.F0, "fresnel +inf -> F0 guard")

-- reflectDirection -----------------------------------------------------------
local up = Vector3.new(0, 1, 0)
local downRight = Vector3.new(1, -1, 0)
check(nearVec(Optics.reflectDirection(downRight, up), Vector3.new(1, 1, 0)), "reflect diagonal across up")
check(nearVec(Optics.reflectDirection(Vector3.new(1, 0, 0), up), Vector3.new(1, 0, 0)), "tangent direction unchanged")
check(near((Optics.reflectDirection(Vector3.new(2, -3, 1), up)).Magnitude, math.sqrt(14)), "reflection preserves magnitude")
check(nearVec(Optics.reflectDirection(Vector3.new(0, 1, 0), up), Vector3.new(0, -1, 0)), "vertical flips")
local tiltedNormal = unit(Vector3.new(1, 1, 0))
local reflTilted = Optics.reflectDirection(Vector3.new(1, 0, 0), tiltedNormal)
check(finiteVec(reflTilted) and near(reflTilted.Magnitude, 1), "tilted reflection unit finite")
check(nearVec(Optics.reflectDirection(downRight, Vector3.new(0, 0, 0)), downRight), "zero normal is no-op")
check(nearVec(Optics.reflectDirection(downRight, Vector3.new(0 / 0, 1, 0)), downRight), "NaN normal is no-op")
check(nearVec(Optics.reflectDirection(Vector3.new(0, 0, 0), up), Vector3.new(0, 0, 0)), "zero incident -> zero")
check(nearVec(Optics.reflectDirection(Vector3.new(0 / 0, 0, 0), up), Vector3.new(0, 0, 0)), "NaN incident -> zero")
check(near((Optics.reflectDirection(Vector3.new(1, -1, 0), Vector3.new(0, 5, 0))).Magnitude, math.sqrt(2)), "non-unit normal preserved scale")

-- reflectPoint ---------------------------------------------------------------
local p = Vector3.new(2, 3, 4)
local origin = Vector3.new(0, 0, 0)
check(nearVec(Optics.reflectPoint(p, origin, up), Vector3.new(2, -3, 4)), "reflect point across y=0")
local planeY = Vector3.new(0, 10, 0)
check(nearVec(Optics.reflectPoint(p, planeY, up), Vector3.new(2, 17, 4)), "reflect point across y=10")
check(nearVec(Optics.reflectPoint(p, Vector3.new(7, 3, -2), up), p), "point on plane unchanged")
local tiltedPlanePoint = Vector3.new(1, 0, 0)
check(
	nearVec(Optics.reflectPoint(Vector3.new(2, 0, 0), tiltedPlanePoint, tiltedNormal), Vector3.new(1, -1, 0)),
	"reflect point across tilted plane"
)
check(nearVec(Optics.reflectPoint(p, origin, Vector3.new(0, 0, 0)), p), "zero normal returns point")
check(nearVec(Optics.reflectPoint(p, origin, Vector3.new(0 / 0, 0, 0)), p), "NaN normal returns point")
check(finiteVec(Optics.reflectPoint(Vector3.new(0 / 0, 0, 0), origin, up)), "NaN point returns finite fallback")
check(nearVec(Optics.reflectPoint(p, Vector3.new(0 / 0, 0, 0), up), p), "NaN plane point returns point")

-- halfVector -----------------------------------------------------------------
check(nearVec(Optics.halfVector(up, up), up), "half vector of identical dirs")
local v45 = unit(Vector3.new(1, 1, 0))
local l45 = unit(Vector3.new(0, 1, 1))
local half = Optics.halfVector(v45, l45)
check(finiteVec(half) and near(half.Magnitude, 1), "half vector unit length")
check(nearVec(half, unit(v45 + l45)), "half vector bisects inputs")
check(nearVec(Optics.halfVector(Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0)), Vector3.new(0, 0, 0)), "opposite dirs -> zero")
check(nearVec(Optics.halfVector(Vector3.new(0, 0, 0), up), Vector3.new(0, 0, 0)), "zero view -> zero")
check(nearVec(Optics.halfVector(up, Vector3.new(0 / 0, 0, 0)), Vector3.new(0, 0, 0)), "NaN light -> zero")
check(near((Optics.halfVector(Vector3.new(0, 4, 0), Vector3.new(4, 0, 0))).Magnitude, 1), "non-unit inputs normalized")

-- specularLobe ---------------------------------------------------------------
check(near(Optics.specularLobe(up, up, up, 0.2), 1, 1e-6), "aligned lobe peaks at 1")
local lobeSmoothOff = Optics.specularLobe(up, v45, l45, 0.15)
local lobeRoughOff = Optics.specularLobe(up, v45, l45, 0.8)
check(finite(lobeSmoothOff) and finite(lobeRoughOff), "off-axis lobes finite")
check(lobeSmoothOff >= 0 and lobeSmoothOff <= 1, "smooth lobe bounded")
check(lobeRoughOff >= 0 and lobeRoughOff <= 1, "rough lobe bounded")
check(lobeRoughOff > lobeSmoothOff, "roughness broadens off-axis lobe")
check(Optics.specularLobe(up, up, Vector3.new(0, -1, 0), 0.5) == 0, "light behind surface -> 0")
check(Optics.specularLobe(up, Vector3.new(0, 0, 0), up, 0.5) == 0, "zero view -> 0")
check(Optics.specularLobe(Vector3.new(0, 0, 0), up, up, 0.5) == 0, "zero normal is not valid peak but finite 0/lobe")
check(finite(Optics.specularLobe(up, v45, l45, 0 / 0)), "NaN roughness finite")
check(Optics.specularLobe(up, v45, l45, -5) >= 0, "negative roughness clamped")
check(Optics.specularLobe(up, v45, l45, 99) <= 1, "high roughness clamped")

-- glitterWeight --------------------------------------------------------------
local gAligned = Optics.glitterWeight(up, up, up, 0.2, 1)
check(near(gAligned, 0.35 + 0.65 * Optics.F0, 1e-6), "glitter aligned weight formula")
check(near(Optics.glitterWeight(up, up, up, 0.2, 2), gAligned * 2, 1e-6), "glitter linear in intensity")
check(Optics.glitterWeight(up, up, up, 0.2, 100) == 1, "glitter intensity clamps to 1")
check(Optics.glitterWeight(up, up, up, 0.2, 0) == 0, "zero intensity -> 0")
check(Optics.glitterWeight(up, up, up, 0.2, -5) == 0, "negative intensity -> 0")
check(Optics.glitterWeight(up, up, up, 0.2, 0 / 0) == 0, "NaN intensity -> 0")
check(Optics.glitterWeight(up, up, Vector3.new(0, -1, 0), 0.2, 3) == 0, "backlit -> 0")
check(Optics.glitterWeight(up, Vector3.new(0 / 0, 0, 0), up, 0.2, 1) == 0, "NaN view -> 0")
check(Optics.glitterWeight(Vector3.new(0, 0, 0), up, up, 0.2, 1) == 0, "zero normal -> 0")
local gSmoothOff = Optics.glitterWeight(up, v45, l45, 0.15, 1)
local gRoughOff = Optics.glitterWeight(up, v45, l45, 0.8, 1)
check(gSmoothOff >= 0 and gSmoothOff <= 1 and gRoughOff >= 0 and gRoughOff <= 1, "glitter off-axis bounded")
check(gRoughOff > gSmoothOff, "glitter rough highlight broader than sharp")
check(not near(Optics.glitterWeight(up, v45, l45, 0.5, 1), Optics.glitterWeight(up, up, up, 0.5, 1), 1e-4), "glitter responds to angle")

-- mirroredCameraCFrame -------------------------------------------------------
local source = CFrame.lookAt(Vector3.new(3, 2, 4), Vector3.new(3, 2, 0), up) -- level, looking -Z
local mirrored = Optics.mirroredCameraCFrame(source, origin, up)
check(finiteCFrame(mirrored), "mirrored CFrame finite")
check(nearVec(mirrored.Position, Vector3.new(3, -2, 4), 1e-5), "mirror position across y=0")
check(nearVec(mirrored.LookVector, Vector3.new(0, 0, -1), 1e-5), "mirror look horizontal preserved")
check(nearVec(mirrored.UpVector, Vector3.new(0, -1, 0), 1e-5), "mirror up flips across plane")
check(nearVec(mirrored.RightVector, Vector3.new(-1, 0, 0), 1e-5), "proper mirrored CFrame flips right axis")
check(near(mirrored.RightVector:Dot(mirrored.UpVector), 0, 1e-6), "mirrored axes orthogonal")
check(near(mirrored.RightVector:Dot(mirrored.LookVector), 0, 1e-6), "mirrored right/look orthogonal")
check(near(mirrored.UpVector:Dot(mirrored.LookVector), 0, 1e-6), "mirrored up/look orthogonal")
local doubleMirror = Optics.mirroredCameraCFrame(mirrored, origin, up)
check(nearVec(doubleMirror.Position, source.Position, 1e-5), "double mirror restores position")
check(nearVec(doubleMirror.LookVector, source.LookVector, 1e-5), "double mirror restores look")
check(nearVec(doubleMirror.UpVector, source.UpVector, 1e-5), "double mirror restores up")

local tiltedPlane = Vector3.new(1, 0, 0)
local sourceTilt = CFrame.lookAt(Vector3.new(2, 0, 0), Vector3.new(2, 2, 3), up)
local mirroredTilt = Optics.mirroredCameraCFrame(sourceTilt, tiltedPlane, tiltedNormal)
check(finiteCFrame(mirroredTilt), "tilted mirror CFrame finite")
check(nearVec(mirroredTilt.Position, Optics.reflectPoint(sourceTilt.Position, tiltedPlane, tiltedNormal), 1e-5), "tilted mirror position reflected")
check(
	nearVec(mirroredTilt.LookVector, unit(Optics.reflectDirection(sourceTilt.LookVector, tiltedNormal)), 1e-5),
	"tilted mirror look reflected"
)
check(
	nearVec(mirroredTilt.UpVector, unit(Optics.reflectDirection(sourceTilt.UpVector, tiltedNormal)), 1e-5),
	"tilted mirror up reflected"
)
local doubleTilt = Optics.mirroredCameraCFrame(mirroredTilt, tiltedPlane, tiltedNormal)
check(nearVec(doubleTilt.Position, sourceTilt.Position, 1e-4), "tilted double mirror restores position")
check(nearVec(doubleTilt.LookVector, sourceTilt.LookVector, 1e-4), "tilted double mirror restores look")
check(nearVec(doubleTilt.UpVector, sourceTilt.UpVector, 1e-4), "tilted double mirror restores up")

local mirroredNonUnit = Optics.mirroredCameraCFrame(source, origin, Vector3.new(0, 4, 0))
check(nearVec(mirroredNonUnit.Position, mirrored.Position, 1e-5), "mirror normalizes non-unit plane normal")

local unchangedZeroNormal = Optics.mirroredCameraCFrame(source, origin, Vector3.new(0, 0, 0))
check(unchangedZeroNormal == source or nearVec(unchangedZeroNormal.Position, source.Position, 1e-6), "zero normal returns source position")
check(nearVec(unchangedZeroNormal.LookVector, source.LookVector, 1e-6), "zero normal returns source look")

local unchangedNaN = Optics.mirroredCameraCFrame(source, Vector3.new(0 / 0, 0, 0), up)
check(finiteCFrame(unchangedNaN) and nearVec(unchangedNaN.Position, source.Position, 1e-6), "NaN plane point returns safe source")

local sourceNaN = CFrame.lookAt(Vector3.new(0, 0, 0), Vector3.new(0, 0, -1), up)
check(finiteCFrame(Optics.mirroredCameraCFrame(sourceNaN, origin, up)), "normal camera mirrors cleanly")

-- smoothHighlight ------------------------------------------------------------
local h0 = 0.0
local h1 = Optics.smoothHighlight(h0, 1.0, 1.0, 0.5)
check(near(h1, 1 - math.exp(-2), 1e-6), "smoothHighlight exponential approach")
check(near(Optics.smoothHighlight(0.2, 1.0, 0.0, 0.5), 0.2), "dt 0 holds previous")
check(near(Optics.smoothHighlight(0.2, 1.0, -1.0, 0.5), 0.2), "negative dt holds previous")
check(Optics.smoothHighlight(0.2, 1.0, 1.0, 0) == 1.0, "zero response snaps to current")
check(Optics.smoothHighlight(0.2, 1.0, 1.0, -1) == 1.0, "negative response snaps to current")
check(near(Optics.smoothHighlight(0.2, 1.0, 0.01, 10.0), 0.2, 0.002), "large response barely moves")
check(Optics.smoothHighlight(0.2, 1.0, 0.01, 10.0) > 0.2, "positive dt moves toward current")
check(Optics.smoothHighlight(0.2, 1.0, 1.0, 0.5) < 1 and Optics.smoothHighlight(0.2, 1.0, 1.0, 0.5) > 0.2, "filter stays between previous and current")
check(Optics.smoothHighlight(0.2, 1.0, 0.5, 0.5) < Optics.smoothHighlight(0.2, 1.0, 1.0, 0.5), "larger dt approaches faster")
check(Optics.smoothHighlight(0.2, 1.0, 1.0, math.huge) == 0.2, "infinite response holds previous")
check(Optics.smoothHighlight(0.2, 1.0, math.huge, 0.5) == 1.0, "infinite dt snaps to current")
check(Optics.smoothHighlight(0.2, 0 / 0, 1.0, 0.5) == 0.2, "NaN current holds previous")
check(Optics.smoothHighlight(0 / 0, 0.8, 1.0, 0.5) == 0.8, "NaN previous accepts current")
check(Optics.smoothHighlight(0 / 0, 0 / 0, 1.0, 0.5) == 0.0, "both NaN -> 0")
check(Optics.smoothHighlight(0.2, math.huge, 1.0, 0.5) == 0.2, "infinite current holds previous")

local vecPrev = Vector3.new(0, 0, 0)
local vecCur = Vector3.new(1, 2, 3)
local vecOut = Optics.smoothHighlight(vecPrev, vecCur, 1.0, 0.5)
check(finiteVec(vecOut), "Vector3 smoothHighlight finite")
check(nearVec(vecOut, vecCur * (1 - math.exp(-2)), 1e-5), "Vector3 smoothHighlight lerps")
check(nearVec(Optics.smoothHighlight(vecPrev, vecCur, 0, 0.5), vecPrev), "Vector3 dt 0 holds previous")
check(nearVec(Optics.smoothHighlight(vecPrev, vecCur, 1, 0), vecCur), "Vector3 zero response snaps")
check(nearVec(Optics.smoothHighlight(vecPrev, Vector3.new(0 / 0, 0, 0), 1, 0.5), vecPrev), "Vector3 NaN current holds previous")
check(nearVec(Optics.smoothHighlight(Vector3.new(0 / 0, 0, 0), vecCur, 1, 0.5), vecCur), "Vector3 NaN previous uses current")
check(nearVec(Optics.smoothHighlight(vecPrev, vecCur, 1, math.huge), vecPrev), "Vector3 infinite response holds")
local vecNaNPrev = Optics.smoothHighlight(Vector3.new(0 / 0, 0, 0), Vector3.new(0 / 0, 0, 0), 1, 0.5)
check(finiteVec(vecNaNPrev), "Vector3 both NaN finite")

print(string.format("test_ocean_optics_math: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("test_ocean_optics_math failed: %d", failed))
end
