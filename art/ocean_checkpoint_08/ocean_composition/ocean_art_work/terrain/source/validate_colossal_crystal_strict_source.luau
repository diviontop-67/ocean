-- Additional STRICT physical-envelope source proof for every changed/new
-- colossal mineral landmark. This augments (never weakens or replaces) the
-- already existing complete majestic source validator. No active collider.
local W=require("../../../ocean_v12_ambient_integrated/src/overhaul_world/WorldConfig")
local fs=require("@lune/fs");local serde=require("@lune/serde");local dir="ocean_art_work/terrain/source/"
local function load(n)return serde.decode("json",fs.readFile(dir..n..".json"))end
local T=load("terrain_plan");local M=load("majestic_layout_proposal");local N=load("natural_clusters_final");local S=load("scenic_composition_final");local checks=0;local function ck(v,m)checks+=1;assert(v,m)end
local function dist(x,z,a,b)return math.sqrt((x-a)^2+(z-b)^2)end
local function seg(x,z,a,b)local dx,dz=b[1]-a[1],b[2]-a[2];local t=math.clamp(((x-a[1])*dx+(z-a[2])*dz)/(dx*dx+dz*dz),0,1);return dist(x,z,a[1]+t*dx,a[2]+t*dz)end
local all={};local old={};for _,q in ipairs(N.Placements)do old[q.Id]=q end;for _,q in ipairs(S.Placements)do old[q.Id]=q end;for _,id in ipairs(M.RetainedPriorOptionalArtIds)do table.insert(all,old[id])end;for _,q in ipairs(M.NewMajesticPlacements)do table.insert(all,q)end;for _,q in ipairs(M.NewOrientedPlacements)do table.insert(all,q)end
local special={};for _,q in ipairs(M.NewMajesticPlacements)do if q.Template=="Habitat_ColossalCrystalCrown_A"or q.CrystalScaleRevision~=nil or q.Id=="MajesticCrystal_LargeOriginalCluster"then table.insert(special,q)end end
ck(#special==#M.ColossalCrystalRevision.Changes,"every changed or added actual crystal row obtains strict proof")
local outs={};local jelly={{Name="JellyReefWest",X=205,Y=-18,Z=-263,Radius=10.5},{Name="JellyReefSouth",X=249,Y=-22,Z=-288,Radius=10.5},{Name="JellyReefMiddle",X=304,Y=-20,Z=-271,Radius=10.5},{Name="JellyReefEast",X=368,Y=-18,Z=-308,Radius=10.5},{Name="JellyReefNorth",X=266,Y=-19,Z=-210,Radius=10.5},{Name="JellyReefChannel",X=350,Y=-19,Z=-230,Radius=10.5}}
for _,p in ipairs(special)do local x,y,z=p.Position[1],p.Position[2],p.Position[3];local r,h=p.Radius,p.Height;local minPoint,minRoute,minTerrain=math.huge,math.huge,math.huge
 ck(W.ZoneContainsDisk(p.Zone,{X=x,Y=y,Z=z},r),p.Id.." exact whole true zone");ck(math.abs(W.FloorAt(x,z)+.04-y)<.001,p.Id.." true source floor origin");ck(y+h<-3.2,p.Id.." underwater top")
 for j=0,31 do local a=j*math.pi/16;ck(math.abs(W.FloorAt(x+r*math.cos(a),z+r*math.sin(a))+.04-y)<.721,p.Id.." exact whole actual source floor") end
 local function point(q)local v=dist(x,z,q.X,q.Z)-r-q.Radius;ck(v>=1.3,p.Id.." strict full source point "..q.Name);minPoint=math.min(minPoint,v)end
 for _,q in ipairs(T.ProtectedPoints)do point(q)end;for _,q in ipairs(jelly)do point(q)end
 for _,q in ipairs(T.ProtectedCorridors)do for j=2,#q.Points do local v=seg(x,z,q.Points[j-1],q.Points[j])-r-q.HalfWidth;ck(v>=1.3,p.Id.." strict full protected corridor "..q.Name);minRoute=math.min(minRoute,v)end end
 for _,q in ipairs(T.Formations)do if q.Kind=="ProposedInterior"then local v=dist(x,z,q.Position[1],q.Position[3])-r-q.ClearanceRadius;ck(v>=1.3,p.Id.." full actual Stage1 formation reserve "..q.Name);minTerrain=math.min(minTerrain,v)end end
 for _,q in ipairs(all)do if q.Id~=p.Id then ck(dist(x,z,q.Position[1],q.Position[3])>=r+(q.Radius or q.ModelRadius)+.568 or y+h<=q.Position[2]-.31 or y>=q.Position[2]+(q.Height or q.HeightAboveBed)+.31,p.Id.." strict all actual prior/current art separation "..q.Id)end end
 for _,q in ipairs(M.ActualProtectedSchoolEnvelopes)do local dx=math.max(0,math.abs(x-q.Home[1])-q.Half[1]);local dz=math.max(0,math.abs(z-q.Home[3])-q.Half[3]);ck(math.sqrt(dx*dx+dz*dz)>=r+.898 or y+h<=q.MinY-.65 or y+p.MinY>=q.MaxY+.65,p.Id.." strict real source school envelope "..q.Id)end
 table.insert(outs,{Id=p.Id,Template=p.Template,ActualPosition=p.Position,Scale=p.Scale,Height=p.Height,Radius=p.Radius,MinStrictProtectedPointGap=minPoint,MinStrictRouteGap=minRoute,MinStrictStage1TerrainGap=minTerrain,NativeVerified=false})
end
local f="ocean_art_work/terrain/exports/ColossalCrystalStrictCanonicalSourceProof.json";fs.writeFile(f,serde.encode("json",{Checks=checks,ActualRows=outs,NativeVerified=false,NoActiveColliderOrResource=true,OriginalWholeSourceValidatorStillRequired=true},true));print("COLOSSAL STRICT SOURCE PASS",checks,#outs)
