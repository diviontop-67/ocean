--!nonstrict
--[[
OceanStateProvider - single server-owned canonical wave state identity.

Owns the one server StormWaveSet used by StormOceanServer verification and
ShipSystemServer buoyancy/sailing. Publishes immutable identity attributes
(OceanWaveSeed, OceanWaveEpoch, OceanConfigVersion, OceanPresetRevision,
StormOceanPresetName) so late joiners reconstruct the same wave packet
envelope / component bank from the canonical epoch instead of a local join
time. Does not own weather stages, wind, rendering or gameplay.
]]

local OceanStateProvider = {}
OceanStateProvider.__index = OceanStateProvider

local defaultInstance = nil

local function resolveDeps(opts)
	opts = opts or {}
	local deps = {
		OceanWaves = opts.oceanWaves,
		Config = opts.config,
		StormWaveSet = opts.stormWaveSet,
		Workspace = opts.workspace,
	}
	if deps.Workspace == nil and game ~= nil then
		local ok, ws = pcall(function()
			return game:GetService("Workspace")
		end)
		if ok then
			deps.Workspace = ws
		end
	end
	if deps.OceanWaves == nil or deps.Config == nil or deps.StormWaveSet == nil then
		local ReplicatedStorage = if game ~= nil then game:GetService("ReplicatedStorage") else nil
		local shared = ReplicatedStorage ~= nil and ReplicatedStorage:FindFirstChild("OceanShared") or nil
		if shared ~= nil then
			deps.OceanWaves = deps.OceanWaves or require(shared:WaitForChild("OceanWaves", 10))
			deps.Config = deps.Config or require(shared:WaitForChild("StormOceanConfig", 10))
			deps.StormWaveSet = deps.StormWaveSet or require(shared:WaitForChild("StormWaveSet", 10))
		end
	end
	return deps
end

function OceanStateProvider.new(opts: any?)
	opts = if type(opts) == "table" then opts else {}
	local deps = resolveDeps(opts)
	if deps.OceanWaves == nil or deps.Config == nil or deps.StormWaveSet == nil or deps.Workspace == nil then
		return nil, "OceanStateProvider dependencies unavailable"
	end
	local self = setmetatable({}, OceanStateProvider)
	self.OceanWaves = deps.OceanWaves
	self.Config = deps.Config
	self.StormWaveSet = deps.StormWaveSet
	self.Workspace = deps.Workspace
	self.Seed = tonumber(opts.seed) or tonumber(self.Config.Seed) or 74021
	local epoch = tonumber(opts.epoch)
	if epoch == nil or epoch ~= epoch or epoch == math.huge or epoch == -math.huge then
		local ok, serverNow = pcall(function()
			return self.Workspace:GetServerTimeNow()
		end)
		epoch = if ok and type(serverNow) == "number" and serverNow == serverNow then serverNow else 0
	end
	self.Epoch = epoch
	self.ConfigVersion = tonumber(opts.configVersion) or 1
	local preset = tostring(opts.preset or self.Config.WavePreset or "stormy")
	self.PresetRevision = 0
	self.Preset = preset
	self.WaveSet = nil
	self.WaveBankHash = ""
	self:_buildPreset(preset)
	self:_publish()
	return self, nil
end

function OceanStateProvider.getDefault(opts: any?)
	if defaultInstance ~= nil then
		return defaultInstance, nil
	end
	local instance, err = OceanStateProvider.new(opts)
	if instance ~= nil then
		defaultInstance = instance
	end
	return instance, err
end

function OceanStateProvider.resetDefault()
	defaultInstance = nil
end

function OceanStateProvider:getIdentity(): any
	return {
		ConfigVersion = self.ConfigVersion,
		Seed = self.Seed,
		Epoch = self.Epoch,
		Preset = self.Preset,
		PresetRevision = self.PresetRevision,
	}
end

function OceanStateProvider:getWaveSet(): any
	return self.WaveSet
end

function OceanStateProvider:getPreset(): string
	return self.Preset
end

function OceanStateProvider:getBankHash(): string
	return self.WaveBankHash
end

local function computeBankHash(waveSet: any): string
	if waveSet == nil or type(waveSet._waves) ~= "table" then
		return "empty"
	end
	local parts = {}
	for i, w in ipairs(waveSet._waves) do
		parts[#parts + 1] = string.format(
			"%s:%.4f:%.5f:%.5f:%.5f:%.3f",
			tostring(w.Key or i),
			tonumber(w.wavelength) or 0,
			tonumber(w.amplitude) or 0,
			tonumber(w.directionX) or 0,
			tonumber(w.directionZ) or 0,
			tonumber(w.phase) or 0
		)
	end
	local identity = string.format("seed=%s;epoch=%.4f;preset=%s;rev=%d;",
		tostring(waveSet.seed or ""),
		tonumber(waveSet.referenceTime) or 0,
		tostring(waveSet.presetName or ""),
		tonumber(waveSet.presetRevision) or 0)
	return identity .. table.concat(parts, "|")
end

function OceanStateProvider:_buildPreset(presetName: string): boolean
	local cfg = self.Config
	local overrides = cfg.PresetOverrides
	if type(overrides) ~= "table" or type(overrides[presetName]) ~= "table" then
		return false
	end
	local ok, result = pcall(self.StormWaveSet.create, self.OceanWaves, cfg, presetName, {
		referenceTime = self.Epoch,
		seed = self.Seed,
		configVersion = self.ConfigVersion,
		presetRevision = self.PresetRevision,
	})
	if not ok or result == nil then
		warn("[OceanStateProvider] StormWaveSet.create failed: " .. tostring(result))
		return false
	end
	result.seed = self.Seed
	result.referenceTime = self.Epoch
	result.epoch = self.Epoch
	result.presetName = presetName
	result.presetRevision = self.PresetRevision
	result.configVersion = self.ConfigVersion
	self.WaveSet = result
	self.WaveBankHash = computeBankHash(result)
	return true
end

function OceanStateProvider:_publish()
	local ws = self.Workspace
	if ws == nil then
		return
	end
	pcall(function()
		ws:SetAttribute("OceanWaveSeed", self.Seed)
		ws:SetAttribute("OceanWaveEpoch", self.Epoch)
		ws:SetAttribute("OceanConfigVersion", self.ConfigVersion)
		ws:SetAttribute("OceanPresetRevision", self.PresetRevision)
		ws:SetAttribute("StormOceanPresetName", self.Preset)
	end)
	local dbg = ws:FindFirstChild("PoolDebug")
	if dbg ~= nil then
		pcall(function()
			dbg:SetAttribute("OceanWaveSeed", self.Seed)
			dbg:SetAttribute("OceanWaveEpoch", self.Epoch)
			dbg:SetAttribute("OceanConfigVersion", self.ConfigVersion)
			dbg:SetAttribute("OceanPresetRevision", self.PresetRevision)
			dbg:SetAttribute("OceanWaveBankHash", self.WaveBankHash)
		end)
	end
end

--- Server-only preset change. Rebuilds the canonical wave set with the same
--- seed/epoch so the packet envelope anchor stays deterministic, bumps the
--- preset revision, and publishes the new identity. Returns false for unknown
--- presets or same preset.
function OceanStateProvider:setPreset(presetName: string): boolean
	if type(presetName) ~= "string" or presetName == self.Preset then
		return false
	end
	local cfg = self.Config
	if type(cfg.PresetOverrides) ~= "table" or cfg.PresetOverrides[presetName] == nil then
		return false
	end
	local previousPreset = self.Preset
	self.Preset = presetName
	self.PresetRevision += 1
	if not self:_buildPreset(presetName) then
		self.Preset = previousPreset
		self.PresetRevision -= 1
		self:_buildPreset(previousPreset)
		self:_publish()
		return false
	end
	self:_publish()
	return true
end

return OceanStateProvider
