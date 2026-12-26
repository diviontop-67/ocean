--!nonstrict
-- The explicit V1.2 place never starts this legacy gameplay owner.
if game:GetService("Workspace"):GetAttribute("TT_GameplayExperience") == "SubmarineV12" then return end
--[[
	StormWeatherDirectorServer - server-side singleton bootstrap for the
	central StormWeatherDirector (fog, native Clouds, GlobalWind, sea state,
	visibility profiles).  Clients in StormOceanClient attach to the replicated
	state; without this server role clients would fall back to a local-only
	weather cycle.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("OceanShared", 30)
if shared == nil then
	return
end

local ok, director = pcall(function()
	return require(shared:WaitForChild("StormWeatherDirector", 20))
end)
if not ok or director == nil then
	warn("[StormWeatherDirectorServer] director unavailable: " .. tostring(director))
	return
end

pcall(function()
	director.getDefault()
end)
