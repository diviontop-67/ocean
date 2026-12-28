--!nonstrict
-- Actual durable store/service with injected authoritative expedition and crash
-- proofs. No live data or real currency. Simulates lost datastore acks.
local C=require('../src/aquarium/AquariumCatalog')
local P=require('../src/aquarium/AquariumProfile')
local R=require('../src/aquarium/AquariumRules')
local Store=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local n=0;local function check(x,m)n+=1;assert(x,m or ('check '..n))end;local function eq(a,b,m)check(a==b,(m or '')..' expected '..tostring(b)..' got '..tostring(a))end
local now=1700000000;local token=0;local db={Rows={},Writes=0}
function db:GetAsync(k)return P.Copy(self.Rows[k])end
function db:UpdateAsync(k,fn)
 if self.Before then self.Before=false;error('write unavailable')end
 local v=fn(P.Copy(self.Rows[k]));if not v then return nil end
 self.Rows[k]=P.Copy(v);self.Writes+=1
 if self.After then self.After=false;error('lost ack after durable write')end
 return P.Copy(v)
end
local mode,trip,crash,retrieved={}, {},{},{}
local function setup(name)
 local st=Store.new({StoreName=Store.StoreName,Backend=db,Clock=function()return now end,Token=function()token+=1;return 'token-'..token end,JobId=name,LegacyReader=function()return true,{Version=1,Status='Complete'}end})
 local service=A.new({Store=st,Clock=function()return now end,AuthorizeOwner=function()return true end,IsDocked=function(uid)return mode[uid]=='Docked'end,
  CanCapture=function(uid,_,_,e)return mode[uid]=='Capture'and trip[uid]==e end,VerifyExpedition=function(uid,_,e)return trip[uid]==e end,
  VerifyCrash=function(uid,_,e,id)return crash[uid]==id and trip[uid]==e end,CanSettleRetrievedReceipt=function(uid,generation,frame,id,e)local proof=retrieved[uid];return proof~=nil and proof.Generation==generation and proof.FrameId==frame and proof.ReceiptId==id and proof.ExpeditionId==e end})
 return service,st
end
local s,st=setup('one');local uid=500;local ok,a=s:Admit(uid);check(ok);local gen=a.Generation
local function state()return assert(s:GetOwnerState(uid))end
local function capt(id,sp,size,e,count,hist)return s:SecureSpecimen(uid,gen,id,sp,size,'GUPPY-01',count or 1,'Secure',hist,e)end
local function cmd(id,action,d)return {Generation=gen,Sequence=state().NextSequence,RequestId=id,Action=action,Payload=d or {}}end
local function exp(i)return 'world-one:'..uid..':1:trip:'..i end
-- Weight is canonical integer and mixed school exact, validation rejects
-- forged/malformed histogram; own no client mass.
eq(C.SpecimenMassGrams('PEBBLEFIN','Small',1),1500);eq(C.SpecimenMassGrams('BRISTLEBACK','Large',1),5850);eq(C.SpecimenMassGrams('PEBBLEFIN','Standard',3,'1/1/1'),6100)
eq(C.SpecimenMassGrams('PEBBLEFIN','Small',3,'0/2/1'),nil);eq(C.SpecimenMassGrams('PEBBLEFIN','Standard',3,'1/1/9'),nil);eq(C.SchoolSaleCoins('PEBBLEFIN','Standard',3,'1/1/1'),121)
-- Existing banked catch survives later failures, even if exhibited.
trip[uid]=exp(1);mode[uid]='Capture';local got,old=capt('capture/old','PEBBLEFIN','Small',trip[uid]);check(got);eq(old.MassKg,1.5)
mode[uid]='Docked';local returned,r=s:Unload(uid,gen,'dock/old',trip[uid]);check(returned);eq(r.FishCount,1);eq(state().Specimens[old.SpecimenId].Location,'Stored');check(s:ApplyOwner(uid,cmd('old-tank','Exhibit',{SpecimenId=old.SpecimenId,TankId='TankStarterA'})).Ok)
local oldCoins=state().Coins;local oldXP=state().Aquarium.XP
-- Current trip: normal catch, second durable write whose acknowledgement lost.
trip[uid]=exp(2);mode[uid]='Capture';got,r=capt('capture/new1','DARTFIN','Standard',trip[uid]);check(got);local new1=r.SpecimenId
local accept,mass=s:CanSecureSpecimen(uid,gen,'GUPPY-01','BRISTLEBACK','Large',1,nil,trip[uid]);check(accept);eq(mass,5850)
db.After=true;got,r=capt('capture/new2','BRISTLEBACK','Large',trip[uid]);check(not got);eq(r,'SavePending');eq(state().PodCount,1);eq(state().PodMassKg,3)
-- Server death proof, not caller guessing. Resolve pending committed write
-- first, then exact trip escrow. Lost ack at crash cannot duplicate quote.
mode[uid]='Docked';local crashId=trip[uid]..':crash:1';crash[uid]=crashId
local wrong,why=s:PrepareCrashCargo(uid,gen,'fake-crash',trip[uid]);check(not wrong);eq(why,'InvalidCrashProof')
check(s:MarkCrashStarted(uid,gen,crashId,trip[uid]));local refused,rf=s:Release(uid,gen);check(not refused);eq(rf,'CrashSettlementPending');local frozen=s:ApplyOwner(uid,cmd('postdeath-buy','BuyTreat',{}));check(not frozen.Ok);eq(frozen.Reason,'CrashSettlementPending');local preflight,pf=s:CanSecureSpecimen(uid,gen,'GUPPY-01','PEBBLEFIN','Small',1,nil,trip[uid]);check(not preflight);eq(pf,'CrashSettlementPending')
check(s:Checkpoint(uid));eq(state().PodCount,2);local pending=s:GetCaptureReceipt(uid,'capture/new2');check(pending~=nil);local new2=pending.SpecimenId
db.After=true;local prepared,pr=s:PrepareCrashCargo(uid,gen,crashId,trip[uid]);check(not prepared);eq(pr,'SavePending');eq(s:GetCaptureReceipt(uid,'capture/new1'),nil)
local reject,reason=capt('capture/new1','DARTFIN','Standard',trip[uid]);check(not reject);eq(reason,'ExpeditionFinalized')
prepared,pr=s:PrepareCrashCargo(uid,gen,crashId,trip[uid]);check(prepared,tostring(pr));eq(pr.Count,2);eq(pr.MassKg,8.85);eq(pr.Cost,math.ceil(oldCoins/10));eq(pr.CoinsAwarded,0)
local crashed=state();eq(crashed.PodCount,0);eq(crashed.CrashRecovery.Count,2);eq(crashed.CrashRecovery.SpecimenCount,2);eq(crashed.CrashRecovery.Cost,pr.Cost);eq(crashed.Coins,oldCoins);eq(crashed.Aquarium.XP,oldXP);eq(crashed.Specimens[new1].Location,'CrashEscrow');eq(crashed.Specimens[new2].Location,'CrashEscrow');eq(crashed.Specimens[old.SpecimenId].Location,'Exhibited')
check(s:GetCaptureReceipt(uid,'capture/new2')==nil);reject,reason=s:Unload(uid,gen,'late-dock',trip[uid]);check(not reject);eq(reason,'CrashRecoveryRequired')
local cheat=s:ApplyOwner(uid,cmd('cheat','Sell',{SpecimenId=new1,Confirm=true}));check(not cheat.Ok);eq(cheat.Reason,'CrashRecoveryRequired')
-- Another uid cannot mutate escrow or receive private DTO.
local join,other=s:Admit(501);check(join);local steal=s:ApplyOwner(501,{Generation=other.Generation,Sequence=1,RequestId='steal',Action='ResolveCrash',Payload={EscrowId=crashId,Choice='Recover'}});check(not steal.Ok);eq(s:GetPublicPlot(a.PlotId).CrashRecovery,nil)
-- Rejoin new server, retain exact quote, no new voyage or automatic debit.
check(s:Release(uid,gen));s,st=setup('two');local re,ad=s:Admit(uid);check(re);gen=ad.Generation;eq(state().CrashRecovery.Cost,pr.Cost);eq(state().Coins,oldCoins)
local pay=cmd('recover-crash','ResolveCrash',{EscrowId=crashId,Choice='Recover'});db.After=true;local ack=s:ApplyOwner(uid,pay);check(not ack.Ok);eq(ack.Reason,'SavePending');eq(state().Coins,oldCoins)
ack=s:ApplyOwner(uid,pay);check(ack.Ok);eq(ack.Result.Count,2);eq(ack.Result.CoinsSpent,pr.Cost);eq(ack.Result.MassKg,8.85);eq(state().Coins,oldCoins-pr.Cost);eq(state().CrashRecovery,nil);eq(state().Specimens[new1].Location,'Stored');eq(state().Specimens[new2].Location,'Stored');eq(state().Specimens[old.SpecimenId].Location,'Exhibited')
local duplicate=s:ApplyOwner(uid,pay);check(duplicate.Ok);check(duplicate.Replayed);eq(duplicate.State.Coins,oldCoins-pr.Cost)
reject,reason=capt('capture/new2','BRISTLEBACK','Large',trip[uid]);check(not reject);eq(reason,'ExpeditionFinalized');eq(s:GetCaptureReceipt(uid,'capture/new2'),nil)
-- A crash with no cargo has no fee or modal and still finalizes empty trip.
trip[uid]=exp(3);crash[uid]=trip[uid]..':crash:2';prepared,pr=s:PrepareCrashCargo(uid,gen,crash[uid],trip[uid]);check(prepared);eq(pr.Count,0);eq(pr.Cost,0);check(pr.Empty and pr.Resolved);eq(state().CrashRecovery,nil)
-- Decline removes only exact current trip catch, no award/reward/debit.
trip[uid]=exp(4);mode[uid]='Capture';got,r=capt('capture/left','DARTFIN','Small',trip[uid]);check(got);local lostId=r.SpecimenId;mode[uid]='Docked';crash[uid]=trip[uid]..':crash:3';check(s:PrepareCrashCargo(uid,gen,crash[uid],trip[uid]));local coins=state().Coins;local left=s:ApplyOwner(uid,cmd('leave-crash','ResolveCrash',{EscrowId=crash[uid],Choice='Leave'}));check(left.Ok);eq(left.Result.Count,1);eq(left.Result.CoinsSpent,0);eq(left.Result.LostIds[1],lostId);eq(state().Specimens[lostId],nil);eq(state().Coins,coins);eq(state().Specimens[new1].Location,'Stored')
-- An uncommitted failed capture isn't resurrected by crash settlement; its
-- world was never durable and the tombstone rejects any late reapplication.
trip[uid]=exp(5);mode[uid]='Capture';db.Before=true;got,r=capt('capture/not-committed','PEBBLEFIN','Large',trip[uid]);check(not got);eq(r,'SavePending');mode[uid]='Docked';crash[uid]=trip[uid]..':crash:4';prepared,pr=s:PrepareCrashCargo(uid,gen,crash[uid],trip[uid]);check(prepared);eq(pr.Count,0);eq(s:GetCaptureReceipt(uid,'capture/not-committed'),nil);reject,reason=capt('capture/not-committed','PEBBLEFIN','Large',trip[uid]);check(not reject);eq(reason,'ExpeditionFinalized')
-- Retrieval already completed before ordinary phase exit but the first
-- persistence coroutine starts after docking; only exact trusted immutable
-- proof can close it, not another receipt nor the ordinary proof at death.
trip[uid]=exp(6);mode[uid]='Docked';retrieved[uid]={Generation=gen,FrameId='GUPPY-01',ReceiptId='retrieved/exact',ExpeditionId=trip[uid]}
reject,reason=capt('retrieved/forged','DARTFIN','Small',trip[uid]);check(not reject);eq(reason,'InvalidServerContext')
got,r=capt('retrieved/exact','DARTFIN','Small',trip[uid]);check(got);local normalId=r.SpecimenId;check(s:Unload(uid,gen,'dock/retrieved',trip[uid]));eq(state().Specimens[normalId].Location,'Stored');check(not capt('retrieved/exact','DARTFIN','Small',trip[uid]))
trip[uid]=exp(7);retrieved[uid]={Generation=gen,FrameId='GUPPY-01',ReceiptId='retrieved/death',ExpeditionId=trip[uid]};crash[uid]=trip[uid]..':crash:5';check(s:MarkCrashStarted(uid,gen,crash[uid],trip[uid]));reject,reason=capt('retrieved/death','PEBBLEFIN','Small',trip[uid]);check(not reject);eq(reason,'InvalidServerContext');prepared,pr=s:PrepareCrashCargo(uid,gen,crash[uid],trip[uid]);check(prepared);eq(pr.Count,0)
-- Game kg independently prevents overfilled slots, supports mixed schools,
-- installed PodRack weight upgrade, legacy overmass preserved safely.
local p=P.New(700,now);p.Tier=3;p.ResearchStars=10;p.ActiveFrame='TORTOISE-03';p.OwnedFrames['TORTOISE-03']={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={},OwnedModules={}};assert(require('../src/aquarium/GearCatalog').GrantFrame(p,'TORTOISE-03'))
local e='mass-world:700:1:trip:1';got,r=R.SecureSpecimen(p,'BRISTLEBACK','Standard','TORTOISE-03',5,'Secure',now,'1/2/2',e);check(got);eq(r.MassKg,24.075);eq(P.PodCounts(p),1);local massGrams,_,fish=P.PodMassCounts(p);eq(massGrams,24075);eq(fish,5)
local too,why=R.CanSecureSpecimen(p,'BRISTLEBACK','Large','TORTOISE-03',3,'0/0/3',e);check(not too);eq(why.Reason,'CargoWeightFull');eq(why.CapacityKg,36)
p.OwnedFrames['TORTOISE-03'].Modules.PodRack=1;p.OwnedFrames['TORTOISE-03'].OwnedModules.PodRack=1;check(R.CanSecureSpecimen(p,'BRISTLEBACK','Large','TORTOISE-03',2,'0/0/2',e));eq(P.PodMassCapacity(p),41500)
check(P.Validate(p,700));local copy=P.Copy(p);copy.Specimens[r.SpecimenId].MassGrams=nil;copy.FinalizedExpeditions=nil;local migrated=P.Reconcile(copy,700,now);check(migrated~=nil);eq(migrated.Specimens[r.SpecimenId].MassGrams,24075)
-- Empty wallet quote is minimum one; cannot recover for free, leave works.
local poor=P.New(800,now);poor.Coins=0;local pe='poor-world:800:1:trip:1';check(R.SecureSpecimen(poor,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',now,nil,pe));local esc,er=R.PrepareCrashCargo(poor,'zero-wallet',pe,now);check(esc);eq(er.Cost,1);local no,w=R.ResolveCrash(poor,'zero-wallet','Recover',now);check(not no);eq(w,'InsufficientCoins');check(R.ResolveCrash(poor,'zero-wallet','Leave',now));eq(poor.Coins,0);check(P.Validate(poor,800))
-- Real giant progression must not be permanently completed by a lost pod.
local boss=P.New(801,now);boss.Coins=4500;boss.Tier=4;boss.ResearchStars=16;boss.Milestones.DeepGrottoSurvey=true;boss.ActiveFrame='KRAKEN-04';boss.OwnedFrames['KRAKEN-04']={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={HullReinforcement=1,PressureSeal=1},OwnedModules={HullReinforcement=1,PressureSeal=1}};assert(require('../src/aquarium/GearCatalog').GrantFrame(boss,'KRAKEN-04'))
for _,id in ipairs({'PEBBLEFIN','DARTFIN','BRISTLEBACK','NEEDLEFIN','ANCHORJAW'})do boss.FishIndex[id]={FirstAt=now,BestSize='Standard',Count=1}end
local giantTrip='giant-world:801:1:trip:1';check(R.CanStartMiremaw(boss));local giantOK,g=R.SecureSpecimen(boss,'MIREMAW','Large','KRAKEN-04',1,'Secure',now,nil,giantTrip);check(giantOK);eq(g.MassKg,312);check(not boss.Aquarium.Rooms.ApexHall);check(not boss.Milestones.Miremaw);check(not R.CanStartMiremaw(boss))
check(R.PrepareCrashCargo(boss,'giant-crash1',giantTrip,now));check(R.ResolveCrash(boss,'giant-crash1','Leave',now));check(R.CanStartMiremaw(boss));eq(boss.Specimens[g.SpecimenId],nil);eq(boss.Coins,4500);eq(boss.Trophies.MiremawKeeper,nil);eq(boss.ResearchStars,16)
giantTrip='giant-world:801:1:trip:2';giantOK,g=R.SecureSpecimen(boss,'MIREMAW','Standard','KRAKEN-04',1,'Secure',now,nil,giantTrip);check(giantOK);check(R.PrepareCrashCargo(boss,'giant-crash2',giantTrip,now));local recovery,receipt=R.ResolveCrash(boss,'giant-crash2','Recover',now);check(recovery);eq(receipt.CoinsSpent,450);eq(receipt.CoinsAwarded,600);eq(boss.Coins,4650);check(boss.Milestones.Miremaw);eq(boss.ResearchStars,19);check(boss.Aquarium.Rooms.ApexHall);check(boss.Trophies.MiremawKeeper);check(not R.CanStartMiremaw(boss));check(P.Validate(boss,801));local retry,rr=R.ResolveCrash(boss,'giant-crash2','Recover',now);check(not retry);eq(rr,'NoCrashRecovery');eq(boss.Coins,4650)
print('Authoritative cargo mass and crash escrow: '..n..' assertions passed')
