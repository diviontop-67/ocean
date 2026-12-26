--!nonstrict
-- The explicit V1.2 place never starts this legacy gameplay owner.
if game:GetService("Workspace"):GetAttribute("TT_GameplayExperience") == "SubmarineV12" then return end
--[[
	StormLightningClient
	Client presentation controller for the storm lightning slice.

	- Listens to ReplicatedStorage.StormLightningEvent (authoritative server
	  scheduler StormLightningServer) and validates/dedupes payloads.
	- Computes thunder timing from the listener position to the nearest segment
	  of the server-authored lightning polyline (closest-point-on-segment),
	  using 1 stud = 0.28 m and 343 m/s; subtracts network elapsed time from
	  event StartTime so thunder is never delayed twice.
	- Requests thunder playback from StormAudio in three categories
	  (close / mid / distant) with distance-adjusted delay.
	- Renders rare hero bolts (RareNearbyStrike) as pooled textured Beams from
	  the payload BoltPoints polyline (existing lightningCore / lightningGlow
	  textures), with brief multi-pulse flicker and cleanup.
	- Publishes Workspace attributes StormLightningBoltFlash (0..1.2 pulse
	  envelope for cloud-flash modulation) and StormLightningBoltDir (latest
	  event direction). It never writes StormWeather's StormLightningFlash /
	  StormSheetFlash.
	- Starts the layered StormAudio soundscape (beds + thunder), follows
	  calm/normal/stormy presets through StormOceanPresetChanged and attribute
	  hooks, and suppresses/attenuates audio when underwater or when
	  Workspace attribute "StormAudioMuffle" is set.
	- One centralized update loop (RunService.Heartbeat) drives scheduled bolt
	  triggers, pulse envelopes and flash decay; it early-returns while idle.

	Safe if Remotes / assets are missing: audio beds still start, bolt pool is
	created lazily on the first visible bolt, all asset calls are guarded.
]]

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

-- When the TEMPEST TIDE loading/title menu is installed, gameplay storm audio
-- and lightning visuals stay silent until the player presses Begin Voyage.
do
	local ReplicatedFirst = game:GetService("ReplicatedFirst")
	if ReplicatedFirst:FindFirstChild("Menu") ~= nil then
		local handoff = ReplicatedFirst:WaitForChild("HandoffSignals", 30)
		if handoff ~= nil and handoff:GetAttribute("VoyageStarted") ~= true then
			local ev = handoff:FindFirstChild("VoyageStarted")
			if ev ~= nil and ev:IsA("BindableEvent") then
				local done = false
				local conn = ev.Event:Connect(function()
					done = true
				end)
				while not done and handoff:GetAttribute("VoyageStarted") ~= true do
					task.wait(0.1)
				end
				conn:Disconnect()
			else
				while handoff:GetAttribute("VoyageStarted") ~= true do
					task.wait(0.1)
				end
			end
		end
	end
end

local sharedFolder = ReplicatedStorage:WaitForChild("OceanShared", 20)
local Data = nil
if sharedFolder ~= nil then
	local okData, mod = pcall(function()
		return require(sharedFolder:WaitForChild("StormLightningData", 10))
	end)
	if okData then
		Data = mod
	else
		warn("[StormLightningClient] StormLightningData unavailable: " .. tostring(mod))
	end
end
if Data == nil then
	warn("[StormLightningClient] StormLightningData missing; lightning client disabled")
	return
end

local StormAudio = nil
if sharedFolder ~= nil then
	local okAudio, mod = pcall(function()
		return require(sharedFolder:WaitForChild("StormAudio", 10))
	end)
	if okAudio then
		StormAudio = mod
	else
		warn("[StormLightningClient] StormAudio unavailable: " .. tostring(mod))
	end
end

local isMobile = (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
	or Workspace:GetAttribute("StormForceMobile") == true

-- Existing storm lightning textures (same IDs as StormOceanClient STORM_TEXTURES).
local LIGHTNING_CORE = "rbxassetid://140500783287783" -- assets/storm/lightning_core.png
local LIGHTNING_GLOW = "rbxassetid://110529699924620" -- assets/storm/lightning_glow.png

-- Thick readable bolt: near-white core + soft cool-silver halo. Widths are in
-- studs and scale with strike distance so bolts stay legible at 280-680 studs
-- (matching the legacy 6.4/46-stud lightning beams, minus the blue cast).
local CORE_WIDTH = 6.0
local HALO_WIDTH = 30.0
local CORE_COLOR = Color3.fromRGB(245, 248, 255)
local HALO_COLOR = Color3.fromRGB(186, 200, 218)
local BRANCH_CORE_COLOR = Color3.fromRGB(232, 238, 246)
local BRANCH_HALO_COLOR = Color3.fromRGB(176, 188, 204)

local MAX_POINTS = Data.MAX_BOLT_POINTS -- 16
local MAX_SEGMENTS = MAX_POINTS - 1
local MAX_BRANCHES = Data.MAX_BOLT_BRANCHES or 4
local MAX_BRANCH_POINTS = Data.MAX_BRANCH_POINTS or 8
local MAX_BRANCH_SEGMENTS = MAX_BRANCH_POINTS - 1
local SLOT_COUNT = 2
local PENDING_BOLT_MAX = 6
local MIN_BOLT_SPACING = 0.35
local STALE_THUNDER_SECONDS = 8.0
local MAX_DELAY_SECONDS = 15.0
local EVENT_ID_HISTORY = Data.MAX_EVENT_ID_HISTORY or 64

local STATE_KEY_FLASH = "StormLightningBoltFlash"
local STATE_KEY_DIR = "StormLightningBoltDir"

local function getPoolDebug(): Instance
	local existing = Workspace:FindFirstChild("PoolDebug")
	if existing ~= nil then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "PoolDebug"
	folder.Parent = Workspace
	return folder
end

local poolDebug = getPoolDebug()

local function resolvePresetName(name: any): string
	return Data.resolvePreset(name)
end

local function currentPresetFallback(): string
	local direct = Workspace:GetAttribute("StormOceanPreset")
	if type(direct) == "string" then
		return direct
	end
	local poolAttr = poolDebug:GetAttribute("OceanPreset")
	if type(poolAttr) == "string" then
		return poolAttr
	end
	local rsAttr = ReplicatedStorage:GetAttribute("StormOceanPreset")
	if type(rsAttr) == "string" then
		return rsAttr
	end
	return "stormy"
end

-- ---------------------------------------------------------------------------
-- Audio controller bootstrap
-- ---------------------------------------------------------------------------

local audio = nil
if StormAudio ~= nil then
	local assetsOverride = nil
	-- Optional integration hook: a ModuleScript returning the SoundLibrary
	-- `_asset_ids_audio.json` table (semantic key -> asset id).
	local overrideCandidates = {}
	if sharedFolder ~= nil then
		local sharedOverride = sharedFolder:FindFirstChild("StormAudioAssetOverrides")
		if sharedOverride ~= nil then
			table.insert(overrideCandidates, sharedOverride)
		end
	end
	local rsOverride = ReplicatedStorage:FindFirstChild("StormAudioAssetOverrides")
	if rsOverride ~= nil then
		table.insert(overrideCandidates, rsOverride)
	end
	for _, candidate in ipairs(overrideCandidates) do
		if candidate ~= nil and candidate:IsA("ModuleScript") then
			local ok, result = pcall(require, candidate)
			if ok and type(result) == "table" then
				assetsOverride = result
			else
				warn("[StormLightningClient] StormAudioAssetOverrides failed to load: " .. tostring(result))
			end
			break
		end
	end

	local tierOverride = Workspace:GetAttribute("StormQualityTier")
	local audioQuality = if tierOverride == "low" then "low" elseif tierOverride == "medium" then "medium" elseif tierOverride == "high" then "high" else if isMobile then "low" else "high"
	local ok, instance = pcall(function()
		return StormAudio.new({
			preset = currentPresetFallback(),
			masterVolume = 0.68,
			quality = audioQuality,
			assets = assetsOverride,
		})
	end)
	if ok and instance ~= nil then
		audio = instance
		pcall(function()
			audio:start()
		end)
	else
		warn("[StormLightningClient] StormAudio failed to initialise: " .. tostring(instance))
	end
end

local function applyPresetToAudio(name: any): ()
	if audio ~= nil then
		pcall(function()
			audio:setPreset(resolvePresetName(name))
		end)
	end
end

-- Preset hooks (client relay, Workspace / ReplicatedStorage / PoolDebug attrs).
do
	local presetChanged = ReplicatedStorage:FindFirstChild("StormOceanPresetChanged")
	if presetChanged == nil then
		local ok, found = pcall(function()
			return ReplicatedStorage:WaitForChild("StormOceanPresetChanged", 5)
		end)
		if ok then
			presetChanged = found
		end
	end
	if presetChanged ~= nil and presetChanged:IsA("RemoteEvent") then
		presetChanged.OnClientEvent:Connect(function(presetName: any)
			if type(presetName) == "string" then
				applyPresetToAudio(presetName)
			end
		end)
	end
	Workspace:GetAttributeChangedSignal("StormOceanPreset"):Connect(function()
		local name = Workspace:GetAttribute("StormOceanPreset")
		if type(name) == "string" then
			applyPresetToAudio(name)
		end
	end)
	poolDebug:GetAttributeChangedSignal("OceanPreset"):Connect(function()
		local name = poolDebug:GetAttribute("OceanPreset")
		if type(name) == "string" then
			applyPresetToAudio(name)
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Pooled bolt visuals (lazy build on first RareNearbyStrike)
-- ---------------------------------------------------------------------------

local vfxFolder: Folder? = nil
local slots: { any } = {}
local activeBolts: { any } = {}
local pendingBolts: { any } = {}

-- ---------------------------------------------------------------------------
-- StormRevealLandmark cache + rare client-local flash reveal
--
-- Server-tagged exterior rocks/islands (StormOceanServer) are cached with
-- add/remove signals. On a real, non-duplicate lightning payload a minority of
-- flashes shortlist landmarks in the camera's forward cone by distance and
-- per-landmark cooldown, reject occluded/indoor candidates, then briefly light
-- the chosen rock with a bounded local PointLight that follows the flash
-- envelope. No models, UI or outlines are created.
-- ---------------------------------------------------------------------------

local LANDMARK_TAG = "StormRevealLandmark"
local REVEAL_MAX_LANDMARKS = 64
local REVEAL_BASE_CHANCE = 0.14
local REVEAL_RARE_CHANCE = 0.28
local REVEAL_DISTANT_CHANCE = 0.16
local REVEAL_GLOBAL_COOLDOWN = 2.5
local REVEAL_MAX_DURATION = 0.34 -- <= server flash pulse envelope (~0.35 s)
local REVEAL_STALE_SECONDS = 0.25
local REVEAL_FORWARD_DOT = 0.45 -- ~63 degree forward cone
local REVEAL_LIGHT_COLOR = Color3.fromRGB(200, 216, 236)
local REVEAL_MIN_COOLDOWN = 4
local REVEAL_MAX_COOLDOWN = 60

local landmarks: { [Instance]: any } = {}
local landmarkOrder: { Instance } = {}
local landmarkConnections: { RBXScriptConnection } = {}
local revealParams: RaycastParams? = nil
local activeReveal: any = nil
local lastRevealAt = -100
local revealCount = 0

local function stopActiveReveal(): ()
	local reveal = activeReveal
	if reveal == nil then
		return
	end
	activeReveal = nil
	local light = reveal.light
	if light ~= nil then
		pcall(function()
			light.Enabled = false
			light.Brightness = 0
			light:Destroy()
		end)
	end
	pcall(function()
		poolDebug:SetAttribute("StormLightningRevealActive", false)
	end)
end

local function resolveLandmarkPosition(inst: Instance): Vector3?
	if inst:IsA("BasePart") then
		return inst.Position
	end
	if inst:IsA("Model") then
		local model = inst :: any
		local primary = model.PrimaryPart
		if primary ~= nil and primary:IsA("BasePart") then
			return primary.Position
		end
		local ok, cf = pcall(function()
			return model:GetPivot()
		end)
		if ok and typeof(cf) == "CFrame" then
			return cf.Position
		end
	end
	return nil
end

local function resolveLandmarkAnchor(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	end
	if inst:IsA("Model") then
		local model = inst :: any
		local primary = model.PrimaryPart
		if primary ~= nil and primary:IsA("BasePart") then
			return primary
		end
		for _, descendant in ipairs(inst:GetDescendants()) do
			if descendant:IsA("BasePart") then
				return descendant
			end
		end
	end
	return nil
end

local function readLandmarkNumber(inst: Instance, attrName: string, default: number, minValue: number, maxValue: number): number
	local value = inst:GetAttribute(attrName)
	if type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge then
		return math.clamp(value, minValue, maxValue)
	end
	return default
end

local function removeLandmark(inst: Instance): ()
	local info = landmarks[inst]
	if info == nil then
		return
	end
	landmarks[inst] = nil
	for i = #landmarkOrder, 1, -1 do
		if landmarkOrder[i] == inst then
			table.remove(landmarkOrder, i)
		end
	end
	if activeReveal ~= nil and activeReveal.landmark == inst then
		stopActiveReveal()
	end
	poolDebug:SetAttribute("StormRevealLandmarkCount", #landmarkOrder)
end

local function addLandmark(inst: Instance): ()
	if inst == nil or landmarks[inst] ~= nil then
		return
	end
	if #landmarkOrder >= REVEAL_MAX_LANDMARKS then
		return
	end
	local position = resolveLandmarkPosition(inst)
	if position == nil then
		return
	end
	local minDistance = readLandmarkNumber(inst, "RevealMinDistance", 32, 8, 200)
	local maxDistance = readLandmarkNumber(inst, "RevealMaxDistance", 480, 60, 1200)
	if maxDistance <= minDistance then
		maxDistance = minDistance + 40
	end
	landmarks[inst] = {
		instance = inst,
		anchor = resolveLandmarkAnchor(inst),
		position = position,
		minDistance = minDistance,
		maxDistance = maxDistance,
		priority = readLandmarkNumber(inst, "RevealPriority", 0.5, 0, 2),
		cooldown = readLandmarkNumber(inst, "RevealCooldown", 12, REVEAL_MIN_COOLDOWN, REVEAL_MAX_COOLDOWN),
		lastReveal = -math.huge,
	}
	table.insert(landmarkOrder, inst)
	poolDebug:SetAttribute("StormRevealLandmarkCount", #landmarkOrder)
end

local function isIndoorOrCave(position: Vector3): boolean
	local factor = Workspace:GetAttribute("StormIndoorFactor")
	if type(factor) == "number" and factor == factor and factor > 0.5 then
		return true
	end
	if Workspace:GetAttribute("StormIndoor") == true
		or Workspace:GetAttribute("StormInCave") == true
		or Workspace:GetAttribute("StormLightningIndoor") == true then
		return true
	end
	-- Live tunnel geometry probe (cave interior, including the ship spawn).
	local tunnel = Workspace:FindFirstChild("Tunnel")
	if tunnel ~= nil and tunnel:IsA("Model") then
		local origin = tunnel:GetAttribute("TunnelOrigin")
		local length = tunnel:GetAttribute("TunnelLength")
		if typeof(origin) == "Vector3" and type(length) == "number" and length > 0 then
			local rel = position - origin
			if math.abs(rel.X) <= 30 and math.abs(rel.Y) <= 34 and rel.Z >= -8 and rel.Z <= length + 16 then
				return true
			end
		end
		local ok, cf, size = pcall(function()
			return tunnel:GetBoundingBox()
		end)
		if ok and typeof(cf) == "CFrame" and typeof(size) == "Vector3" then
			local localPos = cf:PointToObjectSpace(position)
			if math.abs(localPos.X) <= size.X * 0.5 + 8
				and math.abs(localPos.Y) <= size.Y * 0.5 + 12
				and math.abs(localPos.Z) <= size.Z * 0.5 + 8 then
				return true
			end
		end
	end
	return false
end

local function getRevealRaycastParams(): RaycastParams
	if revealParams == nil then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.IgnoreWater = true
		params.RespectCanCollide = false
		revealParams = params
	end
	return revealParams
end

local function landmarkVisible(camPos: Vector3, targetPos: Vector3, target: Instance): boolean
	local params = getRevealRaycastParams()
	local filter: { Instance } = { target }
	local character = player and player.Character
	if character ~= nil then
		table.insert(filter, character)
	end
	if vfxFolder ~= nil then
		table.insert(filter, vfxFolder)
	end
	params.FilterDescendantsInstances = filter

	local function clearTo(point: Vector3): boolean
		local delta = point - camPos
		local dist = delta.Magnitude
		if dist < 1 then
			return true
		end
		local hit = Workspace:Raycast(camPos, delta, params)
		return hit == nil or hit.Distance >= dist - 2
	end
	if clearTo(targetPos) then
		return true
	end
	-- Crown sample: low foreground rocks may hide the base while the top shows.
	return clearTo(targetPos + Vector3.new(0, 6, 0))
end

local function startReveal(info: any, distance: number, payload: any, nowServer: number): ()
	local anchor = info.anchor
	if anchor == nil or not anchor:IsDescendantOf(Workspace) then
		anchor = resolveLandmarkAnchor(info.instance)
		info.anchor = anchor
	end
	if anchor == nil then
		return
	end
	stopActiveReveal()

	local light = Instance.new("PointLight")
	light.Name = "StormRevealFlashLight"
	light.Color = REVEAL_LIGHT_COLOR
	light.Range = math.clamp(28 + info.priority * 16, 24, 48)
	light.Brightness = 0
	light.Enabled = false
	light.Shadows = false
	light.Parent = anchor

	local pulses = if type(payload.PulseCount) == "number" then math.clamp(payload.PulseCount, 1, 3) else 1
	local duration = math.clamp(0.14 + 0.05 * pulses, 0.14, REVEAL_MAX_DURATION)
	local seed = if type(payload.Seed) == "number" then payload.Seed else payload.EventId or 1
	local phase = (seed % 628) * 0.01

	info.lastReveal = nowServer
	lastRevealAt = nowServer
	revealCount += 1
	activeReveal = {
		landmark = info.instance,
		anchor = anchor,
		light = light,
		startTime = payload.StartTime,
		duration = duration,
		peak = math.clamp(0.32 + info.priority * 0.28, 0.28, 0.82),
		phase = phase,
	}

	poolDebug:SetAttribute("StormLightningRevealCount", revealCount)
	poolDebug:SetAttribute("StormLightningLastReveal", info.instance.Name)
	poolDebug:SetAttribute("StormLightningLastRevealDistance", distance)
	poolDebug:SetAttribute("StormLightningLastRevealTime", nowServer)
	poolDebug:SetAttribute("StormLightningLastRevealEventId", payload.EventId or 0)
	poolDebug:SetAttribute("StormLightningLastRevealType", payload.Type or "")
	poolDebug:SetAttribute("StormLightningRevealActive", true)
end

local function updateReveal(nowServer: number): ()
	local reveal = activeReveal
	if reveal == nil then
		return
	end
	local rel = nowServer - reveal.startTime
	if rel < 0 then
		return
	end
	local anchor = reveal.anchor
	if rel >= reveal.duration or anchor == nil or not anchor:IsDescendantOf(Workspace) then
		stopActiveReveal()
		return
	end
	local k = rel / reveal.duration
	local attack = math.min(rel / 0.035, 1)
	local decay = math.pow(1 - k, 1.8) * (0.82 + 0.18 * math.abs(math.sin(rel * 71 + reveal.phase)))
	local env = math.clamp(attack * decay, 0, 1)
	reveal.light.Enabled = env > 0.01
	reveal.light.Brightness = reveal.peak * env
end

local function tryRevealLandmark(payload: any, nowServer: number): ()
	if activeReveal ~= nil then
		return
	end
	if nowServer - lastRevealAt < REVEAL_GLOBAL_COOLDOWN then
		return
	end
	if nowServer - payload.StartTime > REVEAL_STALE_SECONDS then
		return
	end
	local cam = Workspace.CurrentCamera
	if cam == nil then
		return
	end
	local camPos = cam.CFrame.Position
	if isIndoorOrCave(camPos) then
		poolDebug:SetAttribute("StormLightningRevealLastResult", "indoor")
		return
	end
	local look = cam.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.05 then
		return
	end
	flatLook = flatLook.Unit

	-- Deterministic per-event roll: most flashes stay ordinary.
	local seed = if type(payload.Seed) == "number" then payload.Seed else payload.EventId or 1
	local rng = Random.new(seed + 7919)
	local chance = REVEAL_BASE_CHANCE
	if payload.Type == "RareNearbyStrike" then
		chance = REVEAL_RARE_CHANCE
	elseif payload.Type == "DistantCloudToCloud" then
		chance = REVEAL_DISTANT_CHANCE
	end
	if rng:NextNumber() >= chance then
		return
	end

	local bestInfo = nil
	local bestScore = -math.huge
	local bestDistance = 0
	local checked = 0
	for _, inst in ipairs(landmarkOrder) do
		checked += 1
		if checked > REVEAL_MAX_LANDMARKS then
			break
		end
		local info = landmarks[inst]
		if info ~= nil and info.instance:IsDescendantOf(Workspace) then
			local delta = info.position - camPos
			local flat = Vector3.new(delta.X, 0, delta.Z)
			local flatDist = flat.Magnitude
			if flatDist >= info.minDistance and flatDist <= info.maxDistance then
				local alignment = if flatDist > 0.001 then flat:Dot(flatLook) / flatDist else 0
				if alignment >= REVEAL_FORWARD_DOT and nowServer - info.lastReveal >= info.cooldown then
					if landmarkVisible(camPos, info.position, inst) then
						local distN = (flatDist - info.minDistance) / math.max(info.maxDistance - info.minDistance, 1)
						local score = info.priority * 0.6 + alignment * 0.5 - distN * 0.25
						if score > bestScore then
							bestScore = score
							bestInfo = info
							bestDistance = flatDist
						end
					end
				end
			end
		end
	end
	if bestInfo == nil then
		return
	end
	startReveal(bestInfo, bestDistance, payload, nowServer)
end

do
	for _, inst in ipairs(CollectionService:GetTagged(LANDMARK_TAG)) do
		addLandmark(inst)
	end
	table.insert(landmarkConnections, CollectionService:GetInstanceAddedSignal(LANDMARK_TAG):Connect(addLandmark))
	table.insert(landmarkConnections, CollectionService:GetInstanceRemovedSignal(LANDMARK_TAG):Connect(removeLandmark))
	poolDebug:SetAttribute("StormRevealLandmarkCount", #landmarkOrder)
end

local function makeBeam(parent: Instance, name: string, color: Color3, width: number, transparency: number, texture: string): Beam
	local beam = Instance.new("Beam")
	beam.Name = name
	beam.Enabled = false
	beam.Color = ColorSequence.new(color)
	beam.Transparency = NumberSequence.new(transparency)
	beam.Width0 = width
	beam.Width1 = width
	beam.CurveSize0 = 0
	beam.CurveSize1 = 0
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Segments = 1
	beam.TextureSpeed = 0
	beam.TextureLength = 1
	beam.TextureMode = Enum.TextureMode.Stretch
	beam.ZOffset = 0
	if texture ~= "" then
		beam.Texture = texture
	end
	beam.Parent = parent
	return beam
end

local function buildPool(): ()
	if vfxFolder ~= nil then
		return
	end
	local old = Workspace:FindFirstChild("StormLightningVfx")
	if old ~= nil then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "StormLightningVfx"
	folder.Parent = Workspace
	vfxFolder = folder

	local hasCore = LIGHTNING_CORE ~= ""
	local hasGlow = LIGHTNING_GLOW ~= ""
	local coreTexture = if hasCore then LIGHTNING_CORE elseif hasGlow then LIGHTNING_GLOW else ""
	local haloTexture = if hasGlow then LIGHTNING_GLOW elseif hasCore then LIGHTNING_CORE else ""

	local preloadList: { Instance } = {}

	for slotIndex = 1, SLOT_COUNT do
		local anchor = Instance.new("Part")
		anchor.Name = "LightningAnchor_" .. tostring(slotIndex)
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.CastShadow = false
		anchor.Massless = true
		anchor.Transparency = 1
		anchor.Size = Vector3.new(1, 1, 1)
		anchor.CFrame = CFrame.new(0, 0, 0)
		anchor.Parent = folder

		local points: { Attachment } = {}
		for i = 1, MAX_POINTS do
			local attachment = Instance.new("Attachment")
			attachment.Name = "P" .. tostring(i)
			attachment.Position = Vector3.zero
			attachment.Visible = false
			attachment.Parent = anchor
			points[i] = attachment
		end

		local segments = {}
		for i = 1, MAX_SEGMENTS do
			segments[i] = {
				core = makeBeam(anchor, "Core", CORE_COLOR, CORE_WIDTH, 0.02, coreTexture),
				halo = makeBeam(anchor, "Halo", HALO_COLOR, HALO_WIDTH, 0.74, haloTexture),
			}
			table.insert(preloadList, segments[i].core)
			table.insert(preloadList, segments[i].halo)
		end

		local branches = {}
		for b = 1, MAX_BRANCHES do
			local bPoints: { Attachment } = {}
			for i = 1, MAX_BRANCH_POINTS do
				local attachment = Instance.new("Attachment")
				attachment.Name = "B" .. tostring(b) .. "_P" .. tostring(i)
				attachment.Position = Vector3.zero
				attachment.Visible = false
				attachment.Parent = anchor
				bPoints[i] = attachment
			end
			local bSegments = {}
			for i = 1, MAX_BRANCH_SEGMENTS do
				bSegments[i] = {
					core = makeBeam(anchor, "BranchCore", BRANCH_CORE_COLOR, CORE_WIDTH * 0.45, 0.04, coreTexture),
					halo = makeBeam(anchor, "BranchHalo", BRANCH_HALO_COLOR, HALO_WIDTH * 0.45, 0.80, haloTexture),
				}
				table.insert(preloadList, bSegments[i].core)
				table.insert(preloadList, bSegments[i].halo)
			end
			branches[b] = {
				points = bPoints,
				segments = bSegments,
				visibleSegments = 0,
			}
		end

		local lightPart = Instance.new("Part")
		lightPart.Name = "StrikeLight_" .. tostring(slotIndex)
		lightPart.Anchored = true
		lightPart.CanCollide = false
		lightPart.CanQuery = false
		lightPart.CanTouch = false
		lightPart.CastShadow = false
		lightPart.Massless = true
		lightPart.Transparency = 1
		lightPart.Size = Vector3.new(1, 1, 1)
		lightPart.CFrame = CFrame.new(0, -500, 0)
		lightPart.Parent = folder

		local light = Instance.new("PointLight")
		light.Name = "StrikePointLight"
		light.Color = CORE_COLOR
		light.Range = 280
		light.Brightness = 0
		light.Enabled = false
		light.Shadows = false
		light.Parent = lightPart

		slots[slotIndex] = {
			index = slotIndex,
			anchor = anchor,
			points = points,
			segments = segments,
			branches = branches,
			lightPart = lightPart,
			light = light,
			hasHalo = haloTexture ~= "",
			visibleSegments = 0,
			visibleBranchCount = 0,
			visible = false,
		}
	end

	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(preloadList)
		end)
	end)
end

local function hideSlot(slot: any): ()
	if slot == nil or slot.visible ~= true then
		return
	end
	for i = 1, slot.visibleSegments do
		local seg = slot.segments[i]
		seg.core.Enabled = false
		seg.halo.Enabled = false
		seg.core.Attachment0 = nil
		seg.core.Attachment1 = nil
		seg.halo.Attachment0 = nil
		seg.halo.Attachment1 = nil
	end
	slot.visibleSegments = 0
	if slot.branches ~= nil then
		for b = 1, slot.visibleBranchCount or 0 do
			local branch = slot.branches[b]
			if branch ~= nil then
				for i = 1, branch.visibleSegments do
					local seg = branch.segments[i]
					seg.core.Enabled = false
					seg.halo.Enabled = false
					seg.core.Attachment0 = nil
					seg.core.Attachment1 = nil
					seg.halo.Attachment0 = nil
					seg.halo.Attachment1 = nil
				end
				branch.visibleSegments = 0
			end
		end
	end
	slot.visibleBranchCount = 0
	slot.light.Enabled = false
	slot.light.Brightness = 0
	slot.visible = false
end

local lastFlashAttr = 0
local SEQ_STEPS = 24
local coreSeqs, haloSqs, branchCoreSeqs, branchHaloSeqs, distantCoreSeqs = {}, {}, {}, {}, {}
for i = 0, SEQ_STEPS do
	local e = i / SEQ_STEPS
	coreSeqs[i] = NumberSequence.new(0.02 + (1 - e) * 0.55)
	-- Halo at ~0.44 transparency at peak (strong soft silver glow) fading to 0.74.
	haloSqs[i] = NumberSequence.new(0.74 - e * 0.30)
	branchCoreSeqs[i] = NumberSequence.new(0.04 + (1 - e) * 0.55)
	branchHaloSeqs[i] = NumberSequence.new(0.80 - e * 0.28)
	-- Distant cloud-to-cloud strikes sit deep in the storm wall behind nearer
	-- clouds: thinner, dimmer, no local point light, no halo glow.
	distantCoreSeqs[i] = NumberSequence.new(0.06 + (1 - e) * 0.45)
end
local HIDDEN_SEQ = NumberSequence.new(1)
local function publishBoltFlash(value: number): ()
	local clamped = math.clamp(value, 0, 1.2)
	if math.abs(clamped - lastFlashAttr) >= 0.004 or (clamped == 0 and lastFlashAttr ~= 0) then
		lastFlashAttr = clamped
		Workspace:SetAttribute(STATE_KEY_FLASH, clamped)
	end
end

local function chooseBoltDirection(payload: any): Vector3
	-- Keep the server's world direction, nudged toward the camera forward when
	-- it arrives from behind the viewer so rare hero bolts are usually seen.
	local cam = Workspace.CurrentCamera
	if cam == nil then
		return payload.Direction
	end
	local look = cam.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.001 then
		return payload.Direction
	end
	flatLook = flatLook.Unit
	if payload.Direction:Dot(flatLook) >= 0.05 then
		return payload.Direction
	end
	local blended = payload.Direction * 0.35 + flatLook
	if blended.Magnitude < 0.001 then
		return flatLook
	end
	return blended.Unit
end

local function synthesizeBoltPoints(payload: any, seed: number): { Vector3 }
	-- Fallback path if a producer omitted BoltPoints: build an irregular
	-- cloud-to-sea chain along the event direction.
	local rng = Random.new(seed)
	local cam = Workspace.CurrentCamera
	local origin = if cam ~= nil then cam.CFrame.Position else Vector3.new(0, 20, 28)
	origin = Vector3.new(origin.X, 0, origin.Z)
	local dir = chooseBoltDirection(payload)
	local distance = math.clamp(payload.DistanceStuds, 220, 900)
	local target = Vector3.new(origin.X + dir.X * distance, 0.5, origin.Z + dir.Z * distance)
	local perp = Vector3.new(-dir.Z, 0, dir.X)
	local startPoint = Vector3.new(
		target.X - dir.X * rng:NextNumber(40, 100) + perp.X * rng:NextNumber(-40, 40),
		rng:NextNumber(380, 540),
		target.Z - dir.Z * rng:NextNumber(40, 100) + perp.Z * rng:NextNumber(-40, 40)
	)
	local points: { Vector3 } = { startPoint }
	local count = MAX_POINTS
	local amp = 10 + math.abs(startPoint.Y - target.Y) * 0.02
	local drift = rng:NextNumber(-1, 1) * amp
	for i = 1, count - 1 do
		local f = i / count
		local base = startPoint:Lerp(target, f)
		local taper = (1 - f) ^ 1.0 + 0.28
		if rng:NextNumber() < 0.48 then
			drift = rng:NextNumber(-1, 1) * amp * rng:NextNumber(0.5, 1.25)
		end
		local lateral = (drift * 0.58 + rng:NextNumber(-1, 1) * amp * 0.72) * taper
		table.insert(points, base + perp * lateral + dir * rng:NextNumber(-10, 10) * taper + Vector3.new(0, rng:NextNumber(-5, 5) * taper, 0))
	end
	table.insert(points, target)
	return points
end

local function synthesizeWidthProfile(pointCount: number, rng: Random): { number }
	local widths: { number } = {}
	for i = 1, pointCount do
		local f = (i - 1) / math.max(pointCount - 1, 1)
		local taper = 1 - 0.66 * f
		local knot = if rng:NextNumber() < 0.30 then rng:NextNumber(1.16, 1.56) else rng:NextNumber(0.62, 1.12)
		widths[i] = math.max(0.26, taper * knot)
	end
	widths[1] = rng:NextNumber(0.95, 1.15)
	widths[pointCount] = rng:NextNumber(0.30, 0.46)
	return widths
end

local function clampStep(prev: Vector3, cand: Vector3, maxStep: number): Vector3
	local delta = cand - prev
	local d = delta.Magnitude
	if d > maxStep and d > 1e-3 then
		return prev + delta * (maxStep / d)
	end
	return cand
end

local function synthesizeBranches(payload: any, mainPoints: { Vector3 }, rng: Random): { any }
	local branches: { any } = {}
	local n = #mainPoints
	if n < 4 then
		return branches
	end
	local isRare = payload.Type == "RareNearbyStrike"
	local l1Count = math.min(3, MAX_BRANCHES)
	local fracs = { 0.18, 0.45, 0.70 }
	local used: { [number]: boolean } = {}
	for b = 1, l1Count do
		local frac = fracs[b] + rng:NextNumber(-0.07, 0.07)
		local startIdx = math.floor(n * frac) + rng:NextInteger(-1, 1)
		startIdx = math.clamp(startIdx, 2, n - 2)
		if used[startIdx] then
			startIdx = math.clamp(startIdx + rng:NextInteger(2, 3), 2, n - 2)
		end
		used[startIdx] = true
		local parent = mainPoints[startIdx]
		local parentDir = mainPoints[startIdx + 1] - parent
		if parentDir.Magnitude < 0.1 then
			parentDir = Vector3.new(0, -1, 0)
		else
			parentDir = parentDir.Unit
		end
		local flat = Vector3.new(parentDir.X, 0, parentDir.Z)
		if flat.Magnitude < 0.05 then
			flat = Vector3.new(1, 0, 0)
		else
			flat = flat.Unit
		end
		local perp = Vector3.new(-flat.Z, 0, flat.X)
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local dir = (parentDir * 0.55 + perp * side * rng:NextNumber(0.8, 1.5) + Vector3.new(0, -rng:NextNumber(0.12, 0.5), 0)).Unit
		local length = (if isRare then rng:NextNumber(75, 150) else rng:NextNumber(65, 140)) * (1 - 0.1 * (b - 1))
		local endpoint = parent + dir * length
		if isRare then
			endpoint = Vector3.new(endpoint.X, math.max(endpoint.Y, 1.2), endpoint.Z)
		end
		local branchPerp = dir:Cross(Vector3.new(0, 1, 0))
		if branchPerp.Magnitude < 0.05 then
			branchPerp = perp
		else
			branchPerp = branchPerp.Unit
		end
		local points: { Vector3 } = { parent }
		local amp = if isRare then 7.5 else 9.0
		local segLen = length / (MAX_BRANCH_POINTS - 1)
		local maxStep = segLen * 2.2 + 3
		local drift = rng:NextNumber(-1, 1) * amp
		for i = 1, MAX_BRANCH_POINTS - 2 do
			local f = i / (MAX_BRANCH_POINTS - 1)
			local base = parent:Lerp(endpoint, f)
			local taper = (1 - f) ^ 0.6 + 0.28
			if rng:NextNumber() < 0.48 then
				drift = rng:NextNumber(-1, 1) * amp * rng:NextNumber(0.5, 1.25)
			end
			local lateral = (drift * 0.58 + rng:NextNumber(-1, 1) * amp * 0.72) * taper
			local cand = base + branchPerp * lateral + Vector3.new(0, rng:NextNumber(-3.5, 3.5) * taper, 0)
			table.insert(points, clampStep(points[#points], cand, maxStep))
		end
		table.insert(points, endpoint)
		table.insert(branches, { Level = 1, Points = points })
	end
	-- Optional level-2 terminal fork off branch 1 (25-45% of parent length).
	if #branches >= 1 and #branches < MAX_BRANCHES and rng:NextNumber() < (if isRare then 0.70 else 0.45) then
		local parentPts = branches[1].Points
		local idx = math.clamp(math.floor(#parentPts * rng:NextNumber(0.35, 0.62)) + rng:NextInteger(-1, 1), 2, #parentPts - 2)
		local parent = parentPts[idx]
		local parentDir = parentPts[idx + 1] - parent
		if parentDir.Magnitude < 0.1 then
			parentDir = Vector3.new(0, -1, 0)
		else
			parentDir = parentDir.Unit
		end
		local flat = Vector3.new(parentDir.X, 0, parentDir.Z)
		if flat.Magnitude < 0.05 then
			flat = Vector3.new(1, 0, 0)
		else
			flat = flat.Unit
		end
		local perp = Vector3.new(-flat.Z, 0, flat.X)
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		local dir = (parentDir * 0.6 + perp * side * rng:NextNumber(0.75, 1.5) + Vector3.new(0, -rng:NextNumber(0.10, 0.5), 0)).Unit
		local parentLen = Data.polylineLength(parentPts)
		local len2 = parentLen * rng:NextNumber(0.25, 0.45)
		local endpoint = parent + dir * len2
		if isRare then
			endpoint = Vector3.new(endpoint.X, math.max(endpoint.Y, 1.2), endpoint.Z)
		end
		local branchPerp = dir:Cross(Vector3.new(0, 1, 0))
		if branchPerp.Magnitude < 0.05 then
			branchPerp = perp
		else
			branchPerp = branchPerp.Unit
		end
		local count = math.min(6, MAX_BRANCH_POINTS)
		local points: { Vector3 } = { parent }
		local amp = if isRare then 5.0 else 6.0
		local segLen = len2 / (count - 1)
		local maxStep = segLen * 2.2 + 2
		for i = 1, count - 2 do
			local f = i / (count - 1)
			local base = parent:Lerp(endpoint, f)
			local taper = (1 - f) ^ 0.6 + 0.25
			local cand = base + branchPerp * rng:NextNumber(-amp, amp) * taper + Vector3.new(0, rng:NextNumber(-2.5, 2.5) * taper, 0)
			table.insert(points, clampStep(points[#points], cand, maxStep))
		end
		table.insert(points, endpoint)
		table.insert(branches, { Level = 2, Points = points })
	end
	return branches
end

local function nearestMainIndex(mainPoints: { Vector3 }, p: Vector3, maxIndex: number): number
	local best = 1
	local bestDist = math.huge
	for i = 1, maxIndex do
		local d = (mainPoints[i] - p).Magnitude
		if d < bestDist then
			bestDist = d
			best = i
		end
	end
	return best
end

local function activateBolt(payload: any, serverStartTime: number): ()
	buildPool()
	if vfxFolder == nil or #slots == 0 then
		return
	end
	-- Pick an idle pooled slot; only evict the oldest bolt if every slot is busy.
	local slotIndex: number? = nil
	local busy: { [number]: boolean } = {}
	for _, active in ipairs(activeBolts) do
		busy[active.slot.index] = true
	end
	for i = 1, SLOT_COUNT do
		if not busy[i] then
			slotIndex = i
			break
		end
	end
	if slotIndex == nil then
		local oldestIdx = 1
		for i = 2, #activeBolts do
			if activeBolts[i].startTime < activeBolts[oldestIdx].startTime then
				oldestIdx = i
			end
		end
		local oldest = table.remove(activeBolts, oldestIdx)
		hideSlot(oldest.slot)
		slotIndex = oldest.slot.index
	end
	local slot = slots[slotIndex]

	local pts = payload.BoltPoints
	if pts == nil or #pts < 2 then
		pts = synthesizeBoltPoints(payload, payload.Seed)
	end
	local pointCount = math.min(#pts, MAX_POINTS)
	if pointCount < 2 then
		return
	end
	local segmentCount = math.min(pointCount - 1, MAX_SEGMENTS)

	for i = 1, pointCount do
		slot.points[i].Position = pts[i]
	end

	-- Width scale from the strike's horizontal distance (world size consistency).
	local cam = Workspace.CurrentCamera
	local origin = if cam ~= nil then cam.CFrame.Position else Vector3.new(0, 20, 28)
	local targetPoint = pts[pointCount]
	local flatDist = Vector3.new(targetPoint.X - origin.X, 0, targetPoint.Z - origin.Z).Magnitude
	local distant = payload.Type == "DistantCloudToCloud"
	-- Width in studs scales with distance so the core stays ~6-9 px on screen
	-- from 280-680 studs; distant cloud-to-cloud stays deliberately thin.
	local intensityFactor = 0.86 + 0.22 * math.clamp(payload.Intensity, 0.5, 1.2)
	local widthScale: number
	local styleScale: number
	if distant then
		widthScale = math.clamp(flatDist / 520, 0.55, 1.05) * intensityFactor
		styleScale = 0.72
	else
		widthScale = math.clamp(flatDist / 430, 0.62, 1.55) * intensityFactor
		styleScale = 1.0
	end

	local geomRng = Random.new((payload.Seed or 1) + 101)
	local mainProfile = payload.WidthProfile
	if type(mainProfile) ~= "table" or #mainProfile < 2 then
		mainProfile = synthesizeWidthProfile(pointCount, geomRng)
	end
	local function profileAt(profile: { number }, idx: number): number
		if idx > #profile then
			return profile[#profile] or 1
		end
		return profile[idx] or 1
	end

	for i = 1, segmentCount do
		local seg = slot.segments[i]
		local a0 = slot.points[i]
		local a1 = slot.points[i + 1]
		local w0 = profileAt(mainProfile, i)
		local w1 = profileAt(mainProfile, i + 1)

		seg.core.Attachment0 = a0
		seg.core.Attachment1 = a1
		seg.core.Width0 = CORE_WIDTH * widthScale * w0 * styleScale
		seg.core.Width1 = CORE_WIDTH * widthScale * w1 * styleScale
		seg.core.Transparency = if distant then NumberSequence.new(0.06) else NumberSequence.new(0.02)
		seg.core.Enabled = true

		seg.halo.Attachment0 = a0
		seg.halo.Attachment1 = a1
		seg.halo.Width0 = HALO_WIDTH * widthScale * w0 * styleScale
		seg.halo.Width1 = HALO_WIDTH * widthScale * w1 * styleScale
		seg.halo.Transparency = NumberSequence.new(0.74)
		seg.halo.Enabled = slot.hasHalo and not distant
	end
	slot.visibleSegments = segmentCount

	-- Forked branches: server-authored when present, otherwise synthesized from
	-- the main polyline seed. Each branch tapers from its fork width to a fine tip.
	local branchList = payload.Branches
	if type(branchList) ~= "table" or #branchList == 0 then
		branchList = synthesizeBranches(payload, pts, geomRng)
	end
	local branchCount = 0
	for b = 1, math.min(#branchList, MAX_BRANCHES) do
		local entry = branchList[b]
		local bpts = entry
		local bLevel = 1
		if type(entry) == "table" and type(entry.Points) == "table" then
			bpts = entry.Points
			bLevel = if entry.Level == 2 then 2 else 1
		end
		if type(bpts) == "table" and #bpts >= 2 then
			local branch = slot.branches[b]
			local bcount = math.min(#bpts, MAX_BRANCH_POINTS)
			local bsegCount = bcount - 1
			for i = 1, bcount do
				branch.points[i].Position = bpts[i]
			end
			local forkIdx = nearestMainIndex(pts, bpts[1], pointCount)
			local baseFactor = if bLevel == 2 then 0.22 else 0.45
			local baseFork = profileAt(mainProfile, forkIdx) * baseFactor * geomRng:NextNumber(0.94, 1.08)
			local prevW = baseFork
			for i = 1, bsegCount do
				local f1 = i / bsegCount
				local knot = if geomRng:NextNumber() < 0.30 then geomRng:NextNumber(1.12, 1.42) else geomRng:NextNumber(0.68, 1.06)
				local w0 = prevW
				local w1 = math.clamp(baseFork * math.pow(1 - f1, 1.15) * knot, 0.06, baseFork * 1.5)
				if i == bsegCount then
					w1 = 0.06
				end
				prevW = w1
				local a0 = branch.points[i]
				local a1 = branch.points[i + 1]
				local seg = branch.segments[i]

				seg.core.Attachment0 = a0
				seg.core.Attachment1 = a1
				seg.core.Width0 = CORE_WIDTH * widthScale * w0 * styleScale
				seg.core.Width1 = CORE_WIDTH * widthScale * w1 * styleScale
				seg.core.Transparency = if distant then NumberSequence.new(0.12) else NumberSequence.new(0.04)
				seg.core.Enabled = true

				seg.halo.Attachment0 = a0
				seg.halo.Attachment1 = a1
				seg.halo.Width0 = HALO_WIDTH * widthScale * w0 * styleScale
				seg.halo.Width1 = HALO_WIDTH * widthScale * w1 * styleScale
				seg.halo.Transparency = NumberSequence.new(0.80)
				seg.halo.Enabled = slot.hasHalo and not distant
			end
			branch.visibleSegments = bsegCount
			branchCount = b
		end
	end
	slot.visibleBranchCount = branchCount
	slot.visible = true

	slot.lightPart.CFrame = CFrame.new(if distant then origin else targetPoint + Vector3.new(0, 8, 0))
	slot.light.Enabled = not distant
	slot.light.Brightness = 0

	-- Deterministic multi-pulse timeline from PulseCount + Seed. Long enough to
	-- read as a cloud-to-sea strike at 60 Hz and below: primary 0.14-0.20 s,
	-- second 0.10-0.14 s, third 0.08-0.12 s; gaps 0.07-0.11 s; total <= 0.64 s
	-- (matches StormWeather's 0.68 s bolt flash envelope).
	local rng = Random.new(payload.Seed + 17)
	local pulseCount = math.clamp(payload.PulseCount, 1, Data.MAX_PULSES)
	local pulses = {}
	local cursor = 0
	for i = 1, pulseCount do
		local energy = if i == 1 then 1.0 elseif i == 2 then 0.80 else 0.60
		local len
		if i == 1 then
			len = rng:NextNumber(0.14, 0.20)
		elseif i == 2 then
			len = rng:NextNumber(0.10, 0.14)
		else
			len = rng:NextNumber(0.08, 0.12)
		end
		table.insert(pulses, { start = cursor, len = len, energy = energy })
		cursor += len
		if i < pulseCount then
			cursor += rng:NextNumber(0.07, 0.11)
		end
	end
	local totalDuration = math.min(cursor + 0.02, 0.64)

	table.insert(activeBolts, {
		slot = slot,
		payload = payload,
		intensity = math.clamp(payload.Intensity, 0.35, 1.3) * (if distant then 0.82 else 0.98),
		distant = distant,
		startTime = serverStartTime,
		pulses = pulses,
		totalDuration = totalDuration,
		seedPhase = rng:NextNumber(0, math.pi * 2),
		wasVisible = false,
		appliedSeqIndex = -2,
		finished = false,
	})

	poolDebug:SetAttribute("StormLightningBoltRendered", (poolDebug:GetAttribute("StormLightningBoltRendered") or 0) + 1)
end

local lastBoltActive = false
local function setBoltActive(value: boolean): ()
	if value ~= lastBoltActive then
		lastBoltActive = value
		Workspace:SetAttribute("StormLightningBoltActive", value)
	end
end

local function updateBoltVisuals(nowServer: number): ()
	if #activeBolts == 0 then
		return
	end
	local maxFlash = 0
	local anyVisible = false
	for idx = #activeBolts, 1, -1 do
		local bolt = activeBolts[idx]
		local rel = nowServer - bolt.startTime
		local slot = bolt.slot
		if rel >= bolt.totalDuration then
			hideSlot(slot)
			table.remove(activeBolts, idx)
		elseif rel >= 0 then
			local env = 0
			local pulses = bolt.pulses
			for i = 1, #pulses do
				local pulse = pulses[i]
				if rel >= pulse.start and rel <= pulse.start + pulse.len then
					local k = (rel - pulse.start) / pulse.len
					local decay = math.pow(1 - k, 0.6)
					local flicker = 0.72 + 0.28 * math.abs(math.sin(rel * 63 + bolt.seedPhase + i * 1.7))
					env = math.clamp(pulse.energy * decay * flicker, 0, 1)
					break
				end
			end

			local seg = slot.segments
			if env > 0.01 then
				anyVisible = true
				bolt.wasVisible = true
				local seqIndex = math.floor(env * SEQ_STEPS + 0.5)
				if seqIndex ~= bolt.appliedSeqIndex then
					bolt.appliedSeqIndex = seqIndex
					local coreSeq = if bolt.distant then distantCoreSeqs[seqIndex] else coreSeqs[seqIndex]
					local haloSeq = if bolt.distant then HIDDEN_SEQ else haloSqs[seqIndex]
					local bCoreSeq = if bolt.distant then distantCoreSeqs[seqIndex] else branchCoreSeqs[seqIndex]
					local bHaloSeq = if bolt.distant then HIDDEN_SEQ else branchHaloSeqs[seqIndex]
					local n = slot.visibleSegments
					for i = 1, n do
						local s = seg[i]
						s.core.Transparency = coreSeq
						s.halo.Transparency = haloSeq
					end
					for b = 1, slot.visibleBranchCount or 0 do
						local branch = slot.branches[b]
						if branch ~= nil then
							for i = 1, branch.visibleSegments do
								local s = branch.segments[i]
								s.core.Transparency = bCoreSeq
								s.halo.Transparency = bHaloSeq
							end
						end
					end
				end
				if not bolt.distant then
					slot.light.Brightness = 20 * env * bolt.intensity
				end
				local flash = env * bolt.intensity
				if flash > maxFlash then
					maxFlash = flash
				end
			elseif bolt.wasVisible then
				-- Between pulses: keep the geometry hidden but leave the light dim.
				if bolt.appliedSeqIndex ~= -1 then
					bolt.appliedSeqIndex = -1
					for i = 1, slot.visibleSegments do
						local s = seg[i]
						s.core.Transparency = HIDDEN_SEQ
						s.halo.Transparency = HIDDEN_SEQ
					end
					for b = 1, slot.visibleBranchCount or 0 do
						local branch = slot.branches[b]
						if branch ~= nil then
							for i = 1, branch.visibleSegments do
								local s = branch.segments[i]
								s.core.Transparency = HIDDEN_SEQ
								s.halo.Transparency = HIDDEN_SEQ
							end
						end
					end
				end
				if not bolt.distant then
					slot.light.Brightness = 0
				end
			end
		end
	end
	publishBoltFlash(maxFlash)
	setBoltActive(anyVisible)
end

-- ---------------------------------------------------------------------------
-- Event intake: closest-point thunder timing + bolt scheduling
-- ---------------------------------------------------------------------------

local seenEventIds: { [string]: number } = {}
local eventIdOrder: { string } = {}
local lastBoltTriggerAt = -100
local eventsHandled = 0

local function makeDedupeKey(payload: any): string
	return tostring(payload.EventId) .. ":" .. string.format("%.3f", payload.StartTime)
end

local function rememberEvent(key: string): boolean
	if seenEventIds[key] ~= nil then
		return false
	end
	seenEventIds[key] = os.clock()
	table.insert(eventIdOrder, key)
	if #eventIdOrder > EVENT_ID_HISTORY then
		local oldest = table.remove(eventIdOrder, 1)
		seenEventIds[oldest] = nil
	end
	return true
end

local function getListenerPosition(): Vector3
	local cam = Workspace.CurrentCamera
	if cam ~= nil then
		return cam.CFrame.Position
	end
	local character = player and player.Character
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	if root ~= nil and root:IsA("BasePart") then
		return root.Position
	end
	return Vector3.new(0, 20, 28)
end

local function onLightningEvent(raw: any): ()
	local payload = Data.sanitizePayload(raw)
	if payload == nil then
		return
	end
	local key = makeDedupeKey(payload)
	if not rememberEvent(key) then
		return -- duplicate / replayed event: ignore completely (no double thunder)
	end

	eventsHandled += 1
	local nowServer = Workspace:GetServerTimeNow()
	local listenerPos = getListenerPosition()

	-- Closest point on the lightning polyline -> thunder distance + delay.
	local distanceStuds: number
	local closestPoint: Vector3
	if payload.BoltPoints ~= nil and #payload.BoltPoints >= 2 then
		local dist, closest = Data.closestPointOnPolyline(payload.BoltPoints, listenerPos)
		distanceStuds = dist
		closestPoint = closest
	else
		-- Fallback when a producer omitted the polyline: use Direction/Distance.
		distanceStuds = math.max(payload.DistanceStuds, 1)
		closestPoint = Vector3.new(
			listenerPos.X + payload.Direction.X * payload.DistanceStuds,
			80,
			listenerPos.Z + payload.Direction.Z * payload.DistanceStuds
		)
	end

	local category = Data.classifyThunder(distanceStuds)
	local travelDelay = Data.computeThunderDelay(distanceStuds)
	-- Absolute server time at which thunder should be heard.
	-- Subtract network/processing elapsed (nowServer - StartTime) so an event
	-- that arrived late plays sooner (never StartTime + full delay from now).
	local dueServerTime = payload.StartTime + travelDelay
	local remaining = math.max(0, dueServerTime - nowServer)
	local age = nowServer - payload.StartTime
	if age > STALE_THUNDER_SECONDS then
		remaining = nil -- stale event: skip late thunder rather than desync
	elseif remaining > MAX_DELAY_SECONDS then
		remaining = MAX_DELAY_SECONDS
	end

	if audio ~= nil and remaining ~= nil then
		pcall(function()
			audio:playThunder({
				category = category,
				delay = remaining,
				position = closestPoint,
				intensity = payload.Intensity,
				seed = payload.Seed,
				eventId = payload.EventId,
			})
		end)
	end

	-- Latest event direction for external cloud-flash modulation (we never
	-- touch StormWeather's StormLightningFlash / StormSheetFlash).
	Workspace:SetAttribute(STATE_KEY_DIR, payload.Direction)

	-- QA attributes (local, cheap).
	poolDebug:SetAttribute("StormLightningEvents", eventsHandled)
	poolDebug:SetAttribute("StormLightningLastType", payload.Type)
	poolDebug:SetAttribute("StormLightningLastCategory", category)
	poolDebug:SetAttribute("StormLightningLastThunderDelay", remaining or -1)
	poolDebug:SetAttribute("StormLightningLastDistance", distanceStuds)

	-- Landmark flash reveal (rare; forward-cone/distance/cooldown/occlusion/indoor gated).
	tryRevealLandmark(payload, nowServer)

	-- Queue visible bolts: rare nearby hero strike, or a subtle distant
	-- cloud-to-cloud discharge deep inside the storm wall.
	if payload.Type == "DistantCloudToCloud" or (payload.Visible and payload.Type == "RareNearbyStrike") then
		if #pendingBolts >= PENDING_BOLT_MAX then
			table.remove(pendingBolts, 1)
		end
		local triggerAt = math.max(payload.StartTime, nowServer)
		if os.clock() - lastBoltTriggerAt < MIN_BOLT_SPACING then
			triggerAt = lastBoltTriggerAt + MIN_BOLT_SPACING
		end
		table.insert(pendingBolts, { payload = payload, triggerAt = triggerAt })
	end
end

-- ---------------------------------------------------------------------------
-- Centralized update loop (single RunService.Heartbeat connection)
-- ---------------------------------------------------------------------------

local heartbeatConnection = RunService.Heartbeat:Connect(function()
	-- Early-out while idle: pending bolted events are the only scheduled work.
	local nowServer = Workspace:GetServerTimeNow()
	updateReveal(nowServer)
	if #pendingBolts > 0 then
		for i = #pendingBolts, 1, -1 do
			local entry = pendingBolts[i]
			if nowServer >= entry.triggerAt then
				table.remove(pendingBolts, i)
				lastBoltTriggerAt = os.clock()
				activateBolt(entry.payload, entry.triggerAt)
			end
		end
	end
	if #activeBolts > 0 then
		updateBoltVisuals(nowServer)
	end
end)

-- ---------------------------------------------------------------------------
-- Cleanup
-- ---------------------------------------------------------------------------

local function destroyAll(): ()
	pcall(function()
		heartbeatConnection:Disconnect()
	end)
	stopActiveReveal()
	for _, connection in ipairs(landmarkConnections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(landmarkConnections)
	table.clear(landmarks)
	table.clear(landmarkOrder)
	revealParams = nil
	for _, entry in ipairs(pendingBolts) do
		entry.payload = nil
	end
	table.clear(pendingBolts)
	table.clear(activeBolts)
	lastBoltActive = false
	if vfxFolder ~= nil then
		pcall(function()
			vfxFolder:Destroy()
		end)
		vfxFolder = nil
	end
	slots = {}
	pcall(function()
		Workspace:SetAttribute(STATE_KEY_FLASH, 0)
		Workspace:SetAttribute("StormLightningBoltActive", false)
	end)
	if audio ~= nil then
		pcall(function()
			audio:destroy()
		end)
		audio = nil
	end
end

script.Destroying:Connect(destroyAll)

-- ---------------------------------------------------------------------------
-- Remote hookup (wait briefly; audio beds keep running if server is absent)
-- ---------------------------------------------------------------------------

pcall(function()
	Workspace:SetAttribute(STATE_KEY_FLASH, 0)
end)
applyPresetToAudio(currentPresetFallback())

task.spawn(function()
	local remote = ReplicatedStorage:FindFirstChild("StormLightningEvent")
	if remote == nil then
		local ok, found = pcall(function()
			return ReplicatedStorage:WaitForChild("StormLightningEvent", 20)
		end)
		if ok then
			remote = found
		end
	end
	if remote ~= nil and remote:IsA("RemoteEvent") then
		remote.OnClientEvent:Connect(onLightningEvent)
		poolDebug:SetAttribute("StormLightningClient", true)
	end
end)

poolDebug:SetAttribute("StormLightningClient", true)
poolDebug:SetAttribute("StormLightningEvents", 0)
poolDebug:SetAttribute("StormLightningBoltRendered", 0)

-- Periodically report the camera look direction so the authoritative server
-- can place visible bolts in front of the player (low-rate: ~1.4 Hz).
task.spawn(function()
	local remote = ReplicatedStorage:FindFirstChild("StormLightningView")
	if remote == nil then
		local ok, found = pcall(function()
			return ReplicatedStorage:WaitForChild("StormLightningView", 20)
		end)
		if ok then
			remote = found
		end
	end
	if remote == nil or not remote:IsA("RemoteEvent") then
		return
	end
	while script.Parent ~= nil do
		local cam = Workspace.CurrentCamera
		if cam ~= nil then
			pcall(function()
				remote:FireServer(cam.CFrame.LookVector)
			end)
		end
		task.wait(0.7)
	end
end)
