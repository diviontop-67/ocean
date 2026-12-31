--!nonstrict
-- Actual ProfileStore against independent synthetic measured transport.
local P=require('../src/aquarium/AquariumProfile')
local S=require('../src/aquarium/ProfileStore')
local uid=98199;local key='User_'..uid
local checks=0;local failures={}
local function ck(v,msg)checks+=1;assert(v,msg or 'check '..checks)end
local function eq(a,b,msg)ck(a==b,(msg or 'mismatch')..': '..tostring(a)..' != '..tostring(b))end
local function case(name,fn)local ok,why=pcall(fn);if ok then print('PASS '..name)else table.insert(failures,name..' '..tostring(why));print('FAIL '..name..' '..tostring(why))end end
local function fixture(sizes)
 local f:any={Now=1800000000,DB={Rows={}},Writes=0,Calls=0,Delayed=0,LostAck=false,FailBefore=false}
 function f.DB:GetAsync(k)return P.Copy(self.Rows[k])end
 function f.DB:UpdateAsync(k,fn)
  f.Calls+=1;if f.FailBefore then f.FailBefore=false;error('before callback')end
  if f.RepeatTransform then f.RepeatTransform=false;fn(P.Copy(self.Rows[k]))end
  local value=fn(P.Copy(self.Rows[k]));if not value then return nil end
  self.Rows[k]=P.Copy(value);f.Writes+=1;f.Now+=f.Delayed;f.Delayed=0
  if f.LostAck then f.LostAck=false;error('after actual mock commit')end
  return P.Copy(value)
 end
 f.Store=S.new({Backend=f.DB,StoreName=S.StoreName,Clock=function()return f.Now end,Token=function()return 'window-test-token'end,LegacyReader=function()return true,{Version=1,Status='Complete'}end,MeasureSize=function(v)if f.MeasureSequence and #f.MeasureSequence>0 then return table.remove(f.MeasureSequence,1)end;return sizes[v.Data.Coins]or sizes[150]end})
 function f:join()local ok,why=self.Store:Acquire(uid);ck(ok,tostring(why))end
 function f:edit(id,coins)return self.Store:Transact(uid,id,id,function(p)p.Coins=coins;return true,{Action='Test'}end)end
 function f:bytes()return self.Store.Entries[uid].WindowBytes end
 return f
end
case('growing measured write counts actual bytes, further normal write deferred',function()
 local f=fixture({[150]=100000,[151]=900000,[152]=900000});f:join();eq(f:bytes(),100000)
 ck(f:edit('growth',151));eq(f:bytes(),1000000);local n=f.Calls
 local ok,why=f:edit('later',152);ck(not ok);eq(why,'SavePending');eq(f.Calls,n);eq(f.Store:Get(uid).Coins,151)
 f.Now+=60;ck(f:edit('later',152));eq(f.Store:Get(uid).Coins,152);eq(f:bytes(),900000)
end)
case('shrinking measured write charges actual smaller size, ordinary edit remains possible',function()
 local f=fixture({[150]=700000,[151]=300000,[152]=300000});f:join();ck(f:edit('shrink',151));eq(f:bytes(),1000000)
 ck(f:edit('next',152));eq(f:bytes(),1300000);eq(f.Store:Get(uid).Coins,152)
end)
case('lost acknowledgement charges larger possible write; exact receipt recovery retained',function()
 local f=fixture({[150]=100000,[151]=900000,[152]=900000});f:join();f.LostAck=true;local ok,why=f:edit('ambiguous',151);ck(not ok);eq(why,'SavePending')
 eq(f:bytes(),1000000);eq(f.Store:Get(uid).Coins,150);eq(f.DB.Rows[key].Data.Coins,151)
 local ready,result=f.Store:ResolvePending(uid);ck(ready);ck(result.Committed);eq(f.Store:Get(uid).Coins,151);eq(f:bytes(),1900000)
 local before=f.Calls;ck(not f:edit('next',152));eq(f.Calls,before);eq(f.DB.Rows[key].Data.Receipts.ambiguous.Result.Action,'Test')
end)
case('definite canceled transform refunds estimate; uncertain shrink never refunds',function()
 local f=fixture({[150]=700000,[151]=300000});f:join()
 local before=f:bytes();local ok,why=f.Store:Transact(uid,'denied','denied',function()return false,'Denied'end);ck(not ok);eq(why,'Denied');eq(f:bytes(),before)
 f.LostAck=true;ok,why=f:edit('shrink-lost-ack',151);ck(not ok);eq(why,'SavePending');eq(f:bytes(),1400000);eq(f.Store:Get(uid).Coins,150)
end)
case('yielding write crosses sixty-second window and remains charged',function()
 local f=fixture({[150]=100000,[151]=900000,[152]=900000});f:join()
 f.Delayed=61;ck(f:edit('delayed',151));eq(f:bytes(),900000)
 ck(f:edit('next',152));eq(f:bytes(),1800000)
 local before=f.Calls;ck(not f:edit('another',152));eq(f.Calls,before)
end)
case('multiple provider transform candidates: unknown max charge versus confirmed final size',function()
 local f=fixture({[150]=100000,[151]=300000});f:join()
 f.RepeatTransform=true;f.MeasureSequence={900000,300000};f.LostAck=true
 ck(not f:edit('multi-lost',151));eq(f:bytes(),1000000);eq(f.Store:Get(uid).Coins,150);eq(f.DB.Rows[key].Data.Coins,151)
 local done,result=f.Store:ResolvePending(uid);ck(done);ck(result.Committed);eq(f:bytes(),1300000);eq(f.Store:Get(uid).Coins,151)
 local g=fixture({[150]=100000,[151]=300000});g:join();g.RepeatTransform=true;g.MeasureSequence={900000,300000}
 ck(g:edit('multi-confirmed',151));eq(g:bytes(),400000);eq(g.Store:Get(uid).Coins,151)
 local z=fixture({[150]=100000,[151]=300000});z:join();z.RepeatTransform=true;z.MeasureSequence={900000};local transforms=0
 local ok,why=z.Store:Transact(uid,'retry-cancel','retry-cancel',function(p)transforms+=1;if transforms==2 then return false,'Denied'end;p.Coins=151;return true,{Action='Test'}end)
 ck(not ok);eq(why,'Denied');eq(z:bytes(),100000);eq(z.Writes,1);eq(z.Store:Get(uid).Coins,150)
end)
print('Measured profile window audit: '..checks..' checks across six independent generic cases')
assert(#failures==0,table.concat(failures,'\n'))
