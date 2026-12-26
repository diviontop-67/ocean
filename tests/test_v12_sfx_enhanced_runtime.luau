--!nonstrict
-- Actual WorldAudio source and native-shaped injected verified templates.
-- Offline routing only, no live Roblox audio playback, upload or asset IDs.
local fs=require('@lune/fs');local luau=require('@lune/luau');local rb=require('@lune/roblox');local serde=require('@lune/serde')
local v=rb.Vector3.new;local now=1000;local n=0;local function check(x,m)n+=1;assert(x,m or 'check '..n)end;local function eq(a,b)check(a==b,tostring(a)..' != '..tostring(b))end
local workspace=rb.Instance.new('Workspace');local soundRoot=rb.Instance.new('SoundService');local registry=rb.Instance.new('Folder')
local m=serde.decode('json',fs.readFile('assets/models/overhaul_world/audio/audio_manifest.json'));local added=0
for _,cue in pairs(m.Cues)do local s=rb.Instance.new('Sound');s.Name=cue.TemplateName;s.SoundId='fixture://'..cue.TemplateName;s:SetAttribute('TT_VerifiedCue',true);s.Parent=registry;added+=1 end
-- While awaiting subjective approval, new exact candidates are fixture-only
-- verified templates. Current rejected local source manifest may still carry
-- retired engine keys: runtime must reject them even if verified.
for _,key in ipairs({'Ability_SteadyGrip','Ability_FlashSnap','Ability_WideSweep','Ability_AnchorLock','Vehicle_CurrentStress','Ambience_OpenWater','Ambience_Rootmaze','Miremaw_TellWarning','Miremaw_DeepSignal'})do if not registry:FindFirstChild(key)then local s=rb.Instance.new('Sound');s.Name=key;s.SoundId='fixture://'..key;s:SetAttribute('TT_VerifiedCue',true);s.Parent=registry;added+=1 end end
check(added>=76);local played={};local sfx,amb=.8,.6
local Audio=luau.load(fs.readFile('src/overhaul_world/WorldAudio.luau'),{environment={Instance=rb.Instance,Vector3=rb.Vector3,Enum=rb.Enum,workspace=workspace,game={GetService=function(_,name)if name=='SoundService'then return soundRoot end;error(name)end}}})()
local a=Audio.new({mobile=true,registry=function()return registry end,now=function()return now end,volume=function()return sfx end,ambienceVolume=function()return amb end,soundFinished=function()return false end,verifiedSoundId=function(id)return type(id)=="string"and id:match("^fixture://")~=nil end,playSound=function(s)table.insert(played,{Name=s.Name,Id=s.SoundId,Sound=s})end,speciesRarity=function(id)return if id=='ANCHORJAW'then 'Rare'else 'Common'end})
local function tick(dt)now+=dt;a:Update(dt)end;local function step()now+=.2 end;local function last(name)eq(played[#played].Name,name)end
-- Production default rejects the fixture-only non-Roblox URI format; only
-- explicitly injected native test adapters can validate fixture:// sources.
local strict=Audio.new({registry=function()return registry end,now=function()return now end,playSound=function()error('fixture must never reach actual default admission')end})
check(not strict:PlayCue('Capture.TargetConfirm',nil,'default-rejects-fixture'));eq(strict.missingReason['Capture.TargetConfirm'],'AmbiguousOrInvalidTemplate');strict:Stop()
-- Quiet exploration: ordinary drive strength never makes any sound or motor
-- loop, even if a verified obsolete engine template exists.
local frames={{'GUPPY-01','SteadyGrip',3},{'MANTA-02','FlashSnap',3.5},{'TORTOISE-03','WideSweep',4},{'KRAKEN-04','AnchorLock',4}}
a:SetRegion('Freshwater',1);last('Ambience.Freshwater');tick(.1);check(a.loops.Region.Sound.Volume>0);local noMotion=#played
check(a.SetEngine==nil);check(a.SetHullCurrent==nil)
for _,key in ipairs({'Sub.EngineLoop','Sub.EngineGuppyLoop','Sub.EngineMantaLoop','Sub.EngineTortoiseLoop','Sub.EngineKrakenLoop','Sub.HullCurrentLoop','Sub.Thruster'})do check(not a:PlayCue(key,nil,'obsolete:'..key));eq(#played,noMotion)end
local drive={VehicleId='motion',Generation=1,Revision=0,FrameId='GUPPY-01',ExpeditionId='motion:trip:1',Phase='Flight',Position=v(0,-10,0),Hull=100,Shield=50,ShieldMax=50,Ability='SteadyGrip'}
for i=1,60 do drive.Revision+=1;drive.DriveActivity=(i%10)/10;drive.DriveSurge=1-drive.DriveActivity;a:OnVehicleState(drive);step()end;eq(#played,noMotion);eq(a.loops.Engine,nil)
sfx=0;tick(.1);check(a.loops.Region.Sound.Volume>0);sfx=.8;amb=0;tick(.1);eq(a.loops.Region.Sound.Volume,0);amb=.6
a:SetRegion('Rootmaze',1);last('Ambience.Rootmaze');a:SetRegion('OpenWater',1);last('Ambience.OpenWater')
-- Four actual accepted ability activations. Stale initial, wrong frame,
-- mismatched cooldown, wrong phase and duplicate proof remain silent.
for i,f in ipairs(frames)do
 a:Stop();step();local st={VehicleId='ability'..i,Generation=i,Revision=1,FrameId=f[1],Ability=f[2],ExpeditionId='ability'..i..':trip:1',Phase='Capture',Position=v(0,-10,0),Hull=100,Shield=50,ShieldMax=50}
 local b=#played;a:OnVehicleState(st);eq(#played,b)
 step();st.Revision+=1;st.ActiveAbility='Fabricated';st.AbilityEndsAt=now+f[3];st.AbilityReadyAt=now+25;a:OnVehicleState(st);eq(#played,b)
 step();st.Revision+=1;st.ActiveAbility=f[2];st.AbilityEndsAt=now+f[3];st.AbilityReadyAt=now+24;a:OnVehicleState(st);eq(#played,b)
 step();st.Revision+=1;st.AbilityEndsAt=now+f[3];st.AbilityReadyAt=now+25;a:OnVehicleState(st);last('Ability.'..f[2]);eq(#played,b+1);a:OnVehicleState(st);eq(#played,b+1)
 step();st.Revision+=1;a:OnVehicleState(st);eq(#played,b+1)
 step();st.Revision+=1;st.ActiveAbility=nil;a:OnVehicleState(st);eq(#played,b+1)
 step();st.Revision+=1;st.ActiveAbility=f[2];st.AbilityEndsAt=now+f[3]-1.2;st.AbilityReadyAt=now+25-1.2;a:OnVehicleState(st);eq(#played,b+1)
 if i<4 then step();st.Revision+=1;st.Phase='Flight';st.AbilityEndsAt=now+f[3];st.AbilityReadyAt=now+25;a:OnVehicleState(st);eq(#played,b+1)end
end
-- Surface storm has rain only, underwater switches same event slot; no stacked rain.
a:SetEvent('Stormfront',.8,true);last('Event.StormfrontRainLoop');tick(.1);a:SetEvent('Stormfront',.8,false);last('Event.StormfrontLoop');check(a.loops.Event.Old~=nil);amb=0;tick(.01);eq(a.loops.Event.Sound.Volume,0);check(a.loops.Event.Old==nil or a.loops.Event.Old.Volume==0);amb=.7;for _=1,10 do tick(.15)end;eq(a.loops.Event.Old,nil)
-- One sparse real current-stress warning, no hull or motor bed. Invalid
-- geometry, world, depth, phase and stale time never trigger (distinct test ids).
a:Stop();step();local hullState={Phase='Flight',WorldSessionId='world',ExpeditionId='world:trip:1',RegionId='StormglassBasin',WaterType='Freshwater',Position=v(100,-17,100),Hull=100}
local current={EventId='Event_1_Whirlpool',Kind='Whirlpool',Phase='Active',WorldSessionId='world',RegionId='StormglassBasin',WaterType='Freshwater',Center=v(100,-25,100),Radius=56,DepthMin=-62,DepthMax=-3,StartsAt=now-10,EndsAt=now+30}
local function hull()return a:OnCurrentStress(hullState,current)end
local function silentHull()local b=#played;check(not hull());eq(#played,b);eq(a.loops.HullCurrent,nil)end
check(hull());last('Vehicle.CurrentStress');local hcount=#played;silentHull();eq(#played,hcount);amb=0;tick(.1);check(a.oneshots[1].Sound.Volume>0);sfx=0;tick(.1);eq(a.oneshots[1].Sound.Volume,0);sfx=.8;amb=.7
current.EventId='Event_2_Whirlpool'
for _,p in ipairs({v(158,-17,100),v(100,-2,100),v(100,-63,100),v(100,3,100),v(154,-17,100)})do hullState.Position=p;silentHull()end;hullState.Position=v(100,-17,100)
for _,phase in ipairs({'Docked','Crash','Recall'})do hullState.Phase=phase;silentHull()end;hullState.Phase='Capture'
hullState.Hull=0;silentHull();hullState.Hull=100;hullState.ExpeditionId=nil;silentHull();hullState.ExpeditionId='world:trip:1'
hullState.WorldSessionId='other';silentHull();hullState.WorldSessionId='world';hullState.RegionId='wrong';silentHull();hullState.RegionId='StormglassBasin';hullState.WaterType='Saltwater';silentHull();hullState.WaterType='Freshwater'
for _,phase in ipairs({'Warning','Ended','Idle'})do current.Phase=phase;silentHull()end;current.Phase='Active'
current.EventId=nil;silentHull();current.EventId='Event_2_Stormfront';current.Radius=500;silentHull();current.Radius=56;current.DepthMin=-200;silentHull();current.DepthMin=-62;current.Kind='SiltBloom';silentHull();current.Kind='Stormfront';current.EndsAt=now-.1;silentHull();current.EndsAt=now+30;current.StartsAt=now+.01;silentHull();current.StartsAt=now-10
step();check(hull());last('Vehicle.CurrentStress');silentHull();eq(a.loops.HullCurrent,nil);a:Stop()
-- Exact semantic wave identity: no generic servo, sonar, movement, or
-- reward fallback even when a related verified template actually exists.
a:Stop();step();local target=registry.Capture_TargetConfirm;target:SetAttribute('TT_VerifiedCue',false)
local oldCount=#played;check(not a:PlayCue('Capture.TargetConfirm',nil,'unverified-template'));eq(#played,oldCount);check(a.missing['Capture.TargetConfirm']==true);target:SetAttribute('TT_VerifiedCue',true);step();check(a:PlayCue('Capture.TargetConfirm',nil,'new-template'));eq(played[#played].Id,'fixture://Capture_TargetConfirm');check(a.missing['Capture.TargetConfirm']==nil)
for _,key in ipairs({'Miremaw_TellWarning','Miremaw_TetherStrain','Fish_NeedleFlick','Fish_AnchorLunge','Aquarium_RareExhibit','Aquarium_Accreditation','Event_StormfrontRainLoop'})do
 local exact=registry[key];exact:SetAttribute('TT_VerifiedCue',false);step();local b=#played;local cue=key:gsub('_','.');check(not a:PlayCue(cue,nil,'no-cross:'..key));eq(#played,b);check(a.missing[cue]==true);exact:SetAttribute('TT_VerifiedCue',true)
end
check(not a:PlayCue('Invented.NotRegistered',nil,'missing'))
-- Real registry ambiguity, duplicate verified IDs and noncloneable/name
-- collisions fail closed even though the exact name exists.
a:Stop();step();local duplicate=registry.Capture_TargetConfirm:Clone();duplicate.Parent=registry
check(not a:PlayCue('Capture.TargetConfirm',nil,'duplicate-name'));eq(a.missingReason['Capture.TargetConfirm'],'AmbiguousOrInvalidTemplate');duplicate:Destroy()
step();local wrong=registry.Capture_Servo;local saved=wrong.SoundId;wrong.SoundId=registry.Capture_TargetConfirm.SoundId
check(not a:PlayCue('Capture.TargetConfirm',nil,'duplicate-id'));eq(a.missingReason['Capture.TargetConfirm'],'DuplicateAssetId');wrong.SoundId=saved
step();local exact=registry.Capture_TargetConfirm;exact.Archivable=false;check(not a:PlayCue('Capture.TargetConfirm',nil,'uncloneable'));eq(a.missingReason['Capture.TargetConfirm'],'AmbiguousOrInvalidTemplate');exact.Archivable=true
step();local savedId=exact.SoundId;exact.SoundId='not-a-verified-asset';check(not a:PlayCue('Capture.TargetConfirm',nil,'malformed-id'));eq(a.missingReason['Capture.TargetConfirm'],'AmbiguousOrInvalidTemplate');exact.SoundId=savedId
step();check(a:PlayCue('Capture.TargetConfirm',nil,'fixed-exact'));eq(a.missingReason['Capture.TargetConfirm'],nil)

a:Stop();for i=1,5 do step();check(a:PlayCue('UI.Select',nil,'tap'..i,.3))end;eq(#a.oneshots,5);step();check(a:PlayCue('Vehicle.Crash',v(0,0,0),'actual-critical',1));eq(#a.oneshots,5);last('Vehicle.Crash');check(a.oneshots[#a.oneshots].Emitter~=nil);step();check(not a:PlayCue('UI.Select',nil,'tap-over-cap',.3));eq(#a.oneshots,5)
-- Actual authoritative world/expedition proof and states. Never play a fake
-- latch from the ACTIVE lunge; only actual HOLDING DTO can play latch.
a:Stop();step();local actor={VehicleId='world:71:1',Generation=1,Revision=1,OwnerUserId=71,WorldSessionId='world',ExpeditionId='world:71:1:trip:1',FrameId='GUPPY-01',Phase='Capture',Position=v(0,-10,0),Hull=100,Shield=50,ShieldMax=50,WaterType='Freshwater'}
local view={SessionId=actor.ExpeditionId,ExpeditionId=actor.ExpeditionId,FrameId=actor.FrameId,ServerTime=now,Phase='AIM',Creatures={}}
local function update()view.ServerTime=now;a:OnCaptureView(view,actor)end
local fish={Id='test-fish',SpeciesId='ANCHORJAW',Position=v(0,-10,8),WaterType='Freshwater',State='TELL',StateSince=now,Telegraph={Kind='Hold',StartsAt=now}}
view.Creatures={fish};local before=#played;update();eq(#played,before+1);last('Fish.AnchorTell');update();eq(#played,before+1)
step();fish.State='ACTIVE';fish.StateSince=now;update();last('Fish.AnchorLunge');eq(#played,before+2)
step();fish.State='HOLDING';fish.StateSince=now;fish.Hold={Owner=71,EndsAt=now+2};update();last('Fish.AnchorLatch');eq(#played,before+3);update();eq(#played,before+3)
step();fish.State='RECOVERY';fish.StateSince=now;fish.Telegraph=nil;fish.Hold=nil;update();last('Fish.HoldRelease');eq(#played,before+4)
-- Actual interrupted organic warning fades its precise voice, while no
-- attack cue is invented after RECOVERY/STUNNED. Ordinary tell target gets
-- a small nearfield gain; long giant tell is not slowed into the active beat.
a:Stop();step();local giant={Id='actual-giant',SpeciesId='MIREMAW',Position=v(0,-10,40),WaterType='Freshwater',State='TELL',StateSince=now,Telegraph={Kind='Sweep',StartsAt=now,ActiveAt=now+2,TargetUserId=71}}
view.Creatures={giant};update();last('Miremaw.TellWarning');eq(a.oneshots[1].Sound.RollOffMinDistance,22);check(a.oneshots[1].Sound.PlaybackSpeed>=1)
step();giant.State='STUNNED';giant.StateSince=now;giant.Telegraph=nil;local b=#played;update();eq(#played,b);check(a.oneshots[1].FadeEndsAt~=nil);tick(.15);tick(.02);eq(#a.oneshots,0)
-- An incidental visitor reaction cannot crowd out explicit action cues.
a:Stop();step();check(a:PlayCue('Aquarium.VisitorReact',nil,'guest-a'));step();check(not a:PlayCue('Aquarium.VisitorReact',nil,'guest-b'))
-- Anonymous special sonar plays only actual accepted scan, never duplicate.
a:Stop();step();view.Creatures={};view.SonarAt=now;view.SonarOrigin=actor.Position;view.Sonar={{SignalKind='Research',Threat='Research',SizeHint='Research echo'}};update();last('Sonar.SpecialEcho');before=#played;update();eq(#played,before)
step();view.SessionId='old-trip';view.ExpeditionId='old-trip';view.SonarAt=now;update();eq(#played,before)
view.SessionId=actor.ExpeditionId;view.ExpeditionId=actor.ExpeditionId;actor.Phase='Docked';update();eq(#played,before);actor.Phase='Capture'
-- Same-target actual reopened capture window gives a tactile acceptance;
-- automatic miss-reset holding the old window does not falsely confirm.
a:Stop();step();view.SonarAt=nil;view.Sonar=nil;view.Phase='IDLE';view.Target=nil;view.WindowStartedAt=nil;update()
step();view.Phase='AIM';view.Target={Id='same-target'};view.WindowStartedAt=now;update();last('Capture.TargetConfirm');local entered=#played
step();view.Phase='MISSED';view.Reason='MissedContact';view.PhaseEndsAt=now+.5;update();last('Capture.Miss');step();view.Phase='AIM';update();eq(#played,entered+1)
step();view.Phase='MISSED';view.PhaseEndsAt=now+.5;update();local beforeReopen=#played;step();view.Phase='AIM';view.WindowStartedAt=now;update();last('Capture.TargetConfirm');eq(#played,beforeReopen+1);view.Target=nil;view.WindowStartedAt=nil
-- Actual sighted ordinary tell, accepted expired window, known physical dock.
a:Stop();step();view.SonarAt=nil;view.Sonar=nil;view.Phase='AIM';update();step();view.Phase='MISSED';view.PhaseStartedAt=now-.2;view.PhaseEndsAt=now+1;view.Reason='MissedContact';update();last('Capture.Miss');before=#played
-- Production timeout can replace the ordinary MISSED reason without changing
-- PhaseStartedAt before resetting. Recognize the exact authoritative event.
step();view.Reason='CaptureWindowExpired';view.PhaseEndsAt=now+1.5;update();last('Capture.WindowExpired');eq(#played,before+1);update();eq(#played,before+1)
step();view.Reason='MissedContact';view.PhaseEndsAt=now-.1;update();eq(#played,before+1)
-- A genuinely nearby incoming tell preempts a lower-priority mobile UI shot.
a:Stop();for i=1,5 do step();check(a:PlayCue('UI.Select',nil,'warning-tap'..i,.3))end;step();view.Phase='AIM';fish.State='TELL';fish.StateSince=now;fish.Telegraph={Kind='Hold',StartsAt=now};view.Creatures={fish};update();last('Fish.AnchorTell');eq(#a.oneshots,5);view.Creatures={}
a:Stop();step();actor.Phase='Flight';actor.Revision=1;a:OnVehicleState(actor);before=#played;step();actor.Revision=2;actor.Phase='Docked';a:OnVehicleState(actor);last('Vehicle.DockLatch');eq(#played,before+1);a:OnVehicleState(actor);eq(#played,before+1)
-- Exact post-server owner receipt route. No pending-save sound, no fake gain.
a:Stop();step();before=#played;a:OnOwnerReceipt({Ok=false,Generation=1,RequestId='pending',Reason='SavePending'});eq(#played,before)
a:OnOwnerReceipt({Ok=false,Generation=1,RequestId='denial',Reason='InsufficientCoins'});last('UI.Error');eq(#played,before+1);a:OnOwnerReceipt({Ok=false,Generation=1,RequestId='denial',Reason='InsufficientCoins'});eq(#played,before+1)
step();a:OnOwnerReceipt({Ok=true,Generation=1,RequestId='cert',Result={Action='BuyAccreditation',CoinsSpent=18000}});last('Aquarium.Accreditation');before=#played;step();a:OnOwnerReceipt({Ok=true,Replayed=true,Generation=1,RequestId='cert',Result={Action='BuyAccreditation'}});eq(#played,before)
step();a:OnOwnerReceipt({Ok=true,Generation=1,RequestId='recover',Result={Action='ResolveCrash',Resolved=true,Choice='Recover',CoinsSpent=200}});last('Cargo.Recovered')
step();before=#played;a:OnOwnerReceipt({Ok=true,Replayed=true,Generation=1,RequestId='first-confirmed-replay',Result={Action='ResolveCrash',Resolved=true,Choice='Recover',CoinsSpent=200}});last('Cargo.Recovered');eq(#played,before+1);step();a:OnOwnerReceipt({Ok=true,Replayed=true,Generation=1,RequestId='first-confirmed-replay',Result={Action='ResolveCrash',Resolved=true,Choice='Recover',CoinsSpent=200}});eq(#played,before+1)
a:Stop();step();a:OnOwnerReceipt({Ok=true,Generation=1,RequestId='leave',Result={Action='ResolveCrash',Resolved=true,Choice='Leave'}});last('Cargo.Left')
step();a:OnOwnerReceipt({Ok=true,Generation=1,RequestId='upgrade',Result={Action='BuyModule',CoinsSpent=100}});last('UI.Confirm')
-- High priority actual coin income can still play with five mobile voices.
for i=1,3 do step();check(a:PlayCue('UI.Select',nil,'coin-tap'..i,.3))end;eq(#a.oneshots,5)
step();a:OnOwnerReceipt({Ok=true,Generation=1,RequestId='coins',Result={Action='CollectIncome',CoinsAwarded=200}});last('Aquarium.CoinCollect');eq(#a.oneshots,5)
a:Stop();step();before=#played;a:OnUnloadReceipt({ReceiptId='empty',Count=0});eq(#played,before);a:OnUnloadReceipt({ReceiptId='ordinary',Count=2,CoinsAwarded=0});last('Cargo.DockUnload');step();a:OnUnloadReceipt({ReceiptId='ordinary',Count=2,CoinsAwarded=0});eq(#played,before+1)
a:Stop();eq(#a.oneshots,0);check(a.root==nil and a.spatial==nil)
print('V12 original enhanced SFX exact verified source/runtime routing: '..n..' checks, '..added..' local fixture keys')
