--!nonstrict
local Roblox=require('@lune/roblox')
local V=Roblox.Vector3
local W=require('../src/overhaul_world/WorldConfig')
local P=require('../src/aquarium/AquariumProfile')
local Store=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local Research=require('../src/aquarium/ResearchProgressionService')
local Event=require('../src/aquarium/EnvironmentalEventService')
local checks=0
local function check(v,msg)checks+=1;assert(v,msg or 'check '..checks)end
local function eq(a,b,msg)check(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a))end
local function vec(t)return V.new(t.X,t.Y,t.Z)end
local now=1700400000;local world='research-world-unique';local tokens=0
local db={Rows={}}
function db:GetAsync(k)return P.Copy(self.Rows[k])end
function db:UpdateAsync(k,fn)local r=fn(P.Copy(self.Rows[k]));if r then self.Rows[k]=P.Copy(r);return P.Copy(r)end end
local store=Store.new({Backend=db,StoreName=Store.StoreName,Clock=function()return math.floor(now)end,Token=function()tokens+=1;return 'token-'..tokens end,JobId='research',LegacyReader=function()return true,{Version=1,Status='Complete'}end})
local actor={};local vehicle={}
function vehicle:GetState(uid)return actor[uid]end
function vehicle:GetPlotGeneration(uid,gen)local a=actor[uid];return if a and a.Generation==gen then a.PlotGeneration else nil end
function vehicle:IsActive(uid,gen)local a=actor[uid];return a and a.Generation==gen and (a.Phase=='Flight' or a.Phase=='Capture')end
function vehicle:GetAllStates()local out={};for _,a in pairs(actor)do table.insert(out,a)end;return out end
local aquarium=A.new({Store=store,Clock=function()return math.floor(now)end,AuthorizeOwner=function()return true end,IsDocked=function(uid)return actor[uid] and actor[uid].Phase=='Docked'end,CanCapture=function(uid)return actor[uid] and actor[uid].Phase=='Capture'end})
local uid,other=801,802;local gen={}
for _,u in ipairs({uid,other})do local ok,a=aquarium:Admit(u);check(ok);gen[u]=a.Generation;actor[u]={OwnerUserId=u,WorldSessionId=world,VehicleId='vehicle-'..u,Generation=1,PlotGeneration=a.Generation,FrameId='GUPPY-01',Phase='Flight',Position=V.new(205,-15,100),Velocity=V.zero,WaterType='Freshwater',Hull=100}end
local function owner()return aquarium:GetOwnerState(uid)end
local function session(a)return a.WorldSessionId..':'..a.Generation..':'..a.VehicleId end
local changes=0;local sonarChanges=0;local event;local proofs={};local damage=0
local research=Research.new({Aquarium=aquarium,Vehicle=vehicle,World=W,WorldId=world,Now=function()return now end,Spawn=function(f)f()end,OnChanged=function(_,result)changes+=1;if result.Kind=='Sonar'then sonarChanges+=1 end end,VerifyEventProof=function(u,p)return event:VerifyCompletion(u,p)end})
event=Event.new({World=W,WorldId=world,Now=function()return now end,Seed=41,GetActors=function()return vehicle:GetAllStates()end,OnCompleted=function(u,p)table.insert(proofs,p);return research:OnEventCompleted(u,p)end,OnDamage=function(_,_,amount)damage+=amount end})
local checkpoints=now
local function tick(dt)
 now+=dt;event:Step();research:Step({uid,other})
 if now-checkpoints>=40 then check(aquarium:Checkpoint(uid));check(aquarium:Checkpoint(other));checkpoints=now end
end
local function sonar(u,seq,has)
 local a=actor[u];local ok,r=research:OnSonar(u,{SessionId=session(a),Sequence=seq,HasPebblefin=has,Count=if has then 1 else 0});if ok then event:RecordSonar(u,a.Generation)end;return ok,r
end
-- Actual server proof, verified composite session, first-contact once; no
-- remote can call this module. Repeated scans do not farm endless writes.
check(not research:OnSonar(uid,{SessionId='forged',Sequence=1,HasPebblefin=true}));check(sonar(uid,1,true));check(not sonar(uid,1,true))
local found=false;for _,q in ipairs(owner().Quests.Achievements)do if q.Id=='FirstContact' then eq(q.Progress,1);found=true end end;check(found)
local initialChanges=sonarChanges
for i=2,30 do check(sonar(uid,i,true));tick(.5)end;check(sonarChanges-initialChanges<=5,'daily sonar persistence bounded')
-- Actual earned three species, exhibitions (no currency injection).
local request=0
local function op(action,data)
 local p=owner();request+=1;local r=aquarium:ApplyOwner(uid,{Generation=gen[uid],Sequence=p.NextSequence,RequestId='research-op-'..request,Action=action,Payload=data or {}});check(r.Ok,action..' '..tostring(r.Reason));return r
end
local function capture(species,id)local a=actor[uid];a.Phase='Capture';local ok,r=aquarium:SecureSpecimen(uid,gen[uid],id,species,'Standard',a.FrameId);check(ok,tostring(r));return r.SpecimenId end
local function unload(id)actor[uid].Phase='Docked';check(aquarium:Unload(uid,gen[uid],id))end
local first=capture('PEBBLEFIN','research/capture/1');local second=capture('DARTFIN','research/capture/2');local third=capture('BRISTLEBACK','research/capture/3');unload('research/unload/1')
op('Exhibit',{SpecimenId=first,TankId='TankStarterA'});op('Exhibit',{SpecimenId=second,TankId='TankStarterB'});op('Store',{SpecimenId=first});op('Exhibit',{SpecimenId=third,TankId='TankStarterA'});eq(owner().ResearchStars,3)
-- Deep survey before Tier 3 cannot grant stars, despite actual physical point.
actor[uid].Phase='Flight';actor[uid].Position=vec(W.DeepSurveyPoint);research:Step({uid,other});check(not research:Snapshot(uid).NearSiteId);eq(owner().Surveys.DeepGrottoSurvey,false);actor[uid].Position=V.new(205,-15,100)
-- Schedule real warning and active phases; actor A moves/qualifies, actor B
-- idle never claims. No client-supplied completion or proximity touch award.
local kinds={};local eventCount=0;local lastId=nil;local startTime=now
for step=1,3000 do
 tick(.5);local e=event:Snapshot()
 if e.Phase=='Warning' then
  if e.EventId~=lastId then lastId=e.EventId;eventCount+=1;kinds[e.Kind]=true;check(e.StartsAt-e.WarningAt>=12);check(e.EndsAt>e.StartsAt);eq(event:ExternalCurrent(uid,actor[uid].Generation,e.Center),V.zero)end
 elseif e.Phase=='Active' then
  local a=actor[uid];local b=actor[other];local elapsed=now-e.StartsAt
  -- A trusted trajectory in outer safe event region, not on its center.
  local radial=e.Radius*.63;local theta=elapsed*.13
  a.Position=e.Center+V.new(math.cos(theta)*radial,0,math.sin(theta)*radial);a.Velocity=V.new(-math.sin(theta),0,math.cos(theta))*radial*.13
  b.Position=e.Center+V.new(e.Radius*.6,0,0);b.Velocity=V.zero
  local current=event:ExternalCurrent(uid,a.Generation,a.Position);check(current.Magnitude<=5.7+1e-5);eq(event:ExternalCurrent(uid,a.Generation+1,a.Position),V.zero);eq(event:ExternalCurrent(uid,a.Generation,e.Center+V.new(e.Radius+4,0,0)),V.zero)
  if elapsed>=26 then a.Position=e.Center+V.new(e.Radius+15,0,0);a.Velocity=V.zero end
 elseif e.Phase=='Ended' then eq(event:ExternalCurrent(uid,actor[uid].Generation,e.Center),V.zero) end
 local completed=0;for _,v in pairs(owner().EventsCompleted)do if v then completed+=1 end end
 if completed>=2 then break end
end
check(now-startTime<=1500,'two distinct events reachable');check(eventCount>=2);check(owner().Tier>=2,'actual environmental event proofs unlock Tier2');check(owner().ResearchStars>=5);eq(aquarium:GetOwnerState(other).ResearchStars,0);check(#proofs>=2);for _,p in ipairs(proofs)do eq(p.OwnerUserId,uid);check(p.ParticipatedSeconds>=15)end
check(not research:OnEventCompleted(uid,{WorldSessionId=world,EventId='fake',Kind='Stormfront',OwnerUserId=uid,VehicleGeneration=actor[uid].Generation,ParticipatedSeconds=40,CompletedAt=now}))
-- Earn room/fleet cost from actual pods and sales, then verify the two real
-- survey points with explicit sonar + continuous slow hold evidence.
actor[uid].Phase='Docked'
for i=1,8 do
 if owner().Coins>=2100 then break end
 local ids={capture('PEBBLEFIN','research/extra/'..i..'/a'),capture('DARTFIN','research/extra/'..i..'/b'),capture('BRISTLEBACK','research/extra/'..i..'/c')};unload('research/extra/unload/'..i)
 for _,sid in ipairs(ids)do op('Sell',{SpecimenId=sid,Confirm=true})end
end
if owner().Aquarium.UnclaimedCoins>0 then op('CollectIncome')end
check(owner().Aquarium.Level>=2);op('BuyRoom',{RoomId='ReefWing'});op('BuyFrame',{FrameId='MANTA-02'});op('SelectFrame',{FrameId='MANTA-02'})
local a=actor[uid];a.Generation+=1;a.VehicleId='manta';a.FrameId='MANTA-02';a.WaterType='Saltwater';a.Phase='Flight';a.Position=vec(W.SaltSurveyPoint);a.Velocity=V.zero
research:Step({uid,other});eq(research:Snapshot(uid).NearSiteId,'SaltwaterSurvey');check(research:Snapshot(uid).NeedsSonar)
for _=1,10 do tick(.5)end;eq(owner().Surveys.SaltwaterSurvey,false)
check(sonar(uid,1,false));tick(.5);a.Position=vec(W.SaltSurveyPoint)+V.new(30,0,0);tick(.5);eq(owner().Surveys.SaltwaterSurvey,false)
a.Position=vec(W.SaltSurveyPoint);a.Velocity=V.new(12,0,0);check(sonar(uid,2,false));for _=1,8 do tick(.5)end;eq(owner().Surveys.SaltwaterSurvey,false)
a.Velocity=V.zero;for _=1,8 do tick(.5)end;check(owner().Surveys.SaltwaterSurvey);local saltStars=owner().ResearchStars;check(sonar(uid,3,false));for _=1,10 do tick(.5)end;eq(owner().ResearchStars,saltStars)
local n=capture('NEEDLEFIN','research/needles');local g=capture('GLOWGILL','research/glow');unload('research/salt-unload');check(owner().Tier>=3);op('SelectFrame',{FrameId='GUPPY-01'})
a.Generation+=1;a.VehicleId='guppy2';a.FrameId='GUPPY-01';a.WaterType='Freshwater';a.Phase='Flight';a.Position=vec(W.DeepSurveyPoint);a.Velocity=V.zero
check(W.CanOccupy('GUPPY-01',a.Position));check(not W.CanOccupy('MANTA-02',a.Position));research:Step({uid,other});eq(research:Snapshot(uid).NearSiteId,'DeepGrottoSurvey');check(sonar(uid,1,false));for _=1,8 do tick(.5)end;check(owner().Surveys.DeepGrottoSurvey);check(not aquarium:CanStartMiremaw(uid,gen[uid]));check(owner().ResearchStars>=12)
-- Scheduler bounded rotation and one shared event over many seeds, no actor
-- = no events, warning/ended/incorrect region = zero force, no repeat >2.
local observed={};local starts=0
for seed=1,8 do
 local t=1000;local fake={OwnerUserId=91,WorldSessionId='rotation',Generation=1,Phase='Flight',Hull=100,WaterType='Freshwater',Position=V.new(210,-15,100),Velocity=V.zero}
 local e=Event.new({World=W,WorldId='rotation',Now=function()return t end,Seed=seed,GetActors=function()return {fake}end,OnCompleted=function()return true end})
 local prev,run,last,prevWarning=nil,0,nil,nil
 for k=1,2500 do t+=1;e:Step();local s=e:Snapshot();if s.Phase=='Warning' and s.EventId~=last then
  starts+=1;observed[s.Kind]=true;if s.Kind==prev then run+=1 else run=1;prev=s.Kind end;check(run<=2);check(s.StartsAt>s.WarningAt);check(s.EndsAt>s.StartsAt);if prevWarning then check(s.WarningAt-prevWarning>=240)end;prevWarning=s.WarningAt;last=s.EventId
  if s.Kind=='Whirlpool' then check((V.new(fake.Position.X,0,fake.Position.Z)-V.new(s.Center.X,0,s.Center.Z)).Magnitude>=s.Radius+22)end
 end end;e:Destroy()
end
check(observed.Stormfront and observed.Whirlpool and observed.SiltBloom);check(starts>30)
-- SiltBloom must genuinely be available in the only Glowgill habitat (salt).
-- Test canonical schedule, whole cardinal radius, true MANTA certificate and
-- physical dock clearance, not an invented visual-only salt event.
local saltTime=1000;local saltActor={OwnerUserId=92,WorldSessionId='salt-silt',Generation=1,Phase='Flight',Hull=100,WaterType='Saltwater',Position=V.new(205,-15,-240),Velocity=V.zero}
local saltEvent=Event.new({World=W,WorldId='salt-silt',Now=function()return saltTime end,Seed=31,GetActors=function()return {saltActor}end});local foundSaltSilt=false
for _=1,9000 do saltTime+=1;saltEvent:Step();local activeEvent=saltEvent:Snapshot();if activeEvent.Kind=='SiltBloom'and activeEvent.Phase=='Warning'then
 check(activeEvent.WaterType=='Saltwater');eq(activeEvent.RegionId,'SaltglassReach');check(W.CanOccupy('MANTA-02',activeEvent.Center));check(activeEvent.DepthMin<activeEvent.Center.Y and activeEvent.DepthMax>activeEvent.Center.Y)
 for _,direction in ipairs({V.xAxis,-V.xAxis,V.zAxis,-V.zAxis})do eq(W.RegionAt(activeEvent.Center+direction*activeEvent.Radius).WaterType,'Saltwater')end
 for _,dock in pairs(W.SaltLaunches)do local dx=activeEvent.Center.X-dock.Position.X;local dz=activeEvent.Center.Z-dock.Position.Z;check(math.sqrt(dx*dx+dz*dz)>activeEvent.Radius+12,'Silt cannot cover dock')end
 foundSaltSilt=true;break
end end;check(foundSaltSilt,'Actual salt-only scheduler must offer SiltBloom');saltEvent:Destroy()

local noActorTime=0;local noActor=Event.new({World=W,WorldId='none',Now=function()return noActorTime end,Seed=1,GetActors=function()return {}end});for _=1,500 do noActorTime+=1;noActor:Step();eq(noActor:Snapshot().Phase,'Idle')end
-- An emergency recall repairs the vessel immediately, but must invalidate
-- genuine partial participation rather than turn failure into a survival award.
local recallTime=0;local recallActor={OwnerUserId=91,WorldSessionId='recall-test',Generation=1,Phase='Flight',Hull=100,WaterType='Freshwater',Position=V.new(210,-15,100),Velocity=V.zero};local recalled=0;local failed=false
local recallEvent=Event.new({World=W,WorldId='recall-test',Now=function()return recallTime end,Seed=41,GetActors=function()return {recallActor}end,OnCompleted=function()recalled+=1;return true end})
for _=1,440 do recallTime+=.5;recallEvent:Step();local event=recallEvent:Snapshot()
 if event.Phase=='Active'and not failed then local elapsed=recallTime-event.StartsAt;local r=event.Radius*.6;recallActor.Position=event.Center+V.new(math.cos(elapsed*.13)*r,0,math.sin(elapsed*.13)*r);recallActor.Velocity=V.xAxis*3
  if elapsed>=26 then check(recallEvent:InvalidateParticipant(91,1));failed=true;recallActor.Phase='Docked';recallActor.Hull=100 end
 end
end
check(failed);eq(recalled,0);recallEvent:Destroy()
print('Actual V12 research and shared environmental events: '..checks..' assertions, '..starts..' scheduled event starts, '..#proofs..' genuine participation proofs')

do
 local e=setmetatable({Event={EventId='test'},Participants={[7]={Generation=1,Seconds=3}},Actors={[7]={Generation=1}},Completed={},Proofs={}},Event)
 local saved=false
 local tracker={recordedEvent=function()return saved end}
 assert(e:ownerReport(7,tracker).Progress=='Participating' and e:ownerReport(8,tracker).Progress==nil)
 e.Completed[7]=true;e.Proofs[7]={EventId='test',OwnerUserId=7,VehicleGeneration=1}
 assert(e:ownerReport(7,tracker).Progress=='Pending')
 saved=true;assert(e:ownerReport(7,tracker).Progress=='Confirmed')
 e.Actors[7].Generation=2;assert(e:ownerReport(7,tracker).Progress==nil)
 e.Participants[7]={Generation=2,Seconds=3};assert(e:ownerReport(7,tracker).Progress==nil)
 e.Participants[7]={Generation=1,Seconds=3};e.Actors[7].Generation=1
 e.Proofs[7].EventId='prior';assert(e:ownerReport(7,tracker).Progress==nil)
end

-- Isolated event save lifecycle: the durable admission receipt remains
-- exact while the vehicle-owner row is absent/replaced, never crossing
-- a replacement admission, never becoming confirmed before the save.
do
 local admitted={Generation=7};local ready=false;local pending=nil;local t=100
 local a={}
 function a:GetAdmission(_uid)return admitted end
 function a:AwardMilestone(_uid,_generation,_key,_kind,_value)
  if ready then return true,{} end
  return false,'SavePending'
 end
 local tracker=Research.new({Aquarium=a,Vehicle={},World=W,WorldId='receipt-world',Now=function()return t end,
  Spawn=function(f)assert(pending==nil);pending=f end})
 local key='research/event/receipt-world/accepted'
 assert(tracker:_queue(7,key,'Event','Stormfront'))
 assert(not tracker:recordedEvent(7,'accepted'))
 assert(tracker.Owners[7]==nil);local run=pending;pending=nil;run()
 assert(not tracker:recordedEvent(7,'accepted') and tracker:HasPending(7))
 ready=true;t+=2;tracker:_drain(7)
 run=pending;pending=nil;run()
 assert(tracker:recordedEvent(7,'accepted') and not tracker:HasPending(7))
 assert(not tracker:recordedEvent(7,'unrelated') and not tracker:recordedEvent(8,'accepted'))
 tracker.Owners[7]={PlotGeneration=7,VehicleGeneration=1}
 tracker:Remove(7);tracker.Owners[7]={PlotGeneration=7,VehicleGeneration=2}
 assert(tracker:recordedEvent(7,'accepted'))
 admitted={Generation=8}
 assert(not tracker:recordedEvent(7,'accepted'))
 tracker:Step({});assert(tracker.ConfirmedEvents[7]==nil)
 assert(tracker:_queue(7,'research/event/receipt-world/later','Event','SiltBloom'))
 admitted={Generation=9};run=pending;pending=nil;run()
 assert(not tracker:recordedEvent(7,'later') and tracker.ConfirmedEvents[7]==nil)
 tracker:Destroy()
end
