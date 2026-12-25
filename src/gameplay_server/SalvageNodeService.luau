--!strict
--[[
SalvageNodeService - server-owned searchable Broken Fleet nodes. Client sends
only a node id; server validates voyage phase, distance, one-use-per-session
state, reserves the node before a non-yielding cargo add (prevents crew dupes)
and rolls loot server-side.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local SalvageNodeService = {}
SalvageNodeService.__index = SalvageNodeService

function SalvageNodeService.new(ctx: any)
	local self = setmetatable({}, SalvageNodeService)
	self.Ctx = ctx
	self.ActiveByUser = {}
	self.OpenedBySession = {}
	self.LastRequest = {}
	self.Rng = Random.new()
	self.TickConnection = nil
	self.ScanAccum = 0
	return self
end

function SalvageNodeService:_findNode(nodeId: string): BasePart?
	for _, inst in ipairs(CollectionService:GetTagged("TT_SalvageNode")) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(Workspace) and inst:GetAttribute("NodeId") == nodeId then
			return inst
		end
	end
	return nil
end

function SalvageNodeService:_sessionId(player: Player): string?
	return self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getPlayerSessionId(player) or nil
end

-- Physical character proximity, or (for solo helm access) the active ship
-- alongside the wreck while the player is actually seated at the HelmSeat.
function SalvageNodeService:_withinSearchReach(player: Player, node: BasePart, root: BasePart?, maxDist: number): boolean
	if node == nil then
		return false
	end
	if root ~= nil and (root.Position - node.Position).Magnitude <= maxDist + 2 then
		return true
	end
	if self.Ctx.Stations ~= nil and type(self.Ctx.Stations.IsHelmSeated) == "function" then
		local okSeat, seated = pcall(self.Ctx.Stations.IsHelmSeated, self.Ctx.Stations, player)
		if okSeat and seated == true and self.Ctx.ServiceUtil ~= nil then
			local shipRoot = self.Ctx.ServiceUtil.getShipRoot()
			if shipRoot ~= nil and shipRoot:IsA("BasePart") then
				return (shipRoot.Position - node.Position).Magnitude <= maxDist + 26
			end
		end
	end
	return false
end

function SalvageNodeService:_cancel(player: Player, reason: string)
	if self.ActiveByUser[player.UserId] ~= nil then
		self.ActiveByUser[player.UserId] = nil
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.SalvageSearchState ~= nil then
			pcall(function()
				self.Ctx.Remotes.SalvageSearchState:FireClient(player, { State = "Cancelled", Reason = reason })
			end)
		end
	end
end

function SalvageNodeService:RequestSearch(player: Player, rawNodeId: any): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	if type(rawNodeId) ~= "string" or #rawNodeId < 1 or #rawNodeId > 64 then
		return false
	end
	local now = os.clock()
	if now - (self.LastRequest[player.UserId] or 0) < 0.4 then
		return false
	end
	self.LastRequest[player.UserId] = now
	local sessionId = self:_sessionId(player)
	if sessionId == nil then
		return false
	end
	local phase = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase or "AwaitingValidatedPlayers"
	if phase ~= "ActiveVoyage" and phase ~= "MonsterEncounter" then
		return false
	end
	if self.ActiveByUser[player.UserId] ~= nil then
		return false
	end
	local node = self:_findNode(rawNodeId)
	local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getCharacterRoot(player) or nil
	if node == nil or root == nil then
		return false
	end
	local maxDist = (self.Ctx.GameConfig and self.Ctx.GameConfig.Limits.SalvageNodeMaxDistance) or 12
	local withinReach = self:_withinSearchReach(player, node, root, maxDist)
	if not withinReach then
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.SalvageSearchResult ~= nil then
			pcall(function()
				self.Ctx.Remotes.SalvageSearchResult:FireClient(player, { Success = false, NodeId = rawNodeId, Message = "Move closer to search." })
			end)
		end
		return false
	end
	local opened = self.OpenedBySession[sessionId]
	if opened ~= nil and opened[rawNodeId] ~= nil then
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.SalvageSearchResult ~= nil then
			pcall(function()
				self.Ctx.Remotes.SalvageSearchResult:FireClient(player, { Success = false, NodeId = rawNodeId, Message = "Already searched by your crew." })
			end)
		end
		return false
	end
	local duration = math.clamp(tonumber(node:GetAttribute("SearchSeconds")) or 3, 1, 8)
	self.ActiveByUser[player.UserId] = {
		NodeId = rawNodeId,
		Node = node,
		SessionId = sessionId,
		StartedAt = Workspace:GetServerTimeNow(),
		Duration = duration,
	}
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.SalvageSearchState ~= nil then
		pcall(function()
			self.Ctx.Remotes.SalvageSearchState:FireClient(player, { State = "Searching", NodeId = rawNodeId, Duration = duration })
		end)
	end
	if self.Ctx.Tutorial ~= nil then
		pcall(function()
			self.Ctx.Tutorial:Show(player, "Salvage")
		end)
	end
	return true
end

function SalvageNodeService:_completeSearch(player: Player, search: any, sessionId: string)
	local opened = self.OpenedBySession[sessionId]
	if opened == nil then
		opened = {}
		self.OpenedBySession[sessionId] = opened
	end
	if opened[search.NodeId] ~= nil then
		self:_cancel(player, "Already searched by your crew.")
		return
	end
	opened[search.NodeId] = "Opening"
	self.ActiveByUser[player.UserId] = nil
	local lootTableId = tostring(search.Node:GetAttribute("LootTableId") or "WreckCommon")
	local loot = self.Ctx.SalvageLootTables ~= nil and self.Ctx.SalvageLootTables.Roll(lootTableId, self.Rng, self.Ctx.ItemCatalog.Items) or {}
	if next(loot) == nil then
		opened[search.NodeId] = nil
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.SalvageSearchResult ~= nil then
			pcall(function()
				self.Ctx.Remotes.SalvageSearchResult:FireClient(player, {
					Success = false,
					NodeId = search.NodeId,
					Loot = {},
					Message = "Nothing salvageable remains in this cache.",
				})
			end)
		end
		return
	end
	local ok, message = false, "Salvage unavailable."
	if self.Ctx.Cargo ~= nil then
		ok, message = self.Ctx.Cargo:AddItemsToVoyage(sessionId, loot, player)
	end
	if ok then
		opened[search.NodeId] = "Opened"
		pcall(function()
			search.Node:SetAttribute("OpenedBySession", sessionId)
			search.Node:SetAttribute("Opened", true)
			local visualName = search.Node:GetAttribute("VisualCrate")
			local visual = visualName ~= nil and search.Node.Parent and search.Node.Parent:FindFirstChild(visualName) or nil
			if visual ~= nil and visual:IsA("BasePart") then
				visual.Transparency = 0.65
			end
		end)
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.SalvageSearchResult ~= nil then
			pcall(function()
				self.Ctx.Remotes.SalvageSearchResult:FireClient(player, {
					Success = true,
					NodeId = search.NodeId,
					Loot = loot,
					Message = message or "Salvage recovered.",
				})
			end)
		end
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.SalvageSearchState ~= nil then
			local crew = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getCrewPlayersInSession(sessionId) or {}
			for _, recipient in ipairs(crew) do
				pcall(function()
					self.Ctx.Remotes.SalvageSearchState:FireClient(recipient, { State = "NodeOpened", NodeId = search.NodeId })
				end)
			end
		end
		if self.Ctx.ServiceUtil ~= nil then
			self.Ctx.ServiceUtil.incrementCounter("QA_SalvageNodesOpened", 1)
		end
	else
		opened[search.NodeId] = nil
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.SalvageSearchResult ~= nil then
			pcall(function()
				self.Ctx.Remotes.SalvageSearchResult:FireClient(player, {
					Success = false,
					NodeId = search.NodeId,
					Loot = {},
					Message = message or "There is no room for this salvage.",
				})
			end)
		end
	end
end

function SalvageNodeService:_tick()
	local now = Workspace:GetServerTimeNow()
	local phase = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase or "AwaitingValidatedPlayers"
	local activePhase = phase == "ActiveVoyage" or phase == "MonsterEncounter"
	local voyageSession = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.SessionId or nil
	for userId, search in pairs(self.ActiveByUser) do
		local player = Players:GetPlayerByUserId(userId)
		if player == nil or player.Parent ~= Players then
			self.ActiveByUser[userId] = nil
		elseif not activePhase or search.SessionId ~= voyageSession then
			self:_cancel(player, "Voyage ended.")
		elseif search.Node == nil or search.Node.Parent == nil then
			self:_cancel(player, "Search interrupted.")
		else
			local sessionId = self:_sessionId(player)
			local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getCharacterRoot(player) or nil
			local maxDist = (self.Ctx.GameConfig and self.Ctx.GameConfig.Limits.SalvageNodeMaxDistance) or 12
			if sessionId == nil or root == nil or not self:_withinSearchReach(player, search.Node, root, maxDist) then
				self:_cancel(player, "Move closer to continue searching.")
			elseif now - search.StartedAt >= search.Duration then
				self:_completeSearch(player, search, sessionId)
			end
		end
	end
end

function SalvageNodeService:ResetSession(sessionId: string?)
	-- Cancel any search still running outside the newly active session.
	for userId, search in pairs(self.ActiveByUser) do
		local player = Players:GetPlayerByUserId(userId)
		if player ~= nil then
			if sessionId == nil or search.SessionId ~= sessionId then
				self:_cancel(player, "Voyage ended.")
			end
		elseif sessionId == nil or search.SessionId ~= sessionId then
			self.ActiveByUser[userId] = nil
		end
	end
	if type(sessionId) == "string" then
		self.OpenedBySession[sessionId] = nil
		for _, node in ipairs(CollectionService:GetTagged("TT_SalvageNode")) do
			if node:IsA("BasePart") then
				pcall(function()
					node:SetAttribute("OpenedBySession", nil)
					node:SetAttribute("Opened", false)
					local visualName = node:GetAttribute("VisualCrate")
					local visual = visualName ~= nil and node.Parent and node.Parent:FindFirstChild(visualName) or nil
					if visual ~= nil and visual:IsA("BasePart") then
						visual.Transparency = 0
					end
				end)
			end
		end
	else
		table.clear(self.OpenedBySession)
	end
end

function SalvageNodeService:Start()
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.RequestSalvageSearch ~= nil then
		self.Ctx.Remotes.RequestSalvageSearch.OnServerEvent:Connect(function(player, rawNodeId)
			if type(rawNodeId) ~= "string" or #rawNodeId < 1 or #rawNodeId > 64 then
				return
			end
			pcall(function()
				self:RequestSearch(player, rawNodeId)
			end)
		end)
	end
	-- One shared 0.2 s tick for all active searches; no per-node Heartbeats.
	task.spawn(function()
		while true do
			task.wait(0.2)
			pcall(function()
				self:_tick()
			end)
		end
	end)
end

function SalvageNodeService:RemovePlayer(player: Player)
	if player ~= nil then
		self:_cancel(player, "Search interrupted.")
		self.LastRequest[player.UserId] = nil
	end
end

function SalvageNodeService:Stop()
	self.ActiveByUser = {}
	self.OpenedBySession = {}
	self.LastRequest = {}
end

return SalvageNodeService
