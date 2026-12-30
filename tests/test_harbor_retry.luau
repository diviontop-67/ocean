-- Repeated lost acknowledgements around the actual lease and receipt envelope.
local P=require('../src/aquarium/AquariumProfile')
local Store=require('../src/aquarium/ProfileStore')
local now=1700000000
local db={fail=0,rows={}}
function db:GetAsync(k)return P.Copy(self.rows[k])end
function db:UpdateAsync(k,fn)
 local nextRow=fn(P.Copy(self.rows[k]))
 if not nextRow then return nil end
 self.rows[k]=P.Copy(nextRow)
 if self.fail>0 then self.fail-=1;error("ack lost")end
 return P.Copy(nextRow)
end
local function make(job)
 return Store.new({Backend=db,StoreName=Store.StoreName,Clock=function()return now end,JobId=job,
  Token=function()return "fixture-token-"..job end,LegacyReader=function()return true,{Version=1,Status="Complete"}end})
end
for uid=1,6 do
 local a,b=make("A"..uid),make("B"..uid)
 assert(a:Acquire(uid))
 local row="User_"..uid
 local before=db.rows[row].Data.Coins
 local calls=0
 local function change(p)
  calls+=1;p.Coins+=1
  return true,{Action="Fixture"}
 end
 db.fail=3
 for _=1,3 do
  now+=4
  local ok,why=a:Transact(uid,"fixture","one",change)
  assert(not ok and why=="SavePending",tostring(why))
  assert(db.rows[row].Data.Coins==before+1)
 end
 now+=4
 assert(a:ResolvePending(uid))
 assert(a:Transact(uid,"fixture","one",change))
 assert(not a:Transact(uid,"fixture","two",change))
 assert(not b:Acquire(uid))
 now+=130
 assert(b:Acquire(uid))
 local token=db.rows[row].SessionLock.Token
 assert(not a:Transact(uid,"other","one",change))
 assert(db.rows[row].SessionLock.Token==token and db.rows[row].Data.Coins==before+1 and calls==1)
 assert(b:Release(uid))
end
print("Six double sessions, eighteen lost acknowledgements, six mutations")
do
 local m=require('../src/overhaul_ui/OverhaulUIModel').new(7)
 local accepted,tip=m:attemptFeedback('A','PodsFull',1,7)
 assert(accepted and tip:find('Return home'))
 assert(not m:attemptFeedback('A','PodsFull',2,7))
 assert(m:attemptFeedback('A','PodsFull',6,7))
 m.Pending={RequestId='B'}
 local ok,msg=m:attemptFeedback('B','Busy',7,7)
 assert(ok and msg:find('Still saving') and m.Pending.RequestId=='B')
 m:setSession('new');assert(not m.Failure)
end
