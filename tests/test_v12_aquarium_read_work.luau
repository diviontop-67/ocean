--!nonstrict
-- Source-level six-owner CPU/work-count regression. Memory stores only.
-- Timings are informative; deterministic counts and exact DTOs are the gate.
local C=require('../src/aquarium/AquariumCatalog')
local P=require('../src/aquarium/AquariumProfile')
local R=require('../src/aquarium/AquariumRules')
local D=require('../src/aquarium/AquariumConstructionDomain')
local S=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local n=0
local function check(v,m)n+=1;assert(v,m or ('assertion '..n))end
local function equal(a,b)
 if type(a)~=type(b)then return false end
 if type(a)~='table'then return a==b end
 for k,v in pairs(a)do if not equal(v,b[k])then return false end end
 for k in pairs(b)do if a[k]==nil then return false end end
 return true
end
local function eq(a,b,m)check(equal(a,b),m or ('not equal: '..tostring(a)..' vs '..tostring(b)))end
local function seed(uid,count,now)
 local p=P.New(uid,now,{Version=1,Status='Complete'})
 p.FishIndex.PEBBLEFIN={Count=count,FirstAt=now,BestSize='Small'}
 p.FirstExhibits.PEBBLEFIN=true
 local ids={}
 for i=1,count do
  local id='Specimen_'..uid..'_'..i
  local tank=if i<=2 then 'TankStarterA'else nil
  p.Specimens[id]={Id=id,SpeciesId='PEBBLEFIN',SizeClass='Small',Count=1,Quality='Secure',CapturedAt=now,
   Location=if tank then 'Exhibited'else 'Stored',TankId=tank,MassGrams=C.SpecimenMassGrams('PEBBLEFIN','Small',1,nil)}
  if tank then ids[#ids+1]=id end
 end
 check(C.Occupancy.WriteIds(p.Aquarium.Tanks.TankStarterA,ids))
 p.Aquarium.FeaturedSpecimenId=ids[1];p.Aquarium.TreatUntil[ids[1]]=now+15
 p.NextSpecimen=count+1;p.SpecimenHighWater=count
 check(P.Validate(p,uid))
 return p
end
local function fixture(count,granular)
 local clock={now=math.floor(1800000000/86400)*86400+86390,authorized=false}
 local uids,admissions={},{};local db={Rows={},Writes=0,Reads=0,LostACK=false}
 local serial=0
 function db:GetAsync(k)self.Reads+=1;return P.Copy(self.Rows[k])end
 function db:UpdateAsync(k,f)
  local v=f(P.Copy(self.Rows[k]));if v then
   self.Rows[k]=P.Copy(v);self.Writes+=1
   if self.LostACK then self.LostACK=false;error('memory-only lost ACK')end
   return P.Copy(v)
  end
  return nil
 end
 local domain=if granular then D.new({PricingApprovalSHA256=D.SourceSHA256})else nil
 local runtime={Public=true}
 function runtime:IsReady()return true end
 function runtime:CanPurchase()return false end
 function runtime:ReadCommissionProof()return nil end
 function runtime:IsPublicReady()return self.Public end
 local s=S.new({StoreName=S.StoreName,Backend=db,Clock=function()return clock.now end,
  Token=function()serial+=1;return 'read-regression-'..serial end,
  LegacyReader=function()return true,{Version=1,Status='Complete'}end,ConstructionDomain=domain})
 local a=A.new({Store=s,Clock=function()return clock.now end,AuthorizeOwner=function()return clock.authorized end,
  IsDocked=function()return true end,CanCapture=function()return true end,ConstructionRuntime=if granular then runtime else nil})
 for i=1,6 do
  local uid=10000+count*10+i;uids[i]=uid
  local p=seed(uid,count,clock.now)
  if domain then p=assert(P.Reconcile(p,uid,clock.now,domain));check(P.Validate(p,uid,domain))end
  db.Rows['User_'..uid]={Data=p}
  local ok,ad=a:Admit(uid);check(ok,tostring(ad));admissions[uid]=ad
 end
 return s,a,db,clock,uids,admissions,runtime
end
local originalCopy,originalPublic,originalTank=P.Copy,R.PublicPlotView,R.ExhibitTankView
local publicBuilds,tankBuilds,fullCopies=0,0,0
R.PublicPlotView=function(...)publicBuilds+=1;return originalPublic(...)end
R.ExhibitTankView=function(...)tankBuilds+=1;return originalTank(...)end
P.Copy=function(v)
 if type(v)=='table'and v.Specimens and v.SchemaVersion and v.Receipts then fullCopies+=1 end
 return originalCopy(v)
end
for _,count in ipairs({1,250,1000})do
 local s,a,db,clock,uids,ads=fixture(count,false)
 local before=publicBuilds
 for _=1,10 do eq(#a:GetPublicPlotList(),6)end
 local start=os.clock()
 for _=1,100 do eq(#a:GetPublicPlotList(),6)end
 local publicms=(os.clock()-start)*1000
 eq(publicBuilds-before,6,'one pure public build per owner at exact same time/data, not 660')
 local q=fullCopies;local writes,reads=db.Writes,db.Reads
 start=os.clock()
 for i=1,20 do for _,uid in ipairs(uids)do
  local r=a:ApplyOwner(uid,{Generation=ads[uid].Generation,Sequence=1,RequestId='interact-'..i,Action='BuyTreat',Payload={}})
  eq(r.Reason,'OwnerInteractionRequired')
 end end
 local denyms=(os.clock()-start)*1000
 eq(fullCopies,q,'read preflight must never clone an entire unauthorized inventory')
 eq(db.Writes,writes);eq(db.Reads,reads)
 local uid=uids[1];local key='User_'..uid;local ad=ads[uid]
 local function parity(now,display)
  local expected=originalPublic(db.Rows[key].Data,now,display)
  eq(s:PublicView(uid,display),expected,'exact original public projection')
 end
 parity(clock.now,clock.now);parity(clock.now,clock.now+15);parity(clock.now,clock.now)
 -- Every exposed cache row is detached (including multi-fish arrays).
 local public=s:PublicView(uid,clock.now)
 public.Rooms.StarterHall=false
 local tank=public.Tanks.TankStarterA
 if tank.Specimen then tank.Specimen.SpeciesId='changed' else tank.Specimens[1].SpeciesId='changed'end
 parity(clock.now,clock.now)
 -- Real save acknowledgement: only confirmed data may replace the cached
 -- exhibit, even if a memory backend has committed while the reply is lost.
 clock.authorized=true
 local initial=s:PublicView(uid,clock.now)
 db.LostACK=true
 local command={Generation=ad.Generation,Sequence=1,RequestId='store-one',Action='Store',Payload={SpecimenId='Specimen_'..uid..'_1'}}
 local ok=a:ApplyOwner(uid,command);eq(ok.Reason,'SavePending')
 eq(s:PublicView(uid,clock.now),initial,'optimistic public projection changed on lost ACK')
 check(s:ResolvePending(uid))
 check(not equal(s:PublicView(uid,clock.now),initial),'confirmed transaction left stale projection')
 parity(clock.now,clock.now)
 local proof=s:ReadOwnerActionProof(uid,'owner:1')
 check(proof and proof.Receipt and proof.Receipt.Result.Action=='Store','exact single receipt proof')
 check(not proof.Specimens and not proof.Receipts and not proof.Migration and not proof.Aquarium and not proof.Gear,'bounded server preflight')
 proof.Receipt.Result.Action='changed'
 eq(s:ReadOwnerActionProof(uid,'owner:1').Receipt.Result.Action,'Store','receipt detached')
 local committed=db.Writes
 local replay=a:ApplyOwner(uid,command);check(replay.Ok and replay.Replayed);eq(db.Writes,committed,'no duplicate write')
 -- Default store API stays compatible; thin caller explicitly omits the
 -- unused private full snapshot while keeping durable receipt semantics.
 local beforeDefault=fullCopies
 local _,receipt,raw=s:Transact(uid,'proof-default','one',function(p)
  p.Aquarium.Treats+=1;return true,{Action='BuyTreat'}
 end)
 check(receipt and raw and raw.OwnerUserId==uid)
 local defaultCopies=fullCopies-beforeDefault
 raw.Aquarium.Treats=999
 check(s:Get(uid).Aquarium.Treats~=999)
 local beforeSkinny=fullCopies
 local _,skinny,omitted=s:Transact(uid,'proof-skinny','two',function(p)
  p.Aquarium.Treats+=1;return true,{Action='BuyTreat'}
 end,nil,false)
 check(skinny and omitted==nil,'explicit no clone of unused snapshot')
 eq(fullCopies-beforeSkinny,defaultCopies-1,'exactly one full detached clone eliminated per confirmed transaction')
 -- Exact clock invalidation, expiration and same-owner re-admission.
 clock.now+=16;parity(clock.now,clock.now)
 clock.now+=121;check(s:PublicView(uid,clock.now)==nil)
 check(s:ReadOwnerActionProof(uid,'owner:1')==nil)
 check(a:GetPublicPlot(ad.PlotId).Loading)
 check(a:Admit(uid),'exact token recovery')
 parity(clock.now,clock.now)
 check(a:Release(uid,ad.Generation))
 check(s:PublicView(uid,clock.now)==nil)
 local again,new=a:Admit(uid);check(again and new.Generation~=ad.Generation)
 parity(clock.now,clock.now)
 print(('Six owners × %d fish: 660 public reads, 6 builds; 600 timed rows %.2f ms. 120 denied actions, 0 complete profile clones, %.2f ms. Source-only.'):format(count,publicms,denyms))
end
do
 local s,a,db,clock,uids,ads,runtime=fixture(2,true)
 local uid=uids[1];local ad=ads[uid];local before=tankBuilds
 local world=s:ReadConstructionWorldState(uid);check(world and world.Tanks.TankStarterA and world.Tanks.TankStarterA.FishCount==2)
 local after=tankBuilds;check(after>before)
 for _=1,20 do eq(s:ReadConstructionWorldState(uid),world)end
 eq(tankBuilds,after,'same-second actual world state skipped repeated occupancy packing')
 local detached=s:ReadConstructionWorldState(uid);detached.Tanks.TankStarterA.FishCount=-1
 eq(s:ReadConstructionWorldState(uid),world)
 local ready=a:GetPublicPlot(ad.PlotId);check(ready.Tanks.TankStarterA and ready.Tanks.TankStarterA.FishCount==2)
 runtime.Public=false;eq(a:GetPublicPlot(ad.PlotId).Tanks,{})
 runtime.Public=true;eq(a:GetPublicPlot(ad.PlotId),ready,'native readiness not cached and denial did not poison private cache')
 clock.now+=16
 local next=s:ReadConstructionWorldState(uid);check(tankBuilds>after)
 local original=originalTank(db.Rows['User_'..uid].Data,'TankStarterA',clock.now)
 eq(next.Tanks.TankStarterA,original,'world DTO exact treat-expiration parity')
 clock.now+=121;check(s:ReadConstructionWorldState(uid)==nil)
end
P.Copy,R.PublicPlotView,R.ExhibitTankView=originalCopy,originalPublic,originalTank
print('Aquarium bounded reads/cache/authority/clock/ACK exact parity: '..n..' checks')
