--!nonstrict
-- Actual own-token recovery after transient outage, exact durable crash/pod
-- receipt and concurrent server fencing. Memory backends only.
local P=require('../src/aquarium/AquariumProfile')
local S=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local M=require('../src/aquarium/GameplayMetrics')
local now=1700000000;local tokens=0;local db={Rows={},Writes=0};local allowed=true
function db:GetAsync(k)return P.Copy(self.Rows[k])end
function db:UpdateAsync(k,fn)
 if self.FailBefore then self.FailBefore=false;error('write unavailable')end
 local v=fn(P.Copy(self.Rows[k]));if not v then return nil end
 self.Rows[k]=P.Copy(v);self.Writes+=1;if self.FailAfter then self.FailAfter=false;error('lost ack')end;return P.Copy(v)
end
local checks=0;local function check(v,msg)checks+=1;assert(v,msg or 'check '..checks)end;local function eq(a,b)check(a==b,tostring(a)..' != '..tostring(b))end
local mode,exp,crashes={},{},{}
local function setup(job)
 local store=S.new({StoreName=S.StoreName,Backend=db,Clock=function()return now end,Token=function()tokens+=1;return 'lease-token-'..tokens end,LegacyReader=function()return true,{Version=1,Status='Complete'}end,CanWrite=function()return allowed end,JobId=job})
 local service=A.new({Store=store,Clock=function()return now end,AuthorizeOwner=function()return true end,CanCapture=function(uid,_,_,e)return mode[uid]=='Capture'and exp[uid]==e end,IsDocked=function(uid)return mode[uid]=='Docked'end,VerifyExpedition=function(uid,_,e)return exp[uid]==e end,VerifyCrash=function(uid,_,e,id)return crashes[uid]==id and exp[uid]==e end})
 return service,store
end
local a,s=setup('same-token');local uid=710;local ok,ad=a:Admit(uid);check(ok);local gen=ad.Generation;local key='User_'..uid
local old=P.Copy(db.Rows[key]);now+=121;check(not s:HasActiveLease(uid));check(a:GetOwnerState(uid)==nil)
-- No budget, no write. Recovery rate is bounded; only after recovery window.
local writes=db.Writes;allowed=false;local ready,why=a:Admit(uid);check(not ready);eq(why,'SavePending');eq(db.Writes,writes);allowed=true
ready,why=a:Admit(uid);check(not ready);eq(why,'SavePending');eq(db.Writes,writes);now+=3
ready,ad=a:Admit(uid);check(ready);eq(ad.Generation,gen);check(s:HasActiveLease(uid));eq(db.Rows[key].SessionLock.Token,old.SessionLock.Token);eq(db.Rows[key].Data.Revision,old.Data.Revision);eq(db.Rows[key].Data.Analytics.Visits,old.Data.Analytics.Visits);eq(db.Rows[key].Data.Coins,old.Data.Coins)
-- Captured durable prior fish initially banked, then new trip capture response
-- lost. Outage exceeds lease; actual crash intent survives, renew ack lost,
-- exact token CAS re-reads committed capture and settles exact escrow.
exp[uid]='lease-world:710:1:trip:1';mode[uid]='Capture';local caught,r=a:SecureSpecimen(uid,gen,'before-crash','PEBBLEFIN','Small','GUPPY-01',1,'Secure',nil,exp[uid]);check(caught);local bankedId=r.SpecimenId;mode[uid]='Docked';check(a:Unload(uid,gen,'dock-safe',exp[uid]));eq(a:GetOwnerState(uid).Specimens[bankedId].Location,'Stored')
exp[uid]='lease-world:710:1:trip:2';mode[uid]='Capture';db.FailAfter=true;caught,r=a:SecureSpecimen(uid,gen,'committed-lost-ack','DARTFIN','Large','GUPPY-01',1,'Secure',nil,exp[uid]);check(not caught);eq(r,'SavePending');eq(a:GetOwnerState(uid).PodCount,0)
local committed=db.Rows[key].Data.Receipts['server:committed-lost-ack'].Result.SpecimenId
mode[uid]='Docked';crashes[uid]='crash-with-outage';check(a:MarkCrashStarted(uid,gen,crashes[uid],exp[uid]));now+=121
local release,reason=a:Release(uid,gen);check(not release);eq(reason,'CrashSettlementPending');db.FailAfter=true
local prep,quote=a:PrepareCrashCargo(uid,gen,crashes[uid],exp[uid]);check(not prep);eq(quote,'SavePending');check(not s:HasActiveLease(uid));local renewedWrites=db.Writes
prep,quote=a:PrepareCrashCargo(uid,gen,crashes[uid],exp[uid]);check(not prep);eq(quote,'SavePending');eq(db.Writes,renewedWrites);now+=3
prep,quote=a:PrepareCrashCargo(uid,gen,crashes[uid],exp[uid]);check(prep,tostring(quote));eq(quote.Count,1);eq(quote.MassKg,3.9);eq(quote.Cost,15);eq(quote.EscrowedIds[1],committed);eq(a:GetOwnerState(uid).Coins,150);eq(a:GetOwnerState(uid).Specimens[bankedId].Location,'Stored');eq(a:GetOwnerState(uid).Specimens[committed].Location,'CrashEscrow');eq(a:GetCaptureReceipt(uid,'committed-lost-ack'),nil)
local command={Generation=gen,Sequence=a:GetOwnerState(uid).NextSequence,RequestId='recover-after-outage',Action='ResolveCrash',Payload={EscrowId=crashes[uid],Choice='Recover'}}
local done=a:ApplyOwner(uid,command);check(done.Ok);eq(done.Result.CoinsSpent,15);eq(done.State.Coins,135);eq(done.State.Specimens[committed].Location,'Stored');eq(done.State.Specimens[bankedId].Location,'Stored');check(a:ApplyOwner(uid,command).Replayed);eq(a:GetOwnerState(uid).Coins,135)
-- Competing server legitimately acquired the expired lock. Old server must
-- never renew, transact, or clear the new token, even if old slot still held.
local x=711;local oldService,oldStore=setup('old-token');local ready,oldAd=oldService:Admit(x);check(ready);local oldKey='User_'..x;local expiredToken=db.Rows[oldKey].SessionLock.Token;now+=121
local newService,newStore=setup('new-token');local took,newAd=newService:Admit(x);check(took);local newToken=db.Rows[oldKey].SessionLock.Token;check(newToken~=expiredToken);writes=db.Writes
local renewed,denied=oldStore:RenewOwnLease(x);check(not renewed);eq(denied,'LeaseLost');eq(db.Writes,writes);eq(db.Rows[oldKey].SessionLock.Token,newToken)
local rejoin,why=oldService:Admit(x);check(not rejoin);eq(why,'LeaseLost');local cp,cwhy=oldService:Checkpoint(x);check(not cp);eq(cwhy,'LeaseLost');eq(db.Writes,writes);check(newStore:HasActiveLease(x));check(oldService:Release(x,oldAd.Generation));eq(db.Rows[oldKey].SessionLock.Token,newToken);eq(db.Writes,writes)
-- Missing ownership or durable revision regression gets no write, either.
for _,kind in ipairs({'missing','regress'})do
 local z=kind=='missing'and 712 or 713;local aa,ss=setup(kind);local joined,adm=aa:Admit(z);check(joined);check(aa:Checkpoint(z));local k='User_'..z
 now+=121;if kind=='missing'then db.Rows[k].SessionLock=nil else db.Rows[k].Data.Revision-=1 end;writes=db.Writes
 local repaired,err=ss:RenewOwnLease(z);check(not repaired);eq(err,'LeaseLost');eq(db.Writes,writes);check(not ss:HasActiveLease(z))
end
-- Actual vehicle phase is Crash, not Sinking; analytics must never mark this
-- physical death an ordinary returned expedition.
local metrics=M.new({Now=function()return now end});check(metrics:Admit(uid,{OwnerUserId=uid,FishIndex={}},{FirstVisit=true}));check(metrics:Phase(uid,1,'Flight'));check(metrics:Phase(uid,1,'Crash'));check(metrics:Phase(uid,1,'Recall'));check(metrics:Phase(uid,1,'Docked'));local m=metrics:Snapshot().Metrics;eq(m.ExpeditionCrash.Count,1);eq(m.ExpeditionReturned,nil);eq(m.ExpeditionRecall,nil)
print('Actual exact same-token outage recovery and crash metric: '..checks..' checks')
