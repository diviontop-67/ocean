-- Independently reproduced exact HEAD 86d41a74; these are the fixed regressions. Real services; only
-- DataStore backend, authoritative vehicle/clock and source proof boundaries simulated.
local R=require('@lune/roblox');local V,CF=R.Vector3,R.CFrame
local P=require('../src/aquarium/AquariumProfile')
local Gear=require('../src/aquarium/GearCatalog')
local A=require('../src/aquarium/AquariumService')
local Store=require('../src/aquarium/ProfileStore')
local Research=require('../src/aquarium/ResearchProgressionService')
local Event=require('../src/aquarium/EnvironmentalEventService')
local C=require('../src/subcapture/SubCaptureService')
local Control=require('../src/subcapture/ArcadeControlService')
local Encounter=require('../src/subcapture/CreatureEncounterService')
local W=require('../src/overhaul_world/WorldConfig')
local n=0;local function ck(v,msg)n+=1;assert(v,msg or 'failure '..n)end
local function eq(a,b,m)ck(a==b,(m or 'equal')..' got '..tostring(a)..' expected '..tostring(b))end
local function vec(x)return V.new(x.X,x.Y,x.Z)end
local function setup(uid,day,legacy,twoGear)
 local now=day*86400+100;local serial=0;local db={Rows={},FailAfter=false,FailBefore=false}
 function db:GetAsync(k)return P.Copy(self.Rows[k])end
 function db:UpdateAsync(k,f)if self.FailBefore then self.FailBefore=false;error("before write")end;local d=f(P.Copy(self.Rows[k]));if d then self.Rows[k]=P.Copy(d)end;if self.FailAfter then self.FailAfter=false;error("lost reply")end;return P.Copy(d)end
 if legacy or twoGear then
  local p=P.New(uid,now,{Version=1,Status='Complete'})
  if legacy then p.Quests.Daily={Key=day,Version=1,Counters={Sonar=4},Claims={}}end
  if twoGear then p.Coins=1000;local ok,item=Gear.Apply(p,'BuyWeapon',{WeaponId='BubbleRepeater'});ck(ok);ck(Gear.Apply(p,'EquipWeapon',{FrameId='GUPPY-01',Slot=2,ItemId=item.ItemId}))end
  ck(P.Validate(p,uid));db.Rows['User_'..uid]={Data=p}
 end
 local store=Store.new({Backend=db,StoreName=Store.StoreName,Clock=function()return math.floor(now)end,Token=function()serial+=1;return 'audit-lease-'..serial end,JobId='audit',LegacyReader=function()return true,{Version=1,Status='Complete'}end})
 local control,research;local aquarium=A.new({Store=store,Clock=function()return math.floor(now)end,AuthorizeOwner=function()return true end,IsDocked=function()return true end,CanCapture=function()return true end,VerifyGearUse=function(...)return control and control:VerifyAcceptedGearUse(...) or false end,VerifyMilestone=function(...)return research and research:VerifyAwardMilestone(...)or false end})
 local ok,ad= aquarium:Admit(uid);ck(ok,tostring(ad))
 local a={OwnerUserId=uid,WorldSessionId='audit-world',Generation=1,VehicleId='vehicle-'..uid,ExpeditionId='vehicle-'..uid..':trip:1',FrameId='GUPPY-01',Phase='Flight',WaterType='Freshwater',RegionId='StormglassBasin',Hull=100,Velocity=V.zero,Position=vec(W.GetSpawnSites('SunlitShelf')[1].Position)};a.Pose=CF.new(a.Position)
 local vehicle={};function vehicle:GetState(u)return u==uid and a or nil end;function vehicle:GetPlotGeneration(u,g)return u==uid and g==a.Generation and ad.Generation or nil end;function vehicle:IsActive(u,g)return u==uid and g==a.Generation and (a.Phase=='Flight'or a.Phase=='Capture')end
 local f={Aq=aquarium,Store=store,DB=db,Actor=a,Vehicle=vehicle,Ad=ad,Now=function()return now end,Advance=function(dt)now+=dt end,SetControl=function(x)control=x end,SetResearch=function(x)research=x end,Rejoin=function()local ok,new=aquarium:Admit(uid);ck(ok);ad=new;return new end}
 return f
end
local function quest(p,kind,id)for _,q in ipairs(p.Quests[kind])do if q.Id==id then return q end end end
local function gearFixture(uid,twoGear)
 local f=setup(uid,20000,false,twoGear);local a=f.Actor;a.Pose=CF.new(0,-12,0);a.Position=a.Pose.Position
 local enc=Encounter.new({Now=f.Now,WorldId='audit-world',ClearPath=function()return true end});enc:AddZone({Id='SunlitShelf',WaterType='Freshwater',Center=a.Position,HalfExtents=V.new(100,10,100)});enc:SetActors({a})
 local uses=0;local ctl=Control.new({Now=f.Now,Encounter=enc,Aquarium=f.Aq,ClearPath=function()return true end,Spawn=function(fn)fn()end,OnUse=function()uses+=1 end});f.SetControl(ctl)
 local function use(i,slot)
  local e=assert(enc:Spawn({SpeciesId='DARTFIN',ZoneId='SunlitShelf',Position=V.new(0,-12,-9),SizeClass='Standard',Seed=i}));local guard=e.Guard
  local ok,why=ctl:Handle(uid,a,a.ExpeditionId,f.Ad.Generation,slot or 1,e.Id,'Tap');f.Advance(1.5)
  return ok,why,e.Guard<guard
 end
 return f,ctl,use,function()return uses end
end
-- S5a exact actual six accepted effects, two batches, first successful write.
do
 local uid=501;local f,c,use,uses=gearFixture(uid)
 for i=1,6 do local ok,_,hit=use(i);ck(ok and hit,'actual accepted effect '..i)end
 eq(uses(),6);eq(#c.UseBatches[uid],2);eq(c.UseBatches[uid][1].Count,5);eq(c.UseBatches[uid][2].Count,1)
 local receipt=c.UseBatches[uid][1].Id
 f.DB.FailAfter=true;ck(not c:FlushUser(uid));c:Remove(uid);ck(c:HasPending(uid));eq(#c.UseBatches[uid],2)
 ck(c.UseBatches[uid][1].Sealed and c.UseBatches[uid][1].Id==receipt,'exact pending lost-ack receipt retained')
 -- Normal departure retains same lease while the accepted backlog drains.
 f.Advance(3.1);c:TickLedger();eq(#c.UseBatches[uid],1)
 ck(c:FlushUser(uid));ck(not c:HasPending(uid));eq(f.Aq:GetOwnerState(uid).Gear.Inventory['Gear_'..uid..'_1'].Proficiency,6)
 ck(f.Aq:Release(uid,f.Ad.Generation));f.Advance(181);c:TickLedger();f.Rejoin()
 eq(f.Aq:GetOwnerState(uid).Gear.Inventory['Gear_'..uid..'_1'].Proficiency,6,'all actual uses durable once after rejoin')
 print('S5 departure fixed: actual six accepted effects, lost-ack same receipt and all six durable.')
end
-- S5b actual loadout, 61 distinct registered targets, no ledger flush as
-- during prolonged backlog. Effect 61 commits Guard after ledger cap reached.
do
 local uid=502;local f,c,use,uses=gearFixture(uid)
 for i=1,60 do local ok,_,hit=use(i);ck(ok and hit,'actual accepted effect '..i)end
 local slot=c.Entries[uid].Slots[1];local ready,burst,id=slot.ReadyAt,slot.BurstRemaining,c.Entries[uid].NextId
 local ok,why,hit=use(61);ck(not ok and why=='ProgressionBusy' and not hit,'full actual ledger denies before effect')
 eq(slot.ReadyAt,ready);eq(slot.BurstRemaining,burst);eq(c.Entries[uid].NextId,id,'no fake accepted effect cue')
 local count=0;for _,b in ipairs(c.UseBatches[uid])do count+=b.Count end
 eq(#c.UseBatches[uid],12);eq(count,60);eq(uses(),60)
 for _=1,14 do if c:FlushUser(uid)then break end end;ck(not c:HasPending(uid))
 eq(f.Aq:GetOwnerState(uid).Gear.Inventory['Gear_'..uid..'_1'].Proficiency,60)
 local accepted,_,actual=use(62);ck(accepted and actual,'backpressure clears once durable capacity available');ck(c:FlushUser(uid))
 eq(f.Aq:GetOwnerState(uid).Gear.Inventory['Gear_'..uid..'_1'].Proficiency,61)
 print('S5 saturation fixed: 12 batches retain60 actual effects; 61st denied before mutation; real retry after drain credits once.')
end
-- S6 real environmental service schedules one event, actual actor qualifies
-- in water, then busy profile at completion and immediate normal release.
do
 local uid=503;local f=setup(uid,20000,false);local a=f.Actor;local ev;local proof
 local research=Research.new({Aquarium=f.Aq,Vehicle=f.Vehicle,World=W,WorldId=a.WorldSessionId,Now=f.Now,Spawn=function(fn)fn()end,VerifyEventProof=function(u,p)return ev:VerifyCompletion(u,p)end})
 f.SetResearch(research)
 ev=Event.new({World=W,WorldId=a.WorldSessionId,Now=f.Now,Seed=41,GetActors=function()return {a}end,OnCompleted=function(u,p)proof=p;return research:OnEventCompleted(u,p)end})
 local lastCheck=f.Now()
 for i=1,420 do
  f.Advance(.5);local s=ev:Snapshot()
  if s.Phase=='Active'then local elapsed=f.Now()-s.StartsAt;local r=s.Radius*.6;a.Position=s.Center+V.new(math.cos(elapsed*.13)*r,0,math.sin(elapsed*.13)*r);a.Pose=CF.new(a.Position)
   if f.Now()>=s.EndsAt then f.Aq.InFlight[uid]=true end
  end
  ev:Step();if f.Now()-lastCheck>=35 and not f.Aq.InFlight[uid]then ck(f.Aq:Checkpoint(uid));lastCheck=f.Now()end
  if ev.Completed and ev.Completed[uid] then break end
 end
 ck(proof and ev.Completed[uid],'real event marked completed with accepted queue');eq(#research.Queues[uid].Items,1)
 f.Aq.InFlight[uid]=nil;research:Remove(uid);ck(research:HasPending(uid),'accepted departure proof remains under same lease')
 f.DB.FailAfter=true;f.Advance(3);research:Step({});ck(research:HasPending(uid),'ambiguous durable event write stays immutable')
 f.Advance(3);research:Step({});ck(not research:HasPending(uid),'genuinely disconnected proof drained before release')
 ck(f.Aq:Release(uid,f.Ad.Generation));f.Advance(181);research:Step({});f.Rejoin()
 local p=f.Aq:GetOwnerState(uid);eq(p.ResearchStars,1);eq(f.Store:Get(uid).Quests.Achievements.Counters.Events,1)
 print('S6 fixed: genuine completed event, busy/lost-ack detached actor, same lease drain, exactly one durable award after rejoin.')
end
-- S7 old active daily fifth scan while busy followed by real FirstContact.
do
 local uid=504;local f=setup(uid,20000,true);local a=f.Actor
 local r=Research.new({Aquarium=f.Aq,Vehicle=f.Vehicle,World=W,WorldId=a.WorldSessionId,Now=f.Now,Spawn=function(fn)fn()end});f.SetResearch(r)
 eq(quest(f.Aq:GetOwnerState(uid),'Daily','Sonar5').Progress,4)
 f.Aq.InFlight[uid]=true
 ck(r:OnSonar(uid,{SessionId=a.ExpeditionId,Sequence=1,HasPebblefin=false,Count=0}))
 ck(r:OnSonar(uid,{SessionId=a.ExpeditionId,Sequence=2,HasPebblefin=true,Count=1,ObservedZones={SunlitShelf=true}}))
 eq(#r.Queues[uid].Items,2);eq(r.Queues[uid].Items[1].Value,'Scan');eq(r.Queues[uid].Items[2].Value,'PEBBLEFIN')
 f.Aq.InFlight[uid]=nil;for _=1,3 do f.Advance(3);r:Step({uid})end;local p=f.Aq:GetOwnerState(uid);eq(quest(p,'Daily','Sonar5').Progress,5);eq(quest(p,'Achievements','FirstContact').Progress,1)
 eq(f.Store:Get(uid).Quests.Achievements.Counters.FirstContact,1,'exactly one First Contact');ck(not r:OnSonar(uid,{SessionId=a.ExpeditionId,Sequence=2,HasPebblefin=true}),'duplicate actual proof denied')
 print('S7 fixed: fifth ordinary legacy scan cannot suppress separately retained First Contact; exactly one durable credit.')
end
-- S9 exact normal CaptSvc.Handle accepted sonar, 12 legitimate trusted
-- event milestone receipts temporarily busy, no user-derived proof.
do
 local uid=505;local f=setup(uid,20000,false);local a=f.Actor;local proofSet={}
 local r=Research.new({Aquarium=f.Aq,Vehicle=f.Vehicle,World=W,WorldId=a.WorldSessionId,Now=f.Now,Spawn=function(fn)fn()end,VerifyEventProof=function(_,p)return proofSet[p]==true end});f.SetResearch(r)
 local enc=Encounter.new({Now=f.Now,WorldId=a.WorldSessionId,ClearPath=function()return true end});enc:ConfigureWorld(W)
 local actualProof;local cap=C.new({Now=f.Now,Vehicle=f.Vehicle,Aquarium=f.Aq,Encounter=enc,ClearPath=function()return true end,Spawn=function(fn)fn()end,OnSonar=function(u,p)actualProof=p;return r:OnSonar(u,p)end})
 local daily=quest(f.Aq:GetOwnerState(uid),'Daily','FieldJournal');ck(daily and daily.ZoneId=='SunlitShelf' and daily.Progress==0)
 f.Aq.InFlight[uid]=true
 for i=1,12 do local p={OwnerUserId=uid,WorldSessionId=a.WorldSessionId,EventId='event/'..i,Kind=({'Stormfront','Whirlpool','SiltBloom'})[(i-1)%3+1],VehicleGeneration=a.Generation,ParticipatedSeconds=24,CompletedAt=f.Now()};proofSet[p]=true;ck(r:OnEventCompleted(uid,p))end
 eq(#r.Queues[uid].Items,12)
 ck(cap:Handle(uid,{SessionId=cap:Snapshot(uid).SessionId,Sequence=1,Action='Sonar'}),'actual accepted pulse')
 ck(actualProof and actualProof.HasPebblefin and actualProof.ObservedZones.SunlitShelf==true,'actual emitted ordinary Pebblefin/habitat proof');eq(#r.Queues[uid].Items,12);eq(r.Owners[uid].SonarSequence,1)
 local q=r.Queues[uid];ck(q.Critical.FirstContact and q.Critical.FieldJournal,'separate fixed one-shot lanes retain both actual proofs')
 eq(q.Critical.FirstContact.Value,'PEBBLEFIN');eq(q.Critical.FieldJournal.Value.DayKey,20000)
 ck(not r:VerifyAwardMilestone(uid,f.Ad.Generation,q.Critical.FirstContact.Key,'Sonar','PEBBLEFIN'),'not in-flight exact proof, no mutation authority')
 ck(not r:OnSonar(uid,actualProof),'already accepted sequence cannot replay')
 f.Aq.InFlight[uid]=nil;r:Remove(uid);cap:RemovePlayer(uid)
 for i=1,22 do f.Advance(2.1);r:Step({})end;ck(not r:HasPending(uid))
 ck(f.Aq:Release(uid,f.Ad.Generation));f.Advance(181);f.Rejoin()
 local p=f.Aq:GetOwnerState(uid);eq(quest(p,'Achievements','FirstContact').Progress,1);eq(quest(p,'Daily','FieldJournal').Progress,1)
 eq(f.Store:Get(uid).Quests.Achievements.Counters.Events,12,'ordinary accepted event receipts retained too')
 eq(f.Store:Get(uid).Quests.Achievements.Counters.FirstContact,1)
 print('S9 fixed: actual sonar emits both proofs despite full 12 general items, exact typed retention survives disconnect and durable rejoin.')
end
-- Distinct item switches create separate small batches: the 13th actual
-- attempted effect must backpressure too, not only five-use full batches.
do
 local uid=506;local f,c,use,uses=gearFixture(uid,true)
 for i=1,12 do local ok,_,hit=use(i,(i-1)%2+1);ck(ok and hit)end
 eq(#c.UseBatches[uid],12);for _,batch in ipairs(c.UseBatches[uid])do eq(batch.Count,1)end
 local ok,why,hit=use(13,1);ck(not ok and why=='ProgressionBusy'and not hit);eq(uses(),12)
 for _=1,12 do c:FlushUser(uid)end;ck(not c:HasPending(uid))
 local gear=f.Aq:GetOwnerState(uid).Gear.Inventory;eq(gear['Gear_'..uid..'_1'].Proficiency,6);eq(gear['Gear_'..uid..'_2'].Proficiency,6)
end
-- A genuine terminal token-loss detach does not replay unconfirmed accepted
-- old receipt authority through a replacement generation. Diagnostic proof
-- is bounded and never itself an award.
do
 local uid=507;local f,c,use=gearFixture(uid);local ok,_,hit=use(1);ck(ok and hit)
 local batch=c.UseBatches[uid][1];ck(not c:DetachProgress(uid,f.Ad.Generation+1),'foreign generation cannot detach')
 local old=f.DB.Rows['User_'..uid].SessionLock.Token
 f.DB.Rows['User_'..uid].SessionLock={Token='replacement-owner-token',JobId='other-server',ExpiresAt=math.floor(f.Now())+500}
 f.Advance(121);local restored,why=f.Store:RenewOwnLease(uid);ck(not restored and why=='LeaseLost','actual token comparison proves terminal loss')
 ck(c:DetachProgress(uid,f.Ad.Generation));ck(not c:HasPending(uid));eq(#c.LostProgress,1);eq(c.LostProgress[1].Id,batch.Id);eq(c.LostProgress[1].Count,1);eq(c.LostProgress[1].Generation,f.Ad.Generation)
 ck(not c:VerifyAcceptedGearUse(uid,f.Ad.Generation,batch.ItemId,1,batch.Id),'retired witness cannot authorize new mutation')
 eq(f.DB.Rows['User_'..uid].SessionLock.Token,'replacement-owner-token','old owner never overwrites current lease')
 ck(old~='replacement-owner-token')
end
-- Source-level explicit backpressure when even a required typed lane cannot
-- retain a NEW actual proof. The first intent must not partly enqueue or burn
-- the sequence; no accepted visual/cooldown until genuine capacity returns.
do
 local uid=508;local f=setup(uid,20000,false);local a=f.Actor;local proofSet={}
 local r=Research.new({Aquarium=f.Aq,Vehicle=f.Vehicle,World=W,WorldId=a.WorldSessionId,Now=f.Now,Spawn=function(fn)fn()end,VerifyEventProof=function(_,p)return proofSet[p]==true end});f.SetResearch(r)
 local enc=Encounter.new({Now=f.Now,WorldId=a.WorldSessionId,ClearPath=function()return true end});enc:ConfigureWorld(W)
 local cap=C.new({Now=f.Now,Vehicle=f.Vehicle,Aquarium=f.Aq,Encounter=enc,ClearPath=function()return true end,Spawn=function(fn)fn()end,OnSonar=function(u,p)return r:OnSonar(u,p)end})
 f.Aq.InFlight[uid]=true
 for i=1,12 do local p={OwnerUserId=uid,WorldSessionId=a.WorldSessionId,EventId='queued/'..i,Kind='Stormfront',VehicleGeneration=a.Generation,ParticipatedSeconds=24,CompletedAt=f.Now()};proofSet[p]=true;ck(r:OnEventCompleted(uid,p))end
 -- Exact retained prior-day FieldJournal occupies the reserved typed lane
 -- after an outage spanning midnight (seed its trusted queue entry only).
 ck(r:_enqueueMany(uid,{{Key='rf/19999/SunlitShelf',Kind='HabitatScan',Value={ZoneId='SunlitShelf',DayKey=19999},Lane='FieldJournal'}}))
 local session=cap:Snapshot(uid).SessionId;local accepted,why=cap:Handle(uid,{SessionId=session,Sequence=1,Action='Sonar'})
 ck(not accepted and why=='ResearchQueueBusy','actual pulse explicit backpressure, not silent success')
 ck(not r.Owners[uid].SonarSequence and not r.Queues[uid].Critical.FirstContact,'atomic no partial first-contact retention or dedupe')
 local view=cap:Snapshot(uid);ck(view.SonarAt==nil and view.SonarReadyAt==0 and #view.Sonar==0,'no fake scan or cooldown on rejected retention')
 f.Aq.InFlight[uid]=nil;for _=1,20 do f.Advance(2.1);r:Step({uid})end;ck(not r:HasPending(uid),'old exact expired UTC quest terminal, others drain')
 ck(cap:Handle(uid,{SessionId=session,Sequence=2,Action='Sonar'}),'genuine retry can retain new proof');r:Step({uid})
 local p=f.Aq:GetOwnerState(uid);eq(quest(p,'Achievements','FirstContact').Progress,1);eq(quest(p,'Daily','FieldJournal').Progress,1);eq(f.Store:Get(uid).Quests.Achievements.Counters.FirstContact,1)
end
-- Fresh v2 comparison: no obsolete legacy daily requirement, real First
-- Contact and pinned field journal credit independently under busy storage.
do
 local uid=509;local f=setup(uid,20000,false);local a=f.Actor
 local r=Research.new({Aquarium=f.Aq,Vehicle=f.Vehicle,World=W,WorldId=a.WorldSessionId,Now=f.Now,Spawn=function(fn)fn()end});f.SetResearch(r)
 f.Aq.InFlight[uid]=true;ck(r:OnSonar(uid,{SessionId=a.ExpeditionId,Sequence=1,HasPebblefin=false,Count=0}))
 ck(r:OnSonar(uid,{SessionId=a.ExpeditionId,Sequence=2,HasPebblefin=true,Count=1,ObservedZones={SunlitShelf=true}}));ck(r:HasPending(uid))
 f.Aq.InFlight[uid]=nil;for _=1,3 do f.Advance(3);r:Step({uid})end
 local p=f.Aq:GetOwnerState(uid);eq(quest(p,'Achievements','FirstContact').Progress,1);eq(quest(p,'Daily','FieldJournal').Progress,1)
 eq(f.Store:Get(uid).Quests.Achievements.Counters.FirstContact,1)
end
-- Terminal research token loss uses a bounded diagnostic witness, not
-- authorization to send a former owner's milestone into a replacement lease.
do
 local uid=510;local f=setup(uid,20000,false);local a=f.Actor
 local r=Research.new({Aquarium=f.Aq,Vehicle=f.Vehicle,World=W,WorldId=a.WorldSessionId,Now=f.Now,Spawn=function(fn)fn()end});f.SetResearch(r)
 f.Aq.InFlight[uid]=true;ck(r:OnSonar(uid,{SessionId=a.ExpeditionId,Sequence=1,HasPebblefin=true,Count=1,ObservedZones={SunlitShelf=true}}));ck(r:HasPending(uid));eq(#r.Queues[uid].Items,2)
 local key=r.Queues[uid].Items[1].Key;ck(not r:DetachPending(uid,f.Ad.Generation+1),'wrong admission cannot detach')
 f.Aq.InFlight[uid]=nil;f.DB.Rows['User_'..uid].SessionLock={Token='new-owner-token',JobId='other',ExpiresAt=math.floor(f.Now())+500};f.Advance(121)
 local restored,why=f.Store:RenewOwnLease(uid);ck(not restored and why=='LeaseLost','actual old token terminal proof')
 ck(r:DetachPending(uid,f.Ad.Generation));ck(not r:HasPending(uid));eq(#r.LostProgress,2);eq(r.LostProgress[1].Key,key)
 ck(not r:VerifyAwardMilestone(uid,f.Ad.Generation,key,'Sonar','PEBBLEFIN'),'retired proof cannot mutate replacement token')
 eq(f.DB.Rows['User_'..uid].SessionLock.Token,'new-owner-token')
end
print('V12 accepted progression loss repair',n,'checks')
