--!nonstrict
--[[
ShipBuoyancyController - sample-point hydrostatic buoyancy + water drag for the
TEMPEST TIDE ship.

One RunService.PreSimulation connection drives 10 per-probe VectorForce
attachments.  Each probe:
  depth   = water.Height - probe.WorldPosition.Y
  rawLift = rho * g * area_i * clamp(depth, 0, maxSub)
  damp    = VerticalDampingRatio * rho * area_i * sqrt(g) * vRel.Y
  lift    = clamp(rawLift - damp, 0, AssemblyMass * g * MaxBuoyancyMultiplier * AreaWeight)
  drag    = -(LinearDrag * vRel + 0.5 * rho * QuadraticDrag * DragArea * |vRel| * vRel) * wetFraction
            capped to AssemblyMass * g * MaxDragMultiplier * AreaWeight
where area_i = totalPatchArea * AreaWeight and
totalPatchArea = BaseMass / (rho * TargetProbeDepth) is calibrated ONCE from the
final measured ship BaseMass (crew mass changes draft, never the patch area).
TargetProbeDepth is independent of the probe plane Y: nominal waterline =
ProbePlaneY + TargetProbeDepth (default -4.0 + 2.25 = -1.75).

WaterSurfaceSampler.sample(pos, workspace:GetServerTimeNow()) is the water
source (raw shared time).  Buoyancy is world-up only.
]]

local ShipBuoyancyController = {}
ShipBuoyancyController.__index = ShipBuoyancyController

local function finiteOr(value, fallback)
	if type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge then
		return value
	end
	return fallback
end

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

local function requireShared(name)
	local ok, mod = pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		local folder = rs:FindFirstChild("OceanShared")
		if folder ~= nil then
			local m = folder:FindFirstChild(name)
			if m ~= nil then
				return require(m)
			end
		end
		return nil
	end)
	if ok and mod ~= nil then
		return mod
	end
	local ok2, mod2 = pcall(function()
		return require("./" .. name)
	end)
	if ok2 then
		return mod2
	end
	return nil
end

-- Pure formulas (exported for tests) -------------------------------------------

--- Per-probe vertical lift force (RMU*studs/s^2) for submergence depth (>0 wet).
function ShipBuoyancyController.computeLift(depth, vRelY, area, rho, g, dampingRatio, maxLift)
	if depth == nil or depth <= 0 or area == nil or area <= 0 then
		return 0
	end
	local clampedDepth = depth
	if maxLift ~= nil and maxLift <= 0 then
		return 0
	end
	local lift = rho * g * area * clampedDepth
	local dampCoeff = dampingRatio * rho * area * math.sqrt(g)
	lift -= dampCoeff * (vRelY or 0)
	if lift < 0 then
		lift = 0
	elseif maxLift ~= nil and lift > maxLift then
		lift = maxLift
	end
	if lift ~= lift then
		return 0
	end
	return lift
end

--- Per-probe water drag vector (world space), capped to maxDrag magnitude.
function ShipBuoyancyController.computeDrag(vRelX, vRelY, vRelZ, dragArea, rho, linearDrag, quadraticDrag, wetFraction, maxDrag)
	if wetFraction == nil or wetFraction <= 0 then
		return 0, 0, 0
	end
	local speed = math.sqrt(vRelX * vRelX + vRelY * vRelY + vRelZ * vRelZ)
	if speed <= 1e-8 then
		return 0, 0, 0
	end
	local quadK = 0.5 * rho * quadraticDrag * dragArea * speed
	local linK = linearDrag
	local fx = -(linK * vRelX + quadK * vRelX) * wetFraction
	local fy = -(linK * vRelY + quadK * vRelY) * wetFraction
	local fz = -(linK * vRelZ + quadK * vRelZ) * wetFraction
	local mag = math.sqrt(fx * fx + fy * fy + fz * fz)
	if mag > maxDrag and mag > 0 then
		local s = maxDrag / mag
		fx *= s
		fy *= s
		fz *= s
	end
	if fx ~= fx or fy ~= fy or fz ~= fz then
		return 0, 0, 0
	end
	return fx, fy, fz
end

--- Bow impact score in [0, 2]; triggers above Buoyancy.BowImpactThreshold.
function ShipBuoyancyController.computeBowScore(vRelY, breaking, foamMask, submergenceFrac)
	local plunge = math.clamp(-(vRelY or 0) / 8.0, 0, 1)
	local b = math.clamp(breaking or 0, 0, 1)
	local f = math.clamp(foamMask or 0, 0, 1)
	local s = math.clamp(submergenceFrac or 0, 0, 1)
	local score = 0.55 * plunge + 0.25 * b + 0.20 * f + 0.15 * s
	if score ~= score then
		return 0
	end
	return math.clamp(score, 0, 2)
end

--- Pure pitch/roll attitude (degrees) from a ship CFrame. Pitch is positive
--- bow-up; roll is positive when starboard is raised (atan2(right.Y, up.Y)).
function ShipBuoyancyController.computeAttitude(cf)
	if cf == nil then
		return 0, 0
	end
	local okF, fwd = pcall(function() return cf.LookVector end)
	local okR, right = pcall(function() return cf.RightVector end)
	local okU, up = pcall(function() return cf.UpVector end)
	if not (okF and okR and okU) then
		return 0, 0
	end
	local pitch = math.deg(math.asin(math.clamp(finiteOr(fwd.Y, 0), -1, 1)))
	local roll = math.deg(math.atan2(finiteOr(right.Y, 0), math.max(1e-6, finiteOr(up.Y, 1))))
	return pitch, roll
end

-- Controller -------------------------------------------------------------------
function ShipBuoyancyController.new(ship, opts)
	opts = opts or {}
	local self = setmetatable({}, ShipBuoyancyController)
	self.ship = ship
	self.root = ship.root
	self.config = opts.config or requireSibling("ShipConfig")
	self.buoy = self.config.Buoyancy
	self.sampler = opts.sampler or requireShared("WaterSurfaceSampler")
	self.units = opts.units or requireShared("PhysicsUnits")
	self.onBowImpact = opts.onBowImpact
	self.enabled = true
	-- External-step mode: ShipPhysicsCoordinator owns the single PreSimulation
	-- loop and calls step(dt, context) with the shared per-step sample time.
	self.externalStep = opts.externalStep == true
	self._conn = nil
	self._destroyed = false
	self._totalPatchArea = nil
	self._baseMassUsed = nil
	self._publishAccum = 0
	self._impactCooldownUntil = -1
	self._debugFolder = nil
	self._debugFolderCheck = 0
	self._sampleTime = 0
	self._sampleScratch = {
		Height = 0,
		Normal = nil,
		Velocity = nil,
		Breaking = 0,
		BreakingPotential = 0,
		FoamMask = 0,
		Compression = 0,
		Valid = true,
	}
	self._zero = Vector3.zero

	self.probes = {}
	for i, p in ipairs(ship.probes) do
		local vf = Instance.new("VectorForce")
		vf.Name = "Buoyancy_" .. tostring(p.name)
		vf.Attachment0 = p.attachment
		vf.ApplyAtCenterOfMass = false
		vf.RelativeTo = Enum.ActuatorRelativeTo.World
		vf.Force = Vector3.zero
		vf.Parent = self.root
		self.probes[i] = {
			name = p.name,
			attachment = p.attachment,
			force = vf,
			areaWeight = p.areaWeight,
			dragArea = p.dragArea,
			maxSubmergence = p.maxSubmergence,
			isBow = p.isBow == true,
			isPort = p.isPort == true,
			sample = {},
		}
	end

	self.stats = {
		probeCount = #self.probes,
		baseMass = 0,
		assemblyMass = 0,
		patchArea = 0,
		totalLift = 0,
		weightForce = 0,
		liftToWeight = 0,
		floatError = 0,
		targetProbeDepth = 0,
		probePlaneY = 0,
		waterlineLocalY = 0,
		actualAvgProbeDepth = 0,
		avgRawDepth = 0,
		avgWaterHeight = 0,
		avgProbeWorldY = 0,
		comWorldY = 0,
		rootWorldY = 0,
		deckFreeboard = 0,
		draft = 0,
		wetFraction = 0,
		buoyancyMs = 0,
		samples = 0,
		lastImpactTime = 0,
		lastImpactScore = 0,
		lastImpactStrength = 0,
		lastImpactPosition = Vector3.zero,
	}
	return self
end

function ShipBuoyancyController:_getDebugFolder(ws)
	local now = os.clock()
	if self._debugFolder ~= nil and self._debugFolder.Parent ~= nil then
		return self._debugFolder
	end
	if self._debugFolder == nil or now - self._debugFolderCheck > 1.0 then
		self._debugFolderCheck = now
		local folder = ws:FindFirstChild("PoolDebug")
		if folder == nil then
			folder = Instance.new("Folder")
			folder.Name = "PoolDebug"
			folder.Parent = ws
		end
		self._debugFolder = folder
	end
	return self._debugFolder
end

function ShipBuoyancyController:_zeroAll()
	for i = 1, #self.probes do
		self.probes[i].force.Force = Vector3.zero
	end
end

function ShipBuoyancyController:start()
	if self._destroyed or self._conn ~= nil or self.externalStep then
		return
	end
	local RunService = game:GetService("RunService")
	self._conn = RunService.PreSimulation:Connect(function(dt)
		self:_step(dt)
	end)
end

--- Public coordinator entry point. Uses the shared per-step server timestamp
--- from `context.Now` when available so every probe samples one sea frame.
function ShipBuoyancyController:step(dt, context)
	return self:_step(dt, context)
end

function ShipBuoyancyController:stop()
	if self._conn ~= nil then
		self._conn:Disconnect()
		self._conn = nil
	end
	self:_zeroAll()
end

function ShipBuoyancyController:destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self:stop()
	for i = 1, #self.probes do
		local vf = self.probes[i].force
		if vf ~= nil then
			pcall(function()
				vf:Destroy()
			end)
		end
	end
	self.probes = {}
end

function ShipBuoyancyController:setEnabled(enabled)
	self.enabled = enabled == true
	if not self.enabled then
		self:_zeroAll()
	end
end

function ShipBuoyancyController:getStats()
	return self.stats
end

function ShipBuoyancyController:_step(dt, context)
	local root = self.root
	if root == nil or root.Parent == nil then
		return
	end
	if not self.enabled then
		return
	end
	local ws = workspace
	if ws == nil then
		return
	end
	local n = #self.probes
	if n == 0 then
		return
	end

	local startClock = os.clock()
	local buoy = self.buoy
	local rho = (self.units and self.units.WaterDensityRMUPerStud3) or buoy.WaterDensity or 1.0
	local g = ws.Gravity
	if type(g) ~= "number" or g <= 0 then
		g = (self.units and self.units.GravityStudsPerSecond2) or 35.02
	end
	local shipCfg = self.config.Ship or {}
	local targetDepth = root:GetAttribute("TargetProbeDepth")
		or shipCfg.TargetProbeDepth
		or buoy.TargetProbeDepth
		or root:GetAttribute("TargetDraft")
		or buoy.TargetDraft
		or 2.25
	targetDepth = finiteOr(targetDepth, 2.25)
	if targetDepth <= 0 then
		targetDepth = 2.25
	end
	local probePlaneY = finiteOr(root:GetAttribute("ShipProbePlaneY") or shipCfg.ProbePlaneY or -4.0, -4.0)
	local waterlineLocalY = finiteOr(root:GetAttribute("ShipWaterlineLocalY") or shipCfg.WaterlineLocalY or -1.75, -1.75)
	local deckLocalY = finiteOr(root:GetAttribute("ShipDeckY") or shipCfg.DeckY or 3.0, 3.0)
	local baseMass = root:GetAttribute("BaseMass")
	local okMass, assemblyMass = pcall(function()
		return root.AssemblyMass
	end)
	if not okMass or type(assemblyMass) ~= "number" or assemblyMass <= 0 or assemblyMass ~= assemblyMass then
		assemblyMass = (type(baseMass) == "number" and baseMass > 0) and baseMass or 1
	end
	if type(baseMass) ~= "number" or baseMass <= 0 or baseMass ~= baseMass then
		baseMass = assemblyMass
	end

	-- Calibrate total patch area ONCE from the final measured BaseMass and
	-- TargetProbeDepth (independent of the probe plane Y).
	if self._totalPatchArea == nil or self._baseMassUsed ~= baseMass then
		self._totalPatchArea = self.config.calibratePatchArea(baseMass, rho, targetDepth)
		self._baseMassUsed = baseMass
	end
	local totalPatchArea = self._totalPatchArea or 0
	if totalPatchArea <= 0 then
		return
	end

	local sampler = self.sampler
	local contextNow = if type(context) == "table" then context.Now else nil
	local sampleTime = if type(contextNow) == "number" and contextNow == contextNow and contextNow ~= math.huge and contextNow ~= -math.huge
		then contextNow
		else ws:GetServerTimeNow()
	self._sampleTime = sampleTime
	local dampingRatio = buoy.VerticalDampingRatio
	local linearDrag = buoy.LinearDrag
	local quadraticDrag = buoy.QuadraticDrag
	local maxBuoyMult = buoy.MaxBuoyancyMultiplier
	local maxDragMult = buoy.MaxDragMultiplier
	local gravityForce = assemblyMass * g
	-- computeDrag returns acceleration-scaled terms; convert with areaWeight
	-- (per-probe share) and multiply by mass when writing VectorForce.Force.
	local dragCapAccelTotal = g * maxDragMult

	local totalLift = 0
	local dragCapUsed = 0
	local wetCount = 0
	local portWetCount = 0
	local starboardWetCount = 0
	local bowWetCount = 0
	local submergenceSum = 0
	local actualDepthSum = 0
	local rawDepthSum = 0
	local waterHeightSum = 0
	local probeYSum = 0
	local bowScoreMax = 0
	local bowScorePos = nil
	local bowFallbackPos = nil

	for i = 1, n do
		local probe = self.probes[i]
		local att = probe.attachment
		local pos = att.WorldPosition
		local areaWeight = probe.areaWeight
		local area = totalPatchArea * areaWeight

		local water
		if sampler ~= nil and type(sampler.sample) == "function" then
			local okSample, result = pcall(sampler.sample, pos, sampleTime, probe.sample)
			water = if okSample and type(result) == "table" then result else nil
			if water == nil then
				local s = probe.sample
				s.Height = pos.Y
				s.Velocity = self._zero
				s.Breaking = 0
				s.FoamMask = 0
				s.Normal = nil
				s.Valid = false
				water = s
			end
		else
			local s = self._sampleScratch
			s.Height = 0
			s.Velocity = self._zero
			s.Breaking = 0
			s.FoamMask = 0
			s.Normal = nil
			s.Valid = true
			water = s
		end

		local waterHeight = water.Height or 0
		local rawDepth = waterHeight - pos.Y
		local maxSub = probe.maxSubmergence
		local clampedDepth = rawDepth
		if clampedDepth < 0 then
			clampedDepth = 0
		elseif clampedDepth > maxSub then
			clampedDepth = maxSub
		end

		local vPoint = root:GetVelocityAtPosition(pos)
		local waterVel = water.Velocity or self._zero
		local vRelX = vPoint.X - waterVel.X
		local vRelY = vPoint.Y - waterVel.Y
		local vRelZ = vPoint.Z - waterVel.Z

		local lift = 0
		local maxLift = gravityForce * maxBuoyMult * areaWeight
		if rawDepth > 0 then
			lift = ShipBuoyancyController.computeLift(clampedDepth, vRelY, area, rho, g, dampingRatio, maxLift)
		end

		local wetFraction = 0
		if rawDepth > 0 then
			wetFraction = clampedDepth / 0.75
			if wetFraction > 1 then
				wetFraction = 1
			end
			wetCount += 1
			if probe.isPort then
				portWetCount += 1
			else
				starboardWetCount += 1
			end
			if probe.isBow then
				bowWetCount += 1
			end
		end

		local dx, dy, dz = 0, 0, 0
		if wetFraction > 0 then
			local dragCap = dragCapAccelTotal * areaWeight
			if dragCap < 0 then
				dragCap = 0
			end
			local remaining = dragCapAccelTotal - dragCapUsed
			if remaining < dragCap then
				dragCap = if remaining > 0 then remaining else 0
			end
			dx, dy, dz = ShipBuoyancyController.computeDrag(
				vRelX, vRelY, vRelZ,
				probe.dragArea * areaWeight,
				rho,
				linearDrag * areaWeight,
				quadraticDrag,
				wetFraction,
				dragCap
			)
			local dmag = math.sqrt(dx * dx + dy * dy + dz * dz)
			dragCapUsed += dmag
		end

		probe.force.Force = Vector3.new(dx * assemblyMass, lift + dy * assemblyMass, dz * assemblyMass)

		totalLift += lift
		submergenceSum += rawDepth
		actualDepthSum += clampedDepth
		rawDepthSum += rawDepth
		waterHeightSum += waterHeight
		probeYSum += pos.Y

		if probe.isBow then
			if bowFallbackPos == nil then
				bowFallbackPos = pos
			end
			if rawDepth > 0 then
				local subFrac = clampedDepth / math.max(maxSub, 1e-3)
				local score = ShipBuoyancyController.computeBowScore(vRelY, water.Breaking, water.FoamMask, subFrac)
				if score > bowScoreMax then
					bowScoreMax = score
					bowScorePos = pos
				end
			end
		end
	end

	-- Bow impact detection (one call per cooldown window).
	local nowClock = os.clock()
	local threshold = buoy.BowImpactThreshold
	if bowScoreMax > threshold and nowClock >= self._impactCooldownUntil and bowScorePos ~= nil then
		self._impactCooldownUntil = nowClock + (buoy.BowImpactCooldown or 0.9)
		local strength = math.clamp(bowScoreMax * 1.6, 0.2, 2.2)
		self.stats.lastImpactTime = sampleTime
		self.stats.lastImpactScore = bowScoreMax
		self.stats.lastImpactStrength = strength
		self.stats.lastImpactPosition = bowScorePos
		if self.onBowImpact ~= nil then
			pcall(self.onBowImpact, bowScorePos, strength, bowScoreMax)
		end
	end

	local elapsedMs = finiteOr((os.clock() - startClock) * 1000, 0)
	local invN = 1 / n
	local actualAvgProbeDepth = finiteOr(actualDepthSum * invN, 0)
	local avgRawDepth = finiteOr(rawDepthSum * invN, 0)
	local avgWaterHeight = finiteOr(waterHeightSum * invN, 0)
	local avgProbeWorldY = finiteOr(probeYSum * invN, 0)
	local weightForce = finiteOr(assemblyMass * g, 0)
	local liftToWeight = if weightForce > 0 then finiteOr(totalLift / weightForce, 0) else 0
	local floatError = finiteOr(targetDepth - actualAvgProbeDepth, 0)
	local rootWorldY = finiteOr(root.Position.Y, 0)
	local comWorldY = rootWorldY
	pcall(function()
		local com = root.AssemblyCenterOfMass
		if com ~= nil then
			comWorldY = finiteOr(com.Y, rootWorldY)
		end
	end)
	local deckWorldPos = root.CFrame:PointToWorldSpace(Vector3.new(0, deckLocalY, 0))
	local deckWaterHeight = 0
	if sampler ~= nil and type(sampler.sample) == "function" then
		local ds = self._sampleScratch
		ds.Height = 0
		local okDeck, deckS = pcall(sampler.sample, deckWorldPos, sampleTime, ds)
		if okDeck and deckS ~= nil then
			deckWaterHeight = finiteOr(deckS.Height, 0)
		end
	end
	local deckFreeboard = finiteOr(deckWorldPos.Y - deckWaterHeight, 0)
	local wetFraction = finiteOr(wetCount * invN, 0)
	local pitchDeg, rollDeg = ShipBuoyancyController.computeAttitude(root.CFrame)
	local heaveOffset = finiteOr(rootWorldY - avgWaterHeight, 0)
	local stats = self.stats
	stats.probeCount = n
	stats.baseMass = baseMass
	stats.assemblyMass = assemblyMass
	stats.patchArea = totalPatchArea
	stats.totalLift = totalLift
	stats.weightForce = weightForce
	stats.liftToWeight = liftToWeight
	stats.floatError = floatError
	stats.targetProbeDepth = targetDepth
	stats.probePlaneY = probePlaneY
	stats.waterlineLocalY = waterlineLocalY
	stats.actualAvgProbeDepth = actualAvgProbeDepth
	stats.avgRawDepth = avgRawDepth
	stats.avgWaterHeight = avgWaterHeight
	stats.avgProbeWorldY = avgProbeWorldY
	stats.comWorldY = comWorldY
	stats.rootWorldY = rootWorldY
	stats.deckFreeboard = deckFreeboard
	stats.draft = finiteOr(submergenceSum * invN, 0)
	stats.wetFraction = wetFraction
	stats.portWetProbes = portWetCount
	stats.starboardWetProbes = starboardWetCount
	stats.bowWetProbes = bowWetCount
	stats.pitchDeg = pitchDeg
	stats.rollDeg = rollDeg
	stats.heaveOffset = heaveOffset
	stats.buoyancyMs = elapsedMs
	stats.samples += 1

	-- Publish PoolDebug attributes at StatsPublishInterval.
	self._publishAccum += dt or 0
	local publishInterval = buoy.StatsPublishInterval or 0.1
	if self._publishAccum >= publishInterval then
		self._publishAccum = 0
		local folder = self:_getDebugFolder(ws)
		if folder ~= nil then
			-- Legacy attributes (preserved).
			folder:SetAttribute("ShipProbeCount", n)
			folder:SetAttribute("ShipBaseMass", baseMass)
			folder:SetAttribute("ShipPatchArea", totalPatchArea)
			folder:SetAttribute("ShipDraft", stats.draft)
			folder:SetAttribute("ShipBuoyancySamples", stats.samples)
			folder:SetAttribute("ShipLastImpactPos", stats.lastImpactPosition)
			folder:SetAttribute("ShipLastImpactStrength", stats.lastImpactStrength)
			folder:SetAttribute("ShipLastImpactScore", stats.lastImpactScore)
			folder:SetAttribute("ShipLastImpactTime", stats.lastImpactTime)
			-- Waterline / buoyancy QA attributes.
			folder:SetAttribute("ShipTargetProbeDepth", targetDepth)
			folder:SetAttribute("ShipProbePlaneY", probePlaneY)
			folder:SetAttribute("ShipWaterlineLocalY", waterlineLocalY)
			folder:SetAttribute("ShipActualAvgProbeDepth", actualAvgProbeDepth)
			folder:SetAttribute("ShipAvgProbeRawDepth", avgRawDepth)
			folder:SetAttribute("ShipAvgWaterHeight", avgWaterHeight)
			folder:SetAttribute("ShipAvgProbeWorldY", avgProbeWorldY)
			folder:SetAttribute("ShipTotalLift", totalLift)
			folder:SetAttribute("ShipWeightForce", weightForce)
			folder:SetAttribute("ShipLiftToWeight", liftToWeight)
			folder:SetAttribute("ShipAssemblyMass", assemblyMass)
			folder:SetAttribute("ShipCOMWorldY", comWorldY)
			folder:SetAttribute("ShipRootWorldY", rootWorldY)
			folder:SetAttribute("ShipDeckFreeboard", deckFreeboard)
			folder:SetAttribute("ShipProbeWetFraction", wetFraction)
			folder:SetAttribute("ShipBuoyancyMs", elapsedMs)
			folder:SetAttribute("ShipFloatError", floatError)
			-- Seakeeping telemetry (six-DOF response + per-side/bow immersion).
			folder:SetAttribute("ShipPitchDeg", pitchDeg)
			folder:SetAttribute("ShipRollDeg", rollDeg)
			folder:SetAttribute("ShipHeaveOffset", heaveOffset)
			folder:SetAttribute("ShipPortWetProbes", portWetCount)
			folder:SetAttribute("ShipStarboardWetProbes", starboardWetCount)
			folder:SetAttribute("ShipBowWetProbes", bowWetCount)
		end
	end
end

return ShipBuoyancyController
