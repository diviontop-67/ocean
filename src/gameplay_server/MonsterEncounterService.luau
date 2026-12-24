--!strict
--[[
MonsterEncounterService - guaranteed first major monster + 15% optional second
(max two, one active at a time), with proxy Kraken (grappler) and Abyssal
Serpent (pursuer) rigs. Server owns schedule, health, attacks, Leaks, harpoon
damage, outcomes and rewards. Client visuals/audio are notices only.
]]

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local MonsterEncounterService = {}
MonsterEncounterService.__index = MonsterEncounterService

function MonsterEncounterService.new(ctx: any)
	local self = setmetatable({}, MonsterEncounterService)
	self.Ctx = ctx
	self.Catalog = ctx.MonsterCatalog
	self.VoyageRules = ctx.VoyageRules
	self.Phase = "Dormant"
	self.Active = false
	self.SessionId = nil
	self.Plan = nil
	self.MonsterId = nil
	self.Spec = nil
	self.Health = 0
	self.MaxHealth = 0
	self.SpawnedCount = 0
	self.ClueSent = false
	self.SecondReadyAt = nil
	self.PhaseEndsAt = 0
	self.NextAttackAt = 0
	self.VulnerableUntil = 0
	self.AttackCount = 0
	self.MaxAttackCycles = 3
	self.EncounterStartedAt = 0
	self.EncounterOrigin = Vector3.zero
	self.LastOutcome = nil
	self.ProxyModel = nil
	self.ProxyParts = {}
	self.ProxyKind = nil
	self.LastHarpoonAt = {}
	self.Rng = Random.new(1)
	self.Connection = nil
	self.LastNoticeKey = ""
	self.PendingSide = nil
	self.SoloEncounter = false
	return self
end

local function firstCrewPlayer(ctx: any, sessionId: string?): Player?
	local crew = sessionId ~= nil and ctx.ServiceUtil ~= nil and ctx.ServiceUtil.getCrewPlayersInSession(sessionId) or nil
	if type(crew) == "table" and crew[1] ~= nil then
		return crew[1]
	end
	return nil
end

local function crewCount(ctx: any): number
	if ctx.ServiceUtil ~= nil and type(ctx.ServiceUtil.countCrewPlayers) == "function" then
		return ctx.ServiceUtil.countCrewPlayers()
	end
	return 1
end

local function shipRoot(ctx: any): BasePart?
	return ctx.ServiceUtil ~= nil and ctx.ServiceUtil.getShipRoot() or nil
end

local function sessionCrew(ctx: any, sessionId: string?): { Player }
	if ctx.ServiceUtil ~= nil then
		return ctx.ServiceUtil.getCrewPlayersInSession(sessionId)
	end
	return {}
end

function MonsterEncounterService:_setAttr(name: string, value: any)
	local root = shipRoot(self.Ctx)
	if root ~= nil then
		pcall(function()
			root:SetAttribute(name, value)
		end)
	end
	if self.Ctx.ServiceUtil ~= nil then
		self.Ctx.ServiceUtil.setDebugAttribute(name, value)
	end
end

function MonsterEncounterService:_notice(payload: any, player: Player?)
	if self.Ctx.Remotes == nil or self.Ctx.Remotes.MonsterNotice == nil then
		return
	end
	if player ~= nil then
		pcall(function()
			self.Ctx.Remotes.MonsterNotice:FireClient(player, payload)
		end)
		return
	end
	for _, p in ipairs(sessionCrew(self.Ctx, self.SessionId)) do
		pcall(function()
			self.Ctx.Remotes.MonsterNotice:FireClient(p, payload)
		end)
	end
end

function MonsterEncounterService:_audio(eventName: string)
	if self.Ctx.AudioEvent ~= nil then
		pcall(self.Ctx.AudioEvent, eventName)
	end
end

function MonsterEncounterService:IsEncounterActive(): boolean
	return self.Active == true
end

function MonsterEncounterService:GetLastOutcome(): string?
	return self.LastOutcome
end

function MonsterEncounterService:_cleanupProxy()
	if self.ProxyModel ~= nil then
		pcall(function()
			self.ProxyModel:Destroy()
		end)
	end
	if self.Ctx.MonsterProxyFolder ~= nil then
		for _, child in ipairs(self.Ctx.MonsterProxyFolder:GetChildren()) do
			pcall(function()
				child:Destroy()
			end)
		end
	end
	self.ProxyModel = nil
	self.ProxyParts = {}
	self.ProxyKind = nil
end

function MonsterEncounterService:_addProxyPart(parent: Instance, name: string, size: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Size = size
	part.Color = color
	part.Material = material
	if shape ~= nil then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

function MonsterEncounterService:_buildProxy(monsterId: string)
	self:_cleanupProxy()
	local root = shipRoot(self.Ctx)
	local parent = self.Ctx.MonsterProxyFolder
	if parent == nil then
		parent = Workspace:FindFirstChild("MonsterEncounter") or Workspace
	end
	local model = Instance.new("Model")
	model.Name = "TT_MonsterProxy"
	model.Parent = parent
	self.ProxyModel = model
	local origin = if root ~= nil then root.Position else Vector3.zero
	self.EncounterOrigin = origin
	if monsterId == "Kraken" then
		self.ProxyKind = "Kraken"
		local body = self:_addProxyPart(model, "KrakenBody", Vector3.new(14, 10, 16), Color3.fromRGB(37, 54, 58), Enum.Material.Slate, Enum.PartType.Ball)
		body.CFrame = CFrame.new(origin + Vector3.new(32, -1, 18))
		table.insert(self.ProxyParts, { Part = body, Kind = "body", Index = 0 })
		for i = 1, 6 do
			local angle = (i / 6) * math.pi * 2
			local offset = Vector3.new(math.cos(angle) * 28, -2, math.sin(angle) * 28)
			local tentacle = self:_addProxyPart(model, "KrakenTentacle" .. tostring(i), Vector3.new(2.4, 17, 2.4), Color3.fromRGB(47, 73, 72), Enum.Material.Slate)
			tentacle.CFrame = CFrame.new(origin + offset + Vector3.new(0, 5, 0))
			table.insert(self.ProxyParts, { Part = tentacle, Kind = "tentacle", Index = i, Angle = angle })
		end
	else
		self.ProxyKind = "Serpent"
		for i = 1, 9 do
			local segment = self:_addProxyPart(model, "SerpentSegment" .. tostring(i), Vector3.new(5.5 - i * 0.22, 4.2, 5.5 - i * 0.22), Color3.fromRGB(32, 58, 64), Enum.Material.Slate, Enum.PartType.Ball)
			table.insert(self.ProxyParts, { Part = segment, Kind = "segment", Index = i })
		end
		local head = self:_addProxyPart(model, "SerpentHead", Vector3.new(7, 4.8, 8.5), Color3.fromRGB(42, 74, 78), Enum.Material.Slate, Enum.PartType.Ball)
		table.insert(self.ProxyParts, { Part = head, Kind = "head", Index = 0 })
	end
end

function MonsterEncounterService:_updateProxyVisual(now: number)
	local root = shipRoot(self.Ctx)
	if root == nil or #self.ProxyParts == 0 then
		return
	end
	local shipPos = root.Position
	local t = now - self.EncounterStartedAt
	if self.ProxyKind == "Kraken" then
		for _, item in ipairs(self.ProxyParts) do
			local part = item.Part
			if part ~= nil and part.Parent ~= nil then
				if item.Kind == "body" then
					part.CFrame = CFrame.new(shipPos + Vector3.new(32 + math.sin(t * 0.4) * 3, -2 + math.sin(t * 0.8) * 1.4, 18 + math.cos(t * 0.35) * 3))
				else
					local angle = item.Angle + math.sin(t * 0.25 + item.Index) * 0.35
					local radius = 26 + math.sin(t * 0.7 + item.Index) * 2.5
					local height = 7 + math.abs(math.sin(t * 0.9 + item.Index * 1.3)) * (if self.Phase == "Attacking" then 11 else 6)
					local pos = shipPos + Vector3.new(math.cos(angle) * radius, -2 + height * 0.5, math.sin(angle) * radius)
					part.CFrame = CFrame.lookAt(pos, pos + Vector3.new(-math.sin(angle), 0.6, math.cos(angle)))
				end
			end
		end
	else
		for _, item in ipairs(self.ProxyParts) do
			local part = item.Part
			if part ~= nil and part.Parent ~= nil then
				local idx = item.Index
				if item.Kind == "head" then
					local angle = t * 0.55
					local radius = 30 + math.sin(t * 0.8) * 5
					local pos = shipPos + Vector3.new(math.cos(angle) * radius, 1.2 + math.sin(t * 1.2) * 0.8, math.sin(angle) * radius)
					part.CFrame = CFrame.new(pos)
				else
					local angle = t * 0.55 - idx * 0.17
					local radius = 32 + math.sin(t * 0.6 - idx * 0.4) * 4
					local y = -3 + math.sin(t * 1.1 - idx * 0.45) * 2.2 + (if idx <= 3 then 2.6 else 0)
					part.CFrame = CFrame.new(shipPos + Vector3.new(math.cos(angle) * radius, y, math.sin(angle) * radius))
				end
			end
		end
	end
end

function MonsterEncounterService:ResetForVoyage(sessionId: string?, seed: number?)
	self:_cleanupProxy()
	self.Active = false
	self.Phase = "Dormant"
	self.SessionId = sessionId
	self.MonsterId = nil
	self.Spec = nil
	self.Health = 0
	self.MaxHealth = 0
	self.SpawnedCount = 0
	self.ClueSent = false
	self.SecondReadyAt = nil
	self.LastOutcome = nil
	self.AttackCount = 0
	self.PhaseEndsAt = 0
	self.NextAttackAt = 0
	self.VulnerableUntil = 0
	table.clear(self.LastHarpoonAt)
	local safeSeed = math.floor(tonumber(seed) or 1)
	self.Rng = Random.new(safeSeed)
	if self.VoyageRules ~= nil and type(self.VoyageRules.BuildEncounterPlan) == "function" then
		self.Plan = self.VoyageRules.BuildEncounterPlan(safeSeed)
	else
		self.Plan = { GuaranteedCount = 1, PlannedCount = 1, SpawnedCount = 0, FirstClueAt = 180, FirstRevealAt = 300, SecondCooldown = 120 }
	end
	self:_setAttr("TT_MonsterActive", false)
	self:_setAttr("TT_MonsterId", nil)
	self:_setAttr("TT_MonsterPhase", "Dormant")
	self:_setAttr("TT_MonsterHealth", 0)
	self:_setAttr("TT_MonsterVulnerable", false)
end

function MonsterEncounterService:_sendClue()
	if self.ClueSent then
		return
	end
	self.ClueSent = true
	self.Phase = "Foreshadowing"
	self:_setAttr("TT_MonsterPhase", self.Phase)
	local root = shipRoot(self.Ctx)
	local pos = if root ~= nil then root.Position else Vector3.zero
	self:_notice({
		Kind = "Clue",
		Title = "Something stirs beneath the waves",
		Body = "The water darkens near the hull.",
		WorldPosition = pos,
		ExpiresAt = Workspace:GetServerTimeNow() + 7,
	})
	self:_audio("Monster.Clue")
	if self.Ctx.ServiceUtil ~= nil then
		self.Ctx.ServiceUtil.incrementCounter("QA_MonsterClues", 1)
	end
end

function MonsterEncounterService:_reveal(monsterIdOverride: string?)
	local crew = crewCount(self.Ctx)
	local spec = self.Catalog
	local id = monsterIdOverride
	if id == nil then
		local index = self.SpawnedCount + 1
		if self.Catalog ~= nil and self.Catalog.Pick ~= nil then
			id = self.Catalog.Pick(self.Rng:NextInteger(1, 100000), index)
		elseif index % 2 == 1 then
			id = "Kraken"
		else
			id = "AbyssalSerpent"
		end
	end
	local monsterSpec = self.Catalog ~= nil and self.Catalog.Get(id) or nil
	if monsterSpec == nil then
		return false
	end
	self.MonsterId = id
	self.Spec = monsterSpec
	self.MaxHealth = self.Catalog.HealthFor(id, crew)
	self.Health = self.MaxHealth
	self.Active = true
	self.Phase = "Approaching"
	self.AttackCount = 0
	self.SoloEncounter = crew <= 1
	local maxCycles = if crew <= 1 then 3 else math.min(5, 3 + (crew - 1))
	self.MaxAttackCycles = maxCycles
	self.PendingSide = nil
	local now = Workspace:GetServerTimeNow()
	self.EncounterStartedAt = now
	self.PhaseEndsAt = now + 2.5
	self.NextAttackAt = 0
	self.VulnerableUntil = 0
	self.SpawnedCount += 1
	if self.Plan ~= nil then
		self.Plan.SpawnedCount = self.SpawnedCount
	end
	self:_buildProxy(id)
	local root = shipRoot(self.Ctx)
	if root ~= nil then
		self.EncounterOrigin = root.Position
	end
	if self.Ctx.Voyage ~= nil then
		self.Ctx.Voyage:BeginMonsterEncounter()
	end
	self:_setAttr("TT_MonsterActive", true)
	self:_setAttr("TT_MonsterId", id)
	self:_setAttr("TT_MonsterPhase", self.Phase)
	self:_setAttr("TT_MonsterHealth", self.Health)
	self:_setAttr("TT_MonsterMaxHealth", self.MaxHealth)
	self:_setAttr("TT_MonsterVulnerable", false)
	self:_notice({
		Kind = "Reveal",
		MonsterId = id,
		DisplayName = monsterSpec.DisplayName,
		KindText = monsterSpec.Kind,
		Title = monsterSpec.DisplayName .. " rises!",
		Body = if id == "Kraken" then "It is trying to grapple the ship. Man the harpoons!" else "It circles beneath the hull. Turn the ship and ready the harpoons!",
		Health = self.Health,
		MaxHealth = self.MaxHealth,
		ExpiresAt = now + 8,
	})
	self:_audio(monsterSpec.AudioReveal)
	if self.Ctx.Analytics ~= nil then
		local primary = firstCrewPlayer(self.Ctx, self.SessionId)
		self.Ctx.Analytics.Log(primary, "MajorMonsterSpawned", self.SpawnedCount)
		if self.SpawnedCount == 1 then
			for _, p in ipairs(sessionCrew(self.Ctx, self.SessionId)) do
				self.Ctx.Analytics.LogFunnel(p, "FirstMonsterEncounter")
			end
		end
	end
	if self.Ctx.Tutorial ~= nil then
		for _, player in ipairs(sessionCrew(self.Ctx, self.SessionId)) do
			pcall(function()
				self.Ctx.Tutorial:Show(player, "Monster")
			end)
		end
	end
	if self.Ctx.ServiceUtil ~= nil then
		self.Ctx.ServiceUtil.incrementCounter("QA_MonstersSpawned", 1)
	end
	return true
end

function MonsterEncounterService:_startAttackTelegraph(now: number)
	if self.Spec == nil then
		return
	end
	self.Phase = "Attacking"
	local telegraphSeconds = (tonumber(self.Spec.TelegraphSeconds) or 3.0) * (if self.SoloEncounter then 1.25 else 1.0)
	self.PhaseEndsAt = now + telegraphSeconds
	self:_setAttr("TT_MonsterPhase", self.Phase)
	self:_setAttr("TT_MonsterVulnerable", false)
	local side = if self.Rng:NextNumber() < 0.5 then "PORT" else "STARBOARD"
	self.PendingSide = side
	local style = tostring(self.Spec.AttackStyle or "Grapple")
	local title, body
	if style == "Pass" then
		title = "Serpent pass — " .. side
		body = "Turn the bow into the pass and brace for impact."
	else
		title = "Tentacle grab — " .. side
		body = "It is reaching for the " .. string.lower(side) .. " rail. Brace the hull."
	end
	self:_notice({
		Kind = "AttackWarning",
		MonsterId = self.MonsterId,
		Side = side,
		AttackStyle = style,
		Title = title,
		Body = body,
		ExpiresAt = now + telegraphSeconds,
	})
	self:_audio(self.Spec.AudioAttack or "Monster.Attack")
end

function MonsterEncounterService:_applyAttack(now: number)
	if self.Spec == nil then
		return
	end
	self.AttackCount += 1
	local damage = self.Ctx.ShipDamage
	local sideKey = if self.PendingSide == "STARBOARD" then "Starboard" else "Port"
	local leakZones = self.Spec.LeakZones
	local zoneId = (type(leakZones) == "table" and leakZones[sideKey]) or self.Spec.LeakZone
	if damage ~= nil then
		local dmg = (tonumber(self.Spec.AttackDamage) or 12) * (if self.SoloEncounter then 0.8 else 1.0)
		damage:TakeDamage(dmg, zoneId, self.Spec.LeakSeverity or 0.4)
	end
	local root = shipRoot(self.Ctx)
	if root ~= nil and self.Ctx.Remotes ~= nil then
		local impact = self.Ctx.Remotes.ShipHullImpact
		if impact ~= nil then
			pcall(function()
				impact:FireAllClients(root.Position, 0.7, 1.0)
			end)
		end
	end
	local vulnerableSeconds = (tonumber(self.Spec.VulnerableSeconds) or 4.5) * (if self.SoloEncounter then 1.25 else 1.0)
	self.Phase = "VulnerableWindow"
	self.VulnerableUntil = now + vulnerableSeconds
	self.PhaseEndsAt = self.VulnerableUntil
	self:_setAttr("TT_MonsterPhase", self.Phase)
	self:_setAttr("TT_MonsterVulnerable", true)
	self:_notice({
		Kind = "Vulnerable",
		MonsterId = self.MonsterId,
		Title = "Weak point exposed!",
		Body = if self.MonsterId == "Kraken" and (self.Spec.AttackStyle or "Grapple") == "Grapple"
			then "The tentacle is braced on the rail — harpoon it now."
			else "The serpent surfaces — fire the harpoons now.",
		Health = self.Health,
		MaxHealth = self.MaxHealth,
		ExpiresAt = now + vulnerableSeconds,
	})
end

function MonsterEncounterService:_resolve(outcome: string)
	if not self.Active then
		return
	end
	local monsterId = self.MonsterId
	self.Active = false
	self.Phase = "Resolved"
	self.LastOutcome = outcome
	self.VulnerableUntil = 0
	self:_setAttr("TT_MonsterActive", false)
	self:_setAttr("TT_MonsterPhase", "Resolved")
	self:_setAttr("TT_MonsterVulnerable", false)
	self:_setAttr("TT_MonsterLastOutcome", outcome)
	self:_setAttr("TT_MonsterHealth", math.max(0, self.Health))
	if self.Ctx.Voyage ~= nil then
		self.Ctx.Voyage:ResolveMonsterEncounter()
	end
	local spec = self.Spec
	for _, player in ipairs(sessionCrew(self.Ctx, self.SessionId)) do
		if self.Ctx.Progression ~= nil and monsterId ~= nil then
			pcall(function()
				self.Ctx.Progression:AwardMonsterOutcome(player, monsterId, outcome, spec and spec.Rewards and spec.Rewards[outcome])
			end)
		end
	end
	local crew = sessionCrew(self.Ctx, self.SessionId)
	for _, player in ipairs(crew) do
		if player.Parent == Players and self.Ctx.Remotes ~= nil and self.Ctx.Remotes.MonsterNotice ~= nil then
			pcall(function()
				self.Ctx.Remotes.MonsterNotice:FireClient(player, {
					Kind = "Resolved",
					MonsterId = monsterId,
					Outcome = outcome,
					Title = if outcome == "Defeated" then "Monster defeated!" elseif outcome == "DrivenOff" then "Monster driven off!" else "You escaped the monster",
					Body = if spec ~= nil then spec.DisplayName .. " — " .. outcome else tostring(outcome),
					ExpiresAt = Workspace:GetServerTimeNow() + 8,
				})
			end)
		end
	end
	if self.Ctx.Analytics ~= nil then
		self.Ctx.Analytics.Log(firstCrewPlayer(self.Ctx, self.SessionId), "MajorMonsterResolved", 1)
	end
	if self.Ctx.ServiceUtil ~= nil then
		self.Ctx.ServiceUtil.incrementCounter("QA_MonstersResolved", 1)
		self.Ctx.ServiceUtil.setDebugAttribute("MonsterLastOutcome", outcome)
	end
	if self.Spec ~= nil then
		self:_audio(if outcome == "Defeated" then "Monster.Retreat" else "Monster.Retreat")
	end
	task.delay(2.0, function()
		if not self.Active then
			self:_cleanupProxy()
		end
	end)
	local plan = self.Plan
	if plan ~= nil and self.SpawnedCount < (plan.PlannedCount or 1) then
		local elapsed = if self.Ctx.Voyage ~= nil then self.Ctx.Voyage:GetElapsed() else 0
		self.SecondReadyAt = elapsed + (tonumber(plan.SecondCooldown) or 120)
		self.Phase = "Cooldown"
		self:_setAttr("TT_MonsterPhase", "Cooldown")
	end
end

function MonsterEncounterService:FireHarpoon(player: Player, stationId: string): (boolean, string)
	if not self.Active or self.Phase ~= "VulnerableWindow" or self.Spec == nil then
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.HarpoonResult ~= nil then
			pcall(function()
				self.Ctx.Remotes.HarpoonResult:FireClient(player, { Success = false, Message = "No weak point in range." })
			end)
		end
		return false, "No weak point exposed."
	end
	if player == nil or player.Parent ~= Players or self.Ctx.ServiceUtil == nil then
		return false, "Unavailable."
	end
	local sessionId = self.Ctx.ServiceUtil.getPlayerSessionId(player)
	if sessionId == nil or sessionId ~= self.SessionId then
		return false, "Not in this voyage."
	end
	if stationId ~= "HarpoonPort" and stationId ~= "HarpoonStarboard" then
		return false, "Use a harpoon launcher."
	end
	if self.Ctx.Stations ~= nil and type(self.Ctx.Stations.IsNearStation) == "function" and not self.Ctx.Stations:IsNearStation(player, stationId) then
		return false, "Too far from the harpoon launcher."
	end
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return false, "You cannot fire the harpoon right now."
	end
	local now = os.clock()
	local cooldown = tonumber(self.Spec.HarpoonCooldown) or 1.0
	if now - (self.LastHarpoonAt[player.UserId] or -math.huge) < cooldown then
		return false, "Harpoon reloading."
	end
	self.LastHarpoonAt[player.UserId] = now
	local damage = tonumber(self.Spec.HarpoonDamage) or 24
	local root = shipRoot(self.Ctx)
	if root ~= nil then
		local winchLevel = math.clamp(math.floor(tonumber(root:GetAttribute("Refit_WinchLevel")) or 0), 0, 3)
		damage *= 1 + winchLevel * 0.1
	end
	self.Health = math.max(0, self.Health - damage)
	self:_setAttr("TT_MonsterHealth", self.Health)
	for _, p in ipairs(sessionCrew(self.Ctx, self.SessionId)) do
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.HarpoonResult ~= nil then
			pcall(function()
				self.Ctx.Remotes.HarpoonResult:FireClient(p, {
					Success = true,
					Damage = damage,
					Health = self.Health,
					MaxHealth = self.MaxHealth,
					MonsterId = self.MonsterId,
					Message = string.format("Harpoon hit! %d/%d", math.floor(self.Health + 0.5), math.floor(self.MaxHealth + 0.5)),
				})
			end)
		end
	end
	if self.Ctx.ServiceUtil ~= nil then
		self.Ctx.ServiceUtil.incrementCounter("QA_HarpoonHits", 1)
	end
	if self.Health <= 0 then
		self:_resolve("Defeated")
	else
		-- Brief vulnerability extension reward so a crew can chain hits.
		self.VulnerableUntil = math.max(self.VulnerableUntil, Workspace:GetServerTimeNow() + 0.35)
		self.PhaseEndsAt = self.VulnerableUntil
	end
	return true, string.format("Harpoon hit (%d damage).", math.floor(damage + 0.5))
end

function MonsterEncounterService:_stepEncounter(now: number)
	local root = shipRoot(self.Ctx)
	local phaseVoyage = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase or "AwaitingValidatedPlayers"
	if not self.Active then
		-- Schedule clue / first reveal / second reveal.
		local plan = self.Plan
		if plan == nil or self.SessionId == nil then
			return
		end
		local elapsed = if self.Ctx.Voyage ~= nil then self.Ctx.Voyage:GetElapsed() else 0
		local inOpenVoyage = phaseVoyage == "ActiveVoyage"
		if inOpenVoyage and not self.ClueSent and self.SpawnedCount == 0 and elapsed >= (tonumber(plan.FirstClueAt) or 180) then
			self:_sendClue()
		end
		local canSpawnFirst = self.SpawnedCount == 0 and (elapsed >= (tonumber(plan.FirstRevealAt) or 300) or phaseVoyage == "ReturningToTunnel")
		local canSpawnSecond = self.SpawnedCount > 0
			and self.SpawnedCount < (tonumber(plan.PlannedCount) or 1)
			and self.SpawnedCount < 2
			and self.SecondReadyAt ~= nil
			and elapsed >= self.SecondReadyAt
		if (canSpawnFirst or canSpawnSecond) and (phaseVoyage == "ActiveVoyage" or phaseVoyage == "ReturningToTunnel") then
			self:_reveal()
		end
		return
	end

	local phase = self.Phase
	local spec = self.Spec
	if spec == nil then
		return
	end
	if phase == "Approaching" then
		if now >= self.PhaseEndsAt then
			self:_startAttackTelegraph(now)
		end
	elseif phase == "Attacking" then
		if now >= self.PhaseEndsAt then
			self:_applyAttack(now)
		end
	elseif phase == "VulnerableWindow" then
		if now >= self.PhaseEndsAt then
			self.Phase = "Attacking"
			self:_setAttr("TT_MonsterPhase", self.Phase)
			self:_setAttr("TT_MonsterVulnerable", false)
			if self.AttackCount >= self.MaxAttackCycles then
				self:_resolve("DrivenOff")
				return
			end
			self.Phase = "Approaching"
			self.PhaseEndsAt = now + math.max(2.0, (tonumber(spec.AttackInterval) or 8.0) - (tonumber(spec.TelegraphSeconds) or 3.0))
			self:_setAttr("TT_MonsterPhase", self.Phase)
			self:_setAttr("TT_MonsterVulnerable", false)
		end
	end

	-- Escape checks: ship sailed far away or encounter timed out without resolution.
	if root ~= nil then
		local distance = Vector3.new(root.Position.X - self.EncounterOrigin.X, 0, root.Position.Z - self.EncounterOrigin.Z).Magnitude
		if distance >= (tonumber(spec.EscapeDistance) or 260) then
			self:_resolve("Escaped")
			return
		end
		if now - self.EncounterStartedAt >= (tonumber(spec.EscapeAfterSeconds) or 120) and self.Health > 0 then
			self:_resolve("Escaped")
			return
		end
	end

	-- Keep the encounter in the MonsterEncounter phase.
	if self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase == "ActiveVoyage" then
		self.Ctx.Voyage:BeginMonsterEncounter()
	end
end

function MonsterEncounterService:Step(dt: number)
	local now = Workspace:GetServerTimeNow()
	local phaseVoyage = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase or "AwaitingValidatedPlayers"
	if phaseVoyage == "Aborted" or phaseVoyage == "Closed" or phaseVoyage == "Debrief" then
		if self.Active then
			self:_cleanupProxy()
			self.Active = false
			self.Phase = "Dormant"
		end
		return
	end
	pcall(function()
		self:_stepEncounter(now)
	end)
	if self.Active and #self.ProxyParts > 0 then
		pcall(function()
			self:_updateProxyVisual(now)
		end)
	end
end

function MonsterEncounterService:ForceClue(): boolean
	self:_sendClue()
	return true
end

function MonsterEncounterService:ForceRevealNow(monsterIdOverride: string?): boolean
	if self.Active then
		return false
	end
	if self.Plan == nil then
		self:ResetForVoyage(self.Ctx.Voyage and self.Ctx.Voyage.SessionId or "qa", math.floor(os.clock() * 1000))
	end
	if self.Plan ~= nil and self.SpawnedCount == 0 then
		self.Plan.PlannedCount = math.max(1, tonumber(self.Plan.PlannedCount) or 1)
		self.Plan.FirstRevealAt = 0
	end
	return self:_reveal(monsterIdOverride)
end

function MonsterEncounterService:HasPendingGuaranteedAppearance(): boolean
	if self.Active then
		return false
	end
	if self.Plan == nil or self.SessionId == nil then
		return false
	end
	return self.SpawnedCount == 0 and (tonumber(self.Plan.GuaranteedCount) or 1) >= 1
end

function MonsterEncounterService:ForceGuaranteedAppearance(): boolean
	if not self:HasPendingGuaranteedAppearance() then
		return false
	end
	return self:_reveal()
end

function MonsterEncounterService:ForceResolve(outcome: string?): boolean
	local chosen = outcome or "DrivenOff"
	if chosen ~= "Defeated" and chosen ~= "DrivenOff" and chosen ~= "Escaped" then
		chosen = "DrivenOff"
	end
	if not self.Active then
		return false
	end
	self:_resolve(chosen)
	return true
end

function MonsterEncounterService:Start()
	if self.Connection ~= nil then
		return
	end
	local accum = 0
	self.Connection = RunService.Heartbeat:Connect(function(dt)
		accum += math.clamp(dt, 0, 0.5)
		if accum < 0.1 then
			return
		end
		local step = accum
		accum = 0
		self:Step(step)
	end)
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.HarpoonRequest ~= nil then
		self.Ctx.Remotes.HarpoonRequest.OnServerEvent:Connect(function(player, stationId)
			if type(stationId) ~= "string" or (stationId ~= "HarpoonPort" and stationId ~= "HarpoonStarboard") then
				return
			end
			pcall(function()
				self:FireHarpoon(player, stationId)
			end)
		end)
	end
end

function MonsterEncounterService:RemovePlayer(player: Player)
	self.LastHarpoonAt[player.UserId] = nil
end

function MonsterEncounterService:Stop()
	self:_cleanupProxy()
	self.Active = false
	if self.Connection ~= nil then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
end

return MonsterEncounterService
