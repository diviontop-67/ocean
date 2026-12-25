-- Pure + constructor-level Lune tests for ocean surface interaction consumers:
--   * StormFoamVfx event response table, bounded event queue caps, rain ripple
--     rate/accumulator/placement/alpha helpers and cold foam tint
--   * StormShoreVfx shore event response, nearest point selection, burst counts
--   * StormSpray crest-normal emit direction, density, event burst counts
--   * OceanFoamOverlay look style multipliers + cold grey-white palette
--   * OceanSwim character water cue helpers (entry/step/wake/drag)
-- Run: lune run tests/test_ocean_surface_interaction.luau

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
Color3 = roblox.Color3
CFrame = roblox.CFrame

-- Minimal Roblox shim so the client modules load in Lune (no Instances built).
local attrs = {}
local mockWorkspace = {
	GlobalWind = nil,
	CurrentCamera = nil,
	FindFirstChild = function()
		return nil
	end,
	GetAttribute = function(_, key)
		return attrs[key]
	end,
	SetAttribute = function(_, key, value)
		attrs[key] = value
	end,
	GetServerTimeNow = function()
		return 0
	end,
}
local emptySignal = {
	Connect = function()
		return { Disconnect = function() end }
	end,
}
local services = {
	Workspace = mockWorkspace,
	RunService = { RenderStepped = emptySignal },
	UserInputService = { TouchEnabled = false, KeyboardEnabled = true, InputBegan = emptySignal, InputEnded = emptySignal },
	ReplicatedStorage = { FindFirstChild = function() return nil end },
	Players = {},
	Lighting = {},
	AssetService = {},
	SoundService = {},
}
game = {
	GetService = function(_, name)
		return services[name] or {}
	end,
}
script = {}
Random = {
	new = function()
		return {
			NextNumber = function(_, a, b)
				if a ~= nil and b ~= nil then
					return (a + b) * 0.5
				end
				return 0.5
			end,
			NextInteger = function(_, a, b)
				return a or 1
			end,
		}
	end,
}
Instance = {
	new = function(className)
		return { ClassName = className, Destroy = function() end }
	end,
}

local Events = require("../src/shared/OceanWaveEvents")
local StormFoamVfx = require("../src/client/StormFoamVfx")
local StormShoreVfx = require("../src/client/StormShoreVfx")
local StormSpray = require("../src/client/StormSpray")
local OceanFoamOverlay = require("../src/shared/OceanFoamOverlay")
local OceanSwim = require("../src/client/OceanSwim")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end
local function finite(x)
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end
local function near(a, b, eps)
	return finite(a) and finite(b) and math.abs(a - b) <= (eps or 1e-6)
end
local function toBytes(c)
	return math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)
end
local function luminance(c)
	return c.R * 0.2126 + c.G * 0.7152 + c.B * 0.0722
end
local function event(kind, overrides)
	local e = {
		Sequence = 1,
		Time = 1.0,
		Kind = kind,
		Position = Vector3.new(10, 1, 20),
		Normal = Vector3.new(0, 1, 0),
		Energy = 0.8,
		Compression = 0.6,
		Breaking = 0.7,
		WaterVelocity = Vector3.new(1, 0, 0),
		SourceId = "test",
		Seed = 42,
	}
	for k, v in pairs(overrides or {}) do
		e[k] = v
	end
	return e
end

-- ===========================================================================
-- StormFoamVfx: event responses + queue caps
-- ===========================================================================
check(StormFoamVfx.isVisualEventKind("CrestBreak") == true, "foam visual kind CrestBreak")
check(StormFoamVfx.isVisualEventKind("RockImpact") == true, "foam visual kind RockImpact")
check(StormFoamVfx.isVisualEventKind("RainImpact") == true, "foam visual kind RainImpact")
check(StormFoamVfx.isVisualEventKind("CharacterEntry") == true, "foam visual kind CharacterEntry")
check(StormFoamVfx.isVisualEventKind("SurfaceLull") == false, "foam ignores SurfaceLull")
check(StormFoamVfx.isVisualEventKind("BubblePlume") == false, "foam ignores BubblePlume")
check(StormFoamVfx.isVisualEventKind(nil) == false, "foam rejects nil kind")
local crestResp = StormFoamVfx.getEventResponse("CrestBreak")
check(crestResp ~= nil and crestResp.PatchKind == "crest" and crestResp.Length >= 10, "CrestBreak response patch")
crestResp.Length = -1
check(StormFoamVfx.getEventResponse("CrestBreak").Length >= 10, "getEventResponse returns a copy")
check(StormFoamVfx.getEventResponse("SwimStroke").PatchKind == nil and StormFoamVfx.getEventResponse("SwimStroke").Ripple > 0,
	"SwimStroke is ripple-only")
check(StormFoamVfx.getEventResponse("RainImpact").Ripple > 0, "RainImpact stamps a ripple")
check(StormFoamVfx.getEventResponse("Nope") == nil, "unknown response nil")

local foam = StormFoamVfx.new(nil, {
	oceanEvents = Events,
	eventQueueCap = 4,
	mobile = false,
	windDirection = Vector3.new(0, 0, 1),
})
check(foam:getEventStats().queueCapacity == 4, "foam event queue cap option applied")
check(foam:submitOceanEvent(event("CrestBreak")) == true, "foam queues valid CrestBreak")
check(foam:submitOceanEvent(event("RockImpact")) == true, "foam queues valid RockImpact")
check(foam:submitOceanEvent(event("RainImpact")) == true, "foam queues valid RainImpact")
check(foam:submitOceanEvent(event("CharacterEntry")) == true, "foam queues valid CharacterEntry")
check(foam:getEventStats().queueSize == 4, "foam queue fills to cap")
check(foam:submitOceanEvent(event("CrestBreak", { SourceId = "second" })) == true, "foam accepts overflow by dropping oldest")
local fstats = foam:getEventStats()
check(fstats.queueSize == 4 and fstats.dropped == 1 and fstats.queued == 5, "foam queue cap drops oldest + counts")
check(foam:submitOceanEvent(event("SurfaceLull")) == false, "foam rejects non-visual kind")
check(foam:submitOceanEvent(event("CrestBreak", { Energy = 0 / 0 })) == false, "foam rejects NaN energy event")
check(foam:submitOceanEvent("bad") == false, "foam rejects non-table event")
fstats = foam:getEventStats()
check(fstats.invalid == 3, "foam invalid counter tracks rejected events")
check(foam:consumeOceanEvent(event("CrestBreak")) == true, "consumeOceanEvent alias queues")
check(foam:queueOceanEvent(event("CrestBreak")) == true, "queueOceanEvent alias queues")
check(foam._eventQueue:pop().Kind ~= nil, "foam queue internally holds sanitized events")

-- Foam tint is cold off-white / grey-white, never pure 255 white.
local v6Tint = StormFoamVfx.computeFoamTint(0.5, 1.0, false)
local vr, vg, vb = toBytes(v6Tint)
check(vr < 255 and vg < 255 and vb < 255, "foam tint never pure white")
check(vg >= vr and vb >= vg, "foam tint is cool grey-white")
local abyssalTint = StormFoamVfx.computeFoamTint(0.5, 0.78, false)
check(luminance(abyssalTint) < luminance(v6Tint), "Abyssal look dims foam tint")
local steelTint = StormFoamVfx.computeFoamTint(0.5, 1.12, false)
check(luminance(steelTint) > luminance(v6Tint), "Steel look brightens foam tint")
local windrowTint = StormFoamVfx.computeFoamTint(0.5, 1.0, true)
check(luminance(windrowTint) < luminance(v6Tint), "windrow tint cooler/dimmer than crest")
check(luminance(StormFoamVfx.computeFoamTint(0 / 0, 0 / 0, false)) == luminance(StormFoamVfx.computeFoamTint(0, 1, false)),
	"foam tint NaN-safe")

-- Rain ripple helpers --------------------------------------------------------
check(StormFoamVfx.rainRippleRate(0, 0) == 0, "no rain -> zero ripple rate")
check(StormFoamVfx.rainRippleRate(0, 1) == 0, "zero intensity -> zero ripple rate")
check(StormFoamVfx.rainRippleRate(2.0, 1.0) > StormFoamVfx.rainRippleRate(0.5, 0.2), "heavier rain -> more ripples")
check(StormFoamVfx.rainRippleRate(99, 99) <= 14 + 1e-9, "rain ripple rate capped")
check(StormFoamVfx.rainRippleRate(0 / 0, math.huge) == 0, "rain ripple NaN-safe")
local acc, spawns = StormFoamVfx.advanceRainAccumulator(0, 10, 0.1, 2)
check(spawns == 1 and near(acc, 0, 1e-9), "rain accumulator spawns whole impacts")
acc, spawns = StormFoamVfx.advanceRainAccumulator(0.95, 10, 0.2, 2)
check(spawns == 2 and acc <= 1 + 1e-9, "rain accumulator honors max spawns and caps carry")
acc, spawns = StormFoamVfx.advanceRainAccumulator(0, 0, 0.1, 2)
check(spawns == 0 and acc == 0, "zero rate -> no spawns")
local nacc, nspawns = StormFoamVfx.advanceRainAccumulator(0 / 0, -5, math.huge, 0 / 0)
check(finite(nacc) and nacc >= 0 and nacc <= 1 and nspawns == 0, "rain accumulator edge inputs safe")

local px1, pz1 = StormFoamVfx.rainRipplePlacement(12345, 100, -50, 5, 26)
local px2, pz2 = StormFoamVfx.rainRipplePlacement(12345, 100, -50, 5, 26)
check(px1 == px2 and pz1 == pz2, "rain placement deterministic")
local dist = math.sqrt((px1 - 100) ^ 2 + (pz1 - (-50)) ^ 2)
check(dist >= 5 - 1e-6 and dist <= 26 + 1e-6, "rain placement inside camera annulus")
local px3, pz3 = StormFoamVfx.rainRipplePlacement(54321, 100, -50, 5, 26)
check(px3 ~= px1 or pz3 ~= pz1, "rain placement jittered across seeds")
local ex, ez = StormFoamVfx.rainRipplePlacement(0 / 0, 0 / 0, 0 / 0, 5, 26)
check(finite(ex) and finite(ez), "rain placement NaN-safe")

check(StormFoamVfx.computeRippleAlpha(0, 1, 0.3) == 0, "ripple alpha starts at 0")
check(StormFoamVfx.computeRippleAlpha(1, 1, 0.3) == 0, "ripple alpha ends at 0")
local midAlpha = StormFoamVfx.computeRippleAlpha(0.35, 1, 0.3)
check(midAlpha > 0 and midAlpha <= 0.3, "ripple alpha peaks within base opacity")
check(StormFoamVfx.computeRippleAlpha(0.35, 0.78, 0.3) < midAlpha, "Abyssal look dims ripple alpha")
check(StormFoamVfx.computeRippleAlpha(0.35, 1.12, 0.3) > midAlpha, "Steel look brightens ripple alpha")
check(StormFoamVfx.computeRippleAlpha(0 / 0, 0 / 0, 0 / 0) <= 1, "ripple alpha NaN-safe")

-- ===========================================================================
-- StormShoreVfx pure helpers
-- ===========================================================================
local shoreRock = StormShoreVfx.getEventResponse("RockImpact")
check(shoreRock ~= nil and shoreRock.Radius > 0 and shoreRock.Emission > 0, "shore RockImpact response")
check(StormShoreVfx.getEventResponse("WaveSlap") ~= nil, "shore WaveSlap surf response")
check(StormShoreVfx.getEventResponse("CrestBreak") ~= nil, "shore CrestBreak response")
check(StormShoreVfx.getEventResponse("SurfaceLull") == nil, "shore ignores SurfaceLull")
local pts = {
	{ x = 0, z = 0, scale = 1 },
	{ x = 40, z = 0, scale = 1 },
	{ x = 92, z = 0, scale = 2 },
}
local idx, d = StormShoreVfx.selectShorePoint(pts, 42, 3, 20)
check(idx == 2 and near(d, math.sqrt(4 + 9), 1e-5), "shore selects nearest point in range")
idx = StormShoreVfx.selectShorePoint(pts, 300, 300, 20)
check(idx == nil, "shore rejects events out of range")
idx = StormShoreVfx.selectShorePoint(pts, 70, 0, 12) -- point 3 reach = 24 (scale 2)
check(idx == 3, "shore point scale stretches reach")
check(select("#", StormShoreVfx.selectShorePoint(nil, 0, 0, 20)) == 2, "shore nil points safe")
local c1 = StormShoreVfx.computeEventEmitCount(0.2, 0.2, 1, 4)
local c2 = StormShoreVfx.computeEventEmitCount(1.0, 1.0, 1, 6)
check(c1 >= 1 and c1 <= 8 and c2 >= c1 and c2 <= 8, "shore emit count bounded and energy-scaled")
check(StormShoreVfx.computeEventEmitCount(0 / 0, math.huge, 99, 0 / 0) <= 8, "shore emit count edge safe")

-- ===========================================================================
-- StormSpray pure helpers
-- ===========================================================================
check(StormSpray.getEventBurst("CrestBreak") ~= nil, "spray CrestBreak response")
check(StormSpray.getEventBurst("BowSplash") ~= nil, "spray BowSplash response")
check(StormSpray.getEventBurst("SurfaceLull") == nil, "spray ignores SurfaceLull")
local resp = StormSpray.getEventBurst("CrestBreak")
local s1 = StormSpray.computeEventEmitCount(0.1, 0.1, resp, false)
local s2 = StormSpray.computeEventEmitCount(1.0, 1.0, resp, false)
local sMobile = StormSpray.computeEventEmitCount(1.0, 1.0, resp, true)
check(s1 >= 1 and s2 >= s1 and s2 <= resp.MaxParticles, "spray emit count bounded")
check(sMobile <= s2, "mobile spray emit count reduced")
check(StormSpray.computeEventEmitCount(0 / 0, math.huge, nil, false) == 0, "spray nil response -> 0")

local flatDir = StormSpray.computeEmitDirection(nil, Vector3.new(0, 0, 1), 0.3)
check(near(flatDir.Magnitude, 1, 1e-5) and flatDir.Y > 0 and flatDir.Z > 0.7, "spray default emit dir wind + tilt")
local tilted = StormSpray.computeEmitDirection(Vector3.new(0.6, 0.8, 0), Vector3.new(0, 0, 1), 0.3)
check(near(tilted.Magnitude, 1, 1e-5) and tilted.X > 0.05, "spray emit dir uses crest normal")
local nanDir = StormSpray.computeEmitDirection(Vector3.new(0 / 0, 0, 0), Vector3.new(0 / 0, 0, 0), 0 / 0)
check(finite(nanDir.X) and finite(nanDir.Y) and finite(nanDir.Z) and near(nanDir.Magnitude, 1, 1e-5), "spray emit dir NaN-safe")
check(near(StormSpray.computeEmitDirection(Vector3.new(0, 1, 0), Vector3.new(0, 0, 1), 0).Z, 1, 1e-5), "flat crest normal keeps wind heading")
check(StormSpray.computeSprayDensity(0, 0, 0) == 0, "spray density zero")
check(StormSpray.computeSprayDensity(1, 1, 1) > StormSpray.computeSprayDensity(0.3, 0, 0), "spray density monotonic")
check(StormSpray.computeSprayDensity(99, 99, 99) <= 1, "spray density clamped")
check(finite(StormSpray.computeSprayDensity(0 / 0, math.huge, -1)), "spray density NaN-safe")

-- ===========================================================================
-- OceanFoamOverlay look styles + cold palette
-- ===========================================================================
local v6Style = OceanFoamOverlay.resolveLookStyle("NorthAtlanticV6")
check(v6Style.LookId == "NorthAtlanticV6" and near(v6Style.OpacityMultiplier, 1.0), "overlay V6 identity")
local glassStyle = OceanFoamOverlay.resolveLookStyle("AbyssalGlass")
check(glassStyle.LookId == "AbyssalGlass" and near(glassStyle.OpacityMultiplier, 0.78), "overlay Abyssal 0.78")
local steelStyle = OceanFoamOverlay.resolveLookStyle("WindCombedSteel")
check(steelStyle.LookId == "WindCombedSteel" and near(steelStyle.OpacityMultiplier, 1.12), "overlay Steel 1.12")
check(OceanFoamOverlay.resolveLookStyle("Nope").LookId == "NorthAtlanticV6", "overlay unknown look -> V6")
check(OceanFoamOverlay.resolveLookStyle("Abyssal Glass").LookId == "AbyssalGlass", "overlay display-name alias")
check(OceanFoamOverlay.resolveLookStyle({ Id = "WindCombedSteel", OpacityMultiplier = 0.9 }).OpacityMultiplier == 0.9,
	"overlay profile multiplier override")
check(v6Style.Body ~= nil and v6Style.Edge ~= nil, "overlay V6 palette present")
local br, bg, bb = toBytes(v6Style.Body)
check(br < 255 and bg < 255 and bb < 255, "overlay body is cold grey-white, not pure white")
-- No neon cyan: blue should not dominate red by a huge margin.
local cr, cg, cb = toBytes(v6Style.Crack)
check(cb - cr < 70 and cg - cr < 70, "overlay crack avoids neon cyan")
local v6Scaled = OceanFoamOverlay.scaledPalette(v6Style)
local glassScaled = OceanFoamOverlay.scaledPalette(glassStyle)
local steelScaled = OceanFoamOverlay.scaledPalette(steelStyle)
check(luminance(glassScaled.Body) < luminance(v6Scaled.Body), "Abyssal palette dimmer")
check(luminance(steelScaled.Body) > luminance(v6Scaled.Body), "Steel palette brighter")
check(luminance(glassScaled.Edge) < luminance(steelScaled.Edge), "Abyssal edge dimmer than Steel edge")
check(v6Scaled.Body.R >= 0 and v6Scaled.Body.R <= 1, "scaled palette stays in Color3 range")

-- ===========================================================================
-- OceanSwim character water cue helpers
-- ===========================================================================
local SW = OceanSwim.Pure
check(type(SW) == "table", "OceanSwim.Pure exported")
check(SW.entrySplashScale(0.2, 0.8, -10, 5) == 0, "no entry splash without air->water crossing")
check(SW.entrySplashScale(-0.1, 0.3, -6, 4) > 0, "entry splash triggers on air->water crossing")
check(SW.entrySplashScale(-0.1, 0.3, -34, 4) > SW.entrySplashScale(-0.1, 0.3, -6, 4), "faster fall -> broader entry splash")
check(SW.entrySplashScale(-0.1, 0.3, -80, 4) <= 1, "entry splash capped at 1")
check(finite(SW.entrySplashScale(0 / 0, 1, -10, 4)) and SW.entrySplashScale(0, 1, 0 / 0, 0 / 0) == 0.12,
	"entry splash edge-safe")
local hugeEntry = SW.entrySplashScale(0, math.huge, -10, 0)
check(finite(hugeEntry) and hugeEntry <= 1, "entry splash huge depth finite")

check(SW.stepSplashScale(0, 0.3) == 0, "standing still -> no step splash")
check(SW.stepSplashScale(12, 0) == 0, "dry feet -> no step splash")
check(SW.stepSplashScale(12, 2.5) == 0, "deep water -> no step splash")
local stepMid = SW.stepSplashScale(10, 0.35)
check(stepMid > 0 and stepMid <= 1, "shallow walking -> step splash in 0..1")
check(SW.stepSplashScale(16, 0.35) > stepMid, "faster walk -> stronger step splash")
check(SW.stepSplashScale(10, 0.85) < stepMid, "deeper shallow water -> weaker step splash")
check(SW.stepSplashScale(0 / 0, 0.4) == 0, "step splash NaN-safe")

local drag = SW.relativeWaterDrag(Vector3.new(10, -3, 4), Vector3.new(2, 50, 0), 16)
check(drag.Relative.Y == 0, "relative water drag is horizontal")
check(near(drag.Relative.X, 8) and near(drag.Relative.Z, 4), "relative water drag subtracts water flow")
check(drag.Drag > 0 and drag.Drag <= 1 and near(drag.Speed, math.sqrt(80), 1e-5), "relative water drag magnitude/drag")
local stillDrag = SW.relativeWaterDrag(Vector3.new(0, 0, 0), Vector3.new(0, 5, 0))
check(stillDrag.Speed == 0 and stillDrag.Drag == 0, "zero relative velocity -> zero drag")
local edgeDrag = SW.relativeWaterDrag("bad", math.huge, -4)
check(edgeDrag.Drag == 0 and finite(edgeDrag.Speed), "relative water drag edge-safe")

check(SW.swimWakeScale(15, 0.4, 12) > 0.4, "surface sprint swim -> wake ribbon")
check(SW.swimWakeScale(15, 0.4, 12) > SW.swimWakeScale(15, 0.4, 0), "relative water speed adds wake drag cue")
check(SW.swimWakeScale(15, 5.0, 12) == 0, "deep swim -> no surface wake")
check(SW.swimWakeScale(0, 0.4, 12) == 0, "no speed -> no wake")
check(SW.swimWakeScale(15, 0.4, 12) <= 1 and SW.swimWakeScale(99, 0.4, 99) <= 1, "swim wake capped at 1")
check(SW.swimWakeScale(0 / 0, 0 / 0, 0 / 0) == 0, "swim wake NaN-safe")

print(string.format("test_ocean_surface_interaction: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d ocean surface interaction checks failed", failed))
end
