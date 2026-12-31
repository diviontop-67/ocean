--!nonstrict
-- Actual ProfileStore memory transport, not a live service. An exception
-- after UpdateAsync commits is indistinguishable from an earlier failure.
local P=require('../src/aquarium/AquariumProfile')
local S=require('../src/aquarium/ProfileStore')
local uid=8181;local key='User_'..uid
local count=0;local failures={}
local function ck(v,msg)count+=1;assert(v,msg or 'check '..count)end
local function eq(a,b,msg)ck(a==b,(msg or 'mismatch')..' '..tostring(a)..' != '..tostring(b))end
local function case(name,fn)local ok,why=pcall(fn);if ok then print('PASS '..name)else table.insert(failures,name..': '..tostring(why));print('FAIL '..name..': '..tostring(why))end end
local function fixture()
 local f:any={Now=1701000000,Reads=0,Calls=0,Writes=0,LegacyReads=0,Tokens=0,Outage=false,LostAck=false,DB={Rows={}}}
 function f.DB:GetAsync(k)f.Reads+=1;return P.Copy(self.Rows[k])end
 function f.DB:UpdateAsync(k,fn)
  f.Calls+=1
  if f.Outage then error('ambiguous write exchange')end
  local v=fn(P.Copy(self.Rows[k]))
  if not v then return nil end
  self.Rows[k]=P.Copy(v);f.Writes+=1
  if f.LostAck then f.LostAck=false;error('ambiguous acknowledgement after write')end
  return P.Copy(v)
 end
 f.Store=S.new({Backend=f.DB,StoreName=S.StoreName,Clock=function()return f.Now end,Token=function()f.Tokens+=1;return 'lease-'..f.Tokens end,
  LegacyReader=function()f.LegacyReads+=1;return true,{Version=1,Status='Complete'}end})
 function f:join()local ok,why=self.Store:Acquire(uid);ck(ok,tostring(why))end
 function f:edit(id)local ok,why=self.Store:Transact(uid,id,id,function(p)p.Coins+=1;return true,{Action='Test'}end);return ok,why end
 return f
end
case('acquire ambiguous failures throttle reads and CAS without changing token',function()
 local f=fixture();f.Outage=true
 local n=f.Now
 for i=1,100 do local ok,why=f.Store:Acquire(uid);ck(not ok);eq(why,'LoadPending')end
 eq(f.Reads,2);eq(f.Calls,2);eq(f.LegacyReads,2);eq(f.Tokens,1);eq(f.Writes,0)
 for _,delay in ipairs({1,2,4,8,8})do
  f.Now+=delay;local before=f.Calls;ck(not f.Store:Acquire(uid));eq(f.Calls,before+1)
  for i=1,30 do ck(not f.Store:Acquire(uid))end;eq(f.Calls,before+1)
 end
 ck(f.Now>n);f.Outage=false;f.Now+=8;f:join();eq(f.Tokens,1);eq(f.Store:Get(uid).Analytics.Visits,1);eq(f.Writes,1)
end)
case('lost acquisition ACK retains original visit/token through a second failure',function()
 local f=fixture();f.LostAck=true;ck(not f.Store:Acquire(uid))
 local old=f.DB.Rows[key];eq(old.Data.Analytics.Visits,1);local token=old.SessionLock.Token
 f.Outage=true;ck(not f.Store:Acquire(uid));local n=f.Calls
 for i=1,50 do ck(not f.Store:Acquire(uid))end;eq(f.Calls,n);eq(f.Tokens,1)
 f.Outage=false;f.Now+=1;f:join();eq(f.DB.Rows[key].SessionLock.Token,token);eq(f.Store:Get(uid).Analytics.Visits,1)
end)
case('same pending receipt shared retry gate across mutation, resolve and checkpoint',function()
 local f=fixture();f:join();local s=f.Store;local old=s:Get(uid).Coins
 f.LostAck=true;local ok,why=f:edit('one');ck(not ok);eq(why,'SavePending')
 eq(s:Get(uid).Coins,old);eq(f.DB.Rows[key].Data.Coins,old+1)
 f.Outage=true;ok,why=s:ResolvePending(uid);ck(not ok);eq(why,'SavePending')
 local n=f.Calls
 for i=1,50 do ck(not f:edit('one'));ck(not s:ResolvePending(uid));ck(not s:ResolveMatchingPending(uid,'one','one'));ck(not s:Checkpoint(uid));ck(s:HasPendingTransaction(uid,'one','one'))end
 eq(f.Calls,n);eq(s:Get(uid).Coins,old)
 f.Outage=false;f.Now+=1
 local resolved,result=s:ResolvePending(uid);ck(resolved);ck(result.Committed);eq(result.Receipt.Action,'Test')
 eq(s:Get(uid).Coins,old+1);ck(not s:HasPendingTransaction(uid,'one','one'))
 ck(f:edit('two'));eq(s:Get(uid).Coins,old+2)
end)
case('priority release gets one prompt attempt and preserves committed pending receipt',function()
 local f=fixture();f:join();local s=f.Store
 f.LostAck=true;ck(not f:edit('durable'))
 f.Outage=true;ck(not s:ResolvePending(uid));local n=f.Calls
 ck(not f:edit('durable'));eq(f.Calls,n)
 f.Outage=false
 ck(s:Release(uid));eq(f.Calls,n+1);eq(f.DB.Rows[key].SessionLock,nil)
 eq(f.DB.Rows[key].Data.Receipts.durable.Result.Action,'Test');eq(f.DB.Rows[key].Data.Coins,151)
end)
case('release ambiguity does not write a new owner or loop unbounded',function()
 local f=fixture();f:join();local s=f.Store
 f.LostAck=true;ck(not s:Release(uid));eq(f.DB.Rows[key].SessionLock,nil)
 f.Outage=true;ck(not s:Release(uid));local n=f.Calls
 for i=1,100 do local ok,why=s:Release(uid);ck(not ok);eq(why,'ReleasePending')end;eq(f.Calls,n)
 f.DB.Rows[key].SessionLock={Token='replacement-owner',ExpiresAt=f.Now+120}
 f.Outage=false;f.Now+=1;ck(s:Release(uid));eq(f.DB.Rows[key].SessionLock.Token,'replacement-owner');eq(f.Writes,2)
end)
case('known canceled transform clears only normal outage gate, no pending write',function()
 local f=fixture();f:join();local s=f.Store
 f.Outage=true;ck(not f:edit('pending'))
 f.Outage=false
 local ok,why=s:Transact(uid,'pending','pending',function()return false,'Denied'end)
 ck(not ok);eq(why,'Denied');ck(not s:HasPendingTransaction(uid,'pending','pending'))
 f.Outage=true;ck(not f:edit('other'));local before=f.Calls
 ck(not f:edit('other'));eq(f.Calls,before+1,'first new failure permits immediate exact retry')
 ck(not f:edit('other'));eq(f.Calls,before+1)
end)
case('clock rollback rebases bounded cooldown, no stale token seizure',function()
 local f=fixture();f:join();local s=f.Store
 f.Outage=true;ck(not f:edit('pending'));ck(not f:edit('pending'));local n=f.Calls
 f.Now-=100
 ck(not f:edit('pending'));eq(f.Calls,n)
 f.Now+=1;ck(not f:edit('pending'));eq(f.Calls,n+1)
 f.Now+=300;f.Outage=false;f.DB.Rows[key].SessionLock={Token='another',ExpiresAt=f.Now+120};local original=f.Writes
 local ok,why=s:RenewOwnLease(uid);ck(not ok);eq(why,'LeaseLost');eq(f.Writes,original);ck(s:TerminalLeaseLoss(uid));eq(f.DB.Rows[key].SessionLock.Token,'another')
end)
case('pre-transform outage then first lost ACK permits immediate exact same-key recovery',function()
 local f=fixture();f:join();local s=f.Store
 f.Outage=true;ck(not f:edit('same-key'));eq(f.DB.Rows[key].Data.Coins,150)
 f.Outage=false;f.LostAck=true;ck(not f:edit('same-key'))
 eq(f.DB.Rows[key].Data.Coins,151);eq(s:Get(uid).Coins,150)
 local n=f.Calls;local ok,result=f:edit('same-key')
 ck(ok);eq(result.Action,'Test');eq(f.Calls,n+1);eq(s:Get(uid).Coins,151);eq(f.DB.Rows[key].Data.Coins,151)
end)
case('pre-transform outage then acquisition or release ACK loss allows prompt reconciliation',function()
 local f=fixture();f.Outage=true;ck(not f.Store:Acquire(uid));f.Outage=false;f.LostAck=true;ck(not f.Store:Acquire(uid))
 eq(f.DB.Rows[key].Data.Analytics.Visits,1);local token=f.DB.Rows[key].SessionLock.Token
 f:join();eq(f.DB.Rows[key].SessionLock.Token,token);eq(f.Store:Get(uid).Analytics.Visits,1);eq(f.Tokens,1)
 f.Outage=true;ck(not f.Store:Release(uid));f.Outage=false;f.LostAck=true;ck(not f.Store:Release(uid));eq(f.DB.Rows[key].SessionLock,nil)
 ck(f.Store:Release(uid));eq(f.DB.Rows[key].Data.Analytics.Visits,1)
end)
case('repeated possible-commit outages cannot repeatedly bypass cooldown',function()
 local f=fixture();f:join();local s=f.Store
 f.Outage=true;ck(not f:edit('same-key'))
 f.Outage=false;f.LostAck=true;ck(not f:edit('same-key'));eq(f.DB.Rows[key].Data.Coins,151)
 f.LostAck=true;ck(not f:edit('same-key'));eq(f.DB.Rows[key].Data.Coins,151)
 local n=f.Calls;for i=1,50 do ck(not f:edit('same-key'))end;eq(f.Calls,n)
 f.Now+=2;f.LostAck=true;ck(not f:edit('same-key'));eq(f.Calls,n+1)
 n=f.Calls;for i=1,50 do ck(not f:edit('same-key'))end;eq(f.Calls,n)
 f.Now+=4;ck(f:edit('same-key'));eq(s:Get(uid).Coins,151)
end)
print('Actual ambiguous transport backoff: '..count..' checks across ten independent offline cases')
assert(#failures==0,table.concat(failures,'\n'))
