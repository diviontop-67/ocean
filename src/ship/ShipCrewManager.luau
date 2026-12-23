--!nonstrict
--[[
ShipCrewManager - seats players on the ship's four crew seats.

Seat order (first join gets first free seat): Helm, Port, Starboard, Lookout.
On PlayerAdded / CharacterAdded the manager reserves a seat immediately, waits
for the character's Humanoid + HumanoidRootPart, teleports the root to the seat
CFrame raised by 2.5 studs, sits the Humanoid, tags character parts with the
"Crew" collision group, and sets Path-A jump compensation
(UseJumpPower=false, JumpHeight=7.32). Respawns are re-seated automatically.
The helm operator is the player seated at Helm; if they leave, the oldest
remaining crew member is promoted to the Helm seat.

QA attributes published on Workspace.PoolDebug:
  ShipCrewCount, ShipHelmUserId, ShipHelmName
]]

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local Workspace = game:GetService("Workspace")

local ShipCrewManager = {}
ShipCrewManager.__index = ShipCrewManager

ShipCrewManager.SeatOrder = { "Helm", "Port", "Starboard", "Lookout" }
ShipCrewManager.SeatPartNames = {
	Helm = "HelmSeat",
	Port = "PortSeat",
	Starboard = "StarboardSeat",
	Lookout = "LookoutSeat",
}

local DEFAULT_MAX_CREW = 4
local DEFAULT_JUMP_HEIGHT = 7.32
local SEAT_HOVER_STUDS = 2.5
local COLLISION_GROUP = "Crew"

local function getPoolDebug()
	local folder = Workspace:FindFirstChild("PoolDebug")
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = "PoolDebug"
		folder.Parent = Workspace
	end
	return folder
end

local function resolveConfig(opts)
	if opts and opts.config ~= nil then
		return opts.config
	end
	local ok, mod = pcall(function()
		local parent = script.Parent
		if parent == nil then
			return nil
		end
		return require(parent:WaitForChild("ShipConfig", 5))
	end)
	if ok and type(mod) == "table" then
		return mod
	end
	return nil
end

function ShipCrewManager.new(ship, opts)
	opts = opts or {}
	local config = resolveConfig(opts)
	local self = setmetatable({}, ShipCrewManager)
	self.ship = ship
	self.config = config
	self.seats = {}
	self.seatOccupant = {}
	self.assignments = {}
	self.joinOrder = {}
	self.helmPlayer = nil
	self.started = false
	self.connections = {}
	self.characterConnections = {}
	self.generation = 0
	self.seatHover = opts.seatHover or SEAT_HOVER_STUDS
	self.maxCrew = (config and config.Ship and config.Ship.MaxCrew) or opts.maxCrew or DEFAULT_MAX_CREW
	self.jumpHeight = (config and config.Crew and config.Crew.JumpHeight) or DEFAULT_JUMP_HEIGHT

	pcall(function()
		PhysicsService:RegisterCollisionGroup(COLLISION_GROUP)
	end)

	self:_resolveSeats()
	return self
end

function ShipCrewManager:_resolveSeats()
	local model = self.ship and self.ship.model
	local handleSeats = self.ship and self.ship.seats
	local seatsFolder = model and model:FindFirstChild("Seats")
	if seatsFolder == nil and self.ship and self.ship.root ~= nil then
		seatsFolder = self.ship.root:FindFirstChild("Seats")
	end
	for key, partName in pairs(ShipCrewManager.SeatPartNames) do
		local seat = self.seats[key]
		if seat == nil and handleSeats ~= nil then
			seat = handleSeats[key]
		end
		if seat == nil then
			seat = model and model:FindFirstChild(partName, true)
		end
		if seat == nil and seatsFolder ~= nil then
			seat = seatsFolder:FindFirstChild(partName)
		end
		if seat ~= nil then
			self.seats[key] = seat
		end
	end
end

function ShipCrewManager:_getSeat(seatName)
	local seat = self.seats[seatName]
	if seat == nil or seat.Parent == nil then
		self:_resolveSeats()
		seat = self.seats[seatName]
	end
	return seat
end

function ShipCrewManager:_publish()
	local count = 0
	for player, seatName in pairs(self.assignments) do
		if seatName ~= nil and player.Parent ~= nil then
			count += 1
		end
	end
	local dbg = getPoolDebug()
	dbg:SetAttribute("ShipCrewCount", count)
	dbg:SetAttribute("ShipHelmUserId", self.helmPlayer and self.helmPlayer.UserId or 0)
	dbg:SetAttribute("ShipHelmName", self.helmPlayer and self.helmPlayer.DisplayName or "")
end

function ShipCrewManager:_findFreeSeat()
	for _, name in ipairs(ShipCrewManager.SeatOrder) do
		if self.seatOccupant[name] == nil and self:_getSeat(name) ~= nil then
			return name
		end
	end
	return nil
end

function ShipCrewManager:_ensureAssignment(player)
	if player == nil or player.Parent == nil then
		return nil
	end
	local existing = self.assignments[player]
	if existing ~= nil then
		return existing
	end
	if #self.joinOrder >= self.maxCrew then
		return nil
	end
	local seatName = self:_findFreeSeat()
	if seatName == nil then
		return nil
	end
	self.assignments[player] = seatName
	self.seatOccupant[seatName] = player
	table.insert(self.joinOrder, player)
	if seatName == "Helm" and self.helmPlayer == nil then
		self.helmPlayer = player
	end
	self:_publish()
	return seatName
end

function ShipCrewManager:_tagCharacter(character)
	if character == nil then
		return
	end
	for _, desc in ipairs(character:GetDescendants()) do
		if desc:IsA("BasePart") then
			pcall(function()
				PhysicsService:SetPartCollisionGroup(desc, COLLISION_GROUP)
			end)
		end
	end
end

function ShipCrewManager:_applyJumpCompensation(humanoid)
	if humanoid == nil then
		return
	end
	pcall(function()
		humanoid.UseJumpPower = false
		humanoid.JumpHeight = self.jumpHeight
	end)
end

function ShipCrewManager:_seatCharacter(player, character)
	if not self.started or player == nil or player.Parent == nil then
		return
	end
	if character == nil or character.Parent == nil then
		return
	end
	local seatName = self:_ensureAssignment(player)
	if seatName == nil then
		return
	end
	if self.assignments[player] ~= seatName then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 10)
	local hrp = character:FindFirstChild("HumanoidRootPart") or character:WaitForChild("HumanoidRootPart", 10)
	if humanoid == nil or hrp == nil or humanoid.Parent == nil then
		return
	end
	if not self.started or self.assignments[player] ~= seatName then
		return
	end
	local seat = self:_getSeat(seatName)
	if seat == nil then
		return
	end

	self:_applyJumpCompensation(humanoid)
	self:_tagCharacter(character)

	local target = seat.CFrame * CFrame.new(0, self.seatHover, 0)
	pcall(function()
		hrp.CFrame = target
	end)
	pcall(function()
		seat:Sit(humanoid)
	end)
	-- The character may fully assemble a frame later; re-assert once.
	task.wait(0.05)
	if self.started and player.Parent ~= nil and character.Parent ~= nil and self.assignments[player] == seatName then
		local hum = character:FindFirstChildOfClass("Humanoid")
		if hum ~= nil then
			self:_applyJumpCompensation(hum)
		end
		self:_tagCharacter(character)
	end
	self:_publish()
end

function ShipCrewManager:_connectCharacter(player)
	if self.characterConnections[player] ~= nil then
		return
	end
	local conn = player.CharacterAdded:Connect(function(character)
		local gen = self.generation
		task.spawn(function()
			if gen ~= self.generation then
				return
			end
			self:_seatCharacter(player, character)
		end)
	end)
	self.characterConnections[player] = conn
end

function ShipCrewManager:_disconnectCharacter(player)
	local conn = self.characterConnections[player]
	if conn ~= nil then
		pcall(function()
			conn:Disconnect()
		end)
		self.characterConnections[player] = nil
	end
end

function ShipCrewManager:_onPlayerAdded(player)
	if not self.started then
		return
	end
	self:_connectCharacter(player)
	-- Reserve the seat in join order immediately, then seat the character.
	self:_ensureAssignment(player)
	if player.Character ~= nil then
		local character = player.Character
		task.spawn(function()
			self:_seatCharacter(player, character)
		end)
	end
end

function ShipCrewManager:_removeFromRoster(player)
	local seatName = self.assignments[player]
	if seatName ~= nil then
		self.assignments[player] = nil
		if self.seatOccupant[seatName] == player then
			self.seatOccupant[seatName] = nil
		end
	end
	for i = #self.joinOrder, 1, -1 do
		if self.joinOrder[i] == player then
			table.remove(self.joinOrder, i)
		end
	end
	self:_disconnectCharacter(player)
end

function ShipCrewManager:_promoteOldest()
	self.helmPlayer = nil
	local candidate = nil
	for _, p in ipairs(self.joinOrder) do
		if p.Parent ~= nil and self.assignments[p] ~= nil then
			candidate = p
			break
		end
	end
	if candidate == nil then
		return
	end
	local oldSeatName = self.assignments[candidate]
	if oldSeatName == "Helm" then
		self.helmPlayer = candidate
		if self.seatOccupant.Helm == nil then
			self.seatOccupant.Helm = candidate
		end
		return
	end
	if oldSeatName ~= nil and self.seatOccupant[oldSeatName] == candidate then
		self.seatOccupant[oldSeatName] = nil
	end
	-- Helm seat may still hold the departing player's reference; clear it.
	self.seatOccupant.Helm = candidate
	self.assignments[candidate] = "Helm"
	self.helmPlayer = candidate
	local character = candidate.Character
	if character ~= nil then
		local gen = self.generation
		task.spawn(function()
			if gen == self.generation then
				self:_seatCharacter(candidate, character)
			end
		end)
	end
end

function ShipCrewManager:_onPlayerRemoving(player)
	local wasHelm = self.helmPlayer == player
	self:_removeFromRoster(player)
	if wasHelm then
		self:_promoteOldest()
	end
	self:_publish()
end

function ShipCrewManager:start()
	if self.started then
		return
	end
	self.started = true
	self.generation += 1
	self:_resolveSeats()
	self.connections[#self.connections + 1] = Players.PlayerAdded:Connect(function(player)
		self:_onPlayerAdded(player)
	end)
	self.connections[#self.connections + 1] = Players.PlayerRemoving:Connect(function(player)
		self:_onPlayerRemoving(player)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		self:_onPlayerAdded(player)
	end
	self:_publish()
end

function ShipCrewManager:stop()
	if not self.started then
		return
	end
	self.started = false
	self.generation += 1
	for _, conn in ipairs(self.connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	self.connections = {}
	for player in pairs(self.characterConnections) do
		self:_disconnectCharacter(player)
	end
	self.characterConnections = {}
end

function ShipCrewManager:seatPlayer(player)
	if player == nil or player.Parent == nil then
		return false
	end
	self:_resolveSeats()
	self:_connectCharacter(player)
	local seatName = self:_ensureAssignment(player)
	if seatName == nil then
		return false
	end
	local character = player.Character
	if character ~= nil then
		task.spawn(function()
			self:_seatCharacter(player, character)
		end)
	end
	self:_publish()
	return true
end

function ShipCrewManager:unseatPlayer(player)
	if player == nil then
		return false
	end
	local seatName = self.assignments[player]
	if seatName == nil then
		return false
	end
	local wasHelm = self.helmPlayer == player
	self:_removeFromRoster(player)
	local character = player.Character
	if character ~= nil then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local hrp = character:FindFirstChild("HumanoidRootPart")
		pcall(function()
			if humanoid ~= nil then
				humanoid.Sit = false
			end
		end)
		if hrp ~= nil then
			pcall(function()
				hrp.CFrame = hrp.CFrame + Vector3.new(0, 4, 8)
			end)
		end
	end
	if wasHelm then
		self:_promoteOldest()
	end
	self:_publish()
	return true
end

function ShipCrewManager:getHelmPlayer()
	return self.helmPlayer
end

function ShipCrewManager:getCrewPlayers()
	local list = {}
	for _, player in ipairs(self.joinOrder) do
		if player.Parent ~= nil and self.assignments[player] ~= nil then
			list[#list + 1] = player
		end
	end
	return list
end

function ShipCrewManager:getSeatName(player)
	return player ~= nil and self.assignments[player] or nil
end

function ShipCrewManager:refresh()
	self:_resolveSeats()
	-- Drop roster entries for players that are no longer present.
	for i = #self.joinOrder, 1, -1 do
		local p = self.joinOrder[i]
		if p.Parent == nil then
			local wasHelm = self.helmPlayer == p
			self:_removeFromRoster(p)
			if wasHelm then
				self:_promoteOldest()
			end
		end
	end
	-- Seat any unassigned players and re-seat assigned characters.
	for _, player in ipairs(Players:GetPlayers()) do
		if self.assignments[player] == nil then
			self:_ensureAssignment(player)
		end
		local character = player.Character
		if character ~= nil and self.assignments[player] ~= nil then
			local gen = self.generation
			task.spawn(function()
				if gen == self.generation then
					self:_seatCharacter(player, character)
				end
			end)
		end
	end
	self:_publish()
end

return ShipCrewManager
