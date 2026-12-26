local Growth=require("../src/aquarium/LateAquariumGrowth")
local checks=0
local function check(v,label) checks+=1;assert(v,label)end
local function newProfile()
 return {Coins=150,Aquarium={Accreditation=0,LifetimeVisitors=0,Rooms={StarterHall=true},Tanks={}},Specimens={},Milestones={}}
end
local p=newProfile()
check(Growth.Ticket(p)==3,"base unchanged")
check(not Growth.View(p).CanBuy,"starter locked")
check(not Growth.Purchase(p,1),"starter cannot buy")
check(p.Coins==150,"no mutation locked")
check(Growth.GetTier({Aquarium={}})==0,"legacy additive tier")
for _,r in ipairs({-1,0.5,8,math.huge,0/0})do check(not Growth.ValidTier(r),"invalid tier")end
for _,room in ipairs(Growth.RequiredRooms)do p.Aquarium.Rooms[room]=true end
local ids={"PEBBLEFIN","DARTFIN","BRISTLEBACK","NEEDLEFIN","ANCHORJAW","GLOWGILL","MIREMAW"}
for i,id in ipairs(ids)do
 local tankId="Tank"..i
 local sId="Specimen"..i
 p.Aquarium.Tanks[tankId]={SpecimenId=sId}
 p.Specimens[sId]={SpeciesId=id,TankId=tankId,Location="Exhibited"}
end
p.Aquarium.Rooms.ApexHall=true;p.Milestones.MiremawRewardBanked=true
-- Simulated earned aquarium at an intentionally illustrative constant 35
-- visitors/minute. No free wallet seeding; purchase each subsequent tier only
-- once real earned visits and Coins meet its exact thresholds.
local minutes=0
local revenueMilestones={}
local peak=0
while Growth.GetTier(p)<#Growth.Tiers do
 minutes+=1
 assert(minutes<10000,"growth bounded")
 p.Aquarium.LifetimeVisitors+=35
 p.Coins=Growth.AddCoins(p.Coins,35*Growth.Ticket(p))
 peak=math.max(peak,p.Coins)
 local view=Growth.View(p)
 if view.CanBuy then
  local old=p.Coins;local rate=Growth.Ticket(p)
  check(not Growth.Purchase(p,view.NextTier+1),"reject skip")
  local ok,result=Growth.Purchase(p,view.NextTier)
  check(ok,"earned next tier")
  check(p.Coins==old-view.Cost,"exact explicit spend")
  check(result.Ticket>rate,"income grows")
  check(not Growth.Purchase(p,view.NextTier),"stale quote cannot repeat")
  table.insert(revenueMilestones,{Minute=minutes,Rank=result.Accreditation,Ticket=result.Ticket,Cost=result.CoinsSpent})
 end
end
check(peak>=1e9,"earned billions")
check(Growth.Ticket(p)==2700000,"top rank")
check(not Growth.Purchase(p,8),"cannot overbuy")
local wallet,actual=Growth.AddCoins(Growth.MaxCoins-17,200)
check(wallet==Growth.MaxCoins and actual==17,"wallet cap exact")
wallet,actual=Growth.AddCoins(Growth.MaxCoins,10000000)
check(wallet==Growth.MaxCoins and actual==0,"full wallet stays usable")
for _,row in ipairs(revenueMilestones)do print(string.format("tier %d at minute %d cost %d ticket %d",row.Rank,row.Minute,row.Cost,row.Ticket))end
print(string.format("PASS late aquarium growth %d checks; illustrative steady 35 visitors/min reaches tier 7 in %d minutes, peak wallet %d",checks,minutes,peak))
