--!strict
--[[
ShipAnchorVisualController - client-only anchor/hawse/chain visual driven
strictly by ShipRoot attributes TT_AnchorState, TT_AnchorDeployed and
TT_AnchorHolding (published by AnchorService). This module never decides
anchor state: it reads the server attributes and derives only the visual pose.

  Raised    anchor stowed at the bow mount, chain hidden
  Lowering  anchor pays out over 2.0 s, windlass spins, chain extends
  Deployed  anchor hangs below the bow, chain slack, windlass idle
  Dragging  anchor hangs below, chain taut + vibrating, windlass idle
  Raising   anchor hauls up over 1.5 s, windlass spins in reverse

Chain is a single pooled Beam (Attachment0 = bow/hawse on ShipRoot,
Attachment1 = anchor top) reused across state changes and destroyed on
Destroy. Weapon placeholder mounts (tagged TT_WeaponMount / attribute
WeaponMount / TT_WeaponMount* names) are hidden unless a real template exists
under ReplicatedStorage.TempestTideAssets.ShipProps. QA attributes are
published on the PlayerGui: AnchorVisualState, AnchorVisualDepth,
AnchorChainVisible, AnchorChainTaut, AnchorWindlassSpin, AnchorWindlassActive,
AnchorModelMissing, AnchorAssetReady, WeaponVisualsHidden.

Pure helper exported for Lune tests:
  ShipAnchorVisualController.computeAnchorPose(state, elapsed, opts)
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ShipAnchorVisualController = {}
ShipAnchorVisualController.__index = ShipAnchorVisualController

local FOLDER_NAME = "TT_AnchorVisuals"
local POLL_INTERVAL = 1.0
local LOWER_DURATION = 2.0
local RAISE_DURATION = 1.5
local DROP_DEPTH = 14.0
local DROP_FORWARD = 1.5
local STOW_OFFSET = CFrame.new(0, 0.25, 0)
local SPIN_TURNS = 3

local BOW_MOUNT_NAMES = { "Mount_AnchorBow", "AnchorHawse", "Hawse", "BowAnchor", "AnchorBow", "Mount_Anchor", "Mount_Ship_Anchor_A" }
local ANCHOR_PART_NAMES = { "Anchor", "AnchorRoot", "AnchorBody", "Root" }
local WINDLASS_NAMES = { "WindlassDrum", "Windlass", "Winch", "Drum" }
local WEAPON_KEYS = { "Ship_Cannon_A", "Ship_Harpoon_A" }

local CHAIN_SLACK_COLOR = Color3.fromRGB(74, 66, 56)
local CHAIN_TAUT_COLOR = Color3.fromRGB(96, 88, 76)

local function requireSibling(name: string): any
	local ok, mod = pcall(function()
		if script == nil or script.Parent == nil then
			return nil
		end
		return script.Parent:FindFirstChild(name)
	end)
	if ok and mod ~= nil then
		local okReq, result = pcall(require, mod)
		if okReq then
			return result
		end
	end
	return nil
end

local function requireShared(name: string): any
	local ok, mod = pcall(function()
		if script == nil or script.Parent == nil or script.Parent.Parent == nil then
			return nil
		end
		local shared = script.Parent.Parent:FindFirstChild("GameplayShared")
		if shared == nil then
			return nil
		end
		return shared:FindFirstChild(name)
	end)
	if ok and mod ~= nil then
		local okReq, result = pcall(require, mod)
		if okReq then
			return result
		end
	end
	return nil
end

local Catalog = requireShared("ShipAssetCatalog")
local Assembly = requireSibling("ShipPropAssemblyController")

local VALID_STATES = {
	Raised = true,
	Lowering = true,
	Deployed = true,
	Dragging = true,
	Raising = true,
}

local function safeNumber(value: any, fallback: number): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return value
end

local function clamp01(value: number): number
	if value < 0 then
		return 0
	elseif value > 1 then
		return 1
	end
	return value
end

-- Pure visual pose derivation. Never mutates inputs; unknown states read as
-- "Raised" (stowed) without throwing.
function ShipAnchorVisualController.computeAnchorPose(state: any, elapsed: any, opts: any?): any
	local config = if type(opts) == "table" then opts else {}
	local stateName = if type(state) == "string" and VALID_STATES[state] then state else "Raised"
	local lowerDuration = math.max(0.001, safeNumber(config.LowerDuration, LOWER_DURATION))
	local raiseDuration = math.max(0.001, safeNumber(config.RaiseDuration, RAISE_DURATION))
	local turns = math.abs(safeNumber(config.SpinTurns, SPIN_TURNS))
	local t0 = math.max(0, safeNumber(elapsed, 0))
	local startProgress = clamp01(safeNumber(config.StartProgress, if stateName == "Raising" then 1 else 0))

	local progress = 0
	local windlassSpin = 0
	local windlassActive = false

	if stateName == "Lowering" then
		local t = clamp01(t0 / lowerDuration)
		progress = startProgress + (1 - startProgress) * t
		windlassActive = true
		windlassSpin = -t * turns * 2 * math.pi
	elseif stateName == "Deployed" or stateName == "Dragging" then
		progress = 1
	elseif stateName == "Raising" then
		local t = clamp01(t0 / raiseDuration)
		progress = startProgress * (1 - t)
		windlassActive = true
		windlassSpin = t * turns * 2 * math.pi
	else
		progress = 0
	end

	local dragging = stateName == "Dragging"
	local chainVisible = progress > 0.02 and stateName ~= "Raised"
	return {
		State = stateName,
		Progress = progress,
		Depth = progress,
		ChainVisible = chainVisible,
		Taut = dragging,
		Vibrate = dragging,
		WindlassActive = windlassActive,
		WindlassSpin = windlassSpin,
	}
end

local function findShip(): (Model?, BasePart?)
	local model = Workspace:FindFirstChild("ExistingShip")
	if model == nil or not model:IsA("Model") then
		return nil, nil
	end
	local root = model:FindFirstChild("ShipRoot")
	if root == nil or not root:IsA("BasePart") then
		root = model.PrimaryPart
	end
	if root == nil or not root:IsA("BasePart") then
		return model, nil
	end
	return model, root
end

local function findDescendantNamed(root: Instance?, names: { string }): Instance?
	if root == nil then
		return nil
	end
	for _, name in ipairs(names) do
		local found = root:FindFirstChild(name, true)
		if found ~= nil then
			return found
		end
	end
	return nil
end

local function findFirstBasePart(root: Instance): BasePart?
	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("BasePart") then
			return desc
		end
	end
	local primary = (root :: any).PrimaryPart
	if primary ~= nil and primary:IsA("BasePart") then
		return primary
	end
	return nil
end

local function resolveBowMountCFrame(ship: Model?, root: BasePart?): CFrame?
	if root == nil then
		return nil
	end
	if ship ~= nil then
		local found = findDescendantNamed(ship, BOW_MOUNT_NAMES)
		if found ~= nil then
			if found:IsA("Attachment") then
				return found.WorldCFrame
			elseif found:IsA("BasePart") then
				return found.CFrame
			end
		end
		local bowRef = ship:FindFirstChild("BowRef", true)
		if bowRef ~= nil and bowRef:IsA("Attachment") then
			return bowRef.WorldCFrame
		end
	end
	local length = tonumber(root:GetAttribute("ShipLength")) or 56
	return root.CFrame * CFrame.new(0, 0.5, -length * 0.42)
end

local function childNamed(parent: any, name: string): any?
	if parent == nil then
		return nil
	end
	local ok, res = pcall(function()
		return parent:FindFirstChild(name)
	end)
	if ok and res ~= nil then
		return res
	end
	return nil
end

-- Real weapon templates, if the creator later uploads them under ShipProps.
local function realWeaponTemplates(): { [string]: boolean }
	local out = {}
	local ok, rs = pcall(function()
		return ReplicatedStorage:FindFirstChild("TempestTideAssets")
	end)
	if not ok or rs == nil then
		return out
	end
	local assets = childNamed(ReplicatedStorage, "TempestTideAssets")
	local props = childNamed(assets, "ShipProps")
	for _, key in ipairs(WEAPON_KEYS) do
		out[key] = childNamed(props, key) ~= nil
	end
	return out
end

function ShipAnchorVisualController.new(player: Player?, playerGui: PlayerGui?, deps: any?)
	local self = setmetatable({}, ShipAnchorVisualController)
	self.Player = player
	self.PlayerGui = playerGui
	self.Deps = if type(deps) == "table" then deps else {}
	self.Ship = nil
	self.Root = nil
	self.Folder = nil
	self.AnchorModel = nil
	self.AnchorRoot = nil
	self.AnchorResolution = nil
	self.AnchorTemplateReady = false
	self.ChainBeam = nil
	self.HawseAttachment = nil
	self.AnchorChainAttachment = nil
	self.Windlass = nil -- { Part, RelativeCF }
	self.HiddenWeaponMounts = {} -- part -> { Transparency, CanCollide, CanTouch, CanQuery }
	self.WeaponTemplates = {}
	self.LastState = nil
	self.StateClock = 0
	self.StateStartProgress = 0
	self.CurrentProgress = 0
	self.CurrentPose = nil
	self.Clock = 0
	self.PollAccum = 0
	self.LastPublish = ""
	self.LoggedMissing = false
	self.Destroyed = false
	if self.Deps.AutoStart ~= false then
		self.Connection = RunService.Heartbeat:Connect(function(dt)
			self:_onHeartbeat(tonumber(dt) or 0)
		end)
		self:_refresh()
	end
	return self
end

function ShipAnchorVisualController:_findShip()
	if type(self.Deps.GetShip) == "function" then
		local ok, model, root = pcall(self.Deps.GetShip)
		if ok and model ~= nil and root ~= nil then
			return model, root
		end
	end
	if Assembly ~= nil and type(Assembly.findShip) == "function" then
		return Assembly.findShip()
	end
	return findShip()
end

function ShipAnchorVisualController:_destroyVisual()
	if self.ChainBeam ~= nil then
		pcall(function()
			self.ChainBeam:Destroy()
		end)
		self.ChainBeam = nil
	end
	if self.HawseAttachment ~= nil then
		pcall(function()
			self.HawseAttachment:Destroy()
		end)
		self.HawseAttachment = nil
	end
	if self.AnchorChainAttachment ~= nil then
		pcall(function()
			self.AnchorChainAttachment:Destroy()
		end)
		self.AnchorChainAttachment = nil
	end
	if self.AnchorModel ~= nil then
		pcall(function()
			self.AnchorModel:Destroy()
		end)
		self.AnchorModel = nil
	end
	if self.Folder ~= nil then
		pcall(function()
			self.Folder:Destroy()
		end)
		self.Folder = nil
	end
	self.AnchorRoot = nil
	self.Windlass = nil
	self.AnchorTemplateReady = false
	self.CurrentProgress = 0
	self.CurrentPose = nil
	self.LastState = nil
end

function ShipAnchorVisualController:_restoreWeaponMounts()
	for part, saved in pairs(self.HiddenWeaponMounts) do
		if part ~= nil and part.Parent ~= nil then
			pcall(function()
				part.Transparency = saved.Transparency
				part.CanCollide = saved.CanCollide
				part.CanTouch = saved.CanTouch
				part.CanQuery = saved.CanQuery
			end)
		end
	end
	table.clear(self.HiddenWeaponMounts)
end

function ShipAnchorVisualController:_syncWeaponMounts(ship: Model?)
	self.WeaponTemplates = realWeaponTemplates()
	local anyReal = false
	for _, present in pairs(self.WeaponTemplates) do
		if present then
			anyReal = true
		end
	end
	local candidates: { [BasePart]: boolean } = {}
	if ship ~= nil then
		for _, inst in ipairs(CollectionService:GetTagged("TT_WeaponMount")) do
			if inst:IsA("BasePart") and inst:IsDescendantOf(ship) then
				candidates[inst] = true
			end
		end
		for _, desc in ipairs(ship:GetDescendants()) do
			if desc:IsA("BasePart") then
				local name = desc.Name
				local flagged = name == "TT_WeaponMount" or string.sub(name, 1, 14) == "TT_WeaponMount_" or string.sub(name, 1, 15) == "WeaponMount_" or desc:GetAttribute("WeaponMount") == true
				if flagged then
					candidates[desc] = true
				end
			end
		end
	end
	-- Hide mounts whose real weapon model is absent. A mount is only revealed
	-- when its own WeaponKey/StationId has a real template; an unrelated weapon
	-- (e.g. Ship_Cannon_A) must never unlock harpoon mounts.
	local function mountHasRealTemplate(part)
		local key = part:GetAttribute("WeaponKey")
		if type(key) == "string" and self.WeaponTemplates[key] ~= nil then
			return self.WeaponTemplates[key] == true
		end
		local stationKey = part:GetAttribute("StationId")
		if stationKey == "HarpoonPort" or stationKey == "HarpoonStarboard" then
			return self.WeaponTemplates.Ship_Harpoon_A == true
		end
		local name = string.lower(part.Name)
		if string.find(name, "harpoon") ~= nil or string.find(name, "launcher") ~= nil then
			return self.WeaponTemplates.Ship_Harpoon_A == true
		end
		if string.find(name, "cannon") ~= nil then
			return self.WeaponTemplates.Ship_Cannon_A == true
		end
		return false
	end
	for part in pairs(candidates) do
		local hasReal = mountHasRealTemplate(part)
		if hasReal then
			local saved = self.HiddenWeaponMounts[part]
			if saved ~= nil then
				pcall(function()
					part.Transparency = saved.Transparency
					part.CanCollide = saved.CanCollide
					part.CanTouch = saved.CanTouch
					part.CanQuery = saved.CanQuery
				end)
				self.HiddenWeaponMounts[part] = nil
			end
		elseif self.HiddenWeaponMounts[part] == nil then
			self.HiddenWeaponMounts[part] = {
				Transparency = part.Transparency,
				CanCollide = part.CanCollide,
				CanTouch = part.CanTouch,
				CanQuery = part.CanQuery,
			}
			pcall(function()
				part.Transparency = 1
				part.CanCollide = false
				part.CanTouch = false
				part.CanQuery = false
			end)
		end
	end
	local stale = {}
	for part in pairs(self.HiddenWeaponMounts) do
		if not candidates[part] or part.Parent == nil then
			table.insert(stale, part)
		end
	end
	for _, part in ipairs(stale) do
		self.HiddenWeaponMounts[part] = nil
	end
end

function ShipAnchorVisualController:_buildVisual(ship: Model, root: BasePart)
	self:_destroyVisual()
	local stale = ship:FindFirstChild(FOLDER_NAME)
	if stale ~= nil then
		stale:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = ship
	self.Folder = folder

	local resolution: any = nil
	if Catalog ~= nil then
		resolution = Catalog.resolve("Ship_Anchor_A", ReplicatedStorage)
	end
	self.AnchorResolution = resolution
	if resolution == nil or not resolution.Present or resolution.Template == nil then
		self.AnchorTemplateReady = false
		if not self.LoggedMissing then
			self.LoggedMissing = true
			warn(string.format("[ShipAnchorVisual] missing anchor template at %s; anchor visual hidden", tostring(resolution and resolution.Path or "Ship_Anchor_A")))
		end
		return
	end
	local mountCF = resolveBowMountCFrame(ship, root) or root.CFrame
	local model: Model? = nil
	local rootPart: BasePart? = nil
	if Assembly ~= nil and type(Assembly.mountClone) == "function" then
		-- Pass nil shipRoot: the anchor is driven directly by anchored CFrame,
		-- it must not be welded into the ship's physics assembly.
		model, rootPart = Assembly.mountClone(resolution.Template, folder, nil, mountCF * STOW_OFFSET)
		if model ~= nil then
			for _, desc in ipairs(model:GetDescendants()) do
				if desc:IsA("BasePart") then
					desc.Anchored = true
					desc.Massless = true
					desc.CanCollide = false
					desc.CanTouch = false
					desc.CanQuery = false
				end
			end
		end
	else
		local ok, cloned = pcall(function()
			return resolution.Template:Clone()
		end)
		if ok and cloned ~= nil then
			if cloned:IsA("BasePart") then
				local wrapper = Instance.new("Model")
				wrapper.Name = cloned.Name
				cloned.Parent = wrapper
				wrapper.PrimaryPart = cloned
				model = wrapper
			elseif cloned:IsA("Model") then
				model = cloned
			end
			if model ~= nil then
				model.PrimaryPart = model.PrimaryPart or findFirstBasePart(model)
				rootPart = model.PrimaryPart
				if rootPart ~= nil then
					model.Parent = folder
					for _, desc in ipairs(model:GetDescendants()) do
						if desc:IsA("BasePart") then
							desc.Anchored = true
							desc.Massless = true
							desc.CanCollide = false
							desc.CanTouch = false
							desc.CanQuery = false
						end
					end
					model:PivotTo(mountCF * STOW_OFFSET)
				end
			end
		end
	end
	if model == nil or rootPart == nil then
		warn(string.format("[ShipAnchorVisual] failed to mount anchor template from %s", tostring(resolution.Path)))
		self.AnchorTemplateReady = false
		return
	end
	-- Prefer a named anchor body part as the moving root.
	local namedRoot = findDescendantNamed(model, ANCHOR_PART_NAMES)
	if namedRoot ~= nil and namedRoot:IsA("BasePart") then
		rootPart = namedRoot
	end
	model.Name = "ShipAnchorVisual"
	model.PrimaryPart = rootPart
	model:SetAttribute("ShipPropKey", "Ship_Anchor_A")
	self.AnchorModel = model
	self.AnchorRoot = rootPart
	self.AnchorTemplateReady = true
	self.LoggedMissing = false

	local extents = model:GetExtentsSize()
	local topY = math.clamp(extents.Y * 0.5, 0.4, 4.0)

	-- Pooled chain Beam (one per mounted ship, reused for every state).
	local anchorAtt = Instance.new("Attachment")
	anchorAtt.Name = "TT_AnchorChainEnd"
	anchorAtt.Position = Vector3.new(0, topY, 0)
	anchorAtt.Parent = rootPart
	self.AnchorChainAttachment = anchorAtt

	local hawseAtt = Instance.new("Attachment")
	hawseAtt.Name = "TT_AnchorHawse"
	hawseAtt.Parent = root
	local bowCF = resolveBowMountCFrame(ship, root) or root.CFrame
	hawseAtt.Position = root.CFrame:Inverse() * bowCF.Position
	self.HawseAttachment = hawseAtt

	local beam = Instance.new("Beam")
	beam.Name = "TT_AnchorChainBeam"
	beam.Attachment0 = hawseAtt
	beam.Attachment1 = anchorAtt
	beam.Color = ColorSequence.new(CHAIN_SLACK_COLOR)
	beam.Texture = ""
	beam.TextureLength = 1
	beam.TextureSpeed = 0
	beam.Width0 = 0.24
	beam.Width1 = 0.16
	beam.Segments = 10
	beam.CurveSize0 = 0.2
	beam.CurveSize1 = 0.2
	beam.FaceCamera = true
	beam.LightEmission = 0.04
	beam.Transparency = NumberSequence.new(0)
	beam.Enabled = false
	beam.Parent = rootPart
	self.ChainBeam = beam

	-- Optional windlass drum inside the anchor template (anchored part).
	local windlassInst = findDescendantNamed(model, WINDLASS_NAMES)
	if windlassInst ~= nil and windlassInst:IsA("BasePart") then
		local rel = rootPart.CFrame:Inverse() * windlassInst.CFrame
		self.Windlass = { Part = windlassInst, RelativeCF = rel }
	end
	self.StateStartProgress = 0
	self.CurrentProgress = 0
	self.LastState = nil
end

function ShipAnchorVisualController:_refresh()
	if self.Destroyed then
		return
	end
	local ship, root = self:_findShip()
	if ship == nil or root == nil then
		if self.AnchorModel ~= nil or self.Folder ~= nil then
			self:_destroyVisual()
		end
		self:_restoreWeaponMounts()
		self.Ship = nil
		self.Root = nil
		self:_publish(true)
		return
	end
	local resolution: any = nil
	if Catalog ~= nil then
		resolution = Catalog.resolve("Ship_Anchor_A", ReplicatedStorage)
	end
	local templatesPresent = resolution ~= nil and resolution.Present == true
	local needsBuild = self.Root ~= root or self.Folder == nil or self.Folder.Parent ~= ship or (self.AnchorTemplateReady ~= templatesPresent)
	if needsBuild then
		self:_destroyVisual()
		self.Ship = ship
		self.Root = root
		self:_buildVisual(ship, root)
		self:_syncWeaponMounts(ship)
		self:_publish(true)
	end
end

function ShipAnchorVisualController:_setWindlassSpin(spin: number)
	local windlass = self.Windlass
	if windlass == nil or windlass.Part == nil or windlass.Part.Parent == nil or self.AnchorRoot == nil then
		return
	end
	windlass.Part.CFrame = self.AnchorRoot.CFrame * windlass.RelativeCF * CFrame.Angles(spin, 0, 0)
end

function ShipAnchorVisualController:_applyPose(pose: any, ship: Model, root: BasePart)
	local model = self.AnchorModel
	local anchorRoot = self.AnchorRoot
	if model == nil or anchorRoot == nil then
		return
	end
	local bowCF = resolveBowMountCFrame(ship, root) or (root.CFrame * CFrame.new(0, 0.5, -20))
	local depth = pose.Progress
	local offset = CFrame.new(0, -depth * DROP_DEPTH, -depth * DROP_FORWARD)
	if pose.Vibrate then
		local t = self.Clock
		local jitter = Vector3.new(math.sin(t * 41) * 0.06, math.sin(t * 27) * 0.025, math.cos(t * 35) * 0.06)
		offset = offset + jitter
	end
	model:PivotTo(bowCF * STOW_OFFSET * offset)
	self:_setWindlassSpin(pose.WindlassSpin)

	local beam = self.ChainBeam
	local hawseAtt = self.HawseAttachment
	if beam ~= nil and hawseAtt ~= nil and hawseAtt.Parent == root then
		local localBow = root.CFrame:Inverse() * bowCF.Position
		if pose.Vibrate then
			local t = self.Clock
			localBow += Vector3.new(math.sin(t * 47) * 0.05, math.sin(t * 33) * 0.02, math.cos(t * 39) * 0.05)
		end
		hawseAtt.Position = localBow
		beam.Enabled = pose.ChainVisible
		if pose.Taut then
			local pulse = 0.85 + 0.15 * math.sin(self.Clock * 46)
			beam.Width0 = 0.18 * pulse
			beam.Width1 = 0.13 * pulse
			beam.CurveSize0 = 0.01 * math.sin(self.Clock * 52)
			beam.CurveSize1 = 0.01 * math.cos(self.Clock * 44)
			beam.Color = ColorSequence.new(CHAIN_TAUT_COLOR)
		elseif pose.State == "Deployed" then
			beam.Width0 = 0.28
			beam.Width1 = 0.2
			beam.CurveSize0 = 0.35
			beam.CurveSize1 = 0.25
			beam.Color = ColorSequence.new(CHAIN_SLACK_COLOR)
		else
			beam.Width0 = 0.22
			beam.Width1 = 0.16
			beam.CurveSize0 = 0.12
			beam.CurveSize1 = 0.1
			beam.Color = ColorSequence.new(CHAIN_SLACK_COLOR)
		end
	end
end

function ShipAnchorVisualController:_publish(force: boolean?)
	if self.PlayerGui == nil then
		return
	end
	local pose = self.CurrentPose
	local stateValue = if pose ~= nil then pose.State else (self.LastState or "Raised")
	local depth = pose ~= nil and math.floor(pose.Progress * 100 + 0.5) / 100 or 0
	local chainVisible = pose ~= nil and pose.ChainVisible == true
	local taut = pose ~= nil and pose.Taut == true
	local windlassActive = pose ~= nil and pose.WindlassActive == true
	local spin = pose ~= nil and math.floor(pose.WindlassSpin * 100 + 0.5) / 100 or 0
	local anchorReady = self.AnchorTemplateReady == true
	local modelMissing = self.Root ~= nil and not anchorReady
	local hiddenWeapons = 0
	for _ in pairs(self.HiddenWeaponMounts) do
		hiddenWeapons += 1
	end
	local signature = string.format("%s|%.2f|%s|%s|%s|%.2f|%s|%s|%d", stateValue, depth, tostring(chainVisible), tostring(taut), tostring(windlassActive), spin, tostring(modelMissing), tostring(anchorReady), hiddenWeapons)
	if not force and signature == self.LastPublish then
		return
	end
	self.LastPublish = signature
	pcall(function()
		self.PlayerGui:SetAttribute("AnchorVisualState", stateValue)
		self.PlayerGui:SetAttribute("AnchorVisualDepth", depth)
		self.PlayerGui:SetAttribute("AnchorChainVisible", chainVisible)
		self.PlayerGui:SetAttribute("AnchorChainTaut", taut)
		self.PlayerGui:SetAttribute("AnchorWindlassSpin", spin)
		self.PlayerGui:SetAttribute("AnchorWindlassActive", windlassActive)
		self.PlayerGui:SetAttribute("AnchorModelMissing", modelMissing)
		self.PlayerGui:SetAttribute("AnchorAssetReady", anchorReady)
		self.PlayerGui:SetAttribute("WeaponVisualsHidden", hiddenWeapons)
	end)
end

function ShipAnchorVisualController:_step(dt: number)
	local ship = self.Ship
	local root = self.Root
	if ship == nil or root == nil then
		return
	end
	local okState, rawState = pcall(function()
		return root:GetAttribute("TT_AnchorState")
	end)
	local state = if okState and type(rawState) == "string" and VALID_STATES[rawState] then rawState else "Raised"
	if state ~= self.LastState then
		self.StateStartProgress = self.CurrentProgress
		self.StateClock = self.Clock
		self.LastState = state
	end
	local elapsed = self.Clock - self.StateClock
	local pose = ShipAnchorVisualController.computeAnchorPose(state, elapsed, {
		LowerDuration = LOWER_DURATION,
		RaiseDuration = RAISE_DURATION,
		StartProgress = self.StateStartProgress,
		SpinTurns = SPIN_TURNS,
	})
	self.CurrentProgress = pose.Progress
	self.CurrentPose = pose
	if self.AnchorTemplateReady then
		self:_applyPose(pose, ship, root)
	end
	self:_publish(false)
end

function ShipAnchorVisualController:_onHeartbeat(dt: number)
	local step = math.clamp(dt, 0, 0.25)
	self.Clock += step
	self.PollAccum += step
	if self.PollAccum >= POLL_INTERVAL then
		self.PollAccum = 0
		local ship, root = self:_findShip()
		if ship == nil or root == nil then
			if self.AnchorModel ~= nil or self.Folder ~= nil then
				self:_destroyVisual()
			end
			if self.Ship ~= nil then
				self:_restoreWeaponMounts()
			end
			self.Ship = nil
			self.Root = nil
			self:_publish(true)
			return
		end
		local resolution: any = nil
		if Catalog ~= nil then
			resolution = Catalog.resolve("Ship_Anchor_A", ReplicatedStorage)
		end
		local templatesPresent = resolution ~= nil and resolution.Present == true
		if self.Root ~= root or self.Folder == nil or self.Folder.Parent ~= ship or self.AnchorTemplateReady ~= templatesPresent then
			self:_refresh()
		else
			self:_syncWeaponMounts(ship)
		end
	end
	self:_step(step)
end

function ShipAnchorVisualController:Destroy()
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	if self.Connection ~= nil then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
	self:_restoreWeaponMounts()
	self:_destroyVisual()
	self.Ship = nil
	self.Root = nil
	self.LastPublish = ""
	if self.PlayerGui ~= nil then
		pcall(function()
			self.PlayerGui:SetAttribute("AnchorVisualState", "Raised")
			self.PlayerGui:SetAttribute("AnchorVisualDepth", 0)
			self.PlayerGui:SetAttribute("AnchorChainVisible", false)
			self.PlayerGui:SetAttribute("AnchorChainTaut", false)
			self.PlayerGui:SetAttribute("AnchorWindlassSpin", 0)
			self.PlayerGui:SetAttribute("AnchorWindlassActive", false)
			self.PlayerGui:SetAttribute("AnchorModelMissing", false)
			self.PlayerGui:SetAttribute("AnchorAssetReady", false)
			self.PlayerGui:SetAttribute("WeaponVisualsHidden", 0)
		end)
	end
end

return ShipAnchorVisualController
