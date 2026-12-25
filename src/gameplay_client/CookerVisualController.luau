--!strict
--[[
CookerVisualController - client-only physical galley cooker visual mounted to
the tagged GalleyCooker station marker. When the uploaded ship prop model
ReplicatedStorage.TempestTideAssets.ShipProps.Ship_Cooker_A (or alias Cooker)
exists it is cloned once, welded to ExistingShip.ShipRoot at the ShipLayout
cooker mount / GalleyCooker station and used as the visual. Only when that
template is missing does the controller fall back to the original procedural
iron stove; the fallback is reported honestly via PlayerGui attributes
(CookerModelMissing / CookerAssetReady / CookerVisualSource) and is never
presented as an uploaded asset.

Either visual keeps the same state treatment: warm orange PointLight firebox,
restrained steam particles only while Cooking, fish model resting on the pan
during Cooking/Ready, and a golden ready glow/light when Ready. Decorative
parts are anchored or welded, collisionless, non-queryable, non-touchable and
massless; the visual follows the moving ship station marker without moving or
resizing the marker itself. Rebuild/destroy is marker-driven and
duplicate-safe. Publishes local QA attributes on the PlayerGui:
CookerVisualState, CookerVisualReady, CookerVisualFishVisible,
CookerVisualMounted, CookerVisualSource, CookerModelMissing,
CookerAssetReady.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CookerVisualController = {}
CookerVisualController.__index = CookerVisualController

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

local FishPresentation = requireSibling("FishPresentation")
local ShipAssetCatalog = requireShared("ShipAssetCatalog")
local ShipPropAssemblyController = requireSibling("ShipPropAssemblyController")

local STATION_ID = "GalleyCooker"
local VISUAL_NAME = "TT_GalleyCookerVisual"
local FISH_NAME = "TT_GalleyCookerFish"
local PAN_TOP_OFFSET = CFrame.new(0, 0.25, 0)
local DEFAULT_COOKER_OFFSET = CFrame.new(0, 0.22, 0) * CFrame.Angles(0, math.rad(18), 0)
-- Station markers sit ~2.6 studs above the deck (ShipStationService); prop
-- template origins sit at their base, so templates drop onto the deck.
local TEMPLATE_MARKER_OFFSET = CFrame.new(0, -2.4, 0)
local TEMPLATE_FISH_OFFSET = CFrame.new(0, 0.15, 0)
local FISH_MOUNT_NAMES = { "FishMount", "Pan", "CookTop", "StoveTop", "Grate", "CookSurface" }
local FIRE_NAMES = { "FireboxLight", "FireLight", "Firebox", "Hearth", "FireAnchor" }
local READY_GLOW_NAMES = { "ReadyGlow", "ReadyGlowPlate", "GlowPlate" }
local READY_LIGHT_NAMES = { "ReadyLight" }
local STEAM_NAMES = { "Steam", "CookerSteam" }
local STEAM_MOUNT_NAMES = { "SteamAnchor", "SteamMount", "Steam" }

local PAL = {
	Iron = Color3.fromRGB(40, 37, 35),
	IronDark = Color3.fromRGB(26, 24, 23),
	IronLight = Color3.fromRGB(56, 51, 47),
	Brass = Color3.fromRGB(201, 158, 82),
	BrassDark = Color3.fromRGB(154, 112, 47),
	Fire = Color3.fromRGB(255, 138, 52),
	Ember = Color3.fromRGB(255, 108, 36),
	Gold = Color3.fromRGB(255, 204, 108),
	Pan = Color3.fromRGB(58, 54, 50),
	Grate = Color3.fromRGB(78, 71, 64),
	Steam = Color3.fromRGB(232, 226, 214),
}

local function newPart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, transparency: number?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Transparency = transparency or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function findDescendantNamed(root: Instance, names: { string }): Instance?
	for _, name in ipairs(names) do
		local found = root:FindFirstChild(name, true)
		if found ~= nil then
			return found
		end
	end
	return nil
end

local function findPartNamed(root: Instance, names: { string }): BasePart?
	for _, name in ipairs(names) do
		local found = root:FindFirstChild(name, true)
		if found ~= nil and found:IsA("BasePart") then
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
	return nil
end

function CookerVisualController.new(player: Player, playerGui: PlayerGui, deps: any)
	local self = setmetatable({}, CookerVisualController)
	self.Player = player
	self.PlayerGui = playerGui
	self.Deps = if type(deps) == "table" then deps else {}
	self.Marker = nil
	self.VisualModel = nil
	self.VisualSource = "None" -- "None" | "Template" | "Procedural"
	self.TemplateResolution = nil
	self.TemplatePresent = false
	self.TemplateWelded = false
	self.TemplateOffset = if typeof(self.Deps.CookerTemplateOffset) == "CFrame" then self.Deps.CookerTemplateOffset else TEMPLATE_MARKER_OFFSET
	self.Layout = self.Deps.Layout or (if ShipPropAssemblyController ~= nil and type(ShipPropAssemblyController.loadShipLayout) == "function" then ShipPropAssemblyController.loadShipLayout() else nil)
	self.FishModel = nil
	self.FishAnchor = nil
	self.FishKey = ""
	self.FishMeta = nil
	self.Steam = nil
	self.ReadyGlow = nil
	self.ReadyLight = nil
	self.FireLight = nil
	self.LastMarkerCF = nil
	self.PollAccum = 0.5
	self.Clock = 0
	self.CurrentState = "Idle"
	self.LastPublish = ""
	self.LoggedFallback = false
	self.RenderConnection = RunService.RenderStepped:Connect(function(dt)
		self:_onRender(tonumber(dt) or 0)
	end)
	self:_refreshMarker()
	self:_syncState(self:_readState())
	return self
end

function CookerVisualController:_resolveTemplate(): any?
	if ShipAssetCatalog == nil then
		return nil
	end
	local ok, res = pcall(function()
		return ShipAssetCatalog.resolve("Ship_Cooker_A", ReplicatedStorage)
	end)
	if ok then
		return res
	end
	return nil
end

function CookerVisualController:_findMarker(): BasePart?
	for _, inst in ipairs(CollectionService:GetTagged("TT_Station")) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(Workspace) then
			local stationId = inst:GetAttribute("StationId")
			if stationId == STATION_ID or (stationId == nil and inst:GetAttribute("StationType") == "Cooker") then
				return inst
			end
		end
	end
	for _, inst in ipairs(CollectionService:GetTagged(STATION_ID)) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(Workspace) then
			return inst
		end
	end
	return nil
end

function CookerVisualController:_readState(): any?
	local getter = self.Deps.GetCookingState
	if type(getter) == "function" then
		local ok, result = pcall(getter)
		if ok and type(result) == "table" then
			return result
		end
	end
	return nil
end

function CookerVisualController:_destroyVisual()
	if self.FishModel ~= nil then
		self.FishModel:Destroy()
		self.FishModel = nil
	end
	if self.VisualModel ~= nil then
		self.VisualModel:Destroy()
		self.VisualModel = nil
	end
	self.VisualSource = "None"
	self.TemplateWelded = false
	self.FishAnchor = nil
	self.FishKey = ""
	self.FishMeta = nil
	self.Steam = nil
	self.ReadyGlow = nil
	self.ReadyLight = nil
	self.FireLight = nil
	self.LastMarkerCF = nil
	self.CurrentState = "Idle"
end

function CookerVisualController:_configureSteam(emitter: ParticleEmitter)
	emitter.Enabled = false
	emitter.Rate = 6
	emitter.Lifetime = NumberRange.new(1.1, 1.8)
	emitter.Speed = NumberRange.new(0.8, 1.3)
	emitter.SpreadAngle = Vector2.new(12, 12)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Acceleration = Vector3.new(0, 1.1, 0)
	emitter.Drag = 0.6
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.32),
		NumberSequenceKeypoint.new(0.45, 0.62),
		NumberSequenceKeypoint.new(1, 1.05),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.4, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Color = ColorSequence.new(PAL.Steam)
	emitter.LightEmission = 0
	emitter.LightInfluence = 0.4
	emitter.ZOffset = 0.1
end

function CookerVisualController:_createSteam(parent: Instance)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Steam"
	self:_configureSteam(emitter)
	emitter.Parent = parent
	self.Steam = emitter
end

function CookerVisualController:_buildTemplateVisual(marker: BasePart, resolution: any): boolean
	if resolution == nil or resolution.Template == nil then
		return false
	end
	local ship = marker:FindFirstAncestorOfClass("Model")
	local shipRoot: BasePart? = nil
	if ship ~= nil then
		local candidate = ship:FindFirstChild("ShipRoot") or ship.PrimaryPart
		if candidate ~= nil and candidate:IsA("BasePart") then
			shipRoot = candidate
		end
	end
	local parent: Instance = if ship ~= nil then ship else Workspace
	local mountCF = marker.CFrame * self.TemplateOffset
	if ShipPropAssemblyController ~= nil and type(ShipPropAssemblyController.resolveMountCFrame) == "function" and shipRoot ~= nil then
		local resolvedCF = ShipPropAssemblyController.resolveMountCFrame(ship :: any, shipRoot, resolution, self.Layout)
		if resolvedCF ~= nil then
			mountCF = resolvedCF
		end
	end

	local model: Model? = nil
	local rootPart: BasePart? = nil
	local welded = false
	if ShipPropAssemblyController ~= nil and type(ShipPropAssemblyController.mountClone) == "function" then
		model, rootPart = ShipPropAssemblyController.mountClone(resolution.Template, parent, shipRoot, mountCF)
		welded = shipRoot ~= nil and model ~= nil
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
					model.Parent = parent
					model:PivotTo(mountCF)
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
			end
		end
	end
	if model == nil or rootPart == nil then
		warn(string.format("[CookerVisual] failed to clone cooker template from %s; using procedural fallback", tostring(resolution.Path)))
		return false
	end
	model.Name = VISUAL_NAME
	model.PrimaryPart = rootPart
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CanQuery = false
			desc.Massless = true
		end
	end
	self.VisualModel = model
	self.VisualSource = "Template"
	self.TemplateWelded = welded
	self.LastMarkerCF = marker.CFrame
	self.CurrentState = "Idle"

	-- Firebox light: reuse a template PointLight if present, else attach one.
	local existingFireLight = findDescendantNamed(model, FIRE_NAMES)
	if existingFireLight ~= nil and existingFireLight:IsA("PointLight") then
		self.FireLight = existingFireLight
	else
		local firePart = if existingFireLight ~= nil and existingFireLight:IsA("BasePart")
			then existingFireLight
			else (findPartNamed(model, { "Firebox", "Hearth", "Fire" }) or rootPart)
		local fireLight = Instance.new("PointLight")
		fireLight.Name = "TT_CookerFireLight"
		fireLight.Color = PAL.Fire
		fireLight.Brightness = 2.0
		fireLight.Range = 10
		fireLight.Shadows = false
		fireLight.Enabled = true
		fireLight.Parent = firePart
		self.FireLight = fireLight
	end

	-- Ready glow + light.
	local readyGlowPart = findPartNamed(model, READY_GLOW_NAMES)
	self.ReadyGlow = readyGlowPart
	local existingReadyLight = findDescendantNamed(model, READY_LIGHT_NAMES)
	if existingReadyLight ~= nil and existingReadyLight:IsA("PointLight") then
		self.ReadyLight = existingReadyLight
		self.ReadyLight.Enabled = false
	else
		local panPart = findPartNamed(model, FISH_MOUNT_NAMES) or rootPart
		local readyLight = Instance.new("PointLight")
		readyLight.Name = "TT_CookerReadyLight"
		readyLight.Color = PAL.Gold
		readyLight.Brightness = 2.2
		readyLight.Range = 9
		readyLight.Shadows = false
		readyLight.Enabled = false
		readyLight.Parent = panPart
		self.ReadyLight = readyLight
	end

	-- Steam emitter: reuse a template Steam emitter if it exposes one.
	local existingSteam = findDescendantNamed(model, STEAM_NAMES)
	if existingSteam ~= nil and existingSteam:IsA("ParticleEmitter") then
		self:_configureSteam(existingSteam)
		self.Steam = existingSteam
	else
		local steamMount = findPartNamed(model, STEAM_MOUNT_NAMES) or findPartNamed(model, FISH_MOUNT_NAMES) or rootPart
		local attachment = Instance.new("Attachment")
		attachment.Name = "TT_CookerSteamMount"
		attachment.Position = Vector3.new(0, 0.6, 0)
		attachment.Parent = steamMount
		self:_createSteam(attachment)
	end

	-- Fish placement anchor.
	local fishMount = findDescendantNamed(model, FISH_MOUNT_NAMES)
	if fishMount ~= nil and (fishMount:IsA("BasePart") or fishMount:IsA("Attachment")) then
		self.FishAnchor = fishMount
	else
		self.FishAnchor = rootPart
	end

	self:_publish()
	return true
end

function CookerVisualController:_buildProceduralVisual(marker: BasePart)
	local model = Instance.new("Model")
	model.Name = VISUAL_NAME
	local root = newPart(model, "Root", Vector3.new(0.2, 0.2, 0.2), CFrame.new(0, 0, 0), PAL.Iron, Enum.Material.SmoothPlastic, 1)
	model.PrimaryPart = root

	-- Stove body / top (local space: +X starboard, +Y up, -Z ship forward).
	newPart(model, "StoveBody", Vector3.new(2.6, 2.4, 1.9), CFrame.new(0, -1.35, 0), PAL.Iron, Enum.Material.Metal)
	newPart(model, "StoveTop", Vector3.new(2.8, 0.18, 2.1), CFrame.new(0, -0.06, 0), PAL.IronLight, Enum.Material.Metal)
	newPart(model, "BrassBandTop", Vector3.new(2.66, 0.13, 1.96), CFrame.new(0, -0.5, 0), PAL.Brass, Enum.Material.SmoothPlastic)
	newPart(model, "BrassBandBase", Vector3.new(2.7, 0.14, 2.0), CFrame.new(0, -2.36, 0), PAL.BrassDark, Enum.Material.SmoothPlastic)

	-- Firebox door on the +X face (faces the deck center from the port galley).
	newPart(model, "FireboxDoor", Vector3.new(0.12, 0.95, 1.15), CFrame.new(1.28, -1.55, 0), PAL.IronDark, Enum.Material.SmoothPlastic)
	newPart(model, "FireboxFrameTop", Vector3.new(0.15, 0.12, 1.3), CFrame.new(1.31, -1.02, 0), PAL.Brass, Enum.Material.SmoothPlastic)
	newPart(model, "FireboxFrameBottom", Vector3.new(0.15, 0.12, 1.3), CFrame.new(1.31, -2.08, 0), PAL.Brass, Enum.Material.SmoothPlastic)
	newPart(model, "FireboxFrameA", Vector3.new(0.15, 0.94, 0.12), CFrame.new(1.31, -1.55, 0.59), PAL.Brass, Enum.Material.SmoothPlastic)
	newPart(model, "FireboxFrameB", Vector3.new(0.15, 0.94, 0.12), CFrame.new(1.31, -1.55, -0.59), PAL.Brass, Enum.Material.SmoothPlastic)
	for i = -1, 1 do
		newPart(model, "EmberSlot" .. tostring(i + 2), Vector3.new(0.06, 0.09, 0.68), CFrame.new(1.35, -1.55 + i * 0.22, 0), PAL.Ember, Enum.Material.Neon)
	end
	local fireAnchor = newPart(model, "FireLightAnchor", Vector3.new(0.12, 0.12, 0.12), CFrame.new(1.62, -1.5, 0), PAL.Fire, Enum.Material.SmoothPlastic, 1)
	local fireLight = Instance.new("PointLight")
	fireLight.Name = "FireboxLight"
	fireLight.Color = PAL.Fire
	fireLight.Brightness = 2.0
	fireLight.Range = 10
	fireLight.Shadows = false
	fireLight.Enabled = true
	fireLight.Parent = fireAnchor
	self.FireLight = fireLight

	-- Pan and grate on top of the stove.
	newPart(model, "Pan", Vector3.new(1.8, 0.16, 1.2), CFrame.new(0, 0.10, 0), PAL.Pan, Enum.Material.Metal)
	newPart(model, "PanRim", Vector3.new(1.92, 0.08, 1.32), CFrame.new(0, 0.17, 0), PAL.BrassDark, Enum.Material.SmoothPlastic)
	for i = 0, 3 do
		newPart(model, "Grate" .. tostring(i + 1), Vector3.new(0.08, 0.05, 1.16), CFrame.new((i - 1.5) * 0.4, 0.205, 0), PAL.Grate, Enum.Material.Metal)
	end
	newPart(model, "Chimney", Vector3.new(0.34, 1.0, 0.34), CFrame.new(-0.95, 0.45, -0.68), PAL.Iron, Enum.Material.Metal)
	newPart(model, "ChimneyCap", Vector3.new(0.44, 0.1, 0.44), CFrame.new(-0.95, 0.98, -0.68), PAL.Brass, Enum.Material.SmoothPlastic)

	-- Golden ready glow plate + light (toggled while Ready).
	local readyGlow = newPart(model, "ReadyGlow", Vector3.new(2.2, 0.05, 1.6), CFrame.new(0, 0.31, 0), PAL.Gold, Enum.Material.Neon, 1)
	self.ReadyGlow = readyGlow
	local panPart = model:FindFirstChild("Pan")
	local readyLight = Instance.new("PointLight")
	readyLight.Name = "ReadyLight"
	readyLight.Color = PAL.Gold
	readyLight.Brightness = 2.2
	readyLight.Range = 9
	readyLight.Shadows = false
	readyLight.Enabled = false
	if panPart ~= nil and panPart:IsA("BasePart") then
		readyLight.Parent = panPart
	else
		readyLight.Parent = root
	end
	self.ReadyLight = readyLight

	-- Restrained steam emitter over the pan, enabled only while Cooking.
	local steamAnchor = newPart(model, "SteamAnchor", Vector3.new(0.12, 0.12, 0.12), CFrame.new(0, 0.38, 0), PAL.Steam, Enum.Material.SmoothPlastic, 1)
	self:_createSteam(steamAnchor)
	self.FishAnchor = panPart

	model.Parent = Workspace
	model:PivotTo(marker.CFrame)
	self.VisualModel = model
	self.VisualSource = "Procedural"
	self.TemplateWelded = false
	self.LastMarkerCF = marker.CFrame
	self.CurrentState = "Idle"
	self:_publish()
end

function CookerVisualController:_buildVisual(marker: BasePart)
	local staleVisual = Workspace:FindFirstChild(VISUAL_NAME)
	if staleVisual ~= nil then
		staleVisual:Destroy()
	end
	local staleFish = Workspace:FindFirstChild(FISH_NAME)
	if staleFish ~= nil then
		staleFish:Destroy()
	end
	local markerShip = marker:FindFirstAncestorOfClass("Model")
	if markerShip ~= nil then
		local staleInShip = markerShip:FindFirstChild(VISUAL_NAME)
		if staleInShip ~= nil then
			staleInShip:Destroy()
		end
	end
	local resolution = self:_resolveTemplate()
	self.TemplateResolution = resolution
	self.TemplatePresent = resolution ~= nil and resolution.Present == true
	if self.TemplatePresent then
		local ok, built = pcall(function()
			return self:_buildTemplateVisual(marker, resolution)
		end)
		if ok and built then
			self.LoggedFallback = false
			return
		end
		warn(string.format("[CookerVisual] template mount failed (%s); using procedural fallback", tostring(resolution.Path)))
	end
	if not self.LoggedFallback then
		self.LoggedFallback = true
		if resolution ~= nil then
			warn(string.format("[CookerVisual] missing cooker model at %s; procedural fallback active", tostring(resolution.Path)))
		end
	end
	self:_buildProceduralVisual(marker)
end

function CookerVisualController:_refreshMarker()
	local marker = self:_findMarker()
	if marker ~= nil and marker == self.Marker and marker.Parent ~= nil and self.VisualModel ~= nil then
		if self.VisualSource == "Template" then
			return
		end
		local resolution = self:_resolveTemplate()
		if resolution == nil or not resolution.Present then
			return
		end
	end
	self:_destroyVisual()
	self.Marker = marker
	if marker ~= nil then
		self:_buildVisual(marker)
	else
		self:_publish()
	end
end

function CookerVisualController:_follow()
	local marker = self.Marker
	local model = self.VisualModel
	if marker == nil or model == nil or marker.Parent == nil then
		return
	end
	local cf = marker.CFrame
	if self.VisualSource == "Template" then
		if not self.TemplateWelded and (self.LastMarkerCF == nil or cf ~= self.LastMarkerCF) then
			model:PivotTo(cf * self.TemplateOffset)
		end
		self.LastMarkerCF = cf
		self:_followFish()
		return
	end
	if self.LastMarkerCF == nil or cf ~= self.LastMarkerCF then
		self.LastMarkerCF = cf
		model:PivotTo(cf)
		self:_followFish()
	end
end

function CookerVisualController:_fishBaseCFrame(): CFrame?
	local anchor = self.FishAnchor
	if anchor ~= nil and anchor.Parent ~= nil then
		if anchor:IsA("Attachment") then
			return anchor.WorldCFrame * TEMPLATE_FISH_OFFSET
		elseif anchor:IsA("BasePart") then
			return anchor.CFrame * TEMPLATE_FISH_OFFSET
		end
	end
	local marker = self.Marker
	if marker ~= nil and marker.Parent ~= nil then
		return marker.CFrame * PAN_TOP_OFFSET
	end
	return nil
end

function CookerVisualController:_followFish()
	local fish = self.FishModel
	if fish == nil or fish.Parent == nil then
		return
	end
	local base = self:_fishBaseCFrame()
	if base == nil then
		return
	end
	local meta = self.FishMeta
	local offset = if type(meta) == "table" and typeof(meta.CookerTransform) == "CFrame" then meta.CookerTransform else DEFAULT_COOKER_OFFSET
	fish:PivotTo(base * offset)
end

function CookerVisualController:_rebuildFish(active: any, speciesId: string, weight: number?, key: string)
	if self.FishModel ~= nil then
		self.FishModel:Destroy()
		self.FishModel = nil
	end
	self.FishKey = key
	self.FishMeta = nil
	if FishPresentation == nil then
		return
	end
	local ok, model = pcall(function()
		return FishPresentation.createFishModel(speciesId, {
			WeightKg = weight,
			Parent = Workspace,
		})
	end)
	if not ok or model == nil then
		return
	end
	model.Name = FISH_NAME
	self.FishModel = model
	self.FishMeta = FishPresentation.getMetadata(speciesId)
	self:_followFish()
end

function CookerVisualController:_syncState(cooking: any?)
	local state = "Idle"
	local active: any = nil
	if type(cooking) == "table" then
		local rawState = tostring(cooking.State or "Idle")
		if rawState == "Cooking" or rawState == "Ready" then
			state = rawState
			active = cooking
		end
	end
	self.CurrentState = state
	if active ~= nil and self.VisualModel ~= nil then
		local speciesId = tostring(active.SpeciesId or "Unknown")
		local weight = tonumber(active.WeightKg)
		local key = string.format("%s|%s|%.3f", tostring(active.CookId or ""), speciesId, weight or 0)
		if self.FishModel == nil or self.FishKey ~= key then
			self:_rebuildFish(active, speciesId, weight, key)
		end
		self:_followFish()
	elseif self.FishModel ~= nil then
		self.FishModel:Destroy()
		self.FishModel = nil
		self.FishKey = ""
		self.FishMeta = nil
	end
	local cookingNow = state == "Cooking" and self.VisualModel ~= nil
	if self.Steam ~= nil then
		if cookingNow then
			if not self.Steam.Enabled then
				self.Steam.Enabled = true
			end
		elseif self.Steam.Enabled then
			self.Steam.Enabled = false
			self.Steam:Clear()
		end
	end
	local ready = state == "Ready" and self.VisualModel ~= nil
	if self.ReadyGlow ~= nil then
		local transparency = if ready then 0.35 else 1
		if self.ReadyGlow.Transparency ~= transparency then
			self.ReadyGlow.Transparency = transparency
		end
	end
	if self.ReadyLight ~= nil and self.ReadyLight.Enabled ~= ready then
		self.ReadyLight.Enabled = ready
	end
	self:_publish()
end

function CookerVisualController:_publish()
	if self.PlayerGui == nil then
		return
	end
	local mounted = self.VisualModel ~= nil
	local stateValue = if not mounted then "NoStation" else self.CurrentState
	local ready = mounted and self.CurrentState == "Ready"
	local fishVisible = self.FishModel ~= nil and self.FishModel.Parent ~= nil
	local assetReady = mounted and self.VisualSource == "Template"
	local modelMissing = mounted and self.VisualSource ~= "Template"
	local signature = string.format("%s|%s|%s|%s", stateValue, tostring(ready), tostring(fishVisible), self.VisualSource)
	if signature == self.LastPublish then
		return
	end
	self.LastPublish = signature
	self.PlayerGui:SetAttribute("CookerVisualState", stateValue)
	self.PlayerGui:SetAttribute("CookerVisualReady", ready)
	self.PlayerGui:SetAttribute("CookerVisualFishVisible", fishVisible)
	self.PlayerGui:SetAttribute("CookerVisualMounted", mounted)
	self.PlayerGui:SetAttribute("CookerVisualSource", self.VisualSource)
	self.PlayerGui:SetAttribute("CookerModelMissing", modelMissing)
	self.PlayerGui:SetAttribute("CookerAssetReady", assetReady)
	self.PlayerGui:SetAttribute("CookerVisualAssetReady", assetReady)
end

function CookerVisualController:_onRender(dt: number)
	local step = math.clamp(dt, 0, 0.25)
	self.Clock += step
	self.PollAccum += step
	if self.PollAccum >= 0.5 then
		self.PollAccum = 0
		self:_refreshMarker()
	end
	self:_syncState(self:_readState())
	self:_follow()
	if self.FireLight ~= nil then
		self.FireLight.Brightness = 1.9 + 0.25 * math.sin(self.Clock * 6.0)
	end
end

function CookerVisualController:Destroy()
	if self.RenderConnection ~= nil then
		self.RenderConnection:Disconnect()
		self.RenderConnection = nil
	end
	self:_destroyVisual()
	self.Marker = nil
	self.TemplateResolution = nil
	self.TemplatePresent = false
	self.LastPublish = ""
	self:_publish()
end

return CookerVisualController
