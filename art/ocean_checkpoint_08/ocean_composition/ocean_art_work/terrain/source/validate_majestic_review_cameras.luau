local W=require("../../../ocean_v12_ambient_integrated/src/overhaul_world/WorldConfig")
local rb=require("@lune/roblox");local luau=require("@lune/luau")
local C=luau.load(require("@lune/fs").readFile("ocean_v12_ambient_integrated/src/submarine/SubmarineConfig.luau"),{environment={Vector3=rb.Vector3}})()
local fs=require("@lune/fs");local serde=require("@lune/serde");local P="ocean_art_work/terrain/source/";local d=serde.decode("json",fs.readFile(P.."majestic_review_camera_candidates.json"));local keys={GUPPY="GUPPY-01",MANTA="MANTA-02",TORTOISE="TORTOISE-03",KRAKEN="KRAKEN-04"};local out={};local n=0;local fails=0
local function v(t)return{X=t[1],Y=t[2],Z=t[3]}end
for _,q in ipairs(d.Candidates)do local key=C.getFrame(keys[q.Frame]);local h=W.LevelHullExtent(key);local e={X=h.X+.20,Y=h.Y+.20,Z=h.Z+.20};local ok=W.CanOccupy(key,v(q.Actor),e)==true and W.RegionAt(v(q.Camera))~=nil;local path=q.ExactProposedLocalApproach.Points
 if ok then for i=1,#path do n+=1;if not W.CanOccupy(key,v(path[i]),e)then ok=false;break end;if i>1 then n+=1;if not W.CanTraverse(key,v(path[i-1]),v(path[i]),e)then ok=false;break end end end end
 if ok then q.ActualCanonicalActorAndLocalApproach=true;table.insert(out,q)else fails+=1 end
end
fs.writeFile(P.."majestic_review_camera_source_admitted.json",serde.encode("json",{PlacementSHA256=d.PlacementSHA256,Checks=n,Rejected=fails,Admitted=out,NativeVerified=false},true));print("MAJESTIC actual source camera candidates",#out,"rejected",fails,"checks",n)
