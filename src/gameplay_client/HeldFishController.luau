--!strict
--[[
HeldFishController - raw-fish selection and hand presentation for the Galley
Cooker flow. Reads raw entries from the overlay inventory state (fields ItemId,
SpeciesId, DisplayName, Rarity, WeightKg), selects the oldest/first raw ItemId
by default, preserves the selected ItemId while present, and allows cycling
with clickable arrows (Overlay calls Cycle) or Left/Right arrow keys while
active. A decorative collisionless massless fish model follows the character's
right hand (R15 RightHand / Right Arm, R6 fallback) while active and is cleaned
up when leaving range, opening an incompatible modal, entering Fishing/Helm,
dying/respawning, or when the cooker becomes busy (placement accepted).
Visual only: raw fish stays in inventory until the server reserves it.
]]

local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local HeldFishController = {}
HeldFishController.__index = HeldFishController

local function requireSibling(name: string): any
	local ok, mod = pcall(function()
		if script == nil or script.Parent == nil then
			return nil
		end
		return script.Parent:FindFirstChild(name)
	end)
	if ok and mod ~= nil then
		local okReq, result = pcall(require, mod)
		if okReq then
			return result
		end
	end
	return nil
end

local FishPresentation = requireSibling("FishPresentation")

local HAND_CANDIDATES = { "RightHand", "Right Arm", "RightUpperArm", "Torso", "HumanoidRootPart" }

function HeldFishController.new(player: Player, playerGui: PlayerGui, deps: any)
	local self = setmetatable({}, HeldFishController)
	self.Player = player
	self.PlayerGui = playerGui
	self.Deps = if type(deps) == "table" then deps else {}
	self.RawEntries = {}
	self.SelectedItemId = nil
	self.SelectedIndex = 0
	self.Active = false
	self.VisualModel = nil
	self.VisualKey = ""
	self.VisualCharacter = nil
	self.VisualHand = nil
	self.VisualMeta = nil
	self.LastReportedItemId = ""
	self.LastReportedActive = nil
	self.RenderConnection = nil
	self.InputConnection = nil
	self.CharacterConnections = {}
	self:_connectCharacter()
	self:_connectInput()
	self.RenderConnection = RunService.RenderStepped:Connect(function()
		self:_updateVisualFollow()
	end)
	self:_publishAttributes()
	return self
end

function HeldFishController:_connectCharacter()
	local player = self.Player
	if player == nil then
		return
	end
	table.insert(self.CharacterConnections, player.CharacterAdded:Connect(function()
		self:_clearVisual()
	end))
	table.insert(self.CharacterConnections, player.CharacterRemoving:Connect(function()
		self:_clearVisual()
	end))
end

function HeldFishController:_connectInput()
	self.InputConnection = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		if gameProcessed then
			return
		end
		if not self.Active then
			return
		end
		if self:_isTyping() then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.Left then
			self:Cycle(-1)
		elseif key == Enum.KeyCode.Right then
			self:Cycle(1)
		end
	end)
end

function HeldFishController:_isTyping(): boolean
	return UserInputService:GetFocusedTextBox() ~= nil
end

function HeldFishController:_character(): Model?
	local char = self.Player.Character
	if char ~= nil and char:IsA("Model") and char.Parent ~= nil then
		return char
	end
	return nil
end

function HeldFishController:_handPart(char: Model?): BasePart?
	if char == nil then
		return nil
	end
	for _, name in ipairs(HAND_CANDIDATES) do
		local part = char:FindFirstChild(name)
		if part ~= nil and part:IsA("BasePart") then
			return part
		end
	end
	return nil
end

function HeldFishController:_isCharacterAlive(): boolean
	local char = self:_character()
	if char == nil then
		return false
	end
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return false
	end
	return self:_handPart(char) ~= nil
end

function HeldFishController:_readRaw(): { any }
	local list: any = nil
	local getter = self.Deps.GetRawFish
	if type(getter) == "function" then
		local ok, res = pcall(getter)
		if ok and type(res) == "table" then
			list = res
		end
	end
	local out = {}
	if type(list) == "table" then
		for _, entry in ipairs(list) do
			if type(entry) == "table" then
				local itemId = entry.ItemId
				if type(itemId) == "string" and itemId ~= "" then
					table.insert(out, entry)
				end
			end
		end
	end
	return out
end

function HeldFishController:_resolveSelection(raw: { any }): (any?, number)
	if #raw == 0 then
		self.SelectedItemId = nil
		self.SelectedIndex = 0
		return nil, 0
	end
	if self.SelectedItemId ~= nil then
		for index, entry in ipairs(raw) do
			if entry.ItemId == self.SelectedItemId then
				return entry, index
			end
		end
	end
	local first = raw[1]
	self.SelectedItemId = first.ItemId
	return first, 1
end

function HeldFishController:GetSelected(): any?
	if self.SelectedItemId == nil then
		return nil
	end
	for _, entry in ipairs(self.RawEntries) do
		if entry.ItemId == self.SelectedItemId then
			return entry
		end
	end
	return nil
end

function HeldFishController:GetIndex(): number
	return self.SelectedIndex
end

function HeldFishController:GetCount(): number
	return #self.RawEntries
end

function HeldFishController:IsActive(): boolean
	return self.Active
end

function HeldFishController:Refresh()
	self:Update()
end

function HeldFishController:Update()
	local raw = self:_readRaw()
	self.RawEntries = raw
	local selected, index = self:_resolveSelection(raw)
	self.SelectedIndex = index
	local active = false
	if selected ~= nil and self:_isCharacterAlive() then
		local near = false
		local nearFn = self.Deps.IsNearCooker
		if type(nearFn) == "function" then
			local ok, res = pcall(nearFn)
			near = ok and res == true
		end
		local busy = false
		local busyFn = self.Deps.IsCookerBusy
		if type(busyFn) == "function" then
			local ok, res = pcall(busyFn)
			busy = ok and res == true
		end
		active = near and not busy
	end
	self.Active = active
	if active and selected ~= nil then
		self:_ensureVisual(selected)
	else
		self:_clearVisual()
	end
	self:_notify(selected, active)
	self:_publishAttributes()
end

function HeldFishController:Cycle(delta: number): boolean
	if not self.Active or self:_isTyping() then
		return false
	end
	local raw = self:_readRaw()
	self.RawEntries = raw
	local count = #raw
	if count == 0 then
		self.SelectedItemId = nil
		self.SelectedIndex = 0
		self:_clearVisual()
		self:_notify(nil, false)
		self:_publishAttributes()
		return false
	end
	local current = 0
	for index, entry in ipairs(raw) do
		if entry.ItemId == self.SelectedItemId then
			current = index
			break
		end
	end
	local step = if type(delta) == "number" and delta < 0 then -1 else 1
	local nextIndex: number
	if current == 0 then
		nextIndex = if step > 0 then 1 else count
	else
		nextIndex = ((current - 1 + step) % count) + 1
	end
	local entry = raw[nextIndex]
	local changed = entry.ItemId ~= self.SelectedItemId
	self.SelectedItemId = entry.ItemId
	self.SelectedIndex = nextIndex
	if changed then
		if self.Active then
			self:_ensureVisual(entry)
		end
		self:_notify(entry, self.Active)
		self:_publishAttributes()
	end
	return changed
end

function HeldFishController:_ensureVisual(entry: any)
	if FishPresentation == nil then
		return
	end
	local char = self:_character()
	local hand = self:_handPart(char)
	if char == nil or hand == nil then
		self:_clearVisual()
		return
	end
	local speciesId = tostring(entry.SpeciesId or "Unknown")
	local weight = tonumber(entry.WeightKg)
	local key = string.format("%s|%s|%.3f", tostring(entry.ItemId or ""), speciesId, weight or 0)
	if self.VisualModel ~= nil and self.VisualKey == key and self.VisualModel.Parent ~= nil and self.VisualCharacter == char then
		return
	end
	self:_clearVisual()
	local ok, model = pcall(function()
		return FishPresentation.createFishModel(speciesId, {
			WeightKg = weight,
			Parent = char,
		})
	end)
	if not ok or model == nil then
		return
	end
	model.Name = "TT_HeldFishVisual"
	self.VisualModel = model
	self.VisualKey = key
	self.VisualCharacter = char
	self.VisualHand = hand
	self.VisualMeta = FishPresentation.getMetadata(speciesId)
	self:_updateVisualFollow()
end

function HeldFishController:_updateVisualFollow()
	local model = self.VisualModel
	if model == nil or model.Parent == nil then
		return
	end
	local char = self.Player.Character
	if char == nil or self.VisualCharacter ~= char then
		return
	end
	local hand = self.VisualHand
	if hand == nil or hand.Parent == nil or not hand:IsA("BasePart") then
		hand = self:_handPart(char)
		self.VisualHand = hand
	end
	if hand == nil then
		return
	end
	local meta = self.VisualMeta
	local offset = if type(meta) == "table" and typeof(meta.HandTransform) == "CFrame" then meta.HandTransform else CFrame.new(0.05, -0.35, -0.3) * CFrame.Angles(0, math.rad(90), math.rad(-15))
	model:PivotTo(hand.CFrame * offset)
end

function HeldFishController:_clearVisual()
	if self.VisualModel ~= nil then
		self.VisualModel:Destroy()
	end
	self.VisualModel = nil
	self.VisualKey = ""
	self.VisualCharacter = nil
	self.VisualHand = nil
	self.VisualMeta = nil
end

function HeldFishController:_notify(selected: any?, active: boolean)
	local itemId = if selected ~= nil then tostring(selected.ItemId or "") else ""
	if itemId == self.LastReportedItemId and active == self.LastReportedActive then
		return
	end
	self.LastReportedItemId = itemId
	self.LastReportedActive = active
	local callback = self.Deps.OnSelectionChanged
	if type(callback) == "function" then
		pcall(callback, selected, self.SelectedIndex, #self.RawEntries, active)
	end
end

function HeldFishController:_publishAttributes()
	if self.PlayerGui == nil then
		return
	end
	local selected = self:GetSelected()
	self.PlayerGui:SetAttribute("HeldFishActive", self.Active)
	self.PlayerGui:SetAttribute("HeldFishVisible", self.Active and self.VisualModel ~= nil)
	self.PlayerGui:SetAttribute("HeldFishItemId", if selected ~= nil then tostring(selected.ItemId or "") else "")
	self.PlayerGui:SetAttribute("HeldFishSpeciesId", if selected ~= nil then tostring(selected.SpeciesId or "") else "")
	self.PlayerGui:SetAttribute("HeldFishRawCount", #self.RawEntries)
end

function HeldFishController:Destroy()
	if self.RenderConnection ~= nil then
		self.RenderConnection:Disconnect()
		self.RenderConnection = nil
	end
	if self.InputConnection ~= nil then
		self.InputConnection:Disconnect()
		self.InputConnection = nil
	end
	for _, connection in ipairs(self.CharacterConnections) do
		connection:Disconnect()
	end
	table.clear(self.CharacterConnections)
	self:_clearVisual()
	self.Active = false
	self.RawEntries = {}
	self.SelectedItemId = nil
	self.SelectedIndex = 0
	self:_publishAttributes()
end

return HeldFishController
