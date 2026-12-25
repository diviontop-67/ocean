--!strict
--[[
ServiceUtil - shared server-side helpers for the gameplay bootstrap and
modules: sibling/shared requires, remote/folder creation, QA counters, player
root lookup and ship references.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

local ServiceUtil = {}

local function requireSiblingName(name: string): any
	local parent = script.Parent
	if parent ~= nil then
		local mod = parent:FindFirstChild(name)
		if mod ~= nil then
			local ok, res = pcall(require, mod)
			if ok then
				return res
			end
			warn(string.format("[ServiceUtil] require sibling %s failed: %s", name, tostring(res)))
		end
	end
	local ok2, res2 = pcall(function()
		return require("./" .. name)
	end)
	if ok2 then
		return res2
	end
	return nil
end

local function sharedFolder(): Instance?
	local folder = ReplicatedStorage:FindFirstChild("GameplayShared")
	if folder == nil then
		local ok, res = pcall(function()
			return ReplicatedStorage:WaitForChild("GameplayShared", 15)
		end)
		if ok then
			folder = res
		end
	end
	return folder
end

function ServiceUtil.requireSibling(name: string): any
	return requireSiblingName(name)
end

function ServiceUtil.requireShared(name: string): any
	local folder = sharedFolder()
	if folder == nil then
		warn("[ServiceUtil] GameplayShared folder missing while requiring " .. name)
		return nil
	end
	local mod = folder:FindFirstChild(name)
	if mod == nil then
		local ocean = ReplicatedStorage:FindFirstChild("OceanShared")
		if ocean ~= nil then
			mod = ocean:FindFirstChild(name)
		end
	end
	if mod == nil then
		mod = folder:WaitForChild(name, 10)
	end
	if mod == nil then
		warn("[ServiceUtil] GameplayShared." .. name .. " missing")
		return nil
	end
	local ok, res = pcall(require, mod)
	if not ok then
		warn(string.format("[ServiceUtil] require shared %s failed: %s", name, tostring(res)))
		return nil
	end
	return res
end

function ServiceUtil.ensureFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

function ServiceUtil.ensureRemoteEvent(parent: Instance, name: string): RemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("RemoteEvent") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

function ServiceUtil.ensureBindableEvent(parent: Instance, name: string): BindableEvent
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("BindableEvent") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local event = Instance.new("BindableEvent")
	event.Name = name
	event.Parent = parent
	return event
end

function ServiceUtil.getPoolDebug(): Folder
	local folder = Workspace:FindFirstChild("PoolDebug")
	if folder == nil or not folder:IsA("Folder") then
		if folder ~= nil then
			folder:Destroy()
		end
		folder = Instance.new("Folder")
		folder.Name = "PoolDebug"
		folder.Parent = Workspace
	end
	return folder :: Folder
end

function ServiceUtil.incrementCounter(name: string, amount: number?): number
	local dbg = ServiceUtil.getPoolDebug()
	local current = tonumber(dbg:GetAttribute(name)) or 0
	local nextValue = current + (tonumber(amount) or 1)
	dbg:SetAttribute(name, nextValue)
	return nextValue
end

function ServiceUtil.setDebugAttribute(name: string, value: any): ()
	ServiceUtil.getPoolDebug():SetAttribute(name, value)
end

function ServiceUtil.isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function ServiceUtil.getShipModel(): Model?
	local model = Workspace:FindFirstChild("ExistingShip")
	if model ~= nil and model:IsA("Model") then
		return model
	end
	return nil
end

function ServiceUtil.getShipRoot(): BasePart?
	local model = ServiceUtil.getShipModel()
	if model ~= nil then
		local root = model:FindFirstChild("ShipRoot") or model.PrimaryPart
		if root ~= nil and root:IsA("BasePart") then
			return root
		end
	end
	return nil
end

function ServiceUtil.getCharacterRoot(player: Player): BasePart?
	local character = player.Character
	if character == nil then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil and root:IsA("BasePart") then
		return root
	end
	return nil
end

function ServiceUtil.getPlayerSessionId(player: Player): string?
	if player:GetAttribute("VoyageMode") ~= "Game" then
		return nil
	end
	local id = player:GetAttribute("VoyageSessionId")
	if type(id) ~= "string" or #id < 1 or #id > 64 then
		return nil
	end
	return id
end

function ServiceUtil.getCrewPlayersInSession(sessionId: string?): { Player }
	local out = {}
	if type(sessionId) ~= "string" or sessionId == "" then
		return out
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if ServiceUtil.getPlayerSessionId(player) == sessionId then
			table.insert(out, player)
		end
	end
	return out
end

function ServiceUtil.countCrewPlayers(): number
	local count = 0
	for _, player in ipairs(Players:GetPlayers()) do
		if ServiceUtil.getPlayerSessionId(player) ~= nil then
			count += 1
		end
	end
	return math.max(1, count)
end

function ServiceUtil.destroyChildren(container: Instance?, keep: { [string]: boolean }?)
	if container == nil then
		return
	end
	for _, child in ipairs(container:GetChildren()) do
		if keep == nil or keep[child.Name] ~= true then
			child:Destroy()
		end
	end
end

function ServiceUtil.sanitizeString(value: any, maxLength: number): string?
	if type(value) ~= "string" then
		return nil
	end
	if #value < 1 or #value > (maxLength or 64) then
		return nil
	end
	return value
end

function ServiceUtil.getVoyagePhase(): string
	return tostring(Workspace:GetAttribute("TT_VoyagePhase") or "AwaitingValidatedPlayers")
end

return ServiceUtil
