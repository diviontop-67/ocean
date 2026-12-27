-- Actual native-shaped presentation, with the shared server coarse echo
-- constructor and accepted lure/telegraph DTOs. No Studio/art/asset claims.
local rb=require('@lune/roblox');local fs=require('@lune/fs');local luau=require('@lune/luau')
local V,CF=rb.Vector3,rb.CFrame
local R=require('../src/subcapture/CreatureReactionVfxRules')
local Cue=require('../src/subcapture/SonarCueRules')
local Lure=require('../src/subcapture/CreatureLureRules')
local Cook=require('../src/subcapture/CreatureRules')
local Attack=require('../src/subcapture/CreatureAttackRules')
local n=0;local function check(x,m)n+=1;assert(x,m or tostring(n))end
local now=1800000000;local uid=25;local trip='actual-ecology-trip';local worldId='ecology-world';local vehicle='actual-sub'
local ns={WaitForChild=function(_,name)return name end,FindFirstChild=function()return nil end}
local ws={CurrentCamera={CFrame=CF.new(0,-20,0)}}
function ws:GetServerTimeNow()return now end
function ws:GetAttribute(k)return if k=='TT_V12WorldSessionId'then worldId else nil end
local reduced=false;local player={UserId=uid,GetAttribute=function(_,k)return if k=='TT_ReducedMotion'then reduced else nil end}
local guiService={ReducedMotionEnabled=false}
local UIS={TouchEnabled=false,KeyboardEnabled=true}
local services={ReplicatedStorage={WaitForChild=function()return ns end},RunService={},Workspace=ws,UserInputService=UIS,GuiService=guiService,Players={LocalPlayer=player}}
local env={game={GetService=function(_,k)return services[k]end},require=function()return R end,Instance=rb.Instance,Vector3=V,Vector2=rb.Vector2,CFrame=CF,Color3=rb.Color3,UDim2=rb.UDim2,UDim=rb.UDim,Enum=rb.Enum}
local FX=luau.load(fs.readFile('src/subcapture/CreatureReactionVfxClient.luau'),{environment=env})()
local modules={AquariumCatalog=require("../src/aquarium/AquariumCatalog"),VisualFrustum=require("../src/overhaul_world/VisualFrustum"),CaptureRules=require('../src/subcapture/CaptureRules'),CreatureCatalog=require('../src/subcapture/CreatureCatalog'),CreatureArtTemplates=require("../src/subcapture/CreatureArtTemplates"),CreatureMotion=require('../src/subcapture/CreatureMotion'),CreatureVfxClient={},CreatureReactionVfxClient=FX,CreatureReactionVfxRules=R,CreatureVfxTiming=require('../src/subcapture/CreatureVfxTiming'),ArcadeControlRules=require('../src/subcapture/ArcadeControlRules'),SubmarinePodPresentation={}}
env.require=function(k)return assert(modules[k],k)end
local Client=luau.load(fs.readFile('src/subcapture/SubCaptureClient.luau'),{environment=env})()
local folder=rb.Instance.new('Folder');local model=rb.Instance.new('Model');model.Parent=folder
local root=rb.Instance.new('Part');root.Name='SubRoot';root.CFrame=CF.new(0,-20,0);root.Parent=model
local actor={OwnerUserId=uid,UserId=uid,VehicleId=vehicle,Generation=1,FrameId='GUPPY-01',Phase='Flight',Pose=root.CFrame,Position=root.CFrame.Position,WorldSessionId=worldId,ExpeditionId=trip,WaterType='Freshwater',ZoneId='SunlitShelf'}
local cScanAt;local sent={};local poseCalls=0;local allowRig=false;local published={}
local rigOptions={Mobile=false,TextureRegistry=function()return nil end}
local encounter=FX.new(folder,rigOptions)
local c=setmetatable({O={VehicleState=function()return actor end,GetVehicleRoot=function()return root end,OnAcceptedSonar=function(a,b,t)check(a==root and b==actor and t==cScanAt,'exact accepted live marker request');poseCalls+=1;return allowRig end,RequestRemote={FireServer=function(_,p)table.insert(sent,p)end}},State={},Visuals={},RemoteRoots={},PodVisuals={},Folder=folder,SonarBlips={},SnapRing={},GuideRing={},SonarRing={},Volume={},Anchor={},Tether={},ObservedExpedition=trip,Sequence=0,LastAckSequence=0,SeenCaptureReceipts={},ControlVfx={Update=function()end},EncounterVfx=encounter,_syncPods=function()end,_publish=function(self)table.insert(published,self:GetView())end},Client)
for i=1,12 do local p=rb.Instance.new('Part');p.Transparency=1;p.Parent=folder;table.insert(c.SonarRing,p)end
local function snap()c.State.ServerTime=now end
local function frame(t)c.State.ServerTime=t;now=t;c:_draw()end
local function state(at,orig,range,signals)
 return {ServerTime=now,Phase='IDLE',SessionId=trip,ExpeditionId=trip,WorldSessionId=worldId,FrameId=actor.FrameId,Sequence=0,SensorAvailable=true,SonarAt=at,SonarOrigin=orig,SonarRange=range,Sonar=signals,LureRecipes={PEBBLEFIN=true},LureReadyAt=0}
end
local origin=V.new(0,-20,0);local at=now;cScanAt=at
local near=assert(Cue.Echo(origin,origin+V.new(15,2,0),90,90,false,at,'Creature','Common','Calm','Small signal'))
local far=assert(Cue.Echo(origin,origin+V.new(0,-9,66),90,90,false,at,'Creature','Rare','Defensive','Medium signal'))
local bad=table.clone(near);bad.Id='hidden-fish';check(R.SonarEcho(bad,R.SonarWindow(state(at,origin,90,{}),now))==nil,'never use raw hidden ID')
local wrong=table.clone(near);wrong.ReturnAt=at;check(R.SonarEcho(wrong,R.SonarWindow(state(at,origin,90,{}),now))==nil,'wrong arrival denied')
local rows={near,far,bad,wrong};c.State=state(at,origin,90,rows);c:_syncSonar(c.State)
check(#c.SonarBlips==2,'only two exact accepted coarse responses')
local first=c.SonarBlips[1].Part;local second=c.SonarBlips[2].Part
check((first.CFrame.Position-(origin+near.Bearing)).Magnitude<.001 and (second.CFrame.Position-(origin+far.Bearing)).Magnitude<.001,'anonymous actual coarse positions only')
check(first.Transparency==1 and second.Transparency==1 and not c.SonarBlips[1].Gui.Enabled,'no echo before actual scan front')
c:_syncSonar(c.State);check(c.SonarBlips[1].Part==first,'duplicate accepted state not allocate')
frame(at+.03);check(poseCalls==1 and first.Transparency==1 and second.Transparency==1,'actual accepted scan starts, rig retry can wait')
allowRig=true;frame(at+.14);check(poseCalls==2 and first.Transparency==1,'physical marker accepts once on retry')
frame(near.ReturnAt+.001);check(first.Transparency<1 and second.Transparency==1 and c.SonarBlips[1].Gui.Enabled,'near echo appears on actual timed return only')
frame(far.ReturnAt+.001);check(second.Transparency<1 and poseCalls==2,'far echo delayed independently; no repeated physical scan')
frame(at+1.02);for _,p in ipairs(c.SonarRing)do check(p.Transparency==1,'single ring expired')end
frame(at+6.01);check(#c.SonarBlips==0 and first.Parent==nil and second.Parent==nil,'absolute accepted expiry frees blips')
-- World/owner identity no longer accepted: old scan may not leak into replacement.
now=at+10;at=now;cScanAt=at
local echo=assert(Cue.Echo(origin,origin+V.new(24,0,0),90,90,false,at,'Creature','Common','Calm','Small signal'))
c.State=state(at,origin,90,{echo});c:_syncSonar(c.State);check(#c.SonarBlips==1)
actor.VehicleId='replaced';frame(at+.3);check(#c.SonarBlips==0 and c.SonarScan==nil,'same-trip replacement denies stale sonar')
actor.VehicleId=vehicle
-- Actual server lure constructor + projected private descriptor, exact owner,
-- no party-visible target or fabricated catch. No input before active recipe.
now=at+10;c.State=state(nil,nil,nil,{});c.State.ServerTime=now
local result,sequence=c:Send('DeployLure',{SpeciesId='PEBBLEFIN'});check(result and sequence==1 and sent[1].SpeciesId=='PEBBLEFIN'and sent[1].SessionId==trip,'exact voluntary allowed lure request')
check(not c:Send('DeployLure',{SpeciesId='PEBBLEFIN',Position=origin}),'client cannot supply placement')
check(not c:Send('DeployLure',{SpeciesId='MIREMAW'}),'no protected/boss recipe')
c.State.LureReadyAt=now+45;check(not c:Send('DeployLure',{SpeciesId='PEBBLEFIN'}),'accepted cooldown')
c.State.LureReadyAt=0;c.State.Phase='CHALLENGE';check(not c:Send('DeployLure',{SpeciesId='PEBBLEFIN'}),'challenge untouched')
c.State.Phase='IDLE';check(c:_acceptAck({SessionId=trip,Sequence=sequence,Accepted=false,Reason='FixtureRejected'}),'actual matching rejection')
check(published[#published].LastRequestErrorSequence==sequence,'exact rejection serial')
local valid=assert(Lure.New(uid,actor,'PEBBLEFIN','actual-site',origin+V.new(0,0,-2),now));local dto=Lure.View(valid);dto.Generation=actor.Generation;dto.WorldSessionId=worldId
c.State.Lure=dto;frame(now+.20);local plume=encounter.Active['lure/'..dto.Id]
check(plume and plume.Used>0 and plume.Used<=9,'one accepted actual native plume')
frame(now+.1);check(encounter.Active['lure/'..dto.Id]==plume,'same accepted lure reuses pool')
for _,p in ipairs(plume.Parts)do if p.Transparency<.99 then check((p.CFrame.Position-dto.Position).Magnitude<2.2 and not p.CanQuery and not p.CanCollide,'localized noninteractive dressing')end end
reduced=true;frame(now+.1);local old={};for i,p in ipairs(plume.Parts)do old[i]=p.CFrame end
frame(now+.1);for i,p in ipairs(plume.Parts)do check(p.CFrame==old[i],'reduced motion fixed plume placement')end
reduced=false;actor.Phase='Capture';frame(now+.1);check(encounter.Active['lure/'..dto.Id]==nil,'no stale plume entering capture')
actor.Phase='Flight';dto.OwnerUserId=uid+1;frame(now+.1);check(encounter.Active['lure/'..dto.Id]==nil,'foreign lure denied')
dto.OwnerUserId=uid;dto.VehicleId='replaced';frame(now+.1);check(encounter.Active['lure/'..dto.Id]==nil,'replacement lure denied')
-- Accepted server boss geometry through actual render pool, including exact
-- frontal slab endpoints and genuine radial front. No prediction past snapshot.
local boss=Cook.New({Id='actual-boss',SpeciesId='MIREMAW',ZoneId='DeepGrotto',Position=V.new(0,-120,0),Center=V.new(0,-120,0),HalfExtents=V.new(80,30,80),SizeClass='Standard',Seed=7},99.9)
local bActor={UserId=uid,OwnerUserId=uid,VehicleId=vehicle,ExpeditionId=trip,Generation=1,Phase='Flight',Position=boss.Position+V.new(7,3,-6),WaterType=boss.WaterType,BrightLight=true,Speed=5}
local cb={Clear=function()return true end,ValidPosition=function()return true end,Damage=function()return true end,Hold=function()return true end,HoldMotion=function()return true end}
boss.NextAttackAt=100;boss.BossProgress=1;Cook.Step(boss,100,bActor,function()return bActor end,cb)
local bt=boss.Telegraph;check(bt.Kind=='Sweep'and bt.PulseCount==3 and bt.VerticalHalf==4.5,'actual later boss triple sweep slab')
local row=assert(R.Describe(Cook.Snapshot(boss),100.2,uid,bActor.Position,boss.Position,bActor));check(row.VerticalHalf==bt.VerticalHalf and row.AttackId==bt.AttackId and row.PulseIndex==1,'exact accepted actual attack identity')
encounter:Update({row},100.2,false);local set=encounter.Active[row.Id];local count=0
for _,p in ipairs(set.Parts)do if p.Transparency<.99 then count+=1;for _,point in ipairs({p.CFrame.Position+p.CFrame.LookVector*p.Size.Z*.5,p.CFrame.Position-p.CFrame.LookVector*p.Size.Z*.5})do local d=point-row.Origin;check(math.abs(d.Y)<=4.51 and V.new(d.X,0,d.Z).Magnitude<=row.Radius+.015 and V.new(d.X,0,d.Z):Dot(row.Direction)>=-.015,'render true frontal slab')end end end
check(count<=22 and count>=15,'readable bounded slab')
-- Accepted private boss beat validator rejects wrong trip and expired cues.
local snapBoss=Cook.Snapshot(boss);snapBoss.BossBeat={Kind='Clamp',StartedAt=100,EndsAt=100.45,OwnerUserId=uid,VehicleId=vehicle,ExpeditionId=trip}
check(R.BossBeat(snapBoss,bActor,100.2,uid).Kind=='Clamp','accepted private beat only')
check(not R.BossBeat(snapBoss,bActor,100.46,uid),'expired beat gone');bActor.ExpeditionId='new';check(not R.BossBeat(snapBoss,bActor,100.2,uid),'wrong trip denied')
-- Actual second pattern expanding MudBurst: renderer may retain the fixed
-- outer warning but every bright front chord uses the accepted current
-- radius, not a clock-only fabricated expansion.
local function giant(id,counter)
 local e=Cook.New({Id=id,SpeciesId='MIREMAW',ZoneId='DeepGrotto',Position=V.new(0,-120,0),Center=V.new(0,-120,0),HalfExtents=V.new(80,30,80),SizeClass='Standard',Seed=9},199.9)
 e.AttackCount=counter;e.NextAttackAt=200;return e
end
bActor.ExpeditionId=trip
local function advance(e,to)
 while e.LastAt<to-.1000001 do Cook.Step(e,e.LastAt+.1,bActor,function()return bActor end,cb)end
 Cook.Step(e,to,bActor,function()return bActor end,cb)
end
local mud=giant('mud-actual',1);bActor.Position=mud.Position+V.new(8,0,-3)
Cook.Step(mud,200,bActor,function()return bActor end,cb);local t=mud.Telegraph.ActiveAt
advance(mud,t);t+=.15;Cook.Step(mud,t,bActor,function()return bActor end,cb)
local mr=assert(R.Describe(Cook.Snapshot(mud),t,uid,bActor.Position,mud.Position,bActor));check(mr.Kind=='MudBurst'and mr.FrontRadius==mud.Telegraph.FrontRadius and mr.PriorRadius==mud.Telegraph.PriorRadius and mr.FrontRadius<mr.Radius,'actual distinct accepted expanding front')
encounter:Update({mr},t,false);local ms=encounter.Active[mr.Id];local frontLines=0
for _,p in ipairs(ms.Parts)do if p.Transparency<.99 and p.Shape==rb.Enum.PartType.Block then
 local a=p.CFrame.Position+p.CFrame.LookVector*p.Size.Z*.5;local z=p.CFrame.Position-p.CFrame.LookVector*p.Size.Z*.5
 local da=(a-mr.Origin).Magnitude;local dz=(z-mr.Origin).Magnitude
 if math.abs(da-mr.FrontRadius)<.02 then frontLines+=1;check(math.abs(dz-mr.FrontRadius)<.02,'true radial front chord')
 else check(math.abs(da-mr.Radius)<.02 and math.abs(dz-mr.Radius)<.02,'outer warning distinct from actual active front')end
end end
check(frontLines>=8 and ms.Used<=22,'actual front readable within fixed part count')
-- A real successful server hold has actual accepted choreography beats;
-- native VFX uses actual root surface only and never a guessed mouth pose.
local held=giant('hold-actual',2);bActor.Position=held.Position+V.new(2,.2,-4)
Cook.Step(held,200,bActor,function()return bActor end,cb);t=held.Telegraph.ActiveAt;advance(held,t)
for i=1,20 do if held.State=='HOLDING'then break end;t+=.04;Cook.Step(held,t,bActor,function()return bActor end,cb)end
check(held.State=='HOLDING'and held.HoldId~=nil,'actual server accepted hold')
local beats={};local endAt=held.HoldEndsAt
while t<endAt+.12 do
 local snap=Cook.Snapshot(held);local r=R.Describe(snap,t,uid,bActor.Position,held.Position,bActor)
 if r and r.Beat then
  beats[r.Beat.Kind]=true
  if r.Mode=='HOLDING'then
   check(r.HoldId==held.HoldId and r.HoldVehicleId==vehicle and r.HoldExpeditionId==trip,'hold exact actor/trip descriptor')
   local from=r.Origin;if (from-bActor.Position).Magnitude<.05 then from=bActor.Position+V.new(1,.3,0);r.Origin=from end
   r.Latch=R.RootSurface(CF.new(bActor.Position),V.new(5,4,6),from);check(r.Latch~=nil,'actual root-surface contact')
   encounter:Update({r},t,false);check(encounter.Active[r.Id].Used<=22,'accepted beat uses same bounded pool')
   r.Latch=nil;encounter:Update({r},t,false);check(encounter.Active[r.Id].Used==0,'missing actual contact no false bite')
  end
 end
 t+=.05;Cook.Step(held,t,bActor,function()return bActor end,cb)
end
for _,kind in ipairs({'Clamp','Lift','Roll','Dive','Release'})do check(beats[kind],'real accepted boss beat '..kind)end
-- Mobile and reduced mode use the identical accepted positions/expiry,
-- fewer parts but same fixed pool and no fake full-screen cloud.
local phone=FX.new(folder,{Mobile=true,TextureRegistry=function()return nil end});phone:Update({mr},200.2,true)
check(phone.Active[mr.Id].Used<=22 and phone.Allocated==1,'mobile exact front reused set')
local mobileLure=R.LureRow({Id='mobile-lure',SpeciesId='PEBBLEFIN',Position=origin,StartedAt=at,EndsAt=at+12,OwnerUserId=uid,VehicleId=vehicle,ExpeditionId=trip,Generation=1,WorldSessionId=worldId},actor,at+.5,origin)
check(mobileLure~=nil);phone:Update({mobileLure},at+.5,true);check(phone.Active[mobileLure.Id].Used<=6 and phone.Allocated==1,'mobile six-particle cap and reuse')
phone:Destroy();encounter:Destroy();folder:Destroy();print('Actual ecology client scan/lure/slab/front/hold presentation: '..n..' checks')
