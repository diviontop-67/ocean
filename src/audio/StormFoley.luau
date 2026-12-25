--!nonstrict
--[[
StormFoley - positional, layered storm foley one-shots (client).

Plays bounded, spatialized short one-shots ON TOP OF StormAudio's continuous
beds. Never loops anything, never plays thunder (StormAudio / StormLightning
own the delayed close/mid/distant thunder).

Audio API:
  AudioPlayer -> [AudioFader] -> [AudioEqualizer] -> AudioEmitter -> (adopted
  or owned AudioListener -> AudioDeviceOutput). Every Audio API class, property
  and method is feature-detected and guarded with pcall; if the modern API is
  unavailable the module stays inert instead of throwing. If another module
  (StormAudio) already has an AudioListener, it is adopted rather than doubled.

What drives it (all read-only observations, one centralized ~9 Hz tick):
  * Wave crest height + steepness at the windward face of the nearest rock
    formation, the island's windward shore point and the listener position
    -> waveImpact / rockImpact, using options.surfaceHeightFn(x, z, serverNow)
    and optional options.surfaceSteepnessFn(x, z, serverNow) (rise/run slope).
  * Workspace.StormBoat root CFrame / linear and angular velocity + optional
    StormBoatImpact remote slam strength
    -> hullCreak, rigging, wake, optional deckRain. Deck rain stays with
    StormFoley even when ShipAudioActive (ShipAudioController has no deck rain
    assets); hullCreak/rigging/wake hand off to ShipAudioController when it is
    active.
  * Workspace attributes StormWindSpeed / StormWindDir (written by
    StormWeather), or StormFoley:notifyGust(strength, direction)
    -> wind-driven spray one-shot + ducking request.
  * ReplicatedStorage.StormOceanPresetChanged (+ StormPreset attr fallback)
    -> calm / normal / stormy scaling via setPreset(name).
  * LocalPlayer / Workspace attribute StormIndoorFactor (0..1) or
    StormFoley:setEnvironment(indoors, roomName?)
    -> fader volume cut + equalizer muffle on local environmental one-shots.

Public API:
  local foley = StormFoley.new(options)   -- assets, config, surfaceHeightFn, ...
  foley:start()                           -- idempotent; builds rig on first call
  foley:stop()                            -- stops playback, keeps rig for restart
  foley:destroy()                         -- disconnects + destroys owned instances
  foley:setListenerPosition(pos)          -- Vector3 to override, nil to follow camera
  foley:setEnvironment(indoors, roomName?) -- alias: setInterior
  foley:setPreset("calm" | "normal" | "stormy" | "overcast" | "storm")
  foley:notifyGust(strength0to1, direction?) -- optional local gust hook
  foley:requestDuck(amount0to1, holdSeconds?) -- notify options.onDuck
  foley:trigger(category, position?, { gain?, pitch? }) -- manual one-shot/test
  foley:setAssets(assets)                 -- re-inject semantic key -> asset
  foley:consumeOceanEvent(event, now?)    -- aliases: submitOceanEvent, queueOceanEvent
                                          -- validates fields, bounded FIFO (<=32),
                                          -- drained <=4 per existing 9 Hz tick
  foley:getEventStats()                   -- queue/throttle/rain/env counters
  foley:getStats()                        -- debug counters snapshot

Typed ocean events (OceanWaveEvents schema) map onto existing categories only
(no new asset keys, no second mixer/scheduler): CrestBreak/WaveSlap ->
waveImpact, RockImpact -> rockImpact, HullImpact -> hullCreak, BowSplash/
SternWake/SideWash -> wake, RainImpact -> deckRain, CharacterEntry/SwimStroke/
WaterfallImpact -> waveImpact, DebrisSplash -> rockImpact; BubblePlume and
SurfaceLull are explicit skips owned by bubble/underwater audio and the
StormAudio bed. Ship-owned kinds hand off via resolveBoatOwner when
ShipAudioActive is set. Event gain/pitch respect existing environment attrs
(StormIndoorFactor, OceanCameraUnderwater, StormRainFactor /
StormWeatherRainIntensity, StormWindGustFactor / StormWindSpeed / SeaState).
A bounded rain accumulator emits sparse quiet deckRain ticks from rain
exposure (never one tick per drop).

options:
  assets            semantic key -> assetId | { assetId, gain } (raw
                    _asset_ids_audio.json map also accepted). Missing keys
                    degrade silently (that category simply never plays).
  config            StormOceanConfig (RockFormations, Island, WindDirection).
                    Defaults to the sibling/OceanShared StormOceanConfig.
  surfaceHeightFn   function(x, z, serverNow) -> surface height in studs.
                    Without it, wave/shore triggers are skipped.
  surfaceSteepnessFn optional function(x, z, serverNow) -> rise/run slope.
                    Without it, slope is estimated from 3 height samples.
  preset            initial preset name (default "stormy").
  folder            parent for the StormFoley rig (default Workspace).
  onDuck            function(amount 0..1) called when the duck request changes.
  onIndoor          function(factor 0..1, roomName, indoors) on indoor change.
  seed              Random seed for variation bags / pitch / volume.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local moduleParent = script.Parent :: Instance
local Config = require(moduleParent:WaitForChild("StormFoleyConfig"))

-- Typed water events live beside StormFoley in the shared folder. Resolve
-- defensively so an older/partial sync degrades to an inert event queue rather
-- than breaking the existing foley triggers.
local OceanWaveEvents = nil
do
	local ok, mod = pcall(function()
		local child = moduleParent:FindFirstChild("OceanWaveEvents")
		if child ~= nil then
			return require(child)
		end
		return moduleParent:WaitForChild("OceanWaveEvents", 1)
	end)
	if ok and type(mod) == "table" and type(mod.sanitizeEvent) == "function" then
		OceanWaveEvents = mod
	end
end

local StormFoley = {}
StormFoley.__index = StormFoley

-- ===========================================================================
-- Local helpers
-- ===========================================================================

local function clamp(v, lo, hi)
	if v < lo then
		return lo
	elseif v > hi then
		return hi
	end
	return v
end

local function lerp(a, b, t)
	return a + (b - a) * t
end

local function safeSet(inst, prop, value)
	return pcall(function()
		inst[prop] = value
	end)
end

local function classAvailable(className)
	local ok, inst = pcall(Instance.new, className)
	if ok and inst ~= nil then
		pcall(function()
			inst:Destroy()
		end)
		return true
	end
	return false
end

local function asContentId(value)
	if type(value) == "number" then
		return "rbxassetid://" .. tostring(math.floor(value))
	end
	if type(value) ~= "string" or value == "" then
		return nil
	end
	if value:match("^%d+$") then
		return "rbxassetid://" .. value
	end
	if value:match("^rbxassetid://%d+") or value:match("^rbxasset://") then
		return value
	end
	return nil
end

-- Accepts key -> assetId | { assetId, gain, ... } and optional nested .assets.
local function normalizeAssets(source)
	local out = {}
	if type(source) ~= "table" then
		return out
	end
	local list = source
	if type(source.assets) == "table" then
		list = source.assets
	end
	for key, entry in pairs(list) do
		if type(key) == "string" then
			local rawId, gain = nil, 1
			if type(entry) == "table" then
				rawId = entry.assetId or entry.AssetId or entry.id or entry.asset
				local g = tonumber(entry.gain) or tonumber(entry.volume)
				if g ~= nil and g > 0 then
					gain = clamp(g, 0.05, 4)
				end
			elseif type(entry) == "string" or type(entry) == "number" then
				rawId = entry
			end
			local id = asContentId(rawId)
			if id ~= nil then
				out[key] = { id = id, gain = gain }
			end
		end
	end
	return out
end

local function normalizeDirection(value, fallback)
	if typeof(value) == "Vector3" then
		local flat = Vector3.new(value.X, 0, value.Z)
		if flat.Magnitude > 1e-3 then
			return flat.Unit
		end
	elseif type(value) == "number" then
		return Vector3.new(math.cos(value), 0, math.sin(value))
	end
	return fallback
end

local function resolveOceanConfig(options)
	if type(options.config) == "table" then
		return options.config
	end
	local parent = script.Parent
	local module = parent and parent:FindFirstChild("StormOceanConfig")
	if module == nil or not module:IsA("ModuleScript") then
		local shared = ReplicatedStorage:FindFirstChild("OceanShared")
		module = shared and shared:FindFirstChild("StormOceanConfig")
	end
	if module ~= nil and module:IsA("ModuleScript") then
		local ok, res = pcall(require, module)
		if ok and type(res) == "table" then
			return res
		end
	end
	return nil
end

-- Wire Source -> Target; returns nil (and cleans up) on failure.
local function makeWire(parent, name, source, target)
	local wire = Instance.new("Wire")
	wire.Name = name
	wire.Parent = parent
	local okSource = pcall(function()
		wire.SourceInstance = source
	end)
	local okTarget = okSource and pcall(function()
		wire.TargetInstance = target
	end)
	if not okTarget then
		pcall(function()
			wire:Destroy()
		end)
		return nil
	end
	return wire
end

-- ===========================================================================
-- Construction
-- ===========================================================================

function StormFoley.new(options)
	options = options or {}
	local self = setmetatable({}, StormFoley)
	self.Options = options
	self.Running = false
	self.Destroyed = false
	self.Supported = false
	self.PoolSize = 0

	self.PresetName = "stormy"
	self.Preset = Config.Presets.stormy
	self.IndoorFactor = 0
	self.ManualIndoor = nil
	self.RoomName = nil
	self.Zone = nil
	self.Duck = 0
	self.Gust = 0.5
	self.ListenerPos = nil
	self.ManualListenerPos = nil

	self.Assets = normalizeAssets(options.assets)
	self.OceanConfig = resolveOceanConfig(options)
	self.WindDir = normalizeDirection(
		options.windDirection or (self.OceanConfig and self.OceanConfig.WindDirection),
		Config.Wave.DefaultWindDirection
	)
	self.SurfaceHeight = if type(options.surfaceHeightFn) == "function" then options.surfaceHeightFn else nil
	self.SurfaceSteepness = if type(options.surfaceSteepnessFn) == "function" then options.surfaceSteepnessFn else nil

	self._player = Players.LocalPlayer
	self._rand = Random.new(tonumber(options.seed) or Config.Seed or 20261221)
	self._connections = {}
	self._runtimeConnections = {}
	self._pool = {}
	self._pools = {}
	self._sites = {}
	self._shoreSite = nil
	self._playerSite = nil
	self._catActive = {}
	self._catNext = {}
	self._stats = {
		played = 0,
		rejected = 0,
		missing = 0,
		byCategory = {},
		events = { queued = 0, dropped = 0, invalid = 0, dispatched = 0, throttled = 0, skipped = 0 },
	}
	-- Single bounded typed-event queue drained by the existing ~9 Hz tick.
	local eventCfg = Config.OceanEvents or {}
	self.OceanEvents = OceanWaveEvents
	self._eventQueue = Config.newOceanEventQueue({
		capacity = eventCfg.QueueCap or 32,
		dropOldest = eventCfg.DropOldest ~= false,
	})
	self._eventThrottle = nil
	if OceanWaveEvents ~= nil and type(OceanWaveEvents.newThrottle) == "function" then
		local okThrottle, throttle = pcall(OceanWaveEvents.newThrottle, eventCfg.Throttle or {})
		if okThrottle and throttle ~= nil then
			self._eventThrottle = throttle
		end
	end
	self._rainAccumulator = Config.newRainAccumulator(eventCfg.Rain or {})
	self._lastRainPulseAt = -1e9
	self.Underwater = false
	self.UnderwaterMix = 0
	self.RainExposure = 0
	self.RainIntensity = 0
	self.Pressure = 0
	self.WindSpeed = 0
	self._lastSkippedEventKind = nil
	self._activeCount = 0
	self._acc = 0
	self._debugAcc = 0
	self._duckUntil = 0
	self._duckSent = -1
	self._gustHigh = false
	self._extGust = nil
	self._pendingSlam = nil
	self._waveNow = 0
	self._lastCrest = 0
	self._lastSlope = 0
	self._indoorApplied = -1
	self._indoorRoomApplied = nil
	self._underwaterApplied = -1
	self._lastPlayAt = {}
	self._lastWaterAt = 0
	self._hasPresetRemote = false
	self._hasFader = false
	self._hasEq = false
	self._ownsListener = false
	self._listener = nil
	self._listenerWire = nil
	self._output = nil
	self._listenerAnchor = nil
	self.Folder = nil
	self._boat = { valid = false, prevVel = nil, prevAng = nil, prevTilt = 0, heeled = false }

	if options.preset ~= nil then
		self:setPreset(options.preset)
	end
	return self
end

-- ===========================================================================
-- Audio rig
-- ===========================================================================

function StormFoley:_findExistingListener()
	local current = self._listener
	local cam = Workspace.CurrentCamera
	if cam ~= nil then
		local child = cam:FindFirstChildOfClass("AudioListener")
		if child ~= nil and child ~= current then
			return child
		end
	end
	local serviceChild = SoundService:FindFirstChildOfClass("AudioListener")
	if serviceChild ~= nil and serviceChild ~= current then
		return serviceChild
	end
	return nil
end

function StormFoley:_createOwnListener()
	local folder = self.Folder
	if folder == nil then
		return false
	end
	local ok = pcall(function()
		local cam = Workspace.CurrentCamera
		local listener = Instance.new("AudioListener")
		listener.Name = "StormFoleyListener"
		listener.Parent = cam or folder
		local output = Instance.new("AudioDeviceOutput")
		output.Name = "StormFoleyOutput"
		output.Parent = folder
		safeSet(output, "Player", self._player)
		local lwire = makeWire(folder, "ListenerToOutput", listener, output)
		self._listener = listener
		self._output = output
		self._listenerWire = lwire
		self._ownsListener = true
		if self.ManualListenerPos ~= nil and self._listenerAnchor ~= nil then
			pcall(function()
				self._listenerAnchor.CFrame = CFrame.new(self.ManualListenerPos)
				listener.Parent = self._listenerAnchor
			end)
		end
	end)
	return ok and self._listener ~= nil
end

function StormFoley:_ensureListener()
	local current = self._listener
	if current ~= nil and current.Parent ~= nil then
		return true
	end
	local existing = self:_findExistingListener()
	if existing ~= nil then
		self._listener = existing
		self._ownsListener = false
		return true
	end
	self._listener = nil
	self._ownsListener = false
	return self:_createOwnListener()
end

function StormFoley:_createSlot(folder, index)
	local slot = nil
	local ok, err = pcall(function()
		local part = Instance.new("Part")
		part.Name = "FoleySource" .. index
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(0.2, 0.2, 0.2)
		part.CFrame = CFrame.new(0, -500, 0)
		part.Parent = folder

		local emitter = Instance.new("AudioEmitter")
		emitter.Name = "Emitter"
		emitter.Parent = part
		pcall(function()
			emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Custom
		end)

		local player = Instance.new("AudioPlayer")
		player.Name = "Player" .. index
		player.Parent = folder
		safeSet(player, "Looping", false)
		safeSet(player, "Volume", 0)
		safeSet(player, "AutoPlay", false)

		local wires = {}
		local node = player
		local fader = nil
		if self._hasFader then
			fader = Instance.new("AudioFader")
			fader.Name = "IndoorFader" .. index
			fader.Parent = folder
			safeSet(fader, "Volume", 1)
			safeSet(fader, "Bypass", true)
			local wire = makeWire(folder, "Wire_Fader_" .. index, node, fader)
			if wire ~= nil then
				wires[#wires + 1] = wire
				node = fader
			else
				fader:Destroy()
				fader = nil
			end
		end
		local eq = nil
		if self._hasEq then
			eq = Instance.new("AudioEqualizer")
			eq.Name = "IndoorEQ" .. index
			eq.Parent = folder
			safeSet(eq, "MidRange", Config.Indoor.MidRange)
			safeSet(eq, "LowGain", 0)
			safeSet(eq, "MidGain", 0)
			safeSet(eq, "HighGain", 0)
			safeSet(eq, "Bypass", true)
			local wire = makeWire(folder, "Wire_EQ_" .. index, node, eq)
			if wire ~= nil then
				wires[#wires + 1] = wire
				node = eq
			else
				eq:Destroy()
				eq = nil
			end
		end
		local emitterWire = makeWire(folder, "Wire_Emitter_" .. index, node, emitter)
		if emitterWire == nil then
			error("emitter wire failed")
		end
		wires[#wires + 1] = emitterWire

		slot = {
			index = index,
			part = part,
			emitter = emitter,
			player = player,
			fader = fader,
			eq = eq,
			wires = wires,
			active = false,
			category = nil,
			startedAt = 0,
			timeout = 6,
			pitch = 1,
			lastUsed = 0,
			assetId = nil,
			curve = nil,
			endedConn = nil,
		}
		pcall(function()
			slot.endedConn = player.Ended:Connect(function()
				-- Natural end; ignore stale events around a just-reused slot.
				if slot.active and os.clock() - slot.startedAt > 0.15 then
					self:_releaseSlot(slot)
				end
			end)
		end)
	end)
	if not ok then
		warn("[StormFoley] slot " .. tostring(index) .. " creation failed: " .. tostring(err))
		return nil
	end
	return slot
end

function StormFoley:_buildRig()
	local required = { "AudioPlayer", "AudioEmitter", "AudioListener", "AudioDeviceOutput", "Wire" }
	for i = 1, #required do
		if not classAvailable(required[i]) then
			return false
		end
	end
	self._hasFader = classAvailable("AudioFader")
	self._hasEq = classAvailable("AudioEqualizer")

	local ok, err = pcall(function()
		local folder = Instance.new("Folder")
		folder.Name = "StormFoley"
		folder.Parent = self.Options.folder or Workspace
		self.Folder = folder

		local anchor = Instance.new("Part")
		anchor.Name = "ListenerAnchor"
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.CastShadow = false
		anchor.Transparency = 1
		anchor.Size = Vector3.new(0.2, 0.2, 0.2)
		anchor.CFrame = CFrame.new(0, -500, 0)
		anchor.Parent = folder
		self._listenerAnchor = anchor

		if not self:_ensureListener() then
			error("no AudioListener available")
		end

		self._pool = {}
		for i = 1, Config.PoolSize do
			local slot = self:_createSlot(folder, i)
			if slot == nil then
				error("slot " .. tostring(i) .. " creation failed")
			end
			self._pool[i] = slot
		end
	end)
	if not ok then
		warn("[StormFoley] Audio API unavailable; positional foley disabled: " .. tostring(err))
		self:_destroyRig()
		return false
	end

	self.Supported = true
	self.PoolSize = #self._pool

	local okCam, camConn = pcall(function()
		return Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
			self:_onCameraChanged()
		end)
	end)
	if okCam and camConn ~= nil then
		self._connections[#self._connections + 1] = camConn
	end
	return true
end

function StormFoley:_destroyRig()
	if self._ownsListener then
		if self._listener ~= nil then
			pcall(function()
				self._listener:Destroy()
			end)
		end
		if self._listenerWire ~= nil then
			pcall(function()
				self._listenerWire:Destroy()
			end)
		end
	end
	if self._output ~= nil then
		pcall(function()
			self._output:Destroy()
		end)
	end
	self._listener = nil
	self._listenerWire = nil
	self._output = nil
	self._ownsListener = false
	if self.Folder ~= nil then
		pcall(function()
			self.Folder:Destroy()
		end)
	end
	self.Folder = nil
	self._listenerAnchor = nil
	self._pool = {}
	self.PoolSize = 0
	self._activeCount = 0
	self.Supported = false
end

function StormFoley:_onCameraChanged()
	if not self.Supported or not self._ownsListener then
		return
	end
	local listener = self._listener
	if listener == nil then
		return
	end
	if self.ManualListenerPos ~= nil and self._listenerAnchor ~= nil then
		pcall(function()
			self._listenerAnchor.CFrame = CFrame.new(self.ManualListenerPos)
			listener.Parent = self._listenerAnchor
		end)
		return
	end
	local cam = Workspace.CurrentCamera
	if cam ~= nil and cam.Parent ~= nil then
		pcall(function()
			listener.Parent = cam
		end)
	end
end

function StormFoley:_initSites()
	self._sites = {}
	self._shoreSite = nil
	self._playerSite = { kind = "player", x = 0, z = 0, armed = true }
	local oc = self.OceanConfig
	if oc == nil then
		return
	end
	local dir = self.WindDir
	local wx, wz = dir.X, dir.Z
	local wcfg = Config.Wave
	local windward = wcfg.WindwardOffset or 0.82
	for _, formation in ipairs(oc.RockFormations or {}) do
		local radius = tonumber(formation.Radius) or 8
		local fx = (tonumber(formation.X) or 0) - wx * radius * windward
		local fz = (tonumber(formation.Z) or 0) - wz * radius * windward
		self._sites[#self._sites + 1] = { kind = "rock", x = fx, z = fz, radius = radius, armed = true }
	end
	local island = oc.Island
	if island ~= nil and island.Enabled ~= false then
		local radius = tonumber(island.Radius) or 15
		local shoreOffset = wcfg.ShoreOffset or 0.95
		self._shoreSite = {
			kind = "shore",
			x = (tonumber(island.X) or 0) - wx * radius * shoreOffset,
			z = (tonumber(island.Z) or 0) - wz * radius * shoreOffset,
			radius = radius,
			armed = true,
		}
	end
end

-- ===========================================================================
-- Lifecycle
-- ===========================================================================

function StormFoley:_resetBoat()
	local bs = self._boat
	bs.valid = false
	bs.prevVel = nil
	bs.prevAng = nil
	bs.prevTilt = 0
	bs.heeled = false
	bs.impact = 0
	bs.tilt = 0
	bs.hSpeed = 0
	bs.dist = 0
	self._pendingSlam = nil
end

function StormFoley:start()
	if self.Running or self.Destroyed then
		return self
	end
	if not self.Supported then
		if not self:_buildRig() then
			return self
		end
		self:_initSites()
	end
	if self.Options.preset == nil and not self._hasPresetRemote then
		local attrPreset = Workspace:GetAttribute(Config.Attributes.Preset)
		if type(attrPreset) == "string" then
			self:setPreset(attrPreset)
		end
	end
	self:_resetBoat()
	self:_updateListener()
	self.Running = true
	self:_connectRuntime()
	self:_applyIndoor(true)
	return self
end

function StormFoley:stop()
	self.Running = false
	for i = 1, #self._runtimeConnections do
		pcall(function()
			self._runtimeConnections[i]:Disconnect()
		end)
	end
	self._runtimeConnections = {}
	if self._eventQueue ~= nil then
		self._eventQueue:clear()
	end
	if self._eventThrottle ~= nil and type(self._eventThrottle.reset) == "function" then
		self._eventThrottle:reset()
	end
	for i = 1, #self._pool do
		local slot = self._pool[i]
		if slot.active then
			self:_releaseSlot(slot)
		end
	end
	return self
end

function StormFoley:destroy()
	if self.Destroyed then
		return self
	end
	self:stop()
	self.Destroyed = true
	for i = 1, #self._connections do
		pcall(function()
			self._connections[i]:Disconnect()
		end)
	end
	self._connections = {}
	for i = 1, #self._pool do
		local slot = self._pool[i]
		if slot.endedConn ~= nil then
			pcall(function()
				slot.endedConn:Disconnect()
			end)
			slot.endedConn = nil
		end
	end
	self:_destroyRig()
	return self
end

function StormFoley:_connectRuntime()
	local conns = self._runtimeConnections
	local presetRemote = ReplicatedStorage:FindFirstChild(Config.Remotes.PresetChanged)
	if presetRemote ~= nil and presetRemote:IsA("RemoteEvent") then
		self._hasPresetRemote = true
		conns[#conns + 1] = presetRemote.OnClientEvent:Connect(function(name)
			if type(name) == "string" then
				self:setPreset(name)
			end
		end)
	end
	local slamRemote = ReplicatedStorage:FindFirstChild(Config.Remotes.BoatSlam)
	if slamRemote ~= nil and slamRemote:IsA("RemoteEvent") then
		conns[#conns + 1] = slamRemote.OnClientEvent:Connect(function(_position, strength)
			local s = tonumber(strength)
			if s ~= nil and s > 0 then
				self._pendingSlam = math.max(self._pendingSlam or 0, clamp(s, 0.2, 3))
			end
		end)
	end
	conns[#conns + 1] = RunService.RenderStepped:Connect(function(dt)
		self:_onFrame(dt)
	end)
end

-- ===========================================================================
-- Public API
-- ===========================================================================

function StormFoley:setPreset(name)
	if type(name) ~= "string" then
		return self
	end
	local key = Config.PresetAliases[string.lower(name)] or name
	local preset = Config.Presets[key]
	if preset == nil then
		return self
	end
	if self.PresetName ~= key then
		self.PresetName = key
		self.Preset = preset
	end
	return self
end

function StormFoley:getPreset()
	return self.PresetName
end

function StormFoley:setAssets(assets)
	self.Assets = normalizeAssets(assets)
	self._pools = {}
	return self
end

function StormFoley:setListenerPosition(pos)
	if typeof(pos) == "Vector3" then
		self.ManualListenerPos = pos
		self.ListenerPos = pos
		if self.Supported and self._ownsListener and self._listener ~= nil and self._listenerAnchor ~= nil then
			pcall(function()
				self._listenerAnchor.CFrame = CFrame.new(pos)
				self._listener.Parent = self._listenerAnchor
			end)
		end
	else
		self.ManualListenerPos = nil
		if self.Supported and self._ownsListener and self._listener ~= nil then
			local cam = Workspace.CurrentCamera
			if cam ~= nil then
				pcall(function()
					self._listener.Parent = cam
				end)
			end
		end
	end
	return self
end

-- indoors: true / false / 0..1 factor / nil (clear manual override -> attributes)
-- zone: optional zone/room name ("cave", "tunnel", "cabin", ...). Zone names
-- containing cave/tunnel add extra high/mid cut whenever indoor > 0.
function StormFoley:setEnvironment(indoors, zone)
	if indoors == nil then
		self.ManualIndoor = nil
	elseif type(indoors) == "boolean" then
		self.ManualIndoor = if indoors then 1 else 0
	elseif type(indoors) == "number" then
		self.ManualIndoor = clamp(indoors, 0, 1)
	else
		return self
	end
	if zone ~= nil then
		self.RoomName = tostring(zone)
		self.Zone = string.lower(self.RoomName)
	elseif indoors == false then
		self.RoomName = nil
		self.Zone = nil
	end
	if self.Supported then
		self:_applyIndoor(false)
		self:_publishDebug()
	end
	return self
end

StormFoley.setInterior = StormFoley.setEnvironment

-- Optional local gust hook (strength 0..1, optional wind direction Vector3/number).
function StormFoley:notifyGust(strength, direction)
	local s = clamp(tonumber(strength) or 1, 0, 1)
	if direction ~= nil then
		self.WindDir = normalizeDirection(direction, self.WindDir)
	end
	self._extGust = { strength = s, untilAt = os.clock() + (Config.Wind.ExternalHold or 1.2) }
	return self
end

function StormFoley:requestDuck(amount, hold)
	if not self.Supported then
		return self
	end
	amount = clamp(tonumber(amount) or 0, 0, 1)
	if amount <= 0 then
		return self
	end
	local now = os.clock()
	hold = tonumber(hold) or Config.Duck.Hold or 1.6
	if amount > self.Duck then
		self.Duck = amount
	end
	local untilAt = now + hold
	if untilAt > (self._duckUntil or 0) then
		self._duckUntil = untilAt
	end
	self:_notifyDuck()
	return self
end

-- Manual trigger (bypasses cooldown/chance; still respects pool concurrency).
function StormFoley:trigger(category, position, opts)
	if not self.Supported then
		return false
	end
	if Config.Categories[category] == nil then
		return false
	end
	local pos = position
	if typeof(pos) ~= "Vector3" then
		pos = self.ListenerPos
	end
	if typeof(pos) ~= "Vector3" then
		pos = Vector3.zero
	end
	opts = opts or {}
	return self:_play(category, pos.X, pos.Y, pos.Z, tonumber(opts.gain) or 1, tonumber(opts.pitch) or 1)
end

-- Typed ocean surface event sink (spec Part V section 14). Validates every
-- field, normalizes through OceanWaveEvents.sanitizeEvent and pushes into the
-- single bounded queue drained by the existing ~9 Hz tick. Returns true when
-- the event was queued. Never plays audio directly and has no gameplay effect.
function StormFoley:consumeOceanEvent(rawEvent, _now)
	if self.Destroyed or self._eventQueue == nil then
		return false
	end
	if OceanWaveEvents == nil then
		self._stats.events.invalid += 1
		return false
	end
	local fieldsOk, fieldReason = Config.validateOceanEventFields(rawEvent)
	if not fieldsOk or not OceanWaveEvents.isValidEventKind(rawEvent.Kind) then
		self._stats.events.invalid += 1
		self._lastSkippedEventKind = fieldReason or "invalid Kind"
		return false
	end
	local event = OceanWaveEvents.sanitizeEvent(rawEvent)
	if event == nil then
		self._stats.events.invalid += 1
		self._lastSkippedEventKind = "sanitize rejected"
		return false
	end
	local droppedBefore = self._eventQueue.dropped
	local queued = self._eventQueue:push(event)
	if self._eventQueue.dropped > droppedBefore then
		self._stats.events.dropped += self._eventQueue.dropped - droppedBefore
	end
	if queued then
		self._stats.events.queued += 1
	end
	return queued
end

StormFoley.submitOceanEvent = StormFoley.consumeOceanEvent
StormFoley.queueOceanEvent = StormFoley.consumeOceanEvent

function StormFoley:getEventStats()
	local queue = self._eventQueue
	local stats = self._stats.events
	return {
		queued = stats.queued,
		dropped = stats.dropped,
		invalid = stats.invalid,
		dispatched = stats.dispatched,
		throttled = stats.throttled,
		skipped = stats.skipped,
		queueSize = if queue ~= nil then queue.count else 0,
		queueCapacity = if queue ~= nil then queue.capacity else 0,
		throttleAccepted = if self._eventThrottle ~= nil then self._eventThrottle.accepted else 0,
		throttleRejected = if self._eventThrottle ~= nil then self._eventThrottle.rejected else 0,
		rainPulses = if self._rainAccumulator ~= nil then self._rainAccumulator.TotalPulses else 0,
		underwater = self.Underwater,
		indoor = self.IndoorFactor,
		rain = self.RainExposure,
		pressure = self.Pressure,
		lastSkipReason = self._lastSkippedEventKind,
	}
end

function StormFoley:getStats()
	return {
		supported = self.Supported,
		running = self.Running,
		preset = self.PresetName,
		indoor = self.IndoorFactor,
		room = self.RoomName,
		zone = self.Zone,
		gust = self.Gust,
		duck = self.Duck,
		active = self._activeCount,
		pool = #self._pool,
		played = self._stats.played,
		rejected = self._stats.rejected,
		missing = self._stats.missing,
		hasAssets = next(self.Assets) ~= nil,
		eventsQueued = self._stats.events.queued,
		eventsDispatched = self._stats.events.dispatched,
		eventsRejected = self._stats.events.throttled + self._stats.events.invalid,
		eventsDropped = self._stats.events.dropped,
		underwater = self.Underwater,
		rain = self.RainExposure,
		pressure = self.Pressure,
	}
end

-- ===========================================================================
-- Centralized update (~9 Hz)
-- ===========================================================================

function StormFoley:_onFrame(dt)
	if not self.Running or not self.Supported then
		return
	end
	dt = tonumber(dt) or 0
	if dt < 0 then
		dt = 0
	elseif dt > 0.25 then
		dt = 0.25
	end
	self._acc += dt
	if self._acc < 1 / (Config.UpdateHz or 9) then
		return
	end
	local step = math.min(self._acc, 0.5)
	self._acc = 0
	self:_tick(step)
end

function StormFoley:_tick(dt)
	local now = os.clock()
	self._waveNow = Workspace:GetServerTimeNow()
	if self._listener == nil or self._listener.Parent == nil then
		self:_ensureListener()
	end
	self:_updateListener()
	if self._hasPresetRemote == false then
		local attrPreset = Workspace:GetAttribute(Config.Attributes.Preset)
		if type(attrPreset) == "string" then
			self:setPreset(attrPreset)
		end
	end
	self:_updateEnvironmentAttrs(dt)
	self:_updateIndoor(dt)
	self:_updateWind(now)
	self:_updateDuck(now, dt)
	self:_updateBoat(now, dt)
	self:_updateWaves(now)
	self:_drainOceanEvents(now)
	self:_updateRain(now, dt)
	self:_reapPool(now)
	self._debugAcc += dt
	if self._debugAcc >= 0.5 then
		self._debugAcc = 0
		self:_publishDebug()
	end
end

function StormFoley:_updateListener()
	if self.ManualListenerPos ~= nil then
		self.ListenerPos = self.ManualListenerPos
		return
	end
	local cam = Workspace.CurrentCamera
	if cam ~= nil then
		self.ListenerPos = cam.CFrame.Position
		return
	end
	local character = self._player and self._player.Character
	local head = character and character:FindFirstChild("Head")
	if head ~= nil and head:IsA("BasePart") then
		self.ListenerPos = head.Position
	end
end

function StormFoley:_ready(catName, now)
	local nextAt = self._catNext[catName]
	return nextAt == nil or now >= nextAt
end

function StormFoley:_armCooldown(catName, now)
	local cat = Config.Categories[catName]
	if cat == nil then
		return
	end
	local cd = ((cat.cooldown or 1) + self._rand:NextNumber(0, cat.cooldownJitter or 0))
		* (self.Preset.cooldownScale or 1)
	self._catNext[catName] = now + cd
end

function StormFoley:_chance()
	local chance = (self.Preset.chance or 1) * (1 - (Config.Indoor.ChanceCut or 0.5) * (self.IndoorFactor or 0))
	return clamp(chance, 0, 1)
end

-- ===========================================================================
-- Indoor / environment response
-- ===========================================================================

function StormFoley:_readIndoorAttribute()
	local attr = Config.Attributes.Indoor
	local player = self._player
	if player ~= nil then
		local v = player:GetAttribute(attr)
		if type(v) == "number" then
			return clamp(v, 0, 1)
		end
	end
	local v = Workspace:GetAttribute(attr)
	if type(v) == "number" then
		return clamp(v, 0, 1)
	end
	local hidden = Workspace:FindFirstChild(Config.Attributes.HiddenInteriorName or "Hidden")
	if hidden ~= nil then
		local hv = hidden:GetAttribute(attr)
		if type(hv) == "number" then
			return clamp(hv, 0, 1)
		end
	end
	return nil
end

-- Existing environment attributes only (no new weather/audio owner):
--   OceanCameraUnderwater            -> underwater one-shot shaping
--   StormRainFactor / StormWeatherRainIntensity / StormRainIntensity -> rain
--   StormWindGustFactor / StormWindSpeed / SeaState -> pressure (sea energy)
function StormFoley:_updateEnvironmentAttrs(dt)
	local under = false
	pcall(function()
		under = Workspace:GetAttribute("OceanCameraUnderwater") == true
			or Workspace:GetAttribute("StormAudioEnvironmentUnderwater") == true
	end)
	self.Underwater = under

	local rawFactor = Workspace:GetAttribute("StormRainFactor")
	if type(rawFactor) ~= "number" then
		rawFactor = Workspace:GetAttribute("StormRainCycleFactor")
	end
	local intensity = Workspace:GetAttribute("StormWeatherRainIntensity")
	if type(intensity) ~= "number" then
		intensity = Workspace:GetAttribute("StormRainIntensity")
	end
	if type(intensity) ~= "number" then
		intensity = if type(rawFactor) == "number" then 1.0 else 0.0
	end
	if type(rawFactor) ~= "number" then
		rawFactor = math.clamp(intensity / 1.7, 0, 1)
	end
	self.RainIntensity = clamp(intensity, 0, 3)
	self.RainExposure = clamp(rawFactor, 0, 1)

	self.Pressure = Config.computePressureFactor({
		gustFactor = Workspace:GetAttribute("StormWindGustFactor"),
		windSpeed = self.WindSpeed,
		seaState = Workspace:GetAttribute("SeaState") or Workspace:GetAttribute("StormWeatherSeaState"),
	})

	local fadeRate = Config.Indoor.UnderwaterFadeRate or 3.5
	local target = if under then 1 else 0
	local mix = self.UnderwaterMix or 0
	if target ~= mix then
		local step = clamp(tonumber(dt) or 0, 0, 0.5) * fadeRate
		if target > mix then
			mix = math.min(target, mix + step)
		else
			mix = math.max(target, mix - step)
		end
		if mix ~= self.UnderwaterMix then
			self.UnderwaterMix = mix
			self:_applyIndoor(false)
		end
	end
end

function StormFoley:_updateIndoor(dt)
	local target = self.ManualIndoor
	if target == nil then
		target = self:_readIndoorAttribute()
	end
	if target == nil then
		target = 0
	end
	target = clamp(target, 0, 1)
	local current = self.IndoorFactor
	if target == current then
		return
	end
	local step = (Config.Indoor.FadeStep or 0.15) * math.max(dt * (Config.UpdateHz or 9), 0.25)
	if target > current then
		current = math.min(target, current + step)
	else
		current = math.max(target, current - step)
	end
	if current ~= self.IndoorFactor then
		self.IndoorFactor = current
		self:_applyIndoor(false)
	end
end

function StormFoley:_applyIndoor(force)
	local f = clamp(self.IndoorFactor, 0, 1)
	local underNow = clamp(self.UnderwaterMix or 0, 0, 1)
	if
		not force
		and math.abs(f - self._indoorApplied) < 0.004
		and math.abs(underNow - (self._underwaterApplied or 0)) < 0.004
		and self._indoorRoomApplied == self.RoomName
	then
		return
	end
	self._indoorApplied = f
	self._indoorRoomApplied = self.RoomName
	self._underwaterApplied = underNow
	local cfg = Config.Indoor
	local under = underNow
	local bypass = f < 0.01 and under < 0.01
	local faderVol = lerp(1, cfg.VolumeFactor or 0.45, f) * lerp(1, cfg.UnderwaterVolumeFactor or 0.72, under)
	local low = (cfg.LowGainDb or 0) * f + (cfg.UnderwaterLowGainDb or 0) * under
	local mid = (cfg.MidGainDb or -7) * f + (cfg.UnderwaterMidGainDb or -4) * under
	local high = (cfg.HighGainDb or -24) * f + (cfg.UnderwaterHighGainDb or -16) * under
	local zone = self.Zone or (if self.RoomName ~= nil then string.lower(self.RoomName) else "")
	if zone ~= "" and f > 0 then
		if string.find(zone, "cave") ~= nil or string.find(zone, "tunnel") ~= nil then
			high -= 6 * f
			mid -= 2 * f
		elseif string.find(zone, "underwater") ~= nil or string.find(zone, "submerged") ~= nil then
			high -= 10 * f
			mid -= 3 * f
			low += 2 * f
		end
	end
	if under > 0.01 then
		high -= 10 * under
		mid -= 2 * under
	end
	low = clamp(low, -24, 6)
	mid = clamp(mid, -24, 6)
	high = clamp(high, -36, 6)
	for i = 1, #self._pool do
		local slot = self._pool[i]
		if slot.fader ~= nil then
			safeSet(slot.fader, "Bypass", bypass)
			safeSet(slot.fader, "Volume", faderVol)
		end
		if slot.eq ~= nil then
			safeSet(slot.eq, "Bypass", bypass)
			safeSet(slot.eq, "LowGain", low)
			safeSet(slot.eq, "MidGain", mid)
			safeSet(slot.eq, "HighGain", high)
		end
	end
	local cb = self.Options.onIndoor
	if type(cb) == "function" then
		pcall(cb, f, self.RoomName, f > 0.5)
	end
end

-- ===========================================================================
-- Wind gust coupling + ducking requests
-- ===========================================================================

function StormFoley:_updateWind(now)
	local speed = Workspace:GetAttribute(Config.Attributes.WindSpeed)
	if type(speed) ~= "number" then
		local globalWind = Workspace.GlobalWind
		if typeof(globalWind) == "Vector3" then
			speed = globalWind.Magnitude
		elseif type(globalWind) == "number" then
			speed = globalWind
		end
	end
	local base = Config.Wind.BaseSpeed[self.PresetName] or 30
	local amp = Config.Wind.GustAmplitude[self.PresetName] or 0.36
	local raw = 0.5
	if type(speed) == "number" and base > 0 and amp > 0 then
		self.WindSpeed = clamp(speed, 0, 120)
		raw = clamp(0.5 + ((speed / base) - 1) / (2 * amp), 0, 1)
	else
		self.WindSpeed = 0
	end
	local dirAttr = Workspace:GetAttribute(Config.Attributes.WindDir)
	if typeof(dirAttr) == "Vector3" then
		local flat = Vector3.new(dirAttr.X, 0, dirAttr.Z)
		if flat.Magnitude > 1e-3 then
			self.WindDir = flat.Unit
		end
	end
	local scale = self.Preset.windGustScale or 1
	local gust = clamp(0.5 + (raw - 0.5) * scale, 0, 1)
	local ext = self._extGust
	if ext ~= nil then
		if now <= ext.untilAt then
			gust = math.max(gust, ext.strength)
		else
			self._extGust = nil
		end
	end
	self.Gust = gust
	if not self._gustHigh and gust >= (Config.Wind.GustOn or 0.78) then
		self._gustHigh = true
		self:_onGust(now, gust)
	elseif self._gustHigh and gust <= (Config.Wind.GustOff or 0.6) then
		self._gustHigh = false
	end
end

function StormFoley:_onGust(now, strength)
	if Config.Categories.gustSpray == nil then
		return
	end
	if not self:_ready("gustSpray", now) then
		return
	end
	self:_armCooldown("gustSpray", now)
	if self._rand:NextNumber() > self:_chance() then
		return
	end
	local lp = self.ListenerPos
	if lp == nil then
		return
	end
	local dir = self.WindDir
	local dist = lerp(Config.Wind.SprayRangeMin or 8, Config.Wind.SprayRangeMax or 18, self._rand:NextNumber(0, 1))
	local px = lp.X + dir.X * dist
	local pz = lp.Z + dir.Z * dist
	local py = self:_surfaceY(px, pz)
	if py == nil then
		py = lp.Y - 2
	end
	self:_play("gustSpray", px, py + 0.5, pz, clamp(0.72 + 0.35 * strength, 0.6, 1.15), 1)
end

function StormFoley:_surfaceY(x, z)
	local fn = self.SurfaceHeight
	if fn == nil then
		return nil
	end
	local ok, h = pcall(fn, x, z, self._waveNow)
	if ok and type(h) == "number" then
		return h
	end
	return nil
end

function StormFoley:_notifyDuck()
	local value = math.floor(self.Duck * 100 + 0.5) / 100
	if math.abs(value - self._duckSent) < 0.005 then
		return
	end
	self._duckSent = value
	local cb = self.Options.onDuck
	if type(cb) == "function" then
		pcall(cb, self.Duck)
	end
end

function StormFoley:_updateDuck(now, dt)
	if self.Duck <= 0 then
		return
	end
	if now > (self._duckUntil or 0) then
		self.Duck = math.max(0, self.Duck - (Config.Duck.DecayPerSecond or 0.6) * dt)
		self:_notifyDuck()
	end
end

-- ===========================================================================
-- Boat: hull creak, rigging, wake, deck rain
-- ===========================================================================

function StormFoley:_updateBoat(now, dt)
	local model = Workspace:FindFirstChild(Config.Boat.ModelName)
	local root = nil
	if model ~= nil then
		root = model.PrimaryPart
		if root == nil then
			root = model:FindFirstChild(Config.Boat.HullName)
		end
	end
	local pendingSlam = self._pendingSlam
	self._pendingSlam = nil
	local bs = self._boat
	if root == nil or not root:IsA("BasePart") then
		bs.valid = false
		bs.prevVel = nil
		bs.prevAng = nil
		bs.heeled = false
		return
	end

	local bcfg = Config.Boat
	local cf = root.CFrame
	local pos = cf.Position
	local lp = self.ListenerPos
	local dist = if lp ~= nil then (pos - lp).Magnitude else 0
	local vel = root.AssemblyLinearVelocity
	local ang = root.AssemblyAngularVelocity
	bs.dist = dist

	if not bs.valid or bs.prevVel == nil or bs.prevAng == nil or dt <= 1e-4 then
		bs.valid = true
		bs.prevVel = vel
		bs.prevAng = ang
		bs.prevTilt = math.acos(clamp(cf.UpVector.Y, -1, 1))
		bs.heeled = false
		return
	end

	local invDt = 1 / dt
	local acc = (vel - bs.prevVel) * invDt
	local angAcc = (ang - bs.prevAng) * invDt
	local aScore = clamp((acc.Magnitude - (bcfg.LinearAccelDeadzone or 12)) / (bcfg.LinearAccelScale or 55), 0, 1)
	local yScore = clamp((math.max(0, -acc.Y) - (bcfg.SlamAccelDeadzone or 22)) / (bcfg.SlamAccelScale or 55), 0, 1)
	local angScore =
		clamp((angAcc.Magnitude - (bcfg.AngularAccelDeadzone or 0.35)) / (bcfg.AngularAccelScale or 2.4), 0, 1)
	local remoteScore = 0
	if pendingSlam ~= nil then
		remoteScore = clamp((pendingSlam - (bcfg.SlamRemoteDeadzone or 0.35)) / (bcfg.SlamRemoteScale or 1.85), 0, 1)
	end
	local impact = math.max(aScore, yScore, angScore, remoteScore)
	local tilt = math.acos(clamp(cf.UpVector.Y, -1, 1))
	local rollSpeed = ang.Magnitude
	local hSpeed = math.sqrt(vel.X * vel.X + vel.Z * vel.Z)

	bs.prevVel = vel
	bs.prevAng = ang
	bs.prevTilt = tilt
	bs.impact = impact
	bs.tilt = tilt
	bs.hSpeed = hSpeed

	if dist > (bcfg.AudibleRange or 130) then
		bs.heeled = tilt >= (bcfg.CreakHeelTilt or 0.3)
		return
	end

	-- Optional deck rain bursts when the listener is near the hull. StormFoley
	-- is the single owner of deckRain even while ShipAudioController is active
	-- (ShipAudioController has no deck rain assets), so evaluate it before the
	-- ship-local ownership handoff below.
	local rain = self.Preset.rain or 0
	if rain > 0.2 and dist <= (bcfg.DeckRange or 46) and self:_ready("deckRain", now) then
		self:_armCooldown("deckRain", now)
		if self._rand:NextNumber() <= (0.4 + 0.6 * rain) * self:_chance() then
			local deck = cf * CFrame.new(bcfg.DeckOffset)
			self:_play("deckRain", deck.X, deck.Y, deck.Z, clamp(0.45 + 0.55 * rain, 0.3, 1.0), 1)
		end
	end

	-- Ownership handoff: when ShipAudioController is active it owns hull creak /
	-- rigging / wake (physical creak + impact creak in ShipAudioController), so
	-- StormFoley skips its own duplicates. StormFoley keeps its environmental
	-- rock/shore wave impacts and its physics state tracking.
	local shipAudioActive = Workspace:GetAttribute("ShipAudioActive") == true
	if Config.resolveBoatOwner("hullCreak", shipAudioActive) ~= "stormFoley" then
		bs.heeled = tilt >= (bcfg.CreakHeelTilt or 0.3)
		bs.dist = dist
		return
	end

	-- Hull creak: physical slam / acceleration / angular jerk (cooldown gated).
	if impact >= (bcfg.CreakImpactThreshold or 0.34) then
		if self:_ready("hullCreak", now) then
			self:_armCooldown("hullCreak", now)
			local hull = cf * CFrame.new(bcfg.HullOffset)
			local gain = clamp(0.55 + 0.6 * impact, 0.5, 1.15)
			local pitch = 1 - 0.1 * clamp(yScore + remoteScore, 0, 1)
			self:_play("hullCreak", hull.X, hull.Y, hull.Z, gain, pitch)
		end
	elseif tilt >= (bcfg.CreakHeelTilt or 0.3) and not bs.heeled then
		-- Deep heel rising edge: sustained strain, never random ambience.
		if self:_ready("hullCreak", now) then
			self:_armCooldown("hullCreak", now)
			local hull = cf * CFrame.new(bcfg.HullOffset)
			self:_play("hullCreak", hull.X, hull.Y, hull.Z, 0.55, 0.88)
		end
	end
	if tilt <= (bcfg.CreakHeelRelease or 0.18) then
		bs.heeled = false
	elseif tilt >= (bcfg.CreakHeelTilt or 0.3) then
		bs.heeled = true
	end

	-- Rigging: angular strain or a high gust with the boat rolling.
	local rigGust = self.Gust >= (bcfg.RiggingGustThreshold or 0.62) and rollSpeed >= (bcfg.RiggingRollSpeed or 0.35)
	if
		angScore >= (bcfg.RiggingAccelThreshold or 0.38)
		or impact >= (bcfg.RiggingAccelThreshold or 0.38) + 0.12
		or rigGust
	then
		if self:_ready("rigging", now) then
			self:_armCooldown("rigging", now)
			if self._rand:NextNumber() <= self:_chance() then
				local mast = cf * CFrame.new(bcfg.MastOffset)
				local strength = math.max(angScore, impact * 0.8, if rigGust then 0.45 else 0)
				self:_play("rigging", mast.X, mast.Y, mast.Z, clamp(0.5 + 0.55 * strength, 0.45, 1.05), 1)
			end
		end
	end

	-- Bow wave / wake water slosh while the hull moves.
	local wakeMin = bcfg.WakeSpeedMin or 2.5
	if hSpeed > wakeMin and self:_ready("wake", now) then
		self:_armCooldown("wake", now)
		local speedT = clamp((hSpeed - wakeMin) / math.max((bcfg.WakeSpeedFull or 14) - wakeMin, 1), 0, 1)
		if self._rand:NextNumber() <= (0.35 + 0.65 * speedT) * self:_chance() then
			local bow = cf * CFrame.new(bcfg.BowOffset)
			self:_play("wake", bow.X, bow.Y, bow.Z, clamp(0.35 + 0.75 * speedT, 0.3, 1.1), 1)
		end
	end

end

-- ===========================================================================
-- Wave / shore / rock triggers
-- ===========================================================================

-- Returns height, steepness (rise/run slope) at world x, z.
function StormFoley:_sampleWave(x, z, waveNow)
	local fn = self.SurfaceHeight
	if fn == nil then
		return nil, 0
	end
	local ok, h = pcall(fn, x, z, waveNow)
	if not ok or type(h) ~= "number" then
		return nil, 0
	end
	local steep = 0
	local steepFn = self.SurfaceSteepness
	if steepFn ~= nil then
		local okS, s = pcall(steepFn, x, z, waveNow)
		if okS and type(s) == "number" then
			steep = s
		end
	else
		local d = Config.Wave.SampleRadius or 5
		local okX, hx = pcall(fn, x + d, z, waveNow)
		if okX and type(hx) == "number" then
			steep = math.max(steep, math.abs(hx - h) / d)
		end
		local okZ, hz = pcall(fn, x, z + d, waveNow)
		if okZ and type(hz) == "number" then
			steep = math.max(steep, math.abs(hz - h) / d)
		end
	end
	return h, steep
end

function StormFoley:_evalFormation(site, now, waveNow)
	local wcfg = Config.Wave
	local waveCrest = (wcfg.WaveCrestBase or 5) * self.Preset.waveScale
	local rockCrest = (wcfg.RockCrestBase or 2.4) * self.Preset.waveScale
	local waveSlope = wcfg.WaveSlopeThreshold or 0.24
	local rockSlope = wcfg.RockSlopeThreshold or 0.17
	local h, steep = self:_sampleWave(site.x, site.z, waveNow)
	if h == nil then
		return
	end
	if h <= rockCrest * (wcfg.RearmFraction or 0.55) then
		site.armed = true
	end
	if not site.armed then
		return
	end
	local category
	if
		h >= waveCrest * (wcfg.BreakMultiplier or 1.2)
		and steep >= waveSlope * (wcfg.RockBreakSlopeMultiplier or 1.05)
	then
		category = "waveImpact"
	elseif h >= rockCrest and steep >= rockSlope then
		category = "rockImpact"
	else
		return
	end
	if not self:_ready(category, now) then
		return
	end
	site.armed = false
	self:_armCooldown(category, now)
	if self._rand:NextNumber() > self:_chance() then
		return
	end
	self:_play(category, site.x, h + 0.5, site.z, if category == "waveImpact" then 0.92 else 1, 1)
end

function StormFoley:_evalShore(site, now, waveNow)
	local wcfg = Config.Wave
	local crestMin = (wcfg.ShoreCrestBase or 4) * self.Preset.waveScale
	local slopeMin = wcfg.WaveSlopeThreshold or 0.24
	local h, steep = self:_sampleWave(site.x, site.z, waveNow)
	if h == nil then
		return
	end
	if h <= crestMin * (wcfg.RearmFraction or 0.55) then
		site.armed = true
	end
	if not site.armed or h < crestMin or steep < slopeMin then
		return
	end
	if not self:_ready("waveImpact", now) then
		return
	end
	site.armed = false
	self:_armCooldown("waveImpact", now)
	if self._rand:NextNumber() > self:_chance() then
		return
	end
	self:_play("waveImpact", site.x, h + 0.5, site.z, 0.95, 1)
end

function StormFoley:_evalPlayer(site, lp, now, waveNow)
	local wcfg = Config.Wave
	local crestMin = (wcfg.WaveCrestPlayerBase or 6) * self.Preset.waveScale
	local slopeMin = (wcfg.WaveSlopeThreshold or 0.24) * (wcfg.PlayerSlopeMultiplier or 1.1)
	site.x = lp.X
	site.z = lp.Z
	-- When ShipAudioController is active, server bow/hull impact events already
	-- drive wave impact audio on the ship; skip the listener-position duplicate.
	if Config.resolveBoatOwner("playerWaveImpact", Workspace:GetAttribute("ShipAudioActive") == true) ~= "stormFoley" then
		return
	end
	local h, steep = self:_sampleWave(lp.X, lp.Z, waveNow)
	if h == nil then
		return
	end
	self._lastCrest = h
	self._lastSlope = steep
	if h <= crestMin * (wcfg.RearmFraction or 0.55) then
		site.armed = true
	end
	if not site.armed or h < crestMin or steep < slopeMin then
		return
	end
	if not self:_ready("waveImpact", now) then
		return
	end
	site.armed = false
	self:_armCooldown("waveImpact", now)
	if self._rand:NextNumber() > self:_chance() then
		return
	end
	local dir = self.WindDir
	self:_play("waveImpact", lp.X + dir.X * 3, h + 0.4, lp.Z + dir.Z * 3, 0.82, 1)
end

function StormFoley:_updateWaves(now)
	local lp = self.ListenerPos
	if self.SurfaceHeight == nil or lp == nil then
		return
	end
	local wcfg = Config.Wave
	local waveNow = self._waveNow
	local sites = self._sites
	local range = wcfg.FormationRange or 150
	local bestSite, bestSq = nil, range * range
	for i = 1, #sites do
		local site = sites[i]
		local dx = site.x - lp.X
		local dz = site.z - lp.Z
		local dSq = dx * dx + dz * dz
		if dSq <= bestSq then
			bestSq = dSq
			bestSite = site
		end
	end
	if bestSite ~= nil then
		self:_evalFormation(bestSite, now, waveNow)
	end
	local shore = self._shoreSite
	if shore ~= nil then
		local dx = shore.x - lp.X
		local dz = shore.z - lp.Z
		local shoreRange = wcfg.ShoreRange or 170
		if dx * dx + dz * dz <= shoreRange * shoreRange then
			self:_evalShore(shore, now, waveNow)
		end
	end
	local playerSite = self._playerSite
	if playerSite ~= nil then
		self:_evalPlayer(playerSite, lp, now, waveNow)
	end
end

-- ===========================================================================
-- Typed ocean surface event dispatch + quiet rain pulses (~9 Hz tick)
-- ===========================================================================

function StormFoley:_eventEnv()
	return {
		indoor = self.IndoorFactor or 0,
		underwater = self.UnderwaterMix or 0,
		rain = self.RainExposure or 0,
		pressure = self.Pressure or 0,
	}
end

function StormFoley:_drainOceanEvents(now)
	local queue = self._eventQueue
	if queue == nil or queue.count <= 0 then
		return 0
	end
	local limit = (Config.OceanEvents and Config.OceanEvents.MaxDrainPerTick) or 4
	return queue:drain(limit, function(event)
		self:_dispatchOceanEvent(event, now)
	end)
end

function StormFoley:_dispatchOceanEvent(event, now)
	local stats = self._stats.events
	local kind = event.Kind
	local mapping = Config.resolveOceanEvent(kind)
	if mapping == nil or mapping.Skip then
		stats.skipped += 1
		self._lastSkippedEventKind = if mapping ~= nil then (mapping.Reason or "skip") else "unknown-kind"
		return false
	end
	if mapping.Ownership ~= nil then
		local shipActive = Workspace:GetAttribute("ShipAudioActive") == true
		if Config.resolveBoatOwner(mapping.Ownership, shipActive) ~= "stormFoley" then
			stats.skipped += 1
			self._lastSkippedEventKind = "ownership:" .. tostring(mapping.Ownership)
			return false
		end
	end
	if self._eventThrottle ~= nil then
		local accepted = self._eventThrottle:accept(event, now)
		if not accepted then
			stats.throttled += 1
			self._lastSkippedEventKind = "throttle"
			return false
		end
	end
	local category = mapping.Category
	if category == nil or Config.Categories[category] == nil then
		stats.skipped += 1
		self._lastSkippedEventKind = "no-category"
		return false
	end
	if not self:_ready(category, now) then
		stats.throttled += 1
		self._lastSkippedEventKind = "category-cooldown"
		return false
	end
	self:_armCooldown(category, now)
	local chance = self:_chance()
	if chance < 1 and self._rand:NextNumber() > chance then
		stats.skipped += 1
		self._lastSkippedEventKind = "chance"
		return false
	end
	local env = self:_eventEnv()
	local gain = Config.computeEventGain(kind, event, env)
	local pitch = Config.computeEventPitch(kind, event, env)
	local pos = event.Position
	local normal = event.Normal
	local played = self:_play(
		category,
		pos.X + normal.X * 0.35,
		pos.Y + normal.Y * 0.35,
		pos.Z + normal.Z * 0.35,
		gain,
		pitch
	)
	if played then
		stats.dispatched += 1
	else
		stats.skipped += 1
		self._lastSkippedEventKind = "pool-or-missing"
	end
	return played
end

-- Quiet diffuse rain tick from accumulated rain exposure. Uses the existing
-- deckRain category/assets; sparse by construction (never one tick per drop).
function StormFoley:_updateRain(now, dt)
	local acc = self._rainAccumulator
	if not self.Supported or acc == nil then
		return
	end
	local cfg = Config.OceanEvents and Config.OceanEvents.Rain or {}
	local intensity = self.RainIntensity or 0
	if intensity < (cfg.MinIntensity or 0.15) then
		return
	end
	local pulses = acc:update(dt, intensity)
	if pulses <= 0 then
		return
	end
	if self.Underwater or (self.IndoorFactor or 0) >= (cfg.InteriorCut or 0.8) then
		return
	end
	if now - (self._lastRainPulseAt or -1e9) < (cfg.MinGap or 0.65) then
		return
	end
	local mapping = Config.resolveOceanEvent("RainImpact")
	if mapping == nil or mapping.Skip or mapping.Category == nil then
		return
	end
	local category = mapping.Category
	if Config.Categories[category] == nil then
		return
	end
	local lp = self.ListenerPos
	if lp == nil then
		return
	end
	local angle = self._rand:NextNumber(0, math.pi * 2)
	local radius = lerp(cfg.RadiusMin or 5, cfg.RadiusMax or 16, self._rand:NextNumber(0, 1))
	local x = lp.X + math.cos(angle) * radius
	local z = lp.Z + math.sin(angle) * radius
	self._lastRainPulseAt = now
	local pseudoEvent = {
		Kind = "RainImpact",
		Energy = clamp(intensity / 1.7, 0, 1),
		Breaking = 0,
		Compression = 0,
	}
	local env = self:_eventEnv()
	local gain = Config.computeEventGain("RainImpact", pseudoEvent, env)
	local pitch = Config.computeEventPitch("RainImpact", pseudoEvent, env)
	if self:_play(category, x, lp.Y - 1.0, z, gain, pitch) then
		self._stats.events.dispatched += 1
	end
end

-- ===========================================================================
-- Pool playback
-- ===========================================================================

function StormFoley:_categoryPool(catName)
	local pool = self._pools[catName]
	if pool ~= nil then
		return pool
	end
	local cat = Config.Categories[catName]
	local primary, fallback = {}, {}
	if cat ~= nil then
		for _, key in ipairs(cat.keys or {}) do
			local asset = self.Assets[key]
			if asset ~= nil then
				primary[#primary + 1] = { id = asset.id, gain = asset.gain }
			end
		end
		for _, key in ipairs(cat.fallbackKeys or {}) do
			local asset = self.Assets[key]
			if asset ~= nil then
				fallback[#fallback + 1] = { id = asset.id, gain = asset.gain * (cat.fallbackGain or 1) }
			end
		end
	end
	pool = { primary = primary, fallback = fallback, order = {}, cursor = 0, last = 0, count = -1 }
	self._pools[catName] = pool
	return pool
end

-- No-repeat bag: shuffled order, never repeats the last key across bag refills.
function StormFoley:_drawAsset(catName)
	local pool = self:_categoryPool(catName)
	local list = pool.primary
	local usedFallback = false
	if #list == 0 then
		list = pool.fallback
		usedFallback = true
	end
	local count = #list
	if count == 0 then
		return nil, false
	end
	if pool.count ~= count or pool.cursor >= count then
		if pool.count ~= count then
			pool.order = {}
			for i = 1, count do
				pool.order[i] = i
			end
		end
		for i = count, 2, -1 do
			local j = self._rand:NextInteger(1, i)
			pool.order[i], pool.order[j] = pool.order[j], pool.order[i]
		end
		if count > 1 and pool.order[1] == pool.last then
			pool.order[1], pool.order[2] = pool.order[2], pool.order[1]
		end
		pool.cursor = 0
		pool.count = count
	end
	pool.cursor += 1
	local idx = pool.order[pool.cursor]
	pool.last = idx
	return list[idx], usedFallback
end

function StormFoley:_acquireSlot()
	local pool = self._pool
	local best, bestTime = nil, math.huge
	for i = 1, #pool do
		local slot = pool[i]
		if not slot.active and slot.lastUsed < bestTime then
			best = slot
			bestTime = slot.lastUsed
		end
	end
	return best
end

function StormFoley:_releaseSlot(slot)
	if slot == nil or not slot.active then
		return
	end
	slot.active = false
	self._activeCount = math.max(0, self._activeCount - 1)
	local catName = slot.category
	if catName ~= nil then
		self._catActive[catName] = math.max(0, (self._catActive[catName] or 1) - 1)
	end
	slot.category = nil
	pcall(function()
		slot.player:Stop()
	end)
end

function StormFoley:_play(catName, x, y, z, gainScale, pitchScale)
	if not self.Supported or self.Destroyed then
		return false
	end
	local cat = Config.Categories[catName]
	if cat == nil then
		return false
	end
	local preset = self.Preset
	local maxConcurrent = math.min(#self._pool, preset.maxConcurrent or #self._pool)
	if self._activeCount >= maxConcurrent or (self._catActive[catName] or 0) >= (cat.concurrency or 1) then
		self._stats.rejected += 1
		return false
	end
	local asset, usedFallback = self:_drawAsset(catName)
	if asset == nil then
		self._stats.missing += 1
		return false
	end
	local slot = self:_acquireSlot()
	if slot == nil then
		self._stats.rejected += 1
		return false
	end

	-- Duplicate guard: never stack two wave/water impacts or two creak/rigging
	-- samples from adjacent sites/ticks (StormAudio / ShipAudio own the beds).
	local playNow = os.clock()
	local isWater = catName == "waveImpact" or catName == "rockImpact"
	if isWater and playNow - (self._lastWaterAt or 0) < 0.18 then
		self._stats.rejected += 1
		return false
	end
	local dupWindow = if catName == "hullCreak" then 0.30 elseif catName == "rigging" then 0.28 elseif isWater then 0.20 else 0
	local lastPlay = self._lastPlayAt[catName]
	if dupWindow > 0 and lastPlay ~= nil and playNow - lastPlay < dupWindow then
		self._stats.rejected += 1
		return false
	end
	self._lastPlayAt[catName] = playNow
	if isWater then
		self._lastWaterAt = playNow
	end

	local rng = self._rand
	local vol = (cat.volume or 1) * (preset.gain or 1) * asset.gain
	if usedFallback then
		vol *= cat.fallbackVolume or 1
	end
	vol = clamp(vol * (gainScale or 1) * rng:NextNumber(cat.volumeVar[1], cat.volumeVar[2]), 0, 2)
	local pitch = rng:NextNumber(cat.pitchVar[1], cat.pitchVar[2]) * (pitchScale or 1)
	if usedFallback then
		pitch *= cat.fallbackPitch or 1
	end
	pitch = clamp(pitch, 0.5, 2)

	slot.part.CFrame = CFrame.new(x, y, z)
	if slot.curve ~= cat.curve then
		local curve = Config.Curves[cat.curve]
		if curve ~= nil then
			pcall(function()
				slot.emitter:SetDistanceAttenuation(curve)
			end)
		end
		slot.curve = cat.curve
	end

	pcall(function()
		slot.player:Stop()
	end)
	if slot.assetId ~= asset.id then
		if not safeSet(slot.player, "Asset", asset.id) then
			self._stats.rejected += 1
			return false
		end
		slot.assetId = asset.id
	end
	safeSet(slot.player, "Looping", false)
	safeSet(slot.player, "PlaybackSpeed", pitch)
	safeSet(slot.player, "Volume", vol)
	safeSet(slot.player, "TimePosition", 0)
	if not pcall(function()
		slot.player:Play()
	end) then
		self._stats.rejected += 1
		return false
	end

	local now = os.clock()
	local len = 0
	local okLen, length = pcall(function()
		return slot.player.TimeLength
	end)
	if okLen and type(length) == "number" and length > 0.05 then
		len = length
	end
	slot.active = true
	slot.category = catName
	slot.startedAt = now
	slot.lastUsed = now
	slot.pitch = pitch
	slot.timeout = if len > 0 then clamp(len / pitch + 0.3, 0.3, 20) else (cat.maxDuration or 7)
	self._activeCount += 1
	self._catActive[catName] = (self._catActive[catName] or 0) + 1
	self._stats.played += 1
	self._stats.byCategory[catName] = (self._stats.byCategory[catName] or 0) + 1
	if cat.duck ~= nil and cat.duck > 0 then
		self:requestDuck(cat.duck, Config.Duck.Hold)
	end
	return true
end

function StormFoley:_reapPool(now)
	local pool = self._pool
	for i = 1, #pool do
		local slot = pool[i]
		if slot.active then
			if now - slot.startedAt >= slot.timeout then
				self:_releaseSlot(slot)
			else
				local okLen, length = pcall(function()
					return slot.player.TimeLength
				end)
				if okLen and type(length) == "number" and length > 0.05 then
					slot.timeout = clamp(length / math.max(slot.pitch or 1, 0.5) + 0.3, 0.3, 20)
				end
			end
		end
	end
end

-- ===========================================================================
-- Debug attributes (PoolDebug folder written by StormOceanClient)
-- ===========================================================================

function StormFoley:_publishDebug()
	local dbg = Workspace:FindFirstChild(Config.Attributes.DebugFolder)
	if dbg == nil then
		return
	end
	local round2 = function(v)
		return math.floor(v * 100 + 0.5) / 100
	end
	pcall(function()
		dbg:SetAttribute("FoleySupported", self.Supported)
		dbg:SetAttribute("FoleyActive", self._activeCount)
		dbg:SetAttribute("FoleyPlayed", self._stats.played)
		dbg:SetAttribute("FoleyRejected", self._stats.rejected)
		dbg:SetAttribute("FoleyMissing", self._stats.missing)
		dbg:SetAttribute("FoleyPreset", self.PresetName)
		dbg:SetAttribute("FoleyIndoor", round2(self.IndoorFactor))
		dbg:SetAttribute("FoleyZone", if type(self.RoomName) == "string" then self.RoomName else "")
		dbg:SetAttribute("FoleyGust", round2(self.Gust))
		dbg:SetAttribute("FoleyDuck", round2(self.Duck))
		dbg:SetAttribute("FoleyCrest", math.floor((self._lastCrest or 0) * 10 + 0.5) / 10)
		dbg:SetAttribute("FoleySlope", round2(self._lastSlope or 0))
		dbg:SetAttribute("FoleyPool", self.PoolSize)
		local evStats = self._stats.events
		dbg:SetAttribute("FoleyEventsQueued", evStats.queued)
		dbg:SetAttribute("FoleyEventsDispatched", evStats.dispatched)
		dbg:SetAttribute("FoleyEventsDropped", evStats.dropped)
		dbg:SetAttribute("FoleyEventsThrottled", evStats.throttled)
		dbg:SetAttribute("FoleyEventQueue", if self._eventQueue ~= nil then self._eventQueue.count else 0)
		dbg:SetAttribute("FoleyRainPulses", if self._rainAccumulator ~= nil then self._rainAccumulator.TotalPulses else 0)
		dbg:SetAttribute("FoleyUnderwater", self.Underwater == true)
		dbg:SetAttribute("FoleyPressure", round2(self.Pressure or 0))
	end)
end

return StormFoley
