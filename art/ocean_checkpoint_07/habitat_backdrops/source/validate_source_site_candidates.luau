-- Actual canonical WorldConfig footprint, flat seabed and full source
-- reserve verification for explicit independent prospective alternatives.
-- Does not create, move or remove any runtime art, canonical fish or proxies.
local W=require("../../../ocean_v12_ambient_integrated/src/overhaul_world/WorldConfig")
local fs=require("@lune/fs");local serde=require("@lune/serde")
local base="ocean_art_work/terrain/source/";local out="ocean_art_work/habitat_backdrops/"
local function load(n)return serde.decode("json",fs.readFile(base..n..".json"))end
local P=serde.decode("json",fs.readFile(out.."PROSPECTIVE_HABITAT_SITE_CANDIDATES.json"));local T=load("terrain_plan");local N=load("natural_clusters_final");local S=load("scenic_composition_final");local M=load("majestic_layout_proposal")
local G=serde.decode("json",fs.readFile(out.."ACTUAL_HABITAT_BACKDROP_REIMPORT.json"));local count=0;local function ck(ok,msg)count+=1;assert(ok,msg)end
local function v(x,y,z)return {X=x,Y=y,Z=z}end
local function d(x,z,a,b)return math.sqrt((x-a)^2+(z-b)^2)end
local function seg(x,z,a,b)local dx,dz=b[1]-a[1],b[2]-a[2];local t=math.clamp(((x-a[1])*dx+(z-a[2])*dz)/(dx*dx+dz*dz),0,1);return d(x,z,a[1]+dx*t,a[2]+dz*t)end
local prior={};for _,q in ipairs(N.Placements)do prior[q.Id]=q end;for _,q in ipairs(S.Placements)do prior[q.Id]=q end
local retained={};for _,id in ipairs(M.RetainedPriorOptionalArtIds)do ck(prior[id]~=nil and not retained[id],"actual retained prior exact unique");retained[id]=true end
local removed={};for _,q in ipairs(M.ReplacedPriorOptionalArt)do ck(prior[q.Id]~=nil and not retained[q.Id] and not removed[q.Id],"actual previously accounted optional only");removed[q.Id]=true end
for id in pairs(prior)do ck(retained[id]or removed[id],"actual all previous disposition")end
local spawns=W.GetEncounterSpawnSites(true);ck(#spawns==#W.SpawnSites+#W.ZebraSpawnSites,"canonical and optional compatibility-stage spawn rows")
local exact={};for _,q in ipairs(G.Rows)do exact[q.Key]=q end;local validated={}
for _,p in ipairs(P.Alternatives)do
 local x,z=p.XZ[1],p.XZ[2];local a,b=exact[p.Key],exact[p.Key.."_LOD1"];ck(a.SHA256==p.NearSHA256 and b.SHA256==p.LOD1SHA256,p.Id.." exact actual mesh hashes")
 local r=math.max(a.HorizontalVertexRadius,b.HorizontalVertexRadius)
 r=r*p.Scale+.12;local low=math.min(a.BoundsRoblox[1][2],b.BoundsRoblox[1][2])*p.Scale;local high=math.max(a.BoundsRoblox[2][2],b.BoundsRoblox[2][2])*p.Scale
 ck(math.abs(r-p.RadiusWithPadding)<.0001 and math.abs(low-p.ScaledMinY)<.0001 and math.abs(high-p.ScaledMaxY)<.0001,p.Id.." exact measured actual union padded")
 local bed=W.FloorAt(x,z);ck(bed~=nil,p.Id.." canonical bed");local y=bed+.04;local c=v(x,y,z);ck(W.RegionContainsDisk("Freshwater",c,r)and W.ZoneContainsDisk("DeepGrotto",c,r),p.Id.." complete radial domain")
 local actualMax=W.MaxFloorInDisk(c,r);ck(actualMax~=nil and math.abs(actualMax-bed)<.0001,p.Id.." analytical full disk flat floor")
 ck(y+low<=bed and y+low>=bed-.12,p.Id.." actual geometry foot embedded without floating")
 ck(W.RegionAt(v(x,y+high,z))~=nil and W.ZoneAt(v(x,y+high,z)).Id=="DeepGrotto",p.Id.." whole top underwater deep")
 for i=0,4 do for j=0,31 do local t=j*math.pi/16;local xx=x+r*i/4*math.cos(t);local zz=z+r*i/4*math.sin(t);local q=v(xx,y,zz);ck(not W.IsLand(q)and math.abs(W.FloorAt(q)-bed)<.0001,p.Id.." actual radial substrate sampling");ck(W.RegionAt(v(xx,y+high,zz))~=nil,p.Id.." top actual water")end end
 local min=math.huge;local nearest="";local minRoute=math.huge;local nearRoute=math.huge;local minTerrain=math.huge;local minSchool=math.huge;local minExisting=math.huge;local minSpawn=math.huge
 local function gap(g,label)ck(g>=1.49,p.Id.." overlapping retained/protected: "..label.." "..g);if g<min then min=g;nearest=label end end
 for _,q in ipairs(T.ProtectedPoints)do gap(d(x,z,q.X,q.Z)-r-q.Radius,q.Name)end
 for _,q in ipairs(spawns)do local g=d(x,z,q.Position.X,q.Position.Z)-r-q.SafeRadius;ck(g>=1.49,p.Id.." direct real spawn safe radius "..q.Id);minSpawn=math.min(minSpawn,g)end
 local boss=W.MiremawArena;local br=math.sqrt(boss.HalfExtents.X^2+boss.HalfExtents.Z^2)+math.sqrt(boss.MaxCenterOffset.X^2+boss.MaxCenterOffset.Z^2);local bd=d(x,z,boss.Center.X,boss.Center.Z)-r-br;ck(bd>=1.49,p.Id.." conservative full actual boss arena and roam reserve")
 for _,q in ipairs(T.ProtectedCorridors)do for j=2,#q.Points do local dist=seg(x,z,q.Points[j-1],q.Points[j]);local g=dist-r-q.HalfWidth;gap(g,q.Name);minRoute=math.min(minRoute,g);nearRoute=math.min(nearRoute,dist)end end
 for _,q in ipairs(T.Formations)do if q.Kind=="ProposedInterior"then local g=d(x,z,q.Position[1],q.Position[3])-r-q.ClearanceRadius;gap(g,q.Name);minTerrain=math.min(minTerrain,g)end end
 local function existing(q)local qr=q.Radius or q.ModelRadius;local g=d(x,z,q.Position[1],q.Position[3])-r-qr;gap(g,q.Id);minExisting=math.min(minExisting,g)end
 for id in pairs(retained)do existing(prior[id])end;for _,q in ipairs(M.NewMajesticPlacements)do existing(q)end
 for _,q in ipairs(M.ActualProtectedSchoolEnvelopes)do local dx=math.max(0,math.abs(x-q.Home[1])-q.Half[1]);local dz=math.max(0,math.abs(z-q.Home[3])-q.Half[3]);local g=math.sqrt(dx*dx+dz*dz)-r;gap(g,q.Id);minSchool=math.min(minSchool,g)end
 table.insert(validated,{Key=p.Key,Id=p.Id,Position={x,y,z},Scale=p.Scale,Zone="DeepGrotto",Radius=r,Height=high,MinimumActualSourceGap=min,NearestConstraint=nearest,MinimumRouteMargin=minRoute,DistanceToNearestRoute=nearRoute,MinimumTerrainReserveGap=minTerrain,MinimumExistingProposalGap=minExisting,MinimumSchoolEnvelopeGap=minSchool,MinimumCanonicalSpawnGap=minSpawn,ActualBossAreaGap=bd,NearSHA256=p.NearSHA256,LOD1SHA256=p.LOD1SHA256,AlternativeOnly=true})
end
ck(#validated==8,"exact eight separate alternatives, never simultaneous per family")
fs.writeFile(out.."PROSPECTIVE_HABITAT_SITE_SOURCE_PROOF.json",serde.encode("json",{SourceOnly=true,NativeVerified=false,WorldPlacementActivated=false,Checks=count,SourceCommit=P.SourceCommit,SourceInputHashes=P.SourceInputHashes,RetainedOldOptional=#M.RetainedPriorOptionalArtIds,CurrentMajesticProposals=#M.NewMajesticPlacements,ProtectedSchoolEnvelopes=#M.ActualProtectedSchoolEnvelopes,ActualSpawnRows=#spawns,Alternatives=validated,Status="Conservative exact canonical current source plus prospective whole-art footprint proof only. Alternatives are mutually exclusive per family, no old optional art removed. Actual final combined mesh/scene and native import still needed."},true))
print("ACTUAL HABITAT SITE SOURCE CHECKS",count,"for",#validated,"alternatives")
