-- Actual deployed source CameraMath normalFlight geometry, genuine source
-- actor candidates already admitted. This is a scale exhibit only, never a
-- simulated live player or new native vehicle/capture state.
local fs=require("@lune/fs");local serde=require("@lune/serde");local luau=require("@lune/luau");local rb=require("@lune/roblox");local V,CF=rb.Vector3,rb.CFrame
local W=require("../../../ocean_v12_ambient_integrated/src/overhaul_world/WorldConfig");local function load(p)return luau.load(fs.readFile(p),{environment={Vector3=V,CFrame=CF}})()end
local base="ocean_v12_ambient_integrated/src/submarine/";local C=load(base.."SubmarineConfig.luau");local Math=load(base.."SubmarineCameraMath.luau");local frame=C.getFrame("KRAKEN-04");local d=serde.decode("json",fs.readFile("ocean_art_work/terrain/exports/MajesticSceneCameraRanked.json"));local rows=d.Ranked.Deep_ColossalCrystalCrown;local out={};local n=0
local function arr(v)return {v.X,v.Y,v.Z}end;local function v(p)return V.new(p[1],p[2],p[3])end
for j,q in ipairs(rows)do if j<=12 then
 local actor=v(q.Actor);local target=v(q.Target);local flat=V.new(target.X-actor.X,0,target.Z-actor.Z).Unit;local pose=CF.lookAt(actor,actor+flat);local heading=Math.updateHeading(nil,pose.LookVector,0)
 local half=W.LevelHullExtent(frame);local e=V.new(half.X+.20,half.Y+.20,half.Z+.20);assert(W.CanOccupy(frame,actor,e));local route=q.ExactProposedLocalApproach.Points
 for i=2,#route do assert(W.CanTraverse(frame,v(route[i-1]),v(route[i]),e))end
 for _,zoom in ipairs({28,34,40,46})do for _,pitch in ipairs({6,12,16,22})do for _,yaw in ipairs({0,-12,12,-22,22,-32,32,-42,42})do
  local cp,focus=Math.goal(pose,frame.BodySize,heading,math.rad(yaw),math.rad(pitch),zoom,pose.LookVector*1.1);n+=1
  if W.RegionAt(cp)and W.CanOccupy(frame,cp,V.new(.4,.4,.4))and W.CanTraverse(frame,cp,focus,V.new(.4,.4,.4))then table.insert(out,{CandidateId=q.CandidateId.."_Scale_"..tostring(zoom).."_"..tostring(pitch).."_"..tostring(yaw),Actor=q.Actor,Target=q.Target,Camera=arr(cp),Focus=arr(focus),ActualHorizontalLook=arr(flat),ActualSourceHeadingRad=heading,Zoom=zoom,OrbitPitchDeg=pitch,OrbitYawDeg=yaw,SourceNormalFlightFieldOfViewVertical=67,SourceLocalApproach=q.ExactProposedLocalApproach,SourceActualCameraMathGoal=true,SourceHullOccupancy=true})end
 end end end
end end
fs.writeFile("ocean_art_work/terrain/source/colossal_scale_camera_source_candidates.json",serde.encode("json",{ExactRankedSourcePlacementSHA256=d.WholeArtPlacementSHA256,ActualCanonicalChecks=n,ActualNativeShapedSourceCameraCandidates=out,NativeVerified=false},true));print("ACTUAL SOURCE CAMERA MATH scale candidates",#out,"checked",n)
