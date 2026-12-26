--!nonstrict
-- Preferences and privacy-safe local gameplay analytics. Mock transport only;
-- no external analytics service, HTTP, player names, or user device data.
local P=require('../src/aquarium/AquariumProfile')
local C=require('../src/aquarium/AquariumCatalog')
local S=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local M=require('../src/aquarium/GameplayMetrics')
local checks=0;local function check(v,msg)checks+=1;assert(v,msg or 'check '..checks)end;local function eq(a,b,msg)check(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a))end
local now=1701000000;local serial=0;local db={Data={},Writes=0,FailAfter=false}
function db:GetAsync(k)return P.Copy(self.Data[k])end
function db:UpdateAsync(k,fn)local v=fn(P.Copy(self.Data[k]));if v then self.Data[k]=P.Copy(v);self.Writes+=1 end;if self.FailAfter then self.FailAfter=false;error('lost ack')end;return P.Copy(v)end
local safeSink={};local metrics=M.new({Now=function()return now end,Sink=function(name,n)check(type(name)=='string' and type(n)=='number');table.insert(safeSink,{Name=name,Value=n})end})
local function setup(job)
 local s=S.new({Backend=db,StoreName=S.StoreName,Clock=function()return now end,Token=function()serial+=1;return 'token-'..serial end,JobId=job,LegacyReader=function(uid)return true,{Version=1,Status='Complete',LegacyProfileFound=uid==701,LegacyFishingFound=false,CompatibleSettings=if uid==701 then {CameraSensitivity=.5,MusicVolume=.3,SfxVolume=.2,ReducedMotion=true,Subtitles=false} else {}}end})
 return A.new({Store=s,Clock=function()return now end,AuthorizeOwner=function()return true end,IsDocked=function()return true end,CanCapture=function()return true end}),s
end
local a,s=setup('prefs-1');local uid=701;local ok,ad=a:Admit(uid);check(ok);check(ad.FirstVisit);check(not ad.Day1Return);local gen=ad.Generation
local owner=a:GetOwnerState(uid);eq(owner.Preferences.CameraSensitivity,1);eq(owner.Preferences.MusicVolume,.3);eq(owner.Preferences.SfxVolume,.2);eq(owner.Preferences.ReducedMotion,true);eq(owner.Preferences.Subtitles,false);eq(owner.Preferences.RollFollow,false);eq(owner.Preferences.AimAssist,true);eq(owner.Preferences.HudScale,1);eq(owner.Analytics,nil);check(metrics:Admit(uid,owner,ad));check(not metrics:Admit(uid,owner,ad))
local rid=0;local function op(action,payload,seq,id)local p=a:GetOwnerState(uid);rid+=1;local r=a:ApplyOwner(uid,{Generation=gen,Sequence=seq or p.NextSequence,RequestId=id or ('pref-'..rid),Action=action,Payload=payload});if r.Ok then metrics:OwnerCommitted(uid,r.Result,r.State)end;return r end
local function must(action,payload)local r=op(action,payload);check(r.Ok,tostring(r.Reason));return r end
local start=db.Writes
for _,test in ipairs({{Key='CameraSensitivity',Value=3},{Key='CameraSensitivity',Value=0/0},{Key='AimAssist',Value=1},{Key='HudScale',Value=.9},{Key='MusicVolume',Value=-.1},{Key='Admin',Value=true},{Key='ReducedShake',Value='true'}})do check(not op('UpdatePreferences',test).Ok)end
eq(db.Writes,start);eq(op('UpdatePreferences',{Key='CameraSensitivity',Value=1}).Reason,'PreferenceUnchanged')
local changed=must('UpdatePreferences',{Key='CameraSensitivity',Value=1.7});eq(changed.State.Preferences.CameraSensitivity,1.7)
must('UpdatePreferences',{Key='HudScale',Value=1.15});must('UpdatePreferences',{Key='ReducedShake',Value=true});must('UpdatePreferences',{Key='AutoStabilise',Value=false});must('UpdatePreferences',{Key='HighContrast',Value=true});must('UpdatePreferences',{Key='AimAssist',Value=false})
local prior=a:GetOwnerState(uid);local seq=prior.NextSequence;db.FailAfter=true
local pending=op('UpdatePreferences',{Key='AmbienceVolume',Value=.25},seq,'pref-ambiguous');check(not pending.Ok);eq(pending.Reason,'SavePending');eq(a:GetOwnerState(uid).Preferences.AmbienceVolume,.7)
local ack=op('UpdatePreferences',{Key='AmbienceVolume',Value=.25},seq,'pref-ambiguous');check(ack.Ok);eq(ack.State.Preferences.AmbienceVolume,.25);local dup=op('UpdatePreferences',{Key='AmbienceVolume',Value=.25},seq,'pref-ambiguous');check(dup.Ok);eq(metrics:Snapshot().Metrics.PreferenceChanged.Count,7)
eq(a:GetOwnerState(uid).Preferences.GamepadPreset,'Standard');eq(op('UpdatePreferences',{Key='GamepadPreset',Value='Unknown'}).Reason,'InvalidPreference');local south=must('UpdatePreferences',{Key='GamepadPreset',Value='Southpaw'});eq(south.State.Preferences.GamepadPreset,'Southpaw')
-- Remapped PC controls are durable, unique, explicitly swapped, and
-- cannot create reserved keys or unknown actions. Comfort only; no authority.
local binds=a:GetOwnerState(uid).ControlBindings;eq(binds.Forward,'W');eq(binds.Ability,'F')
local changedBinding=must('RemapControl',{Action='Forward',Key='I'});eq(changedBinding.State.ControlBindings.Forward,'I')
local swapped=must('RemapControl',{Action='Ability',Key='I'});eq(swapped.Result.SwappedAction,'Forward');eq(swapped.Result.SwappedKey,'F');eq(swapped.State.ControlBindings.Ability,'I');eq(swapped.State.ControlBindings.Forward,'F');check(C.ValidBindings(swapped.State.ControlBindings))
local writes=db.Writes;eq(op('RemapControl',{Action='Ability',Key='Escape'}).Reason,'InvalidBinding');eq(op('RemapControl',{Action='Unknown',Key='Z'}).Reason,'InvalidBinding');eq(db.Writes,writes)
local reset=must('ResetControls',{});eq(reset.State.ControlBindings.Forward,'W');eq(reset.State.ControlBindings.Ability,'F');must('RemapControl',{Action='Sonar',Key='Y'})
-- Actual local event/capture/economy/funnel metrics, no duplicate on receipt retry.
check(metrics:Phase(uid,1,'Flight'));check(metrics:Phase(uid,1,'Capture'));check(metrics:CaptureOutcome(uid,{AttemptId='world/attempt/1',Outcome='Attempt'}));check(not metrics:CaptureOutcome(uid,{AttemptId='world/attempt/1',Outcome='Attempt'}));check(metrics:CaptureOutcome(uid,{AttemptId='world/attempt/1',Outcome='Miss'}));check(not metrics:CaptureOutcome(uid,{AttemptId='world/attempt/1',Outcome='Miss'}));check(not metrics:CaptureOutcome(uid,{AttemptId='world/attempt/2',Outcome='arbitrary client string'}))
check(metrics:CaptureOutcome(uid,{AttemptId='world/attempt/2',Outcome='Attempt'}));now+=42
local captured,receipt=a:SecureSpecimen(uid,gen,'prefs/capture/1','PEBBLEFIN','Standard','GUPPY-01');check(captured);check(metrics:Secured(uid,receipt,a:GetOwnerState(uid)));check(not metrics:Secured(uid,receipt,a:GetOwnerState(uid)));eq(metrics:Snapshot().Metrics.FirstCatchSeconds.Sum,42)
check(metrics:Phase(uid,1,'Flight'));check(metrics:Phase(uid,1,'Docking'));check(metrics:Phase(uid,1,'Docked'));eq(metrics:Snapshot().Metrics.ExpeditionStarted.Count,1);eq(metrics:Snapshot().Metrics.ExpeditionReturned.Count,1);eq(metrics:Snapshot().Metrics.ExpeditionCaptures.Sum,1)
local unloaded,ur=a:Unload(uid,gen,'prefs/unload/1');check(unloaded);check(metrics:Unloaded(uid,ur,a:GetOwnerState(uid)));check(not metrics:Unloaded(uid,ur,a:GetOwnerState(uid)));must('Exhibit',{SpecimenId=receipt.SpecimenId,TankId='TankStarterA'});eq(metrics:Snapshot().Metrics.SpecimenExhibited.Count,1)
check(metrics:Damage(uid,6,2));check(not metrics:Damage(uid,-1,0));eq(metrics:Snapshot().Metrics.ShieldUsed.Sum,6);eq(metrics:Snapshot().Metrics.HullLost.Sum,2)
local proof={OwnerUserId=uid,EventId='Event_1_Stormfront',Kind='Stormfront',Result='Escaped'};check(metrics:EventOutcome(uid,proof));check(not metrics:EventOutcome(uid,proof));eq(metrics:Snapshot().Metrics.EventEscaped.Count,1)
check(metrics:CaptureOutcome(uid,{AttemptId='boss/1/attempt/1',BossEncounterId='boss/1',Outcome='MiremawAttempt',IsBoss=true}));check(not metrics:CaptureOutcome(uid,{AttemptId='boss/1/attempt/2',BossEncounterId='boss/1',Outcome='MiremawAttempt',IsBoss=true}));eq(metrics:Snapshot().Metrics.MiremawAttempt.Count,1)
check(metrics:Remove(uid,a:GetOwnerState(uid)));check(not metrics:Remove(uid,nil));check(a:Release(uid,gen));local snap=metrics:Snapshot();eq(snap.Owners,nil);eq(snap.Seen,nil);eq(snap.TutorialExit[1],nil);check(snap.Metrics.TutorialLeftAtStep~=nil)
-- Actual durable server UTC-day retention marker and preference rejoin.
now+=86400;local b,bs=setup('prefs-2');local joined,bad=b:Admit(uid);check(joined);check(bad.Day1Return);check(not bad.FirstVisit);local restored=b:GetOwnerState(uid);eq(restored.Preferences.CameraSensitivity,1.7);eq(restored.Preferences.AmbienceVolume,.25);eq(restored.Preferences.AutoStabilise,false);eq(restored.Preferences.AimAssist,false);eq(restored.Preferences.HudScale,1.15);eq(restored.Preferences.MusicVolume,.3);eq(restored.ControlBindings.Sonar,'Y');eq(restored.Preferences.GamepadPreset,'Southpaw');check(metrics:Admit(uid,restored,bad));eq(metrics:Snapshot().Metrics.Day1Return.Count,1)
check(b:Release(uid,bad.Generation));metrics:Remove(uid,restored);local j2,ad2=b:Admit(uid);check(j2);check(not ad2.Day1Return);check(not ad2.FirstVisit);check(metrics:Admit(uid,b:GetOwnerState(uid),ad2));eq(metrics:Snapshot().Metrics.Day1Return.Count,1)
-- Older V2 record with no previous visit tracking is historical-unknown; no
-- false Day1 metric is fabricated on migration/rejoin.
local old=P.New(702,now,{Version=1,Status='Complete'});old.Analytics=nil;old.Preferences=nil;db.Data.User_702={Data=old}
local h,ha=b:Admit(702);check(h);check(not ha.FirstVisit);check(not ha.Day1Return);eq(b:GetOwnerState(702).Preferences.CameraSensitivity,1)
check(b:Release(702,ha.Generation));now+=86400;local hr,har=b:Admit(702);check(hr);check(not har.Day1Return)
-- Sink contains only fixed aggregate names and numbers, nothing owner-specific.
for _,entry in ipairs(safeSink)do eq(type(entry.Name),'string');eq(type(entry.Value),'number');eq(entry.UserId,nil);eq(entry.Position,nil);check(not string.find(entry.Name,tostring(uid),1,true))end
metrics:Destroy();print('Actual preference migration, durable settings and private local metrics: '..checks..' assertions passed')
