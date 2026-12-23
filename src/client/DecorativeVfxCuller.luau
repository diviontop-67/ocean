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
	  * Tagged containers listen to DescendantAdded/DescendantRemoving so effects
	    added later are tracked and effects that leave/destroy are restored and
	    unregistered immediately. All listeners are disconnected on
	    unregister/stop/destroy.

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
	return instance ~= nil and EFFECT_CLASSES[instance.ClassName] == true
end

local function isContainer(instance: Instance): boolean
	return instance ~= nil and (
		instance:IsA("Folder")
		or instance:IsA("Model")
		or instance:IsA("BasePart")
		or instance:IsA("Attachment")
	)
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
	self._owners = {} -- [Instance] = { [ownerKey] = true } tagged root/effect owners
	self._taggedRoots = {} -- [Instance] = { effects = { [Instance] = true }, connections = { RBXScriptConnection } }
	self._direct = {} -- [Instance] = { conn = RBXScriptConnection? } directly tagged emitter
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

function DecorativeVfxCuller:_registerEffect(effect: Instance, owner: Instance): ()
	if self._destroyed or not isEffect(effect) then
		return
	end
	local owners = self._owners[effect]
	if owners == nil then
		local ok, value = pcall(function()
			return (effect :: any).Enabled
		end)
		local enabled = if ok and type(value) == "boolean" then value else true
		self._registered[effect] = enabled
		self._culled[effect] = false
		owners = {}
		self._owners[effect] = owners
	end
	owners[owner] = true
end

function DecorativeVfxCuller:_unregisterEffect(effect: Instance, owner: Instance?): ()
	local owners = self._owners[effect]
	if owners == nil then
		return
	end
	if owner ~= nil then
		owners[owner] = nil
		if next(owners) ~= nil then
			return
		end
	end
	if self._culled[effect] == true then
		local original = self._registered[effect]
		if original ~= nil then
			pcall(function()
				(effect :: any).Enabled = original
			end)
		end
	end
	self._owners[effect] = nil
	self._registered[effect] = nil
	self._culled[effect] = nil
	-- Force-release: drop stale container references too.
	for _, entry in pairs(self._taggedRoots) do
		entry.effects[effect] = nil
	end
end

function DecorativeVfxCuller:_rootTrackEffect(root: Instance, entry: any, effect: Instance): ()
	if self._destroyed or not isEffect(effect) then
		return
	end
	entry.effects[effect] = true
	self:_registerEffect(effect, root)
end

function DecorativeVfxCuller:_attachRoot(root: Instance): ()
	if self._destroyed or self._taggedRoots[root] ~= nil then
		return
	end
	local entry = {
		effects = {},
		connections = {},
	}
	self._taggedRoots[root] = entry

	for _, desc in ipairs(root:GetDescendants()) do
		if isEffect(desc) then
			self:_rootTrackEffect(root, entry, desc)
		end
	end

	table.insert(entry.connections, root.DescendantAdded:Connect(function(desc: Instance)
		self:_onDescendantAdded(root, desc)
	end))
	table.insert(entry.connections, root.DescendantRemoving:Connect(function(desc: Instance)
		self:_onDescendantRemoving(root, desc)
	end))
	table.insert(entry.connections, root.AncestryChanged:Connect(function()
		if self._destroyed then
			return
		end
		-- Root destroyed or detached: disconnect listeners and restore effects.
		if root.Parent == nil then
			self:unregister(root)
		end
	end))
end

function DecorativeVfxCuller:_detachRoot(root: Instance): any?
	local entry = self._taggedRoots[root]
	if entry == nil then
		return nil
	end
	self._taggedRoots[root] = nil
	for _, conn in ipairs(entry.connections) do
		conn:Disconnect()
	end
	table.clear(entry.connections)
	for effect in pairs(entry.effects) do
		self:_unregisterEffect(effect, root)
	end
	table.clear(entry.effects)
	return entry
end

function DecorativeVfxCuller:_onDescendantAdded(root: Instance, desc: Instance): ()
	local entry = self._taggedRoots[root]
	if entry == nil or self._destroyed then
		return
	end
	if isEffect(desc) then
		if not entry.effects[desc] then
			self:_rootTrackEffect(root, entry, desc)
		end
		return
	end
	if isContainer(desc) then
		-- DescendantAdded also fires for the container's children; the owner
		-- map makes duplicate registration harmless.
		for _, sub in ipairs(desc:GetDescendants()) do
			if isEffect(sub) and not entry.effects[sub] then
				self:_rootTrackEffect(root, entry, sub)
			end
		end
	end
end

function DecorativeVfxCuller:_onDescendantRemoving(root: Instance, desc: Instance): ()
	local entry = self._taggedRoots[root]
	if entry == nil or self._destroyed then
		return
	end
	if isEffect(desc) then
		if entry.effects[desc] then
			entry.effects[desc] = nil
			self:_unregisterEffect(desc, root)
		end
		return
	end
	if not isContainer(desc) then
		return
	end
	-- A container (Model/Folder/BasePart/Attachment) left the tagged root:
	-- release every effect under it that this root owns.
	local stale: { Instance }? = nil
	for effect in pairs(entry.effects) do
		if effect == desc or desc:IsAncestorOf(effect) then
			if stale == nil then
				stale = {}
			end
			table.insert(stale, effect)
		end
	end
	if stale ~= nil then
		for _, effect in ipairs(stale) do
			entry.effects[effect] = nil
			self:_unregisterEffect(effect, root)
		end
	end
end

function DecorativeVfxCuller:register(instance: Instance): ()
	if self._destroyed or instance == nil then
		return
	end
	if isEffect(instance) then
		if self._direct[instance] ~= nil then
			return
		end
		local entry = {}
		self._direct[instance] = entry
		self:_registerEffect(instance, instance)
		entry.conn = instance.AncestryChanged:Connect(function()
			if self._destroyed then
				return
			end
			if instance.Parent == nil then
				self:unregister(instance)
			end
		end)
		return
	end
	-- Container tag: register descendant optional emitters/beams/trails and
	-- track future descendants.
	if isContainer(instance) then
		self:_attachRoot(instance)
	end
end

function DecorativeVfxCuller:unregister(instance: Instance): ()
	if instance == nil then
		return
	end
	if isEffect(instance) then
		local direct = self._direct[instance]
		if direct ~= nil then
			if direct.conn ~= nil then
				direct.conn:Disconnect()
				direct.conn = nil
			end
			self._direct[instance] = nil
			self:_unregisterEffect(instance, instance)
			return
		end
		-- Explicit unregister of a container-owned effect releases all owners.
		self:_unregisterEffect(instance, nil)
		return
	end
	-- Container: disconnect listeners and release every effect it owned.
	self:_detachRoot(instance)
end

function DecorativeVfxCuller:_releaseAll(): ()
	-- Disconnect every per-root / direct listener.
	local roots: { Instance } = {}
	for root in pairs(self._taggedRoots) do
		table.insert(roots, root)
	end
	for _, root in ipairs(roots) do
		self:_detachRoot(root)
	end
	table.clear(self._taggedRoots)
	local directEffects: { Instance } = {}
	for effect in pairs(self._direct) do
		table.insert(directEffects, effect)
	end
	for _, effect in ipairs(directEffects) do
		local entry = self._direct[effect]
		if entry ~= nil and entry.conn ~= nil then
			entry.conn:Disconnect()
			entry.conn = nil
		end
		self._direct[effect] = nil
	end
	table.clear(self._direct)
	-- Restore every managed effect to its original Enabled state.
	for effect, originalEnabled in pairs(self._registered) do
		if self._culled[effect] == true then
			pcall(function()
				(effect :: any).Enabled = originalEnabled
			end)
		end
	end
	table.clear(self._registered)
	table.clear(self._culled)
	table.clear(self._owners)
	self._disabledCount = 0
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
	local dead: { Instance }? = nil

	for effect, originalEnabled in pairs(self._registered) do
		if not effect:IsDescendantOf(Workspace) then
			if effect.Parent == nil then
				-- Destroyed/detached emitter: release every owner (restores if culled).
				if dead == nil then
					dead = {}
				end
				table.insert(dead, effect)
			elseif self._culled[effect] == true then
				-- Reparented outside Workspace: hold the original state without
				-- dropping the registration (container listeners manage lifecycle).
				pcall(function()
					(effect :: any).Enabled = originalEnabled
				end)
				self._culled[effect] = false
			end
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

	if dead ~= nil then
		for _, effect in ipairs(dead) do
			self:_unregisterEffect(effect, nil)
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
	-- Disconnect per-root/direct listeners, restore and clear all tracking.
	self:_releaseAll()
end

function DecorativeVfxCuller:destroy(): ()
	if self._destroyed then
		return
	end
	self:stop()
	self._destroyed = true
	table.clear(self._registered)
	table.clear(self._culled)
	table.clear(self._owners)
	table.clear(self._taggedRoots)
	table.clear(self._direct)
	table.clear(self._connections)
end

function DecorativeVfxCuller:getStats(): { [string]: any }
	local tracked = 0
	for _ in pairs(self._registered) do
		tracked += 1
	end
	local roots = 0
	for _ in pairs(self._taggedRoots) do
		roots += 1
	end
	return {
		tracked = tracked,
		culled = self._disabledCount,
		roots = roots,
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
