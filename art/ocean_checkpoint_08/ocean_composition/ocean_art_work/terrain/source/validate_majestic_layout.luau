-- Exact canonical source proof of the proposed dramatic scenic sizes. No
-- production changes, no new physical proxies/native authority.
local W=require("../../../ocean_v12_ambient_integrated/src/overhaul_world/WorldConfig")
local fs=require("@lune/fs");local serde=require("@lune/serde");local process=require("@lune/process")
local base="ocean_art_work/terrain/source/";local out="ocean_art_work/terrain/exports/";local function load(n)return serde.decode("json",fs.readFile(base..n..".json")) end
local only=table.find(process.args,"--sunlit-only")~=nil;local P=load(if only then "sunlit_majestic_preview_proposal" else "majestic_layout_proposal")
local T=load("terrain_plan");local N=load("natural_clusters_final");local S=load("scenic_composition_final");local originalSchool=load("actual_ambient_school_snapshots").ActualSiteEnvelopes
local n=0;local function ck(v,m)n+=1;assert(v,m)end
local v=function(x,y,z)return {X=x,Y=y,Z=z}end
local function d(x,z,a,b)return math.sqrt((x-a)^2+(z-b)^2)end
local function segment(x,z,a,b)local dx,dz=b[1]-a[1],b[2]-a[2];local t=math.clamp(((x-a[1])*dx+(z-a[2])*dz)/(dx*dx+dz*dz),0,1);return d(x,z,a[1]+t*dx,a[2]+t*dz)end
local dmap={};for _,q in ipairs(W.HabitatSites)do if q.Decorative then dmap[q.Id]=q end end
local fish={};for _,q in ipairs(W.SpawnSites)do fish[q.Id]=true end
local jelly={{Name="JellyReefWest",X=205,Y=-18,Z=-263,Radius=10.5},{Name="JellyReefSouth",X=249,Y=-22,Z=-288,Radius=10.5},{Name="JellyReefMiddle",X=304,Y=-20,Z=-271,Radius=10.5},{Name="JellyReefEast",X=368,Y=-18,Z=-308,Radius=10.5},{Name="JellyReefNorth",X=266,Y=-19,Z=-210,Radius=10.5},{Name="JellyReefChannel",X=350,Y=-19,Z=-230,Radius=10.5}}
local prior={};for _,q in ipairs(N.Placements)do prior[q.Id]=q end;for _,q in ipairs(S.Placements)do prior[q.Id]=q end
local removed={};for _,q in ipairs(P.ReplacedPriorOptionalArt)do ck(prior[q.Id]~=nil and not removed[q.Id],q.Id.." prior optional only");removed[q.Id]=true end
local retained={};for _,id in ipairs(P.RetainedPriorOptionalArtIds)do ck(prior[id]~=nil and not removed[id] and not retained[id],id.." retained exact prior optional");retained[id]=true end
for id in pairs(prior)do ck((retained[id] or removed[id])==true,id.." accounted for exact old proposal")end
local schoolmap={};for _,q in ipairs(P.ActualProtectedSchoolEnvelopes)do schoolmap[q.Id]=q end
for id,q in pairs(originalSchool)do local a=schoolmap[id];ck(a~=nil and a.MinY==q.MinY and a.MaxY==q.MaxY,id.." exact actual source school envelope vertical");for i=1,3 do ck(a.Home[i]==q.Home[i] and a.Half[i]==q.Half[i],id.." exact original source school home/extents")end end
local oriented=P.NewOrientedPlacements or {};local orientedChecks=0;for _,p in ipairs(oriented)do local r=serde.decode("json",fs.readFile(p.ExactIndependentSourceProof));ck(r.Passed==true and #r.Findings==0,p.Id.." independently verified exact oriented raw source");local c=nil;for _,q in ipairs(r.Candidates)do if q.Id==p.Template then c=q;break end end;ck(c~=nil and c.ExactYawDeg==p.YawDeg and c.Scale==p.Scale and c.Zone==p.Zone,p.Id.." exact source oriented pose");for i=1,3 do ck(c.ExactPosition[i]==p.Position[i],p.Id.." exact oriented world position")end;ck(removed.Court_07_Part1==true,p.Id.." exact only prior optional pedestal superseded");orientedChecks+=1 end
local proofs={};local minRoute=math.huge;local minTerrain=math.huge;local ids={}
for i,p in ipairs(P.NewMajesticPlacements)do
 ck(not ids[p.Id],p.Id.." unique");ids[p.Id]=true
 local m=P.Assets[p.Template];ck(m~=nil and type(m.SHA256)=="string" and #m.SHA256==64,p.Id.." real asset exact digest")
 local x,y,z=p.Position[1],p.Position[2],p.Position[3];local r,h,mi=p.Radius,p.Height,p.MinY
 ck(math.abs(r-m.Radius*p.Scale-.12)<.0002 and math.abs(h-m.Height*p.Scale)<.0002 and math.abs(mi-m.MinY*p.Scale)<.0002,p.Id.." exact measured source reserve")
 ck(W.ZoneContainsDisk(p.Zone,v(x,y,z),r),p.Id.." entire actual shape");local yy=W.FloorAt(x,z);ck(yy~=nil and math.abs(y-yy-.04)<.001,p.Id.." true source floor")
 ck(y+h<=-3.2,p.Id.." no air/surface intrusion")
 local lo,hi=yy,yy;for j=0,31 do local a=j*math.pi/16;local z0=W.FloorAt(x+r*math.cos(a),z+r*math.sin(a));ck(z0~=nil,p.Id.." actual whole disk support");lo=math.min(lo,z0);hi=math.max(hi,z0)end;ck(hi-lo<=.72,p.Id.." source flat support")
 local natural=string.sub(p.Template,1,8)=="Habitat_" and p.Template~="Habitat_ThermalChimneyGarden_A" and p.Template~="Habitat_SeamountGrotto_A"
 local function point(q)local dist=d(x,z,q.X,q.Z);local dec=dmap[q.Name]
  if natural and dec then local a=N.AssetMetadata[dec.Template];local rr=if a then a.Radius*dec.Scale+.4 else q.Radius;ck(dist>=r+rr+.098,p.Id.." actual decorative source bound "..q.Name)
  elseif natural and(fish[q.Name] or string.sub(q.Name,1,9)=="JellyReef")then ck(y+h+2<q.Y-10.5 or dist>=r+q.Radius+.548,p.Id.." full actual creature envelope "..q.Name)
  else ck(dist>=r+q.Radius+(if natural then .548 else 1.448),p.Id.." protected physical/capture point "..q.Name)end
 end
 for _,q in ipairs(T.ProtectedPoints)do point(q)end;for _,q in ipairs(jelly)do point(q)end
 for _,q in ipairs(T.ProtectedCorridors)do for j=2,#q.Points do local margin=segment(x,z,q.Points[j-1],q.Points[j])-r-q.HalfWidth;ck(margin>=(if natural then .598 else 1.448),p.Id.." exact protected route "..q.Name);minRoute=math.min(minRoute,margin)end end
 for _,q in ipairs(T.Formations)do if q.Kind=="ProposedInterior"then local margin=d(x,z,q.Position[1],q.Position[3])-r-q.ClearanceRadius;ck(margin>=(if natural then .398 else 1.448),p.Id.." actual stage1 terrain formation reserve "..q.Name);minTerrain=math.min(minTerrain,margin)end end
 local function compare(q)local qr=q.Radius or q.ModelRadius;local qh=q.Height or q.HeightAboveBed;local sep=d(x,z,q.Position[1],q.Position[3]);ck(sep>=r+qr+.548 or y+h<=q.Position[2]-.3 or y>=q.Position[2]+qh+.3,p.Id.." adjacent proposal geometry "..q.Id)end
 for id in pairs(retained)do compare(prior[id])end;for j=1,i-1 do compare(P.NewMajesticPlacements[j])end;for _,q in ipairs(oriented)do compare(q)end
 for _,q in ipairs(P.ActualProtectedSchoolEnvelopes)do local dx=math.max(0,math.abs(x-q.Home[1])-q.Half[1]);local dz=math.max(0,math.abs(z-q.Home[3])-q.Half[3]);ck(math.sqrt(dx*dx+dz*dz)>=r+.848 or y+h<=q.MinY-.65 or y+mi>=q.MaxY+.65,p.Id.." exact old/optional ambient school volume "..q.Id)end
 table.insert(proofs,{Id=p.Id,Template=p.Template,Position=p.Position,Scale=p.Scale,YawDeg=p.YawDeg,Radius=r,Height=h,Zone=p.Zone,Authority="Source only; no active physics, rewards or creature."})
end
fs.writeFile(out..(if only then "MajesticSunlitSourceValidation.json" else "MajesticWholeSourceValidation.json"),serde.encode("json",{Checks=n,Proof=proofs,NewMajesticPlacements=#proofs,IndependentlyValidatedExactOrientedPlacements=orientedChecks,ExactOrientedPlacements=oriented,RemovedOnlyPriorOptionalArt=#P.ReplacedPriorOptionalArt,MinimumFullProtectedRouteClearance=minRoute,MinimumStage1TerrainReserveClearance=minTerrain,NativeAuthority=false,Status="Actual canonical source conservative footprint proof. Exact real mesh imports and native parity additionally required."},true))
print("MAJESTIC ACTUAL SOURCE",n,#proofs,"placements",#P.ReplacedPriorOptionalArt,"replaced optional draft; min route",minRoute,"min terrain",minTerrain)
