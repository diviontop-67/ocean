--!nonstrict
-- Exercise real LOD/visitor performance paths against native Lune
-- Instances; explicitly adapt native-only stream signals, model pivot/clone transforms.
-- bounds, playback and raycast). This is a strict offline fixture, NOT an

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

local W=load("WorldConfig");local B=load("WorldBuilder");local Meta=load("WorldArtBounds");local Catalog=require("../src/aquarium/AquariumCatalog")
local empty=r.Instance.new("Folder")
local world=B.Build(root,{templates=empty,allowFallback=true,catalog=Catalog});chk(world~=nil)
local rooms,tanks,decor={},{},{}
for rid in pairs(W.Rooms)do rooms[rid]=true end
for tid in pairs(W.Tanks)do tanks[tid]={WaterType="Freshwater",Specimen={SpeciesId="PEBBLEFIN",SizeClass="Standard",Count=1}}end
local d={PlotId="Plot01",Generation=1,Revision=1,Occupied=true,OwnerUserId=1001,Name="Real fixture",Rooms=rooms,Tanks=tanks,Decorations=decor,VisibleVisitorTarget=8,VisitorsPerMin=16}
chk(B.SetPlotState(world,d))
for _,p in ipairs(world:GetDescendants())do if p:IsA("BasePart")then p.Position=p.CFrame.Position end end
local function art(key,position)
 local a=r.Instance.new("Model");a.Name=key;a:SetAttribute("TT_ArtKey",key);a:SetAttribute("TT_AuthoredArt",true)
 a:SetAttribute("TT_AssetOrigin",r.CFrame.new(position));a:SetAttribute("TT_AssetScale",1);a.Parent=world
 local p=r.Instance.new("MeshPart");p.Name="Original";p.LocalTransparencyModifier=.2;p.CanCollide=false;p.Parent=a
 tagged[#tagged+1]=a;return a,p
end
local far,old=art("Decor_ReefCoral",v(300,3,0))
local building,structural=art("AquariumRoom_ApexHall",v(165,3,0))
local near,npart=art("IslandPalm_A",v(0,3,0))
local variant=r.Instance.new("MeshPart");variant.Name="AquariumRoom_ApexHall_LOD1";variant.Size=Meta.Bounds[variant.Name][2]-Meta.Bounds[variant.Name][1];variant.Parent=empty
local cloneCount=0
B.CloneVisualTemplate=function(reg,key,parent,cf,scale)
 local src=reg:FindFirstChild(key);if not src then return nil end
 cloneCount+=1;local m=r.Instance.new("Model");local p=src:Clone();p.Parent=m;m.Parent=parent;return m
end
local LOD=load("WorldVisualLOD");local Rules=load("WorldVisualBudgetRules")
local decisions=0;local decision=Rules.Decision
Rules.Decision=function(...)decisions+=1;return decision(...)end
local cam={CFrame=r.CFrame.new(0,4,0)}
local lod=LOD.new({mobile=true,worldProvider=function()return world end,registryProvider=function()return empty end,cameraProvider=function()return cam end})
lod:Start()
-- Lune lacks native Workspace descendant signal delivery. Exercise exact
-- production event handlers through an explicit engine-shaped signal adapter.
lod.partSignals=true
for _=1,18 do lod:Update(.2)end
eq(lod.entries[far].State,"Hidden");eq(old.LocalTransparencyModifier,1)
eq(lod.entries[building].State,"LOD1");eq(lod.entries[near].State,"Detailed")
eq(lod:GetVisibleArt(far),nil);eq(lod:GetVisibleArt(building),lod.entries[building].Clone);eq(lod:GetVisibleArt(near),near)
local stable=lod:Measure();local stableClone=lod.entries[building].Clone;local calls=cloneCount
decisions=0
for i=1,50 do cam.CFrame=r.CFrame.Angles(0,i*.4,0)+v(0,4,0);lod:Update(.2)end
eq(decisions,0,"stationary position and yaw-only do not remake policy");eq(cloneCount,calls);eq(lod.entries[building].Clone,stableClone)
eq(lod:Measure().EstimatedTriangles,stable.EstimatedTriangles)
local late=r.Instance.new("MeshPart");late.LocalTransparencyModifier=.37;late.Parent=far
lod:_partAdded(world,late);eq(late.LocalTransparencyModifier,1,"late descendant immediately follows hidden state")
for _=1,4 do lod:Update(.2)end
eq(lod.partOwners[late],lod.entries[far])
-- Deferred removal after a new parent is already assigned: real membership,
-- not stale ancestry during signal, restores the prior local modifier.
late.Parent=near;lod:_partRemoving(world,late);lod:_partAdded(world,late)
for _=1,4 do lod:Update(.2)end
chk(math.abs(late.LocalTransparencyModifier-.37)<1e-5);eq(lod.partOwners[late],lod.entries[near])
-- Missed callback bounded integrity sweep also restores original.
local missed=r.Instance.new("MeshPart");missed.LocalTransparencyModifier=.45;missed.Parent=far
for _=1,50 do lod:Update(.2)end
eq(missed.LocalTransparencyModifier,1,"bounded staggered reconciliation")
-- Replaced optional source under a stationary camera invalidates cached policy.
variant:Destroy();local replacement=r.Instance.new("MeshPart");replacement.Name="AquariumRoom_ApexHall_LOD1";replacement.Size=v(1,1,1);replacement.Parent=empty
for _=1,18 do lod:Update(.2)end
chk(lod.entries[building].Clone~=stableClone);eq(lod.entries[building].CloneSource,replacement);eq(lod:GetVisibleArt(building),lod.entries[building].Clone)
lod.entries[building].Clone:Destroy()
for _=1,24 do lod:Update(.2)end
chk(lod.entries[building].Clone~=nil and lod.entries[building].Clone.Parent~=nil,"lost clone recovered at bounded retry without camera motion")
cam.CFrame=r.CFrame.new(300,3,0)
for _=1,10 do lod:Update(.2)end
chk(math.abs(old.LocalTransparencyModifier-.2)<1e-5 and math.abs(missed.LocalTransparencyModifier-.45)<1e-5,"near source visible, original modifier exact")
chk(lod.entries[building].State~="Hidden","no structural silhouette removal")
lod:Stop();eq(lod:GetVisibleArt(building),nil);eq(next(lod.entries),nil);eq(next(lod.partOwners),nil);chk(math.abs(npart.LocalTransparencyModifier-.2)<1e-5)

-- Genuine-shaped native R15 fixture, identical route and clocks for two
-- presentations: real conservative frustum vs unsupported-projection fail-open.
local bodyNames={"HumanoidRootPart","Head","UpperTorso","LowerTorso","LeftUpperArm","LeftLowerArm","LeftHand","RightUpperArm","RightLowerArm","RightHand","LeftUpperLeg","LeftLowerLeg","LeftFoot","RightUpperLeg","RightLowerLeg","RightFoot"}
local joints={"Root","Neck","Waist","LeftShoulder","LeftElbow","LeftWrist","RightShoulder","RightElbow","RightWrist","LeftHip","LeftKnee","LeftAnkle","RightHip","RightKnee","RightAnkle"}
local rig=r.Instance.new("Model");rig.Name="Visitor_Casual_A";rig:SetAttribute("TT_GenuineR15Visitor",true)
local h=r.Instance.new("Humanoid");h.RigType=r.Enum.HumanoidRigType.R15;h.Parent=rig
for _,name in ipairs(bodyNames)do local p=r.Instance.new(if name=="HumanoidRootPart"then"Part"else"MeshPart");p.Name=name;p.Size=v(1,1,1);p.Parent=rig end
for i,name in ipairs(joints)do local j=r.Instance.new("Motor6D");j.Name=name;j.Part0=rig.HumanoidRootPart;j.Part1=rig:FindFirstChild(bodyNames[i+1]);j.Parent=rig.HumanoidRootPart end
rig.PrimaryPart=rig.HumanoidRootPart;local av=r.Instance.new("Folder");rig.Parent=av
local V=load("VisitorPresentation")
local cp=W.PlotCenters.Plot01.Position+v(0,4,-49)
local viewer={CFrame=r.CFrame.lookAt(cp,cp+v(0,0,1)),ViewportSize=r.Vector2.new(1280,720),FieldOfView=70,DiagonalFieldOfView=110,FieldOfViewMode={Name="Vertical"},ProjectionType={Name="Perspective"},ViewStretch=1}
local vm1,vm2=0,0;local rx1,rx2=0,0;local vr=false
local function make(optimized)
 return V.new({mobile=false,worldProvider=function()return world end,templatesProvider=function()return av end,
  cameraProvider=function()return viewer end,vrProvider=function()if optimized then return vr else return nil end end,
  poseAdapter=function(model,cf)if optimized then vm1+=1 else vm2+=1 end;model.PrimaryPart.CFrame=cf end,
  onReaction=function()if optimized then rx1+=1 else rx2+=1 end end})
end
local a,z=make(true),make(false)
local function checkParity()
 eq(a.visibleCount,z.visibleCount)
 for i,e in pairs(a.pool)do
  local q=z.pool[i]
  if e.sample and q.sample then
   chk(math.abs(e.stateTime-q.stateTime)<1e-7,"exact continuous route time")
   chk((e.sample.Position-q.sample.Position).Magnitude<1e-5,"same actual route world position")
   chk((e.lastPose.Position-q.lastPose.Position).Magnitude<1e-5,"same cosmetic root path")
   chk((e.lastPose.LookVector-q.lastPose.LookVector).Magnitude<1e-5,"same continuous rotation")
   eq(e.label.Enabled,q.label.Enabled);eq(e.bubble.Enabled,q.bubble.Enabled)
   if e.poseAwake then eq(e.lastCommittedPose,e.lastPose,"awake pose immediately committed")end
   if (e.lastPose.Position-cp).Magnitude<=18 then chk(e.poseAwake,"all near visitor feedback/pose preserved")end
  end
 end
end
for _=1,120 do a:Update(1/60);z:Update(1/60);a:ApplyPoses();z:ApplyPoses()end
eq(a.visibleCount,8);eq(z.visibleCount,8);checkParity()
local prepared=a.prepared;local route=a.routes[1]
viewer.CFrame=r.CFrame.lookAt(cp,cp-v(0,0,1));vm1=0;vm2=0
for i=1,600 do a:Update(1/60);z:Update(1/60);a:ApplyPoses();z:ApplyPoses();if i%30==0 then checkParity()end end
chk(vm1<vm2*.70,"substantial actual behind-camera visitor pivot reduction with exact phase")
eq(a.prepared,prepared,"stable route candidate arrays not rebuilt");eq(a.routes[1],route,"stable route identity")
eq(rx1,rx2,"actual proximity reaction callbacks unchanged")
-- Rapid reorientation and unsupported/VR projection wake on the next update.
viewer.CFrame=r.CFrame.lookAt(cp,cp+v(0,0,1));a:Update(1/60);z:Update(1/60);checkParity()
for _,e in pairs(a.pool)do chk(e.poseAwake,"front-facing active visitors immediately animate")end
viewer.CFrame=r.CFrame.lookAt(cp,cp-v(0,0,1));vr=true;a:Update(.02);z:Update(.02)
for _,e in pairs(a.pool)do chk(e.poseAwake,"VR fail-open")end
vr=false
-- Same public revision actual marker coordinate/removal/restoration must invalidate.
local wing=world.Plots.Plot01.Rooms.ReefWing;local wp=wing.VisitorPath.Point01
wp.Position+=v(.75,0,0);a:_refresh(cp)
chk(a.prepared~=prepared,"actual same-revision moved path marker invalidates cache")
local ready=a.prepared
wp.Parent=nil;a:_refresh(cp);chk(a.prepared~=ready,"same-revision removed marker invalidates route")
wp.Parent=wing.VisitorPath;a:_refresh(cp)
chk(a.prepared~=ready and #a.prepared==10,"late real waypoint restores all ten routes")
a:Stop();z:Stop();eq(next(a.pool),nil);eq(next(z.pool),nil)
world:Destroy();root:Destroy();print("Actual LOD/visitor performance and stream/pose parity: "..n.." checks passed")
