--!nonstrict
-- Real ProfileStore/AquariumService lease and receipt flow. In-memory
-- DataStore only; reads cannot award progression, spend Coins or write.
local P=require('../src/aquarium/AquariumProfile')
local C=require('../src/aquarium/AquariumCatalog')
local R=require('../src/aquarium/AquariumRules')
local A=require('../src/aquarium/AquariumService')
local S=require('../src/aquarium/ProfileStore')
local Creature=require('../src/subcapture/CreatureCatalog')
local checks=0
local function check(x,m)checks+=1;assert(x,m or 'check '..checks)end
local function eq(a,b,m)check(a==b,(m or '')..' expected '..tostring(b)..' got '..tostring(a))end
local function equal(a,b)
 if type(a)~=type(b)then return false end;if type(a)~='table'then return a==b end
 for k,v in pairs(a)do if not equal(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true
end
local ordinary={};for _,id in ipairs(Creature.Order)do ordinary[id]=true end
local serial=0;local now=1700000000;local db={Rows={},Reads=0,Calls=0,Writes=0}
function db:GetAsync(key)self.Reads+=1;return P.Copy(self.Rows[key])end
function db:UpdateAsync(key,mutate)
 self.Calls+=1;if self.Before then self.Before=false;error('before-write outage')end
 local value=mutate(P.Copy(self.Rows[key]));if not value then return nil end
 self.Rows[key]=P.Copy(value);self.Writes+=1
 if self.After then self.After=false;error('write committed, acknowledgement lost')end
 return P.Copy(value)
end
local mode,trip,crash={}, {},{}
local function setup(job)
 local st=S.new({StoreName=S.StoreName,Backend=db,Clock=function()return now end,Token=function()serial+=1;return 'bait-lease-'..serial end,JobId=job,LegacyReader=function()return true,{Version=1,Status='Complete'}end})
 local service=A.new({Store=st,Clock=function()return now end,AuthorizeOwner=function(uid)return mode[uid]=='Docked'end,IsDocked=function(uid)return mode[uid]=='Docked'end,
  CanCapture=function(uid,_,_,id)return mode[uid]=='Capture'and trip[uid]==id end,VerifyExpedition=function(uid,_,id)return trip[uid]==id end,
  VerifyCrash=function(uid,_,id,receipt)return trip[uid]==id and crash[uid]==receipt end})
 return service,st
end
local a,st=setup('bait-one');local uid=661;local ok,ad=a:Admit(uid);check(ok);local gen=ad.Generation
local function recipes(want)
 local writes,calls,reads=db.Writes,db.Calls,db.Reads;local state=st:Get(uid);local before=P.Copy(db.Rows['User_'..uid])
 local proof=a:GetBaitUnlocks(uid,gen);check(type(proof)=='table');check(equal(proof.Recipes,want),'wrong recipe evidence');eq(proof.Revision,state.Revision)
 for key,value in pairs(proof.Recipes)do check(ordinary[key]and value==true,'only canonical ordinary recipes')end
 eq(proof.Coins,nil);eq(proof.Specimens,nil);eq(proof.Quests,nil);eq(proof.Recipes.MIREMAW,nil)
 eq(db.Writes,writes);eq(db.Calls,calls);eq(db.Reads,reads);check(equal(st:Get(uid),state));check(equal(db.Rows['User_'..uid],before))
 return proof
end
local starter={PEBBLEFIN=true};local dart={PEBBLEFIN=true,DARTFIN=true};local both={PEBBLEFIN=true,DARTFIN=true,BRISTLEBACK=true}
recipes(starter);eq(a:GetBaitUnlocks(uid,gen+1),nil);eq(a:GetBaitUnlocks(uid,'1'),nil);eq(a:GetBaitUnlocks(900,gen),nil)
-- Returned map and envelope are detached, not mutable authority.
local detached=recipes(starter);detached.Recipes.PEBBLEFIN=nil;detached.Recipes.MIREMAW=true;detached.Recipes.DARTFIN=true;detached.Revision=1e12;recipes(starter)
local joins={};for id=662,666 do local admitted,slot=a:Admit(id);check(admitted);joins[id]=slot.Generation;check(equal(a:GetBaitUnlocks(id,slot.Generation).Recipes,starter))end
check(not a:Admit(667));eq(a:GetBaitUnlocks(667,1),nil)
local function setTrip(index)
 trip[uid]='bait-world:'..uid..':'..gen..':trip:'..index;mode[uid]='Capture';return trip[uid]
end
local function secure(receipt,sp,size)
 return a:SecureSpecimen(uid,gen,receipt,sp,size or 'Standard','GUPPY-01',1,'Secure',nil,trip[uid])
end
local function owner(receipt,action,payload)
 return {Generation=gen,Sequence=a:GetOwnerState(uid).NextSequence,RequestId=receipt,Action=action,Payload=payload or {}}
end
local function die(index)
 mode[uid]='Docked';crash[uid]=trip[uid]..':crash:'..index;check(a:MarkCrashStarted(uid,gen,crash[uid],trip[uid]));local saved,r=a:PrepareCrashCargo(uid,gen,crash[uid],trip[uid]);check(saved);return r
end
-- Actual secured pod and discovery are durable, but not banked.
setTrip(1);local caught,r=secure('bait-capture/dart','DARTFIN');check(caught);local dartId=r.SpecimenId
local raw=st:Get(uid);check(raw.FishIndex.DARTFIN~=nil);eq(raw.Specimens[dartId].Location,'Pod');eq(raw.Quests.Achievements.Counters.BankedSpecies_DARTFIN,nil);recipes(starter)
-- Lost normal-unload response: never grant from an unconfirmed cached
-- profile even when persistence already committed. Retry loads exact receipt.
mode[uid]='Docked';db.After=true;local bank,why=a:Unload(uid,gen,'bait-dock/dart',trip[uid]);check(not bank);eq(why,'SavePending')
eq(db.Rows['User_'..uid].Data.Quests.Achievements.Counters.BankedSpecies_DARTFIN,1);recipes(starter)
bank,r=a:Unload(uid,gen,'bait-dock/dart',trip[uid]);check(bank);eq(r.FishCount,1);recipes(dart)
local before=st:Get(uid);local writes=db.Writes;check(a:Unload(uid,gen,'bait-dock/dart',trip[uid]));eq(db.Writes,writes);check(equal(st:Get(uid),before));recipes(dart)
-- Actual sale preserves lifetime bank evidence even without display.
local sold=a:ApplyOwner(uid,owner('bait-sell/dart','Sell',{SpecimenId=dartId,Confirm=true}));check(sold.Ok);eq(sold.Result.CoinsAwarded,C.Species.DARTFIN.Coins);eq(st:Get(uid).Specimens[dartId],nil);eq(st:Get(uid).FirstExhibits.DARTFIN,nil);recipes(dart)
-- Crash escrow is not banked. Leave deletes only actual current cargo and
-- must not unlock despite permanent discovery/count history.
setTrip(2);caught,r=secure('bait-capture/bristle-lost','BRISTLEBACK');check(caught);local lost=r.SpecimenId;recipes(dart)
local escrow=die(1);eq(escrow.Count,1);eq(st:Get(uid).Specimens[lost].Location,'CrashEscrow');recipes(dart)
local left=a:ApplyOwner(uid,owner('bait-crash/leave','ResolveCrash',{EscrowId=crash[uid],Choice='Leave'}));check(left.Ok);eq(left.Result.CoinsSpent,0);eq(st:Get(uid).Specimens[lost],nil);recipes(dart)
-- Re-capture and paid recovery. A before-write error cannot unlock; an
-- after-write error cannot unlock until exact durable receipt reconciliation.
setTrip(3);caught,r=secure('bait-capture/bristle-return','BRISTLEBACK');check(caught);local recovered=r.SpecimenId;escrow=die(2);recipes(dart)
local fee=escrow.Cost;local wallet=st:Get(uid).Coins;local pay=owner('bait-crash/recover','ResolveCrash',{EscrowId=crash[uid],Choice='Recover'})
db.Before=true;local ack=a:ApplyOwner(uid,pay);check(not ack.Ok);eq(ack.Reason,'SavePending');eq(st:Get(uid).Coins,wallet);recipes(dart)
db.After=true;ack=a:ApplyOwner(uid,pay);check(not ack.Ok);eq(ack.Reason,'SavePending');recipes(dart)
ack=a:ApplyOwner(uid,pay);check(ack.Ok);eq(ack.Result.CoinsSpent,fee);eq(st:Get(uid).Coins,wallet-fee);eq(st:Get(uid).Specimens[recovered].Location,'Stored');recipes(both)
local successWrites=db.Writes;ack=a:ApplyOwner(uid,pay);check(ack.Ok and ack.Replayed);eq(db.Writes,successWrites);eq(st:Get(uid).Coins,wallet-fee);eq(st:Get(uid).Quests.Achievements.Counters.BankedSpecies_BRISTLEBACK,1)
sold=a:ApplyOwner(uid,owner('bait-sell/bristle','Sell',{SpecimenId=recovered,Confirm=true}));check(sold.Ok);recipes(both)
-- Other five accepted users never inherit ownership/evidence.
for id,g in pairs(joins)do check(equal(a:GetBaitUnlocks(id,g).Recipes,starter));check(a:Release(id,g))end
-- Across day/week/month boundaries, account release/renewal/rejoin, the
-- lifetime bank proof survives; reads cannot renew a stale profile lease.
local staleGen=gen;check(a:Release(uid,gen));eq(a:GetBaitUnlocks(uid,gen),nil);now+=40*86400
ok,ad=a:Admit(uid);check(ok);gen=ad.Generation;check(gen~=staleGen);eq(a:GetBaitUnlocks(uid,staleGen),nil);recipes(both)
eq(st:Get(uid).Quests.Daily.Counters.BankedSpecies_DARTFIN,nil);eq(st:Get(uid).Quests.Weekly.Counters.BankedSpecies_BRISTLEBACK,nil);eq(st:Get(uid).Quests.Monthly.Counters.BankedFish,nil)
now+=121;before=db.Writes;eq(a:GetBaitUnlocks(uid,gen),nil);eq(db.Writes,before);ok,ad=a:Admit(uid);check(ok);eq(ad.Generation,gen);recipes(both)
check(a:Release(uid,gen));a,st=setup('bait-two');ok,ad=a:Admit(uid);check(ok);gen=ad.Generation;recipes(both)
-- No remote owner action can grant a server proof or bypass persistence.
local forged=a:ApplyOwner(uid,owner('bait-forge','GetBaitUnlocks',{SpeciesId='GLOWGILL'}));check(not forged.Ok);recipes(both)

-- Valid pre-counter profile fixture: actual stored, actual displayed,
-- first-exhibit history and misleading index/day counters are distinct.
local legacyUid=680;local legacy=P.New(legacyUid,now,{Version=1,Status='Complete'})
local function legacyFish(p,id,sp,location,tank)
 local row={Id=id,SpeciesId=sp,SizeClass='Standard',Count=1,Quality='Secure',Location=location,MassGrams=C.SpecimenMassGrams(sp,'Standard',1),CapturedAt=now,TankId=tank}
 p.Specimens[id]=row;p.FishIndex[sp]={FirstAt=now,BestSize='Standard',Count=1};if tank then p.Aquarium.Tanks[tank].SpecimenId=id end
end
legacyFish(legacy,'Specimen_680_1','DARTFIN','Stored')
legacyFish(legacy,'Specimen_680_2','BRISTLEBACK','Exhibited','TankStarterA')
legacyFish(legacy,'Specimen_680_3','MIREMAW','Stored')
legacyFish(legacy,'Specimen_680_4','ANCHORJAW','Pod')
legacy.NextSpecimen=5;legacy.SpecimenHighWater=4;legacy.FirstExhibits.NEEDLEFIN=true;legacy.FirstExhibits.MIREMAW=true
legacy.FishIndex.GLOWGILL={FirstAt=now,BestSize='Large',Count=600};legacy.Quests.Daily.Counters.BankedSpecies_GLOWGILL=5;legacy.Quests.Achievements.Counters.Captures=600
legacy.Quests.Achievements.Counters.BankedSpecies_MIREMAW=1;legacy.Quests.Achievements.Counters.BankedSpecies_UNKNOWN=1
check(P.Validate(legacy,legacyUid));db.Rows['User_'..legacyUid]={Data=legacy};ok,ad=a:Admit(legacyUid);check(ok);local lg=ad.Generation
local expected={PEBBLEFIN=true,DARTFIN=true,BRISTLEBACK=true,NEEDLEFIN=true};check(equal(a:GetBaitUnlocks(legacyUid,lg).Recipes,expected))
-- Preserve legacy proof only on the already-authorized real sale. An
-- unsuccessful rare sale does not modify the receipt or evidence; the
-- successful old stored sale retains lifetime proof, never recurring XP.
mode[legacyUid]='Docked';local legacyBefore=st:Get(legacyUid)
local function legacySell(request,specimen,confirm)
 return a:ApplyOwner(legacyUid,{Generation=lg,Sequence=a:GetOwnerState(legacyUid).NextSequence,RequestId=request,Action='Sell',Payload={SpecimenId=specimen,Confirm=confirm}})
end
local rejected=legacySell('legacy-refuse','Specimen_680_2',false);check(not rejected.Ok);eq(rejected.Reason,'ConfirmRareSale');check(equal(st:Get(legacyUid),legacyBefore))
local writesBefore=db.Writes;local sale=legacySell('legacy-store-sale','Specimen_680_1',true);check(sale.Ok);eq(db.Writes,writesBefore+1)
local afterSale=st:Get(legacyUid);eq(afterSale.Coins,legacyBefore.Coins+C.Species.DARTFIN.Coins);eq(afterSale.Aquarium.XP,legacyBefore.Aquarium.XP);eq(afterSale.ResearchStars,legacyBefore.ResearchStars);eq(afterSale.FirstExhibits.DARTFIN,nil);eq(afterSale.Specimens.Specimen_680_1,nil);eq(afterSale.Quests.Achievements.Counters.BankedSpecies_DARTFIN,1)
for _,kind in ipairs({'Daily','Weekly','Monthly'})do eq(afterSale.Quests[kind].Counters.BankedSpecies_DARTFIN,legacyBefore.Quests[kind].Counters.BankedSpecies_DARTFIN);eq(afterSale.Quests[kind].Counters.BankedFish,legacyBefore.Quests[kind].Counters.BankedFish)end
check(equal(a:GetBaitUnlocks(legacyUid,lg).Recipes,expected))
sale=legacySell('legacy-display-sale','Specimen_680_2',true);check(sale.Ok);afterSale=st:Get(legacyUid);eq(afterSale.Quests.Achievements.Counters.BankedSpecies_BRISTLEBACK,1);eq(afterSale.FirstExhibits.BRISTLEBACK,nil);check(equal(a:GetBaitUnlocks(legacyUid,lg).Recipes,expected))
local oldLg=lg;check(a:Release(legacyUid,lg));now+=40*86400;ok,ad=a:Admit(legacyUid);check(ok);lg=ad.Generation;check(lg~=oldLg);eq(a:GetBaitUnlocks(legacyUid,oldLg),nil);check(equal(a:GetBaitUnlocks(legacyUid,lg).Recipes,expected));eq(st:Get(legacyUid).Specimens.Specimen_680_1,nil);eq(st:Get(legacyUid).Specimens.Specimen_680_2,nil);eq(st:Get(legacyUid).Quests.Achievements.Counters.BankedSpecies_DARTFIN,1);eq(st:Get(legacyUid).Quests.Daily.Counters.BankedSpecies_DARTFIN,nil)

-- Maximum collection: cache exactly one bounded derivation per confirmed
-- revision, returning detached 6-key data without full profile/owner view.
local bigUid=681;local large=P.New(bigUid,now,{Version=1,Status='Complete'})
for i=1,C.SpecimenCap do legacyFish(large,'Specimen_681_'..i,if i==C.SpecimenCap then 'GLOWGILL'else 'PEBBLEFIN','Stored')end
large.NextSpecimen=C.SpecimenCap+1;large.SpecimenHighWater=C.SpecimenCap;large.FishIndex.PEBBLEFIN.Count=C.SpecimenCap-1;check(P.Validate(large,bigUid));db.Rows['User_'..bigUid]={Data=large};ok,ad=a:Admit(bigUid);check(ok);local bg=ad.Generation
local original=R.BaitUnlocks;local derivations=0;R.BaitUnlocks=function(p)derivations+=1;return original(p)end
local originalGet,originalView=st.Get,st.View;st.Get=function()error('unexpected full profile clone')end;st.View=function()error('unexpected owner projection')end
local maxExpected={PEBBLEFIN=true,GLOWGILL=true};local callBefore,writeBefore,readBefore=db.Calls,db.Writes,db.Reads
local first=a:GetBaitUnlocks(bigUid,bg);check(equal(first.Recipes,maxExpected));first.Recipes.GLOWGILL=false
for _=1,2500 do local proof=a:GetBaitUnlocks(bigUid,bg);check(equal(proof.Recipes,maxExpected));eq(proof.Revision,first.Revision)end
eq(derivations,1);eq(db.Calls,callBefore);eq(db.Writes,writeBefore);eq(db.Reads,readBefore)
st.Get,st.View=originalGet,originalView;check(a:Checkpoint(bigUid));local second=a:GetBaitUnlocks(bigUid,bg);eq(derivations,2);check(second.Revision>first.Revision);check(equal(second.Recipes,maxExpected))
R.BaitUnlocks=original
print('V12 durable reusable bait evidence: '..checks..' checks; '..db.Writes..' actual fixture writes (none from unlock reads)')
