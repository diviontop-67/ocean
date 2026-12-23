--!nonstrict
--[[
	DecorativeVfxCuller — client-local distance manager for OPTIONAL decorative VFX.

	Only purely cosmetic emitters tagged "DistanceCullDecorativeVFX" are managed.
	Never tag gameplay-critical particles, the ocean renderer, ship physics,
	lightning/rain weather systems or sea-monster logic.

	Rules (guide Part XXVIII / 31.5):
	  * Update 4x per second (0.25 s interval), never per RenderStepped.
	  * Enable when distance < EnableDistance (default 500 studs).
	  * Disable when distance > DisableDistance (default 620 studs) — hysteresis
	    prevents rapid flicker around a single threshold.
	  * Restore the emitter's original Enabled value when it comes back in range;
	    restore everything on untag/removal/destroy.
	  * A tag may sit on an emitter itself or on a container (Model/Folder/BasePart);
	    containers register their descendant emitters/beams/trails.

	Usage:
		local Culler = require(ReplicatedStorage.OceanShared.DecorativeVfxCuller)
		local culler = Culler.new({ enableDistance = 500, disableDistance = 620 })
		culler:start()
		CollectionService:AddTag(someOptionalMistEmitter, "DistanceCullDecorativeVFX")
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TAG = "DistanceCullDecorativeVFX"
local EFFECT_CLASSES = {
	ParticleEmitter = true,
	Beam = true,
	Trail = true,
}

local DEFAULTS = {
	UpdateInterval = 0.25,
	EnableDistance = 500,
	DisableDistance = 620,
}

local DecorativeVfxCuller = {}
DecorativeVfxCuller.__index = DecorativeVfxCuller
DecorativeVfxCuller.Tag = TAG
DecorativeVfxCuller.DEFAULTS = DEFAULTS

local function isEffect(instance: Instance): boolean
	return EFFECT_CLASSES[instance.ClassName] == true
end

local function effectPosition(effect: Instance): Vector3?
	local parent = effect.Parent
	if parent == nil then
		return nil
	end
	if parent:IsA("Attachment") then
		return parent.WorldPosition
	end
	if parent:IsA("BasePart") then
		return parent.Position
	end
	if parent:IsA("Bone") then
		-- Bones rarely host decorative emitters directly; skip.
		return nil
	end
	-- Walk up a couple of levels to the nearest BasePart/Attachment.
	local ancestor = parent.Parent
	for _ = 1, 2 do
		if ancestor == nil then
			break
		end
		if ancestor:IsA("Attachment") then
			return ancestor.WorldPosition
		elseif ancestor:IsA("BasePart") then
			return ancestor.Position
		end
		ancestor = ancestor.Parent
	end
	return nil
end

function DecorativeVfxCuller.new(options: any?)
	local opts = options or {}
	local interval = tonumber(opts.updateInterval or opts.UpdateInterval) or DEFAULTS.UpdateInterval
	local enableDist = tonumber(opts.enableDistance or opts.EnableDistance) or DEFAULTS.EnableDistance
	local disableDist = tonumber(opts.disableDistance or opts.DisableDistance) or DEFAULTS.DisableDistance
	if disableDist <= enableDist then
		disableDist = enableDist + 120
	end

	local self = setmetatable({}, DecorativeVfxCuller)
	self.UpdateInterval = math.clamp(interval, 0.1, 2.0)
	self.EnableDistance = math.max(0, enableDist)
	self.DisableDistance = disableDist
	self.SquaredEnable = self.EnableDistance * self.EnableDistance
	self.SquaredDisable = self.DisableDistance * self.DisableDistance

	self._registered = {} -- [Instance] = originalEnabled:boolean
	self._culled = {} -- [Instance] = true while disabled by this manager
	self._taggedRoots = {} -- [Instance] = true
	self._connections = {}
	self._timer = 0
	self._running = false
	self._destroyed = false
	self._updates = 0
	self._disabledCount = 0
	self._lastUpdateMs = 0
	self._lastUpdateAt = 0

	return self
end

function DecorativeVfxCuller:_registerEffect(effect: Instance, originalEnabled: boolean?): ()
	if self._destroyed or not isEffect(effect) then
		return
	end
	if self._registered[effect] == nil then
		local enabled = originalEnabled
		if enabled == nil then
			local ok, value = pcall(function()
				return (effect :: any).Enabled
			end)
			enabled = if ok and type(value) == "boolean" then value else true
		end
		self._registered[effect] = enabled == true
		self._culled[effect] = false
	end
end

function DecorativeVfxCuller:_unregisterEffect(effect: Instance): ()
	local original = self._registered[effect]
	if original == nil then
		return
	end
	if self._culled[effect] == true then
		pcall(function()
			(effect :: any).Enabled = original
		end)
	end
	self._registered[effect] = nil
	self._culled[effect] = nil
end

function DecorativeVfxCuller:register(instance: Instance): ()
	if self._destroyed or instance == nil then
		return
	end
	if isEffect(instance) then
		self:_registerEffect(instance)
		return
	end
	-- Container tag: register descendant optional emitters/beams/trails.
	if instance:IsA("Folder") or instance:IsA("Model") or instance:IsA("BasePart") or instance:IsA("Attachment") then
		self._taggedRoots[instance] = true
		for _, desc in ipairs(instance:GetDescendants()) do
			if isEffect(desc) then
				self:_registerEffect(desc)
			end
		end
	end
end

function DecorativeVfxCuller:unregister(instance: Instance): ()
	if instance == nil then
		return
	end
	if isEffect(instance) then
		self:_unregisterEffect(instance)
		return
	end
	self._taggedRoots[instance] = nil
	for _, desc in ipairs(instance:GetDescendants()) do
		if isEffect(desc) then
			self:_unregisterEffect(desc)
		end
	end
end

function DecorativeVfxCuller:_onTagAdded(instance: Instance): ()
	self:register(instance)
end

function DecorativeVfxCuller:_onTagRemoved(instance: Instance): ()
	self:unregister(instance)
end

function DecorativeVfxCuller:update(force: boolean?): ()
	if self._destroyed then
		return
	end
	if not force and self._timer < self.UpdateInterval then
		return
	end
	self._timer = 0
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local camPos = camera.CFrame.Position
	local started = os.clock()
	local disabled = 0

	for effect, originalEnabled in pairs(self._registered) do
		if not effect:IsDescendantOf(Workspace) then
			self._registered[effect] = nil
			self._culled[effect] = nil
			continue
		end
		local pos = effectPosition(effect)
		if pos == nil then
			continue
		end
		local dx = pos.X - camPos.X
		local dy = pos.Y - camPos.Y
		local dz = pos.Z - camPos.Z
		local distSq = dx * dx + dy * dy + dz * dz
		local culled = self._culled[effect] == true
		if distSq > self.SquaredDisable then
			if not culled then
				pcall(function()
					(effect :: any).Enabled = false
				end)
				self._culled[effect] = true
				culled = true
			end
		elseif distSq < self.SquaredEnable then
			if culled then
				pcall(function()
					(effect :: any).Enabled = originalEnabled
				end)
				self._culled[effect] = false
				culled = false
			end
		end
		if culled then
			disabled += 1
		end
	end

	self._disabledCount = disabled
	self._updates += 1
	self._lastUpdateAt = Workspace:GetServerTimeNow()
	self._lastUpdateMs = (os.clock() - started) * 1000
end

function DecorativeVfxCuller:start(): any
	if self._destroyed or self._running then
		return self
	end
	self._running = true

	-- Register anything already tagged.
	for _, instance in ipairs(CollectionService:GetTagged(TAG)) do
		self:register(instance)
	end
	table.insert(self._connections, CollectionService:GetInstanceAddedSignal(TAG):Connect(function(instance)
		self:_onTagAdded(instance)
	end))
	table.insert(self._connections, CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance)
		self:_onTagRemoved(instance)
	end))

	self._heartbeat = RunService.Heartbeat:Connect(function(dt: number)
		if not self._running or self._destroyed then
			return
		end
		self._timer += dt
		if self._timer < self.UpdateInterval then
			return
		end
		self:update(true)
	end)
	self:update(true)
	return self
end

function DecorativeVfxCuller:stop(): ()
	if self._heartbeat ~= nil then
		self._heartbeat:Disconnect()
		self._heartbeat = nil
	end
	self._running = false
	for _, conn in ipairs(self._connections) do
		conn:Disconnect()
	end
	table.clear(self._connections)
	-- Restore every managed effect to its original Enabled state.
	for effect, originalEnabled in pairs(self._registered) do
		if self._culled[effect] == true then
			pcall(function()
				(effect :: any).Enabled = originalEnabled
			end)
		end
		self._culled[effect] = false
	end
	self._disabledCount = 0
end

function DecorativeVfxCuller:destroy(): ()
	if self._destroyed then
		return
	end
	self:stop()
	self._destroyed = true
	table.clear(self._registered)
	table.clear(self._culled)
	table.clear(self._taggedRoots)
end

function DecorativeVfxCuller:getStats(): { [string]: any }
	local tracked = 0
	for _ in pairs(self._registered) do
		tracked += 1
	end
	return {
		tracked = tracked,
		culled = self._disabledCount,
		updates = self._updates,
		lastUpdateMs = self._lastUpdateMs,
		lastUpdateAt = self._lastUpdateAt,
		enableDistance = self.EnableDistance,
		disableDistance = self.DisableDistance,
		updateInterval = self.UpdateInterval,
		running = self._running,
	}
end

return DecorativeVfxCuller
