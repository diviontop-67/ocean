-- Pure Lune validation for StormOceanRenderer math:
-- full finite-difference vertex frames (normal + Jacobian) against analytic
-- derivatives / numerical finite differences, degenerate/NaN fallbacks,
-- cave rectangle/triangle intersection, and time-based cadence helper.
-- Run: lune run tests/test_ocean_renderer_math.luau

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
CFrame = roblox.CFrame
game = { GetService = function(_, _name) return {} end }
script = {}

local OceanRenderer = require("../src/water/StormOceanRenderer")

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
local function near(a, b, eps)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-6)
end
local function finite(x)
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end
local function finiteNormal(nx, ny, nz)
	return finite(nx) and finite(ny) and finite(nz)
		and near(math.sqrt(nx * nx + ny * ny + nz * nz), 1.0, 1e-9)
end

-- Analytic deterministic displacement field (superposition of two smooth
-- Gerstner-like waves + a cross term, deliberately non-separable).
local function height(x, z)
	return 1.35 * math.sin(0.42 * x + 0.17 * z + 0.6)
		+ 0.55 * math.cos(-0.23 * x + 0.61 * z - 1.1)
end
local function dispX(x, z)
	return 0.85 * math.sin(0.35 * x + 0.21 * z + 0.2)
		+ 0.30 * math.cos(0.18 * x - 0.47 * z + 0.9)
end
local function dispZ(x, z)
	return 0.72 * math.sin(0.29 * x - 0.33 * z - 0.4)
		+ 0.26 * math.cos(0.52 * x + 0.14 * z + 1.7)
end

local function analyticDerivatives(x, z)
	local kx1, kz1, p1 = 0.42, 0.17, 0.6
	local kx2, kz2, p2 = -0.23, 0.61, -1.1
	local yx = 1.35 * kx1 * math.cos(kx1 * x + kz1 * z + p1)
		- 0.55 * kx2 * math.sin(kx2 * x + kz2 * z + p2)
	local yz = 1.35 * kz1 * math.cos(kx1 * x + kz1 * z + p1)
		- 0.55 * kz2 * math.sin(kx2 * x + kz2 * z + p2)

	local ax1, az1, ap1 = 0.35, 0.21, 0.2
	local ax2, az2, ap2 = 0.18, -0.47, 0.9
	local dXdx = 0.85 * ax1 * math.cos(ax1 * x + az1 * z + ap1)
		- 0.30 * ax2 * math.sin(ax2 * x + az2 * z + ap2)
	local dXdz = 0.85 * az1 * math.cos(ax1 * x + az1 * z + ap1)
		- 0.30 * az2 * math.sin(ax2 * x + az2 * z + ap2)

	local bx1, bz1, bp1 = 0.29, -0.33, -0.4
	local bx2, bz2, bp2 = 0.52, 0.14, 1.7
	local dZdx = 0.72 * bx1 * math.cos(bx1 * x + bz1 * z + bp1)
		- 0.26 * bx2 * math.sin(bx2 * x + bz2 * z + bp2)
	local dZdz = 0.72 * bz1 * math.cos(bx1 * x + bz1 * z + bp1)
		- 0.26 * bz2 * math.sin(bx2 * x + bz2 * z + bp2)

	return dXdx, yx, dZdx, dXdz, yz, dZdz
end

-- 1. Deterministic grid: FD frame vs analytic derivatives -----------------------
local grid = { -7.5, -3.2, 0.0, 2.4, 6.1, 11.8 }
local h = 1.0e-3
local maxNormalErr = 0
local maxJacAnalyticErr = 0
local maxJacFdErr = 0
local upwardOk = true
local finiteOk = true
local function px(x, z) return x + dispX(x, z) end
local function pz(x, z) return z + dispZ(x, z) end
for _, x in ipairs(grid) do
	for _, z in ipairs(grid) do
		local dXdx, yx, dZdx, dXdz, yz, dZdz = analyticDerivatives(x, z)
		local nx, ny, nz, jac = OceanRenderer.computeVertexFrame(dXdx, yx, dZdx, dXdz, yz, dZdz)
		if not finiteNormal(nx, ny, nz) or not finite(jac) then
			finiteOk = false
		end
		if ny <= 0 then
			upwardOk = false
		end

		-- Independent central finite differences of the surface P(x,z) =
		-- (x + dispX, height, z + dispZ) at spacing h.
		local fXdx = (px(x + h, z) - px(x - h, z)) / (2 * h) - 1
		local fXdz = (px(x, z + h) - px(x, z - h)) / (2 * h)
		local fYdx = (height(x + h, z) - height(x - h, z)) / (2 * h)
		local fYdz = (height(x, z + h) - height(x, z - h)) / (2 * h)
		local fZdx = (pz(x + h, z) - pz(x - h, z)) / (2 * h)
		local fZdz = (pz(x, z + h) - pz(x, z - h)) / (2 * h) - 1

		-- Analytic derivatives must match the finite-difference derivatives.
		local derivErr = math.max(
			math.abs(dXdx - fXdx),
			math.abs(dXdz - fXdz),
			math.abs(yx - fYdx),
			math.abs(yz - fYdz),
			math.abs(dZdx - fZdx),
			math.abs(dZdz - fZdz)
		)
		if derivErr > 1e-6 then
			maxJacFdErr = math.max(maxJacFdErr, derivErr)
		end

		-- FD frame (from analytic derivatives) vs frame computed from raw
		-- numerical derivatives of the displacement field.
		local fnx, fny, fnz, fjac = OceanRenderer.computeVertexFrame(fXdx, fYdx, fZdx, fXdz, fYdz, fZdz)
		local nErr = math.max(math.abs(nx - fnx), math.abs(ny - fny), math.abs(nz - fnz))
		maxNormalErr = math.max(maxNormalErr, nErr)

		-- Jacobian closed form vs direct determinant of the finite-difference
		-- horizontal mapping derivative (and its analytic value).
		local jacAnalytic = (1 + dXdx) * (1 + dZdz) - dXdz * dZdx
		local jacFd = (1 + fXdx) * (1 + fZdz) - fXdz * fZdx
		maxJacAnalyticErr = math.max(maxJacAnalyticErr, math.abs(jac - jacAnalytic))
		maxJacFdErr = math.max(maxJacFdErr, math.abs(jac - jacFd))
		maxJacFdErr = math.max(maxJacFdErr, math.abs(fjac - jac))
	end
end
check(finiteOk, "grid frames finite and unit length")
check(upwardOk, "grid frames face upward (+Y)")
check(maxNormalErr < 1e-5, "FD frame normal matches central-difference normal (max " .. tostring(maxNormalErr) .. ")")
check(maxJacAnalyticErr < 1e-12, "Jacobian matches closed form (max " .. tostring(maxJacAnalyticErr) .. ")")
check(maxJacFdErr < 1e-5, "Jacobian matches numerical finite differences (max " .. tostring(maxJacFdErr) .. ")")

-- 2. Flat water, negative J preserved, degenerate/NaN fallbacks -------------------
local fnx, fny, fnz, fjac = OceanRenderer.computeVertexFrame(0, 0, 0, 0, 0, 0)
check(near(fnx, 0, 1e-12) and near(fny, 1, 1e-12) and near(fnz, 0, 1e-12), "flat water normal = +Y")
check(near(fjac, 1, 1e-12), "flat water Jacobian = 1")

-- Compressed/folded crest: negative J must not be clamped and the normal must
-- remain a finite unit vector.
local nnx, nny, nnz, negJ = OceanRenderer.computeVertexFrame(-1.6, 0.2, 0.0, 0.0, 0.1, 1.05)
check(finite(negJ) and near(negJ, (1 - 1.6) * (1 + 1.05), 1e-12), "negative Jacobian preserved unclamped")
check(near(negJ, -1.23, 1e-12), "negative J exact value (1-1.6)*(1+1.05) = -1.23")
check(finiteNormal(nnx, nny, nnz), "folded frame normal finite unit length")
-- The returned normal's Y component is jac / |cross| (sign follows the cross
-- product); with negative J it points downward rather than being clamped.
local jx, jy, jz, jj = OceanRenderer.computeVertexFrame(-1.6, 0.2, 0.0, 0.0, 0.1, 1.05)
check(jy < 0, "negative J produces the exact tangentZ x tangentX normal (downward Y)")

-- Non-finite derivatives sanitize to a flat +Y frame with no NaN.
local badInputs = {
	{ 0 / 0, 0, 0, 0, 0, 0 },
	{ 0, math.huge, 0, 0, 0, 0 },
	{ 0, 0, -math.huge, 0 / 0, 0, 0 },
	{ nil, 0 / 0, -math.huge, math.huge, 0 / 0, nil },
}
local nanOk = true
for _, inp in ipairs(badInputs) do
	local bx, by, bz, bj = OceanRenderer.computeVertexFrame(inp[1], inp[2], inp[3], inp[4], inp[5], inp[6])
	if not (near(bx, 0, 1e-12) and near(by, 1, 1e-12) and near(bz, 0, 1e-12) and finite(bj)) then
		nanOk = false
	end
end
check(nanOk, "non-finite derivatives fall back to flat +Y and finite J (no NaN)")

-- 3. Cave pool triangle-vs-rectangle test (not centroid-only) ---------------------
-- Triangle wraps the rectangle: centroid (0, 0.333) is OUTSIDE the [-0.2,0.2]
-- rect but the triangle still covers it -> must count as intersecting.
check(
	OceanRenderer.triangleIntersectsRect(-3, -1, 3, -1, 0, 3, 0.2, 0.2) == true,
	"triangle intersecting rect even with centroid outside"
)
-- Triangle fully above the rectangle in Z -> separated.
check(
	OceanRenderer.triangleIntersectsRect(-2, 2, 2, 2, 0, 3, 1, 1) == false,
	"triangle outside rect z range does not intersect"
)
check(
	OceanRenderer.triangleIntersectsRect(-2, 0.8, 2, 0.8, 0, 1.4, 1, 1) == true,
	"triangle overlapping rect edge intersects"
)
-- Rectangle fully inside a large triangle.
check(
	OceanRenderer.triangleIntersectsRect(-4, -4, 4, -4, 0, 4, 0.5, 0.5) == true,
	"rect inside triangle intersects"
)
-- Vertices outside and no edge crossing -> separated.
check(
	OceanRenderer.triangleIntersectsRect(3, 3, 5, 3, 4, 5, 1, 1) == false,
	"disjoint triangle does not intersect"
)
-- Touching counts as intersecting (pool edge must not show a seam).
check(
	OceanRenderer.triangleIntersectsRect(1, -1, 1, 1, 2, 0, 1, 1) == true,
	"touching triangle counts as intersecting"
)

-- 4. Time-based cadence helper ----------------------------------------------------
check(OceanRenderer.TargetUvHz == 13, "TargetUvHz default = 13")
check(OceanRenderer.TargetShadeHz == 10, "TargetShadeHz default = 10")
check(OceanRenderer.stepCadence(0, 0, 13, 2) == 0, "zero dt keeps accumulator")
local acc, due = OceanRenderer.stepCadence(0, 1 / 60, 13, 2)
check(due == false and near(acc, 13 / 60, 1e-12), "sub-interval frame does not refresh")
local acc2, due2 = OceanRenderer.stepCadence(acc, 0.1, 13, 2)
check(due2 == true and near(acc2, 13 / 60 + 1.3 - 1, 1e-12), "crossing one interval consumes it exactly")

-- Simulate 1 second at 60 fps: UV target 13 Hz and shade target 10 Hz.
local uvAcc, uvCount, shadeAcc, shadeCount = 0, 0, 0, 0
for _ = 1, 60 do
	local d
	uvAcc, d = OceanRenderer.stepCadence(uvAcc, 1 / 60, OceanRenderer.TargetUvHz, OceanRenderer.CadenceMaxCatchUp)
	if d then uvCount += 1 end
	shadeAcc, d = OceanRenderer.stepCadence(shadeAcc, 1 / 60, OceanRenderer.TargetShadeHz, OceanRenderer.CadenceMaxCatchUp)
	if d then shadeCount += 1 end
end
check(uvCount == 13, "1 s @ 60fps -> 13 UV refreshes (got " .. tostring(uvCount) .. ")")
check(shadeCount == 10, "1 s @ 60fps -> 10 shade refreshes (got " .. tostring(shadeCount) .. ")")

-- Long-frame catch-up is capped: at most maxCatchUp steps, excess dropped.
local capAcc, capDue, capSteps = OceanRenderer.stepCadence(0, 10, 13, 2)
check(capDue == true and capSteps == 2, "long frame catch-up capped at 2 steps")
check(capAcc == 0, "excess accumulated intervals dropped after cap")

-- Non-finite cadence inputs return safe values.
local safeAcc, safeDue, safeSteps = OceanRenderer.stepCadence(0 / 0, math.huge, 13, 2)
check(safeAcc == 0 and safeDue == false and safeSteps == 0, "non-finite cadence inputs are safe")
local zeroHzAcc, zeroHzDue = OceanRenderer.stepCadence(0, 1, 0, 2)
check(zeroHzAcc == 0 and zeroHzDue == false, "zero target Hz never refreshes")

-- 5. Config contract: packet group speed scale and pool margin -------------------
local StormOceanConfig = require("../src/water/StormOceanConfig")
check(StormOceanConfig.Spectrum.Envelope.groupSpeedScale == 1.0, "packet groupSpeedScale defaults to 1.0")
check(StormOceanConfig.OceanRegion.CavePoolMargin ~= nil and StormOceanConfig.OceanRegion.CavePoolMargin > 0, "cave pool margin configured")

print(string.format("test_ocean_renderer_math: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d ocean renderer math checks failed", failed))
end
