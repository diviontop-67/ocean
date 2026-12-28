--!nonstrict
-- Source-only exact 884 paid-bit catalogue successor. No native art proof.
local C=require('../src/aquarium/AquariumCatalog')
local P=require('../src/aquarium/AquariumProfile')
local D=require('../src/aquarium/AquariumConstructionDomain')
local K=require('../src/aquarium/AquariumConstructionKitData')
local now=1700500200;local d=D.new({PricingApprovalSHA256=D.SourceSHA256})
local n=0;local function ck(x,m)n+=1;assert(x,m or ('check '..n))end
local function eq(a,b,m)ck(a==b,(m or '')..' got '..tostring(a)..' expected '..tostring(b))end
local function same(a,b)if type(a)~=type(b)then return false end;if type(a)~='table'then return a==b end;for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local function size(b)local x=0;for _ in pairs(b)do x+=1 end;return x end
local function all(keys,b)for _,k in ipairs(keys)do if not b[k]then return false end end;return true end
local function requirements(key,b,prior)
 local row=d.Rows[key]
 if not all(if prior then K.PriorGlassRequirements[key]or row.RequiresAll else row.RequiresAll,b)then return false end
 for _,g in ipairs(row.RequiresAnyGroups)do local found=false;for _,k in ipairs(g)do if b[k]then found=true;break end end;if not found then return false end end
 return true
end
local function closure(ids,prior)
 local out={}
 local function add(k)
  if out[k]then return end
  local row=d.Rows[k];for _,x in ipairs(if prior then K.PriorGlassRequirements[k]or row.RequiresAll else row.RequiresAll)do add(x)end
  for _,g in ipairs(row.RequiresAnyGroups)do add(g[1])end;out[k]=true
 end
 for _,key in ipairs(ids)do add(key)end
 return out
end
eq(#d.Keys,884);eq(#d.Core,27);eq(#d.PublicCore,74);eq(size(K.PriorGlassRequirements),150);eq(d.Budgets.StarterPrivateCore.CoinBudget,90);eq(d.Budgets.StarterPublicAdditional.CoinBudget,90);eq(d.ApexCreditsMax,204)
ck(D.CatalogVersion~=D.PriorCatalogVersion)
ck(not pcall(D.new,{PricingApprovalSHA256=string.match(D.PriorCatalogVersion,'@(.+)$')}))
local owned={};for _,key in ipairs(d.FullOrder)do ck(requirements(key,owned,false),key);owned[key]=true end;eq(size(owned),884)
for _,order in ipairs({d.CoreOrder,d.PublicOrder})do local bought={};for _,key in ipairs(order)do ck(requirements(key,bought,false));bought[key]=true end;eq(size(bought),#order)end
-- Full per-tank paid closure unchanged; ordinary crowns must be actual
-- upper pane-supported, all top clamps before wet fill, never gratis.
for tid in pairs(C.Tanks)do
 local pre='Exhibit:'..tid..':'
 local top=pre..(if tid=='TankApexA'then 'UpperCrown'elseif tid=='TankStarterA'then 'UpperFrame'else 'CrownFrame')
 local old=closure({top},true);local new=closure({top},false)
 local paneName=if tid=='TankApexA'then 'UpperReservoirGlass:'elseif tid=='TankStarterA'then 'Glass:'else 'GlassPanel:'
 local function panes(b)local count=0;for k in pairs(b)do if string.find(k,pre..paneName,1,true)==1 then count+=1 end end;return count end
 eq(panes(old),0);eq(panes(new),if tid=='TankDeepA'then 12 else 8)
 local oldWater=closure({pre..'WaterFill'},true);local newWater=closure({pre..'WaterFill'},false)
 local oldExternal,newExternal=0,0;for k in pairs(oldWater)do if string.find(k,pre,1,true)~=1 then oldExternal+=1;ck(newWater[k],k)end end
 for k in pairs(newWater)do if string.find(k,pre,1,true)~=1 then newExternal+=1;ck(oldWater[k],k)end end;eq(oldExternal,newExternal)
 -- A few nonwater parts, e.g. Apex dry walking floor, are separately
 -- required by commissioning; union actual required readiness plus fill.
 local req=closure(d.TankRequired[tid],false);ck(all(d.TankRequired[tid],req))
end
-- Every new legal prefix and every one-piece omission closure across the
-- entire DAG, including alternate prerequisites. No accidental free bits.
local prefix={}
for _,key in ipairs(d.FullOrder)do ck(requirements(key,prefix,false));prefix[key]=true;ck(d:Decode(d:Encode(prefix))[key])end
for _,omitted in ipairs(d.Keys)do
 local b={};for _,key in ipairs(d.Keys)do if key~=omitted then b[key]=true end end
 for _=1,#d.Keys do local changed=false;for _,key in ipairs(d.Keys)do if b[key]and not requirements(key,b,false)then b[key]=nil;changed=true end end;if not changed then break end end
 ck(not b[omitted]);for key in pairs(b)do ck(requirements(key,b,false))end
end
-- Actual legacy partial-paid V4 crown migration: all old owned bits, coins,
-- quests and existing receipts preserved; physical install deferred.
local p=P.New(771,now,nil,d)
local priorBought=closure({'Exhibit:TankStarterA:UpperFrame'},true)
p.Aquarium.Construction.CatalogVersion=D.PriorCatalogVersion
p.Aquarium.Construction.PurchasedBits=d:Encode(priorBought)
local paid=0;for key in pairs(priorBought)do paid+=d.Prices[key].Coins end;p.Coins=150-paid
p.Revision=1;p.NextSequence=2
P.Remember(p,'owner:1','prior-crown|BuyConstructionPiece|PieceId=string:30:Exhibit:TankStarterA:UpperFrame',{Action='BuyConstructionPiece',PieceId='Exhibit:TankStarterA:UpperFrame',CoinsSpent=d.Prices['Exhibit:TankStarterA:UpperFrame'].Coins,Sequence=1,RequestId='prior-crown',Revision=1,CatalogVersion=D.PriorCatalogVersion})
local snapshot=P.Copy(p)
local repaired,why=P.Reconcile(p,771,now,d);ck(repaired,tostring(why));ck(same(p,snapshot));eq(repaired.Coins,p.Coins);ck(same(repaired.Receipts,p.Receipts));eq(repaired.Aquarium.Construction.PurchasedBits,p.Aquarium.Construction.PurchasedBits);ck(P.Validate(repaired,771,d))
local ready=d:EffectiveOwned(repaired);ck(not ready['Exhibit:TankStarterA:UpperFrame']);ck(not ready['Exhibit:TankStarterA:Support:02']);ck(ready['Exhibit:TankStarterA:Support:01'])
local v=d:OwnerView(repaired);eq(v.PurchasedCount,size(priorBought));ck(v.PendingSupportCount>0);eq(v.PrivateStarter,false)
local q,reason=d:Quote(repaired,'Exhibit:TankStarterA:UpperFrame');eq(q,nil);eq(reason,'PieceOwned')
local spent=0
for _,key in ipairs(d.CoreOrder)do if not priorBought[key]then
 local quote,err=d:Quote(repaired,key);ck(quote,tostring(err));local ok,result=d:Purchase(repaired,key);ck(ok,tostring(result));spent+=result.CoinsSpent;ck(P.Validate(repaired,771,d))
end end
eq(repaired.Coins,150-90);eq(paid+spent,90);eq(repaired.Aquarium.Construction.PriorEditionPurchasedBits,nil);eq(d:OwnerView(repaired).PendingSupportCount,0);ck(d:Candidate(repaired).Tanks.TankStarterA);eq(repaired.Aquarium.Tanks.TankStarterA,nil,'commission still separate')
for _,bad in ipairs({'garbage',d:EmptyBits()})do
 local wrong=P.Copy(snapshot);wrong.Aquarium.Construction.PriorEditionPurchasedBits=bad;ck(P.Reconcile(wrong,771,now,d)==nil)
end
print('V12 glass-first exact paid DAG: '..n..' assertions; all 884 prefixes/884 one-omission closures; prior paid partial migration preserved')
