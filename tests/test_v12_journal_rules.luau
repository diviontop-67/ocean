--!nonstrict
-- Actual production journal and additive ResearchState scope, using the
-- existing real research/event/quest/profile rules against a memory store.
-- No native Studio / live datastore / fake personal event reward.
local J=require('../src/overhaul_ui/OverhaulUIJournalRules')
local base='../src'
local W=require(base..'/overhaul_world/WorldConfig')
local P=require(base..'/aquarium/AquariumProfile')
local C=require(base..'/aquarium/AquariumCatalog')
local R=require(base..'/aquarium/AquariumRules')
local Store=require(base..'/aquarium/ProfileStore')
local Aquarium=require(base..'/aquarium/AquariumService')
local Research=require(base..'/aquarium/ResearchProgressionService')
local Event=require(base..'/aquarium/EnvironmentalEventService')
local rb=require('@lune/roblox');local V=rb.Vector3
local n=0
local function ck(x,s)n+=1;assert(x,s or 'check '..n)end
local function eq(x,y,s)ck(x==y,(s or '')..' expected '..tostring(y)..' got '..tostring(x))end
local function find(rows,id)local x=nil;for _,r in ipairs(rows)do if r.Id==id or r.Kind==id then x=r;break end end;return x end
local function vec(p)return V.new(p.X,p.Y,p.Z)end
local now=1735689600;local world='journal-proof'
local db={Rows={},Writes=0}
function db:GetAsync(k)return P.Copy(self.Rows[k])end
function db:UpdateAsync(k,fn)local old=P.Copy(self.Rows[k]);fn(P.Copy(old));local r=fn(old);if r then self.Rows[k]=P.Copy(r);self.Writes+=1 end;return P.Copy(r)end
local nonce=0
local store=Store.new({Backend=db,StoreName=Store.StoreName,Clock=function()return math.floor(now)end,Token=function()nonce+=1;return 'journal-token-'..nonce end,LegacyReader=function()return true,{Version=1,Status='Complete'}end})
local ids={701,702,703,704,705,706};local states={}
for _,uid in ipairs(ids)do
 local p=P.New(uid,now,{Version=1,Status='Complete'})
 if uid==701 or uid==702 then p.Tier=3;p.ResearchStars=14 end
 if uid==701 then p.ActiveFrame='MANTA-02';p.OwnedFrames[p.ActiveFrame]={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={},OwnedModules={}};assert(require('../src/aquarium/GearCatalog').GrantFrame(p,p.ActiveFrame))end
 if uid==703 then p.Tutorial.Skipped=true end
 ck(P.Validate(p,uid));db.Rows['User_'..uid]={Data=p}
end
local vehicle={}
function vehicle:GetState(uid)return states[uid]end
function vehicle:GetPlotGeneration(uid,g)local a=states[uid];return if a and a.Generation==g then a.PlotGeneration else nil end
function vehicle:IsActive(uid,g)local a=states[uid];return a and a.Generation==g and (a.Phase=='Flight'or a.Phase=='Capture')end
local A=Aquarium.new({Store=store,Clock=function()return math.floor(now)end,AuthorizeOwner=function()return true end,
 IsDocked=function(uid)return states[uid]and states[uid].Phase=='Docked'end,
 CanCapture=function(uid)return states[uid]and states[uid].Phase=='Capture'end})
local function move(uid,pos)local a=states[uid];a.Position=pos;local region=W.RegionAt(pos);a.RegionId=region and region.Id or 'Unknown';a.WaterType=region and region.WaterType or 'Unknown'end
for _,uid in ipairs(ids)do
 local ok,a=A:Admit(uid);ck(ok,tostring(a));local v=world..':'..uid..':1';states[uid]={WorldSessionId=world,OwnerUserId=uid,VehicleId=v,Generation=1,PlotGeneration=a.Generation,DockId=a.PlotId,
  ExpeditionId=v..':trip:1',Phase='Flight',Hull=100,Velocity=V.zero,FrameId=A:GetOwnerState(uid).ActiveFrame,DockBusy=false}
 move(uid,if uid==701 then vec(W.SaltSurveyPoint)elseif uid==702 then vec(W.DeepSurveyPoint)else V.new(230,-15,95))
end
local function ctx(uid)
 return {SessionId=world,UserId=uid,Private=A:GetOwnerState(uid),Vehicle=states[uid]}
end
local pending={};local immediate=false
local function spawn(f)if immediate then f()else table.insert(pending,f)end end
local function flush()
 local limit=0
 while #pending>0 do local old=pending;pending={};for _,f in ipairs(old)do f()end;limit+=1;ck(limit<50)end
end
local event,proofs,results=nil,{},{}
local research=Research.new({Aquarium=A,Vehicle=vehicle,World=W,WorldId=world,Now=function()return now end,Spawn=spawn,
 VerifyEventProof=function(uid,p)return event and event:VerifyCompletion(uid,p)end,OnChanged=function(uid,r)results[#results+1]={Uid=uid,Receipt=P.Copy(r)}end})
local function tick(dt,events)
 now+=dt;if events and event then event:Step()end;research:Step(ids)
end
local function envelope(uid)
 return assert(research:Snapshot(uid)) -- actual production DTO, no test seam
end
local function live(uid,prior)
 local e=envelope(uid);local s=J.acceptResearch(e,ctx(uid),W,now,prior);ck(s,'actual research projection accepted');return s,e
end
-- Genuine private data, no guessed stars/tier and no fabricated live status
-- without the promised producer scope.
research:Step(ids)
local c=ctx(701);local old=research:Snapshot(701);old.ExpeditionId=nil;old.Mode=nil;old.ServerTime=nil
eq(J.acceptResearch(old,c,W,now,nil),nil,'old unscopeable packet')
local history=J.surveys(c,nil,now);eq(history.Recorded,0);eq(history.ResearchStars,c.Private.ResearchStars);eq(find(history.Rows,'SaltwaterSurvey').Status,'NotRecorded')
local s,raw=live(701);local rs=J.surveys(c,s,now)
eq(find(rs.Rows,'SaltwaterSurvey').Status,'Scan');eq(find(rs.Rows,'DeepGrottoSurvey').Status,'Locked')
local position=states[701].Position;move(701,position+V.new(25,0,0))
local moved=J.surveys(ctx(701),s,now);eq(find(moved.Rows,'SaltwaterSurvey').Status,'Available');ck(find(moved.Rows,'SaltwaterSurvey').CanGuide,'do not direct Hold with newer actor beyond actual radius')
move(701,position)
ck(raw.SavePending==true,'actual generic Boarded proof is pending');ck(not find(rs.Rows,'SaltwaterSurvey').Pending,'generic proof cannot masquerade as survey')
ck(J.canOpen(c));c.Capture={SessionId=c.Vehicle.ExpeditionId,Phase='CHALLENGE'};ck(not J.canOpen(c))
for _,phase in ipairs({'TETHER','DEPLOY','RETRIEVING','AIM'})do c.Capture={SessionId=c.Vehicle.ExpeditionId,Phase=phase,WindowActive=true};ck(not J.canOpen(c))end
c.Capture={SessionId=c.Vehicle.ExpeditionId,Phase='IDLE',Hold={}};ck(not J.canOpen(c));c.Capture={SessionId=c.Vehicle.ExpeditionId,Phase='IDLE',Saving=true};ck(not J.canOpen(c));c.Capture={SessionId='stale trip',Phase='CHALLENGE'};ck(J.canOpen(c))
c=ctx(701);for _,field in ipairs({'WorldSessionId','OwnerUserId','PlotId','PlotGeneration','VehicleId','VehicleGeneration','ExpeditionId','Mode','ServerTime','Revision','ProgressSeconds','RequiredSeconds','NearSiteId'})do
 local bad=P.Copy(raw);local v={WorldSessionId='wrong',OwnerUserId=702,PlotId='Plot06',PlotGeneration=999,VehicleId='wrong',VehicleGeneration=999,ExpeditionId='prior',Mode='Docked',ServerTime=now-3,Revision=-1,ProgressSeconds=99,RequiredSeconds=0,NearSiteId='Unknown'}
 bad[field]=v[field];eq(J.acceptResearch(bad,c,W,now,s),nil,'reject '..field)
end
local by=P.Copy(raw);by.Sites[1].Position+=V.new(1,0,0);eq(J.acceptResearch(by,c,W,now,s),nil,'not arbitrary location')
by=P.Copy(raw);by.Sites[1].Id='PrivateCreature';eq(J.acceptResearch(by,c,W,now,s),nil)
by=P.Copy(raw);by.PendingSurveys.PrivateCreature=true;eq(J.acceptResearch(by,c,W,now,s),nil)
by=P.Copy(raw);by.Sites[2].UnavailableReason='TierRequired';eq(J.acceptResearch(by,c,W,now,s),nil,'same revision cannot change status')
local cp=P.Copy(raw);s=assert(J.acceptResearch(cp,c,W,now));cp.Sites[1].Near=false;eq(s.SitesById.SaltwaterSurvey.Near,true)
eq(find(J.surveys(c,s,now+3).Rows,'SaltwaterSurvey').Status,'NotRecorded','expired current live progress; keep durable history')
flush();tick(.5,false);flush()
local ok=research:OnSonar(701,{SessionId=states[701].ExpeditionId,Sequence=1,HasPebblefin=false,Count=0});ck(ok,'actual sonar at real marker')
tick(.5,false);s=live(701);rs=J.surveys(ctx(701),s,now);eq(find(rs.Rows,'SaltwaterSurvey').Status,'Hold');eq(find(rs.Rows,'SaltwaterSurvey').RequiredSeconds,3)
for _=1,7 do tick(.5,false)end
s=live(701);rs=J.surveys(ctx(701),s,now);eq(find(rs.Rows,'SaltwaterSurvey').Status,'Saving');eq(rs.Recorded,0)
local before=A:GetOwnerState(701).ResearchStars;flush();tick(.5,false);flush();tick(.5,false)
s=live(701);rs=J.surveys(ctx(701),s,now);eq(find(rs.Rows,'SaltwaterSurvey').Status,'Recorded');eq(rs.Recorded,1);eq(A:GetOwnerState(701).ResearchStars,before+2)
eq(J.surveys(ctx(702),nil,now).Recorded,0)
-- Same vehicle generation, new trip: old live proof cannot resurrect.
local stale=envelope(701);states[701].ExpeditionId=states[701].VehicleId..':trip:2';tick(.5,false)
eq(J.acceptResearch(stale,ctx(701),W,now,s),nil);eq(find(J.surveys(ctx(701),s,now).Rows,'SaltwaterSurvey').Status,'Recorded')
local current=live(701,s);ck(current.ExpeditionId~=s.ExpeditionId)
states[701].Phase='Docked';tick(.5,false);local docked=live(701,current);eq(J.surveys(ctx(701),docked,now).Recorded,1);ck(J.canOpen(ctx(701)))
states[701].DockBusy=true;ck(not J.canOpen(ctx(701)));states[701].DockBusy=false
-- Actual quest rows and banked counts. Sealed but never unloaded is not a
-- banked fish. Exact returned payload is handed to real existing claim.
local uid=703;local a=states[uid];a.Phase='Capture'
for i,sp in ipairs({'PEBBLEFIN','DARTFIN','PEBBLEFIN'})do ck(A:SecureSpecimen(uid,a.PlotGeneration,'journal-catch-'..i,sp,'Small',a.FrameId,1,'Secure',nil,a.ExpeditionId))end
local q=J.questSummary(ctx(uid),'Daily');eq(find(q.Rows,'Banked3').Progress,0)
a.Phase='Docked';ck(A:Unload(uid,a.PlotGeneration,'journal-bank-1',a.ExpeditionId))
q=J.questSummary(ctx(uid),'Daily');local ready=find(q.Rows,'Banked3');eq(ready.Progress,3);eq(ready.Ready,true);eq(ready.ClaimPayload.QuestId,'Banked3');eq(ready.ClaimPayload.PeriodKey,A:GetOwnerState(uid).Quests.DailyKey)
local prior=A:GetOwnerState(uid);local request={Generation=prior.Generation,Sequence=prior.NextSequence,RequestId='journal-claim',Action='ClaimQuest',Payload=ready.ClaimPayload}
local award=A:ApplyOwner(uid,request);ck(award.Ok,tostring(award.Reason));eq(award.Result.XPAwarded,ready.XP);eq(award.Result.CoinsAwarded,ready.Coins)
local receipt=A:ApplyOwner(uid,request);ck(receipt.Ok and receipt.Replayed);eq(A:GetOwnerState(uid).Aquarium.XP,award.State.Aquarium.XP)
q=J.questSummary(ctx(uid),'Daily');eq(find(q.Rows,'Banked3').Claimed,true);eq(find(q.Rows,'Banked3').ClaimPayload,nil)
local weekly=J.questSummary(ctx(uid),'Weekly');eq(find(weekly.Rows,'BankedSpecies2').Progress,2);ck(find(weekly.Rows,'BankedSpecies2').Ready)
local monthly=J.questSummary(ctx(uid),'Monthly');ck(find(monthly.Rows,'MonthlyAquarium').Detail:find('OR'))
local banked=A:GetOwnerState(uid);local first,second=nil,nil
for id,row in pairs(banked.Specimens)do if row.SpeciesId=='PEBBLEFIN'then first=id elseif row.SpeciesId=='DARTFIN'then second=id end end
for _,pair in ipairs({{first,'TankStarterA'},{second,'TankStarterB'}})do
 local state=A:GetOwnerState(uid);local r=A:ApplyOwner(uid,{Generation=state.Generation,Sequence=state.NextSequence,RequestId='journal-exhibit-'..pair[2],Action='Exhibit',Payload={SpecimenId=pair[1],TankId=pair[2]}});ck(r.Ok,tostring(r.Reason))
end
monthly=J.questSummary(ctx(uid),'Monthly');local mready=find(monthly.Rows,'MonthlyAquarium');eq(mready.Progress,100);ck(mready.Ready);eq(mready.ProgressUnit,'Percent')
local mstate=A:GetOwnerState(uid);local mr=A:ApplyOwner(uid,{Generation=mstate.Generation,Sequence=mstate.NextSequence,RequestId='journal-monthly-claim',Action='ClaimQuest',Payload=mready.ClaimPayload})
ck(mr.Ok);eq(mr.Result.XPAwarded,mready.XP);eq(mr.Result.CoinsAwarded,0);ck(find(J.questSummary(ctx(uid),'Monthly').Rows,'MonthlyAquarium').Claimed)
local achievement=J.questSummary(ctx(uid),'Achievements');local repeatable=find(achievement.Rows,'StockAquarium');ck(repeatable.Repeatable);eq(achievement.MilestonesTotal,achievement.Total-1)
local wrong=ctx(uid);wrong.Private.OwnerUserId=999;eq(J.questReady(wrong),0)
-- Detached actual durable profile produces real archive on UTC rollover;
-- no source mutation or live future-time lease.
local saved=store:Get(uid);local rollover=(P.Week(now)+1)*7*86400
R.Accrue(saved,rollover);local detached=R.View(saved,rollover);detached.Generation=a.PlotGeneration;detached.PlotId=a.DockId
local archived=J.questSummary({SessionId=world,UserId=uid,Private=detached,Vehicle=a},'Archived')
ck(archived.Total>=1,'actual completed weekly reward archived')
for _,row in ipairs(archived.Rows)do ck(row.Archived and row.ArchiveSourceKind and row.Count==row.Goal and row.ClaimPayload.PeriodKey==row.PeriodKey)end
local previous=find(archived.Rows,'Weekly:BankedSpecies2');ck(previous)
local arOK,ar=R.ApplyOwner(saved,'ClaimQuest',previous.ClaimPayload,rollover);ck(arOK);eq(ar.XPAwarded,previous.XP);eq(ar.ArchiveSourceKind,'Weekly');ck(not R.ApplyOwner(saved,'ClaimQuest',previous.ClaimPayload,rollover))
local malformed=ctx(uid);malformed.Private.Quests.Daily[1].PeriodKey+=1;ck(not find(J.questSummary(malformed,'Daily').Rows,'Banked3'),'no mismatching current period')
malformed=ctx(uid);malformed.Private.Quests.Daily[1].Coins=0/0;ck(not find(J.questSummary(malformed,'Daily').Rows,'Banked3'),'no invalid amount')
-- Actual event director schedule and real owner participation, other
-- five states remain uninvolved. No global presence grants/history.
for _,u in ipairs(ids)do states[u].Phase='Flight';states[u].ExpeditionId=states[u].VehicleId..':trip:3';move(u,V.new(230,-15,95))end
states[701].Phase='Docked' -- MANTA cannot fly freshwater survey/zone
immediate=true;flush()
event=Event.new({World=W,WorldId=world,Now=function()return now end,Seed=41,GetActors=function()local out={};for _,u in ipairs(ids)do out[#out+1]=states[u]end;return out end,
 OnCompleted=function(u,p)proofs[#proofs+1]=P.Copy(p);return research:OnEventCompleted(u,p)end})
local prev=nil;local warning=nil;local actual=nil;local target=702;local checkpoint=now
for _=1,150 do
 tick(.5,true);local e=event:Snapshot();local projected=J.acceptEvent(e,world,W,now,prev);ck(projected,'authored director DTO');prev=projected
 if now-checkpoint>=30 then for _,u in ipairs(ids)do ck(A:Checkpoint(u))end;checkpoint=now end
 if e.Phase=='Warning'then warning=projected;break end
end
ck(warning,'actual event starts');local c=ctx(target)
local vv=J.eventView(c,warning,now);eq(vv.Live.Phase,'Warning');eq(vv.Live.TimeLabel,'Starts in');ck(vv.Live.Remaining>0);for _,r in ipairs(vv.History)do ck(not r.Recorded)end
eq(J.eventView(c,warning,warning.StartsAt).Live,nil,'no assumed Active');eq(J.eventClock(warning,world,warning.StartsAt),nil);eq(J.eventClock(warning,world,warning.StartsAt-3),'Starts in 3s')
eq(J.acceptEvent(event:Snapshot(),'wrong',W,now,nil),nil)
local mask=P.Copy(event:Snapshot());mask.RegionId='unknown';eq(J.acceptEvent(mask,world,W,now,warning),nil)
mask=P.Copy(event:Snapshot());mask.Kind='Unknown';eq(J.acceptEvent(mask,world,W,now,warning),nil)
mask=P.Copy(event:Snapshot());mask.Radius+=1;eq(J.acceptEvent(mask,world,W,now,warning),nil,'equal-revision geometry cannot change')
for _=1,80 do
 tick(.5,true);local snap=event:Snapshot();local current=J.acceptEvent(snap,world,W,now,prev);ck(current);prev=current
 if now-checkpoint>=30 then for _,u in ipairs(ids)do ck(A:Checkpoint(u))end;checkpoint=now end
 if snap.Phase=='Active'then actual=current;break end
end
ck(actual);eq(J.acceptEvent(warning,world,W,now,actual),nil,'no old Warning after Active')
eq(J.eventView(ctx(target),actual,actual.EndsAt).Live,nil,'zero expired event');eq(J.eventClock(actual,world,actual.EndsAt-4.2),'Ends in 5s');eq(J.eventClock(actual,world,actual.EndsAt-3.2),'Ends in 4s');eq(J.eventClock(actual,world,actual.EndsAt),nil)
local randSeed=9127
local function rand()randSeed=(randSeed*48271)%2147483647;return randSeed/2147483647 end
-- Dense independent spatial oracle on same canonical event. This is only
-- display eligibility, no server event participation/force.
for i=1,2000 do
 local pos=actual.Center+V.new((rand()-.5)*350,(rand()-.5)*140,(rand()-.5)*350);move(target,pos)
 local region=W.RegionAt(pos);local dx=pos.X-actual.Center.X;local dz=pos.Z-actual.Center.Z;local dist=math.sqrt(dx^2+dz^2)
 local expected=region and region.Id==actual.RegionId and region.WaterType==actual.WaterType and dist<=actual.Radius+J.EventNearMargin and pos.Y>=actual.DepthMin-J.EventDepthMargin and pos.Y<=actual.DepthMax+J.EventDepthMargin
 local row=J.nearbyEvent(ctx(target),actual,W,now)
 eq(row~=nil,expected==true)
 if row then eq(row.Inside,dist<=actual.Radius and pos.Y>=actual.DepthMin and pos.Y<=actual.DepthMax);ck(type(row.Title)=='string'and row.Title~='Approaching')end
end
move(target,actual.Center);ck(J.nearbyEvent(ctx(target),actual,W,now).Inside)
local actor=states[target];actor.RegionId='wrong';eq(J.nearbyEvent(ctx(target),actual,W,now),nil);move(target,actual.Center)
actor.Hull=0;eq(J.nearbyEvent(ctx(target),actual,W,now),nil);actor.Hull=100
actor.Phase='Docked';eq(J.nearbyEvent(ctx(target),actual,W,now),nil);actor.Phase='Flight'
-- Qualified real movement then safe exit settles owner's first event in
-- actual Store. No additional personal claim CTA or inferred multiplier.
for i=1,130 do
 local elapsed=now-actual.StartsAt;local theta=elapsed*.15;local radius=actual.Radius*.65
 local pos=if elapsed<27 then actual.Center+V.new(math.cos(theta)*radius,0,math.sin(theta)*radius)else actual.Center+V.new(actual.Radius+15,0,0)
 move(target,pos);states[target].Velocity=V.zero
 for _,u in ipairs(ids)do if u~=target then move(u,V.new(185,-10,-48))end end
 tick(.5,true);if now-checkpoint>=30 then for _,u in ipairs(ids)do ck(A:Checkpoint(u))end;checkpoint=now end
 if A:GetOwnerState(target).EventsCompleted[actual.Kind]then break end
end
ck(A:GetOwnerState(target).EventsCompleted[actual.Kind],'real durable qualified owner');ck(#proofs>=1)
for _,u in ipairs(ids)do local h=J.eventView(ctx(u),actual,now);local entry=find(h.History,actual.Kind);eq(entry.Recorded,u==target);eq(entry.ClaimPayload,nil);eq(entry.Coins,nil);eq(entry.XP,nil)end
local view=J.eventView(ctx(target),{WorldSessionId=world,Phase='Idle'},now);eq(view.Live,nil);eq(view.Status,'No active event');eq(find(view.History,actual.Kind).Status,'Recorded before')
print('Wave2 journal actual service/projection checks:',n,'writes from actual fixture only:',db.Writes)
