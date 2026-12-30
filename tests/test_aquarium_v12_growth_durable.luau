--!nonstrict
-- Actual persistent economy, following a valid already-completed aquarium
-- fixture. Early natural playthrough is independently exercised by
-- test_aquarium_v12_playthrough; here the post-core balance starts at zero.
local C=require('../src/aquarium/AquariumCatalog')
local P=require('../src/aquarium/AquariumProfile')
local R=require('../src/aquarium/AquariumRules')
local G=require('../src/aquarium/LateAquariumGrowth')
local A=require('../src/aquarium/AquariumService')
local S=require('../src/aquarium/ProfileStore')
local n=0;local function check(x,msg)n+=1;assert(x,msg or 'check '..n)end;local function eq(a,b)check(a==b,tostring(a)..' != '..tostring(b))end
local now=1700000000;local base=now;local uid=451;local tok=0;local p=P.New(uid,now,{Version=1,Status='Complete'});p.Coins=0
-- Valid already-earned physical exhibits, not wallet or tier injection:
-- all six rooms and all seven unique species held in compatible tanks.
p.Aquarium.XP=3000;p.Aquarium.Level=6;p.Milestones.Miremaw=true;p.Milestones.MiremawRewardBanked=true;p.Trophies.MiremawKeeper=true
for roomId,r in pairs(C.Rooms)do p.Aquarium.Rooms[roomId]=true;for _,t in ipairs(r.Tanks)do p.Aquarium.Tanks[t]=P.Copy(C.Tanks[t])end end
local placements={{'PEBBLEFIN','TankStarterA'},{'DARTFIN','TankStarterB'},{'BRISTLEBACK','TankReefA'},{'NEEDLEFIN','TankBrineA'},{'ANCHORJAW','TankDeepA'},{'GLOWGILL','TankBrineB'},{'MIREMAW','TankApexA'}}
for i,row in ipairs(placements)do local sp,tank=row[1],row[2];local id='Specimen_'..uid..'_'..i;p.Specimens[id]={Id=id,SpeciesId=sp,SizeClass='Standard',Count=1,Quality='Secure',Location='Exhibited',TankId=tank,CapturedAt=now,MassGrams=C.SpecimenMassGrams(sp,'Standard',1)};p.Aquarium.Tanks[tank].SpecimenId=id;p.FishIndex[sp]={FirstAt=now,BestSize='Standard',Count=1};p.FirstExhibits[sp]=true end
p.NextSpecimen=8;p.SpecimenHighWater=7;check(P.Validate(p,uid));local db={Row={Data=P.Copy(p)},Writes=0}
function db:GetAsync()return P.Copy(self.Row)end
function db:UpdateAsync(_,fn)local old=fn(P.Copy(self.Row));if not old then return nil end;self.Row=P.Copy(old);self.Writes+=1;if self.FailAfter then self.FailAfter=false;error('ambiguous acknowledgement')end;return P.Copy(old)end
local function setup(job)
 local st=S.new({StoreName=S.StoreName,Backend=db,Clock=function()return now end,Token=function()tok+=1;return 'growth-'..tok end,JobId=job,LegacyReader=function()return true,{Version=1,Status='Complete'}end})
 local near=true;local a=A.new({Store=st,Clock=function()return now end,AuthorizeOwner=function(_,action) return action~='BuyAccreditation'or near end,CanCapture=function()return true end,IsDocked=function()return true end})
 return a,st
end
local a,st=setup('first');local joined,ad=a:Admit(uid);check(joined);local gen=ad.Generation;local seq=0
local function state()return assert(a:GetOwnerState(uid))end
local function command(action,payload)local o=state();seq+=1;return {Generation=gen,Sequence=o.NextSequence,RequestId='growth-'..seq,Action=action,Payload=payload or {}}end
local function apply(action,payload)local c=command(action,payload);return a:ApplyOwner(uid,c)end
local initial=state();eq(initial.Aquarium.Ticket,6);eq(initial.Aquarium.CoinsPerMin,initial.Aquarium.VisitorsPerMin*6);check(not initial.Aquarium.AccreditationView.CanBuy);eq(apply('BuyAccreditation',{ExpectedTier=1}).Reason,'AccreditationRequirements');eq(state().Coins,0)
local purchases={};local maxWallet=0
-- Real persisted checkpoint every 100 seconds (within 120s lease). Collect
-- at register every 10 minutes and only buy next earned rank, no admin grants.
for step=1,2000 do
 now+=100;check(a:Checkpoint(uid));local o=state();eq(o.Aquarium.CoinsPerMin,o.Aquarium.VisitorsPerMin*o.Aquarium.Ticket)
 if step%6==0 and o.Aquarium.UnclaimedCoins>0 then local before=o.Coins;local unclaimed=o.Aquarium.UnclaimedCoins;local collected=apply('CollectIncome');check(collected.Ok);eq(collected.Result.CoinsAwarded,unclaimed);eq(collected.State.Coins,before+unclaimed);o=collected.State end
 maxWallet=math.max(maxWallet,o.Coins);local v=o.Aquarium.AccreditationView
 if v.CanBuy then
  local expected=v.NextTier;local coins=o.Coins;local beforeTicket=o.Aquarium.Ticket
  eq(apply('BuyAccreditation',{ExpectedTier=expected+1}).Reason,'StaleAccreditationQuote')
  local c=command('BuyAccreditation',{ExpectedTier=expected});if expected==1 then db.FailAfter=true;local ack=a:ApplyOwner(uid,c);check(not ack.Ok);eq(ack.Reason,'SavePending');eq(state().Aquarium.Ticket,beforeTicket) end
  local bought=a:ApplyOwner(uid,c);check(bought.Ok,tostring(bought.Reason));eq(bought.Result.CoinsSpent,v.Cost);eq(bought.State.Coins,coins-v.Cost);eq(bought.State.Aquarium.Accreditation,expected);check(bought.State.Aquarium.Ticket>beforeTicket)
  local replay=a:ApplyOwner(uid,c);check(replay.Ok and replay.Replayed);eq(replay.State.Coins,coins-v.Cost);eq(a:GetPublicPlot(ad.PlotId).Accreditation,expected)
  table.insert(purchases,{Tier=expected,Minute=math.floor((now-base)/60),Cost=v.Cost,Ticket=bought.State.Aquarium.Ticket})
  if expected==#G.Tiers then break end
 end
end
check(#purchases==7);check(maxWallet>=1e9);eq(state().Aquarium.Accreditation,7);eq(state().Aquarium.Ticket,2700000);check(P.Validate(st:Get(uid),uid))
local wallet=state().Coins;check(a:Release(uid,gen));a,st=setup('second');local ok,nextAd=a:Admit(uid);check(ok);gen=nextAd.Generation;eq(state().Coins,wallet);eq(state().Aquarium.Accreditation,7);eq(state().Aquarium.Ticket,2700000)
-- Earned income accrues at purchased rate with exact cap and 6h offline limit.
local capFixture=st:Get(uid);capFixture.Coins=G.MaxCoins-100;capFixture.Aquarium.UnclaimedCoins=0;local earned=R.Accrue(capFixture,now+40000);eq(earned,100);eq(capFixture.Aquarium.UnclaimedCoins,100);local yes,got=R.ApplyOwner(capFixture,'CollectIncome',{},now+40000);check(yes);eq(got.CoinsAwarded,100);eq(capFixture.Coins,G.MaxCoins);eq(R.Accrue(capFixture,now+90000),0);check(P.Validate(capFixture,uid));check(not R.ApplyOwner(capFixture,'Sell',{SpecimenId='Specimen_'..uid..'_1',Confirm=true},now+90000));check(capFixture.Specimens['Specimen_'..uid..'_1']~=nil)
for _,row in ipairs(purchases)do print(string.format('earned accreditation %d: minute %d, cost %d, ticket %d',row.Tier,row.Minute,row.Cost,row.Ticket))end
print('Actual durable late aquarium growth: '..n..' assertions, '..db.Writes..' persisted writes, peak wallet '..maxWallet)
