--!nonstrict
-- Client-only visual budget. Shared server source models and collision proxies
-- are untouched; local LOD clones reference the same imported MeshPart asset IDs.
local Rules=require(script.Parent.WorldVisualBudgetRules)
local Builder=require(script.Parent.WorldBuilder)
local Config=require(script.Parent.WorldConfig)
local LOD={};LOD.__index=LOD
local function registry()
	local rs=game:GetService("ReplicatedStorage");local tt=rs:FindFirstChild("TempestTide");local v12=tt and tt:FindFirstChild("V12");local t=v12 and v12:FindFirstChild("Templates")
	return t and t:FindFirstChild("World") or nil
end
function LOD.new(opts)
	opts=opts or {}
	return setmetatable({mobile=opts.mobile==true,worldProvider=opts.worldProvider or function()return workspace:FindFirstChild(Config.WorldModelName)end,
		registryProvider=opts.registryProvider or registry,cameraProvider=opts.cameraProvider or function()return workspace.CurrentCamera end,
		entries={},last=.65,tagScan=2.0,clock=0,connections={},measure={Detailed=0,LOD1=0,Hidden=0,EstimatedTriangles=0},running=false},LOD)
end
function LOD:_register(art)
	local world=self.worldProvider()
	if not world or not art:IsA("Model") or not art:IsDescendantOf(world) or self.entries[art] or art:GetAttribute("TT_AuthoredArt")~=true then return end
	local key=art:GetAttribute("TT_ArtKey")
	if type(key)~="string" or key:match("_LOD1$") or not Builder.ArtStatistics[key] then return end
	local origin=art:GetAttribute("TT_AssetOrigin");local scale=art:GetAttribute("TT_AssetScale")
	if typeof(origin)~="CFrame" or type(scale)~="number" then return end
	local parts={}
	for _,p in ipairs(art:GetDescendants()) do if p:IsA("BasePart") then parts[#parts+1]=p end end
	if #parts==0 then return end
	self.entries[art]={Art=art,Key=key,Origin=origin,Scale=scale,Parts=parts,State="Detailed",Saved={}}
end
function LOD:_restore(entry)
	for p,prev in pairs(entry.Saved) do if p.Parent then pcall(function() if p.LocalTransparencyModifier==1 then p.LocalTransparencyModifier=prev end end) end end
	entry.Saved={}
end
function LOD:_hide(entry)
	for _,p in ipairs(entry.Parts) do if p.Parent then
		pcall(function() if entry.Saved[p]==nil then entry.Saved[p]=p.LocalTransparencyModifier end;p.LocalTransparencyModifier=1 end)
	end end
end
function LOD:_syncParts(e)
	local parts,found={},{}
	for _,p in ipairs(e.Art:GetDescendants())do if p:IsA("BasePart")then parts[#parts+1]=p;found[p]=true end end
	for p,old in pairs(e.Saved)do if not found[p]then
		if p.Parent then pcall(function()if p.LocalTransparencyModifier==1 then p.LocalTransparencyModifier=old end end)end
		e.Saved[p]=nil
	end end
	e.Parts=parts
	if e.State=="Hidden" or e.State=="LOD1"then self:_hide(e)end
end
function LOD:_reconcile(world)
	-- Roblox replication may send a tag before its attributes, or an atomic
	-- model before later-added children. Bounded catch-up for all finite
	-- authored placements also restores newly arrived original mesh parts.
	local found={}
	for _,art in ipairs(game:GetService("CollectionService"):GetTagged("TT_V12WorldArt"))do
		if art:IsDescendantOf(world)then
			found[art]=true
			local e=self.entries[art]
			if e and (art:GetAttribute("TT_AuthoredArt")~=true or art:GetAttribute("TT_ArtKey")~=e.Key
				or art:GetAttribute("TT_AssetOrigin")~=e.Origin or art:GetAttribute("TT_AssetScale")~=e.Scale)then
				self:_remove(art);e=nil
			end
			if e then self:_syncParts(e)else self:_register(art)end
		end
	end
	for art in pairs(self.entries)do if not found[art]then self:_remove(art)end end
end
function LOD:_clearClone(entry)
	if entry.Clone then entry.Clone:Destroy();entry.Clone=nil end
	entry.CloneSource=nil
end
function LOD:_remove(art)
	local e=self.entries[art];if not e then return end
	self:_restore(e);self:_clearClone(e);self.entries[art]=nil
end
function LOD:_set(e,state,reg)
	local source=state=="LOD1"and reg and reg:FindFirstChild(e.Key.."_LOD1")or nil
	if e.State==state and (state~="LOD1"or(e.Clone and e.Clone.Parent and e.CloneSource==source))then return end
	if state=="LOD1"then
		if source~=e.LastAttemptSource then e.RetryAt=0 end
		if self.clock>=(e.RetryAt or 0)then
			e.LastAttemptSource=source;e.RetryAt=self.clock+3
			if not self.root or not self.root.Parent then self.root=Instance.new("Folder");self.root.Name="ClientV12WorldLOD";self.root.Parent=workspace end
			self:_clearClone(e)
			local clone=Builder.CloneVisualTemplate(reg,e.Key.."_LOD1",self.root,e.Origin,e.Scale)
			if clone then
				e.Clone=clone;e.CloneSource=source;clone.Name=e.Key.."_LOD1";self:_hide(e);e.State="LOD1";return
			end
		end
		-- Never hide exterior silhouettes because the optional import is
		-- incomplete; visible fallback persists during bounded retries.
		state="Detailed"
	end
	self:_clearClone(e)
	if state=="Hidden"then self:_hide(e)else self:_restore(e)end
	e.State=state
end

function LOD:Update(dt)
	if not self.running then return end
	local step=math.min(math.max(tonumber(dt) or 0,0),.30)
	self.clock+=step;self.tagScan+=step;self.last+=step
	if self.last<.65 then return end;self.last=0
	local cam=self.cameraProvider();local world=self.worldProvider()
	if world~=self.worldRef then
		for art in pairs(self.entries) do self:_remove(art) end;self.worldRef=world
		self.tagScan=2
	end
	if world and self.tagScan>=1.95 then self.tagScan=0;self:_reconcile(world)end
	if not cam or not world then return end
	local reg=self.registryProvider();local pos=cam.CFrame.Position
	local desired={};local stats={Detailed=0,LOD1=0,Hidden=0,EstimatedTriangles=0}
	for art,e in pairs(self.entries) do
		if not art.Parent or not art:IsDescendantOf(world) then self:_remove(art)
		else
			local distance=(e.Origin.Position-pos).Magnitude
			local hasLOD=reg and reg:FindFirstChild(e.Key.."_LOD1")~=nil and Builder.ArtStatistics[e.Key.."_LOD1"]~=nil
			local state,priority=Rules.Decision(e.Key,distance,self.mobile,hasLOD,e.State)
			desired[#desired+1]={Entry=e,State=state,Priority=priority,Distance=distance}
		end
	end
	table.sort(desired,function(a,b)
		if a.State=="LOD1" and b.State=="LOD1" then if a.Priority~=b.Priority then return a.Priority>b.Priority end;return a.Distance<b.Distance end
		if a.State=="LOD1" then return true end;if b.State=="LOD1" then return false end;return a.Distance<b.Distance
	end)
	local optionalUsed,structuralUsed=0,0
	for _,d in ipairs(desired) do
		local state
		state,optionalUsed,structuralUsed=Rules.BudgetState(d.Entry.Key,d.State,optionalUsed,structuralUsed,self.mobile)
		self:_set(d.Entry,state,reg)
		local actual=d.Entry.State;stats[actual]+=1
		-- A missing/invalid local variant never consumes a successful clone slot
		-- or claims a lower triangle estimate. Later real entries may still use it.
		if state=="LOD1" and actual~="LOD1"then
			if Rules.IsStructural(d.Entry.Key)then structuralUsed-=1 else optionalUsed-=1 end
		end
		if actual~="Hidden" then local stat=Builder.ArtStatistics[d.Entry.Key..(actual=="LOD1" and "_LOD1" or "")];if stat then stats.EstimatedTriangles+=stat.Triangles end end
	end
	stats.StructuralLOD=structuralUsed;stats.OptionalLOD=optionalUsed
	self.measure=stats
end
function LOD:Start()
	if self.running then return end;self.running=true
	local tags=game:GetService("CollectionService")
	for _,x in ipairs(tags:GetTagged("TT_V12WorldArt")) do self:_register(x) end
	self.connections[#self.connections+1]=tags:GetInstanceAddedSignal("TT_V12WorldArt"):Connect(function(x)self:_register(x)end)
	self.connections[#self.connections+1]=tags:GetInstanceRemovedSignal("TT_V12WorldArt"):Connect(function(x)self:_remove(x)end)
	-- Room unlock/stream-in: tag signals arrive as actual replicated nodes.
	local run=game:GetService("RunService")
	self.connections[#self.connections+1]=run.Heartbeat:Connect(function(dt) self:Update(dt) end)
end
function LOD:Measure() return table.clone(self.measure) end
function LOD:Stop()
	self.running=false
	for _,c in ipairs(self.connections) do c:Disconnect() end;self.connections={}
	for art in pairs(self.entries) do self:_remove(art) end
	self.worldRef=nil;self.last=.65;self.tagScan=2;self.clock=0
	self.measure={Detailed=0,LOD1=0,Hidden=0,EstimatedTriangles=0,StructuralLOD=0,OptionalLOD=0}
	if self.root then self.root:Destroy();self.root=nil end
end
return LOD
