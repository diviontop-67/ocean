--!nonstrict
-- Optional earned post-core aquarium accreditation. This deliberately leaves
-- all original first-session and six-room progression prices/rates unchanged.
-- Currency is imaginary Coins only. One explicit purchased rank at a time.
local diskRequire=require
local O=if script and script.Parent then require(script.Parent.AquariumTankOccupancy)else diskRequire('./AquariumTankOccupancy')
local G={}
G.MaxCoins=1000000000000
G.BaseTicket=3
local tiers={
 {Name="Regional Discovery Centre",Cost=18000,Ticket=18,Visitors=1800,Diversity=4},
 {Name="Marine Research Centre",Cost=100000,Ticket=120,Visitors=4000,Diversity=5},
 {Name="National Oceanarium",Cost=650000,Ticket=900,Visitors=7000,Diversity=5,Apex=true},
 {Name="Ocean Conservation Institute",Cost=4500000,Ticket=6500,Visitors=11000,Diversity=6,Apex=true},
 {Name="International Marine Sanctuary",Cost=32000000,Ticket=48000,Visitors=17000,Diversity=6,Apex=true},
 {Name="World Ocean Research Campus",Cost=230000000,Ticket=360000,Visitors=24000,Diversity=6,Apex=true},
 {Name="Global Ocean Landmark",Cost=1700000000,Ticket=2700000,Visitors=35000,Diversity=7,Apex=true},
}
for _,t in ipairs(tiers)do table.freeze(t)end
G.Tiers=table.freeze(tiers)
G.RequiredRooms=table.freeze({"StarterHall","ReefWing","RiverGallery","BrineGallery","DeepDome"})
local function integer(v,a,b)return type(v)=="number"and v==math.floor(v)and v>=a and v<=b end
function G.ValidTier(rank)return integer(rank,0,#tiers)end
function G.GetTier(p)
 local rank=p.Aquarium and p.Aquarium.Accreditation
 return if G.ValidTier(rank) then rank else 0
end
function G.Ticket(p)
 local row=tiers[G.GetTier(p)]
 return row and row.Ticket or G.BaseTicket
end
function G.ForecastMultiplier(p)return G.Ticket(p)/G.BaseTicket end
-- Bounded integer wallet: never return a value beyond the profile's accepted
-- range. Compute using remaining room, avoiding overflow before clamp.
function G.AddCoins(current,award)
 assert(integer(current,0,G.MaxCoins),"invalid coin balance")
 assert(integer(award,0,9007199254740991),"invalid earned coin amount")
 local actual=math.min(G.MaxCoins-current,award)
 return current+actual,actual
end
function G.View(p)
 local rank=G.GetTier(p);local nextTier=tiers[rank+1]
 local now=tiers[rank]
 local view={Tier=rank,Name=now and now.Name or "Local Aquarium",
  Ticket=G.Ticket(p),MaxTier=#tiers,MaxCoins=G.MaxCoins,CanBuy=false,Missing={}}
 if not nextTier then return view end
 local a=p.Aquarium
 view.NextTier=rank+1;view.NextName=nextTier.Name;view.Cost=nextTier.Cost;view.NextTicket=nextTier.Ticket
 local function need(kind,current,required)
  if current<required then table.insert(view.Missing,{Kind=kind,Current=current,Required=required})end
 end
 local rooms=0
 for _,name in ipairs(G.RequiredRooms)do if a.Rooms[name]==true then rooms+=1 end end
 need("Rooms",rooms,#G.RequiredRooms)
 local variety={};local diversity=0;local apex=false
 -- Physical tank assignment and current exact banked/exhibited record matter;
 -- never count captured-in-voyage fish, duplicate rows or client-supplied stats.
 for tankId,tank in pairs(a.Tanks)do
  for _,sid in ipairs(O.ReadIds(tank)or {})do
  local s=p.Specimens[sid]
  if s and s.Location=="Exhibited" and s.TankId==tankId and type(s.SpeciesId)=="string"then
   if not variety[s.SpeciesId]then variety[s.SpeciesId]=true;diversity+=1 end
   if s.SpeciesId=="MIREMAW"and a.Rooms.ApexHall==true and p.Milestones.MiremawRewardBanked==true then apex=true end
  end
  end
 end
 need("SpeciesOnDisplay",diversity,nextTier.Diversity)
 need("LifetimeVisitors",a.LifetimeVisitors,nextTier.Visitors)
 if nextTier.Apex then need("ApexExhibit",if apex then 1 else 0,1)end
 need("Coins",p.Coins,nextTier.Cost)
 view.CanBuy=#view.Missing==0
 return view
end
-- Pure authoritative mutation on a validated candidate profile. Caller MUST
-- accrue up to purchase time at old rate, durable commit, and dedupe receipt.
function G.Purchase(p,expectedTier)
 local view=G.View(p)
 if not view.NextTier then return false,"MaxAccreditation" end
 if expectedTier~=view.NextTier then return false,"StaleAccreditationQuote" end
 if not view.CanBuy then return false,"AccreditationRequirements" end
 p.Coins-=view.Cost
 p.Aquarium.Accreditation=view.NextTier
 return true,{CoinsSpent=view.Cost,Accreditation=view.NextTier,Ticket=view.NextTicket,Name=view.NextName}
end
return table.freeze(G)
