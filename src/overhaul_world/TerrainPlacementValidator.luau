--!nonstrict
-- Prospective shared authority view. It wraps the actual unchanged canonical
-- WorldConfig; NO caller installs it into a live game. All old bounds, gate,
-- physical floor, region, pressure and frame certifications run first. Only
-- then check exact proposed terrain solid. Future native admission must use
-- this same view for movement/path/creature/sonar, or keep stage disarmed.
local V=Vector3 or require("@lune/roblox").Vector3
local Placement={}
local function finite(x)return type(x)=="number"and x==x and math.abs(x)<math.huge end
local function half(h)
 if h==nil then return V.zero end
 if finite(h)and h>=0 then return V.new(h,h,h)end
 local ok,x,y,z=pcall(function()return h.X,h.Y,h.Z end)
 if ok and finite(x)and finite(y)and finite(z)and x>=0 and y>=0 and z>=0 then return V.new(x,y,z)end
 return nil
end
function Placement.new(world,geometry)
 assert(type(world)=="table"and type(geometry)=="table"and type(geometry.IntersectsBox)=="function"and type(geometry.IntersectsSweep)=="function","ExactTerrainCandidateRequired")
 local view=setmetatable({TerrainCandidate=true},{__index=world})
 local function boxResult(p,h,oldReason)
  if not h then return false,"InvalidExtent"end
  local hit,id=geometry:IntersectsBox(p,h)
  if hit==nil then return false,"TerrainGeometryUnavailable"end
  if hit then return false,"TerrainFormation:"..id end
  return true,oldReason
 end
 local function sweepResult(a,b,h,oldReason)
  if not h then return false,"InvalidExtent"end
  local hit,id=geometry:IntersectsSweep(a,b,h)
  if hit==nil then return false,"TerrainGeometryUnavailable"end
  if hit then return false,"TerrainFormation:"..id end
  return true,oldReason
 end
 function view.CanOccupy(frame,p,h)
  local ok,reason=world.CanOccupy(frame,p,h);if not ok then return false,reason end
  return boxResult(p,half(h),reason)
 end
 function view.CanTraverse(frame,a,b,h)
  local ok,reason=world.CanTraverse(frame,a,b,h);if not ok then return false,reason end
  return sweepResult(a,b,half(h),reason)
 end
 function view.WaterSegment(a,b,r,h,region,zone)
  local ok,reason=world.WaterSegment(a,b,r,h,region,zone);if not ok then return false,reason end
  r=if r==nil then 0 else r;h=if h==nil then r else h
  return sweepResult(a,b,V.new(r,h,r),reason)
 end
 function view.IsSpawnSiteSafe(site,r)
  local ok,reason=world.IsSpawnSiteSafe(site,r);if not ok then return false,reason end
  local radius=tonumber(r)or site.SafeRadius or 0
  return boxResult(site.Position,V.new(radius,radius,radius),reason)
 end
 -- RegionAt/ZoneAt remain geometric water membership, consistent with
 -- current legacy props. Point membership does not prove occupancy/LOS.
 -- Never change region boundaries or encode a cosmetic rock as navigable floor.
 return view
end
-- Actual canonical and authored route prerequisites. These checks are a
-- source admission preview, never native collision/visual readiness.
-- The fixed routes below are the artist-authored reserved corridors, not
-- an alternative runtime navigation path or forced movement.
local routes={
 {"East expedition descent",{{220,36},{205,62},{222,130},{251,210},{246,270},{279.61,333.23},{279.61,385},{306,460}}},
 {"West expedition descent",{{-145,126},{-170,200},{-190,260},{-210,325},{-225,430},{-245,515}}},
 {"Southern central descent",{{0,135},{0,220},{20,292},{12,390},{32,490},{60,550}}},
 {"Southeast coast cruise",{{258,15},{320,60},{390,100},{455,150},{512,205}}},
 {"North gate transit",{{235,-96},{235,-126},{235,-145},{235,-164},{235,-205},{265,-222}}},
 {"Salt center circulation",{{235,-205},{265,-222},{275,-265},{285,-306},{285,-333}}},
}
function Placement.ValidateCanonical(world,geometry,frames)
 local view=Placement.new(world,geometry);local result={Checks=0,Failures={},EventRoutes={},ProtectedRouteEdges=0,NativeParityRequired=true,Admitted=false}
 local function check(id,ok,reason)result.Checks+=1;if not ok then result.Failures[#result.Failures+1]={Id=id,Reason=tostring(reason or "Blocked")}end end
 local function geometryClear(id,p,h)
  local hit,why=geometry:IntersectsBox(p,h);check(id,hit==false,why)
 end
 for _,site in ipairs(world.SpawnSites)do check("Spawn:"..site.Id,view.IsSpawnSiteSafe(site))end
 for plotId,slot in pairs(world.PlotCenters)do
  local fresh=world.Launches[plotId];local salt=world.SaltLaunches[plotId]
  for _,fid in ipairs({"GUPPY-01","TORTOISE-03","KRAKEN-04"})do
   local f=frames[fid];local h=world.LevelHullExtent(f);check("FreshBerth:"..slot.Id..":"..fid,view.CanOccupy(f,fresh.Position,h))
  end
  for _,fid in ipairs({"MANTA-02","KRAKEN-04"})do
   local f=frames[fid];local h=world.LevelHullExtent(f);check("SaltBerth:"..slot.Id..":"..fid,view.CanOccupy(f,salt.Position,h))
  end
 end
 local guppy,manta,kraken=frames["GUPPY-01"],frames["MANTA-02"],frames["KRAKEN-04"]
 -- This private source proof must cover arbitrary horizontal yaw at
 -- surveyed stops and the gate as at the other canonical berth/route
 -- witnesses. This is a conservative acceptance proof only, not a change
 -- to the live orientation-aware movement or native collision envelope.
 check("DeepSurvey",view.CanOccupy(guppy,world.DeepSurveyPoint,world.LevelHullExtent(guppy)))
 check("SaltSurvey",view.CanOccupy(manta,world.SaltSurveyPoint,world.LevelHullExtent(manta)))
 check("GateWholeKraken",view.CanTraverse(kraken,V.new(235,-14,-127),V.new(235,-14,-165),world.LevelHullExtent(kraken)))
 local arena=world.MiremawArena;geometryClear("BossFullArena",arena.Center,arena.HalfExtents)
 -- Shallow full-size hull protected routes in the artist plan. These are
 -- geometry-only reservation proofs: the true gate route/cert checks above
 -- separately test actual WorldConfig. No fake assertion that a straight
 -- segment hugging the region boundary is always a legal voyage.
 local widest=world.LevelHullExtent(kraken)
 for _,route in ipairs(routes)do for i=2,#route[2]do
  local a,b=route[2][i-1],route[2][i];local hit,why=geometry:IntersectsSweep(V.new(a[1],-10,a[2]),V.new(b[1],-10,b[2]),widest)
  check("ReservedRoute:"..route[1]..":"..i,hit==false,why);result.ProtectedRouteEdges+=1
 end end
 -- All event centers must retain actual reachability and one complete
 -- traversable shallow/depth-legal loop inside the actual signed event
 -- interval. The disk need not be rock-free; weather flows around terrain.
 local eventKinds={"Stormfront","Whirlpool","SiltBloom"}
 for _,kind in ipairs(eventKinds)do for i,site in ipairs(world.EventSites[kind])do
  local frame=if site.W=="Saltwater"then manta else guppy;local id=kind..":"..i
  check("EventPoint:"..id,view.CanOccupy(frame,site.C))
  local h=world.LevelHullExtent(frame);local found=nil
  for _,depth in ipairs({site.C.Y,-10,-16})do
   -- A real actor's center must be in actual event depth/radius. Sample a
   -- 6x6 rectangular loop entirely inside known event disk, both current
   -- terrain and original physical floor/cert limits. Native current
   -- dynamics are separate tests, not proved by this local geometry loop.
   if depth>=-52 and depth<=-3 and math.sqrt(18)<site.R then
    local c=site.C;local path={V.new(c.X-3,depth,c.Z-3),V.new(c.X+3,depth,c.Z-3),V.new(c.X+3,depth,c.Z+3),V.new(c.X-3,depth,c.Z+3)};local safe=true
    for j=1,#path do if not view.CanTraverse(frame,path[j],path[j%4+1],h)then safe=false;break end end
    if safe then found=depth;break end
   end
  end
  result.EventRoutes[#result.EventRoutes+1]={Id=id,Depth=found,Accessible=found~=nil}
  check("EventLoop:"..id,found~=nil,"NoCertifiedLocalEventLoop")
 end end
 result.Passed=#result.Failures==0;return result
end
return Placement
