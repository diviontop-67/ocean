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
local info=serde.decode("json",fs.readFile("ocean_import_readiness/SeaStackSeamountCandidateGeometry.json"))
local plan=serde.decode("json",fs.readFile("ocean_art_work/terrain/source/terrain_plan.json"))
local g=G.new();local view=P.new(W,g);local canonical=P.ValidateCanonical(W,g,C.Frames)
local function vec(x)return V.new(table.unpack(x))end
local function arr(p)return {p.X,p.Y,p.Z}end
local function broad(lo,hi,b)return lo.X<=b[4]+.012 and hi.X>=b[1]-.012 and lo.Y<=b[5]+.012 and hi.Y>=b[2]-.012 and lo.Z<=b[6]+.012 and hi.Z>=b[3]-.012 end
local result={SourceOnly=true,NativeVerified=false,CanonicalChecks=canonical.Checks,CanonicalFailures=canonical.Failures,Candidates={},Routes={},Spawns={},FullBoss={Center=arr(W.MiremawArena.Center),Half=arr(W.MiremawArena.HalfExtents)}}
for _,q in ipairs(info.Candidates)do
 local lo,hi=vec(q.WorldOBBBroadAABB[1]),vec(q.WorldOBBBroadAABB[2]);local cf=CF.new(vec(q.Position))*CF.Angles(0,math.rad(q.YawDeg),0)
 local m0,m1=vec(q.LocalBounds[1]),vec(q.LocalBounds[2]);local minFloor,maxFloor=math.huge,-math.huge;local floorChecks=0;local failures={}
 for i=0,math.ceil((m1.X-m0.X)/.85)do
  for j=0,math.ceil((m1.Z-m0.Z)/.85)do
   local x=m0.X+(m1.X-m0.X)*i/math.ceil((m1.X-m0.X)/.85)
   local z=m0.Z+(m1.Z-m0.Z)*j/math.ceil((m1.Z-m0.Z)/.85)
   local p=cf:PointToWorldSpace(V.new(x,0,z));local zone=W.ZoneFootprintAt(p)
   local y=W.FloorAt(p);floorChecks+=1
   if not zone or zone.Id~=q.Zone or not y then failures[#failures+1]=arr(p) else minFloor=math.min(minFloor,y);maxFloor=math.max(maxFloor,y)end
  end
 end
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
local old=serde.decode("json",fs.readFile("ocean_import_readiness/FinalFoliageCompositionIndependentSourceValidation.json"))
local witnesses={};for _,q in ipairs(old.CaptureChecks)do witnesses[q.Id]=q.ClearApproach end
for _,site in ipairs(W.GetEncounterSpawnSites(true))do
 local w=witnesses[site.Id];local ok,why=view.IsSpawnSiteSafe(site)
 local q={Id=site.Id,Position=arr(site.Position),SafeRadius=site.SafeRadius,ActualStage1Safe=ok,Reason=why}
 if w then local frame=C.Frames[w.Frame];q.Witness={Frame=w.Frame,Position=w.Position,Half=arr(W.LevelHullExtent(frame,.20)),ActualSourceApproach=true}end
 result.Spawns[#result.Spawns+1]=q
end
g:Destroy()
fs.writeFile("ocean_import_readiness/SeaStackSeamountActualCanonicalAndConvexProbe.json",serde.encode("json",result,true))
print("exact canonical",canonical.Checks,#canonical.Failures,"route edges",#result.Routes,"spawns",#result.Spawns)
