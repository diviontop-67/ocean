--!nonstrict
--[[
SurfaceLifeDirector - client-only ambient sea-life and sighting director
(Rev2 master sections 23, 40.4-40.6; Rev3 section 40).

Ambient layer only: local decorative birds, floating drift timber, rare whale
surface/blow sightings and a far distant schooner silhouette. No rewards, no
fishing catches, no monster damage, no inventory and no server physics.

Rules:
- Starts only during ActiveVoyage / MonsterEncounter (never tunnel/menu).
- Client-side deterministic scheduling from the voyage session/seed.
- Bounded active counts and object pools; templates resolved from
  ReplicatedStorage.TempestTideAssets.<Category> via EnvironmentAssetCatalog.
- Imported models are cloned + sanitized (anchored, massless, collisionless,
  non-query, non-touch, scripts stripped). No template is modified.
- Missing templates are reported honestly (warn once + PoolDebug attrs) and
  skipped. The user authors all surface-life models; no primitive substitute
  geometry is created. Missing hero and cosmetic keys remain explicit
  TemplateMissing / AssetVisualFallback=false states until templates land.
- Floats use the shared WaterSurfaceSampler clock + SurfaceMotionMath; never
  a private sine-wave sea. No per-frame instance creation/destruction.
]]

local SurfaceLifeDirector = {}
SurfaceLifeDirector.__index = SurfaceLifeDirector

local UPDATE_INTERVAL = 0.08 -- ~12.5 Hz decorative motion
local SPAWN_CHECK_INTERVAL = 1.0
local POOL_DEBUG_INTERVAL = 0.5
local MAX_BIRD_FLOCKS = 1
local MAX_TIMBER = 2
local MAX_WHALES = 1
local MAX_SCHOONERS = 1
local BIRD_FLOCK_DESKTOP = 6
local BIRD_FLOCK_MOBILE = 3
local GULL_KEYS = { "Bird_Gull_A", "Bird_StormPetrel_A" }
local ACTIVE_PHASES = { ActiveVoyage = true, MonsterEncounter = true }

-- Pure deterministic helpers -------------------------------------------------
local SEED_MOD = 2147483647

local function finiteNumber(value, fallback)
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return value
end

local function clamp(value, lo, hi)
	if value < lo then
		return lo
	elseif value > hi then
		return hi
	end
	return value
end

local function normalizeSeed(value)
	if type(value) == "string" then
		local hash = 5381
		for i = 1, #value do
			hash = (hash * 31 + string.byte(value, i)) % (SEED_MOD - 1)
		end
		return hash + 1
	end
	local n = math.floor(math.abs(finiteNumber(value, 1))) % (SEED_MOD - 1)
	return n + 1
end

local function nextState(state)
	local s = math.floor(math.abs(finiteNumber(state, 1))) % (SEED_MOD - 1)
	if s <= 0 then
		s = 1
	end
	return (s * 48271) % SEED_MOD
end

local function nextUnit(state)
	local s = nextState(state)
	return s / SEED_MOD, s
end

local Pure = {}
Pure.hashSeed = normalizeSeed

function Pure.nextRandom(state, lo, hi)
	local unit, nextS = nextUnit(finiteNumber(state, 1))
	local a = finiteNumber(lo, 0)
	local b = finiteNumber(hi, 1)
	if b < a then
		a, b = b, a
	end
	return a + (b - a) * unit, nextS
end

-- Deterministic initial sighting delays (seconds after ActiveVoyage begins).
function Pure.sightingSchedule(seed)
	local state = normalizeSeed(seed)
	local gull, s1 = Pure.nextRandom(state, 22, 44)
	local timber, s2 = Pure.nextRandom(s1, 55, 95)
	local petrel, s3 = Pure.nextRandom(s2, 120, 220)
	local gannet, s4 = Pure.nextRandom(s3, 150, 260)
	local whale, s5 = Pure.nextRandom(s4, 300, 500)
	local schoonerGap, s6 = Pure.nextRandom(s5, 80, 240)
	local schooner = whale + schoonerGap
	return {
		Gull = gull,
		Timber = timber,
		Petrel = petrel,
		Gannet = gannet,
		Whale = whale,
		Schooner = schooner,
		FinalState = s6,
	}
end

-- Pure spawn eligibility gate (tested from Lune).
function Pure.canSpawn(kind, params)
	params = if type(params) == "table" then params else {}
	local phase = params.Phase
	if ACTIVE_PHASES[phase] ~= true then
		return false, "InactivePhase"
	end
	if params.CameraUnderwater == true then
		return false, "Underwater"
	end
	if params.CameraInCave == true then
		return false, "InCave"
	end
	if params.MonsterActive == true then
		return false, "MonsterActive"
	end
	local active = tonumber(params.ActiveCount) or 0
	local cap = tonumber(params.Cap) or 1
	if active >= cap then
		return false, "CapReached"
	end
	local now = tonumber(params.Now) or 0
	local nextAt = tonumber(params.NextAt) or 0
	if now < nextAt then
		return false, "Cooldown"
	end
	if params.TemplateAvailable ~= true then
		return false, "TemplateMissing"
	end
	return true, "Ok"
end

function Pure.birdBank(elapsed, phase)
	local t = finiteNumber(elapsed, 0)
	local p = finiteNumber(phase, 0)
	return clamp(math.sin(t * 0.55 + p) * 0.28 + math.sin(t * 0.21 + p * 1.7) * 0.12, -0.6, 0.6)
end

-- Bird flock wing cycle: returns flutter angle 0..0.6 (0 = glide).
function Pure.wingFlapAngle(elapsed, phase)
	local t = finiteNumber(elapsed, 0)
	local p = finiteNumber(phase, 0)
	local cycle = (t + p * 0.7) % 3.6
	if cycle < 0.9 then
		return 0.06 + math.abs(math.sin(cycle * 11.5)) * 0.5
	end
	return 0.06
end

function Pure.whaleStage(elapsed)
	local t = clamp(finiteNumber(elapsed, 0), 0, 60)
	if t < 3.6 then
		local a = clamp(t / 3.6, 0, 1)
		return { Stage = "Rise", Visible = true, HeightOffset = -9 + a * 6.4, BlowActive = false, Done = false }
	elseif t < 6.9 then
		local a = clamp((t - 3.6) / 3.3, 0, 1)
		return { Stage = "Blow", Visible = true, HeightOffset = -2.6 + math.sin(a * math.pi) * 0.5, BlowActive = true, Done = false }
	elseif t < 12.5 then
		local a = clamp((t - 6.9) / 5.6, 0, 1)
		return { Stage = "Dive", Visible = true, HeightOffset = -2.6 - a * 10.5, BlowActive = false, Done = false }
	end
	return { Stage = "Done", Visible = false, HeightOffset = -13, BlowActive = false, Done = true }
end

function Pure.flockFormation(seed, count, mobile)
	local state = normalizeSeed(seed)
	local n = math.clamp(math.floor(finiteNumber(count, 4)), 1, 8)
	local out = {}
	for i = 1, n do
		local ox, s1 = Pure.nextRandom(state, -6.2, 6.2)
		local oy, s2 = Pure.nextRandom(s1, -2.2, 2.6)
		local oz, s3 = Pure.nextRandom(s2, -5.4, 5.4)
		local phase, s4 = Pure.nextRandom(s3, 0, math.pi * 2)
		state = s4
		out[i] = {
			Offset = { X = ox, Y = oy, Z = oz },
			Phase = phase,
			Scale = if mobile then 0.9 else 1.0,
		}
	end
	return out
end

SurfaceLifeDirector.Pure = Pure

-- Runtime helpers (Roblox only; resolved lazily so require is Lune-safe) ----
local function getService(name)
	local ok, svc = pcall(function()
		return game:GetService(name)
	end)
	if ok then
		return svc
	end
	return nil
end

local function resolveSiblingModule(name)
	local ok, mod = pcall(function()
		if script == nil or script.Parent == nil then
			return nil
		end
		local child = script.Parent:FindFirstChild(name)
		if child ~= nil then
			return require(child)
		end
		local rs = getService("ReplicatedStorage")
		if rs ~= nil then
			for _, folderName in ipairs({ "OceanShared", "GameplayShared" }) do
				local folder = rs:FindFirstChild(folderName)
				if folder ~= nil then
					local m = folder:FindFirstChild(name)
					if m ~= nil then
						return require(m)
					end
				end
			end
		end
		return nil
	end)
	if ok and type(mod) == "table" then
		return mod
	end
	return nil
end

local function sanitizeInstance(root)
	if root == nil then
		return
	end
	if root:IsA("BasePart") then
		root.Anchored = true
		root.Massless = true
		root.CanCollide = false
		root.CanTouch = false
		root.CanQuery = false
	end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.Massless = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") then
			pcall(function()
				d:Destroy()
			end)
		end
	end
end

local function collectParts(root)
	local parts = {}
	if root == nil then
		return parts
	end
	if root:IsA("BasePart") then
		table.insert(parts, root)
	end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	return parts
end

local function cacheWingRigs(root)
	local rig = {}
	if root == nil then
		return rig
	end
	for _, d in ipairs(root:GetDescendants()) do
		local lower = string.lower(d.Name)
		if d:IsA("Bone") then
			if string.find(lower, "wing") ~= nil then
				if string.find(lower, "l") ~= nil and rig.BoneL == nil then
					rig.BoneL = d
				elseif string.find(lower, "r") ~= nil and rig.BoneR == nil then
					rig.BoneR = d
				end
			end
		elseif d:IsA("BasePart") then
			if string.find(lower, "wing") ~= nil then
				if (string.find(lower, "l") ~= nil or string.find(lower, "left") ~= nil) and rig.PartL == nil then
					rig.PartL = d
				elseif (string.find(lower, "r") ~= nil or string.find(lower, "right") ~= nil) and rig.PartR == nil then
					rig.PartR = d
				end
			end
		end
	end
	return rig
end

-- Runtime controller ---------------------------------------------------------
function SurfaceLifeDirector.new(opts)
	local self = setmetatable({}, SurfaceLifeDirector)
	self.Opts = if type(opts) == "table" then opts else {}
	self.Started = false
	self.Destroyed = false
	self.Folder = nil
	self.Connections = {}
	self.UpdateAccum = 0
	self.SpawnAccum = 0
	self.DebugAccum = 0
	self.Elapsed = 0
	self.SessionId = nil
	self.Seed = 20261225
	self.Schedule = nil
	self.NextAt = {}
	self.BirdFlocks = {}
	self.TimberProps = {}
	self.Whales = {}
	self.Schooners = {}
	self.MissingKeys = {}
	self.MissingOrder = {}
	self.FallbackCount = 0
	self.LastUnderwater = false
	self.LastPhase = nil
	self.Sampler = nil
	self.Math = nil
	self.Catalog = nil
	self.Mobile = false
	self.Active = false
	return self
end

function SurfaceLifeDirector:_getService(name)
	return getService(name)
end

function SurfaceLifeDirector:_resolveModules()
	if self.Sampler == nil then
		self.Sampler = resolveSiblingModule("WaterSurfaceSampler")
	end
	if self.Math == nil then
		self.Math = resolveSiblingModule("SurfaceMotionMath")
	end
	if self.Catalog == nil then
		self.Catalog = resolveSiblingModule("EnvironmentAssetCatalog")
	end
end

function SurfaceLifeDirector:_poolDebug()
	local ws = self:_getService("Workspace")
	if ws == nil then
		return nil
	end
	local dbg = ws:FindFirstChild("PoolDebug")
	if dbg == nil then
		local ok, folder = pcall(function()
			local f = Instance.new("Folder")
			f.Name = "PoolDebug"
			f.Parent = ws
			return f
		end)
		if ok then
			dbg = folder
		end
	end
	return dbg
end

function SurfaceLifeDirector:_recordMissing(key)
	if key == nil or self.MissingKeys[key] == true then
		return
	end
	self.MissingKeys[key] = true
	table.insert(self.MissingOrder, key)
	warn(string.format("[SurfaceLifeDirector] model template missing: %s (asset-not-ready; skipped)", tostring(key)))
	self:_publishDebug()
end

function SurfaceLifeDirector:_ensureFolder()
	local ws = self:_getService("Workspace")
	if ws == nil then
		return nil
	end
	local folder = ws:FindFirstChild("ClientSurfaceLife")
	if folder == nil or not folder:IsA("Folder") then
		if folder ~= nil then
			pcall(function()
				folder:Destroy()
			end)
		end
		folder = Instance.new("Folder")
		folder.Name = "ClientSurfaceLife"
		folder.Parent = ws
		for _, childName in ipairs({ "Birds", "Timber", "Whales", "Schooners" }) do
			local sub = Instance.new("Folder")
			sub.Name = childName
			sub.Parent = folder
		end
	end
	self.Folder = folder
	return folder
end

function SurfaceLifeDirector:_subFolder(name)
	local folder = self.Folder
	if folder == nil then
		return nil
	end
	local sub = folder:FindFirstChild(name)
	if sub == nil then
		sub = Instance.new("Folder")
		sub.Name = name
		sub.Parent = folder
	end
	return sub
end

function SurfaceLifeDirector:_resolveTemplate(key)
	local catalog = self.Catalog
	if catalog == nil or type(catalog.resolveTemplate) ~= "function" then
		return nil
	end
	local rs = self:_getService("ReplicatedStorage")
	return catalog.resolveTemplate(rs, key)
end

function SurfaceLifeDirector:_readContext()
	local ws = self:_getService("Workspace")
	local cam = ws ~= nil and ws.CurrentCamera or nil
	local phase = ws ~= nil and ws:GetAttribute("TT_VoyagePhase") or nil
	local players = self:_getService("Players")
	local localPlayer = players ~= nil and players.LocalPlayer or nil
	local sessionId = nil
	if localPlayer ~= nil then
		sessionId = localPlayer:GetAttribute("VoyageSessionId")
	end
	if type(sessionId) ~= "string" or sessionId == "" then
		sessionId = ws ~= nil and (ws:GetAttribute("TT_VoyageSessionId") or ws:GetAttribute("VoyageSessionId")) or nil
	end
	local underwater = ws ~= nil and ws:GetAttribute("OceanCameraUnderwater") == true
	local inCave = ws ~= nil and ws:GetAttribute("OceanCameraInCave") == true
	local ship = ws ~= nil and ws:FindFirstChild("ExistingShip") or nil
	local root = nil
	if ship ~= nil and ship:IsA("Model") then
		root = ship.PrimaryPart or ship:FindFirstChild("ShipRoot")
	end
	-- MonsterEncounterService publishes TT_MonsterActive on ShipRoot and
	-- PoolDebug; accept an explicit Workspace mirror as well.
	local monsterActive = ws ~= nil and ws:GetAttribute("TT_MonsterActive") == true
	if monsterActive ~= true and root ~= nil then
		monsterActive = root:GetAttribute("TT_MonsterActive") == true
	end
	if monsterActive ~= true and ws ~= nil then
		local dbg = ws:FindFirstChild("PoolDebug")
		if dbg ~= nil then
			monsterActive = dbg:GetAttribute("TT_MonsterActive") == true
		end
	end
	local center = nil
	if root ~= nil and root:IsA("BasePart") then
		center = root.Position
	elseif cam ~= nil then
		center = cam.CFrame.Position
	end
	if center == nil then
		center = Vector3.zero
	end
	local forward = Vector3.new(0, 0, -1)
	if root ~= nil and root:IsA("BasePart") then
		local lv = root.CFrame.LookVector
		forward = Vector3.new(lv.X, 0, lv.Z)
	elseif cam ~= nil then
		local lv = cam.CFrame.LookVector
		forward = Vector3.new(lv.X, 0, lv.Z)
	end
	if forward.Magnitude < 1e-4 then
		forward = Vector3.new(0, 0, -1)
	else
		forward = forward.Unit
	end
	return {
		Workspace = ws,
		Camera = cam,
		Phase = phase,
		SessionId = sessionId,
		Underwater = underwater,
		InCave = inCave,
		MonsterActive = monsterActive,
		ShipRoot = root,
		Center = center,
		Forward = forward,
	}
end

function SurfaceLifeDirector:_readWind()
	local ws = self:_getService("Workspace")
	local w = ws ~= nil and ws.GlobalWind or Vector3.zero
	local h = Vector3.new(w.X, 0, w.Z)
	if h.Magnitude < 1e-3 then
		return Vector3.new(0, 0, 1), h
	end
	return h.Unit, h
end

function SurfaceLifeDirector:_ensureSchedule(ctx)
	local sessionId = ctx.SessionId
	if self.Schedule ~= nil and self.SessionId == sessionId then
		return
	end
	if self.Schedule ~= nil then
		self:_clearAll()
	end
	self.SessionId = sessionId
	local seedSource = if sessionId ~= nil and sessionId ~= "" then sessionId else ("voyage-" .. tostring(self.Elapsed))
	local state = normalizeSeed(seedSource)
	local mixed = (state * 48271 + 17) % SEED_MOD
	self.Seed = if mixed > 0 then mixed else 1977
	self.Schedule = Pure.sightingSchedule(self.Seed)
	self.NextAt = {
		Gull = self.Schedule.Gull,
		Petrel = self.Schedule.Petrel,
		Timber = self.Schedule.Timber,
		Whale = self.Schedule.Whale,
		Schooner = self.Schedule.Schooner,
		Gannet = self.Schedule.Gannet,
	}
	self.Elapsed = 0
end

function SurfaceLifeDirector:_spawnAnchor(ctx, minDist, maxDist, side)
	local ws = ctx.Workspace
	if ws == nil then
		return ctx.Center + ctx.Forward * ((minDist + maxDist) * 0.5)
	end
	local state = nextState(self.Seed + math.floor(self.Elapsed * 13) + #self.BirdFlocks * 97 + #self.TimberProps * 53 + 1)
	local dist, s1 = Pure.nextRandom(state, minDist, maxDist)
	local lateral, _ = Pure.nextRandom(s1, -0.75, 0.75)
	local fwd = ctx.Forward
	local right = Vector3.new(-fwd.Z, 0, fwd.X)
	local base = ctx.Center + fwd * dist + right * (dist * lateral)
	if side ~= nil then
		base += right * (side * dist * 0.55)
	end
	return Vector3.new(base.X, 0, base.Z)
end

function SurfaceLifeDirector:_hideModel(model, hide)
	if model == nil then
		return
	end
	local m = if hide then 1 else 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			pcall(function()
				d.LocalTransparencyModifier = m
			end)
		end
	end
end

-- Bird flocks ----------------------------------------------------------------
function SurfaceLifeDirector:_spawnBirdFlock(ctx, speciesKey, opts)
	opts = if type(opts) == "table" then opts else {}
	local visualKey = speciesKey
	local template = self:_resolveTemplate(visualKey)
	if template == nil then
		self:_recordMissing(visualKey)
		return false
	end
	local parent = self:_subFolder("Birds")
	if parent == nil then
		return false
	end
	local count = if self.Mobile then BIRD_FLOCK_MOBILE else BIRD_FLOCK_DESKTOP
	if opts.Count ~= nil then
		count = math.clamp(math.floor(opts.Count), 1, 6)
	end
	local seed = nextState(self.Seed + math.floor(self.Elapsed * 29) + #self.BirdFlocks * 43 + 1)
	local formation = Pure.flockFormation(seed, count, self.Mobile)
	local windDir, windVec = self:_readWind()
	local baseAngle = math.atan2(windDir.Z, windDir.X)
	local turn, s2 = Pure.nextRandom(seed, -0.7, 0.7)
	local dirAngle = baseAngle + turn
	local dir = Vector3.new(math.cos(dirAngle), 0, math.sin(dirAngle))
	local speed = select(1, Pure.nextRandom(s2, 16, 27))
	local origin
	if opts.Center ~= nil then
		origin = opts.Center
	else
		origin = self:_spawnAnchor(ctx, 85, 185, if opts.Side ~= nil then opts.Side else nil)
	end
	local altitude = if opts.Altitude ~= nil then opts.Altitude else select(1, Pure.nextRandom(nextState(s2), 11, 28))
	local life = if opts.Life ~= nil then opts.Life else select(1, Pure.nextRandom(nextState(s2 + 7), 24, 42))
	local flock = {
		Species = visualKey,
		Origin = Vector3.new(origin.X, 0, origin.Z),
		Dir = dir,
		Speed = speed,
		Altitude = altitude,
		Age = 0,
		Life = life,
		Birds = {},
		Seed = seed,
		Fallback = false,
		Orbit = opts.Orbit == true,
		OrbitCenter = if opts.Center ~= nil then Vector3.new(opts.Center.X, 0, opts.Center.Z) else nil,
		OrbitRadius = if opts.Orbit == true then select(1, Pure.nextRandom(seed + 3, 18, 34)) else 0,
	}
	for i, slot in ipairs(formation) do
		local model = nil
		local okClone, cloned = pcall(function()
			return template:Clone()
		end)
		if okClone and cloned ~= nil then
			model = cloned
			sanitizeInstance(model)
			model.Name = visualKey .. "_" .. tostring(i)
			model.Parent = parent
			model:SetAttribute("AssetVisualFallback", false)
		end
		if model ~= nil then
			model:SetAttribute("SightingKind", "BirdFlock")
			model:SetAttribute("SpeciesKey", visualKey)
			model:SetAttribute("AssetKey", visualKey)
			model:SetAttribute("AssetVisualFallback", false)
			local rig = cacheWingRigs(model)
			table.insert(flock.Birds, {
				Model = model,
				Offset = slot.Offset,
				Phase = slot.Phase,
				Scale = slot.Scale,
				Rig = rig,
				Parts = collectParts(model),
				BaseTransparency = 0,
			})
		end
	end
	if #flock.Birds == 0 then
		return false
	end
	table.insert(self.BirdFlocks, flock)
	return true
end

function SurfaceLifeDirector:_updateBirdFlock(flock, dt, ctx)
	flock.Age += dt
	if flock.Age >= flock.Life then
		return false
	end
	local now = ctx.Workspace ~= nil and ctx.Workspace:GetServerTimeNow() or os.clock()
	local t = flock.Age
	local center
	if flock.Orbit and flock.OrbitCenter ~= nil then
		local ang = t * 0.22 + (flock.Seed % 100) * 0.01
		center = flock.OrbitCenter + Vector3.new(math.cos(ang) * flock.OrbitRadius, 0, math.sin(ang) * flock.OrbitRadius)
	else
		center = flock.Origin + flock.Dir * (flock.Speed * t)
	end
	local hide = ctx.Underwater == true or ctx.InCave == true
	for _, bird in ipairs(flock.Birds) do
		local model = bird.Model
		if model ~= nil and model.Parent ~= nil then
			local o = bird.Offset
			local flank = math.sin(t * 0.6 + bird.Phase) * 1.8
			local rise = math.sin(t * 0.45 + bird.Phase * 1.3) * 1.1
			local pos = center + Vector3.new(o.X + flank, 0, o.Z)
			local sample = nil
			if self.Sampler ~= nil then
				local okS, reported = pcall(function()
					return self.Sampler.sample(Vector3.new(pos.X, 0, pos.Z), now, {})
				end)
				if okS and type(reported) == "table" and finiteNumber(reported.Height, nil) ~= nil then
					sample = reported
				end
			end
			local waterY = if sample ~= nil then finiteNumber(sample.Height, 0) else 0
			local wy = waterY + flock.Altitude + o.Y + rise
			pos = Vector3.new(pos.X, wy, pos.Z)
			local dir = flock.Dir
			if flock.Orbit and flock.OrbitCenter ~= nil then
				local tangent = Vector3.new(-(pos.Z - flock.OrbitCenter.Z), 0, pos.X - flock.OrbitCenter.X)
				if tangent.Magnitude > 1e-3 then
					dir = tangent.Unit
				end
			end
			local bank = Pure.birdBank(t, bird.Phase)
			local lookTarget = pos + dir
			if (lookTarget - pos).Magnitude < 1e-3 then
				lookTarget = pos + Vector3.new(0, 0, -1)
			end
			local baseCF = CFrame.lookAt(pos, lookTarget, Vector3.yAxis) * CFrame.Angles(0, 0, bank)
			pcall(function()
				model:PivotTo(baseCF)
			end)
			local rig = bird.Rig
			if type(rig) == "table" then
				local flap = Pure.wingFlapAngle(t, bird.Phase)
				if rig.BoneL ~= nil then
					pcall(function()
						rig.BoneL.Transform = CFrame.Angles(0, 0, flap)
					end)
				end
				if rig.BoneR ~= nil then
					pcall(function()
						rig.BoneR.Transform = CFrame.Angles(0, 0, -flap)
					end)
				end
			end
			self:_hideModel(model, hide)
		end
	end
	return true
end

-- Floating drift timber ------------------------------------------------------
function SurfaceLifeDirector:_spawnTimber(ctx)
	local visualKey = "Surface_DriftTimber_A"
	local template = self:_resolveTemplate(visualKey)
	if template == nil then
		self:_recordMissing(visualKey)
		return false
	end
	local parent = self:_subFolder("Timber")
	if parent == nil then
		return false
	end
	local origin = self:_spawnAnchor(ctx, 55, 120, 1)
	local seed = nextState(self.Seed + math.floor(self.Elapsed * 19) + #self.TimberProps * 31 + 3)
	local yaw, _ = Pure.nextRandom(seed, 0, math.pi * 2)
	local okClone, model = pcall(function()
		return template:Clone()
	end)
	if not okClone or model == nil then
		self:_recordMissing(visualKey)
		return false
	end
	sanitizeInstance(model)
	model.Parent = parent
	model.Name = "DriftTimber_" .. tostring(#self.TimberProps + 1)
	model:SetAttribute("SightingKind", "DriftTimber")
	model:SetAttribute("AssetKey", visualKey)
	model:SetAttribute("AssetVisualFallback", false)
	self.TimberProps[#self.TimberProps + 1] = {
		Model = model,
		Origin = origin,
		Yaw = yaw,
		Age = 0,
		Life = select(1, Pure.nextRandom(nextState(seed), 70, 125)),
		Seed = seed,
		Parts = collectParts(model),
		CurrentPivot = nil,
		Samples = { Bow = {}, Stern = {}, Port = {}, Starboard = {} },
		Fallback = false,
	}
	return true
end

function SurfaceLifeDirector:_updateTimber(prop, dt, ctx)
	prop.Age += dt
	if prop.Age >= prop.Life then
		return false
	end
	local ws = ctx.Workspace
	local now = if ws ~= nil then ws:GetServerTimeNow() else os.clock()
	local windDir, windVec = self:_readWind()
	local drift = Vector3.zero
	local sampler = self.Sampler
	local sampleTable = prop.Samples
	local len, beam = 4.2, 1.6
	if sampler ~= nil and type(sampler.sample) == "function" then
		local probes = {
			Bow = Vector3.new(0, 0, -len * 0.5),
			Stern = Vector3.new(0, 0, len * 0.5),
			Port = Vector3.new(-beam * 0.5, 0, 0),
			Starboard = Vector3.new(beam * 0.5, 0, 0),
		}
		local yawCF = CFrame.new(prop.Origin) * CFrame.Angles(0, prop.Yaw, 0)
		for role, localPos in pairs(probes) do
			local worldPos = yawCF:PointToWorldSpace(localPos)
			local okS, reported = pcall(function()
				return sampler.sample(Vector3.new(worldPos.X, 0, worldPos.Z), now, sampleTable[role] or {})
			end)
			sampleTable[role] = if okS and type(reported) == "table" then reported else {}
		end
	end
	if self.Math ~= nil and type(self.Math.deterministicDrift) == "function" then
		drift = self.Math.deterministicDrift(prop.Seed, prop.Age, windVec, 0.0022, Vector3.zero, 1.3)
	end
	local center = Vector3.new(prop.Origin.X + drift.X, 0, prop.Origin.Z + drift.Z)
	local targetPivot = nil
	if self.Math ~= nil and type(self.Math.solveFloatPose) == "function" then
		local pose = self.Math.solveFloatPose(center, prop.Yaw, nil, sampleTable, len, beam, 0.05)
		targetPivot = pose ~= nil and pose.CFrame or nil
	end
	if targetPivot == nil then
		local h = finiteNumber(sampleTable.Bow and sampleTable.Bow.Height, 0)
		targetPivot = CFrame.new(center.X, h, center.Z) * CFrame.Angles(0, prop.Yaw, 0)
	end
	if prop.CurrentPivot == nil then
		prop.CurrentPivot = targetPivot
	else
		local alpha = 1 - math.exp(-dt * 2.6)
		prop.CurrentPivot = prop.CurrentPivot:Lerp(targetPivot, alpha)
	end
	pcall(function()
		prop.Model:PivotTo(prop.CurrentPivot)
	end)
	self:_hideModel(prop.Model, ctx.Underwater == true or ctx.InCave == true)
	return true
end

-- Rare whale surfacing -------------------------------------------------------
function SurfaceLifeDirector:_spawnWhale(ctx)
	local visualKey = "MarineMammal_Humpback_A"
	local template = self:_resolveTemplate(visualKey)
	if template == nil then
		self:_recordMissing(visualKey)
		return false
	end
	local parent = self:_subFolder("Whales")
	if parent == nil then
		return false
	end
	local okClone, model = pcall(function()
		return template:Clone()
	end)
	if not okClone or model == nil then
		self:_recordMissing(visualKey)
		return false
	end
	sanitizeInstance(model)
	model.Parent = parent
	model.Name = "WhaleSighting"
	model:SetAttribute("SightingKind", "WhaleBlow")
	model:SetAttribute("AssetKey", visualKey)
	model:SetAttribute("AssetVisualFallback", false)
	local origin = self:_spawnAnchor(ctx, 250, 440, 1)
	-- Emit the blow once at the Blow stage; no persistent emitter churn.
	local emitterPart = nil
	local okEmitter, made = pcall(function()
		local p = Instance.new("Part")
		p.Name = "WhaleBlowEmitter"
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Transparency = 1
		p.Size = Vector3.new(0.2, 0.2, 0.2)
		p.Parent = model
		local att = Instance.new("Attachment")
		att.Name = "Blowhole"
		att.Position = Vector3.new(0, 1.4, 0)
		att.Parent = p
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "BlowMist"
		pe.Enabled = false
		pe.Rate = 0
		pe.Lifetime = NumberRange.new(0.9, 1.8)
		pe.Speed = NumberRange.new(5, 10)
		pe.SpreadAngle = Vector2.new(28, 28)
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.5),
			NumberSequenceKeypoint.new(0.35, 2.6),
			NumberSequenceKeypoint.new(1, 3.4),
		})
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.18),
			NumberSequenceKeypoint.new(0.55, 0.5),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Color = ColorSequence.new(Color3.fromRGB(224, 232, 236))
		pe.LightEmission = 0.1
		pe.Parent = att
		return p
	end)
	if okEmitter then
		emitterPart = made
	end
	local windDir = self:_readWind()
	local angle = math.atan2(windDir.Z, windDir.X) + 0.8
	table.insert(self.Whales, {
		Model = model,
		Origin = origin,
		Dir = Vector3.new(math.cos(angle), 0, math.sin(angle)),
		Age = 0,
		Life = 13.0,
		BlowEmitted = false,
		Emitter = emitterPart,
		Parts = collectParts(model),
	})
	return true
end

function SurfaceLifeDirector:_updateWhale(whale, dt, ctx)
	whale.Age += dt
	if whale.Age >= whale.Life then
		return false
	end
	local stage = Pure.whaleStage(whale.Age)
	local ws = ctx.Workspace
	local now = if ws ~= nil then ws:GetServerTimeNow() else os.clock()
	local travel = whale.Origin + whale.Dir * (whale.Age * 2.4)
	local h = 0
	if self.Sampler ~= nil and type(self.Sampler.sample) == "function" then
		local okS, reported = pcall(function()
			return self.Sampler.sample(Vector3.new(travel.X, 0, travel.Z), now, {})
		end)
		if okS and type(reported) == "table" then
			h = finiteNumber(reported.Height, 0)
		end
	end
	local yaw = math.atan2(-whale.Dir.X, -whale.Dir.Z)
	local roll = clamp(math.sin(whale.Age * 0.42) * 0.18, -0.3, 0.3)
	local cf = CFrame.new(travel.X, h + stage.HeightOffset, travel.Z)
		* CFrame.Angles(0, yaw, 0)
		* CFrame.Angles(0, 0, roll)
	pcall(function()
		whale.Model:PivotTo(cf)
	end)
	if stage.BlowActive and not whale.BlowEmitted and whale.Emitter ~= nil then
		whale.BlowEmitted = true
		pcall(function()
			local att = whale.Emitter:FindFirstChild("Blowhole")
			local pe = att ~= nil and att:FindFirstChild("BlowMist") or nil
			if pe ~= nil and pe:IsA("ParticleEmitter") then
				pe:Emit(22)
			end
		end)
	end
	self:_hideModel(whale.Model, ctx.Underwater == true or ctx.InCave == true)
	return true
end

-- Rare distant schooner silhouette ------------------------------------------
function SurfaceLifeDirector:_spawnSchooner(ctx)
	local visualKey = "DistantSchooner_Silhouette_A"
	local template = self:_resolveTemplate(visualKey)
	if template == nil then
		self:_recordMissing(visualKey)
		return false
	end
	local parent = self:_subFolder("Schooners")
	if parent == nil then
		return false
	end
	local okClone, model = pcall(function()
		return template:Clone()
	end)
	if not okClone or model == nil then
		self:_recordMissing(visualKey)
		return false
	end
	sanitizeInstance(model)
	model.Parent = parent
	model.Name = "DistantSchooner"
	model:SetAttribute("SightingKind", "DistantSchooner")
	model:SetAttribute("AssetKey", visualKey)
	model:SetAttribute("AssetVisualFallback", false)
	local forward = ctx.Forward
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local dist = select(1, Pure.nextRandom(nextState(self.Seed + 99), 460, 660))
	local lateral = select(1, Pure.nextRandom(nextState(self.Seed + 111), -260, 260))
	local origin = ctx.Center + forward * dist + right * lateral
	local dir = if lateral >= 0 then right * -1 else right
	local speed = select(1, Pure.nextRandom(nextState(self.Seed + 123), 2.4, 4.6))
	table.insert(self.Schooners, {
		Model = model,
		Origin = Vector3.new(origin.X, 0, origin.Z),
		Dir = dir,
		Speed = speed,
		Age = 0,
		Life = 60,
	})
	return true
end

function SurfaceLifeDirector:_updateSchooner(entry, dt, ctx)
	entry.Age += dt
	if entry.Age >= entry.Life then
		return false
	end
	local ws = ctx.Workspace
	local now = if ws ~= nil then ws:GetServerTimeNow() else os.clock()
	local pos = entry.Origin + entry.Dir * (entry.Speed * entry.Age)
	local h = 0
	if self.Sampler ~= nil and type(self.Sampler.sample) == "function" then
		local okS, reported = pcall(function()
			return self.Sampler.sample(Vector3.new(pos.X, 0, pos.Z), now, {})
		end)
		if okS and type(reported) == "table" then
			h = finiteNumber(reported.Height, 0)
		end
	end
	local yaw = math.atan2(-entry.Dir.X, -entry.Dir.Z)
	local cf = CFrame.new(pos.X, h + 0.4, pos.Z) * CFrame.Angles(0, yaw, 0)
	pcall(function()
		entry.Model:PivotTo(cf)
	end)
	self:_hideModel(entry.Model, ctx.Underwater == true or ctx.InCave == true)
	return true
end

-- Lifecycle / update loop ---------------------------------------------------
function SurfaceLifeDirector:_clearBirds()
	for i = #self.BirdFlocks, 1, -1 do
		local flock = self.BirdFlocks[i]
		for _, bird in ipairs(flock.Birds or {}) do
			if bird.Model ~= nil then
				pcall(function()
					bird.Model:Destroy()
				end)
			end
		end
	end
	table.clear(self.BirdFlocks)
end

function SurfaceLifeDirector:_clearTimber()
	for i = #self.TimberProps, 1, -1 do
		local prop = self.TimberProps[i]
		if prop.Model ~= nil then
			pcall(function()
				prop.Model:Destroy()
			end)
		end
	end
	table.clear(self.TimberProps)
end

function SurfaceLifeDirector:_clearWhales()
	for i = #self.Whales, 1, -1 do
		local whale = self.Whales[i]
		if whale.Model ~= nil then
			pcall(function()
				whale.Model:Destroy()
			end)
		end
	end
	table.clear(self.Whales)
end

function SurfaceLifeDirector:_clearSchooners()
	for i = #self.Schooners, 1, -1 do
		local entry = self.Schooners[i]
		if entry.Model ~= nil then
			pcall(function()
				entry.Model:Destroy()
			end)
		end
	end
	table.clear(self.Schooners)
end

function SurfaceLifeDirector:_clearAll()
	self:_clearBirds()
	self:_clearTimber()
	self:_clearWhales()
	self:_clearSchooners()
end

function SurfaceLifeDirector:_publishDebug()
	local dbg = self:_poolDebug()
	local active = #self.BirdFlocks + #self.TimberProps + #self.Whales + #self.Schooners
	if dbg ~= nil then
		pcall(function()
			dbg:SetAttribute("SurfaceLifeActive", self.Started and self.Active or false)
			dbg:SetAttribute("SurfaceLifeBirds", #self.BirdFlocks)
			dbg:SetAttribute("SurfaceLifeTimber", #self.TimberProps)
			dbg:SetAttribute("SurfaceLifeWhale", #self.Whales)
			dbg:SetAttribute("SurfaceLifeSchooner", #self.Schooners)
			dbg:SetAttribute("SurfaceLifeSightings", active)
			dbg:SetAttribute("SurfaceLifeFallbacks", self.FallbackCount)
			dbg:SetAttribute("SurfaceLifeMissingKeys", table.concat(self.MissingOrder, ","))
			dbg:SetAttribute("SurfaceLifeMissingCount", #self.MissingOrder)
		end)
	end
end

function SurfaceLifeDirector:_trySpawns(ctx)
	local activeBirds = #self.BirdFlocks
	local activeTimber = #self.TimberProps
	local activeWhales = #self.Whales
	local activeSchooners = #self.Schooners
	local stage = ctx.Workspace ~= nil and tostring(ctx.Workspace:GetAttribute("StormWeatherStage") or "") or ""
	local base = {
		Phase = ctx.Phase,
		CameraUnderwater = ctx.Underwater,
		CameraInCave = ctx.InCave,
		MonsterActive = ctx.MonsterActive,
		Now = self.Elapsed,
	}

	-- Gull / storm petrel flock
	local species = if stage == "Squall" or stage == "Extreme" then "Bird_StormPetrel_A" else "Bird_Gull_A"
	local nextBirdAt = if species == "Bird_StormPetrel_A" then (self.NextAt.Petrel or 180) else (self.NextAt.Gull or 30)
	local birdTemplate = self:_resolveTemplate(species)
	local canBird, birdReason = Pure.canSpawn("Bird", {
		Phase = base.Phase,
		CameraUnderwater = base.CameraUnderwater,
		CameraInCave = base.CameraInCave,
		MonsterActive = base.MonsterActive,
		ActiveCount = activeBirds,
		Cap = MAX_BIRD_FLOCKS,
		Now = base.Now,
		NextAt = nextBirdAt,
		TemplateAvailable = birdTemplate ~= nil,
	})
	if canBird then
		local okSpawn = self:_spawnBirdFlock(ctx, species)
		if okSpawn then
			if species == "Bird_StormPetrel_A" then
				self.NextAt.Petrel = self.Elapsed + select(1, Pure.nextRandom(nextState(self.Seed + 17), 150, 300))
			else
				self.NextAt.Gull = self.Elapsed + select(1, Pure.nextRandom(nextState(self.Seed + 23), 150, 300))
			end
		else
			self.NextAt.Gull = self.Elapsed + 25
		end
	elseif birdReason == "TemplateMissing" and self.Elapsed >= nextBirdAt then
		self:_recordMissing(species)
		self.NextAt.Gull = self.Elapsed + 45
	elseif birdReason == "Cooldown" and activeBirds == 0 and self.Elapsed >= nextBirdAt then
		-- Cooldown already handled above; keep timer.
	end

	-- Gannet feeding flock above an active surface fish shoal
	local ws = ctx.Workspace
	if ws ~= nil and ws:GetAttribute("TT_FishShoalActive") == true and typeof(ws:GetAttribute("TT_FishShoalPosition")) == "Vector3" then
		local shoalPos = ws:GetAttribute("TT_FishShoalPosition")
		local gannetTemplate = self:_resolveTemplate("Bird_Gannet_A")
		local canGannet = Pure.canSpawn("Gannet", {
			Phase = base.Phase,
			CameraUnderwater = base.CameraUnderwater,
			CameraInCave = base.CameraInCave,
			MonsterActive = base.MonsterActive,
			ActiveCount = activeBirds,
			Cap = MAX_BIRD_FLOCKS,
			Now = base.Now,
			NextAt = self.NextAt.Gannet or 0,
			TemplateAvailable = gannetTemplate ~= nil,
		})
		if canGannet and gannetTemplate ~= nil then
			if self:_spawnBirdFlock(ctx, "Bird_Gannet_A", {
				Count = if self.Mobile then 2 else 3,
				Center = shoalPos,
				Altitude = 18,
				Life = 26,
				Orbit = true,
			}) then
				self.NextAt.Gannet = self.Elapsed + 60
			end
		end
	end

	-- Drift timber cluster
	local timberNext = self.NextAt.Timber or 70
	local timberTemplate = self:_resolveTemplate("Surface_DriftTimber_A")
	local canTimber = Pure.canSpawn("Timber", {
		Phase = base.Phase,
		CameraUnderwater = base.CameraUnderwater,
		CameraInCave = base.CameraInCave,
		MonsterActive = base.MonsterActive,
		ActiveCount = activeTimber,
		Cap = MAX_TIMBER,
		Now = base.Now,
		NextAt = timberNext,
		TemplateAvailable = timberTemplate ~= nil,
	})
	if canTimber then
		if self:_spawnTimber(ctx) then
			self.NextAt.Timber = self.Elapsed + select(1, Pure.nextRandom(nextState(self.Seed + 31), 220, 420))
		else
			self.NextAt.Timber = self.Elapsed + 30
		end
	end

	-- Rare whale surfacing (no fallback: requires the user's whale template)
	local whaleNext = self.NextAt.Whale or 420
	local whaleTemplate = self:_resolveTemplate("MarineMammal_Humpback_A")
	local canWhale = Pure.canSpawn("Whale", {
		Phase = base.Phase,
		CameraUnderwater = base.CameraUnderwater,
		CameraInCave = base.CameraInCave,
		MonsterActive = base.MonsterActive,
		ActiveCount = activeWhales,
		Cap = MAX_WHALES,
		Now = base.Now,
		NextAt = whaleNext,
		TemplateAvailable = whaleTemplate ~= nil,
	})
	if canWhale then
		local roll = select(1, Pure.nextRandom(nextState(self.Seed + 41 + math.floor(self.Elapsed)), 0, 1))
		if roll <= 0.55 and self:_spawnWhale(ctx) then
			self.NextAt.Whale = self.Elapsed + select(1, Pure.nextRandom(nextState(self.Seed + 47), 420, 800))
		else
			self.NextAt.Whale = self.Elapsed + 240
		end
	elseif whaleTemplate == nil and self.Elapsed >= whaleNext then
		self:_recordMissing("MarineMammal_Humpback_A")
		self.NextAt.Whale = self.Elapsed + 300
	end

	-- Very rare distant schooner silhouette (requires user template)
	local schoonerNext = self.NextAt.Schooner or 500
	local schoonerTemplate = self:_resolveTemplate("DistantSchooner_Silhouette_A")
	local canSchooner = Pure.canSpawn("Schooner", {
		Phase = base.Phase,
		CameraUnderwater = base.CameraUnderwater,
		CameraInCave = base.CameraInCave,
		MonsterActive = base.MonsterActive,
		ActiveCount = activeSchooners,
		Cap = MAX_SCHOONERS,
		Now = base.Now,
		NextAt = schoonerNext,
		TemplateAvailable = schoonerTemplate ~= nil,
	})
	if canSchooner then
		local roll = select(1, Pure.nextRandom(nextState(self.Seed + 61 + math.floor(self.Elapsed)), 0, 1))
		if roll <= 0.45 and self:_spawnSchooner(ctx) then
			self.NextAt.Schooner = self.Elapsed + select(1, Pure.nextRandom(nextState(self.Seed + 67), 420, 840))
		else
			self.NextAt.Schooner = self.Elapsed + 300
		end
	elseif schoonerTemplate == nil and self.Elapsed >= schoonerNext then
		self:_recordMissing("DistantSchooner_Silhouette_A")
		self.NextAt.Schooner = self.Elapsed + 360
	end
end

function SurfaceLifeDirector:_step(dt)
	local ctx = self:_readContext()
	local activePhase = ctx.Phase == "ActiveVoyage" or ctx.Phase == "MonsterEncounter"
	if not activePhase then
		if #self.BirdFlocks + #self.TimberProps + #self.Whales + #self.Schooners > 0 then
			self:_clearAll()
		end
		self.Active = false
		self.WasActive = false
		return
	end
	local reentered = not self.WasActive
	self.WasActive = true
	if reentered and (ctx.SessionId == nil or ctx.SessionId ~= self.SessionId) then
		self.Schedule = nil
	end
	self.Active = true
	self:_ensureSchedule(ctx)
	self.Elapsed += dt
	if ctx.MonsterActive then
		-- Monster reveal owns the scene: clear ambient sightings and skip
		-- spawns until the reveal ends.
		if #self.BirdFlocks + #self.TimberProps + #self.Whales + #self.Schooners > 0 then
			self:_clearAll()
		end
		self.DebugAccum += dt
		if self.DebugAccum >= POOL_DEBUG_INTERVAL then
			self.DebugAccum = 0
			self:_publishDebug()
		end
		return
	end

	-- Update active sightings; compact expired entries without per-frame churn.
	for i = #self.BirdFlocks, 1, -1 do
		local flock = self.BirdFlocks[i]
		if not self:_updateBirdFlock(flock, dt, ctx) then
			for _, bird in ipairs(flock.Birds or {}) do
				if bird.Model ~= nil then
					pcall(function()
						bird.Model:Destroy()
					end)
				end
			end
			table.remove(self.BirdFlocks, i)
		end
	end
	for i = #self.TimberProps, 1, -1 do
		local prop = self.TimberProps[i]
		if not self:_updateTimber(prop, dt, ctx) then
			pcall(function()
				prop.Model:Destroy()
			end)
			table.remove(self.TimberProps, i)
		end
	end
	for i = #self.Whales, 1, -1 do
		local whale = self.Whales[i]
		if not self:_updateWhale(whale, dt, ctx) then
			pcall(function()
				whale.Model:Destroy()
			end)
			table.remove(self.Whales, i)
		end
	end
	for i = #self.Schooners, 1, -1 do
		local entry = self.Schooners[i]
		if not self:_updateSchooner(entry, dt, ctx) then
			pcall(function()
				entry.Model:Destroy()
			end)
			table.remove(self.Schooners, i)
		end
	end

	self.SpawnAccum += dt
	if self.SpawnAccum >= SPAWN_CHECK_INTERVAL then
		self.SpawnAccum = 0
		pcall(self._trySpawns, self, ctx)
	end
	self.DebugAccum += dt
	if self.DebugAccum >= POOL_DEBUG_INTERVAL then
		self.DebugAccum = 0
		self:_publishDebug()
	end
end

function SurfaceLifeDirector:start()
	if self.Started or self.Destroyed then
		return self
	end
	self:_resolveModules()
	self:_ensureFolder()
	local ws = self:_getService("Workspace")
	if ws ~= nil then
		self.Mobile = ws:GetAttribute("StormForceMobile") == true
		local ok, tier = pcall(function()
			local uis = self:_getService("UserInputService")
			return uis ~= nil and uis.TouchEnabled and not uis.KeyboardEnabled
		end)
		if ok and tier == true then
			self.Mobile = true
		end
		for _, key in ipairs({ "Bird_Gull_A", "Bird_StormPetrel_A", "Surface_DriftTimber_A", "MarineMammal_Humpback_A", "DistantSchooner_Silhouette_A" }) do
			if self:_resolveTemplate(key) == nil then
				self:_recordMissing(key)
			end
		end
	end
	local catalog = self.Catalog
	if catalog ~= nil and type(catalog.publishReadiness) == "function" then
		local rs = self:_getService("ReplicatedStorage")
		local dbg = self:_poolDebug()
		-- Publish per-key readiness on the ClientSurfaceLife folder; PoolDebug
		-- already carries the server ship/weather telemetry and would exceed
		-- Roblox's 256-attribute limit if every asset key landed there.
		local readinessTarget = self.Folder or dbg
		local ok, summary = pcall(function()
			return catalog.publishReadiness(rs, readinessTarget)
		end)
		if ok and type(summary) == "table" and dbg ~= nil then
			pcall(function()
				dbg:SetAttribute("SurfaceAssetReady", tonumber(summary.ready) or 0)
				dbg:SetAttribute("SurfaceAssetTotal", tonumber(summary.total) or 0)
				dbg:SetAttribute("SurfaceAssetMissing", tonumber(summary.missing) or 0)
			end)
		end
	end
	local runService = self:_getService("RunService")
	if runService ~= nil then
		local conn = runService.Heartbeat:Connect(function(dt)
			self.UpdateAccum += math.clamp(dt, 0, 0.25)
			if self.UpdateAccum < UPDATE_INTERVAL then
				return
			end
			local step = self.UpdateAccum
			self.UpdateAccum = 0
			pcall(function()
				self:_step(step)
			end)
		end)
		table.insert(self.Connections, conn)
	end
	self.Started = true
	self:_publishDebug()
	return self
end

function SurfaceLifeDirector:stop()
	for _, conn in ipairs(self.Connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(self.Connections)
	self:_clearAll()
	if self.Folder ~= nil then
		pcall(function()
			self.Folder:Destroy()
		end)
		self.Folder = nil
	end
	self.Started = false
	self.Active = false
	self:_publishDebug()
end

function SurfaceLifeDirector:destroy()
	if self.Destroyed then
		return
	end
	self:stop()
	self.Destroyed = true
end

SurfaceLifeDirector.Destroy = SurfaceLifeDirector.destroy
SurfaceLifeDirector.Update = SurfaceLifeDirector._step

return SurfaceLifeDirector
