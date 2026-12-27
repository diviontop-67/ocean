-- Real SubCaptureClient draw loop, deterministic camera track, six actual
-- manifest-root carrier markers, accepted CreatureRules DTOs. The only
-- simulated native operations are model pivot/bones and camera projection.
-- Optional first arg: path to frozen original checkout for same-route counts.
local fs=require("@lune/fs");local luau=require("@lune/luau");local rb=require("@lune/roblox");local process=require("@lune/process")
local V,V2,CF=rb.Vector3,rb.Vector2,rb.CFrame
CFrame,Vector3,Instance=rb.CFrame,rb.Vector3,rb.Instance
local Capture=require("../src/subcapture/CaptureRules")
local Catalog=require("../src/subcapture/CreatureCatalog")
local Creature=require("../src/subcapture/CreatureRules")
local Reaction=require("../src/subcapture/CreatureReactionVfxRules")
local Timing=require("../src/subcapture/CreatureVfxTiming")
local Pods=require("../src/submarine/SubmarinePodPresentation")
local Rig=require("../src/submarine/SubmarineVisualRig")
local Motion=require("../src/subcapture/CreatureMotion")
local Frustum=require("../src/overhaul_world/VisualFrustum")
local n=0;local function check(ok,msg)n+=1;assert(ok,msg or tostring(n))end
local sourcePath=if process.args[1]then process.args[1].."/src/subcapture/SubCaptureClient.luau"else "src/subcapture/SubCaptureClient.luau"
local baseline=process.args[1]~=nil
local src=fs.readFile(sourcePath)
local now=1800000000
local uid,worldId,trip,vehicle=18,"perf-world","perf-accepted-trip","perf-vehicle"
local services,modules={},{}
local namespace={WaitForChild=function(_,name)return name end}
local camera={CFrame=CF.new(0,-12,0),ViewportSize=V2.new(1280,720),FieldOfView=70,FieldOfViewMode={Name="Vertical"},
 ProjectionType={Name="Perspective"},ViewStretch=1}
local function updateProjection(x,y)
 camera.ViewportSize=V2.new(x,y);camera.DiagonalFieldOfView=math.deg(2*math.atan(math.tan(math.rad(camera.FieldOfView)*.5)*math.sqrt(1+(x/y)^2)))
end
updateProjection(1280,720)
function camera:WorldToViewportPoint(p)
 local q=self.CFrame:PointToObjectSpace(p);local d=-q.Z;local ty=math.tan(math.rad(self.FieldOfView)*.5);local tx=ty*self.ViewportSize.X/self.ViewportSize.Y
 if math.abs(d)<1e-6 then return V.new(0,0,0),false end
 local x=(.5+q.X/(2*d*tx))*self.ViewportSize.X;local y=(.5-q.Y/(2*d*ty))*self.ViewportSize.Y
 return V.new(x,y,d),d>0 and x>=0 and y>=0 and x<=self.ViewportSize.X and y<=self.ViewportSize.Y
end
local ws={CurrentCamera=camera}
function ws:GetAttribute(k)return if k=="TT_V12WorldSessionId"then worldId else nil end
function ws:GetServerTimeNow()return now end
local rootFolder=rb.Instance.new("Folder")
local nativeWorld={Name="WorldCollision"};local nativeTerrain={Name="Terrain"}
function ws:FindFirstChild(name)return if name=="TempestTideV12World"then nativeWorld else nil end
function ws:FindFirstChildOfClass(name)return if name=="Terrain"then nativeTerrain else nil end
local rays=0
function ws:Raycast(_,_,params)
 rays+=1;check(params.FilterType=="Include"and params.IgnoreWater==true and params.RespectCanCollide==true,"exact ray policy")
 return nil
end
local vr={VREnabled=false};local ui={TouchEnabled=false,KeyboardEnabled=true}
local player={UserId=uid,GetAttribute=function()return nil end}
local counters={Field=0,Pod=0,Motion=0,Writes=0}
local motion={Apply=function(...)
 counters.Motion+=1;local yes,writes=Motion.Apply(...);counters.Writes+=writes;return yes,writes
end,Reset=Motion.Reset}
modules={AquariumCatalog=require("../src/aquarium/AquariumCatalog"),VisualFrustum=Frustum,CaptureRules=Capture,CreatureCatalog=Catalog,CreatureArtTemplates=require("../src/subcapture/CreatureArtTemplates"),CreatureMotion=motion,CreatureVfxClient={},CreatureReactionVfxClient={},
 CreatureReactionVfxRules=Reaction,CreatureVfxTiming=Timing,ArcadeControlRules=require("../src/subcapture/ArcadeControlRules"),SubmarinePodPresentation=Pods}
services={ReplicatedStorage={WaitForChild=function()return namespace end},RunService={},Workspace=ws,UserInputService=ui,VRService=vr,GuiService={ReducedMotionEnabled=false},Players={LocalPlayer=player}}
local Client=luau.load(src,{environment={game={GetService=function(_,name)return services[name]end},require=function(name)return assert(modules[name],name)end,
 Vector3=V,Vector2=V2,CFrame=CF,Color3=rb.Color3,Enum={RaycastFilterType={Include="Include"}},RaycastParams={new=function()return {}end}}})()
local function fixtureRig(radius)
 -- Explicit test geometry: measured spherical envelope for an inert
 -- synthetic 12-bone rig; actual Motion.Apply updates the bone transforms.
 -- This does not pretend these are imported Roblox mesh/bone bounds.
 local es={}
 for i=1,12 do es[i]={Bone={Parent=true,Transform=CF.new()},Axis=V.yAxis,Base=CF.new()}end
 return {Entries=es,Groups={Tail={Entries=es,Kind="Tail",Index=1,Side=1}},VisualRadius=radius}
end
local function carrier(frame,owner,id,exp,pos)
 local m=rb.Instance.new("Model");m.Name="Carrier"..owner;m.Parent=rootFolder
 m:SetAttribute("TT_V12FrameId",frame);m:SetAttribute("TT_V12OwnerUserId",owner);m:SetAttribute("TT_V12VehicleId",id)
 m:SetAttribute("TT_V12VisualExpeditionId",exp);m:SetAttribute("TT_V12Phase","Flight")
 local root=rb.Instance.new("Part");root.Name="SubRoot";root.CFrame=CF.new(pos);root.Parent=m
 for name,spec in pairs(Rig.Get(frame).Nodes)do
  if name:match("_SpecimenCenter$")then local a=rb.Instance.new("Attachment");a.Name=name;a.CFrame=spec.IdleRoot;a.Parent=root end
 end
 return m,root
end
local function fish(id,species,pos)
 return Creature.New({Id=id,SpeciesId=species,ZoneId=if species=="MIREMAW"then "DeepGrotto"else "SunlitShelf",Position=pos,Center=pos,HalfExtents=V.new(120,35,120),SizeClass="Standard",Seed=17},now)
end
local function testMode(mobile)
 ui.TouchEnabled=mobile;ui.KeyboardEnabled=not mobile;vr.VREnabled=false;ws.CurrentCamera=camera
 updateProjection(if mobile then 844 else 1280,if mobile then 390 else 720)
 camera.CFrame=CF.new(0,-12,0)
 local localModel,root=carrier("GUPPY-01",uid,vehicle,trip,V.new(0,-12,0))
 local actor={OwnerUserId=uid,VehicleId=vehicle,Generation=1,FrameId="GUPPY-01",Phase="Flight",Pose=root.CFrame,Position=root.CFrame.Position,WorldSessionId=worldId,ExpeditionId=trip,WaterType="Freshwater"}
 local folder={Name="FixtureOnly"};local rows,requests={},0;local clearCount=0;local markerCalls=0;local markerAt=nil;local markerEnds=nil
 local c=setmetatable({O={VehicleState=function()return actor end,GetVehicleRoot=function()return root end,
  GetCaptureMarkers=function(r,id,owner)
   markerCalls+=1;check(id==vehicle and owner==uid and r==root,"winning transfer uses actual exact carrier")
   local contact=Rig.Compose(Rig.Get(actor.FrameId),Rig.Preset(Rig.Get(actor.FrameId),"Closed")).CaptureContact
   return {CaptureContact=r.CFrame*contact,DualNet=false,Phase="RETRIEVING",At=markerAt,EndsAt=markerEnds,Progress=.4}
  end,RequestRemote={FireServer=function()requests+=1 end}},
  State={},Visuals={},Folder=folder,RemoteRoots={},PodVisuals={},SonarBlips={},SnapRing={{},{},{},{},{},{}},GuideRing={},SonarRing={},Volume={},Anchor={},Tether={},
  Selected=nil,Sequence=0,ObservedExpedition=trip,SeenCaptureReceipts={},ControlVfx={Update=function()end},
  EncounterVfx={Update=function(_,r)rows=r end,Clear=function()clearCount+=1;rows={}end},
  _syncPods=function()end,_syncSonar=function()end,_publish=function()end},Client)
 local fishRows={};local fieldModels={};local podModels={}
 -- All start well behind the camera for a same-path maximum-offscreen test.
 for i=1,36 do
  local species=if i==36 then "MIREMAW"elseif i==4 then "DARTFIN"else "PEBBLEFIN"
  local e=fish("field-"..i,species,V.new((i%9-4)*2,-12,55+math.floor(i/9)*3))
  local radius=if species=="MIREMAW"then 26 else 4
  local native=rb.Instance.new("Part");native.Parent=rootFolder;native.Size=V.new(radius,radius,radius);native.Transparency=0;native.LocalTransparencyModifier=0
  local model={Parent=folder,Pose=CF.new(e.Position),Calls=0}
  function model:PivotTo(pose)counters.Field+=1;self.Calls+=1;self.Pose=pose;native.CFrame=pose end
  function model:GetPivot()return self.Pose end
  function model:Destroy()self.Parent=nil;native:Destroy()end
  c.Visuals[e.Id]={Model=model,Parts={native},Template=true,Highlight={},MotionPhase=0,LOD=0,Snapshot=Creature.Snapshot(e),LastSeen=now,Rig=fixtureRig(radius)}
  fieldModels[i]=model;fishRows[i]=e
 end
 local owners=0;local podCount=0
 local count=if mobile then {3,3,3,3,3,2}else {3,6,6,5,5,2}
 for i=1,6 do
  local own=if i==1 then uid else uid+i
  local r=root
  local frame="GUPPY-01"
  if i>1 then
   frame=if i==6 then "KRAKEN-04"else "TORTOISE-03"
   local _,remote=carrier(frame,own,"remote-"..i,"remote-trip-"..i,V.new((i-3)*4,-12,55+(i-2)*5));r=remote;c.RemoteRoots[own]=r
  end
  owners+=1
  local specimens={};local owned={[frame]={Rank=1,Modules={}}}
  for slot=1,count[i]do specimens[#specimens+1]={Id="actual-"..own.."-"..slot,SpeciesId="PEBBLEFIN",SizeClass="Standard",Location="Pod",Count=1,CapturedAt=slot}end
  if i==6 then specimens[#specimens+1]={Id="actual-boss",SpeciesId="MIREMAW",SizeClass="Standard",Location="Pod",Count=1,CapturedAt=50}end
  -- Actual publication code derives marker identity only from a genuine
  -- native-shaped owner DTO. No client cargo grants or writes.
  Pods.Publish(r,{ActiveFrame=frame,OwnedFrames=owned,Specimens=specimens,PodCapacity=count[i],LargePodCapacity=if i==6 then 1 else 0})
  for _,slot in ipairs(Pods.Slots(r))do
   local species=r:GetAttribute("TT_PodSpecies_"..slot)
   if species then
    local pose,attachment=Pods.MarkerPose(r,slot);check(typeof(pose)=="CFrame"and attachment~=nil,"exact imported marker")
    local model={Pose=pose,Calls=0,Parent=true}
    function model:PivotTo(cf)counters.Pod+=1;self.Calls+=1;self.Pose=cf end
    function model:Destroy()self.Parent=nil end
    local key=tostring(own).."/"..tostring(slot)
    c.PodVisuals[key]={Model=model,Attachment=attachment,Slot=slot,SpeciesId=species,OwnerUid=own,Rig=fixtureRig(if species=="MIREMAW"then 3 else 1.5),LastRenderedPosition=pose.Position}
    podModels[#podModels+1]={Model=model,Root=r,Slot=slot,Owner=own,Species=species,Attachment=attachment}
    podCount+=1
   end
  end
 end
 check(owners==6 and podCount==(if mobile then 18 else 28),"actual six-carrier device cap")
 local expectedAuthority={}
 for _,pod in ipairs(podModels)do
  expectedAuthority[pod]={Species=pod.Root:GetAttribute("TT_PodSpecies_"..pod.Slot),Count=pod.Root:GetAttribute("TT_PodCount_"..pod.Slot),CFrame=pod.Attachment.CFrame}
 end
 local function refresh(phase,target)
  c.State={ServerTime=now,Phase=phase or "IDLE",FrameId=actor.FrameId,SessionId=trip,ExpeditionId=trip,WorldSessionId=worldId,Sequence=0,Target=target and Creature.Snapshot(target)or nil}
  for i,e in ipairs(fishRows)do
   local x=c.Visuals[e.Id]
   if x then x.Snapshot=Creature.Snapshot(e);x.LastSeen=now end
  end
 end
 local function step(phase,target)
  now+=1/60;refresh(phase,target);c:_draw()
  check(c.State.SessionId==trip and c.Sequence==0 and requests==0,"draw can't grant or send capture")
 end
 local function measure(name,frames,camFn)
  local b=table.clone(counters)
  for j=1,frames do camFn(j);step()end
  local d={Field=counters.Field-b.Field,Pod=counters.Pod-b.Pod,Motion=counters.Motion-b.Motion,Writes=counters.Writes-b.Writes}
  print((if baseline then "original "else"candidate ")..(if mobile then "mobile "else"desktop ")..name,d.Field,d.Pod,d.Motion,d.Writes)
  if baseline then check(d.Field==frames*36 and d.Pod==frames*podCount,"same-route original full update calls") end
  return d
 end
 -- Warm exact rendered positions once before the matched 120-frame measurements.
 step();step()
 local behind=measure("rear 120f",120,function()camera.CFrame=CF.new(0,-12,0)end)
 if not baseline then
  check(behind.Field<=120*2,"quiet ordinary rear-only fish should sleep")
  check(behind.Pod<=120*5,"remote ordinary rear-only pods should sleep")
 end
 -- Returning instantly to the opposite visible camera front forces all
 -- ordinary fish and actual marker pods awake on that first draw.
 local calls=fieldModels[1].Calls;camera.CFrame=CF.new(0,-12,0)*CF.Angles(0,math.pi,0);step()
 check(fieldModels[1].Calls==calls+1,"first rendered front frame wakes fish")
 local front=measure("front 120f",120,function()camera.CFrame=CF.new(0,-12,0)*CF.Angles(0,math.pi,0)end)
 check(front.Field==120*36 and front.Pod==120*podCount,"all actual visible subjects awake")
 local edge=measure("edge 120f",120,function()camera.CFrame=CF.new(0,-12,0)*CF.Angles(0,math.pi*.5,0)end)
 if not baseline then check(edge.Field<=120*2 and edge.Pod<=120*5,"fully exterior side sweep sleeps ordinary cosmetics")end
 measure("yaw/viewport 120f",120,function(i)
  if mobile then if i%3==0 then updateProjection(640,360)elseif i%3==1 then updateProjection(720,320)else updateProjection(844,390)end end
  camera.CFrame=CF.new(0,-12,0)*CF.Angles(0,if i%2==0 then math.pi else 0,0)
 end)
 -- VR and unknown camera optics cannot silently disable visible motion.
 camera.CFrame=CF.new(0,-12,0);vr.VREnabled=true
 local vrCounts=measure("VR fail-open 30f",30,function()end);check(vrCounts.Field==30*36 and vrCounts.Pod==30*podCount)
 vr.VREnabled=false;camera.ViewStretch=1.05
 local invalid=measure("invalid projection 30f",30,function()end);check(invalid.Field==30*36 and invalid.Pod==30*podCount)
 camera.ViewStretch=1
 -- Stale selected/current target and claim/transfer are full-rate even
 -- on the rear camera (a player can orbit while an authoritative action runs).
 c.Selected=fishRows[1].Id;local old=fieldModels[1].Calls;step();check(fieldModels[1].Calls==old+1,"explicit selection protected")
 c.Selected=nil;actor.Phase="Capture";localModel:SetAttribute("TT_V12Phase","Capture")
 old=fieldModels[2].Calls;step("AIM",fishRows[2]);check(fieldModels[2].Calls==old+1,"actual target protected")
 local claim=fishRows[3];check(Creature.Claim(claim,"exact-claim",uid,now,nil,"Stabilizing",vehicle,trip,actor.FrameId))
 old=fieldModels[3].Calls;step("CHALLENGE",claim);check(fieldModels[3].Calls==old+1 and markerCalls==0 and c.ReceiptCue==nil,"stabilizing always visible, no premature transfer")
 markerAt=now;markerEnds=now+.8
 check(Creature.BeginRetrieve(claim,"exact-claim",uid,markerAt,markerEnds,vehicle,trip,actor.FrameId))
 old=fieldModels[3].Calls;step("RETRIEVING",claim)
 check(fieldModels[3].Calls==old+1 and markerCalls==1 and c.ReceiptCue==nil,"actual winning transfer kept full rate, never fabricated success")
 check(Creature.Release(claim,"exact-claim",now+.04))
 -- Actual timed attack state from CreatureRules: not an inferred cosmetic
 -- cue. Camera away cannot stop this server-confirmed threat's own motion.
 local threat=fishRows[4];threat.NextAttackAt=now
 local remoteActor={UserId=99,OwnerUserId=99,VehicleId="remote-threat",ExpeditionId="remote-trip",Generation=1,WaterType="Freshwater",Phase="Flight",
  Position=threat.Position+V.new(0,0,-6),Speed=3}
 Creature.Step(threat,now+.1,remoteActor,function()return remoteActor end,{Clear=function()return true end,ValidPosition=function()return true end,Damage=function()return true end})
 check(threat.State=="TELL" and threat.Telegraph~=nil,"actual server TELL")
 old=fieldModels[4].Calls;actor.Phase="Flight";localModel:SetAttribute("TT_V12Phase","Flight");step()
 check(fieldModels[4].Calls==old+1,"actual warning retained behind camera")
 local tell=false;for _,row in ipairs(rows)do if row.Id==threat.Id and row.Mode=="TELL" and row.Radius==threat.Telegraph.Radius then tell=true end end
 check(tell,"actual accepted offscreen warning descriptor/radius unchanged")
 -- Marker removal while its presentation sleeps must evict that row.
 local remotePod=podModels[4];local marker=remotePod.Attachment;marker.Parent=nil
 step();check(remotePod.Model.Parent==nil,"streamed-out marker can't leave stale pod")
 -- All other actual public marker state is preserved across cosmetic work.
 for _,pod in ipairs(podModels)do if pod~=remotePod then
  local proof=expectedAuthority[pod];check(pod.Root:GetAttribute("TT_PodSpecies_"..pod.Slot)==proof.Species and pod.Root:GetAttribute("TT_PodCount_"..pod.Slot)==proof.Count and pod.Attachment.CFrame==proof.CFrame,"no authority or native marker mutation")
 end end
 root=nil;c:_draw();check(next(c.Visuals)==nil and c.ObservedExpedition==nil and clearCount==1,"streamed-out local carrier immediately clears field/selection")
 check(requests==0 and c.ReceiptCue==nil,"no gameplay authority via drawing")
 rootFolder:ClearAllChildren()
end
testMode(true);testMode(false);rootFolder:Destroy()
print("V12 independent six-owner actual capture camera sweep:",n,"assertions")
