--!nonstrict
-- Execute the real v1.2 world presentation module sources against native Lune
-- Roblox Instances plus narrowly injected engine-only operations (model pivot,
-- bounds, playback and raycast). This is a strict offline fixture, NOT an
-- assertion of Roblox Studio import, visual quality, or published assets.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local r=require("@lune/roblox")
local n=0
local function chk(x,msg)n+=1;assert(x,msg or ("check "..n))end
local function eq(a,b,m)chk(a==b,(m or "").." got "..tostring(a).." expected "..tostring(b))end
local function v(x,y,z)return r.Vector3.new(x,y,z)end
local root=r.Instance.new("Workspace");root.Name="Workspace"
local rs=r.Instance.new("Folder");rs.Name="ReplicatedStorage"
local lighting=r.Instance.new("Lighting");lighting.FogColor=r.Color3.fromRGB(180,200,210);lighting.FogStart=18;lighting.FogEnd=450
local soundRoot=r.Instance.new("SoundService")
local function signal()return {Connect=function(_,fn)return {Disconnect=function()end,Fire=fn} end}end
local tagged={};local tags={GetTagged=function()return tagged end,AddTag=function()end,GetInstanceAddedSignal=function()return signal()end,GetInstanceRemovedSignal=function()return signal()end}
local run={Heartbeat=signal(),PreSimulation=signal()}
local services={ReplicatedStorage=rs,Lighting=lighting,SoundService=soundRoot,CollectionService=tags,RunService=run,Players={LocalPlayer=nil}}
local cache={}
local names={}
for _,file in ipairs(fs.readDir("src/overhaul_world"))do if file:match("%.luau$")then names[file:gsub("%.luau$","")]=file:gsub("%.luau$","")end end
local function load(name)
	if cache[name] then return cache[name] end
	local data=fs.readFile("src/overhaul_world/"..name..".luau")
	local env={script={Parent=names},require=function(key)return load(key)end,game={GetService=function(_,s)return services[s]end},workspace=root,
		Instance=r.Instance,Enum=r.Enum,Vector3=r.Vector3,Vector2=r.Vector2,CFrame=r.CFrame,Color3=r.Color3,NumberSequence=r.NumberSequence,NumberSequenceKeypoint=r.NumberSequenceKeypoint,ColorSequence=r.ColorSequence,UDim2=r.UDim2,UDim=r.UDim,task={spawn=function()end,wait=function()end}}
	local v0=luau.load(data,{environment=env})();cache[name]=v0;return v0
end
-- Compile all actual source files.
for name in pairs(names)do chk(pcall(luau.compile,fs.readFile("src/overhaul_world/"..name..".luau")),"compiled "..name)end
local W=load("WorldConfig");local B=load("WorldBuilder");local Meta=load("WorldArtBounds");local Catalog=require("../src/aquarium/AquariumCatalog")
local empty=r.Instance.new("Folder");local ok,missing=B.ValidateTemplates(empty);chk(not ok and #missing>10,"production missing actual templates rejected")
local prod,reason=B.Build(root,{templates=empty})
chk(not prod and reason:find("WorldAssetsMissing",1,true)~=nil,"no fake production fallback")
-- Native MeshPart fixtures exercise exact bounds gate only; not real mesh imports.
-- Metadata-only Lune fixture: use a previously recorded content reference,
-- not an invented asset ID; no asset is loaded or represented as world art.
local recordedMesh=require("@lune/serde").decode("json",fs.readFile("records/asset_ids/_asset_ids_menu_frame.json")).frame_model.mesh_id
local fixture=r.Instance.new("Folder")
for name in pairs(Meta.Required)do local m=r.Instance.new("MeshPart");m.Name=name;m.Size=Meta.Bounds[name][2]-Meta.Bounds[name][1];m.MeshId=recordedMesh;m.MeshSize=m.Size;m.Parent=fixture end
local good,clean=B.ValidateTemplates(fixture);chk(good and #clean==0,"dimensionally correct native template fixtures pass")
local candidate=fixture.AquariumRoom_StarterHall
candidate.MeshId="";chk(not B.ValidateTemplates(fixture),"correct-sized blank mesh rejected");candidate.MeshId=recordedMesh
local loadedSize=candidate.MeshSize;candidate.MeshSize=v(0,0,0);chk(not B.ValidateTemplates(fixture),"unloaded mesh rejected");candidate.MeshSize=loadedSize
local dropped=r.Instance.new("Folder");dropped.Archivable=false;dropped.Parent=candidate
chk(not B.ValidateTemplates(fixture),"uncloneable nested branch rejected");dropped:Destroy()
fixture.AquariumRoom_StarterHall.Size=v(1,1,1);chk(not B.ValidateTemplates(fixture),"axis/size mismatch rejected")
fixture.AquariumRoom_StarterHall.Size=Meta.Bounds.AquariumRoom_StarterHall[2]-Meta.Bounds.AquariumRoom_StarterHall[1]
fixture.AquariumRoom_StarterHall.Archivable=false;chk(not B.ValidateTemplates(fixture),"non-cloneable mesh template rejected")
fixture.AquariumRoom_StarterHall.Archivable=true
local fakeBlocks=r.Instance.new("Folder")
for name in pairs(Meta.Required)do local p=r.Instance.new("Part");p.Name=name;p.Size=Meta.Bounds[name][2]-Meta.Bounds[name][1];p.Parent=fakeBlocks end
local blockReady,blockReasons=B.ValidateTemplates(fakeBlocks);chk(not blockReady and #blockReasons==#fakeBlocks:GetChildren()-4,"all active dimensionally matching block placeholders rejected; unused rectangular floor keys excluded")
for _,failure in ipairs(blockReasons)do chk(failure:find("MissingAuthoredMesh:",1,true)==1 and not failure:find("HabitatFloor_",1,true),"explicit active mesh reason")end
for _,id in ipairs({"SunlitShelf","Rootmaze","DeepGrotto","SaltglassReach"})do fixture:FindFirstChild("HabitatFloor_"..id):Destroy()end
chk(B.ValidateTemplates(fixture),"four obsolete rectangular floors not required for radial build")
fakeBlocks:Destroy()
local world,why=B.Build(root,{templates=empty,allowFallback=true,catalog=Catalog});chk(world~=nil,tostring(why))
local function positions(parent)for _,p in ipairs(parent:GetDescendants())do if p:IsA("BasePart")then p.Position=p.CFrame.Position end end end
positions(world)
-- Lune cannot native raycast the generated WedgePart. Intersect the actual
-- top polygons emitted by WorldBuilder; never invent a flat floor hit.
local Optics=load("WorldOpticsRules")
local function vertices(p)
 local a={};for i=1,p:GetAttribute("TT_SurfaceVertexCount") or 0 do a[i]=p:GetAttribute("TT_SurfaceV"..i)end;return a
end
local floorFacets={}
for _,p in ipairs(world.Habitats.RadialSeabed:GetChildren())do
 if p:IsA("BasePart")and p:GetAttribute("TT_RadialNativeFloor")==true then
  local a=vertices(p);if #a>=3 then
   local normal=(a[2]-a[1]):Cross(a[3]-a[1]).Unit;if normal.Y<0 then normal=-normal end
   floorFacets[#floorFacets+1]={Part=p,V=a,Normal=normal}
  end
 end
end
chk(#floorFacets>100,"actual radial floor facets for optic cast adapter")
local rayCalls=0
local function raycast(origin,direction,_)
 rayCalls+=1
 local closest=1.00001;local hit=nil
 for _,q in ipairs(floorFacets)do
  local den=direction:Dot(q.Normal)
  if q.Part.Parent and math.abs(den)>1e-9 then
   local t=(q.V[1]-origin):Dot(q.Normal)/den
   if t>=0 and t<=1 and t<closest then
    local point=origin+direction*t;local _,_,d2=Optics.NearestXZ(q.V,point.X,point.Z)
    if d2 and d2<.00001 then closest=t;hit={Position=point,Normal=q.Normal,Instance=q.Part}end
   end
  end
 end
 return hit
end
local function waterAt(x,z,kind)
 for _,p in ipairs(world.WaterSurfaces:GetChildren())do
  if p:IsA("BasePart")and p:GetAttribute("WaterType")==kind then
   local _,_,d2=Optics.NearestXZ(vertices(p),x,z);if d2 and d2<.00001 then return p end
  end
 end
 return nil
end
local d1:any={PlotId="Plot01",Generation=1,Revision=1,Occupied=true,OwnerUserId=1001,Name="First Aquarium",Rooms={StarterHall=true},Tanks={TankStarterA={Specimen={SpeciesId="PEBBLEFIN",SizeClass="Standard",Count=1}}},VisibleVisitorTarget=8,VisitorsPerMin=16,Decorations={}}
local d2={PlotId="Plot02",Generation=1,Revision=1,Occupied=true,OwnerUserId=1002,Name="Second Aquarium",Rooms={StarterHall=true},Tanks={TankStarterB={Specimen={SpeciesId="DARTFIN",SizeClass="Standard",Count=1}}},VisibleVisitorTarget=8,VisitorsPerMin=16,Decorations={}}
chk(B.SetPlotState(world,d1));chk(B.SetPlotState(world,d2));positions(world)
local expansion=world.Plots.Plot01.Rooms.ReefWing:FindFirstChild("ExpansionPad")
chk(expansion and expansion:IsA("BasePart") and expansion.CanCollide==false,"visible nonblocking expansion price pad")
eq(expansion:GetAttribute("RoomId"),"ReefWing");eq(expansion:GetAttribute("Cost"),Catalog.Rooms.ReefWing.Cost)
eq(expansion:GetAttribute("RequiredLevel"),Catalog.Rooms.ReefWing.Level);eq(expansion:GetAttribute("IsExpansionPad"),true)
local optional=world.Plots.Plot01.Rooms.StarterHall.OptionalTankPad_TankStarterC.SnapPad
eq(optional:GetAttribute("Cost"),Catalog.OptionalTanks.TankStarterC.Cost)
chk(world.Plots.Plot01.Rooms.RiverGallery:FindFirstChild("ExpansionPad")==nil,"locked prerequisite has no inaccessible fake purchase pad")

-- Actual tagged model may replicate before its metadata and mesh nodes.
do
local LOD=load("WorldVisualLOD");local lodCam={CFrame=r.CFrame.new(0,4,0)}
local lod=LOD.new({mobile=true,worldProvider=function()return world end,registryProvider=function()return empty end,cameraProvider=function()return lodCam end})
lod:Start();lod:Update(.1)
local art=r.Instance.new("Model");art.Name="LateDecor";art.Parent=world.Plots.Plot01;tagged[1]=art
lod:_register(art);eq(lod.entries[art],nil,"partial tagged model not claimed ready")
art:SetAttribute("TT_AuthoredArt",true);art:SetAttribute("TT_ArtKey","Decor_ReefCoral");art:SetAttribute("TT_AssetOrigin",r.CFrame.new(150,3,0));art:SetAttribute("TT_AssetScale",1)
local part0=r.Instance.new("MeshPart");part0.LocalTransparencyModifier=.2;part0.Parent=art
for _=1,12 do lod:Update(.2)end
chk(lod.entries[art]~=nil,"same-world late tag metadata eventually registered")
eq(lod.entries[art].State,"Hidden");eq(part0.LocalTransparencyModifier,1,"registered distant decor hidden")
local part1=r.Instance.new("MeshPart");part1.LocalTransparencyModifier=.3;part1.Parent=art
for _=1,12 do lod:Update(.2)end
eq(part1.LocalTransparencyModifier,1,"late original mesh inherits current hidden policy")
lodCam.CFrame=r.CFrame.new(150,3,0);for _=1,5 do lod:Update(.2)end
chk(math.abs(part0.LocalTransparencyModifier-.2)<1e-5 and math.abs(part1.LocalTransparencyModifier-.3)<1e-5,"near restoration preserves original per-part modifiers")
lodCam.CFrame=r.CFrame.new(0,4,0);for _=1,5 do lod:Update(.2)end
tagged[1]=nil;for _=1,12 do lod:Update(.2)end
eq(lod.entries[art],nil,"removed tag catches owned entry even without signal")
chk(math.abs(part0.LocalTransparencyModifier-.2)<1e-5 and math.abs(part1.LocalTransparencyModifier-.3)<1e-5,"untag restores native source visibility")
lod:Stop();art:Destroy()
-- Optional source exists but is dimensionally invalid: no repeated headless
-- model clone attempts and no stale source identity after replacement.
local src=r.Instance.new("MeshPart");src.Name="AquariumRoom_ApexHall_LOD1";src.Size=v(1,1,1);src.Parent=empty
local probeArt=r.Instance.new("Model");probeArt.Parent=world
local p0=r.Instance.new("MeshPart");p0.Parent=probeArt
local probe=LOD.new({mobile=true});probe.clock=0
local entry={Art=probeArt,Key="AquariumRoom_ApexHall",Origin=r.CFrame.new(),Scale=1,Parts={p0},Saved={},State="Detailed"}
local actualClone=B.CloneVisualTemplate;local attempts=0
B.CloneVisualTemplate=function(...)attempts+=1;return actualClone(...)end
probe:_set(entry,"LOD1",empty);eq(attempts,1);eq(entry.State,"Detailed","invalid optional LOD visible fallback")
for i=1,10 do probe.clock=i*.2;probe:_set(entry,"LOD1",empty)end
eq(attempts,1,"optional clone failure retries bounded")
probe.clock=3.1;probe:_set(entry,"LOD1",empty);eq(attempts,2)
src:Destroy();local replacementSrc=r.Instance.new("MeshPart");replacementSrc.Name="AquariumRoom_ApexHall_LOD1";replacementSrc.Size=v(1,1,1);replacementSrc.Parent=empty
probe.clock=3.2;probe:_set(entry,"LOD1",empty);eq(attempts,3,"new variant identity can retry immediately")
B.CloneVisualTemplate=actualClone;replacementSrc:Destroy();probeArt:Destroy();probe:Stop()
end

local cam={CFrame=r.CFrame.new(W.PlotCenters.Plot01.Position+v(0,4,0))}
do
local VFactory=load("VisitorAvatarFactory")
local bodyNames={"HumanoidRootPart","Head","UpperTorso","LowerTorso","LeftUpperArm","LeftLowerArm","LeftHand","RightUpperArm","RightLowerArm","RightHand","LeftUpperLeg","LeftLowerLeg","LeftFoot","RightUpperLeg","RightLowerLeg","RightFoot"}
local joints={"Root","Neck","Waist","LeftShoulder","LeftElbow","LeftWrist","RightShoulder","RightElbow","RightWrist","LeftHip","LeftKnee","LeftAnkle","RightHip","RightKnee","RightAnkle"}
local function visitorRig(mesh)
	local m=r.Instance.new("Model");m.Name="Visitor_Casual_A"
	local h=r.Instance.new("Humanoid");h.RigType=r.Enum.HumanoidRigType.R15;h.Parent=m
	for _,name in ipairs(bodyNames)do local p=r.Instance.new(mesh and name~="HumanoidRootPart" and "MeshPart" or "Part");p.Name=name;p.Size=v(1,1,1);p.Parent=m end
	for i,name in ipairs(joints)do local motor=r.Instance.new("Motor6D");motor.Name=name;motor.Part0=m.HumanoidRootPart;motor.Part1=m:FindFirstChild(bodyNames[i+1]);motor.Parent=m.HumanoidRootPart end
	m.PrimaryPart=m.HumanoidRootPart;m:SetAttribute("TT_GenuineR15Visitor",true);m:SetAttribute("TT_VisitorGroundOffset",2.8);m:SetAttribute("DisplayName","Fixture Visitor");m:SetAttribute("VisitorType","Collector")
	return m
end
chk(not VFactory.IsGenuineRig(visitorRig(false)),"fake block body rejected")
local rig=visitorRig(true);chk(VFactory.IsGenuineRig(rig),"genuine R15 mesh-and-joint structural fixture")
local visitorTemplates=r.Instance.new("Folder");rig.Parent=visitorTemplates
local Visitor=load("VisitorPresentation")
do
 local chat={Motion="greet"}
 local active=true
 local actor=visitorRig(true);actor.Parent=world
 local shoulder=actor:FindFirstChild("RightShoulder",true)
 for _,joint in ipairs(actor:GetDescendants()) do
  if joint:IsA("Motor6D") then joint.Transform=r.CFrame.new() end
 end
 local staff=Visitor.new({staffProvider=function()if active then return actor,chat end;return nil,nil end})
 staff:ApplyPoses();staff.elapsed=.6;staff:ApplyPoses()
 chk(shoulder.Transform~=r.CFrame.new(),"greeting without a visitor crowd")
 staff.elapsed=2;staff:ApplyPoses();eq(staff.staff.clip,"listen")
 chat.Motion="point";staff:ApplyPoses();eq(staff.staff.clip,"point")
 active=false;staff:ApplyPoses()
 eq(shoulder.Transform,r.CFrame.new(),"merchant rest restored")
 staff:Stop();actor:Destroy()
end
-- Both malformed initial choices must fall through to the actual usable
-- third candidate, not exception out of visitor pooling.
local badRoot=rig:Clone();badRoot.Name="Visitor_Casual_B";badRoot.Archivable=false;badRoot.Parent=visitorTemplates
local badChild=rig:Clone();badChild.Name="Visitor_Explorer_A";badChild.Humanoid.Archivable=false;badChild.Parent=visitorTemplates
local poses=0
local visitors=Visitor.new({mobile=false,worldProvider=function()return world end,templatesProvider=function()return visitorTemplates end,cameraProvider=function()return cam end,poseAdapter=function(m,cf)poses+=1;m.PrimaryPart.CFrame=cf end})
visitors:Update(.11);eq(visitors.visibleCount,8,"one nearby aquarium cap, not six doubled")
for i=1,20 do visitors:Update(.08);visitors:ApplyPoses()end
chk(poses>0,"actual route drives cloned R15 model pivot adapter")
cam.CFrame=r.CFrame.new(1000,4,1000);for i=1,8 do visitors:Update(.10)end;eq(visitors.visibleCount,0,"distant pool asleep")
cam.CFrame=r.CFrame.new(W.PlotCenters.Plot02.Position+v(0,4,0));for i=1,8 do visitors:Update(.10)end;eq(visitors.visibleCount,8,"visit second owner without exceeding global cap")
for _,entry in pairs(visitors.pool)do chk(entry.model~=badRoot and entry.model~=badChild and entry.model:FindFirstChildOfClass("Humanoid")~=nil,"bad rig choices do not suppress real visitor fallback")end
visitors:Stop();eq(#visitors.pool,0,"visitor teardown")
local noVisitors=Visitor.new({mobile=true,worldProvider=function()return world end,templatesProvider=function()return empty end,cameraProvider=function()return cam end})
for i=1,8 do noVisitors:Update(.10)end;eq(noVisitors.visibleCount,0,"no template means no fake block NPC");noVisitors:Stop()

-- Same public revision with late/missing actual predecessor and tank path
-- nodes; route pool must not keep stale destinations through streamed walls.
d1.Revision=2;d1.Rooms={StarterHall=true,ReefWing=true};d1.VisibleVisitorTarget=2
d1.Tanks.TankReefA={Specimen={SpeciesId="DARTFIN",SizeClass="Standard",Count=1}}
chk(B.SetPlotState(world,d1));positions(world)
local roomParent=world.Plots.Plot01.Rooms;local wing=roomParent.ReefWing;wing.Parent=nil
cam.CFrame=r.CFrame.new(W.PlotCenters.Plot01.Position+v(0,4,0))
local lateVisitors=Visitor.new({mobile=false,worldProvider=function()return world end,templatesProvider=function()return visitorTemplates end,cameraProvider=function()return cam end,poseAdapter=function()end})
local function destination(i)
	local route=lateVisitors.routes[i]
	for _,seg in ipairs(route and route.Segments or {})do if seg.Inspect then return seg.InspectKey end end;return nil
end
lateVisitors:_refresh(cam.CFrame.Position);eq(destination(1),"TankStarterA");eq(destination(2),"TankStarterA","streamed-out tank not used")
wing.Parent=roomParent;lateVisitors:_refresh(cam.CFrame.Position)
eq(destination(1),"TankStarterA");eq(destination(2),"TankReefA","same-revision arriving exhibit participates")
local firstRoute=lateVisitors.routes[1];local secondRoute=lateVisitors.routes[2]
lateVisitors:_refresh(cam.CFrame.Position);eq(lateVisitors.routes[1],firstRoute,"stable route does not rebuild");eq(lateVisitors.routes[2],secondRoute)
local path=wing.VisitorPath;local waypoint=path.Point01;waypoint.Parent=nil
lateVisitors:_refresh(cam.CFrame.Position);eq(destination(2),"TankStarterA","missing required predecessor marker invalidates route")
waypoint.Parent=path;lateVisitors:_refresh(cam.CFrame.Position);eq(destination(2),"TankReefA","late predecessor restores complete route")
local interact=wing.TankReefA.Interact;interact.Parent=nil;lateVisitors:_refresh(cam.CFrame.Position)
eq(destination(2),"TankStarterA","missing target marker cannot leave stale exhibit path")
interact.Parent=wing.TankReefA;lateVisitors:_refresh(cam.CFrame.Position);eq(destination(2),"TankReefA")
wing.Parent=nil;lateVisitors:_refresh(cam.CFrame.Position);eq(destination(2),"TankStarterA","stream-out same revision removes old route")
wing.Parent=roomParent;lateVisitors:Stop();eq(#lateVisitors.pool,0)
end

-- Actual fish source selection and motion using native MeshPart fixture; model
-- transform adapter records poses because Lune lacks Model:GetPivot/ScaleTo.
local now=500
do
local creatureFolder=r.Instance.new("Folder")
for _,key in ipairs({"Fish_Pebblefin_A","Fish_Dartfin_A"})do local m=r.Instance.new("MeshPart");m.Name=key;m.Size=v(5,2,1.5);m.Parent=creatureFolder end
-- The exact primary may be present but uncloneable; render a genuine
-- usable fallback instead of throwing or losing the adjacent fish display.
local brokenPrimary=creatureFolder.Fish_Pebblefin_A;brokenPrimary.Archivable=false
local alternate=r.Instance.new("MeshPart");alternate.Name="Fish_Pebblefin_A_LOD1";alternate.Size=v(5,2,1.5);alternate.Parent=creatureFolder
local Exhibit=load("AquariumExhibitPresentation")
local motionCalls=0;local pivotCalls=0
local moves={Bounds=function(m)
	local p=m:FindFirstChildWhichIsA("BasePart",true);return p and p.CFrame or r.CFrame.new(),p and p.Size or v(1,1,1)
end,Scale=function(m,s)for _,p in ipairs(m:GetDescendants())do if p:IsA("BasePart")then p.Size*=s end end end,
	GetPivot=function(m)return r.CFrame.new()end,Pivot=function(m,cf)pivotCalls+=1;m:SetAttribute("FixturePose",cf)end}
cam.CFrame=r.CFrame.new(W.PlotCenters.Plot01.Position+v(0,4,0))
local exhibit=Exhibit.new({mobile=false,Catalog=Catalog,now=function()return now end,worldProvider=function()return world end,templatesProvider=function()return creatureFolder end,cameraProvider=function()return cam end,modelOps=moves,motion={Bind=function(m)return {m=m}end,Apply=function()motionCalls+=1 end,Reset=function()end}})
exhibit.running=true
for i=1,14 do now+=.055;exhibit:Update(.055)end
chk(pivotCalls>0 and motionCalls>0,"actual existing specimen reaches motion adapter")
local count=0;for _ in pairs(exhibit.entries)do count+=1 end;chk(count>=1 and count<=12,"bounded actual nearby exhibit clones")
local starterTank=world.Plots.Plot01.Rooms.StarterHall.TankStarterA
chk(exhibit.entries[starterTank]~=nil and exhibit.entries[starterTank].SourceByIndex[1]==alternate,"uncloneable primary uses alternate LOD")
brokenPrimary.Archivable=true
local multiTank=world.Plots.Plot01.Rooms.StarterHall.TankStarterA
d1.Revision=3
d1.Tanks.TankStarterA={FishCount=3,Capacity=8,UsedUnits=4,Specimens={{SpeciesId="PEBBLEFIN",SizeClass="Small",Count=2},{SpeciesId="DARTFIN",SizeClass="Large",Count=1,Featured=true}}}
chk(B.SetPlotState(world,d1));positions(world)
for i=1,14 do now+=.055;exhibit:Update(.055)end
local multi=exhibit.entries[multiTank];chk(multi~=nil);eq(#multi.Fish,3)
local first,last=nil,nil
for _,f in ipairs(multi.Fish)do
 if f.Species=="PEBBLEFIN"then first=f elseif f.Species=="DARTFIN"then last=f end
 chk(f.Fit.BoundRadius and f.Fit.BoundRadius>0,"actual fish mesh cell fit")
 local pose=f.Model:GetAttribute("FixturePose");chk(pose~=nil,"actual contained pose")
end
chk(first and last and first.CellCenter~=last.CellCenter,"independent species receive disjoint cells")
eq(multiTank:GetAttribute("SpecimenSpeciesId"),"DARTFIN","featured legacy visitor cue references actual entry")
d1.Revision=4;d1.Tanks.TankStarterA.Specimens[1].TreatEndsAt=math.floor(now+20);d1.Tanks.TankStarterA.Specimens[1].TreatActive=true
chk(B.SetPlotState(world,d1));positions(world);exhibit:Update(.055)
eq(exhibit.entries[multiTank],multi,"treat update does not rebuild actual fish")
-- An exact actual late registry source may arrive without occupancy or
-- revision change. Never permanently omit another real displayed species.
local late=creatureFolder:FindFirstChild('Fish_Dartfin_A');late.Parent=nil
for _=1,13 do exhibit:Update(.055)end
eq(#exhibit.entries[multiTank].Fish,2,'only available real mesh members')
late.Parent=creatureFolder
for _=1,13 do exhibit:Update(.055)end
eq(#exhibit.entries[multiTank].Fish,3,'late source restores exact real independent fish')
-- Crowded nearby aquarium snapshots, native-shaped actual model instancing.
-- The closest real multi-occupied tank reserves two visible members and
-- farther real tanks fill remaining global mobile/desktop clone budget.
for _,key in ipairs({'Fish_Needlefin_A','Fish_Anchorjaw_A','Creature_Miremaw_A'})do local part=r.Instance.new("MeshPart");part.Name=key;part.Size=v(5,2,1.5);part.Parent=creatureFolder end
local function crowded(rowseed)
 local dto:any={PlotId=rowseed.PlotId,Generation=rowseed.Generation,Revision=rowseed.Revision+1,Occupied=true,OwnerUserId=rowseed.OwnerUserId,Name=rowseed.Name,Rooms={},Tanks={},Decorations={}}
 for rid in pairs(Catalog.Rooms)do dto.Rooms[rid]=true end
 for id,t in pairs(Catalog.Tanks)do
  local species=if t.ApexOnly then 'MIREMAW'elseif t.DeepOnly then 'ANCHORJAW'elseif t.WaterType=='Saltwater'then 'NEEDLEFIN'else 'PEBBLEFIN'
  local count=if t.ApexOnly then 1 else 2
  local rows={};for _=1,count do rows[#rows+1]={SpeciesId=species,SizeClass='Small',Count=1}end
  chk(Catalog.Occupancy.PlanEntries(id,t.WaterType,rows,Catalog)~=nil,'compatible actual roster fixture')
  dto.Tanks[id]={RoomId=t.RoomId,WaterType=t.WaterType,SizeClass=t.SizeClass,FishCount=count,Capacity=Catalog.TankCapacity(id),UsedUnits=count,Specimen=if count==1 then rows[1]else nil,Specimens=if count>1 then rows else nil}
 end
 chk(B.SetPlotState(world,dto));return dto
end
local c1,c2=crowded(d1),crowded(d2);positions(world)
cam.CFrame=r.CFrame.new(multiTank.FishBounds.Position)
for _,mobile in ipairs({true,false})do
 local crowdedView=Exhibit.new({mobile=mobile,Catalog=Catalog,now=function()return now end,worldProvider=function()return world end,templatesProvider=function()return creatureFolder end,cameraProvider=function()return cam end,modelOps=moves,motion={Bind=function(m)return {m=m}end,Apply=function()end,Reset=function()end}})
 crowdedView.running=true;crowdedView:Update(.10)
 local visible=0;for _,e in pairs(crowdedView.entries)do visible+=#e.Fish end
 eq(visible,if mobile then 6 else 12,'bounded actual global clone budget fully used')
 chk(crowdedView.entries[multiTank] and #crowdedView.entries[multiTank].Fish>=2,'nearest actual tank has visibly multiple fish under crowd pressure')
 crowdedView:Stop()
end
d2.Revision=c2.Revision+1;chk(B.SetPlotState(world,d2))
d1.Revision=c1.Revision+1;d1.Tanks={};chk(B.SetPlotState(world,d1));positions(world)
for i=1,13 do now+=.055;exhibit:Update(.055)end
local tank=world.Plots.Plot01.Rooms.StarterHall.TankStarterA;eq(exhibit.entries[tank],nil,"actual specimen storage removes local fish")
exhibit:Stop();eq(next(exhibit.entries),nil,"specimen teardown")
end

-- Authoritative event snapshot presentation executes actual native Parts.
local Event=load("WorldEventPresentation")
do
local cues=0;cam.CFrame=r.CFrame.new(W.EventSites.Whirlpool[1].C);now=15
local e=Event.new({mobile=true,now=function()return now end,cameraProvider=function()return cam end,onCue=function()cues+=1 end})
local dto={WorldSessionId="World",EventId="Whirl",Kind="Whirlpool",RegionId="StormglassBasin",WaterType="Freshwater",Phase="Warning",Center=W.EventSites.Whirlpool[1].C,Radius=W.EventSites.Whirlpool[1].R,DepthMin=-62,DepthMax=-3,WarningAt=13,StartsAt=28,EndsAt=88,Direction=v(1,0,0),Revision=1}
chk(e:ApplySnapshot(dto,"World"));e:Update(.11);eq(e:Impact().Phase,"Warning");chk(cues==1,"fresh actual warning cue")
local visible=0;for _,p in ipairs(e.root:GetChildren())do if p:IsA("BasePart") and p.Transparency<1 then visible+=1 end end
eq(visible,14,"mobile warning ring only")
dto.Phase="Active";dto.Revision=2;now=28
chk(e:ApplySnapshot(dto,"World"));e:Update(.11);chk(e:Impact().Intensity>0);eq(cues,2);e:Update(.11);eq(cues,2,"no duplicate event cue")
local stale=table.clone(dto);stale.Revision=1;chk(not e:ApplySnapshot(stale,"World"),"stale event revision rejected")
e:SetSession("FutureWorld");eq(e:Impact().Phase,"Hidden","rollover resets visible optical impact immediately")
chk(not e:ApplySnapshot(dto,"FutureWorld"),"prior-session event cannot revive in new session")
chk(e:ApplySnapshot(dto,"World"));e:Update(.11);chk(e:Impact().Intensity>0,"new explicitly selected original session active again")
now=100;e:Update(.11);eq(e:Impact().Phase,"Hidden")
for _,p in ipairs(e.root:GetChildren())do chk(p.Transparency==1,"expired world VFX hidden")end;e:Stop()
end

-- Actual verified-template routing, independent ambience volume. Native Sound
-- fixture uses explicit non-publishable string and injected play adapter.
local Audio=load("WorldAudio");local audioFolder=r.Instance.new("Folder")
for _,key in ipairs({"Sonar_Ping","Ambience_Freshwater","Sub_EngineLoop","Vehicle_ShieldHit","Vehicle_HullHit","Vehicle_ShieldRecharge","Vehicle_Crash","Capture_Servo","Capture_Grab","Capture_Secure","Capture_Perfect","Reward_Discovery","Aquarium_CoinCollect","Aquarium_RoomUnlock","Fish_DartWhoosh","Fish_BubbleChirp","Fish_GlowSignal","Sonar_HeavySignal","Miremaw_DeepSignal","Miremaw_TailSweep","Miremaw_TellWarning","Miremaw_TetherStrain","Fish_NeedleFlick","Capture_TargetConfirm","Aquarium_RareExhibit","UI_Confirm"})do local s=r.Instance.new("Sound");s.Name=key;s.SoundId="fixture://"..key;s:SetAttribute("TT_VerifiedCue",true);s.Parent=audioFolder end
local played=0;now=200
local Species=require("../src/subcapture/CreatureCatalog")
local audio=Audio.new({registry=function()return audioFolder end,now=function()return now end,volume=function()return .25 end,ambienceVolume=function()return .75 end,
	speciesRarity=function(id)local e=Species.Get(id);return e and e.Rarity or nil end,
	soundFinished=function()return false end,verifiedSoundId=function(id)return type(id)=="string"and id:match("^fixture://")~=nil end,playSound=function(s)played+=1;s:SetAttribute("FixturePlayed",true)end})
chk(audio:PlayCue("Sonar.Ping",v(0,-5,0),"accepted01"));eq(played,1);chk(not audio:PlayCue("Sonar.Ping",v(0,-5,0),"accepted01"))
chk(not audio:PlayCue("NoInventedSound",nil,"missing"),"missing source never fakes SoundId")
audio:SetRegion("Freshwater",1);eq(played,2);chk(audio.SetEngine==nil,"peaceful movement has no engine API");chk(not audio:PlayCue("Sub.EngineLoop",nil,"retired"),"obsolete verified engine never plays")
audio:Update(.1);chk(audio.loops.Region.Sound.Volume>0 and audio.oneshots[1].Sound.Volume<=.34*.25+.001,"separate verified loop/oneshot gain")
audio:Stop();eq(#audio.oneshots,0,"cue cleanup")
do
 local p={OwnerUserId=77,PlotId="Plot01",Generation=1,Revision=3,Surveys={SaltwaterSurvey=false}}
 local q=table.clone(p);q.Revision=4;q.Surveys={SaltwaterSurvey=true}
 chk(not audio:OnSurveyChange(nil,q),"silent saved discoveries")
 chk(not audio:SceneCue("unsupported","x"),"no unregistered scene sound")
 chk(audio:OnSurveyChange(p,q),"new verified survey")
 now+=1
 chk(not audio:OnSurveyChange(p,q),"late duplicate survey")
 q.Generation=2;chk(not audio:OnSurveyChange(p,q),"new lease silent")
 audio:Stop()
end
-- Actual accepted state transitions, durable receipts and stale duplicates.
local before=played
local state0={VehicleId="Boat1",Generation=1,Revision=1,Phase="Flight",Hull=100,Shield=50,ShieldMax=50,Position=v(240,-11,95),WaterType="Freshwater"}
audio:OnVehicleState(state0);eq(played,before,"initial snapshot is not damage")
now+=.2;state0.Revision=2;state0.Shield=37;audio:OnVehicleState(state0);eq(played,before+1,"actual shield reduction cue")
audio:OnVehicleState(state0);eq(played,before+1,"same revision no duplicate hit")
now+=.2;state0.Revision=3;state0.Hull=87;audio:OnVehicleState(state0);eq(played,before+2,"actual hull damage cue")
now+=.2;state0.Revision=4;state0.Shield=50;audio:OnVehicleState(state0);eq(played,before+3,"actual full recharge cue")
local crashes=0;now+=.2;state0.Revision=5;state0.Phase="Crash";state0.Hull=0;state0.CrashSequence=1;state0.CrashEndsAt=now+2.4
audio:OnVehicleState(state0,function()crashes+=1 end);eq(crashes,1);eq(played,before+4)
audio:OnVehicleState(state0,function()crashes+=1 end);eq(crashes,1,"accepted crash one-shot")
audio:Stop()
-- Fresh capture transitions and final receipt (not client prediction).
before=played;now+=.2
local view={SessionId="CaptureFixture",ServerTime=now,Phase="DEPLOY",PhaseStartedAt=now,Creatures={}}
audio:OnCaptureView(view,state0);eq(played,before+1,"accepted capture servo")
now+=.2;view.ServerTime=now;view.Phase="RETRIEVING";view.PhaseStartedAt=now;audio:OnCaptureView(view,state0);eq(played,before+2,"accepted mechanical close")
now+=.2;view.ServerTime=now;view.Phase="RESULT";view.Result={Outcome="Secured",ReceiptId="durable-1",Quality="Perfect",FirstDiscovery=true};audio:OnCaptureView(view,state0);eq(played,before+4,"durable capture and actual first discovery")
audio:OnCaptureView(view,state0);eq(played,before+4,"durable receipt duplicate suppressed")
now+=.2;audio:OnOwnerReceipt({Ok=true,Generation=1,RequestId="owner-1",Result={CoinsAwarded=120,Action="CollectIncome"}});eq(played,before+5)
audio:OnOwnerReceipt({Ok=true,Replayed=true,Generation=1,RequestId="owner-1",Result={CoinsAwarded=120,Action="CollectIncome"}});eq(played,before+5,"replayed owner receipt silent")
now+=.2;audio:OnOwnerReceipt({Ok=true,Generation=1,RequestId="owner-2",Result={Action="BuyTank"}});eq(played,before+6,"actual optional tank purchase cue")
audio:Stop()

-- Fine-grain GDD SFX are real accepted events and reuse only the verified
-- original sound templates. Native adapter records actual semantic clone names.
local function lastAudio(name)
	local shot=audio.oneshots[#audio.oneshots]
	chk(shot and shot.Sound.Name==name,"expected sound "..name)
	return shot
end
local function sonic()
	return {SessionId="SoundDetail",ServerTime=now,Phase="IDLE",Creatures={}}
end
state0.Phase="Flight";state0.Hull=100;state0.WaterType="Freshwater";now+=1
local sv=sonic();before=played
sv.SonarAt=now;sv.SonarOrigin=state0.Position;sv.Sonar={{Threat="Giant",SizeHint="Giant signal",Distance=64}}
audio:OnCaptureView(sv,state0);eq(played,before+1,"actual Giant accepted sonar return");lastAudio("Miremaw.DeepSignal")
audio:OnCaptureView(sv,state0);eq(played,before+1,"same accepted scan never repeats")
now+=1;sv.ServerTime=now;sv.SonarAt=now-3
audio:OnCaptureView(sv,state0);eq(played,before+1,"late sonar return silent")
now+=1;sv.ServerTime=now;sv.SonarAt=now;sv.Sonar={{Threat="Defensive",SizeHint="Large signal"}}
audio:OnCaptureView(sv,state0);eq(played,before+2,"actual heavy nongiant scan return");lastAudio("Sonar.HeavySignal")
now+=1;sv.ServerTime=now;sv.SonarAt=nil;sv.Sonar=nil;sv.Phase="AIM";sv.Target={Id="MiremawA",SpeciesId="MIREMAW",Position=state0.Position+v(0,0,8)}
audio:OnCaptureView(sv,state0);eq(played,before+3,"actual target accepted confirmation, no duplicate boss sonar");lastAudio("Capture.TargetConfirm")
audio:OnCaptureView(sv,state0);eq(played,before+3,"no repeated aim cue")
now+=1;sv.ServerTime=now;sv.Phase="TETHER";sv.Tether={Stage=1,StartedAt=now,State="SAFE"}
audio:OnCaptureView(sv,state0);eq(played,before+3,"initial stable tether no fabricated strain")
now+=.2;sv.ServerTime=now;sv.Tether.State="WARNING";audio:OnCaptureView(sv,state0);eq(played,before+4);local tw=lastAudio("Miremaw.TetherStrain")
chk(math.abs(tw.Sound.PlaybackSpeed-1)<1e-5,"distinct verified strain at authored pitch")
audio:OnCaptureView(sv,state0);eq(played,before+4,"no tether warning spam")
now+=.2;sv.ServerTime=now;sv.Tether.State="DANGER";audio:OnCaptureView(sv,state0);eq(played,before+5);lastAudio("Miremaw.TetherStrain")
now+=.2;sv.ServerTime=now;sv.Tether.State="WARNING";audio:OnCaptureView(sv,state0);eq(played,before+5,"one cue per actual tether tier")
audio:Stop();before=played;sv=sonic();state0.WaterType="Saltwater"
local fish={Id="Needle1",SpeciesId="NEEDLEFIN",WaterType="Saltwater",Position=state0.Position+v(0,0,8),State="ACTIVE",StateSince=now,Telegraph={Kind="Ranged",StartsAt=now-1.45}}
sv.Creatures={fish};audio:OnCaptureView(sv,state0);eq(played,before+1,"actual Needlefin ranged phase");local nf=lastAudio("Fish.NeedleFlick")
chk(math.abs(nf.Sound.PlaybackSpeed-1)<1e-5,"distinct exact verified water flick at authored pitch")
audio:OnCaptureView(sv,state0);eq(played,before+1,"no repeated ranged cue")
now+=.2;sv.ServerTime=now;fish.State="CRUISE";fish.SpeciesId="GLOWGILL";fish.Telegraph=nil
audio:OnCaptureView(sv,state0);eq(played,before+2,"actual nearby calm luminous fish");lastAudio("Fish.GlowSignal")
audio:OnCaptureView(sv,state0);eq(played,before+2,"calm species cooldown")
now+=20;sv.ServerTime=now;fish.Position=state0.Position+v(0,0,25)
audio:OnCaptureView(sv,state0);eq(played,before+2,"distant fish silent")
now+=.2;sv.ServerTime=now;state0.WaterType="Freshwater";fish.WaterType="Freshwater";fish.SpeciesId="PEBBLEFIN";fish.Id="PebblefinEncounter2";fish.Position=state0.Position+v(0,0,8);fish.Claimed=true
audio:OnCaptureView(sv,state0);eq(played,before+2,"claimed fish not calm cue")
now+=.2;sv.ServerTime=now;fish.Claimed=false;state0.Phase="Docked"
audio:OnCaptureView(sv,state0);eq(played,before+2,"docked calm fish silent")
now+=.2;sv.ServerTime=now;state0.Phase="Flight"
audio:OnCaptureView(sv,state0);eq(played,before+3,"actual nearby Pebblefin chirp");lastAudio("Fish.BubbleChirp")
now+=.2;sv.ServerTime=now;fish.SpeciesId="MIREMAW";fish.Id="MiremawTell";fish.State="TELL";fish.Telegraph={Kind="Sweep",StartsAt=now};fish.StateSince=now
audio:OnCaptureView(sv,state0);eq(played,before+4,"actual boss telegraph warning");lastAudio("Miremaw.TellWarning")
audio:OnCaptureView(sv,state0);eq(played,before+4,"boss tell deduplicated")
now+=2;sv.ServerTime=now;fish.State="ACTIVE";fish.StateSince=now
audio:OnCaptureView(sv,state0);eq(played,before+5,"actual boss phase distinct sweep");lastAudio("Miremaw.TailSweep")
audio:Stop();before=played
local rareAck={Ok=true,Generation=2,RequestId="ex1",Result={Action="Exhibit",SpecimenId="Spec1",SpeciesId="BRISTLEBACK"}}
audio:OnOwnerReceipt(rareAck);eq(played,before+1,"actual confirmed rare exhibit");lastAudio("Aquarium.RareExhibit")
audio:OnOwnerReceipt(rareAck);eq(played,before+1,"same receipt dedup")
now+=.2;audio:OnOwnerReceipt({Ok=true,Generation=2,RequestId="ex2",Result={Action="Exhibit"}});eq(played,before+1,"idempotent same tank not a mutation")
now+=.2;audio:OnOwnerReceipt({Ok=true,Generation=2,RequestId="ex3",Result={Action="Exhibit",SpecimenId="Spec3",SpeciesId="PEBBLEFIN"}});eq(played,before+2,"ordinary confirmed specimen uses its own neutral confirmation");lastAudio("UI.Confirm")
now+=.2;audio:OnOwnerReceipt({Ok=false,Generation=2,RequestId="ex4",Result={Action="Exhibit",SpecimenId="Spec4",SpeciesId="MIREMAW"}});eq(played,before+2,"denied exhibit no reward cue")
local firstConfirmedRetry={Ok=true,Replayed=true,Generation=2,RequestId="ex5",Result={Action="Exhibit",SpecimenId="Spec5",SpeciesId="MIREMAW"}}
now+=.2;audio:OnOwnerReceipt(firstConfirmedRetry);eq(played,before+3,"first durable retry confirmation plays once");lastAudio("Aquarium.RareExhibit")
now+=.2;audio:OnOwnerReceipt(firstConfirmedRetry);eq(played,before+3,"repeat same confirmed receipt silent")
now+=.2;audio:OnOwnerReceipt({Ok=true,Generation=2,RequestId="ex6",Result={Action="Exhibit",SpecimenId="Spec6",SpeciesId="MIREMAW"}});eq(played,before+4,"actual apex exhibit");lastAudio("Aquarium.RareExhibit")
audio:Stop();eq(#audio.oneshots,0,"all new cues cleaned")

-- Actual ambient grade, ray/caustic/sonar/thruster primitive code with native
-- property support and injected strict deterministic surface ray hits.
local VFX=r.Instance.new("Folder")
for _,key in ipairs({"FX_CausticPattern","FX_GodRay_Gradient","WaterSurface_Fresh_Color","WaterSurface_Salt_Color","WaterSurface_CellOverlay"})do local t=r.Instance.new("Texture");t.Name=key;t.Texture="fixture://synthetic-native-texture";t:SetAttribute("TT_VerifiedVFX",true);t.Parent=VFX end
local subModel=r.Instance.new("Model");subModel.Parent=root;subModel:SetAttribute("TT_V12RigReady",true)
subModel:SetAttribute("TT_V12FrameId","GUPPY-01");subModel:SetAttribute("TT_V12VehicleId","ActualFixtureVehicle");subModel:SetAttribute("TT_V12Generation",1)
local sub=r.Instance.new("Part");sub.Name="SubRoot";sub.CFrame=r.CFrame.new(240,-10,90);sub.Position=sub.CFrame.Position;sub.Parent=subModel
for _,name in ipairs({"Thruster_Main_BubbleExit","Searchlight_L","Searchlight_R"})do local a=r.Instance.new("Attachment");a.Name=name;if name:match("_BubbleExit$")then a.CFrame=r.CFrame.Angles(0,math.pi,0)else a.CFrame=r.CFrame.new(if name=="Searchlight_L"then -2.25 else 2.25,.08,-3.59)end;a.Parent=sub end
cam.CFrame=r.CFrame.new(245,-11,95);now=600
local A=load("WorldAmbience")
local state={VehicleId="ActualFixtureVehicle",Generation=1,Phase="Flight",DriveActivity=.8,DriveSurge=.65,SearchLightBright=true,Position=sub.Position,Velocity=v(0,0,-15)}
local amb=A.new({mobile=true,cameraProvider=function()return cam end,worldProvider=function()return world end,now=function()return now end,vfxTemplates=function()return VFX end,
	sunProvider=function()return v(.5,.8,.3)end,modelPivot={Get=function(m)return m:GetAttribute("TT_OriginalCFrame") or r.CFrame.new()end,Set=function(m,cf)m:SetAttribute("FixturePivot",cf)end},markerPosition=function(a)return a.Parent.Position end,vehicleProvider=function()return state,sub end,raycast=raycast})
amb.running=true
for i=1,7 do now+=.12;state=table.clone(state);amb:Update(.12)end
local beams=0;for _,ray in ipairs(amb.rays)do if ray.Beam.Enabled then beams+=1 end end
eq(beams,4,"mobile refracted sun shafts active real region")
local projected=0;for _,c0 in ipairs(amb.caustics)do if c0.Valid and c0.Texture.Transparency<1 then projected+=1 end end
chk(projected>0 and projected<=4,"actual raycast surface caustics mobile cap")
chk(#amb.searchlights==2 and amb.searchlights[1].Brightness>1,"actual marker lights")
local bubbles=0;for _,b in ipairs(amb.trails)do if b.Life>0 then bubbles+=1 end end
chk(bubbles>0 and bubbles<=12,"accepted real propulsion emits bounded bubbles")
state.SearchLightBright=false;amb:Update(.10);chk(math.abs(amb.searchlights[1].Brightness-.40)<1e-5,"actual dim searchlight state")
chk(amb.SonarPulse==nil and amb.sonarParts==nil,"WorldAmbience no longer duplicates accepted capture-client scan or allocates obsolete ring")
amb:Burst("RoomUnlock",v(0,4,0));chk(amb.bursts[1].Life>0 or amb.bursts[2].Life>0,"confirmed upgrade glow pool")
chk(amb:CrashBurst(v(240,-10,90),"crash-1"),"actual crash displacement");chk(not amb:CrashBurst(v(240,-10,90),"crash-1"),"crash no repeat")
amb:Stop();eq(lighting.FogEnd,450,"lighting restored on teardown")
-- Real production no-adapter pivot branch (native Lune does not implement
-- Model:PivotTo, so a minimal engine-shaped proxy proves exact dispatch).
local direct=A.new({});local pivotCalls=0;local requested=r.CFrame.new(1,2,3)
local proxy={PivotTo=function(self,cf)pivotCalls+=1;eq(cf,requested,"actual non-adapter pivot receives intended CFrame")end}
direct:_setPivot(proxy,requested);eq(pivotCalls,1,"production pivot path invokes engine method exactly once, no recursion")

-- Initially missing/withdrawn/replaced verified optical IDs and incrementally
-- replicated rig sockets are handled without fake assets or clone churn.
local lateVfx=r.Instance.new("Folder")
local late=A.new({mobile=true,now=function()return now end,cameraProvider=function()return cam end,worldProvider=function()return world end,vfxTemplates=function()return lateVfx end,
	sunProvider=function()return v(.5,.8,.3)end,modelPivot={Get=function()return r.CFrame.new()end,Set=function()end},
	raycast=raycast})
local function verifiedTexture(parent,name,id)local t=r.Instance.new("Texture");t.Name=name;t.Texture=id;t:SetAttribute("TT_VerifiedVFX",true);t.Parent=parent;return t end
late.running=true;late:Update(.15)
eq(late.caustics[1].Texture,nil,"no fabricated caustic on cold start");eq(late.rays[1].Beam.Texture,"")
local ca=verifiedTexture(lateVfx,"FX_CausticPattern","fixture://late-caustic")
local ra=verifiedTexture(lateVfx,"FX_GodRay_Gradient","fixture://late-ray")
for i=1,10 do now+=.15;late:Update(.15)end
local kept=late.caustics[1].Texture;chk(kept~=nil and kept.Texture=="fixture://late-caustic","late authentic source fills real caustic after bounded scan")
eq(late.rays[1].Beam.Texture,"fixture://late-ray")
ca.Texture="fixture://replacement-caustic";ra.Texture="fixture://replacement-ray"
for i=1,10 do now+=.15;late:Update(.15)end
eq(late.caustics[1].Texture,kept,"existing projection reused for verified source rebound");eq(kept.Texture,"fixture://replacement-caustic")
eq(late.rays[1].Beam.Texture,"fixture://replacement-ray")
ca:SetAttribute("TT_VerifiedVFX",false);ra:SetAttribute("TT_VerifiedVFX",false)
for i=1,10 do now+=.15;late:Update(.15)end
eq(late.caustics[1].Texture,nil,"withdrawn verified caustic removed");eq(kept.Parent,nil)
eq(late.rays[1].Beam.Texture,"","withdrawn ray source returns to source-free soft ray")
ca:SetAttribute("TT_VerifiedVFX",true);ra:SetAttribute("TT_VerifiedVFX",true)
for i=1,10 do now+=.15;late:Update(.15)end
chk(late.caustics[1].Texture~=nil and late.caustics[1].Texture~=kept,"verified reappearance rebuilds only missing texture")
local rigModel=r.Instance.new("Model");rigModel.Parent=root;rigModel:SetAttribute("TT_V12RigReady",true);rigModel:SetAttribute("TT_V12FrameId","GUPPY-01")
local rp=r.Instance.new("Part");rp.Name="SubRoot";rp.Parent=rigModel
local function attachment(name)local a=r.Instance.new("Attachment");a.Name=name;if name:match("^Searchlight_")then a.CFrame=r.CFrame.new(if name=="Searchlight_L"then -2.25 else 2.25,.08,-3.59)end;a.Parent=rp;return a end
local exit=attachment("Thruster_Main_BubbleExit");local left=attachment("Searchlight_L")
late:_checkMarkers(rp);eq(#late.markerCache,1);eq(#late.searchlights,1);local originalLight=late.searchlights[1]
local second=attachment("Searchlight_R");local extraExit=attachment("Thruster_Right_BubbleExit")
now+=.20;late:_checkMarkers(rp);eq(#late.searchlights,1,"bounded retry rather than scan every frame")
now+=1.1;late:_checkMarkers(rp);eq(#late.markerCache,2);eq(#late.searchlights,2,"late same-root sockets rebound")
eq(late.searchlightByAttachment[left],originalLight,"existing stable native spotlight not recreated")
left:Destroy();local replacement=attachment("Searchlight_L");now+=1.2;late:_checkMarkers(rp)
eq(#late.searchlights,2);eq(late.searchlightByAttachment[left],nil,"removed same-root light cleared")
chk(late.searchlightByAttachment[replacement]~=nil,"new same-root socket rebound")
late:Stop();eq(#late.searchlights,0);eq(#late.markerCache,0);eq(late.lastRoot,nil)
eq(#late.caustics,0);eq(late.root,nil,"late/rebound optics fully torn down");rp:Destroy()

-- Actual accepted Stormfront above the water darkens local sky and creates
-- bounded source-free rain; restore exact prior native Clouds and exposure.
local terrain=r.Instance.new("Terrain");terrain.Parent=root
local clouds=r.Instance.new("Clouds");clouds.Name="PriorClouds";clouds.Cover=.22;clouds.Density=.41;clouds.Color=r.Color3.fromRGB(222,231,239);clouds.Enabled=false;clouds.Parent=terrain
lighting.ExposureCompensation=.25;local savedCloudColor=clouds.Color
local weatherVisual=Event.new({mobile=true,now=function()return now end,cameraProvider=function()return cam end})
now=1800000000;cam.CFrame=r.CFrame.new(W.EventSites.Stormfront[1].C+v(0,22,0))
local stormDto={WorldSessionId="World",EventId="Storm",Kind="Stormfront",RegionId="StormglassBasin",WaterType="Freshwater",Phase="Active",Center=W.EventSites.Stormfront[1].C,Radius=W.EventSites.Stormfront[1].R,DepthMin=-52,DepthMax=-3,
 WarningAt=now-25,StartsAt=now-10,EndsAt=now+65,Direction=v(1,0,0),Revision=1}
chk(weatherVisual:ApplySnapshot(stormDto,"World"));weatherVisual:Update(.11)
eq(weatherVisual:Impact().Intensity,0,"above-water no physical event strength")
chk(weatherVisual:Impact().SurfaceStorm>.99,"accepted descriptor forwards actual surface weather")
local reducedWeather=false;local weatherCamera=cam
local hullCue=r.Instance.new("Sound");hullCue.Name="Vehicle_CurrentStress";hullCue.SoundId="fixture://original-current-stress";hullCue:SetAttribute("TT_VerifiedCue",true);hullCue.Parent=audioFolder
local actualHull={Phase="Flight",WorldSessionId="World",ExpeditionId="World:71:1:trip:1",RegionId="StormglassBasin",WaterType="Freshwater",Position=W.EventSites.Stormfront[1].C,Hull=100}
sub.Position=actualHull.Position
local hullDescriptorCalls=0;local currentCarrier=sub
local stormAmb=A.new({mobile=true,now=function()return now end,reducedMotion=function()return reducedWeather end,audio=audio,
 cameraProvider=function()return weatherCamera end,worldProvider=function()return world end,eventProvider=function()return weatherVisual:Impact()end,vfxTemplates=function()return VFX end,
 hullEventProvider=function()hullDescriptorCalls+=1;return weatherVisual:CurrentDescriptor()end,vehicleProvider=function()return actualHull,currentCarrier end,
 sunProvider=function()return v(.5,.8,.3)end,modelPivot={Get=function()return r.CFrame.new()end,Set=function()end},
 raycast=raycast})
stormAmb.running=true;stormAmb:Update(.11)
local function currentStressCount()local n=0;for _,shot in ipairs(audio.oneshots)do if shot.Sound.Name=="Vehicle.CurrentStress"then n+=1 end end;return n end
eq(currentStressCount(),1,"actual own submerged current emits one stress cue despite above-water camera");eq(audio.loops.HullCurrent,nil)
local calls=hullDescriptorCalls;stormAmb:Update(.01);eq(hullDescriptorCalls,calls,"bounded accepted descriptor copies")
local priorStress=audio.lastCurrentStress;actualHull.Position=v(500,-16,116);sub.Position=actualHull.Position;now+=.11;stormAmb:Update(.11);eq(audio.lastCurrentStress,priorStress,"camera storm cannot trigger another cue outside actual own hull radius")
actualHull.Position=W.EventSites.Stormfront[1].C;sub.Position=actualHull.Position;now+=.11;stormAmb:Update(.11);eq(currentStressCount(),1,"same event reentry is silent")
currentCarrier=nil;stormAmb:Update(.02);eq(stormAmb.lastHullSample,nil,"carrier streaming loss clears sampling immediately");currentCarrier=sub;stormAmb:Update(.02);eq(currentStressCount(),1,"returning carrier does not repeat cue")
chk(lighting.ExposureCompensation<.0 and clouds.Cover>.8 and clouds.Density>.8 and clouds.Enabled,"native local actual storm darkens sky")
chk(clouds.Color.R<savedCloudColor.R,"actual cloud darkening")
local function visibleRain()
 local n=0;for _,p in ipairs(stormAmb.rain)do if p.Transparency<1 then
  n+=1;chk(p.CFrame.Position.Y>.1 and not p.CanCollide and not p.CanTouch and not p.CanQuery,"actual bounded visual rain not gameplay")
 end end;return n
end
eq(visibleRain(),18,"mobile storm rain budget")
reducedWeather=true;now+=.15;weatherVisual:Update(.15);stormAmb:Update(.15)
eq(visibleRain(),9,"ReducedMotion halves visible rain density")
cam.CFrame=r.CFrame.new(W.EventSites.Stormfront[1].C);now+=.15;weatherVisual:Update(.15);stormAmb:Update(.15)
eq(visibleRain(),0,"underwater never gets rain");chk(weatherVisual:Impact().Intensity>.9,"underwater current/grade retains true event")
chk(math.abs(lighting.ExposureCompensation-.25)<1e-5 and math.abs(clouds.Cover-.22)<1e-5 and math.abs(clouds.Density-.41)<1e-5 and clouds.Color==savedCloudColor and not clouds.Enabled,"exact prior native sky restored when submerged")
cam.CFrame=r.CFrame.new(285,6,-260);now+=.15;weatherVisual:Update(.15);stormAmb:Update(.15)
eq(visibleRain(),0,"other water region never gets storm")
chk(math.abs(lighting.ExposureCompensation-.25)<1e-5,"other region original sky")
cam.CFrame=r.CFrame.new(W.EventSites.Stormfront[1].C+v(0,22,0));now+=.15;weatherVisual:Update(.15);stormAmb:Update(.15)
chk(clouds.Cover>.8,"returning to actual exterior storm reapplies")
weatherCamera=nil;stormAmb:Update(.15);eq(visibleRain(),0);eq(audio.loops.HullCurrent,nil,"camera loss never leaves a hull loop");chk(math.abs(clouds.Cover-.22)<1e-5,"camera loss restores previous native sky")
-- No prior Clouds: the controller creates one native local object and
-- destroys just its own object on actual event expiry/stop.
clouds:Destroy();weatherCamera=cam;now+=.15;weatherVisual:Update(.15);stormAmb:Update(.15)
local ownCloud=terrain:FindFirstChild("ClientV12StormfrontClouds");chk(ownCloud and ownCloud.Cover>.8,"source-free local native cloud if none existed")
stormAmb:Stop();eq(audio.loops.HullCurrent,nil,"presentation teardown has no hull loop");audio:Stop();eq(ownCloud.Parent,nil,"local storm cloud destroyed on teardown");eq(#stormAmb.rain,0);chk(math.abs(lighting.ExposureCompensation-.25)<1e-5)
weatherVisual:Stop()

-- Actual surface Texture objects animate only verified local sources.
local templates=r.Instance.new("Folder");VFX.Name="VFX";VFX.Parent=templates
local Surface=load("WorldSurfacePresentation")
local surface=Surface.new({mobile=true,cameraProvider=function()return cam end,worldProvider=function()return world end,now=function()return now end,templatesProvider=function()return templates end})
cam.CFrame=r.CFrame.new(245,4,95);surface:Update(.16)
local fresh=waterAt(245,95,"Freshwater");local rec=surface.textures[fresh]
chk(rec and #rec==3,"actual fresh top/bottom/overlay texture layers mobile")
local function surfaceCounts(view,mobile)
 local base,extra,wedges=0,0,0
 for p,rr in pairs(view.textures)do
  local top,bottom=false,false
  for _,tex in ipairs(rr)do
   if tex.Name=="TT_V12SurfaceColor"then
    base+=1;top=top or tex.Face.Name==p:GetAttribute("TT_SurfaceTopFace")
    bottom=bottom or tex.Face.Name==p:GetAttribute("TT_SurfaceBottomFace")
   else extra+=1 end
  end
  chk(top and bottom,"actual every water tile two valid primary faces")
  if p:IsA("WedgePart")then wedges+=1 end
 end
 local tiles=#world.WaterSurfaces:GetChildren()
 eq(base,2*tiles,"complete primary world coverage")
 chk(extra<=(mobile and 16 or 48),"only locally bounded optional highlight layers")
 chk(extra>0 and wedges>0,"real near detail and curved edge facets present")
 return base,extra
end
local mb,me=surfaceCounts(surface,true)
local before=rec[1].OffsetStudsU;now+=1;surface:Update(.16);chk(rec[1].OffsetStudsU~=before,"animated water lines actual Texture offset")
local tile=surface.tiles[fresh];local first=rec[1]
surface:_scanSurfaces();eq(surface.tiles[fresh],tile,"stable exact geometry retains cached tile")
eq(surface.textures[fresh][1],first,"same position scan no layer reallocation")
local originalAnimate=surface._animateTile;local advances=0
surface._animateTile=function(self,t,r,p,o,l,a)if a then advances+=1 end;originalAnimate(self,t,r,p,o,l,a)end
for _=1,8 do advances=0;now+=.10;surface:Update(.10);chk(advances<=9,"stable mobile phase advances at most seven near plus two far tiles")end
-- Explicit near layers use the exact shared world clock projected through
-- actual face directions. This tests mathematical phase, not Studio UVs.
for _,tile0 in ipairs(surface.tileList)do if tile0.Active then
 for _,tex in ipairs(surface.textures[tile0.Part])do
  local highlight=tex.Name=="TT_V12SurfaceHighlight"
  local phase=surface.phase
  local u,w=Optics.SurfaceOffsets(tile0.Frames[tex.Face],highlight and phase.HighlightX or phase.ColorX,highlight and phase.HighlightZ or phase.ColorZ,tex.StudsPerTileU,tex.StudsPerTileV)
  chk(math.abs(tex.OffsetStudsU-u)<.001 and math.abs(tex.OffsetStudsV-w)<.001,"actual near tile shares exact mapped phase")
 end
end end
cam.CFrame=r.CFrame.new(285,4,-260);surface:_scanSurfaces();local after=surface.textures[fresh]
chk(after and #after==2 and after[1]==first,"far fresh retains original two primary color layers")
local reef=waterAt(285,-260,"Saltwater");eq(#surface.textures[reef],3,"near actual salt highlight acquired")
surfaceCounts(surface,true)
local desktopSurface=Surface.new({mobile=false,cameraProvider=function()return cam end,worldProvider=function()return world end,now=function()return now end,templatesProvider=function()return templates end})
desktopSurface._art=function()return nil end;desktopSurface:Update(.1)
local db,de=surfaceCounts(desktopSurface,false)
desktopSurface:Stop()
print("Radial water geometry",#world.WaterSurfaces:GetChildren(),"mobile textures",mb,me,"desktop textures",db,de)
cam.CFrame=r.CFrame.new(245,4,95)
surface:Stop();eq(next(surface.textures),nil,"texture lifecycle")
-- A late highlight layer must augment, not duplicate, the real water color
-- instances. Sources that become unverified or replaced cannot remain stale.
local lateTemplates=r.Instance.new("Folder");local lateSurfaceVfx=r.Instance.new("Folder");lateSurfaceVfx.Name="VFX";lateSurfaceVfx.Parent=lateTemplates
local color=verifiedTexture(lateSurfaceVfx,"WaterSurface_Fresh_Color","fixture://late-surface")
local currentWorld=world
local lsurf=Surface.new({mobile=true,now=function()return now end,cameraProvider=function()return cam end,
	worldProvider=function()return currentWorld end,templatesProvider=function()return lateTemplates end})
lsurf:_scanSurfaces();eq(#lsurf.textures[fresh],2,"base color exists before overlay replication")
local baseTex=lsurf.textures[fresh][1]
local overlay=verifiedTexture(lateSurfaceVfx,"WaterSurface_CellOverlay","fixture://late-overlay")
lsurf:_scanSurfaces();eq(#lsurf.textures[fresh],3,"late overlay inserted")
eq(lsurf.textures[fresh][1],baseTex,"already verified base texture retained")
lsurf:_scanSurfaces();eq(#lsurf.textures[fresh],3,"repeated scan no duplicate texture")
color.Texture="fixture://new-surface";lsurf:_scanSurfaces();eq(#lsurf.textures[fresh],3);eq(baseTex.Parent,nil,"stale replaced base layer destroyed")
overlay:SetAttribute("TT_VerifiedVFX",false);lsurf:_scanSurfaces();eq(#lsurf.textures[fresh],2,"withdrawn overlay removed")
currentWorld=nil;lsurf:_scanSurfaces();eq(next(lsurf.textures),nil,"removed world tears down owned textures")
currentWorld=world;overlay:SetAttribute("TT_VerifiedVFX",true);lsurf:_scanSurfaces();eq(#lsurf.textures[fresh],3,"returning world rebinds actual layers")
local tries,poses,destroyed=0,0,0;local available=false
local mockPart=r.Instance.new("Part")
lsurf._art=function(_,key,scale)
	tries+=1
	if not available then return nil end
	return {Rest=r.CFrame.new(),Model={GetDescendants=function()return {mockPart}end,Destroy=function()destroyed+=1 end,PivotTo=function()poses+=1 end}}
end
local t0=now
local whirl={EventId="LateWhirl",Kind="Whirlpool",WarningAt=t0-15,StartsAt=t0-1,EndsAt=t0+60,Phase="Active",Center=v(245,-11,95),Radius=52}
for i=0,25 do lsurf:_eventSwirl(whirl,t0+i*.10,v(245,-8,95))end
eq(tries,1,"missing optional swirl art only tried once inside 3 seconds")
available=true;lsurf:_eventSwirl(whirl,t0+3.1,v(245,-8,95))
eq(tries,2);chk(poses>0 and lsurf.swirl,"verified late optional swirl instantiated once")
lsurf:_eventSwirl(whirl,t0+3.25,v(245,-8,95));eq(tries,2,"no per-frame repeated swirl clone")
lsurf:_eventSwirl(nil,t0+4,v(245,-8,95));eq(destroyed,1);eq(lsurf.swirl,nil,"expired swirl art destroyed")
lsurf:Stop();eq(next(lsurf.textures),nil,"late surface lifecycle complete");mockPart:Destroy()

-- Existing verified crest template placement/scale adapter checks actual
-- Stormfront visual change, stable epoch-clock scrolling and exact restoration.
local weatherTemplates=r.Instance.new("Folder");VFX.Parent=weatherTemplates
local reducedSurface=false
local surfaceWeather=Surface.new({mobile=true,reducedMotion=function()return reducedSurface end,now=function()return now end,
 cameraProvider=function()return cam end,worldProvider=function()return world end,templatesProvider=function()return weatherTemplates end,eventProvider=function()return stormDto end})
local crestCreated,crestPoses,crestDestroyed=0,0,0
surfaceWeather._art=function(_,key,scale)
 chk(key=="FX_WaterCrest_A","reuse original existing crest template key");crestCreated+=1
 local p=r.Instance.new("Part");p.LocalTransparencyModifier=1
 local obj={GetDescendants=function()return {p}end,ScaleTo=function(self,v)self.appliedScale=v end,Destroy=function()crestDestroyed+=1;p:Destroy()end, PivotTo=function(_,cf)crestPoses+=1 end}
 return {Rest=r.CFrame.new(),Scale=scale,Model=obj,TestPart=p}
end
cam.CFrame=r.CFrame.new(W.EventSites.Stormfront[1].C+v(0,22,0));now+=.2;surfaceWeather:Update(.11)
eq(crestCreated,7,"bounded mobile existing crest pool increases only for storm");chk(crestPoses>0)
local larger=0;for _,e in pairs(surfaceWeather.crests)do if (e.LastStormScale or 1)>1.15 then larger+=1;chk(math.abs(e.Model.appliedScale-e.Scale*e.LastStormScale)<1e-5,"actual model scale call uses weather scale")end end
chk(larger>0,"actual verified crest scaling increases in footprint")
local eventCenter=W.EventSites.Stormfront[1].C
local freshSurface=waterAt(eventCenter.X,eventCenter.Z,"Freshwater");local saltSurface=waterAt(285,-260,"Saltwater")
local calmFresh=waterAt(180,-48,"Freshwater")
local rawColor=freshSurface.Color
local baseFresh=nil;local baseSalt=nil
for _,t in ipairs(surfaceWeather.textures[freshSurface])do if t.Name=="TT_V12SurfaceColor"and t.Face.Name==freshSurface:GetAttribute("TT_SurfaceTopFace") then baseFresh=t end end
for _,t in ipairs(surfaceWeather.textures[saltSurface])do if t.Name=="TT_V12SurfaceColor"and t.Face.Name==saltSurface:GetAttribute("TT_SurfaceTopFace") then baseSalt=t end end
chk(baseFresh.Color3.R<.80 and baseSalt.Color3==r.Color3.new(1,1,1),"only actual affected region local texture darkens")
eq(freshSurface.Color,rawColor,"source region material untouched")
local calmTex=nil;for _,t in ipairs(surfaceWeather.textures[calmFresh])do if t.Name=="TT_V12SurfaceColor"then calmTex=t;break end end
eq(calmTex.Color3,r.Color3.new(1,1,1),"distant same-region tile remains calm under local storm")
local prevOffset=baseFresh.OffsetStudsU
now+=.11;surfaceWeather:Update(.11)
local delta=(baseFresh.OffsetStudsU-prevOffset)%baseFresh.StudsPerTileU
chk(math.min(delta,baseFresh.StudsPerTileU-delta)<.12,"world-phase continuous under actual epoch time")
cam.CFrame=r.CFrame.new(180,6,-48);now+=.11;surfaceWeather:Update(.11)
chk(baseFresh.Color3.R<.80,"storm geography remains navy when camera leaves true footprint")
eq(calmTex.Color3,r.Color3.new(1,1,1),"actual distant calm texture remains exact")
eq(surfaceWeather.crests[7].TestPart.LocalTransparencyModifier,1,"extra storm crest hidden outside real footprint")
cam.CFrame=r.CFrame.new(W.EventSites.Stormfront[1].C+v(0,22,0));reducedSurface=true;now+=.11;surfaceWeather:Update(.11)
eq(surfaceWeather.crests[7].TestPart.LocalTransparencyModifier,1,"ReducedMotion avoids extra crest count")
for i=1,5 do chk((surfaceWeather.crests[i].LastStormScale or 1)<=1.17,"reduced wave amplitude capped")end
-- No global flash, only the same descriptor-clock deterministic distant
-- strike, with native bounded segments and no collision/query/hit surface.
local Rules=load("WorldEventVisualRules")
local strikeAt=nil;local pulse=nil
for t=stormDto.StartsAt,stormDto.EndsAt,.06 do
 local q=Rules.Lightning(stormDto,t,cam.CFrame.Position,stormDto.RegionId,false)
 if q and W.RegionContainsDisk(stormDto.RegionId,v(q.X,0,q.Z),3)and q.Fade>.7 then strikeAt=t;pulse=q;break end
end
chk(strikeAt and pulse,"actual rare validated event strike exists")
local localRegion=W.RegionFootprintAt(cam.CFrame.Position)
surfaceWeather:_lightning(stormDto,strikeAt,cam.CFrame.Position,localRegion,false)
eq(#surfaceWeather.lightning,3,"three native mobile segments")
for _,p in ipairs(surfaceWeather.lightning)do chk(p.Transparency<1 and not p.CanCollide and not p.CanTouch and not p.CanQuery,"real cosmetic-only lightning segment")end
local desktopLightning=Surface.new({mobile=false});desktopLightning:_lightning(stormDto,strikeAt,cam.CFrame.Position,localRegion,false)
eq(#desktopLightning.lightning,6,"six native desktop segments")
local topMobile=surfaceWeather.lightning[1];local topDesktop=desktopLightning.lightning[1]
local a=topMobile.CFrame.Position-topMobile.CFrame.LookVector*((topMobile.Size.Z-.06)*.5)
local b=topDesktop.CFrame.Position-topDesktop.CFrame.LookVector*((topDesktop.Size.Z-.06)*.5)
chk((a-b).Magnitude<.001,"both device budgets share the exact strike start")
desktopLightning:Stop()
surfaceWeather:_lightning(stormDto,strikeAt,cam.CFrame.Position,localRegion,true)
for _,p in ipairs(surfaceWeather.lightning)do eq(p.Transparency,1,"reduced motion hides distant lightning")end
stormDto.Phase="Ended";stormDto.FadeEndsAt=stormDto.EndsAt+6
now=stormDto.FadeEndsAt+1;surfaceWeather:Update(.11)
eq(baseFresh.Color3,r.Color3.new(1,1,1),"event expiry restores local surface color")
local mockCrests={};for _,e in pairs(surfaceWeather.crests)do mockCrests[#mockCrests+1]=e end
surfaceWeather:Stop();eq(next(surfaceWeather.textures),nil,"weather surface cleanup")
for _,e in ipairs(mockCrests)do e.Model:Destroy()end;eq(crestDestroyed,7,"fixture mock geometry cleanup")

-- Actor-position culling means a camera offset never exposes uncatchable decoys
-- within real target/control reach.
local School=load("AmbientSchoolPresentation")
chk(not School.CanShow(v(35,0,0),v(-20,0,0),v(0,0,0),false),"actor near phantom school hidden despite camera distance")
chk(School.CanShow(v(90,0,0),v(0,0,0),v(0,0,0),true),"distant ambient school allowed")
chk(not School.CanShow(v(200,0,0),v(0,0,0),v(0,0,0),true),"mobile far school asleep")
world:Destroy();print("Actual v1.2 presentation native instances + strict engine-only adapters: "..n.." checks passed")

do
 local Exhibit=load("AquariumExhibitPresentation")
 local a={Plot='Plot01',Generation=1,Revision=3,Id='first',Tank='TankStarterA'}
 local fish={Location='Exhibited',TankId=a.Tank,Count=1,SizeClass='Standard',SpeciesId='PEBBLEFIN'}
 local profile={Generation=1,PlotId='Plot01',Revision=3,Aquarium={Tanks={TankStarterA={SpecimenId='first'}}},Specimens={first=fish}}
 local model={Parent=true}
 local e={Entries={fish},Fish={{Model=model,EntryIndex=1,Species=fish.SpeciesId}}}
 assert(Exhibit.matchArrival(a,profile,e,Catalog.Occupancy)==model)
 profile.Generation=2;assert(not Exhibit.matchArrival(a,profile,e,Catalog.Occupancy))
 profile.Generation=1;profile.Specimens.second=fish;e.Entries[2]=fish
 profile.Aquarium.Tanks.TankStarterA={SpecimenIds={'first','second'}}
 assert(not Exhibit.matchArrival(a,profile,e,Catalog.Occupancy))
end
