--!strict
--[[
MenuSceneBuilder - constructs the TEMPEST TIDE loading / title 3D set.

Pure decoration: no scripts, no RunService connections, no Lighting changes.
Everything is built under one Folder ("MenuScene") at MenuSceneConfig.ORIGIN, and
every BasePart is Anchored / CanCollide=false / CanQuery=false / CanTouch=false.

Usage (client):
    local scene = MenuSceneBuilder.build(workspace, menuAssets)
    -- MenuSceneController wraps `scene` (camera, lighting snapshot, flicker, sway, water).

Nodes (see docs/MENU_SCENE.md for the full tree):
    MenuScene
      CameraMarkers/{MapCloseCamera, MenuRevealCamera, MenuLookAt}
      HeroBoard/{...frame, Parchment (SurfaceGui "BoardArt"), TimberStand}
      Harbor/{Dock, Props, LanternPost}
      Ship/{...hull, Rigging (Beams)}
      Lanterns/{DockLantern, ShipLantern, MoonFill}
      DistantLand, Foreground, MenuWater
]]

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MenuSceneConfig = require(script.Parent.MenuSceneConfig)

local ORIGIN = MenuSceneConfig.ORIGIN
local Palette = MenuSceneConfig.Palette
local BoardCfg = MenuSceneConfig.Board
local SurfaceCfg = MenuSceneConfig.Surface
local CamCfg = MenuSceneConfig.Camera
local Layout = MenuSceneConfig.Layout
local Motion = MenuSceneConfig.Motion
local AssetKeys = MenuSceneConfig.Assets

local BOARD_CF = BoardCfg.CFrame
local SHIP_CF = Layout.Ship.CFrame
local SHIP_LANTERN_SHIP_SPACE = Layout.Ship.LanternLocal
local DECK_Y = Layout.DeckTopY

--------------------------------------------------------------------------------
-- Types
--------------------------------------------------------------------------------

type Stats = {
	parts: number,
	beams: number,
	lights: number,
	attachments: number,
	guiObjects: number,
}

export type SwayItem = {
	part: BasePart,
	pivot: CFrame, -- world-space pivot (not including ORIGIN shift errors)
	offset: CFrame, -- pivot:Inverse() * restCFrame
	ampPitch: number, -- radians
	ampRoll: number,
	ampYaw: number,
	frequency: number, -- Hz
	phase: number,
}

export type WaterTextureLayer = {
	texture: Texture,
	speed: Vector2,
	tile: Vector2,
}

-- EditableMesh wave field consumed by MenuSceneController (all tables preallocated:
-- the controller mutates `positions`/`normals` in place and calls BatchSetValues).
export type WaterWaveField = {
	mesh: any, -- EditableMesh
	vertexIds: { any },
	normalIds: { any },
	positions: { Vector3 },
	normals: { Vector3 },
	baseX: { number },
	baseZ: { number },
	count: number,
	waveCount: number,
	kx: { number }, -- k * dirX
	kz: { number }, -- k * dirZ
	omega: { number },
	amp: { number },
	phase: { number },
	colorIds: { any },
	colors: { Color3 }, -- crest-to-trough vertex tint, refreshed with positions
	colorLut: { Color3 },
	colorSteps: number,
	invAmp: number, -- 1 / sum(amp) to normalise height into [0, 1]
	-- Matching EditableMesh + Texture child for the wave-following caustic overlay.
	causticMesh: any?,
	causticVertexIds: { any }?,
	causticNormalIds: { any }?,
	causticTexture: Texture?,
}

export type ShipWaveRide = {
	mesh: BasePart,
	anchorX: number,
	anchorY: number,
	anchorZ: number,
	yawRadians: number,
	sampleX: number,
	sampleZ: number,
}

export type OverhaulHeroMotion = { node: PVInstance, rest: CFrame, kind: string, index: number }
export type BuiltScene = {
	folder: Folder,
	parent: Instance,
	origin: Vector3,
	nodes: { [string]: Instance },
	boardSurface: SurfaceGui,
	lights: { warm: { PointLight }, cool: SpotLight },
	water: {
		part: Part,
		meshPart: MeshPart?,
		caustics: MeshPart?,
		texture: Texture?,
		extra: { WaterTextureLayer },
		wave: WaterWaveField?,
	},
	shipRide: ShipWaveRide?,
	overhaulHeroMotion: { OverhaulHeroMotion }?,
	sway: { SwayItem },
	usedAssets: { [string]: string? },
	closeCameraCFrame: CFrame,
	revealCameraCFrame: CFrame,
	lookAtCFrame: CFrame,
	closeFOV: number,
	revealFOV: number,
	stats: { parts: number, beams: number, lights: number, attachments: number, guiObjects: number },
	destroyed: boolean,
	setBoardArtVisible: (boolean) -> (),
	setBoardLogoVisible: (boolean) -> (),
	destroy: () -> (),
}

type PartProps = {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	Shape: Enum.PartType?,
	CastShadow: boolean?,
	Reflectance: number?,
}

--------------------------------------------------------------------------------
-- Generic helpers
--------------------------------------------------------------------------------

local function layerPos(localPoint: Vector3): Vector3
	return ORIGIN + localPoint
end

local function layerCF(localCFrame: CFrame): CFrame
	return CFrame.new(ORIGIN) * localCFrame
end

local function shipPoint(x: number, y: number, z: number): Vector3
	return SHIP_CF:PointToWorldSpace(Vector3.new(x, y, z))
end

local function shipCF(x: number, y: number, z: number, extra: CFrame?): CFrame
	return SHIP_CF * CFrame.new(x, y, z) * (extra or CFrame.identity)
end

local function boardPoint(x: number, y: number, z: number): Vector3
	return BOARD_CF:PointToWorldSpace(Vector3.new(x, y, z))
end

local function normalizeAsset(value: any): string?
	local kind = typeof(value)
	if kind == "string" then
		local s = value :: string
		if s == "" then
			return nil
		end
		if string.match(s, "^%d+$") ~= nil then
			return "rbxassetid://" .. s
		end
		return s
	elseif kind == "number" then
		return "rbxassetid://" .. tostring(math.floor(value :: number))
	end
	return nil
end

local function makePart(stats: Stats, parent: Instance, props: PartProps): Part
	local part = Instance.new("Part")
	part.Name = props.Name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = props.CastShadow == true
	part.Material = props.Material or Enum.Material.Wood
	part.Color = props.Color
	part.Transparency = props.Transparency or 0
	part.Reflectance = props.Reflectance or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if props.Shape ~= nil then
		part.Shape = props.Shape
	end
	part.Size = props.Size
	part.CFrame = props.CFrame
	part.Parent = parent
	stats.parts += 1
	return part
end

-- Box between two world points: local Z spans a -> b, X/Y are the cross-section.
local function partBetween(
	stats: Stats,
	parent: Instance,
	name: string,
	aWorld: Vector3,
	bWorld: Vector3,
	widthX: number,
	widthY: number,
	color: Color3,
	material: Enum.Material?,
	castShadow: boolean?
): Part
	local delta = bWorld - aWorld
	local length = delta.Magnitude
	if length < 0.001 then
		error("MenuSceneBuilder.partBetween: zero-length span for " .. name)
	end
	local mid = (aWorld + bWorld) * 0.5
	local cf = CFrame.lookAt(mid, mid + delta)
	return makePart(stats, parent, {
		Name = name,
		Size = Vector3.new(widthX, widthY, length),
		CFrame = cf,
		Color = color,
		Material = material,
		CastShadow = castShadow,
	})
end

type Axis = "X" | "Y" | "Z"

local function axisRotation(axis: Axis): CFrame
	if axis == "X" then
		return CFrame.identity
	elseif axis == "Y" then
		-- Cylinder axis is local X; rotate X onto Y.
		return CFrame.Angles(0, 0, math.rad(90))
	end
	-- "Z": rotate X onto -Z (faces the front of the board).
	return CFrame.Angles(0, math.rad(90), 0)
end

local function makeCylinder(
	stats: Stats,
	parent: Instance,
	name: string,
	centerWorld: Vector3,
	axis: Axis,
	diameter: number,
	length: number,
	color: Color3,
	material: Enum.Material?,
	extraCF: CFrame?,
	castShadow: boolean?
): Part
	local cf = CFrame.new(centerWorld) * (extraCF or CFrame.identity) * axisRotation(axis)
	return makePart(stats, parent, {
		Name = name,
		Size = Vector3.new(length, diameter, diameter),
		CFrame = cf,
		Color = color,
		Material = material,
		Shape = Enum.PartType.Cylinder,
		CastShadow = castShadow,
	})
end

local function addAttachment(stats: Stats, host: BasePart, name: string, worldPoint: Vector3): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Position = host.CFrame:PointToObjectSpace(worldPoint)
	attachment.Parent = host
	stats.attachments += 1
	return attachment
end

local function addBeam(
	stats: Stats,
	parent: Instance,
	name: string,
	a0: Attachment,
	a1: Attachment,
	width: number,
	color: Color3
): Beam
	local beam = Instance.new("Beam")
	beam.Name = name
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new(color)
	beam.Width0 = width
	beam.Width1 = width
	beam.Segments = 1
	beam.FaceCamera = false
	beam.LightInfluence = 1
	beam.Transparency = NumberSequence.new(0)
	beam.Parent = parent
	stats.beams += 1
	return beam
end

--------------------------------------------------------------------------------
-- SurfaceGui helpers + board artwork
--------------------------------------------------------------------------------

local function newFrame(stats: Stats, parent: Instance, name: string, zIndex: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = Palette.ParchmentBase
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromScale(1, 1)
	frame.Position = UDim2.fromScale(0, 0)
	frame.ZIndex = zIndex
	frame.Parent = parent
	stats.guiObjects += 1
	return frame
end

local function newImage(stats: Stats, parent: Instance, name: string, zIndex: number): ImageLabel
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.BorderSizePixel = 0
	image.BackgroundColor3 = Palette.ParchmentBase
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Position = UDim2.fromScale(0, 0)
	image.ZIndex = zIndex
	image.Parent = parent
	stats.guiObjects += 1
	return image
end

local function newText(stats: Stats, parent: Instance, name: string, zIndex: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BorderSizePixel = 0
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Garamond
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Size = UDim2.fromScale(1, 1)
	label.Position = UDim2.fromScale(0, 0)
	label.ZIndex = zIndex
	label.Parent = parent
	stats.guiObjects += 1
	return label
end

local function addGradient(parent: GuiObject, color: Color3, transparency: NumberSequence, rotation: number)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(color)
	gradient.Transparency = transparency
	gradient.Rotation = rotation
	gradient.Parent = parent
end

local function addStroke(frame: GuiObject, color: Color3, thickness: number, transparency: number)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame
end

local function addCorner(frame: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(radius, 0)
	corner.Parent = frame
end

-- Used only when assets.menu_parchment_base is nil: warm paper tone + soft highlight + creases.
local function buildParchmentFallback(stats: Stats, root: Frame, zBase: number)
	local layer = newFrame(stats, root, "FallbackParchment", zBase)
	layer.BackgroundColor3 = Palette.ParchmentBase
	layer.BackgroundTransparency = 0

	local glow = newFrame(stats, layer, "ParchmentHighlight", zBase)
	glow.BackgroundColor3 = Palette.ParchmentHighlight
	glow.BackgroundTransparency = 0
	glow.Size = UDim2.fromScale(1, 0.62)
	glow.Position = UDim2.fromScale(0, 0.26)
	glow.AnchorPoint = Vector2.new(0, 0.5)
	addGradient(glow, Palette.ParchmentHighlight, NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.22, 0.82),
		NumberSequenceKeypoint.new(0.5, 0.62),
		NumberSequenceKeypoint.new(0.78, 0.82),
		NumberSequenceKeypoint.new(1, 1),
	}), 0)

	local creases = {
		{ name = "CreaseA", pos = Vector2.new(0.34, 0.5), size = Vector2.new(0.46, 0.0018), rot = 87.5 },
		{ name = "CreaseB", pos = Vector2.new(0.68, 0.52), size = Vector2.new(0.44, 0.0015), rot = 92.5 },
		{ name = "CreaseC", pos = Vector2.new(0.5, 0.515), size = Vector2.new(0.9, 0.0016), rot = 1.5 },
	}
	for _, c in ipairs(creases) do
		local crease = newFrame(stats, layer, c.name, zBase)
		crease.Size = UDim2.fromScale(c.size.X, c.size.Y)
		crease.Position = UDim2.fromScale(c.pos.X, c.pos.Y)
		crease.AnchorPoint = Vector2.new(0.5, 0.5)
		crease.Rotation = c.rot
		crease.BackgroundColor3 = Palette.ParchmentShadow
		crease.BackgroundTransparency = 0.72
	end
end

-- Used only when assets.menu_cartography is nil: faded rhumb lines, compass rose, route dashes, isles.
local function buildInkFallback(stats: Stats, root: Frame, zInk: number)
	local layer = newFrame(stats, root, "FallbackInk", zInk)

	local centerX, centerY = 0.5, 0.56
	local angles = { 0, 22.5, 45, 67.5, 90, 112.5, 135, 157.5 }
	for i, angle in ipairs(angles) do
		local line = newFrame(stats, layer, "Rhumb" .. tostring(i), zInk)
		line.Size = UDim2.fromScale(1.45, 0.0015)
		line.Position = UDim2.fromScale(centerX, centerY)
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Rotation = angle
		line.BackgroundColor3 = Palette.MutedInk
		line.BackgroundTransparency = 0.84
	end

	-- Compass rose sits in the quiet lower-left corner.
	local roseX, roseY = 0.145, 0.78
	local ring = newFrame(stats, layer, "CompassRing", zInk)
	ring.Size = UDim2.fromScale(0.085, 0.1511)
	ring.Position = UDim2.fromScale(roseX, roseY)
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	addStroke(ring, Palette.MutedInk, 2, 0.55)
	addCorner(ring, 1)

	local inner = newFrame(stats, layer, "CompassInner", zInk)
	inner.Size = UDim2.fromScale(0.052, 0.0924)
	inner.Position = UDim2.fromScale(roseX, roseY)
	inner.AnchorPoint = Vector2.new(0.5, 0.5)
	addStroke(inner, Palette.MutedInk, 1, 0.68)
	addCorner(inner, 1)

	local needle = newFrame(stats, layer, "CompassNeedle", zInk)
	needle.Size = UDim2.fromScale(0.0065, 0.108)
	needle.Position = UDim2.fromScale(roseX, roseY)
	needle.AnchorPoint = Vector2.new(0.5, 0.5)
	needle.Rotation = 32
	needle.BackgroundColor3 = Palette.AgedGold
	needle.BackgroundTransparency = 0.35

	-- Dashed route across the quiet lower third (menu buttons live here in 2D UI).
	local dashes = {
		{ 0.25, 0.862, -26 },
		{ 0.335, 0.838, -15 },
		{ 0.42, 0.823, -6 },
		{ 0.505, 0.818, 0 },
		{ 0.59, 0.823, 6 },
		{ 0.675, 0.838, 15 },
		{ 0.76, 0.862, 26 },
	}
	for i, d in ipairs(dashes) do
		local dash = newFrame(stats, layer, "RouteDash" .. tostring(i), zInk)
		dash.Size = UDim2.fromScale(0.026, 0.0046)
		dash.Position = UDim2.fromScale(d[1], d[2])
		dash.AnchorPoint = Vector2.new(0.5, 0.5)
		dash.Rotation = d[3]
		dash.BackgroundColor3 = Palette.MutedInk
		dash.BackgroundTransparency = 0.5
	end

	local isles = {
		{ 0.862, 0.725, 0.062, 0.075, 22 },
		{ 0.79, 0.66, 0.036, 0.048, -14 },
		{ 0.215, 0.655, 0.046, 0.06, 12 },
	}
	for i, b in ipairs(isles) do
		local isle = newFrame(stats, layer, "Isle" .. tostring(i), zInk)
		isle.Size = UDim2.fromScale(b[3], b[4])
		isle.Position = UDim2.fromScale(b[1], b[2])
		isle.AnchorPoint = Vector2.new(0.5, 0.5)
		isle.Rotation = b[5]
		isle.BackgroundColor3 = Palette.ParchmentShadow
		isle.BackgroundTransparency = 0.58
		addStroke(isle, Palette.MutedInk, 1, 0.62)
		addCorner(isle, 0.5)
	end
end

local function buildBoardSurface(
	stats: Stats,
	parchment: Part,
	assets: { [string]: any },
	used: { [string]: string? }
): SurfaceGui
	local z = SurfaceCfg.ZIndex

	local gui = Instance.new("SurfaceGui")
	gui.Name = "BoardArt"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = BoardCfg.PixelsPerStud
	gui.LightInfluence = BoardCfg.SurfaceLightInfluence
	gui.Brightness = 1
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ClipsDescendants = true
	gui.AlwaysOnTop = false
	gui.Active = false
	gui.Parent = parchment
	stats.guiObjects += 1

	local root = newFrame(stats, gui, "Root", 1)
	root.BackgroundColor3 = Palette.ParchmentBase
	root.BackgroundTransparency = 0
	root.ClipsDescendants = true

	-- 1. Parchment base ---------------------------------------------------------
	local parchmentId = normalizeAsset(assets[AssetKeys.ParchmentBase])
	used[AssetKeys.ParchmentBase] = parchmentId
	if parchmentId ~= nil then
		local base = newImage(stats, root, "ParchmentBase", z.Base)
		base.Image = parchmentId
		base.ScaleType = Enum.ScaleType.Stretch
		base.ImageTransparency = 0
	else
		buildParchmentFallback(stats, root, z.Base)
	end

	-- 2. Cartography overlay (or ink fallback) ---------------------------------
	local cartoId = normalizeAsset(assets[AssetKeys.Cartography])
	used[AssetKeys.Cartography] = cartoId
	if cartoId ~= nil then
		local carto = newImage(stats, root, "CartographyOverlay", z.Cartography)
		carto.Image = cartoId
		carto.ScaleType = Enum.ScaleType.Stretch
		carto.ImageTransparency = SurfaceCfg.CartographyTransparency
	else
		buildInkFallback(stats, root, z.FallbackInk)
	end

	-- 3. Emblem (or small brass compass glyph) ---------------------------------
	local emblemId = normalizeAsset(assets[AssetKeys.Emblem])
	used[AssetKeys.Emblem] = emblemId
	local emblemCenter = SurfaceCfg.Emblem.Center
	if emblemId ~= nil then
		local emblem = newImage(stats, root, "Emblem", z.Emblem)
		emblem.Image = emblemId
		emblem.ScaleType = Enum.ScaleType.Fit
		emblem.Size = UDim2.fromScale(SurfaceCfg.Emblem.Size.X, SurfaceCfg.Emblem.Size.Y)
		emblem.Position = UDim2.fromScale(emblemCenter.X, emblemCenter.Y)
		emblem.AnchorPoint = Vector2.new(0.5, 0.5)
	else
		local emblemSize = SurfaceCfg.Emblem.Size
		local ring = newFrame(stats, root, "FallbackEmblem", z.Emblem)
		ring.Size = UDim2.fromScale(emblemSize.X * 0.60, emblemSize.Y * 0.785)
		ring.Position = UDim2.fromScale(emblemCenter.X, emblemCenter.Y)
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		addStroke(ring, Palette.AgedGold, 3, 0.1)
		addCorner(ring, 1)

		local needle = newFrame(stats, root, "FallbackEmblemNeedle", z.Emblem)
		needle.Size = UDim2.fromScale(emblemSize.X * 0.285, emblemSize.Y * 0.378)
		needle.Position = UDim2.fromScale(emblemCenter.X, emblemCenter.Y)
		needle.AnchorPoint = Vector2.new(0.5, 0.5)
		needle.Rotation = 45
		needle.BackgroundColor3 = Palette.AgedGold
		needle.BackgroundTransparency = 0.2

		local dot = newFrame(stats, root, "FallbackEmblemDot", z.Emblem)
		dot.Size = UDim2.fromScale(emblemSize.X * 0.07, emblemSize.Y * 0.094)
		dot.Position = UDim2.fromScale(emblemCenter.X, emblemCenter.Y)
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.BackgroundColor3 = Palette.LightAntiqueGold
		dot.BackgroundTransparency = 0
	end

	-- 4. Title wordmark ---------------------------------------------------------
	local logoId = normalizeAsset(assets[AssetKeys.Logo])
	used[AssetKeys.Logo] = logoId
	if logoId ~= nil then
		-- Soft drop shadow + dark outline copies of the wordmark, drawn behind
		-- the logo. The ornate frame's opening is now filled edge-to-edge by the
		-- map art, so the dark backing keeps the thin cream serif strokes (e.g.
		-- the second T of TEMPEST) crisp against the bright parchment.
		local logoW = SurfaceCfg.Logo.Width
		local logoH = SurfaceCfg.Logo.Height
		local logoPos = SurfaceCfg.Logo.Center

		local logoShadow = newImage(stats, root, "TitleLogoShadow", z.Logo)
		logoShadow.Image = logoId
		logoShadow.ScaleType = Enum.ScaleType.Stretch
		logoShadow.Size = UDim2.fromScale(logoW + 0.0075, logoH + 0.011)
		logoShadow.Position = UDim2.fromScale(logoPos.X + 0.002, logoPos.Y + 0.0045)
		logoShadow.AnchorPoint = Vector2.new(0.5, 0.5)
		logoShadow.ImageColor3 = Palette.DarkWood
		logoShadow.ImageTransparency = 0.52

		local logoOutline = newImage(stats, root, "TitleLogoOutline", z.Logo)
		logoOutline.Image = logoId
		logoOutline.ScaleType = Enum.ScaleType.Stretch
		logoOutline.Size = UDim2.fromScale(logoW + 0.005, logoH + 0.008)
		logoOutline.Position = UDim2.fromScale(logoPos.X, logoPos.Y)
		logoOutline.AnchorPoint = Vector2.new(0.5, 0.5)
		logoOutline.ImageColor3 = Palette.DarkWood
		logoOutline.ImageTransparency = 0.10

		local logo = newImage(stats, root, "TitleLogo", z.Logo)
		logo.Image = logoId
		-- Stretch in an aspect-correct box: Roblox's 3D SurfaceGui Fit path
		-- cropped the top of wide wordmark images, while Stretch at the exact
		-- 3600:531 box aspect renders the full lettering undistorted.
		logo.ScaleType = Enum.ScaleType.Stretch
		logo.Size = UDim2.fromScale(logoW, logoH)
		logo.Position = UDim2.fromScale(logoPos.X, logoPos.Y)
		logo.AnchorPoint = Vector2.new(0.5, 0.5)
	else
		-- Clearly-marked live-text fallback; disappears automatically once menu_logo is supplied.
		local fb = SurfaceCfg.FallbackWordmark
		local wordmark = newText(stats, root, "FallbackWordmark", z.Logo)
		wordmark.Text = "TEMPEST TIDE"
		wordmark.TextColor3 = Palette.MainInk
		wordmark.Size = UDim2.fromScale(fb.Size.X, fb.Size.Y)
		wordmark.Position = UDim2.fromScale(fb.Center.X, fb.Center.Y)
		wordmark.AnchorPoint = Vector2.new(0.5, 0.5)
		wordmark:SetAttribute("Fallback", true)

		local rule = newFrame(stats, root, "FallbackRule", z.Logo)
		rule.Size = UDim2.fromScale(fb.RuleWidth, 0.004)
		rule.Position = UDim2.fromScale(fb.Center.X, fb.RuleCenterY)
		rule.AnchorPoint = Vector2.new(0.5, 0.5)
		rule.BackgroundColor3 = Palette.AgedGold
		rule.BackgroundTransparency = 0.25

		local subtitle = newText(stats, root, "FallbackSubtitle", z.Logo)
		subtitle.Text = "A STORMBOUND VOYAGE"
		subtitle.TextColor3 = Palette.MutedInk
		subtitle.Size = UDim2.fromScale(fb.SubtitleSize.X, fb.SubtitleSize.Y)
		subtitle.Position = UDim2.fromScale(fb.SubtitleCenter.X, fb.SubtitleCenter.Y)
		subtitle.AnchorPoint = Vector2.new(0.5, 0.5)
		subtitle:SetAttribute("Fallback", true)
	end

	-- The ornate frame model supplies the entire border. The map art now fills
	-- the opening edge-to-edge (no inner ink border, corner ornaments or edge
	-- vignette here, which previously read as a second wooden frame inside the
	-- imported one).
	return gui
end

--------------------------------------------------------------------------------
-- HeroBoard: user-supplied ornate frame (MenuFrameModel) + parchment panel + SurfaceGui + timber easel
--------------------------------------------------------------------------------

-- Locate the mesh inside the template Model cloned from frame.glb. Returns nil when the
-- template has not been inserted (builder then falls back to the old wooden frame).
local function findFrameTemplate(): MeshPart?
	local ok, node = pcall(function()
		return game:GetService("ReplicatedStorage"):WaitForChild(BoardCfg.FrameModelName, 3)
	end)
	if not ok or node == nil then
		return nil
	end
	local inst = node :: Instance
	if inst:IsA("MeshPart") then
		return inst
	end
	local mesh = inst:FindFirstChildWhichIsA("MeshPart", true)
	if mesh ~= nil then
		return mesh
	end
	return nil
end

local function buildHeroBoard(
	stats: Stats,
	menuFolder: Folder,
	assets: { [string]: any },
	used: { [string]: string? },
	nodes: { [string]: Instance }
): Model
	local model = Instance.new("Model")
	model.Name = "HeroBoard"
	model.Parent = menuFolder
	nodes.HeroBoard = model

	local halfW = BoardCfg.Width * 0.5 -- 9.593
	local halfH = BoardCfg.Height * 0.5 -- 7.0
	local artHalfW = BoardCfg.ArtWidth * 0.5 -- 7.763
	local artHalfH = BoardCfg.ArtHeight * 0.5 -- 4.7835
	local artCx = BoardCfg.OpeningCenter.X -- -0.006 (opening centre in board-plane space)
	local artCy = BoardCfg.OpeningCenter.Y -- -0.3218 (opening sits lower: thicker top border)

	local function boardPart(
		name: string,
		size: Vector3,
		x: number,
		y: number,
		z: number,
		color: Color3,
		material: Enum.Material?,
		castShadow: boolean?,
		extra: CFrame?
	): Part
		return makePart(stats, model, {
			Name = name,
			Size = size,
			CFrame = BOARD_CF * CFrame.new(x, y, z) * (extra or CFrame.identity),
			Color = color,
			Material = material,
			CastShadow = castShadow,
		})
	end

	-- Dark backing panel directly behind the parchment so nothing shows through the opening.
	boardPart(
		"FrameBacking",
		Vector3.new(BoardCfg.ArtWidth + 1.6, BoardCfg.ArtHeight + 1.6, BoardCfg.BackingDepth),
		artCx,
		artCy,
		BoardCfg.ArtPlaneZ + BoardCfg.ParchmentThickness + BoardCfg.BackingDepth * 0.5,
		Palette.DarkWood,
		Enum.Material.Wood,
		false
	)

	local template = findFrameTemplate()
	if template ~= nil then
		-- Ornate frame MeshPart (frame.glb). The model's front face is +Z, so rotate
		-- 180 deg around Y to face the board's -Z front. Uniform world scale keeps the
		-- outer height at 14.0 studs; the opening is centred on the parchment below.
		local frameModel = Instance.new("Model")
		frameModel.Name = "OrnateFrame"
		frameModel.Parent = model
		nodes.OrnateFrame = frameModel

		local mesh = template:Clone()
		for _, d in ipairs(mesh:GetDescendants()) do
			if d:IsA("PackageLink") or d:IsA("LuaSourceContainer") then
				d:Destroy()
			end
		end
		mesh.Name = "FrameMesh"
		mesh.Anchored = true
		mesh.CanCollide = false
		mesh.CanTouch = false
		mesh.CanQuery = false
		mesh.Massless = true
		mesh.CastShadow = true
		pcall(function()
			mesh.CollisionFidelity = Enum.CollisionFidelity.Box
		end)
		mesh.Size = BoardCfg.FrameModelSize * BoardCfg.FrameScale
		mesh.CFrame = BOARD_CF * CFrame.new(0, 0, BoardCfg.FrameCenterZ) * CFrame.Angles(0, math.pi, 0)
		mesh.Parent = frameModel
		frameModel.PrimaryPart = mesh
		stats.parts += 1
		nodes.OrnateFrameMesh = mesh
	else
		-- Legacy fallback (only when ReplicatedStorage.MenuFrameModel is absent): code-built
		-- wooden rails laid out around the opening rect so the board still reads as framed.
		local leftBorder = halfW + artCx - artHalfW
		local rightBorder = halfW - (artCx + artHalfW)
		local topBorder = halfH - (artCy + artHalfH)
		local bottomBorder = halfH + (artCy - artHalfH)
		local railDepth = 0.46
		local railZ = -0.22
		boardPart("FrameTop", Vector3.new(BoardCfg.Width, topBorder, railDepth), 0, halfH - topBorder * 0.5, railZ, Palette.DarkWood, Enum.Material.Wood, true)
		boardPart("FrameBottom", Vector3.new(BoardCfg.Width, bottomBorder, railDepth), 0, -halfH + bottomBorder * 0.5, railZ, Palette.DarkWood, Enum.Material.Wood, true)
		boardPart("FrameLeft", Vector3.new(leftBorder, BoardCfg.Height - topBorder - bottomBorder, railDepth), -halfW + leftBorder * 0.5, artCy, railZ, Palette.SecondaryWood, Enum.Material.Wood, true)
		boardPart("FrameRight", Vector3.new(rightBorder, BoardCfg.Height - topBorder - bottomBorder, railDepth), halfW - rightBorder * 0.5, artCy, railZ, Palette.SecondaryWood, Enum.Material.Wood, true)

		local cornerSize = 1.1
		local cornerSigns = {
			{ name = "TL", sx = -1, sy = 1 },
			{ name = "TR", sx = 1, sy = 1 },
			{ name = "BL", sx = -1, sy = -1 },
			{ name = "BR", sx = 1, sy = -1 },
		}
		for _, c in ipairs(cornerSigns) do
			local cx = c.sx * (halfW - cornerSize * 0.5)
			local cy = c.sy * (halfH - cornerSize * 0.5)
			boardPart("FrameCorner" .. c.name, Vector3.new(cornerSize, cornerSize, railDepth + 0.1), cx, cy, railZ, Palette.SecondaryWood, Enum.Material.Wood, false)
			makeCylinder(stats, model, "FrameBoss" .. c.name, boardPoint(cx, cy, -0.48), "Z", 0.46, 0.14, Palette.AgedGold, Enum.Material.Metal)
		end

		local filletW = 0.12
		boardPart("InnerFilletTop", Vector3.new(BoardCfg.ArtWidth + filletW * 2, filletW, 0.16), artCx, artCy + artHalfH + filletW * 0.5, -0.34, Palette.AgedGold, Enum.Material.Metal, false)
		boardPart("InnerFilletBottom", Vector3.new(BoardCfg.ArtWidth + filletW * 2, filletW, 0.16), artCx, artCy - artHalfH - filletW * 0.5, -0.34, Palette.AgedGold, Enum.Material.Metal, false)
		boardPart("InnerFilletLeft", Vector3.new(filletW, BoardCfg.ArtHeight + filletW * 2, 0.16), artCx - artHalfW - filletW * 0.5, artCy, -0.34, Palette.AgedGold, Enum.Material.Metal, false)
		boardPart("InnerFilletRight", Vector3.new(filletW, BoardCfg.ArtHeight + filletW * 2, 0.16), artCx + artHalfW + filletW * 0.5, artCy, -0.34, Palette.AgedGold, Enum.Material.Metal, false)
	end

	-- Gentle warm accent lights grazing only the ornate frame corners. The
	-- parchment art is a SurfaceGui, so it is not washed out by these lamps;
	-- they just pick out the wood/brass moldings and give the frame a soft halo.
	local frameLightColor = Color3.fromRGB(255, 204, 132)
	local frameLightSpecs = {
		{ Name = "BoardFrameLightTL", Offset = Vector3.new(-9.6, 5.6, -2.4), Brightness = 0.48, Range = 4.8 },
		{ Name = "BoardFrameLightTR", Offset = Vector3.new(9.6, 5.6, -2.4), Brightness = 0.48, Range = 4.8 },
		{ Name = "BoardFrameLightBL", Offset = Vector3.new(-9.6, -5.6, -2.4), Brightness = 0.32, Range = 4.0 },
		{ Name = "BoardFrameLightBR", Offset = Vector3.new(9.6, -5.6, -2.4), Brightness = 0.32, Range = 4.0 },
	}
	for _, spec in ipairs(frameLightSpecs) do
		local host = makePart(stats, model, {
			Name = spec.Name .. "Host",
			Size = Vector3.new(0.08, 0.08, 0.08),
			CFrame = BOARD_CF * CFrame.new(spec.Offset),
			Color = frameLightColor,
			Material = Enum.Material.Neon,
			Transparency = 1,
			CastShadow = false,
		})
		local light = Instance.new("PointLight")
		light.Name = spec.Name
		light.Color = frameLightColor
		light.Brightness = spec.Brightness
		light.Range = spec.Range
		light.Shadows = false
		light.Enabled = true
		light.Parent = host
		stats.lights += 1
		nodes[spec.Name] = light
	end

	-- Parchment panel + SurfaceGui (exact opening size, recessed 0.45 studs behind the frame lip)
	local parchment = boardPart(
		"Parchment",
		Vector3.new(BoardCfg.ArtWidth, BoardCfg.ArtHeight, BoardCfg.ParchmentThickness),
		artCx,
		artCy,
		BoardCfg.ArtPlaneZ + BoardCfg.ParchmentThickness * 0.5,
		Palette.ParchmentBase,
		Enum.Material.SmoothPlastic,
		false
	)
	nodes.Parchment = parchment
	local surface = buildBoardSurface(stats, parchment, assets, used)
	nodes.HeroBoardSurface = surface
	nodes.BoardArt = surface

	-- Timber easel / stand (frame spans board-local z FRAME_FRONT_Z..FRAME_BACK_Z;
	-- legs, clamp and tray are laid out behind/under the new thicker frame) ---------
	local stand = Instance.new("Model")
	stand.Name = "TimberStand"
	stand.Parent = model
	nodes.TimberStand = stand

	local bx = BoardCfg.Center.X
	local bz = BoardCfg.Center.Z
	local frameFrontZ = BoardCfg.FrameFrontZ
	local frameBackZ = BoardCfg.FrameBackZ

	-- Tray + lip are cut in board space so they follow the board tilt.
	makePart(stats, stand, {
		Name = "Tray",
		Size = Vector3.new(BoardCfg.Width + 0.7, 0.34, BoardCfg.FrameThickness + 0.05),
		CFrame = BOARD_CF * CFrame.new(0, -halfH - 0.26, BoardCfg.FrameCenterZ),
		Color = Palette.SecondaryWood,
		Material = Enum.Material.Wood,
		CastShadow = true,
	})
	makePart(stats, stand, {
		Name = "TrayLip",
		Size = Vector3.new(BoardCfg.Width + 0.7, 0.26, 0.16),
		CFrame = BOARD_CF * CFrame.new(0, -halfH - 0.12, frameFrontZ - 0.10),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	})
	-- Rear top clamp: hidden behind the frame from the close-up, reads in 3/4 views.
	makePart(stats, stand, {
		Name = "TopClamp",
		Size = Vector3.new(6.2, 0.5, 0.9),
		CFrame = BOARD_CF * CFrame.new(0, halfH - 0.70, frameBackZ + 0.35),
		Color = Palette.SecondaryWood,
		Material = Enum.Material.Wood,
	})

	-- Front legs (behind the frame back, tops stop below the 19.4 top edge so
	-- nothing pokes into the clean sky band of the close-up composition)
	local frontBottomL = layerPos(Vector3.new(bx - 7.0, DECK_Y, bz + 1.95))
	local frontTopL = boardPoint(-5.4, 19.1, frameBackZ + 0.85)
	local frontBottomR = layerPos(Vector3.new(bx + 7.0, DECK_Y, bz + 1.95))
	local frontTopR = boardPoint(5.4, 19.1, frameBackZ + 0.85)
	partBetween(stats, stand, "FrontLegL", frontBottomL, frontTopL, 0.44, 0.44, Palette.SecondaryWood, Enum.Material.Wood, true)
	partBetween(stats, stand, "FrontLegR", frontBottomR, frontTopR, 0.44, 0.44, Palette.SecondaryWood, Enum.Material.Wood, true)

	-- Rear legs splayed back onto the deck
	local rearBottomL = layerPos(Vector3.new(bx - 6.4, DECK_Y, bz + 7.2))
	local rearTopL = boardPoint(-3.9, 17.2, frameBackZ + 0.5)
	local rearBottomR = layerPos(Vector3.new(bx + 6.4, DECK_Y, bz + 7.2))
	local rearTopR = boardPoint(3.9, 17.2, frameBackZ + 0.5)
	partBetween(stats, stand, "RearLegL", rearBottomL, rearTopL, 0.4, 0.4, Palette.DarkWood, Enum.Material.Wood, true)
	partBetween(stats, stand, "RearLegR", rearBottomR, rearTopR, 0.4, 0.4, Palette.DarkWood, Enum.Material.Wood, true)

	-- Crossbars (interpolated along the leg spans at their heights)
	local function alongLeg(a: Vector3, b: Vector3, y: number): Vector3
		local t = if math.abs(b.Y - a.Y) > 1e-4 then (y - a.Y) / (b.Y - a.Y) else 0
		return a + (b - a) * t
	end
	local lowLY = 2.4
	local lowRY = 4.5
	partBetween(stats, stand, "CrossbarLow", alongLeg(frontBottomL, frontTopL, lowLY), alongLeg(frontBottomR, frontTopR, lowLY), 0.34, 0.46, Palette.DarkWood, Enum.Material.Wood)
	partBetween(stats, stand, "CrossbarRear", alongLeg(rearBottomL, rearTopL, lowRY), alongLeg(rearBottomR, rearTopR, lowRY), 0.3, 0.36, Palette.DarkWood, Enum.Material.Wood)

	return model
end

--------------------------------------------------------------------------------
-- Dock, props, lantern post
--------------------------------------------------------------------------------

-- User-supplied Tripo wooden pier (ReplicatedStorage.MenuPierModel, from
-- titlemenuwoodenpier.zip). Clones the imported MeshPart + its SurfaceAppearance
-- PBR maps, scales/places it to the old dock deck line (top at DECK_Y) and uses
-- the model's own lantern post/lantern mesh. Returns true when the model is used;
-- otherwise the legacy procedural dock/props/lantern remain as a fallback.
local function buildPier(stats: Stats, harbor: Model, nodes: { [string]: Instance }): boolean
	local pierCfg = Layout.Pier
	if pierCfg == nil then
		return false
	end
	local template = ReplicatedStorage:FindFirstChild(pierCfg.ModelName)
	if template == nil then
		return false
	end
	local templateMesh = if template:IsA("MeshPart") then template else template:FindFirstChildWhichIsA("MeshPart", true)
	if templateMesh == nil then
		return false
	end

	local dock = Instance.new("Folder")
	dock.Name = "Dock"
	dock.Parent = harbor
	nodes.Pier = dock

	local mesh = templateMesh:Clone()
	mesh.Name = "PierMesh"
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.CanTouch = false
	mesh.CanQuery = false
	mesh.CastShadow = true
	mesh.Size = templateMesh.Size * pierCfg.Scale
	mesh.CFrame = layerCF(
		CFrame.new(pierCfg.CenterLocal) * CFrame.Angles(0, math.rad(pierCfg.YawDegrees), 0)
	)
	mesh.Parent = dock
	stats.parts += 1
	mesh:SetAttribute("SourceAssetId", 114067308603493)
	mesh:SetAttribute("PierScale", pierCfg.Scale)
	local appearance = mesh:FindFirstChildOfClass("SurfaceAppearance")
	if appearance ~= nil and pierCfg.TintColor ~= nil then
		pcall(function()
			appearance.Color = pierCfg.TintColor
		end)
	elseif pierCfg.TintColor ~= nil then
		mesh.Color = pierCfg.TintColor
	end
	nodes.PierMesh = mesh
	return true
end

local function addLightGlow(
	stats: Stats,
	parent: Instance,
	namePrefix: string,
	worldPos: Vector3,
	color: Color3,
	coreSize: number,
	haloSize: number,
	outerSize: number
): Part
	local core = makePart(stats, parent, {
		Name = namePrefix .. "Core",
		Size = Vector3.new(coreSize, coreSize, coreSize),
		CFrame = CFrame.new(worldPos),
		Color = color,
		Material = Enum.Material.Neon,
		Transparency = 0.02,
		Shape = Enum.PartType.Ball,
		CastShadow = false,
	})
	if haloSize > coreSize then
		makePart(stats, parent, {
			Name = namePrefix .. "GlowHalo",
			Size = Vector3.new(haloSize, haloSize, haloSize),
			CFrame = CFrame.new(worldPos),
			Color = color,
			Material = Enum.Material.Neon,
			Transparency = 0.85,
			Shape = Enum.PartType.Ball,
			CastShadow = false,
		})
	end
	if outerSize > haloSize then
		makePart(stats, parent, {
			Name = namePrefix .. "GlowOuter",
			Size = Vector3.new(outerSize, outerSize, outerSize),
			CFrame = CFrame.new(worldPos),
			Color = color,
			Material = Enum.Material.Neon,
			Transparency = 0.95,
			Shape = Enum.PartType.Ball,
			CastShadow = false,
		})
	end
	return core
end

local function makePointLight(
	stats: Stats,
	parent: Instance,
	name: string,
	color: Color3,
	brightness: number,
	range: number,
	baseBrightness: number?
): PointLight
	local light = Instance.new("PointLight")
	light.Name = name
	light.Color = color
	light.Brightness = brightness
	light.Range = range
	light.Shadows = false
	light.Enabled = true
	if baseBrightness ~= nil then
		light:SetAttribute("BaseBrightness", baseBrightness)
	end
	light.Parent = parent
	stats.lights += 1
	return light
end

local function cloneLayoutMesh(
	stats: Stats,
	cfg: any,
	meshName: string,
	parent: Instance,
	castShadow: boolean?,
	sourceAssetId: number?
): MeshPart?
	local template = ReplicatedStorage:FindFirstChild(cfg.ModelName)
	if template == nil then
		warn(string.format("[MenuSceneBuilder] missing %s template for %s", tostring(cfg.ModelName), meshName))
		return nil
	end
	local templateMesh = if template:IsA("MeshPart") then template else template:FindFirstChildWhichIsA("MeshPart", true)
	if templateMesh == nil then
		warn(string.format("[MenuSceneBuilder] no MeshPart in %s for %s", tostring(cfg.ModelName), meshName))
		return nil
	end
	local mesh = templateMesh:Clone()
	mesh.Name = meshName
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.CanTouch = false
	mesh.CanQuery = false
	mesh.CastShadow = castShadow ~= false
	mesh.Size = templateMesh.Size * cfg.Scale
	mesh.CFrame = layerCF(
		CFrame.new(cfg.CenterLocal) * CFrame.Angles(0, math.rad(cfg.YawDegrees or 0), 0)
	)
	mesh.Parent = parent
	stats.parts += 1
	if sourceAssetId ~= nil then
		mesh:SetAttribute("SourceAssetId", sourceAssetId)
	end
	local appearance = mesh:FindFirstChildOfClass("SurfaceAppearance")
	if appearance ~= nil and cfg.TintColor ~= nil then
		pcall(function()
			appearance.Color = cfg.TintColor
		end)
	elseif cfg.TintColor ~= nil then
		mesh.Color = cfg.TintColor
	end
	return mesh
end

-- Whole Model clone; preserve separate aquarium/vehicle parts and authored
-- SurfaceAppearance rather than the legacy first-mesh-only import helper.
local function cloneOverhaulHero(stats: Stats, cfg: any, parent: Instance): Model?
	local root = ReplicatedStorage:FindFirstChild("TempestTide")
	local namespace = root and root:FindFirstChild("V12")
	local template = ReplicatedStorage:FindFirstChild(cfg.ModelName) or (namespace and namespace:FindFirstChild(cfg.ModelName,true))
	if not template or not (template:IsA("Model") or template:IsA("BasePart")) then
		warn("[MenuSceneBuilder] V1.2 hero template not imported: " .. cfg.ModelName)
		return nil
	end
	local copy = template:Clone()
	local model: Model
	if copy:IsA("Model") then model=copy else model=Instance.new("Model");copy.Parent=model end
	model.Name=cfg.ModelName
	local parts=0
	for _,d in ipairs(model:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") then d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored=true;d.CanCollide=false;d.CanTouch=false;d.CanQuery=false;parts+=1
		end
	end
	if parts==0 then model:Destroy();return nil end
	local _,size=model:GetBoundingBox()
	if size.X<1e-5 or size.Y<1e-5 or size.Z<1e-5 then model:Destroy();return nil end
	local target=cfg.TargetSize
	local yaw=cfg.YawDegrees
	-- Raw Guppy GLTF is +X forward. A separately normalized runtime/title
	-- wrapper may explicitly advertise -Z forward instead.
	if cfg.ModelName=="MenuGuppyModel" and template:GetAttribute("TT_TitleForwardAxis")=="-Z" then
		target=Vector3.new(target.Z,target.Y,target.X);yaw=-48
	end
	model:ScaleTo(model:GetScale()*math.min(target.X/size.X,target.Y/size.Y,target.Z/size.Z))
	local box,scaled=model:GetBoundingBox()
	local offset=model:GetPivot():ToObjectSpace(box)
	local desired=layerCF(CFrame.new(cfg.CenterXZ.X,cfg.BottomY+scaled.Y*.5,cfg.CenterXZ.Z)*CFrame.Angles(0,math.rad(yaw),0))
	model:PivotTo(desired*offset:Inverse());model.Parent=parent;stats.parts+=parts
	model:SetAttribute("V12TitleHero",true)
	return model
end

local function registerOverhaulMotion(scene: BuiltScene, model: Model, kind: string)
	local motion=scene.overhaulHeroMotion
	if not motion then return end
	if kind=="Guppy" then table.insert(motion,{node=model,rest=model:GetPivot(),kind=kind,index=1});return end
	for _,node in ipairs(model:GetDescendants()) do
		if not (node:IsA("Model") or node:IsA("BasePart")) then continue end
		local fish=string.match(node.Name,"^AquariumFish_(%d+)")
		local bubble=string.match(node.Name,"^AquariumBubble_(%d+)")
		if not fish and not bubble then continue end
		local nested=false;local parent=node.Parent
		while parent and parent~=model do
			if string.match(parent.Name,"^AquariumFish_%d+") or string.match(parent.Name,"^AquariumBubble_%d+") then nested=true;break end
			parent=parent.Parent
		end
		if not nested then table.insert(motion,{node=node,rest=node:GetPivot(),kind=if fish then "Fish" else "Bubble",index=tonumber(fish or bubble) or 1}) end
	end
end

local function buildExtraHarborModels(stats: Stats, harbor: Model, nodes: { [string]: Instance }, overhaul: boolean, scene: BuiltScene)
	-- Second Tripo pier, vertical (long axis Z), left of the main pier, with the
	-- user's hut sitting on its deck.
	local pier2Cfg = Layout.Pier2
	if pier2Cfg ~= nil then
		local dockLeft = Instance.new("Folder")
		dockLeft.Name = "DockLeft"
		dockLeft.Parent = harbor
		nodes.Pier2 = dockLeft
		local pier2Mesh = cloneLayoutMesh(stats, pier2Cfg, "PierMesh", dockLeft, true, 114067308603493)
		if pier2Mesh ~= nil then
			nodes.Pier2Mesh = pier2Mesh
		end
		local lampColor = pier2Cfg.LightColor or Color3.fromRGB(255, 214, 172)
		local lampPos = layerPos(pier2Cfg.LanternLocal)
		local lampCore = addLightGlow(stats, dockLeft, "Pier2Lantern", lampPos, lampColor, 0.26, 0.52, 0.78)
		local light = makePointLight(
			stats,
			lampCore,
			"Pier2LanternLight",
			lampColor,
			(pier2Cfg.LightBrightness or 1.1) * 1.25,
			(pier2Cfg.LightRange or 22) + 4
		)
		nodes.Pier2Lantern = lampCore
		nodes.Pier2LanternLight = light
	end

	local hutCfg = Layout.Hut
	if hutCfg ~= nil then
		local hut = if overhaul then nil else cloneLayoutMesh(stats, hutCfg, "Hut", harbor, true, 105361968336783)
		if overhaul then
			local model=cloneOverhaulHero(stats,Layout.OverhaulHeroes.Aquarium,harbor)
			if model then nodes.MenuAquarium=model;registerOverhaulMotion(scene,model,"Aquarium") end
		end
		if hut ~= nil or overhaul then
			if hut then nodes.Hut = hut end
			-- Large rotated timber apron + pilings under the enlarged hut so every
			-- overhanging corner rests on a deck grounded below the waterline.
			local yaw = math.rad(hutCfg.YawDegrees or 0)
			local baseCenter = Vector3.new(hutCfg.CenterLocal.X, -0.45, hutCfg.CenterLocal.Z)
			local deckCF = layerCF(CFrame.new(baseCenter) * CFrame.Angles(0, yaw, 0))
			local deckW = math.max((if hut then hut.Size.X else hutCfg.OriginalSize.X*hutCfg.Scale) + 3.0, 20)
			local deckD = math.max((if hut then hut.Size.Z else hutCfg.OriginalSize.Z*hutCfg.Scale) + 3.0, 20)
			local deck = makePart(stats, harbor, {
				Name = "HutDeck",
				Size = Vector3.new(deckW, 0.9, deckD),
				CFrame = deckCF,
				Color = Palette.DarkWood,
				Material = Enum.Material.WoodPlanks,
				CastShadow = false,
			})
			nodes.HutDeck = deck
			local halfW = deckW * 0.5 - 1.2
			local halfD = deckD * 0.5 - 1.2
			local pileOffsets = {
				Vector3.new(-halfW, 0, -halfD),
				Vector3.new(halfW, 0, -halfD),
				Vector3.new(-halfW, 0, halfD),
				Vector3.new(halfW, 0, halfD),
				Vector3.new(0, 0, -halfD),
				Vector3.new(0, 0, halfD),
			}
			for i, off in ipairs(pileOffsets) do
				local p = deckCF:PointToWorldSpace(Vector3.new(off.X, -4.3, off.Z))
				makePart(stats, harbor, {
					Name = "HutPiling" .. tostring(i),
					Size = Vector3.new(1.15, 9.4, 1.15),
					CFrame = CFrame.new(p),
					Color = if i % 2 == 0 then Palette.DarkWood else Palette.SecondaryWood,
					Material = Enum.Material.Wood,
					CastShadow = false,
				})
			end
			-- (No extra floating lamp inside the hut: glow belongs in the pier's
			-- actual hanging lantern cages only.)
		end
	end
end



local function buildDock(stats: Stats, harbor: Model)
	local dock = Instance.new("Folder")
	dock.Name = "Dock"
	dock.Parent = harbor

	-- 8 planks spanning x -15.4..19.4, z -5.4..9.4, top at y = 0.
	for i = 0, 7 do
		local x = -13.2 + i * 4.35
		local isAccent = (i == 1 or i == 4 or i == 6)
		makePart(stats, dock, {
			Name = "Plank" .. tostring(i + 1),
			Size = Vector3.new(4.32, 0.36, 14.8),
			CFrame = layerCF(CFrame.new(x, DECK_Y - 0.18 - (i % 2) * 0.012, 2.0)),
			Color = if isAccent then Palette.SecondaryWood else Palette.DarkWood,
			Material = Enum.Material.WoodPlanks,
		})
	end

	-- Support stringers under the planks
	makePart(stats, dock, {
		Name = "StringerFront",
		Size = Vector3.new(35.2, 0.5, 0.7),
		CFrame = layerCF(CFrame.new(2.0, -0.6, -3.0)),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	})
	makePart(stats, dock, {
		Name = "StringerBack",
		Size = Vector3.new(35.2, 0.5, 0.7),
		CFrame = layerCF(CFrame.new(2.0, -0.6, 7.0)),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	})

	-- Pilings down into the water; front four double as bollards
	local posts = {
		{ x = -14.6, z = -4.95 },
		{ x = -5.2, z = -4.95 },
		{ x = 4.2, z = -4.95 },
		{ x = 13.6, z = -4.95 },
		{ x = -14.6, z = 9.05 },
		{ x = 18.6, z = 9.05 },
	}
	for i, p in ipairs(posts) do
		makePart(stats, dock, {
			Name = "Piling" .. tostring(i),
			Size = Vector3.new(0.95, 8.2, 0.95),
			CFrame = layerCF(CFrame.new(p.x, -2.3, p.z)),
			Color = if i % 2 == 1 then Palette.DarkWood else Palette.SecondaryWood,
			Material = Enum.Material.Wood,
		})
	end
end

local function buildProps(stats: Stats, harbor: Model)
	local props = Instance.new("Folder")
	props.Name = "Props"
	props.Parent = harbor

	-- Barrel ---------------------------------------------------------------
	makeCylinder(stats, props, "BarrelBody", layerPos(Vector3.new(5.2, 1.02, -2.4)), "Y", 1.6, 2.0, Palette.SecondaryWood, Enum.Material.Wood)
	makeCylinder(stats, props, "BarrelHoopLow", layerPos(Vector3.new(5.2, 0.46, -2.4)), "Y", 1.68, 0.14, Palette.DarkWood, Enum.Material.Metal)
	makeCylinder(stats, props, "BarrelHoopHigh", layerPos(Vector3.new(5.2, 1.58, -2.4)), "Y", 1.68, 0.14, Palette.DarkWood, Enum.Material.Metal)

	-- Crate + spyglass -------------------------------------------------------
	makePart(stats, props, {
		Name = "Crate",
		Size = Vector3.new(2.2, 2.2, 2.2),
		CFrame = layerCF(CFrame.new(11.9, 1.12, -1.4)),
		Color = Palette.SecondaryWood,
		Material = Enum.Material.Wood,
	})
	makePart(stats, props, {
		Name = "CrateBandLow",
		Size = Vector3.new(2.27, 0.16, 2.27),
		CFrame = layerCF(CFrame.new(11.9, 0.36, -1.4)),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	})
	makePart(stats, props, {
		Name = "CrateBandHigh",
		Size = Vector3.new(2.27, 0.16, 2.27),
		CFrame = layerCF(CFrame.new(11.9, 1.88, -1.4)),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	})
	-- Spyglass resting on the crate lid, angled 28 degrees.
	local spyYaw = CFrame.Angles(0, math.rad(28), 0)
	local spyCenter = Vector3.new(11.9, 2.35, -1.4)
	makeCylinder(stats, props, "SpyglassTube", layerPos(spyCenter), "X", 0.24, 1.5, Palette.AgedGold, Enum.Material.Metal, spyYaw)
	local spyDir = spyYaw:VectorToWorldSpace(Vector3.new(1, 0, 0))
	makeCylinder(stats, props, "SpyglassEyepiece", layerPos(spyCenter + spyDir * 0.78), "X", 0.32, 0.42, Palette.LightAntiqueGold, Enum.Material.Metal, spyYaw)

	-- Coiled rope -------------------------------------------------------------
	makeCylinder(stats, props, "RopeCoilLow", layerPos(Vector3.new(3.6, 0.13, -3.4)), "Y", 1.7, 0.26, Palette.ParchmentShadow, Enum.Material.Fabric)
	makeCylinder(stats, props, "RopeCoilHigh", layerPos(Vector3.new(3.68, 0.365, -3.32)), "Y", 1.42, 0.22, Palette.ParchmentShadow, Enum.Material.Fabric)

	-- Timber hoist (post, arm, brace, pulley, brackets) + hanging cargo rope ---
	makePart(stats, props, {
		Name = "HoistPost",
		Size = Vector3.new(0.8, 10.3, 0.8),
		CFrame = layerCF(CFrame.new(13.2, 4.55, -3.6)),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	})
	partBetween(stats, props, "HoistArm", layerPos(Vector3.new(13.2, 9.35, -3.6)), layerPos(Vector3.new(9.55, 9.55, -3.8)), 0.46, 0.46, Palette.SecondaryWood, Enum.Material.Wood)
	partBetween(stats, props, "HoistBrace", layerPos(Vector3.new(13.0, 7.7, -3.6)), layerPos(Vector3.new(11.2, 9.25, -3.7)), 0.3, 0.3, Palette.DarkWood, Enum.Material.Wood)
	makeCylinder(stats, props, "HoistWheel", layerPos(Vector3.new(9.75, 8.45, -3.9)), "X", 1.05, 0.3, Palette.SecondaryWood, Enum.Material.Wood)
	makePart(stats, props, {
		Name = "HoistBracketA",
		Size = Vector3.new(0.1, 1.25, 0.46),
		CFrame = layerCF(CFrame.new(9.6, 8.78, -3.9)),
		Color = Palette.DarkWood,
		Material = Enum.Material.Metal,
	})
	makePart(stats, props, {
		Name = "HoistBracketB",
		Size = Vector3.new(0.1, 1.25, 0.46),
		CFrame = layerCF(CFrame.new(9.9, 8.78, -3.9)),
		Color = Palette.DarkWood,
		Material = Enum.Material.Metal,
	})

	-- Hanging cargo: rope + crate + 2 bands swing as one group from the pulley ---
	makePart(stats, props, {
		Name = "CargoRope",
		Size = Vector3.new(0.1, 2.25, 0.1),
		CFrame = layerCF(CFrame.new(9.72, 6.95, -3.9)),
		Color = Palette.ParchmentShadow,
		Material = Enum.Material.Fabric,
	})
	makePart(stats, props, {
		Name = "CargoCrate",
		Size = Vector3.new(1.85, 1.85, 1.85),
		CFrame = layerCF(CFrame.new(9.72, 4.95, -3.9)),
		Color = Palette.SecondaryWood,
		Material = Enum.Material.Wood,
	})
	makePart(stats, props, {
		Name = "CargoBandLow",
		Size = Vector3.new(1.92, 0.16, 1.92),
		CFrame = layerCF(CFrame.new(9.72, 4.27, -3.9)),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	})
	makePart(stats, props, {
		Name = "CargoBandHigh",
		Size = Vector3.new(1.92, 0.16, 1.92),
		CFrame = layerCF(CFrame.new(9.72, 5.63, -3.9)),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	})
end

local function buildLanternPost(stats: Stats, harbor: Model)
	local postFolder = Instance.new("Folder")
	postFolder.Name = "LanternPost"
	postFolder.Parent = harbor

	makePart(stats, postFolder, {
		Name = "LanternPost",
		Size = Vector3.new(0.72, 12.2, 0.72),
		CFrame = layerCF(CFrame.new(-11.2, 5.5, -2.4)),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	})
	partBetween(stats, postFolder, "LanternPostArm", layerPos(Vector3.new(-11.2, 11.35, -2.4)), layerPos(Vector3.new(-8.45, 11.55, -2.6)), 0.36, 0.36, Palette.SecondaryWood, Enum.Material.Wood)
	partBetween(stats, postFolder, "LanternPostBrace", layerPos(Vector3.new(-11.05, 10.2, -2.4)), layerPos(Vector3.new(-9.55, 11.35, -2.52)), 0.26, 0.26, Palette.DarkWood, Enum.Material.Wood)
end

--------------------------------------------------------------------------------
-- Ship
--------------------------------------------------------------------------------

local function buildShip(stats: Stats, menuFolder: Folder, nodes: { [string]: Instance }): Model
	local ship = Instance.new("Model")
	ship.Name = "Ship"
	ship.Parent = menuFolder
	nodes.Ship = ship

	-- Ship part template: CFrame is supplied by the helper from ship-space coords.
	type ShipPartProps = {
		Name: string,
		Size: Vector3,
		Color: Color3,
		Material: Enum.Material?,
		CastShadow: boolean?,
	}
	local function addPart(partProps: ShipPartProps, x: number, y: number, z: number, extra: CFrame?): Part
		return makePart(stats, ship, {
			Name = partProps.Name,
			Size = partProps.Size,
			Color = partProps.Color,
			Material = partProps.Material,
			CastShadow = partProps.CastShadow,
			CFrame = shipCF(x, y, z, extra),
		})
	end

	-- Hull ----------------------------------------------------------------------
	local hullMid = addPart({
		Name = "HullMid",
		Size = Vector3.new(7.4, 5.8, 24.0),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
		CastShadow = true,
	}, 0, 1.1, -2.0)
	addPart({
		Name = "HullBow",
		Size = Vector3.new(3.4, 5.2, 10.0),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	}, 0, 1.45, 12.5)
	-- Tapered bow cheeks: +X cheek yawed -12 deg so its bow end leans inward.
	addPart({
		Name = "HullCheekA",
		Size = Vector3.new(1.7, 5.2, 11.2),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	}, 2.55, 1.3, 8.6, CFrame.Angles(0, math.rad(-12), 0))
	addPart({
		Name = "HullCheekB",
		Size = Vector3.new(1.7, 5.2, 11.2),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	}, -2.55, 1.3, 8.6, CFrame.Angles(0, math.rad(12), 0))
	addPart({
		Name = "Prow",
		Size = Vector3.new(0.85, 6.4, 2.6),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	}, 0, 2.7, 17.0)
	addPart({
		Name = "Deck",
		Size = Vector3.new(7.2, 0.24, 23.6),
		Color = Palette.SecondaryWood,
		Material = Enum.Material.Wood,
	}, 0, 4.02, -1.8)
	addPart({
		Name = "SideRailA",
		Size = Vector3.new(0.24, 0.42, 23.6),
		Color = Palette.SecondaryWood,
		Material = Enum.Material.Wood,
	}, 3.66, 4.2, -1.8)
	addPart({
		Name = "SideRailB",
		Size = Vector3.new(0.24, 0.42, 23.6),
		Color = Palette.SecondaryWood,
		Material = Enum.Material.Wood,
	}, -3.66, 4.2, -1.8)
	local sternCastle = addPart({
		Name = "SternCastle",
		Size = Vector3.new(7.2, 3.2, 6.0),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	}, 0, 5.65, -11.5)
	addPart({
		Name = "SternTrim",
		Size = Vector3.new(7.5, 0.35, 6.3),
		Color = Palette.SecondaryWood,
		Material = Enum.Material.Wood,
	}, 0, 7.42, -11.5)
	-- Lantern bracket rising from the stern roof
	partBetween(stats, ship, "SternLanternArm", shipPoint(0, 7.9, -14.25), shipPoint(0, 9.35, -14.6), 0.2, 0.2, Palette.SecondaryWood, Enum.Material.Wood)

	-- Masts ----------------------------------------------------------------------
	local mainMast = addPart({
		Name = "MastMain",
		Size = Vector3.new(0.55, 23.3, 0.55),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	}, 0, 15.75, 0.5)
	local foreMast = addPart({
		Name = "MastFore",
		Size = Vector3.new(0.5, 19.1, 0.5),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	}, 0, 13.65, 8.0)
	local mizzenMast = addPart({
		Name = "MastMizzen",
		Size = Vector3.new(0.45, 16.7, 0.45),
		Color = Palette.DarkWood,
		Material = Enum.Material.Wood,
	}, 0, 12.45, -9.5)

	-- Yards -----------------------------------------------------------------------
	local yards = {
		{ name = "YardMainLower", w = 15.5, t = 0.34, x = 0, y = 13.2, z = 0.85 },
		{ name = "YardMainUpper", w = 11.4, t = 0.3, x = 0, y = 20.2, z = 0.8 },
		{ name = "YardMainTop", w = 7.6, t = 0.26, x = 0, y = 24.4, z = 0.75 },
		{ name = "YardForeLower", w = 13.0, t = 0.32, x = 0, y = 12.2, z = 8.35 },
		{ name = "YardForeUpper", w = 9.0, t = 0.28, x = 0, y = 18.4, z = 8.3 },
		{ name = "YardMizzen", w = 9.2, t = 0.28, x = 0, y = 16.4, z = -9.2 },
	}
	for _, y in ipairs(yards) do
		addPart({
			Name = y.name,
			Size = Vector3.new(y.w, y.t, y.t),
			Color = Palette.DarkWood,
			Material = Enum.Material.Wood,
		}, y.x, y.y, y.z)
	end

	-- Sails (cool weathered canvas; tattered strips at two lower corners) ------
	local sailColor = Palette.CoolMoonTeal:Lerp(Palette.ParchmentShadow, 0.42)
	local tatterColor = Palette.ParchmentShadow:Lerp(Palette.DeepTeal, 0.25)
	local sails = {
		{ name = "SailMainLower", w = 14.0, h = 6.0, x = 0, y = 10.03, z = 1.07, roll = 1.2, color = sailColor },
		{ name = "SailMainUpper", w = 10.4, h = 3.9, x = 0, y = 18.10, z = 1.02, roll = -1.0, color = sailColor },
		{ name = "SailMainTop", w = 6.8, h = 2.4, x = 0, y = 23.07, z = 0.97, roll = 0.8, color = sailColor },
		{ name = "SailForeLower", w = 11.8, h = 5.4, x = 0, y = 9.34, z = 8.57, roll = -1.4, color = sailColor },
		{ name = "SailForeUpper", w = 8.2, h = 3.5, x = 0, y = 16.51, z = 8.52, roll = 1.1, color = sailColor },
		{ name = "SailMizzen", w = 8.4, h = 4.6, x = 0, y = 13.96, z = -8.95, roll = -1.2, color = sailColor },
		{ name = "SailTatterMain", w = 4.0, h = 1.5, x = 4.9, y = 6.75, z = 1.1, roll = 9.0, color = tatterColor },
		{ name = "SailTatterFore", w = 3.0, h = 1.3, x = -4.2, y = 6.35, z = 8.6, roll = -11.0, color = tatterColor },
	}
	for _, s in ipairs(sails) do
		addPart({
			Name = s.name,
			Size = Vector3.new(s.w, s.h, 0.12),
			Color = s.color,
			Material = Enum.Material.Fabric,
		}, s.x, s.y, s.z, CFrame.Angles(0, 0, math.rad(s.roll)))
	end

	-- Bowsprit ---------------------------------------------------------------------
	local bowsprit = partBetween(stats, ship, "Bowsprit", shipPoint(0, 4.55, 15.0), shipPoint(0, 7.3, 25.0), 0.45, 0.45, Palette.DarkWood, Enum.Material.Wood)

	-- Flag (sways in the controller) ----------------------------------------------
	local flag = addPart({
		Name = "Flag",
		Size = Vector3.new(0.09, 1.3, 2.7),
		Color = Palette.WarmAmber,
		Material = Enum.Material.Fabric,
	}, 0, 26.55, -0.9)

	nodes.Flag = flag

	-- Rigging: thin Beams between Attachments (no extra parts) ----------------------
	local rigging = Instance.new("Folder")
	rigging.Name = "Rigging"
	rigging.Parent = ship

	local ropeColor = Palette.ParchmentShadow:Lerp(Palette.SecondaryWood, 0.4)
	local rigs = {
		{ name = "Forestay", hostA = foreMast, a = Vector3.new(0, 22.8, 8.0), hostB = bowsprit, b = Vector3.new(0, 7.2, 24.5) },
		{ name = "MainStay", hostA = mainMast, a = Vector3.new(0, 27.0, 0.5), hostB = foreMast, b = Vector3.new(0, 22.8, 8.0) },
		{ name = "MainToMizzen", hostA = mainMast, a = Vector3.new(0, 27.0, 0.5), hostB = mizzenMast, b = Vector3.new(0, 20.4, -9.5) },
		{ name = "MainBackstay", hostA = mainMast, a = Vector3.new(0, 27.0, 0.5), hostB = sternCastle, b = Vector3.new(0, 7.2, -14.2) },
		{ name = "JibStay", hostA = foreMast, a = Vector3.new(0, 17.2, 8.0), hostB = bowsprit, b = Vector3.new(0, 6.4, 21.5) },
		{ name = "ForeShroudA", hostA = foreMast, a = Vector3.new(0, 20.3, 8.0), hostB = hullMid, b = Vector3.new(3.7, 3.8, 5.0) },
		{ name = "ForeShroudB", hostA = foreMast, a = Vector3.new(0, 20.3, 8.0), hostB = hullMid, b = Vector3.new(-3.7, 3.8, 5.0) },
		{ name = "MainShroudA", hostA = mainMast, a = Vector3.new(0, 22.2, 0.5), hostB = hullMid, b = Vector3.new(3.7, 3.8, -1.5) },
		{ name = "MainShroudB", hostA = mainMast, a = Vector3.new(0, 22.2, 0.5), hostB = hullMid, b = Vector3.new(-3.7, 3.8, -1.5) },
		{ name = "MizzenBackstay", hostA = mizzenMast, a = Vector3.new(0, 20.4, -9.5), hostB = sternCastle, b = Vector3.new(3.4, 7.2, -14.2) },
	}
	for _, rig in ipairs(rigs) do
		local a0 = addAttachment(stats, rig.hostA, rig.name .. "A", shipPoint(rig.a.X, rig.a.Y, rig.a.Z))
		local a1 = addAttachment(stats, rig.hostB, rig.name .. "B", shipPoint(rig.b.X, rig.b.Y, rig.b.Z))
		addBeam(stats, rigging, rig.name, a0, a1, 0.085, ropeColor)
	end
	nodes.ShipRigging = rigging

	return ship
end

--------------------------------------------------------------------------------
-- Distant land silhouette
--------------------------------------------------------------------------------

local function buildDistantLand(stats: Stats, menuFolder: Folder, nodes: { [string]: Instance }): Model
	local land = Instance.new("Model")
	land.Name = "DistantLand"
	land.Parent = menuFolder
	nodes.DistantLand = land

	-- Desaturated storm-slate rock tones close to the night horizon (no teal slabs).
	local rockCharcoal = Color3.fromRGB(10, 19, 25)
	local rockSlate = Color3.fromRGB(20, 28, 34)
	local rockRidge = Color3.fromRGB(29, 37, 43)

	local function rockChunk(
		name: string,
		size: Vector3,
		x: number,
		y: number,
		z: number,
		yawDeg: number,
		rollDeg: number,
		color: Color3
	): Part
		return makePart(stats, land, {
			Name = name,
			Size = size,
			CFrame = layerCF(
				CFrame.new(x, y, z)
					* CFrame.Angles(0, math.rad(yawDeg), 0)
					* CFrame.Angles(0, 0, math.rad(rollDeg))
			),
			Color = color,
			Material = Enum.Material.Slate,
			CastShadow = false,
		})
	end

	local function rockWedge(
		name: string,
		size: Vector3,
		x: number,
		y: number,
		z: number,
		yawDeg: number,
		rollDeg: number,
		color: Color3
	): WedgePart
		local wedge = Instance.new("WedgePart")
		wedge.Name = name
		wedge.Anchored = true
		wedge.CanCollide = false
		wedge.CanQuery = false
		wedge.CanTouch = false
		wedge.CastShadow = false
		wedge.Reflectance = 0
		wedge.Material = Enum.Material.Slate
		wedge.Color = color
		wedge.TopSurface = Enum.SurfaceType.Smooth
		wedge.BottomSurface = Enum.SurfaceType.Smooth
		wedge.Size = size
		wedge.CFrame = layerCF(
			CFrame.new(x, y, z)
				* CFrame.Angles(0, math.rad(yawDeg), 0)
				* CFrame.Angles(0, 0, math.rad(rollDeg))
		)
		wedge.Parent = land
		stats.parts += 1
		return wedge
	end

	-- Distant stormy headlands: clustered, rolled rock chunks + wedge peaks pushed back
	-- to z ~150-190 (inside the 360 x 280 water plane) so the horizon reads as natural
	-- jagged coastline instead of a flat rectangle behind the ship.
	-- Left headland (screen-left / +X). Bases run well below the -5.2 wave troughs.
	rockChunk("HeadlandLeftBase", Vector3.new(26, 7.5, 15), 64, -2.3, 160, -12, 3, rockSlate)
	rockChunk("HeadlandLeftSpine", Vector3.new(18, 11, 12), 55, -0.6, 156, 18, -4, rockCharcoal)
	rockWedge("HeadlandLeftPeakA", Vector3.new(14, 12, 16), 48, -0.2, 158, 20, 4, rockRidge)
	rockWedge("HeadlandLeftPeakB", Vector3.new(10, 11, 12), 73, -0.5, 168, -35, -3, rockSlate)
	rockChunk("HeadlandLeftToe", Vector3.new(14, 4.5, 10), 40, -3.9, 150, 28, 2, rockCharcoal)
	rockWedge("HeadlandLeftSlope", Vector3.new(18, 10, 12), 84, -1.0, 172, -20, 0, rockCharcoal)

	-- Right headland (screen-right / -X, behind the moored ship at a distance).
	rockChunk("HeadlandRightBase", Vector3.new(25, 7, 15), -74, -2.5, 164, 10, -2, rockSlate)
	rockChunk("HeadlandRightSpine", Vector3.new(17, 11.5, 12), -63, -0.4, 158, -16, 3, rockCharcoal)
	rockWedge("HeadlandRightPeak", Vector3.new(13, 13, 15), -56, -0.1, 160, -18, -3, rockRidge)
	rockWedge("HeadlandRightSlope", Vector3.new(15, 12, 12), -87, -0.3, 170, 25, 2, rockSlate)
	rockChunk("HeadlandRightToe", Vector3.new(13, 4.2, 9), -46, -4.0, 151, -30, 2, rockCharcoal)
	rockWedge("HeadlandRightFar", Vector3.new(19, 12, 13), -100, -2.0, 178, 15, 0, rockCharcoal)

	-- Low far ridge fragments filling the deepest horizon (kept subtle, below lighthouse).
	rockWedge("FarRidgeA", Vector3.new(26, 8, 12), 12, -3.2, 184, 8, 2, rockCharcoal)
	rockWedge("FarRidgeB", Vector3.new(22, 7, 11), -20, -3.4, 188, -14, -2, rockSlate)

	-- Sea stack: low jagged rock cluster with a wedge crown.
	rockChunk("SeaStackBase", Vector3.new(7, 5, 5), 44, -3.5, 70, 22, 4, rockCharcoal)
	rockWedge("SeaStackCrown", Vector3.new(5, 6.2, 5), 44, 2.0, 70, 22, -5, rockSlate)
	rockChunk("SeaStackFoot", Vector3.new(3.4, 4.0, 2.8), 47.4, -3.8, 72, -18, 3, rockCharcoal)

	-- Lighthouse landmark comes from the uploaded MenuLighthouseModel GLB in
	-- buildExtraHarborModels (placed far out in the right-hand sea).

	-- The moon is rendered natively by the skybox (MenuLightingSpec.Sky, driven by
	-- MenuSceneController.applyLighting); no 3D moon part is built here.

	return land
end

--------------------------------------------------------------------------------
-- Foreground framing (intentionally empty: old near-camera procedural piling
-- was removed per user request now that the detailed Tripo pier is in place)
--------------------------------------------------------------------------------

local function hideBaseParts(container: Instance?, except: Instance?)
	if container == nil then
		return
	end
	for _, d in ipairs(container:GetDescendants()) do
		if d ~= except and d:IsA("BasePart") then
			d.Transparency = 1
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		elseif d ~= except and d:IsA("Beam") then
			d.Enabled = false
		elseif d:IsA("PointLight") or d:IsA("SpotLight") then
			d.Enabled = false
		end
	end
end

local function buildTitleModelShip(stats: Stats, menuFolder: Folder, nodes: { [string]: Instance }): MeshPart?
	local cfg = Layout.ShipModel
	if cfg == nil then
		return nil
	end
	local template = ReplicatedStorage:FindFirstChild(cfg.ModelName)
	if template == nil then
		return nil
	end
	local templateMesh = if template:IsA("MeshPart") then template else template:FindFirstChildWhichIsA("MeshPart", true)
	if templateMesh == nil then
		return nil
	end
	local mesh = templateMesh:Clone()
	mesh.Name = "ModelShipMesh"
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.CanTouch = false
	mesh.CanQuery = false
	mesh.CastShadow = true
	-- River/rigging cloth faces are thin single-sided sheets in the GLB; render
	-- both sides so sails stay visible when the harbor view swings behind them.
	pcall(function()
		(mesh :: any).DoubleSided = true
	end)
	mesh.Size = templateMesh.Size * cfg.Scale
	mesh.CFrame = layerCF(CFrame.new(cfg.CenterLocal) * CFrame.Angles(0, math.rad(cfg.YawDegrees or 0), 0))
	local appearance = mesh:FindFirstChildOfClass("SurfaceAppearance")
	if appearance ~= nil then
		if cfg.ColorMap ~= nil then
			pcall(function()
				appearance.ColorMap = cfg.ColorMap
			end)
		end
		if cfg.ClearDetailMaps then
			pcall(function()
				appearance.NormalMap = ""
				appearance.RoughnessMap = ""
				appearance.MetalnessMap = ""
			end)
		end
		if cfg.TintColor ~= nil then
			pcall(function()
				appearance.Color = cfg.TintColor
			end)
		end
	elseif cfg.TintColor ~= nil then
		mesh.Color = cfg.TintColor
	end
	mesh.Parent = menuFolder
	stats.parts += 1
	nodes.ModelShip = mesh

	-- Soft warm ship lighting (travels with the wave-riding mesh): warm-white
	-- deck lantern fill that brings out the wood/gold without turning the ship
	-- orange like the dock lantern key light.
	local function addWarmShipLight(name: string, position: Vector3, brightness: number, range: number)
		local attachment = Instance.new("Attachment")
		attachment.Name = name
		attachment.Position = position
		attachment.Parent = mesh
		local light = Instance.new("PointLight")
		light.Name = name .. "Light"
		light.Color = Color3.fromRGB(255, 226, 196)
		light.Brightness = brightness
		light.Range = range
		light.Shadows = false
		light.Enabled = true
		light.Parent = attachment
		stats.lights += 1
	end
	local scaledHeight = mesh.Size.Y
	local scaledLength = mesh.Size.Z
	addWarmShipLight("ShipWarmStern", Vector3.new(0, -scaledHeight * 0.09, -scaledLength * 0.22), 0.55, 20)
	addWarmShipLight("ShipWarmDeck", Vector3.new(0, -scaledHeight * 0.10, scaledLength * 0.03), 0.36, 15)

	-- Replace the procedural placeholder silhouette and its floating stern
	-- lantern glow with the imported detailed ship model.
	hideBaseParts(nodes.Ship)
	if nodes.ShipLantern ~= nil then
		hideBaseParts(nodes.ShipLantern)
	end
	if nodes.ShipLanternLight ~= nil then
		nodes.ShipLanternLight.Enabled = false
	end
	return mesh
end

local function buildForeground(stats: Stats, menuFolder: Folder, nodes: { [string]: Instance }): Model
	local fg = Instance.new("Model")
	fg.Name = "Foreground"
	fg.Parent = menuFolder
	nodes.Foreground = fg
	return fg
end

--------------------------------------------------------------------------------
-- Lanterns (2 warm PointLights + 1 cool SpotLight) and water
--------------------------------------------------------------------------------

type SwayGroup = {
	folder: Instance,
	pivotWorld: Vector3,
	parts: { BasePart },
	ampPitchDeg: number,
	ampRollDeg: number,
	ampYawDeg: number,
	frequency: number,
	phase: number,
}

local function registerSwayGroup(scene: BuiltScene, group: SwayGroup)
	local pivot = CFrame.new(group.pivotWorld)
	for _, part in ipairs(group.parts) do
		table.insert(scene.sway, {
			part = part,
			pivot = pivot,
			offset = pivot:Inverse() * part.CFrame,
			ampPitch = math.rad(group.ampPitchDeg),
			ampRoll = math.rad(group.ampRollDeg),
			ampYaw = math.rad(group.ampYawDeg),
			frequency = group.frequency,
			phase = group.phase,
		})
	end
end

local function buildLanterns(stats: Stats, menuFolder: Folder, nodes: { [string]: Instance }, scene: BuiltScene)
	local lanterns = Instance.new("Folder")
	lanterns.Name = "Lanterns"
	lanterns.Parent = menuFolder
	nodes.Lanterns = lanterns

	local warmLights: { PointLight } = scene.lights.warm

	-- Dock lantern (key light). The Tripo pier model includes its own detailed
	-- lantern mesh/arm, so when the model is active we only place the warm
	-- PointLight at the mesh lantern position; the legacy procedural lantern
	-- mesh + sway remain for the fallback dock.
	local dockLantern = Instance.new("Model")
	dockLantern.Name = "DockLantern"
	dockLantern.Parent = lanterns
	nodes.DockLantern = dockLantern

	local keyLight = Instance.new("PointLight")
	keyLight.Name = "KeyLanternLight"
	keyLight.Color = Layout.KeyLantern.Color or Palette.WarmAmber
	keyLight.Brightness = Layout.KeyLantern.Brightness
	keyLight.Range = Layout.KeyLantern.Range
	keyLight.Shadows = false
	keyLight.Enabled = true
	keyLight:SetAttribute("BaseBrightness", Layout.KeyLantern.Brightness)

	local useModelLantern = nodes.Pier ~= nil
		and Layout.Pier ~= nil
		and Layout.Pier.UseModelLantern == true
	if useModelLantern then
		local glassPos = layerPos(Layout.Pier.LanternLocal)
		local glass = makePart(stats, dockLantern, {
			Name = "Glass",
			Size = Vector3.new(0.12, 0.12, 0.12),
			CFrame = CFrame.new(glassPos),
			Color = Palette.WarmAmber,
			Material = Enum.Material.Neon,
			Transparency = 1,
		})
		glass:SetAttribute("ModelLantern", true)
		keyLight.Parent = glass
		nodes.KeyLanternHost = glass
	else
		local hookPos = layerPos(Layout.KeyLantern.HookLocal)
		local glassPos = layerPos(Layout.KeyLantern.PositionLocal)

		-- Fixed hook eye on the arm
		local hook = makeCylinder(stats, dockLantern, "Hook", hookPos, "X", 0.34, 0.12, Palette.AgedGold, Enum.Material.Metal)
		hook.CFrame = hook.CFrame * CFrame.Angles(0, math.rad(90), 0) -- ring faces the front

		local chain = makePart(stats, dockLantern, {
			Name = "Chain",
			Size = Vector3.new(0.08, 0.47, 0.08),
			CFrame = CFrame.new(Vector3.new(glassPos.X, glassPos.Y + 0.905, glassPos.Z)),
			Color = Palette.DarkWood,
			Material = Enum.Material.Metal,
		})
		local cap = makePart(stats, dockLantern, {
			Name = "Cap",
			Size = Vector3.new(0.62, 0.24, 0.62),
			CFrame = CFrame.new(Vector3.new(glassPos.X, glassPos.Y + 0.55, glassPos.Z)),
			Color = Palette.DarkWood,
			Material = Enum.Material.Metal,
		})
		local base = makePart(stats, dockLantern, {
			Name = "Base",
			Size = Vector3.new(0.58, 0.18, 0.58),
			CFrame = CFrame.new(Vector3.new(glassPos.X, glassPos.Y - 0.50, glassPos.Z)),
			Color = Palette.DarkWood,
			Material = Enum.Material.Metal,
		})
		local glass = makePart(stats, dockLantern, {
			Name = "Glass",
			Size = Vector3.new(0.48, 0.86, 0.48),
			CFrame = CFrame.new(glassPos),
			Color = Palette.WarmAmber,
			Material = Enum.Material.Neon,
			Transparency = 0.1,
		})
		keyLight.Parent = glass

		local swayCfg = Motion.Sway.DockLantern
		registerSwayGroup(scene, {
			folder = dockLantern,
			pivotWorld = hookPos,
			parts = { chain, cap, glass, base },
			ampPitchDeg = swayCfg.PitchDegrees,
			ampRollDeg = swayCfg.RollDegrees,
			ampYawDeg = 0,
			frequency = swayCfg.Frequency,
			phase = swayCfg.Phase,
		})
	end

	local keyGlowPos = if useModelLantern then layerPos(Layout.Pier.LanternLocal) else layerPos(Layout.KeyLantern.PositionLocal)
	local keyColor = Color3.fromRGB(255, 178, 92)
	local keyCore = addLightGlow(
		stats,
		dockLantern,
		"KeyLantern",
		keyGlowPos,
		keyColor,
		if useModelLantern then 0.26 else 0.28,
		0.52,
		0.78
	)
	nodes.KeyLanternCore = keyCore
	stats.lights += 1
	table.insert(warmLights, keyLight)
	nodes.KeyLanternLight = keyLight

	-- Ship stern lantern (second warm light, distant depth accent) --------------
	local shipLantern = Instance.new("Model")
	shipLantern.Name = "ShipLantern"
	shipLantern.Parent = lanterns
	nodes.ShipLantern = shipLantern

	local shipGlassPos = SHIP_CF:PointToWorldSpace(SHIP_LANTERN_SHIP_SPACE)
	local shipGlass = makePart(stats, shipLantern, {
		Name = "Glass",
		Size = Vector3.new(0.42, 0.58, 0.42),
		CFrame = CFrame.new(shipGlassPos),
		Color = Palette.WarmAmber,
		Material = Enum.Material.Neon,
		Transparency = 0.1,
	})
	addLightGlow(stats, shipLantern, "ShipLantern", shipGlassPos, Color3.fromRGB(255, 178, 92), 0.22, 0.46, 0.70)
	makePart(stats, shipLantern, {
		Name = "Chain",
		Size = Vector3.new(0.07, 0.38, 0.07),
		CFrame = CFrame.new(shipGlassPos + Vector3.new(0, 0.62, 0)),
		Color = Palette.DarkWood,
		Material = Enum.Material.Metal,
	})
	makePart(stats, shipLantern, {
		Name = "Cap",
		Size = Vector3.new(0.56, 0.18, 0.56),
		CFrame = CFrame.new(shipGlassPos + Vector3.new(0, 0.38, 0)),
		Color = Palette.DarkWood,
		Material = Enum.Material.Metal,
	})
	makePart(stats, shipLantern, {
		Name = "Base",
		Size = Vector3.new(0.5, 0.14, 0.5),
		CFrame = CFrame.new(shipGlassPos - Vector3.new(0, 0.35, 0)),
		Color = Palette.DarkWood,
		Material = Enum.Material.Metal,
	})
	local shipLight = Instance.new("PointLight")
	shipLight.Name = "ShipLanternLight"
	shipLight.Color = Palette.WarmAmber
	shipLight.Brightness = Layout.ShipLantern.Brightness
	shipLight.Range = Layout.ShipLantern.Range
	shipLight.Shadows = false
	shipLight.Enabled = true
	shipLight:SetAttribute("BaseBrightness", Layout.ShipLantern.Brightness)
	shipLight.Parent = shipGlass
	stats.lights += 1
	table.insert(warmLights, shipLight)
	nodes.ShipLanternLight = shipLight

	-- Cool moon / teal fill from the flank opposite the warm key ----------------
	local moonHolderPos = layerPos(Layout.MoonFill.PositionLocal)
	local moonTarget = layerPos(Layout.MoonFill.TargetLocal)
	local moonHolder = makePart(stats, lanterns, {
		Name = "MoonFill",
		Size = Vector3.new(0.4, 0.4, 0.4),
		CFrame = CFrame.lookAt(moonHolderPos, moonTarget),
		Color = Palette.CoolMoonTeal,
		Material = Enum.Material.SmoothPlastic,
		Transparency = 1,
	})
	local moonLight = Instance.new("SpotLight")
	moonLight.Name = "MoonFillLight"
	moonLight.Color = Palette.CoolMoonTeal
	moonLight.Brightness = Layout.MoonFill.Brightness
	moonLight.Range = Layout.MoonFill.Range
	moonLight.Angle = Layout.MoonFill.Angle
	moonLight.Face = Enum.NormalId.Front
	moonLight.Shadows = false
	moonLight.Enabled = true
	moonLight.Parent = moonHolder
	stats.lights += 1
	scene.lights.cool = moonLight
	nodes.MoonFill = moonHolder
	nodes.MoonFillLight = moonLight
end

local function buildWaveField(
	stats: Stats,
	menuFolder: Folder,
	nodes: { [string]: Instance }
): (MeshPart?, WaterWaveField?, MeshPart?)
	local grid = Layout.Water.WaveGrid
	local cols = grid.CellsX
	local rows = grid.CellsZ
	local row = cols + 1
	local count = row * (rows + 1)
	local size = Layout.Water.Size
	local halfW = size.X * 0.5
	local halfD = size.Z * 0.5
	local cellX = size.X / cols
	local cellZ = size.Z / rows

	local positions = table.create(count)
	local normals = table.create(count)
	local baseX = table.create(count)
	local baseZ = table.create(count)
	for iz = 0, rows do
		local z = -halfD + iz * cellZ
		for ix = 0, cols do
			local idx = iz * row + ix + 1
			local x = -halfW + ix * cellX
			baseX[idx] = x
			baseZ[idx] = z
			positions[idx] = Vector3.new(x, 0, z)
			normals[idx] = Vector3.new(0, 1, 0)
		end
	end

	-- Tiled UVs for the caustic overlay mesh (texture repeat set by its Texture child).
	local tileStuds = Motion.Water.CausticTileStuds or 44
	local invTile = 1 / tileStuds
	local uvs: { Vector2 } = table.create(count)
	for j = 1, count do
		uvs[j] = Vector2.new(baseX[j] * invTile, baseZ[j] * invTile)
	end

	local waveCfg = Motion.Water.Waves
	local waveCount = #waveCfg
	local kx = table.create(waveCount)
	local kz = table.create(waveCount)
	local omega = table.create(waveCount)
	local amp = table.create(waveCount)
	local phase = table.create(waveCount)
	local ampSum = 0.0
	for i, w in ipairs(waveCfg) do
		local mag = math.sqrt(w.Dir.X * w.Dir.X + w.Dir.Y * w.Dir.Y)
		local dx = if mag > 0 then w.Dir.X / mag else 1
		local dz = if mag > 0 then w.Dir.Y / mag else 0
		local k = 2 * math.pi / w.Length
		kx[i] = k * dx
		kz[i] = k * dz
		omega[i] = k * w.Speed
		amp[i] = w.Amplitude
		phase[i] = w.Phase
		ampSum += w.Amplitude
	end
	local invAmp = if ampSum > 0 then 1 / ampSum else 1

	-- Preallocated crest-to-trough tint LUT (dark trough -> storm teal -> restrained sheen).
	local colorSteps = 32
	local colorLut: { Color3 } = table.create(colorSteps)
	local troughColor = Motion.Water.WaveTroughColor or Color3.fromRGB(8, 22, 34)
	local crestColor = Motion.Water.WaveCrestColor or Color3.fromRGB(26, 62, 82)
	local highlightColor = Motion.Water.WaveHighlightColor or Color3.fromRGB(44, 82, 96)
	for i = 1, colorSteps do
		local f = (i - 1) / (colorSteps - 1)
		if f <= 0.78 then
			colorLut[i] = troughColor:Lerp(crestColor, f / 0.78)
		else
			colorLut[i] = crestColor:Lerp(highlightColor, ((f - 0.78) / 0.22) * 0.35)
		end
	end
	local colors: { Color3 } = table.create(count, colorLut[1])
	local alphas: { number } = table.create(count, 1)

	local okMesh, em = pcall(function()
		local mesh = AssetService:CreateEditableMesh()
		assert(mesh ~= nil, "CreateEditableMesh returned nil")
		return mesh
	end)
	if not okMesh or em == nil then
		warn("[MenuSceneBuilder] water wave mesh unavailable: " .. tostring(em))
		return nil, nil
	end

	local okBuild, wavePart, waveField, waveCaustic = pcall(function()
		local mesh = em :: any
		local vertexIds = mesh:BatchAdd(Enum.MeshAttribute.Vertex, positions)
		local normalIds = mesh:BatchAdd(Enum.MeshAttribute.Normal, normals)
		local colorIds = mesh:BatchAdd(Enum.MeshAttribute.Color, colors, alphas)
		local triFaces = {}
		local cornerNormals = {}
		local cornerColors = {}
		for iz = 0, rows - 1 do
			for ix = 0, cols - 1 do
				local a = iz * row + ix + 1
				local b = a + 1
				local c = a + row + 1
				local d = a + row
				triFaces[#triFaces + 1] = { vertexIds[a], vertexIds[c], vertexIds[b] }
				triFaces[#triFaces + 1] = { vertexIds[a], vertexIds[d], vertexIds[c] }
				cornerNormals[#cornerNormals + 1] = { normalIds[a], normalIds[c], normalIds[b] }
				cornerNormals[#cornerNormals + 1] = { normalIds[a], normalIds[d], normalIds[c] }
				cornerColors[#cornerColors + 1] = { colorIds[a], colorIds[c], colorIds[b] }
				cornerColors[#cornerColors + 1] = { colorIds[a], colorIds[d], colorIds[c] }
			end
		end
		local faceIds = mesh:BatchAdd(Enum.MeshAttribute.Face, triFaces)
		mesh:BatchSetFaceAttributes(faceIds, cornerNormals)
		mesh:BatchSetFaceAttributes(faceIds, cornerColors)

		local part = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), {
			CollisionFidelity = Enum.CollisionFidelity.Default,
			RenderFidelity = Enum.RenderFidelity.Automatic,
		})
		part.Name = "MenuWaterWaves"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.SmoothPlastic
		part.Color = Color3.new(1, 1, 1) -- tints come from the crest-to-trough vertex colors
		part.Reflectance = Motion.Water.WaveReflectance or 0.16
		part.Transparency = Motion.Water.WaveTransparency or 0.22
		part.CFrame = layerCF(CFrame.new(Layout.Water.WaveCenterLocal))
		pcall(function()
			part.DoubleSided = true
		end)
		part.Parent = menuFolder
		stats.parts += 1
		nodes.MenuWaterWaves = part

		local field: WaterWaveField = {
			mesh = mesh,
			vertexIds = vertexIds,
			normalIds = normalIds,
			positions = positions,
			normals = normals,
			baseX = baseX,
			baseZ = baseZ,
			count = count,
			waveCount = waveCount,
			kx = kx,
			kz = kz,
			omega = omega,
			amp = amp,
			phase = phase,
			colorIds = colorIds,
			colors = colors,
			colorLut = colorLut,
			colorSteps = colorSteps,
			invAmp = invAmp,
			causticMesh = nil,
			causticVertexIds = nil,
			causticNormalIds = nil,
			causticTexture = nil,
		}

		-- Wave-following caustic overlay: matching EditableMesh + a legacy Texture child on
		-- a fully transparent MeshPart. Texture.OffsetStudsU/V are runtime-writable, unlike
		-- SurfaceAppearance.ColorMap (plugin-only capability). Failure here only drops the
		-- overlay, never the wave surface.
		local okCaustic, causticPart = pcall(function()
			local cmesh = AssetService:CreateEditableMesh()
			assert(cmesh ~= nil, "CreateEditableMesh returned nil")
			local cVertexIds = cmesh:BatchAdd(Enum.MeshAttribute.Vertex, positions)
			local cNormalIds = cmesh:BatchAdd(Enum.MeshAttribute.Normal, normals)
			local cUvIds = cmesh:BatchAdd(Enum.MeshAttribute.UV, uvs)
			local cFaces = {}
			local cCornerNormals = {}
			local cCornerUvs = {}
			for iz = 0, rows - 1 do
				for ix = 0, cols - 1 do
					local a = iz * row + ix + 1
					local b = a + 1
					local c = a + row + 1
					local d = a + row
					cFaces[#cFaces + 1] = { cVertexIds[a], cVertexIds[c], cVertexIds[b] }
					cFaces[#cFaces + 1] = { cVertexIds[a], cVertexIds[d], cVertexIds[c] }
					cCornerNormals[#cCornerNormals + 1] = { cNormalIds[a], cNormalIds[c], cNormalIds[b] }
					cCornerNormals[#cCornerNormals + 1] = { cNormalIds[a], cNormalIds[d], cNormalIds[c] }
					cCornerUvs[#cCornerUvs + 1] = { cUvIds[a], cUvIds[c], cUvIds[b] }
					cCornerUvs[#cCornerUvs + 1] = { cUvIds[a], cUvIds[d], cUvIds[c] }
				end
			end
			local cFaceIds = cmesh:BatchAdd(Enum.MeshAttribute.Face, cFaces)
			cmesh:BatchSetFaceAttributes(cFaceIds, cCornerNormals)
			cmesh:BatchSetFaceAttributes(cFaceIds, cCornerUvs)

			local part = AssetService:CreateMeshPartAsync(Content.fromObject(cmesh), {
				CollisionFidelity = Enum.CollisionFidelity.Default,
				RenderFidelity = Enum.RenderFidelity.Automatic,
			})
			local lift = Motion.Water.CausticLift or 0.06
			part.Name = "MenuWaterCaustics"
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Material = Enum.Material.SmoothPlastic
			part.Color = Color3.fromRGB(18, 34, 44) -- neutral dark base; part itself is invisible
			part.Reflectance = 0
			part.Transparency = 1 -- base invisible: only the Texture child renders
			part.CFrame = layerCF(CFrame.new(Layout.Water.WaveCenterLocal + Vector3.new(0, lift, 0)))
			pcall(function()
				part.DoubleSided = true
			end)

			local colorMap = MenuSceneConfig.ReusedTextures.WaterCausticsA
			assert(type(colorMap) == "string" and colorMap ~= "", "WaterCausticsA asset missing")
			local texture = Instance.new("Texture")
			texture.Name = "CausticLines"
			texture.Face = Enum.NormalId.Top
			texture.Texture = colorMap
			texture.StudsPerTileU = tileStuds
			texture.StudsPerTileV = tileStuds
			texture.OffsetStudsU = 0
			texture.OffsetStudsV = 0
			texture.Color3 = Motion.Water.CausticColor or Color3.fromRGB(205, 222, 232)
			texture.Transparency = Motion.Water.CausticTransparency or 0.26
			texture.Parent = part
			part.Parent = menuFolder
			stats.parts += 1
			nodes.MenuWaterCaustics = part
			nodes.WaterCausticLines = texture

			field.causticMesh = cmesh
			field.causticVertexIds = cVertexIds
			field.causticNormalIds = cNormalIds
			field.causticTexture = texture
			return part
		end)
		if not okCaustic then
			warn("[MenuSceneBuilder] water caustic overlay failed: " .. tostring(causticPart))
			causticPart = nil
		end
		return part, field, causticPart
	end)

	if not okBuild or wavePart == nil then
		warn("[MenuSceneBuilder] water wave mesh failed: " .. tostring(wavePart))
		pcall(function()
			(em :: any):Destroy()
		end)
		return nil, nil, nil
	end

	return wavePart :: any, waveField :: any, waveCaustic :: any
end

local function buildWater(
	stats: Stats,
	menuFolder: Folder,
	assets: { [string]: any },
	used: { [string]: string? },
	nodes: { [string]: Instance },
	scene: BuiltScene
)
	-- Deep storm-teal body plane sits just below the wave troughs; the animated wave mesh
	-- above it provides the visible undulation while these scrolling texture layers supply
	-- the caustic shimmer / ripple detail (retuned darker and far less white than before).
	local water = makePart(stats, menuFolder, {
		Name = "MenuWater",
		Size = Layout.Water.Size,
		CFrame = layerCF(CFrame.new(Layout.Water.CenterLocal)),
		Color = Color3.fromRGB(16, 44, 64),
		Material = Enum.Material.SmoothPlastic,
		Reflectance = 0.24,
	})
	nodes.MenuWater = water

	local overlayId = normalizeAsset(assets[AssetKeys.WaterOverlay]) or MenuSceneConfig.ReusedTextures.WaterOverlay
	used[AssetKeys.WaterOverlay] = overlayId

	local function addWaterTexture(
		name: string,
		textureId: string,
		tileStuds: number,
		color: Color3,
		transparency: number
	): Texture
		local layer = Instance.new("Texture")
		layer.Name = name
		layer.Face = Enum.NormalId.Top
		layer.Texture = textureId
		layer.StudsPerTileU = tileStuds
		layer.StudsPerTileV = tileStuds
		layer.OffsetStudsU = 0
		layer.OffsetStudsV = 0
		layer.Color3 = color
		layer.Transparency = transparency
		layer.Parent = water
		return layer
	end

	local texture = addWaterTexture(
		"MoonRipples",
		overlayId,
		Motion.Water.StudsPerTile.X,
		Color3.fromRGB(128, 174, 200),
		0.30
	)
	local extraLayers = {}
	local reused = MenuSceneConfig.ReusedTextures
	if reused.WaterDetailV3 ~= nil and reused.WaterDetailV3 ~= "" then
		local layer = addWaterTexture("StormDetailV3", reused.WaterDetailV3, 13, Color3.fromRGB(110, 160, 188), 0.50)
		table.insert(extraLayers, { texture = layer, speed = Vector2.new(0.021, 0.006), tile = Vector2.new(13, 13) })
	end

	local wavePart, waveField, causticPart = buildWaveField(stats, menuFolder, nodes)

	scene.water.part = water
	scene.water.meshPart = wavePart
	scene.water.caustics = causticPart
	scene.water.wave = waveField
	scene.water.texture = texture
	scene.water.extra = extraLayers
	nodes.WaterTexture = texture
end

--------------------------------------------------------------------------------
-- Camera markers
--------------------------------------------------------------------------------

local function buildCameraMarkers(stats: Stats, menuFolder: Folder, nodes: { [string]: Instance })
	local folder = Instance.new("Folder")
	folder.Name = "CameraMarkers"
	folder.Parent = menuFolder
	nodes.CameraMarkers = folder

	local function marker(name: string, cf: CFrame, fov: number?, lookAt: boolean?)
		local part = makePart(stats, folder, {
			Name = name,
			Size = Vector3.new(0.6, 0.6, 0.6),
			CFrame = cf,
			Color = Palette.CoolMoonTeal,
			Material = Enum.Material.SmoothPlastic,
			Transparency = 1,
		})
		if fov ~= nil then
			part:SetAttribute("FieldOfView", fov)
		end
		part:SetAttribute("LookAt", lookAt == true)
		return part
	end

	nodes.MapCloseCamera = marker("MapCloseCamera", CamCfg.CloseCFrame, CamCfg.CloseFOV, false)
	nodes.MenuRevealCamera = marker("MenuRevealCamera", CamCfg.RevealCFrame, CamCfg.RevealFOV, false)
	nodes.MenuLookAt = marker("MenuLookAt", CamCfg.LookAtCFrame, nil, true)
end

--------------------------------------------------------------------------------
-- Public: build
--------------------------------------------------------------------------------

local MenuSceneBuilder = {}

function MenuSceneBuilder.build(parent: Instance?, assets: { [string]: any }?): BuiltScene
	local targetParent: Instance = parent or workspace
	local assetTable: { [string]: any } = assets or {}
	local overhaul = workspace:GetAttribute("TT_GameplayExperience")=="SubmarineV12"

	-- Idempotent re-build: drop any stale MenuScene folder first.
	local existing = targetParent:FindFirstChild(MenuSceneConfig.FolderName)
	if existing ~= nil then
		existing:Destroy()
	end

	local stats: Stats = { parts = 0, beams = 0, lights = 0, attachments = 0, guiObjects = 0 }
	local usedAssets: { [string]: string? } = {}
	local nodes: { [string]: Instance } = {}

	local folder = Instance.new("Folder")
	folder.Name = MenuSceneConfig.FolderName

	local scene: BuiltScene = nil :: any

	local function setBoardArtVisible(visible: boolean)
		if scene.destroyed then
			return
		end
		local surface = nodes.HeroBoardSurface
		if surface:IsA("SurfaceGui") then
			surface.Enabled = visible
		end
	end

	local function setBoardLogoVisible(visible: boolean)
		if scene.destroyed then
			return
		end
		local surface = nodes.HeroBoardSurface
		if surface == nil then
			return
		end
		for _, name in ipairs({ "TitleLogo", "TitleLogoOutline", "TitleLogoShadow", "Emblem", "FallbackWordmark", "FallbackEmblem" }) do
			local node = (surface :: any):FindFirstChild(name, true)
			if node ~= nil and node:IsA("GuiObject") then
				node.Visible = visible
			end
		end
	end

	local function destroy()
		if scene.destroyed then
			return
		end
		scene.destroyed = true
		table.clear(scene.sway)
		if scene.overhaulHeroMotion then table.clear(scene.overhaulHeroMotion) end
		if folder.Parent ~= nil then
			folder:Destroy()
		end
	end

	scene = {
		folder = folder,
		parent = targetParent,
		origin = ORIGIN,
		nodes = nodes,
		boardSurface = nil :: any,
		lights = { warm = {}, cool = nil :: any },
		water = { part = nil :: any, meshPart = nil :: any, caustics = nil :: any, texture = nil :: any, extra = {}, wave = nil :: any },
		shipRide = nil,
		overhaulHeroMotion = if overhaul then {} else nil,
		sway = {},
		usedAssets = usedAssets,
		closeCameraCFrame = CamCfg.CloseCFrame,
		revealCameraCFrame = CamCfg.RevealCFrame,
		lookAtCFrame = CamCfg.LookAtCFrame,
		closeFOV = CamCfg.CloseFOV,
		revealFOV = CamCfg.RevealFOV,
		stats = stats,
		destroyed = false,
		setBoardArtVisible = setBoardArtVisible,
		setBoardLogoVisible = setBoardLogoVisible,
		destroy = destroy,
	}
	nodes.MenuScene = folder

	-- Camera markers -------------------------------------------------------------
	buildCameraMarkers(stats, folder, nodes)

	-- HeroBoard ------------------------------------------------------------------
	buildHeroBoard(stats, folder, assetTable, usedAssets, nodes)

	-- Harbor (new Tripo pier model; legacy procedural dock/props fallback) ------
	local harbor = Instance.new("Model")
	harbor.Name = "Harbor"
	harbor.Parent = folder
	nodes.Harbor = harbor
	local pierBuilt = buildPier(stats, harbor, nodes)
	if not pierBuilt then
		buildDock(stats, harbor)
		buildProps(stats, harbor)
		buildLanternPost(stats, harbor)
	end

	-- Ship -----------------------------------------------------------------------
	local ship = if overhaul then nil else buildShip(stats, folder, nodes)

	-- Ship flag sway (pivot at the main mast top) --------------------------------
	local flag = nodes.Flag
	if flag and flag:IsA("BasePart") and ship then
		local flagCfg = Motion.Sway.Flag
		registerSwayGroup(scene, {
			folder = ship,
			pivotWorld = shipPoint(0, 27.2, 0.5),
			parts = { flag },
			ampPitchDeg = 1.5,
			ampRollDeg = flagCfg.RollDegrees,
			ampYawDeg = flagCfg.YawDegrees,
			frequency = flagCfg.Frequency,
			phase = flagCfg.Phase,
		})
	end

	-- Hanging cargo (rope + crate + 2 bands) swings from the pulley centre -------
	local propsFolder = harbor:FindFirstChild("Props")
	if propsFolder ~= nil then
		local rope = propsFolder:FindFirstChild("CargoRope")
		local cargo = propsFolder:FindFirstChild("CargoCrate")
		local bandA = propsFolder:FindFirstChild("CargoBandLow")
		local bandB = propsFolder:FindFirstChild("CargoBandHigh")
		local cargoParts: { BasePart } = {}
		for _, inst in ipairs({ rope, cargo, bandA, bandB }) do
			if inst ~= nil and inst:IsA("BasePart") then
				table.insert(cargoParts, inst)
			end
		end
		if #cargoParts == 4 then
			local cargoCfg = Motion.Sway.Cargo
			registerSwayGroup(scene, {
				folder = propsFolder,
				pivotWorld = layerPos(Vector3.new(9.75, 8.45, -3.9)),
				parts = cargoParts,
				ampPitchDeg = cargoCfg.PitchDegrees,
				ampRollDeg = cargoCfg.RollDegrees,
				ampYawDeg = 0,
				frequency = cargoCfg.Frequency,
				phase = cargoCfg.Phase,
			})
		end
	end

	-- Distant land + foreground framing ------------------------------------------
	buildDistantLand(stats, folder, nodes)
	buildExtraHarborModels(stats, harbor, nodes, overhaul, scene)
	buildForeground(stats, folder, nodes)

	-- Lanterns + water -----------------------------------------------------------
	buildLanterns(stats, folder, nodes, scene)
	if overhaul then
		hideBaseParts(nodes.ShipLantern)
		local light=nodes.ShipLanternLight
		if light and light:IsA("PointLight") then light.Enabled=false end
		local model=cloneOverhaulHero(stats,Layout.OverhaulHeroes.Guppy,folder)
		if model then nodes.MenuGuppy=model;registerOverhaulMotion(scene,model,"Guppy")end
	else buildTitleModelShip(stats, folder, nodes) end
	buildWater(stats, folder, assetTable, usedAssets, nodes, scene)

	-- The imported title ship stays anchored at its XZ mooring but heaves/pitches/
	-- rolls with the same wave field that deforms MenuWaterWaves.
	local shipMesh = nodes.ModelShip
	if shipMesh ~= nil and shipMesh:IsA("BasePart") and Layout.ShipModel ~= nil then
		local shipCfg = Layout.ShipModel
		local waveCenter = Layout.Water.WaveCenterLocal
		scene.shipRide = {
			mesh = shipMesh,
			anchorX = shipCfg.CenterLocal.X,
			anchorY = shipCfg.CenterLocal.Y,
			anchorZ = shipCfg.CenterLocal.Z,
			yawRadians = math.rad(shipCfg.YawDegrees or 0),
			sampleX = shipCfg.CenterLocal.X - waveCenter.X,
			sampleZ = shipCfg.CenterLocal.Z - waveCenter.Z,
		}
		shipMesh:SetAttribute("TitleShipAnchored", true)
		shipMesh:SetAttribute("TitleShipAnchorX", shipCfg.CenterLocal.X)
		shipMesh:SetAttribute("TitleShipAnchorZ", shipCfg.CenterLocal.Z)
	end

	scene.boardSurface = nodes.HeroBoardSurface :: SurfaceGui

	-- Parent last: one hierarchy attach for the whole set.
	folder.Parent = targetParent

	if stats.parts > MenuSceneConfig.Budget.MaxParts then
		warn(string.format("[MenuSceneBuilder] part count %d exceeds budget %d", stats.parts, MenuSceneConfig.Budget.MaxParts))
	end

	return scene
end

return MenuSceneBuilder
