--!nonstrict
-- The explicit V1.2 place never starts this legacy gameplay owner.
if game:GetService("Workspace"):GetAttribute("TT_GameplayExperience") == "SubmarineV12" then return end
--[[
TunnelEnvironmentServer - server Script that builds the sea-cave tunnel and the
layered waterfall VFX rig in Workspace at game start.

Scope: non-ship tunnel environment only (no ship model, buoyancy, controls,
crossing detection or transit movement).  It never touches StormIsland,
StormBoat, the menu or the main storm ocean; everything is parented under
Workspace.Tunnel at the dedicated distant origin from TunnelEnvironment.Config.

What happens here:
  1. Requires TunnelEnvironment + StormWaterfallVfx from ReplicatedStorage.OceanShared.
  2. Calls TunnelEnvironment.build(Workspace) -> Workspace.Tunnel + folders.
  3. Calls StormWaterfallVfx.build(tunnelModel, rig options) -> Tunnel/WaterfallVfx.
  4. Creates RemoteEvents:
       ReplicatedStorage.TunnelWaterfallTrigger  (server -> clients: "bow"|"hull"|
                                                   "stern"|"clear"|"on"|"off")
       ReplicatedStorage.TunnelLensDroplets      (server -> clients: "Bow"|"Hull"|
                                                   "Stern"|"Clear"|"Demo")
  5. QA / future integration hooks:
       - Attributes on Workspace.Tunnel: "QA_WaterfallAction", "QA_LensAction",
         "QA_WaterfallPos" (optional Vector3) -> dispatched to all clients.
       - BindableEvent ServerScriptService.TunnelIntegration for future ship code:
           Event:Fire("bow", pos?) | "hull" | "stern" | "clear" | "cascadeOn" |
                       "cascadeOff" | "lensDemo" | "lensClear"
       - Server command-bar QA:
           game.ServerScriptService.TunnelIntegration:Fire("hull")
           game.ServerScriptService.TunnelIntegration:Fire("lensDemo")

Audio: one spatial legacy Sound (TunnelWaterfallRoar, looped, bounded
InverseTapered rolloff 24..260, EmitterSize 12) using uploaded asset
rbxassetid://73608289157591 is parented to Attachment "WaterfallRoarAttachment"
under Workspace.IntroSequence/WaterfallSystem/SourceLedgeAnchor. It is
best-effort (pcall-guarded) and never creates a full-screen loop or alters
tunnel geometry.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local shared = ReplicatedStorage:WaitForChild("OceanShared", 30)
if shared == nil then
	warn("[TunnelEnvironmentServer] OceanShared missing; tunnel not built")
	return
end
local tunnelEnvModule = shared:WaitForChild("TunnelEnvironment", 20)
local waterfallModule = shared:WaitForChild("StormWaterfallVfx", 20)
if tunnelEnvModule == nil or waterfallModule == nil then
	warn("[TunnelEnvironmentServer] TunnelEnvironment or StormWaterfallVfx module missing")
	return
end
local ok1, TunnelEnvironment = pcall(require, tunnelEnvModule)
local ok2, StormWaterfallVfx = pcall(require, waterfallModule)
if not ok1 or not ok2 then
	warn("[TunnelEnvironmentServer] require failed: " .. tostring(TunnelEnvironment) .. " / " .. tostring(StormWaterfallVfx))
	return
end

-- RemoteEvents -----------------------------------------------------------------
local function ensureRemote(name)
	local existing = ReplicatedStorage:FindFirstChild(name)
	if existing ~= nil and existing.ClassName == "RemoteEvent" then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = ReplicatedStorage
	return r
end

local waterfallRemote = ensureRemote("TunnelWaterfallTrigger")
local lensRemote = ensureRemote("TunnelLensDroplets")

-- Build tunnel + waterfall -----------------------------------------------------
local cfg = TunnelEnvironment.Config
local info = TunnelEnvironment.build(Workspace)

-- Minimal intro contract hierarchy if TunnelEnvironment.build did not create it.
-- Consumers (ShipSystemServer, IntroSequenceController, WorldRevealClient,
-- StormOceanClient, ShipCameraController, ShipClient) expect:
--   Workspace.IntroSequence.WaterfallSystem.WaterfallGatePlane (BasePart)
--   Workspace.IntroSequence.RevealStreamTarget (BasePart)
--   Workspace.IntroSequence.ShipSpawn (BasePart)
local function ensureIntroContract(): ()
	local intro = Workspace:FindFirstChild("IntroSequence")
	if intro == nil then
		intro = Instance.new("Folder")
		intro.Name = "IntroSequence"
		intro.Parent = Workspace
	end
	local function ensurePart(parent: Instance, name, cf: CFrame, size: Vector3): BasePart
		local existing = parent:FindFirstChild(name)
		if existing ~= nil and existing:IsA("BasePart") then
			return existing
		end
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Transparency = 1
		p.Size = size
		p.CFrame = cf
		p.Parent = parent
		return p
	end
	local wf = intro:FindFirstChild("WaterfallSystem")
	if wf == nil then
		wf = Instance.new("Folder")
		wf.Name = "WaterfallSystem"
		wf.Parent = intro
	end
	local gateX = cfg.Origin.X
	local gateZ = cfg.Origin.Z + cfg.PortalZ
	ensurePart(wf, "WaterfallGatePlane", CFrame.new(gateX, 0, gateZ), Vector3.new(cfg.PortalHalfWidth * 2, cfg.PortalHeight, 1))
	ensurePart(intro, "RevealStreamTarget", CFrame.new(gateX, 10, gateZ - 90), Vector3.new(4, 4, 4))
	ensurePart(intro, "ShipSpawn", CFrame.new(gateX, 0.5, gateZ + 128), Vector3.new(4, 4, 4))
end
ensureIntroContract()

-- Spatial cave waterfall roar (one bounded positional source at the source
-- ledge; never a second full-screen loop). Asset: uploaded
-- assets/ship_audio/waterfall_roar_loop.wav -> rbxassetid://73608289157591.
local WATERFALL_ROAR_ID = "rbxassetid://73608289157591"
local function ensureWaterfallAudioSource()
	local ok, result = pcall(function()
		local intro = Workspace:FindFirstChild("IntroSequence")
		if intro == nil then
			return nil
		end
		local wf = intro:FindFirstChild("WaterfallSystem")
		if wf == nil then
			return nil
		end
		local anchor = wf:FindFirstChild("SourceLedgeAnchor", true)
		if anchor ~= nil and not anchor:IsA("BasePart") and not anchor:IsA("Attachment") then
			anchor = nil
		end
		if anchor == nil then
			local part = Instance.new("Part")
			part.Name = "SourceLedgeAnchor"
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Transparency = 1
			part.Size = Vector3.new(4, 4, 4)
			part.CFrame = CFrame.new(cfg.Origin.X, cfg.Origin.Y + cfg.SourceY, cfg.Origin.Z + cfg.SourceZ)
			part.Parent = wf
			anchor = part
		end
		local attachment
		if anchor:IsA("Attachment") then
			attachment = anchor
		else
			local existingAtt = anchor:FindFirstChild("WaterfallRoarAttachment")
			if existingAtt ~= nil and existingAtt:IsA("Attachment") then
				attachment = existingAtt
			else
				if existingAtt ~= nil then
					existingAtt:Destroy()
				end
				attachment = Instance.new("Attachment")
				attachment.Name = "WaterfallRoarAttachment"
				attachment.Parent = anchor
			end
		end
		-- Remove any stale duplicate source before creating ours.
		for _, existing in ipairs(attachment:GetChildren()) do
			if existing:IsA("Sound") and existing.Name == "TunnelWaterfallRoar" then
				existing:Destroy()
			end
		end
		local sound = Instance.new("Sound")
		sound.Name = "TunnelWaterfallRoar"
		sound.SoundId = WATERFALL_ROAR_ID
		sound.Looped = true
		sound.Volume = 0.62
		sound.PlaybackSpeed = 1
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 24
		sound.RollOffMaxDistance = 260
		sound.EmitterSize = 12
		sound.Parent = attachment
		pcall(function()
			sound:Play()
		end)
		return {
			sound = sound,
			attachment = attachment,
			source = anchor,
		}
	end)
	if not ok then
		warn("[TunnelEnvironmentServer] waterfall audio source skipped: " .. tostring(result))
		return nil
	end
	if type(result) ~= "table" then
		return nil
	end
	return result
end
local waterfallAudio = ensureWaterfallAudioSource()

local vfxOk, vfx = pcall(StormWaterfallVfx.build, info.model, {
	origin = cfg.Origin,
	portalZ = cfg.PortalZ,
	sourceZ = cfg.SourceZ,
	sourceY = cfg.SourceY,
	poolY = cfg.PoolY,
	portalHalfWidth = cfg.PortalHalfWidth,
	portalHeight = cfg.PortalHeight,
	seed = 17,
})
if not vfxOk or type(vfx) ~= "table" then
	warn("[TunnelEnvironmentServer] StormWaterfallVfx.build failed; continuing with stub waterfall: " .. tostring(vfx))
	local stubModel = Instance.new("Model")
	stubModel.Name = "CascadeVfx"
	stubModel.Parent = info.model
	stubModel:SetAttribute("BeamCount", 0)
	stubModel:SetAttribute("EmitterCount", 0)
	stubModel:SetAttribute("PoolParticlesMax", 0)
	vfx = setmetatable({
		Model = stubModel,
		buildFailed = true,
	}, {
		__index = function()
			return function() end
		end,
	})
end

local tunnel = info.model
tunnel:SetAttribute("WaterfallBuilt", true)
tunnel:SetAttribute("WaterfallOrigin", cfg.Origin)
tunnel:SetAttribute("WaterfallBackend", "StormWaterfallVfx")
tunnel:SetAttribute("QaWaterfallBeams", vfx.Model:GetAttribute("BeamCount"))
tunnel:SetAttribute("QaWaterfallEmitters", vfx.Model:GetAttribute("EmitterCount"))
tunnel:SetAttribute("QaWaterfallParticlesMax", vfx.Model:GetAttribute("PoolParticlesMax"))
tunnel:SetAttribute("QaWaterfallBudget", "9 main beams + 4 source spill + 4 side rivulets + 2 mid streams; 8 ambient emitters + 1 pooled burst emitter; 5 curtain sheets + 2 side panels; 3 whitewater + 2 foam patches; 1 backlight")
tunnel:SetAttribute("QaWaterfallAudioSource", "IntroSequence/WaterfallSystem/SourceLedgeAnchor")
tunnel:SetAttribute("QaWaterfallAudioId", WATERFALL_ROAR_ID)
tunnel:SetAttribute("QaWaterfallAudioSpatial", waterfallAudio ~= nil)
if waterfallAudio ~= nil then
	tunnel:SetAttribute("QaWaterfallAudioRollOffMin", waterfallAudio.sound.RollOffMinDistance)
	tunnel:SetAttribute("QaWaterfallAudioRollOffMax", waterfallAudio.sound.RollOffMaxDistance)
end

print(string.format(
	"[TunnelEnvironmentServer] Tunnel built at %s len=%d clear=%dx%d parts=%s waterfall beams=%s emitters=%s",
	tostring(cfg.Origin),
	cfg.Length,
	cfg.ClearWidth,
	cfg.ClearHeight,
	tostring(tunnel:GetAttribute("QaPartCount")),
	tostring(vfx.Model:GetAttribute("BeamCount")),
	tostring(vfx.Model:GetAttribute("EmitterCount"))
))

-- Dispatch -----------------------------------------------------------------------
local function normalizeAction(action)
	if type(action) ~= "string" then
		return ""
	end
	local a = string.lower(action)
	a = string.gsub(a, "%s+", "")
	return a
end

-- `remoteToo` is false for the attribute QA hook: clients already receive the
-- replicated attribute change, so firing the RemoteEvent as well would double
-- the burst on the client.
local function dispatchWaterfall(action, pos, remoteToo)
	local a = normalizeAction(action)
	if a == "" then
		return
	end
	local send = remoteToo ~= false
	if a == "bow" or a == "bowcross" or a == "bowsplash" then
		vfx:burstBowSplash(pos)
		if send then
			waterfallRemote:FireAllClients("bow", pos)
		end
	elseif a == "hull" or a == "hullcross" or a == "hullpass" then
		vfx:burstHullPass()
		if send then
			waterfallRemote:FireAllClients("hull")
		end
	elseif a == "stern" or a == "sternclear" then
		vfx:setSternClear()
		if send then
			waterfallRemote:FireAllClients("stern")
		end
	elseif a == "clear" or a == "cleareffects" or a == "reset" then
		vfx:clearEffects()
		vfx:setCascade(true)
		if send then
			waterfallRemote:FireAllClients("clear")
			waterfallRemote:FireAllClients("on")
		end
	elseif a == "cascadeon" or a == "on" then
		vfx:setCascade(true)
		if send then
			waterfallRemote:FireAllClients("on")
		end
	elseif a == "cascadeoff" or a == "off" then
		vfx:setCascade(false)
		if send then
			waterfallRemote:FireAllClients("off")
		end
	end
end

local function dispatchLens(action)
	local a = normalizeAction(action)
	if a == "" then
		return
	end
	if a == "bow" or a == "bowcross" then
		lensRemote:FireAllClients("Bow")
	elseif a == "hull" or a == "hullcross" then
		lensRemote:FireAllClients("Hull")
	elseif a == "stern" or a == "sternclear" then
		lensRemote:FireAllClients("Stern")
	elseif a == "clear" or a == "cleardrops" or a == "reset" then
		lensRemote:FireAllClients("Clear")
	elseif a == "demo" or a == "lensdemo" or a == "triggerfulldemo" then
		lensRemote:FireAllClients("Demo")
	end
end

-- QA attribute hooks on the Tunnel model.
local tunnelQAAction = tunnel:GetAttributeChangedSignal("QA_WaterfallAction")
tunnelQAAction:Connect(function()
	local action = tunnel:GetAttribute("QA_WaterfallAction")
	local pos = tunnel:GetAttribute("QA_WaterfallPos")
	dispatchWaterfall(action, if typeof(pos) == "Vector3" then pos else nil, false)
end)

-- QA_LensAction is consumed directly by the client WaterLensDroplets module
-- (replicated attribute change); no server-side forwarding needed.

-- Future ship-integration / server QA BindableEvent.
local existingHook = ServerScriptService:FindFirstChild("TunnelIntegration")
if existingHook ~= nil then
	existingHook:Destroy()
end
local hook = Instance.new("BindableEvent")
hook.Name = "TunnelIntegration"
hook.Parent = ServerScriptService

hook.Event:Connect(function(action, pos)
	local a = normalizeAction(action)
	if a == "" then
		return
	end
	if a == "lensdemo" or a == "demo" then
		-- "demo" triggers both a lens demo and a matching waterfall hull pass.
		dispatchLens("demo")
		if a == "demo" then
			dispatchWaterfall("hull")
		end
		return
	end
	if a == "lensclear" or a == "cleardrops" then
		dispatchLens("clear")
		return
	end
	if a == "bow" or a == "hull" or a == "stern" or a == "clear" or a == "cascadeon" or a == "cascadeoff" then
		dispatchWaterfall(a, pos)
		-- Crossing hooks also drive the local vision droplets.
		if a == "bow" then
			dispatchLens("bow")
		elseif a == "hull" then
			dispatchLens("hull")
		elseif a == "stern" then
			dispatchLens("stern")
		elseif a == "clear" then
			dispatchLens("clear")
		end
	end
end)

-- Combined QA hook convenience: allow the QA_LensAction attribute to also take
-- "DemoFull" which fires both lens demo and a waterfall hull pass.
-- (Kept separate from the plain handlers above so existing names stay simple.)
tunnel:SetAttribute("QA_Ready", true)
tunnel:SetAttribute("QA_Help", "Set Tunnel:SetAttribute('QA_LensAction','Demo'|'Bow'|'Hull'|'Stern'|'Clear') or 'QA_WaterfallAction' ('Bow'|'Hull'|'Stern'|'Clear'|'Off'|'On'), or fire ServerScriptService.TunnelIntegration:Fire('bow'|'hull'|'stern'|'lensDemo'|'clear').")
