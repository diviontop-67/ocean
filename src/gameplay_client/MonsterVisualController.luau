--!strict
--[[
MonsterVisualController - client-only deterministic pose reconstruction for the
major monster encounter. Reads replicated attributes (and optional MonsterNotice
state payloads) from ExistingShip.ShipRoot, binds the authored hero model from
ReplicatedStorage.TempestTideAssets.Monsters when present (Monster_Kraken_Hero_A /
Monster_AbyssalSerpent_Hero_A), and otherwise falls back to the existing server
proxy visuals. Publishes local QA attributes on PlayerGui:
  MonsterVisualActive, MonsterVisualMonsterId, MonsterVisualEncounterId,
  MonsterVisualPhase, MonsterVisualBeat, MonsterVisualProgress,
  MonsterVisualAssetFallback, MonsterVisualHeroBound, MonsterVisualHeroModel,
  MonsterVisualFallbackModel, MonsterVisualAttackSide, MonsterVisualAttackIndex,
  MonsterVisualSeed, MonsterVisualRecoilShotId, MonsterVisualServerTime.
Never owns damage, health, rewards or attack resolution. Pure helpers
mapPhaseProgress / mapVisualState are exported for tests.
]]

local Workspace: any = nil
local RunService: any = nil
local ReplicatedStorage: any = nil
pcall(function()
	Workspace = game:GetService("Workspace")
end)
pcall(function()
	RunService = game:GetService("RunService")
end)
pcall(function()
	ReplicatedStorage = game:GetService("ReplicatedStorage")
end)

local MonsterVisualController = {}
MonsterVisualController.__index = MonsterVisualController

MonsterVisualController.HeroModels = table.freeze({
	Kraken = "Monster_Kraken_Hero_A",
	AbyssalSerpent = "Monster_AbyssalSerpent_Hero_A",
})

local BEAT_PHASES = {
	Foreshadowing = "clue",
	Clue = "clue",
	Approaching = "approach",
	Attacking = "telegraph",
	VulnerableWindow = "vulnerable",
	Vulnerable = "vulnerable",
	Resolved = "retreat",
	Cooldown = "idle",
	Dormant = "idle",
}

local function clamp01(value: any): number
	local n = tonumber(value)
	if n == nil or n ~= n then
		return 0
	end
	if n < 0 then
		return 0
	end
	if n > 1 then
		return 1
	end
	return n
end

local function finiteOr(value: any, fallback: number): number
	local n = tonumber(value)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return fallback
	end
	return n
end

-- Deterministic [-1, 1] hash from seed + integer channel (no wall clock / Random).
local function seedNoise(seed: number, channel: number): number
	local s = math.floor(math.abs(seed)) % 2147483647
	local x = (s * 1103515245 + channel * 12345 + 1013904223) % 2147483647
	return (x / 2147483647) * 2 - 1
end

function MonsterVisualController.beatForPhase(phase: string?, progress: number?): string
	local p = clamp01(progress)
	if phase == "Approaching" then
		if p < 0.22 then
			return "reveal"
		end
		return "approach"
	elseif phase == "Attacking" then
		if p < 0.8 then
			return "telegraph"
		end
		return "attack"
	end
	return BEAT_PHASES[phase or ""] or "idle"
end

-- Reconstructs the current beat from replicated (phase, startTime, phaseDuration)
-- and shared server time. Late joiners converge without any client-side authority.
-- Returns progress 0..1, beat, elapsed seconds, remaining seconds.
function MonsterVisualController.mapPhaseProgress(phase: string?, startTime: any, phaseDuration: any, now: any): (number, string, number, number)
	local start = finiteOr(startTime, 0)
	local duration = math.max(0, finiteOr(phaseDuration, 0))
	local stamp = finiteOr(now, start)
	local elapsed = math.max(0, stamp - start)
	local progress = if duration > 0 then clamp01(elapsed / duration) else if elapsed > 0 then 1 else 0
	local remaining = math.max(0, duration - elapsed)
	local beat = MonsterVisualController.beatForPhase(phase, progress)
	return progress, beat, elapsed, remaining
end

-- Pure deterministic pose parameters for the current beat. Same inputs always
-- produce the same table; no randomness, no network or instance access.
function MonsterVisualController.mapVisualState(phase: string?, progress: number?, opts: any?): any
	local p = clamp01(progress)
	local o = if type(opts) == "table" then opts else {}
	local seed = math.floor(finiteOr(o.Seed, 1))
	local attackIndex = math.floor(finiteOr(o.AttackIndex, 0))
	local monsterId = if type(o.MonsterId) == "string" then o.MonsterId else "Kraken"
	local sideSign = if o.AttackSide == "PORT" then -1 else 1
	local beat = MonsterVisualController.beatForPhase(phase, p)
	local noise = seedNoise(seed, attackIndex + 7)
	local state = {
		Beat = beat,
		Phase = if type(phase) == "string" then phase else "Dormant",
		MonsterId = monsterId,
		Progress = p,
		SeedSign = if noise >= 0 then 1 else -1,
		SideSign = sideSign,
		Bob = 0,
		Sway = 0,
		Surge = 0,
		Roll = 0,
		Pitch = 0,
		Yaw = 0,
		Rise = 0,
		Lunge = 0,
		AttackKick = 0,
		Telegraph = 0,
		Vulnerable = 0,
		Retreat = 0,
		Clue = 0,
		Glow = 0,
		Scale = 1,
	}
	if beat == "clue" then
		state.Clue = 1 - p * 0.5
		state.Sway = math.sin(p * math.pi * 2 + seedNoise(seed, 1) * math.pi) * 0.35
		state.Bob = math.sin(p * math.pi * 3 + seedNoise(seed, 2) * math.pi) * 0.5
		state.Rise = 0.1 * (1 - p)
		state.Scale = 0.94 + 0.04 * math.sin(p * math.pi)
	elseif beat == "reveal" then
		local rp = clamp01(p / 0.22)
		state.Rise = rp
		state.Surge = rp
		state.Scale = 0.85 + 0.15 * rp
		state.Sway = seedNoise(seed, 3) * 0.2 * rp
		state.Bob = math.sin(rp * math.pi) * 0.6
	elseif beat == "approach" then
		state.Rise = 1
		state.Sway = math.sin(p * math.pi * 2 + seedNoise(seed, 4) * math.pi) * 0.5
		state.Bob = math.sin(p * math.pi * 4 + seedNoise(seed, 5)) * 0.8
		state.Roll = math.sin(p * math.pi * 2 + seedNoise(seed, 4) * math.pi) * 0.08
		state.Yaw = seedNoise(seed, 6) * 0.12
		state.Lunge = 0.1 * math.max(0, math.sin(p * math.pi * 2))
	elseif beat == "telegraph" then
		local tp = clamp01(p / 0.8)
		local windup = math.sin(tp * math.pi)
		state.Telegraph = 1
		state.Rise = 1
		state.Lunge = -0.35 * windup
		state.Sway = sideSign * 0.6 * windup
		state.Roll = sideSign * 0.25 * windup
		state.Pitch = -0.08 * windup
		state.Glow = 0.15 * windup
		state.Bob = math.sin(tp * math.pi * 5) * 0.35 * (1 - tp * 0.6)
	elseif beat == "attack" then
		local ap = clamp01((p - 0.8) / 0.2)
		state.AttackKick = ap
		state.Lunge = 0.35 + 0.65 * ap
		state.Rise = 1
		state.SideSign = sideSign
		state.Roll = sideSign * 0.4 * ap
		state.Pitch = 0.1 * ap
		state.Sway = sideSign * 0.3 * ap
		state.Glow = 0.3
	elseif beat == "vulnerable" then
		local pulse = 0.5 + 0.5 * math.sin(p * math.pi * 6 + attackIndex * 1.7 + seedNoise(seed, 8))
		state.Vulnerable = 1
		state.Rise = 0.85
		state.Glow = 0.55 + 0.45 * pulse
		state.Sway = math.sin(p * math.pi * 2 + attackIndex) * 0.35
		state.Bob = math.sin(p * math.pi * 4 + attackIndex) * 0.5
		state.Lunge = 0.25
		state.Roll = sideSign * 0.12
		state.Scale = 1 + 0.02 * pulse
	elseif beat == "retreat" then
		state.Retreat = p
		state.Rise = 1 - p
		state.Sway = math.sin(p * math.pi * 3 + seedNoise(seed, 9) * math.pi) * 0.3 * (1 - p)
		state.Roll = -0.15 * math.sin(p * math.pi)
		state.Bob = math.sin(p * math.pi * 2) * 0.3
		state.Scale = 1 - 0.1 * p
	end
	return state
end

local function classifyPart(name: string): string
	local lower = string.lower(tostring(name or ""))
	if string.find(lower, "tentacle", 1, true) or string.find(lower, "tent", 1, true) or string.find(lower, "arm", 1, true) then
		return "tentacle"
	elseif string.find(lower, "head", 1, true) or string.find(lower, "jaw", 1, true) or string.find(lower, "skull", 1, true) then
		return "head"
	elseif string.find(lower, "segment", 1, true) or string.find(lower, "spine", 1, true) or string.find(lower, "tail", 1, true) or string.find(lower, "body", 1, true) or string.find(lower, "coil", 1, true) then
		return "segment"
	end
	return "core"
end

function MonsterVisualController.new(player: any, playerGui: any, remotes: any?, deps: any?)
	local self = setmetatable({}, MonsterVisualController)
	self.Player = player
	self.PlayerGui = playerGui
	self.Remotes = if type(remotes) == "table" then remotes else {}
	self.Deps = if type(deps) == "table" then deps else {}
	self.Workspace = self.Deps.Workspace or Workspace
	self.ReplicatedStorage = self.Deps.ReplicatedStorage or ReplicatedStorage
	self.AssetFolder = self.Deps.AssetFolder
	self.Now = self.Deps.Now
	self.CachedState = nil
	self.CachedStateAt = -math.huge
	self.Recoil = nil
	self.LastTether = nil
	self.Hero = nil
	self.HeroMonsterId = nil
	self.HeroTemplateName = nil
	self.HeroParts = {}
	self.HeroScale = 1
	self.HiddenProxy = {}
	self.HiddenProxyModel = nil
	self.ProxyHidden = false
	self.Connection = nil
	self.NoticeConnection = nil
	self.ResultConnection = nil
	self.Accum = 0
	self.LastPublished = {}
	return self
end

function MonsterVisualController:_now(): number
	if type(self.Now) == "function" then
		local ok, value = pcall(self.Now)
		if ok and type(value) == "number" then
			return value
		end
	end
	if self.Workspace ~= nil then
		local ok, value = pcall(function()
			return self.Workspace:GetServerTimeNow()
		end)
		if ok and type(value) == "number" then
			return value
		end
	end
	return os.clock()
end

function MonsterVisualController:_shipRoot(): any
	if self.Workspace == nil then
		return nil
	end
	local ok, root = pcall(function()
		local ship = self.Workspace:FindFirstChild("ExistingShip")
		if ship == nil then
			return nil
		end
		local found = ship:FindFirstChild("ShipRoot") or ship.PrimaryPart
		return found
	end)
	if ok then
		return root
	end
	return nil
end

function MonsterVisualController:_readState(now: number): any
	local state: any = {}
	local root = self:_shipRoot()
	if root ~= nil then
		pcall(function()
			state.Active = root:GetAttribute("TT_MonsterActive") == true
			state.EncounterId = root:GetAttribute("TT_MonsterEncounterId")
			state.MonsterId = root:GetAttribute("TT_MonsterId")
			state.Phase = root:GetAttribute("TT_MonsterPhase")
			state.StartTime = root:GetAttribute("TT_MonsterStartTime")
			state.EncounterStartTime = root:GetAttribute("TT_MonsterEncounterStartTime")
			state.PhaseDuration = root:GetAttribute("TT_MonsterPhaseDuration")
			state.Origin = root:GetAttribute("TT_MonsterOrigin")
			state.Seed = root:GetAttribute("TT_MonsterSeed")
			state.AttackSide = root:GetAttribute("TT_MonsterAttackSide")
			state.AttackIndex = root:GetAttribute("TT_MonsterAttackIndex")
			state.Health = root:GetAttribute("TT_MonsterHealth")
			state.MaxHealth = root:GetAttribute("TT_MonsterMaxHealth")
			state.Vulnerable = root:GetAttribute("TT_MonsterVulnerable") == true
			state.TrapState = root:GetAttribute("TrapState")
			state.TrapRouteActive = root:GetAttribute("TrapRouteActive") == true
			state.TrapMonsterPosition = root:GetAttribute("TrapMonsterPosition")
			state.TrapWeakPointPosition = root:GetAttribute("TrapWeakPointPosition")
		end)
	end
	local cached = self.CachedState
	if type(cached) == "table" and now - self.CachedStateAt <= 2 then
		local sameEncounter = cached.EncounterId ~= nil and cached.EncounterId == state.EncounterId
		local stateDormant = state.Phase == nil or state.Phase == "Dormant"
		if sameEncounter or (stateDormant and cached.EncounterId ~= nil and (cached.Phase == "Foreshadowing" or cached.Phase == "Resolved")) then
			for key, value in pairs(cached) do
				if value ~= nil then
					state[key] = value
				end
			end
		elseif stateDormant and cached.EncounterId == nil then
			for key, value in pairs(cached) do
				if state[key] == nil and value ~= nil then
					state[key] = value
				end
			end
		end
	end
	if state.Phase == nil then
		state.Phase = "Dormant"
	end
	if state.Active == nil then
		state.Active = false
	end
	return state
end

function MonsterVisualController:_onMonsterNotice(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local kind = payload.Kind
	if kind ~= "State" and kind ~= "Reveal" and kind ~= "AttackWarning" and kind ~= "Vulnerable" and kind ~= "Resolved" and kind ~= "Clue" then
		return
	end
	local cached = {
		EncounterId = payload.EncounterId,
		MonsterId = payload.MonsterId,
		Phase = payload.Phase,
		StartTime = payload.StartTime,
		EncounterStartTime = payload.EncounterStartTime,
		PhaseDuration = payload.PhaseDuration,
		Origin = payload.Origin,
		Seed = payload.Seed,
		AttackSide = payload.AttackSide,
		AttackIndex = payload.AttackIndex,
		Health = payload.Health,
		MaxHealth = payload.MaxHealth,
		Vulnerable = payload.Vulnerable,
		Active = payload.Active,
	}
	if kind == "Reveal" then
		cached.Phase = payload.Phase or "Approaching"
		cached.Active = true
		cached.Vulnerable = false
	elseif kind == "AttackWarning" then
		cached.Phase = payload.Phase or "Attacking"
		cached.Active = true
		if cached.AttackSide == nil then
			cached.AttackSide = payload.Side
		end
	elseif kind == "Vulnerable" then
		cached.Phase = payload.Phase or "VulnerableWindow"
		cached.Active = true
		cached.Vulnerable = true
	elseif kind == "Resolved" then
		cached.Phase = payload.Phase or "Resolved"
		cached.Active = false
		cached.Vulnerable = false
		cached.Outcome = payload.Outcome
	elseif kind == "Clue" then
		cached.Phase = payload.Phase or "Foreshadowing"
		cached.Active = false
	end
	self.CachedState = cached
	self.CachedStateAt = self:_now()
end

function MonsterVisualController:_onHarpoonResult(payload: any)
	if type(payload) ~= "table" then
		return
	end
	if type(payload.Recoil) == "table" then
		self.Recoil = {
			StationId = payload.Recoil.StationId,
			ShotId = payload.Recoil.ShotId or payload.Event or "shot",
			Strength = finiteOr(payload.Recoil.Strength, 1),
			At = tonumber(payload.Recoil.At) or (self.CachedState ~= nil and self.CachedState.StartTime) or 0,
			ClientAt = self:_now(),
		}
	end
	if type(payload.Tether) == "table" then
		self.LastTether = payload.Tether
	end
end

function MonsterVisualController:_monsterAssetFolder(): any
	if self.AssetFolder ~= nil then
		return self.AssetFolder
	end
	local rs = self.ReplicatedStorage
	if rs == nil then
		return nil
	end
	local ok, folder = pcall(function()
		local assets = rs:FindFirstChild("TempestTideAssets")
		if assets == nil then
			return nil
		end
		return assets:FindFirstChild("Monsters")
	end)
	if ok then
		return folder
	end
	return nil
end

function MonsterVisualController:_findHeroTemplate(monsterId: string?): any
	local heroName = MonsterVisualController.HeroModels[monsterId or ""]
	if heroName == nil then
		return nil
	end
	local folder = self:_monsterAssetFolder()
	if folder == nil then
		return nil
	end
	local ok, template = pcall(function()
		return folder:FindFirstChild(heroName)
	end)
	if ok then
		return template
	end
	return nil
end

function MonsterVisualController:_visualFolder(): any
	if self.Workspace == nil then
		return nil
	end
	local ok, folder = pcall(function()
		local existing = self.Workspace:FindFirstChild("TT_MonsterVisual")
		if existing ~= nil then
			return existing
		end
		local created = Instance.new("Folder")
		created.Name = "TT_MonsterVisual"
		created.Parent = self.Workspace
		return created
	end)
	if ok then
		return folder
	end
	return nil
end

function MonsterVisualController:_destroyHero()
	if self.Hero ~= nil then
		pcall(function()
			self.Hero:Destroy()
		end)
	end
	self.Hero = nil
	self.HeroMonsterId = nil
	self.HeroTemplateName = nil
	self.HeroParts = {}
	self.HeroScale = 1
end

function MonsterVisualController:_bindHero(template: any, monsterId: string, now: number)
	self:_destroyHero()
	local clone = nil
	local ok = pcall(function()
		clone = template:Clone()
	end)
	if not ok or clone == nil then
		return false
	end
	self.HeroTemplateName = tostring(MonsterVisualController.HeroModels[monsterId] or monsterId)
	pcall(function()
		clone.Name = "TT_MonsterHeroVisual"
		clone:SetAttribute("MonsterId", monsterId)
		clone:SetAttribute("ServerTime", now)
	end)
	local parts = {}
	pcall(function()
		if clone:IsA("BasePart") then
			table.insert(parts, clone)
		end
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then
				table.insert(parts, d)
			end
		end
	end)
	if #parts == 0 then
		pcall(function()
			clone:Destroy()
		end)
		return false
	end
	pcall(function()
		for _, part in ipairs(parts) do
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			pcall(function()
				part.Massless = true
			end)
		end
	end)
	local folder = self:_visualFolder()
	pcall(function()
		clone.Parent = folder or self.Workspace
	end)
	self.Hero = clone
	self.HeroMonsterId = monsterId
	self.HeroParts = {}
	local captured = pcall(function()
		local pivot = if clone:IsA("Model") then clone:GetPivot() else clone.CFrame
		local index = 0
		for _, part in ipairs(parts) do
			index += 1
			table.insert(self.HeroParts, {
				Part = part,
				LocalCF = pivot:ToObjectSpace(part.CFrame),
				Kind = classifyPart(tostring(part.Name)),
				Index = index,
			})
		end
	end)
	if not captured or #self.HeroParts == 0 then
		-- Template was not a part-bearing model; do not fabricate geometry.
		self:_destroyHero()
		return false
	end
	return true
end

function MonsterVisualController:_hideProxy(hidden: boolean)
	if self.Workspace == nil then
		return
	end
	local model = nil
	pcall(function()
		local folder = self.Workspace:FindFirstChild("MonsterEncounter")
		if folder ~= nil then
			model = folder:FindFirstChild("TT_MonsterProxy")
		end
	end)
	if hidden then
		if model == nil then
			return
		end
		if self.ProxyHidden and self.HiddenProxyModel == model then
			return
		end
		if self.ProxyHidden then
			self:_hideProxy(false)
		end
		local tracked = {}
		pcall(function()
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("BasePart") then
					table.insert(tracked, { Part = d, Prev = d.LocalTransparencyModifier })
					d.LocalTransparencyModifier = 1
				end
			end
		end)
		self.HiddenProxy = tracked
		self.HiddenProxyModel = model
		self.ProxyHidden = true
	elseif self.ProxyHidden then
		for _, entry in ipairs(self.HiddenProxy) do
			if entry.Part ~= nil then
				pcall(function()
					entry.Part.LocalTransparencyModifier = entry.Prev or 0
				end)
			end
		end
		self.HiddenProxy = {}
		self.HiddenProxyModel = nil
		self.ProxyHidden = false
	end
end

function MonsterVisualController:_poseHero(state: any, visual: any, now: number, encounterElapsed: number)
	if self.Hero == nil or #self.HeroParts == 0 then
		return
	end
	local origin = if typeof(state.Origin) == "Vector3" then state.Origin else Vector3.zero
	local seed = math.floor(finiteOr(state.Seed, 1))
	local seedAngle = ((math.abs(seed) % 997) / 997) * math.pi * 2
	local sideSign = visual.SideSign or 1
	local monsterPos: Vector3
	local lookTarget: Vector3
	local trapped = state.TrapRouteActive == true and typeof(state.TrapMonsterPosition) == "Vector3"
	if trapped then
		local trapPos = state.TrapMonsterPosition :: Vector3
		local trapState = tostring(state.TrapState or "")
		local restrained = trapState == "Restrained" or trapState == "SpecimenWindow"
		local bob = if restrained then visual.Bob * 0.35 else visual.Bob
		monsterPos = trapPos + Vector3.new(visual.Sway * 0.6, bob + visual.Rise * 1.6, math.sin(encounterElapsed * 0.8) * 0.8)
		local focus = if typeof(state.TrapWeakPointPosition) == "Vector3" then state.TrapWeakPointPosition else origin
		lookTarget = focus
		if (lookTarget - monsterPos).Magnitude < 1e-3 then
			lookTarget = monsterPos + Vector3.new(0, 0, -1)
		end
	elseif state.MonsterId == "Kraken" then
		local base = Vector3.new(30, -2 + visual.Rise * 4.0 + visual.Bob * 2.0, 16 + visual.Sway * 4.0)
		local toShip = Vector3.new(0, 0, 0) - base
		local dir = if toShip.Magnitude > 1e-3 then toShip.Unit else Vector3.new(-1, 0, 0)
		local lungeVec = dir * (visual.Telegraph * -2.2 + visual.AttackKick * 9.0 + visual.Lunge * 2.5)
		monsterPos = origin + base + lungeVec
		lookTarget = origin + Vector3.new(0, 3 + visual.Bob, 0)
	else
		local orbitAngle = encounterElapsed * 0.55 + seedAngle
		local radius = 30 + math.sin(encounterElapsed * 0.8) * 5
		local base = Vector3.new(math.cos(orbitAngle) * radius, 1.2 + visual.Rise * 3.0 + visual.Bob, math.sin(orbitAngle) * radius)
		local toShip = Vector3.new(0, 0, 0) - base
		local dir = if toShip.Magnitude > 1e-3 then toShip.Unit else Vector3.new(1, 0, 0)
		monsterPos = origin + base + dir * (visual.AttackKick * 10.0 - visual.Telegraph * 2.5 + visual.Lunge * 2.0)
		lookTarget = origin + Vector3.new(0, 2 + visual.Bob, 0)
	end
	local targetCF = CFrame.lookAt(monsterPos, lookTarget) * CFrame.Angles(visual.Pitch, visual.Yaw + seedAngle * 0.05, visual.Roll)
	-- Short recoil kick when this client's launcher fired (visual only).
	local recoilKick = 0
	if self.Recoil ~= nil then
		local elapsed = now - (tonumber(self.Recoil.At) or -math.huge)
		if elapsed >= 0 and elapsed < 0.35 then
			recoilKick = (1 - elapsed / 0.35) * finiteOr(self.Recoil.Strength, 1)
		end
	end
	if recoilKick > 0 then
		targetCF = targetCF * CFrame.new(0, 0, -1.2 * recoilKick) * CFrame.Angles(0, 0, 0.12 * recoilKick * sideSign)
	end
	if math.abs((visual.Scale or 1) - self.HeroScale) > 0.01 then
		self.HeroScale = visual.Scale or 1
		pcall(function()
			self.Hero:ScaleTo(self.HeroScale)
		end)
	end
	for _, entry in ipairs(self.HeroParts) do
		local part = entry.Part
		if part ~= nil and part.Parent ~= nil then
			local weight = if entry.Kind == "tentacle" then 1.0 elseif entry.Kind == "head" then 0.55 elseif entry.Kind == "segment" then 0.6 else 0.15
			local wave = math.sin(encounterElapsed * 1.4 + entry.Index * 0.7 + seedAngle)
			local localOffset = CFrame.new(
				(visual.Sway + wave * 0.12) * 0.6 * weight,
				(visual.Bob * 0.35 + visual.Rise * 0.2) * weight,
				(visual.Telegraph * -0.8 + visual.AttackKick * 1.6) * weight
			) * CFrame.Angles(
				visual.Roll * 0.35 * weight,
				visual.Yaw * 0.3 * weight,
				(visual.Telegraph * 0.1 + visual.Vulnerable * 0.05) * weight
			)
			part.CFrame = targetCF * entry.LocalCF * localOffset
		end
	end
	pcall(function()
		self.Hero:SetAttribute("Beat", visual.Beat)
		self.Hero:SetAttribute("Phase", visual.Phase)
		self.Hero:SetAttribute("ServerTime", now)
	end)
end

function MonsterVisualController:_publishAttr(name: string, value: any)
	if self.LastPublished[name] == value then
		return
	end
	self.LastPublished[name] = value
	if self.PlayerGui ~= nil then
		pcall(function()
			self.PlayerGui:SetAttribute(name, value)
		end)
	end
	if self.Hero ~= nil then
		pcall(function()
			self.Hero:SetAttribute(name, value)
		end)
	end
end

function MonsterVisualController:_clearAttributes()
	local names = {
		"MonsterVisualActive",
		"MonsterVisualMonsterId",
		"MonsterVisualEncounterId",
		"MonsterVisualPhase",
		"MonsterVisualBeat",
		"MonsterVisualProgress",
		"MonsterVisualAssetFallback",
		"MonsterVisualHeroBound",
		"MonsterVisualHeroModel",
		"MonsterVisualFallbackModel",
		"MonsterVisualAttackSide",
		"MonsterVisualAttackIndex",
		"MonsterVisualSeed",
		"MonsterVisualRecoilShotId",
		"MonsterVisualServerTime",
	}
	for _, name in ipairs(names) do
		self:_publishAttr(name, nil)
	end
end

function MonsterVisualController:Update(dt: number?)
	local now = self:_now()
	local state = self:_readState(now)
	local encounterElapsed = 0
	if type(state.EncounterStartTime) == "number" and state.EncounterStartTime > 0 then
		encounterElapsed = math.max(0, now - state.EncounterStartTime)
	elseif type(state.StartTime) == "number" then
		encounterElapsed = math.max(0, now - state.StartTime)
	end
	local progress, beat = MonsterVisualController.mapPhaseProgress(state.Phase, state.StartTime, state.PhaseDuration, now)
	local visual = MonsterVisualController.mapVisualState(state.Phase, progress, {
		Seed = state.Seed,
		AttackSide = state.AttackSide,
		AttackIndex = state.AttackIndex,
		MonsterId = state.MonsterId,
	})
	local active = state.Active == true
	local retreating = state.Phase == "Resolved"
		and type(state.StartTime) == "number"
		and (now - state.StartTime) < math.max(0.25, finiteOr(state.PhaseDuration, 4))
	local showing = state.MonsterId ~= nil and (active or retreating)
	if showing then
		local template = self:_findHeroTemplate(state.MonsterId)
		local bound = false
		if template ~= nil then
			if self.Hero == nil or self.HeroMonsterId ~= state.MonsterId then
				bound = self:_bindHero(template, state.MonsterId, now)
			else
				bound = true
			end
		end
		if bound and self.Hero ~= nil then
			self:_hideProxy(true)
			self:_poseHero(state, visual, now, encounterElapsed)
			self:_publishAttr("MonsterVisualAssetFallback", false)
			self:_publishAttr("MonsterVisualHeroBound", true)
			self:_publishAttr("MonsterVisualHeroModel", self.HeroTemplateName)
			self:_publishAttr("MonsterVisualFallbackModel", nil)
		else
			if self.Hero ~= nil then
				self:_destroyHero()
			end
			self:_hideProxy(false)
			-- No authored hero model present: keep existing server proxy visuals.
			self:_publishAttr("MonsterVisualAssetFallback", true)
			self:_publishAttr("MonsterVisualHeroBound", false)
			self:_publishAttr("MonsterVisualHeroModel", nil)
			self:_publishAttr("MonsterVisualFallbackModel", "TT_MonsterProxy")
		end
	else
		if self.Hero ~= nil then
			self:_destroyHero()
		end
		self:_hideProxy(false)
		self:_publishAttr("MonsterVisualAssetFallback", false)
		self:_publishAttr("MonsterVisualHeroBound", false)
		self:_publishAttr("MonsterVisualHeroModel", nil)
		self:_publishAttr("MonsterVisualFallbackModel", nil)
	end
	self:_publishAttr("MonsterVisualActive", showing)
	self:_publishAttr("MonsterVisualMonsterId", state.MonsterId)
	self:_publishAttr("MonsterVisualEncounterId", state.EncounterId)
	self:_publishAttr("MonsterVisualPhase", state.Phase)
	self:_publishAttr("MonsterVisualBeat", beat)
	self:_publishAttr("MonsterVisualProgress", math.floor(progress * 1000 + 0.5) / 1000)
	self:_publishAttr("MonsterVisualAttackSide", state.AttackSide)
	self:_publishAttr("MonsterVisualAttackIndex", state.AttackIndex)
	self:_publishAttr("MonsterVisualSeed", state.Seed)
	self:_publishAttr("MonsterVisualServerTime", now)
	if self.Recoil ~= nil then
		self:_publishAttr("MonsterVisualRecoilShotId", self.Recoil.ShotId)
	end
end

function MonsterVisualController:GetState(): any
	return self.CachedState
end

function MonsterVisualController:Start()
	if self.Connection ~= nil then
		return
	end
	local remotes = self.Remotes
	if type(remotes) == "table" then
		local notice = remotes.MonsterNotice
		if notice ~= nil and notice.OnClientEvent ~= nil then
			self.NoticeConnection = notice.OnClientEvent:Connect(function(payload: any)
				self:_onMonsterNotice(payload)
			end)
		end
		local result = remotes.HarpoonResult
		if result ~= nil and result.OnClientEvent ~= nil then
			self.ResultConnection = result.OnClientEvent:Connect(function(payload: any)
				self:_onHarpoonResult(payload)
			end)
		end
	end
	self.Accum = 0
	if RunService ~= nil then
		self.Connection = RunService.Heartbeat:Connect(function(dt: number)
			self.Accum += math.clamp(dt, 0, 0.25)
			if self.Accum < 0.05 then
				return
			end
			local step = self.Accum
			self.Accum = 0
			pcall(function()
				self:Update(step)
			end)
		end)
	end
	self:Update(0)
end

function MonsterVisualController:Stop()
	if self.Connection ~= nil then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
	if self.NoticeConnection ~= nil then
		pcall(function()
			self.NoticeConnection:Disconnect()
		end)
		self.NoticeConnection = nil
	end
	if self.ResultConnection ~= nil then
		pcall(function()
			self.ResultConnection:Disconnect()
		end)
		self.ResultConnection = nil
	end
	self:_destroyHero()
	self:_hideProxy(false)
	self:_clearAttributes()
end

function MonsterVisualController.start(player: any, playerGui: any, remotes: any?, deps: any?): any
	local controller = MonsterVisualController.new(player, playerGui, remotes, deps)
	controller:Start()
	return controller
end

return MonsterVisualController
