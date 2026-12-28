--!nonstrict
-- Full exact source-only schema4 migration and actual paid DAG lifecycle.
-- Explicit native-shaped test readiness fixture; no Studio, asset IDs or
-- real DataStore. All 884 visible component IDs bought via actual service.
local C=require('../src/aquarium/AquariumCatalog');local P=require('../src/aquarium/AquariumProfile');local R=require('../src/aquarium/AquariumRules');local D=require('../src/aquarium/AquariumConstructionDomain');local Gear=require('../src/aquarium/GearCatalog');local S=require('../src/aquarium/ProfileStore');local A=require('../src/aquarium/AquariumService')
local Context=require('../src/submarine/SubmarineInteractionContext');local serde=require('@lune/serde')
local kit=D.new({PricingApprovalSHA256=D.SourceSHA256});local now=1700500100
local count=0;local function ck(v,m)count+=1;assert(v,m or ('check '..count))end;local function eq(a,b,m)ck(a==b,(m or '')..' expected '..tostring(b)..' got '..tostring(a))end
local function size(t)local n=0;for _ in pairs(t)do n+=1 end;return n end
local function same(a,b)if type(a)~=type(b)then return false end;if type(a)~='table'then return a==b end;for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local states={}
for _,reef in ipairs({false,true})do for _,river in ipairs({false,true})do if river and not reef then continue end;for _,brine in ipairs({false,true})do if brine and not reef then continue end;for _,deep in ipairs({false,true})do if deep and not brine then continue end;for _,choice in ipairs(if deep then {'Freshwater','Saltwater'}else {'Freshwater'})do for _,apex in ipairs({false,true})do for _,optional in ipairs({false,true})do
 local rooms={StarterHall=true};if reef then rooms.ReefWing=true end;if river then rooms.RiverGallery=true end;if brine then rooms.BrineGallery=true end;if deep then rooms.DeepDome=true end;if apex then rooms.ApexHall=true end
 states[#states+1]={Rooms=rooms,Choice=choice,Optional=optional}
end end end end end end end
eq(#states,36)
local maxbytes=0
for i,state in ipairs(states)do
 local uid=1000+i;local old=P.New(uid,now);old.Coins=12345+i;old.Aquarium.Rooms=P.Copy(state.Rooms);old.Aquarium.Tanks={};old.Aquarium.XP=3000;old.Aquarium.Level=C.GetLevel(3000);old.ResearchStars=16;old.Tier=4;old.Milestones.SaltwaterSurvey=true;old.Milestones.DeepGrottoSurvey=true;old.Aquarium.UnclaimedCoins=77;old.Aquarium.VisitorSeconds=29;old.Aquarium.VisitorsToday=4;old.Aquarium.LifetimeVisitors=91
 for rid in pairs(state.Rooms)do for _,tid in ipairs(C.Rooms[rid].Tanks)do old.Aquarium.Tanks[tid]=P.Copy(C.Tanks[tid]);if tid=='TankDeepA'then old.Aquarium.Tanks[tid].WaterType=state.Choice end end end
 if state.Optional then old.Aquarium.Tanks.TankStarterC=P.Copy(C.Tanks.TankStarterC)end
 if state.Rooms.ApexHall then old.Milestones.Miremaw=true;old.Milestones.MiremawRewardBanked=true;old.Trophies.MiremawKeeper=true end
 old.NextSequence=2;old.Revision=1;P.Remember(old,'owner:1','historical-room|BuyRoom|RoomId=string:8:ReefWing',{Action='BuyRoom',RoomId='ReefWing',CoinsSpent=1200,Sequence=1,RequestId='historical-room',Revision=1})
 local snapshot=P.Copy(old);local valid,why=P.Validate(old,uid);ck(valid,tostring(why))
 local n,w=P.Reconcile(old,uid,now,kit);ck(n,tostring(w));eq(n.SchemaVersion,4);ck(P.Validate(n,uid,kit));ck(same(old,snapshot))
 local back=P.Copy(n);back.SchemaVersion=3;back.Aquarium.Construction=nil;ck(same(back,old),'all old fields exact');ck(same(P.Reconcile(n,uid,now,kit),n),'migration once only')
 ck(same(R.Forecast(n,now,true),R.Forecast(old,now,true)),'legacy forecast exact')
 local owned=kit:Decode(n.Aquarium.Construction.PurchasedBits)
 for key,row in pairs(kit.Rows)do local expected=false;for _,rid in ipairs(row.Rooms)do if state.Rooms[rid]then expected=true end end;if row.TankId=='TankStarterC'and not state.Optional then expected=false end;eq(owned[key]==true,expected,key)end
 if state.Rooms.ApexHall then eq(kit:RemainingApexCredits(n),0)end
 maxbytes=math.max(maxbytes,#serde.encode('json',n))
end
-- Actual old specimen / gear / preserved migration and v1/v2 bridge.
local p=P.New(810,now);local ok,r=R.SecureSpecimen(p,'PEBBLEFIN','Small','GUPPY-01',1,'Secure',now,nil,nil);ck(ok,tostring(r));ck(R.Unload(p,now,nil));ck(R.ApplyOwner(p,'Exhibit',{SpecimenId=r.SpecimenId,TankId='TankStarterA'},now));p.Gear.Items[p.Gear.Loadouts['GUPPY-01'].Slot1].Proficiency=37
local m=P.Reconcile(p,810,now,kit);ck(m);ck(same(m.Specimens,p.Specimens));ck(same(m.Gear,p.Gear));ck(same(m.Aquarium.Tanks,p.Aquarium.Tanks));ck(same(m.FirstExhibits,p.FirstExhibits));ck(same(R.Forecast(m,now,true),R.Forecast(p,now,true)))
local forged=P.Copy(m);forged.Aquarium.Tanks.TankStarterA=nil;ck(P.Reconcile(forged,810,now,kit)==nil)
for _,ver in ipairs({1,2})do local q=P.New(820+ver,now);q.SchemaVersion=ver;if ver==1 then q.Gear=nil else q.Gear=Gear.NewLegacy(q.OwnerUserId)end;local new,why=P.Reconcile(q,q.OwnerUserId,now,kit);ck(new,tostring(why));eq(new.SchemaVersion,4);ck(Gear.Validate(new,new.OwnerUserId));eq(new.Coins,q.Coins)end
local invalid=P.Copy(p);invalid.Aquarium.Construction={};ck(P.Reconcile(invalid,810,now,kit)==nil);local future=P.Copy(m);future.SchemaVersion=5;ck(P.Reconcile(future,810,now,kit)==nil);ck(P.Reconcile(m,811,now,kit)==nil)
-- Real actual service + durability across all 884 IDs.
local backend={Data={},Writes=0};function backend:GetAsync(k)return P.Copy(self.Data[k])end
function backend:UpdateAsync(k,fn)local value=fn(P.Copy(self.Data[k]));if value then self.Data[k]=P.Copy(value);self.Writes+=1;return P.Copy(value)end;return nil end
local token=0
local function store()
 return S.new({Backend=backend,StoreName=S.StoreName,Clock=function()return now end,Token=function()token+=1;return 'tx-'..token end,LegacyReader=function()return true,{Version=1,Status='Complete'}end,ConstructionDomain=kit,MeasureSize=function(v)return #serde.encode('json',v)end})
end
local rr={Proof=nil,Ready=true,Allow=true}
function rr:IsReady()return self.Ready end
function rr:CanPurchase(uid,a,key,rev)return self.Allow and kit.Rows[key]~=nil end
function rr:ReadCommissionProof(uid,a,rev)return self.Proof and P.Copy(self.Proof)or nil end
function rr:IsPublicReady()return true end
local ctx={OwnPlot=true,ActiveMerchantId='AquariumContractor',NearMerchantId='AquariumContractor'}
local st=store();local svc=A.new({Store=st,Clock=function()return now end,AuthorizeOwner=function(_,action,payload)return Context.Authorize(ctx,action,payload,nil)end,IsDocked=function()return true end,CanCapture=function()return true end,ConstructionRuntime=rr})
local uid=900;local ok,adm=svc:Admit(uid);ck(ok,tostring(adm));local gen=adm.Generation
local seed=st:Transact(uid,'test:earned-state','fixture-earned-state',function(profile,t)
 profile.Coins=1000000;profile.Aquarium.XP=3000;profile.Aquarium.Level=C.GetLevel(3000);profile.Tier=4;profile.ResearchStars=16;profile.Milestones.SaltwaterSurvey=true;profile.Milestones.DeepGrottoSurvey=true
 -- Fixture real prior banked boss entitlement, no automatic room.
 profile.Milestones.Miremaw=true;profile.Milestones.MiremawRewardBanked=true;profile.Trophies.MiremawKeeper=true
 return true,{Kind='FixtureOnly'}
end);ck(seed)
local function command(action,payload,seq,req)local p=st:Get(uid);local n=seq or p.NextSequence;return {Generation=gen,Sequence=n,RequestId=req or ('part-'..n),Action=action,Payload=payload}end
local firstCommand=nil;local totalCoins=0;local totalCredits=0;local paid=0;local seen={};local iterations=0
local function all(a,b)for _,id in ipairs(a)do if not b[id]then return false end end;return true end
local links={{'Starter_Reef','StarterHall','ReefWing'},{'Starter_Brine','StarterHall','BrineGallery'},{'Starter_Apex','StarterHall','ApexHall'},{'Reef_River','ReefWing','RiverGallery'},{'Brine_Deep','BrineGallery','DeepDome'},{'River_Apex_Rear','RiverGallery','ApexHall'},{'Apex_Deep_Rear','ApexHall','DeepDome'}}
local function commission()
 local p=st:Get(uid);local b=kit:Decode(p.Aquarium.Construction.PurchasedBits);local v=kit:Candidate(p,b);local connected,doors={},{}
 if v.Public.StarterHall and all(kit.Portal.Entry,b)then connected.StarterHall=true;doors.Entry=true end
 for _=1,6 do for _,l in ipairs(links)do local d,x,y=l[1],l[2],l[3];if v.Public[x]and v.Public[y]and all(kit.Portal[d],b)and(connected[x]or connected[y])then connected[x]=true;connected[y]=true;doors[d]=true end end end
 local complete,pt={},{};for rid in pairs(connected)do if v.Complete[rid]then complete[rid]=true end end
 for tid in pairs(v.Tanks)do local rid=C.Tanks[tid].RoomId;if connected[rid]and(rid~='StarterHall'or tid=='TankStarterA'or complete[rid])then pt[tid]=true end end
 rr.Proof={OwnerUserId=uid,Generation=gen,PlotId=adm.PlotId,Revision=p.Revision,CatalogVersion=D.CatalogVersion,TemporaryBarriersVerified=true,PrivateTanks=v.Tanks,PublicRooms=connected,CompleteRooms=complete,PublicTanks=pt,Doors=doors}
 local a,b=svc:CommissionConstruction(uid,gen,p.Revision)
 if not a then eq(b,'AlreadyCommissioned')else ck(type(b)=='table');eq(b.InstalledRevision,p.Revision)end
end
while paid<884 do
 iterations+=1;ck(iterations<=12,'bounded progression');local progressed=false
 for _,key in ipairs(kit.FullOrder)do
  if seen[key]then continue end
  local profile=st:Get(uid);local b=kit:Decode(profile.Aquarium.Construction.PurchasedBits)
  local water=nil;if kit.Rows[key].TankId=='TankDeepA'and not profile.Aquarium.Construction.DeepWaterChoice then water='Saltwater'end
  local quote,why=kit:Quote(profile,key,water,b)
  if quote then
   -- Advance the authoritative fixture clock between accelerated buys;
   -- preserve the real 1.8MB/min write budget and active 120s lease.
   now+=60
   local c=command('BuyConstructionPiece',{PieceId=key,WaterType=water})
   local r=svc:ApplyOwner(uid,c);ck(r.Ok,key..' '..tostring(r.Reason));ck(not r.Replayed);eq(r.Result.PieceId,key);eq(r.Result.CoinsSpent,if quote.Currency=='Coins'then quote.Cost else 0)
   eq(r.Result.BossCreditsSpent,if quote.Currency=='ApexConstructionCredit'then 1 else 0);paid+=1;progressed=true;seen[key]=true;firstCommand=firstCommand or c
   totalCoins+=r.Result.CoinsSpent;totalCredits+=r.Result.BossCreditsSpent
   local after=st:Get(uid);eq(size(kit:Decode(after.Aquarium.Construction.PurchasedBits)),paid)
   -- purchase alone never materializes durable room/tank or extra wallet.
   eq(after.Coins,profile.Coins-r.Result.CoinsSpent);ck(same(after.Aquarium.Rooms,profile.Aquarium.Rooms));ck(same(after.Aquarium.Tanks,profile.Aquarium.Tanks))
  else ck(why=='MissingPiecePrerequisite'or why=='RoomEntitlementRequired'or why=='PrivateStarterRequired',key..' '..tostring(why))end
 end
 commission();ck(progressed or paid==884,'DAG stalled')
end
commission();local final=st:Get(uid);eq(paid,884);eq(size(seen),884);eq(size(final.Aquarium.Rooms),6);eq(size(final.Aquarium.Tanks),10);eq(size(final.Aquarium.Construction.PublicRooms),6);eq(size(final.Aquarium.Construction.PublicTanks),10);eq(final.Aquarium.Tanks.TankDeepA.WaterType,'Saltwater');eq(final.Coins,1000000-totalCoins);eq(totalCredits,204);eq(kit:RemainingApexCredits(final),0);ck(P.Validate(final,uid,kit));eq(size(final.Receipts),P.MaxReceipts)
local replay=svc:ApplyOwner(uid,firstCommand);ck(not replay.Ok);eq(replay.Reason,'StaleSequence');local again=svc:ApplyOwner(uid,command('BuyConstructionPiece',{PieceId=firstCommand.Payload.PieceId}));ck(not again.Ok);eq(again.Reason,'PieceOwned');eq(st:Get(uid).Coins,final.Coins)
-- Malformed or client-supplied payment never accepted.
for _,payload in ipairs({{PieceId='bad!'}, {PieceId=kit.Keys[1],Price=0},{PieceId=kit.Keys[1],OwnerUserId=999},{PieceId=kit.Keys[1],Currency='Coins'},{PieceId=kit.Keys[1],PlotId='Plot06'}})do local before=backend.Writes;local rejected=svc:ApplyOwner(uid,command('BuyConstructionPiece',payload));ck(not rejected.Ok);eq(backend.Writes,before)end
-- Actual schema4 maximum specimen and receipt bounds, full paid map.
local maximum=P.Copy(final);local mass=C.SpecimenMassGrams('PEBBLEFIN','Small',1,nil)
for i=1,C.SpecimenCap do local id='Specimen_'..uid..'_'..i;maximum.Specimens[id]={Id=id,SpeciesId='PEBBLEFIN',SizeClass='Small',Count=1,Quality='Secure',Location='Stored',CapturedAt=now,MassGrams=mass}end
maximum.FishIndex.PEBBLEFIN={FirstAt=now,BestSize='Small',Count=C.SpecimenCap};maximum.SpecimenHighWater=C.SpecimenCap;maximum.NextSpecimen=C.SpecimenCap+1
ck(P.Validate(maximum,uid,kit));eq(size(maximum.Specimens),1000);eq(#maximum.ReceiptOrder,320)
local encoded=serde.encode('json',maximum);ck(#encoded<1000000);ck(P.Reconcile(serde.decode('json',encoded),uid,now,kit))
-- Preserve paid v4 rollback even after release/new lease.
ck(svc:Release(uid,gen));local checkStore=store();local loaded,after=checkStore:Acquire(uid);ck(loaded,tostring(after));eq(after.SchemaVersion,4);eq(after.Aquarium.Construction.PurchasedBits,final.Aquarium.Construction.PurchasedBits);eq(after.Coins,final.Coins);eq(after.NextSequence,final.NextSequence)
print('V12 full granular DAG: '..count..' checks, 36 legacy states, 884 distinct actual owner purchases, '..backend.Writes..' durable fixture writes, '..iterations..' legal phases, credits '..totalCredits..', max migrated profile bytes '..maxbytes..', max full profile bytes '..#encoded)
