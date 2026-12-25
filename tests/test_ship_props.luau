-- Lune validation for Rev3 ship props (38.4-38.7, 39.5-39.7, P1-C):
-- ShipAssetCatalog presence/alias/required flags, AnchorService continuous
-- load + hysteresis persistence, ShipPropRigController servo/compass math and
-- ShipAnchorVisualController pose derivation.
-- Run: C:/Users/divya/.rokit/tool-storage/lune-org/lune/0.11.0/lune.exe run tests/test_ship_props.luau

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
CFrame = roblox.CFrame
Color3 = roblox.Color3
game = { GetService = function(_, _name) return {} end }
script = {}

local ShipAssetCatalog = require("../src/gameplay_shared/ShipAssetCatalog")
local AnchorService = require("../src/gameplay_server/AnchorService")
local ShipPropRigController = require("../src/gameplay_client/ShipPropRigController")
local ShipAnchorVisualController = require("../src/gameplay_client/ShipAnchorVisualController")
local ShipPropAssemblyController = require("../src/gameplay_client/ShipPropAssemblyController")

local passed, failed = 0, 0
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
local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Fake ReplicatedStorage: FindFirstChild chain over plain Lua tables.
local function fakeNode(children)
	return {
		FindFirstChild = function(_, name)
			return (children or {})[name]
		end,
		Children = children or {},
	}
end
local function fakeReplicatedStorage(propsChildren)
	local assets = fakeNode({ ShipProps = fakeNode(propsChildren or {}) })
	return fakeNode({ TempestTideAssets = assets })
end
local function strList(t)
	local out = {}
	for _, v in ipairs(t) do
		table.insert(out, tostring(v))
	end
	return table.concat(out, ",")
end

-- 1. ShipAssetCatalog ---------------------------------------------------------
check(ShipAssetCatalog.canonicalKey("Ship_Cooker_A") == "Ship_Cooker_A", "catalog canonical key")
check(ShipAssetCatalog.canonicalKey("Cooker") == "Ship_Cooker_A", "catalog alias Cooker -> Ship_Cooker_A")
check(ShipAssetCatalog.canonicalKey("Nope") == nil, "catalog unknown key -> nil")
check(ShipAssetCatalog.templatePath("Ship_Cooker_A") == "ReplicatedStorage.TempestTideAssets.ShipProps.Ship_Cooker_A", "catalog template path is real ShipProps path")
check(ShipAssetCatalog.templatePath("Ship_Cannon_A") == "ReplicatedStorage.TempestTideAssets.ShipProps.Ship_Cannon_A", "catalog cannon uses real uploaded ShipProps template path")
check(ShipAssetCatalog.templatePath("Ship_Harpoon_A") == nil, "catalog harpoon has no fabricated template path")

local expectedKeys = {
	"Ship_Cooker_A", "Ship_Anchor_A", "Ship_RepairBox_A", "Ship_HelmWheel_A",
	"Ship_NavTable_A", "Ship_CargoHatch_A", "Ship_Lantern_A",
	"Ship_Cannon_A", "Ship_Harpoon_A",
}
local allRequiredBooleans = true
local pathsReal = true
local uploadedCannonReal = false
local harpoonMissing = false
for _, key in ipairs(expectedKeys) do
	local spec = ShipAssetCatalog.get(key)
	check(spec ~= nil, "catalog contains " .. key)
	if spec ~= nil then
		if type(spec.Required) ~= "boolean" then allRequiredBooleans = false end
		if spec.Status == "Available" then
			if spec.Template ~= "ReplicatedStorage.TempestTideAssets.ShipProps." .. key then
				pathsReal = false
			end
		elseif spec.Template ~= nil then
			pathsReal = false
		end
		if key == "Ship_Cannon_A" then
			uploadedCannonReal = spec.Status == "Available"
				and spec.Template == "ReplicatedStorage.TempestTideAssets.ShipProps.Ship_Cannon_A"
				and spec.Required == false
		elseif key == "Ship_Harpoon_A" then
			harpoonMissing = spec.Status == "Missing" and spec.Template == nil and spec.Required == false
		end
	end
end
check(allRequiredBooleans, "catalog every entry has boolean Required flag")
check(pathsReal, "catalog Template paths only real ShipProps paths; missing entries nil")
check(uploadedCannonReal, "catalog cannon is Available with real uploaded template, not required")
check(harpoonMissing, "catalog harpoon is missing/unavailable with no template and not required")
for _, key in ipairs({ "Ship_HelmWheel_A", "Ship_NavTable_A", "Ship_CargoHatch_A", "Ship_Lantern_A" }) do
	local spec = ShipAssetCatalog.get(key)
	check(spec.Status == "Missing" and spec.Template == nil, key .. " unuploaded model marked Missing honestly")
end
check(ShipAssetCatalog.get("Ship_Cooker_A").Required == true, "cooker required flag true")
check(ShipAssetCatalog.get("Ship_Anchor_A").Required == true, "anchor required flag true")
check(ShipAssetCatalog.get("Ship_HelmWheel_A").Rig == "HelmWheel", "helm wheel rig type")
check(ShipAssetCatalog.get("Ship_Cooker_A").Mount == "GalleyCooker", "cooker mount name")
check(ShipAssetCatalog.get("Ship_Lantern_A").Required == false, "lantern optional")
check(strList(ShipAssetCatalog.staticKeys()) == "Ship_CargoHatch_A,Ship_Lantern_A", "staticKeys excludes cooker/rigged/weapons")
check(strList(ShipAssetCatalog.weaponKeys()) == "Ship_Cannon_A,Ship_Harpoon_A", "weaponKeys list")

-- Missing everything -> honest missing.
local emptyRS = fakeReplicatedStorage({})
local resolvedMissing = ShipAssetCatalog.resolve("Ship_Cooker_A", emptyRS)
check(resolvedMissing.Present == false, "resolve missing cooker -> Present false")
check(resolvedMissing.Template == nil, "resolve missing cooker -> Template nil")
check(resolvedMissing.Status == "Missing", "resolve missing cooker -> Status Missing")
check(resolvedMissing.Required == true, "resolve missing cooker preserves Required")
local resolvedNoFolder = ShipAssetCatalog.resolveAll(fakeNode({}))
local allMissing = true
for _, key in ipairs(expectedKeys) do
	local res = resolvedNoFolder[key]
	if res.Present ~= false or res.Template ~= nil then
		allMissing = false
	end
end
check(allMissing, "resolveAll with no TempestTideAssets -> nothing present")
check(ShipAssetCatalog.resolve("Ship_Cannon_A", emptyRS).Status ~= "Available", "resolve weapon never Available")

-- Present under canonical key.
local cookerFake = { Name = "Ship_Cooker_A" }
local presentRS = fakeReplicatedStorage({ Ship_Cooker_A = cookerFake, Ship_HelmWheel_A = { Name = "Ship_HelmWheel_A" } })
local resolvedPresent = ShipAssetCatalog.resolve("Ship_Cooker_A", presentRS)
check(resolvedPresent.Present == true, "resolve present cooker -> Present true")
check(resolvedPresent.Template == cookerFake, "resolve present cooker returns instance")
check(resolvedPresent.Path == "ReplicatedStorage.TempestTideAssets.ShipProps.Ship_Cooker_A", "resolve present cooker path")
check(resolvedPresent.Status == "Available", "resolve present cooker status Available")
check(resolvedPresent.Rig == "Cooker" and resolvedPresent.Mount == "GalleyCooker", "resolve present cooker rig/mount")

-- Present under alias "Cooker" only.
local aliasRS = fakeReplicatedStorage({ Cooker = cookerFake })
local resolvedAlias = ShipAssetCatalog.resolve("Ship_Cooker_A", aliasRS)
check(resolvedAlias.Present == true, "resolve alias Cooker -> Present true")
check(resolvedAlias.Path == "ReplicatedStorage.TempestTideAssets.ShipProps.Cooker", "resolve alias Cooker path honest")
check(ShipAssetCatalog.resolve("Cooker", aliasRS).Template == cookerFake, "resolve by alias name works")
check(ShipAssetCatalog.resolve("Bogus_Prop", aliasRS).Status == "Unknown", "resolve unknown -> Unknown")

-- 2. AnchorService continuous load + hysteresis -------------------------------
local defaultCfg = AnchorService.DefaultLoadConfig
check(AnchorService.seaStateHs("VeryRough") > AnchorService.seaStateHs("Rough"), "seaStateHs ordering VeryRough > Rough")
check(AnchorService.seaStateHs("stormy") == AnchorService.seaStateHs("VeryRough"), "preset stormy maps to VeryRough Hs")
check(AnchorService.seaStateHs("calm") == AnchorService.seaStateHs("Small"), "preset calm maps to Small Hs")

check(AnchorService.computeAnchorLoad({}) == 0, "anchor load zero input -> 0")
check(AnchorService.computeAnchorLoad(nil) == 0, "anchor load nil input -> 0")
check(AnchorService.computeAnchorLoad({ WindSpeed = 0 / 0, ShipSpeed = math.huge, SeaState = "VeryHuge" }) >= 0, "anchor load NaN wind ignored")
local calmLoad = AnchorService.computeAnchorLoad({ WindSpeed = 4, SeaState = "Small", ShipSpeed = 0, CurrentSpeed = 0 })
local stormLoad = AnchorService.computeAnchorLoad({ WindSpeed = 45, SeaState = "VeryRough", ShipSpeed = 12, CurrentSpeed = 0 })
check(calmLoad < defaultCfg.LowThreshold, "calm anchored ship load below low threshold")
check(stormLoad > defaultCfg.HighThreshold, "storm + moving ship load above high threshold")
local l1 = AnchorService.computeAnchorLoad({ WindSpeed = 20, SeaState = "Rough", ShipSpeed = 4 })
local l2 = AnchorService.computeAnchorLoad({ WindSpeed = 40, SeaState = "Rough", ShipSpeed = 4 })
local l3 = AnchorService.computeAnchorLoad({ WindSpeed = 40, SeaState = "VeryHuge", ShipSpeed = 12, CurrentSpeed = 10 })
check(l2 > l1, "anchor load rises with wind")
check(l3 > l2, "anchor load rises with sea state/speed/current")
check(AnchorService.computeAnchorLoad({ WindSpeed = 100, SeaState = "Phenomenal", ShipSpeed = 40, CurrentSpeed = 30 }) <= 1, "anchor load clamped to 1")
local custom = { WindWeight = 1, WindScale = 10, SeaWeight = 0, SpeedWeight = 0, CurrentWeight = 0 }
check(near(AnchorService.computeAnchorLoad({ WindSpeed = 5 }, custom), 0.5, 1e-9), "anchor load honors custom config")

-- Hysteresis + persistence with smoothing disabled for exact timing.
local hcfg = {
	Smoothing = 0,
	HighThreshold = 0.62,
	LowThreshold = 0.42,
	HighPersistSeconds = 0.5,
	LowPersistSeconds = 1.0,
}
local hs = AnchorService.updateAnchorLoadState(nil, 0.8, 0.25, hcfg)
check(hs.High == false and near(hs.HighTimer, 0.25), "high load starts accumulating, not latched before persist window")
hs = AnchorService.updateAnchorLoadState(hs, 0.8, 0.25, hcfg)
check(hs.High == true, "high load latches after HighPersistSeconds")
hs = AnchorService.updateAnchorLoadState(hs, 0.5, 1.0, hcfg)
check(hs.High == true and hs.LowTimer == 0, "between thresholds: hysteresis holds High, low timer reset")
hs = AnchorService.updateAnchorLoadState(hs, 0.3, 0.5, hcfg)
check(hs.High == true and near(hs.LowTimer, 0.5), "below low threshold starts low timer but keeps High")
hs = AnchorService.updateAnchorLoadState(hs, 0.3, 0.5, hcfg)
check(hs.High == false, "High clears after LowPersistSeconds below low threshold")
hs = AnchorService.updateAnchorLoadState(hs, 0.3, 1.0, hcfg)
check(hs.High == false and hs.HighTimer == 0, "low load stays clear")
hs = AnchorService.updateAnchorLoadState(hs, 0.7, 0.25, hcfg)
check(hs.High == false, "re-crossing high threshold does not latch immediately")
hs = AnchorService.updateAnchorLoadState(hs, 0.7, 0.25, hcfg)
check(hs.High == true, "re-crossing high threshold latches after persist window")
-- A dip to 0.5 then back above 0.62 must not clear the latch.
hs = AnchorService.updateAnchorLoadState(hs, 0.5, 5.0, hcfg)
check(hs.High == true, "sustained value between thresholds never clears High")

-- Smoothing behavior with default config.
local sm = AnchorService.updateAnchorLoadState({ Smoothed = 0, High = false }, 0.8, 1 / 60, defaultCfg)
check(sm.Smoothed > 0 and sm.Smoothed < 0.8, "smoothing approaches raw load without jumping")
check(AnchorService.updateAnchorLoadState(nil, 0.8, 1 / 60, defaultCfg).Smoothed == 0.8, "nil state initializes smoothed to raw")
local sm2 = AnchorService.updateAnchorLoadState(sm, 0.8, 1 / 60, defaultCfg)
check(sm2.Smoothed > sm.Smoothed and sm2.Smoothed < 0.8, "smoothing increases monotonically toward raw")
local smHold = AnchorService.updateAnchorLoadState(sm, 0.8, 0, defaultCfg)
check(near(smHold.Smoothed, sm.Smoothed, 1e-12), "zero dt holds smoothed load")
local smBad = AnchorService.updateAnchorLoadState(sm, 0 / 0, 1 / 60, defaultCfg)
check(finite(smBad.Smoothed) and smBad.Smoothed <= sm.Smoothed, "NaN raw load decays safely")
check(AnchorService.updateAnchorLoadState(nil, 0.9, 0.1, hcfg).Smoothed == 0.9, "Smoothing <= 0 uses raw value")

-- 3. ShipPropRigController pure math -------------------------------------------
local rad = math.rad
check(near(ShipPropRigController.rudderToWheelTarget(1), rad(135), 1e-9), "rudder +1 -> +135 deg wheel target")
check(near(ShipPropRigController.rudderToWheelTarget(-1), -rad(135), 1e-9), "rudder -1 -> -135 deg wheel target")
check(near(ShipPropRigController.rudderToWheelTarget(3), rad(135), 1e-9), "rudder clamped to +1")
check(ShipPropRigController.rudderToWheelTarget(0 / 0) == 0, "NaN rudder -> 0 target")
check(near(ShipPropRigController.rudderToWheelTarget(0.5, rad(90)), rad(45), 1e-9), "custom max angle honored")

local wheelOpts = { MaxAngleRad = 2.0, Rate = 4.0 }
local w0 = ShipPropRigController.computeWheelAngle(0, 1, 0.1, wheelOpts)
check(near(w0, 0.4, 1e-9), "wheel servo moves at rate*dt toward target")
local w1 = ShipPropRigController.computeWheelAngle(w0, 1, 0.1, wheelOpts)
check(near(w1, 0.8, 1e-9), "wheel servo continues toward target")
local wSnap = ShipPropRigController.computeWheelAngle(1.95, 1, 0.1, wheelOpts)
check(near(wSnap, 2.0, 1e-9), "wheel servo snaps when target within step")
check(near(ShipPropRigController.computeWheelAngle(0.5, 0, 0.1, wheelOpts), 0.1, 1e-9), "wheel servo returns toward center")
check(near(ShipPropRigController.computeWheelAngle(0.5, 1, 0 / 0, wheelOpts), 0.5, 1e-9), "NaN dt holds wheel angle")
check(ShipPropRigController.computeWheelAngle(0, 0 / 0, 0.1, wheelOpts) == 0, "NaN rudder drives wheel target 0")

local lidOpts = { OpenAngleRad = -1.2, Rate = 3.0 }
local lid0 = ShipPropRigController.computeLidAngle(0, false, 0.1, lidOpts)
check(lid0 == 0, "lid stays closed when repair inactive")
local lid1 = ShipPropRigController.computeLidAngle(0, true, 0.1, lidOpts)
check(near(lid1, -0.3, 1e-9), "lid opens at rate toward negative open angle")
local lidOpen = ShipPropRigController.computeLidAngle(-1.1, true, 0.1, lidOpts)
check(near(lidOpen, -1.2, 1e-9), "lid snaps to open angle")
local lidClose = ShipPropRigController.computeLidAngle(-1.2, false, 0.1, lidOpts)
check(near(lidClose, -0.9, 1e-9), "lid closes when repair ends")
check(near(ShipPropRigController.computeLidAngle(-0.5, nil, 0.1, lidOpts), -0.2, 1e-9), "nil repair flag treated as inactive")

check(near(ShipPropRigController.needleAngleForHeading(0), 0, 1e-9), "compass heading 0 -> 0 rad")
check(near(ShipPropRigController.needleAngleForHeading(90), rad(90), 1e-9), "compass heading 90 -> pi/2")
check(near(ShipPropRigController.needleAngleForHeading(370), rad(10), 1e-9), "compass heading wraps 370 -> 10 deg")
check(near(ShipPropRigController.needleAngleForHeading(-90), -rad(90), 1e-9), "compass heading -90 -> -pi/2")
check(ShipPropRigController.needleAngleForHeading(0 / 0) == 0, "NaN heading -> 0")
local needleOpts = { Rate = rad(90) }
local n0 = ShipPropRigController.computeNeedleAngle(rad(350), 10, 1.0, needleOpts)
check(near(ShipPropRigController.wrapAngle(n0), rad(10), 1e-9), "needle takes shortest path across 0/360 wrap")
local nMid = ShipPropRigController.computeNeedleAngle(0, 90, 0.5, needleOpts)
check(near(nMid, rad(45), 1e-9), "needle servo rate limited")
check(near(ShipPropRigController.servoAngle(5, 5, 1, 1), 5, 1e-9), "servo at target is stable")

-- 4. ShipAnchorVisualController pose ------------------------------------------
local pRaised = ShipAnchorVisualController.computeAnchorPose("Raised", 10)
check(pRaised.Progress == 0 and pRaised.ChainVisible == false and pRaised.Taut == false, "anchor Raised stowed, chain hidden")
check(pRaised.WindlassActive == false and pRaised.WindlassSpin == 0, "anchor Raised windlass idle")

local pLowerHalf = ShipAnchorVisualController.computeAnchorPose("Lowering", 1.0)
check(near(pLowerHalf.Progress, 0.5, 1e-9), "Lowering at 1.0s of 2.0s -> 50% depth")
check(pLowerHalf.ChainVisible == true, "Lowering chain visible")
check(pLowerHalf.WindlassActive == true and pLowerHalf.WindlassSpin < 0, "Lowering windlass spins while paying out")
local pLowerEnd = ShipAnchorVisualController.computeAnchorPose("Lowering", 5.0)
check(near(pLowerEnd.Progress, 1, 1e-9), "Lowering clamps at full depth")

local pDeployed = ShipAnchorVisualController.computeAnchorPose("Deployed", 0)
check(pDeployed.Progress == 1 and pDeployed.ChainVisible == true, "Deployed full depth, chain visible")
check(pDeployed.Taut == false and pDeployed.Vibrate == false, "Deployed chain slack")
check(pDeployed.WindlassActive == false, "Deployed windlass idle")

local pDragging = ShipAnchorVisualController.computeAnchorPose("Dragging", 0)
check(pDragging.Progress == 1 and pDragging.Taut == true and pDragging.Vibrate == true, "Dragging chain taut + vibrate")
check(pDragging.WindlassActive == false and pDragging.WindlassSpin == 0, "Dragging windlass idle")

local pRaiseHalf = ShipAnchorVisualController.computeAnchorPose("Raising", 0.75)
check(near(pRaiseHalf.Progress, 0.5, 1e-9), "Raising at 0.75s of 1.5s -> 50% depth")
check(pRaiseHalf.WindlassActive == true and pRaiseHalf.WindlassSpin > 0, "Raising windlass spins in reverse")
local pRaiseEnd = ShipAnchorVisualController.computeAnchorPose("Raising", 2.0)
check(near(pRaiseEnd.Progress, 0, 1e-9) and pRaiseEnd.ChainVisible == false, "Raising end stowed, chain hidden")

local pContLower = ShipAnchorVisualController.computeAnchorPose("Lowering", 0, { StartProgress = 0.4 })
check(near(pContLower.Progress, 0.4, 1e-9), "Lowering starts from current continuity progress")
local pContRaise = ShipAnchorVisualController.computeAnchorPose("Raising", 0.75, { StartProgress = 0.6 })
check(near(pContRaise.Progress, 0.3, 1e-9), "Raising continues from current continuity progress")
check(ShipAnchorVisualController.computeAnchorPose("Bogus", 1).State == "Raised", "unknown anchor state reads as Raised")
check(near(ShipAnchorVisualController.computeAnchorPose("Lowering", 0 / 0).Progress, 0, 1e-9), "NaN elapsed treated as 0")

-- 5. Assembly helper surface ---------------------------------------------------
check(type(ShipPropAssemblyController.findShip) == "function", "assembly exports findShip")
check(type(ShipPropAssemblyController.resolveMountCFrame) == "function", "assembly exports resolveMountCFrame")
check(type(ShipPropAssemblyController.mountClone) == "function", "assembly exports mountClone")
check(type(ShipPropAssemblyController.loadShipLayout) == "function", "assembly exports loadShipLayout")

print(string.format("test_ship_props: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d checks failed", failed))
end
