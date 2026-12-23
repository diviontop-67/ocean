--!nonstrict
--[[
WaterSurfaceGui - unlit, reference-matched visual layers for the calm caustic
pool surface (blueprint Layer 1-4 rendering stack).

The lit Texture layers on Workspace.WaterSystem.WaterSurface remain as fallback /
edit-mode previews; this LocalScript hides them at runtime and renders the same
uploaded seamless textures as SurfaceGui ImageLabels with LightInfluence = 0, so
the authored turquoise palette stays bright under the dark grey storm lighting.

Tiling uses ScaleType.Tile; scrolling is done by moving oversized labels and
wrapping the position modulo exactly one tile period (visually seamless because
the source textures are periodic). Motion is smooth, slow, time-based and
combines directional drift with sinusoidal wobble.
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local sharedFolder = ReplicatedStorage:FindFirstChild("OceanShared")
local WaterConfig = nil
if sharedFolder ~= nil then
	local cfg = sharedFolder:FindFirstChild("WaterConfig")
	if cfg ~= nil and cfg:IsA("ModuleScript") then
		WaterConfig = require(cfg)
	end
end
if WaterConfig == nil then
	warn("[WaterSurfaceGui] WaterConfig missing")
	return
end

local waterSystem = Workspace:WaitForChild("WaterSystem")
local surface = waterSystem:WaitForChild("WaterSurface")
if surface == nil then
	warn("[WaterSurfaceGui] WaterSurface missing")
	return
end

-- Hide the lit Texture layers at runtime (kept for Edit-mode previews).
for _, name in ipairs({ "BaseTexture", "ShimmerTexture", "CausticsATexture", "CausticsBTexture" }) do
	local t = surface:FindFirstChild(name)
	if t ~= nil and t:IsA("Texture") then
		t.Transparency = 1
	end
end

local oldGui = surface:FindFirstChild("PoolSurfaceGui")
if oldGui ~= nil then
	oldGui:Destroy()
end

local gui = Instance.new("SurfaceGui")
gui.Name = "PoolSurfaceGui"
gui.Face = WaterConfig.Surface.Face
gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
gui.CanvasSize = Vector2.new(1024, 1024)
gui.LightInfluence = 0
gui.Brightness = 1
gui.AlwaysOnTop = false
gui.ZOffset = 0
gui.ClipsDescendants = true
gui.Parent = surface

local SURFACE_SIZE = WaterConfig.Surface.Size or 300
local Z = WaterConfig.Surface.ZIndex or { Base = 1, Shimmer = 2, CausticsA = 3, CausticsB = 4 }

local function makeLayer(name, textureId, studsPerTile, zIndex)
	local label = Instance.new("ImageLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.AnchorPoint = Vector2.new(0, 0)
	label.Image = textureId
	label.ImageColor3 = Color3.fromRGB(255, 255, 255)
	label.ImageTransparency = 0
	label.ScaleType = Enum.ScaleType.Tile
	label.ResampleMode = Enum.ResamplerMode.Default
	label.ZIndex = zIndex
	label.ClipsDescendants = false
	local frac = math.clamp(studsPerTile / SURFACE_SIZE, 0.01, 0.5)
	label.TileSize = UDim2.fromScale(frac, frac)
	label.Size = UDim2.fromScale(1 + 2 * frac, 1 + 2 * frac)
	label.Position = UDim2.fromScale(-frac, -frac)
	label.Parent = gui
	return label, frac
end

local tiling = WaterConfig.Tiling
local baseLabel = makeLayer("BaseLayer", WaterConfig.BaseTextureId, tiling.Base, Z.Base)
baseLabel.Size = UDim2.fromScale(1, 1)
baseLabel.Position = UDim2.fromScale(0, 0)

local shimmerLabel, shimmerFrac = makeLayer("ShimmerLayer", WaterConfig.ShimmerTextureId, tiling.Shimmer, Z.Shimmer)
local causticsALabel, causticsAFrac = makeLayer("CausticsALayer", WaterConfig.CausticsATextureId, tiling.CausticsA, Z.CausticsA)
local causticsBLabel, causticsBFrac = makeLayer("CausticsBLayer", WaterConfig.CausticsBTextureId, tiling.CausticsB, Z.CausticsB)

local anim = WaterConfig.Animation
local limits = WaterConfig.Limits

local function normDir(v)
	if v == nil then
		return Vector2.new(1, 0)
	end
	local len = math.sqrt(v.X * v.X + v.Y * v.Y)
	if len < 1e-5 then
		return Vector2.new(1, 0)
	end
	return Vector2.new(v.X / len, v.Y / len)
end

local function scaleColor(c, k)
	return Color3.new(
		math.clamp((c.R or 1) * k, 0, 1),
		math.clamp((c.G or 1) * k, 0, 1),
		math.clamp((c.B or 1) * k, 0, 1)
	)
end

local function wrapMod(x, period)
	local m = x % period
	if m < 0 then
		m += period
	end
	return m
end

local function layerOffset(def, t, speedMul)
	local dir = normDir(def.Direction)
	local along = def.Speed * speedMul * t
	local wob = def.Wobble
	local offU = dir.X * along + wob.Amplitude * math.sin(t * wob.SpeedU + wob.PhaseU)
	local offV = dir.Y * along + wob.Amplitude * math.sin(t * wob.SpeedV + wob.PhaseV)
	return offU, offV
end

local function getNumberAttr(name, default)
	local v = surface:GetAttribute(name)
	if type(v) == "number" and v == v and math.abs(v) ~= math.huge then
		return v
	end
	return default
end

local function setLayerPosition(label, frac, period, offU, offV)
	local uMod = wrapMod(offU, period)
	local vMod = wrapMod(offV, period)
	label.Position = UDim2.fromScale(-frac + uMod / SURFACE_SIZE, -frac + vMod / SURFACE_SIZE)
end

local function approach(instance, prop, target, alpha)
	local cur = instance[prop]
	if type(cur) == "number" then
		instance[prop] = cur + (target - cur) * alpha
	end
end

local startTime = Workspace:GetServerTimeNow()
local smoothed = {
	brightness = WaterConfig.CausticBrightness,
	transparency = WaterConfig.CausticTransparency,
	thickness = WaterConfig.ReflectionThickness,
	glow = WaterConfig.GlowIntensity,
	speed = WaterConfig.AnimationSpeed,
}

local lastUpdateTime = nil
local function update()
	local t = Workspace:GetServerTimeNow() - startTime

	local targetBrightness = math.clamp(getNumberAttr("CausticBrightness", WaterConfig.CausticBrightness), limits.CausticBrightnessMin, limits.CausticBrightnessMax)
	local targetTransparency = math.clamp(getNumberAttr("CausticTransparency", WaterConfig.CausticTransparency), limits.CausticTransparencyMin, limits.CausticTransparencyMax)
	local targetThickness = math.clamp(getNumberAttr("ReflectionThickness", WaterConfig.ReflectionThickness), limits.ReflectionThicknessMin, limits.ReflectionThicknessMax)
	local targetGlow = math.clamp(getNumberAttr("GlowIntensity", WaterConfig.GlowIntensity), limits.GlowIntensityMin, limits.GlowIntensityMax)
	local targetSpeed = math.clamp(getNumberAttr("AnimationSpeed", WaterConfig.AnimationSpeed), limits.AnimationSpeedMin, limits.AnimationSpeedMax)

	local dt = math.clamp(t - (lastUpdateTime or t), 0, 0.1)
	lastUpdateTime = t
	local a = 1 - math.exp(-dt * 8)
	smoothed.brightness += (targetBrightness - smoothed.brightness) * a
	smoothed.transparency += (targetTransparency - smoothed.transparency) * a
	smoothed.thickness += (targetThickness - smoothed.thickness) * a
	smoothed.glow += (targetGlow - smoothed.glow) * a
	smoothed.speed += (targetSpeed - smoothed.speed) * a

	-- Base layer
	local baseB = WaterConfig.BaseBrightness or 1
	baseLabel.ImageColor3 = scaleColor(WaterConfig.BaseColorTint or Color3.new(1, 1, 1), baseB)
	baseLabel.ImageTransparency = math.clamp(WaterConfig.BaseTransparency or 0, 0, 1)

	-- Shimmer
	local glowPulse = 1 + anim.GlowPulse.Amplitude * math.sin(t * anim.GlowPulse.Speed + anim.GlowPulse.Phase)
	local shimmerOpacity = (1 - WaterConfig.ShimmerTransparency) * smoothed.glow * glowPulse
	local sOffU, sOffV = layerOffset(anim.Shimmer, t, smoothed.speed)
	local sThick = math.clamp(smoothed.thickness, 0.5, 2.0)
	local sTile = tiling.Shimmer * sThick
	local sFrac = math.clamp(sTile / SURFACE_SIZE, 0.01, 0.5)
	shimmerLabel.TileSize = UDim2.fromScale(sFrac, sFrac)
	shimmerLabel.Size = UDim2.fromScale(1 + 2 * sFrac, 1 + 2 * sFrac)
	setLayerPosition(shimmerLabel, sFrac, sTile, sOffU, sOffV)
	shimmerLabel.ImageColor3 = scaleColor(WaterConfig.ShimmerColorTint or Color3.new(1, 1, 1), WaterConfig.ShimmerBrightness or 1)
	shimmerLabel.ImageTransparency = math.clamp(1 - shimmerOpacity, 0, 1)

	-- Caustics A
	local pulseA = 1 + anim.CausticPulse.Amplitude * math.sin(t * anim.CausticPulse.Speed + anim.CausticPulse.PhaseA)
	local aOpacity = smoothed.brightness * (WaterConfig.CausticsABrightness or 1) * (1 - smoothed.transparency) * (1 - (WaterConfig.CausticsAExtraTransparency or 0)) * pulseA
	local aOffU, aOffV = layerOffset(anim.CausticsA, t, smoothed.speed)
	local aTile = tiling.CausticsA * sThick
	local aFrac = math.clamp(aTile / SURFACE_SIZE, 0.01, 0.5)
	causticsALabel.TileSize = UDim2.fromScale(aFrac, aFrac)
	causticsALabel.Size = UDim2.fromScale(1 + 2 * aFrac, 1 + 2 * aFrac)
	setLayerPosition(causticsALabel, aFrac, aTile, aOffU, aOffV)
	causticsALabel.ImageColor3 = scaleColor(WaterConfig.CausticsAColor or Color3.new(1, 1, 1), math.clamp(smoothed.brightness * 1.1, 0, 1))
	causticsALabel.ImageTransparency = math.clamp(1 - aOpacity * 1.08, 0, 1)

	-- Caustics B
	local pulseB = 1 + anim.CausticPulse.Amplitude * math.sin(t * anim.CausticPulse.Speed + anim.CausticPulse.PhaseB)
	local bOpacity = smoothed.brightness * (WaterConfig.CausticsBBrightness or 0.85) * (1 - smoothed.transparency) * (1 - (WaterConfig.CausticsBExtraTransparency or 0.12)) * pulseB
	local bOffU, bOffV = layerOffset(anim.CausticsB, t, smoothed.speed)
	local bTile = tiling.CausticsB * sThick
	local bFrac = math.clamp(bTile / SURFACE_SIZE, 0.01, 0.5)
	causticsBLabel.TileSize = UDim2.fromScale(bFrac, bFrac)
	causticsBLabel.Size = UDim2.fromScale(1 + 2 * bFrac, 1 + 2 * bFrac)
	setLayerPosition(causticsBLabel, bFrac, bTile, bOffU, bOffV)
	causticsBLabel.ImageColor3 = scaleColor(WaterConfig.CausticsBColor or Color3.new(1, 1, 1), math.clamp(smoothed.brightness, 0, 1))
	causticsBLabel.ImageTransparency = math.clamp(1 - bOpacity, 0, 1)
end

update()
RunService.RenderStepped:Connect(update)
print("[WaterSurfaceGui] unlit caustic layers ready")
