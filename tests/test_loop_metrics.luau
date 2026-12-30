--!nonstrict
-- Actual durable ProfileStore/AquariumService receipts plus isolated negative
-- lifecycle/adapter cases. No Roblox service/network/platform analytics calls.
local P=require('../src/aquarium/AquariumProfile')
local S=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local M=require('../src/aquarium/GameplayMetrics')
local now=1701000000;local serial=0;local db={Data={}}
function db:GetAsync(k)return P.Copy(self.Data[k])end
function db:UpdateAsync(k,fn)local v=fn(P.Copy(self.Data[k]));if v then self.Data[k]=P.Copy(v)end;return P.Copy(v)end
local function authority(job)
 local store=S.new({Backend=db,StoreName=S.StoreName,Clock=function()return now end,Token=function()serial+=1;return 'ret-token-'..serial end,
  JobId=job,LegacyReader=function()return true,{Version=1,Status='Complete',LegacyProfileFound=false,LegacyFishingFound=false,CompatibleSettings={}}end})
 local aq=A.new({Store=store,Clock=function()return now end,AuthorizeOwner=function()return true end,IsDocked=function()return true end,CanCapture=function()return true end})
 return aq,store
end
-- Same three assigned routes as test_harbor_ten_minutes. Real in-memory receipts.
local totals={}
for i,route in ipairs({'Sell','Exhibit','Active'}) do
 local uid=970+i
 local base=1700000000;now=base
 local a=authority('local-'..i)
 local ok,ad=a:Admit(uid);assert(ok)
 local m=M.new({Now=function()return now end})
 local function owner()return a:GetOwnerState(uid)end
 assert(owner().Coins==150 and m:Admit(uid,owner(),ad))
 local function op(action,payload)
  local seq=owner().NextSequence
  local ack=a:ApplyOwner(uid,{Generation=ad.Generation,Sequence=seq,RequestId='cmd-'..seq,Action=action,Payload=payload})
  assert(ack.Ok,tostring(ack.Reason))
  assert(m:OwnerCommitted(uid,ack.Result,ack.State))
  assert(not m:OwnerCommitted(uid,ack.Result,ack.State))
 end
 local function trip(n,choice)
  local gen=7
  local exp='loop:'..uid..':'..gen..':trip:'..n
  now=base+20+(n-1)*180;assert(m:Phase(uid,gen,'Flight'))
  now+=80
  local caught,cr=a:SecureSpecimen(uid,ad.Generation,'catch-'..n,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',nil,exp)
  assert(caught and m:Secured(uid,cr,owner()))
  assert(not m:Secured(uid,cr,owner()))
  now+=60;assert(m:Phase(uid,gen,'Docked'))
  local banked,br=a:Unload(uid,ad.Generation,'unload-'..n,exp)
  assert(banked and m:Unloaded(uid,br,owner()))
  assert(not m:Unloaded(uid,br,owner()))
  now+=20
  op(choice,if choice=='Sell' then {SpecimenId=cr.SpecimenId,Confirm=true} else {SpecimenId=cr.SpecimenId,TankId='TankStarterA'})
 end
 trip(1,if route=='Sell' then 'Sell' else 'Exhibit')
 if route~='Exhibit' then trip(2,if route=='Sell' then 'Exhibit' else 'Sell') end
 while now+60<base+560 do now+=60;assert(a:Checkpoint(uid)) end
 now=base+560;op('CollectIncome',{})
 print(route,owner().Coins*100)
 now=base+600
 if owner().Coins>=200 then op('BuyModule',{FrameId='GUPPY-01',ModuleId='DriveFin'}) end
 local stats=m:Snapshot()
 for _,name in ipairs({'ExpeditionStarted','SpecimenSecured','NonemptyUnload','SpecimenExhibited','VisitorCoinsCollected','UpgradePurchased'})do
  local value=stats.Metrics[name]
  if value and value.Count>0 then totals[name]=(totals[name] or 0)+1 end
 end
 if stats.Metrics.ExpeditionStarted.Count==2 then totals.SecondTrip=(totals.SecondTrip or 0)+1 end
 assert(stats.FirstLoop.Reached[5]==1)
end
assert(totals.UpgradePurchased==2 and totals.SecondTrip==2)
for k,v in pairs(totals)do print(k,v,'/ 3');assert(k=='UpgradePurchased' or k=='SecondTrip' or v==3) end
