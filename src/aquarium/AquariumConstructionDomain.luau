--!nonstrict
-- Server-only pure granular construction domain. No native IDs, DataStore,
-- remote handler or client authority. Caller must explicitly enable matching
-- verified native world/binding and approved pricing edition before admission.
local offlineRequire:any=require -- local Lune source harness only
local C=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('AquariumCatalog'))else offlineRequire('./AquariumCatalog')
local Kit=if script and script.Parent then require(script.Parent:WaitForChild('AquariumConstructionKitData'))else require('./AquariumConstructionKitData')
local M={};M.__index=M
M.BaseSourceSHA256=Kit.SourceSHA256
M.SourceSHA256=Kit.EditionSHA256
M.SupportDependencySHA256=Kit.SupportDependencySHA256
M.CatalogVersion=Kit.Version..'@'..Kit.EditionSHA256
M.SchemaVersion=4
M.PriorCatalogVersion='Unified68x70_GranularDesignV2@8b29ff30d14f62c3cb3232b8b64bd3dbe6de097d6418bc64b95b3fa5e6bc7c7c'
local rooms={'StarterHall','ReefWing','RiverGallery','BrineGallery','DeepDome','ApexHall'}
local allowedRoom={};for _,id in ipairs(rooms)do allowedRoom[id]=true end
local ingress={StarterHall='Entry',ReefWing='Starter_Reef',RiverGallery='Reef_River',BrineGallery='Starter_Brine',DeepDome='Brine_Deep',ApexHall='Starter_Apex'}
local edges={{'Starter_Reef','StarterHall','ReefWing'},{'Starter_Brine','StarterHall','BrineGallery'},{'Starter_Apex','StarterHall','ApexHall'},{'Reef_River','ReefWing','RiverGallery'},{'Brine_Deep','BrineGallery','DeepDome'},{'River_Apex_Rear','RiverGallery','ApexHall'},{'Apex_Deep_Rear','ApexHall','DeepDome'}}
local retired={BuyRoom=true,BuyTank=true,RemoveTank=true}
function M.IsRetired(action)return retired[action]==true end
local function int(n,lo,hi)return type(n)=='number'and n==math.floor(n)and n>=lo and n<=hi end
local function id(v)return type(v)=='string'and #v>=1 and #v<=100 and string.match(v,'^[%w_%.:/%-]+$')~=nil end
local function size(t)local n=0;for _ in pairs(t)do n+=1 end;return n end
local function copy(v)if type(v)~='table'then return v end;local a={};for k,x in pairs(v)do a[k]=copy(x)end;return a end
local function sorted(t)local o={};for k in pairs(t)do o[#o+1]=k end;table.sort(o);return o end
local function set(v)local o={};for _,x in ipairs(v)do o[x]=true end;return o end
local function all(rows,owned)for _,x in ipairs(rows)do if not owned[x]then return false end end;return true end
local function add(s,a)for _,x in ipairs(a)do s[x]=true end end
local function includes(t,v)for _,x in ipairs(t)do if x==v then return true end end;return false end
local function trueMap(t,allowed,max)
 if type(t)~='table'then return false end;local n=0;for k,v in pairs(t)do n+=1;if n>max or not allowed[k]or v~=true then return false end end;return true
end
local function only(t,fields,max)
 if type(t)~='table'then return false end;local n=0;for k in pairs(t)do n+=1;if n>max or not fields[k]then return false end end;return true
end
local function water(v)return v=='Freshwater'or v=='Saltwater'end
local function paidFor(r,o)
 if not all(r.RequiresAll,o)then return false end
 for _,g in ipairs(r.RequiresAnyGroups)do local yes=false;for _,x in ipairs(g)do if o[x]then yes=true;break end end;if not yes then return false end end
 return true
end
local function roomEntitled(p,id)
 if id=='StarterHall'then return true end
 if id=='ApexHall'then return p.Milestones.MiremawRewardBanked==true and p.Milestones.Miremaw==true and p.Trophies.MiremawKeeper==true end
 local d=C.Rooms[id];return d~=nil and p.Aquarium.Level>=d.Level and(not d.Requires or p.Aquarium.Rooms[d.Requires]==true)and(not d.Survey or p.Milestones[d.Survey]==true)
end
local function occupiedRoom(p,row)
 for _,r in ipairs(row.Rooms)do if p.Aquarium.Rooms[r]==true or roomEntitled(p,r)then return true end end;return false
end
function M.new(opts)
 -- This edition is deliberately not automatically enabled. The design
 -- budgets are provisional; explicit exact server pricing approval and a
 -- separate verified native world runtime are required before production.
 assert(type(opts)=='table'and opts.PricingApprovalSHA256==Kit.EditionSHA256,'ConstructionPricingApprovalRequired')
 assert(Kit.SourceSHA256=='909f62b205223d3e58fff00efe606811cd6a839f8da880a0935d31d42935f604'and Kit.EditionSHA256=='8f8c019e49eb1458316e1ca3eee775b2d0e85d8e33ed2e3ab22bce6f6c06a12b' and Kit.GlassSupportReorderSHA256=='4b06b6cc4b76eea4447ed409279ba2cd460fe25819191b0030d8feb507ebb13e' and Kit.SupportDependencySHA256=='ada26c19012b05ccea60dc3277d8f1632f9c3200bc8a40c6a8432570fd3d5b9e'and Kit.ExactLayoutSHA256=='76acccfe5f6b9dd0954e4091b9864b72554daeba46b87db50a2b1c1c24e33879'and C.SchemaVersion==3 and C.StartCoins==150)
 local self=setmetatable({Rows={},Keys=sorted(Kit.Rows),Index={},Prices={},Groups={},Budgets={},RoomSafe=copy(Kit.RoomSafe),TankRequired=copy(Kit.TankRequired),TankAll=copy(Kit.TankAll),ApexDry=copy(Kit.ApexDry),Portal=copy(Kit.Portal),Core=copy(Kit.Core),PublicCore=copy(Kit.PublicCore),FullOrder=copy(Kit.FullOrder),CoreOrder=copy(Kit.CoreOrder),PublicOrder=copy(Kit.PublicOrder),ApexCreditsMax=0,RoomCompleteRequired={}},M)
 assert(#self.Keys==884 and #self.Core==27 and #self.PublicCore==74 and #self.FullOrder==884)
 self.HexLength=math.ceil(#self.Keys/4);self.TankKeys=sorted(C.Tanks);self.PortalKeys=sorted(self.Portal)
 local core,pub=set(self.Core),set(self.PublicCore)
 for i,key in ipairs(self.Keys)do
  local v=Kit.Rows[key];assert(id(key)and type(v.Category)=='string'and #v.Rooms>0 and #v.Rooms<=6 and #v.RequiresAll<=100 and #v.RequiresAnyGroups<=16)
  local row=copy(v);row.Id=key;row.Apex=includes(row.Rooms,'ApexHall')
  for _,r in ipairs(row.Rooms)do assert(allowedRoom[r])end;for _,x in ipairs(row.RequiresAll)do assert(Kit.Rows[x]and x~=key)end
  for _,g in ipairs(row.RequiresAnyGroups)do assert(#g>0);for _,x in ipairs(g)do assert(Kit.Rows[x]and x~=key)end end
  if row.TankId then assert(C.Tanks[row.TankId]and includes(row.Rooms,C.Tanks[row.TankId].RoomId))end
  if row.Apex then self.ApexCreditsMax+=1 end
  local payment=nil;if row.TankId=='TankStarterC'then payment='OptionalStarterC'else for _,r in ipairs(rooms)do if includes(row.Rooms,r)then payment=r;break end end end
  assert(payment);row.BudgetGroup=payment
  if payment=='StarterHall'then payment=if core[key]then 'StarterPrivateCore'elseif pub[key]then 'StarterPublicAdditional'else 'StarterRemainder'end
  if core[key]then assert(payment=='StarterPrivateCore')end;if pub[key]then assert(payment=='StarterPrivateCore'or payment=='StarterPublicAdditional')end
  self.Rows[key]=row;self.Index[key]=i;self.Groups[payment]=self.Groups[payment]or {};table.insert(self.Groups[payment],key)
 end
 assert(self.ApexCreditsMax==204)
 local marks={};local function dfs(key)if marks[key]==2 then return end;assert(marks[key]~=1,'ConstructionCycle');marks[key]=1;local r=self.Rows[key];for _,x in ipairs(r.RequiresAll)do dfs(x)end;for _,g in ipairs(r.RequiresAnyGroups)do for _,x in ipairs(g)do dfs(x)end end;marks[key]=2 end
 for _,key in ipairs(self.Keys)do dfs(key)end
 local function order(a,expected)local b={};for _,key in ipairs(a)do assert(self.Rows[key]and not b[key]and paidFor(self.Rows[key],b),'ConstructionOrder');b[key]=true end;assert(size(b)==#expected and all(expected,b))end
 order(self.FullOrder,self.Keys);order(self.CoreOrder,self.Core);order(self.PublicOrder,self.PublicCore)
 -- Provisional isolated policy from verified feasibility prototype. Positive
 -- coin budgets aggregate 90 + 90; ordinary expansion budgets unchanged.
 local budget={StarterPrivateCore=90,StarterPublicAdditional=90,StarterRemainder=#self.Groups.StarterRemainder,OptionalStarterC=C.OptionalTanks.TankStarterC.Cost}
 for _,r in ipairs(rooms)do if r~='StarterHall'and r~='ApexHall'then budget[r]=C.Rooms[r].Cost end end
 for g,ids in pairs(self.Groups)do
  table.sort(ids)
  if g=='ApexHall'then for _,key in ipairs(ids)do assert(self.Rows[key].Apex);self.Prices[key]={Coins=0,BossCredit=1,Group=g}end;self.Budgets[g]={CoinBudget=0,CreditEligibleRows=#ids}
  else local total=budget[g];assert(int(total,#ids,1e9));local q=math.floor(total/#ids);local rem=total%#ids;local s=0
   for i,key in ipairs(ids)do local n=q+(if i<=rem then 1 else 0);assert(n>=1);self.Prices[key]={Coins=n,BossCredit=if self.Rows[key].Apex then 1 else 0,Group=g};s+=n end
   assert(s==total);self.Budgets[g]={CoinBudget=total,Rows=#ids}
  end
 end
 for _,rid in ipairs(rooms)do
  local required=set(self.RoomSafe[rid]);add(required,self.Portal[ingress[rid]])
  if rid=='StarterHall'then for _,k in ipairs({'Service:ReceptionBase','Service:ReceptionCounterTop','Service:RegisterDevice','Service:RegisterLight'})do required[k]=true end end
  self.RoomCompleteRequired[rid]=sorted(required)
 end
 -- Deep immutable server catalogue as one private bounded value.
 local function freeze(t)if type(t)~='table'or table.isfrozen(t)then return end;for _,v in pairs(t)do freeze(v)end;table.freeze(t)end
 freeze(self);return self
end
function M:EmptyBits()return string.rep('0',self.HexLength)end
function M:Decode(bits)
 if type(bits)~='string'or #bits~=self.HexLength or string.find(bits,'[^0-9a-f]')then return nil end
 local owned={};for j=1,self.HexLength do local n=tonumber(string.sub(bits,j,j),16);for k=0,3 do local i=(j-1)*4+k+1;if i<=#self.Keys and bit32.band(n,2^k)~=0 then owned[self.Keys[i]]=true end end end
 return owned
end
function M:Encode(owned)
 if type(owned)~='table'then return nil end;local digits=table.create(self.HexLength,0)
 for key,v in pairs(owned)do local i=self.Index[key];if not i or v~=true then return nil end;local j=math.floor((i-1)/4)+1;digits[j]=bit32.bor(digits[j],2^((i-1)%4))end
 local out=table.create(self.HexLength);for j,n in ipairs(digits)do out[j]=string.format('%x',n)end;return table.concat(out)
end
-- A never-published earlier staged V4 may still contain a paid rim before
-- its now-required clear panes. Keep every paid bit/receipt/economy field;
-- expose only dependency-complete paid pieces for native installation.
-- A pending existing purchase is NOT a new offer, free support, or refund.
function M:EffectiveOwned(p,owned)
 local c=p.Aquarium.Construction
 local b=owned or self:Decode(c.PurchasedBits);if not b then return nil end
 if c.PriorEditionPurchasedBits==nil then return b end
 local ready={}
 -- FullOrder is deterministic but an any-of alternative may appear later.
 -- Close over the actually bought dependencies; bounded finite fixed point.
 for _=1,#self.Keys do
  local changed=false
  for _,key in ipairs(self.FullOrder)do if b[key]and not ready[key]and paidFor(self.Rows[key],ready)then ready[key]=true;changed=true end end
  if not changed then break end
 end
 return ready
end
local function oldPaid(row,b)
 local allPrior=Kit.PriorGlassRequirements[row.Id]or row.RequiresAll
 if not all(allPrior,b)then return false end
 for _,group in ipairs(row.RequiresAnyGroups)do local found=false;for _,key in ipairs(group)do if b[key]then found=true;break end end;if not found then return false end end
 return true
end
function M:UpgradePriorEdition(p)
 local c=p.Aquarium.Construction
 if type(c)~='table'or c.CatalogVersion~=M.PriorCatalogVersion or c.PriorEditionPurchasedBits~=nil then return false,'InvalidPriorConstructionEdition'end
 local b=self:Decode(c.PurchasedBits);if not b then return false,'InvalidPurchasedBits'end
 for key in pairs(b)do if not oldPaid(self.Rows[key],b)or not occupiedRoom(p,self.Rows[key])then return false,'InvalidPriorPurchasedDependency'end end
 c.PriorEditionPurchasedBits=c.PurchasedBits;c.CatalogVersion=M.CatalogVersion
 local ready=self:EffectiveOwned(p,b);if size(ready)==size(b)then c.PriorEditionPurchasedBits=nil end
 return true
end
function M:Candidate(p,owned)
 local b=owned or self:Decode(p.Aquarium.Construction.PurchasedBits);if not b then return nil end
 if p and p.Aquarium.Construction.PriorEditionPurchasedBits then b=self:EffectiveOwned(p,b)end
 local tanks={};for tid,req in pairs(self.TankRequired)do local yes=all(req,b);if tid=='TankStarterA'then yes=yes and all(self.Core,b)end;if tid=='TankApexA'then yes=yes and all(self.ApexDry,b)end;if yes then tanks[tid]=true end end
 local complete={};for _,rid in ipairs(rooms)do if all(self.RoomCompleteRequired[rid],b)and all(C.Rooms[rid].Tanks,tanks)then complete[rid]=true end end
 local pub=copy(complete);if all(self.PublicCore,b)and tanks.TankStarterA then pub.StarterHall=true end
 return {Tanks=tanks,Complete=complete,Public=pub}
end
function M:RemainingApexCredits(p,owned)
 if not roomEntitled(p,'ApexHall')then return 0 end
 local b=owned or self:Decode(p.Aquarium.Construction.PurchasedBits);if not b then return 0 end;local n=0;for key,r in pairs(self.Rows)do if r.Apex and not b[key]then n+=1 end end;return n
end
function M:Quote(p,key,choice,owned)
 if not id(key)then return nil,'InvalidPieceId'end
 local r=self.Rows[key];if not r then return nil,'UnknownPiece'end
 local a=p.Aquarium;local c=a.Construction;if type(c)~='table'or c.CatalogVersion~=M.CatalogVersion then return nil,'GranularConstructionUnavailable'end
 local b=owned or self:Decode(c.PurchasedBits);if not b then return nil,'InvalidPurchasedBits'end
 if b[key]then return nil,'PieceOwned'end
 if not paidFor(r,self:EffectiveOwned(p,b))then return nil,'MissingPiecePrerequisite'end
 if not occupiedRoom(p,r)then return nil,'RoomEntitlementRequired'end
 if r.TankId=='TankStarterC'and (not a.Tanks.TankStarterA or a.Level<C.OptionalTanks.TankStarterC.Level)then return nil,'PrivateStarterRequired'end
 local locked=c.DeepWaterChoice
 if r.TankId=='TankDeepA'then if not locked then if not water(choice)then return nil,'WaterChoiceRequired'end elseif choice~=nil then return nil,'WaterChoiceAlreadyLocked'end
 elseif choice~=nil then return nil,'InvalidWaterChoice'end
 local price=self.Prices[key]
 if r.Apex and roomEntitled(p,'ApexHall')then return {PieceId=key,Currency='ApexConstructionCredit',Cost=1,WaterChoice=if r.TankId=='TankDeepA'and not locked then choice else nil}end
 if price.Coins<=0 then return nil,'BossRewardRequired'end
 if p.Coins<price.Coins then return nil,'InsufficientCoins'end
 return {PieceId=key,Currency='Coins',Cost=price.Coins,WaterChoice=if r.TankId=='TankDeepA'and not locked then choice else nil}
end
function M:Purchase(p,key,choice)
 local a=p.Aquarium;local c=a.Construction;local b=self:Decode(c.PurchasedBits);if not b then return false,'InvalidPurchasedBits'end
 local q,why=self:Quote(p,key,choice,b);if not q then return false,why end
 b[key]=true;local bits=self:Encode(b);if not bits then return false,'InvalidPurchasedBits'end
 c.PurchasedBits=bits;if c.PriorEditionPurchasedBits and size(self:EffectiveOwned(p,b))==size(b)then c.PriorEditionPurchasedBits=nil end;if q.WaterChoice then c.DeepWaterChoice=q.WaterChoice end
 if q.Currency=='Coins'then p.Coins-=q.Cost end
 return true,{Action='BuyConstructionPiece',PieceId=key,CoinsSpent=if q.Currency=='Coins'then q.Cost else 0,BossCreditsSpent=if q.Currency=='ApexConstructionCredit'then 1 else 0,CatalogVersion=M.CatalogVersion}
end
local fields={Version=true,CatalogVersion=true,PurchasedBits=true,MigrationKind=true,DeepWaterChoice=true,PublicRooms=true,PublicTanks=true,PriorEditionPurchasedBits=true}
function M:ValidateAquarium(p)
 local a=p.Aquarium;local c=a.Construction
 if not only(c,fields,8)or c.Version~=1 or c.CatalogVersion~=M.CatalogVersion or(c.MigrationKind~='Fresh'and c.MigrationKind~='Schema3')or(c.DeepWaterChoice~=nil and not water(c.DeepWaterChoice))then return false,'InvalidConstructionSchema'end
 if not trueMap(c.PublicRooms,allowedRoom,6)or not trueMap(c.PublicTanks,C.Tanks,10)or not trueMap(a.Rooms,allowedRoom,6)or type(a.Tanks)~='table'or size(a.Tanks)>10 then return false,'InvalidCommissionedMaps'end
 local b=self:Decode(c.PurchasedBits);if not b then return false,'InvalidPurchasedBits'end
 local prior={}
 if c.PriorEditionPurchasedBits~=nil then
  prior=self:Decode(c.PriorEditionPurchasedBits);if not prior then return false,'InvalidPriorPurchasedBits'end
  for key in pairs(prior)do if not b[key]or not oldPaid(self.Rows[key],prior)then return false,'InvalidPriorPurchasedDependency'end end
 end
 local ready=self:EffectiveOwned(p,b)
 for key in pairs(b)do if (not paidFor(self.Rows[key],b)or not ready[key])and not prior[key]then return false,'InvalidPurchasedDependency'end;if not occupiedRoom(p,self.Rows[key])then return false,'InvalidPurchasedEntitlement'end end
 local v=self:Candidate(p,b)
 for rid in pairs(a.Rooms)do if not v.Complete[rid]or not c.PublicRooms[rid]then return false,'UnprovenRoomCompletion'end;for _,tid in ipairs(C.Rooms[rid].Tanks)do if not a.Tanks[tid]or not c.PublicTanks[tid]then return false,'MissingCompletedRoomTank'end end end
 for rid in pairs(c.PublicRooms)do if not v.Public[rid]or(rid~='StarterHall'and not a.Rooms[rid])or(rid=='StarterHall'and(not a.Tanks.TankStarterA or not c.PublicTanks.TankStarterA))then return false,'UnprovenPublicRoom'end end
 for tid,t in pairs(a.Tanks)do if not C.Tanks[tid]or not v.Tanks[tid]or type(t)~='table'then return false,'UnprovenTankCommission'end;if tid=='TankDeepA'and t.WaterType~=c.DeepWaterChoice then return false,'ChangedDeepWater'end end
 for tid in pairs(c.PublicTanks)do if not a.Tanks[tid]or not c.PublicRooms[C.Tanks[tid].RoomId]then return false,'UnprovenPublicTank'end;if C.Tanks[tid].RoomId=='StarterHall'and tid~='TankStarterA'and not a.Rooms.StarterHall then return false,'UnprovenPartialPublicTank'end end
 local deep=false;for key in pairs(b)do if self.Rows[key].TankId=='TankDeepA'then deep=true;break end end;if deep~=(c.DeepWaterChoice~=nil)then return false,'OrphanDeepWaterChoice'end
 return true
end
function M:InitializeFresh(p)
 p.SchemaVersion=M.SchemaVersion;local a=p.Aquarium;a.Rooms={};a.Tanks={};a.Construction={Version=1,CatalogVersion=M.CatalogVersion,MigrationKind='Fresh',PurchasedBits=self:EmptyBits(),PublicRooms={},PublicTanks={}}
 return p
end
function M:MigrateLegacy(p)
 assert(p.SchemaVersion==C.SchemaVersion and p.Aquarium.Construction==nil)
 local a=p.Aquarium;local b={}
 for key,row in pairs(self.Rows)do local yes=false;for _,rid in ipairs(row.Rooms)do if a.Rooms[rid]then yes=true;break end end;if yes and(row.TankId~='TankStarterC'or a.Tanks.TankStarterC~=nil)then b[key]=true end end
 for key in pairs(b)do if not paidFor(self.Rows[key],b)then return nil,'LegacyEntitlementDependencyConflict' end end
 local pubtanks={};for tid in pairs(a.Tanks)do pubtanks[tid]=true end
 a.Construction={Version=1,CatalogVersion=M.CatalogVersion,MigrationKind='Schema3',PurchasedBits=self:Encode(b),DeepWaterChoice=a.Tanks.TankDeepA and a.Tanks.TankDeepA.WaterType or nil,PublicRooms=copy(a.Rooms),PublicTanks=pubtanks}
 p.SchemaVersion=M.SchemaVersion;return p
end
local proofFields={OwnerUserId=true,Generation=true,PlotId=true,Revision=true,CatalogVersion=true,TemporaryBarriersVerified=true,PrivateTanks=true,PublicRooms=true,CompleteRooms=true,PublicTanks=true,Doors=true}
function M:ValidateProofShape(proof)
 return only(proof,proofFields,11)and int(proof.OwnerUserId,1,9007199254740991)and int(proof.Generation,1,1e12)and id(proof.PlotId)and int(proof.Revision,0,1e12)and proof.CatalogVersion==M.CatalogVersion and proof.TemporaryBarriersVerified==true and trueMap(proof.PrivateTanks,C.Tanks,10)and trueMap(proof.PublicRooms,allowedRoom,6)and trueMap(proof.CompleteRooms,allowedRoom,6)and trueMap(proof.PublicTanks,C.Tanks,10)and trueMap(proof.Doors,self.Portal,8)
end
local function mask(keys,map)local n=0;for i,k in ipairs(keys)do if map[k]then n+=2^(i-1)end end;return n end
function M:ProofFingerprint(proof)
 if not self:ValidateProofShape(proof)then return nil end
 return {Revision=proof.Revision,Private=mask(self.TankKeys,proof.PrivateTanks),PublicRooms=mask(rooms,proof.PublicRooms),Complete=mask(rooms,proof.CompleteRooms),PublicTanks=mask(self.TankKeys,proof.PublicTanks),Doors=mask(self.PortalKeys,proof.Doors),CatalogVersion=M.CatalogVersion}
end
function M:VerifiedPublicConnectivity(proof,bits)
 if not self:ValidateProofShape(proof)then return false end
 local b=self:Decode(bits);if not b then return false end
 local candidate=self:Candidate(nil,b);local pu,doors=proof.PublicRooms,proof.Doors
 local connected={};if pu.StarterHall and candidate.Public.StarterHall and doors.Entry and all(self.Portal.Entry,b)then connected.StarterHall=true end
 for _=1,6 do for _,l in ipairs(edges)do local d,x,y=l[1],l[2],l[3];if pu[x]and pu[y]and candidate.Public[x]and candidate.Public[y]and doors[d]and all(self.Portal[d],b)and(connected[x]or connected[y])then connected[x]=true;connected[y]=true end end end
 for rid in pairs(pu)do if not connected[rid]then return false end end
 return true
end
function M:Commission(p,proof)
 if not self:ValidateProofShape(proof)or proof.OwnerUserId~=p.OwnerUserId or proof.Revision~=p.Revision then return false,'StaleInstalledRevision'end
 local a=p.Aquarium;local c=a.Construction;local b=self:Decode(c.PurchasedBits);if not b then return false,'InvalidPurchasedBits'end
 local candidate=self:Candidate(p,b);local ta,pu,co,pt=proof.PrivateTanks,proof.PublicRooms,proof.CompleteRooms,proof.PublicTanks
 if not self:VerifiedPublicConnectivity(proof,self:Encode(self:EffectiveOwned(p,b)))then return false,'NoVerifiedPublicRoute'end
 local tanks=copy(a.Tanks);local completed=copy(a.Rooms);local publicRooms=copy(c.PublicRooms);local publicTanks=copy(c.PublicTanks)
 local newTanks,newRooms,newPub,newPubTanks={},{},{},{}
 for tid in pairs(ta)do if not candidate.Tanks[tid]then return false,'TankNotPaidReady'end;if not tanks[tid]then tanks[tid]=copy(C.Tanks[tid]);if tid=='TankDeepA'then tanks[tid].WaterType=c.DeepWaterChoice end;newTanks[tid]=true end end
 for rid in pairs(pu)do if not candidate.Public[rid]or(rid~='StarterHall'and not(co[rid]or completed[rid]))then return false,'RoomNotPaidReady'end;if not publicRooms[rid]then publicRooms[rid]=true;newPub[rid]=true end end
 for tid in pairs(pt)do if not tanks[tid]or not ta[tid]or not publicRooms[C.Tanks[tid].RoomId]then return false,'PublicTankNotReady'end;if not publicTanks[tid]then publicTanks[tid]=true;newPubTanks[tid]=true end end
 for rid in pairs(co)do if not candidate.Complete[rid]or not publicRooms[rid]or not pu[rid]then return false,'CompleteRoomNotPaidReady'end;for _,tid in ipairs(C.Rooms[rid].Tanks)do if not tanks[tid]or not publicTanks[tid]or not pt[tid]then return false,'CompleteRoomTankNotReady'end end;if not completed[rid]then completed[rid]=true;newRooms[rid]=true end end
 if size(newTanks)+size(newRooms)+size(newPub)+size(newPubTanks)==0 then return false,'AlreadyCommissioned'end
 -- Starter public room must have actual admitted A, no B/C until room complete.
 if publicRooms.StarterHall and (not tanks.TankStarterA or not publicTanks.TankStarterA)then return false,'StarterPublicTankRequired'end
 for tid in pairs(publicTanks)do if C.Tanks[tid].RoomId=='StarterHall'and tid~='TankStarterA'and not completed.StarterHall then return false,'UnprovenPartialPublicTank'end end
 a.Tanks=tanks;a.Rooms=completed;c.PublicRooms=publicRooms;c.PublicTanks=publicTanks
 return true,{Action='CommissionConstruction',NewFunctionalTanks=sorted(newTanks),NewPublicRooms=sorted(newPub),NewPublicTanks=sorted(newPubTanks),CompletedRooms=sorted(newRooms),CatalogVersion=M.CatalogVersion}
end
function M:OwnerView(p)
 local a=p.Aquarium;local c=a.Construction;local b=self:Decode(c.PurchasedBits);if not b then return nil end
 local ready=self:EffectiveOwned(p,b)
 local out={CatalogVersion=M.CatalogVersion,PendingSupportCount=size(b)-size(ready),PurchasedCount=size(b),TotalPieces=#self.Keys,PrivateCoreCount=0,PublicCoreCount=0,PrivateStarter=a.Tanks.TankStarterA~=nil,PublicStarter=c.PublicRooms.StarterHall==true,ApexConstructionCredits=self:RemainingApexCredits(p,b),Next={}}
 for _,k in ipairs(self.Core)do if b[k]then out.PrivateCoreCount+=1 end end;for _,k in ipairs(self.PublicCore)do if b[k]then out.PublicCoreCount+=1 end end
 local order=if not all(self.Core,b)then self.CoreOrder elseif not all(self.PublicCore,b)then self.PublicOrder else self.FullOrder
 for _,k in ipairs(order)do
  if not b[k]then local r=self.Rows[k];if paidFor(r,ready)and occupiedRoom(p,r)then
   local q,why=self:Quote(p,k,nil,b);if q or why=='WaterChoiceRequired'or why=='InsufficientCoins'then
    local price=self.Prices[k];out.Next[#out.Next+1]={PieceId=k,Category=r.Category,RoomIds=copy(r.Rooms),Currency=if r.Apex and roomEntitled(p,'ApexHall')then 'ApexConstructionCredit'else 'Coins',Cost=if r.Apex and roomEntitled(p,'ApexHall')then 1 else price.Coins,CanBuy=q~=nil,WaterChoiceRequired=why=='WaterChoiceRequired'}
    if #out.Next>=12 then break end
   end end end
 end
 return out
end
return M
