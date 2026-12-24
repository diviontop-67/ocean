--!strict
--[[
FishingRodController - client-side fishing rod holder interaction for the
wooden ship. The holder and displayed rod are welded to the ship in the
ShipVisualModel template (between the stern stairs). Holding E near the holder
gives the local player the fishing rod (welded to the right hand, with a
FishingRodMount attachment at the tip so the existing fishing line origin uses
it). No UI is created. Purely local visual/equipment state for now.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local FishingRodController = {}
FishingRodController.__index = FishingRodController

FishingRodController.HoldSeconds = 0.45
FishingRodController.InteractDistance = 9.0

local function findShipPart(name: string): BasePart?
	local ship = Workspace:FindFirstChild("ExistingShip")
	if ship == nil then
		return nil
	end
	local inst = ship:FindFirstChild(name, true)
	if inst ~= nil and inst:IsA("BasePart") then
		return inst
	end
	return nil
end

local function getCharacterParts()
	local player = Players.LocalPlayer
	local char = player and player.Character
	if char == nil then
		return nil, nil, nil
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	if root ~= nil and not root:IsA("BasePart") then
		root = nil
	end
	if root == nil then
		local primary = char.PrimaryPart
		if primary ~= nil and primary:IsA("BasePart") then
			root = primary
		end
	end
	local hand = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm") or char:FindFirstChild("Hand")
	if hand ~= nil and not hand:IsA("BasePart") then
		hand = nil
	end
	if hand == nil then
		local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
		if torso ~= nil and torso:IsA("BasePart") then
			hand = torso
		end
	end
	return char, root, hand
end

local function isGamepadHeld(): boolean
	local ok, held = pcall(function()
		return UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonX)
	end)
	return ok and held == true
end

function FishingRodController.new()
	local self = setmetatable({}, FishingRodController)
	self.HoldElapsed = 0
	self.Taken = false
	self.HeldRod = nil
	self.RodTemplate = nil
	self.Holder = nil
	self.DisplayRod = nil
	self.Connection = nil
	self.CharacterConnections = {}
	return self
end

function FishingRodController:_cacheShipParts()
	if self.RodTemplate ~= nil and self.RodTemplate.Parent ~= nil then
		return
	end
	local holder = findShipPart("FishRodHolder")
	local display = findShipPart("FishRodInHolder")
	if holder ~= nil then
		self.Holder = holder
	end
	if display ~= nil then
		self.DisplayRod = display
		if self.RodTemplate == nil then
			local template = display:Clone()
			template.Name = "FishingRodTemplate"
			template.Anchored = false
			template.CanCollide = false
			template.CanTouch = false
			template.CanQuery = false
			template.Massless = true
			template.Parent = nil
			self.RodTemplate = template
		end
	end
end

function FishingRodController:_hideDisplayRod()
	local display = self.DisplayRod
	if display ~= nil and display.Parent ~= nil then
		display.Transparency = 1
		display.CanQuery = false
		display.CanTouch = false
		display.CastShadow = false
	end
end

function FishingRodController:_destroyHeldRod()
	local held = self.HeldRod
	if held ~= nil then
		self.HeldRod = nil
		if held.Parent ~= nil then
			held:Destroy()
		end
	end
end

function FishingRodController:_attachRodToCharacter()
	local player = Players.LocalPlayer
	local char, root, hand = getCharacterParts()
	if char == nil or root == nil or hand == nil then
		return
	end
	if self.RodTemplate == nil then
		self:_cacheShipParts()
	end
	if self.RodTemplate == nil then
		return
	end
	self:_destroyHeldRod()
	local rod = self.RodTemplate:Clone()
	rod.Name = "HeldFishingRod"
	rod.Anchored = false
	rod.CanCollide = false
	rod.CanTouch = false
	rod.CanQuery = false
	rod.Massless = true
	rod.CastShadow = true
	rod.Transparency = 0
	local halfLength = math.max(1.0, rod.Size.Z * 0.5)
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then
		flat = Vector3.new(0, 0, -1)
	end
	flat = flat.Unit
	-- The rod mesh tip is its local +Z axis; hold it forward and angled up.
	local dir = (flat * 0.78 + Vector3.new(0, 0.62, 0)).Unit
	local gripPos = hand.Position + Vector3.new(0, 0.2, 0) + flat * 0.28
	local center = gripPos + dir * math.max(0.35, halfLength - 1.15)
	local xAxis = Vector3.new(0, 1, 0):Cross(dir)
	if xAxis.Magnitude < 1e-4 then
		xAxis = Vector3.new(1, 0, 0)
	end
	xAxis = xAxis.Unit
	local yAxis = dir:Cross(xAxis).Unit
	local rodCF = CFrame.new(center) * CFrame.fromMatrix(Vector3.zero, xAxis, yAxis, dir)
	rod.CFrame = rodCF
	rod.Parent = char
	local weld = Instance.new("Weld")
	weld.Name = "FishingRodHandWeld"
	weld.Part0 = hand
	weld.Part1 = rod
	weld.C0 = hand.CFrame:Inverse() * rodCF
	weld.C1 = CFrame.new()
	weld.Parent = rod
	local tip = Instance.new("Attachment")
	tip.Name = "FishingRodMount"
	tip.Position = Vector3.new(0, 0.18, halfLength * 0.94)
	tip.Parent = rod
	rod:SetAttribute("FishingRodHeld", true)
	rod:SetAttribute("RodHolderTaken", true)
	self.HeldRod = rod
	if player ~= nil then
		player:SetAttribute("HasFishingRod", true)
	end
end

function FishingRodController:_takeRod()
	if self.Taken then
		return
	end
	self:_cacheShipParts()
	if self.RodTemplate == nil then
		return
	end
	self.Taken = true
	self:_hideDisplayRod()
	self:_attachRodToCharacter()
	local player = Players.LocalPlayer
	if player ~= nil then
		player:SetAttribute("HasFishingRod", true)
	end
	pcall(function()
		Workspace:SetAttribute("FishingRodTakenBy", player and player.UserId or 0)
	end)
end

function FishingRodController:_watchCharacter()
	local player = Players.LocalPlayer
	if player == nil then
		return
	end
	player.CharacterAdded:Connect(function()
		task.wait(0.15)
		if self.Taken then
			self:_attachRodToCharacter()
		end
	end)
end

function FishingRodController:_step(dt: number)
	local player = Players.LocalPlayer
	if player == nil then
		return
	end
	self:_cacheShipParts()
	if self.Taken then
		local held = self.HeldRod
		local char = player.Character
		if held == nil or held.Parent == nil or char == nil or held.Parent ~= char then
			self:_attachRodToCharacter()
		end
		self.HoldElapsed = 0
		return
	end
	local holder = self.Holder
	if holder == nil or holder.Parent == nil then
		self.HoldElapsed = 0
		return
	end
	local char, root = getCharacterParts()
	if char == nil or root == nil then
		self.HoldElapsed = 0
		return
	end
	local dist = (root.Position - holder.Position).Magnitude
	if dist > FishingRodController.InteractDistance then
		self.HoldElapsed = 0
		return
	end
	local pressing = UserInputService:IsKeyDown(Enum.KeyCode.E) or isGamepadHeld() or Workspace:GetAttribute("QA_HoldFishingRodE") == true
	if pressing then
		self.HoldElapsed += math.clamp(dt, 0, 0.25)
		if self.HoldElapsed >= FishingRodController.HoldSeconds then
			self:_takeRod()
		end
	else
		self.HoldElapsed = 0
	end
end

function FishingRodController:start()
	if self.Connection ~= nil then
		return self
	end
	self:_cacheShipParts()
	self:_watchCharacter()
	self.Connection = RunService.Heartbeat:Connect(function(dt: number)
		pcall(function()
			self:_step(dt)
		end)
	end)
	task.spawn(function()
		-- Wait for the ship rig + holder to stream/attach, then keep caching.
		for _ = 1, 120 do
			if self.RodTemplate ~= nil and self.Holder ~= nil and self.Holder.Parent ~= nil then
				break
			end
			task.wait(0.25)
			pcall(function()
				self:_cacheShipParts()
			end)
		end
	end)
	return self
end

function FishingRodController:stop()
	if self.Connection ~= nil then
		self.Connection:Disconnect()
		self.Connection = nil
	end
	self:_destroyHeldRod()
end

return FishingRodController
