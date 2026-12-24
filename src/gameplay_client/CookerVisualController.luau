--!strict
--[[
CookerVisualController - client-only physical galley cooker visual mounted to
the tagged GalleyCooker station marker: dark iron stove body, brass trim,
pan/grate, warm orange PointLight firebox, restrained steam particles only
while Cooking, fish model resting in the pan during Cooking/Ready, and a golden
ready glow when Ready. Decorative parts are anchored, collisionless,
non-queryable, non-touchable and massless; the visual follows the moving ship
station marker without moving or resizing the marker itself. Rebuild/destroy
is marker-driven and duplicate-safe. Publishes local QA attributes on the
PlayerGui: CookerVisualState, CookerVisualReady, CookerVisualFishVisible (plus
CookerVisualMounted).
]]

local CollectionService = game:GetService("CollectionService")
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

local FishPresentation = requireSibling("FishPresentation")

local STATION_ID = "GalleyCooker"
local VISUAL_NAME = "TT_GalleyCookerVisual"
local FISH_NAME = "TT_GalleyCookerFish"
local PAN_TOP_OFFSET = CFrame.new(0, 0.25, 0)
local DEFAULT_COOKER_OFFSET = CFrame.new(0, 0.22, 0) * CFrame.Angles(0, math.rad(18), 0)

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

function CookerVisualController.new(player: Player, playerGui: PlayerGui, deps: any)
	local self = setmetatable({}, CookerVisualController)
	self.Player = player
	self.PlayerGui = playerGui
	self.Deps = if type(deps) == "table" then deps else {}
	self.Marker = nil
	self.VisualModel = nil
	self.FishModel = nil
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
	self.RenderConnection = RunService.RenderStepped:Connect(function(dt)
		self:_onRender(tonumber(dt) or 0)
	end)
	self:_refreshMarker()
	self:_syncState(self:_readState())
	return self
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
	self.FishKey = ""
	self.FishMeta = nil
	self.Steam = nil
	self.ReadyGlow = nil
	self.ReadyLight = nil
	self.FireLight = nil
	self.LastMarkerCF = nil
	self.CurrentState = "Idle"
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
	local door = newPart(model, "FireboxDoor", Vector3.new(0.12, 0.95, 1.15), CFrame.new(1.28, -1.55, 0), PAL.IronDark, Enum.Material.SmoothPlastic)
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
	local steam = Instance.new("ParticleEmitter")
	steam.Name = "Steam"
	steam.Enabled = false
	steam.Texture = "rbxasset://textures/particles/smoke_main.dds"
	steam.Rate = 6
	steam.Lifetime = NumberRange.new(1.1, 1.8)
	steam.Speed = NumberRange.new(0.8, 1.3)
	steam.SpreadAngle = Vector2.new(12, 12)
	steam.EmissionDirection = Enum.NormalId.Top
	steam.Acceleration = Vector3.new(0, 1.1, 0)
	steam.Drag = 0.6
	steam.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.32),
		NumberSequenceKeypoint.new(0.45, 0.62),
		NumberSequenceKeypoint.new(1, 1.05),
	})
	steam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.4, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	steam.Color = ColorSequence.new(PAL.Steam)
	steam.LightEmission = 0
	steam.LightInfluence = 0.4
	steam.ZOffset = 0.1
	steam.Parent = steamAnchor
	self.Steam = steam

	model.Parent = Workspace
	model:PivotTo(marker.CFrame)
	self.VisualModel = model
	self.LastMarkerCF = marker.CFrame
	self.CurrentState = "Idle"
	self:_publish()
end

function CookerVisualController:_refreshMarker()
	local marker = self:_findMarker()
	if marker ~= nil and marker == self.Marker and marker.Parent ~= nil and self.VisualModel ~= nil then
		return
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
	if self.LastMarkerCF == nil or cf ~= self.LastMarkerCF then
		self.LastMarkerCF = cf
		model:PivotTo(cf)
		self:_followFish()
	end
end

function CookerVisualController:_followFish()
	local fish = self.FishModel
	local marker = self.Marker
	if fish == nil or fish.Parent == nil or marker == nil or marker.Parent == nil then
		return
	end
	local meta = self.FishMeta
	local offset = if type(meta) == "table" and typeof(meta.CookerTransform) == "CFrame" then meta.CookerTransform else DEFAULT_COOKER_OFFSET
	fish:PivotTo(marker.CFrame * PAN_TOP_OFFSET * offset)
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
	local stateValue = if self.VisualModel == nil then "NoStation" else self.CurrentState
	local ready = self.VisualModel ~= nil and self.CurrentState == "Ready"
	local fishVisible = self.FishModel ~= nil and self.FishModel.Parent ~= nil
	local signature = string.format("%s|%s|%s", stateValue, tostring(ready), tostring(fishVisible))
	if signature == self.LastPublish then
		return
	end
	self.LastPublish = signature
	self.PlayerGui:SetAttribute("CookerVisualState", stateValue)
	self.PlayerGui:SetAttribute("CookerVisualReady", ready)
	self.PlayerGui:SetAttribute("CookerVisualFishVisible", fishVisible)
	self.PlayerGui:SetAttribute("CookerVisualMounted", self.VisualModel ~= nil)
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
	self.LastPublish = ""
	self:_publish()
end

return CookerVisualController
