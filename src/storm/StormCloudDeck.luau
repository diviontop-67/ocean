--!nonstrict
--[[
	StormCloudDeck — shared sparse painted CloudCards deck used by BOTH the
	title menu (MenuStormVfx) and gameplay (StormWeather).

	Six camera-facing SurfaceGui/ImageLabel cards using approved high-res V2
	soft storm art (assets/sky_v2 via _asset_ids.json): Tower, Canopy_A,
	Shelf, Scud_A, Anvil. Cards sit in selected sky sectors around the camera's
	horizontal forward direction (title board / -Z gameplay view): open centre,
	zenith, opposite sky and the low moon sector are kept clear.

	No 3D meshes, no skybox cloud images, no low-res StormGrey cloud textures.
	Cards follow the camera position, drift slowly, bob gently, and brighten /
	tint briefly with the lightning cloud-flash envelope. One update call per
	frame; no per-frame instance creation.

	-- World-fixed sky-dome mode options (used by gameplay so turning the camera
	-- reveals different clouds instead of dragging cards with the view):
	--   worldFixed = true, referenceForward = Vector3.new(0,0,-1),
	--   radiusScale = 2.4, sizeScale = 2.4, yScale = 2.4
	-- Title menu keeps the camera-relative mode (defaults: scales 1).

	API:
		local deck = StormCloudDeck.new(parent, { visible = true })
		deck:setVisible(true)
		deck:update(dt, camera)
		deck:setFlash(env)        -- 0..1 cloud-flash envelope
		deck:getCardCount()
		deck:destroy()
]]

local Workspace = game:GetService("Workspace")

local StormCloudDeck = {}
StormCloudDeck.__index = StormCloudDeck
StormCloudDeck.FlashColor = Color3.fromRGB(220, 230, 242)

-- Approved V2 soft storm art (assets/sky_v2, Approved in _asset_ids.json).
local CLOUD_TEXTURES = {
	tower = "rbxassetid://72743609054169", -- StormSkyV2_Tower
	anvil = "rbxassetid://85200644667976", -- StormSkyV2_Anvil
	shelf = "rbxassetid://76429580408721", -- StormSkyV2_Shelf
	canopy = "rbxassetid://79569834969344", -- StormSkyV2_Canopy_A
	canopyB = "rbxassetid://86398411790655", -- StormSkyV2_Canopy_B
	scud = "rbxassetid://81462545643466", -- StormSkyV2_Scud_A
}

-- Offsets are radians around the camera's horizontal forward direction.
-- 11 cards distributed across left/far-left and right flanks at varied
-- depths/scales/opacities (open ~17-degree forward centre gap, open zenith,
-- open opposite sky, low moon sector kept clear: positive low cards stay below
-- ~4 deg elevation or above ~9 deg, and the far-right tower starts past +0.70).
StormCloudDeck.Definitions = {
	-- Original 6 cards (unchanged look/placement).
	{ name = "MenuCloud_TowerLeft", tex = CLOUD_TEXTURES.tower, offset = -0.58, radius = 540, y = 105, w = 210, h = 250, color = Color3.fromRGB(150, 166, 184), alpha = 0.88, drift = 0.0042 },
	{ name = "MenuCloud_CanopyLeft", tex = CLOUD_TEXTURES.canopy, offset = -0.32, radius = 500, y = 135, w = 330, h = 170, color = Color3.fromRGB(142, 158, 176), alpha = 0.90, drift = 0.0028 },
	{ name = "MenuCloud_ShelfLowLeft", tex = CLOUD_TEXTURES.shelf, offset = -0.66, radius = 440, y = 42, w = 430, h = 100, color = Color3.fromRGB(132, 148, 166), alpha = 0.88, drift = 0.0060 },
	{ name = "MenuCloud_ScudLowLeft", tex = CLOUD_TEXTURES.scud, offset = -0.48, radius = 340, y = 56, w = 260, h = 54, color = Color3.fromRGB(138, 154, 172), alpha = 0.82, drift = 0.0105 },
	{ name = "MenuCloud_AnvilRight", tex = CLOUD_TEXTURES.anvil, offset = 0.50, radius = 650, y = 112, w = 420, h = 105, color = Color3.fromRGB(150, 166, 184), alpha = 0.88, drift = 0.0022 },
	{ name = "MenuCloud_TowerFarLeft", tex = CLOUD_TEXTURES.tower, offset = -0.70, radius = 640, y = 115, w = 210, h = 250, color = Color3.fromRGB(136, 152, 170), alpha = 0.82, drift = 0.0038 },
	-- Added presence: right horizon bank, right scud/tower, far-left anvil wisp,
	-- small low-left/front bank. Varied radius/scale/tint for layered depth.
	{ name = "MenuCloud_HorizonRight", tex = CLOUD_TEXTURES.shelf, offset = 0.50, radius = 520, y = 12, w = 320, h = 40, color = Color3.fromRGB(132, 148, 168), alpha = 0.88, drift = 0.0052 },
	{ name = "MenuCloud_ScudRight", tex = CLOUD_TEXTURES.scud, offset = 0.60, radius = 420, y = 68, w = 240, h = 56, color = Color3.fromRGB(140, 156, 174), alpha = 0.84, drift = 0.0095 },
	{ name = "MenuCloud_TowerRight", tex = CLOUD_TEXTURES.tower, offset = 0.68, radius = 590, y = 94, w = 190, h = 220, color = Color3.fromRGB(142, 158, 176), alpha = 0.86, drift = 0.0034 },
	{ name = "MenuCloud_AnvilFarLeft", tex = CLOUD_TEXTURES.anvil, offset = -0.78, radius = 720, y = 146, w = 420, h = 120, color = Color3.fromRGB(140, 156, 174), alpha = 0.82, drift = 0.0024 },
	{ name = "MenuCloud_FrontLowLeft", tex = CLOUD_TEXTURES.canopyB, offset = -0.36, radius = 360, y = 34, w = 170, h = 52, color = Color3.fromRGB(134, 150, 168), alpha = 0.85, drift = 0.0068 },
}

-- Sparse, distant title-menu cloud set: four small-authority cards pushed far
-- back (radius 1000-1350 studs vs 340-720) so the sky feels vast and the moon
-- at the upper right stays completely clear. Left flank carries three thin
-- far clouds; one low horizon bank sits at the far right below the moon.
StormCloudDeck.TitleDefinitions = {
	{ name = "TitleCloud_FarLeftTower", tex = CLOUD_TEXTURES.tower, offset = -0.72, radius = 1200, y = 165, w = 340, h = 420, color = Color3.fromRGB(120, 140, 160), alpha = 0.82, drift = 0.0024 },
	{ name = "TitleCloud_FarLeftShelf", tex = CLOUD_TEXTURES.shelf, offset = -0.46, radius = 1000, y = 52, w = 380, h = 90, color = Color3.fromRGB(118, 136, 154), alpha = 0.78, drift = 0.0036 },
	{ name = "TitleCloud_FarLeftHigh", tex = CLOUD_TEXTURES.anvil, offset = -0.24, radius = 1350, y = 300, w = 400, h = 130, color = Color3.fromRGB(116, 134, 152), alpha = 0.62, drift = 0.0018 },
	{ name = "TitleCloud_FarRightHorizon", tex = CLOUD_TEXTURES.shelf, offset = 0.88, radius = 1150, y = 45, w = 300, h = 45, color = Color3.fromRGB(114, 132, 150), alpha = 0.70, drift = 0.0028 },
}

local function makeHostPart(parent: Instance, name: string, size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Transparency = 1
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = size
	part.CFrame = CFrame.new(0, -500, 0)
	part.Parent = parent
	return part
end

function StormCloudDeck.new(parent: Instance?, options: any?)
	options = if type(options) == "table" then options else {}
	local root = if parent ~= nil then parent else Workspace
	local self = setmetatable({}, StormCloudDeck)
	self.Visible = options.visible ~= false
	self.Time = 0
	self.FlashEnv = 0
	self.Cards = {}
	self.Destroyed = false
	self.WorldFixed = options.worldFixed == true
	local function numberOption(value: any, fallback: number): number
		if type(value) == "number" and value == value and value > 0 then
			return value
		end
		return fallback
	end
	local defaultScale = if self.WorldFixed then 2.4 else 1
	self.RadiusScale = numberOption(options.radiusScale, defaultScale)
	self.SizeScale = numberOption(options.sizeScale, defaultScale)
	self.YScale = numberOption(options.yScale, defaultScale)
	local ref = if typeof(options.referenceForward) == "Vector3" then options.referenceForward else Vector3.new(0, 0, -1)
	local refFlat = Vector3.new(ref.X, 0, ref.Z)
	if refFlat.Magnitude < 0.001 then
		refFlat = Vector3.new(0, 0, -1)
	end
	self.ReferenceAz = math.atan2(refFlat.Z, refFlat.X)
	self.ReferenceForward = refFlat.Unit

	local folder = Instance.new("Folder")
	folder.Name = if type(options.name) == "string" and options.name ~= "" then options.name else "CloudCards"
	folder.Parent = root
	self.Folder = folder

	local defs = if type(options.definitions) == "table" then options.definitions else StormCloudDeck.Definitions
	for i, def in ipairs(defs) do
		local part = makeHostPart(folder, def.name, Vector3.new(def.w * self.SizeScale, def.h * self.SizeScale, 0.2))
		local gui = Instance.new("SurfaceGui")
		gui.Name = "CardGui"
		gui.Face = Enum.NormalId.Front
		gui.AlwaysOnTop = false
		gui.ClipsDescendants = false
		gui.LightInfluence = 0
		gui.Brightness = 1
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(512, math.max(128, math.floor(512 * def.h / def.w)))
		gui.MaxDistance = 0
		gui.Enabled = self.Visible
		pcall(function()
			(gui :: any).PixelsPerStud = 1
		end)
		gui.Parent = part
		local label = Instance.new("ImageLabel")
		label.Name = "Art"
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.Size = UDim2.fromScale(1, 1)
		label.Position = UDim2.fromScale(0, 0)
		label.Image = def.tex
		label.ImageColor3 = def.color
		label.ImageTransparency = 1 - def.alpha
		label.ScaleType = Enum.ScaleType.Stretch
		pcall(function()
			(label :: any).ResampleMode = Enum.ResamplerMode.Default
		end)
		label.ZIndex = 1
		label.Parent = gui
		self.Cards[#self.Cards + 1] = {
			part = part,
			gui = gui,
			label = label,
			def = def,
			phase = i * 1.37,
		}
	end
	return self
end

function StormCloudDeck:getCardCount(): number
	return #self.Cards
end

function StormCloudDeck:setVisible(visible: boolean): ()
	visible = visible ~= false
	if self.Destroyed or self.Visible == visible then
		return
	end
	self.Visible = visible
	for _, card in ipairs(self.Cards) do
		if card.gui ~= nil and card.gui.Parent ~= nil then
			card.gui.Enabled = visible
		end
	end
	if visible then
		self:update(0, Workspace.CurrentCamera)
	end
end

function StormCloudDeck:update(dt: number, camera: Camera?): ()
	if self.Destroyed or not self.Visible or #self.Cards == 0 then
		return
	end
	local cam = camera
	if cam == nil or cam.Parent == nil then
		cam = Workspace.CurrentCamera
	end
	if cam == nil then
		return
	end
	self.Time += math.clamp(dt or 0, 0, 0.25)
	local camCF = cam.CFrame
	local baseAz: number
	if self.WorldFixed then
		-- World-fixed sky dome: azimuth is relative to the fixed world -Z
		-- reference, NOT the camera. Turning the camera reveals other fixed
		-- clouds; only camera translation moves the dome.
		baseAz = self.ReferenceAz
	else
		local forward = camCF.LookVector
		local flat = Vector3.new(forward.X, 0, forward.Z)
		baseAz = if flat.Magnitude > 0.05 then math.atan2(flat.Z, flat.X) else math.pi * 0.5
	end
	local basePos = camCF.Position
	local t = self.Time
	local radiusScale = self.RadiusScale
	local yScale = self.YScale
	for _, card in ipairs(self.Cards) do
		local def = card.def
		-- Keep every card anchored to its authored sky sector; drift is a
		-- slow oscillation around def.offset so partial-cloud coverage never
		-- rotates away/behind the camera over a long session.
		local swayAmp = 0.035 + def.drift * 4.0
		local swaySpeed = 0.025 + def.drift * 3.0
		local angle = baseAz + def.offset + math.sin(t * swaySpeed + card.phase) * swayAmp
		local bob = math.sin(t * 0.24 + card.phase) * 3.5
		local radius = def.radius * radiusScale
		local px = basePos.X + math.cos(angle) * radius
		local pz = basePos.Z + math.sin(angle) * radius
		local py = basePos.Y + def.y * yScale + bob
		card.part.CFrame = CFrame.lookAt(Vector3.new(px, py, pz), basePos)
	end
end

function StormCloudDeck:setFlash(env: number): ()
	if self.Destroyed then
		return
	end
	local a = math.clamp(env or 0, 0, 1)
	if math.abs(a - self.FlashEnv) < 0.005 then
		return
	end
	self.FlashEnv = a
	local flashColor = StormCloudDeck.FlashColor
	for _, card in ipairs(self.Cards) do
		local def = card.def
		local gui = card.gui
		local label = card.label
		if gui ~= nil and gui.Parent ~= nil and label ~= nil and label.Parent ~= nil then
			local targetBrightness = 1 + a * 0.85
			if math.abs(gui.Brightness - targetBrightness) > 0.01 then
				gui.Brightness = targetBrightness
			end
			label.ImageColor3 = def.color:Lerp(flashColor, a * 0.55)
			label.ImageTransparency = 1 - math.clamp(def.alpha + a * 0.08, 0, 1)
		end
	end
end

function StormCloudDeck:destroy(): ()
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	local folder = self.Folder
	if folder ~= nil then
		pcall(function()
			folder:Destroy()
		end)
		self.Folder = nil
	end
	table.clear(self.Cards)
end

return StormCloudDeck
