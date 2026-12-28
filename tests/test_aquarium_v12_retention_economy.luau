--!nonstrict
-- Actual persisted economy/quest paths, not a synthetic UI award. No real
-- Marketplace calls or live databases: injected platform and memory backend.
local C=require('../src/aquarium/AquariumCatalog')
local P=require('../src/aquarium/AquariumProfile')
local R=require('../src/aquarium/AquariumRules')
local S=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local G=require('../src/aquarium/LateAquariumGrowth')
local checks=0
local function ck(v,msg)checks+=1;assert(v,msg or ('check '..checks))end
local function eq(a,b,msg)ck(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a))end
local function same(a,b)if type(a)~=type(b)then return false end;if type(a)~='table'then return a==b end;for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local function find(rows,id)for _,q in ipairs(rows)do if q.Id==id then return q end end end
local function nkeys(t)local n=0;for _ in pairs(t)do n+=1 end;return n end
local function act(p,action,d,at,auth)local ok,r=R.ApplyOwner(p,action,d or {},at,auth);ck(ok,tostring(r));return r end

-- UTC month, leap year, week key stability; no local timezone or 30-day approximation.
eq(P.Month(0),1970*12);eq(P.Month(1706745599),2024*12);eq(P.Month(1706745600),2024*12+1)
eq(P.Month(1709251199),2024*12+1);eq(P.Month(1709251200),2024*12+2);eq(P.Month(1735689599),2024*12+11);eq(P.Month(1735689600),2025*12)
for day=0,22000 do if day%17==0 then local at=day*86400;local d=os.date('!*t',at);eq(P.Month(at),d.year*12+d.month-1);eq(P.Week(at),math.floor(day/7))end end

-- Exact old profile preserves current schedules, counters/claims, controls,
-- account records and owner receipts. New month starts with no retroactive claims.
local oldAt=1735689599-7200;local old=P.New(701,oldAt);old.Coins=987;old.ResearchStars=2
old.Quests.Daily.Version=nil;old.Quests.Daily.FocusZone=nil;old.Quests.Daily.Counters={Captures=3,Visitors=10,Sonar=5,Collections=1};old.Quests.Daily.Claims={Visitors10=true}
old.Quests.Weekly.Version=nil;old.Quests.Weekly.Counters={Captures=12,Visitors=75,Events=3};old.Quests.Weekly.Claims={Visitors75=true}
old.Quests.Monthly=nil;old.Quests.Archived=nil;old.Quests.ArchiveSerial=nil
old.ControlBindings.Map='N';old.ControlBindings.Menu='M';ck(C.ValidBindings(old.ControlBindings))
old.Receipts['owner:1']={Fingerprint='old-purchase',Revision=2,Result={CoinsSpent=17}};old.ReceiptOrder={'owner:1'};old.NextSequence=2;old.Revision=2
local raw=P.Copy(old);local migrated=P.Reconcile(old,701,oldAt);ck(migrated~=nil);ck(same(old,raw),'migration never mutates old record')
eq(migrated.Quests.Daily.Version,1);eq(migrated.Quests.Weekly.Version,1);eq(migrated.Quests.Monthly.Key,P.Month(oldAt));eq(nkeys(migrated.Quests.Monthly.Counters),0)
ck(same(migrated.Quests.Daily.Counters,old.Quests.Daily.Counters));ck(same(migrated.Quests.Daily.Claims,old.Quests.Daily.Claims));ck(same(migrated.Receipts,old.Receipts));ck(same(migrated.ControlBindings,old.ControlBindings));eq(migrated.Coins,987)
local oldRows=R.QuestView(migrated);ck(find(oldRows.Daily,'Capture3'));ck(find(oldRows.Weekly,'Capture12'))
eq(find(oldRows.Daily,'Capture3').Progress,3);ck(find(oldRows.Daily,'Visitors10').Claimed)
local newAt=1735689600;R.Accrue(migrated,newAt);eq(migrated.Quests.Daily.Version,C.QuestVersion);eq(migrated.Quests.Monthly.Key,P.Month(newAt));eq(nkeys(migrated.Quests.Monthly.Counters),0)
local ar=migrated.Quests.Archived['Daily:Capture3'];ck(ar);eq(ar.Count,1);eq(ar.XP,45);ck(not migrated.Quests.Archived['Daily:Visitors10']);ck(P.Validate(migrated,701))
local beforeXP=migrated.Aquarium.XP;local archived=act(migrated,'ClaimQuest',{Kind='Archived',QuestId='Daily:Capture3',PeriodKey=ar.Revision},newAt)
eq(archived.QuestKind,'Archived');eq(archived.ArchiveSourceKind,'Daily');eq(archived.ClaimCount,1);eq(archived.XPAwarded,45);eq(migrated.Aquarium.XP,beforeXP+45);eq(migrated.Coins,987)
local no,why=R.ApplyOwner(migrated,'ClaimQuest',{Kind='Archived',QuestId='Daily:Capture3',PeriodKey=ar.Revision},newAt);ck(not no);eq(why,'QuestPeriodExpired')
-- Repeated rollovers skip empty days but retain every actual finished task
-- in bounded canonical buckets. A stale revision cannot spend a newer group.
local q=P.New(702,newAt);local firstRevision=nil
for i=0,119 do local at=newAt+i*86400;R.Accrue(q,at);q.Quests.Daily.Counters.BankedFish=3;q.Quests.Daily.Counters.Visitors=10;q.Quests.Daily.Counters.Collections=1;q.Quests.Weekly.Counters.BankedFish=12;q.Quests.Weekly.Counters.Visitors=75;q.Quests.Weekly.Counters.BankedSpecies_PEBBLEFIN=1;q.Quests.Weekly.Counters.BankedSpecies_DARTFIN=1
 q.Quests.Monthly.Counters.BankedFish=30;q.Quests.Monthly.Counters.BankedSpecies_PEBBLEFIN=1;q.Quests.Monthly.Counters.BankedSpecies_DARTFIN=1;q.Quests.Monthly.Counters.Visitors=250
 R.Accrue(q,at+86400);if i==0 then firstRevision=q.Quests.Archived['Daily:Banked3'].Revision end;ck(P.Validate(q,702))
end
local bucket=q.Quests.Archived['Daily:Banked3'];eq(bucket.Count,120);eq(bucket.XP,5400);ck(nkeys(q.Quests.Archived)<=12);ck(bucket.Revision>firstRevision)
no,why=R.ApplyOwner(q,'ClaimQuest',{Kind='Archived',QuestId='Daily:Banked3',PeriodKey=firstRevision},newAt+120*86400);ck(not no);eq(why,'QuestPeriodExpired')
local frozen=P.Copy(q);local corrupt=P.Copy(q);corrupt.Quests.Archived['Daily:Banked3'].Count+=1;ck(not P.Validate(corrupt,702));corrupt=P.Copy(q);corrupt.Quests.Archived['Daily:MadeUp']={Count=1,XP=0,Coins=0,Revision=100};ck(not P.Validate(corrupt,702));ck(same(P.Reconcile(q,702,newAt+120*86400),frozen))

-- Real secure/unload and escrow: only ordinary banked fish qualify (school
-- count included), a lost current voyage cannot manufacture a banked quest.
local p=P.New(703,newAt);local function secured(sp,trip)
 local ok,r=R.SecureSpecimen(p,sp,'Small','GUPPY-01',1,'Secure',newAt,nil,trip);ck(ok,tostring(r));return r.SpecimenId
end
local exp='retention:703:1:trip:1';local lost=secured('PEBBLEFIN',exp);ck(R.PrepareCrashCargo(p,'lost',exp,newAt));ck(R.ResolveCrash(p,'lost','Leave',newAt));ck(not p.Specimens[lost]);eq(p.Quests.Daily.Counters.BankedFish,nil)
exp='retention:703:1:trip:2';local recover=secured('DARTFIN',exp);ck(R.PrepareCrashCargo(p,'recovered',exp,newAt));ck(R.ResolveCrash(p,'recovered','Recover',newAt));eq(p.Specimens[recover].Location,'Stored');eq(p.Quests.Daily.Counters.BankedFish,1)
exp='retention:703:1:trip:3';local one=secured('PEBBLEFIN',exp);local two=secured('DARTFIN',exp);ck(R.Unload(p,newAt,exp));eq(p.Quests.Daily.Counters.BankedFish,3);ck(not R.Unload(p,newAt,exp));eq(p.Quests.Daily.Counters.BankedFish,3)
local rows=R.QuestView(p);eq(find(rows.Daily,'Banked3').Progress,3);eq(find(rows.Weekly,'BankedSpecies2').Progress,2)
local xp=p.Aquarium.XP;local coin=p.Coins;local star=p.ResearchStars;local daily=act(p,'ClaimQuest',{Kind='Daily',QuestId='Banked3',PeriodKey=p.Quests.Daily.Key},newAt,{MoneyMultiplier=2,MoneyBenefitStatus='Owned'});eq(daily.XPAwarded,45);eq(p.Aquarium.XP,xp+45);eq(p.Coins,coin);eq(p.ResearchStars,star)
act(p,'Exhibit',{SpecimenId=one,TankId='TankStarterA'},newAt);act(p,'Exhibit',{SpecimenId=two,TankId='TankStarterB'},newAt);eq(find(R.QuestView(p).Monthly,'MonthlyAquarium').Progress,100)
local sum=0;local view=R.View(p,newAt);for id,s in pairs(view.Specimens)do sum+=s.EstimatedCoinsPerMin;if s.Location~='Exhibited'then eq(s.EstimatedCoinsPerMin,0)end end;eq(sum,view.Aquarium.CoinsPerMin)
for accreditation=0,7 do p.Aquarium.Accreditation=accreditation;for dt=0,180,17 do local a=R.Forecast(p,newAt+dt);local b=R.Forecast(p,newAt+dt,true);eq(a.CoinsPerMin,b.CoinsPerMin);local total=0;for _,rate in pairs(b.EstimatedCoinsPerMin)do ck(rate>=0 and rate%1==0);total+=rate end;eq(total,a.CoinsPerMin);ck(same(b.EstimatedCoinsPerMin,R.Forecast(p,newAt+dt,true).EstimatedCoinsPerMin))end end
-- At odd wallet headroom a doubled collection consumes only a whole base
-- amount, never discards the remainder or exceeds safe integer wallet cap.
local cap=P.New(704,newAt);cap.Coins=G.MaxCoins-5;cap.Aquarium.UnclaimedCoins=10;local receipt=act(cap,'CollectIncome',{},newAt,{MoneyMultiplier=2,MoneyBenefitStatus='Owned'});eq(receipt.BaseCoinsAwarded,2);eq(receipt.CoinsAwarded,4);eq(cap.Coins,G.MaxCoins-1);eq(cap.Aquarium.UnclaimedCoins,8);no,why=R.ApplyOwner(cap,'CollectIncome',{},newAt,{MoneyMultiplier=2,MoneyBenefitStatus='Owned'});ck(not no);eq(why,'WalletFull')
-- Real Tortoise school contributes its *fish count* only to banked quests,
-- but exactly one exhibit share/appeal. A full visitor cap is allocated
-- without inventing extra tickets or multiplying school attractiveness.
local school=P.New(705,newAt);school.Tier=3;school.Coins=10000;school.OwnedFrames['TORTOISE-03']={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={},OwnedModules={}};assert(require('../src/aquarium/GearCatalog').GrantFrame(school,'TORTOISE-03'));school.ActiveFrame='TORTOISE-03'
local ids={};for i=1,3 do local ok,r=R.SecureSpecimen(school,'BRISTLEBACK','Small','TORTOISE-03',if i==1 then 3 else 1,'Secure',newAt);ck(ok,tostring(r));ids[i]=r.SpecimenId end
ck(R.Unload(school,newAt));eq(school.Quests.Daily.Counters.BankedFish,5);eq(school.Quests.Weekly.Counters.BankedSpecies_BRISTLEBACK,5);eq(find(R.QuestView(school).Weekly,'BankedSpecies2').Progress,1)
act(school,'BuyTank',{TankId='TankStarterC'},newAt);for i,tank in ipairs({'TankStarterA','TankStarterB','TankStarterC'})do act(school,'Exhibit',{SpecimenId=ids[i],TankId=tank},newAt)end
school.Aquarium.Accreditation=7;local f=R.Forecast(school,newAt,true);eq(f.VisitorsPerMin,C.Rooms.StarterHall.Flow);eq(f.CoinsPerMin,C.Rooms.StarterHall.Flow*G.Ticket(school));eq(f.EstimatedCoinsPerMin[ids[1]],f.EstimatedCoinsPerMin[ids[2]]);eq(f.EstimatedCoinsPerMin[ids[2]],f.EstimatedCoinsPerMin[ids[3]]);eq(f.EstimatedCoinsPerMin[ids[1]]+f.EstimatedCoinsPerMin[ids[2]]+f.EstimatedCoinsPerMin[ids[3]],f.CoinsPerMin);ck(P.Validate(school,705))

-- Actual ProfileStore double-evaluated transforms + lost before/after
-- acknowledgement. The live platform callback is never in UpdateAsync.
local now=newAt;local uid=801;local b={Data={},FailBefore=false,FailAfter=false,InTransform=false,Writes=0}
function b:GetAsync(k)return P.Copy(self.Data[k])end
function b:UpdateAsync(k,fn)
 if self.FailBefore then self.FailBefore=false;error('before mutation')end
 local old=P.Copy(self.Data[k]);self.InTransform=true;fn(P.Copy(old));local result=fn(old);self.InTransform=false
 if result then self.Data[k]=P.Copy(result);self.Writes+=1 end
 if self.FailAfter then self.FailAfter=false;error('ack unavailable')end
 return P.Copy(result)
end
local nonce=0;local function makeStore()return S.new({StoreName=S.StoreName,Backend=b,Clock=function()return now end,Token=function()nonce+=1;return 'lease-'..nonce end,LegacyReader=function()return true,{Version=1,Status='Complete'}end})end
local near=true;local status='Owned';local calls=0;local onCheck=nil;local s=nil;local store=nil;local gen=nil
local function makeService()
 store=makeStore();s=A.new({Store=store,Clock=function()return now end,AuthorizeOwner=function()return near end,IsDocked=function()return true end,CanCapture=function()return true end,VerifyCrash=function()return true end,
 GetMoneyEntitlement=function()ck(not b.InTransform,'platform check outside transform');calls+=1;if onCheck then onCheck()end;if status=='Throw'then error('platform unavailable')end;return status end,
 GetMoneyStatus=function()return {Status=status,CheckedAt=now}end})
 local ok,a=s:Admit(uid);ck(ok,tostring(a));gen=a.Generation;return a
end
makeService();local function state()return assert(s:GetOwnerState(uid))end
local serial=0;local function command(action,payload)serial+=1;return {Action=action,Payload=payload or {},Generation=gen,Sequence=state().NextSequence,RequestId='request-'..serial}end
local function send(c)return s:ApplyOwner(uid,c)end
local function sellable(sp)serial+=1;local ok,r=s:SecureSpecimen(uid,gen,'catch/'..serial,sp or 'PEBBLEFIN','Small','GUPPY-01',1,'Secure');ck(ok,tostring(r));ck(s:Unload(uid,gen,'unload/'..serial));return r.SpecimenId end
local id=sellable();local price=state().Specimens[id].SaleCoins;local coins=state().Coins;eq(state().Specimens[id].SalePreviewCoins,price*2)
local first=command('Sell',{SpecimenId=id});local priorCalls=calls;b.FailAfter=true;eq(send(first).Reason,'SavePending');eq(calls,priorCalls+1)
-- Durable write occurred, response and entitlement later unavailable; walking
-- away cannot hide/refund/recalculate the already committed exact receipt.
status='Throw';near=false;local replay=send(first);ck(replay.Ok and replay.Replayed);eq(replay.Result.BaseCoinsAwarded,price);eq(replay.Result.CoinsAwarded,price*2);eq(replay.Result.MoneyMultiplier,2);eq(calls,priorCalls+1);eq(state().Coins,coins+price*2);ck(not state().Specimens[id])
local conflict=P.Copy(first);conflict.Payload.BaseOnly=true;eq(send(conflict).Reason,'TransactionConflict');eq(calls,priorCalls+1)
near=true;status='Owned';id=sellable();coins=state().Coins;price=state().Specimens[id].SaleCoins;local retry=command('Sell',{SpecimenId=id});b.FailBefore=true;eq(send(retry).Reason,'SavePending');status='NotOwned';local rr=send(retry);ck(rr.Ok);eq(rr.Result.CoinsAwarded,price);eq(rr.Result.MoneyMultiplier,1);eq(state().Coins,coins+price)
status='Throw';id=sellable();coins=state().Coins;price=state().Specimens[id].SaleCoins;local blocked=command('Sell',{SpecimenId=id});eq(send(blocked).Reason,'MoneyBenefitUnavailable');eq(state().Coins,coins);ck(state().Specimens[id]);eq(state().NextSequence,blocked.Sequence)
local base=command('Sell',{SpecimenId=id,BaseOnly=true});rr=send(base);ck(rr.Ok and rr.Result.BaseOnlyConfirmed);eq(rr.Result.CoinsAwarded,price);eq(rr.Result.MoneyMultiplier,1);eq(state().Coins,coins+price)
status='Unavailable';id=sellable();local once=command('Sell',{SpecimenId=id});eq(send(once).Reason,'MoneyBenefitUnavailable');status='Owned';price=state().Specimens[id].SaleCoins;rr=send(command('Sell',{SpecimenId=id,BaseOnly=true}));ck(rr.Ok and not rr.Result.BaseOnlyConfirmed);eq(rr.Result.CoinsAwarded,price*2)
-- Forged multiplier, arbitrary pass id, wrong BaseOnly type, or moved away
-- during a real yielding verifier cannot spend a specimen or claim Coins.
id=sellable();local c=command('Sell',{SpecimenId=id,MoneyMultiplier=2});eq(send(c).Reason,'BadPayload');eq(send(command('Sell',{SpecimenId=id,BaseOnly='yes'})).Reason,'BadPayload');eq(send(command('Sell',{SpecimenId=id,PassId=123})).Reason,'BadPayload')
onCheck=function()near=false end;eq(send(command('Sell',{SpecimenId=id})).Reason,'OwnerInteractionRequired');ck(state().Specimens[id]);near=true;onCheck=nil
-- Genuine offline income already persisted at normal accrual. It is only
-- doubled at an exact subsequent eligible register cashout, never on load.
rr=send(command('Exhibit',{SpecimenId=id,TankId='TankStarterA'}));ck(rr.Ok);local previous=state().Coins;ck(s:Release(uid,gen));now+=24*3600
local admission=makeService();local returned=state().OfflineReturn;eq(returned.Generation,gen);eq(returned.BaseCoinsEarned,admission.OfflineEarned);ck(returned.BaseCoinsEarned>0);eq(state().Coins,previous);eq(state().Aquarium.UnclaimedCoins,returned.BaseCoinsEarned);eq(state().Aquarium.CollectPreviewCoins,returned.BaseCoinsEarned*2)
local public=s:GetPublicPlot(admission.PlotId);ck(public.OfflineReturn==nil and public.MoneyBenefit==nil and public.Coins==nil)
status='Unavailable';local collected=command('CollectIncome');eq(send(collected).Reason,'MoneyBenefitUnavailable');eq(state().Aquarium.UnclaimedCoins,returned.BaseCoinsEarned)
status='Owned';rr=send(collected);ck(rr.Ok);eq(rr.Result.BaseCoinsAwarded,returned.BaseCoinsEarned);eq(rr.Result.CoinsAwarded,returned.BaseCoinsEarned*2);eq(state().Aquarium.UnclaimedCoins,0);eq(state().Coins,previous+returned.BaseCoinsEarned*2);eq(state().OfflineReturn.BaseCoinsEarned,returned.BaseCoinsEarned)
-- No entitlement checks or doubled grants for daily attendance, quest XP,
-- crash fee, or other owner mutations. Skip a day without losing streak position.
local day=state().DailyRewards;local before=calls;rr=send(command('ClaimDailyReward',{DayKey=day.DayKey,TrackIndex=day.NextIndex}));ck(rr.Ok);eq(rr.Result.CoinsAwarded,day.NextCoins);eq(calls,before)
ck(s:Release(uid,gen));now+=3*86400;makeService();eq(state().DailyRewards.NextIndex,day.NextIndex+1);eq(state().OfflineReturn.BaseCoinsEarned,state().Aquarium.UnclaimedCoins);ck(P.Validate(b.Data['User_'..uid].Data,uid))
-- A pending platform lookup can be interrupted by real server departure or
-- a trusted crash intent. Neither may spend the previously validated item.
id=sellable();coins=state().Coins;local oldService=s;local oldGen=gen
onCheck=function()local ok,reason=oldService:Release(uid,oldGen);ck(not ok);eq(reason,'ReleasePending')end;eq(send(command('Sell',{SpecimenId=id})).Reason,'StalePlot');onCheck=nil;makeService();ck(state().Specimens[id]);eq(state().Coins,coins)
local crashExp='retention:801:1:trip:17';local crashReceipt='crash/checking';onCheck=function()ck(s:MarkCrashStarted(uid,gen,crashReceipt,crashExp))end
eq(send(command('Sell',{SpecimenId=id})).Reason,'CrashSettlementPending');onCheck=nil;ck(state().Specimens[id]);eq(state().Coins,coins);local ok,prepared=s:PrepareCrashCargo(uid,gen,crashReceipt,crashExp);ck(ok and prepared.Empty);ck(state().Specimens[id]);eq(state().Coins,coins)
-- Actual month completion and grouped archival claim via live authority
-- across durable release/re-admission, with real 30 ordinary captures and
-- two species, and no benefit applied to XP or reward claims.
ck(s:Release(uid,gen));uid=802;now=1738366200;makeService();local firstStored,secondStored=nil,nil
for i=1,30 do local fish=sellable(if i%2==0 then 'DARTFIN'else 'PEBBLEFIN');if i==1 then firstStored=fish elseif i==2 then secondStored=fish end end
ck(send(command('Exhibit',{SpecimenId=firstStored,TankId='TankStarterA'})).Ok);ck(send(command('Exhibit',{SpecimenId=secondStored,TankId='TankStarterB'})).Ok)
local m=state().Quests.Monthly;eq(find(m,'Banked30').Progress,30);eq(find(m,'MonthlyPortfolio2').Progress,2);eq(find(m,'MonthlyAquarium').Progress,100)
before=calls;local oldMonth=find(m,'MonthlyPortfolio2').PeriodKey;local xpBefore=state().Aquarium.XP;rr=send(command('ClaimQuest',{Kind='Monthly',QuestId='MonthlyPortfolio2',PeriodKey=oldMonth}));ck(rr.Ok);eq(rr.Result.QuestKind,'Monthly');eq(rr.Result.XPAwarded,50);eq(rr.State.Aquarium.XP,xpBefore+50);eq(calls,before)
ck(s:Release(uid,gen));now=1738368001;makeService();local arows=state().Quests.Archived;local mBank=find(arows,'Monthly:Banked30');local mGrow=find(arows,'Monthly:MonthlyAquarium');ck(mBank and mGrow);ck(not find(arows,'Monthly:MonthlyPortfolio2'));eq(mBank.XP,100);eq(mGrow.XP,50);eq(find(state().Quests.Monthly,'Banked30').Progress,0)
local archiveCommand=command('ClaimQuest',{Kind='Archived',QuestId=mBank.Id,PeriodKey=mBank.PeriodKey});xpBefore=state().Aquarium.XP;coins=state().Coins;b.FailAfter=true;eq(send(archiveCommand).Reason,'SavePending');rr=send(archiveCommand);ck(rr.Ok);eq(rr.Result.QuestKind,'Archived');eq(rr.Result.ArchiveSourceKind,'Monthly');eq(rr.Result.ClaimCount,1);eq(rr.Result.XPAwarded,100);eq(state().Aquarium.XP,xpBefore+100);eq(state().Coins,coins);eq(calls,before);ck(not find(state().Quests.Archived,mBank.Id))
local replayArchive=send(archiveCommand);ck(replayArchive.Ok and replayArchive.Replayed);eq(state().Aquarium.XP,xpBefore+100);eq(send(command('ClaimQuest',{Kind='Archived',QuestId=mBank.Id,PeriodKey=mBank.PeriodKey})).Reason,'QuestPeriodExpired')
ck(s:Release(uid,gen));makeService();ck(not find(state().Quests.Archived,mBank.Id));ck(find(state().Quests.Archived,mGrow.Id));ck(P.Validate(b.Data['User_'..uid].Data,uid))
print('V12 retained quest periods, exact archived claims, capped allocation, offline return and verified money transactions: '..checks..' assertions, '..b.Writes..' durable writes')
