--!nonstrict
--[[
StormShoreVfx - white spray bursts where large storm swells break on the
island and added rock formations' windward faces.

Pooled anchors + one ParticleEmitter per impact point; emission rate is driven
by local wave crest height normalised to the shared wave-set total amplitude
and wind-aligned. Bounded <= 14 particles/s per point, distance-culled at 480
studs, neutral cool-white droplet palette.

Wind heading is live: setWindDirection(vector) smoothly turns the cached
windward basis (formation point bases + emitter acceleration) over ~1-3 s on
the existing update cadence, without recreating any instances.  Live/target
heading degrees are published to Workspace.PoolDebug (ShoreWindTargetDeg /
ShoreWindAppliedDeg).

Typed ocean events: submitOceanEvent(raw) / consumeOceanEvent normalize via
OceanWaveEvents into a bounded drop-oldest queue (<=16). update() drains <=2
events/frame through a per-kind throttle; RockImpact / WaveSlap / CrestBreak /
DebrisSplash / SideWash select the nearest breaker/rock point (point scale
stretches reach), add a decaying burst/surf density boost and emit a bounded
packet (<=8 particles) on that point's existing pooled ParticleEmitter.
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local StormShoreVfx = {}
StormShoreVfx.__index = StormShoreVfx

local DEFAULTS = {
	dropletTexture = "rbxassetid://84982838027897",
	maxRate = 14,
	distance = 480,
	windwardOffset = 0.82,
	windAccel = 11.0,
	windSmoothTau = 0.6, -- exponential heading time constant (~2.5 s to settle)
	debugInterval = 0.5,
}

local function clamp(v, lo, hi)
	if v < lo then return lo elseif v > hi then return hi end
	return v
end

-- Shortest-arc heading blend in the XZ plane (handles 180 deg turns safely).
local function smoothHeading(cx, cz, tx, tz, alpha)
	local dot = cx * tx + cz * tz
	if dot > 0.999999 then
		return tx, tz
	end
	local cross = cx * tz - cz * tx
	local delta = math.atan2(cross, dot)
	local a = delta * alpha
	local c, s = math.cos(a), math.sin(a)
	local nx = cx * c - cz * s
	local nz = cx * s + cz * c
	local remaining = math.atan2(nx * tz - nz * tx, nx * tx + nz * tz)
	if math.abs(remaining) < 0.015 then
		return tx, tz
	end
	return nx, nz
end

local function headingDeg(x, z)
	return math.floor(math.deg(math.atan2(z, x)) * 10 + 0.5) / 10
end

local function windwardPoint(f, wx, wz, lateral)
	local radius = tonumber(f.Radius) or 8
	local off = tonumber(f.WindwardOffset) or DEFAULTS.windwardOffset
	local cx = (tonumber(f.X) or 0) - wx * radius * off
	local cz = (tonumber(f.Z) or 0) - wz * radius * off
	local sideX, sideZ = -wz, wx
	return cx + sideX * lateral, cz + sideZ * lateral
end

-- Typed shore-break / surf event responses (RockImpact, WaveSlap, CrestBreak...)
local EVENT_RESPONSES = {
	RockImpact = { Burst = 1.0, Radius = 30, Emission = 6 },
	WaveSlap = { Burst = 0.8, Radius = 38, Emission = 5 },
	CrestBreak = { Burst = 0.7, Radius = 46, Emission = 4 },
	DebrisSplash = { Burst = 0.45, Radius = 26, Emission = 3 },
	SideWash = { Burst = 0.5, Radius = 30, Emission = 3 },
}

function StormShoreVfx.getEventResponse(kind)
	if type(kind) ~= "string" then
		return nil
	end
	local src = EVENT_RESPONSES[kind]
	if src == nil then
		return nil
	end
	return { Burst = src.Burst, Radius = src.Radius, Emission = src.Emission }
end

-- Nearest shore/rock point within maxDist (point.scale stretches reach).
-- points: array of { x = number, z = number, scale = number? }.
-- Returns index, distance (nil, math.huge when none in range).
function StormShoreVfx.selectShorePoint(points, x, z, maxDist)
	if type(points) ~= "table" then
		return nil, math.huge
	end
	local px = tonumber(x) or 0
	local pz = tonumber(z) or 0
	local baseReach = math.max(tonumber(maxDist) or 30, 1)
	local bestIndex, bestDistSq = nil, math.huge
	for i = 1, #points do
		local p = points[i]
		if type(p) == "table" then
			local dx = (tonumber(p.x) or tonumber(p.X) or 0) - px
			local dz = (tonumber(p.z) or tonumber(p.Z) or 0) - pz
			local reach = baseReach * math.max(tonumber(p.scale) or 1, 0.25)
			local dSq = dx * dx + dz * dz
			if dSq <= reach * reach and dSq < bestDistSq then
				bestDistSq = dSq
				bestIndex = i
			end
		end
	end
	if bestIndex == nil then
		return nil, math.huge
	end
	return bestIndex, math.sqrt(bestDistSq)
end

-- Bounded particle count for one shore event burst (never a giant packet).
function StormShoreVfx.computeEventEmitCount(energy, breaking, scale, baseEmission)
	local e = tonumber(energy) or 0
	if e ~= e or e < 0 then e = 0 elseif e > 1 then e = 1 end
	local b = tonumber(breaking) or 0
	if b ~= b or b < 0 then b = 0 elseif b > 1 then b = 1 end
	local s = tonumber(scale) or 1
	if s ~= s or s <= 0 then s = 1 elseif s > 2.5 then s = 2.5 end
	local base = tonumber(baseEmission) or 4
	if base ~= base or base < 0 then base = 4 end
	local count = math.floor((1 + base * (0.45 + 0.55 * e + 0.2 * b)) * s + 0.5)
	if count < 1 then count = 1 elseif count > 8 then count = 8 end
	return count
end

local function resolveOceanEvents(options, scriptObj)
	if options ~= nil and options.oceanEvents ~= nil then
		return options.oceanEvents
	end
	if scriptObj ~= nil and scriptObj.Parent ~= nil then
		local ok, mod = pcall(function()
			local child = scriptObj.Parent:FindFirstChild("OceanWaveEvents")
			if child ~= nil then
				return require(child)
			end
			return require(scriptObj.Parent:WaitForChild("OceanWaveEvents", 1))
		end)
		if ok and type(mod) == "table" and type(mod.sanitizeEvent) == "function" then
			return mod
		end
	end
	return nil
end

function StormShoreVfx.new(OceanWaves, options)
	options = options or {}
	local self = setmetatable({}, StormShoreVfx)
	self.OceanWaves = OceanWaves
	self.WaveSet = options.waveSet
	self.Breakers = options.breakers or {}
	self.RockFormations = options.rockFormations or {}
	self.FolderParent = options.folder or Workspace
	self.MaxRate = options.maxRate or DEFAULTS.maxRate
	self.Texture = options.dropletTexture or DEFAULTS.dropletTexture
	local windDir = options.windDirection or Vector3.new(0, 0, 1)
	local wm = math.sqrt(windDir.X ^ 2 + windDir.Z ^ 2)
	if wm > 1e-4 and wm == wm then
		self.WindX = windDir.X / wm
		self.WindZ = windDir.Z / wm
	else
		self.WindX, self.WindZ = 0, 1
	end
	self.WindDir = Vector3.new(self.WindX, 0, self.WindZ)
	self.TargetWindX, self.TargetWindZ = self.WindX, self.WindZ
	self.WindSmoothTau = DEFAULTS.windSmoothTau
	self._debugAccum = DEFAULTS.debugInterval -- publish on first update
	self._lastUpdateClock = nil
	self.Running = false
	self.Enabled = true
	self.Conn = nil
	self.Points = {}
	self.Folder = nil
	self.SumAmp = 12
	self.Scratch = OceanWaves.newSampleTable()
	self.OceanEvents = resolveOceanEvents(options, if script ~= nil then script else nil)
	self.EventQueueCap = math.clamp(math.floor(tonumber(options.eventQueueCap) or 16), 4, 32)
	self.EventQueue = {}
	self.EventQueueDropped = 0
	self.EventEmitted = 0
	self.EventProcessed = 0
	self.EventThrottled = 0
	self.EventThrottle = nil
	if self.OceanEvents ~= nil and type(self.OceanEvents.newThrottle) == "function" then
		local okT, throttle = pcall(self.OceanEvents.newThrottle, {
			cooldown = 0.15,
			rateWindow = 1.0,
			maxPerKind = 4,
			maxActivePerKind = 2,
			activeWindow = 0.6,
			maxPerWindowGlobal = 6,
			kinds = {
				RockImpact = { cooldown = 0.20, maxPerWindow = 3, activeWindow = 0.8, maxActivePerKind = 2 },
				WaveSlap = { cooldown = 0.20, maxPerWindow = 3, activeWindow = 0.7, maxActivePerKind = 2 },
				CrestBreak = { cooldown = 0.25, maxPerWindow = 3, activeWindow = 0.8, maxActivePerKind = 2 },
			},
		})
		if okT and throttle ~= nil then
			self.EventThrottle = throttle
		end
	end
	self:setWaveSet(self.WaveSet)
	return self
end

function StormShoreVfx:setWaveSet(waveSet)
	self.WaveSet = waveSet
	if waveSet == nil then return end
	local amp = 0
	local list = self.OceanWaves.listWaves(waveSet)
	for i = 1, #list do
		local w = list[i]
		if w.group ~= "rogue" then
			amp += w.amplitude
		end
	end
	self.SumAmp = math.max(amp, 1)
end

function StormShoreVfx:_windAccel()
	local a = DEFAULTS.windAccel
	return Vector3.new(self.WindX * a, -24.0, self.WindZ * a)
end

function StormShoreVfx:_collectPoints()
	local pts = {}
	-- Authored breaker points around the main island windward face.
	for i, b in ipairs(self.Breakers) do
		pts[#pts + 1] = { x = b.X, z = b.Z, lift = 0.25, scale = 1.0, phase = i * 1.3 }
	end
	-- Rock formations: place spray on the windward (upstream) face.
	for fi, f in ipairs(self.RockFormations) do
		if f.Spray ~= false then
			local radius = tonumber(f.Radius) or 8
			local count = math.max(1, math.floor(tonumber(f.SprayCount) or 1))
			for k = 1, count do
				local lateral = if count == 1 then 0 else (k - (count + 1) * 0.5) * radius * 0.62
				local x, z = windwardPoint(f, self.WindX, self.WindZ, lateral)
				-- Skip main-island duplicates if near authored breakers.
				local dup = false
				for pi = 1, #pts do
					local dx = pts[pi].x - x
					local dz = pts[pi].z - z
					if dx * dx + dz * dz < 64 then
						dup = true
						break
					end
				end
				if not dup then
					pts[#pts + 1] = {
						x = x,
						z = z,
						lift = 0.3 + 0.15 * count,
						scale = math.max(0.7, math.min(1.6, radius / 12)),
						phase = (fi + k) * 1.7,
						formation = f,
						lateral = lateral,
					}
				end
			end
		end
	end
	return pts
end

function StormShoreVfx:_build()
	local folder = Instance.new("Folder")
	folder.Name = "StormShoreBreakers"
	folder.Parent = self.FolderParent
	self.Folder = folder
	local points = self:_collectPoints()
	local accel = self:_windAccel()
	for i, b in ipairs(points) do
		local anchor = Instance.new("Part")
		anchor.Name = "ShoreBreak_" .. tostring(i)
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.CastShadow = false
		anchor.Transparency = 1
		anchor.Size = Vector3.new(0.4, 0.4, 0.4)
		anchor.CFrame = CFrame.new(b.x, b.lift, b.z)
		anchor.Parent = folder

		local att = Instance.new("Attachment")
		att.Name = "SprayAtt"
		att.Parent = anchor

		local scale = b.scale or 1.0
		local e = Instance.new("ParticleEmitter")
		e.Name = "ShoreSpray"
		e.Enabled = true
		e.Rate = 0
		e.Texture = self.Texture
		e.Lifetime = NumberRange.new(0.65 * scale, 1.35 * scale)
		e.Speed = NumberRange.new(22 * scale, 42 * scale)
		e.SpreadAngle = Vector2.new(38, 24)
		e.EmissionDirection = Enum.NormalId.Top
		e.Acceleration = accel
		e.Drag = 0.32
		e.Rotation = NumberRange.new(-25, 25)
		e.RotSpeed = NumberRange.new(-70, 70)
		e.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.50 * scale),
			NumberSequenceKeypoint.new(0.32, 1.45 * scale),
			NumberSequenceKeypoint.new(1, 0.28 * scale),
		})
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.12),
			NumberSequenceKeypoint.new(0.55, 0.36),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		e.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(238, 243, 246)),
			ColorSequenceKeypoint.new(0.55, Color3.fromRGB(208, 220, 227)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(164, 181, 192)),
		})
		e.LightEmission = 0.14
		e.LightInfluence = 0.55
		e.Orientation = Enum.ParticleOrientation.FacingCamera
		e.ZOffset = 0.2
		e.Parent = att

		self.Points[i] = {
			x = b.x,
			z = b.z,
			lift = b.lift or 0.25,
			scale = scale,
			anchor = anchor,
			emitter = e,
			phase = b.phase or (i * 1.3),
			rate = 0,
			burst = 0,
			surf = 0,
			formation = b.formation,
			lateral = b.lateral,
		}
	end
end

function StormShoreVfx:_publishWindDebug(force)
	if not force then
		if self._debugAccum < DEFAULTS.debugInterval then
			return
		end
	end
	self._debugAccum = 0
	pcall(function()
		local dbg = Workspace:FindFirstChild("PoolDebug")
		if dbg == nil then
			dbg = Instance.new("Folder")
			dbg.Name = "PoolDebug"
			dbg.Parent = Workspace
		end
		dbg:SetAttribute("ShoreWindTargetDeg", headingDeg(self.TargetWindX, self.TargetWindZ))
		dbg:SetAttribute("ShoreWindAppliedDeg", headingDeg(self.WindX, self.WindZ))
	end)
end

function StormShoreVfx:setWindDirection(vector)
	if typeof(vector) ~= "Vector3" then
		return false
	end
	local vx, vz = vector.X, vector.Z
	local mag = math.sqrt(vx * vx + vz * vz)
	if mag < 1e-4 or mag ~= mag then
		return false
	end
	self.TargetWindX, self.TargetWindZ = vx / mag, vz / mag
	self:_publishWindDebug(true)
	return true
end

function StormShoreVfx:getWindDirection()
	return Vector3.new(self.WindX, 0, self.WindZ)
end

-- Smooth applied heading toward target; returns true when it moved.
function StormShoreVfx:_updateWind(dt)
	local tx, tz = self.TargetWindX, self.TargetWindZ
	if self.WindX == tx and self.WindZ == tz then
		return false
	end
	local alpha = 1 - math.exp(-math.max(dt, 0) / self.WindSmoothTau)
	if alpha <= 0 then
		return false
	end
	local nx, nz = smoothHeading(self.WindX, self.WindZ, tx, tz, alpha)
	self.WindX, self.WindZ = nx, nz
	self.WindDir = Vector3.new(nx, 0, nz)
	return true
end

-- Recompute cached windward bases and emitter accelerations in place.
function StormShoreVfx:_applyWindToPoints()
	local accel = self:_windAccel()
	for i = 1, #self.Points do
		local p = self.Points[i]
		local f = p.formation
		if f ~= nil then
			local lateral = p.lateral or 0
			p.x, p.z = windwardPoint(f, self.WindX, self.WindZ, lateral)
		end
		if p.emitter.Acceleration ~= accel then
			p.emitter.Acceleration = accel
		end
	end
end

local function rawEventFiniteNumber(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function validateRawShoreEvent(raw)
	if type(raw) ~= "table" or type(raw.Kind) ~= "string" then
		return false
	end
	for _, key in ipairs({ "Sequence", "Time", "Energy", "Compression", "Breaking", "Seed" }) do
		local value = raw[key]
		if value ~= nil and not rawEventFiniteNumber(value) then
			return false
		end
	end
	for _, key in ipairs({ "Position", "Normal", "WaterVelocity", "SourceVelocity" }) do
		local value = raw[key]
		if value ~= nil then
			if typeof(value) == "Vector3" then
				if not (rawEventFiniteNumber(value.X) and rawEventFiniteNumber(value.Y) and rawEventFiniteNumber(value.Z)) then
					return false
				end
			else
				return false
			end
		end
	end
	return true
end

-- Bounded typed-event sink for shore break / surf events.
function StormShoreVfx:submitOceanEvent(rawEvent)
	local events = self.OceanEvents
	if events == nil or type(events.sanitizeEvent) ~= "function" or self.EventQueue == nil then
		return false
	end
	if not validateRawShoreEvent(rawEvent) then
		return false
	end
	local event = events.sanitizeEvent(rawEvent)
	if event == nil or EVENT_RESPONSES[event.Kind] == nil then
		return false
	end
	local queue = self.EventQueue
	if #queue >= (self.EventQueueCap or 16) then
		table.remove(queue, 1)
		self.EventQueueDropped += 1
	end
	queue[#queue + 1] = event
	return true
end

StormShoreVfx.consumeOceanEvent = StormShoreVfx.submitOceanEvent

function StormShoreVfx:_drainOceanEvents(now)
	local queue = self.EventQueue
	if queue == nil or #queue == 0 then
		return 0
	end
	local handled = 0
	local limit = 2
	while handled < limit and #queue > 0 do
		local event = table.remove(queue, 1)
		handled += 1
		self.EventProcessed += 1
		if self.EventThrottle ~= nil and not self.EventThrottle:accept(event, now) then
			self.EventThrottled += 1
		else
			self:_applyShoreEvent(event, now)
		end
	end
	return handled
end

function StormShoreVfx:_applyShoreEvent(event, now)
	local response = EVENT_RESPONSES[event.Kind]
	if response == nil then
		return false
	end
	local pos = event.Position
	local index = StormShoreVfx.selectShorePoint(self.Points, pos.X, pos.Z, response.Radius or 30)
	if index == nil then
		return false
	end
	local p = self.Points[index]
	if p == nil or p.emitter == nil then
		return false
	end
	local energy = clamp(tonumber(event.Energy) or 0, 0, 1)
	local breaking = clamp(tonumber(event.Breaking) or 0, 0, 1)
	local compression = clamp(tonumber(event.Compression) or 0, 0, 1)
	local strength = clamp(0.6 * energy + 0.3 * breaking + 0.1 * compression, 0, 1)
	p.burst = clamp((tonumber(p.burst) or 0) + strength * (response.Burst or 0.5), 0, 1)
	p.surf = clamp(math.max(tonumber(p.surf) or 0, 0.35 + 0.65 * strength), 0, 1)
	local count = StormShoreVfx.computeEventEmitCount(energy, breaking, p.scale or 1, response.Emission or 4)
	local ok = pcall(function()
		p.emitter:Emit(count)
	end)
	if ok then
		self.EventEmitted += count
		return true
	end
	return false
end

function StormShoreVfx:getEventStats()
	return {
		queued = if self.EventQueue ~= nil then #self.EventQueue else 0,
		capacity = self.EventQueueCap or 0,
		dropped = self.EventQueueDropped or 0,
		processed = self.EventProcessed or 0,
		emitted = self.EventEmitted or 0,
		throttled = self.EventThrottled or 0,
	}
end

function StormShoreVfx:start()
	if self.Running then
		return self
	end
	self.Running = true
	if self.Folder == nil then
		self:_build()
		self:_publishWindDebug(true)
	end
	self.Conn = RunService.RenderStepped:Connect(function(dt)
		self:update(dt)
	end)
	return self
end

function StormShoreVfx:setEnabled(enabled)
	self.Enabled = enabled == true
	if not self.Enabled then
		for i = 1, #self.Points do
			local p = self.Points[i]
			p.rate = 0
			p.emitter.Rate = 0
		end
	end
end

function StormShoreVfx:update(dt)
	if not self.Running or self.WaveSet == nil then
		return
	end
	local step = tonumber(dt)
	if step == nil or step ~= step or step < 0 then
		local nowClock = os.clock()
		step = if self._lastUpdateClock ~= nil then nowClock - self._lastUpdateClock else 0
		self._lastUpdateClock = nowClock
	end
	step = clamp(step, 0, 0.25)
	self._debugAccum += step
	if self:_updateWind(step) then
		self:_applyWindToPoints()
	end
	self:_publishWindDebug(false)
	if not self.Enabled then
		for i = 1, #self.Points do
			local p = self.Points[i]
			if p.emitter.Rate ~= 0 then
				p.rate = 0
				p.emitter.Rate = 0
			end
		end
		return
	end
	local OceanWaves = self.OceanWaves
	local t = Workspace:GetServerTimeNow()
	self:_drainOceanEvents(t)
	local cam = Workspace.CurrentCamera
	local camPos = if cam ~= nil then cam.CFrame.Position else Vector3.zero
	local threshold = self.SumAmp * 0.13
	local norm = math.max(self.SumAmp * 0.52, 1e-3)
	local scratch = self.Scratch
	local cull2 = DEFAULTS.distance * DEFAULTS.distance
	local burstDecay = math.exp(-step * 1.8)
	local surfDecay = math.exp(-step * 1.1)
	for i = 1, #self.Points do
		local p = self.Points[i]
		p.burst = (p.burst or 0) * burstDecay
		p.surf = (p.surf or 0) * surfDecay
		local dx = p.x - camPos.X
		local dz = p.z - camPos.Z
		if dx * dx + dz * dz > cull2 then
			if p.emitter.Rate ~= 0 then
				p.rate = 0
				p.emitter.Rate = 0
			end
			continue
		end
		-- Direct Lagrangian sample is ~5x faster than Eulerian inversion; the
		-- small horizontal displacement is irrelevant for an impact emitter.
		local ok = pcall(OceanWaves.sampleSurface, self.WaveSet, p.x, p.z, t, scratch)
		if not ok then
			continue
		end
		local h = scratch.y
		local wx, wz = scratch.x, scratch.z
		local distCam = (Vector3.new(wx, h, wz) - camPos).Magnitude
		local crest = math.clamp((h - threshold) / norm, 0, 1)
		local pulse = 0.68 + 0.32 * math.sin(t * 1.9 + p.phase)
		-- Event-driven surf/rock bursts raise density without exceeding MaxRate.
		local boost = math.clamp((p.burst or 0) * 0.55 + (p.surf or 0) * 0.35, 0, 1)
		local activity = math.clamp(crest * crest + boost * 0.55, 0, 1)
		local target = if distCam < DEFAULTS.distance then activity * pulse * self.MaxRate else 0
		p.rate += (target - p.rate) * 0.35
		if math.abs(p.rate - p.emitter.Rate) > 0.2 then
			p.emitter.Rate = p.rate
		end
		p.anchor.CFrame = CFrame.new(wx, h + p.lift, wz)
	end
end

function StormShoreVfx:destroy()
	self.Running = false
	if self.Conn ~= nil then
		self.Conn:Disconnect()
		self.Conn = nil
	end
	if self.Folder ~= nil then
		self.Folder:Destroy()
		self.Folder = nil
	end
	self.Points = {}
	self.EventQueue = {}
	if self.EventThrottle ~= nil and type(self.EventThrottle.reset) == "function" then
		self.EventThrottle:reset()
	end
end

return StormShoreVfx
