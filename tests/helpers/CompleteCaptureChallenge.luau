-- Actual integration test helper, never mutates server challenge or profile.
-- Read accepted snapshots, submit ordinary Hold/Release requests, and advance
-- the fixture's authoritative clock. Works with synchronous real service rigs.
local function complete(snapshot,request,advance)
 local v=snapshot()
 if v.Phase~='CHALLENGE' then return false,'NotChallenging' end
 local id=assert(v.Challenge and v.Challenge.Id)
 local duration=assert(v.Challenge.EndsAt-v.Challenge.StartedAt)
 local held=false
 -- Conservative 8Hz heartbeat. Use only actual published current gauge.
 for _=1,math.ceil((duration+.5)/.125) do
  if v.Phase~='CHALLENGE' then return v.Phase=='RETRIEVING',v.Reason or v.Phase end
  local c=v.Challenge
  if not c or c.Id~=id then return false,'ChangedChallenge' end
  local delta=c.Target01-c.BandCenter01
  if delta>.015 then held=true elseif delta<-.015 then held=false end
  local ok,why=request('ChallengeHold',{ChallengeId=id,Held=held})
  if not ok then return false,why end
  advance(.125)
  v=snapshot()
 end
 return v.Phase=='RETRIEVING',v.Reason or v.Phase
end
return complete
