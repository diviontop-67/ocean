--!nonstrict
-- The explicit V1.2 place never starts this legacy gameplay owner.
if game:GetService("Workspace"):GetAttribute("TT_GameplayExperience") == "SubmarineV12" then return end
--[[
	TunnelClientBoot - client boot for the sea-cave tunnel waterfall runtime and
	screen-space water lens droplets.

	Kept as a tiny separate LocalScript so StormOceanClient stays untouched while
	the weather/sea-state systems evolve. Requiring WaterLensDroplets also boots
	the StormWaterfallVfx client runtime; both safely no-op if Workspace.Tunnel
	has not replicated yet.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("OceanShared", 30)
if shared == nil then
	return
end

local okDrops, drops = pcall(function()
	return require(shared:WaitForChild("WaterLensDroplets", 20))
end)
if not okDrops then
	warn("[TunnelClientBoot] WaterLensDroplets unavailable: " .. tostring(drops))
end

pcall(function()
	require(shared:WaitForChild("StormWaterfallVfx", 20))
end)
