--!strict
--[[
AnchorService - server-side anchor state machine (Raised/Lowering/Deployed/
Dragging/Raising) with speed checks, deployment timers and storm dragging.
The actual hold force is read from ShipRoot attributes by ShipSailingController.
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AnchorService = {}
AnchorService.__index = AnchorService

AnchorService.States = {
	Raised = "Raised",
	Lowering = "Lowering",
	Deployed = "Deployed",
	Dragging = "Dragging",
	Raising = "Raising",
}

function AnchorService.new(ctx: any)
	local self = setmetatable({}, AnchorService)
	self.Ctx = ctx
	self.Phase = "Raised"
	self.PhaseEndsAt = 0
	self.LastRequest = {}
	self.Connection = nil
	self.RaisedAtAttr = false
	return self
end

function AnchorService:_publish()
	local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getShipRoot() or nil
	local moored = root ~= nil and root:GetAttribute("TT_Moored") == true
	local holdActive = self.Phase == "Deployed" or (moored and self.Phase == "Dragging")
	if root ~= nil then
		pcall(function()
			root:SetAttribute("TT_AnchorDeployed", self.Phase == "Deployed" or self.Phase == "Dragging")
			root:SetAttribute("TT_AnchorHolding", holdActive)
			root:SetAttribute("TT_AnchorState", self.Phase)
		end)
	end
	local sessionId = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.SessionId or nil
	local crew = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getCrewPlayersInSession(sessionId) or {}
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.AnchorState ~= nil then
		for _, player in ipairs(crew) do
			pcall(function()
				self.Ctx.Remotes.AnchorState:FireClient(player, { State = self.Phase })
			end)
		end
	end
	if self.Ctx.ServiceUtil ~= nil then
		self.Ctx.ServiceUtil.setDebugAttribute("ShipAnchorState", self.Phase)
	end
end

function AnchorService:GetState(): string
	return self.Phase
end

function AnchorService:_shipSpeed(): number
	local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getShipRoot() or nil
	if root == nil then
		return 0
	end
	local ok, vel = pcall(function()
		return root.AssemblyLinearVelocity
	end)
	if ok and typeof(vel) == "Vector3" then
		return Vector3.new(vel.X, 0, vel.Z).Magnitude
	end
	return 0
end

function AnchorService:_isStorm(): boolean
	local preset = Workspace:GetAttribute("StormOceanPresetName")
	if type(preset) == "string" then
		local lower = string.lower(preset)
		if string.find(lower, "storm", 1, true) or string.find(lower, "tempest", 1, true) or string.find(lower, "squall", 1, true) then
			return true
		end
	end
	local stage = Workspace:GetAttribute("StormWeatherStage")
	if type(stage) == "string" and (stage == "Squall" or stage == "Storm") then
		return true
	end
	return false
end

function AnchorService:RequestToggle(player: Player?): (boolean, string)
	if player ~= nil then
		if self.Ctx.ServiceUtil == nil or self.Ctx.ServiceUtil.getPlayerSessionId(player) == nil then
			return false, "NoActiveVoyage"
		end
		local now = os.clock()
		if now - (self.LastRequest[player] or 0) < 0.6 then
			return false, "Cooldown"
		end
		self.LastRequest[player] = now
	end
	if self.Phase == "Raised" then
		local speed = self._shipSpeed(self)
		if speed > 6.0 then
			return false, "ShipMovingTooFast"
		end
		self.Phase = "Lowering"
		self.PhaseEndsAt = os.clock() + 2.0
		self:_publish()
		if self.Ctx.AudioEvent ~= nil then
			pcall(self.Ctx.AudioEvent, "Ship.Anchor.Lower")
		end
		return true, "Lowering"
	elseif self.Phase == "Deployed" or self.Phase == "Dragging" then
		self.Phase = "Raising"
		self.PhaseEndsAt = os.clock() + 1.5
		self:_publish()
		if self.Ctx.AudioEvent ~= nil then
			pcall(self.Ctx.AudioEvent, "Ship.Anchor.Raise")
		end
		return true, "Raising"
	end
	return false, "Busy"
end

function AnchorService:SetState(state: string): boolean
	if AnchorService.States[state] == nil then
		return false
	end
	self.Phase = state
	self.PhaseEndsAt = 0
	self:_publish()
	return true
end

function AnchorService:Step()
	local now = os.clock()
	if self.Phase == "Lowering" then
		if now >= self.PhaseEndsAt then
			self.Phase = if self._isStorm(self) then "Dragging" else "Deployed"
			self:_publish()
		end
	elseif self.Phase == "Raising" then
		if now >= self.PhaseEndsAt then
			self.Phase = "Raised"
			self:_publish()
		end
	elseif self.Phase == "Deployed" or self.Phase == "Dragging" then
		local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getShipRoot() or nil
		if root ~= nil and root:GetAttribute("TT_Moored") == true then
			if self.Phase ~= "Deployed" then
				self.Phase = "Deployed"
				self:_publish()
			end
			return
		end
		local storm = self._isStorm(self)
		if storm and self.Phase ~= "Dragging" then
			self.Phase = "Dragging"
			self:_publish()
		elseif not storm and self.Phase ~= "Deployed" then
			self.Phase = "Deployed"
			self:_publish()
		end
	end
end

function AnchorService:ResetForVoyage()
	self.Phase = "Raised"
	self.PhaseEndsAt = 0
	self:_publish()
end

function AnchorService:Start()
	if self.Connection ~= nil then
		return
	end
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.AnchorRequest ~= nil then
		self.Ctx.Remotes.AnchorRequest.OnServerEvent:Connect(function(player, action)
			if type(action) ~= "string" or (action ~= "Toggle" and action ~= "Lower" and action ~= "Raise") then
				return
			end
			pcall(function()
				local phase = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase or "AwaitingValidatedPlayers"
				if phase ~= "ActiveVoyage" and phase ~= "MonsterEncounter" then
					return
				end
				if self.Ctx.Stations ~= nil and type(self.Ctx.Stations.IsNearStation) == "function" and not self.Ctx.Stations:IsNearStation(player, "AnchorWindlass") then
					return
				end
				if action == "Lower" and self.Phase == "Deployed" then
					return
				end
				if action == "Raise" and self.Phase == "Raised" then
					return
				end
				self:RequestToggle(player)
			end)
		end)
	end
	self.Connection = RunService.Heartbeat:Connect(function()
		self:Step()
	end)
	self:_publish()
end

function AnchorService:Stop()
	if self.Connection ~= nil then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
end

function AnchorService:RemovePlayer(player: Player)
	self.LastRequest[player] = nil
end

return AnchorService
