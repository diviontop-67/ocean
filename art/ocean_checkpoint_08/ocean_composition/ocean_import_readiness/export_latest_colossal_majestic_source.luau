-- Read-only actual source and Stage1 quantized convex components in each
-- candidate's conservative broad AABB. No live source/placement edit.
local fs=require("@lune/fs");local serde=require("@lune/serde");local rb=require("@lune/roblox")
local V,CF=rb.Vector3,rb.CFrame;Vector3,CFrame=V,CF
local W=require("../ocean_v12_ambient_integrated/src/overhaul_world/WorldConfig")
local C=require("../ocean_v12_ambient_integrated/src/submarine/SubmarineConfig")
local Capture=require("../ocean_v12_ambient_integrated/src/subcapture/CaptureRules")
local G=require("../ocean_v12_ambient_integrated/src/overhaul_world/TerrainConvexRules")
local P=require("../ocean_v12_ambient_integrated/src/overhaul_world/TerrainPlacementValidator")
local I=require("../ocean_v12_ambient_integrated/src/overhaul_world/TerrainGeometryIndex")
local info=serde.decode("json",fs.readFile("ocean_import_readiness/LatestColossalMajesticActualGeometry.json"))
local plan=serde.decode("json",fs.readFile("ocean_art_work/terrain/source/terrain_plan.json"))
local g=G.new();local view=P.new(W,g);local canonical=P.ValidateCanonical(W,g,C.Frames)
local function vec(x)return V.new(table.unpack(x))end
local function arr(p)return {p.X,p.Y,p.Z}end
local function broad(lo,hi,b)return lo.X<=b[4]+.012 and hi.X>=b[1]-.012 and lo.Y<=b[5]+.012 and hi.Y>=b[2]-.012 and lo.Z<=b[6]+.012 and hi.Z>=b[3]-.012 end
local result={SourceOnly=true,NativeVerified=false,ExactWholePlanSHA256=info.ExactWholePlanSHA256,CanonicalChecks=canonical.Checks,CanonicalFailures=canonical.Failures,Candidates={},Routes={},Spawns={},Events={},Schools={},WorldSourceFrameHalf={},FullBoss={Center=arr(W.MiremawArena.Center),Half=arr(W.MiremawArena.HalfExtents)}}
for _,q in ipairs(info.Placements)do
 local lo,hi=vec(q.WorldOBBBroadAABB[1]),vec(q.WorldOBBBroadAABB[2]);local cf=CF.new(vec(q.Position))*CF.Angles(0,math.rad(q.YawDeg),0)
 local m0,m1=vec(q.LocalBounds[1]),vec(q.LocalBounds[2]);local minFloor,maxFloor=math.huge,-math.huge;local floorChecks=0;local failures={}
 local function sample(x,z)
  local p=cf:PointToWorldSpace(V.new(x,0,z));local zone=W.ZoneFootprintAt(p)
  local y=W.FloorAt(p);floorChecks+=1
  if not zone or zone.Id~=q.Zone or not y then failures[#failures+1]=arr(p) else minFloor=math.min(minFloor,y);maxFloor=math.max(maxFloor,y)end
 end
 local function inside(x,z)
  local poly=q.LocalHorizontalHull
  for i=1,#poly do local a,b=poly[i],poly[i%#poly+1];if (b[1]-a[1])*(z-a[2])-(b[2]-a[2])*(x-a[1]) < -1e-6 then return false end end
  return true
 end
 for i=0,math.ceil((m1.X-m0.X)/.85)do
  for j=0,math.ceil((m1.Z-m0.Z)/.85)do
   local x=m0.X+(m1.X-m0.X)*i/math.ceil((m1.X-m0.X)/.85)
   local z=m0.Z+(m1.Z-m0.Z)*j/math.ceil((m1.Z-m0.Z)/.85)
   if inside(x,z)then sample(x,z)end
  end
 end
 for _,v in ipairs(q.LocalHorizontalHull)do sample(v[1],v[2])end
 local comps={};for fid,m in pairs(I.FormationIndex)do if broad(lo,hi,m[3])then
  local rs=assert(g:ComponentsFor(fid));for _,c in ipairs(rs)do if broad(lo,hi,c[3])then
   local b=assert(g:_buffer(c));local pts={};for i=0,buffer.len(b)-6,6 do
    pts[#pts+1]={m[2][1]+buffer.readi16(b,i)/I.Quantization,m[2][2]+buffer.readi16(b,i+2)/I.Quantization,m[2][3]+buffer.readi16(b,i+4)/I.Quantization}
   end
   comps[#comps+1]={Formation=fid,Component=c[1],Vertices=pts}
  end end
 end end
 table.sort(comps,function(a,b)return a.Component<b.Component end)
 result.Candidates[#result.Candidates+1]={Id=q.Id,GeometryFloorChecks=floorChecks,FloorMembershipFailures=failures,MinimumFloor=minFloor,MaximumFloor=maxFloor,ActualFloorAtOrigin=W.FloorAt(vec(q.Position)),Stage1QuantizedNearComponents=comps}
 print(q.Id,"floor checks",floorChecks,#failures,minFloor,maxFloor,"terrain convex broadphase",#comps)
end
local function route(id,frame,pts,geo)
 for j=2,#pts do local a,b=pts[j-1],pts[j];local h=W.LevelHullExtent(frame,.20)
  local ok,why=view.CanTraverse(frame,a,b,h)
  result.Routes[#result.Routes+1]={Id=id,Edge=j-1,From=arr(a),To=arr(b),Half=arr(h),ActualStage1Legal=ok,Reason=why,GeometryOnly=geo==true}
 end
end
local kraken=C.Frames["KRAKEN-04"]
for _,cor in ipairs(plan.ProtectedCorridors)do local pts={};for _,p in ipairs(cor.Points)do pts[#pts+1]=V.new(p[1],-10,p[2])end;route("ArtistReserved:"..cor.Name,kraken,pts,true)end
for id in pairs(W.PlotCenters)do for _,salt in ipairs({false,true})do local start=(if salt then W.SaltLaunches else W.Launches)[id].Position
 local frames=if salt then {"MANTA-02","KRAKEN-04"}else {"GUPPY-01","TORTOISE-03","KRAKEN-04"}
 for _,fid in ipairs(frames)do local pts=if salt then {start,V.new(285,-14,-245),V.new(285,-20,-270)}else {start,V.new(245,-10,75),V.new(245,-14,95)}
  route("ExistingDock:"..id..":"..fid..(if salt then ":Salt"else":Fresh"),C.Frames[fid],pts,false)
 end
end end
route("ExistingKRAKENGate",kraken,{V.new(235,-14,-127),V.new(235,-14,-165)},false)
route("ExistingRootmaze",C.Frames["TORTOISE-03"],{V.new(245,-14,95),V.new(355,-18,95),V.new(420,-28,115)},false)
route("ExistingDeepGrottoApproach",kraken,{V.new(420,-28,115),V.new(445,-31,170),W.MiremawAnchor+V.new(0,30,0),W.MiremawAnchor},false)
-- Exact current ordinary and optional Zebra certified actor poses, not a
-- fabricated historical witness. Keep a bounded set of viable approaches for
-- each validated existing spawn so final source blockers may reroute.
for _,site in ipairs(W.GetEncounterSpawnSites(true))do
 local ok,why=view.IsSpawnSiteSafe(site)
 local q={Id=site.Id,Position=arr(site.Position),SafeRadius=site.SafeRadius,ActualStage1Safe=ok,Reason=why,Witnesses={}}
 local p=site.Position;local region=W.RegionAt(p);local frames=if region.WaterType=="Saltwater"then {"MANTA-02","KRAKEN-04"}else {"GUPPY-01","TORTOISE-03","KRAKEN-04"}
 for _,id in ipairs(frames)do
  local frame=C.Frames[id];local d=Capture.Device(id);local ext=W.LevelHullExtent(frame,.20)
  for i=0,15 do
   for _,r in ipairs({d.Reach-.25,(d.MinForward+d.Reach)*.5})do
    local ang=i*math.pi/8;local pos=p+V.new(math.cos(ang)*r,0,math.sin(ang)*r)
    local pose=CF.lookAt(pos,p);local localAim=pose:PointToObjectSpace(p)
    if Capture.ValidateAim(id,localAim) and view.CanOccupy(frame,pos,ext) and view.WaterSegment(pos,p,0,0,region.Id) then
     q.Witnesses[#q.Witnesses+1]={Frame=id,Position=arr(pos),Half=arr(ext),Reach=r}
    end
   end
  end
  if #q.Witnesses>=8 then break end
 end
 result.Spawns[#result.Spawns+1]=q
end
-- Current authoritative event location and genuinely traversable local loops.
for _,kind in ipairs({"Stormfront","Whirlpool","SiltBloom"})do for i,site in ipairs(W.EventSites[kind])do
 local id=kind..":"..i;local frame=if site.W=="Saltwater"then C.Frames["MANTA-02"]else C.Frames["GUPPY-01"]
 local h=W.LevelHullExtent(frame,.20);local ok,why=view.CanOccupy(frame,site.C,h)
 local q={Id=id,Center=arr(site.C),Half=arr(h),ActualStage1Center=ok,CenterReason=why,Radius=site.R,Loops={}}
 for _,depth in ipairs({site.C.Y,-10,-16})do
  if depth>=-52 and depth<=-3 and math.sqrt(18)<site.R then
   local c=site.C;local path={V.new(c.X-3,depth,c.Z-3),V.new(c.X+3,depth,c.Z-3),V.new(c.X+3,depth,c.Z+3),V.new(c.X-3,depth,c.Z+3)};local safe=true
   for j=1,#path do if not view.CanTraverse(frame,path[j],path[j%4+1],h)then safe=false;break end end
   if safe then local a={};for _,v in ipairs(path)do a[#a+1]=arr(v)end;q.Loops[#q.Loops+1]=a end
  end
 end
 result.Events[#result.Events+1]=q
end end
-- Exact named school volumes, independently checked against Stage1 actual
-- quantized convex geometry. Existing conflicts need matching future art
-- edition suppression, never change current live groups.
for _,s in ipairs(info.Schools)do
 local lo=V.new(s.Home[1]-s.Half[1],s.MinY,s.Home[3]-s.Half[3]);local hi=V.new(s.Home[1]+s.Half[1],s.MaxY,s.Home[3]+s.Half[3]);local pad=V.new(G.Padding,G.Padding,G.Padding);local a,b=lo-pad,hi+pad;local hits={}
 for fid,m in pairs(I.FormationIndex)do if broad(a,b,m[3])then
  for _,c in ipairs(assert(g:ComponentsFor(fid)))do if broad(a,b,c[3])then
   local hit,why=g:_intersect(c,m,(a+b)*.5,(b-a)*.5,V.zero);assert(hit~=nil,tostring(why));if hit then hits[#hits+1]=fid;break end
  end end
 end end
 table.sort(hits);result.Schools[#result.Schools+1]={Id=s.Id,Low=arr(lo),High=arr(hi),TerrainHits=hits}
end
-- Export true current old physical/decorative habitat footprints. The report
-- separately certifies source author reserved points and 3D actor volumes.
result.Habitats={};for _,s in ipairs(W.HabitatSites or {})do
 result.Habitats[#result.Habitats+1]={Id=s.Id,Position=arr(s.Position),Radius=s.Radius,Scale=s.Scale,Template=s.Template,Decorative=s.Decorative==true}
end
for id,f in pairs(C.Frames)do result.WorldSourceFrameHalf[id]=arr(W.LevelHullExtent(f,.20))end
g:Destroy()
fs.writeFile("ocean_import_readiness/LatestColossalMajesticActualCanonicalAndConvexProbe.json",serde.encode("json",result,true))
print("exact canonical",canonical.Checks,#canonical.Failures,"route edges",#result.Routes,"spawns",#result.Spawns,"events",#result.Events,"schools",#result.Schools)
