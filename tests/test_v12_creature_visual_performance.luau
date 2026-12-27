--!nonstrict
-- Actual presentation sources with explicit native-shaped camera, cloned
-- native Instances and Lune adapters for engine-only model pivot/scale.
-- Counts Lua operations, not actual rendered FPS/GPU/native import quality.
local rb=require('@lune/roblox');local fs=require('@lune/fs');local luau=require('@lune/luau')
local V,V2,CF=rb.Vector3,rb.Vector2,rb.CFrame
CFrame,Vector3,Instance=rb.CFrame,rb.Vector3,rb.Instance
local F=require('../src/overhaul_world/VisualFrustum')
local Motion=require('../src/subcapture/CreatureMotion')
local Creature=require('../src/subcapture/CreatureRules')
local Catalog=require('../src/subcapture/CreatureCatalog')
local Pods=require('../src/submarine/SubmarinePodPresentation')
local Rig=require('../src/submarine/SubmarineVisualRig')
local World=require('../src/overhaul_world/WorldConfig')
local EXRules=require('../src/overhaul_world/AquariumExhibitRules')
local Reaction=require('../src/subcapture/CreatureReactionVfxRules')
local Timing=require('../src/subcapture/CreatureVfxTiming')
local Capture=require('../src/subcapture/CaptureRules')
local n=0;local function check(x,m)n+=1;assert(x,m or tostring(n))end
local function eq(a,b,m)check(a==b,(m or '')..' actual '..tostring(a)..' expected '..tostring(b))end
local function close(a,b)check((a.Position-b.Position).Magnitude<.0001 and (a.LookVector-b.LookVector).Magnitude<.0001 and (a.UpVector-b.UpVector).Magnitude<.0001,'current absolute pose matches uninterrupted computation')end
local function camera(pose,aspect)
 aspect=aspect or 16/9;local fov=70
 return {CFrame=pose,ViewportSize=V2.new(aspect*720,720),FieldOfView=fov,DiagonalFieldOfView=math.deg(2*math.atan(math.tan(math.rad(fov)*.5)*math.sqrt(1+aspect^2))),FieldOfViewMode={Name='Vertical'},ProjectionType={Name='Perspective'},ViewStretch=1}
end
local function cameraAway(cam,position)
 cam.CFrame=CF.new(position)
end
local function cameraBack(cam,position)
 cam.CFrame=CF.new(position)*CF.Angles(0,math.pi,0)
end
-- Actual radius function on synthetic native-shaped skinned hierarchy with
-- nonzero bone translations and a root-offset bbox. The geometry bound is
-- conservative for every transformed rest vertex and actual pose sample.
local function makeRig(size,boneCount,offset)
 offset=offset or V.zero
 local part={CFrame=CF.new(offset),Parent=true};function part:IsA(k)return k=='BasePart'end
 local all={part};local entries={};local groups={}
 local parent=part;local p=offset
 for i=1,boneCount do
  local step=V.new(.05,if i%2==0 then .01 else -.01,0);p+=step
  local bone={Name='Tail_01',Parent=parent,CFrame=CF.new(step),Transform=CF.new(),WorldCFrame=CF.new(p)}
  function bone:IsA(k)return k=='Bone'end
  all[#all+1]=bone;entries[i]={Bone=bone,Axis=V.yAxis,Base=CF.new()};parent=bone
 end
 local model={GetPivot=function()return CF.new()end,GetBoundingBox=function()return CF.new(offset),size end,GetDescendants=function()return all end}
 local rad=assert(Motion.VisualRadius(model));groups.Tail={Entries=entries,Kind='Tail',Index=1,Side=1}
 return {Entries=entries,Groups=groups,Overflow=false,VisualRadius=rad},model,all
end
local rig,radModel,radNodes=makeRig(V.new(4,2,1.5),12,V.new(1,.3,.2))
local radius=rig.VisualRadius;check(radius>V.new(4,2,1.5).Magnitude*.5+1)
for ti=1,120 do
 local t=ti/30;Motion.Apply(rig,'DARTFIN',t,1.2,'ACTIVE',1.7,false,false,30)
 local animated=radNodes[1].CFrame
 for i=2,#radNodes do
  local b=radNodes[i];animated=animated*b.CFrame*b.Transform
  for _,sgn in ipairs({-1,1})do
   local corner=V.new(1+sgn*2,.3+sgn*1,.2+sgn*.75)
   local deformed=animated:PointToWorldSpace(b.WorldCFrame:PointToObjectSpace(corner))
   check(deformed.Magnitude<=radius+.0001,'measured articulated chain contains actual transformed sample')
  end
 end
end
local badParent=radNodes[2].Parent;radNodes[2].Parent={IsA=function()return false end};check(Motion.VisualRadius(radModel)==nil,'unknown native hierarchy fails open');radNodes[2].Parent=badParent
check(Motion.VisualRadius({GetPivot=function()return CF.new()end,GetDescendants=function()return {}end,GetBoundingBox=function()return CF.new(),V.zero end})==nil,'zero mesh bound fails open')
-- Shared synthetic bone writes use actual Motion.Apply and exact stable
-- timestamps, no mocked animation phase or skipped authoritative state.
local player={UserId=18,GetAttribute=function()return nil end}
local uid=player.UserId;local sid='visual-perf-world';local trip='visual-perf-trip';local vehicle='visual-perf-carrier'
local now=1800000000;local cam=camera(CF.new(0,-8,5));local vr={VREnabled=false};local bindMap={};local binds,unbinds=0,0
local function signal()return {Connect=function(_,fn)return {Disconnect=function()end,Fire=fn}end}end
local Run={}
function Run:BindToRenderStep(name,priority,fn)check(bindMap[name]==nil,'unique binding');eq(priority,rb.Enum.RenderPriority.Camera.Value+2);bindMap[name]=fn;binds+=1 end
function Run:UnbindFromRenderStep(name)check(bindMap[name]~=nil,'exact owned unbind');bindMap[name]=nil;unbinds+=1 end
local ns={WaitForChild=function(_,name)return name end}
local ws={CurrentCamera=cam}
function ws:GetAttribute(k)return if k=='TT_V12WorldSessionId'then sid else nil end
function ws:GetServerTimeNow()return now end
function ws:FindFirstChild()return nil end
function ws:FindFirstChildOfClass()return nil end
local nativeRoot=rb.Instance.new('Folder')
local currentCounters
local function countApply(...)
 currentCounters.Motion+=1;local ok,writes=Motion.Apply(...);currentCounters.Bones+=writes;return ok,writes
end
local function factory()return {Update=function()end,Clear=function()end,Destroy=function()end}end
local modules={AquariumCatalog=require("../src/aquarium/AquariumCatalog"),VisualFrustum=F,CaptureRules=Capture,CreatureCatalog=Catalog,CreatureArtTemplates=require("../src/subcapture/CreatureArtTemplates"),CreatureMotion={Bind=Motion.Bind,Reset=Motion.Reset,Apply=countApply},CreatureVfxClient={new=factory},CreatureReactionVfxClient={new=factory},CreatureReactionVfxRules=Reaction,CreatureVfxTiming=Timing,ArcadeControlRules=require('../src/subcapture/ArcadeControlRules'),SubmarinePodPresentation=Pods}
local services={ReplicatedStorage={WaitForChild=function()return ns end},RunService=Run,Workspace=ws,UserInputService={TouchEnabled=false,KeyboardEnabled=true},GuiService={ReducedMotionEnabled=false},Players={LocalPlayer=player},VRService=vr}
local env={game={GetService=function(_,name)return services[name]end},require=function(name)return assert(modules[name],name)end,Instance=rb.Instance,Enum=rb.Enum,Vector3=V,Vector2=V2,CFrame=CF,Color3=rb.Color3,UDim2=rb.UDim2,UDim=rb.UDim}
local Client=luau.load(fs.readFile('src/subcapture/SubCaptureClient.luau'),{environment=env})()
local opts={RequestRemote={},StateRemote={OnClientEvent=signal()},AllowFallback=true,Parent=nativeRoot}
local c1,c2=Client.new(opts),Client.new(opts)
check(c1.RenderName~=c2.RenderName and bindMap[c1.RenderName]and bindMap[c2.RenderName]);eq(binds,2)
c1:Destroy();eq(unbinds,1);check(bindMap[c2.RenderName]~=nil);c2:Destroy();eq(unbinds,2);eq(next(bindMap),nil)
local function carrier(frame,owner,vehicleId,exp,position)
 local model=rb.Instance.new('Model');model.Parent=nativeRoot
 model:SetAttribute('TT_V12FrameId',frame);model:SetAttribute('TT_V12OwnerUserId',owner);model:SetAttribute('TT_V12VehicleId',vehicleId);model:SetAttribute('TT_V12VisualExpeditionId',exp);model:SetAttribute('TT_V12Phase','Flight')
 local root=rb.Instance.new('Part');root.Name='SubRoot';root.CFrame=CF.new(position);root.Parent=model
 for name,node in pairs(Rig.Get(frame).Nodes)do if name:match('_SpecimenCenter$')then local a=rb.Instance.new('Attachment');a.Name=name;a.CFrame=node.IdleRoot;a.Parent=root end end
 return model,root
end
local function makeFish(id,species,pos)
 local e=Creature.New({Id=id,SpeciesId=species,ZoneId=if species=='MIREMAW'then 'DeepGrotto'elseif species=='ANCHORJAW'then 'Rootmaze'else 'SunlitShelf',Position=pos,Center=pos,HalfExtents=V.new(100,40,100),SizeClass='Standard',Seed=7},now)
 return e
end
local function captureScenario(enabled)
 currentCounters={Field=0,Pod=0,Motion=0,Bones=0};now=1800000000;vr.VREnabled=not enabled;cameraAway(cam,V.new(0,-8,5))
 local carrierModel,root=carrier('GUPPY-01',uid,vehicle,trip,V.new(0,-12,0))
 local actor={OwnerUserId=uid,VehicleId=vehicle,Generation=1,FrameId='GUPPY-01',Phase='Flight',Pose=root.CFrame,WorldSessionId=sid,ExpeditionId=trip}
 local rows={};local destroyed=0
 local c=setmetatable({O={VehicleState=function()return actor end,GetVehicleRoot=function()return root end},
  State={},Visuals={},PodVisuals={},Folder=nativeRoot,RemoteRoots={},SonarBlips={},SnapRing={},GuideRing={},SonarRing={},Volume={},Anchor={},Tether={},
  ObservedExpedition=trip,Sequence=0,SeenCaptureReceipts={},ControlVfx={Update=function()end},EncounterVfx={Update=function(_,r)rows=r end,Clear=function()end},_syncPods=function()end,_publish=function()end},Client)
 local function addFish(e)
  local wrapper={Parent=nativeRoot,Pose=CF.new(e.Position),Calls=0}
  function wrapper:PivotTo(pose)self.Pose=pose;self.Calls+=1;currentCounters.Field+=1 end
  function wrapper:GetPivot()return self.Pose end
  function wrapper:Destroy()self.Parent=nil;destroyed+=1 end
  local part={LocalTransparencyModifier=0,Transparency=0,Parent=nativeRoot}
  local fishRig=makeRig(V.new(3.1,1,.8),48)
  local x={Model=wrapper,Parts={part},Highlight={},MotionPhase=.85,LOD=0,Rig=fishRig,Snapshot=Creature.Snapshot(e),LastSeen=now}
  c.Visuals[e.Id]=x;return x
 end
 local entities={}
 for i=1,36 do local e=makeFish('behind-'..i,'PEBBLEFIN',V.new((i%9)*1.4,-8,42+math.floor(i/9)*3));entities[i]=e;addFish(e)end
 local remote={}
 for ci=1,4 do
  local m,root2=carrier('TORTOISE-03',99+ci,'vehicle-'..ci,'trip-'..ci,V.new(ci*3,-8,54));remote[ci]=m
  for slot=1,7 do
   local pose,attachment=Pods.MarkerPose(root2,slot);check(attachment~=nil)
   local wrapper={Parent=nativeRoot,Calls=0,Pose=pose};function wrapper:PivotTo(at)self.Pose=at;self.Calls+=1;currentCounters.Pod+=1 end
   function wrapper:Destroy()self.Parent=nil;destroyed+=1 end
   local podRig=makeRig(V.new(1,.5,.3),48)
   c.PodVisuals[ci..'/'..slot]={Attachment=attachment,Model=wrapper,OwnerUid=99+ci,SpeciesId='PEBBLEFIN',Slot=slot,Rig=podRig,LastRenderedPosition=pose.Position}
  end
 end
 local function step()
  now+=1/60;c.State={ServerTime=now,Phase='IDLE',FrameId=actor.FrameId,SessionId=trip,ExpeditionId=trip,WorldSessionId=sid,Sequence=0}
  for i,e in ipairs(entities)do e.Position+=V.new(.012,0,0);e.Velocity=V.new(.72,0,0);local x=c.Visuals[e.Id];if x then x.Snapshot=Creature.Snapshot(e);x.LastSeen=now end end
  c:_draw()
 end
 for i=1,120 do step()end
 local off=table.clone(currentCounters)
 if enabled then check(off.Field<=36 and off.Pod==0 and off.Motion<=36 and off.Bones<=36*48,'all rude-offscreen cruising models sleep after first mandatory pose')
 else eq(off.Field,4320);eq(off.Pod,3360);eq(off.Motion,7680);eq(off.Bones,152064)end
 cameraBack(cam,V.new(0,-8,5));step()
 local poses={};local bones={}
 for id,x in pairs(c.Visuals)do poses[id]=x.Model.Pose;bones[id]=x.Rig.Entries[8].Bone.Transform;check(x.Parts[1].LocalTransparencyModifier==0 and x.Model.Parent==nativeRoot)end
 for id,x in pairs(c.PodVisuals)do poses[id]=x.Model.Pose;bones[id]=x.Rig.Entries[8].Bone.Transform;check(x.Model.Parent==nativeRoot)end
 if enabled then eq(currentCounters.Field-off.Field,36,'yaw immediately commits all current field poses');eq(currentCounters.Pod-off.Pod,28,'yaw immediately commits all current pod poses')end
 -- Genuine selection/claim/target/active boss/attack continue while behind.
 cameraAway(cam,V.new(0,-8,5));step()
 local selected=c.Visuals[entities[1].Id];local target=c.Visuals[entities[2].Id];local claimed=c.Visuals[entities[3].Id]
 c.Selected=entities[1].Id;c.State.Target=Creature.Snapshot(entities[2]);check(Creature.Claim(entities[3],'claim',uid,now,nil,'Stabilizing',vehicle,trip,'GUPPY-01'));claimed.Snapshot=Creature.Snapshot(entities[3])
 local defensive=makeFish('actual-defensive','DARTFIN',V.new(0,-8,55));local threat={UserId=uid,OwnerUserId=uid,VehicleId=vehicle,ExpeditionId=trip,Generation=1,Phase='Flight',Position=defensive.Position+V.new(0,0,4),WaterType=defensive.WaterType,Speed=0}
 defensive.NextAttackAt=now;local cb={Clear=function()return true end,ValidPosition=function()return true end,Damage=function()return true end};Creature.Step(defensive,now,threat,function()return threat end,cb)
 check(defensive.State=='TELL'and defensive.Telegraph~=nil,'actual server attack tell');local d=addFish(defensive)
 local giant=addFish(makeFish('actual-giant','MIREMAW',V.new(0,-8,58)))
 local sb,tb,clb=selected.Model.Calls,target.Model.Calls,claimed.Model.Calls
 for _=1,3 do now+=1/60;c.State.ServerTime=now;c:_draw()end
 eq(selected.Model.Calls-sb,3);eq(target.Model.Calls-tb,3);eq(claimed.Model.Calls-clb,3);eq(d.Model.Calls,3);eq(giant.Model.Calls,3);check(#rows>0,'actual accepted telegraph retained facing away')
 local marker=c.PodVisuals['1/1'].Attachment;marker:Destroy();c:_draw();eq(c.PodVisuals['1/1'],nil,'stream-out retires sleeping pod')
 check(destroyed>=1)
 -- Unknown/VR view fails open without hiding any model.
 vr.VREnabled=true;local prev=currentCounters.Field;c:_draw();check(currentCounters.Field>prev+30)
 for _,m in ipairs(remote)do m:Destroy()end;carrierModel:Destroy()
 print('capture',enabled and 'cull' or 'fail-open',off.Field,off.Pod,off.Motion,off.Bones)
 return poses,bones,off
end
local a,ab,base=captureScenario(false);local b,bb,opt=captureScenario(true)
for id,at in pairs(a)do close(at,b[id]);close(ab[id],bb[id])end
check(opt.Field<base.Field*.02 and opt.Bones<base.Bones*.02,'measured synthetic capped draw reduction')
-- Real ambient clone + deterministic retained school, actual Frustum consumers.
local root=rb.Instance.new('Workspace');local sharedNames={WorldConfig='WorldConfig',VisualFrustum='VisualFrustum',AquariumExhibitRules='AquariumExhibitRules'}
local sharedModules={WorldConfig=World,VisualFrustum=F,AquariumExhibitRules=EXRules}
local env2={game={GetService=function(_,name)return if name=='VRService'then vr else nil end},workspace=root,require=function(name)return assert(sharedModules[name],name)end,script={Parent=sharedNames},Instance=rb.Instance,Enum=rb.Enum,Vector3=V,Vector2=V2,CFrame=CF,Color3=rb.Color3}
local P=luau.load(fs.readFile('src/overhaul_world/AmbientSchoolPresentation.luau'),{environment=env2})()
local Exhibit=luau.load(fs.readFile('src/overhaul_world/AquariumExhibitPresentation.luau'),{environment=env2})()
local schoolManifest=require('../src/underwater/UnderwaterAssetManifest')
local actualSchool=luau.load(fs.readFile('src/underwater/UnderwaterFishSchool.luau'),{environment={Vector3=V,CFrame=CF,Color3=rb.Color3,script={Parent={WaitForChild=function(_,name)return name end}},require=function()return schoolManifest end}})()
local templateRoot=rb.Instance.new('Folder')
for _,key in ipairs({'Fish_Pebblefin_A','Fish_Dartfin_A','Fish_Glowgill_A','Fish_Needlefin_A'})do
 for _,suffix in ipairs({'','_LOD1','_LOD2'})do local m=rb.Instance.new('MeshPart');m.Name=key..suffix;m.Size=V.new(5,2,1.5);m.Parent=templateRoot end
end
local function modelOps(counter)
 return {Bounds=function(m)local mesh=m:FindFirstChildWhichIsA('BasePart',true);return mesh.CFrame,mesh.Size end,
  Scale=function(m,k)for _,node in ipairs(m:GetDescendants())do if node:IsA('BasePart')then node.Size*=k end end end,
  GetPivot=function()return CF.new()end,
  Pivot=function(m,pose)m:SetAttribute('FixturePose',pose);counter.Pivot+=1 end}
end
local function ambientScenario(enabled,mobile)
 now=1000;local viewCam=camera(CF.new(200,-12,15),mobile and 2.2 or 16/9);local actor=viewCam.CFrame.Position
 local counts={Pivot=0};local display=P.new({mobile=mobile,templatesProvider=function()return templateRoot end,schoolModule=actualSchool,cameraProvider=function()return viewCam end,actorPositionProvider=function()return actor end,now=function()return now end,vrProvider=function()return not enabled end,modelOps=modelOps(counts)})
 local function step()now+=1/60;display:Update(1/60)end
 for _=1,120 do step()end
 local prev=counts.Pivot;local centerTicks={};local centerPositions={};local models={}
 for id,e in pairs(display.entries)do
  check(e.Visible and e.VisualRadius and e.LastRenderedCenter,'actual cloned/fit rigid group bound');centerTicks[id]=e.Sim.SimTicks;centerPositions[id]=e.Sim:getCenter()
  for i,f in pairs(e.Fish)do check(f.Model.Parent==display.root);models[id..'/'..i]=f.Model end
 end
 check(prev>0 and display.visibleCount>0)
 local poses={};local ids={};for id in pairs(display.entries)do ids[#ids+1]=id end;table.sort(ids)
 for _,id in ipairs(ids)do
  local e=display.entries[id];local wasAsleep=e.Asleep;viewCam.CFrame=CF.lookAt(actor,e.Sim:getCenter());step()
  for i,f in pairs(e.Fish)do
   local expected=e.Sim:getFishTransform(i,now)*CF.Angles(0,math.pi/2,0)*f.Relative:Inverse()
   local actual=f.Model:GetAttribute('FixturePose');check(typeof(actual)=='CFrame')
   if enabled and wasAsleep then close(actual,expected);check(not e.Asleep,"view reentry wakes that group this update")end
   poses[id..'/'..i]=expected
  end
 end
 -- Approaching the real capture radius still hides decorative-only fish via
 -- existing distance policy, not camera orientation; actual fixed steps remain.
 actor=V.new(181,-10,135);step();local e=display.entries.ShelfBackgroundSchoolA;if e then check(not e.Visible,'existing near-decoy safety remains')end
 display:Stop();eq(next(display.entries),nil)
 print('ambient',mobile and 'mobile'or'desktop',enabled and 'cull'or'fail-open',prev,'pivots')
 return prev,centerTicks,centerPositions,poses
end
for _,mobile in ipairs({false,true})do
 local old,t0,p0,x0=ambientScenario(false,mobile);local new,t1,p1,x1=ambientScenario(true,mobile)
 check(new<old*.1,'measured ambient offscreen cosmetic work reduced')
 for id,steps in pairs(t0)do eq(t1[id],steps,'center physics unchanged');check((p0[id]-p1[id]).Magnitude<1e-5)end
 -- Both independent actual center+clock paths produce identical wake pose.
 for id,at in pairs(x0)do close(at,x1[id])end
end
-- Actual plot/tank naming and attributes; headless marker geometry.
local function exhibitScenario(enabled)
 now=500;local world=rb.Instance.new('Model');world.Name='FixtureWorld';world.Parent=root
 local plots=rb.Instance.new('Folder');plots.Name='Plots';plots.Parent=world
 local plot=rb.Instance.new('Model');plot.Name='Plot01';plot.Parent=plots;plot:SetAttribute('Occupied',true);plot:SetAttribute('PlotGeneration',1)
 local rooms=rb.Instance.new('Folder');rooms.Name='Rooms';rooms.Parent=plot;local room=rb.Instance.new('Model');room.Name='StarterHall';room.Parent=rooms;room:SetAttribute('Unlocked',true)
 local origin=World.GetPlot('Plot01').Position
 local tank=rb.Instance.new('Model');tank.Name='TankStarterA';tank.Parent=room;tank:SetAttribute('SpecimenSpeciesId','PEBBLEFIN');tank:SetAttribute('SpecimenSizeClass','Standard');tank:SetAttribute('SpecimenCount',3)
 local bounds=rb.Instance.new('Part');bounds.Name='FishBounds';bounds.CFrame=CF.new(origin+V.new(0,1,40));bounds.Position=bounds.CFrame.Position;bounds.Parent=tank
 bounds:SetAttribute('BoundsX',8);bounds:SetAttribute('BoundsY',4);bounds:SetAttribute('BoundsZ',5)
 local viewCam=camera(CF.new(origin));local counter={Pivot=0,Motion=0,Treat=0};local ops=modelOps(counter)
 local motion={Bind=function(m)local _,size=ops.Bounds(m);return makeRig(size,8)end,Apply=function(...)counter.Motion+=1;return Motion.Apply(...)end,Reset=Motion.Reset}
 local display=Exhibit.new({mobile=false,worldProvider=function()return world end,templatesProvider=function()return templateRoot end,cameraProvider=function()return viewCam end,now=function()return now end,vrProvider=function()return not enabled end,motion=motion,modelOps=ops,onTreat=function()counter.Treat+=1 end})
 display.running=true;local function step()now+=1/60;display:Update(1/60)end
 for i=1,120 do step()end
 local prev=counter.Pivot;local mprev=counter.Motion;local e=assert(display.entries[tank]);check(e.VisualRadius and #e.Fish==3 and e.LastRenderedCenter~=nil)
 -- Genuine treatment edge still publishes while every cosmetic sleeps.
 tank:SetAttribute('TreatActive',true);tank:SetAttribute('TreatEndsAt',now+10);step();eq(counter.Treat,1);step();eq(counter.Treat,1)
 cameraBack(viewCam,origin);step()
 local poses={};local bones={}
 for i,f in ipairs(e.Fish)do
  local actualPose=f.Model:GetAttribute('FixturePose');local actualBone=f.Motion.Entries[1].Bone.Transform
  check(f.Model.Parent==display.root)
  local p=EXRules.Sample(f.Fit,now,e.Phase,f.Index,false);local at=bounds.CFrame:PointToWorldSpace(V.new(p.X,p.Y,p.Z));local dir=bounds.CFrame:VectorToWorldSpace(V.new(p.HeadingX,0,p.HeadingZ))
  poses[i]=CF.lookAt(at,at+dir)*CF.Angles(0,math.pi/2,0)*f.Relative:Inverse()
  local rigNow=makeRig(V.new(1,1,1),8);Motion.Apply(rigNow,e.Species,now,e.Phase+f.Index,'EXHIBIT',.68,false)
  bones[i]=rigNow.Entries[1].Bone.Transform
  if enabled then close(actualPose,poses[i]);close(actualBone,bones[i])end
 end
 cameraAway(viewCam,origin);step();tank:SetAttribute('SpecimenSpeciesId',nil);step();eq(display.entries[tank],nil,'stored exhibit clears while facing away')
 for _,f in ipairs(e.Fish)do eq(f.Model.Parent,nil)end
 display:Stop();world:Destroy()
 print('exhibit',enabled and 'cull'or'fail-open',prev,'pivots',mprev,'motion calls')
 return prev,mprev,poses,bones
end
local ep,em,eposes,ebones=exhibitScenario(false);local qp,qm,qposes,qbones=exhibitScenario(true)
check(qp<ep*.1 and qm<em*.1);for i,at in ipairs(eposes)do close(at,qposes[i]);close(ebones[i],qbones[i])end
nativeRoot:Destroy();root:Destroy();templateRoot:Destroy()
print('V12 actual creature visual performance: '..n..' checks; baseline/cull counts above, no authoritative state edits or native FPS claim')
