--!nonstrict
-- Execute actual capture client presentation and pure HUD model against
-- native-shaped explicit input, actual species/device/canonical massmath,
-- authoritative anonymous echo math and exact current carrier identity.
-- This is source behavior, not native Studio or actual UI frame rendering.
local rb=require('@lune/roblox');local fs=require('@lune/fs');local luau=require('@lune/luau')
local V,V2,CF=rb.Vector3,rb.Vector2,rb.CFrame
local U=require('../src/overhaul_ui/OverhaulUIModel')
local Capture=require('../src/subcapture/CaptureRules');local Catalog=require('../src/subcapture/CreatureCatalog')
local Economy=require('../src/aquarium/AquariumCatalog');local Rules=require('../src/subcapture/CreatureRules')
local Cue=require('../src/subcapture/SonarCueRules');local Skill=require('../src/subcapture/CaptureSkillRules')
local Boss=require('../src/subcapture/MiremawRules')
local n=0;local function check(v,m)n+=1;assert(v,m or tostring(n))end;local function eq(a,b,m)check(a==b,(m or '')..' actual '..tostring(a)..' expected '..tostring(b))end
local now=1000;local uid=71;local worldId='hud-world';local trip='actual-vehicle:trip:12';local veh='actual-vehicle'
local namespace={WaitForChild=function(_,name)return name end}
local camera={CFrame=CF.new(0,-9,6),ViewportSize=V2.new(1000,700)};local onScreen=true
function camera:WorldToViewportPoint()return V.new(500,350,20),onScreen end
function camera:WorldToScreenPoint()return V.new(500,350,20),onScreen end
local world={Name='NativeWorld'};local terrain={Name='Terrain'}
local ws={CurrentCamera=camera};function ws:GetServerTimeNow()return now end
function ws:GetAttribute(k)return if k=='TT_V12WorldSessionId'then worldId else nil end
function ws:FindFirstChild(k)return if k=='TempestTideV12World'then world else nil end
function ws:FindFirstChildOfClass(k)return if k=='Terrain'then terrain else nil end
local blocker=nil;local rays=0
function ws:Raycast(origin,delta,params)
 rays+=1;check(params.FilterType==rb.Enum.RaycastFilterType.Include and params.IgnoreWater and params.RespectCanCollide and params.FilterDescendantsInstances[1]==world and params.FilterDescendantsInstances[2]==terrain,'actual native solid-world include policy')
 if blocker=='All'or blocker=='Camera'and (origin-camera.CFrame.Position).Magnitude<.01 or blocker=='Actor'and (origin-camera.CFrame.Position).Magnitude>.01 then return {Distance=.1,Instance=world}end
 return nil
end
local player={UserId=uid,GetAttribute=function()return nil end};local folder=rb.Instance.new('Folder');local carrier=rb.Instance.new('Model');carrier.Parent=folder
carrier:SetAttribute('TT_V12OwnerUserId',uid);carrier:SetAttribute('TT_V12VehicleId',veh);carrier:SetAttribute('TT_V12FrameId','GUPPY-01');carrier:SetAttribute('TT_V12VisualExpeditionId',trip)
local root=rb.Instance.new('Part');root.Name='SubRoot';root.CFrame=CF.new(0,-10,0);root.Parent=carrier
local actor={OwnerUserId=uid,WorldSessionId=worldId,VehicleId=veh,Generation=3,ExpeditionId=trip,FrameId='GUPPY-01',Phase='Flight',Pose=root.CFrame,Position=root.CFrame.Position,Hull=100,WaterType='Freshwater',Revision=1,SearchLightBright=false,Ability='SteadyGrip',AbilityReady=false,AbilityReadyAt=now+5,AbilityEndsAt=0}
local services={ReplicatedStorage={WaitForChild=function()return namespace end},Workspace=ws,RunService={},UserInputService={TouchEnabled=true,KeyboardEnabled=false},GuiService={},Players={LocalPlayer=player},VRService={VREnabled=false}}
local modules={AquariumCatalog=Economy,VisualFrustum=require('../src/overhaul_world/VisualFrustum'),CaptureRules=Capture,CreatureCatalog=Catalog,CreatureArtTemplates=require("../src/subcapture/CreatureArtTemplates"),CreatureMotion=require('../src/subcapture/CreatureMotion'),CreatureVfxClient={},CreatureReactionVfxClient={},CreatureReactionVfxRules=require('../src/subcapture/CreatureReactionVfxRules'),CreatureVfxTiming=require('../src/subcapture/CreatureVfxTiming'),ArcadeControlRules=require('../src/subcapture/ArcadeControlRules'),SubmarinePodPresentation={}}
local Client=luau.load(fs.readFile('src/subcapture/SubCaptureClient.luau'),{environment={game={GetService=function(_,k)return services[k]end},require=function(k)return assert(modules[k],k)end,Vector3=V,Vector2=V2,CFrame=CF,Instance=rb.Instance,Enum=rb.Enum,Color3=rb.Color3,UDim2=rb.UDim2,UDim=rb.UDim,RaycastParams={new=function()return {}end}}})()
local sent={}
local c=setmetatable({O={VehicleState=function()return actor end,GetVehicleRoot=function()return root end,RequestRemote={FireServer=function(_,p)sent[#sent+1]=p end}},State={},Visuals={},Folder=folder,SonarBlips={},PodVisuals={},RemoteRoots={},ObservedExpedition=trip,Sequence=0,_publish=function()end},Client)
local function creature(id,species)
 local e=Rules.New({Id=id,SpeciesId=species,ZoneId=if species=='DARTFIN'then 'Rootmaze'else 'SunlitShelf',Position=V.new(0,-10,-10),Center=V.new(0,-10,-10),HalfExtents=V.new(60,20,60),SizeClass='Standard',Seed=9},now)
 local snap=Rules.Snapshot(e);snap.CanCatchNow=Capture.Eligible(Catalog.Get(species),e,now,actor.FrameId)
 local backing=rb.Instance.new('Model');backing.Parent=folder;local part=rb.Instance.new('Part');part.Parent=backing;part.Transparency=0;part.LocalTransparencyModifier=0
 local display={Parent=folder,Pose=CF.new(e.Position+V.new(.2,0,0))};function display:GetPivot()return self.Pose end
 local row={Model=display,Parts={part},Snapshot=snap,LastSeen=now,Template=true};c.Visuals={[id]=row};return e,snap,row,part
end
local function state(snap,phase)
 local ready=now-1;c.State={SessionId=trip,ExpeditionId=trip,FrameId=actor.FrameId,WorldSessionId=worldId,ServerTime=now,Sequence=0,Phase=phase or 'IDLE',Creatures={snap},SensorAvailable=true,SonarReadyAt=ready,PodCount=0,PodCapacity=3,PodMassKg=0,PodMassCapacityKg=18,LargePodCount=0,LargePodCapacity=0,LargePodMassKg=0,LargePodMassCapacityKg=0,Control={Slots={{Slot=1,ItemId='owned-bubble',WeaponId='BubbleRepeater',Phase='Ready',Intent='Tap',ReadyAt=ready,BurstRemaining=3,Heat=0},{Slot=2,Phase='Empty'}}}}
end
local e,snap,x,part=creature('ordinary-real','PEBBLEFIN');state(snap)
local view=c:GetView();check(view.ActionScope and view.ActionScope.VehicleId==veh);check(not view.ManualTargetVisible and not view.CanEnter and not view.Control.Slots[1].CanUseSelected,'distance registry is not selection')
check(c:SelectTarget(snap.Id,false),'programmatic non-explicit selection not authorization');check(c:GetGuideVisibleTarget(snap.Id)==nil and not c:GetView().CanEnter)
check(c:SelectAtScreenPoint(V2.new(500,350),'Viewport'),'actual explicit camera+solid selection')
local pos=c:GetGuideVisibleTarget(snap.Id);eq(pos,x.Model.Pose.Position);check((pos-snap.Position).Magnitude>.1,'guide uses actual displayed position, not raw registry')
local selected=c.ManualSelection;check(selected and c.ExplicitSelection);eq(c:GetVisibleFocus(false),nil);eq(c.ManualSelection,selected,'soft-focus preference cannot erase separately recorded explicit manual selection')
view=c:GetView();check(view.ManualTargetVisible and view.CanEnter and view.Control.Slots[1].CanUseSelected)
eq(view.ActionScope.ExpeditionId,trip)
local before=rays;eq(c:GetGuideVisibleTarget('different-id'),nil);eq(rays,before,'wrong id short-circuits before rays')
onScreen=false;eq(c:GetGuideVisibleTarget(snap.Id),nil);check(not c:GetView().CanEnter and not c:GetView().Control.Slots[1].CanUseSelected,'offscreen no actionable target');onScreen=true
for _,blocked in ipairs({'Camera','Actor'})do blocker=blocked;eq(c:GetGuideVisibleTarget(snap.Id),nil,'native cover prevents hidden guide');check(not c:GetView().CanEnter and not c:GetView().Control.Slots[1].CanUseSelected)end;blocker=nil
part.LocalTransparencyModifier=1;eq(c:GetGuideVisibleTarget(snap.Id),nil,'hidden actual visual never revealed');part.LocalTransparencyModifier=0
x.LastSeen=now-.46;eq(c:GetGuideVisibleTarget(snap.Id),nil,'stale target');x.LastSeen=now
actor.Generation=4;eq(c:GetGuideVisibleTarget(snap.Id),nil,'replacement generation invalidates manual token');actor.Generation=3
actor.WaterType='Saltwater';eq(c:GetGuideVisibleTarget(snap.Id),nil,'different water');actor.WaterType='Freshwater'
local oneMass=assert(Economy.SpecimenMassGrams('PEBBLEFIN','Standard',1,nil),'canonical valid specimen mass')/1000
c.State.PodMassKg=18-oneMass;check(c:GetView().CanEnter,'exact remaining capacity fits')
c.State.PodMassKg=18-oneMass+.001;check(not c:GetView().CanEnter,'one gram over exact canonical capacity')
c.State.PodMassKg=nil;check(not c:GetView().CanEnter,'unknown capacity not guessed');c.State.PodMassKg=0
c.State.PodCount=3;check(not c:GetView().CanEnter,'full slots');c.State.PodCount=0
c.State.CargoOverLimit=true;check(not c:GetView().CanEnter,'legacy overmass preserved');c.State.CargoOverLimit=false
-- Actual UI model independently gates only same-trip admitted actor proof.
local model=U.new(uid);model:setSession(worldId);check(model:vehicle(actor));check(model:capture(c:GetView()))
local attack=model:attackPresentation(now);check(attack and attack.Enabled and attack.TargetId==snap.Id and attack.Slot==1 and attack.Intent=='Tap');eq(attack.BurstRemaining,3);eq(attack.Heat,0);eq(attack.Energy,nil)
local enter=model:capturePresentation(now);check(enter and enter.Enabled and enter.Action=='Capture:Enter');eq(model:primary(now).Action,'Capture:Enter')
local guideProfile={OwnerUserId=uid,Generation=1,Revision=1,PlotId='Plot01',Tutorial={Id='Capture'},ControlBindings=Economy.NewBindings()}
check(Economy.ValidBindings(guideProfile.ControlBindings));check(model:profile(guideProfile))
eq(model:guidance('Keyboard',now,Economy).Text,'PRESS Q','actual default desktop capture key')
eq(model:guidance('Touch',now,Economy).Text,'TAP');eq(model:guidance('Gamepad',now,Economy).Text,'PRESS Y')
local function acceptedRemap(action,key)
 local updated=table.clone(guideProfile);updated.ControlBindings=table.clone(guideProfile.ControlBindings)
 updated.ControlBindings[action]=key;updated.Revision+=1
 check(Economy.ValidBindings(updated.ControlBindings),'whole actual remap remains valid')
 check(model:profile(updated),'accepted guide binding revision');guideProfile=updated
end
acceptedRemap('CaptureToggle','U');eq(model:guidance('Keyboard',now,Economy).Text,'PRESS U','accepted capture remap guides real key')
local targetInfo=U.target(model.Capture,now,model.Selection.Target);eq(targetInfo.Name,nil,'HUD no ordinary name');eq(targetInfo.Rarity,nil,'HUD no ordinary rarity')
check(model:sonarPresentation(now).Enabled,'actual owner sensor available');model.Capture.SensorAvailable=false;eq(model:sonarPresentation(now),nil,'zero cooldown never infers availability');model.Capture.SensorAvailable=true
model.Capture.SonarReadyAt=now+5;local scan=model:sonarPresentation(now);check(scan and not scan.Enabled and scan.Remaining==5);model.Capture.SonarReadyAt=now-1
for _,key in ipairs({'OwnerUserId','WorldSessionId','VehicleId','Generation','ExpeditionId','FrameId'})do
 local original=model.Capture.ActionScope[key];model.Capture.ActionScope[key]=if type(original)=='number'then original+1 else 'foreign'
 eq(model:attackPresentation(now),nil,'wrong action scope');eq(model:capturePresentation(now),nil);eq(model:sonarPresentation(now),nil)
 model.Capture.ActionScope[key]=original
end
local scope=model.Capture.ActionScope;model.Capture.ActionScope=nil;eq(model:attackPresentation(now),nil);model.Capture.ActionScope=scope
eq(model:attackPresentation(now+.76),nil,'stale HUD readiness');eq(model:sonarPresentation(now-.21),nil,'future snapshot rejected')
model.Panel='Settings';eq(model:attackPresentation(now),nil);eq(model:capturePresentation(now),nil);model.Panel=nil
model.Capture.Hold={TargetId=snap.Id,ExpectedSide=1,Progress=.3};eq(model:attackPresentation(now),nil);eq(model:capturePresentation(now),nil);eq(model:sonarPresentation(now),nil);model.Capture.Hold=nil
-- Hostile real Guard: Attack only, not capture before actual exposure.
e,snap,x,part=creature('hostile-real','DARTFIN');state(snap);check(not snap.CanCatchNow);check(c:SelectAtScreenPoint(V2.new(500,350),'CoreUI'));check(model:capture(c:GetView()))
check(model:attackPresentation(now).Enabled);eq(model:capturePresentation(now),nil);eq(model:primary(now).Action,'Capture:Control')
local attackGuide=model:guidance('Keyboard',now,Economy);eq(attackGuide.Widget,'Weapon1');eq(attackGuide.Text,'PRESS J');local touchGuide=model:guidance('Touch',now,Economy);eq(touchGuide.Widget,'Weapon1');eq(touchGuide.Text,'TAP')
-- Dedicated left/right physical activations must resolve their own exact
-- currently equipped slot; only the general Attack button may fall back.
eq(model:attackPresentation(now,1).Slot,1);eq(model:attackPresentation(now,2),nil,'empty right does not fire equipped left')
local invalidSlots:{any}={0,3,1.5,'1',false,math.huge,0/0}
for _,bad in ipairs(invalidSlots)do eq(model:attackPresentation(now,bad),nil,'invalid direct slot is never fallback')end
local first=model:controlSlot(1)
local right={Slot=2,ItemId='owned-right',WeaponId='SonicDisruptor',Phase='Ready',Intent='Tap',ReadyAt=now-1,CanUseSelected=true}
model.Weapon.Slots[2]=right;eq(model.SelectedWeaponSlot,1)
local direct=model:attackPresentation(now,2);check(direct and direct.Enabled and direct.Slot==2 and direct.WeaponId=='SonicDisruptor' and direct.TargetId==snap.Id and direct.Intent=='Tap')
eq(model.SelectedWeaponSlot,1,'direct action does not change selection');eq(model:attackPresentation(now).Slot,1)
right.Phase='Cooling';right.ReadyAt=now+1.5;local directCooling=model:attackPresentation(now,2);check(directCooling and not directCooling.Enabled and directCooling.Slot==2 and directCooling.Remaining==1.5)
check(model:attackPresentation(now,1).Enabled,'independent cooldown cannot borrow other slot')
right.WeaponId='ArcLance';right.Intent='Hold';right.Phase='Channel';right.ReadyAt=now;right.TargetId=snap.Id;right.Heat=.52
local directArc=model:attackPresentation(now,2);check(directArc and directArc.Enabled and directArc.Intent=='Hold' and directArc.Slot==2 and directArc.Heat==.52)
model.SelectedWeaponSlot=2;local arcGuide=model:guidance('Keyboard',now,Economy);eq(arcGuide.Widget,'Weapon2');eq(arcGuide.Text,'HOLD K')
acceptedRemap('GadgetRight','I');eq(model:guidance('Keyboard',now,Economy).Text,'HOLD I','accepted remapped right hold key')
eq(model:guidance('Touch',now,Economy).Widget,'Weapon2');eq(model:guidance('Touch',now,Economy).Text,'HOLD');model.SelectedWeaponSlot=1
right.TargetId='not-the-current-fish';check(not model:attackPresentation(now,2).Enabled,'direct arc cannot retarget active channel')
right.TargetId=snap.Id;model.Panel='Settings';eq(model:attackPresentation(now,2),nil);model.Panel=nil
model.Capture.Hold={TargetId=snap.Id};eq(model:attackPresentation(now,2),nil);model.Capture.Hold=nil
eq(model:attackPresentation(now+.76,2),nil,'direct still needs fresh authoritative state')
model.Weapon.Slots[1]={Slot=1,Phase='Empty'}
eq(model:attackPresentation(now,1),nil,'empty left does not fire equipped right');eq(model:attackPresentation(now).Slot,2,'general Attack may fall back')
model.Weapon.Slots[1]=first;model.Weapon.Slots[2]={Slot=2,Phase='Empty'}
local slot=model:controlSlot(1);slot.Phase='Cooling';slot.ReadyAt=now+2.3;local cooling=model:attackPresentation(now);check(cooling and not cooling.Enabled and math.abs(cooling.Remaining-2.3)<.00001)
slot.Phase='Ready';slot.ReadyAt=now-1;slot.CanUseSelected=false;slot.ContextReason='FaceTarget';check(not model:attackPresentation(now).Enabled and model:attackPresentation(now).Reason=='FaceTarget');slot.CanUseSelected=true
slot.WeaponId='UnsupportedGadget';eq(model:attackPresentation(now),nil,'no fake unknown gadget');slot.WeaponId='ArcLance';slot.Intent='Hold';slot.Phase='Channel';slot.TargetId=snap.Id;slot.ReadyAt=now;slot.Heat=.6
local arc=model:attackPresentation(now);check(arc.Enabled and arc.Intent=='Hold'and arc.Heat==.6 and arc.BurstRemaining==nil)
slot.TargetId='other';check(not model:attackPresentation(now).Enabled,'cannot channel onto another target');slot.TargetId=snap.Id
model.Capture.ManualTargetVisible=false;check(not model:attackPresentation(now).Enabled and not model:attackPresentation(now).TargetId);model.Capture.ManualTargetVisible=true
-- Actual controlled exposure and accepted AIM volume, ordinary timing only
-- when the server opened a real window. No fake result from success hint.
check(Rules.ApplyControl(e,now,1000,1000,'Guard',0));snap=Rules.Snapshot(e);snap.CanCatchNow=Capture.Eligible(Catalog.Get(e.SpeciesId),e,now,actor.FrameId);check(snap.CanCatchNow)
x.Snapshot=snap;state(snap);check(model:capture(c:GetView()));check(model:capturePresentation(now).Enabled)
actor.Phase='Capture';actor.Revision+=1;actor.AbilityReady=true;actor.AbilityReadyAt=now-1;check(model:vehicle(actor));c.State.Target=snap;c.State.Phase='AIM';c.State.CaptureEnabled=true;c.State.WindowActive=true;c.State.CaptureDeadline=now+8;c.State.WindowDuration=8;c.State.Volume=Capture.ToWorld(actor.Pose,Capture.DefaultAim(actor.FrameId),Capture.Device(actor.FrameId));check(model:capture(c:GetView()))
local grab=model:capturePresentation(now);check(grab and grab.Enabled and grab.Action=='Capture:Grab');check(model:abilityPresentation(now).Enabled)
eq(model:guidance('Keyboard',now,Economy).Text,'PRESS U','AIM closure uses same actual remapped Q action');eq(model:guidance('Gamepad',now,Economy).Text,'PRESS A');eq(model:guidance('Touch',now,Economy).Text,'TAP')
local actualVolume=model.Capture.Volume;model.Capture.Volume=nil;eq(model:capturePresentation(now),nil,'missing actual volume no Grab');model.Capture.Volume=actualVolume
model.Capture.CaptureEnabled=false;eq(model:capturePresentation(now),nil);model.Capture.CaptureEnabled=true;model.Capture.CaptureDeadline=now;eq(model:capturePresentation(now),nil);model.Capture.CaptureDeadline=now+8
local challenge=Skill.Begin('DARTFIN','actual-skill',7,now);c.State.Phase='CHALLENGE';c.State.Challenge=Skill.Snapshot(challenge,now);check(model:capture(c:GetView()));eq(model:primary(now).Action,'Capture:ChallengeHold');eq(model:attackPresentation(now),nil);eq(model:capturePresentation(now),nil);eq(model:abilityPresentation(now),nil);eq(model:sonarPresentation(now),nil)
-- A current accepted boss tether is its distinct timed hold/ease meter,
-- not an ordinary skill or generic Attack; no invented reward.
c.State.Phase='TETHER';c.State.Challenge=nil;c.State.Tether=Boss.Snapshot(Boss.Begin(now,1));check(model:capture(c:GetView()));eq(model:primary(now).Action,'Capture:Reel');eq(model:attackPresentation(now),nil);eq(model:capturePresentation(now),nil)
-- Same exact accepted scan feeds both world echo and detached minimap.
actor.Phase='Flight';actor.Revision+=1;check(model:vehicle(actor));state(snap)
local origin=actor.Position;local function echo(off,kind,threat,size,hint)
 return assert(Cue.Echo(origin,origin+off,90,90,false,now,kind,hint or 'Rare',threat,size))
end
local raw={echo(V.new(10,0,-7),'Research','Research','Research echo'),echo(V.new(18,0,-9),'Event','Event','Event echo'),echo(V.new(20,0,6),'Research','Research','Research echo'),echo(V.new(23,1,-6),'Creature','Defensive','Medium signal'),echo(V.new(33,0,12),'Creature','SECRET FISH NAME','Rare','SECRET RARITY'),echo(V.new(44,0,-8),'Creature','Calm','Small signal'),echo(V.new(55,0,4),'Creature','Elusive','Large signal'),echo(V.new(63,0,-9),'Creature','Calm','Medium signal'),echo(V.new(80,0,-10),'Creature','Giant','Giant signal')}
local malformed=table.clone(raw[4]);malformed.Id='raw-hidden';raw[6]=malformed
local scanAt=now;c.State.SonarAt=scanAt;c.State.SonarOrigin=origin;c.State.SonarRange=90;c.State.Sonar=raw;c:_syncSonar(c.State)
eq(#c.SonarBlips,6,'first eight actual rows, cap two specials, malformed identity filtered')
local audioView=c:GetView();eq(#audioView.Sonar,6,'accepted generic audio classes only');for _,hint in ipairs(audioView.Sonar)do local keys=0;for key,value in pairs(hint)do check(key=='SignalKind'or key=='Threat'or key=='SizeHint','no raw sonar metadata forwarded to HUD/audio');check(not tostring(value):find('SECRET')and value~='Rare');keys+=1 end;eq(keys,3)end
local map=c:GetSonarProjection();check(map and #map.Rows==0,'no premature blip before real return');eq(map.Trip,trip);eq(map.VehicleId,veh);eq(map.Generation,actor.Generation);eq(map.Owner,uid);eq(map.WorldSessionId,worldId)
now=scanAt+1;c.State.ServerTime=now;map=c:GetSonarProjection();check(map and #map.Rows==6,'all actual valid returned contacts only');local specials=0
for _,row in ipairs(map.Rows)do
 local keys=0;for key in pairs(row)do check(key=='Position'or key=='SignalKind'or key=='ReturnAt'or key=='ExpiresAt','strict anonymous whitelist');keys+=1 end;eq(keys,4);check(row.ReturnAt<=now and row.ExpiresAt>now);if row.SignalKind~='Creature'then specials+=1 end
 eq(row.Hint,nil);eq(row.Id,nil);eq(row.SpeciesId,nil);eq(row.Rarity,nil)
end
eq(specials,2);eq(map.Rows[1].Position,origin+raw[1].Bearing);check((map.Rows[1].Position-(origin+V.new(10,0,-7))).Magnitude>.1,'coarse bin not exact physical contact')
for _,blip in ipairs(c.SonarBlips)do if blip.Label then check(not blip.Label.Text:find('SECRET')and not blip.Label.Text:find('Rare'),'no name/rarity via malformed label')end end
map.Rows[1].Position=V.zero;check(c:GetSonarProjection().Rows[1].Position~=V.zero,'detached projection')
actor.VehicleId='new-carrier';eq(c:GetSonarProjection(),nil);actor.VehicleId=veh
actor.Generation+=1;eq(c:GetSonarProjection(),nil);actor.Generation-=1
actor.ExpeditionId='new-trip';eq(c:GetSonarProjection(),nil);actor.ExpeditionId=trip
c.State.SensorAvailable=false;eq(c:GetSonarProjection(),nil);c:_syncSonar(c.State);eq(#c.SonarBlips,0,'sensor unavailable removes existing cues')
now=scanAt+6;eq(c:GetSonarProjection(),nil,'exact TTL');folder:Destroy()
print('V12 HUD real capture action/anonymous sonar/manual visible guidance contract: '..n..' assertions')
