--!nonstrict
-- OceanSeabedAnimator - gently scrolls the caustic seabed texture so the light
-- patterns drift and breathe naturally when viewed from underwater.

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local floorSet = Workspace:WaitForChild("OceanFloorSet", 20)
if floorSet == nil then
	return
end
local seabed = floorSet:WaitForChild("Seabed", 10)
if seabed == nil then
	return
end
local tex = seabed:FindFirstChild("SeabedCaustics")
if tex == nil or not tex:IsA("Texture") then
	return
end

local BASE_U = 0.11
local BASE_V = 0.045
local SWIRL_U = 2.6
local SWIRL_V = 1.9
local PULSE_SPEED = 0.35

local startTime = Workspace:GetServerTimeNow()

RunService.RenderStepped:Connect(function()
	local t = Workspace:GetServerTimeNow() - startTime
	-- Slow directional drift + softer counter-swirl so it never reads as a
	-- conveyor belt, plus a subtle brightness breathing pulse.
	tex.OffsetStudsU = BASE_U * t + SWIRL_U * math.sin(t * 0.17) + 0.8 * math.sin(t * 0.41 + 1.2)
	tex.OffsetStudsV = BASE_V * t + SWIRL_V * math.cos(t * 0.13) + 0.7 * math.sin(t * 0.29 + 0.4)
	tex.Transparency = 0.04 + 0.04 * (0.5 + 0.5 * math.sin(t * PULSE_SPEED))
end)
