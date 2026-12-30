local P=require('../src/aquarium/AquariumProfile')
local R=require('../src/aquarium/AquariumRules')
local C=require('../src/aquarium/AquariumCatalog')
local base=1700000000
for _,choice in ipairs({"Sell","Exhibit","Active"}) do
 local p=P.New(7,base)
 local seen={}
 local function report(seconds,action)
  local t=R.TutorialView(p)
  local id=t.Id or 'Done'
  seen[id]=true
  print(choice,seconds,action,p.Coins,p.Aquarium.UnclaimedCoins,id,t.Target or '-',t.Title or '-')
  local resumed=R.TutorialView(P.Copy(p))
  assert(resumed.Id==t.Id and resumed.Target==t.Target)
 end
 report(0,'arrival')
 for i,m in ipairs({'Boarded','Moved','Sonar'})do
  assert(R.Milestone(p,m,if i==3 then 'PEBBLEFIN' else true,base+i*20))
  report(i*20,m)
 end
 local function trip(at,action)
  local ok,r=R.SecureSpecimen(p,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',base+at)
  assert(ok);report(at,'catch')
  assert(R.Unload(p,base+at+60));report(at+60,'unload')
  local payload={SpecimenId=r.SpecimenId,TankId='TankStarterA',Confirm=true}
  assert(R.ApplyOwner(p,action,payload,base+at+80))
  local wallet=p.Coins
  local before=p.Quests.Achievements.Counters.NewExhibits
  R.ApplyOwner(p,action,payload,base+at+80)
  assert(wallet==p.Coins and p.Quests.Achievements.Counters.NewExhibits==before)
  report(at+80,action)
 end
 trip(100,if choice=="Active" then "Exhibit" else choice)
 if choice=="Active" then trip(280,"Sell") end
 if choice=='Sell' then
  assert(R.TutorialView(p).Target=='BoardingPoint')
  trip(280,'Exhibit')
 end
 R.Accrue(p,base+560);report(560,'visitors')
 assert(R.ApplyOwner(p,'CollectIncome',{},base+560))
 report(560,'income')
 local cost=C.Utility.DriveFin.GradePrices[1]
 local low=P.Copy(p);low.Coins=0
 assert(not R.ApplyOwner(low,'BuyModule',{FrameId='GUPPY-01',ModuleId='DriveFin'},base+600))
 assert(not R.TutorialView(low).Completed)
 assert((p.Coins>=cost)==(choice=='Active'))
 if p.Coins>=cost then
  assert(R.ApplyOwner(p,'BuyModule',{FrameId='GUPPY-01',ModuleId='DriveFin'},base+600))
  assert(R.TutorialView(p).Completed)
 end
 report(600,'finish')
 for _,id in ipairs({'Board','Move','Sonar','Capture','Return','Choose','Income','Upgrade'}) do assert(seen[id],id) end
end
