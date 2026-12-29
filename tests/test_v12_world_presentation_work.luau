-- Source operation comparison on six real WorldBuilder fixture plots.
-- Lune-only geometry/pose adapters, not a native import, FPS or GPU claim.
-- The cold-cache reference executes the same accepted roster logic without
-- reuse, matching the verified handoff's exact per-scan decode/pack path.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local rb=require("@lune/roblox")
local C=require("../src/aquarium/AquariumCatalog")
local n=0
local function check(ok,msg)n+=1;assert(ok,msg)end
local function eq(x,y,msg)check(x==y,(msg or "").." got "..tostring(x)..", expected "..tostring(y))end
local function v(x,y,z)return rb.Vector3.new(x,y,z)end
local root=rb.Instance.new("Workspace");root.Name="Workspace"
local templates=rb.Instance.new("Folder")
local names,cache={},{}
for _,path in ipairs(fs.readDir("src/overhaul_world"))do
 if path:match("%.luau$")then local name=path:gsub("%.luau$","");names[name]=name end
end
local function load(name)
 if cache[name]then return cache[name]end
 cache[name]=luau.load(fs.readFile("src/overhaul_world/"..name..".luau"),{environment={script={Parent=names},require=load,workspace=root,
 game={GetService=function()return templates end},Instance=rb.Instance,Enum=rb.Enum,Vector3=rb.Vector3,Vector2=rb.Vector2,CFrame=rb.CFrame,Color3=rb.Color3,UDim2=rb.UDim2,UDim=rb.UDim}})()
 return cache[name]
end
local W,B,E,V,Routes=load("WorldConfig"),load("WorldBuilder"),load("AquariumExhibitPresentation"),load("VisitorPresentation"),load("VisitorRouteRules")
local world=assert(B.Build(root,{templates=templates,catalog=C,allowFallback=true}))
for i=1,6 do
 local dto={PlotId=string.format("Plot%02d",i),Generation=1,Revision=1,Occupied=true,OwnerUserId=1000+i,Name="Fixture",Rooms={},Tanks={},Decorations={},VisibleVisitorTarget=8}
 for rid in pairs(C.Rooms)do dto.Rooms[rid]=true end
 for id,t in pairs(C.Tanks)do
  local species=if t.ApexOnly then "MIREMAW"elseif t.DeepOnly then "ANCHORJAW"elseif t.WaterType=="Saltwater"then "NEEDLEFIN"else "PEBBLEFIN"
  local count=if t.ApexOnly then 1 else 2
  local rows={};for _=1,count do rows[#rows+1]={SpeciesId=species,SizeClass="Small",Count=1}end
  check(C.Occupancy.PlanEntries(id,t.WaterType,rows,C)~=nil,"actual compatible full-six roster")
  dto.Tanks[id]={RoomId=t.RoomId,WaterType=t.WaterType,SizeClass=t.SizeClass,FishCount=count,Capacity=C.TankCapacity(id),UsedUnits=count,Specimen=if count==1 then rows[1]else nil,Specimens=if count>1 then rows else nil}
 end
 check(B.SetPlotState(world,dto),"actual mature plot")
end
for _,p in ipairs(world:GetDescendants())do if p:IsA("BasePart")then p.Position=p.CFrame.Position end end
for _,id in ipairs({"Fish_Pebblefin_A","Fish_Dartfin_A","Fish_Needlefin_A","Fish_Anchorjaw_A","Creature_Miremaw_A"})do
 local mesh=rb.Instance.new("MeshPart");mesh.Name=id;mesh.Size=v(5,2,1.5);mesh.Parent=templates
end
local plot=world.Plots.Plot01;local room=plot.Rooms.StarterHall;local focal=room.TankStarterA
local near=focal.FishBounds.Position
local cam={CFrame=rb.CFrame.new(near)}
local now=500
local ops={Bounds=function(m)local p=m:FindFirstChildWhichIsA("BasePart",true);return p.CFrame,p.Size end,
 Scale=function(m,s)for _,p in ipairs(m:GetDescendants())do if p:IsA("BasePart")then p.Size*=s end end end,
 GetPivot=function()return rb.CFrame.new()end,Pivot=function(m,cf)m:SetAttribute("FixturePose",cf)end}
local function make(mobile,cold)
 local tally={Decode=0,Plan=0,VR=0,Pose=0,Motion=0,Treat=0}
 local counted=table.clone(C);local occ=table.clone(C.Occupancy);counted.Occupancy=occ
 occ.DecodeDisplay=function(...)tally.Decode+=1;return C.Occupancy.DecodeDisplay(...)end
 occ.PlanEntries=function(...)tally.Plan+=1;return C.Occupancy.PlanEntries(...)end
 local modelOps=table.clone(ops)
 modelOps.Pivot=function(m,cf)tally.Pose+=1;ops.Pivot(m,cf)end
 local view=E.new({mobile=mobile,Catalog=counted,worldProvider=function()return world end,templatesProvider=function()return templates end,
  cameraProvider=function()return cam end,now=function()return now end,vrProvider=function()tally.VR+=1;return nil end,modelOps=modelOps,
  onTreat=function()tally.Treat+=1 end,motion={Bind=function()return {}end,Apply=function()tally.Motion+=1 end,Reset=function()end}})
 if cold then local decode=view._publicRoster
  view._publicRoster=function(self,tank,...)self.publicRosterCache[tank]=nil;return decode(self,tank,...)end
 end
 view.running=true;return view,tally
end
local function count(entries)local total=0;for _,e in pairs(entries)do total+=#e.Fish end;return total end
local function cacheCount(view)local total=0;for _ in pairs(view.publicRosterCache)do total+=1 end;return total end
local function parity(a,b)
 eq(count(a.entries),count(b.entries),"same visible fish budget")
 for tank,e in pairs(a.entries)do
  local ref=b.entries[tank];check(ref~=nil,"same actual visible tank")
  eq(e.Count,ref.Count,"same count");eq(e.RawRoster,ref.RawRoster,"same accepted roster")
  eq(e.StructuralKey,ref.StructuralKey,"same structural key")
  eq(#e.Fish,#ref.Fish,"same real visual rows")
  for i,f in ipairs(e.Fish)do
   local g=ref.Fish[i];eq(f.Species,g.Species);eq(f.SizeClass,g.SizeClass);eq(f.CellCenter,g.CellCenter)
   eq(f.Model:GetAttribute("FixturePose"),g.Model:GetAttribute("FixturePose"),"identical committed pose")
  end
 end
end
local originalRaw=focal:GetAttribute("TT_ExhibitRoster")
local originalWater=focal:GetAttribute("WaterType")
local originalX=focal.FishBounds:GetAttribute("BoundsX")
for _,mobile in ipairs({true,false})do
 local a,work=make(mobile,false);local b,old=make(mobile,true)
 local function tick(dt)now+=dt;a:Update(dt);b:Update(dt);parity(a,b)end
 for frame=1,1200 do tick(1/60)end
 eq(count(a.entries),if mobile then 6 else 12)
 eq(work.Plan,if mobile then 10 else 15,"one pack per unique unchanged tank")
 eq(work.Decode,work.Plan);eq(old.Plan,if mobile then 340 else 510,"same old handoff operation counts")
 eq(old.Decode,old.Plan);eq(cacheCount(a),work.Plan)
 eq(work.Pose,old.Pose);eq(work.Motion,old.Motion)
 print(string.format("%s stable 20s: Decode %d -> %d; Plan %d -> %d; visible fish %d; exact pose commits %d -> %d",
  if mobile then "mobile"else"desktop",old.Decode,work.Decode,old.Plan,work.Plan,count(a.entries),old.Pose,work.Pose))
 -- Same revision and actual roster but changed water or wet marker cannot
 -- reuse the previously packed display. All checks keep real clone parity.
 local deep=plot.Rooms.DeepDome.TankDeepA;local deepWater=deep:GetAttribute("WaterType")
 local priorPlan=a.publicRosterCache[focal]
 focal:SetAttribute("WaterType","Saltwater");a:_scan(near);b:_scan(near);parity(a,b)
 check(a.publicRosterCache[focal]~=priorPlan,"water metadata change repacks even a fixed-water tank")
 -- DeepDome has a selectable water type: wrong species compatibility must
 -- reject rather than reusing the previously valid warm plan.
 check(a:_roster(deep,deep.FishBounds,plot,deep.Parent)~=nil,"valid selectable-water tank")
 deep:SetAttribute("WaterType",if deepWater=="Freshwater"then"Saltwater"else"Freshwater")
 local _,wrong=a:_roster(deep,deep.FishBounds,plot,deep.Parent);eq(wrong,nil,"wrong selectable water rejected")
 deep:SetAttribute("WaterType",deepWater)
 focal:SetAttribute("WaterType",originalWater);a:_scan(near);b:_scan(near);tick(.05)
 check(a.entries[focal]~=nil,"correct water restored")
 focal.FishBounds:SetAttribute("BoundsX",originalX+2);a:_scan(near);b:_scan(near);parity(a,b)
 check(a.entries[focal]==nil and a.publicRosterCache[focal]==nil,"wrong bound never trusted from cache")
 focal.FishBounds:SetAttribute("BoundsX",originalX);a:_scan(near);b:_scan(near);tick(.05)
 -- Expiry-only roster update must not re-create existing visual models.
 local retained=a.entries[focal];local entries=assert(C.Occupancy.DecodeDisplay(originalRaw));entries[1].TreatEndsAt=math.floor(now+30)
 focal:SetAttribute("TT_ExhibitRoster",assert(C.Occupancy.EncodeDisplay(entries)));tick(.03)
 eq(a.entries[focal],retained,"treatment-only change keeps exact clone");eq(work.Treat,old.Treat)
 check(work.Treat>0,"actual treatment cue not lost")
 focal:SetAttribute("TT_ExhibitRoster",originalRaw);tick(.03)
 -- A transient overlap of several streamed generations cannot exceed
 -- the fixed sixty-slot memo; the result still returns when cache is full.
 if mobile then
  local copies={}
  for i=1,65 do
   local copy=focal:Clone();copies[#copies+1]=copy
   local cachedPlan=a:_roster(copy,copy.FishBounds,plot,room)
   check(cachedPlan~=nil,"full memo does not alter accepted display result")
  end
  eq(cacheCount(a),60,"physical slot memo capacity")
  a:_scan(near);b:_scan(near);parity(a,b)
  check(cacheCount(a)<=10,"unseen transient keys pruned on original cadence")
  for _,copy in ipairs(copies)do copy:Destroy()end
 end
 -- Stream-out and current generation change must prune/replace cache.
 focal.Parent=nil;tick(.01)
 check(a.entries[focal]==nil and a.publicRosterCache[focal]==nil,"streamed active tank drops cache and actual visuals")
 focal.Parent=room;a:_scan(near);b:_scan(near);tick(.03);check(a.entries[focal]~=nil,"stream restoration repacks actual roster")
 local previous=a.publicRosterCache[focal]
 plot:SetAttribute("PlotGeneration",2);a:_scan(near);b:_scan(near);tick(.03)
 check(a.publicRosterCache[focal]~=previous and a.entries[focal].Generation==2,"generation invalidates cached pure roster")
 plot:SetAttribute("PlotGeneration",1);a:_scan(near);b:_scan(near);tick(.03)
 cam.CFrame=rb.CFrame.new(0,-80,0)
 for _=1,5 do tick(.15)end
 eq(count(a.entries),0);eq(cacheCount(a),0)
 work.VR=0
 for _=1,1200 do tick(1/60)end
 eq(work.VR,0,"20 sec empty view avoids 1200 recurring VR/frustum requests")
 cam.CFrame=rb.CFrame.new(near);local before=work.VR
 for _=1,40 do tick(1/60);if count(a.entries)>0 then break end end
 check(count(a.entries)>0 and work.VR==before+1,"first visible scan immediately performs current pose/frustum")
 a:Stop();b:Stop();eq(cacheCount(a),0);check(next(a.entries)==nil)
end

-- Latest route algorithm must preserve old first-inclusive segment at every
-- endpoint (including wrap, duplicate points and dwell), not just positions.
local routePoints={}
for i=1,32 do routePoints[i]={Position=v(i,math.sin(i),i%3),Inspect=i%5==0,Dwell=2.7,Species="PEBBLEFIN",InspectKey="Exhibit"..i,LookAt=v(2,1,2)}end
for i=31,1,-1 do routePoints[#routePoints+1]={Position=routePoints[i].Position}end
local route=assert(Routes.Build(routePoints,3.13))
local data=route.Segments
local linearChecks,binaryChecks=0,0
local proxy=setmetatable({}, {__len=function()return #data end,__index=function(_,i)binaryChecks+=1;return data[i]end})
local candidate={Duration=route.Duration,Segments=proxy}
local function oldSample(time)
 local t=math.max(0,tonumber(time)or 0)%route.Duration
 for _,s in ipairs(data)do
  linearChecks+=1
  if t<=s.End then
   local pct=math.clamp((t-s.Start)/math.max(.001,s.End-s.Start),0,1)
   local p=v(s.A.X+(s.B.X-s.A.X)*pct,s.A.Y+(s.B.Y-s.A.Y)*pct,s.A.Z+(s.B.Z-s.A.Z)*pct)
   local look=if s.Walking then v(p.X+s.B.X-s.A.X,p.Y,p.Z+s.B.Z-s.A.Z)else s.LookAt or s.B
   return {Position=p,LookAt=look,Walking=s.Walking,Inspect=s.Inspect==true,Species=s.Species,InspectKey=s.InspectKey,SegmentProgress=pct}
  end
 end
end
local function routeParity(time)
 local a,b=Routes.Sample(candidate,time),oldSample(time);check(a and b,"both route samples valid")
 for _,key in ipairs({"Position","LookAt","Walking","Inspect","Species","InspectKey","SegmentProgress"})do eq(a[key],b[key],"exact endpoint/sample "..key)end
end
for i=0,1199 do routeParity(i/60)end
for _,s in ipairs(data)do for _,offset in ipairs({-1e-7,0,1e-7,route.Duration})do routeParity(s.End+offset)end end
routeParity(-1);routeParity(0)
check(binaryChecks<linearChecks*.5,"actual binary segment reads substantially reduced")
print("visitor route exact segment reads",linearChecks,"->",binaryChecks)

-- Empty visitor case keeps old scan clock; a newly eligible actual crowd
-- receives poses and projection on the first visible update, not later.
local rig=rb.Instance.new("Model");rig.Name="Visitor_Casual_A";rig:SetAttribute("TT_GenuineR15Visitor",true);rig.Parent=templates
local h=rb.Instance.new("Humanoid");h.RigType=rb.Enum.HumanoidRigType.R15;h.Parent=rig
local body={"HumanoidRootPart","Head","UpperTorso","LowerTorso","LeftUpperArm","LeftLowerArm","LeftHand","RightUpperArm","RightLowerArm","RightHand","LeftUpperLeg","LeftLowerLeg","LeftFoot","RightUpperLeg","RightLowerLeg","RightFoot"}
for _,name in ipairs(body)do local m=rb.Instance.new(if name=="HumanoidRootPart"then"Part"else"MeshPart");m.Name=name;m.Parent=rig;m.Size=v(1,1,1)end
for i=1,15 do local j=rb.Instance.new("Motor6D");j.Name="FixtureJoint"..i;j.Part0=rig.HumanoidRootPart;j.Part1=rig:FindFirstChild(body[i+1]);j.Parent=rig.HumanoidRootPart end
rig.PrimaryPart=rig.HumanoidRootPart
local vrReads=0;local poses=0;cam.CFrame=rb.CFrame.new(0,-80,0)
local visitor=V.new({mobile=true,worldProvider=function()return world end,templatesProvider=function()return templates end,cameraProvider=function()return cam end,
 vrProvider=function()vrReads+=1;return nil end,poseAdapter=function()poses+=1 end})
for i=1,1200 do visitor:Update(1/60);visitor:ApplyPoses()end
eq(visitor.visibleCount,0);eq(vrReads,0);eq(poses,0)
cam.CFrame=rb.CFrame.new(near)
for _=1,40 do visitor:Update(1/60);if visitor.visibleCount>0 then break end end
eq(visitor.visibleCount,6);eq(vrReads,1);eq(poses,6,"all first active poses commit same tick")
visitor:Stop();B.Destroy(world);root:Destroy()
print("V12 source-only presentation cached-work/route/empty-pose parity:",n,"checks")
