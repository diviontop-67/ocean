--!nonstrict
-- Exact historical conservation plus real stored mass -> sale value.
local C=require('../src/aquarium/AquariumCatalog')
local P=require('../src/aquarium/AquariumProfile')
local R=require('../src/aquarium/AquariumRules')
local expected={
 PEBBLEFIN={1500,2000,2600,53},
 DARTFIN={2250,3000,3900,97},
 BRISTLEBACK={3375,4500,5850,183},
 NEEDLEFIN={3000,4000,5200,227},
 ANCHORJAW={4500,6000,7800,243},
 GLOWGILL={2625,3500,4550,267},
 ZEBRAANGELFISH={1800,2400,3120,83},
 MIREMAW={180000,240000,312000,0},
}
local names={'Small','Standard','Large'}
local n=0;local function ck(v) n+=1;assert(v,'weight/economy check '..n)end
local function cost(base,k)return math.floor(base*({.90,1,1.12})[k]+.5)end
for id,row in pairs(expected)do
 local lim=C.SpeciesWeightLimits(id)
 ck(lim and lim.MinGrams==row[1] and lim.StandardGrams==row[2] and lim.MaxGrams==row[3] and lim.Sellable==(row[4]>0))
 ck(C.Species[id].Coins==row[4])
 for k,size in ipairs(names)do
  local w=C.SpecimenMassGrams(id,size,1,nil)
  ck(w==row[k])
  local price=C.SpecimenWeightSaleCoins(id,size,1,nil,w)
  ck(price==(if row[4]>0 then cost(row[4],k) else nil))
  ck(C.SpecimenWeightSaleCoins(id,size,1,nil,w+1)==nil)
  ck(C.SpecimenWeightSaleCoins(id,size,1,nil,w-1)==nil)
  ck(C.SpecimenWeightSaleCoins(id,size,1,nil,0/0)==nil)
  ck(C.SpecimenWeightSaleCoins(id,size,1,nil,math.huge)==nil)
  ck(C.SpecimenWeightSaleCoins(id,size,1,nil,nil)==nil)
  ck(C.SpecimenWeightSaleCoins(id,size,1,nil,tostring(w))==nil)
 end
 if row[4]>0 then
  ck(cost(row[4],1)<cost(row[4],2) and cost(row[4],2)<cost(row[4],3))
  -- Every legal one-to-seven mixed histogram preserves actual member
  -- prices, rejects a falsified weight and never doubles a token.
  for small=0,7 do for standard=0,7-small do for large=0,7-small-standard do
   local counts={small,standard,large};local count=small+standard+large
   if count>1 then
    local hist=small..'/'..standard..'/'..large
    local mass=small*row[1]+standard*row[2]+large*row[3]
    local coins=small*cost(row[4],1)+standard*cost(row[4],2)+large*cost(row[4],3)
    for i,size in ipairs(names)do
     if counts[i]>0 then
      ck(C.SpecimenWeightSaleCoins(id,size,count,hist,mass)==coins)
      ck(C.SchoolSaleCoins(id,size,count,hist)==coins)
      ck(C.SpecimenWeightSaleCoins(id,size,count,hist,mass+1)==nil)
     else
      ck(C.SpecimenWeightSaleCoins(id,size,count,hist,mass)==nil)
     end
    end
   end
  end end end
 end
end
ck(C.SpeciesWeightLimits('missing')==nil)
-- Real accepted owner actions from historical-compatible durable weights.
-- Perfect vs Secure quality is descriptive only, never a mutation or price bonus.
local at=1700600000
for _,quality in ipairs({'Secure','Perfect'})do
 for i,size in ipairs(names)do
  local p=P.New(7,at)
  local ok,result=R.SecureSpecimen(p,'PEBBLEFIN',size,'GUPPY-01',1,quality,at)
  ck(ok and result.MassGrams==expected.PEBBLEFIN[i])
  ck((P.Validate(p,7)))
  ck(R.Unload(p,at))
  local s=p.Specimens[result.SpecimenId]
  ck(R.SpecimenPrice(s)==cost(53,i))
  ck(R.View(p,at).Specimens[s.Id].SaleCoins==cost(53,i))
  local original=p.Coins
  local tampered=P.Copy(p);tampered.Specimens[s.Id].MassGrams+=1
  ck(not P.Validate(tampered,7));ck(R.SpecimenPrice(tampered.Specimens[s.Id])==nil)
  local sold,sale=R.ApplyOwner(p,'Sell',{SpecimenId=s.Id,Confirm=true},at)
  ck(sold and sale.CoinsAwarded==cost(53,i) and p.Coins==original+cost(53,i) and p.Specimens[s.Id]==nil)
  ck(not R.ApplyOwner(p,'Sell',{SpecimenId=s.Id,Confirm=true},at))
  ck(p.Coins==original+cost(53,i))
 end
end
print('Species-specific exact weight pricing and historical economy: '..n..' assertions')
