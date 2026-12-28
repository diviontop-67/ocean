-- Actual source-only selected view local approach/actor/camera; no live edits.
local fs=require('@lune/fs');local serde=require('@lune/serde');local rb=require('@lune/roblox');local V=rb.Vector3;Vector3,CFrame=V,rb.CFrame
local W=require('../ocean_v12_ambient_integrated/src/overhaul_world/WorldConfig');local C=require('../ocean_v12_ambient_integrated/src/submarine/SubmarineConfig');local G=require('../ocean_v12_ambient_integrated/src/overhaul_world/TerrainConvexRules');local P=require('../ocean_v12_ambient_integrated/src/overhaul_world/TerrainPlacementValidator');local g=G.new();local w=P.new(W,g)
local vv=serde.decode('json',fs.readFile('ocean_art_work/terrain/source/majestic_review_views_final_candidate.json'))
local map={GUPPY='GUPPY-01',MANTA='MANTA-02',TORTOISE='TORTOISE-03',KRAKEN='KRAKEN-04'};local function v(a)return V.new(table.unpack(a))end;local function arr(a)return{a.X,a.Y,a.Z}end
local result={SourceOnly=true,NativeVerified=false,ExactWholePlanSHA256=vv.WholeArtPlacementSHA256,Views={}}
for _,q in ipairs(vv.Views)do
 local frame=assert(C.Frames[map[q.Frame]]);local h=W.LevelHullExtent(frame,.20);local a,cam=v(q.Actor),v(q.Camera);local region=W.RegionAt(a);local ok,why=w.CanOccupy(frame,a,h);local cameraOk,cameraWhy=w.WaterSegment(a,cam,0,0,region.Id)
 local path=q.ActualSourceLocalApproach;local p={View=q.Name,Id=q.CandidateId,Frame=map[q.Frame],Actor=q.Actor,Camera=q.Camera,Target=q.Target,Half=arr(h),ActorLegal=ok,ActorReason=why,CameraWaterSegmentLegal=cameraOk,CameraReason=cameraWhy,Edges={}}
 assert(path and path.Points and #path.Points>=2,'No declared actual approach:'..q.Name);assert((v(path.Points[#path.Points])-a).Magnitude<.002)
 for i=2,#path.Points do local aa,bb=v(path.Points[i-1]),v(path.Points[i]);local yes,r=w.CanTraverse(frame,aa,bb,h);p.Edges[#p.Edges+1]={From=arr(aa),To=arr(bb),Stage1Legal=yes,Reason=r}end
 result.Views[#result.Views+1]=p;print(q.Name,ok,#p.Edges,'camera',cameraOk,cameraWhy)
end
g:Destroy();fs.writeFile('ocean_import_readiness/LatestColossalMajesticSelectedViewCanonical.json',serde.encode('json',result,true))
