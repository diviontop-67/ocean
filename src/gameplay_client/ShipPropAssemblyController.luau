--!strict
--[[
ShipPropAssemblyController - client-side assembly of static ship props from
ReplicatedStorage.TempestTideAssets.ShipProps via ShipAssetCatalog. Clones each
available template once, mounts it at the ShipLayout mount position (optional
module, ship-root-local CFrame) or a Mount_<name>/<Mount> attachment/part or the
matching TT_Stations marker, welds it to ExistingShip.ShipRoot with a
WeldConstraint, and marks every BasePart Anchored=false, Massless=true,
CanCollide=false, CanTouch=false, CanQuery=false. Missing/unavailable
templates are never replaced with procedural geometry; they are logged once and
reported on the TT_ShipPropsVisuals folder attributes. Duplicate-safe: one
folder per client, stale folders destroyed, missing keys retried periodically
in case templates replicate late. No gameplay authority.

Exports helpers reused by the rigged/anchor visual controllers:
  findShip()
  loadShipLayout()
  resolveMountCFrame(ship, root, resolution, layout)
  mountClone(template, parent, shipRoot, mountCFrame)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ShipPropAssemblyController = {}
ShipPropAssemblyController.__index = ShipPropAssemblyController

local FOLDER_NAME = "TT_ShipPropsVisuals"
local POLL_INTERVAL = 1.0
local STATION_MARKER_OFFSET = CFrame.new(0, -2.4, 0)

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

-- Optional ShipLayout module: may live in ReplicatedStorage.GameplayShared or
-- ReplicatedStorage.ShipShared. Contract: layout.Mounts[mountName] (or [key],
-- or [stationId]) = { Position = Vector3, Rotation = Vector3? } | CFrame, or
-- layout.GetMount(name) -> CFrame?; coordinates are ship-root-local.
local function loadShipLayout(): any
	local candidates = {}
	pcall(function()
		local shared = ReplicatedStorage:FindFirstChild("GameplayShared")
		if shared ~= nil then
			table.insert(candidates, shared:FindFirstChild("ShipLayout"))
		end
		local shipShared = ReplicatedStorage:FindFirstChild("ShipShared")
		if shipShared ~= nil then
			table.insert(candidates, shipShared:FindFirstChild("ShipLayout"))
		end
	end)
	for _, mod in ipairs(candidates) do
		if mod ~= nil then
			local ok, result = pcall(require, mod)
			if ok and type(result) == "table" then
				return result
			end
		end
	end
	return nil
end

local function toMountCFrame(value: any): CFrame?
	if value == nil then
		return nil
	end
	if typeof(value) == "CFrame" then
		return value
	end
	if typeof(value) == "Vector3" then
		return CFrame.new(value)
	end
	if type(value) == "table" then
		if typeof(value.CFrame) == "CFrame" then
			return value.CFrame
		elseif typeof(value.cframe) == "CFrame" then
			return value.cframe
		end
		local pos = value.Position or value.position or value.Pos or value.pos
		if typeof(pos) == "Vector3" then
			local rot = value.Rotation or value.rotation
			if typeof(rot) == "Vector3" then
				return CFrame.new(pos) * CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))
			elseif typeof(rot) == "CFrame" then
				return CFrame.new(pos) * rot
			end
			return CFrame.new(pos)
		end
	end
	return nil
end

local function layoutMountLocal(layout: any, names: { string }): CFrame?
	if type(layout) ~= "table" then
		return nil
	end
	local getter = layout.getMount or layout.GetMount
	if type(getter) == "function" then
		for _, name in ipairs(names) do
			local ok, value = pcall(getter, name)
			if ok then
				local cf = toMountCFrame(value)
				if cf ~= nil then
					return cf
				end
			end
		end
	end
	-- ShipLayout.computeLayout returns lowercase buckets (stations/props/byName/
	-- cframes/positions) while legacy tables used Mounts/Props; support both.
	local buckets = {
		layout.byName,
		layout.stations,
		layout.props,
		layout.cframes,
		layout.positions,
		layout.Mounts,
		layout.Props,
		layout,
	}
	for _, bucket in ipairs(buckets) do
		if type(bucket) == "table" then
			for _, name in ipairs(names) do
				local cf = toMountCFrame(bucket[name])
				if cf ~= nil then
					return cf
				end
			end
		end
	end
	return nil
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

local function findShipMount(ship: Model?, root: BasePart?, names: { string }): CFrame?
	if ship == nil then
		return nil
	end
	for _, name in ipairs(names) do
		local inst = ship:FindFirstChild(name, true)
		if inst ~= nil then
			if inst:IsA("Attachment") then
				return inst.WorldCFrame
			elseif inst:IsA("BasePart") then
				return inst.CFrame
			end
		end
	end
	return nil
end

-- Resolve the world CFrame for a catalog resolution (entry data + optional
-- layout). Returns (CFrame?, sourceTag). Coordinates from ShipLayout are
-- ship-root-local; attachments/parts and station markers are already world.
function ShipPropAssemblyController.resolveMountCFrame(ship: Model?, root: BasePart?, resolution: any, layout: any?): (CFrame?, string?)
	if resolution == nil or root == nil then
		return nil, nil
	end
	local key = tostring(resolution.Key or "")
	local mount = tostring(resolution.Mount or key)
	local stationId = resolution.StationId
	local names = {}
	local seen = {}
	local function addName(name)
		if type(name) == "string" and name ~= "" and seen[name] ~= true then
			seen[name] = true
			table.insert(names, name)
		end
	end
	-- ShipAssemblySetup installs root Attachments named Prop_<PropKey> and
	-- Station_<StationKey>; legacy/alternate models use Mount_<name>/bare names.
	addName("Prop_" .. mount)
	addName("Prop_" .. key)
	addName("Station_" .. mount)
	addName("Station_" .. key)
	addName("Mount_" .. mount)
	addName("Mount_" .. key)
	addName(mount)
	addName(key)
	if stationId ~= nil and stationId ~= "" then
		addName("Prop_" .. tostring(stationId))
		addName("Station_" .. tostring(stationId))
		addName("Mount_" .. tostring(stationId))
	end
	if key == "Ship_Anchor_A" then
		addName("Prop_AnchorBow")
		addName("Prop_AnchorWindlass")
	end
	if key == "Ship_Lantern_A" then
		addName("Prop_SternLanternPort")
		addName("Prop_SternLanternStarboard")
	end

	-- Authored/runtime Attachments on the actual ship win over placeholder-size
	-- layout defaults; ShipLayout is the fallback when no attachment exists.
	local mountCF = findShipMount(ship, root, names)
	if mountCF ~= nil then
		return mountCF, "ShipMount"
	end
	local localCF = layoutMountLocal(layout, names)
	if localCF ~= nil then
		return root.CFrame * localCF, "ShipLayout"
	end
	if stationId ~= nil and stationId ~= "" and ship ~= nil then
		local folder = ship:FindFirstChild("TT_Stations")
		local marker = folder ~= nil and folder:FindFirstChild("Station_" .. tostring(stationId)) or nil
		if marker ~= nil and marker:IsA("BasePart") then
			return marker.CFrame * STATION_MARKER_OFFSET, "StationMarker"
		end
	end
	return nil, nil
end

-- Turn every BasePart under a cloned prop into a non-interactive welded visual.
function ShipPropAssemblyController.preparePropParts(model: Instance)
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.Anchored = false
			desc.Massless = true
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CanQuery = false
		end
	end
end

local function ensureModelContainer(cloned: Instance): Model?
	if cloned:IsA("Model") then
		return cloned
	elseif cloned:IsA("BasePart") then
		local model = Instance.new("Model")
		model.Name = cloned.Name
		cloned.Parent = model
		model.PrimaryPart = cloned
		return model
	elseif cloned:IsA("Folder") then
		local model = Instance.new("Model")
		model.Name = cloned.Name
		for _, child in ipairs(cloned:GetChildren()) do
			child.Parent = model
		end
		cloned:Destroy()
		return model
	end
	cloned:Destroy()
	return nil
end

-- Clone a template, normalize its parts, pivot it onto mountCFrame and weld
-- its primary part to shipRoot. Returns (model, rootPart, weld).
function ShipPropAssemblyController.mountClone(template: Instance, parent: Instance, shipRoot: BasePart?, mountCFrame: CFrame): (Model?, BasePart?, WeldConstraint?)
	local okClone, cloned = pcall(function()
		return template:Clone()
	end)
	if not okClone or cloned == nil then
		return nil, nil, nil
	end
	local model = ensureModelContainer(cloned)
	if model == nil then
		return nil, nil, nil
	end
	ShipPropAssemblyController.preparePropParts(model)
	local rootPart: BasePart? = nil
	local primary = model.PrimaryPart
	if primary ~= nil and primary:IsA("BasePart") and primary:IsDescendantOf(model) then
		rootPart = primary
	end
	if rootPart == nil then
		for _, desc in ipairs(model:GetDescendants()) do
			if desc:IsA("BasePart") then
				rootPart = desc
				break
			end
		end
	end
	if rootPart == nil then
		model:Destroy()
		return nil, nil, nil
	end
	model.PrimaryPart = rootPart
	model.Parent = parent
	model:PivotTo(mountCFrame)
	local weld: WeldConstraint? = nil
	if shipRoot ~= nil and shipRoot:IsA("BasePart") then
		weld = Instance.new("WeldConstraint")
		weld.Name = "TT_PropWeld"
		weld.Part0 = shipRoot
		weld.Part1 = rootPart
		weld.Parent = rootPart
		-- Keep multi-part templates rigid: any part not already joined to the
		-- root gets an internal weld (rigged moving parts remove theirs later).
		for _, desc in ipairs(model:GetDescendants()) do
			if desc:IsA("BasePart") and desc ~= rootPart then
				local internal = Instance.new("WeldConstraint")
				internal.Name = "TT_PropWeldInternal"
				internal.Part0 = rootPart
				internal.Part1 = desc
				internal.Parent = desc
			end
		end
	else
		rootPart.Anchored = true
	end
	return model, rootPart, weld
end

function ShipPropAssemblyController.new(deps: any?)
	local self = setmetatable({}, ShipPropAssemblyController)
	self.Deps = if type(deps) == "table" then deps else {}
	self.Ship = nil
	self.Root = nil
	self.Folder = nil
	self.Layout = self.Deps.Layout or loadShipLayout()
	self.Mounted = {}
	self.MissingKeys = {}
	self.UnmountedKeys = {}
	self.LoggedMissing = {}
	self.LoggedUnmounted = {}
	self.PollAccum = 0
	self.LastPublish = ""
	self.Destroyed = false

	local keys = self.Deps.Keys
	if type(keys) == "table" then
		self.Keys = table.clone(keys)
	elseif Catalog ~= nil then
		self.Keys = Catalog.staticKeys()
	else
		self.Keys = { "Ship_RepairBox_A", "Ship_NavTable_A", "Ship_CargoHatch_A", "Ship_Lantern_A" }
	end

	if self.Deps.AutoStart ~= false then
		self.Connection = RunService.Heartbeat:Connect(function(dt)
			self:_onHeartbeat(tonumber(dt) or 0)
		end)
		self:_refresh()
	end
	return self
end

function ShipPropAssemblyController:_findShip()
	if type(self.Deps.GetShip) == "function" then
		local ok, model, root = pcall(self.Deps.GetShip)
		if ok and model ~= nil and root ~= nil then
			return model, root
		end
	end
	return findShip()
end

function ShipPropAssemblyController:_destroyFolder()
	for _, entry in pairs(self.Mounted) do
		if entry.Model ~= nil then
			entry.Model:Destroy()
		end
	end
	table.clear(self.Mounted)
	if self.Folder ~= nil then
		self.Folder:Destroy()
		self.Folder = nil
	end
end

function ShipPropAssemblyController:_resolve(key: string): any?
	if Catalog == nil then
		return nil
	end
	return Catalog.resolve(key, ReplicatedStorage)
end

function ShipPropAssemblyController:_mountKey(ship: Model, root: BasePart, key: string): boolean
	local resolution = self:_resolve(key)
	if resolution == nil then
		return false
	end
	if not resolution.Present or resolution.Template == nil then
		self.MissingKeys[key] = true
		if not self.LoggedMissing[key] then
			self.LoggedMissing[key] = true
			warn(string.format("[ShipPropAssembly] missing template %s at %s", key, tostring(resolution.Path or "?")))
		end
		return false
	end
	local mountCF, source = ShipPropAssemblyController.resolveMountCFrame(ship, root, resolution, self.Layout)
	if mountCF == nil then
		self.UnmountedKeys[key] = true
		if not self.LoggedUnmounted[key] then
			self.LoggedUnmounted[key] = true
			warn(string.format("[ShipPropAssembly] no mount for %s (mount=%s); provide ShipLayout or Mount_%s", key, tostring(resolution.Mount), tostring(resolution.Mount)))
		end
		return false
	end
	local model, rootPart = ShipPropAssemblyController.mountClone(resolution.Template, self.Folder, root, mountCF)
	if model == nil or rootPart == nil then
		warn(string.format("[ShipPropAssembly] failed to mount %s from %s", key, tostring(resolution.Path)))
		return false
	end
	model.Name = "Prop_" .. key
	model:SetAttribute("ShipPropKey", key)
	model:SetAttribute("MountSource", source or "Unknown")
	self.Mounted[key] = { Model = model, RootPart = rootPart, Resolution = resolution }
	self.MissingKeys[key] = nil
	self.UnmountedKeys[key] = nil
	return true
end

function ShipPropAssemblyController:_publish()
	if self.Folder == nil or self.Folder.Parent == nil then
		if self.LastPublish ~= "none" then
			self.LastPublish = "none"
			pcall(function()
				Workspace:SetAttribute("TT_ShipPropsMounted", 0)
			end)
		end
		return
	end
	local mountedKeys = {}
	local missingKeys = {}
	local unmountedKeys = {}
	for _, key in ipairs(self.Keys) do
		if self.Mounted[key] ~= nil then
			table.insert(mountedKeys, key)
		elseif self.MissingKeys[key] then
			table.insert(missingKeys, key)
		elseif self.UnmountedKeys[key] then
			table.insert(unmountedKeys, key)
		end
	end
	local signature = table.concat(mountedKeys, ",") .. "|" .. table.concat(missingKeys, ",") .. "|" .. table.concat(unmountedKeys, ",")
	if signature == self.LastPublish then
		return
	end
	self.LastPublish = signature
	pcall(function()
		self.Folder:SetAttribute("MountedKeys", table.concat(mountedKeys, ","))
		self.Folder:SetAttribute("MountedCount", #mountedKeys)
		self.Folder:SetAttribute("MissingKeys", table.concat(missingKeys, ","))
		self.Folder:SetAttribute("UnmountedKeys", table.concat(unmountedKeys, ","))
	end)
end

function ShipPropAssemblyController:_rebuild(ship: Model, root: BasePart)
	if self.Folder ~= nil then
		self:_destroyFolder()
	end
	local stale = ship:FindFirstChild(FOLDER_NAME)
	if stale ~= nil then
		stale:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = ship
	self.Folder = folder
	self.Ship = ship
	self.Root = root
	self.MissingKeys = {}
	self.UnmountedKeys = {}
	self.LoggedMissing = {}
	self.LoggedUnmounted = {}
	for _, key in ipairs(self.Keys) do
		self:_mountKey(ship, root, key)
	end
	self:_publish()
end

function ShipPropAssemblyController:_refresh()
	if self.Destroyed then
		return
	end
	local ship, root = self:_findShip()
	if ship == nil or root == nil then
		if self.Folder ~= nil then
			self:_destroyFolder()
		end
		self.Ship = nil
		self.Root = nil
		self:_publish()
		return
	end
	if self.Root == root and self.Folder ~= nil and self.Folder.Parent == ship then
		return
	end
	self:_rebuild(ship, root)
end

function ShipPropAssemblyController:_onHeartbeat(dt: number)
	self.PollAccum += math.clamp(dt, 0, 0.25)
	if self.PollAccum < POLL_INTERVAL then
		return
	end
	self.PollAccum = 0
	local ship, root = self:_findShip()
	if ship == nil or root == nil then
		if self.Folder ~= nil then
			self:_destroyFolder()
		end
		self.Ship = nil
		self.Root = nil
		self:_publish()
		return
	end
	if self.Root ~= root or self.Folder == nil or self.Folder.Parent ~= ship then
		self:_rebuild(ship, root)
		return
	end
	-- Retry keys whose templates or mounts may have arrived after first pass.
	local retried = false
	for _, key in ipairs(self.Keys) do
		if self.Mounted[key] == nil then
			if self:_mountKey(ship, root, key) then
				retried = true
			end
		end
	end
	if retried then
		self:_publish()
	end
end

function ShipPropAssemblyController:GetMountedKeys(): { string }
	local out = {}
	for _, key in ipairs(self.Keys) do
		if self.Mounted[key] ~= nil then
			table.insert(out, key)
		end
	end
	return out
end

function ShipPropAssemblyController:GetMissingKeys(): { string }
	local out = {}
	for _, key in ipairs(self.Keys) do
		if self.MissingKeys[key] then
			table.insert(out, key)
		end
	end
	return out
end

function ShipPropAssemblyController:Destroy()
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
	self:_destroyFolder()
	self.Ship = nil
	self.Root = nil
	self.LastPublish = ""
	pcall(function()
		Workspace:SetAttribute("TT_ShipPropsMounted", 0)
	end)
end

ShipPropAssemblyController.findShip = findShip
ShipPropAssemblyController.loadShipLayout = loadShipLayout

return ShipPropAssemblyController
