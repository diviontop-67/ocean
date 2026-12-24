--!strict
--[[
CargoService - shared voyage cargo manifest. One manifest per VoyageSessionId;
server-only adds; banked only on successful tunnel return, lost on ship loss.
]]

local CargoService = {}
CargoService.__index = CargoService

function CargoService.new(ctx: any)
	local self = setmetatable({}, CargoService)
	self.Ctx = ctx
	self.CargoRules = ctx.CargoRules
	self.ItemCatalog = ctx.ItemCatalog
	self.Remotes = ctx.Remotes
	self.Manifests = {}
	return self
end

function CargoService:_ensureManifest(sessionId: string)
	local manifest = self.Manifests[sessionId]
	if manifest == nil then
		local maxUnits = (self.Ctx.GameConfig and self.Ctx.GameConfig.Limits and self.Ctx.GameConfig.Limits.CargoMaxUnits) or 100
		manifest = self.CargoRules.New(maxUnits)
		self.Manifests[sessionId] = manifest
	end
	return manifest
end

function CargoService:_broadcast(sessionId: string)
	local summary = self:GetSummary(sessionId)
	local players = self.Ctx.ServiceUtil and self.Ctx.ServiceUtil.getCrewPlayersInSession(sessionId) or {}
	for _, player in ipairs(players) do
		if self.Remotes ~= nil and self.Remotes.CargoUpdate ~= nil then
			pcall(function()
				self.Remotes.CargoUpdate:FireClient(player, summary)
			end)
		end
	end
	if self.Ctx.Voyage ~= nil then
		local shipRoot = self.Ctx.ServiceUtil and self.Ctx.ServiceUtil.getShipRoot() or nil
		if shipRoot ~= nil then
			pcall(function()
				shipRoot:SetAttribute("CargoUsedUnits", summary.UsedUnits)
				shipRoot:SetAttribute("CargoMaxUnits", summary.MaxUnits)
				shipRoot:SetAttribute("CargoEstimatedMarks", summary.EstimatedMarks)
			end)
		end
	end
end

function CargoService:GetSummary(sessionId: string?)
	local sid = sessionId or (self.Ctx.Voyage and self.Ctx.Voyage.SessionId)
	if type(sid) ~= "string" then
		return { UsedUnits = 0, MaxUnits = 100, EstimatedMarks = 0, Items = {} }
	end
	local manifest = self:_ensureManifest(sid)
	return self.CargoRules.GetSummary(manifest)
end

function CargoService:AddItemsToVoyage(sessionId: string, items: { [string]: number }, sourcePlayer: Player?): (boolean, string?)
	if type(sessionId) ~= "string" or sessionId == "" then
		return false, "No active voyage."
	end
	if type(items) ~= "table" then
		return false, "Invalid salvage."
	end
	local manifest = self:_ensureManifest(sessionId)
	if manifest.Banked then
		return false, "Cargo already banked."
	end
	local ok, reason = self.CargoRules.AddItems(manifest, items)
	if not ok then
		return false, if reason == "CargoFull" then "The hold is full." else "Invalid salvage item."
	end
	self:_broadcast(sessionId)
	if self.Ctx.Analytics ~= nil and type(self.Ctx.Analytics.Increment) == "function" then
		self.Ctx.Analytics.Increment("QA_CargoItemsAdded", 1)
	end
	return true, "Salvage added to the hold."
end

function CargoService:CalculateBankedRewards(sessionId: string)
	local sid = sessionId or (self.Ctx.Voyage and self.Ctx.Voyage.SessionId)
	if type(sid) ~= "string" then
		return { Marks = 0, CaptainXP = 0 }
	end
	local manifest = self.Manifests[sid]
	if manifest == nil then
		return { Marks = 0, CaptainXP = 0 }
	end
	return self.CargoRules.CalculateBankedRewards(manifest)
end

function CargoService:MarkBanked(sessionId: string)
	if type(sessionId) ~= "string" then
		return
	end
	local manifest = self.Manifests[sessionId]
	if manifest ~= nil then
		local _, marks = self.CargoRules.Bank(manifest)
		self:_broadcast(sessionId)
		if self.Ctx.Analytics ~= nil and type(self.Ctx.Analytics.Increment) == "function" then
			self.Ctx.Analytics.Increment("QA_CargoBankedMarks", tonumber(marks) or 0)
		end
	end
end

function CargoService:DiscardUnbanked(sessionId: string)
	if type(sessionId) ~= "string" then
		return
	end
	local manifest = self.Manifests[sessionId]
	if manifest ~= nil then
		self.CargoRules.Lose(manifest)
		self:_broadcast(sessionId)
	end
end

function CargoService:ResetSession(sessionId: string?)
	local sid = sessionId
	if sid ~= nil then
		self.Manifests[sid] = nil
		self:_broadcast(sid)
	end
end

function CargoService:CleanupSession(sessionId: string)
	if type(sessionId) == "string" then
		self.Manifests[sessionId] = nil
	end
end

return CargoService
