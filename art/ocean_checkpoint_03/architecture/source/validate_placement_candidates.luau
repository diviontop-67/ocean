-- Independent source geometry verification: bounding disk covers every
-- actual variant; no runtime site/physics/map changes.
local W=require("../../../ocean_v12_radial_candidate/src/overhaul_world/WorldConfig")
local fs=require("@lune/fs");local serde=require("@lune/serde")
local root="ocean_art_work/undersea_architecture/"
local art=serde.decode("json",fs.readFile(root.."architecture_placement_candidates.json"))
local terrain=serde.decode("json",fs.readFile("ocean_art_work/terrain/source/terrain_plan.json"))
local n=0;local function ck(x,m)n+=1;assert(x,m)end
local function v(x,y,z)return {X=x,Y=y,Z=z}end
local function dist(x,z,a,b)return math.sqrt((x-a)^2+(z-b)^2)end
local function segment(x,z,a,b)
 local dx,dz=b[1]-a[1],b[2]-a[2];local t=math.clamp(((x-a[1])*dx+(z-a[2])*dz)/(dx*dx+dz*dz),0,1);return dist(x,z,a[1]+t*dx,a[2]+t*dz)
end
local fish={};for _,s in ipairs(W.SpawnSites)do fish[s.Id]=true end
-- Same six current optional client jelly sites, exact source-certified
-- full swept envelopes, not new fish/capture/sonar entities.
local jelly={{Name="JellyReefWest",X=205,Y=-18,Z=-263,Radius=10.5},{Name="JellyReefSouth",X=249,Y=-22,Z=-288,Radius=10.5},{Name="JellyReefMiddle",X=304,Y=-20,Z=-271,Radius=10.5},{Name="JellyReefEast",X=368,Y=-18,Z=-308,Radius=10.5},{Name="JellyReefNorth",X=266,Y=-19,Z=-210,Radius=10.5},{Name="JellyReefChannel",X=350,Y=-19,Z=-230,Radius=10.5}}
local out={}
for i,s in ipairs(art.Placements)do
 local x,y,z=table.unpack(s.Position);local r=s.ProposedConservativeReserveRadius;local h=s.MaximumActualVisualHeight;local p=v(x,y,z)
 ck(math.abs(W.FloorAt(p)+.04-y)<.002,s.Key.." floor")
 ck(W.ZoneContainsDisk(s.ZoneId,p,r),s.Key.." full disk habitat")
 local region=W.RegionFootprintAt(p);ck(region~=nil and W.RegionContainsDisk(region,p,r),s.Key.." full disk water")
 local maxFloor=W.MaxFloorInDisk(p,r);ck(math.abs(maxFloor-(y-.04))<.002,s.Key.." exact level floor maximum")
 for j=0,127 do local a=j*math.pi/64;local q=v(x+r*math.cos(a),y,z+r*math.sin(a));ck(not W.IsLand(q)and math.abs(W.FloorAt(q)-(y-.04))<.002,s.Key.." full radial boundary floor")end
 local vertical={};local function protected(q)
  if dist(x,z,q.X,q.Z)>=r+q.Radius-.002 then return end
  local allowed=s.VerticalLayerPreviewOnly and (fish[q.Name]or q.Name:match("^JellyReef"))and y+h+2<q.Y-10.5
  ck(allowed,s.Key.." protected point "..q.Name);vertical[#vertical+1]=q.Name
 end
 for _,q in ipairs(terrain.ProtectedPoints)do protected(q)end
 for _,q in ipairs(jelly)do protected(q)end
 for _,route in ipairs(terrain.ProtectedCorridors)do for j=2,#route.Points do ck(segment(x,z,route.Points[j-1],route.Points[j])>=r+route.HalfWidth-.002,s.Key.." route "..route.Name)end end
 for _,q in ipairs(terrain.Formations)do if q.Kind=="ProposedInterior"then ck(dist(x,z,q.Position[1],q.Position[3])>=r+q.ClearanceRadius-.002,s.Key.." existing terrain "..q.Name)end end
 for j=1,i-1 do local q=art.Placements[j];ck(dist(x,z,q.Position[1],q.Position[3])>=r+q.ProposedConservativeReserveRadius+2.998,s.Key.." disjoint reserves")end
 -- Event footprints are not blockers or altered by a non-admitted visual.
 -- Record actual mapped overlaps separately; do NOT claim new clearance.
 local eventOverlaps={}
 for kind,rows in pairs(W.EventSites)do for j,e in ipairs(rows)do if region.WaterType==e.W and dist(x,z,e.C.X,e.C.Z)<r+e.R then eventOverlaps[#eventOverlaps+1]=kind..":"..j end end end
 for _,variant in ipairs(s.Variants)do ck(variant.Radius<r and variant.Height<=h and variant.MeshMax<20000,s.Key.." validated actual model envelope "..variant.Key)end
 out[#out+1]={Key=s.Key,Position=s.Position,Yaw=s.YawDegreesRoblox,ReserveRadius=r,ActualMaxHeight=h,VerticalLayerPreviewOnly=s.VerticalLayerPreviewOnly,ProtectedFishOrJellyVerticalOverlaps=vertical,EventFootprintOverlaps=eventOverlaps,Result="Source geometry/candidate reserve passed; no physical/native admission."}
end
ck(#out==7,"seven original models")
fs.writeFile(root.."architecture_placement_source_validation.json",serde.encode("json",{Checks=n,Results=out,SourceCommit=terrain.SourceCommit,Authority="No live or physical changes. Any actual solid requires independent source convex geometry and native vehicle fit."},true))
print("PASS candidate geometry",n,"checks",#out,"actual bounds pairs")
