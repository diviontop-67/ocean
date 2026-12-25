--!strict
--[[
ShipPropRigController - client-only decorative rigging for the uploaded ship
props that need motion:
  Ship_HelmWheel_A  wheel spins around its axle, servoed to the actual helm
                    rudder telemetry (PlayerGui.ShipHelmRudder while the local
                    player holds the helm, else ShipRoot TT_HelmRudder /
                    Workspace.PoolDebug.ShipRudder).
  Ship_RepairBox_A  lid opens while an active repair state is reported on the
                    ShipRoot / PlayerGui / injected Deps.IsRepairing getter
                    (only when the model exposes a Lid/Root part).
  Ship_NavTable_A   compass needle tracks ShipRoot/PoolDebug ShipHeading when
                    the model exposes a Needle/CompassNeedle part.

Motion is applied with a Motor6D (base -> moving part, driven only through C0)
or an anchored local transform when the whole model is the moving element.
Nothing here reads or writes gameplay state; it is a pure follower of server
telemetry and cleans up every instance it creates on Destroy. Pure math
helpers (rudderToWheelTarget, computeWheelAngle, computeLidAngle,
needleAngleForHeading, computeNeedleAngle, servoAngle, wrapAngle) are exported
for Lune tests.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ShipPropRigController = {}
ShipPropRigController.__index = ShipPropRigController

local FOLDER_NAME = "TT_ShipRigVisuals"
local POLL_INTERVAL = 1.0
local RIG_KEYS = { "Ship_HelmWheel_A", "Ship_RepairBox_A", "Ship_NavTable_A" }

local DEFAULT_MAX_WHEEL_ANGLE = math.rad(135)
local DEFAULT_WHEEL_RATE = math.rad(420) -- rad/s toward target
local DEFAULT_LID_OPEN_ANGLE = math.rad(-75)
local DEFAULT_LID_RATE = math.rad(300)
local DEFAULT_NEEDLE_RATE = math.rad(540)

local WHEEL_PART_NAMES = { "Wheel", "HelmWheel", "WheelPivot", "WheelRoot", "WheelHub", "HelmWheelPivot" }
local LID_PART_NAMES = { "Lid", "RepairBoxLid", "Cover", "HatchLid", "LidPivot", "Door", "Root" }
local NEEDLE_PART_NAMES = { "CompassNeedle", "Needle", "CompassNeedlePivot", "NeedlePivot", "Compass" }
local BASE_PART_NAMES = { "Base", "Pedestal", "Stand", "Mount", "Body", "Box", "Table", "Frame" }

ShipPropRigController.DefaultWheelAngle = DEFAULT_MAX_WHEEL_ANGLE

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

-- Pure math -------------------------------------------------------------------

local function safeNumber(value: any): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return 0
	end
	return value
end

local function wrapAngle(angle: number): number
	local value = safeNumber(angle)
	value = (value + math.pi) % (2 * math.pi) - math.pi
	if value <= -math.pi then
		value += 2 * math.pi
	end
	return value
end

local function servoAngle(current: any, target: any, dt: any, maxRate: any): number
	local cur = safeNumber(current)
	local tgt = safeNumber(target)
	local step = math.max(0, safeNumber(dt)) * math.max(0, safeNumber(maxRate))
	local delta = tgt - cur
	if math.abs(delta) <= step then
		return tgt
	end
	return cur + (if delta > 0 then step else -step)
end

local function axisCFrame(axis: string, angle: number): CFrame
	local a = safeNumber(angle)
	if axis == "X" then
		return CFrame.Angles(a, 0, 0)
	elseif axis == "Y" then
		return CFrame.Angles(0, a, 0)
	end
	return CFrame.Angles(0, 0, a)
end

function ShipPropRigController.clampRudder(rudder: any): number
	return math.clamp(safeNumber(rudder), -1, 1)
end

function ShipPropRigController.rudderToWheelTarget(rudder: any, maxAngleRad: any?): number
	local maxRad = math.abs(safeNumber(maxAngleRad or DEFAULT_MAX_WHEEL_ANGLE))
	return ShipPropRigController.clampRudder(rudder) * maxRad
end

-- Rate-limited servo toward a target angle. Non-finite inputs fall back to 0
-- (current/target) or no motion (dt/rate).
function ShipPropRigController.servoAngle(current: any, target: any, dt: any, maxRate: any): number
	return servoAngle(current, target, dt, maxRate)
end

function ShipPropRigController.computeWheelAngle(current: any, rudder: any, dt: any, opts: any?): number
	local config = if type(opts) == "table" then opts else {}
	local maxRad = safeNumber(config.MaxAngleRad or DEFAULT_MAX_WHEEL_ANGLE)
	local rate = math.abs(safeNumber(config.Rate or DEFAULT_WHEEL_RATE))
	return servoAngle(current, ShipPropRigController.rudderToWheelTarget(rudder, maxRad), dt, rate)
end

function ShipPropRigController.computeLidAngle(current: any, active: any, dt: any, opts: any?): number
	local config = if type(opts) == "table" then opts else {}
	local openRad = safeNumber(config.OpenAngleRad or DEFAULT_LID_OPEN_ANGLE)
	local rate = math.abs(safeNumber(config.Rate or DEFAULT_LID_RATE))
	local target = if active == true then openRad else 0
	return servoAngle(current, target, dt, rate)
end

-- Compass needle local yaw for a heading in degrees (0 = facing world north,
-- which is ship-local -Z at rest; needle local forward assumed -Z).
function ShipPropRigController.needleAngleForHeading(headingDeg: any): number
	return wrapAngle(math.rad(safeNumber(headingDeg)))
end

function ShipPropRigController.computeNeedleAngle(current: any, headingDeg: any, dt: any, opts: any?): number
	local config = if type(opts) == "table" then opts else {}
	local rate = math.abs(safeNumber(config.Rate or DEFAULT_NEEDLE_RATE))
	local cur = wrapAngle(safeNumber(current))
	local target = ShipPropRigController.needleAngleForHeading(headingDeg)
	local delta = wrapAngle(target - cur)
	local step = math.max(0, safeNumber(dt)) * rate
	if math.abs(delta) <= step then
		return target
	end
	return wrapAngle(cur + (if delta > 0 then step else -step))
end

ShipPropRigController.wrapAngle = wrapAngle

-- Telemetry readers (read-only, defensive) -----------------------------------

local REPAIR_ATTRS = { "TT_RepairActive", "TT_Repairing", "TT_ActiveRepair", "ShipRepairing", "TT_RepairBoxOpen", "RepairActive" }

function ShipPropRigController.readRudder(root: BasePart?, playerGui: PlayerGui?): number
	if playerGui ~= nil then
		local okAttr, active = pcall(function()
			return playerGui:GetAttribute("ShipHelmActive")
		end)
		if okAttr and active == true then
			local okVal, rudder = pcall(function()
				return playerGui:GetAttribute("ShipHelmRudder")
			end)
			if okVal and type(rudder) == "number" then
				return ShipPropRigController.clampRudder(rudder)
			end
		end
	end
	if root ~= nil then
		for _, name in ipairs({ "TT_HelmRudder", "HelmRudder", "ShipRudder" }) do
			local ok, value = pcall(function()
				return root:GetAttribute(name)
			end)
			if ok and type(value) == "number" then
				return ShipPropRigController.clampRudder(value)
			end
		end
	end
	local poolDebug = Workspace:FindFirstChild("PoolDebug")
	if poolDebug ~= nil then
		local ok, value = pcall(function()
			return poolDebug:GetAttribute("ShipRudder")
		end)
		if ok and type(value) == "number" then
			return ShipPropRigController.clampRudder(value)
		end
	end
	return 0
end

function ShipPropRigController.readHeadingDeg(root: BasePart?, playerGui: PlayerGui?): number?
	local sources = {}
	if root ~= nil then
		table.insert(sources, root)
	end
	local poolDebug = Workspace:FindFirstChild("PoolDebug")
	if poolDebug ~= nil then
		table.insert(sources, poolDebug)
	end
	if playerGui ~= nil then
		table.insert(sources, playerGui)
	end
	for _, source in ipairs(sources) do
		for _, name in ipairs({ "TT_ShipHeading", "ShipHeading" }) do
			local ok, value = pcall(function()
				return source:GetAttribute(name)
			end)
			if ok and type(value) == "number" then
				return value
			end
		end
	end
	return nil
end

function ShipPropRigController.readRepairActive(root: BasePart?, playerGui: PlayerGui?, deps: any?): boolean
	if type(deps) == "table" and type(deps.IsRepairing) == "function" then
		local ok, result = pcall(deps.IsRepairing)
		if ok then
			return result == true
		end
	end
	local sources = {}
	if root ~= nil then
		table.insert(sources, root)
	end
	if playerGui ~= nil then
		table.insert(sources, playerGui)
	end
	local poolDebug = Workspace:FindFirstChild("PoolDebug")
	if poolDebug ~= nil then
		table.insert(sources, poolDebug)
	end
	for _, source in ipairs(sources) do
		for _, name in ipairs(REPAIR_ATTRS) do
			local ok, value = pcall(function()
				return source:GetAttribute(name)
			end)
			if ok and value == true then
				return true
			end
		end
	end
	return false
end

-- Instance helpers ------------------------------------------------------------

local function findPartNamed(root: Instance, names: { string }, exclude: BasePart?): BasePart?
	for _, name in ipairs(names) do
		local found = root:FindFirstChild(name, true)
		if found ~= nil and found:IsA("BasePart") and found ~= exclude then
			return found
		end
	end
	return nil
end

local function destroyJointsTouching(model: Instance, part: BasePart)
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("JointInstance") or desc:IsA("WeldConstraint") then
			local ok, p0, p1 = pcall(function()
				return (desc :: any).Part0, (desc :: any).Part1
			end)
			if ok and (p0 == part or p1 == part) then
				desc:Destroy()
			end
		end
	end
end

function ShipPropRigController.new(player: Player?, playerGui: PlayerGui?, deps: any?)
	local self = setmetatable({}, ShipPropRigController)
	self.Player = player
	self.PlayerGui = playerGui
	self.Deps = if type(deps) == "table" then deps else {}
	self.Ship = nil
	self.Root = nil
	self.Folder = nil
	self.Rigs = {} -- key -> rig state
	self.LoggedMissing = {}
	self.LoggedUnmounted = {}
	self.PollAccum = 0
	self.LastPublish = ""
	self.Destroyed = false
	self.WheelOpts = {
		MaxAngleRad = if type(self.Deps.MaxWheelAngle) == "number" then self.Deps.MaxWheelAngle else DEFAULT_MAX_WHEEL_ANGLE,
		Rate = if type(self.Deps.WheelRate) == "number" then self.Deps.WheelRate else DEFAULT_WHEEL_RATE,
	}
	self.LidOpts = {
		OpenAngleRad = if type(self.Deps.LidOpenAngle) == "number" then self.Deps.LidOpenAngle else DEFAULT_LID_OPEN_ANGLE,
		Rate = if type(self.Deps.LidRate) == "number" then self.Deps.LidRate else DEFAULT_LID_RATE,
	}
	self.NeedleOpts = {
		Rate = if type(self.Deps.NeedleRate) == "number" then self.Deps.NeedleRate else DEFAULT_NEEDLE_RATE,
	}
	if self.Deps.AutoStart ~= false then
		self.Connection = RunService.Heartbeat:Connect(function(dt)
			self:_onHeartbeat(tonumber(dt) or 0)
		end)
		self:_refresh()
	end
	return self
end

function ShipPropRigController:_findShip()
	if type(self.Deps.GetShip) == "function" then
		local ok, model, root = pcall(self.Deps.GetShip)
		if ok and model ~= nil and root ~= nil then
			return model, root
		end
	end
	if Assembly ~= nil and type(Assembly.findShip) == "function" then
		return Assembly.findShip()
	end
	local model = Workspace:FindFirstChild("ExistingShip")
	if model ~= nil and model:IsA("Model") then
		local root = model:FindFirstChild("ShipRoot") or model.PrimaryPart
		if root ~= nil and root:IsA("BasePart") then
			return model, root
		end
		return model, nil
	end
	return nil, nil
end

function ShipPropRigController:_destroyRigs()
	for _, rig in pairs(self.Rigs) do
		if rig.Motor ~= nil then
			pcall(function()
				rig.Motor:Destroy()
			end)
		end
		if rig.Model ~= nil then
			pcall(function()
				rig.Model:Destroy()
			end)
		end
	end
	table.clear(self.Rigs)
	if self.Folder ~= nil then
		pcall(function()
			self.Folder:Destroy()
		end)
		self.Folder = nil
	end
end

function ShipPropRigController:_makeJoint(rig: any, rigType: string, model: Model, rootPart: BasePart)
	local moving: BasePart? = nil
	local axis = "Y"
	if rigType == "HelmWheel" then
		axis = "Z"
		moving = findPartNamed(model, WHEEL_PART_NAMES, rootPart)
	elseif rigType == "RepairBox" then
		axis = "X"
		moving = findPartNamed(model, LID_PART_NAMES, rootPart)
	elseif rigType == "Compass" then
		axis = "Y"
		moving = findPartNamed(model, NEEDLE_PART_NAMES, rootPart)
	end
	if moving ~= nil then
		local base = findPartNamed(model, BASE_PART_NAMES, moving) or rootPart
		if base == moving then
			base = rootPart
		end
		if base ~= moving then
			destroyJointsTouching(model, moving)
			local baseCF = base.CFrame
			local movingCF = moving.CFrame
			local motor = Instance.new("Motor6D")
			motor.Name = "TT_RigMotor"
			motor.Part0 = base
			motor.Part1 = moving
			motor.C0 = baseCF:Inverse() * movingCF
			motor.C1 = CFrame.identity
			motor.Parent = moving
			moving.Anchored = false
			moving.Massless = true
			moving.CanCollide = false
			moving.CanTouch = false
			moving.CanQuery = false
			rig.Mode = "Motor"
			rig.Motor = motor
			rig.BaseC0 = motor.C0
			rig.Axis = axis
			rig.MovingPart = moving
			rig.BasePart = base
			return true
		end
	end
	-- Whole-model fallback is only valid when the model itself is the moving
	-- element (pure wheel model); compass/lid require an exposed sub-part.
	if rigType == "HelmWheel" then
		local weld = rootPart:FindFirstChild("TT_PropWeld")
		if weld ~= nil then
			weld:Destroy()
		end
		for _, desc in ipairs(model:GetDescendants()) do
			if desc:IsA("BasePart") then
				desc.Anchored = true
				desc.Massless = true
				desc.CanCollide = false
				desc.CanTouch = false
				desc.CanQuery = false
			end
		end
		rig.Mode = "Local"
		rig.Axis = "Z"
		rig.Motor = nil
		rig.PivotBase = model:GetPivot()
		rig.ModelRef = model
		return true
	end
	rig.Mode = "None"
	return false
end

function ShipPropRigController:_mountRig(ship: Model, root: BasePart, key: string, folder: Folder, layout: any?): boolean
	local resolution: any = nil
	if Catalog ~= nil then
		resolution = Catalog.resolve(key, ReplicatedStorage)
	end
	if resolution == nil then
		return false
	end
	if not resolution.Present or resolution.Template == nil then
		if not self.LoggedMissing[key] then
			self.LoggedMissing[key] = true
			warn(string.format("[ShipPropRig] missing template %s at %s", key, tostring(resolution.Path or "?")))
		end
		return false
	end
	local mountCF: CFrame? = nil
	if Assembly ~= nil and type(Assembly.resolveMountCFrame) == "function" then
		mountCF = Assembly.resolveMountCFrame(ship, root, resolution, layout)
	end
	if mountCF == nil then
		if not self.LoggedUnmounted[key] then
			self.LoggedUnmounted[key] = true
			warn(string.format("[ShipPropRig] no mount for %s (mount=%s); provide ShipLayout or Mount_%s", key, tostring(resolution.Mount), tostring(resolution.Mount)))
		end
		return false
	end
	local model: Model? = nil
	local rootPart: BasePart? = nil
	if Assembly ~= nil and type(Assembly.mountClone) == "function" then
		model, rootPart = Assembly.mountClone(resolution.Template, folder, root, mountCF)
	else
		local ok, cloned = pcall(function()
			return resolution.Template:Clone()
		end)
		if ok and cloned ~= nil and cloned:IsA("Model") then
			model = cloned
			rootPart = model.PrimaryPart
		end
	end
	if model == nil or rootPart == nil then
		warn(string.format("[ShipPropRig] failed to mount %s from %s", key, tostring(resolution.Path)))
		return false
	end
	model.Name = "RigProp_" .. key
	model.PrimaryPart = rootPart
	model:SetAttribute("ShipPropKey", key)
	local rig: any = {
		Key = key,
		RigType = resolution.Rig,
		Model = model,
		RootPart = rootPart,
		Angle = 0,
		Mode = "None",
		Resolution = resolution,
	}
	if not self:_makeJoint(rig, resolution.Rig, model, rootPart) then
		if resolution.Rig ~= "Compass" then
			warn(string.format("[ShipPropRig] %s exposes no movable part; rig idle", key))
		end
	end
	self.Rigs[key] = rig
	return true
end

function ShipPropRigController:_rebuild(ship: Model, root: BasePart)
	self:_destroyRigs()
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
	self.LoggedMissing = {}
	self.LoggedUnmounted = {}
	local layout = self.Deps.Layout
	if layout == nil and Assembly ~= nil and type(Assembly.loadShipLayout) == "function" then
		layout = Assembly.loadShipLayout()
	end
	for _, key in ipairs(RIG_KEYS) do
		self:_mountRig(ship, root, key, folder, layout)
	end
	self:_publish(true)
end

function ShipPropRigController:_refresh()
	if self.Destroyed then
		return
	end
	local ship, root = self:_findShip()
	if ship == nil or root == nil then
		if self.Folder ~= nil then
			self:_destroyRigs()
		end
		self.Ship = nil
		self.Root = nil
		self:_publish(true)
		return
	end
	if self.Root == root and self.Folder ~= nil and self.Folder.Parent == ship then
		return
	end
	self:_rebuild(ship, root)
end

function ShipPropRigController:_applyAngle(rig: any)
	if rig == nil then
		return
	end
	if rig.Mode == "Motor" and rig.Motor ~= nil and rig.BaseC0 ~= nil then
		rig.Motor.C0 = rig.BaseC0 * axisCFrame(rig.Axis, rig.Angle)
	elseif rig.Mode == "Local" and rig.Model ~= nil and rig.PivotBase ~= nil then
		rig.Model:PivotTo(rig.PivotBase * axisCFrame(rig.Axis, rig.Angle))
	end
end

function ShipPropRigController:_publish(force: boolean?)
	if self.PlayerGui == nil then
		return
	end
	local helm = self.Rigs.Ship_HelmWheel_A
	local repair = self.Rigs.Ship_RepairBox_A
	local nav = self.Rigs.Ship_NavTable_A
	local helmAngle = if helm ~= nil and helm.Mode ~= "None" then helm.Angle else nil
	local lidOpen = if repair ~= nil and repair.Mode ~= "None" then math.abs(repair.Angle) > 0.05 else nil
	local compassAngle = if nav ~= nil and nav.Mode ~= "None" then nav.Angle else nil
	local count = 0
	for _, rig in pairs(self.Rigs) do
		if rig.Mode ~= "None" then
			count += 1
		end
	end
	local signature = string.format("%s|%s|%s|%d", tostring(helmAngle and math.floor(helmAngle * 100) / 100), tostring(lidOpen), tostring(compassAngle and math.floor(compassAngle * 100) / 100), count)
	if not force and signature == self.LastPublish then
		return
	end
	self.LastPublish = signature
	pcall(function()
		self.PlayerGui:SetAttribute("ShipRigMounted", count)
		self.PlayerGui:SetAttribute("ShipRigHelmAngle", helmAngle)
		self.PlayerGui:SetAttribute("ShipRigLidOpen", lidOpen == true)
		self.PlayerGui:SetAttribute("ShipRigCompassAngle", compassAngle)
	end)
end

function ShipPropRigController:_stepRigging(dt: number)
	local root = self.Root
	if root == nil then
		return
	end
	local helm = self.Rigs.Ship_HelmWheel_A
	if helm ~= nil and helm.Mode ~= "None" then
		local rudder = ShipPropRigController.readRudder(root, self.PlayerGui)
		helm.Angle = ShipPropRigController.computeWheelAngle(helm.Angle, rudder, dt, self.WheelOpts)
		self:_applyAngle(helm)
	end
	local repair = self.Rigs.Ship_RepairBox_A
	if repair ~= nil and repair.Mode ~= "None" then
		local active = ShipPropRigController.readRepairActive(root, self.PlayerGui, self.Deps)
		repair.Angle = ShipPropRigController.computeLidAngle(repair.Angle, active, dt, self.LidOpts)
		self:_applyAngle(repair)
	end
	local nav = self.Rigs.Ship_NavTable_A
	if nav ~= nil and nav.Mode ~= "None" then
		local heading = ShipPropRigController.readHeadingDeg(root, self.PlayerGui)
		if heading ~= nil then
			nav.Angle = ShipPropRigController.computeNeedleAngle(nav.Angle, heading, dt, self.NeedleOpts)
			self:_applyAngle(nav)
		end
	end
	self:_publish(false)
end

function ShipPropRigController:_onHeartbeat(dt: number)
	local step = math.clamp(dt, 0, 0.25)
	self.PollAccum += step
	if self.PollAccum >= POLL_INTERVAL then
		self.PollAccum = 0
		local ship, root = self:_findShip()
		if ship == nil or root == nil then
			if self.Folder ~= nil then
				self:_destroyRigs()
			end
			self.Ship = nil
			self.Root = nil
			self:_publish(true)
			return
		end
		if self.Root ~= root or self.Folder == nil or self.Folder.Parent ~= ship then
			self:_rebuild(ship, root)
		else
			local layout = self.Deps.Layout
			if layout == nil and Assembly ~= nil and type(Assembly.loadShipLayout) == "function" then
				layout = Assembly.loadShipLayout()
			end
			for _, key in ipairs(RIG_KEYS) do
				if self.Rigs[key] == nil then
					self:_mountRig(ship, root, key, self.Folder, layout)
				end
			end
		end
	end
	self:_stepRigging(step)
end

function ShipPropRigController:GetRigKeys(): { string }
	local out = {}
	for _, key in ipairs(RIG_KEYS) do
		if self.Rigs[key] ~= nil then
			table.insert(out, key)
		end
	end
	return out
end

function ShipPropRigController:Destroy()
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
	self:_destroyRigs()
	self.Ship = nil
	self.Root = nil
	self.LastPublish = ""
	if self.PlayerGui ~= nil then
		pcall(function()
			self.PlayerGui:SetAttribute("ShipRigMounted", 0)
			self.PlayerGui:SetAttribute("ShipRigHelmAngle", nil)
			self.PlayerGui:SetAttribute("ShipRigLidOpen", false)
			self.PlayerGui:SetAttribute("ShipRigCompassAngle", nil)
		end)
	end
end

return ShipPropRigController
