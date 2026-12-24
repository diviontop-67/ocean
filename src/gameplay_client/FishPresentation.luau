--!strict
--[[
FishPresentation - single species -> model/metadata resolver shared by the
held-fish and galley-cooker visuals. Every launch species (Herring, Mackerel,
Cod, Ling, Anglerfish) and future species (LongBass, LargemouthBass, Koi,
ReefFish) has deterministic low-poly procedural fallback geometry and colors,
with no external asset dependency. Wave 2 uploaded models can be added with
registerModel(speciesId, template, metadata). Everything produced here is
decorative: anchored, collisionless, non-queryable, non-touchable, massless.

Coordinates: local nose points along +X (metadata.ForwardAxis), +Y is up,
+Z is species width. Use Model:PivotTo to place/move the returned model.
]]

local FishPresentation = {}

local DEFAULT_FORWARD = Vector3.new(1, 0, 0)
local DEFAULT_HAND = CFrame.new(0.05, -0.35, -0.3) * CFrame.Angles(0, math.rad(90), math.rad(-15))
local DEFAULT_EYE = Color3.fromRGB(18, 16, 14)
local DEFAULT_LURE = Color3.fromRGB(255, 196, 92)

local SpeciesDefs: { [string]: any } = {
	Herring = {
		DisplayName = "North Sea Herring",
		DisplayScale = 0.9,
		Body = Color3.fromRGB(138, 170, 178),
		Belly = Color3.fromRGB(224, 232, 230),
		Fin = Color3.fromRGB(82, 108, 124),
		Accent = Color3.fromRGB(70, 96, 116),
	},
	Mackerel = {
		DisplayName = "Atlantic Mackerel",
		DisplayScale = 1.0,
		Body = Color3.fromRGB(48, 108, 136),
		Belly = Color3.fromRGB(210, 220, 212),
		Fin = Color3.fromRGB(30, 70, 96),
		Accent = Color3.fromRGB(22, 46, 68),
		Features = { Stripes = true },
	},
	Cod = {
		DisplayName = "Atlantic Cod",
		DisplayScale = 1.1,
		Body = Color3.fromRGB(132, 128, 96),
		Belly = Color3.fromRGB(214, 208, 170),
		Fin = Color3.fromRGB(98, 90, 60),
		Accent = Color3.fromRGB(82, 70, 46),
		Features = { Patches = true },
	},
	Ling = {
		DisplayName = "Common Ling",
		DisplayScale = 1.25,
		Body = Color3.fromRGB(96, 104, 72),
		Belly = Color3.fromRGB(196, 194, 152),
		Fin = Color3.fromRGB(70, 68, 48),
		Accent = Color3.fromRGB(56, 56, 38),
		Features = { Stripes = true },
	},
	Anglerfish = {
		DisplayName = "Anglerfish",
		DisplayScale = 1.15,
		Body = Color3.fromRGB(58, 46, 42),
		Belly = Color3.fromRGB(96, 80, 66),
		Fin = Color3.fromRGB(40, 32, 28),
		Accent = Color3.fromRGB(32, 26, 24),
		Features = { Lure = true },
	},
	ReefFish = {
		DisplayName = "Reef Fish",
		DisplayScale = 0.9,
		Body = Color3.fromRGB(238, 166, 58),
		Belly = Color3.fromRGB(250, 230, 172),
		Fin = Color3.fromRGB(52, 124, 184),
		Accent = Color3.fromRGB(48, 110, 176),
		Features = { Patches = true },
	},
	LongBass = {
		DisplayName = "Long Bass",
		DisplayScale = 1.1,
		Body = Color3.fromRGB(112, 138, 70),
		Belly = Color3.fromRGB(226, 222, 186),
		Fin = Color3.fromRGB(72, 92, 42),
		Accent = Color3.fromRGB(54, 68, 32),
		Features = { Stripes = true },
	},
	LargemouthBass = {
		DisplayName = "Largemouth Bass",
		DisplayScale = 1.15,
		Body = Color3.fromRGB(94, 126, 58),
		Belly = Color3.fromRGB(220, 218, 174),
		Fin = Color3.fromRGB(62, 86, 38),
		Accent = Color3.fromRGB(46, 64, 28),
		Features = { Stripes = true },
	},
	Koi = {
		DisplayName = "Koi",
		DisplayScale = 1.0,
		Body = Color3.fromRGB(242, 240, 232),
		Belly = Color3.fromRGB(250, 248, 242),
		Fin = Color3.fromRGB(234, 118, 44),
		Accent = Color3.fromRGB(230, 96, 36),
		Features = { Patches = true },
	},
}

local SpeciesOrder = { "Herring", "Mackerel", "Cod", "Ling", "Anglerfish", "ReefFish", "LongBass", "LargemouthBass", "Koi" }

local FallbackDef = {
	DisplayName = "Fish",
	DisplayScale = 1,
	Body = Color3.fromRGB(150, 162, 168),
	Belly = Color3.fromRGB(220, 226, 224),
	Fin = Color3.fromRGB(96, 110, 118),
	Accent = Color3.fromRGB(76, 92, 102),
}

local function makeMetadata(def: any, overrides: any?): any
	local scale = tonumber(def.DisplayScale) or 1
	local colors = {
		Body = def.Body or Color3.fromRGB(150, 162, 168),
		Belly = def.Belly or Color3.fromRGB(220, 226, 224),
		Fin = def.Fin or Color3.fromRGB(96, 110, 118),
		Accent = def.Accent or Color3.fromRGB(76, 92, 102),
		Eye = def.Eye or DEFAULT_EYE,
	}
	local displayName = tostring(def.DisplayName or "Fish")
	local hand = if typeof(def.HandTransform) == "CFrame" then def.HandTransform else DEFAULT_HAND
	local cooker = if typeof(def.CookerTransform) == "CFrame"
		then def.CookerTransform
		else CFrame.new(0, 0.2 * scale, 0) * CFrame.Angles(0, math.rad(18), 0)
	local forward = if typeof(def.ForwardAxis) == "Vector3" and def.ForwardAxis.Magnitude > 0.001 then def.ForwardAxis.Unit else DEFAULT_FORWARD
	local features = {}
	if type(def.Features) == "table" then
		for key, value in pairs(def.Features) do
			features[key] = value
		end
	end
	if type(overrides) == "table" then
		if type(overrides.DisplayName) == "string" and overrides.DisplayName ~= "" then
			displayName = overrides.DisplayName
		end
		local overrideScale = tonumber(overrides.DisplayScale or overrides.Scale)
		if overrideScale ~= nil and overrideScale > 0 then
			scale = overrideScale
			if typeof(overrides.CookerTransform) ~= "CFrame" and typeof(def.CookerTransform) ~= "CFrame" then
				cooker = CFrame.new(0, 0.2 * scale, 0) * CFrame.Angles(0, math.rad(18), 0)
			end
		end
		local overrideColors = if type(overrides.Colors) == "table" then overrides.Colors else overrides
		if typeof(overrideColors.Body) == "Color3" then colors.Body = overrideColors.Body end
		if typeof(overrideColors.Belly) == "Color3" then colors.Belly = overrideColors.Belly end
		if typeof(overrideColors.Fin) == "Color3" then colors.Fin = overrideColors.Fin end
		if typeof(overrideColors.Accent) == "Color3" then colors.Accent = overrideColors.Accent end
		if typeof(overrideColors.Eye) == "Color3" then colors.Eye = overrideColors.Eye end
		if typeof(overrides.HandTransform) == "CFrame" then hand = overrides.HandTransform end
		if typeof(overrides.CookerTransform) == "CFrame" then cooker = overrides.CookerTransform end
		if typeof(overrides.ForwardAxis) == "Vector3" and overrides.ForwardAxis.Magnitude > 0.001 then
			forward = overrides.ForwardAxis.Unit
		end
		if type(overrides.Features) == "table" then
			for key, value in pairs(overrides.Features) do
				features[key] = value
			end
		end
	end
	return table.freeze({
		DisplayName = displayName,
		Colors = table.freeze(colors),
		DisplayScale = scale,
		HandTransform = hand,
		CookerTransform = cooker,
		ForwardAxis = forward,
		Features = table.freeze(features),
	})
end

local MetadataMap: { [string]: any } = {}
for _, speciesId in ipairs(SpeciesOrder) do
	MetadataMap[speciesId] = makeMetadata(SpeciesDefs[speciesId])
end
FishPresentation.Metadata = table.freeze(MetadataMap)
FishPresentation.SpeciesOrder = table.freeze(SpeciesOrder)

local Registered: { [string]: { Template: Instance?, Metadata: any } } = {}
local UnknownMetadata: { [string]: any } = {}

local function fallbackDefFor(speciesId: any): any
	if type(speciesId) == "string" and speciesId ~= "" and speciesId ~= "Unknown" then
		local copy = table.clone(FallbackDef)
		copy.DisplayName = speciesId
		return copy
	end
	return FallbackDef
end

function FishPresentation.getMetadata(speciesId: any): any
	if type(speciesId) == "string" and speciesId ~= "" then
		local registered = Registered[speciesId]
		if registered ~= nil then
			return registered.Metadata
		end
		local base = MetadataMap[speciesId]
		if base ~= nil then
			return base
		end
		local cached = UnknownMetadata[speciesId]
		if cached ~= nil then
			return cached
		end
		local made = makeMetadata(fallbackDefFor(speciesId))
		UnknownMetadata[speciesId] = made
		return made
	end
	return makeMetadata(FallbackDef)
end

-- Additive registry for Wave 2 uploaded fish models. Template parts are cloned
-- and forced decorative; metadata overrides DisplayName/Colors/DisplayScale/
-- HandTransform/CookerTransform/ForwardAxis/Features.
function FishPresentation.registerModel(speciesId: string, template: Instance?, metadata: any?): boolean
	if type(speciesId) ~= "string" or speciesId == "" then
		return false
	end
	if template ~= nil and not template:IsA("Model") and not template:IsA("BasePart") then
		return false
	end
	local baseDef = SpeciesDefs[speciesId] or fallbackDefFor(speciesId)
	Registered[speciesId] = {
		Template = template,
		Metadata = makeMetadata(baseDef, metadata),
	}
	return true
end

local function newDecorativePart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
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
	if shape ~= nil then
		part.Shape = shape
	end
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function buildProceduralModel(speciesId: string, meta: any, scale: number): Model
	local model = Instance.new("Model")
	model.Name = "Fish_" .. speciesId
	local colors = meta.Colors
	local features = meta.Features or {}
	local s = math.clamp(scale, 0.35, 3)
	local body = newDecorativePart(model, "Body", Vector3.new(0.92 * s, 0.36 * s, 0.20 * s), CFrame.new(0, 0, 0), colors.Body, Enum.Material.SmoothPlastic)
	model.PrimaryPart = body
	newDecorativePart(model, "Belly", Vector3.new(0.78 * s, 0.11 * s, 0.18 * s), CFrame.new(0.02 * s, -0.18 * s, 0), colors.Belly, Enum.Material.SmoothPlastic)
	newDecorativePart(model, "EyeL", Vector3.new(0.06 * s, 0.06 * s, 0.05 * s), CFrame.new(0.32 * s, 0.07 * s, 0.105 * s), colors.Eye, Enum.Material.SmoothPlastic)
	newDecorativePart(model, "EyeR", Vector3.new(0.06 * s, 0.06 * s, 0.05 * s), CFrame.new(0.32 * s, 0.07 * s, -0.105 * s), colors.Eye, Enum.Material.SmoothPlastic)
	newDecorativePart(model, "TailUpper", Vector3.new(0.34 * s, 0.12 * s, 0.05 * s), CFrame.new(-0.56 * s, 0.10 * s, 0) * CFrame.Angles(0, 0, math.rad(34)), colors.Fin, Enum.Material.SmoothPlastic)
	newDecorativePart(model, "TailLower", Vector3.new(0.34 * s, 0.12 * s, 0.05 * s), CFrame.new(-0.56 * s, -0.10 * s, 0) * CFrame.Angles(0, 0, math.rad(-34)), colors.Fin, Enum.Material.SmoothPlastic)
	newDecorativePart(model, "DorsalFin", Vector3.new(0.28 * s, 0.14 * s, 0.05 * s), CFrame.new(-0.06 * s, 0.25 * s, 0) * CFrame.Angles(0, 0, math.rad(-20)), colors.Fin, Enum.Material.SmoothPlastic)
	newDecorativePart(model, "PectoralL", Vector3.new(0.18 * s, 0.05 * s, 0.04 * s), CFrame.new(0.06 * s, -0.06 * s, 0.115 * s) * CFrame.Angles(0, math.rad(26), math.rad(-22)), colors.Fin, Enum.Material.SmoothPlastic)
	newDecorativePart(model, "PectoralR", Vector3.new(0.18 * s, 0.05 * s, 0.04 * s), CFrame.new(0.06 * s, -0.06 * s, -0.115 * s) * CFrame.Angles(0, math.rad(-26), math.rad(-22)), colors.Fin, Enum.Material.SmoothPlastic)
	if features.Stripes == true then
		for i = -1, 1 do
			newDecorativePart(
				model,
				"Stripe" .. tostring(i + 2),
				Vector3.new(0.09 * s, 0.035 * s, 0.21 * s),
				CFrame.new((-0.04 + i * 0.24) * s, 0.185 * s, 0),
				colors.Accent,
				Enum.Material.SmoothPlastic
			)
		end
	end
	if features.Patches == true then
		newDecorativePart(model, "PatchA", Vector3.new(0.18 * s, 0.17 * s, 0.21 * s), CFrame.new(0.14 * s, 0.04 * s, 0), colors.Accent, Enum.Material.SmoothPlastic)
		newDecorativePart(model, "PatchB", Vector3.new(0.14 * s, 0.13 * s, 0.21 * s), CFrame.new(-0.16 * s, -0.02 * s, 0), colors.Accent, Enum.Material.SmoothPlastic)
	end
	if features.Lure == true then
		newDecorativePart(model, "LureStalk", Vector3.new(0.05 * s, 0.30 * s, 0.05 * s), CFrame.new(0.5 * s, 0.22 * s, 0) * CFrame.Angles(0, 0, math.rad(-34)), colors.Accent, Enum.Material.SmoothPlastic)
		local lureColor = if typeof(features.LureColor) == "Color3" then features.LureColor else DEFAULT_LURE
		newDecorativePart(model, "Lure", Vector3.new(0.12 * s, 0.12 * s, 0.12 * s), CFrame.new(0.61 * s, 0.37 * s, 0), lureColor, Enum.Material.Neon, Enum.PartType.Ball)
	end
	return model
end

local function prepareTemplate(template: Instance, speciesId: string): Model?
	local okClone, clone = pcall(function()
		return template:Clone()
	end)
	if not okClone or clone == nil then
		return nil
	end
	local model: Model
	if clone:IsA("Model") then
		model = clone
	elseif clone:IsA("BasePart") then
		model = Instance.new("Model")
		clone.Parent = model
		model.PrimaryPart = clone
	else
		clone:Destroy()
		return nil
	end
	model.Name = "Fish_" .. speciesId
	local firstPart: BasePart? = nil
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
			desc.Massless = true
			if firstPart == nil then
				firstPart = desc
			end
		elseif desc:IsA("Script") or desc:IsA("LocalScript") or desc:IsA("ModuleScript") then
			desc:Destroy()
		end
	end
	if firstPart == nil then
		model:Destroy()
		return nil
	end
	if model.PrimaryPart == nil or not model.PrimaryPart:IsA("BasePart") then
		model.PrimaryPart = firstPart
	end
	return model
end

-- opts: { Scale: number?, WeightKg: number?, Parent: Instance?, CFrame: CFrame? }
function FishPresentation.createFishModel(speciesId: any, opts: any?): Model
	local species = if type(speciesId) == "string" and speciesId ~= "" then speciesId else "Unknown"
	local meta = FishPresentation.getMetadata(species)
	local options = if type(opts) == "table" then opts else {}
	local model: Model? = nil
	local registered = Registered[species]
	if registered ~= nil and registered.Template ~= nil then
		model = prepareTemplate(registered.Template, species)
	end
	if model == nil then
		local scale = (tonumber(meta.DisplayScale) or 1) * (tonumber(options.Scale) or 1)
		local weight = tonumber(options.WeightKg)
		if weight ~= nil and weight == weight then
			scale *= math.clamp(0.9 + math.min(weight, 12) * 0.02, 0.9, 1.14)
		end
		model = buildProceduralModel(species, meta, scale)
	end
	local finalModel = model :: Model
	if typeof(options.CFrame) == "CFrame" then
		pcall(function()
			finalModel:PivotTo(options.CFrame)
		end)
	end
	local parent = options.Parent
	if typeof(parent) == "Instance" then
		finalModel.Parent = parent
	end
	return finalModel
end

return FishPresentation
