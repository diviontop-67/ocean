--!nonstrict
--[[
IntroSequenceController - server-side cave -> waterfall -> world reveal state
machine for the ship introduction.

States:
  CaveIdle -> TransitStarted -> BowEntersWaterfall -> HullInsideCurtain ->
  SternClearsWaterfall -> WorldReveal -> NormalSailing

The ship stays fully buoyant the whole time (never teleported).  Transit begins
once at least one crew member is seated AND the client has signalled ready
(ShipIntroReady) or the ReadyFallbackDelay elapsed since the first crew seated.
A QA override (forceStart() or Workspace attribute QA_ForceShipIntro=true)
bypasses the ready wait.

Gate plane is read from Workspace.IntroSequence.WaterfallSystem.WaterfallGatePlane
(fallback CFrame.new(-420, 0, 270), look (0,0,-1)).  Bow/stern crossings are fed
to WaterfallCrossingController from ship.bowRef / ship.sternRef world positions.

Broadcasts:
  Workspace attribute ShipIntroState
  Workspace.PoolDebug: ShipStage, ShipIntroState, ShipBowCrossed,
    ShipSternCleared, ShipDistanceToGate, ShipIntroElapsed
  TempestTide.Remotes.IntroStateChanged:FireAllClients(state)
  TunnelWaterfallTrigger / TunnelLensDroplets / WaterfallLensEvent /
  IntroShipSternCleared / ShipSternClear / ServerScriptService.TunnelIntegration
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local CrossingModule = nil
do
	local ok, mod = pcall(function()
		return require(script.Parent:WaitForChild("WaterfallCrossingController", 5))
	end)
	if ok and type(mod) == "table" then
		CrossingModule = mod
	end
end

local IntroSequenceController = {}
IntroSequenceController.__index = IntroSequenceController

local STATES = {
	CaveIdle = "CaveIdle",
	TransitStarted = "TransitStarted",
	BowEntersWaterfall = "BowEntersWaterfall",
	HullInsideCurtain = "HullInsideCurtain",
	SternClearsWaterfall = "SternClearsWaterfall",
	WorldReveal = "WorldReveal",
	NormalSailing = "NormalSailing",
}
IntroSequenceController.States = STATES
IntroSequenceController.StateOrder = {
	STATES.CaveIdle,
	STATES.TransitStarted,
	STATES.BowEntersWaterfall,
	STATES.HullInsideCurtain,
	STATES.SternClearsWaterfall,
	STATES.WorldReveal,
	STATES.NormalSailing,
}

local DEFAULT_GATE_POS = Vector3.new(-420, 0, 270)
local DEFAULT_GATE_LOOK = Vector3.new(0, 0, -1)
local DEFAULT_IDLE_DELAY = 0.8
local DEFAULT_READY_FALLBACK = 8.0
local DEFAULT_INTRO_SPEED = 16.5
local DEFAULT_CURTAIN_DRAG = 0.4
local DEFAULT_WORLD_REVEAL_DELAY = 1.1
local DEFAULT_NORMAL_SAILING_DELAY = 1.5
local STERN_CLEAR_MARGIN = 3

local function getPoolDebug()
	local folder = Workspace:FindFirstChild("PoolDebug")
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = "PoolDebug"
		folder.Parent = Workspace
	end
	return folder
end

local function getRemotes()
	local tt = ReplicatedStorage:FindFirstChild("TempestTide")
	if tt == nil then
		return nil
	end
	return tt:FindFirstChild("Remotes")
end

local function fireRemote(remotes, name, ...)
	if remotes == nil then
		return
	end
	local ev = remotes:FindFirstChild(name)
	if ev ~= nil and ev:IsA("RemoteEvent") then
		local args = table.pack(...)
		pcall(function()
			ev:FireAllClients(table.unpack(args, 1, args.n))
		end)
	end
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

local function resolveGate()
	local intro = Workspace:FindFirstChild("IntroSequence")
	local wf = intro ~= nil and intro:FindFirstChild("WaterfallSystem") or nil
	local plane = wf ~= nil and wf:FindFirstChild("WaterfallGatePlane") or nil
	if plane ~= nil and plane:IsA("BasePart") then
		local look = plane.CFrame.LookVector
		if look.Magnitude > 1.0e-3 then
			return plane.Position, look.Unit
		end
		return plane.Position, DEFAULT_GATE_LOOK
	end
	return nil, nil
end

local function makeCrossing(planePoint, planeNormal)
	if CrossingModule == nil then
		return nil
	end
	return CrossingModule.new({
		planePoint = planePoint,
		planeNormal = planeNormal,
		sternClearMargin = STERN_CLEAR_MARGIN,
	})
end

function IntroSequenceController.new(ship, opts)
	opts = opts or {}
	local config = resolveConfig(opts)
	local self = setmetatable({}, IntroSequenceController)
	self.ship = ship
	self.config = config
	self.sailing = opts.sailing
	self.ownership = opts.ownership
	self.crew = opts.crew
	self.onStateChanged = opts.onStateChanged
	-- When the title/menu stack is installed, only the ShipClient handoff
	-- (ShipIntroReady, fired after HandoffSignals.VoyageStarted) may start the
	-- intro; otherwise the ship would depart the cave behind the title screen.
	self.requireClientReady = opts.requireClientReady == true

	local introCfg = config and config.Intro or {}
	self.idleDelay = introCfg.IdleDelay or DEFAULT_IDLE_DELAY
	self.readyFallbackDelay = introCfg.ReadyFallbackDelay or DEFAULT_READY_FALLBACK
	self.introSpeed = introCfg.IntroSpeed or DEFAULT_INTRO_SPEED
	self.curtainDragDuration = introCfg.CurtainDragDuration or DEFAULT_CURTAIN_DRAG
	self.worldRevealDelay = introCfg.WorldRevealDelay or DEFAULT_WORLD_REVEAL_DELAY
	self.normalSailingDelay = introCfg.NormalSailingDelay or DEFAULT_NORMAL_SAILING_DELAY

	self.state = STATES.CaveIdle
	self.started = false
	self.generation = 0
	self.readyPlayers = {}
	self.forceStartFlag = false
	self.idleStart = nil
	self.transitStartTime = nil
	self.firstCrewSeated = nil
	self.bowCrossed = false
	self.sternCleared = false
	self.lastBowDistance = 0
	self.lastSternDistance = 0
	self.elapsed = 0
	self.lastPublish = 0
	self.hbConn = nil

	local planePoint, planeNormal = resolveGate()
	if planePoint == nil then
		planePoint = DEFAULT_GATE_POS
		planeNormal = DEFAULT_GATE_LOOK
	end
	self.planePoint = planePoint
	self.planeNormal = planeNormal
	self.crossing = makeCrossing(planePoint, planeNormal)
	self.gateResolvedFromPart = planePoint ~= DEFAULT_GATE_POS
	self.gateCheckAt = 0
	return self
end

function IntroSequenceController:_publish()
	Workspace:SetAttribute("ShipIntroState", self.state)
	local dbg = getPoolDebug()
	dbg:SetAttribute("ShipStage", self.state)
	dbg:SetAttribute("ShipIntroState", self.state)
	dbg:SetAttribute("ShipBowCrossed", self.bowCrossed == true)
	dbg:SetAttribute("ShipSternCleared", self.sternCleared == true)
	dbg:SetAttribute("ShipDistanceToGate", self.lastBowDistance or 0)
	dbg:SetAttribute("ShipIntroElapsed", self.elapsed or 0)
end

function IntroSequenceController:_enterState(stateName)
	self.state = stateName
	self.lastPublish = os.clock()
	self:_publish()
	fireRemote(getRemotes(), "IntroStateChanged", stateName)
	if self.onStateChanged ~= nil then
		pcall(self.onStateChanged, stateName)
	end
end

function IntroSequenceController:_fireTunnel(kind, pos, lensKind)
	local trigger = ReplicatedStorage:FindFirstChild("TunnelWaterfallTrigger")
	if trigger ~= nil and trigger:IsA("RemoteEvent") then
		pcall(function()
			trigger:FireAllClients(kind, pos)
		end)
	end
	local lens = ReplicatedStorage:FindFirstChild("TunnelLensDroplets")
	if lens ~= nil and lens:IsA("RemoteEvent") then
		pcall(function()
			lens:FireAllClients(lensKind or kind)
		end)
	end
	local hook = ServerScriptService:FindFirstChild("TunnelIntegration")
	if hook ~= nil and hook:IsA("BindableEvent") then
		pcall(function()
			hook:Fire(kind, pos)
		end)
	end
end

function IntroSequenceController:_getCrewCount()
	if self.crew == nil or self.crew.getCrewPlayers == nil then
		return 0
	end
	local ok, list = pcall(function()
		return self.crew:getCrewPlayers()
	end)
	if ok and type(list) == "table" then
		return #list
	end
	return 0
end

function IntroSequenceController:_getRefPos(ref, fallbackCFrame, offset)
	if ref ~= nil then
		local ok, pos = pcall(function()
			return ref.WorldPosition
		end)
		if ok and typeof(pos) == "Vector3" then
			return pos
		end
		ok, pos = pcall(function()
			return ref.Position
		end)
		if ok and typeof(pos) == "Vector3" then
			return pos
		end
	end
	if fallbackCFrame ~= nil then
		return (fallbackCFrame * CFrame.new(offset or Vector3.zero)).Position
	end
	return Vector3.new(-420, 0.5, 398)
end

function IntroSequenceController:_readRefs()
	local root = self.ship and (self.ship.root or (self.ship.model and self.ship.model.PrimaryPart)) or nil
	local rootCF = nil
	if root ~= nil then
		local ok, cf = pcall(function()
			return root.CFrame
		end)
		if ok and typeof(cf) == "CFrame" then
			rootCF = cf
		end
	end
	local bowPos = self:_getRefPos(self.ship and self.ship.bowRef, rootCF, Vector3.new(0, 0, -28))
	local sternPos = self:_getRefPos(self.ship and self.ship.sternRef, rootCF, Vector3.new(0, 0, 28))
	return bowPos, sternPos
end

function IntroSequenceController:_refreshGate()
	local now = os.clock()
	if now < self.gateCheckAt then
		return
	end
	self.gateCheckAt = now + 1.0
	local point, normal = resolveGate()
	if point == nil then
		return
	end
	if (point - self.planePoint).Magnitude > 0.05 or (normal - self.planeNormal).Magnitude > 0.05 then
		self.planePoint = point
		self.planeNormal = normal
		if self.crossing ~= nil and self.crossing.setPlane ~= nil then
			pcall(function()
				self.crossing:setPlane(point, normal)
			end)
		end
		self.gateResolvedFromPart = true
	end
end

function IntroSequenceController:_beginTransit()
	self.idleStart = nil
	self.transitStartTime = os.clock()
	self.elapsed = 0
	if self.sailing ~= nil then
		pcall(function()
			self.sailing:setIntroDrive(true, self.introSpeed)
		end)
		pcall(function()
			self.sailing:setSailingEnabled(false)
		end)
	end
	if self.ownership ~= nil and self.crew ~= nil then
		local helm = nil
		pcall(function()
			helm = self.crew:getHelmPlayer()
		end)
		pcall(function()
			self.ownership:setHelmPlayer(helm)
		end)
	end
	self:_enterState(STATES.TransitStarted)
end

function IntroSequenceController:_onBowCrossed(bowPos)
	self.bowCrossed = true
	self:_enterState(STATES.BowEntersWaterfall)
	if self.sailing ~= nil then
		pcall(function()
			self.sailing:setCurtainDrag(true)
		end)
		local gen = self.generation
		task.delay(self.curtainDragDuration, function()
			if self.generation == gen and self.started then
				pcall(function()
					self.sailing:setCurtainDrag(false)
				end)
			end
		end)
	end
	fireRemote(getRemotes(), "WaterfallLensEvent", "Bow")
	self:_fireTunnel("bow", bowPos, "Bow")
end

function IntroSequenceController:_onHullInside(bowPos)
	self:_enterState(STATES.HullInsideCurtain)
	self:_fireTunnel("hull", bowPos, "Hull")
end

function IntroSequenceController:_onSternCleared(sternPos)
	self.sternCleared = true
	if self.sailing ~= nil then
		pcall(function()
			self.sailing:setCurtainDrag(false)
		end)
		pcall(function()
			self.sailing:setIntroDrive(false)
		end)
		pcall(function()
			self.sailing:setSailingEnabled(true)
		end)
	end
	if self.ownership ~= nil and self.ownership.notifySternClear ~= nil then
		pcall(function()
			self.ownership:notifySternClear()
		end)
	end
	self:_fireTunnel("stern", sternPos, "Stern")
	local remotes = getRemotes()
	fireRemote(remotes, "IntroShipSternCleared")
	fireRemote(remotes, "ShipSternClear", sternPos)
	self:_enterState(STATES.SternClearsWaterfall)

	local gen = self.generation
	local revealDelay = self.worldRevealDelay
	local sailingDelay = self.normalSailingDelay
	task.delay(revealDelay, function()
		if self.generation ~= gen or not self.started then
			return
		end
		if self.state == STATES.SternClearsWaterfall then
			self:_enterState(STATES.WorldReveal)
		end
	end)
	task.delay(revealDelay + sailingDelay, function()
		if self.generation ~= gen or not self.started then
			return
		end
		if self.state == STATES.WorldReveal then
			self:_enterState(STATES.NormalSailing)
		end
	end)
end

function IntroSequenceController:_tickCaveIdle(now, crewCount)
	if crewCount <= 0 then
		return
	end
	if self.firstCrewSeated == nil then
		self.firstCrewSeated = now
	end
	if self.started and self.transitStartTime == nil then
		self.elapsed = 0
	end
	local ready = self.forceStartFlag
		or Workspace:GetAttribute("QA_ForceShipIntro") == true
		or next(self.readyPlayers) ~= nil
		or ((not self.requireClientReady) and (now - self.firstCrewSeated >= self.readyFallbackDelay))
	if not ready then
		return
	end
	if self.idleStart == nil then
		self.idleStart = now
	end
	if now - self.idleStart >= self.idleDelay then
		self:_beginTransit()
	end
end

function IntroSequenceController:_tickCrossing(now)
	if self.crossing == nil then
		return
	end
	if self.sternCleared then
		if self.transitStartTime ~= nil then
			self.elapsed = now - self.transitStartTime
		end
		return
	end
	local bowPos, sternPos = self:_readRefs()
	local ok, res = pcall(function()
		return self.crossing:update(bowPos, sternPos)
	end)
	if not ok or type(res) ~= "table" then
		return
	end
	self.lastBowDistance = res.bowDistance or 0
	self.lastSternDistance = res.sternDistance or 0
	if self.transitStartTime ~= nil then
		self.elapsed = now - self.transitStartTime
	end
	if res.bowCrossed and not self.bowCrossed then
		self:_onBowCrossed(bowPos)
	end
	if res.hullReported then
		self:_onHullInside(bowPos)
	end
	if res.sternCleared and not self.sternCleared then
		self:_onSternCleared(sternPos)
	end
end

function IntroSequenceController:_heartbeat(dt)
	if not self.started then
		return
	end
	local now = os.clock()
	self:_refreshGate()
	local crewCount = self:_getCrewCount()
	if self.state == STATES.CaveIdle then
		self:_tickCaveIdle(now, crewCount)
	elseif self.state == STATES.TransitStarted
		or self.state == STATES.BowEntersWaterfall
		or self.state == STATES.HullInsideCurtain
		or self.state == STATES.SternClearsWaterfall
	then
		self:_tickCrossing(now)
	end
	if self.state == STATES.TransitStarted and not self.bowCrossed then
		-- Also keep crossing updates flowing for TransitStarted (handled above).
	end
	if now - self.lastPublish >= 0.1 then
		self.lastPublish = now
		if self.state ~= STATES.CaveIdle or crewCount > 0 then
			self:_publish()
		end
	end
end

function IntroSequenceController:start()
	if self.started then
		return
	end
	self.started = true
	self.generation += 1
	self.state = STATES.CaveIdle
	self.readyPlayers = {}
	self.idleStart = nil
	self.transitStartTime = nil
	self.firstCrewSeated = nil
	self.bowCrossed = false
	self.sternCleared = false
	if self.crossing ~= nil and self.crossing.reset ~= nil then
		pcall(function()
			self.crossing:reset()
		end)
	end
	self:_publish()
	if self.hbConn ~= nil then
		pcall(function()
			self.hbConn:Disconnect()
		end)
	end
	self.hbConn = RunService.Heartbeat:Connect(function(dt)
		self:_heartbeat(dt)
	end)
end

function IntroSequenceController:stop()
	self.started = false
	self.generation += 1
	if self.hbConn ~= nil then
		pcall(function()
			self.hbConn:Disconnect()
		end)
		self.hbConn = nil
	end
end

function IntroSequenceController:notifyClientReady(player)
	if player ~= nil then
		self.readyPlayers[player] = true
	end
end

function IntroSequenceController:forceStart()
	self.forceStartFlag = true
	-- If crew is seated and we are still idle, shorten the idle wait start.
	if self.idleStart == nil and self:_getCrewCount() > 0 then
		self.idleStart = os.clock()
	end
end

function IntroSequenceController:getState()
	return self.state
end

function IntroSequenceController:getDebug()
	return {
		state = self.state,
		bowCrossed = self.bowCrossed,
		sternCleared = self.sternCleared,
		bowDistance = self.lastBowDistance,
		sternDistance = self.lastSternDistance,
		elapsed = self.elapsed,
	}
end

return IntroSequenceController
