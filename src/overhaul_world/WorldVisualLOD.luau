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
		entries={},partOwners={},worldConnections={},sources={},sourceScratch={},desiredScratch={},pendingClones={},cloneHead=1,policyDirty=true,last=.65,tagScan=2.0,partSweepBucket=0,entrySerial=0,clock=0,connections={},measure={Detailed=0,LOD1=0,Hidden=0,EstimatedTriangles=0},running=false},LOD)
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
	self.entrySerial+=1;local e={Art=art,Key=key,Origin=origin,Scale=scale,Parts=parts,State="Detailed",Saved={},SweepBucket=(self.entrySerial-1)%4}
 self.entries[art]=e;self.policyDirty=true
 for _,p in ipairs(parts)do self.partOwners[p]=e end
end
local function restorePart(entry,p)
 local prev=entry.Saved[p]
 if prev~=nil then
  -- Stream removal can be deferred until Parent is nil. Restore even then
  -- if the Instance is still alive, so a reparented source never stays hidden.
  pcall(function()if p.LocalTransparencyModifier==1 and prev~=1 then p.LocalTransparencyModifier=prev end end)
  entry.Saved[p]=nil
 end
end
function LOD:_restore(entry)
 for p in pairs(entry.Saved)do restorePart(entry,p)end
end
local function hidePart(entry,p)
 if not p.Parent then return end
 pcall(function()
  local before=p.LocalTransparencyModifier
  if entry.Saved[p]==nil then entry.Saved[p]=before end
  if before~=1 then p.LocalTransparencyModifier=1 end
 end)
end
function LOD:_hide(entry)
 for _,p in ipairs(entry.Parts)do hidePart(entry,p)end
end
function LOD:_syncParts(e)
	local parts,found={},{}
	for _,p in ipairs(e.Art:GetDescendants())do if p:IsA("BasePart")then parts[#parts+1]=p;found[p]=true end end
 for _,p in ipairs(e.Parts)do if not found[p]then
  restorePart(e,p)
  if self.partOwners[p]==e then self.partOwners[p]=nil end
 end end
 e.Parts=parts;e.DirtyParts=false
 if #parts==0 then self:_remove(e.Art);return end
 for _,p in ipairs(parts)do self.partOwners[p]=e end
 if e.State=="Hidden" or e.State=="LOD1"then self:_hide(e)end
end
function LOD:_partAdded(world,x)
 if self.worldRef~=world or not x:IsA("BasePart")then return end
 local parent=x.Parent
 while parent and parent~=world do
  local e=self.entries[parent]
  if e then
   local prior=self.partOwners[x]
   if prior and prior~=e then prior.DirtyParts=true;restorePart(prior,x)end
   e.DirtyParts=true
   if prior~=e then self.partOwners[x]=e;e.Parts[#e.Parts+1]=x end
   if e.State=="Hidden"or e.State=="LOD1"then hidePart(e,x)end
   return
  end
  parent=parent.Parent
 end
end
function LOD:_partRemoving(world,x)
 if self.worldRef~=world then return end
 local e=self.partOwners[x]
 -- Deferred signal can arrive after a new parent is already assigned.
 -- Verify actual membership in the dirty scan before restoring/forgetting.
 if e then e.DirtyParts=true end
end
function LOD:_watchWorld(world)
 for _,c in ipairs(self.worldConnections)do c:Disconnect()end
 self.worldConnections={};self.partSignals=false;self.partSweepBucket=0
 if not world then return end
 -- One pair of world listeners; no per-mesh signal or per-frame traversal.
 -- The retained part-owner index also works with deferred removing signals.
 local ok=pcall(function()
  self.worldConnections[#self.worldConnections+1]=world.DescendantAdded:Connect(function(x)self:_partAdded(world,x)end)
  self.worldConnections[#self.worldConnections+1]=world.DescendantRemoving:Connect(function(x)self:_partRemoving(world,x)end)
 end)
 self.partSignals=ok and #self.worldConnections==2
 if not self.partSignals then
  for _,c in ipairs(self.worldConnections)do c:Disconnect()end;self.worldConnections={}
 end
end
function LOD:_reconcile(world,fullParts)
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
			if e then
    if fullParts or e.DirtyParts or e.SweepBucket==self.partSweepBucket then self:_syncParts(e)end
   else self:_register(art)end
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
	self:_restore(e);self:_clearClone(e)
 for _,p in ipairs(e.Parts)do if self.partOwners[p]==e then self.partOwners[p]=nil end end
 self.entries[art]=nil;self.policyDirty=true
end
function LOD:_set(e,state,reg,knownSource)
 local source=state=="LOD1"and (knownSource or(reg and reg:FindFirstChild(e.Key.."_LOD1")))or nil
 e.PendingRetry=false
 if e.State==state and (state~="LOD1"or(e.Clone and e.Clone.Parent and e.CloneSource==source))then return end
	if state=="LOD1"then
		if source~=e.LastAttemptSource then e.RetryAt=0;e.CloneFailures=0 end
		if self.clock>=(e.RetryAt or 0)then
			e.LastAttemptSource=source;e.RetryAt=self.clock+3
			if not self.root or not self.root.Parent then self.root=Instance.new("Folder");self.root.Name="ClientV12WorldLOD";self.root.Parent=workspace end
			self:_clearClone(e)
			local clone=Builder.CloneVisualTemplate(reg,e.Key.."_LOD1",self.root,e.Origin,e.Scale)
			if clone then
				e.CloneFailures=0;e.Clone=clone;e.CloneSource=source;clone.Name=e.Key.."_LOD1";self:_hide(e);e.State="LOD1";return
   end
   -- Consecutively invalid optional assets stay visible at original detail;
   -- late importer repairs can still recover, replacements retry immediately.
   e.CloneFailures=(e.CloneFailures or 0)+1
   e.RetryAt=self.clock+math.min(60,3*2^math.min(e.CloneFailures-1,5))
  end
  -- Never hide exterior silhouettes because the optional import is
		-- incomplete; visible fallback persists during bounded retries.
  e.PendingRetry=true;state="Detailed"
 end
 self:_clearClone(e)
	if state=="Hidden"then self:_hide(e)else self:_restore(e)end
	e.State=state
end

local function triangles(entry,state)
 if state=="Hidden"then return 0 end
 local stat=Builder.ArtStatistics[entry.Key..(if state=="LOD1"then "_LOD1"else "")]
 return if stat then stat.Triangles else 0
end
function LOD:_clearPendingClones()
 for _,row in ipairs(self.pendingClones)do row.Source=nil end
 table.clear(self.pendingClones);self.cloneHead=1;self.cloneRegistry=nil
end
-- Distance policy is deliberately low frequency. Once it has reserved its
-- sorted LOD slots, drain only a fixed number of actual template clones per
-- Heartbeat, without rerunning distance/hysteresis or sorting while stationary.
function LOD:_drainPendingClones()
 local jobs=self.pendingClones
 if self.cloneHead>#jobs then return end
 local reg=self.registryProvider();local world=self.worldProvider();local cam=self.cameraProvider()
 if not cam or not world or not reg or world~=self.worldRef or reg~=self.cloneRegistry then
  self:_clearPendingClones();self.policyDirty=true;return
 end
 local pos=cam.CFrame.Position;local moved=pos~=self.lastPosition
 local tags=game:GetService("CollectionService")
 local processed,limit=0,if self.mobile then 3 else 6
 while self.cloneHead<=#jobs and processed<limit do
  local row=jobs[self.cloneHead];self.cloneHead+=1;processed+=1
  local e=row.Entry;local src=row.Source;row.Source=nil
  local art=e.Art
  local current=self.entries[art]==e and art.Parent and art:IsDescendantOf(world)
   and art:GetAttribute("TT_AuthoredArt")==true and art:GetAttribute("TT_ArtKey")==e.Key
   and art:GetAttribute("TT_AssetOrigin")==e.Origin and art:GetAttribute("TT_AssetScale")==e.Scale
   and reg and reg:FindFirstChild(e.Key.."_LOD1")==src
  -- A deferred tag-removal callback cannot authorize cloning a retired
  -- original in the meantime. Native CollectionService has HasTag; the
  -- lightweight headless fixture may expose only the already-indexed tags.
  if current and tags and type(tags.HasTag)=="function"then
   local ok,present=pcall(tags.HasTag,tags,art,"TT_V12WorldArt");current=ok and present==true
  end
  -- Camera motion between policy scans must never turn a newly near source
  -- into LOD1 just because it was queued at an older distance. Recheck only
  -- these bounded jobs if position (not yaw/viewport) actually changed.
  if current and moved then
   current=Rules.Decision(e.Key,(e.Origin.Position-pos).Magnitude,self.mobile,true,e.State)=="LOD1"
  end
  if current then
   local prior=e.State
   self:_set(e,"LOD1",reg,src)
   local actual=e.State
   if actual~=prior then
    local stats=self.measure;stats[prior]-=1;stats[actual]+=1
    stats.EstimatedTriangles+=triangles(e,actual)-triangles(e,prior)
    local counter=if Rules.IsStructural(e.Key)then "StructuralLOD"else "OptionalLOD"
    if prior=="LOD1"then stats[counter]-=1 end
    if actual=="LOD1"then stats[counter]+=1 end
   end
   -- A completed state change settles normal hysteresis. A failed import
   -- releases its reserved slot on the next regular policy pass.
   self.policyDirty=true
  else self.policyDirty=true end
 end
 if self.cloneHead>#jobs then self:_clearPendingClones()end
end

function LOD:Update(dt)
	if not self.running then return end
	local step=math.min(math.max(tonumber(dt) or 0,0),.30)
	self.clock+=step;self.tagScan+=step;self.last+=step
	if self.last<.65 then self:_drainPendingClones();return end;self.last=0
	local cam=self.cameraProvider();local world=self.worldProvider()
 if world~=self.worldRef then
  for art in pairs(self.entries)do self:_remove(art)end
  self.worldRef=world;self:_watchWorld(world);self.tagScan=2
  self.sources={};self.lastPosition=nil;self.policyDirty=true;self:_clearPendingClones()
 end
 if world and self.tagScan>=1.95 then
  self.tagScan=0
  -- Metadata/tag catch-up stays at the original cadence. Expensive full part
  -- scans are needed only on dirty signals, or a bounded integrity sweep.
  self:_reconcile(world,not self.partSignals)
  -- Round-robin integrity sweep covers every entry ~7.8s without a spike.
  self.partSweepBucket=(self.partSweepBucket+1)%4
 end
 if not cam or not world then self:_clearPendingClones();self.policyDirty=true;return end
 local reg=self.registryProvider();local pos=cam.CFrame.Position
 local sources=self.sourceScratch;table.clear(sources)
 for art,e in pairs(self.entries)do
  if not art.Parent or not art:IsDescendantOf(world)then self:_remove(art)
  else
   if e.DirtyParts then self:_syncParts(e)end
   if self.entries[art]==e then
    -- Every placement sharing a key shares exactly one registry lookup.
    local source=sources[e.Key]
    if source==nil then
     source=(reg and Builder.ArtStatistics[e.Key.."_LOD1"] and reg:FindFirstChild(e.Key.."_LOD1"))or false
     sources[e.Key]=source
     if self.sources[e.Key]~=source then self.policyDirty=true end
    end
    if e.State=="LOD1"and(not e.Clone or not e.Clone.Parent or e.CloneSource~=source)then self.policyDirty=true end
    if e.PendingRetry and self.clock>=(e.RetryAt or 0)then self.policyDirty=true end
   end
  end
 end
 self.sourceScratch=self.sources;self.sources=sources
 -- The allocation depends on distance, not yaw. Stationary and yaw-only
 -- frames retain an exactly settled result; late assets, retries and streams
 -- above always invalidate it before any early return.
 if not self.policyDirty and self.lastPosition==pos then self:_drainPendingClones();return end
 self.policyDirty=false;self.lastPosition=pos
 local desired=self.desiredScratch;table.clear(desired);self:_clearPendingClones();self.cloneRegistry=reg
 local stats={Detailed=0,LOD1=0,Hidden=0,EstimatedTriangles=0,StructuralLOD=0,OptionalLOD=0}
 for _,e in pairs(self.entries)do
  local distance=(e.Origin.Position-pos).Magnitude
  local state,priority=Rules.Decision(e.Key,distance,self.mobile,sources[e.Key]~=nil and sources[e.Key]~=false,e.State)
  local row=e.DesiredRow or {};e.DesiredRow=row;row.Entry=e;row.State=state;row.Priority=priority;row.Distance=distance;row.Source=nil;desired[#desired+1]=row
 end
	table.sort(desired,function(a,b)
		if a.State=="LOD1" and b.State=="LOD1" then if a.Priority~=b.Priority then return a.Priority>b.Priority end;return a.Distance<b.Distance end
		if a.State=="LOD1" then return true end;if b.State=="LOD1" then return false end;return a.Distance<b.Distance
	end)
	local optionalUsed,structuralUsed=0,0
 for _,d in ipairs(desired)do
  local state;state,optionalUsed,structuralUsed=Rules.BudgetState(d.Entry.Key,d.State,optionalUsed,structuralUsed,self.mobile)
  local e=d.Entry;local src=sources[e.Key]or nil;local prior=e.State
  local needsClone=state=="LOD1"and (e.State~="LOD1"or not e.Clone or not e.Clone.Parent or e.CloneSource~=src)
  local queued=needsClone and (e.LastAttemptSource~=src or self.clock>=(e.RetryAt or 0))
  if queued then
   -- No stale clone or hidden source while waiting. Reserve this slot
   -- before processing lower ranked entries, but account only actual
   -- successful clones in the public measurement.
   self:_set(e,"Detailed",reg);d.Source=src;self.pendingClones[#self.pendingClones+1]=d
  else
   self:_set(e,state,reg,src)
   if state=="LOD1"and e.State~="LOD1"then
    if Rules.IsStructural(e.Key)then structuralUsed-=1 else optionalUsed-=1 end
   end
  end
  local actual=e.State;stats[actual]+=1
  if actual~=prior then self.policyDirty=true end
  if actual=="LOD1"then
   local counter=if Rules.IsStructural(e.Key)then "StructuralLOD"else "OptionalLOD"
   stats[counter]+=1
  end
  stats.EstimatedTriangles+=triangles(e,actual)
 end
 self.measure=stats;table.clear(desired);self:_drainPendingClones()
end
function LOD:Start()
	if self.running then return end;self.running=true
 local tags=game:GetService("CollectionService")
 self.worldRef=self.worldProvider();self:_watchWorld(self.worldRef)
 for _,x in ipairs(tags:GetTagged("TT_V12WorldArt"))do self:_register(x)end
	self.connections[#self.connections+1]=tags:GetInstanceAddedSignal("TT_V12WorldArt"):Connect(function(x)self:_register(x)end)
	self.connections[#self.connections+1]=tags:GetInstanceRemovedSignal("TT_V12WorldArt"):Connect(function(x)self:_remove(x)end)
	-- Room unlock/stream-in: tag signals arrive as actual replicated nodes.
	local run=game:GetService("RunService")
	self.connections[#self.connections+1]=run.Heartbeat:Connect(function(dt) self:Update(dt) end)
end
-- Read-only display evidence for optional local glow. Never change LOD
-- policy or register a hidden/rejected visual as a valid light anchor.
function LOD:GetVisibleArt(source)
 local e=self.entries[source]
 if not e or not source.Parent then return nil end
 if e.State=="Detailed"then return source end
 if e.State=="LOD1"and e.Clone and e.Clone.Parent then return e.Clone end
 return nil
end
function LOD:Measure() return table.clone(self.measure) end
function LOD:Stop()
	self.running=false
	for _,c in ipairs(self.connections) do c:Disconnect() end;self.connections={}
	for art in pairs(self.entries) do self:_remove(art) end
 self:_watchWorld(nil);self.worldRef=nil;self.partOwners={};self.sources={};self.sourceScratch={};self.desiredScratch={};self:_clearPendingClones();self.lastPosition=nil;self.policyDirty=true
 self.last=.65;self.tagScan=2;self.partSweepBucket=0;self.entrySerial=0;self.clock=0
	self.measure={Detailed=0,LOD1=0,Hidden=0,EstimatedTriangles=0,StructuralLOD=0,OptionalLOD=0}
	if self.root then self.root:Destroy();self.root=nil end
end
return LOD
