local rb=require('@lune/roblox');local V=rb.Vector3;Vector3=V;CFrame=rb.CFrame
local W=require('../src/overhaul_world/WorldConfig')
local C=require('../src/submarine/SubmarineConfig')
local G=require('../src/overhaul_world/TerrainConvexRules')
local P=require('../src/overhaul_world/TerrainPlacementValidator')
local Map=require('../src/overhaul_ui/OverhaulUIMapRules')
local g=G.new();local view=P.new(W,g);local n=0
local function ck(x,msg)n+=1;assert(x,msg)end
ck(view~=W and view.TerrainCandidate==true and rawget(W,"TerrainCandidate")==nil,'No live global WorldConfig mutation')
ck(view.FloorAt==W.FloorAt and view.RegionAt==W.RegionAt and view.ZoneAt==W.ZoneAt,'Same canonical waterline/bed/membership')
local p=V.new(287,-36,236);local frame=C.Frames['KRAKEN-04'];local ok,why=W.CanOccupy(frame,p,V.new(1,1,1));ck(ok,tostring(why))
local hit,id=view.CanOccupy(frame,p,V.new(1,1,1));ck(not hit and id:find('TerrainFormation:',1,true)==1,'Prospective authority rejects actual rock')
ck(W.CanOccupy(frame,p,V.new(1,1,1))==true,'Old source remains unchanged pending native')
local sw,why2=view.WaterSegment(p,p,0,0,'StormglassBasin','Rootmaze');ck(not sw and why2:find('TerrainFormation:',1,true)==1,'Creature/sonar/lure source occupancy agrees')
local a,b=V.new(287,-10,205),V.new(287,-10,267);ck(view.CanTraverse(frame,a,b,frame.BodySize*.5),'Real shallow passage above formations')
local deepA,deepB=V.new(287,-36,205),V.new(287,-36,267)
if W.CanTraverse(frame,deepA,deepB,V.new(1,1,1))then ck(not view.CanTraverse(frame,deepA,deepB,V.new(1,1,1)),'Real whole path obstacle')end
local oldNo,oldWhy=W.CanOccupy('GUPPY-01',W.MiremawAnchor);local newNo,newWhy=view.CanOccupy('GUPPY-01',W.MiremawAnchor);ck(not oldNo and not newNo and oldWhy==newWhy,'Pressure certificate unchanged')
local state={Frame=frame,FrameId=frame.Id,WorldSessionId='qa',Phase='Flight'}
if Map.ValidateWaypoint(W,state,p)then ck(not Map.ValidateWaypoint(view,state,p),'Actual chart validation uses same prospective authority, no live activation')end
-- Observe the actual private Stage-1 verifier's three conservative
-- source witness calls, with the real geometry backend unchanged.
local proved={};local proxy={}
function proxy:IntersectsBox(pos,extent)
 if pos==W.DeepSurveyPoint then proved.Deep=extent==W.LevelHullExtent(C.Frames["GUPPY-01"]) end
 if pos==W.SaltSurveyPoint then proved.Salt=extent==W.LevelHullExtent(C.Frames["MANTA-02"]) end
 return g:IntersectsBox(pos,extent)
end
function proxy:IntersectsSweep(from,to,extent)
 if from==V.new(235,-14,-127)and to==V.new(235,-14,-165)then proved.Gate=extent==W.LevelHullExtent(C.Frames["KRAKEN-04"])end
 return g:IntersectsSweep(from,to,extent)
end
local result=P.ValidateCanonical(W,proxy,C.Frames)
ck(proved.Deep and proved.Salt and proved.Gate,"Every canonical survey/gate witness uses the same conservative horizontal-yaw source proof")
for _,f in ipairs(result.Failures)do print('CANDIDATE BLOCKER',f.Id,f.Reason)end
print('Terrain prospective actual canonical checks',result.Checks,'failures',#result.Failures,'artist route edges',result.ProtectedRouteEdges,'event loops',#result.EventRoutes)
ck(result.Passed and not result.Admitted and result.NativeParityRequired and #result.EventRoutes==9,'Source candidacy actual spawn/berth/gate/survey/boss/reserved routes + local event loops; native still required')
for _,r in ipairs(result.EventRoutes)do ck(r.Accessible and r.Depth<0,r.Id)end
-- Stale or unavailable exact geometry cannot silently allow new prospective
-- map/creature physics; legacy actual config still usable while disarmed.
local broken=P.new(W,{IntersectsBox=function()return nil end,IntersectsSweep=function()return nil end})
local denied,reason=broken.CanOccupy(frame,a);ck(not denied and reason=='TerrainGeometryUnavailable','fail closed stage if incomplete')
ck(W.CanOccupy(frame,a),'No old source side effect')
g:Destroy();print('PASS terrain prospective placement',n)
