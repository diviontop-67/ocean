--!nonstrict
-- Actual pure/injected-memory profile, research and metrics paths. No native,
-- live store, server bootstrap, controls, or provider account access.
local P=require('../src/aquarium/AquariumProfile')
local S=require('../src/aquarium/ProfileStore')
local Research=require('../src/aquarium/ResearchProgressionService')
local Legacy=require('../src/aquarium/LegacyMigration')
local Metrics=require('../src/aquarium/GameplayMetrics')
local Pass=require('../src/aquarium/PassEntitlementService')
local checks=0;local fails={}
local function check(value,msg)checks+=1;assert(value,msg or ('check '..checks))end
local function eq(a,b,msg)check(a==b,(msg or 'equality')..': '..tostring(a)..' ~= '..tostring(b))end
local function case(name,fn)local ok,why=pcall(fn);if not ok then table.insert(fails,name..' '..tostring(why));print('FAIL '..name..': '..tostring(why))else print('PASS '..name)end end
local function same(a,b)
 if type(a)~=type(b)then return false end
 if type(a)~='table'then return a==b end
 for k,v in pairs(a)do if not same(v,b[k])then return false end end
 for k in pairs(b)do if a[k]==nil then return false end end
 return true
end
local uid=8071;local K='User_'..uid
local function fixture()
 local f:any={now=1700000000,allowed=true,Reads=0,Writes=0,Calls=0,LegacyReads=0}
 f.db={Rows={}}
 function f.db:GetAsync(k)f.Reads+=1;if f.ReadFail then error('read outage')end;return P.Copy(self.Rows[k])end
 function f.db:UpdateAsync(k,fn)
  f.Calls+=1
  if f.FailBefore then f.FailBefore=false;error('ambiguous transport before commit')end
  local v=fn(P.Copy(self.Rows[k]));if not v then return nil end
  self.Rows[k]=P.Copy(v);f.Writes+=1
  if f.FailAfter then f.FailAfter=false;error('lost ack after commit')end
  return P.Copy(v)
 end
 f.store=S.new({Backend=f.db,StoreName=S.StoreName,Clock=function()return f.now end,Token=function()return 'exact-test-lease' end,
  LegacyReader=function()f.LegacyReads+=1;if f.LegacyFail then return false,'LegacyReadUnavailable'end;return true,{Version=1,Status='Complete'}end,
  CanWrite=function()return f.allowed end,MeasureSize=function(v)if f.Measure then return f.Measure(v)end;return 4096 end})
 function f:acquire()local ok,why=self.store:Acquire(uid);check(ok,tostring(why))end
 return f
end
case('P1-03 measured fallback release preserves exact durable data',function()
 local f=fixture();f:acquire();local s=f.store
 check(s:Transact(uid,'edit','edit',function(p)p.Aquarium.Treats=1;return true,{Action='BuyTreat'}end))
 f.FailAfter=true;local ok,why=s:Transact(uid,'lost','lost',function(p)p.Coins+=7;return true,{Action='Test'}end);check(not ok);eq(why,'SavePending')
 local durable=P.Copy(f.db.Rows[K].Data)
 f.now+=40;f.Measure=function(v)return if v.Data.Revision>durable.Revision then S.MaxProfileBytes+1 else S.MaxProfileBytes-1 end
 check(s:Release(uid));eq(f.db.Rows[K].SessionLock,nil)
 check(same(f.db.Rows[K].Data,durable),'oversize release must never evict or drop a committed receipt or advance income timestamp')
 -- Reacquire if the exact base plus the new lease fits but optional
 -- offline-income growth would exceed the configured cap. Never reset
 -- LastIncomeAt or erase receipt history to make space.
 local last=durable.Aquarium.LastIncomeAt
 f.Measure=function(v)return if v.Data.Aquarium.LastIncomeAt>last then S.MaxProfileBytes+1 else S.MaxProfileBytes-1 end
 local admitted,loaded,earned=s:Acquire(uid);check(admitted);eq(earned,0);eq(loaded.Aquarium.LastIncomeAt,last);eq(loaded.Receipts.lost.Result.Action,'Test')
 f.Measure=nil;f.now+=60;check(s:Checkpoint(uid));eq(s:Get(uid).Coins,durable.Coins);eq(s:Get(uid).Receipts.lost.Result.Action,'Test')
end)
case('A1-F5 invalid candidate before initial acquire and checkpoint',function()
 local f=fixture();local p=P.New(uid,f.now,{Version=1,Status='Complete'});p.Analytics.Visits=1e9
 f.db.Rows[K]={Data=p}
 local ok,why=f.store:Acquire(uid);check(not ok);eq(why,'InvalidVisitMetrics');eq(f.Writes,0);check(same(f.db.Rows[K].Data,p))
 local g=fixture();g:acquire();local s=g.store
 local maxed=P.Copy(g.db.Rows[K]);maxed.Data.Revision=1e12;g.db.Rows[K]=maxed
 local n=g.Writes;ok,why=s:Checkpoint(uid);check(not ok);eq(why,'InvalidEconomy');eq(g.Writes,n);check(s:HasActiveLease(uid))
 check(s:Release(uid));eq(g.db.Rows[K].Data.Revision,1e12);eq(g.db.Rows[K].SessionLock,nil)
end)
case('A1-F4 stored deterministic invalidity fences local without overwriting',function()
 for _,op in ipairs({'Transact','Checkpoint','ResolvePending','RenewOwnLease','Release'})do
  local f=fixture();f:acquire();local s=f.store
  if op=='ResolvePending'then f.FailAfter=true;check(not s:Transact(uid,'lost','lost',function(p)p.Coins+=1;return true,{Action='Test'}end))end
  local prev=P.Copy(f.db.Rows[K]);prev.Data.Aquarium.Treats=-1;f.db.Rows[K]=prev
  if op=='RenewOwnLease'then f.now+=121 end
  local n=f.Writes
  local ok,_why
  if op=='Transact'then ok,_why=s:Transact(uid,'mutate','mutate',function()error('must not invoke mutation')end)else ok,_why=s[op](s,uid)end
  check(not ok,op);eq(f.Writes,n);check(same(f.db.Rows[K],prev));check(not s:HasActiveLease(uid))
  local terminal,cause=s:TerminalLeaseLoss(uid);check(terminal,op..' not fenced');eq(cause,'InvalidAquarium')
  check(s:DetachLostLease(uid));check(same(f.db.Rows[K],prev),'detach is local only')
 end
end)
case('A1-F2 one bounded settlement reserve, no ordinary budget bypass',function()
 local f=fixture();f:acquire();local s=f.store
 f.allowed=false
 local before=f.Calls
 local function mutation(p)p.Coins+=1;return true,{Action='Test'}end
 local ok,why=s:Transact(uid,'ordinary','ordinary',mutation);check(not ok);eq(why,'SavePending');eq(f.Calls,before)
 ok,why=s:Transact(uid,'reserved-reject','reserved-reject',function()return false,'Denied'end,'Settlement');check(not ok);eq(why,'Denied')
 check(s:Transact(uid,'reserved','reserved',mutation,'Settlement'));eq(s:Get(uid).Coins,151)
 ok,why=s:Transact(uid,'too-many','too-many',mutation,'Settlement');check(not ok);eq(why,'SavePending')
 f.now+=60;check(s:Transact(uid,'later','later',mutation,'Settlement'));eq(s:Get(uid).Coins,152)
end)
case('A1-F3 backoff for read/legacy failures and locked account',function()
 for _,kind in ipairs({'ReadFail','LegacyFail'})do
  local f=fixture();f[kind]=true
  local ok,why=f.store:Acquire(uid);check(not ok)
  local n=f.Reads
  for _=1,8 do local x,r=f.store:Acquire(uid);check(not x);eq(r,why)end
  eq(f.Reads,n,'repeated caller must not repeatedly read')
  f.now+=3;f[kind]=false;f:acquire()
 end
 local f=fixture();local p=P.New(uid,f.now,{Version=1,Status='Complete'})
 f.db.Rows[K]={Data=p,SessionLock={Token='another-token',ExpiresAt=f.now+100}}
 local ok,why=f.store:Acquire(uid);check(not ok);eq(why,'ProfileLocked');eq(f.Calls,0)
 for _=1,3 do check(not f.store:Acquire(uid))end;eq(f.Reads,1)
end)
case('A1-F10 deterministic CAS cancellations refund measured window; lost ACK not refunded',function()
 local f=fixture();f:acquire();local s=f.store
 f.FailAfter=true;check(not s:Transact(uid,'pending','pending',function(p)p.Coins+=1;return true,{Action='Test'}end))
 local e=s.Entries[uid];local prior=e.WindowBytes
 local row=P.Copy(f.db.Rows[K]);row.Data.Receipts.pending.Fingerprint='conflict';f.db.Rows[K]=row
 local ok,why=s:ResolvePending(uid);check(not ok);eq(why,'TransactionConflict');eq(e.WindowBytes,prior);check(s:TerminalLeaseLoss(uid))
 local g=fixture();g:acquire();g.now+=121;g.db.Rows[K].SessionLock.Token='new-owner';local x=g.store.Entries[uid]
 local a,b=g.store:RenewOwnLease(uid);check(not a);eq(b,'LeaseLost');eq(x.WindowBytes,0)
end)
case('A1-F9 legacy dense arrays preserved; malformed numeric keys fail closed',function()
 local raw={Data={Items={'a','b'},Settings={MusicVolume=.5}}}
 local migrate=Legacy.new({GetAsync=function()return raw end},{GetAsync=function()return {Records={{Id='fish'}}}end},function()return 1 end)
 local ok,v=migrate(uid);check(ok);check(same(v.LegacyProfile,raw.Data));eq(v.LegacyFishing.Records[1].Id,'fish')
 for _,bad in ipairs({{[0]='x'},{[-1]='x'},{[1.5]='x'},{[math.huge]='x'},{[20001]='x'},{[1]='a',[3]='c'},{[1]='a',Name='x'}})do
  raw={Data=bad};local a,b=migrate(uid);check(not a);eq(b,'LegacyArchiveUnsafe')
 end
end)
local function researchFixture()
 local f:any={now=100,admission={Generation=1,PlotId='Plot01'},scheduled={},calls={},notify=0}
 f.aquarium={GetAdmission=function()return f.admission end}
 function f.aquarium:AwardMilestone(owner,gen,key,kind,value)
  table.insert(f.calls,{Generation=gen,Key=key})
  if f.Yield then coroutine.yield('old-ledger-write')end
  if f.Fail then return false,f.Fail end
  return true,{Kind=kind,Value=value,ReceiptId=key}
 end
 f.r=Research.new({Aquarium=f.aquarium,Vehicle={},World={SaltSurveyPoint={X=0,Y=0,Z=0},DeepSurveyPoint={X=0,Y=0,Z=0},CanOccupy=function()return true end},Now=function()return f.now end,WorldId='pure-research',Spawn=function(fn)table.insert(f.scheduled,fn)end,OnChanged=function()f.notify+=1 end})
 function f:enqueue(key)local ok,why=self.r:_enqueueMany(uid,{{Key=key,Kind='Boarded',Value=true}});check(ok,tostring(why))end
 function f:run()local fn=table.remove(self.scheduled,1);check(fn~=nil);fn()end
 return f
end
case('P1-02 accepted research survives stop, new proof denied, explicit flush settles',function()
 local f=researchFixture();local r=f.r;f:enqueue('accepted')
 r:Destroy();check(r:HasPending(uid));local ok,why=r:_enqueueMany(uid,{{Key='after-stop',Kind='Moved',Value=true}});check(not ok);eq(why,'ResearchStopped')
 check(not r:FlushPending(uid));f:run();check(not r:HasPending(uid));eq(#f.calls,1);eq(f.notify,0)
end)
case('P1-04 stale queued and delayed ACK cannot block new generation or publish old result',function()
 local f=researchFixture();local r=f.r;f:enqueue('old-deferred');r:_drain(uid)
 f.admission={Generation=2};f:enqueue('current');f:run();eq(#f.calls,0);check(r:HasPending(uid));eq(r.LostProgress[1].Reason,'StalePlot')
 r:_drain(uid);f:run();eq(#f.calls,1);eq(f.calls[1].Generation,2)
 f:enqueue('awaiting-old-ack');r:_drain(uid);f.Yield=true
 local co=coroutine.create(assert(table.remove(f.scheduled,1)));local a,b=coroutine.resume(co);check(a);eq(b,'old-ledger-write')
 f.admission={Generation=3};f:enqueue('new-proof');f.Yield=false;local published=f.notify
 check(coroutine.resume(co));eq(f.notify,published);check(r:HasPending(uid));eq(r.Queues[uid].Generation,3)
 r:_drain(uid);f:run();check(not r:HasPending(uid));eq(f.calls[#f.calls].Key,'new-proof')
end)
case('P1-04 deterministic award failure retires only head while transients survive',function()
 local f=researchFixture();local r=f.r;f:enqueue('first');f:enqueue('second')
 f.Fail='SavePending';r:_drain(uid);f:run();check(r:HasPending(uid));eq(#r.LostProgress,0);eq(r.Queues[uid].Current.Key,'first')
 f.now+=2;f.Fail='InvalidMilestone';r:_drain(uid);f:run();eq(#r.LostProgress,1);eq(r.LostProgress[1].Key,'first');eq(r.LostProgress[1].Reason,'InvalidMilestone');check(r:HasPending(uid))
 f.now+=1;f.Fail=nil;r:_drain(uid);f:run();eq(f.calls[#f.calls].Key,'second');check(not r:HasPending(uid))
end)
case('A2-03 sustained analytics counts beyond cap; A2-07 no-op Exhibit ignored',function()
 local m=Metrics.new({Now=function()return 1 end});check(m:Admit(uid,{OwnerUserId=uid,FishIndex={}},{FirstVisit=false}))
 for i=1,50004 do check(m:OwnerCommitted(uid,{Sequence=i,Action='Exhibit',SpecimenId='fish',SpeciesId='PEBBLEFIN'}))end
 eq(m.SeenCount,50000);local n=m:Snapshot().Metrics.SpecimenExhibited.Count;eq(n,50004)
 check(not m:OwnerCommitted(uid,{Sequence=50004,Action='Exhibit',SpecimenId='fish',SpeciesId='PEBBLEFIN'}))
 check(m:OwnerCommitted(uid,{Sequence=50005,Action='Exhibit'}));eq(m:Snapshot().Metrics.SpecimenExhibited.Count,n)
 m:Destroy();eq(m.SeenCount,0)
end)
case('A1-F8 prior Owned cannot imply multiplier during revocation check',function()
 local player={UserId=uid};local yielding=false;local proof={Owned=true,Active=true}
 local s=Pass.new({MarketplaceService={GetPassOwnershipAsync=function()if yielding then coroutine.yield('checking')end;return proof end},Clock=function()return 1 end,GetCurrentPlayer=function()return player end,
 IsAdmissionCurrent=function()return true end,ConfiguredIds={DoubleMoney=17},GamePassInfoType='Test'})
 check(s:Admit(player,uid,1,'world','Plot01'));eq(s:CheckOwned(uid,1,'DoubleMoney'),'Owned');eq(s:Snapshot(uid,1).Offers.DoubleMoney.Multiplier,2)
 yielding=true;local co=coroutine.create(function()return s:CheckOwned(uid,1,'DoubleMoney')end);check(coroutine.resume(co))
 local r=s:Snapshot(uid,1).Offers.DoubleMoney;check(r.Checking);eq(r.Status,'Unverified');eq(r.Multiplier,nil);eq(r.CheckedAt,nil)
 proof={Owned=false,Active=false};local ok,v=coroutine.resume(co);check(ok);eq(v,'NotOwned');eq(s:Snapshot(uid,1).Offers.DoubleMoney.Multiplier,1)
end)
print('Actual persistence-audit regression: '..checks..' checks across 12 independent cases')
assert(#fails==0,table.concat(fails,'\n'))
