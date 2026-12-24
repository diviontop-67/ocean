--!nonstrict
--[[
ShipCrewManager - seats players on the ship's four crew seats and lets them
walk the deck.

Seat order (first join gets first free seat): Helm, Port, Starboard, Lookout.
On PlayerAdded / CharacterAdded the manager reserves a seat, waits for the
character's Humanoid + HumanoidRootPart, teleports the root to the seat CFrame
raised by 2.5 studs, sits the Humanoid, tags character parts with the
"CrewSeated" collision group, and sets Path-A jump compensation
(UseJumpPower=false, JumpHeight=7.32). Respawns are re-seated automatically
(standing off a seat is never undone by a refresh/heartbeat).

Standing off a seat (Space/jump or the client Leave Helm key) keeps the player
in the crew roster: the manager detects the cleared Seat.Occupant, retags the
character "Crew" (so it walks on the ShipDeck slabs), places the root safely on
the deck above the seat if it ended up below the surface, frees the seat
reservation and clears the helm operator.  A ProximityPrompt on every seat
("Take the Helm" on HelmSeat) lets a standing crew member sit back down.

QA attributes published on Workspace.PoolDebug:
  ShipCrewCount, ShipHelmUserId, ShipHelmName, ShipHelmSeated
]]

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local RunService = game:GetService("RunService")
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
local STANDING_COLLISION_GROUP = "Crew"
local SEATED_COLLISION_GROUP = "CrewSeated"
local SEAT_POLL_INTERVAL = 0.1
local STANDING_ROOT_HEIGHT = 3.2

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
	self.crew = {}
	self.joinOrder = {}
	self.helmPlayer = nil
	self.seated = {}
	self.standing = {}
	self.lastRecover = {}
	self.prompts = {}
	self.promptConns = {}
	self.started = false
	self.connections = {}
	self.characterConnections = {}
	self.generation = 0
	self.pollAcc = 0
	self.seatHover = opts.seatHover or SEAT_HOVER_STUDS
	self.maxCrew = (config and config.Ship and config.Ship.MaxCrew) or opts.maxCrew or DEFAULT_MAX_CREW
	self.jumpHeight = (config and config.Crew and config.Crew.JumpHeight) or DEFAULT_JUMP_HEIGHT

	pcall(function()
		PhysicsService:RegisterCollisionGroup(STANDING_COLLISION_GROUP)
	end)
	pcall(function()
		PhysicsService:RegisterCollisionGroup(SEATED_COLLISION_GROUP)
	end)

	self:_resolveSeats()
	self:_ensurePrompts()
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

function ShipCrewManager:_ensurePrompts()
	for seatName, seat in pairs(self.seats) do
		if seat ~= nil and seat.Parent ~= nil and seat:IsA("BasePart") then
			local promptName = if seatName == "Helm" then "TakeHelmPrompt" else "TakeSeatPrompt"
			local prompt = seat:FindFirstChild(promptName)
			if prompt == nil or not prompt:IsA("ProximityPrompt") then
				prompt = Instance.new("ProximityPrompt")
				prompt.Name = promptName
				prompt.ActionText = if seatName == "Helm" then "Take the Helm" else "Take a Seat"
				prompt.ObjectText = "Ship"
				prompt.HoldDuration = 0
				prompt.MaxActivationDistance = 9
				prompt.RequiresLineOfSight = false
				prompt.KeyboardKeyCode = Enum.KeyCode.F
				prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
				prompt.Enabled = true
				prompt.Parent = seat
			end
			if self.prompts[seatName] ~= prompt then
				local oldConn = self.promptConns[seatName]
				if oldConn ~= nil then
					pcall(function()
						oldConn:Disconnect()
					end)
				end
				self.prompts[seatName] = prompt
				self.promptConns[seatName] = prompt.Triggered:Connect(function(player)
					if not self.started then
						return
					end
					pcall(function()
						self:seatAt(player, seatName)
					end)
				end)
			end
		end
	end
end

function ShipCrewManager:_publish()
	local count = 0
	for _, player in ipairs(self.joinOrder) do
		if player.Parent ~= nil and self.crew[player] == true then
			count += 1
		end
	end
	local dbg = getPoolDebug()
	dbg:SetAttribute("ShipCrewCount", count)
	dbg:SetAttribute("ShipHelmUserId", self.helmPlayer and self.helmPlayer.UserId or 0)
	dbg:SetAttribute("ShipHelmName", self.helmPlayer and self.helmPlayer.DisplayName or "")
	dbg:SetAttribute("ShipHelmSeated", self.helmPlayer ~= nil)
end

function ShipCrewManager:_findFreeSeat()
	for _, name in ipairs(ShipCrewManager.SeatOrder) do
		if self.seatOccupant[name] == nil and self:_getSeat(name) ~= nil then
			return name
		end
	end
	return nil
end

function ShipCrewManager:_ensureCrew(player)
	if player == nil or player.Parent == nil then
		return false
	end
	if self.crew[player] == true then
		for _, p in ipairs(self.joinOrder) do
			if p == player then
				return true
			end
		end
		table.insert(self.joinOrder, player)
		return true
	end
	local active = 0
	for _, p in ipairs(self.joinOrder) do
		if p.Parent ~= nil and self.crew[p] == true then
			active += 1
		end
	end
	if active >= self.maxCrew then
		return false
	end
	self.crew[player] = true
	table.insert(self.joinOrder, player)
	return true
end

function ShipCrewManager:_ensureAssignment(player)
	if player == nil or player.Parent == nil then
		return nil
	end
	local existing = self.assignments[player]
	if existing ~= nil then
		local existingSeat = self:_getSeat(existing)
		if existingSeat ~= nil and (self.seatOccupant[existing] == nil or self.seatOccupant[existing] == player) then
			self.seatOccupant[existing] = player
			return existing
		end
		self.assignments[player] = nil
	end
	if not self:_ensureCrew(player) then
		return nil
	end
	local seatName = self:_findFreeSeat()
	if seatName == nil then
		return nil
	end
	self.assignments[player] = seatName
	self.seatOccupant[seatName] = player
	self:_publish()
	return seatName
end

function ShipCrewManager:_tagCharacter(character, groupName)
	if character == nil then
		return
	end
	local group = groupName or STANDING_COLLISION_GROUP
	for _, desc in ipairs(character:GetDescendants()) do
		if desc:IsA("BasePart") then
			pcall(function()
				PhysicsService:SetPartCollisionGroup(desc, group)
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

-- Local deck surface height (ship-local Y) for a given seat's deck area.
function ShipCrewManager:_deckSurfaceLocalY(seatName)
	local root = self.ship and self.ship.root
	local deckY = 3.0
	if root ~= nil then
		local attr = root:GetAttribute("ShipDeckY")
		if type(attr) == "number" then
			deckY = attr
		end
	end
	if seatName == "Helm" then
		local model = self.ship and self.ship.model
		if model ~= nil and model:FindFirstChild("SternCastleDeck", true) ~= nil then
			return deckY + 2.445 -- raised stern castle deck top (5.445 at deckY 3)
		end
	end
	return deckY + 0.25 -- main deck plank top
end

-- Ensure a just-unseated / fallen character is standing on the deck rather than
-- embedded in it or left in the ocean (seated HRP sits ~2 studs above the deck).
-- force=true skips the "already above deck" early-out for out-of-bounds recovery.
function ShipCrewManager:_placeOnDeck(character, humanoid, seatName, force)
	local root = self.ship and self.ship.root
	local hrp = character ~= nil and character:FindFirstChild("HumanoidRootPart") or nil
	if root == nil or root.Parent == nil or hrp == nil then
		return
	end
	local ok, rootCF = pcall(function()
		return root.CFrame
	end)
	if not ok or typeof(rootCF) ~= "CFrame" then
		return
	end
	local localPos = rootCF:PointToObjectSpace(hrp.Position)
	local surfaceY = self:_deckSurfaceLocalY(seatName)
	local targetY = surfaceY + STANDING_ROOT_HEIGHT
	if not force and localPos.Y >= surfaceY + 2.8 then
		pcall(function()
			if humanoid ~= nil then
				humanoid.Sit = false
			end
		end)
		return
	end
	local x = math.clamp(localPos.X, -6.2, 6.2)
	local z
	if seatName == "Helm" then
		-- Stern castle deck, stepping slightly forward of the wheel.
		z = math.clamp(localPos.Z, 18.5, 26.5)
		z = math.min(z, 20.5)
	else
		-- Main deck inner footprint.
		z = math.clamp(localPos.Z, -19.0, 15.5)
	end
	local okRot, rotation = pcall(function()
		return hrp.CFrame - hrp.CFrame.Position
	end)
	if not okRot or rotation == nil then
		rotation = CFrame.new()
	end
	local newCF = rootCF * CFrame.new(x, targetY, z) * rotation
	pcall(function()
		if humanoid ~= nil then
			humanoid.Sit = false
		end
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		hrp.CFrame = newCF
	end)
end

-- Recovery for a standing crew member who somehow ended up in the ocean or
-- far outside the ship (fast sailing, physics bounce, etc.). Rate-limited so
-- normal deck walking is never disturbed.
function ShipCrewManager:_checkStandingRecovery(player, character, humanoid)
	local root = self.ship and self.ship.root
	if root == nil or root.Parent == nil or character == nil or humanoid == nil then
		return
	end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if hrp == nil then
		return
	end
	local ok, rootCF = pcall(function()
		return root.CFrame
	end)
	if not ok or typeof(rootCF) ~= "CFrame" then
		return
	end
	-- Docked tunnel phases: allow crew to step off the ship onto the tunnel
	-- dock and walk to the refit counter instead of recovering them to deck.
	local phase = Workspace:GetAttribute("TT_VoyagePhase")
	if phase == "ReturningToTunnel" or phase == "Debrief" or phase == "Closed" or phase == "TunnelPreparation" or phase == "Departing" then
		local greybox = Workspace:FindFirstChild("TT_Greybox")
		local marker = greybox ~= nil and greybox:FindFirstChild("TunnelRefitPoint", true) or nil
		if marker ~= nil and marker:IsA("BasePart") then
			if (hrp.Position - marker.Position).Magnitude <= 30 then
				return
			end
		end
	end
	local dims = self.ship and self.ship.dims
	local shipCfg = self.config and self.config.Ship
	local L = (dims and dims.Length) or (shipCfg and shipCfg.Length) or 56
	local B = (dims and dims.Beam) or (shipCfg and shipCfg.Beam) or 18
	local halfL = L * 0.5
	local deckY = 3.0
	local attr = root:GetAttribute("ShipDeckY")
	if type(attr) == "number" then
		deckY = attr
	end
	local localPos = rootCF:PointToObjectSpace(hrp.Position)
	local inSternArea = localPos.Z > halfL - 11
	local surfaceY = if inSternArea then self:_deckSurfaceLocalY("Helm") else self:_deckSurfaceLocalY("Lookout")
	local outX = math.abs(localPos.X) > B * 0.6
	local outZ = localPos.Z < -L * 0.55 or localPos.Z > L * 0.55
	local underDeck = localPos.Y < surfaceY - 3.0
	if not (outX or outZ or underDeck) then
		return
	end
	local now = os.clock()
	local last = self.lastRecover[player] or -100
	if now - last < 0.5 then
		return
	end
	self.lastRecover[player] = now
	local seatHint = if inSternArea then "Helm" else "Lookout"
	self:_tagCharacter(character, STANDING_COLLISION_GROUP)
	self:_placeOnDeck(character, humanoid, seatHint, true)
end

function ShipCrewManager:_seatCharacter(player, character)
	if not self.started or player == nil or player.Parent == nil then
		return
	end
	if character == nil or character.Parent == nil then
		return
	end
	if not self:_ensureCrew(player) then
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

	self.standing[player] = false
	self:_applyJumpCompensation(humanoid)
	self:_tagCharacter(character, SEATED_COLLISION_GROUP)

	-- Stand up first if the humanoid is sitting in a different seat.
	if humanoid.SeatPart ~= nil and humanoid.SeatPart ~= seat then
		pcall(function()
			humanoid.Sit = false
		end)
		task.wait(0.05)
	end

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
			self:_tagCharacter(character, SEATED_COLLISION_GROUP)
			local currentSeat = self:_getSeat(seatName)
			if currentSeat ~= nil and currentSeat.Occupant == hum then
				self.seated[player] = true
				self.standing[player] = false
				if seatName == "Helm" then
					self.helmPlayer = player
				end
			end
		end
	end
	self:_publish()
end

function ShipCrewManager:_onLeftSeat(player, character, humanoid, seatName)
	self.seated[player] = false
	self.standing[player] = true
	self:_tagCharacter(character, STANDING_COLLISION_GROUP)
	self:_placeOnDeck(character, humanoid, seatName)
	if self.seatOccupant[seatName] == player then
		self.seatOccupant[seatName] = nil
	end
	if self.assignments[player] == seatName then
		self.assignments[player] = nil
	end
	if self.helmPlayer == player then
		self.helmPlayer = nil
	end
	self:_publish()
end

function ShipCrewManager:_poll()
	if not self.started then
		return
	end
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
	for _, player in ipairs(self.joinOrder) do
		if player.Parent ~= nil and self.crew[player] == true then
			local seatName = self.assignments[player]
			local character = player.Character
			local humanoid = character ~= nil and character:FindFirstChildOfClass("Humanoid") or nil
			local seat = seatName ~= nil and self:_getSeat(seatName) or nil
			if seat ~= nil and humanoid ~= nil then
				if seat.Occupant == humanoid then
					if not self.seated[player] then
						self.seated[player] = true
						self.standing[player] = false
						self:_tagCharacter(character, SEATED_COLLISION_GROUP)
						self:_applyJumpCompensation(humanoid)
						if seatName == "Helm" then
							self.helmPlayer = player
						end
						self:_publish()
					end
				elseif self.seated[player] then
					self:_onLeftSeat(player, character, humanoid, seatName)
				end
			elseif self.seated[player] then
				self.seated[player] = false
				if self.helmPlayer == player then
					self.helmPlayer = nil
				end
				self:_publish()
			end
			-- Standing crew (off seat, not at helm): recover if they left the ship.
			if not self.seated[player] and self.assignments[player] == nil and self.helmPlayer ~= player then
				local standChar = player.Character
				local standHum = standChar ~= nil and standChar:FindFirstChildOfClass("Humanoid") or nil
				if standHum ~= nil and standHum.Health > 0 and not standHum.Sit and standHum.SeatPart == nil then
					local okRecover, recoverErr = pcall(function()
						self:_checkStandingRecovery(player, standChar, standHum)
					end)
					if not okRecover then
						warn("[ShipCrewManager] standing recovery failed: " .. tostring(recoverErr))
					end
				end
			end
		end
	end
	-- Prompts are hidden while their seat is physically occupied.
	for seatName, prompt in pairs(self.prompts) do
		if prompt ~= nil and prompt.Parent ~= nil then
			local seat = self:_getSeat(seatName)
			local occupied = seat ~= nil and seat.Occupant ~= nil
			if prompt.Enabled == occupied then
				prompt.Enabled = not occupied
			end
		end
	end
end

--- Seat a standing crew member at a specific seat (ProximityPrompt path).
function ShipCrewManager:seatAt(player, seatName)
	if not self.started or player == nil or player.Parent == nil or type(seatName) ~= "string" then
		return false
	end
	self:_resolveSeats()
	local seat = self:_getSeat(seatName)
	if seat == nil then
		return false
	end
	if not self:_ensureCrew(player) then
		return false
	end
	local character = player.Character
	if character == nil or character.Parent == nil then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or hrp == nil or humanoid.Health <= 0 then
		return false
	end
	if seat.Occupant ~= nil and seat.Occupant ~= humanoid then
		return false
	end
	local reservedBy = self.seatOccupant[seatName]
	if reservedBy ~= nil and reservedBy ~= player and self.seated[reservedBy] then
		return false
	end
	if reservedBy ~= nil and reservedBy ~= player and reservedBy.Parent ~= nil and self.assignments[reservedBy] == seatName then
		local otherChar = reservedBy.Character
		local otherHum = otherChar ~= nil and otherChar:FindFirstChildOfClass("Humanoid") or nil
		if otherHum ~= nil and otherHum.SeatPart == seat then
			return false
		end
	end
	-- Free the seat the player is currently sitting in, if any.
	if humanoid.SeatPart ~= nil or humanoid.Sit then
		pcall(function()
			humanoid.Sit = false
		end)
		if humanoid.SeatPart ~= nil then
			task.wait(0.05)
			if seat.Occupant ~= nil and seat.Occupant ~= humanoid then
				return false
			end
		end
	end
	local oldSeatName = self.assignments[player]
	if oldSeatName ~= nil and oldSeatName ~= seatName then
		if self.seatOccupant[oldSeatName] == player then
			self.seatOccupant[oldSeatName] = nil
		end
		if oldSeatName == "Helm" and self.helmPlayer == player then
			self.helmPlayer = nil
		end
		self.seated[player] = false
	end
	if self.helmPlayer ~= nil and self.helmPlayer ~= player and seatName == "Helm" then
		-- Another player still holds the helm seat reservation; clear it only if
		-- they are no longer physically seated there.
		local otherChar = self.helmPlayer.Character
		local otherHum = otherChar ~= nil and otherChar:FindFirstChildOfClass("Humanoid") or nil
		if otherHum ~= nil and otherHum.SeatPart == seat then
			return false
		end
		self.helmPlayer = nil
	end
	self.assignments[player] = seatName
	self.seatOccupant[seatName] = player
	self.standing[player] = false
	self:_publish()
	task.spawn(function()
		self:_seatCharacter(player, character)
	end)
	return true
end

function ShipCrewManager:_connectCharacter(player)
	if self.characterConnections[player] ~= nil then
		return
	end
	local conn = player.CharacterAdded:Connect(function(character)
		local gen = self.generation
		self.seated[player] = false
		self.standing[player] = false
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
	if self:_ensureCrew(player) then
		self:_ensureAssignment(player)
	end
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
	self.crew[player] = nil
	self.seated[player] = nil
	self.standing[player] = nil
	self.lastRecover[player] = nil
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
		if p.Parent ~= nil and self.crew[p] == true then
			candidate = p
			break
		end
	end
	if candidate == nil then
		return
	end
	local oldSeatName = self.assignments[candidate]
	if oldSeatName == "Helm" then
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
	self.seated[candidate] = false
	self.standing[candidate] = false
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
	self:_ensurePrompts()
	self.connections[#self.connections + 1] = Players.PlayerAdded:Connect(function(player)
		self:_onPlayerAdded(player)
	end)
	self.connections[#self.connections + 1] = Players.PlayerRemoving:Connect(function(player)
		self:_onPlayerRemoving(player)
	end)
	self.connections[#self.connections + 1] = RunService.Heartbeat:Connect(function(dt)
		if not self.started then
			return
		end
		self.pollAcc += dt
		if self.pollAcc >= SEAT_POLL_INTERVAL then
			self.pollAcc = 0
			local ok, err = pcall(function()
				self:_poll()
			end)
			if not ok then
				warn("[ShipCrewManager] poll failed: " .. tostring(err))
			end
		end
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
	for seatName, conn in pairs(self.promptConns) do
		pcall(function()
			conn:Disconnect()
		end)
		self.promptConns[seatName] = nil
	end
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
	self:_ensurePrompts()
	self:_connectCharacter(player)
	self:_ensureCrew(player)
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
	local character = player.Character
	if character ~= nil then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local hrp = character:FindFirstChild("HumanoidRootPart")
		self:_tagCharacter(character, STANDING_COLLISION_GROUP)
		self:_placeOnDeck(character, humanoid, seatName)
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
	self.seated[player] = false
	self.standing[player] = true
	self:_removeFromRoster(player)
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
		if player.Parent ~= nil and self.crew[player] == true then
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
	self:_ensurePrompts()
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
	-- Seat any unassigned players; never re-seat someone who voluntarily stood up.
	for _, player in ipairs(Players:GetPlayers()) do
		if self:_ensureCrew(player) then
			if self.assignments[player] == nil and not self.standing[player] then
				self:_ensureAssignment(player)
			end
			local character = player.Character
			if character ~= nil and self.assignments[player] ~= nil and not self.seated[player] and not self.standing[player] then
				local gen = self.generation
				task.spawn(function()
					if gen == self.generation then
						self:_seatCharacter(player, character)
					end
				end)
			end
		end
	end
	self:_publish()
end

return ShipCrewManager
