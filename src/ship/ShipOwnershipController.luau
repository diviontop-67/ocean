--!nonstrict
--[[
ShipOwnershipController - network ownership handoff + runaway validation for
the TEMPEST TIDE ship.

Rules:
  * During the intro (before notifySternClear) the root stays server owned
    (root:SetNetworkOwner(nil)).
  * notifySternClear() hands ownership to the helm player when
    allowHelmOwnership is true and a helm player is seated, else server owned.
  * Heartbeat validation watches speed, position delta (teleport detection),
    angular speed and world bounds using ShipConfig.Ownership limits (falling
    back to guarded defaults).  After FlagsBeforeRecovery consecutive flags
    (default 4) it applies a gentle recovery (clamp velocities), or snaps back
    only for out-of-bounds / below-world failures.  Small deviations are never
    CFrame-snapped.
]]

local ShipOwnershipController = {}
ShipOwnershipController.__index = ShipOwnershipController

local function requireSibling(name)
	local ok, mod = pcall(function()
		if script ~= nil and script.Parent ~= nil then
			return script.Parent:FindFirstChild(name)
		end
		return nil
	end)
	if ok and mod ~= nil then
		local okReq, required = pcall(require, mod)
		if okReq and required ~= nil then
			return required
		end
	end
	local ok2, mod2 = pcall(function()
		return require("./" .. name)
	end)
	if ok2 and mod2 ~= nil then
		return mod2
	end
	local ok3, mod3 = pcall(function()
		return require("./" .. name .. ".luau")
	end)
	if ok3 and mod3 ~= nil then
		return mod3
	end
	return nil
end

local function nowSeconds()
	return os.clock()
end

-- Pure validation helper (exported for tests) --------------------------------
--- Evaluate one validation snapshot. Returns a reason string or nil.
-- snapshot = { speed, posDeltaPerSec, angularSpeed, x, y, z }
-- limits   = { maxSpeed, maxPosDeltaPerSec, maxAngularSpeed, bounds = {minX,maxX,minZ,maxZ,minY,maxY} }
function ShipOwnershipController.evaluateFlags(snapshot, limits)
	if snapshot.x ~= snapshot.x or snapshot.y ~= snapshot.y or snapshot.z ~= snapshot.z then
		return "nonfinite"
	end
	local bounds = limits.bounds
	if bounds ~= nil then
		local minX = bounds.minX or -3500
		local maxX = bounds.maxX or 3500
		local minZ = bounds.minZ or -3500
		local maxZ = bounds.maxZ or 3500
		local minY = bounds.minY or -80
		local maxY = bounds.maxY or 150
		if snapshot.x < minX or snapshot.x > maxX or snapshot.z < minZ or snapshot.z > maxZ then
			return "bounds_xz"
		end
		if snapshot.y < minY or snapshot.y > maxY then
			return "bounds_y"
		end
	end
	if snapshot.speed > limits.maxSpeed then
		return "speed"
	end
	if snapshot.angularSpeed > limits.maxAngularSpeed then
		return "angular"
	end
	-- Position delta: flag teleport-like jumps (> 26 studs/s) that are not
	-- explained by the reported velocity, or anything above the hard limit.
	local delta = snapshot.posDeltaPerSec
	if delta > limits.maxPosDeltaPerSec or (delta > limits.teleportDelta and delta > snapshot.speed + limits.teleportExplainMargin) then
		return "position"
	end
	return nil
end

-- Controller -------------------------------------------------------------------
function ShipOwnershipController.new(ship, opts)
	opts = opts or {}
	local self = setmetatable({}, ShipOwnershipController)
	self.ship = ship
	self.root = ship.root
	self.config = opts.config or requireSibling("ShipConfig")
	self.allowHelmOwnership = opts.allowHelmOwnership ~= false
	self.helmPlayer = nil
	self.sternCleared = false
	self.currentOwner = nil
	self._conn = nil
	self._leaveConn = nil
	self._destroyed = false
	self._prevPos = nil
	self._lastRecovery = -1e9
	self._lastLog = -1e9
	self._debugFolder = nil

	local controls = self.config.Controls or {}
	local own = self.config.Ownership or {}
	local ownBounds = own.Bounds or self.config.Bounds
	local maxSpeed = controls.MaxForwardSpeed or 32
	self.limits = {
		maxSpeed = math.max(own.MaxSpeed or 0, maxSpeed * 1.8 + 8),
		maxPosDeltaPerSec = math.max(own.MaxPosDeltaPerSec or 80, 26),
		maxAngularSpeed = tonumber(own.MaxAngularSpeed) or 4.0,
		teleportDelta = 26.0,
		teleportExplainMargin = 20.0,
		bounds = {
			minX = (ownBounds and (ownBounds.minX or ownBounds.MinX)) or -3500,
			maxX = (ownBounds and (ownBounds.maxX or ownBounds.MaxX)) or 3500,
			minZ = (ownBounds and (ownBounds.minZ or ownBounds.MinZ)) or -3500,
			maxZ = (ownBounds and (ownBounds.maxZ or ownBounds.MaxZ)) or 3500,
			minY = (ownBounds and (ownBounds.minY or ownBounds.MinY)) or -80,
			maxY = (ownBounds and (ownBounds.maxY or ownBounds.MaxY)) or 150,
		},
		flagsBeforeRecovery = math.max(math.floor(tonumber(own.FlagsBeforeRecovery) or 4), 1),
		flagLogInterval = own.FlagLogInterval or 4.0,
		recoveryCooldown = own.RecoveryCooldown or 1.5,
	}
	self.stats = {
		owner = "Server",
		helmPlayer = nil,
		sternCleared = false,
		allowHelmOwnership = self.allowHelmOwnership,
		flags = 0,
		consecutiveFlags = 0,
		recoveries = 0,
		lastReason = nil,
		lastFlagTime = 0,
		lastRecoveryTime = 0,
	}
	return self
end

function ShipOwnershipController:_setOwnerAttribute(ownerName)
	local root = self.root
	if root ~= nil then
		pcall(function()
			root:SetAttribute("ShipNetworkOwner", ownerName)
		end)
		local ws = workspace
		if ws ~= nil then
			local folder = self._debugFolder
			if folder == nil or folder.Parent == nil then
				folder = ws:FindFirstChild("PoolDebug")
				self._debugFolder = folder
			end
			if folder ~= nil then
				folder:SetAttribute("ShipNetworkOwner", ownerName)
			end
		end
	end
end

function ShipOwnershipController:_applyOwner(reason)
	local root = self.root
	if root == nil or root.Parent == nil then
		return
	end
	local owner = nil
	if self.sternCleared and self.allowHelmOwnership and self.helmPlayer ~= nil then
		local okParent, hasParent = pcall(function()
			return self.helmPlayer.Parent ~= nil
		end)
		if okParent and hasParent then
			owner = self.helmPlayer
		end
	end
	local ok = pcall(function()
		root:SetNetworkOwner(owner)
	end)
	if not ok then
		owner = nil
		pcall(function()
			root:SetNetworkOwner(nil)
		end)
	end
	local previous = self.currentOwner
	self.currentOwner = owner
	local ownerName = if owner ~= nil then owner.Name else "Server"
	self.stats.owner = ownerName
	self:_setOwnerAttribute(ownerName)
	if previous ~= owner then
		print(string.format("[ShipOwnership] network owner -> %s (%s)", ownerName, reason or "update"))
	end
end

function ShipOwnershipController:start()
	if self._destroyed then
		return
	end
	local RunService = game:GetService("RunService")
	if self._conn == nil then
		self._conn = RunService.Heartbeat:Connect(function(dt)
			self:_heartbeat(dt)
		end)
	end
	if self._leaveConn == nil then
		pcall(function()
			local Players = game:GetService("Players")
			self._leaveConn = Players.PlayerRemoving:Connect(function(player)
				if self.helmPlayer == player then
					self:setHelmPlayer(nil)
				end
			end)
		end)
	end
	self._applyOwner("start")
end

function ShipOwnershipController:stop()
	if self._conn ~= nil then
		self._conn:Disconnect()
		self._conn = nil
	end
	if self._leaveConn ~= nil then
		self._leaveConn:Disconnect()
		self._leaveConn = nil
	end
end

function ShipOwnershipController:destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self:stop()
end

--- Set (or clear with nil) the helm operator. Ownership is only handed over
-- once the stern has cleared the waterfall.
function ShipOwnershipController:setHelmPlayer(player)
	if player == self.helmPlayer then
		return
	end
	local previous = self.helmPlayer
	self.helmPlayer = player
	self.stats.helmPlayer = if player ~= nil then player.Name else nil
	if previous ~= player then
		local prevName = if previous ~= nil then previous.Name else "nil"
		local newName = if player ~= nil then player.Name else "nil"
		print(string.format("[ShipOwnership] helm player %s -> %s", prevName, newName))
	end
	self:_applyOwner("helm change")
end

--- Called when the ship's stern clears the waterfall: enables helm ownership.
function ShipOwnershipController:notifySternClear()
	if self.sternCleared then
		return
	end
	self.sternCleared = true
	self.stats.sternCleared = true
	self:_applyOwner("stern clear handoff")
end

function ShipOwnershipController:getStats()
	return self.stats
end

function ShipOwnershipController:_recover(reason, pos, velocity)
	local root = self.root
	local limits = self.limits
	local now = nowSeconds()
	if now - self._lastRecovery < limits.recoveryCooldown then
		return
	end
	self._lastRecovery = now
	self.stats.recoveries += 1
	self.stats.lastRecoveryTime = now
	self.stats.consecutiveFlags = 0

	if reason == "bounds_xz" or reason == "bounds_y" then
		-- Large out-of-bounds failure: snap back inside the play volume.
		local b = limits.bounds or {}
		local minX, maxX = tonumber(b.minX or b.MinX) or -3500, tonumber(b.maxX or b.MaxX) or 3500
		local minZ, maxZ = tonumber(b.minZ or b.MinZ) or -3500, tonumber(b.maxZ or b.MaxZ) or 3500
		local minY, maxY = tonumber(b.minY or b.MinY) or 4, tonumber(b.maxY or b.MaxY) or 140
		local bx = math.clamp(pos.X, minX + 24, maxX - 24)
		local by = math.clamp(pos.Y, math.max(6, minY + 4), maxY - 4)
		local bz = math.clamp(pos.Z, minZ + 24, maxZ - 24)
		local clampedPos = Vector3.new(bx, by, bz)
		local inward = Vector3.zero
		if pos.Z < minZ or pos.Z > maxZ then
			inward = Vector3.new(0, 0, if pos.Z < minZ then 1 else -1)
		elseif pos.X < minX or pos.X > maxX then
			inward = Vector3.new(if pos.X < minX then 1 else -1, 0, 0)
		end
		pcall(function()
			if inward.Magnitude > 0.5 then
				local flat = Vector3.new(inward.X, 0, inward.Z).Unit
				root.CFrame = CFrame.lookAt(clampedPos, clampedPos + flat)
			else
				root.CFrame = CFrame.new(bx, by, bz) * root.CFrame.Rotation
			end
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end)
		warn(string.format("[ShipOwnership] recovery: %s -> clamped to (%.0f, %.0f, %.0f)", reason, bx, by, bz))
		return
	end

	-- Gentle recovery only: clamp velocities, never CFrame-snap small drift.
	local vel = root.AssemblyLinearVelocity
	local speed = vel.Magnitude
	local maxSpeed = limits.maxSpeed
	if reason == "position" then
		vel = vel * 0.5
	end
	if speed > maxSpeed or reason == "position" then
		local newMag = math.min(vel.Magnitude, maxSpeed)
		local dir = if vel.Magnitude > 1e-4 then vel.Unit else Vector3.zero
		pcall(function()
			root.AssemblyLinearVelocity = dir * newMag
		end)
	end
	local ang = root.AssemblyAngularVelocity
	if ang.Magnitude > limits.maxAngularSpeed or reason == "angular" then
		local newMag = math.min(ang.Magnitude, limits.maxAngularSpeed)
		local dir = if ang.Magnitude > 1e-4 then ang.Unit else Vector3.zero
		pcall(function()
			root.AssemblyAngularVelocity = dir * newMag
		end)
	end
	warn(string.format("[ShipOwnership] recovery (%s): velocity clamped to %.1f studs/s", tostring(reason), math.min(speed, maxSpeed)))
end

function ShipOwnershipController:_heartbeat(dt)
	local root = self.root
	if root == nil or root.Parent == nil then
		return
	end
	local now = nowSeconds()
	local pos = root.Position
	local prevPos = self._prevPos
	self._prevPos = pos
	local step = if type(dt) == "number" and dt > 0 and dt < 1.0 then dt else 1 / 60
	if step < 1 / 240 then
		step = 1 / 240
	end

	if prevPos == nil then
		return
	end
	local delta = (pos - prevPos).Magnitude / step
	local okVel, vel = pcall(function()
		return root.AssemblyLinearVelocity
	end)
	local okAng, angVel = pcall(function()
		return root.AssemblyAngularVelocity
	end)
	local speed = if okVel and vel ~= nil then vel.Magnitude else 0
	local angular = if okAng and angVel ~= nil then angVel.Magnitude else 0

	local snapshot = {
		speed = speed,
		posDeltaPerSec = delta,
		angularSpeed = angular,
		x = pos.X,
		y = pos.Y,
		z = pos.Z,
	}
	local reason = ShipOwnershipController.evaluateFlags(snapshot, self.limits)
	local stats = self.stats
	if reason ~= nil then
		stats.flags += 1
		stats.consecutiveFlags += 1
		stats.lastReason = reason
		stats.lastFlagTime = now
		if now - self._lastLog >= self.limits.flagLogInterval then
			self._lastLog = now
			warn(string.format(
				"[ShipOwnership] validation flag #%d (%s): speed=%.1f delta=%.1f ang=%.2f pos=(%.0f,%.0f,%.0f)",
				stats.flags, reason, speed, delta, angular, pos.X, pos.Y, pos.Z
			))
		end
		local ws = workspace
		if ws ~= nil then
			local folder = self._debugFolder
			if folder == nil or folder.Parent == nil then
				folder = ws:FindFirstChild("PoolDebug")
				self._debugFolder = folder
			end
			if folder ~= nil then
				folder:SetAttribute("ShipValidationFlags", stats.flags)
				folder:SetAttribute("ShipValidationLastReason", reason)
			end
		end
		if stats.consecutiveFlags >= self.limits.flagsBeforeRecovery then
			self:_recover(reason, pos, vel)
		end
	else
		stats.consecutiveFlags = 0
	end
end

return ShipOwnershipController
