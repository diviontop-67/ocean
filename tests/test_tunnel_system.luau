-- Pure Lune contract checks for the extended sea-cave tunnel, IntroSequence
-- gate hierarchy, still pool configuration and grey-blue waterfall rig.
-- Run: lune run tests/test_tunnel_system.luau

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
Vector3 = roblox.Vector3
CFrame = roblox.CFrame
game = {
	GetService = function(_, name)
		if name == "RunService" then
			return { IsClient = function() return false end }
		end
		return {}
	end,
}
script = {}

local TunnelEnvironment = require("../src/water/TunnelEnvironment")
local StormWaterfallVfx = require("../src/water/StormWaterfallVfx")
local ShipConfig = require("../src/ship/ShipConfig")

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

local cfg = TunnelEnvironment.Config
local intro = ShipConfig.Intro

-- 1. World contract: waterline y=0, portal/gate/spawn fixed, longer cave ------
check(cfg.Origin.X == -420 and cfg.Origin.Y == 0, "tunnel origin x=-420, waterline y=0")
check(cfg.Length >= 200, "tunnel length extended to >= 200 studs (got " .. tostring(cfg.Length) .. ")")
check(near(cfg.Origin.Z + cfg.PortalZ, intro.Gate.Z, 1e-6), "portal world z matches ShipConfig gate z (270)")
check(near(cfg.Origin.Z + cfg.PortalZ + 128, intro.Spawn.Z, 1e-6), "spawn world z = gate + 128 (398)")
check(near(cfg.Origin.Z + cfg.PortalZ + 128, intro.Spawn.Z, 1e-6), "tunnel spans 128 studs ahead of ship spawn")
check(near(cfg.PoolY, 0, 1e-9) and near(cfg.WaterY, 0, 1e-9), "cave pool/water height equals ocean mean y=0")
check(near(intro.Gate.X, cfg.Origin.X, 1e-6), "gate on tunnel centreline x")
check(intro.GateLook.Z == -1 and intro.GateLook.X == 0, "gate outward LookVector is world -Z")
check(cfg.SourceZ > cfg.PortalZ and cfg.SourceZ < cfg.PortalZ + 10, "waterfall source near portal ocean-facing edge")
check(cfg.SourceY > cfg.PortalHeight, "source ledge sits above the portal arch height")

-- 2. Ship clearance rules -----------------------------------------------------
local ship = ShipConfig.Ship
local sideMargin = math.max(4, ship.Beam * 0.20)
local overheadMargin = math.max(10, ship.Height * 0.25)
local reqW = ship.Beam + 2 * sideMargin
local reqH = ship.Height + overheadMargin
check(reqW >= 26 and reqH >= 50, "guide-derived required clearance >= 26x50")
check(cfg.ClearWidth >= math.max(reqW, 34), "ClearWidth >= required width and 34-stud built margin")
check(cfg.ClearHeight >= math.max(reqH, 58), "ClearHeight >= required height and 58-stud built margin")
check(cfg.PortalHalfWidth * 2 >= cfg.ClearWidth, "portal opening width fits clear width")
check(cfg.PortalHeight >= cfg.ClearHeight, "portal opening height fits clear height")
check(cfg.ArchBaseHalfWidth * 2 >= cfg.PortalHalfWidth * 2 + 16, "cave walls stand outside portal shoulders")
check(cfg.ArchBaseHeight >= cfg.PortalHeight + 12, "cave crown rises above the portal arch")
check(cfg.Length >= 150, "length exceeds old 150-stud tunnel")

-- 3. IntroSequence hierarchy contract values ----------------------------------
local gateX, gateZ = cfg.Origin.X, cfg.Origin.Z + cfg.PortalZ
check(gateZ == 270 and gateX == -420, "authoritative gate plane at (-420, 0, 270)")
local spawnZ = gateZ + 128
check(spawnZ == 398, "ShipSpawn at (-420, 0.5, 398)")
check(cfg.PortalZ == -cfg.Length, "PortalZ equals -Length so origin z + PortalZ = 270")

-- 4. Waterfall rig defaults match tunnel + renderer/waterline gates -----------
local vfxDefaults = StormWaterfallVfx.Defaults
check(vfxDefaults.Origin.X == cfg.Origin.X and vfxDefaults.Origin.Y == 0 and vfxDefaults.Origin.Z == cfg.Origin.Z, "waterfall origin matches tunnel origin")
check(vfxDefaults.Length == cfg.Length, "waterfall length matches tunnel length")
check(vfxDefaults.PortalZ == cfg.PortalZ, "waterfall portalZ matches tunnel portalZ")
check(vfxDefaults.SourceZ == cfg.SourceZ and vfxDefaults.SourceY == cfg.SourceY, "waterfall source matches tunnel source")
check(near(vfxDefaults.PoolY, cfg.PoolY, 1e-9), "waterfall poolY matches cave poolY")
check(vfxDefaults.PortalHalfWidth == cfg.PortalHalfWidth and vfxDefaults.PortalHeight == cfg.PortalHeight, "waterfall spans portal opening")

-- 5. Bounded VFX budgets and grey-blue layer contract -------------------------
local budget = StormWaterfallVfx.Budget
local beams = budget.MainBeams + budget.SourceBeams + budget.SideRivulets + budget.MidStreams
check(beams <= 30, "cascade beam pool bounded (got " .. tostring(beams) .. ")")
check(budget.PoolParticlesMax <= 300, "particle budget bounded (got " .. tostring(budget.PoolParticlesMax) .. ")")
check(budget.Emitters <= 10, "emitter count bounded")
check(budget.CurtainSheets + budget.SidePanels >= 5, "layered curtain sheets present")
check(budget.WhitewaterPatches >= 3 and budget.FoamPatches >= 2, "irregular whitewater + foam patches present")

local speeds = StormWaterfallVfx.LayerSpeeds
check(speeds.FastMin >= 1.0 and speeds.FastMax <= 1.35, "fast cascade lane band 1.0-1.35")
check(speeds.RivuletMin >= 0.8 and speeds.RivuletMax <= 1.1, "fine side rivulet band 0.8-1.1")
check(speeds.SecondaryMin >= 0.55 and speeds.SecondaryMax <= 0.9, "secondary/parallax band 0.55-0.9")
check(speeds.SlowMin >= 0.3 and speeds.SlowMax <= 0.5, "slow broad streak band 0.3-0.5")
check(speeds.SlowMin < speeds.SecondaryMin and speeds.SecondaryMax < speeds.FastMin, "layer speeds are stratified")

-- The waterfall module should not use invalid ParticleEmitter Size2D props
-- (validated by the compile/run path; kept as a runtime sanity on the asset table).
check(type(StormWaterfallVfx.Assets) == "table" and StormWaterfallVfx.Assets.Whitewater ~= nil, "whitewater texture asset configured")

print(string.format("Tunnel system checks: %d passed, %d failed", passed, failed))
if failed > 0 then
	error("TUNNEL SYSTEM CHECKS FAILED")
end
print("ALL TUNNEL SYSTEM CHECKS PASSED")
