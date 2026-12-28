-- Independent acceptance: actual server Vehicle, Encounter, Capture, Aquarium
-- and ProfileStore with deterministic assembly/LOS/back-end adapters only.
-- No direct skill progress mutation, no platform receipts or live data.
local rb=require('@lune/roblox');Vector3,CFrame=rb.Vector3,rb.CFrame
local V,CF=Vector3,CFrame
local Vehicle=require('../src/submarine/SubmarineSessionService')
local World=require('../src/overhaul_world/WorldConfig')
local Encounter=require('../src/subcapture/CreatureEncounterService')
local Capture=require('../src/subcapture/SubCaptureService')
local CaptureRules=require('../src/subcapture/CaptureRules')
local Aquarium=require('../src/aquarium/AquariumService')
local ProfileStore=require('../src/aquarium/ProfileStore')
local P=require('../src/aquarium/AquariumProfile')
local AquaCatalog=require('../src/aquarium/AquariumCatalog')
local GameplayMetrics=require('../src/aquarium/GameplayMetrics')

local checks=0
local function ck(x,msg)checks+=1;assert(x,msg or ('check '..checks))end
local function eq(a,b,msg)ck(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a))end
local function same(a,b)if type(a)~=type(b)then return false end;if type(a)~='table'then return a==b end;for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local function size(t)local n=0;for _ in pairs(t)do n+=1 end;return n end
local function vec(v)return if typeof(v)=='Vector3' then v else V.new(v.X,v.Y,v.Z)end

local now=1735772400;local token=0;local db={Rows={},Writes=0,ByOwner={},FailBefore=nil,FailAfter=nil}
local metrics=GameplayMetrics.new({Now=function()return now end})
local function positiveMetrics()
 local a=metrics:Snapshot().Metrics;local out={};for _,k in ipairs({'SpecimenSecured','FishSecured','FirstCatchSeconds','SpeciesDiscovered','FirstLoopSecured','FirstLoopBanked','NonemptyUnload'})do out[k]=a[k]and a[k].Count or 0 end;return out
end
local ids={101,102,103,104,105,106};local online={};local vehicle,capture,aq
local ordinary='GUPPY-01';local collector='TORTOISE-03';local zone=assert(World.Zones[1]);local stage=CF.new(vec(zone.Center))
ck(zone.Id=='SunlitShelf'and World.RegionAt(stage.Position).WaterType=='Freshwater','actual freshwater stage for shared-target test')
local function key(uid)return 'User_'..uid end
function db:GetAsync(k)return P.Copy(self.Rows[k])end
function db:UpdateAsync(k,fn)
 if self.FailBefore==k then self.FailBefore=nil;error('fixture backend fails before write')end
 local prior=P.Copy(self.Rows[k]);fn(P.Copy(prior));local r=fn(prior)
 if r then self.Rows[k]=P.Copy(r);self.Writes+=1;self.ByOwner[k]=(self.ByOwner[k]or 0)+1 end
 if self.FailAfter==k then self.FailAfter=nil;error('fixture backend loses acknowledgment after write')end
 return P.Copy(r)
end
-- Seed a canonical previously earned collector frame, not a production grant;
-- every capture, load, school count, return and crash below is the live rule.
local saved=P.New(106,math.floor(now),{Version=1,Status='Complete'});saved.Tier=3;saved.ResearchStars=10;saved.ActiveFrame=collector
saved.OwnedFrames[collector]={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={},OwnedModules={}};assert(require('../src/aquarium/GearCatalog').GrantFrame(saved,collector));ck(P.Validate(saved,106));db.Rows[key(106)]={Data=saved}
local store=ProfileStore.new({Backend=db,StoreName=ProfileStore.StoreName,Clock=function()return math.floor(now)end,Token=function()token+=1;return 'challenge-lease-'..token end,LegacyReader=function()return true,{Version=1,Status='Complete'}end})
local deaths,dockPending,settledDock={},{},{}
local results,outcomes,saves={},{},{}
local deferred={};local holdSpawn=false;local los=true
local function spawn(fn)if holdSpawn then table.insert(deferred,fn)else fn()end end
local function flush()local pending=deferred;deferred={};for _,fn in ipairs(pending)do fn()end end
local function validAdmission(uid,g,plot)local a=aq:GetAdmission(uid);return online[uid]==true and a~=nil and a.Generation==g and a.PlotId==plot end

aq=Aquarium.new({Store=store,Clock=function()return math.floor(now)end,Capacity=6,AuthorizeOwner=function(uid,action,payload)
 local s=vehicle:GetState(uid);if action=='ResolveCrash'then return s and s.Phase=='Docked'and s.CrashRecoveryId==payload.EscrowId end
 return online[uid]and s~=nil and s.Phase=='Docked'
end,IsDocked=function(uid,g)local s=vehicle and vehicle:GetState(uid);return s and vehicle:GetPlotGeneration(uid,s.Generation)==g and vehicle:IsDocked(uid,s.Generation)end,
CanCapture=function(uid,g,frame,exp)local s=vehicle and vehicle:GetState(uid);return s and s.FrameId==frame and s.ExpeditionId==exp and vehicle:GetPlotGeneration(uid,s.Generation)==g and vehicle:CanCapture(uid,s.Generation)end,
VerifyExpedition=function(uid,g,exp)local s=vehicle and vehicle:GetState(uid);local d=deaths[uid];return s and vehicle:GetPlotGeneration(uid,s.Generation)==g and s.ExpeditionId==exp or d and d.PlotGeneration==g and d.ExpeditionId==exp end,
VerifyCrash=function(uid,g,exp,receipt)local d=deaths[uid];return d and d.PlotGeneration==g and d.ExpeditionId==exp and d.ReceiptId==receipt end,
CanSettleRetrievedReceipt=function(...)return capture and capture:CanSettleRetrievedReceipt(...)end,CanSettleCrashReceipt=function(...)return capture and capture:CanSettleCrashReceipt(...)end,
VerifyGearUse=function(...)return capture and capture:VerifyAcceptedGearUse(...)end})
-- Capture-service invocation count for the genuine server adapter. These
-- assertions distinguish private reserving from actual persistent receipt.
local original=aq.SecureSpecimen
function aq:SecureSpecimen(uid,g,receipt,sp,sz,frame,count,quality,hist,exp)
 table.insert(saves,{Uid=uid,Receipt=receipt,Expedition=exp,Phase=capture.Pending[uid]and capture.Pending[uid].Session.Phase,Count=count,Histogram=hist,Quality=quality})
 return original(self,uid,g,receipt,sp,sz,frame,count,quality,hist,exp)
end
local function settle(uid)
 local d=deaths[uid]
 if d and not d.Result and capture:CrashCargoReady(uid,d.ExpeditionId)then
  local ok,r=aq:PrepareCrashCargo(uid,d.PlotGeneration,d.ReceiptId,d.ExpeditionId)
  if ok then d.Result=r;ck(capture:MarkCrashResolved(uid,d.ExpeditionId),'closed exact crash expedition')end
 end
 if d and d.Result and d.DockReceipt and not d.Attached then
  local p=aq:GetOwnerState(uid);ck(p~=nil)
  if p.CrashRecovery then ck(vehicle:MarkCrashRecovery(uid,d.Generation,d.DockReceipt,p.CrashRecovery.EscrowId),'exact recovery gate')else ck(vehicle:CompleteDockTransaction(uid,d.Generation,d.DockReceipt,true),'empty crash gate')end;d.Attached=true
 end
 local q=dockPending[uid]
 if q and not capture:HasPendingCapture(uid,q.ExpeditionId)then
  local ok,r=aq:Unload(uid,q.PlotGeneration,q.Receipt,q.ExpeditionId)
  if ok then settledDock[uid]=r;dockPending[uid]=nil;metrics:Unloaded(uid,r,aq:GetOwnerState(uid));ck(vehicle:CompleteDockTransaction(uid,q.Generation,q.Receipt,true),'exact successful ordinary dock acknowledgement')end
 end
end
vehicle=Vehicle.new({Now=function()return now end,WorldSessionId='challenge-acceptance',CurrentAdmission=validAdmission,
 OwnsFrame=function(uid,g,id)local p=aq:GetOwnerState(uid);return p and p.Generation==g and p.OwnedFrames[id]~=nil end,FrameTuning=function(...)return aq:GetFrameTuning(...)end,
 -- Common controlled pose only for concurrent contact race. Actual six plot
 -- lease IDs and authoritative Board/phase/return operations are preserved.
 DockPose=function()return stage end,RegionAt=function(p)return World.RegionAt(p)end,CreateVehicle=function(uid,frame,pose,id)return {Root={Pose=pose,Id=id,Uid=uid}}end,
 MoveVehicle=function(h,pose)h.Root.Pose=pose;return true end,DestroyVehicle=function(h)h.Destroyed=true end,
 FilterMotion=function(_,_,old,new)return World.RegionAt(new.Pose.Position)and new or old end,CanBoard=function()return true end,OnBoard=function()return true end,OnExit=function()end,
 OnPhaseChanged=function(uid,g,phase)metrics:Phase(uid,g,phase)end,
 PendingCrashRecovery=function(uid,g)local p=aq:GetOwnerState(uid);return p and p.Generation==g and p.CrashRecovery and p.CrashRecovery.EscrowId end,
 OnCrashStarted=function(uid,g,pg,exp,serial)
  local d={Generation=g,PlotGeneration=pg,ExpeditionId=exp,ReceiptId=exp..':crash:'..serial};deaths[uid]=d
  ck(aq:MarkCrashStarted(uid,pg,d.ReceiptId,exp),'actual crash intent');capture:OnCrash(uid,g,exp);settle(uid);return true
 end,
 OnDocked=function(uid,g,pg,receipt,reason,exp)
  if reason=='Crash'then local d=assert(deaths[uid]);d.DockReceipt=receipt
  else dockPending[uid]={Generation=g,PlotGeneration=pg,Receipt=receipt,ExpeditionId=exp}end
  settle(uid);return true
 end})
local enc=Encounter.new({Now=function()return now end,WorldId='challenge-world',ClearPath=function()return los end})
enc:AddZone({Id=zone.Id,WaterType=zone.WaterType,Center=vec(zone.Center),HalfExtents=vec(zone.HalfExtents)})
capture=Capture.new({Now=function()return now end,Vehicle=vehicle,Aquarium=aq,Encounter=enc,ClearPath=function()return los end,Spawn=spawn,
 OnSecured=function(uid,public,durable)table.insert(results,{Uid=uid,Public=P.Copy(public),Durable=P.Copy(durable)});metrics:Secured(uid,durable,aq:GetOwnerState(uid))end,
 OnCaptureOutcome=function(uid,p)table.insert(outcomes,{Uid=uid,Record=P.Copy(p)});metrics:CaptureOutcome(uid,p)end,OnCrashCaptureSettled=function(uid)settle(uid)end})
local actionSeq,requests={},{}
local function owner(uid)return assert(aq:GetOwnerState(uid))end
local function carrier(uid)return assert(vehicle:GetState(uid))end
local function admit(uid)
 online[uid]=true;local ok,a=aq:Admit(uid);ck(ok,tostring(a));local p=owner(uid);ck(metrics:Admit(uid,p,a));ck(vehicle:Admit(uid,a,p.ActiveFrame),'actual vehicle admission');actionSeq[uid]=0;requests[uid]=0
 return a
end
local function board(uid)
 local s=carrier(uid);actionSeq[uid]+=1;ck(vehicle:HandleAction(uid,{Generation=s.Generation,RequestId=actionSeq[uid],Action='Board'}),'actual vehicle Board');eq(carrier(uid).Phase,'Flight')
 return carrier(uid).ExpeditionId
end
for _,uid in ipairs(ids)do admit(uid);board(uid)end
local function request(uid,action,extra,override)
 requests[uid]+=1;local snap=capture:Snapshot(uid);local q={Action=action,SessionId=snap.SessionId,Sequence=requests[uid]}
 for k,v in pairs(extra or {})do q[k]=v end;for k,v in pairs(override or {})do q[k]=v end
 local ok,why=capture:Handle(uid,q);return ok,why,q
end
local function advance(dt)
 now+=dt;vehicle:Step(dt);enc:SetActors(vehicle:GetAllStates())
 -- No random fauna motion between injected exact contact fixtures. The
 -- real registry/claim owner, server vehicle motion and skill clock are
 -- exercised. Existing flight-endtoend test separately moves live fish.
 local list={};for _,uid in ipairs(ids)do if online[uid]then table.insert(list,uid)end end
 capture:Step(list);for _,uid in ipairs(list)do settle(uid)end
end
local function stepFor(seconds)local dt=1/30;for _=1,math.ceil(seconds/dt)do advance(dt)end end
local function fish(uid,sp,sz,offset,school,seed)
 local a=carrier(uid);local p=a.Pose:PointToWorldSpace(CaptureRules.DefaultAim(a.FrameId)+(offset or V.zero))
 return assert(enc:Spawn({SpeciesId=sp or 'PEBBLEFIN',ZoneId=zone.Id,Position=p,SizeClass=sz or 'Standard',SchoolId=school,Seed=seed or (1000+#results)}))
end
local function start(uid,e)
 ck(request(uid,'Enter',{TargetId=e.Id}),'actual legal target entry');ck(request(uid,'Grab'),'actual contact deployment')
 local duration=CaptureRules.Device(carrier(uid).FrameId).Deploy;stepFor(duration+.11)
 local view=capture:Snapshot(uid);eq(view.Phase,'CHALLENGE','exclusive contact enters skill, not direct seal');ck(view.Challenge~=nil);return view.Challenge
end
local function fingerprint(uid)
 local p=assert(store:Get(uid));return {Writes=db.ByOwner[key(uid)]or 0,Revision=p.Revision,Coins=p.Coins,ResearchStars=p.ResearchStars,NextSpecimen=p.NextSpecimen,FishIndex=P.Copy(p.FishIndex),Specimens=P.Copy(p.Specimens),Quests=P.Copy(p.Quests),ReceiptOrder=P.Copy(p.ReceiptOrder)}
end
local function unchanged(uid,prior,why)ck(same(fingerprint(uid),prior),why or 'no pre-retrieve data mutation')end
local function aliveClaim(uid,e,stageName)
 ck(enc:Get(e.Id)==e and e.Claim~=nil,'exclusive real entity remains registered');eq(e.ClaimOwner,uid);eq(e.ClaimStage,stageName);local a=carrier(uid);eq(e.ClaimVehicleId,a.VehicleId);eq(e.ClaimExpeditionId,a.ExpeditionId);eq(e.ClaimFrameId,a.FrameId)
end
local function noPending(uid,e)
 ck(not capture:HasPendingCapture(uid,carrier(uid).ExpeditionId));ck(not aq:GetCaptureReceipt(uid,'capture/'..e.Id));ck(e.State~='CAPTURED')
end

-- Individual scenarios follow the precise final challenge protocol. The
-- skill solver uses only accepted DTO and ordinary Hold/Release requests;
-- there is never a direct state mutation or synthetic victory hook.
local function input(uid,c,held,extra,override)
 local p={ChallengeId=c.Id,Held=held};for k,v in pairs(extra or {})do p[k]=v end
 return request(uid,'ChallengeHold',p,override)
end
local function solve(uid,lag)
 local first=assert(capture:Snapshot(uid).Challenge);local deadline=first.EndsAt;local history={};local nextInput=now;local nextSample=now;local held=false
 for _=1,math.ceil((deadline-now+.30)*60)do
  local view=capture:Snapshot(uid);if view.Phase~='CHALLENGE'then eq(view.Phase,'RETRIEVING','genuine challenge victory starts visible retrieval');return view end
  local c=assert(view.Challenge);eq(c.Id,first.Id,'exact same server challenge');ck(c.Progress01>=0 and c.Progress01<=1)
  if now+.00001>=nextSample then table.insert(history,{At=now,Target=c.Target01,Center=c.BandCenter01});nextSample+=.10 end
  if now+.00001>=nextInput then
   local sample=history[1];local prior=nil
   for i=1,#history do if history[i].At<=now-(lag or 0)+.00001 then prior=sample;sample=history[i]else break end end
   local movement=prior and (sample.Target-prior.Target)/math.max(.10,sample.At-prior.At)or 0
   local predicted=math.clamp(sample.Target+movement*((lag or 0)+.09),.07,.93)
   if predicted-sample.Center>.018 then held=true elseif predicted-sample.Center<-.018 then held=false end
   local ok,why=input(uid,c,held)
   -- A real final server tick may win between snapshot and the request.
   if not ok then local v=capture:Snapshot(uid);ck(v.Phase=='RETRIEVING',tostring(why))end
   nextInput+=.15
  end
  advance(1/60)
 end
 error('genuine test-controller challenge did not reach retrieval for owner '..uid)
end
local function cancelIfActive(uid)
 local a=vehicle:GetState(uid);if a and (a.Phase=='Flight'or a.Phase=='Capture')then local v=capture:Snapshot(uid);if v.Phase~='IDLE'then ck(request(uid,'Cancel'),'actual cancel')end end
end

-- Six accepted owners race for one exact living fish. There is no award,
-- profile revision, XP, index entry, pending save or visible caught state
-- merely because valid physical contact was won by one player.
local prior={};for _,uid in ipairs(ids)do prior[uid]=fingerprint(uid)end;local noPositive=positiveMetrics()
local shared=fish(101,'PEBBLEFIN','Standard',V.zero,nil,3001)
for _,uid in ipairs(ids)do ck(request(uid,'Enter',{TargetId=shared.Id}),'six actual manual targets');ck(request(uid,'Grab'),'six accepted physical deploy requests')end
stepFor(.85)
local winner=assert(shared.ClaimOwner);ck(table.find(ids,winner)~=nil and winner~=106,'single admitted early closure winner');local exact=assert(capture:Snapshot(winner).Challenge)
local challengeCount=0
for _,uid in ipairs(ids)do if capture:Snapshot(uid).Phase=='CHALLENGE'then challengeCount+=1;eq(uid,winner)end;unchanged(uid,prior[uid],'reservation cannot mutate any of six profiles')end
eq(challengeCount,1);aliveClaim(winner,shared,'Stabilizing');ck(shared.ClaimEndsAt==nil,'no transfer end during skill');noPending(winner,shared);eq(#saves,0);eq(#results,0)
local loser=if winner~=101 then 101 else 102;local other=carrier(loser);local actual=carrier(winner)
ck(not input(loser,exact,true),'another admitted player cannot control winner challenge')
ck(not input(winner,{Id='alien'},true),'different challenge identity rejected')
ck(not input(winner,exact,1),'numeric held input rejected');ck(not input(winner,exact,true,{Progress01=1}),'client score forbidden')
ck(not input(winner,exact,true,{Dt=1000}),'client elapsed time forbidden');ck(not input(winner,exact,true,{Success=true}),'client win assertion forbidden')
ck(not input(winner,exact,true,nil,{SessionId=other.ExpeditionId}),'wrong expedition rejected')
ck(not request(winner,'SkillSuccess',{ChallengeId=exact.Id}),'no success remote action')
local ok,why,packet=input(winner,exact,true);ck(ok,tostring(why));ck(not capture:Handle(winner,packet),'duplicate sequence rejected')
local beforeHitch=assert(capture:Snapshot(winner).Challenge).Progress01
advance(.70);local hitch=assert(capture:Snapshot(winner).Challenge);ck(not hitch.Held,'lost heartbeat expires from server clock');ck(hitch.Progress01-beforeHitch<.12,'long unseen interval cannot award unearned credit')
-- Same-timestamp valid/invalid spam cannot substitute for elapsed timing.
local beforeSpam=hitch.Progress01;local rejected=0
for i=1,32 do local accepted=input(winner,hitch,i%2==0);if not accepted then rejected+=1 end end
ck(rejected>0,'shared server token budget clamps spam');eq(assert(capture:Snapshot(winner).Challenge).Progress01,beforeSpam,'no elapsed-time award from input flood')
stepFor(math.max(.2,hitch.EndsAt-now+.15));ck(not shared.Claim and shared.State~='CAPTURED','deadline releases exact unsealed fish');ck(not capture.Pending[winner]);eq(#saves,0);eq(#results,0)
for _,uid in ipairs(ids)do unchanged(uid,prior[uid],'failed race leaves all six profiles unchanged')end
ck(same(positiveMetrics(),noPositive),'failed skill cannot advance any actual success/discovery/funnel metric');ck((metrics:Snapshot().Metrics.CaptureMiss or {}).Count>=6,'actual attempts may be recorded as misses only')
stepFor(1.9);for _,uid in ipairs(ids)do cancelIfActive(uid)end

-- Ordinary genuine win with actual delayed feedback. Even at win, no
-- durable write until actual retrieval completes. Lost after-write response
-- then ordinary return must wait, bank once, and never resurrect a fish.
local normal=fish(winner,'PEBBLEFIN','Small',V.zero,nil,3002);local normalBefore=fingerprint(winner);local normalChallenge=start(winner,normal)
local won=solve(winner,.12);eq(won.Phase,'RETRIEVING');aliveClaim(winner,normal,'Retrieving');ck(type(normal.ClaimAt)=='number'and type(normal.ClaimEndsAt)=='number'and normal.ClaimEndsAt>now,'win starts actual physical retrieval clock');noPending(winner,normal);unchanged(winner,normalBefore,'winning alone not secured');eq(#saves,0);eq(#results,0)
-- Stale challenge input after a genuine win is not a second retrieval.
ck(not input(winner,normalChallenge,true),'hold cannot mutate ended challenge');local retrieveEnds=normal.ClaimEndsAt
stepFor(math.min(.12,math.max(.03,(retrieveEnds-now)*.25)));noPending(winner,normal);unchanged(winner,normalBefore,'partial physical retrieval not yet durable')
db.FailAfter=key(winner);stepFor(math.max(.03,retrieveEnds-now+.10));local pending=assert(capture.Pending[winner]);eq(pending.ExpeditionId,actual.ExpeditionId);eq(pending.ReceiptId,'capture/'..normal.Id);eq(#saves,1);eq(#results,0);eq(owner(winner).PodCount,0,'lost ack not apparent success');ck(db.Rows[key(winner)].Data.Specimens and size(db.Rows[key(winner)].Data.Specimens)==1,'one ambiguous durable row, no client acknowledgement');aliveClaim(winner,normal,'Retrieving')
local prevExp=carrier(winner).ExpeditionId;ck(vehicle:EmergencyRecall(winner,carrier(winner).Generation,'TestRecall'),'real ordinary return with pending receipt');ck(carrier(winner).DockBusy and dockPending[winner]~=nil,'dock barrier waits for exact pending');ck(not vehicle:HandleAction(winner,{Generation=carrier(winner).Generation,RequestId=99,Action='Board'}),'pending dock cannot board')
stepFor(2.35);ck(not capture.Pending[winner]and not dockPending[winner]);ck(not carrier(winner).DockBusy);ck(not enc:CanSee(winner,normal),'exact fish retired after durable success');eq(#results,1);eq(results[1].Uid,winner);eq(results[1].Durable.ReceiptId,pending.ReceiptId)
local banked=owner(winner);eq(size(banked.Specimens),1);eq(banked.PodCount,0);eq(banked.Specimens[results[1].Durable.SpecimenId].Location,'Stored');eq(banked.Quests.Daily and banked.Quests.Daily[1].Progress,1,'ordinary banked count once');local durableAfter=store:Get(winner);eq(durableAfter.FishIndex.PEBBLEFIN.Count,1);eq(durableAfter.ResearchStars,(normalBefore.ResearchStars or 0)+1)
local nResults=#results
local late,lateReason=original(aq,winner,banked.Generation,pending.ReceiptId,pending.SpeciesId,pending.SizeClass,pending.Session.FrameId,pending.Count,pending.Quality,pending.SchoolSizes,prevExp);ck(not late);eq(lateReason,'ExpeditionFinalized');eq(#results,nResults)
actionSeq[winner]=100;local newExp=board(winner);ck(newExp~=prevExp);ck(not capture:Handle(winner,{Action='ChallengeHold',ChallengeId=normalChallenge.Id,Held=true,SessionId=prevExp,Sequence=99999}),'old expedition input rejected');eq(size(owner(winner).Specimens),1)

-- Crash during skill and crash after real skill victory but before completed
-- retrieval are both unsealed, not paid/lost catch. Real zero hull path.
local function crash(uid)
 local a=carrier(uid);local i=0
 while carrier(uid).Phase~='Crash'and i<4 do i+=1;ck(vehicle:ApplyDamage(uid,a.Generation,100,'Creature:Burst'),'trusted damage')end
 eq(carrier(uid).Phase,'Crash');local d=assert(deaths[uid]);ck(d.Result and d.Result.Empty,'no unsealed challenge cargo in escrow');ck(not owner(uid).CrashRecovery)
 for _=1,210 do if carrier(uid).Phase=='Docked'then break end;advance(1/30)end
 eq(carrier(uid).Phase,'Docked');ck(not carrier(uid).DockBusy);return d
end
local afterFirst=positiveMetrics();eq(afterFirst.SpecimenSecured,1);eq(afterFirst.SpeciesDiscovered,1);eq(afterFirst.NonemptyUnload,1)
local crashA=if winner~=102 then 102 else 101;cancelIfActive(crashA);local e=fish(crashA,'PEBBLEFIN','Small',V.zero,nil,3003);local pre=owner(crashA);local c0=start(crashA,e);local calls=#saves;ck(input(crashA,c0,true));crash(crashA);ck(not e.Claim and e.State~='CAPTURED');eq(#saves,calls);eq(owner(crashA).Coins,pre.Coins);eq(owner(crashA).ResearchStars,pre.ResearchStars);eq(size(owner(crashA).Specimens),size(pre.Specimens));eq(#results,nResults)
local crashB=103;if crashB==winner or crashB==crashA then crashB=104 end;cancelIfActive(crashB);e=fish(crashB,'PEBBLEFIN','Standard',V.zero,nil,3004);pre=owner(crashB);start(crashB,e);solve(crashB,.08);aliveClaim(crashB,e,'Retrieving');noPending(crashB,e);calls=#saves;crash(crashB);ck(not e.Claim and e.State~='CAPTURED');eq(#saves,calls);eq(owner(crashB).Coins,pre.Coins);eq(size(owner(crashB).Specimens),size(pre.Specimens));eq(#results,nResults)
ck(same(positiveMetrics(),afterFirst),'crash before completion/retrieval never records successful capture/discovery')

-- Actual disconnect during skill releases reserved fish; a restored owner
-- has a new carrier/lease, not the old ChallengeId. No pending save.
local disconnectA=nil;for _,uid in ipairs(ids)do if uid~=winner and uid~=crashA and uid~=crashB and uid~=106 then disconnectA=uid;break end end;ck(disconnectA~=nil)
cancelIfActive(disconnectA);e=fish(disconnectA,'PEBBLEFIN','Small',V.zero,nil,3005);pre=owner(disconnectA);local oldChallenge=start(disconnectA,e);local oldTrip=carrier(disconnectA).ExpeditionId;local oldGen=carrier(disconnectA).Generation;local oldPlotGen=owner(disconnectA).Generation;calls=#saves
capture:RemovePlayer(disconnectA);ck(not e.Claim and e.State~='CAPTURED');ck(vehicle:Remove(disconnectA,oldGen,'Disconnected'));metrics:Remove(disconnectA,owner(disconnectA));online[disconnectA]=false;ck(aq:Release(disconnectA,oldPlotGen));eq(#saves,calls);ck(same(positiveMetrics(),afterFirst),'pre-win disconnect cannot advance successful metrics')
admit(disconnectA);board(disconnectA);ck(carrier(disconnectA).ExpeditionId~=oldTrip);ck(not capture:Handle(disconnectA,{Action='ChallengeHold',ChallengeId=oldChallenge.Id,Held=true,SessionId=oldTrip,Sequence=1}),'old trip cannot revive input');eq(size(owner(disconnectA).Specimens),size(pre.Specimens));eq(owner(disconnectA).Coins,pre.Coins)
-- A formerly valid contact loses genuine LOS during stabilization. The
-- authoritative revalidation must fail closed even during correct input.
local obstructed=fish(disconnectA,'PEBBLEFIN','Standard',V.zero,nil,3030);local obstructedBefore=fingerprint(disconnectA);local obstructedMetrics=positiveMetrics();local validSkill=start(disconnectA,obstructed);ck(input(disconnectA,validSkill,true));los=false;advance(.12);local missView=capture:Snapshot(disconnectA);ck(not obstructed.Claim and obstructed.State~='CAPTURED');eq(missView.Reason,'Obstructed');ck(not capture.Pending[disconnectA]);unchanged(disconnectA,obstructedBefore);ck(same(positiveMetrics(),obstructedMetrics));los=true;cancelIfActive(disconnectA)

-- After completed retrieval, before scheduled first write, actual departure
-- cannot drop the immutable accepted record. Keep legitimate profile lease
-- until exact predeparture Pending resolves, then real re-admission unloads
-- previous durable pods without claiming the same registry entity twice.
local disconnectB=nil;for _,uid in ipairs(ids)do if uid~=winner and uid~=crashA and uid~=crashB and uid~=disconnectA and uid~=106 then disconnectB=uid;break end end;ck(disconnectB~=nil)
cancelIfActive(disconnectB);e=fish(disconnectB,'PEBBLEFIN','Small',V.zero,nil,3006);pre=owner(disconnectB);start(disconnectB,e);solve(disconnectB,.12);local retrievalAt=e.ClaimEndsAt;holdSpawn=true;calls=#saves;stepFor(math.max(.04,retrievalAt-now+.12));pending=assert(capture.Pending[disconnectB]);eq(#deferred,1,'one immutable write scheduled, not run');eq(#saves,calls);eq(size(owner(disconnectB).Specimens),size(pre.Specimens));ck(capture:CanSettleRetrievedReceipt(disconnectB,pending.Session.PlotGeneration,pending.Session.FrameId,pending.ReceiptId,pending.ExpeditionId),'actual post-retrieval trusted proof')
local departureGen=carrier(disconnectB).Generation;local departurePlot=owner(disconnectB).Generation;local departureExp=pending.ExpeditionId
capture:RemovePlayer(disconnectB);ck(capture:HasPendingCapture(disconnectB,departureExp)and e.Claim,'disconnect cannot discard retrieved pending');ck(vehicle:Remove(disconnectB,departureGen,'Disconnected'));metrics:Remove(disconnectB,owner(disconnectB));online[disconnectB]=false;holdSpawn=false;flush()
ck(not capture.Pending[disconnectB]);eq(#saves,calls+1);eq(size(owner(disconnectB).Specimens),size(pre.Specimens)+1);eq(#results,nResults+1);ck(not enc:CanSee(disconnectB,e));ck(aq:Release(disconnectB,departurePlot));admit(disconnectB)
local a=carrier(disconnectB);ck(vehicle:RecoverDockPods(disconnectB,a.Generation),'actual recovered previous pods at dock');stepFor(.13);local restored=owner(disconnectB);eq(restored.PodCount,0);eq(size(restored.Specimens),size(pre.Specimens)+1);eq(restored.Specimens[results[#results].Durable.SpecimenId].Location,'Stored');ck(P.IsFinalized(store:Get(disconnectB),departureExp))

-- Actual Tortoise mixed-size school is one claim token and one pod. A
-- different school/ordinary outsider remains unclaimed. Cancel before win
-- releases every reserved member. New genuine win banks exact sum once.
local schoolUid=106;cancelIfActive(schoolUid);local function makeSchool(name,seed)
 local main=fish(schoolUid,'PEBBLEFIN','Standard',V.zero,name,seed);local sm=fish(schoolUid,'PEBBLEFIN','Small',V.new(1.15,0,0),name,seed+1);local lg=fish(schoolUid,'PEBBLEFIN','Large',V.new(-1.10,0,0),name,seed+2);local outsider=fish(schoolUid,'PEBBLEFIN','Standard',V.new(0,.6,0),name..'-different',seed+3);return {main,sm,lg},outsider
end
local schoolPrior=fingerprint(schoolUid);local members,outsider=makeSchool('cancel-school',3010);local challenge=start(schoolUid,members[1]);local common=members[1].Claim
for _,m in ipairs(members)do aliveClaim(schoolUid,m,'Stabilizing');eq(m.Claim,common);ck(m.ClaimEndsAt==nil)end;ck(not outsider.Claim);unchanged(schoolUid,schoolPrior);calls=#saves;ck(request(schoolUid,'Cancel'),'cancel exact school reservation');for _,m in ipairs(members)do ck(not m.Claim and m.State~='CAPTURED')end;eq(#saves,calls);unchanged(schoolUid,schoolPrior)
local oldSchoolId=challenge.Id;stepFor(.18);members,outsider=makeSchool('winning-school',3020);challenge=start(schoolUid,members[1]);ck(challenge.Id~=oldSchoolId);ck(not input(schoolUid,{Id=oldSchoolId},true),'old school skill identity cannot affect new');common=members[1].Claim
for _,m in ipairs(members)do aliveClaim(schoolUid,m,'Stabilizing');eq(m.Claim,common)end;ck(not outsider.Claim);solve(schoolUid,.12)
local started,ends=members[1].ClaimAt,members[1].ClaimEndsAt;for _,m in ipairs(members)do aliveClaim(schoolUid,m,'Retrieving');eq(m.Claim,common);eq(m.ClaimAt,started);eq(m.ClaimEndsAt,ends)end
unchanged(schoolUid,schoolPrior,'whole school unsealed until final retrieval');ck(not capture.Pending[schoolUid]);calls=#saves;stepFor(math.max(.04,ends-now+.10));eq(#saves,calls+1);local schoolState=owner(schoolUid);eq(schoolState.PodCount,1);eq(schoolState.PodFishCount,3);eq(schoolState.PodMassKg,AquaCatalog.SpecimenMassGrams('PEBBLEFIN','Standard',3,'1/1/1')/1000);eq(size(schoolState.Specimens),1)
local schoolRow;for _,s in pairs(schoolState.Specimens)do schoolRow=s end;eq(schoolRow.Count,3);eq(schoolRow.SchoolSizes,'1/1/1');eq(schoolRow.Location,'Pod');for _,m in ipairs(members)do ck(not enc:CanSee(schoolUid,m))end;ck(enc:CanSee(schoolUid,outsider)and not outsider.Claim)
ck(vehicle:EmergencyRecall(schoolUid,carrier(schoolUid).Generation,'ActualReturn'));stepFor(.15);eq(owner(schoolUid).Specimens[schoolRow.Id].Location,'Stored');local final=store:Get(schoolUid);eq(final.Quests.Daily.Counters.BankedFish,3);eq(final.FishIndex.PEBBLEFIN.Count,3);eq(final.Quests.Weekly.Counters.BankedSpecies_PEBBLEFIN,3)

-- A true before-write outage after completed retrieval, followed by an
-- actual disconnect and retry without a carrier. The exact pending proof
-- bridges departure; fresh rejoin unloads the single surviving pod.
deaths[crashA]=nil;local retryTrip=board(crashA);local retryFish=fish(crashA,'PEBBLEFIN','Standard',V.zero,nil,3031);local beforeRetry=owner(crashA);start(crashA,retryFish);solve(crashA,.12);local beforeWrites=db.ByOwner[key(crashA)];db.FailBefore=key(crashA);local beforeNotices=#results;calls=#saves
stepFor(math.max(.03,retryFish.ClaimEndsAt-now+.12));pending=assert(capture.Pending[crashA]);ck(pending.Uncertain and retryFish.Claim);eq(db.ByOwner[key(crashA)],beforeWrites,'actual before-write backend failure persists no row');eq(#saves,calls+1);eq(#results,beforeNotices);eq(size(owner(crashA).Specimens),size(beforeRetry.Specimens));eq(pending.ExpeditionId,retryTrip)
departureGen=carrier(crashA).Generation;departurePlot=owner(crashA).Generation;capture:RemovePlayer(crashA);ck(vehicle:Remove(crashA,departureGen,'Disconnected'));metrics:Remove(crashA,owner(crashA));online[crashA]=false
stepFor(2.25);ck(not capture.Pending[crashA]and not enc:CanSee(crashA,retryFish));eq(#saves,calls+2);eq(saves[#saves].Receipt,saves[#saves-1].Receipt);eq(saves[#saves].Expedition,retryTrip);eq(#results,beforeNotices+1);local durableRetry=results[#results].Durable;eq(durableRetry.ReceiptId,pending.ReceiptId);eq(size(owner(crashA).Specimens),size(beforeRetry.Specimens)+1);eq(owner(crashA).PodCount,1)
ck(aq:Release(crashA,departurePlot));admit(crashA);ck(vehicle:RecoverDockPods(crashA,carrier(crashA).Generation));stepFor(.15);eq(owner(crashA).Specimens[durableRetry.SpecimenId].Location,'Stored');eq(owner(crashA).PodCount,0);ck(P.IsFinalized(store:Get(crashA),retryTrip));eq(store:Get(crashA).FishIndex.PEBBLEFIN.Count,1);eq(store:Get(crashA).Quests.Daily.Counters.BankedFish,1)
late,lateReason=original(aq,crashA,owner(crashA).Generation,pending.ReceiptId,pending.SpeciesId,pending.SizeClass,pending.Session.FrameId,pending.Count,pending.Quality,pending.SchoolSizes,retryTrip);ck(not late);eq(lateReason,'ExpeditionFinalized')

-- Real zero-health crash *after* actual completed retrieval and an
-- ambiguous durable write. Unlike challenge/partial retrieval, the exact
-- caught fish must settle into crash escrow. No success toast or success
-- metric ahead of the actual recovery decision, no duplicate fee/receipt.
cancelIfActive(winner);local crashTrip=carrier(winner).ExpeditionId;local deathFish=fish(winner,'PEBBLEFIN','Standard',V.zero,nil,3032);local oldBank=owner(winner);local oldStored=results[1].Durable.SpecimenId;ck(oldBank.Specimens[oldStored]and oldBank.Specimens[oldStored].Location=='Stored');start(winner,deathFish);solve(winner,.12);calls=#saves;beforeNotices=#results;local preCrashMetrics=positiveMetrics();db.FailAfter=key(winner);stepFor(math.max(.03,deathFish.ClaimEndsAt-now+.11));pending=assert(capture.Pending[winner]);ck(pending.Uncertain);eq(#saves,calls+1);eq(#results,beforeNotices);eq(owner(winner).PodCount,0);eq(size(db.Rows[key(winner)].Data.Specimens),size(oldBank.Specimens)+1)
local cur=carrier(winner);local damageCount=0;while carrier(winner).Phase~='Crash'and damageCount<4 do damageCount+=1;ck(vehicle:ApplyDamage(winner,cur.Generation,100,'Creature:Burst'))end;eq(carrier(winner).Phase,'Crash');ck(capture:HasPendingCapture(winner,crashTrip)and pending.CrashPending==true);ck(not deaths[winner].Result and not owner(winner).CrashRecovery,'actual escrow waits on ambiguous predeath receipt')
for _=1,240 do if carrier(winner).Phase=='Docked'and owner(winner).CrashRecovery then break end;advance(1/30)end
local crashed=owner(winner);local escrow=assert(crashed.CrashRecovery);eq(escrow.ExpeditionId,crashTrip);eq(escrow.Count,1);eq(escrow.Cost,math.max(1,math.ceil(crashed.Coins/10)));eq(escrow.MassKg,2);eq(crashed.Specimens[oldStored].Location,'Stored');local lostId=escrow.Specimens[1].Id;eq(crashed.Specimens[lostId].Location,'CrashEscrow');eq(crashed.PodCount,0);ck(not capture.Pending[winner]and not enc:CanSee(winner,deathFish));eq(#results,beforeNotices,'no false secured callback for after-death pending receipt');ck(same(positiveMetrics(),preCrashMetrics),'pending death must not manufacture success/discovery metric')
ck(not vehicle:HandleAction(winner,{Generation=carrier(winner).Generation,RequestId=actionSeq[winner]+1,Action='Board'}),'actual recovery gate blocks new voyage');local coinsBefore=crashed.Coins
local recover={Generation=crashed.Generation,Sequence=crashed.NextSequence,RequestId='challenge-crash-recover',Action='ResolveCrash',Payload={EscrowId=escrow.EscrowId,Choice='Recover'}}
db.FailAfter=key(winner);local rr=aq:ApplyOwner(winner,recover);ck(not rr.Ok);eq(rr.Reason,'SavePending');eq(owner(winner).Coins,coinsBefore);rr=aq:ApplyOwner(winner,recover);ck(rr.Ok);eq(rr.Result.CoinsSpent,escrow.Cost);eq(rr.Result.Count,1);eq(owner(winner).Coins,coinsBefore-escrow.Cost);eq(owner(winner).Specimens[lostId].Location,'Stored');eq(owner(winner).Specimens[oldStored].Location,'Stored');local repeated=aq:ApplyOwner(winner,recover);ck(repeated.Ok and repeated.Replayed);eq(owner(winner).Coins,coinsBefore-escrow.Cost)
ck(vehicle:ResolveCrashRecovery(winner,carrier(winner).Generation,escrow.EscrowId));eq(store:Get(winner).FishIndex.PEBBLEFIN.Count,2);eq(store:Get(winner).Quests.Daily.Counters.BankedFish,2);ck(P.IsFinalized(store:Get(winner),crashTrip));late,lateReason=original(aq,winner,owner(winner).Generation,pending.ReceiptId,pending.SpeciesId,pending.SizeClass,pending.Session.FrameId,pending.Count,pending.Quality,pending.SchoolSizes,crashTrip);ck(not late);eq(lateReason,'ExpeditionFinalized')
for _,uid in ipairs(ids)do ck(P.Validate(store:Get(uid),uid),'all six actual durable profiles remain valid')end
print('Actual V12 moving-bar capture multi-owner/skill/escrow/durable abuse acceptance: '..checks..' assertions, '..db.Writes..' backend writes, '..#results..' genuine secured receipts')
