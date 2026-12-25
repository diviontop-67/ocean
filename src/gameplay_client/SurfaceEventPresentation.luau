--!strict
--[[
SurfaceEventPresentation - client-only visual presenter for ambient sea
events (Floating Cargo, Distress Light, Fish Shoal).

Listens to Remotes.SeaEventNotice (EventStarted / EventRecovered /
EventExpired / optional EventSnapshot batch) and Remotes.VoyagePhaseChanged.
For each EventId it clones ReplicatedStorage.TempestTideAssets.Surface[VisualKey]
(or TempestTideAssets[VisualKey]) into Workspace.ClientSurfaceEvents, anchors
and sanitizes every part (anchored, massless, collisionless, non-query,
non-touch), then floats it using WaterSurfaceSampler.sample() at the shared
Workspace:GetServerTimeNow() clock and SurfaceMotionMath.solveFloatPose().

If a template is missing, a clearly logged procedural fallback is built and
published with EventVisualFallback = true attributes; imported models are
never pretended to exist. Once a client visual is live, matching server
greybox parts (EventId_*) under AmbientEvents are removed locally so only one
visual is shown. Purely cosmetic; no gameplay state or loot is touched.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SurfaceEventPresentation = {}
SurfaceEventPresentation.__index = SurfaceEventPresentation

local DEFAULT_VISUAL_KEYS = {
	FloatingCargo = "Surface_CargoRaft_A",
	DistressLight = "Surface_DistressLifeboat_A",
	FishShoal = "FishShoal_A",
}
SurfaceEventPresentation.DefaultVisualKeys = DEFAULT_VISUAL_KEYS

local VISUAL_SPECS = {
	Surface_CargoRaft_A = { Length = 6.0, Beam = 3.2, WaterlineOffset = 0.10 },
	Surface_DistressLifeboat_A = { Length = 5.6, Beam = 2.6, WaterlineOffset = 0.12 },
	FishShoal_A = { Length = 9.0, Beam = 7.0, WaterlineOffset = 0.05 },
}

local TYPE_SPECS = {
	FloatingCargo = { Length = 6.0, Beam = 3.2, WaterlineOffset = 0.10 },
	DistressLight = { Length = 5.6, Beam = 2.6, WaterlineOffset = 0.12 },
	FishShoal = { Length = 9.0, Beam = 7.0, WaterlineOffset = 0.05 },
}

local DEFAULT_SPEC = { Length = 4.0, Beam = 2.0, WaterlineOffset = 0.08 }

local ACTIVE_PHASES = {
	ActiveVoyage = true,
	MonsterEncounter = true,
}

local UPDATE_INTERVAL = 0.05
local POSE_RESPONSE = 4.0
local DRIFT_WINDAGE = 0.0018
local DRIFT_WANDER_AMP = 0.4
local DRIFT_CURRENT_FACTOR = 0.35
local MAX_DRIFT_DISTANCE = 18.0
local EXPIRY_GRACE = 2.5
local MAX_ELAPSED = 3600.0
local MAX_GREYBOX_ATTEMPTS = 12
local DEFAULT_WIND = Vector3.new(-2.4, 0, 1.2)
local ZERO = Vector3.new(0, 0, 0)

local WOOD_LIGHT = Color3.fromRGB(96, 70, 46)
local WOOD_DARK = Color3.fromRGB(72, 52, 34)
local BARREL_COLOR = Color3.fromRGB(84, 58, 36)
local FLARE_COLOR = Color3.fromRGB(255, 170, 86)
local FISH_COLOR = Color3.fromRGB(150, 172, 186)
local FISH_ACCENT = Color3.fromRGB(112, 136, 150)

local function finiteNumber(value: any, fallback: number): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return value
end

local function coerceVector3(value: any): Vector3?
	if typeof(value) == "Vector3" then
		if value.X == value.X and value.Y == value.Y and value.Z == value.Z
			and math.abs(value.X) < math.huge and math.abs(value.Y) < math.huge and math.abs(value.Z) < math.huge then
			return value
		end
		return nil
	end
	if type(value) == "table" then
		local x, y, z = value.X, value.Y, value.Z
		if x == nil then x = value.x end
		if y == nil then y = value.y end
		if z == nil then z = value.z end
		if type(x) == "number" and type(y) == "number" and type(z) == "number"
			and x == x and y == y and z == z
			and math.abs(x) < math.huge and math.abs(y) < math.huge and math.abs(z) < math.huge then
			return Vector3.new(x, y, z)
		end
	end
	return nil
end

local function sanitizePart(part: BasePart)
	part.Anchored = true
	part.Massless = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
end

local function sanitizeVisual(root: Instance)
	if root:IsA("BasePart") then
		sanitizePart(root)
	end
	for _, descendant in ipairs(root:GetDescendants()) do
		if descendant:IsA("BasePart") then
			sanitizePart(descendant)
		elseif descendant:IsA("Script") or descendant:IsA("LocalScript") or descendant:IsA("ModuleScript") then
			pcall(function()
				descendant:Destroy()
			end)
		end
	end
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Massless = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	if shape ~= nil then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

function SurfaceEventPresentation.new(remotes: any, shared: any?)
	local self = setmetatable({}, SurfaceEventPresentation)
	self.Remotes = remotes or {}
	self.Shared = shared
	self.Events = {}
	self.Order = {}
	self.Folder = nil
	self.Connections = {}
	self.Accumulator = 0
	self.Started = false
	self.Sampler = nil
	self.Math = nil
	self.WarnedFallback = {}
	self.LastWind = DEFAULT_WIND
	self.Probes = {
		Bow = ZERO,
		Stern = ZERO,
		Port = ZERO,
		Starboard = ZERO,
	}
	self.Samples = {
		Bow = {},
		Stern = {},
		Port = {},
		Starboard = {},
	}
	return self
end

function SurfaceEventPresentation:_resolveShared(name: string): any
	for _, folderName in ipairs({ "OceanShared", "GameplayShared" }) do
		local folder = ReplicatedStorage:FindFirstChild(folderName)
		if folder == nil then
			folder = ReplicatedStorage:WaitForChild(folderName, 2)
		end
		if folder ~= nil then
			local mod = folder:FindFirstChild(name)
			if mod == nil then
				mod = folder:WaitForChild(name, 2)
			end
			if mod ~= nil then
				local ok, result = pcall(require, mod)
				if ok and type(result) == "table" then
					return result
				end
				if not ok then
					warn(string.format("[SurfaceEventPresentation] require %s failed: %s", name, tostring(result)))
				end
			end
		end
	end
	return nil
end

function SurfaceEventPresentation:_ensureFolder(): Folder
	local existing = Workspace:FindFirstChild("ClientSurfaceEvents")
	if existing ~= nil and existing:IsA("Folder") then
		self.Folder = existing
	else
		local folder = Instance.new("Folder")
		folder.Name = "ClientSurfaceEvents"
		folder.Parent = Workspace
		self.Folder = folder
	end
	-- Start clean: any leftover visual from a previous session would duplicate.
	for _, child in ipairs(self.Folder:GetChildren()) do
		pcall(function()
			child:Destroy()
		end)
	end
	self.Folder:SetAttribute("ActiveCount", 0)
	self.Folder:SetAttribute("FallbackCount", 0)
	self.Folder:SetAttribute("AnyFallback", false)
	self.Folder:SetAttribute("EventVisualFallback", false)
	return self.Folder
end

function SurfaceEventPresentation:start()
	if self.Started then
		return self
	end
	self.Sampler = self:_resolveShared("WaterSurfaceSampler")
	self.Math = self:_resolveShared("SurfaceMotionMath")
	if self.Sampler == nil or self.Math == nil then
		warn("[SurfaceEventPresentation] WaterSurfaceSampler/SurfaceMotionMath missing; surface event visuals disabled")
		return self
	end
	local remote = self.Remotes ~= nil and self.Remotes.SeaEventNotice or nil
	if remote == nil or not remote:IsA("RemoteEvent") then
		warn("[SurfaceEventPresentation] SeaEventNotice remote missing; surface event visuals disabled")
		return self
	end
	self.Started = true
	self:_ensureFolder()
	table.insert(self.Connections, remote.OnClientEvent:Connect(function(payload)
		self:_onNotice(payload)
	end))
	local phaseRemote = self.Remotes ~= nil and self.Remotes.VoyagePhaseChanged or nil
	if phaseRemote ~= nil and phaseRemote:IsA("RemoteEvent") then
		table.insert(self.Connections, phaseRemote.OnClientEvent:Connect(function(payload)
			self:_onVoyagePhase(payload)
		end))
	end
	table.insert(self.Connections, RunService.Heartbeat:Connect(function(dt)
		pcall(self._update, self, dt)
	end))
	return self
end

function SurfaceEventPresentation:stop()
	for _, connection in ipairs(self.Connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(self.Connections)
	self:_clearAll()
	if self.Folder ~= nil then
		local folder: any = self.Folder
		self.Folder = nil
		pcall(function()
			folder:Destroy()
		end)
	end
	self.Started = false
end

SurfaceEventPresentation.destroy = SurfaceEventPresentation.stop
SurfaceEventPresentation.Destroy = SurfaceEventPresentation.stop

function SurfaceEventPresentation:_publishCounts()
	local folder = self.Folder
	if folder == nil then
		return
	end
	local active = 0
	local fallbacks = 0
	for _, entry in pairs(self.Events) do
		active += 1
		if entry.Fallback == true then
			fallbacks += 1
		end
	end
	folder:SetAttribute("ActiveCount", active)
	folder:SetAttribute("FallbackCount", fallbacks)
	folder:SetAttribute("AnyFallback", fallbacks > 0)
	folder:SetAttribute("EventVisualFallback", fallbacks > 0)
end

function SurfaceEventPresentation:_onVoyagePhase(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local phase = payload.Phase
	if type(phase) == "string" and ACTIVE_PHASES[phase] ~= true then
		self:_clearAll()
	end
end

function SurfaceEventPresentation:_onNotice(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local kind = payload.Kind
	if kind == "EventStarted" then
		self:_upsertEvent(payload, false)
	elseif kind == "EventRecovered" or kind == "EventExpired" then
		if type(payload.EventId) == "string" then
			self:_removeEvent(payload.EventId)
		end
	elseif kind == "EventSnapshot" and type(payload.Events) == "table" then
		self:_applySnapshot(payload.Events)
	end
end

function SurfaceEventPresentation:_applySnapshot(events: any)
	local seen = {}
	local list = events
	if type(list) ~= "table" then
		return
	end
	for _, payload in ipairs(list) do
		if type(payload) == "table" then
			local eventId = payload.EventId
			if type(eventId) == "string" then
				seen[eventId] = true
				self:_upsertEvent(payload, true)
			end
		end
	end
	for i = #self.Order, 1, -1 do
		local eventId = self.Order[i]
		if seen[eventId] ~= true then
			self:_removeEvent(eventId)
		end
	end
end

function SurfaceEventPresentation:_removeStrayByEventId(eventId: string, keepRoot: Instance?)
	local folder = self.Folder
	if folder == nil then
		return
	end
	for _, child in ipairs(folder:GetChildren()) do
		if child ~= keepRoot and child:GetAttribute("EventId") == eventId then
			pcall(function()
				child:Destroy()
			end)
		end
	end
end

function SurfaceEventPresentation:_removeEvent(eventId: string): boolean
	local entry = self.Events[eventId]
	self.Events[eventId] = nil
	if entry ~= nil then
		for i = #self.Order, 1, -1 do
			if self.Order[i] == eventId then
				table.remove(self.Order, i)
			end
		end
		if entry.Root ~= nil then
			pcall(function()
				entry.Root:Destroy()
			end)
		end
	end
	self:_removeStrayByEventId(eventId, nil)
	self:_publishCounts()
	return entry ~= nil
end

function SurfaceEventPresentation:_clearAll()
	while #self.Order > 0 do
		self:_removeEvent(self.Order[#self.Order])
	end
	table.clear(self.Events)
	table.clear(self.Order)
	local folder = self.Folder
	if folder ~= nil then
		for _, child in ipairs(folder:GetChildren()) do
			pcall(function()
				child:Destroy()
			end)
		end
		folder:SetAttribute("ActiveCount", 0)
		folder:SetAttribute("FallbackCount", 0)
		folder:SetAttribute("AnyFallback", false)
		folder:SetAttribute("EventVisualFallback", false)
	end
end

function SurfaceEventPresentation:_findTemplate(visualKey: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("TempestTideAssets")
	if assets == nil then
		return nil
	end
	local surface = assets:FindFirstChild("Surface")
	if surface ~= nil then
		local template = surface:FindFirstChild(visualKey)
		if template ~= nil then
			return template
		end
	end
	return assets:FindFirstChild(visualKey)
end

function SurfaceEventPresentation:_logFallback(entry: any)
	local key = entry.VisualKey
	if self.WarnedFallback[key] ~= true then
		self.WarnedFallback[key] = true
		warn(string.format(
			"[SurfaceEventPresentation] template '%s' missing in ReplicatedStorage.TempestTideAssets.Surface (or TempestTideAssets); using logged procedural fallback (EventVisualFallback=true)",
			tostring(key)
		))
	end
end

function SurfaceEventPresentation:_buildCargoFallback(entry: any): Model
	local model = Instance.new("Model")
	model.Name = entry.EventId .. "_Fallback"
	makePart(model, "PlankA", Vector3.new(5.4, 0.32, 1.25), CFrame.new(0, 0.02, -0.68), WOOD_LIGHT, Enum.Material.WoodPlanks)
	makePart(model, "PlankB", Vector3.new(5.4, 0.32, 1.25), CFrame.new(0, 0.02, 0.68), WOOD_DARK, Enum.Material.WoodPlanks)
	-- Upright barrel-like cylinder (X axis rotated onto +Y).
	makePart(model, "Barrel", Vector3.new(1.4, 1.45, 1.45), CFrame.new(0.6, 0.78, 0.0) * CFrame.Angles(0, 0, math.rad(90)), BARREL_COLOR, Enum.Material.WoodPlanks, Enum.PartType.Cylinder)
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

function SurfaceEventPresentation:_buildDistressFallback(entry: any): Model
	local model = Instance.new("Model")
	model.Name = entry.EventId .. "_Fallback"
	makePart(model, "PlankA", Vector3.new(5.0, 0.3, 0.95), CFrame.new(0, 0.02, -0.52), WOOD_LIGHT, Enum.Material.WoodPlanks)
	makePart(model, "PlankB", Vector3.new(5.0, 0.3, 0.95), CFrame.new(0, 0.02, 0.52), WOOD_DARK, Enum.Material.WoodPlanks)
	makePart(model, "RailPort", Vector3.new(0.34, 0.62, 4.3), CFrame.new(-1.2, 0.34, 0), WOOD_DARK, Enum.Material.WoodPlanks)
	makePart(model, "RailStarboard", Vector3.new(0.34, 0.62, 4.3), CFrame.new(1.2, 0.34, 0), WOOD_DARK, Enum.Material.WoodPlanks)
	local flare = makePart(model, "Flare", Vector3.new(0.72, 0.72, 0.72), CFrame.new(0, 1.55, 0), FLARE_COLOR, Enum.Material.Neon, Enum.PartType.Ball)
	local light = Instance.new("PointLight")
	light.Name = "FlareLight"
	light.Color = FLARE_COLOR
	light.Brightness = 2.0
	light.Range = 46
	light.Shadows = false
	light.Parent = flare
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

function SurfaceEventPresentation:_buildShoalFallback(entry: any): Model
	local model = Instance.new("Model")
	model.Name = entry.EventId .. "_Fallback"
	for i = 1, 8 do
		local angle = (i - 1) * (math.pi * 2 / 8) + 0.35
		local radius = 2.9 + (i % 3) * 0.85
		local x = math.cos(angle) * radius
		local z = math.sin(angle) * radius
		local yaw = -angle + math.pi * 0.5
		local color = if i % 2 == 0 then FISH_COLOR else FISH_ACCENT
		makePart(
			model,
			"Fish" .. tostring(i),
			Vector3.new(1.1, 0.32, 2.2),
			CFrame.new(x, 0.05, z) * CFrame.Angles(0, yaw, 0),
			color,
			Enum.Material.SmoothPlastic
		)
	end
	model.WorldPivot = CFrame.new(0, 0, 0)
	return model
end

function SurfaceEventPresentation:_buildFallback(entry: any): Model
	if entry.EventType == "DistressLight" then
		return self:_buildDistressFallback(entry)
	elseif entry.EventType == "FishShoal" then
		return self:_buildShoalFallback(entry)
	end
	return self:_buildCargoFallback(entry)
end

function SurfaceEventPresentation:_toContainer(instance: Instance, entry: any, baseCFrame: CFrame): Model
	local container = Instance.new("Model")
	container.Name = entry.EventId
	if instance:IsA("Model") then
		instance:PivotTo(baseCFrame)
		instance.Parent = container
	elseif instance:IsA("BasePart") then
		instance.CFrame = baseCFrame
		instance.Parent = container
	else
		-- Folder/other template: center its parts on the base CFrame.
		local wrapper = Instance.new("Model")
		local children = instance:GetChildren()
		for _, child in ipairs(children) do
			child.Parent = wrapper
		end
		local ok, bboxCFrame = pcall(function()
			return (wrapper:GetBoundingBox())
		end)
		if ok and typeof(bboxCFrame) == "CFrame" then
			wrapper.WorldPivot = bboxCFrame
		end
		wrapper:PivotTo(baseCFrame)
		wrapper.Parent = container
		pcall(function()
			instance:Destroy()
		end)
	end
	container.WorldPivot = baseCFrame
	return container
end

function SurfaceEventPresentation:_buildVisual(entry: any, now: number): any
	local spec = VISUAL_SPECS[entry.VisualKey] or TYPE_SPECS[entry.EventType] or DEFAULT_SPEC
	local baseCFrame = CFrame.new(entry.WorldPosition) * CFrame.Angles(0, entry.InitialYaw, 0)
	local template = self:_findTemplate(entry.VisualKey)
	local isFallback = false
	local containerOrNil: Model? = nil

	if template ~= nil then
		local ok, clone = pcall(function()
			return template:Clone()
		end)
		if ok and clone ~= nil then
			local okContainer, result = pcall(function()
				sanitizeVisual(clone)
				return self:_toContainer(clone, entry, baseCFrame)
			end)
			if okContainer and result ~= nil then
				containerOrNil = result
			else
				warn(string.format(
					"[SurfaceEventPresentation] template '%s' failed to instantiate (%s); falling back",
					tostring(entry.VisualKey),
					tostring(result)
				))
				pcall(function()
					clone:Destroy()
				end)
			end
		end
	end
	if containerOrNil == nil then
		isFallback = true
		self:_logFallback(entry)
		local fallback = self:_buildFallback(entry)
		containerOrNil = self:_toContainer(fallback, entry, baseCFrame)
	end
	local container: Model = containerOrNil :: Model

	local length = spec.Length
	local beam = spec.Beam
	if template ~= nil and VISUAL_SPECS[entry.VisualKey] == nil then
		local ok, _, size = pcall(function()
			return container:GetBoundingBox()
		end)
		if ok and typeof(size) == "Vector3" then
			if size.X > 0.2 then
				beam = math.clamp(size.X, 0.8, 12)
			end
			if size.Z > 0.2 then
				length = math.clamp(size.Z, 1.2, 16)
			end
		end
	end

	local lights = {}
	for _, descendant in ipairs(container:GetDescendants()) do
		if descendant:IsA("PointLight") or descendant:IsA("SpotLight") or descendant:IsA("SurfaceLight") then
			table.insert(lights, {
				Light = descendant,
				BaseBrightness = finiteNumber(descendant.Brightness, 1),
			})
		end
	end

	container:SetAttribute("EventId", entry.EventId)
	container:SetAttribute("EventType", entry.EventType)
	container:SetAttribute("VisualKey", entry.VisualKey)
	container:SetAttribute("EventVisualFallback", isFallback)
	container:SetAttribute("EventVisualSource", if isFallback then "ProceduralFallback" else "Template")
	container.Parent = self.Folder

	return {
		Root = container,
		Fallback = isFallback,
		Length = length,
		Beam = beam,
		WaterlineOffset = spec.WaterlineOffset,
		Lights = lights,
	}
end

function SurfaceEventPresentation:_readWind(): Vector3
	local ok, globalWind = pcall(function()
		return (Workspace :: any).GlobalWind
	end)
	if ok and typeof(globalWind) == "Vector3" and globalWind.Magnitude > 1.0e-3 then
		return Vector3.new(globalWind.X, 0, globalWind.Z)
	end
	local wx = Workspace:GetAttribute("StormWindX")
	local wz = Workspace:GetAttribute("StormWindZ")
	if type(wx) == "number" and type(wz) == "number" and (wx * wx + wz * wz) > 1.0e-6 then
		return Vector3.new(wx, 0, wz)
	end
	return DEFAULT_WIND
end

function SurfaceEventPresentation:_readCurrent(): Vector3
	local ok, velocity = pcall(function()
		return self.Sampler.getCurrentVelocity()
	end)
	if ok and typeof(velocity) == "Vector3" then
		return Vector3.new(velocity.X * DRIFT_CURRENT_FACTOR, 0, velocity.Z * DRIFT_CURRENT_FACTOR)
	end
	return ZERO
end

function SurfaceEventPresentation:_samplePose(entry: any, now: number, wind: Vector3, current: Vector3): any
	local elapsed = math.clamp(now - entry.SpawnTime, 0, MAX_ELAPSED)
	local drift = self.Math.deterministicDrift(
		entry.Seed,
		elapsed,
		wind,
		DRIFT_WINDAGE,
		current,
		DRIFT_WANDER_AMP
	)
	local offset = entry.InitialDrift * elapsed + drift
	offset = Vector3.new(offset.X, 0, offset.Z)
	local distance = offset.Magnitude
	if distance > MAX_DRIFT_DISTANCE then
		offset = offset * (MAX_DRIFT_DISTANCE / distance)
	end
	local center = Vector3.new(
		entry.WorldPosition.X + offset.X,
		entry.WorldPosition.Y,
		entry.WorldPosition.Z + offset.Z
	)
	local yaw = entry.InitialYaw + math.sin(elapsed * 0.33 + (entry.Seed % 997) * 0.013) * 0.05
	local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	local right = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
	local halfLength = entry.Length * 0.5
	local halfBeam = entry.Beam * 0.5
	local probes = self.Probes
	local probeY = center.Y
	probes.Bow = Vector3.new(center.X + forward.X * halfLength, probeY, center.Z + forward.Z * halfLength)
	probes.Stern = Vector3.new(center.X - forward.X * halfLength, probeY, center.Z - forward.Z * halfLength)
	probes.Port = Vector3.new(center.X - right.X * halfBeam, probeY, center.Z - right.Z * halfBeam)
	probes.Starboard = Vector3.new(center.X + right.X * halfBeam, probeY, center.Z + right.Z * halfBeam)
	local samples = self.Samples
	self.Sampler.sample(probes.Bow, now, samples.Bow)
	self.Sampler.sample(probes.Stern, now, samples.Stern)
	self.Sampler.sample(probes.Port, now, samples.Port)
	self.Sampler.sample(probes.Starboard, now, samples.Starboard)
	return self.Math.solveFloatPose(center, yaw, probes, samples, entry.Length, entry.Beam, entry.WaterlineOffset)
end

function SurfaceEventPresentation:_animateLights(entry: any, now: number)
	local lights = entry.Lights
	if lights == nil or #lights == 0 then
		return
	end
	local elapsed = math.max(0, now - entry.SpawnTime)
	local flicker = 0.88 + 0.12 * math.sin(elapsed * 5.3 + (entry.Seed % 313) * 0.1)
	for _, item in ipairs(lights) do
		local light = item.Light
		if light ~= nil and light.Parent ~= nil then
			light.Brightness = item.BaseBrightness * flicker
		end
	end
end

function SurfaceEventPresentation:_hideServerGreybox(eventId: string): boolean
	local folders = {}
	local greybox = Workspace:FindFirstChild("TT_Greybox")
	if greybox ~= nil then
		local ambient = greybox:FindFirstChild("AmbientEvents")
		if ambient ~= nil then
			table.insert(folders, ambient)
		end
	end
	local direct = Workspace:FindFirstChild("AmbientEvents")
	if direct ~= nil then
		table.insert(folders, direct)
	end
	local prefix = eventId .. "_"
	local hidden = false
	for _, folder in ipairs(folders) do
		for _, child in ipairs(folder:GetChildren()) do
			if string.sub(child.Name, 1, #prefix) == prefix then
				pcall(function()
					child:Destroy()
				end)
				hidden = true
			end
		end
	end
	return hidden
end

function SurfaceEventPresentation:_upsertEvent(payload: any, snapshotBatch: boolean)
	local kind = payload.Kind
	if kind ~= "EventStarted" and snapshotBatch ~= true then
		return
	end
	local eventId = payload.EventId
	if type(eventId) ~= "string" or eventId == "" then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local eventType = if type(payload.EventType) == "string" and payload.EventType ~= "" then payload.EventType else "FloatingCargo"
	local visualKey = if type(payload.VisualKey) == "string" and payload.VisualKey ~= ""
		then payload.VisualKey
		else (DEFAULT_VISUAL_KEYS[eventType] or ("Surface_" .. eventType .. "_A"))
	local worldPosition = coerceVector3(payload.WorldPosition)
	if worldPosition == nil then
		warn(string.format("[SurfaceEventPresentation] %s missing valid WorldPosition; skipped", eventId))
		return
	end
	local spawnTime = finiteNumber(payload.SpawnTime, now)
	local expiresAt = finiteNumber(payload.ExpiresAt, spawnTime + 150)
	local seed = finiteNumber(payload.Seed, 0)
	local initialYaw = finiteNumber(payload.InitialYaw, 0)
	local initialDrift = coerceVector3(payload.InitialDrift) or ZERO
	initialDrift = Vector3.new(initialDrift.X, 0, initialDrift.Z)

	if expiresAt <= now then
		self:_removeEvent(eventId)
		return
	end

	local existing = self.Events[eventId]
	if existing ~= nil then
		if existing.VisualKey == visualKey and existing.EventType == eventType then
			-- Upsert: snapshot/duplicate EventStarted refreshes data without a rebuild.
			existing.WorldPosition = worldPosition
			existing.SpawnTime = spawnTime
			existing.ExpiresAt = expiresAt
			existing.Seed = seed
			existing.InitialYaw = initialYaw
			existing.InitialDrift = initialDrift
			self:_removeStrayByEventId(eventId, existing.Root)
			return
		end
		self:_removeEvent(eventId)
	end

	self:_removeStrayByEventId(eventId, nil)
	local entry: any = {
		EventId = eventId,
		EventType = eventType,
		VisualKey = visualKey,
		WorldPosition = worldPosition,
		SpawnTime = spawnTime,
		ExpiresAt = expiresAt,
		Seed = seed,
		InitialYaw = initialYaw,
		InitialDrift = initialDrift,
		Root = nil,
		Lights = {},
		Length = DEFAULT_SPEC.Length,
		Beam = DEFAULT_SPEC.Beam,
		WaterlineOffset = DEFAULT_SPEC.WaterlineOffset,
		Fallback = false,
		CurrentCFrame = CFrame.new(worldPosition) * CFrame.Angles(0, initialYaw, 0),
		GreyboxHidden = false,
		GreyboxAttempts = 0,
	}
	local okBuild, visual = pcall(self._buildVisual, self, entry, now)
	if not okBuild or visual == nil then
		warn(string.format("[SurfaceEventPresentation] failed to build visual for %s: %s", eventId, tostring(visual)))
		return
	end
	entry.Root = visual.Root
	entry.Fallback = visual.Fallback
	entry.Length = visual.Length
	entry.Beam = visual.Beam
	entry.WaterlineOffset = visual.WaterlineOffset
	entry.Lights = visual.Lights

	local wind = self:_readWind()
	self.LastWind = wind
	local okPose, pose = pcall(self._samplePose, self, entry, now, wind, self:_readCurrent())
	if okPose and pose ~= nil then
		entry.CurrentCFrame = pose.CFrame
	end
	entry.Root:PivotTo(entry.CurrentCFrame)

	self.Events[eventId] = entry
	table.insert(self.Order, eventId)
	self:_publishCounts()
	entry.GreyboxHidden = self:_hideServerGreybox(eventId)
end

function SurfaceEventPresentation:_update(dt: number)
	if not self.Started or #self.Order == 0 then
		return
	end
	local step = math.clamp(finiteNumber(dt, 0), 0, 0.25)
	local accumulator: number = finiteNumber(self.Accumulator, 0) + step
	self.Accumulator = accumulator
	if accumulator < UPDATE_INTERVAL then
		return
	end
	local dtUsed = accumulator
	self.Accumulator = 0
	local now = Workspace:GetServerTimeNow()
	local wind = self:_readWind()
	self.LastWind = wind
	local current = self:_readCurrent()
	local alpha = self.Math.smoothPoseAlpha(dtUsed, POSE_RESPONSE)

	for i = #self.Order, 1, -1 do
		local eventId: string = self.Order[i]
		local entry: any = self.Events[eventId]
		if entry == nil then
			table.remove(self.Order, i)
		elseif now > entry.ExpiresAt + EXPIRY_GRACE then
			self:_removeEvent(eventId)
		else
			if not entry.GreyboxHidden and entry.GreyboxAttempts < MAX_GREYBOX_ATTEMPTS then
				entry.GreyboxAttempts = (tonumber(entry.GreyboxAttempts) or 0) + 1
				entry.GreyboxHidden = self:_hideServerGreybox(eventId)
			end
			local ok, pose = pcall(self._samplePose, self, entry, now, wind, current)
			if ok and pose ~= nil then
				entry.CurrentCFrame = entry.CurrentCFrame:Lerp(pose.CFrame, alpha)
				entry.Root:PivotTo(entry.CurrentCFrame)
				self:_animateLights(entry, now)
			end
		end
	end
end

return SurfaceEventPresentation
