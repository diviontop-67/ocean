--!nonstrict
-- Actual specimen visual only. No server rewards, no authoritative catch/fish target
-- registration. Occupied tank attributes are produced only by AquariumService DTO.
local Rules=require(script.Parent.AquariumExhibitRules)
local Config=require(script.Parent.WorldConfig)
local Frustum=require(script.Parent.VisualFrustum)
local function vrEnabled()return game:GetService("VRService").VREnabled end
local function finite(n)return type(n)=="number"and n==n and math.abs(n)<math.huge end
local Exhibit={};Exhibit.__index=Exhibit
local KEYS={PEBBLEFIN="Fish_Pebblefin_A",DARTFIN="Fish_Dartfin_A",BRISTLEBACK="Fish_Bristleback_A",NEEDLEFIN="Fish_Needlefin_A",ANCHORJAW="Fish_Anchorjaw_A",GLOWGILL="Fish_Glowgill_A",ZEBRAANGELFISH="Fish_ZebraAngelfish_A",MIREMAW="Creature_Miremaw_A"}
local function templates()
	local rs=game:GetService("ReplicatedStorage");local tt=rs:FindFirstChild("TempestTide");local v12=tt and tt:FindFirstChild("V12");local t=v12 and v12:FindFirstChild("Templates")
	return t and t:FindFirstChild("Creatures")
end
local function motionModule()
	local rs=game:GetService("ReplicatedStorage");local shared=rs:FindFirstChild("SubcaptureShared");local m=shared and shared:FindFirstChild("CreatureMotion")
	if m then local ok,result=pcall(require,m);if ok then return result end end
	return nil
end
local function hash(s)
	local h=19;for i=1,#s do h=(h*131+string.byte(s,i))%100003 end;return h/100003*math.pi*2
end
function Exhibit.new(opts)
	opts=opts or {}
	return setmetatable({mobile=opts.mobile==true,templatesProvider=opts.templatesProvider or templates,motion=opts.motion or motionModule(),
		worldProvider=opts.worldProvider or function()return workspace:FindFirstChild(Config.WorldModelName)end,
		cameraProvider=opts.cameraProvider or function()return workspace.CurrentCamera end,
		now=opts.now or function()return workspace:GetServerTimeNow()end,reducedMotion=opts.reducedMotion or function()return false end,vrProvider=opts.vrProvider or vrEnabled,
		onUpgrade=opts.onUpgrade,onTreat=opts.onTreat,modelOps=opts.modelOps,catalog=opts.Catalog,ownerUserId=opts.OwnerUserId,ownerProfileProvider=opts.ownerProfileProvider,privateCache={},entries={},seenPlots={},last=.6,accum=0,running=false},Exhibit)
end
local function usableSource(m)
	if not m or m.Archivable~=true or not (m:IsA("Model") or m:IsA("MeshPart"))then return false end
	local hasPart=m:IsA("BasePart")
	for _,d in ipairs(m:GetDescendants())do
		if d.Archivable~=true then return false end
		hasPart=hasPart or d:IsA("BasePart")
	end
	return hasPart
end
local function sourceModel(reg,key,mobile,far)
	if not reg then return nil end
	local variants=(mobile or far) and {key.."_LOD1",key,key.."_LOD2"} or {key,key.."_LOD1",key.."_LOD2"}
	for _,k in ipairs(variants) do local m=reg:FindFirstChild(k);if usableSource(m) then return m,k end end
	return nil
end
function Exhibit:_ensureRoot()
	if not self.root or not self.root.Parent then self.root=Instance.new("Folder");self.root.Name="ClientV12AquariumExhibits";self.root.Parent=workspace end
end
function Exhibit:_destroy(tank)
	local e=self.entries[tank];if not e then return end
	for _,f in ipairs(e.Fish) do if f.Motion and self.motion and self.motion.Reset then pcall(self.motion.Reset,f.Motion) end;if f.Model then f.Model:Destroy() end end
	self.entries[tank]=nil
end
-- Resolve only a complete accepted roster against canonical compatibility
-- and the actual native FishBounds marker. No fallback to a guessed
-- species/count when an explicit roster exists but is invalid.
local function exactPublic(plot,room,tank)
 return plot and room and room:GetAttribute("Unlocked")==true and tank:GetAttribute("TT_ConstructionPublicTank")==true
  and tank:GetAttribute("TT_ConstructionPublicGeneration")==plot:GetAttribute("PlotGeneration")
  and tank:GetAttribute("TT_ConstructionPublicRevision")==plot:GetAttribute("PlotRevision")
end
function Exhibit:_ownerPrivate(plot,tank)
 return plot and self.ownerUserId~=nil and self.ownerUserId==plot:GetAttribute("OwnerUserId")
  and tank:GetAttribute("TT_ConstructionPrivateTank")==true
  and tank:GetAttribute("TT_ConstructionPrivateGeneration")==plot:GetAttribute("PlotGeneration")
  and tank:GetAttribute("TT_ConstructionPrivateRevision")==plot:GetAttribute("PlotRevision")
end
function Exhibit:_privateRoster(plot,tank)
 local c=self.catalog;local o=c and c.Occupancy
 local p=self.ownerProfileProvider and self.ownerProfileProvider()
 if not o or type(p)~="table"or p.OwnerUserId~=self.ownerUserId or p.PlotId~=plot.Name
  or p.Generation~=plot:GetAttribute("PlotGeneration")or p.Revision~=plot:GetAttribute("PlotRevision")
  or type(p.Aquarium)~="table"or type(p.Aquarium.Construction)~="table"then return nil,nil,false end
 if self.privateProfile~=p then self.privateProfile=p;self.privateCache={}end
 local id=tank:GetAttribute("TankId")or tank.Name
 if id~=tank.Name then return nil,nil,false end
 local previous=self.privateCache[id]
 if previous then return previous.Entries,previous.Plan,previous.Raw end
 local a=p.Aquarium;local row=a.Tanks and a.Tanks[id]
 local plan=row and o.Plan(id,row,p.Specimens,c,true)
 if not plan or row.WaterType~=tank:GetAttribute("WaterType")then return nil,nil,false end
 local entries={}
 for _,specimenId in ipairs(plan.Ids)do
  local f=p.Specimens[specimenId]
  if f.Location~="Exhibited"or f.TankId~=id then return nil,nil,false end
  entries[#entries+1]={SpeciesId=f.SpeciesId,SizeClass=f.SizeClass,Count=f.Count,SchoolSizes=f.SchoolSizes,
   TreatEndsAt=(a.TreatUntil and a.TreatUntil[specimenId])or 0,Featured=a.FeaturedSpecimenId==specimenId}
 end
 local raw=o.EncodeDisplay(entries)or ""
 self.privateCache[id]={Entries=entries,Plan=plan,Raw=raw}
 return entries,plan,raw
end
function Exhibit:_wetMarkerMatches(tank,bounds,plot)
 local c=self.catalog;local o=c and c.Occupancy
 local id=tank:GetAttribute("TankId")or tank.Name
 if not o or id~=tank.Name then return false end
 local slot=Config.GetPlot(plot.Name);local origin=o.WetOrigin(id)
 if not slot or not origin then return false end
 local expected=CFrame.new(slot.Position)*CFrame.Angles(0,math.rad(slot.Yaw),0)*CFrame.new(origin.X,origin.Y,origin.Z)*CFrame.Angles(0,math.rad(origin.Yaw),0)
 return o.MatchesWetMarker(id,bounds,expected,true)
end
function Exhibit:_roster(tank,bounds,plot,room)
 local c=self.catalog;local o=c and c.Occupancy
 local entries,plan,raw
 if plot and plot:GetAttribute("TT_GranularConstruction")==true and not exactPublic(plot,room,tank)then
  if not self:_ownerPrivate(plot,tank)then return nil,nil,false end
  entries,plan,raw=self:_privateRoster(plot,tank)
 else
  raw=tank:GetAttribute("TT_ExhibitRoster")
  if raw==nil then return nil,nil,nil end
  entries=o and o.DecodeDisplay(raw)
  if not entries then return nil,nil,raw end
  local id=tank:GetAttribute("TankId")or tank.Name
  plan=o.PlanEntries(id,tank:GetAttribute("WaterType"),entries,c,plot~=nil and plot:GetAttribute("TT_GranularConstruction")==true)
 end
 if not entries or not plan or not plan.FullWet then return nil,nil,raw end
 local id=tank:GetAttribute("TankId")or tank.Name
 if id~=tank.Name then return nil,nil,raw end
 -- Future independently verified modular renderer must supply EXACT
 -- unified wet frame (including river rotation and elevated Apex).
 -- Old legacy world continues to use its already-certified native marker.
 if plot and plot:GetAttribute("TT_GranularConstruction")==true then
  if not self:_wetMarkerMatches(tank,bounds,plot)then return nil,nil,raw end
 end
 local w=plan.FullWet
 for axis,expected in pairs({X=w.X,Y=w.Y,Z=w.Z})do
  local actual=bounds:GetAttribute("Bounds"..axis)
  if not finite(actual)or math.abs(actual-expected)>.03 then return nil,nil,raw end
 end
 return entries,plan,raw,o.StructuralDisplayKey(entries)
end
local function chooseFish(plan,limit)
 -- Round-robin independent entries before showing extra school members.
 -- All real individuals keep their assigned cells, even when mobile
 -- visibility is capped, so there is no duplicated fish/occupied overlap.
 local out={};local grouped={}
 for _,row in ipairs(plan.Fish)do
  grouped[row.EntryIndex]=grouped[row.EntryIndex]or{}
  grouped[row.EntryIndex][#grouped[row.EntryIndex]+1]=row
 end
 for j=1,7 do for i=1,plan.EntryCount do
  local row=grouped[i]and grouped[i][j]
  if row and #out<limit then out[#out+1]=row end
 end end
 return out
end
function Exhibit:_make(tank,bounds,species,sizeClass,count,distance,plotGeneration,plan,entries,raw,key)
 local reg=self.templatesProvider()
 self:_ensureRoot()
 local tankBounds=Vector3.new(tonumber(bounds:GetAttribute("BoundsX"))or 0,tonumber(bounds:GetAttribute("BoundsY"))or 0,tonumber(bounds:GetAttribute("BoundsZ"))or 0)
 local rows={}
 if plan then rows=chooseFish(plan,count)
 else
  local maxFish=species=="MIREMAW"and 1 or math.clamp(count,1,self.mobile and 2 or 3)
  for i=1,maxFish do rows[i]={SpeciesId=species,SizeClass=sizeClass,EntryIndex=1,IndividualIndex=i}end
 end
 local e={Species=species,SizeClass=sizeClass,Count=count,Generation=plotGeneration,Fish={},Bounds=bounds,
  RawRoster=raw,StructuralKey=key,Entries=entries,SourceByIndex={},WantedRows=rows,Phase=hash(tank:GetFullName()),Featured=tank:GetAttribute("SpecimenFeatured")==true,TreatActive=tank:GetAttribute("TreatActive")==true,ForcePose=true}
 local visualRadius=tankBounds.Magnitude*.5;local boundKnown=finite(visualRadius)and visualRadius>0
 for i,row in ipairs(rows)do
  local k=KEYS[row.SpeciesId];local source,variant=sourceModel(reg,k or "",self.mobile,distance>45)
  if k and source then
   local m=Instance.new("Model");m.Name=row.SpeciesId.."_Aquarium_"..i
   local built,fish=pcall(function()
    local copy=source:Clone()
    if not copy or not usableSource(copy)then if copy then copy:Destroy()end;return nil end
    copy.Parent=m
    for _,x in ipairs(m:GetDescendants())do
     if x:IsA("BasePart")then x.Anchored=true;x.CanTouch=false;x.CanQuery=false;x.CanCollide=false;x.CastShadow=not self.mobile
     elseif x:IsA("Script")or x:IsA("LocalScript")or x:IsA("ModuleScript")then x:Destroy()end
    end
    local function getBounds()if self.modelOps then return self.modelOps.Bounds(m)end;return m:GetBoundingBox()end
    local _,size=getBounds()
    local cell=plan and not plan.LegacySingle and row.Cell or nil
    local fit=if cell then Rules.CellFit(size,tankBounds,row.SpeciesId,row.SizeClass,cell)else Rules.Fit(size,tankBounds,row.SpeciesId,row.SizeClass,plan~=nil and plan.FullWet.UnifiedApex==true)
    if not fit then return nil end
    if self.modelOps then self.modelOps.Scale(m,fit.Scale)else m:ScaleTo(m:GetScale()*fit.Scale)end
    local box=getBounds();local pivot=self.modelOps and self.modelOps.GetPivot(m)or m:GetPivot();local relative=pivot:ToObjectSpace(box)
    local boundMotion=nil
    if self.motion and self.motion.Bind then local ok,val=pcall(self.motion.Bind,m);if ok then boundMotion=val end end
    local center=cell and Vector3.new(cell.CenterX,cell.CenterY,cell.CenterZ)or Vector3.zero
    return {Model=m,Fit=fit,Relative=relative,Motion=boundMotion,Index=i,Species=row.SpeciesId,SizeClass=row.SizeClass,EntryIndex=row.EntryIndex,IndividualIndex=row.IndividualIndex,CellCenter=center}
   end)
   if built and fish then
    e.SourceByIndex[i]=source;e.Variant=e.Variant or variant
    m.Parent=self.root;e.Fish[#e.Fish+1]=fish
    local radius=fish.Motion and fish.Motion.VisualRadius
    if finite(radius)and radius>0 and finite(fish.Relative.Position.Magnitude)then
     local fit=fish.Fit
     local orbit=math.sqrt(fit.RadiusX^2+fit.RadiusY^2+fit.RadiusZ^2)
     visualRadius=math.max(visualRadius,fish.CellCenter.Magnitude+orbit+fish.Relative.Position.Magnitude+radius)
    else boundKnown=false end
   else m:Destroy()
   end
  end
 end
 if #e.Fish==0 then return nil end
 e.VisualRadius=boundKnown and visualRadius or nil
 self.entries[tank]=e;return e
end
function Exhibit:_visibleTank(plot,room,tank)
 if not plot or plot:GetAttribute("Occupied")~=true then return false end
 if plot:GetAttribute("TT_GranularConstruction")==true then
  if plot:GetAttribute("TT_ConstructionInstalled")~=true then return false end
  return exactPublic(plot,room,tank)or self:_ownerPrivate(plot,tank)
 end
 return room:GetAttribute("Unlocked")==true
end
function Exhibit:_scan(cp)
	local world=self.worldProvider();local plots=world and world:FindFirstChild("Plots")
	if not plots or math.abs(cp.Y-Config.GroundY)>24 then
		for t in pairs(self.entries) do self:_destroy(t) end;self.seenPlots={};return
	end
	if not self.motion then self.motion=motionModule() end
	local candidates={};local nearPlots={}
	for _,plot in ipairs(plots:GetChildren()) do
		local slot=Config.GetPlot(plot.Name)
		if slot and plot:GetAttribute("Occupied")==true then
			local gd=plot:GetAttribute("PlotGeneration");local rooms=plot:FindFirstChild("Rooms")
			local dist=(cp-slot.Position).Magnitude
			if rooms and dist<(self.mobile and 72 or 99) then
				nearPlots[plot]=true
				local prior=self.seenPlots[plot]
				local observed=prior and prior.Generation==gd and prior.Rooms or nil
				local nowRooms={}
				for _,rid in ipairs(Config.RoomOrder) do
					local rm=rooms:FindFirstChild(rid)
					if rm then
						local unlocked=rm:GetAttribute("Unlocked")==true;nowRooms[rid]=unlocked
						if observed and observed[rid]==false and unlocked and self.onUpgrade and dist<=36 then
							local box=self.modelOps and self.modelOps.Bounds(rm) or rm:GetBoundingBox();pcall(self.onUpgrade,box.Position,rid)
						end
						if unlocked or plot:GetAttribute("TT_GranularConstruction")==true and plot:GetAttribute("TT_ConstructionInstalled")==true then
							for _,tid in ipairs(Config.Rooms[rid].Tanks) do
								local tank=rm:FindFirstChild(tid);local bounds=tank and tank:FindFirstChild("FishBounds")
                                if tank and bounds and bounds:IsA("BasePart")and self:_visibleTank(plot,rm,tank)then
                                 local td=(bounds.Position-cp).Magnitude
                                 if td<=(self.mobile and 59 or 91)then
                                  local entries,plan,roster,key=self:_roster(tank,bounds,plot,rm)
                                  local raw=tank:GetAttribute("SpecimenSpeciesId");local species=type(raw)=="string"and string.upper(raw)or nil
                                  if plan and plan.FishCount>0 then
                                   local first=entries[1]
                                   candidates[#candidates+1]={Tank=tank,Bounds=bounds,Species=first.SpeciesId,Size=first.SizeClass,Count=plan.FishCount,Distance=td,Generation=gd,Plot=plot,Room=rm,Plan=plan,Entries=entries,Roster=roster,StructuralKey=key}
                                  elseif roster==nil and species and KEYS[species]then
                                   candidates[#candidates+1]={Tank=tank,Bounds=bounds,Species=species,Size=tostring(tank:GetAttribute("SpecimenSizeClass")or "Standard"),Count=math.floor(math.clamp(tonumber(tank:GetAttribute("SpecimenCount"))or 1,1,25)),Distance=td,Generation=gd,Plot=plot,Room=rm}
                                  end
                                 end
                                end
							end
						end
					end
				end
				self.seenPlots[plot]={Generation=gd,Rooms=nowRooms}
			end
		end
	end
	for p in pairs(self.seenPlots) do if not nearPlots[p] then self.seenPlots[p]=nil end end
	table.sort(candidates,function(a,b)return a.Distance<b.Distance end)
 local budget=self.mobile and 6 or 12
 local keep={};local desired={};local remaining=budget
 -- Give each of the nearest visible tanks one real fish before assigning
 -- additional school/mixed occupants. At most six/twelve total clones.
 local function wanted(c)return if c.Plan then c.Count else c.Species=="MIREMAW"and 1 or math.min(c.Count,self.mobile and 2 or 3)end
 -- In a crowded aquarium, the nearest genuine multi-fish display still
 -- has at least two occupants visible; no fake cloning beyond its roster.
 if candidates[1]and wanted(candidates[1])>1 then desired[1]=1;remaining-=1 end
 while remaining>0 do
  local progressed=false
  for i,c in ipairs(candidates)do
   local n=desired[i]or 0
   if n<wanted(c)then desired[i]=n+1;remaining-=1;progressed=true;if remaining==0 then break end end
  end
  if not progressed then break end
 end
 for i,c in ipairs(candidates)do
  local desiredCount=desired[i]
  if not desiredCount then break end
  local e=self.entries[c.Tank]
  if e and (e.Species~=c.Species or e.SizeClass~=c.Size or e.Generation~=c.Generation or e.Count~=desiredCount or e.StructuralKey~=c.StructuralKey or e.Bounds~=c.Bounds)then self:_destroy(c.Tank);e=nil end
  if e then
   -- A partially available mesh registry is not a permanent omission. Do
   -- not churn models when only preferred LOD distance moves; rebuild
   -- only if an exact required source arrives or the chosen one leaves.
   local reg=self.templatesProvider()
   for j,row in ipairs(e.WantedRows)do
    local old=e.SourceByIndex[j];local k=KEYS[row.SpeciesId]
    if (old and old.Parent~=reg)or(not old and k and sourceModel(reg,k,self.mobile,c.Distance>45))then self:_destroy(c.Tank);e=nil;break end
   end
  end
  if not e then e=self:_make(c.Tank,c.Bounds,c.Species,c.Size,desiredCount,c.Distance,c.Generation,c.Plan,c.Entries,c.Roster,c.StructuralKey)
  elseif c.Plan then e.RawRoster=c.Roster;e.Entries=c.Entries end
  if e then keep[c.Tank]=true;e.Bounds=c.Bounds;e.Plot=c.Plot;e.Room=c.Room end
 end
	for t in pairs(self.entries) do if not keep[t] then self:_destroy(t) end end
end
function Exhibit:Update(dt)
	if not self.running then return end
	local cam=self.cameraProvider();if not cam then return end
	dt=math.clamp(tonumber(dt) or 0,0,.15)
	self.last+=dt;self.accum+=dt
	if self.last>=.6 then self.last=0;self:_scan(cam.CFrame.Position) end
	local due=self.accum>=(self.mobile and 1/18 or 1/30)
 if due then self.accum=0 end
 local now=self.now();local reduced=self.reducedMotion()==true
 local ok,vr=pcall(self.vrProvider);local view=Frustum.Capture(cam,if ok then vr else nil)
 for tank,e in pairs(self.entries) do
  local valid=tank.Parent~=nil and e.Bounds.Parent~=nil
  if valid and e.Plot then
   valid=e.Plot.Parent~=nil and e.Plot:GetAttribute("PlotGeneration")==e.Generation and self:_visibleTank(e.Plot,e.Room,tank)
   if valid and e.Plot:GetAttribute("TT_GranularConstruction")==true then valid=self:_wetMarkerMatches(tank,e.Bounds,e.Plot)end
  end
  if valid and e.RawRoster~=nil then
   local raw=tank:GetAttribute("TT_ExhibitRoster")
   if e.Plot and e.Plot:GetAttribute("TT_GranularConstruction")==true and not exactPublic(e.Plot,e.Room,tank)then
    local _,_,ownerRaw=self:_privateRoster(e.Plot,tank);raw=ownerRaw
   end
   if raw~=e.RawRoster then
    local entries,_,resolved,key=self:_roster(tank,e.Bounds,e.Plot,e.Room)
    if not entries or key~=e.StructuralKey then valid=false
    else e.RawRoster=resolved;e.Entries=entries end
   end
  elseif valid then valid=tank:GetAttribute("TT_ExhibitRoster")==nil and string.upper(tostring(tank:GetAttribute("SpecimenSpeciesId")or ""))==e.Species end
  if not valid then self:_destroy(tank)
  else
   local cf=e.Bounds.CFrame
   local treat=tank:GetAttribute("TreatActive")==true and (tonumber(tank:GetAttribute("TreatEndsAt"))or 0)>now
   if e.Entries then treat=false;for _,entry in ipairs(e.Entries)do if entry.TreatEndsAt>now then treat=true;break end end end
   if treat and not e.TreatActive and self.onTreat then pcall(self.onTreat,cf.Position)end
   e.TreatActive=treat
   -- Treatment callbacks and actual tank/occupancy/stream-out checks
   -- above always run; only pose/motion work may sleep. Apex remains
   -- fully animated regardless of camera (large silhouette, centerpiece).
   local asleep=e.Species~="MIREMAW"and not e.ForcePose and Frustum.CanSleep(view,cf.Position,e.VisualRadius,e.LastRenderedCenter,e.VisualRadius)
   if not asleep and (due or e.ForcePose or e.Asleep) then
    local posed=false
    for _,f in ipairs(e.Fish) do
				local p=Rules.Sample(f.Fit,now,e.Phase,f.Index,reduced)
				if p and Rules.Contained(f.Fit,p) then
					local at=cf:PointToWorldSpace(Vector3.new(p.X,p.Y,p.Z)+f.CellCenter);local dir=cf:VectorToWorldSpace(Vector3.new(p.HeadingX,0,p.HeadingZ))
					local pose=CFrame.lookAt(at,at+dir)*CFrame.Angles(0,math.pi/2,0)
					if self.modelOps then self.modelOps.Pivot(f.Model,pose*f.Relative:Inverse()) else f.Model:PivotTo(pose*f.Relative:Inverse()) end
					if f.Motion and self.motion and self.motion.Apply then pcall(self.motion.Apply,f.Motion,f.Species,now,e.Phase+f.Index,"EXHIBIT",(if e.Entries then e.Entries[f.EntryIndex].TreatEndsAt>now else treat)and .68 or .45,reduced) end
     posed=true
    end
   end
   if posed then e.LastRenderedCenter=cf.Position;e.ForcePose=nil end
  end
  e.Asleep=asleep
 end
 end
end
function Exhibit:Start()
	if self.running then return end;self.running=true
	self.connection=game:GetService("RunService").Heartbeat:Connect(function(dt) self:Update(dt) end)
end
function Exhibit:Stop()
	self.running=false;if self.connection then self.connection:Disconnect();self.connection=nil end
	for tank in pairs(self.entries) do self:_destroy(tank) end;self.seenPlots={};self.privateProfile=nil;self.privateCache={}
	if self.root then self.root:Destroy();self.root=nil end
end
return Exhibit
