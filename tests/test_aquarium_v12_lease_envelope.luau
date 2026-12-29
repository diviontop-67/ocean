--!nonstrict
-- Pure owner-store regression. No Roblox services, game state or real saves.
local P = require('../src/aquarium/AquariumProfile')
local S = require('../src/aquarium/ProfileStore')
local uid, key = 821, 'User_821'
local n = 0
local function check(value, message) n += 1; assert(value, message) end
local function fixture()
 local clock = {now = 1800000000}
 local db = {row = nil, writes = 0, loseReply = false}
 function db:GetAsync(k) assert(k == key); return P.Copy(self.row) end
 function db:UpdateAsync(k, transform)
  assert(k == key)
  local value = transform(P.Copy(self.row))
  if value == nil then return nil end
  self.row = P.Copy(value); self.writes += 1
  if self.loseReply then self.loseReply = false; error('simulated lost acknowledgement') end
  if self.badReply then self.badReply=false; return {} end
  return P.Copy(value)
 end
 local s = S.new({StoreName=S.StoreName, Backend=db, Clock=function() return clock.now end,
  Token=function() return 'test-owner' end, JobId='memory', LegacyReader=function()
   return true, {Version=1,Status='Complete'}
  end})
 return s, db, clock
end
local function edit(s, id)
 return s:Transact(uid, id, id, function(p) p.Aquarium.Treats+=1; return true, {Action='BuyTreat'} end)
end
-- A present but unreadable lock is not an unlocked profile, even for the
-- same token. Keep its exact original contents and don't invent new data.
local malformedLocks: {any} = {false, 'invalid', {}, {ExpiresAt=1}, {Token='test-owner'},
 {Token='test-owner',ExpiresAt='expired'}, {Token='test-owner',ExpiresAt=0/0}}
for _, lock in ipairs(malformedLocks) do
 local s, db = fixture()
 db.row={Data=P.New(uid,1800000000,{Version=1,Status='Complete'}), SessionLock=lock}
 local before=db.row
 local ok, why=s:Acquire(uid)
 check(not ok and why=='MalformedEnvelope', 'malformed existing lock must fail closed; got '..tostring(why))
 check(db.row==before and db.writes==0 and not s:HasActiveLease(uid),'bad lock was changed/admitted')
end
do
 local s, db = fixture(); assert(s:Acquire(uid)); local reads=db.writes
 db.row.Data=nil; local before=db.row
 local ok, why=s:Release(uid)
 check(not ok and why=='MalformedEnvelope','release must not initialize missing Data; got '..tostring(why))
 check(db.row==before and db.row.Data==nil and db.writes==reads,'release wrote a replacement starter profile')
 check(not s:HasActiveLease(uid), 'do not continue publishing a now-invalid lease')
end
-- After a confirmed edit, a restored *older* snapshot with the exact same
-- token must not be silently acknowledged or overwritten by another writer.
for _,op in ipairs({'edit','checkpoint','pending','renew','release'}) do
 local s,db,clock=fixture(); assert(s:Acquire(uid))
 local old=P.Copy(db.row); assert(edit(s,'confirmed'))
 if op=='pending' then db.loseReply=true; assert(not edit(s,'ambiguous')) end
 local writes=db.writes; db.row=old
 local ok,why
 if op=='edit' then ok,why=edit(s,'next')
 elseif op=='checkpoint' then ok,why=s:Checkpoint(uid)
 elseif op=='pending' then ok,why=s:ResolvePending(uid)
 elseif op=='renew' then clock.now+=121; ok,why=s:RenewOwnLease(uid)
 else ok,why=s:Release(uid) end
 check(not ok, op..' accepted regressed durable state: '..tostring(why))
 check(db.row==old and db.writes==writes and db.row.Data.Revision==0,op..' mutated a regressed envelope')
 local terminal,cause=s:TerminalLeaseLoss(uid)
 check(terminal and cause=='RevisionRegression' and not s:HasActiveLease(uid),op..' left stale writer/readers live')
end
do
 local s,db=fixture(); assert(s:Acquire(uid)); db.loseReply=true; assert(not edit(s,'lost-reply'))
 check(s:Release(uid) and db.row.SessionLock==nil,'release should reread an ambiguous but newer saved revision')
 check(db.row.Data.Aquarium.Treats==1 and db.row.Data.Receipts['lost-reply']~=nil,'release lost committed edit')
end
do
 local s,db=fixture(); assert(s:Acquire(uid)); db.row.SessionLock.Token='another-server'
 local before=db.writes
 check(s:Release(uid) and db.writes==before and db.row.SessionLock.Token=='another-server','replacement lease overwritten')
end
do
 local s,db=fixture(); assert(s:Acquire(uid)); assert(edit(s,'keep'))
 db.badReply=true
 local callOK,done,why=pcall(s.Release,s,uid)
 check(callOK and not done and why=='ReleasePending','invalid release acknowledgement should retry, not throw')
 local writes=db.writes
 check(s.Entries[uid]~=nil and db.row.Data.Receipts.keep~=nil and db.row.SessionLock==nil,'keep exact local/durable state during ambiguous release')
 check(s:Release(uid) and db.writes==writes and s.Entries[uid]==nil,'reconcile committed release without a duplicate write')
end
print('Aquarium lease-envelope fail-closed regression: '..n..' assertions passed')
