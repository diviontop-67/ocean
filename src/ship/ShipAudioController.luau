--!nonstrict
--[[
ShipAudioController - intro / sailing audio beds and one-shots.

Every Sound is positional and parented to a named Attachment on the ship
(never SoundService). Required attachments (fallback-created on ShipRoot when
missing):
  BowVfxAttachment, SternVfxAttachment, PortWaterlineAttachment,
  StarboardWaterlineAttachment, MastRiggingAttachment, EngineAudioAttachment
Legacy Sound rolloff: InverseTapered, min 12, max 220, EmitterSize 8.

Semantic sound map (see SOUND_DEFS / ShipAudioController.SemanticSoundMap):
  engineMovementAssist  EngineAssist loop (hull wash pitched low, throttle/speed reactive)
  sailRigging           Rigging / Rigging2 one-shots on MastRiggingAttachment
  hullCreak             Creak1 / Creak2 one-shots on EngineAudioAttachment,
                        triggered physically by deep heel tilt, roll/pitch rate
                        and bow/hull slam events (no random creak timer)
  bowWater              BowSplash / BowWake1 / BowWake2 on BowVfxAttachment
  sideWater             PortWake / StarboardWake on port/starboard waterlines
  sternWater            HullWash / SternWake on SternVfxAttachment
  waveImpacts           WaveImpact1..3 on bow/port/starboard attachments
  caveWaterfall         CaveAmbience loop, WaterfallRoar loop, Crossing one-shot

Semantic gameplay events (EVENT_MAP, all resolved to the bounded one-shots
above — no new asset IDs): BowImpact, SideSlap, GreenWater, DeckRunoff,
AnchorChain, Cooker, Repair (plus dotted "Ship.*", "Cooker.*", "Repair.*",
"Monster.*", "Fishing.*", "Cooking.*", "POI.*", "Voyage.*" aliases).

Asset IDs come only from _asset_ids_ship_audio.json:
  CaveAmbience   129482638543834  loop
  WaterfallRoar  73608289157591   loop, volume 0.05..0.85 by gate distance
  Crossing       119248403062472  one-shot
  BowSplash      89525993224886   one-shot
  HullWash       135132849309799  one-shot (+ EngineAssist loop)
  Creak1/2       92978440202351 / 132568377484653
  Rigging1/2     105123656207763 / 74108230777455
  WaveImpact1/2/3 106679641127094 / 125013212639986 / 85029127238101
  WakeSlosh1/2   124550191786316 / 132237471875621

Inside cave: cave ambience + waterfall roar.  Bow crossing plays bow splash +
crossing.  Stern clear fades cave ambience / waterfall over 1.5 s and plays
hull wash.  No storm wind/ocean beds are created here (StormAudio owns them).
While active, Workspace attribute ShipAudioActive lets StormFoley suppress
its own ship-local creak/rigging/wake and player-position wave triggers (no
duplicate events). StormFoley keeps deck rain (the only deck_rain_1/2 owner)
and environmental rock/shore impacts.

API: new(opts) / start() / stop() / destroy() / setIntroState(state) /
     setGateDistance(d) / playEvent(name) / playOneShot(soundName, volume?) /
     setMotion({throttle, speed}) / getDebugState()
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ShipAudioController = {}
ShipAudioController.__index = ShipAudioController

local ASSET_IDS = {
	CaveAmbience = "rbxassetid://129482638543834",
	WaterfallRoar = "rbxassetid://73608289157591",
	Crossing = "rbxassetid://119248403062472",
	BowSplash = "rbxassetid://89525993224886",
	HullWash = "rbxassetid://135132849309799",
	Creak1 = "rbxassetid://92978440202351",
	Creak2 = "rbxassetid://132568377484653",
	Rigging = "rbxassetid://105123656207763",
	Rigging1 = "rbxassetid://105123656207763",
	Rigging2 = "rbxassetid://74108230777455",
	WaveImpact1 = "rbxassetid://106679641127094",
	WaveImpact2 = "rbxassetid://125013212639986",
	WaveImpact3 = "rbxassetid://85029127238101",
	WakeSlosh1 = "rbxassetid://124550191786316",
	WakeSlosh2 = "rbxassetid://132237471875621",
}
ShipAudioController.AssetIds = ASSET_IDS

local ATTACHMENTS = {
	"BowVfxAttachment",
	"SternVfxAttachment",
	"PortWaterlineAttachment",
	"StarboardWaterlineAttachment",
	"MastRiggingAttachment",
	"EngineAudioAttachment",
}

local ROLL_OFF_MIN = 12
local ROLL_OFF_MAX = 220
local EMITTER_SIZE = 8

local CAVE_VOLUME = 0.55
local WATERFALL_MIN = 0.05
local WATERFALL_MAX = 0.85
local WATERFALL_NEAR = 20
local WATERFALL_FAR = 150
local STERN_FADE_DURATION = 1.5
local ENGINE_BASE_VOLUME = 0.10
local ENGINE_MAX_VOLUME = 0.42

-- Physical hull-creak tuning (radians / rad/s / normalized impact score).
local CREAK_HEEL_ENTER = 0.30
local CREAK_HEEL_RELEASE = 0.18
local CREAK_RATE_THRESHOLD = 0.55
local CREAK_IMPACT_THRESHOLD = 0.34
-- Impact scores synthesized from ship audio events. ShipClient routes server
-- bow/hull impacts through playEvent("BowImpact") / playEvent("WaveImpact").
local IMPACT_SCORES = {
	BowImpact = 0.75,
	["Ship.BowImpact"] = 0.75,
	GreenWater = 0.9,
	["Ship.GreenWater"] = 0.9,
	HullImpact = 0.6,
	["Ship.HullImpact"] = 0.6,
	WaveImpact = 0.55,
}

local SOUND_DEFS = {
	CaveAmbience = {
		asset = "CaveAmbience",
		attachment = "EngineAudioAttachment",
		looped = true,
		semantic = "caveAmbience",
	},
	WaterfallRoar = {
		asset = "WaterfallRoar",
		attachment = "SternVfxAttachment",
		looped = true,
		semantic = "waterfall",
	},
	EngineAssist = {
		asset = "HullWash",
		attachment = "EngineAudioAttachment",
		looped = true,
		semantic = "engineMovementAssist",
	},
	Crossing = {
		asset = "Crossing",
		attachment = "BowVfxAttachment",
		looped = false,
		semantic = "caveWaterfall",
	},
	BowSplash = {
		asset = "BowSplash",
		attachment = "BowVfxAttachment",
		looped = false,
		semantic = "bowWater",
	},
	HullWash = {
		asset = "HullWash",
		attachment = "SternVfxAttachment",
		looped = false,
		semantic = "sternWater",
	},
	Creak1 = {
		asset = "Creak1",
		attachment = "EngineAudioAttachment",
		looped = false,
		semantic = "hullCreak",
	},
	Creak2 = {
		asset = "Creak2",
		attachment = "EngineAudioAttachment",
		looped = false,
		semantic = "hullCreak",
	},
	Rigging = {
		asset = "Rigging1",
		attachment = "MastRiggingAttachment",
		looped = false,
		semantic = "sailRigging",
	},
	Rigging2 = {
		asset = "Rigging2",
		attachment = "MastRiggingAttachment",
		looped = false,
		semantic = "sailRigging",
	},
	WaveImpact1 = {
		asset = "WaveImpact1",
		attachment = "BowVfxAttachment",
		looped = false,
		semantic = "waveImpacts",
	},
	WaveImpact2 = {
		asset = "WaveImpact2",
		attachment = "PortWaterlineAttachment",
		looped = false,
		semantic = "waveImpacts",
	},
	WaveImpact3 = {
		asset = "WaveImpact3",
		attachment = "StarboardWaterlineAttachment",
		looped = false,
		semantic = "waveImpacts",
	},
	BowWake1 = {
		asset = "WakeSlosh1",
		attachment = "BowVfxAttachment",
		looped = false,
		semantic = "bowWater",
	},
	BowWake2 = {
		asset = "WakeSlosh2",
		attachment = "BowVfxAttachment",
		looped = false,
		semantic = "bowWater",
	},
	PortWake = {
		asset = "WakeSlosh1",
		attachment = "PortWaterlineAttachment",
		looped = false,
		semantic = "sideWater",
	},
	StarboardWake = {
		asset = "WakeSlosh2",
		attachment = "StarboardWaterlineAttachment",
		looped = false,
		semantic = "sideWater",
	},
	SternWake = {
		asset = "WakeSlosh1",
		attachment = "SternVfxAttachment",
		looped = false,
		semantic = "sternWater",
	},
}

local LOOP_NAMES = { "CaveAmbience", "WaterfallRoar", "EngineAssist" }

local SEMANTIC_SOUND_MAP = {}
for soundName, def in pairs(SOUND_DEFS) do
	local list = SEMANTIC_SOUND_MAP[def.semantic]
	if list == nil then
		list = {}
		SEMANTIC_SOUND_MAP[def.semantic] = list
	end
	table.insert(list, soundName)
end
ShipAudioController.SemanticSoundMap = SEMANTIC_SOUND_MAP
ShipAudioController.SoundDefs = SOUND_DEFS
ShipAudioController.AttachmentNames = ATTACHMENTS

local ONE_SHOT_NAMES = {
	"Crossing",
	"BowSplash",
	"HullWash",
	"Creak1",
	"Creak2",
	"Rigging",
	"Rigging2",
	"WaveImpact1",
	"WaveImpact2",
	"WaveImpact3",
	"BowWake1",
	"BowWake2",
	"PortWake",
	"StarboardWake",
	"SternWake",
}

local ONE_SHOT_SET = {}
for _, name in ipairs(ONE_SHOT_NAMES) do
	ONE_SHOT_SET[name] = true
end
ShipAudioController.OneShotNames = ONE_SHOT_NAMES

local EVENT_MAP = {
	Bow = { "BowSplash", "Crossing" },
	BowSplash = { "BowSplash" },
	BowImpact = { "WaveImpact", "BowSplash" },
	Crossing = { "Crossing" },
	Stern = { "HullWash", "Creak" },
	SternClear = { "HullWash", "Creak" },
	HullWash = { "HullWash" },
	WaveImpact = { "WaveImpact" },
	HullImpact = { "WaveImpact" },
	Creak = { "Creak" },
	Rigging = { "Rigging" },
	-- Extended semantic event names.
	BowWater = { "BowWake" },
	SideWater = { "SideWater" },
	SternWater = { "SternWake" },
	Sail = { "Rigging" },
	SailRigging = { "Rigging" },
	-- Storm/hull impact + deck-water + station events (existing one-shots only).
	SideSlap = { "SideWater", "WaveImpact" },
	GreenWater = { "BowSplash", "WaveImpact", "HullWash" },
	DeckRunoff = { "SternWake", "SideWater" },
	AnchorChain = { "Creak", "Rigging" },
	Cooker = { "Creak" },
	["Cooker.Start"] = { "Creak" },
	["Cooker.Complete"] = { "Rigging", "BowWake" },
	Repair = { "Creak" },
	["Repair.Complete"] = { "Rigging", "HullWash" },
	["Ship.BowImpact"] = { "WaveImpact", "BowSplash" },
	["Ship.SideSlap"] = { "SideWater", "WaveImpact" },
	["Ship.GreenWater"] = { "BowSplash", "WaveImpact", "HullWash" },
	["Ship.DeckRunoff"] = { "SternWake", "SideWater" },
	["Ship.AnchorChain"] = { "Creak", "Rigging" },
	["Ship.Cooker"] = { "Creak" },
	["Ship.Repair"] = { "Creak" },
	-- Semantic gameplay events routed to existing owned ship/water one-shots.
	["Monster.Clue"] = { "WaveImpact" },
	["Monster.Reveal"] = { "WaveImpact", "BowSplash" },
	["Monster.Attack"] = { "WaveImpact", "Creak" },
	["Monster.Retreat"] = { "HullWash" },
	["Ship.Anchor.Lower"] = { "Creak" },
	["Ship.Anchor.Raise"] = { "Creak", "Rigging" },
	["Ship.Sail.Trim"] = { "SailRigging" },
	["Ship.Repair"] = { "Creak" },
	["Ship.BilgePump"] = { "BowWake" },
	["Ship.Hull.Leak"] = { "Creak" },
	["Monster.Hull.Leak"] = { "Creak" },
	["Fishing.Bite"] = { "BowWake" },
	["Fishing.Catch"] = { "BowWake" },
	["Cooking.Start"] = { "Creak" },
	["Cooking.Complete"] = { "Rigging", "BowWake" },
	["POI.Discovery"] = { "HullWash", "Rigging" },
	["Voyage.DepartureCleared"] = { "Crossing", "Rigging" },
	kraken_clue = { "WaveImpact" },
	serpent_clue = { "WaveImpact" },
	kraken_reveal = { "WaveImpact", "BowSplash" },
	serpent_reveal = { "WaveImpact", "HullWash" },
	kraken_attack = { "WaveImpact", "Creak" },
	serpent_attack = { "BowWake", "WaveImpact" },
}
ShipAudioController.EventMap = EVENT_MAP

local NAME_COOLDOWNS = {
	Creak1 = 2.0,
	Creak2 = 2.0,
	Rigging = 1.5,
	Rigging2 = 1.5,
	Crossing = 0.6,
	HullWash = 0.5,
	BowSplash = 0.35,
	WaveImpact1 = 0.3,
	WaveImpact2 = 0.3,
	WaveImpact3 = 0.3,
	BowWake1 = 0.25,
	BowWake2 = 0.25,
	PortWake = 0.25,
	StarboardWake = 0.25,
	SternWake = 0.3,
}

-- Shared category cooldowns so alternating variants (Creak1/Creak2,
-- WaveImpact1..3, ...) cannot double-fire on the same event.
local NAME_GROUPS = {
	Creak1 = "Creak",
	Creak2 = "Creak",
	Rigging = "Rigging",
	Rigging2 = "Rigging",
	Crossing = "Crossing",
	HullWash = "HullWash",
	BowSplash = "BowSplash",
	WaveImpact1 = "WaveImpact",
	WaveImpact2 = "WaveImpact",
	WaveImpact3 = "WaveImpact",
	BowWake1 = "BowWake",
	BowWake2 = "BowWake",
	PortWake = "SideWake",
	StarboardWake = "SideWake",
	SternWake = "SternWake",
}

local GROUP_COOLDOWNS = {
	Creak = 2.0,
	Rigging = 1.5,
	Crossing = 0.6,
	HullWash = 0.5,
	BowSplash = 0.35,
	WaveImpact = 0.3,
	BowWake = 0.25,
	SideWake = 0.25,
	SternWake = 0.3,
}

local function normalizeAssetId(value)
	if type(value) == "number" and value == value and value > 0 and value ~= math.huge then
		return "rbxassetid://" .. tostring(math.floor(value))
	end
	if type(value) == "string" then
		local trimmed = value:match("^%s*(.-)%s*$") or ""
		if trimmed == "" then
			return nil
		end
		if trimmed:match("^rbxassetid://%d+") then
			return trimmed
		end
		if trimmed:match("^%d+$") then
			return "rbxassetid://" .. trimmed
		end
	end
	if type(value) == "table" then
		if value.assetId ~= nil then
			return normalizeAssetId(value.assetId)
		end
	end
	return nil
end

local function resolveConfig(opts)
	if opts and opts.config ~= nil then
		return opts.config
	end
	local ok, mod = pcall(function()
		return require(script.Parent:WaitForChild("ShipConfig", 5))
	end)
	if ok and type(mod) == "table" then
		return mod
	end
	return nil
end

local function resolveAssetIds(config)
	local ids = {}
	for key, id in pairs(ASSET_IDS) do
		ids[key] = id
	end
	local audio = if type(config) == "table" and type(config.Audio) == "table" then config.Audio else nil
	if audio == nil then
		return ids
	end
	local overrides = {
		CaveAmbience = audio.CaveAmbience,
		WaterfallRoar = audio.WaterfallRoar,
		Crossing = audio.Crossing,
		BowSplash = audio.BowSplash,
		HullWash = audio.HullWash or audio.SternClear,
		Creak1 = audio.HullCreak1,
		Creak2 = audio.HullCreak2,
		Rigging1 = audio.Rigging1,
		Rigging2 = audio.Rigging2,
		Rigging = audio.Rigging1,
		WaveImpact1 = audio.WaveImpact1,
		WaveImpact2 = audio.WaveImpact2,
		WaveImpact3 = audio.WaveImpact3,
		WakeSlosh1 = audio.WakeSlosh1,
		WakeSlosh2 = audio.WakeSlosh2,
	}
	for key, value in pairs(overrides) do
		local id = normalizeAssetId(value)
		if id ~= nil then
			ids[key] = id
		end
	end
	return ids
end

local function finiteNumber(value, fallback)
	local n = tonumber(value)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return fallback
	end
	return n
end

-- Pure physical hull-creak trigger: deep heel rising edge, large roll/pitch
-- rate, or a slam impact. Returns shouldCreak, heeled, intensity (0..1).
function ShipAudioController.evaluateCreak(state, tuning)
	state = if type(state) == "table" then state else {}
	tuning = if type(tuning) == "table" then tuning else {}
	local tilt = math.clamp(finiteNumber(state.tilt, 0), 0, math.pi)
	local rate = math.max(0, finiteNumber(state.rollPitchRate, 0))
	local impact = math.clamp(finiteNumber(state.impact, 0), 0, 1)
	local heelEnter = math.max(finiteNumber(tuning.heelEnter, CREAK_HEEL_ENTER), 0.01)
	local heelRelease = math.clamp(finiteNumber(tuning.heelRelease, CREAK_HEEL_RELEASE), 0, heelEnter)
	local rateThreshold = math.max(finiteNumber(tuning.rateThreshold, CREAK_RATE_THRESHOLD), 0.01)
	local impactThreshold = math.clamp(finiteNumber(tuning.impactThreshold, CREAK_IMPACT_THRESHOLD), 0, 1)

	local heeled = state.heeled == true or state.prevHeeled == true
	local heelEdge = false
	if tilt >= heelEnter then
		if not heeled then
			heelEdge = true
		end
		heeled = true
	elseif tilt <= heelRelease then
		heeled = false
	end
	local rateHit = rate >= rateThreshold
	local impactHit = impact >= impactThreshold
	local shouldCreak = heelEdge or rateHit or impactHit
	local intensity = 0
	if impactHit then
		intensity = impact
	elseif rateHit then
		intensity = math.clamp(rate / (rateThreshold * 2), 0.25, 1)
	elseif heelEdge then
		intensity = math.clamp((tilt - heelRelease) / heelEnter, 0.2, 0.8) * 0.75
	end
	return shouldCreak, heeled, intensity
end

-- Restrained turn / rudder-load feedback tuning. Uses only existing one-shots
-- (PortWake / StarboardWake wake slosh) plus a small gain on the existing hull
-- wash loop; never creates sounds or touches the creak path.
local RUDDER_FEEDBACK_SPEED_MIN = 3.0
local RUDDER_FEEDBACK_SPEED_MAX = 22.0
local RUDDER_FEEDBACK_DEADZONE = 0.12
local RUDDER_FEEDBACK_YAW_REF = 0.12
local RUDDER_TURN_WASH_ENTER = 0.42
local RUDDER_TURN_WASH_COOLDOWN = 2.8

-- Pure rudder-load evaluation. Returns smoothed load (0..1), loaded side
-- (-1 port / +1 starboard / 0), a cooldown/load-gated wash trigger, gentle
-- one-shot volume/pitch, loop gain and Creak = false. Rudder/yaw alone never
-- produces a hull creak; creaks stay tied to evaluateCreak's physical inputs.
function ShipAudioController.evaluateRudderFeedback(state, tuning)
	state = if type(state) == "table" then state else {}
	tuning = if type(tuning) == "table" then tuning else {}
	local rudder = math.clamp(finiteNumber(state.rudder, 0), -1, 1)
	local yawRate = finiteNumber(state.yawRate, 0)
	local speed = math.max(0, finiteNumber(state.speed, 0))
	local dt = math.clamp(finiteNumber(state.dt, 0), 0, 0.25)
	local prevLoad = math.clamp(finiteNumber(state.load, 0), 0, 1)
	local cooldown = finiteNumber(state.cooldown, 0)
	local deadzone = math.clamp(finiteNumber(tuning.deadzone, RUDDER_FEEDBACK_DEADZONE), 0, 0.8)
	local speedMin = math.max(0, finiteNumber(tuning.speedMin, RUDDER_FEEDBACK_SPEED_MIN))
	local speedMax = math.max(speedMin + 0.01, finiteNumber(tuning.speedMax, RUDDER_FEEDBACK_SPEED_MAX))
	local yawRef = math.max(0.01, finiteNumber(tuning.yawRef, RUDDER_FEEDBACK_YAW_REF))
	local rudderMag = math.max(0, math.abs(rudder) - deadzone) / math.max(1.0e-6, 1 - deadzone)
	local speedT = math.clamp((speed - speedMin) / (speedMax - speedMin), 0, 1)
	local yawMag = math.clamp(math.abs(yawRate) / yawRef, 0, 1)
	local rawLoad = math.clamp(0.55 * rudderMag + 0.25 * yawMag + 0.20 * rudderMag * yawMag, 0, 1) * speedT
	local alpha = 1 - math.exp(-dt * 4.0)
	local load = math.clamp(prevLoad + (rawLoad - prevLoad) * alpha, 0, 1)
	-- Positive rudder steers to starboard (D / right), positive yaw rate turns
	-- the bow to port, so the loaded wash side is the opposite of bow yaw.
	local side = 0
	if math.abs(rudder) > deadzone then
		side = if rudder > 0 then 1 else -1
	elseif math.abs(yawRate) > 0.005 then
		side = if yawRate > 0 then -1 else 1
	end
	local enter = math.clamp(finiteNumber(tuning.washEnter, RUDDER_TURN_WASH_ENTER), 0.05, 1)
	return {
		Load = load,
		RawLoad = rawLoad,
		Side = side,
		SpeedFactor = speedT,
		LoopBoost = math.clamp(load * speedT, 0, 1),
		ShouldWash = load >= enter and cooldown <= 0 and side ~= 0,
		WashVolume = math.clamp(0.14 + 0.24 * load, 0.12, 0.40),
		WashPitch = 0.84 + 0.10 * speedT,
		Creak = false,
	}
end

function ShipAudioController.new(opts)
	opts = opts or {}
	local config = resolveConfig(opts)
	local self = setmetatable({}, ShipAudioController)
	self.config = config
	self.player = opts.player or Players.LocalPlayer
	self.started = false
	self.state = "CaveIdle"
	self.gateDistance = 130
	self.sfxVolume = 1
	self.assetIds = resolveAssetIds(config)
	self.sounds = {}
	self.soundAttachments = {}
	self.cooldowns = {}
	self.groupCooldowns = {}
	self.conn = nil
	self.fade = nil
	self.fadedOut = false
	self.ambientTimer = 4.0
	self.engineVolume = 0
	self.volumeCheckAt = 0
	self.throttle = 0
	self.speed = 0
	self.rudder = 0
	self.yawRate = 0
	self.sideslipDeg = 0
	self.rudderLoad = 0
	self.turnWashCooldown = 0
	self.creakHeeled = false
	self.pendingImpact = 0
	self.model = nil
	self.root = nil
	self.attachments = {}
	self._fallbackMount = nil

	local ship = opts.ship
	if typeof(ship) == "Instance" then
		self.model = ship
	elseif type(ship) == "table" then
		self.model = ship.model or ship.root and ship.root.Parent
		self.root = ship.root
	end
	if self.model == nil then
		self.model = opts.model or opts.shipModel
	end
	if self.model == nil then
		self.model = Workspace:FindFirstChild("ExistingShip")
	end
	return self
end

function ShipAudioController:_resolveRoot()
	local model = self.model
	if model ~= nil and model.Parent ~= nil then
		if self.root ~= nil and self.root:IsA("BasePart") and self.root.Parent ~= nil then
			return self.root
		end
		local primary = model.PrimaryPart
		if primary ~= nil and primary:IsA("BasePart") then
			self.root = primary
			return primary
		end
		local root = model:FindFirstChild("ShipRoot", true)
		if root ~= nil and root:IsA("BasePart") then
			self.root = root
			return root
		end
		for _, descendant in ipairs(model:GetDescendants()) do
			if descendant:IsA("BasePart") then
				self.root = descendant
				return descendant
			end
		end
	end
	return nil
end

function ShipAudioController:_attachmentOffsets()
	local shipCfg = if type(self.config) == "table" and type(self.config.Ship) == "table" then self.config.Ship else {}
	local length = tonumber(shipCfg.Length) or 56
	local beam = tonumber(shipCfg.Beam) or 18
	local height = tonumber(shipCfg.Height) or 40
	local waterY = tonumber(shipCfg.WaterlineLocalY) or -1.75
	return {
		-- Ship local space: forward = -Z, starboard = +X, up = +Y.
		BowVfxAttachment = CFrame.new(0, waterY + 0.6, -length * 0.5 + 2),
		SternVfxAttachment = CFrame.new(0, waterY + 0.6, length * 0.5 - 2),
		PortWaterlineAttachment = CFrame.new(-(beam * 0.5 - 1), waterY + 0.2, 0),
		StarboardWaterlineAttachment = CFrame.new(beam * 0.5 - 1, waterY + 0.2, 0),
		MastRiggingAttachment = CFrame.new(0, height * 0.35, -length * 0.06),
		EngineAudioAttachment = CFrame.new(0, -0.8, length * 0.18),
	}
end

function ShipAudioController:_ensureAttachments()
	local attachments = {}
	local model = self.model
	local root = self:_resolveRoot()
	local offsets = self:_attachmentOffsets()

	if model == nil or root == nil then
		-- No ship in Workspace (headless/tests): use an invisible anchored mount
		-- instead of SoundService so sounds stay spatial.
		if self._fallbackMount == nil or self._fallbackMount.Parent == nil then
			local mount = Instance.new("Part")
			mount.Name = "ShipAudioMount"
			mount.Anchored = true
			mount.CanCollide = false
			mount.CanQuery = false
			mount.CanTouch = false
			mount.CastShadow = false
			mount.Transparency = 1
			mount.Size = Vector3.new(1, 1, 1)
			mount.CFrame = CFrame.new(0, 0, 0)
			mount.Parent = Workspace
			self._fallbackMount = mount
		end
		root = self._fallbackMount
	end

	for _, name in ipairs(ATTACHMENTS) do
		local found = nil
		if model ~= nil and model.Parent ~= nil then
			found = model:FindFirstChild(name, true)
		end
		if found ~= nil and found:IsA("Attachment") then
			attachments[name] = found
		else
			if found ~= nil and found:IsA("BasePart") and found.Parent ~= nil then
				-- Some builders expose a marker part with the desired name;
				-- attach to it at its origin.
				local att = Instance.new("Attachment")
				att.Name = name
				att.Parent = found
				attachments[name] = att
			else
				local att = Instance.new("Attachment")
				att.Name = name
				att.CFrame = offsets[name] or CFrame.new()
				att.Parent = root
				attachments[name] = att
			end
		end
	end
	self.attachments = attachments
	return attachments
end

function ShipAudioController:_makeSound(name, def)
	local attachment = self.attachments[def.attachment]
	if attachment == nil then
		return nil
	end
	local assetKey = def.asset
	local assetId = self.assetIds[assetKey] or ASSET_IDS[assetKey]
	if assetId == nil or assetId == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = "ShipAudio_" .. name
	sound.SoundId = assetId
	sound.Looped = def.looped == true
	sound.Volume = 0
	sound.PlaybackSpeed = 1
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = ROLL_OFF_MIN
	sound.RollOffMaxDistance = ROLL_OFF_MAX
	sound.EmitterSize = EMITTER_SIZE
	sound.Parent = attachment
	self.sounds[name] = sound
	self.soundAttachments[name] = attachment
	return sound
end

function ShipAudioController:_readMasterVolume()
	local player = self.player
	if player == nil then
		return 1
	end
	local ok, value = pcall(function()
		local v = player:GetAttribute("TT_SfxVolume")
		if type(v) ~= "number" then
			v = player:GetAttribute("TT_MasterVolume")
		end
		if type(v) ~= "number" then
			v = player:GetAttribute("TT_AudioMasterVolume")
		end
		return v
	end)
	if ok and type(value) == "number" and value == value then
		return math.clamp(value, 0, 2)
	end
	return 1
end

function ShipAudioController:_waterfallTargetVolume()
	local d = self.gateDistance or 130
	if d <= WATERFALL_NEAR then
		return WATERFALL_MAX
	end
	if d >= WATERFALL_FAR then
		return WATERFALL_MIN
	end
	local t = (d - WATERFALL_NEAR) / (WATERFALL_FAR - WATERFALL_NEAR)
	return WATERFALL_MAX + (WATERFALL_MIN - WATERFALL_MAX) * t
end

function ShipAudioController:_readPoolDebugAttrs()
	local throttle = self.throttle or 0
	local speed = self.speed or 0
	local rudder = self.rudder or 0
	local yawRate = self.yawRate or 0
	local sideslipDeg = self.sideslipDeg or 0
	local poolDebug = Workspace:FindFirstChild("PoolDebug")
	if poolDebug ~= nil then
		local aThrottle = poolDebug:GetAttribute("ShipThrottle")
		if type(aThrottle) == "number" and aThrottle == aThrottle then
			throttle = aThrottle
		end
		local aSpeed = poolDebug:GetAttribute("ShipSpeedThroughWater")
		if type(aSpeed) ~= "number" or aSpeed ~= aSpeed then
			aSpeed = poolDebug:GetAttribute("ShipSpeed")
		end
		if type(aSpeed) == "number" and aSpeed == aSpeed then
			speed = aSpeed
		end
		local aRudder = poolDebug:GetAttribute("ShipRudderInput")
		if type(aRudder) ~= "number" or aRudder ~= aRudder then
			aRudder = poolDebug:GetAttribute("ShipRudder")
		end
		if type(aRudder) == "number" and aRudder == aRudder then
			rudder = math.clamp(aRudder, -1, 1)
		end
		local aYaw = poolDebug:GetAttribute("ShipYawRateRad")
		if type(aYaw) == "number" and aYaw == aYaw then
			yawRate = aYaw
		end
		local aSlip = poolDebug:GetAttribute("ShipSideslipDeg")
		if type(aSlip) == "number" and aSlip == aSlip then
			sideslipDeg = aSlip
		end
	end
	return throttle, speed, rudder, yawRate, sideslipDeg
end

function ShipAudioController:_playResolved(name, volume, pitch)
	if not self.started then
		return false
	end
	local sound = self.sounds[name]
	if sound == nil then
		return false
	end
	local now = os.clock()
	local cooldown = NAME_COOLDOWNS[name] or 0.18
	local last = self.cooldowns[name]
	if last ~= nil and now - last < cooldown then
		return false
	end
	local group = NAME_GROUPS[name]
	if group ~= nil then
		local groupCooldown = GROUP_COOLDOWNS[group] or 0.2
		local lastGroup = self.groupCooldowns[group]
		if lastGroup ~= nil and now - lastGroup < groupCooldown then
			return false
		end
		self.groupCooldowns[group] = now
	end
	self.cooldowns[name] = now
	local speed = math.clamp(finiteNumber(pitch, 1), 0.5, 2)
	pcall(function()
		sound:Stop()
		sound.TimePosition = 0
		sound.Volume = math.clamp((volume or 0.8) * self.sfxVolume, 0, 3)
		sound.PlaybackSpeed = speed
		sound:Play()
	end)
	return true
end

function ShipAudioController:_playCreak(volume, pitch)
	local name = self:_randomOf({ "Creak1", "Creak2" })
	return self:_playResolved(name, volume or 0.55, pitch or 1)
end

-- Physical hull creak: deep heel / roll-pitch rate / slam impact.
function ShipAudioController:_updateHullCreak()
	local root = self:_resolveRoot()
	if root == nil then
		return
	end
	local okCF, cf = pcall(function()
		return root.CFrame
	end)
	if not okCF or cf == nil then
		return
	end
	local tilt = math.acos(math.clamp(finiteNumber(cf.UpVector.Y, 1), -1, 1))
	local rate = 0
	local okAng, ang = pcall(function()
		return root.AssemblyAngularVelocity
	end)
	if okAng and typeof(ang) == "Vector3" then
		local okLocal, localAng = pcall(function()
			return cf:VectorToObjectSpace(ang)
		end)
		if okLocal and typeof(localAng) == "Vector3" then
			-- Ship local X = pitch axis, Z = roll axis; yaw (Y) excluded.
			rate = math.sqrt(localAng.X * localAng.X + localAng.Z * localAng.Z)
		end
	end
	local impact = self.pendingImpact or 0
	self.pendingImpact = 0
	local shouldCreak, heeled, intensity = ShipAudioController.evaluateCreak({
		tilt = tilt,
		heeled = self.creakHeeled,
		rollPitchRate = rate,
		impact = impact,
	})
	self.creakHeeled = heeled
	if shouldCreak then
		local volume = math.clamp(0.38 + 0.42 * intensity, 0.34, 0.82)
		local pitch = 1 - 0.1 * math.clamp(intensity, 0, 1)
		self:_playCreak(volume, pitch)
	end
end

function ShipAudioController:_randomOf(names)
	return names[math.random(1, #names)]
end

function ShipAudioController:_beginFadeOut(duration)
	if self.fadedOut then
		return
	end
	self.fade = {
		start = os.clock(),
		duration = duration or STERN_FADE_DURATION,
	}
end

function ShipAudioController:_publishDebug()
	pcall(function()
		Workspace:SetAttribute("ShipAudioState", self.state)
		local poolDebug = Workspace:FindFirstChild("PoolDebug")
		if poolDebug ~= nil then
			poolDebug:SetAttribute("ShipAudioActive", self.started)
			poolDebug:SetAttribute("ShipAudioState", self.state)
			poolDebug:SetAttribute("ShipAudioGateDistance", self.gateDistance)
			poolDebug:SetAttribute("ShipAudioSounds", #ONE_SHOT_NAMES + #LOOP_NAMES)
			local cave = self.sounds.CaveAmbience
			local fall = self.sounds.WaterfallRoar
			poolDebug:SetAttribute("ShipAudioCaveVolume", if cave ~= nil then cave.Volume else 0)
			poolDebug:SetAttribute("ShipAudioWaterfallVolume", if fall ~= nil then fall.Volume else 0)
			local attached = 0
			for _, sound in pairs(self.sounds) do
				if sound.Parent ~= nil and sound.Parent:IsA("Attachment") then
					attached += 1
				end
			end
			poolDebug:SetAttribute("ShipAudioPositionalSounds", attached)
		end
	end)
end

function ShipAudioController:start()
	if self.started then
		return
	end
	self.started = true
	self.sfxVolume = self:_readMasterVolume()

	self:_ensureAttachments()
	for name, def in pairs(SOUND_DEFS) do
		if self.sounds[name] == nil then
			self:_makeSound(name, def)
		end
	end

	local cave = self.sounds.CaveAmbience
	local fall = self.sounds.WaterfallRoar
	local engine = self.sounds.EngineAssist
	if cave ~= nil then
		cave.Volume = CAVE_VOLUME * self.sfxVolume
		pcall(function()
			cave:Play()
		end)
	end
	if fall ~= nil then
		fall.Volume = self:_waterfallTargetVolume() * self.sfxVolume
		pcall(function()
			fall:Play()
		end)
	end
	if engine ~= nil then
		engine.Volume = 0
		pcall(function()
			engine:Play()
		end)
	end
	self.fadedOut = false
	self.fade = nil
	self.ambientTimer = 4.0
	self.engineVolume = 0
	self.creakHeeled = false
	self.pendingImpact = 0
	self.rudderLoad = 0
	self.turnWashCooldown = 0
	self.cooldowns = {}
	self.groupCooldowns = {}

	pcall(function()
		Workspace:SetAttribute("ShipAudioActive", true)
		Workspace:SetAttribute("ShipAudioState", self.state)
	end)
	self:_publishDebug()

	if self.conn ~= nil then
		pcall(function()
			self.conn:Disconnect()
		end)
	end
	self.conn = RunService.Heartbeat:Connect(function(dt)
		self:_update(dt)
	end)
	-- Apply any state that arrived before start().
	if self.state ~= "CaveIdle" then
		self:setIntroState(self.state)
	end
end

function ShipAudioController:_update(dt)
	if not self.started then
		return
	end
	-- Live volume settings (re-read at ~10 Hz).
	local now = os.clock()
	if now >= self.volumeCheckAt then
		self.volumeCheckAt = now + 0.1
		self.sfxVolume = self:_readMasterVolume()
	end

	local cave = self.sounds.CaveAmbience
	local fall = self.sounds.WaterfallRoar
	local engine = self.sounds.EngineAssist

	if self.fade ~= nil then
		local elapsed = now - self.fade.start
		local t = math.clamp(elapsed / math.max(0.01, self.fade.duration), 0, 1)
		if cave ~= nil then
			pcall(function()
				cave.Volume = CAVE_VOLUME * (1 - t) * self.sfxVolume
			end)
		end
		if fall ~= nil then
			pcall(function()
				fall.Volume = self:_waterfallTargetVolume() * (1 - t) * self.sfxVolume
			end)
		end
		if t >= 1 then
			self.fade = nil
			self.fadedOut = true
			if cave ~= nil then
				pcall(function()
					cave:Stop()
				end)
			end
			if fall ~= nil then
				pcall(function()
					fall:Stop()
				end)
			end
			self:_publishDebug()
		end
	elseif not self.fadedOut then
		if cave ~= nil then
			pcall(function()
				cave.Volume = CAVE_VOLUME * self.sfxVolume
				if not cave.IsPlaying then
					cave:Play()
				end
			end)
		end
		if fall ~= nil then
			pcall(function()
				fall.Volume = self:_waterfallTargetVolume() * self.sfxVolume
				if not fall.IsPlaying then
					fall:Play()
				end
			end)
		end
	end

	-- Engine / movement-assistant loop (throttle + speed reactive) plus
	-- restrained rudder/turn load feedback on the same loop and existing
	-- side-wash one-shots.
	local throttle, speed, rudder, yawRate, sideslipDeg = self:_readPoolDebugAttrs()
	self.sideslipDeg = sideslipDeg
	if self.turnWashCooldown > 0 then
		self.turnWashCooldown = math.max(0, self.turnWashCooldown - dt)
	end
	local feedback
	if self.state == "NormalSailing" then
		feedback = ShipAudioController.evaluateRudderFeedback({
			rudder = rudder,
			yawRate = yawRate,
			speed = speed,
			dt = dt,
			load = self.rudderLoad,
			cooldown = self.turnWashCooldown,
		})
		self.rudderLoad = feedback.Load
		if feedback.ShouldWash then
			local sideName = if feedback.Side > 0 then "StarboardWake" else "PortWake"
			if self:_playResolved(sideName, feedback.WashVolume, feedback.WashPitch) then
				self.turnWashCooldown = RUDDER_TURN_WASH_COOLDOWN + 0.6 * (1 - feedback.Load)
			end
		end
	else
		feedback = { Load = 0, LoopBoost = 0, Side = 0, ShouldWash = false, WashVolume = 0, WashPitch = 1 }
		self.rudderLoad = 0
	end

	if engine ~= nil then
		local throttleT = math.clamp(math.abs(throttle or 0), 0, 1)
		local speedT = math.clamp(((speed or 0) - 1.0) / 18.0, 0, 1)
		local targetEngine = (ENGINE_BASE_VOLUME + 0.20 * speedT + 0.14 * throttleT + 0.10 * feedback.LoopBoost) * self.sfxVolume
		if self.fadedOut then
			targetEngine *= 0.5
		end
		targetEngine = math.clamp(targetEngine, 0, ENGINE_MAX_VOLUME)
		local alpha = 1 - math.exp(-dt * 3.0)
		self.engineVolume += (targetEngine - self.engineVolume) * alpha
		local targetPitch = 0.72 + 0.32 * speedT + 0.14 * throttleT + 0.05 * feedback.LoopBoost
		pcall(function()
			engine.Volume = self.engineVolume
			engine.PlaybackSpeed = targetPitch
			if not engine.IsPlaying then
				engine:Play()
			end
		end)
	end

	-- Physical hull creak (deep heel, roll/pitch rate, bow/hull slam events).
	if self.state == "NormalSailing" then
		self:_updateHullCreak()
		-- Occasional storm rigging / slosh flavor only; hull creak is physical.
		self.ambientTimer -= dt
		if self.ambientTimer <= 0 then
			self.ambientTimer = 9.0 + math.random() * 5.0
			if math.random() < 0.55 then
				self:_playResolved(self:_randomOf({ "Rigging", "Rigging2" }), 0.32)
			else
				self:_playResolved(self:_randomOf({ "PortWake", "StarboardWake", "SternWake" }), 0.26)
			end
		end
	end
end

function ShipAudioController:setIntroState(state)
	if type(state) ~= "string" then
		return
	end
	self.state = state
	self.creakHeeled = false
	self.pendingImpact = 0
	if not self.started then
		return
	end
	if state == "BowEntersWaterfall" then
		self:_playResolved("BowSplash", 0.85)
		self:_playResolved("Crossing", 0.9)
	elseif state == "SternClearsWaterfall" then
		self:_beginFadeOut(STERN_FADE_DURATION)
		self:_playResolved("HullWash", 0.9)
		self:_playResolved(self:_randomOf({ "Creak1", "Creak2" }), 0.5)
	elseif state == "NormalSailing" then
		self.ambientTimer = 5.0
		-- Late joiners enter directly at NormalSailing (never seeing
		-- SternClearsWaterfall); fade out cave/waterfall loops immediately.
		if not self.fadedOut and self.fade == nil then
			self:_beginFadeOut(0.5)
		end
	end
	self:_publishDebug()
end

function ShipAudioController:setGateDistance(distance)
	local d = tonumber(distance)
	if d == nil or d ~= d then
		return
	end
	self.gateDistance = math.max(0, d)
end

-- Optional external motion feed: setMotion({ throttle = number?, speed = number? }).
-- Falls back to PoolDebug ShipThrottle / ShipSpeedThroughWater attributes.
function ShipAudioController:setMotion(motion)
	if type(motion) ~= "table" then
		return self
	end
	if type(motion.throttle) == "number" and motion.throttle == motion.throttle then
		self.throttle = motion.throttle
	end
	if type(motion.speed) == "number" and motion.speed == motion.speed then
		self.speed = motion.speed
	end
	if type(motion.rudder) == "number" and motion.rudder == motion.rudder then
		self.rudder = math.clamp(motion.rudder, -1, 1)
	end
	if type(motion.yawRate) == "number" and motion.yawRate == motion.yawRate then
		self.yawRate = motion.yawRate
	end
	if type(motion.sideslipDeg) == "number" and motion.sideslipDeg == motion.sideslipDeg then
		self.sideslipDeg = motion.sideslipDeg
	end
	return self
end

function ShipAudioController:playEvent(name)
	if type(name) ~= "string" then
		return false
	end
	if not self.started then
		-- Remember nothing for one-shots before start; state handles beds.
		return false
	end
	local entry = EVENT_MAP[name]
	if entry == nil then
		return false
	end
	local impactScore = IMPACT_SCORES[name]
	if impactScore ~= nil and impactScore > (self.pendingImpact or 0) then
		self.pendingImpact = impactScore
	end
	for _, resolved in ipairs(entry) do
		if resolved == "Creak" then
			self:_playResolved(self:_randomOf({ "Creak1", "Creak2" }), 0.55)
		elseif resolved == "WaveImpact" then
			self:_playResolved(self:_randomOf({ "WaveImpact1", "WaveImpact2", "WaveImpact3" }), 0.7)
		elseif resolved == "BowSplash" then
			self:_playResolved("BowSplash", 0.8)
		elseif resolved == "HullWash" then
			self:_playResolved("HullWash", 0.85)
		elseif resolved == "Crossing" then
			self:_playResolved("Crossing", 0.85)
		elseif resolved == "Rigging" or resolved == "SailRigging" then
			self:_playResolved(self:_randomOf({ "Rigging", "Rigging2" }), 0.4)
		elseif resolved == "BowWake" then
			self:_playResolved(self:_randomOf({ "BowWake1", "BowWake2" }), 0.5)
		elseif resolved == "SideWater" then
			self:_playResolved(self:_randomOf({ "PortWake", "StarboardWake" }), 0.5)
		elseif resolved == "SternWake" then
			self:_playResolved("SternWake", 0.5)
		end
	end
	return true
end

-- Bounded one-shot helper: only the whitelisted ship one-shots above can play
-- (existing asset IDs on their fixed spatial attachments), through the shared
-- per-name/group cooldown gate, and only while this controller is active.
function ShipAudioController:playOneShot(soundName, volume)
	if not self.started or type(soundName) ~= "string" or ONE_SHOT_SET[soundName] ~= true then
		return false
	end
	local v = tonumber(volume)
	if v == nil or v ~= v or v == math.huge or v == -math.huge then
		v = 0.8
	end
	return self:_playResolved(soundName, math.clamp(v, 0, 1.5))
end

function ShipAudioController:getDebugState()
	local volumes = {}
	for name, sound in pairs(self.sounds) do
		local ok, vol = pcall(function()
			return sound.Volume
		end)
		volumes[name] = if ok then vol else 0
	end
	return {
		started = self.started,
		state = self.state,
		gateDistance = self.gateDistance,
		sfxVolume = self.sfxVolume,
		engineVolume = self.engineVolume,
		rudderLoad = self.rudderLoad,
		turnWashCooldown = self.turnWashCooldown,
		attachmentCount = #ATTACHMENTS,
		soundCount = #ONE_SHOT_NAMES + #LOOP_NAMES,
		volumes = volumes,
	}
end

function ShipAudioController:stop()
	self.started = false
	self.fade = nil
	if self.conn ~= nil then
		pcall(function()
			self.conn:Disconnect()
		end)
		self.conn = nil
	end
	for name, sound in pairs(self.sounds) do
		pcall(function()
			sound:Stop()
			sound:Destroy()
		end)
		self.sounds[name] = nil
	end
	self.sounds = {}
	self.soundAttachments = {}
	self.cooldowns = {}
	self.groupCooldowns = {}
	self.engineVolume = 0
	self.rudderLoad = 0
	self.turnWashCooldown = 0
	if self._fallbackMount ~= nil then
		pcall(function()
			self._fallbackMount:Destroy()
		end)
		self._fallbackMount = nil
	end
	pcall(function()
		Workspace:SetAttribute("ShipAudioActive", false)
	end)
	self:_publishDebug()
end

function ShipAudioController:destroy()
	self:stop()
end

return ShipAudioController
