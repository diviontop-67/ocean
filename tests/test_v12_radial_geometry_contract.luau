-- Actual source WorldConfig and WorldBuilder with real Lune native instances.
-- Facet vertices and analytic ray support are reconstructed from each native
-- Part/WedgePart CFrame and dimensions. No Studio rendering/FPS claim.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local r=require("@lune/roblox")
local V=r.Vector3
local n=0;local function chk(v,m)n+=1;assert(v,m or tostring(n))end
local function p(x,y,z)return V.new(x,y,z)end
local root=r.Instance.new("Workspace");local templates=r.Instance.new("Folder")
local names={WorldConfig="WorldConfig",WorldArtBounds="WorldArtBounds",WorldBuilder="WorldBuilder"}
local loaded={}
local function load(name)
 if loaded[name]then return loaded[name]end
 loaded[name]=luau.load(fs.readFile("src/overhaul_world/"..name..".luau"),{environment={script={Parent=names},require=load,game={GetService=function()return templates end},workspace=root,Instance=r.Instance,Enum=r.Enum,Vector3=V,CFrame=r.CFrame,Color3=r.Color3,UDim2=r.UDim2,UDim=r.UDim}})()
 return loaded[name]
end
local W,B,M=load("WorldConfig"),load("WorldBuilder"),load("WorldArtBounds")
local Catalog=require("../src/aquarium/AquariumCatalog")
local Frame=luau.load(fs.readFile("src/submarine/SubmarineConfig.luau"),{environment={Vector3=V,CFrame=r.CFrame}})()
chk(W.Version==2 and W.Radial.Segments==64 and W.Radial.OuterRadius==580,"actual geometry version")
-- Metadata-only Lune fixture: use a previously recorded content reference,
-- not an invented asset ID; no asset is loaded or represented as world art.
local recordedMesh=require("@lune/serde").decode("json",fs.readFile("records/asset_ids/_asset_ids_menu_frame.json")).frame_model.mesh_id
local obsolete={HabitatFloor_SunlitShelf=true,HabitatFloor_Rootmaze=true,HabitatFloor_DeepGrotto=true,HabitatFloor_SaltglassReach=true}
for key in pairs(M.Required)do if not obsolete[key]then
 local m=r.Instance.new("MeshPart");m.Name=key;m.Size=M.Bounds[key][2]-M.Bounds[key][1];m.MeshId=recordedMesh;m.MeshSize=m.Size;m.Parent=templates
end end
local good,missing=B.ValidateTemplates(templates)
chk(good and #missing==0,"actual strict validator accepts obsolete four floor templates absent")
local must=templates:FindFirstChild("AquariumRoom_StarterHall");must.Parent=nil
local okay,why=B.ValidateTemplates(templates)
chk(not okay and #why==1 and why[1]=="Missing:AquariumRoom_StarterHall","real required mesh remains strict")
local denied,reason=B.Build(root,{templates=templates,allowFallback=false,catalog=Catalog})
chk(denied==nil and reason:find("Missing:AquariumRoom_StarterHall",1,true),"production build rejects actual missing mesh before geometry")
must.Parent=templates;templates:Destroy();templates=r.Instance.new("Folder")
local world,buildWhy=B.Build(root,{templates=templates,allowFallback=true,catalog=Catalog})
chk(world~=nil,tostring(buildWhy));chk(world:GetAttribute("RadialGeometryReady")==true and world:GetAttribute("RadialBedSource")=="CodeNativeCanonical","actual built native radial source")
local bed=world.Habitats.RadialSeabed;local surfaces=world.WaterSurfaces;local foundations=world.HomeIsland.SubmergedFoundation
chk(#bed:GetChildren()==world:GetAttribute("RadialBedFacetCount")and #surfaces:GetChildren()==world:GetAttribute("RadialSurfaceFacetCount"),"native facet counts")
chk(#bed:GetChildren()<750 and #surfaces:GetChildren()<350 and #foundations:GetChildren()<=130,"bounded static primitive geometry "..#bed:GetChildren().." / "..#surfaces:GetChildren().." / "..#foundations:GetChildren())
-- Check canonical coordinate/ring semantics against simple independent
-- polar and rectangular shape predicates away from exact shore.
local function id(q)return q and q.Id or nil end
for rad=180.5,578.5,2 do
 for a=0,math.pi,.12 do
  local x,z=rad*math.cos(a),rad*math.sin(a)
  local q=W.ZoneFootprintAt(x,z)
  local expect=if rad<285 then "SunlitShelf"elseif rad<405 then "Rootmaze"else "DeepGrotto"
  chk(id(q)==expect,"independent true radial ring "..rad.." "..a.." got "..tostring(id(q)))
  chk(id(W.RegionFootprintAt(x,z))=="StormglassBasin","fresh disc")
 end
end
for _,rad in ipairs({180,285,405,580})do
 local q=W.ZoneFootprintAt(rad,0)
 local expect=if rad==180 then "SunlitShelf"elseif rad==285 then "Rootmaze"else "DeepGrotto"
 chk(id(q)==expect and W.ZoneContainsDisk(expect,p(rad,-10,0),0),"exact seam ownership")
end
chk(W.RegionFootprintAt(581,0)==nil and W.RegionFootprintAt(-581,0)==nil,"no old rectangle outside true disc")
chk(W.RegionFootprintAt(-300,-1)==nil and id(W.RegionFootprintAt(-300,0))=="StormglassBasin","actual north apron/south seam")
chk(W.IsLand(0,0)and W.RegionFootprintAt(0,0)==nil and W.RegionAt(p(0,-20,0))==nil,"real occupied island column")
chk(W.RegionAt(p(245,-30,0))==nil,"actual bed excludes solid")
chk(W.CanOccupy("KRAKEN-04",W.MiremawAnchor)and not W.CanOccupy("TORTOISE-03",W.MiremawAnchor),"real boss pressure")
chk(W.CanOccupy("GUPPY-01",W.DeepSurveyPoint,Frame.getFrame("GUPPY-01").BodySize*.5),"upper survey center accessible before deep certificate")
local k=Frame.getFrame("KRAKEN-04");local g=Frame.getFrame("GUPPY-01")
local nominal=k.BodySize*.5
chk(W.CanTraverse(k,p(235,-14,-127),p(235,-14,-165),nominal),"actual full dual gate crossing")
chk(not W.CanTraverse(g,p(235,-14,-127),p(235,-14,-165),g.BodySize*.5),"wrong salinity full gate")
chk(not W.CanTraverse(k,p(300,-14,-127),p(300,-14,-165),nominal),"not a phantom gate")
chk(not W.CanTraverse(k,p(-160,-12,40),p(160,-12,40),nominal),"valid endpoints through island denied")
chk(not W.CanTraverse(k,p(-300,-12,10),p(-150,-12,-80),nominal),"valid endpoint chord across northern outside wedge denied")
for _,slot in pairs(W.PlotCenters)do
 for _,fid in ipairs({"GUPPY-01","TORTOISE-03","KRAKEN-04"})do
  local f=Frame.getFrame(fid);local h=W.LevelHullExtent(f)
  chk(W.CanOccupy(f,W.Launches[slot.Id].Position,h),"whole fresh berth")
 end
 for _,fid in ipairs({"MANTA-02","KRAKEN-04"})do
  local f=Frame.getFrame(fid);chk(W.CanOccupy(f,W.SaltLaunches[slot.Id].Position,W.LevelHullExtent(f)),"whole salt berth")
 end
end
for _,site in ipairs(W.SpawnSites)do chk(W.IsSpawnSiteSafe(site),site.Id.." actual spawn clearance")end
for _,site in ipairs(W.HabitatSites)do
 chk(id(W.ZoneFootprintAt(site.Position))==site.ZoneId,site.Id.." actual habitat footprint")
 chk(math.abs(site.Position.Y-W.FloorAt(site.Position))<.001,site.Id.." actual bed anchor")
end
for _,list in pairs(W.EventSites)do for _,e in ipairs(list)do
 chk(W.RegionContainsDisk(e.W,e.C,e.R),"whole event disk, not just axes")
end end
-- Reconstruct the real top face from each primitive class and actual CFrame.
local function close(a,b)return (a-b).Magnitude<.0025 end
local function facet(part)
 local num=part:GetAttribute("TT_SurfaceVertexCount")
 local pts={}
 for i=1,num do pts[i]=part:GetAttribute("TT_SurfaceV"..i);chk(typeof(pts[i])=="Vector3","actual polygon metadata")end
 local top=part:GetAttribute("TT_SurfaceTopFace");local h=part.Size*.5;local cf=part.CFrame
 local actual={}
 if part:IsA("WedgePart")then
  chk(num==3 and (top=="Right"or top=="Left"),"wedge side face is actual top polygon")
  local x=if top=="Right"then h.X else -h.X
  for _,q in ipairs({p(x,-h.Y,h.Z),p(x,h.Y,h.Z),p(x,-h.Y,-h.Z)})do actual[#actual+1]=cf:PointToWorldSpace(q)end
 else
  chk(num==4 and top=="Top","actual rectangular top face")
  for _,x in ipairs({-h.X,h.X})do for _,z in ipairs({-h.Z,h.Z})do actual[#actual+1]=cf:PointToWorldSpace(p(x,h.Y,z))end end
 end
 for _,q in ipairs(pts)do
  local found=false;for _,a in ipairs(actual)do if close(a,q)then found=true;break end end
  chk(found,"native top face vertex transform mismatch "..part.Name.." "..tostring(q))
 end
 local mnx,mxx,mnz,mxz=math.huge,-math.huge,math.huge,-math.huge
 for _,q in ipairs(pts)do mnx=math.min(mnx,q.X);mxx=math.max(mxx,q.X);mnz=math.min(mnz,q.Z);mxz=math.max(mxz,q.Z)end
 return {P=pts,X0=mnx,X1=mxx,Z0=mnz,Z1=mxz,Part=part}
end
local function supportTriangle(a,b,c,x,z)
 local ux,uz,vx,vz=b.X-a.X,b.Z-a.Z,c.X-a.X,c.Z-a.Z
 local det=ux*vz-uz*vx;if math.abs(det)<1e-9 then return nil end
 local s=((x-a.X)*vz-(z-a.Z)*vx)/det;local t=(ux*(z-a.Z)-uz*(x-a.X))/det
 if s>=-.0001 and t>=-.0001 and s+t<=1.0001 then return a.Y+s*(b.Y-a.Y)+t*(c.Y-a.Y)end
 return nil
end
local function support(f,x,z)
 if x<f.X0-.001 or x>f.X1+.001 or z<f.Z0-.001 or z>f.Z1+.001 then return nil end
 local a=f.P[1];for i=2,#f.P-1 do local y=supportTriangle(a,f.P[i],f.P[i+1],x,z);if y then return y end end
 return nil
end
local floorRows,surfaceRows={},{}
local worst=0
for _,part in ipairs(bed:GetChildren())do
 chk(part:IsA("BasePart")and part.CanCollide and part:GetAttribute("TT_RadialNativeFloor")==true and part:GetAttribute("TT_V12RadialFloor")==true,"actual bed collision")
 local f=facet(part);floorRows[#floorRows+1]=f
 -- Probe face centroid against real analytic floor. South chords may be
 -- conservative; the shared planar north/cove must be exact.
 local sum=V.zero;for _,q in ipairs(f.P)do sum+=q end;local center=sum/#f.P
 local y=W.FloorAt(center)
 chk(y~=nil and center.Y<=y+.0025,"physical facet never protrudes above canonical floor "..part.Name)
 -- Low co-planar strata can lie beneath another surface; measure the
 -- highest actual ray-supported bed below, not every hidden underfill.
end
for _,part in ipairs(surfaces:GetChildren())do
 chk(part:IsA("BasePart")and not part.CanCollide and not part.CanQuery and part:GetAttribute("TT_RadialWaterTile")==true,"actual noncolliding surface")
 local f=facet(part);surfaceRows[#surfaceRows+1]=f
 chk(f.X1-f.X0<=80.01 and f.Z1-f.Z0<=80.01,"local tint cannot paint the basin")
 for _,q in ipairs(f.P)do chk(math.abs(q.Y)<.001 and W.FloorAt(q)~=nil,"surface lies inside raw actual footprint")end
end
for _,part in ipairs(foundations:GetChildren())do chk(part.CanCollide and part:GetAttribute("TT_V12LandFoundation")==true,"actual occupied island foundation");facet(part)end
local checked=0
for z=-362,578,13.5 do for x=-578,578,13.5 do
 local region=W.RegionFootprintAt(x,z)
 -- Chord vs ideal arc only permits the explicit substud boundary margin.
 if region and not(z>=0 and math.sqrt(x*x+z*z)>579.80)then
  local floor=W.FloorAt(x,z);local y=-math.huge;local water=false
  for _,f in ipairs(floorRows)do local q=support(f,x,z);if q then y=math.max(y,q)end end
  for _,f in ipairs(surfaceRows)do if support(f,x,z)then water=true;chk(f.Part:GetAttribute("WaterType")==region.WaterType,"surface actual water identity");break end end
  chk(water and y>-math.huge,"actual native terrain/water coverage at "..x..","..z)
  chk(y<=floor+.004 and floor-y<=.255,"actual bed agrees with canonical depth "..x..","..z.." delta "..tostring(floor-y))
  worst=math.max(worst,floor-y);checked+=1
 end
end end
chk(checked>3200,"independent native facet dense sampling")
print(("Radial geometry: %d checks, %d bed facets, %d water tiles, %d island facets, %d actual support samples, max conservative floor error %.5f studs"):format(n,#floorRows,#surfaceRows,#foundations:GetChildren(),checked,worst))
world:Destroy()
