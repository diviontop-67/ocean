--!nonstrict
--[[
ShipAudioController - intro / sailing audio beds and one-shots.

Sounds are created inside SoundService (non-spatial) and destroyed on stop().
Asset IDs (from _asset_ids_ship_audio.json):
  CaveAmbience   129482638543834  loop, volume 0.55
  WaterfallRoar  73608289157591   loop, volume 0.05..0.85 by gate distance
  Crossing       119248403062472  one-shot
  BowSplash      89525993224886   one-shot
  HullWash       135132849309799  one-shot
  Creak1/2       92978440202351 / 132568377484653
  Rigging        105123656207763
  WaveImpact1/2/3 106679641127094 / 125013212639986 / 85029127238101

Inside cave: cave ambience + waterfall roar.  Bow crossing plays bow splash +
crossing.  Stern clear fades cave ambience / waterfall over 1.5 s and plays
hull wash.  No storm beds are created here (StormWeather owns them).

API: new(opts) / start() / stop() / setIntroState(state) /
     setGateDistance(d) / playEvent(name)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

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
	WaveImpact1 = "rbxassetid://106679641127094",
	WaveImpact2 = "rbxassetid://125013212639986",
	WaveImpact3 = "rbxassetid://85029127238101",
}
ShipAudioController.AssetIds = ASSET_IDS

local CAVE_VOLUME = 0.55
local WATERFALL_MIN = 0.05
local WATERFALL_MAX = 0.85
local WATERFALL_NEAR = 20
local WATERFALL_FAR = 150
local STERN_FADE_DURATION = 1.5

local ONE_SHOT_NAMES = {
	"Crossing",
	"BowSplash",
	"HullWash",
	"Creak1",
	"Creak2",
	"Rigging",
	"WaveImpact1",
	"WaveImpact2",
	"WaveImpact3",
}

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
}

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
	self.sounds = {}
	self.cooldowns = {}
	self.conn = nil
	self.fade = nil
	self.fadedOut = false
	self.ambientTimer = 4.0
	return self
end

function ShipAudioController:_makeSound(name, assetId, looped)
	local sound = Instance.new("Sound")
	sound.Name = "ShipAudio_" .. name
	sound.SoundId = assetId
	sound.Looped = looped
	sound.Volume = 0
	sound.PlaybackSpeed = 1
	sound.Parent = SoundService
	self.sounds[name] = sound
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

function ShipAudioController:_playResolved(name, volume)
	local sound = self.sounds[name]
	if sound == nil then
		return
	end
	local now = os.clock()
	local cooldown = 0.18
	if name == "Creak1" or name == "Creak2" then
		cooldown = 2.0
	elseif name == "Rigging" then
		cooldown = 1.5
	elseif name == "Crossing" or name == "HullWash" then
		cooldown = 0.5
	elseif name == "BowSplash" then
		cooldown = 0.25
	end
	local last = self.cooldowns[name]
	if last ~= nil and now - last < cooldown then
		return
	end
	self.cooldowns[name] = now
	pcall(function()
		sound.TimePosition = 0
		sound.Volume = math.clamp((volume or 0.8) * self.sfxVolume, 0, 3)
		sound:Play()
	end)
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

function ShipAudioController:start()
	if self.started then
		return
	end
	self.started = true
	self.sfxVolume = self:_readMasterVolume()

	self:_makeSound("CaveAmbience", ASSET_IDS.CaveAmbience, true)
	self:_makeSound("WaterfallRoar", ASSET_IDS.WaterfallRoar, true)
	for _, name in ipairs(ONE_SHOT_NAMES) do
		self:_makeSound(name, ASSET_IDS[name], false)
	end

	local cave = self.sounds.CaveAmbience
	local fall = self.sounds.WaterfallRoar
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
	self.fadedOut = false
	self.fade = nil
	self.ambientTimer = 4.0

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
	local cave = self.sounds.CaveAmbience
	local fall = self.sounds.WaterfallRoar

	if self.fade ~= nil then
		local elapsed = os.clock() - self.fade.start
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
		end
		return
	end

	if not self.fadedOut then
		if fall ~= nil then
			pcall(function()
				fall.Volume = self:_waterfallTargetVolume() * self.sfxVolume
			end)
		end
		if cave ~= nil and not cave.IsPlaying then
			pcall(function()
				cave.Volume = CAVE_VOLUME * self.sfxVolume
				cave:Play()
			end)
		end
		if fall ~= nil and not fall.IsPlaying then
			pcall(function()
				fall:Play()
			end)
		end
	end

	-- Sparse creaks / rigging while sailing in the open storm.
	if self.state == "NormalSailing" then
		self.ambientTimer -= dt
		if self.ambientTimer <= 0 then
			self.ambientTimer = 6.5 + math.random() * 4.0
			local roll = math.random()
			if roll < 0.45 then
				self:_playResolved(self:_randomOf({ "Creak1", "Creak2" }), 0.4)
			elseif roll < 0.75 then
				self:_playResolved("Rigging", 0.35)
			end
		end
	end
end

function ShipAudioController:setIntroState(state)
	if type(state) ~= "string" then
		return
	end
	self.state = state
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
	end
end

function ShipAudioController:setGateDistance(distance)
	local d = tonumber(distance)
	if d == nil or d ~= d then
		return
	end
	self.gateDistance = math.max(0, d)
end

function ShipAudioController:playEvent(name)
	if type(name) ~= "string" then
		return
	end
	if not self.started then
		-- Remember nothing for one-shots before start; state handles beds.
		return
	end
	local entry = EVENT_MAP[name]
	if entry == nil then
		return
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
		elseif resolved == "Rigging" then
			self:_playResolved("Rigging", 0.4)
		end
	end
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
	self.cooldowns = {}
end

return ShipAudioController
