-- Pure + constructor-level Lune tests for look-specific foam/wake styles and
-- weather-stage windrow gating (OceanLooksR2 findings 2, 6, 7; master Sections
-- 51.4, 52.4, 55.3, 56.2).
-- Run: lune run tests/test_foam_look.luau

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
Vector3 = roblox.Vector3
CFrame = roblox.CFrame

local attrs = {}
local mockWorkspace = {
	GlobalWind = nil,
	FindFirstChild = function(_, _name)
		return nil
	end,
	GetAttribute = function(_, key)
		return attrs[key]
	end,
	SetAttribute = function(_, key, value)
		attrs[key] = value
	end,
}
game = {
	GetService = function(_, name)
		if name == "Workspace" then
			return mockWorkspace
		end
		return {}
	end,
}
script = {}
-- Deterministic Random stand-in for ShipWakeController.new (no instancing).
Random = {
	new = function()
		return {
			NextNumber = function(_, a, b)
				if a ~= nil and b ~= nil then
					return (a + b) * 0.5
				end
				return 0.5
			end,
		}
	end,
}

local StormFoamVfx = require("../src/client/StormFoamVfx")
local ShipWakeController = require("../src/ship/ShipWakeController")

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
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-9)
end
local function toBytes(c)
	return math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)
end
local function sameColor(a, b)
	local ar, ag, ab = toBytes(a)
	local br, bg, bb = toBytes(b)
	return ar == br and ag == bg and ab == bb
end
local function luminance(c)
	return c.R * 0.2126 + c.G * 0.7152 + c.B * 0.0722
end

-- 1. Weather-stage resolution ------------------------------------------------
check(StormFoamVfx.resolveWeatherStage("Lull") == "Lull", "stage Lull")
check(StormFoamVfx.resolveWeatherStage("StormBuilding") == "StormBuilding", "stage StormBuilding")
check(StormFoamVfx.resolveWeatherStage("FullStorm") == "FullStorm", "stage FullStorm")
check(StormFoamVfx.resolveWeatherStage("Squall") == "Squall", "stage Squall")
check(StormFoamVfx.resolveWeatherStage("EyeRelief") == "EyeRelief", "stage EyeRelief")
check(StormFoamVfx.resolveWeatherStage("Extreme") == "Squall", "alias Extreme -> Squall")
check(StormFoamVfx.resolveWeatherStage("eye") == "EyeRelief", "alias eye -> EyeRelief")
check(StormFoamVfx.resolveWeatherStage("Storm Building") == "StormBuilding", "alias spaced Storm Building")
check(StormFoamVfx.resolveWeatherStage("calm") == "Lull", "alias calm -> Lull")
check(StormFoamVfx.resolveWeatherStage(nil) == "FullStorm", "nil stage -> FullStorm")
check(StormFoamVfx.resolveWeatherStage("unknown") == "FullStorm", "unknown stage -> FullStorm")

-- 2. Windrow stage gating ----------------------------------------------------
local lull = StormFoamVfx.getWindrowProfile("Lull")
local building = StormFoamVfx.getWindrowProfile("StormBuilding")
local full = StormFoamVfx.getWindrowProfile("FullStorm")
local squall = StormFoamVfx.getWindrowProfile("Squall")
local eye = StormFoamVfx.getWindrowProfile("EyeRelief")
for _, prof in ipairs({ lull, building, full, squall, eye }) do
	check(prof.WindrowChance >= 0 and prof.WindrowChance <= 1, "windrow chance in 0..1 " .. prof.Stage)
	check(prof.AdvectionScale > 0 and prof.AdvectionScale < 0.5, "advection scale sane " .. prof.Stage)
	check(prof.LengthScale > 0.7 and prof.LengthScale < 1.2, "length scale restrained " .. prof.Stage)
	check(prof.WidthScale > 0.7 and prof.WidthScale < 1.2, "width scale restrained " .. prof.Stage)
end
check(building.WindrowChance > lull.WindrowChance, "StormBuilding more windrows than Lull")
check(full.WindrowChance > lull.WindrowChance, "FullStorm more windrows than Lull")
check(squall.WindrowChance > lull.WindrowChance, "Squall more windrows than Lull")
check(full.WindrowChance > eye.WindrowChance, "FullStorm more windrows than EyeRelief")
check(squall.WindrowChance >= full.WindrowChance, "Squall >= FullStorm windrow chance")
check(eye.WindrowChance < lull.WindrowChance, "EyeRelief fewer windrows than Lull")
check(squall.AdvectionScale > full.AdvectionScale, "Squall advection > FullStorm")
check(full.AdvectionScale > lull.AdvectionScale, "FullStorm advection > Lull")
check(StormFoamVfx.getWindrowProfile("Extreme").WindrowChance == squall.WindrowChance,
	"Extreme alias uses Squall windrow gating")
-- Returned tables are fresh copies.
lull.WindrowChance = 99
check(StormFoamVfx.getWindrowProfile("Lull").WindrowChance ~= 99, "windrow profile returns a copy")

-- 3. Wind advection vector ---------------------------------------------------
local advCrest = StormFoamVfx.windAdvection(0.6, 0.8, 24, "FullStorm", false)
local advWindrow = StormFoamVfx.windAdvection(0.6, 0.8, 24, "FullStorm", true)
check(near(advCrest.Magnitude, 24 * full.AdvectionScale, 1e-6), "crest advection magnitude = speed * scale")
check(near(advWindrow.Magnitude, 24 * full.AdvectionScale * 1.25, 1e-6), "windrow advection magnitude uses 1.25x")
check(advCrest.X > 0 and advCrest.Z > 0 and advCrest.Y == 0, "advection follows wind heading in XZ")
check(near(advCrest.X / math.max(advCrest.Z, 1e-9), 0.6 / 0.8, 1e-6), "advection direction preserved")
local advSquall = StormFoamVfx.windAdvection(0.6, 0.8, 24, "Squall", false)
local advLull = StormFoamVfx.windAdvection(0.6, 0.8, 24, "Lull", false)
check(advSquall.Magnitude > advLull.Magnitude, "Squall advection stronger than Lull")
check(StormFoamVfx.windAdvection(0.6, 0.8, 0, "FullStorm", false).Magnitude == 0, "zero wind -> zero advection")
check(StormFoamVfx.windAdvection(0, 0, 24, "FullStorm", false).Magnitude == 0, "zero heading -> zero advection")

-- 4. Windrow shape restraint -------------------------------------------------
local len, wid = StormFoamVfx.computeWindrowSize(40, 12, "FullStorm")
check(len <= 20 and len >= 6, "windrow length clamped to restrained range")
check(wid <= 3.2 and wid >= 1.5, "windrow width clamped to restrained range")
local smallLen, smallWid = StormFoamVfx.computeWindrowSize(1, 0.5, "EyeRelief")
check(smallLen >= 6 and smallWid >= 1.5, "windrow minimum size enforced")
local squallLen = StormFoamVfx.computeWindrowSize(12, 3, "Squall")
local lullLen = StormFoamVfx.computeWindrowSize(12, 3, "Lull")
check(squallLen >= lullLen, "Squall windrow length >= Lull")
check(squallLen <= 20, "Squall windrow length still restrained")

-- 5. Pooled patch alpha look multiplier + windrow cap ------------------------
check(near(StormFoamVfx.computePatchAlpha(0.8, 1.0, 1, 1, 1), 0.8), "V6 alpha identity")
check(near(StormFoamVfx.computePatchAlpha(0.8, 0.78, 1, 1, 1), 0.624), "Abyssal alpha 0.78x")
check(near(StormFoamVfx.computePatchAlpha(0.8, 1.12, 1, 1, 1), 0.896), "Steel alpha 1.12x")
check(StormFoamVfx.computePatchAlpha(0.9, 1.12, 1, 1, 1, true) <= 0.78,
	"windrow alpha capped below crest to protect wake contrast")
check(StormFoamVfx.computePatchAlpha(2, 2, 1, 1, 1) <= 1, "alpha clamps at 1")

-- 6. Foam look style resolution ----------------------------------------------
local v6Foam = StormFoamVfx.resolveLookStyle("NorthAtlanticV6")
check(v6Foam.OpacityMultiplier == 1.0 and v6Foam.SpawnRateMultiplier == 1.0, "V6 foam identity")
local glassFoam = StormFoamVfx.resolveLookStyle("AbyssalGlass")
check(near(glassFoam.OpacityMultiplier, 0.78) and near(glassFoam.SpawnRateMultiplier, 0.72),
	"AbyssalGlass foam 0.78 / 0.72")
local steelFoam = StormFoamVfx.resolveLookStyle("WindCombedSteel")
check(near(steelFoam.OpacityMultiplier, 1.12) and near(steelFoam.SpawnRateMultiplier, 1.18),
	"WindCombedSteel foam 1.12 / 1.18")
check(StormFoamVfx.resolveLookStyle("Nope").LookId == "NorthAtlanticV6", "unknown foam look -> V6")
local fromProfile = StormFoamVfx.resolveLookStyle({
	Id = "WindCombedSteel",
	FoamPatchOpacityMultiplier = 1.2,
	FoamPatchSpawnRateMultiplier = 1.3,
})
check(fromProfile.LookId == "WindCombedSteel" and near(fromProfile.OpacityMultiplier, 1.2)
	and near(fromProfile.SpawnRateMultiplier, 1.3), "foam resolve accepts look profile table")
local clampedFoam = StormFoamVfx.resolveLookStyle({ OpacityMultiplier = 9, SpawnRateMultiplier = 0.01 })
check(clampedFoam.OpacityMultiplier == 2.0, "foam opacity clamped high")
check(clampedFoam.SpawnRateMultiplier == 0.20, "foam spawn multiplier clamped low")

-- 7. StormFoamVfx constructor + setLookStyle integration ----------------------
attrs.StormWeatherStage = "Squall"
attrs.StormWindSpeed = 34
mockWorkspace.GlobalWind = Vector3.new(22, 0, -10)
local foam = StormFoamVfx.new(nil, { mobile = false, windDirection = Vector3.new(0, 0, 1) })
check(foam.MaxPatches == 16, "desktop pool cap preserved at 16")
check(foam.WeatherStage == "Squall", "constructor reads StormWeatherStage")
check(near(foam.WindSpeed, 34), "constructor reads StormWindSpeed")
check(near(foam.WindrowChance, StormFoamVfx.getWindrowProfile("Squall").WindrowChance),
	"constructor applies Squall windrow chance")
check(foam:setLookStyle("WindCombedSteel") == true, "setLookStyle accepts look id")
check(near(foam.LookOpacityMultiplier, 1.12) and near(foam.BaseSpawnRate * 1.18, foam.SpawnRate),
	"Steel look scales opacity + token-bucket spawn rate")
local baseRate = foam.BaseSpawnRate
check(foam:setLookStyle(0.5, 0.5) == true, "setLookStyle accepts numeric multipliers")
check(near(foam.LookOpacityMultiplier, 0.5) and near(foam.SpawnRate, baseRate * 0.5),
	"numeric look multipliers applied")
check(foam:setLookStyle("AbyssalGlass") == true, "Abyssal look applied")
check(near(foam.LookOpacityMultiplier, 0.78) and near(foam.SpawnRate, baseRate * 0.72),
	"Abyssal look scales opacity + spawn rate")
check(foam:setLookStyle("NorthAtlanticV6") == true and near(foam.SpawnRate, baseRate)
	and near(foam.LookOpacityMultiplier, 1.0), "V6 look restores identity")
local foamStats = foam:getStats()
check(foamStats.WeatherStage == "Squall" and foamStats.LookId == "NorthAtlanticV6",
	"stats expose weather stage + look id")
check(foam:setWeatherStage("EyeRelief") == true and foam.WeatherStage == "EyeRelief", "setWeatherStage EyeRelief")
local eyeChance = foam.WindrowChance
check(foam:setWeatherStage("FullStorm") == true and foam.WindrowChance > eyeChance,
	"setWeatherStage FullStorm raises windrow chance")
check(foam:setWeatherStage(nil) == true and foam.WeatherStage == "Squall",
	"setWeatherStage(nil) re-reads Workspace attr")
attrs.StormWeatherStage = "Lull"
attrs.StormWindSpeed = 12
foam:_refreshEnvironment()
check(foam.WeatherStage == "Lull" and near(foam.WindSpeed, 12), "refresh reads updated attributes")
attrs.StormWeatherStage = "Squall"
attrs.StormWindSpeed = 34
foam:_refreshEnvironment()
-- Mobile pool cap preserved too.
local mobileFoam = StormFoamVfx.new(nil, { mobile = true })
check(mobileFoam.MaxPatches == 10, "mobile pool cap preserved at 10")
check(near(mobileFoam.BaseSpawnRate, 1.7), "mobile base spawn rate unchanged")

-- 8. ShipWakeController pure look styles -------------------------------------
local wakeV6 = ShipWakeController.resolveLookStyle("NorthAtlanticV6")
check(sameColor(wakeV6.Tint, Color3.fromRGB(205, 216, 221)), "V6 wake tint unchanged")
check(wakeV6.OpacityMultiplier == 1 and wakeV6.WidthScale == 1 and wakeV6.LengthScale == 1
	and wakeV6.Fragment == 1 and wakeV6.LifeScale == 1 and wakeV6.SpawnIntervalScale == 1,
	"V6 wake style exact identity")
local wakeGlass = ShipWakeController.resolveLookStyle("AbyssalGlass")
check(wakeGlass.OpacityMultiplier < wakeV6.OpacityMultiplier, "Abyssal wake dimmer")
check(wakeGlass.WidthScale < wakeV6.WidthScale, "Abyssal wake narrower")
check(luminance(wakeGlass.Tint) < luminance(wakeV6.Tint), "Abyssal wake tint softer/darker")
local wakeSteel = ShipWakeController.resolveLookStyle("WindCombedSteel")
check(wakeSteel.OpacityMultiplier > wakeV6.OpacityMultiplier, "Steel wake brighter")
check(wakeSteel.Fragment > wakeV6.Fragment, "Steel wake more fragmented")
check(luminance(wakeSteel.Tint) > luminance(wakeV6.Tint), "Steel wake tint brighter")
check(wakeSteel.LifeScale < wakeV6.LifeScale, "Steel wake pieces shorter-lived")
check(sameColor(ShipWakeController.resolveLookStyle("Nope").Tint, wakeV6.Tint), "unknown look -> V6 wake")
check(ShipWakeController.resolveLookStyle(nil).LookId == "NorthAtlanticV6", "nil look -> V6 wake")
check(ShipWakeController.resolveLookStyle("Abyssal Glass").LookId == "AbyssalGlass", "display name alias resolves")
-- Durable palette FoamBody adaptation.
local body = Color3.fromRGB(164, 178, 184)
local wakeGlassBody = ShipWakeController.resolveLookStyle("AbyssalGlass", body)
local wakeSteelBody = ShipWakeController.resolveLookStyle("WindCombedSteel", body)
check(luminance(wakeGlassBody.Tint) < luminance(wakeGlass.Tint) + 0.05, "Abyssal palette tint stays soft")
check(luminance(wakeSteelBody.Tint) > luminance(wakeGlassBody.Tint), "Steel palette tint brighter than Abyssal")
check(not sameColor(wakeSteelBody.Tint, wakeSteel.Tint), "palette FoamBody influences Steel tint")
local wakeProfile = ShipWakeController.resolveLookStyle({
	Id = "WindCombedSteel",
	Palette = { FoamBody = body },
})
check(wakeProfile.LookId == "WindCombedSteel" and wakeProfile.Fragment > 1, "profile table + Palette.FoamBody")
local wakeOverride = ShipWakeController.resolveLookStyle({
	LookId = "AbyssalGlass",
	Tint = Color3.fromRGB(180, 190, 200),
	OpacityMultiplier = 9,
	WidthScale = 0.01,
})
check(sameColor(wakeOverride.Tint, Color3.fromRGB(180, 190, 200)), "wake tint override honored")
check(wakeOverride.OpacityMultiplier == 2.0, "wake opacity override clamped high")
check(wakeOverride.WidthScale == 0.5, "wake width override clamped low")

-- 9. ShipWakeController constructor + setter integration ----------------------
local wake = ShipWakeController.new(nil, { config = {}, lookId = "AbyssalGlass" })
check(wake.lookId == "AbyssalGlass", "constructor accepts opts.lookId")
check(wake.wakeOpacityMultiplier < 1 and wake.wakeWidthScale < 1, "constructor applies Abyssal scales")
check(wake._lookPinned == true, "explicit constructor look is pinned")
local setSteel = wake:setLookStyle("WindCombedSteel")
check(setSteel ~= nil and setSteel.LookId == "WindCombedSteel", "setLookStyle returns resolved style")
local got = wake:getLookStyle()
check(got.LookId == "WindCombedSteel" and got.OpacityMultiplier > 1 and got.Fragment > 1,
	"getLookStyle reflects Steel look")
check(wake:setWakeTint(Color3.fromRGB(190, 200, 210), 0.9) == true, "setWakeTint accepted")
local tinted = wake:getLookStyle()
check(sameColor(tinted.Tint, Color3.fromRGB(190, 200, 210)) and near(tinted.OpacityMultiplier, 0.9),
	"setWakeTint updates tint + opacity")
check(wake:setWakeTint("bad") == false, "setWakeTint rejects non-Color3")
-- Explicit opts.wakeTint / wakeOpacityMultiplier.
local customWake = ShipWakeController.new(nil, {
	config = {},
	wakeTint = Color3.fromRGB(170, 180, 190),
	wakeOpacityMultiplier = 0.8,
})
local customStyle = customWake:getLookStyle()
check(sameColor(customStyle.Tint, Color3.fromRGB(170, 180, 190)) and near(customStyle.OpacityMultiplier, 0.8),
	"opts.wakeTint + wakeOpacityMultiplier applied")
-- Workspace.OceanLookActive auto-follow (unpinned default).
attrs.OceanLookActive = "AbyssalGlass"
attrs.OceanLookFoamBody = nil
local autoWake = ShipWakeController.new(nil, { config = {} })
check(autoWake._lookPinned == false, "default constructor leaves Workspace look polling enabled")
check(autoWake:getLookStyle().LookId == "NorthAtlanticV6", "default starts at V6 before poll")
autoWake:_refreshLookIfDue(0.6)
check(autoWake:getLookStyle().LookId == "AbyssalGlass", "auto poll follows OceanLookActive")
check(autoWake:getLookStyle().OpacityMultiplier < 1, "auto poll applies Abyssal opacity")
attrs.OceanLookActive = "WindCombedSteel"
autoWake:_refreshLookIfDue(0.6)
check(autoWake:getLookStyle().LookId == "WindCombedSteel", "auto poll switches to Steel")
-- refreshLookStyle reads FoamBody attribute too.
attrs.OceanLookFoamBody = Color3.fromRGB(164, 178, 184)
local refreshed = autoWake:refreshLookStyle()
check(refreshed.LookId == "WindCombedSteel" and refreshed.Tint ~= nil, "refreshLookStyle reads palette attr")
-- Default V6 constructor (no attrs at all) stays exact V6.
attrs.OceanLookActive = nil
attrs.OceanLookFoamBody = nil
local v6Wake = ShipWakeController.new(nil, { config = {}, followWorkspaceLook = false })
local v6Style = v6Wake:getLookStyle()
check(v6Style.LookId == "NorthAtlanticV6" and sameColor(v6Style.Tint, Color3.fromRGB(205, 216, 221))
	and v6Style.OpacityMultiplier == 1 and v6Style.WidthScale == 1, "default V6 behavior preserved")

-- 10. Spawn-level windrow gating + look alpha (mocked pool, no Instances) -----
local function makeFakeFoam(stage)
	local obj = setmetatable({
		Slots = {},
		_rngState = 12345,
		WindX = 0,
		WindZ = 1,
		WindDir = Vector3.new(0, 0, 1),
		WindSpeed = 24,
		LookId = "NorthAtlanticV6",
		LookOpacityMultiplier = 1.0,
		LookSpawnMultiplier = 1.0,
		BaseSpawnRate = 3.0,
		SpawnRate = 3.0,
		Spawned = 0,
		SpawnBudget = 3.0,
		MinLife = 1.0,
		MaxLife = 4.0,
	}, StormFoamVfx)
	for i = 1, 6 do
		obj.Slots[i] = {
			part = {},
			gui = {},
			img = {},
			active = false,
			age = 0,
			life = 2,
			pos = Vector3.zero,
			vel = Vector3.zero,
			normal = Vector3.new(0, 1, 0),
			length = 10,
			width = 3,
			opacity = 0.8,
			seed = i * 1.37,
			kind = "crest",
			hold = true,
			windrow = (i % 3 == 0),
			isWindrow = false,
		}
	end
	obj:setWeatherStage(stage)
	return obj
end

local function spawnFresh(obj)
	for _, s in ipairs(obj.Slots) do
		s.active = false
	end
	obj.SpawnBudget = 3.0
	obj:_spawn(0, 0, 0, Vector3.new(0, 1, 0), Vector3.new(0.5, 0, 0), 12, 3, 2, 0.8, 0.8, "crest")
	for _, s in ipairs(obj.Slots) do
		if s.active then
			return s
		end
	end
	return nil
end

local squallFoam = makeFakeFoam("Squall")
local eyeFoam = makeFakeFoam("EyeRelief")
local squallWindrows, eyeWindrows = 0, 0
local windrowSlot = nil
for _ = 1, 60 do
	local s1 = spawnFresh(squallFoam)
	if s1 ~= nil and s1.isWindrow then
		squallWindrows += 1
		windrowSlot = s1
	end
	local s2 = spawnFresh(eyeFoam)
	if s2 ~= nil and s2.isWindrow then
		eyeWindrows += 1
	end
end
check(squallWindrows > eyeWindrows * 2, "Squall spawns far more windrows than EyeRelief")
check(squallWindrows >= 40, "Squall windrow gating near its high chance")
check(eyeWindrows <= 15, "EyeRelief windrow gating near its low chance")
check(windrowSlot ~= nil, "observed a windrow slot spawn")
if windrowSlot ~= nil then
	check(windrowSlot.length <= 20 and windrowSlot.width <= 3.2, "spawned windrow size restrained")
	check(near(windrowSlot.opacity, 0.8 * 0.80), "spawned windrow opacity scaled below crest")
	-- Look opacity multiplier applies to pooled alpha; windrow stays capped.
	squallFoam:setLookStyle(1.0, 1.0)
	windrowSlot.age = 0.5
	squallFoam:_applyTransform(windrowSlot)
	local v6Alpha = 1 - windrowSlot.img.ImageTransparency
	check(v6Alpha > 0 and v6Alpha <= 0.78 + 1e-9, "windrow alpha capped in transform")
	squallFoam:setLookStyle("AbyssalGlass")
	windrowSlot.age = 0.5
	squallFoam:_applyTransform(windrowSlot)
	local glassAlpha = 1 - windrowSlot.img.ImageTransparency
	check(glassAlpha < v6Alpha, "Abyssal look dims pooled windrow alpha")
	squallFoam:setLookStyle("WindCombedSteel")
	windrowSlot.age = 0.5
	squallFoam:_applyTransform(windrowSlot)
	local steelAlpha = 1 - windrowSlot.img.ImageTransparency
	check(steelAlpha <= 0.78 + 1e-9, "Steel look still respects windrow alpha cap")
	check(steelAlpha >= glassAlpha, "Steel look brightens vs Abyssal")
end
local crestSlot = nil
eyeFoam:setLookStyle("AbyssalGlass")
for _ = 1, 60 do
	for _, s in ipairs(eyeFoam.Slots) do
		s.active = false
	end
	eyeFoam.SpawnBudget = 3.0
	eyeFoam:_spawn(0, 0, 0, Vector3.new(0, 1, 0), Vector3.zero, 12, 3, 2, 0.8, 0.8, "crest")
	for _, s in ipairs(eyeFoam.Slots) do
		if s.active and not s.isWindrow then
			crestSlot = s
		end
	end
	if crestSlot ~= nil then
		break
	end
end
check(crestSlot ~= nil, "observed a crest (non-windrow) slot spawn")
if crestSlot ~= nil then
	eyeFoam:setLookStyle(1.0, 1.0)
	crestSlot.age = 0.5
	eyeFoam:_applyTransform(crestSlot)
	local crestV6 = 1 - crestSlot.img.ImageTransparency
	eyeFoam:setLookStyle(0.78, 0.72)
	crestSlot.age = 0.5
	eyeFoam:_applyTransform(crestSlot)
	local crestGlass = 1 - crestSlot.img.ImageTransparency
	check(crestGlass < crestV6, "Abyssal look dims crest patch alpha")
	check(crestGlass <= 0.78, "Abyssal crest alpha stays restrained")
end
-- Rock patches never use windrow shape/gating.
local rockObj = makeFakeFoam("Squall")
for _, s in ipairs(rockObj.Slots) do
	s.active = false
end
rockObj.SpawnBudget = 3.0
rockObj:_spawn(0, 0, 0, Vector3.new(0, 1, 0), Vector3.zero, 12, 3, 2, 0.8, 0.8, "rock")
local rockActive = nil
for _, s in ipairs(rockObj.Slots) do
	if s.active then
		rockActive = s
	end
end
check(rockActive ~= nil and rockActive.isWindrow == false and rockActive.kind == "rock",
	"rock patches stay non-windrow")

print(string.format("test_foam_look: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d foam/wake look assertions failed", failed))
end
