-- S4/S8: actual profile store/reconciliation and owner action replay with
-- an in-memory backend. Corrupt envelopes are preserved for recovery.
local C=require('../src/aquarium/AquariumCatalog')
local P=require('../src/aquarium/AquariumProfile')
local R=require('../src/aquarium/AquariumRules')
local S=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local checks=0;local function ck(v,m)checks+=1;assert(v,m or tostring(checks))end
local function eq(a,b,m)ck(a==b,(m or '')..': '..tostring(a)..' vs '..tostring(b))end
local function same(a,b)
 if type(a)~=type(b)then return false end
 if type(a)~='table'then return a==b or (type(a)=='number'and a~=a and b~=b)end
 for k,v in pairs(a)do if not same(v,b[k])then return false end end
 for k in pairs(b)do if a[k]==nil then return false end end;return true
end
local now=1800000000;local uid=41;local key='User_'..uid;local token=0
local db={Rows={},Writes=0}
function db:GetAsync(k)return P.Copy(self.Rows[k])end
function db:UpdateAsync(k,fn)local v=fn(P.Copy(self.Rows[k]));if v==nil then return nil end;self.Rows[k]=P.Copy(v);self.Writes+=1;return P.Copy(v)end
local function setup()
 local store=S.new({StoreName=S.StoreName,Backend=db,Clock=function()return now end,Token=function()token+=1;return 'audit-profile-'..token end,LegacyReader=function()return true,{Version=1,Status='Complete'}end})
 local service=A.new({Store=store,Clock=function()return now end,AuthorizeOwner=function()return true end,IsDocked=function()return true end,CanCapture=function()return true end})
 return service,store
end
local service,store=setup();local ok,ad=service:Admit(uid);ck(ok);local gen=ad.Generation
local function txn(k,fn)local success,v=store:Transact(uid,k,k,fn);ck(success,tostring(v));return v end
local capture1=txn('server:fish1',function(p,t)return R.SecureSpecimen(p,'PEBBLEFIN','Standard','GUPPY-01',1,'Perfect',t)end)
eq(capture1.SpecimenId,'Specimen_41_1');txn('server:unload1',function(p,t)return R.Unload(p,t)end)
local function owner(id,action,payload)
 local cmd={Generation=gen,Sequence=store:Get(uid).NextSequence,RequestId=id,Action=action,Payload=payload};local v=service:ApplyOwner(uid,cmd);ck(v.Ok,tostring(v.Reason));return v,cmd
end
owner('exhibit-first','Exhibit',{SpecimenId=capture1.SpecimenId,TankId='TankStarterA'})
local capture2=txn('server:fish2',function(p,t)return R.SecureSpecimen(p,'PEBBLEFIN','Small','GUPPY-01',1,'Secure',t)end)
eq(capture2.SpecimenId,'Specimen_41_2');txn('server:unload2',function(p,t)return R.Unload(p,t)end)
owner('sell-second','Sell',{SpecimenId=capture2.SpecimenId,Confirm=true})
-- Imported historical counter has legitimate holes, then a higher fish is
-- actually captured/banked/sold using production durable transaction rules.
local high=txn('server:high-fish',function(p,t)p.NextSpecimen=9;return R.SecureSpecimen(p,'PEBBLEFIN','Small','GUPPY-01',1,'Secure',t)end)
eq(high.SpecimenId,'Specimen_41_9');txn('server:unload-high',function(p,t)return R.Unload(p,t)end)
local sold,cmd=owner('sell-high','Sell',{SpecimenId=high.SpecimenId,Confirm=true});eq(sold.Result.SpecimenId,high.SpecimenId)
local raw=store:Get(uid);eq(raw.NextSpecimen,10);eq(raw.Specimens[capture1.SpecimenId].Location,'Exhibited');eq(raw.Specimens[high.SpecimenId],nil)
-- Independent durable high-water persists even after the exact sold
-- history ages out of the bounded receipt ring. Legacy migration uses only
-- surviving evidence and a valid current counter; it never invents IDs.
eq(raw.SpecimenHighWater,9)
local legacy=P.Copy(raw);legacy.SpecimenHighWater=nil;local migrated=P.Reconcile(legacy,uid,now)
ck(migrated);eq(migrated.SpecimenHighWater,9);eq(migrated.NextSpecimen,10);ck(legacy.SpecimenHighWater==nil)
local oldHistory=P.Copy(raw)
for i=1,P.MaxReceipts+1 do oldHistory.Revision+=1;P.Remember(oldHistory,'server:evict-'..i,'retained/'..i,{Revision=oldHistory.Revision})end
ck(P.Validate(oldHistory,uid));eq(P.HighestKnownSpecimenSerial(oldHistory),1);eq(oldHistory.SpecimenHighWater,9)
oldHistory.NextSpecimen=2;local repairedEvicted=P.Reconcile(oldHistory,uid,now);ck(repairedEvicted);eq(repairedEvicted.NextSpecimen,10);eq(repairedEvicted.SpecimenHighWater,9);eq(oldHistory.NextSpecimen,2)
local confirmedNext=R.SecureSpecimen(repairedEvicted,'PEBBLEFIN','Small','GUPPY-01',1,'Secure',now);ck(confirmedNext);eq(repairedEvicted.SpecimenHighWater,10);eq(repairedEvicted.NextSpecimen,11)
local low=P.Copy(raw);low.SpecimenHighWater=2;ck(not P.Validate(low,uid));local promoted=P.Reconcile(low,uid,now);eq(promoted.SpecimenHighWater,9);eq(promoted.NextSpecimen,10)
local writes=db.Writes;local repeatSale=service:ApplyOwner(uid,cmd);ck(repeatSale.Ok and repeatSale.Replayed);eq(db.Writes,writes);eq(repeatSale.Result.CoinsAwarded,sold.Result.CoinsAwarded)
-- Direct malformed profile cannot overwrite occupied exhibit or re-use an
-- earlier sold/hole identity even when another internal caller is buggy.
local bad=P.Copy(raw);bad.NextSpecimen=1;local before=P.Copy(bad);local accepted,why=R.SecureSpecimen(bad,'PEBBLEFIN','Small','GUPPY-01',1,'Secure',now)
ck(not accepted);eq(why,'SpecimenIdCollision');ck(same(bad,before),'no collateral mutation before reject')
local valid,reason=P.Validate(bad,uid);ck(not valid);eq(reason,'SpecimenCounterRegression')
local restored=P.Reconcile(bad,uid,now);ck(restored);eq(restored.NextSpecimen,10);ck(same(bad,before),'repair detached only')
local hole=P.Copy(raw);hole.NextSpecimen=2;before=P.Copy(hole);accepted,why=R.SecureSpecimen(hole,'PEBBLEFIN','Small','GUPPY-01',1,'Secure',now);ck(not accepted);eq(why,'SpecimenCounterRegression');ck(same(hole,before))
local exhausted=P.Copy(raw);exhausted.NextSpecimen=1e12;before=P.Copy(exhausted);accepted,why=R.SecureSpecimen(exhausted,'PEBBLEFIN','Small','GUPPY-01',1,'Secure',now);ck(not accepted);eq(why,'SpecimenCounterExhausted');ck(same(exhausted,before))
-- Actual restore/admit persists the safe repair before new captures; earlier
-- exhibit and sold history survive, no starter grant/double sale.
ck(service:Release(uid,gen));db.Rows[key].Data.NextSpecimen=1;local corruptOriginal=P.Copy(db.Rows[key].Data)
service,store=setup();ok,ad=service:Admit(uid);ck(ok,tostring(ad));gen=ad.Generation;local repaired=store:Get(uid);eq(repaired.NextSpecimen,10);eq(repaired.Coins,corruptOriginal.Coins);ck(same(repaired.Specimens,corruptOriginal.Specimens));ck(same(repaired.Receipts,corruptOriginal.Receipts))
local nextFish=txn('server:next-safe',function(p,t)return R.SecureSpecimen(p,'PEBBLEFIN','Small','GUPPY-01',1,'Secure',t)end)
eq(nextFish.SpecimenId,'Specimen_41_10');eq(store:Get(uid).Specimens[capture1.SpecimenId].Location,'Exhibited');eq(store:Get(uid).Specimens[high.SpecimenId],nil)
-- Receipt validation rejects each actual malformed shape/map/order without
-- erasing history. A compatible older Result lacking redundant Revision
-- is still accepted and copied (no destructive migration).
local base=store:Get(uid);base.Receipts={};base.ReceiptOrder={};base.Revision=20
P.Remember(base,'owner:1','old-good',{CoinsAwarded=1});base.Revision=21;P.Remember(base,'owner:2','new-good',{Revision=21,CoinsAwarded=2})
ck(P.Validate(base,uid));local old=P.Reconcile(base,uid,now);ck(old and same(old.Receipts,base.Receipts))
local mutations={
 function(p)p.Receipts['owner:1']=true end,
 function(p)p.Receipts['owner:1'].Fingerprint=false end,
 function(p)p.Receipts['owner:1'].Fingerprint='' end,
 function(p)p.Receipts['owner:1'].Fingerprint=string.rep('x',1201)end,
 function(p)p.Receipts['owner:1'].Revision=-1 end,
 function(p)p.Receipts['owner:1'].Revision=p.Revision+1 end,
 function(p)p.Receipts['owner:1'].Result=true end,
 function(p)p.Receipts['owner:1'].Result.Revision=9 end,
 function(p)p.Receipts['owner:1'].Result.CoinsAwarded=0/0 end,
 function(p)p.Receipts['owner:1'].Result.UnloadedIds={[1]='Specimen_41_1',[3]='Specimen_41_2'} end,
 function(p)p.Receipts['owner:1'].Result.SpecimenId=true end,
 function(p)p.Receipts['owner:1'].Result.Sequence=2 end,
 function(p)p.Receipts['owner:1'].Result.RequestId='mismatched-request' end,
 function(p)p.ReceiptOrder={'owner:1','owner:1'}end,
 function(p)p.ReceiptOrder={'owner:1'}end,
 function(p)p.ReceiptOrder={[1]='owner:1',[3]='owner:2'}end,
 function(p)p.ReceiptOrder.Extra='owner:2'end,
 function(p)p.ReceiptOrder={'owner:2','owner:1'}end,
 function(p)p.Receipts['owner:2']=nil end,
}
for i,mutate in ipairs(mutations)do local corrupt=P.Copy(base);mutate(corrupt);local original=P.Copy(corrupt);local value,err=P.Reconcile(corrupt,uid,now);eq(value,nil,'bad history case '..i);eq(err,'InvalidHistory');ck(same(corrupt,original),'not erased')end
-- Actual malformed DataStore profile must not acquire/write a replacement
-- or reach owner commands; valid replay still works after normal rejoin.
ck(service:Release(uid,gen));local invalidUid=77;local invalidKey='User_'..invalidUid;local malformed=P.New(invalidUid,now,{Version=1,Status='Complete'});malformed.Coins=932;malformed.Receipts['owner:1']=true;malformed.ReceiptOrder={'owner:1'};db.Rows[invalidKey]={Data=P.Copy(malformed)}
service,store=setup();writes=db.Writes;ok,why=service:Admit(invalidUid);ck(not ok);eq(why,'InvalidHistory');eq(db.Writes,writes);ck(same(db.Rows[invalidKey].Data,malformed),'corrupt saved record preserved for recovery');eq(service:GetOwnerState(invalidUid),nil)
local fresh=service:Admit(uid);ck(fresh);gen=service:GetAdmission(uid).Generation;local receipt,request=owner('preferences-ok','UpdatePreferences',{Key='MusicVolume',Value=.35});writes=db.Writes;local replay=service:ApplyOwner(uid,request);ck(replay.Ok and replay.Replayed);eq(db.Writes,writes);eq(receipt.Result.Revision,replay.Result.Revision);eq(replay.State.Preferences.MusicVolume,.35)
ck(P.Validate(store:Get(uid),uid));print('S4/S8 actual collision-proof specimen repair and durable malformed receipt/replay: '..checks..' checks')
