-- Read-only authoring planning proof from actual current WorldConfig,
-- WorldBuilder collision parts, and unmodified real VisitorPresentation
-- route logic. No new model art, native Studio or profile/store writes.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local rb=require("@lune/roblox")
local serde=require("@lune/serde")
local V,CF=rb.Vector3,rb.CFrame
local repo="ocean_v12_ambient_integrated"
local root=rb.Instance.new("Workspace");local storage=rb.Instance.new("Folder")
local cache,keys={},{}
for _,name in ipairs({"WorldConfig","WorldArtBounds","WorldBuilder","VisitorPresentation","VisitorRouteRules","VisualFrustum","AquariumExhibitRules"})do keys[name]=name end
local function load(name)
 if cache[name]then return cache[name]end
 local source=fs.readFile(repo.."/src/overhaul_world/"..name..".luau")
 if name=="VisitorPresentation"then
  -- Expose the actual local route functions solely in this offline fixture.
  -- No function body or branch is edited, no production source writes.
  local count;source,count=source:gsub("return Presentation%s*$","return {RoutePoints=routePoints,OccupiedTanks=occupiedTanks,EntryMarker=entryMarker}")
  assert(count==1,"exact visitor export anchor missing")
 end
 local result=luau.load(source,{environment={script={Parent=keys},require=load,game={GetService=function()return storage end},workspace=root,
  Instance=rb.Instance,Enum=rb.Enum,Vector3=V,CFrame=CF,Color3=rb.Color3,UDim2=rb.UDim2,UDim=rb.UDim}})()
 cache[name]=result;return result
end
local W=load("WorldConfig");local B=load("WorldBuilder");local VP=load("VisitorPresentation")
local Catalog=require("../../ocean_v12_ambient_integrated/src/aquarium/AquariumCatalog")
local Species=require("../../ocean_v12_ambient_integrated/src/subcapture/CreatureCatalog")
local art=require("../../ocean_v12_ambient_integrated/src/subcapture/CreatureArtManifest")
local ER=load("AquariumExhibitRules")
local n=0;local function ck(v,m)n+=1;assert(v,m or "check "..n)end
local world,why=B.Build(root,{templates=storage,allowFallback=true,catalog=Catalog})
ck(world~=nil,tostring(why))
local function arr(x)return {x.X,x.Y,x.Z}end
local function keylist(a)local b={};for k in pairs(a)do table.insert(b,k)end;table.sort(b);return b end
local function localCF(slot)return CF.new(slot.Position)*CF.Angles(0,math.rad(slot.Yaw),0)end
local function aabb(part,basis)
 local cf=basis:ToObjectSpace(part.CFrame);local d=part.Size*.5
 local a,b,c=cf.RightVector,cf.UpVector,cf.LookVector
 local h=V.new(math.abs(a.X)*d.X+math.abs(b.X)*d.Y+math.abs(c.X)*d.Z,math.abs(a.Y)*d.X+math.abs(b.Y)*d.Y+math.abs(c.Y)*d.Z,math.abs(a.Z)*d.X+math.abs(b.Z)*d.Y+math.abs(c.Z)*d.Z)
 return cf.Position-h,cf.Position+h
end
local function rect(lo,hi,name)return {MinX=lo.X,MaxX=hi.X,MinZ=lo.Z,MaxZ=hi.Z,MinY=lo.Y,MaxY=hi.Y,Name=name}end
local function pointRect(x,z,r)
 local dx=math.max(r.MinX-x,x-r.MaxX,0);local dz=math.max(r.MinZ-z,z-r.MaxZ,0)
 return math.sqrt(dx*dx+dz*dz)
end
local function pointSeg(x,z,a,b)
 local dx=b.X-a.X;local dz=b.Z-a.Z;local d=dx*dx+dz*dz
 local t=if d<1e-12 then 0 else math.clamp(((x-a.X)*dx+(z-a.Z)*dz)/d,0,1)
 return math.sqrt((x-(a.X+t*dx))^2+(z-(a.Z+t*dz))^2)
end
local function crosses(a,b,r)
 local lo,hi=0,1
 for _,x in ipairs({{a.X,b.X-a.X,r.MinX,r.MaxX},{a.Z,b.Z-a.Z,r.MinZ,r.MaxZ}})do
  local s,d,minv,maxv=table.unpack(x)
  if math.abs(d)<1e-12 then
   if s<minv or s>maxv then return false end
  else
   local t0,t1=(minv-s)/d,(maxv-s)/d
   if t0>t1 then t0,t1=t1,t0 end
   lo=math.max(lo,t0);hi=math.min(hi,t1)
   if lo>hi then return false end
  end
 end
 return true
end
-- Exact continuous segment-to-axis-aligned rectangle in horizontal plane.
local function segmentRect(a,b,r)
 if crosses(a,b,r)then return 0 end
 local result=math.min(pointRect(a.X,a.Z,r),pointRect(b.X,b.Z,r))
 for _,x in ipairs({r.MinX,r.MaxX})do for _,z in ipairs({r.MinZ,r.MaxZ})do result=math.min(result,pointSeg(x,z,a,b))end end
 return result
end
local specIds=table.clone(Species.Order);table.insert(specIds,"MIREMAW")
local function sampleSpecimen(tid,water)
 for _,sid in ipairs(specIds)do
  if Catalog.Compatible(sid,"Standard",tid,water)then return {SpeciesId=sid,SizeClass="Standard",Count=1,Quality="Standard"}end
 end
 error("no genuine compatible fixture specimen for "..tid)
end
-- 14 prerequisite-reachable room sets, optional TankC two orientations,
-- Deep fresh/salt choice independently; 36 complete visual state cases.
local states={}
local extra={"ReefWing","RiverGallery","BrineGallery","DeepDome","ApexHall"}
for mask=0,31 do
 local rooms={StarterHall=true};local ids={"StarterHall"}
 for i,rid in ipairs(extra)do if bit32.band(mask,bit32.lshift(1,i-1))~=0 then rooms[rid]=true;table.insert(ids,rid)end end
 local allowed=true
 for rid in pairs(rooms)do local req=Catalog.Rooms[rid].Requires;if req and not rooms[req]then allowed=false end end
 if allowed then
  for _,optional in ipairs({false,true})do
   for _,water in ipairs(if rooms.DeepDome then {"Freshwater","Saltwater"}else {"Freshwater"})do
    table.insert(states,{Rooms=rooms,Names=ids,TankC=optional,DeepWater=water})
   end
  end
 end
end
ck(#states==36,"actual prerequisite combinations")
local report={SourceScope="Offline exact current builder/config/visitor route only. No actual art or Studio import.",PlotSize=arr(W.PlotSize),PlotFloorY=W.PlotFloorY,
 Rooms={},Plots={},ActualStates=#states,RouteCount=0,SegmentCount=0,MinPhysicalHorizontalClearance=math.huge,PhysicalBelowPoint9=0,
 BadgeRouteCrossings=0,BadgeProposedRouteCrossings=0,KnownDecorConflicts={},ProposedRelocation={},ExhibitCompatibility={},CanonicalFullRoutes={}}
local function updateMinimum(map,key,value,route)
 local prior=map[key]
 if not prior or value<prior.Distance then map[key]={Distance=value,Route=route}end
end
local currentDecorMin,newDecorMin,nativeMin={}, {}, {}
local decorNativeCurrent,decorNativeProposed={},{}
local pairMin=math.huge;local pairMinProposed=math.huge;local pairWhere,pairProposedWhere="" ,""
for _,rid in ipairs(W.RoomOrder)do
 local r=W.Rooms[rid];local p=r.Center;local w,d,h=r.Size.X,r.Size.Z,r.Size.Y
 local data={Center=arr(p),NominalSize=arr(r.Size),Footprint={p.X-w/2,p.X+w/2,p.Z-d/2,p.Z+d/2},Doors={},Tanks={},Sockets={}}
 for side,u in pairs(r.Doors)do
  local center
  if side=="Front"then center=V.new(u,0,-d/2)
  elseif side=="Back"then center=V.new(u,0,d/2)
  elseif side=="Left"then center=V.new(-w/2,0,-u)
  else center=V.new(w/2,0,-u)end
  data.Doors[side]={RoomLocalCenter=arr(center),PlotLocalCenter=arr(p+center),ClearWidth=5.6,RecommendedYRange={.1,6.36}}
 end
 for _,s in ipairs(W.DecorationSockets(rid))do data.Sockets[s.Id]={Position=arr(s.Position),Radius=s.MaxRadius}end
 for _,tid in ipairs(r.Tanks)do
  local t=W.Tanks[tid]
  data.Tanks[tid]={Template=t.Template,Position=arr(t.Position),Yaw=t.Yaw,Size=arr(t.Size),FishBoundsDimensions={t.Size.X-.9,t.Size.Y-1.7,t.Size.Z-.8},
    FishBoundsCenterY=(t.Size.Y+1.2)*.5,FishBoundsMinY=1.45,FishBoundsMaxY=t.Size.Y-.25,NativeCollisionSize={t.Size.X+.35,t.Size.Y,t.Size.Z+.30}}
 end
 report.Rooms[rid]=data
end
for _,id in ipairs(keylist(W.PlotCenters))do
 local slot=W.GetPlot(id);report.Plots[id]={Position=arr(slot.Position),Yaw=slot.Yaw,Accent=slot.Accent}
end
local proposed={Decor_ReefWing_04=V.new(-7.5,.12,0),Decor_BrineGallery_03=V.new(7.5,.12,0)}
local proposedLoc={}
local fullCaptured=false
for revision,state in ipairs(states)do
 local full=state.Rooms.ReefWing and state.Rooms.RiverGallery and state.Rooms.BrineGallery and state.Rooms.DeepDome and state.Rooms.ApexHall and state.TankC and state.DeepWater=="Freshwater"
 local tanks={}
 for tid,t in pairs(W.Tanks)do
  if state.Rooms[t.RoomId]and (not t.Optional or state.TankC)then
   local water=if t.SelectableWater then state.DeepWater else t.WaterType
   tanks[tid]={WaterType=water,Specimen=sampleSpecimen(tid,water)}
  end
 end
 for _,id in ipairs(keylist(W.PlotCenters))do
  local slot=W.GetPlot(id);local basis=localCF(slot)
  ck(B.SetPlotState(world,{PlotId=id,Generation=1,Revision=revision,Occupied=true,OwnerUserId=100+slot.Index,
   Name="OFFLINE PLANNING FIXTURE "..id,Rooms=state.Rooms,Tanks=tanks,Decorations={},VisibleVisitorTarget=8,VisitorsPerMin=0}))
  local plot=world.Plots:FindFirstChild(id);local blockers={};local floorTop={}
  -- Offline Lune Instance shim does not auto-expose derived Position
  -- after assigning CFrame. Populate only the same exact existing
  -- marker Position from the actual native-shaped CFrame.
  for _,m in ipairs(plot:GetDescendants())do
   if m:IsA("BasePart")and m:GetAttribute("TT_WorldMarker")==true then
    local pose=m.CFrame;m.Position=pose.Position
    ck((m.CFrame.Position-pose.Position).Magnitude<.00001,"offline marker transform retained")
   end
  end
  local badge=plot:FindFirstChild("PlotBadge")
  local b0,b1=aabb(badge,basis);local badgeRect=rect(b0,b1,"PlotBadge")
  local newBadge={MinX=badgeRect.MinX,MaxX=badgeRect.MaxX,MinZ=badgeRect.MinZ,MaxZ=badgeRect.MaxZ,MinY=7-.52,MaxY=7+.52}
  report.Badge={Current=badgeRect,ProposedCenterY=7,ProposedBottomY=newBadge.MinY,RecommendedAboveAvatarTop=.18+6.2}
  local sockets={}
  for _,p in ipairs(plot:GetDescendants())do
   if p:IsA("BasePart")and p.CanCollide then
    local lo,hi=aabb(p,basis)
    if hi.Y>.19 and lo.Y<6.36 then table.insert(blockers,rect(lo,hi,p.Name..":"..p.Parent.Name))
    elseif hi.Y<=.19 then floorTop[p.Name]=hi.Y end
   end
  end
  for _,rid in ipairs(state.Names)do
   local room=plot.Rooms:FindFirstChild(rid)
   for _,sock in ipairs(W.DecorationSockets(rid))do
    local marker=room.Markers:FindFirstChild(sock.Id);ck(marker~=nil)
    local loc=basis:PointToObjectSpace(marker.Position)
    ck((loc-(W.Rooms[rid].Center+sock.Position)).Magnitude<.001)
    sockets[sock.Id]={Position=loc,Radius=sock.MaxRadius}
    local clear=math.huge
    for _,r in ipairs(blockers)do clear=math.min(clear,pointRect(loc.X,loc.Z,r))end
    updateMinimum(decorNativeCurrent,sock.Id,clear,id)
    local alt=W.Rooms[rid].Center+(proposed[sock.Id]or sock.Position)
    local clear2=math.huge
    for _,r in ipairs(blockers)do clear2=math.min(clear2,pointRect(alt.X,alt.Z,r))end
    updateMinimum(decorNativeProposed,sock.Id,clear2,id)

    if proposed[sock.Id]then
     local alt=W.Rooms[rid].Center+proposed[sock.Id];proposedLoc[sock.Id]=alt
     local clear=math.huge
     for _,r in ipairs(blockers)do clear=math.min(clear,pointRect(alt.X,alt.Z,r))end
     if not report.ProposedRelocation[sock.Id] or clear<report.ProposedRelocation[sock.Id].MinDistanceToNativeSolid then
      report.ProposedRelocation[sock.Id]={RoomLocal=arr(proposed[sock.Id]),PlotLocal=arr(alt),MinDistanceToNativeSolid=clear,Radius=sock.MaxRadius}
     end
    end
   end
  end
  local ids=keylist(sockets)
  for i=1,#ids do for j=i+1,#ids do
   local a,b=ids[i],ids[j];local p,q=sockets[a].Position,sockets[b].Position
   local d=math.sqrt((p.X-q.X)^2+(p.Z-q.Z)^2)
   if d<pairMin then pairMin=d;pairWhere=a.."/"..b end
   p=proposedLoc[a]or p;q=proposedLoc[b]or q
   local d2=math.sqrt((p.X-q.X)^2+(p.Z-q.Z)^2)
   if d2<pairMinProposed then pairMinProposed=d2;pairProposedWhere=a.."/"..b end
  end end
  local targets=VP.OccupiedTanks(plot);local count=0;for _ in pairs(tanks)do count+=1 end;ck(#targets==count)
  for _,target in ipairs(targets)do
   local route=VP.RoutePoints(plot,target);ck(route and #route>=7)
   local pts={};for _,node in ipairs(route)do local localPos=basis:PointToObjectSpace(node.Position);table.insert(pts,localPos);ck(math.abs(localPos.X)<=36.001 and math.abs(localPos.Z)<=41.001,"whole route inside plot")end
   if full and id=="Plot01"then local row={};for _,pos in ipairs(pts)do table.insert(row,arr(pos))end;report.CanonicalFullRoutes[target.TankId]=row end
   local name=id.."/"..target.TankId
   report.RouteCount+=1
   local badgeCross=false;local newBadgeCross=false
   local routeMin=math.huge;local where=""
   for i=1,#pts-1 do
    local a,b=pts[i],pts[i+1];report.SegmentCount+=1
    for _,r in ipairs(blockers)do
     local d=segmentRect(a,b,r)
     if d<routeMin then routeMin=d;where=r.Name end
    end
    if segmentRect(a,b,badgeRect)<.9 and badgeRect.MinY<math.max(a.Y,b.Y)+6.2 and badgeRect.MaxY>math.min(a.Y,b.Y)then badgeCross=true end
    if segmentRect(a,b,newBadge)<.9 and newBadge.MinY<math.max(a.Y,b.Y)+6.2 and newBadge.MaxY>math.min(a.Y,b.Y)then newBadgeCross=true end
    for sock,loc in pairs(sockets)do
     local d=pointSeg(loc.Position.X,loc.Position.Z,a,b);updateMinimum(currentDecorMin,sock,d,name)
     local alt=proposedLoc[sock]or loc.Position
     local dd=pointSeg(alt.X,alt.Z,a,b);updateMinimum(newDecorMin,sock,dd,name)
    end
   end
   if badgeCross then report.BadgeRouteCrossings+=1 end
   if newBadgeCross then report.BadgeProposedRouteCrossings+=1 end
   if routeMin<report.MinPhysicalHorizontalClearance then report.MinPhysicalHorizontalClearance=routeMin;report.MinPhysicalRoute=name;report.MinPhysicalBlocker=where end
   if routeMin<.899 then report.PhysicalBelowPoint9+=1 end
   updateMinimum(nativeMin,target.TankId,routeMin,name)
  end
  if full and id=="Plot01"then
   report.PlotMarkerLocal={}
   for _,m in ipairs(plot.Markers:GetChildren())do if m:IsA("BasePart")then report.PlotMarkerLocal[m.Name]=arr(basis:PointToObjectSpace(m.Position))end end
   report.FloorCollisionTopsLocal=floorTop;fullCaptured=true
  end
 end
end
ck(fullCaptured);ck(report.BadgeRouteCrossings==report.RouteCount,"actual legacy dynamic badge crosses every visitor path")
ck(report.BadgeProposedRouteCrossings==0,"future badge y7.0 above exact visitor swept height")
report.DecorOriginalMin=currentDecorMin;report.DecorProposedMin=newDecorMin
report.DecorNativeCurrent=decorNativeCurrent;report.DecorNativeProposed=decorNativeProposed
report.DecorMinPairCenterDistance=pairMin;report.DecorMinPairWhere=pairWhere;report.DecorMinProposedPairCenterDistance=pairMinProposed;report.DecorMinProposedPairWhere=pairProposedWhere

for sock,info in pairs(currentDecorMin)do if info.Distance<2.05 then report.KnownDecorConflicts[sock]=info end end
for sock,info in pairs(report.ProposedRelocation)do
 info.MinDistanceToActualVisitorRoute=newDecorMin[sock].Distance
 ck(info.MinDistanceToNativeSolid>=info.Radius-.001,"proposed socket inside same room without native solid overlap")
 ck(info.MinDistanceToActualVisitorRoute>=2.05-.001,"proposed socket avoids complete swept visitor route")
end
report.NativeMinByTank=nativeMin
-- The actual approved source meshes and real exhibit Fit/Sample/Contained:
-- this is rigid actual source bbox, not final weighted deform/GLB art.
local exhibitIds=table.clone(specIds)
 if Catalog.Species.ZEBRAANGELFISH then table.insert(exhibitIds,"ZEBRAANGELFISH")end -- compatibility geometry only; no spawn enable
 for tid,tank in pairs(W.Tanks)do
 local dims=V.new(tank.Size.X-.9,tank.Size.Y-1.7,tank.Size.Z-.8)
 for _,water in ipairs(if tank.SelectableWater then {"Freshwater","Saltwater"}else {tank.WaterType})do
  for _,sid in ipairs(exhibitIds)do
   for _,size in ipairs({"Small","Standard","Large"})do
    if Catalog.Compatible(sid,size,tid,water)then
     local row=art.Rows and art.Rows[Species.Get(sid).Model]or art[Species.Get(sid).Model]
     -- Current art manifest returns helper methods; exact expected Size
     -- read below via actual public Get when exposed.
     if not row and art.Get then row=art.Get(Species.Get(sid).Model)end
     ck(row and row.Size,"missing actual approved source art dimensions "..sid)
     local f=ER.Fit(row.Size,dims,sid,size);ck(f~=nil)
     local worst=math.huge
     for i=0,128 do
      local pose=ER.Sample(f,i*.5,0,1,false)
      ck(ER.Contained(f,pose),"actual rigid exhibit fit "..tid.."/"..sid)
      local hx=math.abs(pose.HeadingX)*f.Length*.5+math.abs(pose.HeadingZ)*f.Width*.5
      local hz=math.abs(pose.HeadingZ)*f.Length*.5+math.abs(pose.HeadingX)*f.Width*.5
      worst=math.min(worst,f.HalfX-math.abs(pose.X)-hx,f.HalfZ-math.abs(pose.Z)-hz,f.HalfY-math.abs(pose.Y)-f.Height*.5)
     end
     local ex,ez
     if f.Boss then
      -- Exact maximum projected half-axis of bounded yaw in ±.10.
      local a=math.min(.10,math.atan2(f.Length,f.Width))
      local b=math.min(.10,math.atan2(f.Width,f.Length))
      ex=(f.Length*math.sin(a)+f.Width*math.cos(a))*.5
      ez=(f.Length*math.cos(b)+f.Width*math.sin(b))*.5
     else ex=math.sqrt(f.Length^2+f.Width^2)*.5;ez=ex end
     local continuous=math.min(f.HalfX-f.RadiusX-ex,f.HalfZ-f.RadiusZ-ez,f.HalfY-f.RadiusY-f.Height*.5)
     ck(continuous>=-1e-6,"conservative continuous rigid bbox containment "..tid.."/"..sid)
     table.insert(report.ExhibitCompatibility,{TankId=tid,Water=water,Species=sid,EncounterEnabled=Species.IsEncounterEnabled(sid),SizeClass=size,
      BodyDimensions={f.Length,f.Height,f.Width},Scale=f.Scale,Orbit={f.RadiusX,f.RadiusY,f.RadiusZ},MinRigidSampleMargin=worst,MinContinuousRigidBound=continuous})
    end
   end
  end
 end
end
table.sort(report.ExhibitCompatibility,function(a,b)return a.TankId..a.Water..a.Species..a.SizeClass<b.TankId..b.Water..b.Species..b.SizeClass end)
report.Checks=n
fs.writeFile("ocean_art_work/aquarium_decor/ACTUAL_DECOR_SOCKET_SOURCE_PROOF.json",serde.encode("json",report,true))
print("ACTUAL AQUARIUM LAYOUT UPGRADE STATES",#states,"plots",#keylist(W.PlotCenters),"routes",report.RouteCount,"segments",report.SegmentCount,"checks",n)
print("Continuous physical minimum",report.MinPhysicalHorizontalClearance,report.MinPhysicalRoute,report.MinPhysicalBlocker,"under .9",report.PhysicalBelowPoint9)
print("Badge intersections old",report.BadgeRouteCrossings,"proposed",report.BadgeProposedRouteCrossings)
for k,v in pairs(report.KnownDecorConflicts)do print("Decor current conflict",k,v.Distance,v.Route,"after",newDecorMin[k].Distance)end
for k,v in pairs(report.ProposedRelocation)do print("Proposed relocation",k,v.MinDistanceToNativeSolid,v.MinDistanceToActualVisitorRoute)end
print("Actual exhibit compatible combinations",#report.ExhibitCompatibility)
