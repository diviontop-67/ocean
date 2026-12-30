local P=require('../src/aquarium/AquariumProfile')
local R=require('../src/aquarium/AquariumRules')
local C=require('../src/aquarium/AquariumCatalog')
local U=require('../src/overhaul_ui/OverhaulUIModel')
local base=1700000000
local function feedback(before,after,payload,result,expected)
 local m=U.new(7);m:setSession('intro')
 before.Generation=1;after.Generation=1;before.PlotId='Plot01';after.PlotId='Plot01'
 assert(m:profile(before))
 m.Pending={Generation=1,Sequence=1,RequestId='receipt',Action=result.Action,Payload=payload}
 local ack={Ok=true,State=after,Sequence=1,Generation=1,RequestId='receipt',Result=result}
 local accepted,label=m:receipt(ack)
 assert(accepted and label==expected,tostring(label))
 assert(not m:receipt(ack))
end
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
  local snapshot=R.View(p,base+at+80)
  local accepted,result=R.ApplyOwner(p,action,payload,base+at+80)
  assert(accepted)
  feedback(snapshot,R.View(p,base+at+80),payload,result,if action=="Exhibit" then "Your first fish is home!" else nil)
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
 local goal=R.TutorialView(p)
 print(goal.Offer)
 assert(goal.Offer and goal.Offer.Cost==cost and goal.Offer.Id=='SonarLens')
 if choice=='Sell' then
  assert(goal.Target=='BoardingPoint' and goal.Title=='Earn 1 coin' and U.compactCoinGoal(goal)=='1 TO GO')
  local extra=P.Copy(p)
  local secured,catch=R.SecureSpecimen(extra,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',base+561)
  assert(secured and R.Unload(extra,base+562))
  local dto=R.View(extra,base+562);dto.Generation=1;dto.PlotId='Plot01'
  local model=U.new(7);model:setSession('review');assert(model:profile(dto))
  model.Vehicle={Phase='Docked'};model.Context={OwnPlot=true}
  model.ViewedPlot={PlotId='Plot01',OwnerUserId=7,Generation=1,Occupied=true}
  local cue=model:guidance('Touch',base+562,C)
  assert(cue and cue.Widget=='Objective' and cue.Text=='REVIEW FISH' and cue.ReviewId==catch.SpecimenId)
  assert(not model.Pending and extra.Coins==199)
  model.ReviewedFish=cue.ReviewId
  assert(model:guidance('Keyboard',base+562,C).Target=='Board')
  model.ReviewedFish=nil
  dto.Specimens[catch.SpecimenId].Favourite=true;assert(model:profile(dto))
  assert(model:guidance('Gamepad',base+562,C).Target=='Board')
  local ready=P.Copy(p);ready.Aquarium.UnclaimedCoins=1
  local register=R.TutorialView(ready)
  assert(register.Target=='OwnRegister' and register.CoinsNeeded==nil)
  ready.Aquarium.UnclaimedCoins=0;ready.Coins=cost
  assert(R.TutorialView(ready).Target=='UtilityDealer' and R.TutorialView(ready).CoinsNeeded==nil)
 elseif choice=='Exhibit' then
  assert(goal.Title=='Earn 32 coins' and U.compactCoinGoal(goal)=='32 TO GO')
 else
  assert(goal.CoinsNeeded==nil)
 end
 assert(U.compactCoinGoal({})=='EARN COINS' and U.compactCoinGoal({CoinsNeeded=math.huge})=='EARN COINS')
 local low=P.Copy(p);low.Coins=0
 assert(not R.ApplyOwner(low,'BuyModule',{FrameId='GUPPY-01',ModuleId='DriveFin'},base+600))
 assert(not R.TutorialView(low).Completed)
 assert((p.Coins>=cost)==(choice=='Active'))
 if p.Coins>=cost then
  local snapshot=R.View(p,base+600)
  local payload={FrameId='GUPPY-01',ModuleId='DriveFin'}
  local bought,result=R.ApplyOwner(p,'BuyModule',payload,base+600)
  assert(bought)
  feedback(snapshot,R.View(p,base+600),payload,result,"Your aquarium is growing!")
  assert(R.TutorialView(p).Completed)
 end
 report(600,'finish')
 for _,id in ipairs({'Board','Move','Sonar','Capture','Return','Choose','Income','Upgrade'}) do assert(seen[id],id) end
end

do
 local model=U.new(7)
 model.Private={Coins=199,Aquarium={UnclaimedCoins=1,CollectPreviewCoins=1},MoneyBenefit={Multiplier=1},
  Tutorial={Id='Upgrade',Target='BoardingPoint',Offer={Cost=200,Id='DriveFin'}}}
 assert(model:tutorial().Target=='OwnRegister')
 model.Private.MoneyBenefit.Checking=true
 assert(model:tutorial().Target=='BoardingPoint')
 model.Private.MoneyBenefit.Checking=false;model.Private.Aquarium.UnclaimedCoins=0
 assert(model:tutorial().CoinsNeeded==1)
 model.Private.Tutorial={Id='Income',Target='OwnRegister'}
 assert(model:tutorial().Explore)
end
