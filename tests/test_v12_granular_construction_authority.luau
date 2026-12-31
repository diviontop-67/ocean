--!nonstrict
-- Actual isolated source schema, lease, authorizer, owner mutation, accrual
-- and server-only commissioning. Native provider is an explicit fixture, not
-- Studio/asset admission. No real DataStore or published gameplay.
local C=require('../src/aquarium/AquariumCatalog')
local P=require('../src/aquarium/AquariumProfile')
local R=require('../src/aquarium/AquariumRules')
local D=require('../src/aquarium/AquariumConstructionDomain')
local S=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local Merchant=require('../src/aquarium/MerchantCatalog')
local Context=require('../src/submarine/SubmarineInteractionContext')
local serde=require('@lune/serde')
local n=0;local function ck(x,msg)n+=1;assert(x,msg or 'check '..n)end
local function eq(a,b,msg)ck(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a))end
local function size(t)local x=0;for _ in pairs(t)do x+=1 end;return x end
local function same(a,b)if type(a)~=type(b)then return false end;if type(a)~='table'then return a==b end;for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local at=1700500000
ck(not pcall(D.new,{}),'price approval absent')
local domain=D.new({PricingApprovalSHA256=D.SourceSHA256})
eq(#domain.Keys,884);eq(#domain.Core,27);eq(#domain.PublicCore,74);eq(domain.HexLength,221);eq(domain.Budgets.StarterPrivateCore.CoinBudget,90);eq(domain.Budgets.StarterPublicAdditional.CoinBudget,90);eq(domain.ApexCreditsMax,204)
local old=P.New(1,at);eq(old.SchemaVersion,3);ck(old.Aquarium.Rooms.StarterHall);ck(P.Validate(old,1))
local fresh=P.New(1,at,nil,domain);eq(fresh.SchemaVersion,4);eq(fresh.Coins,150);eq(size(fresh.Aquarium.Rooms),0);eq(size(fresh.Aquarium.Tanks),0);eq(domain:Decode(fresh.Aquarium.Construction.PurchasedBits)~=nil,true);ck(P.Validate(fresh,1,domain));ck(not P.Validate(fresh,1));eq(P.Reconcile(fresh,1,at),nil)
local migrated,why=P.Reconcile(old,1,at,domain);ck(migrated,why);eq(migrated.SchemaVersion,4);ck(same(migrated.Aquarium.Rooms,old.Aquarium.Rooms));ck(same(migrated.Aquarium.Tanks,old.Aquarium.Tanks));eq(migrated.Coins,old.Coins);eq(migrated.Gear.NextItem,old.Gear.NextItem);ck(P.Validate(migrated,1,domain));ck(same(P.Reconcile(migrated,1,at,domain),migrated))
local corrupt=P.Copy(fresh);corrupt.Aquarium.Construction.PurchasedBits='bad';ck(not P.Validate(corrupt,1,domain));corrupt=P.Copy(fresh);corrupt.Aquarium.Rooms.StarterHall=true;ck(not P.Validate(corrupt,1,domain));corrupt=P.Copy(fresh);corrupt.Aquarium.Tanks.TankStarterA=P.Copy(C.Tanks.TankStarterA);ck(not P.Validate(corrupt,1,domain))
local b:any={Data={},Writes=0,FailAfter=false,FailBefore=false,ReplayTransform=true}
function b:GetAsync(k)return P.Copy(self.Data[k])end
function b:UpdateAsync(k,fn)
 if self.FailBefore then self.FailBefore=false;error('outage')end
 local old=P.Copy(self.Data[k]);if self.ReplayTransform then fn(P.Copy(old))end
 local value=fn(old);if value==nil then return nil end;self.Data[k]=P.Copy(value);self.Writes+=1
 if self.FailAfter then self.FailAfter=false;error('lost ACK')end;return P.Copy(value)
end
local token=0
local function newStore(use)
 return S.new({Backend=b,StoreName=S.StoreName,Clock=function()return at end,Token=function()token+=1;return 'construct-'..token end,LegacyReader=function()return true,{Version=1,Status='Complete'}end,ConstructionDomain=if use then domain else nil,MeasureSize=function(v)return #serde.encode('json',v)end})
end
local runtime={Ready=false,AllowPiece=true,Proof=nil,Public=false,Calls=0}
function runtime:IsReady()return self.Ready end
function runtime:CanPurchase(uid,admission,key,revision)self.Calls+=1;return self.Ready and self.AllowPiece and type(uid)=='number'and type(key)=='string'and type(admission)=='table'and revision>=0 end
function runtime:ReadCommissionProof(uid,admission,rev)return self.Proof and P.Copy(self.Proof)or nil end
function runtime:IsPublicReady(uid,admission,rev)return self.Ready and self.Public end
local ctx={OwnPlot=true,NearMerchantId='AquariumContractor',ActiveMerchantId='AquariumContractor',Docked=true,NearTankId=nil}
local store=newStore(true)
ck(not pcall(A.new,{Store=store,Clock=function()return at end,AuthorizeOwner=function()return true end,IsDocked=function()return true end,CanCapture=function()return true end}))
local service=A.new({Store=store,Clock=function()return at end,AuthorizeOwner=function(user,action,payload)local id=payload.SpecimenId;local tank=id and store:ReadSpecimenTank(user,id);return Context.Authorize(ctx,action,payload,{Specimens=if tank then {[id]={TankId=tank}}else {}})end,IsDocked=function()return ctx.Docked end,CanCapture=function()return true end,ConstructionRuntime=runtime})
local uid=101;local no,reason=service:Admit(uid);ck(not no);eq(reason,'ConstructionWorldUnavailable');eq(b.Writes,0)
runtime.Ready=true
local gens={}
for user=101,106 do local ok,adm=service:Admit(user);ck(ok,tostring(adm));gens[user]=adm.Generation;eq(adm.PlotId,string.format('Plot%02d',user-100));local v=service:GetOwnerState(user);eq(v.SchemaVersion,4);eq(v.Coins,150);eq(size(v.Aquarium.Rooms),0);eq(size(v.Aquarium.Tanks),0);eq(v.Aquarium.ConstructionView.PrivateCoreCount,0);eq(service:GetPublicPlot(adm.PlotId).VisibleVisitorTarget,0)end
ck(not service:Admit(107))
local function cmd(user,action,payload,seq,req)
 local p=store:Get(user);return {Generation=gens[user],Sequence=seq or p.NextSequence,RequestId=req or ('buy-'..user..'-'..p.NextSequence),Action=action,Payload=payload}
end
local function denied(user,c,why)
 local before=store:Get(user);local writes=b.Writes;local r=service:ApplyOwner(user,c);ck(not r.Ok,'unexpected success '..tostring(c.Action));if why then eq(r.Reason,why)end;eq(b.Writes,writes,'rejection writes');ck(same(before,store:Get(user)),'rejection changed durable state');return r
end
local first=domain.CoreOrder[1];local last=domain.CoreOrder[#domain.CoreOrder];ck(first~=last)
denied(uid,cmd(uid,'BuyConstructionPiece',{PieceId=last}),'MissingPiecePrerequisite')
denied(uid,cmd(uid,'BuyConstructionPiece',{PieceId=first,Cost=0}),'BadPayload')
denied(uid,cmd(uid,'BuyRoom',{RoomId='ReefWing'}),'GranularConstructionRequired')
ctx.ActiveMerchantId=nil;denied(uid,cmd(uid,'BuyConstructionPiece',{PieceId=first}),'OwnerInteractionRequired');ctx.ActiveMerchantId='AquariumContractor'
runtime.AllowPiece=false;denied(uid,cmd(uid,'BuyConstructionPiece',{PieceId=first}),'ConstructionPieceUnavailable');runtime.AllowPiece=true
ctx.Docked=false;denied(uid,cmd(uid,'BuyConstructionPiece',{PieceId=first}),'DockRequired');ctx.Docked=true
local fcmd=cmd(uid,'BuyConstructionPiece',{PieceId=first});b.FailAfter=true;local lost=service:ApplyOwner(uid,fcmd);ck(not lost.Ok);eq(lost.Reason,'SavePending');eq(store:Get(uid).Coins,150)
runtime.AllowPiece=false;ctx.ActiveMerchantId=nil;local again=service:ApplyOwner(uid,fcmd);ck(again.Ok and again.Replayed);eq(again.Result.PieceId,first);eq(store:Get(uid).Coins,150-again.Result.CoinsSpent);runtime.AllowPiece=true;ctx.ActiveMerchantId='AquariumContractor'
denied(uid,cmd(uid,'BuyConstructionPiece',{PieceId=first}),'PieceOwned')
-- All six plots get individual paid prefixes, confirm no free rooms/fish.
for user=101,106 do
 for i,key in ipairs(domain.CoreOrder)do
  local before=store:Get(user)
  if not domain:Decode(before.Aquarium.Construction.PurchasedBits)[key]then
   local result=service:ApplyOwner(user,cmd(user,'BuyConstructionPiece',{PieceId=key}));ck(result.Ok,key..' '..tostring(result.Reason));eq(result.Result.CoinsSpent,domain.Prices[key].Coins)
  end
  local v=store:Get(user);eq(size(domain:Decode(v.Aquarium.Construction.PurchasedBits)),i);eq(size(v.Aquarium.Rooms),0);eq(size(v.Aquarium.Tanks),0);ck(P.Validate(v,user,domain));eq(R.Forecast(v,at).VisitorsPerMin,0)
 end
 eq(store:Get(user).Coins,60)
end
local function proof(user,ta,pu,co,pt,doors)
 local p=store:Get(user);local a=service:GetAdmission(user)
 return {OwnerUserId=user,Generation=a.Generation,PlotId=a.PlotId,Revision=p.Revision,CatalogVersion=D.CatalogVersion,TemporaryBarriersVerified=true,PrivateTanks=ta or {},PublicRooms=pu or {},CompleteRooms=co or {},PublicTanks=pt or {},Doors=doors or {}}
end
local p=store:Get(uid);local rev=p.Revision
runtime.Proof=proof(uid,{TankStarterA=true},{StarterHall=true},nil,{TankStarterA=true},{Entry=true});local ok,why=service:CommissionConstruction(uid,gens[uid],rev);ck(not ok);eq(why,'NoVerifiedPublicRoute')
runtime.Proof=proof(uid,{TankStarterA=true});runtime.Proof.Generation+=1;ok,why=service:CommissionConstruction(uid,gens[uid],rev);ck(not ok);eq(why,'ActualReadinessProofRequired')
runtime.Proof=proof(uid,{TankStarterA=true});b.FailAfter=true;ok,why=service:CommissionConstruction(uid,gens[uid],rev);ck(not ok);eq(why,'SavePending')
runtime.Proof=nil;ok,why=service:CommissionConstruction(uid,gens[uid],rev);ck(ok,tostring(why));eq(why.InstalledRevision,rev);ck(store:Get(uid).Aquarium.Tanks.TankStarterA);eq(size(store:Get(uid).Aquarium.Rooms),0);eq(size(store:Get(uid).Aquarium.Construction.PublicRooms),0)
ck(service:CommissionConstruction(uid,gens[uid],rev));eq(R.Forecast(store:Get(uid),at).VisitorsPerMin,0)
-- Pure integration: actual accepted bank/exhibit uses private tank but no
-- public visitors. Real paid sale is needed to afford more paid components.
local ok,secured=service:SecureSpecimen(uid,gens[uid],'test-fish-a','PEBBLEFIN','Small','GUPPY-01',1,'Secure',nil,nil);ck(ok,tostring(secured))
local banked,bank=service:Unload(uid,gens[uid],'test-bank-a',nil);ck(banked,tostring(bank))
ctx.NearTankId='TankStarterA';local ex=service:ApplyOwner(uid,cmd(uid,'Exhibit',{SpecimenId=secured.SpecimenId,TankId='TankStarterA'}));ck(ex.Ok,tostring(ex.Reason));eq(R.Forecast(store:Get(uid),at).VisitorsPerMin,0);ctx.NearTankId=nil
local ok2,fish2=service:SecureSpecimen(uid,gens[uid],'test-fish-b','PEBBLEFIN','Small','GUPPY-01',1,'Secure',nil,nil);ck(ok2,tostring(fish2));ck(service:Unload(uid,gens[uid],'test-bank-b',nil))
ctx.NearTankId='TankStarterA'
local secondExhibit=service:ApplyOwner(uid,cmd(uid,'Exhibit',{SpecimenId=fish2.SpecimenId,TankId='TankStarterA'}))
ck(secondExhibit.Ok,tostring(secondExhibit.Reason));eq(#store:Get(uid).Aquarium.Tanks.TankStarterA.SpecimenIds,2)
eq(R.Forecast(store:Get(uid),at).VisitorsPerMin,0);eq(service:GetPublicPlot('Plot01').Tanks.TankStarterA,nil)
local internal=store:ReadConstructionWorldState(uid);eq(internal.Tanks.TankStarterA.FishCount,2);eq(#internal.Tanks.TankStarterA.Specimens,2)
ck(service:ApplyOwner(uid,cmd(uid,'Store',{SpecimenId=fish2.SpecimenId})).Ok);eq(store:Get(uid).Aquarium.Tanks.TankStarterA.SpecimenId,secured.SpecimenId)
ctx.NearTankId=nil
local sale=service:ApplyOwner(uid,cmd(uid,'Sell',{SpecimenId=fish2.SpecimenId}));ck(sale.Ok,tostring(sale.Reason));eq(C.Species.PEBBLEFIN.Coins,53);eq(sale.Result.CoinsAwarded,math.floor(53*.90+.5));eq(store:Get(uid).Coins,108)
for _,key in ipairs(domain.PublicOrder)do if not domain:Decode(store:Get(uid).Aquarium.Construction.PurchasedBits)[key]then local r=service:ApplyOwner(uid,cmd(uid,'BuyConstructionPiece',{PieceId=key}));ck(r.Ok,key..' '..tostring(r.Reason))end end
eq(store:Get(uid).Coins,18);eq(size(store:Get(uid).Aquarium.Rooms),0);eq(size(store:Get(uid).Aquarium.Construction.PublicRooms),0)
runtime.Proof=proof(uid,{TankStarterA=true},{StarterHall=true},nil,{TankStarterA=true},{Entry=true});rev=store:Get(uid).Revision
-- This fixed-clock fixture compresses every paid purchase into one write
-- window. The measured budget must defer the fresh public-room commission,
-- without consuming its exact revision or unlocking public authority early.
local beforeCommission=store:Get(uid);local durableBeforeCommission=P.Copy(b.Data['User_'..uid]);local beforeCommissionWrites=b.Writes
local entry=store.Entries[uid];eq(entry.WindowAt,at);eq(entry.PendingKey,nil);eq(entry.WriteRetry,nil)
ck(3*entry.Bytes<=S.MaxNonUrgentBytesPerMinute)
ck(entry.WindowBytes+entry.Bytes>S.MaxNonUrgentBytesPerMinute-entry.Bytes,'measured nonurgent budget exhausted')
local comm,res=service:CommissionConstruction(uid,gens[uid],rev)
ck(not comm);eq(res,'SavePending');eq(b.Writes,beforeCommissionWrites);ck(same(store:Get(uid),beforeCommission));ck(same(b.Data['User_'..uid],durableBeforeCommission));eq(entry.PendingKey,nil);eq(R.Forecast(store:Get(uid),at).VisitorsPerMin,0)
-- Exercise actual window reset, never bypass budgets or advance profile
-- revision by hand. Keep the same native proof/revision and all original
-- public authority and receipt assertions.
at+=60
comm,res=service:CommissionConstruction(uid,gens[uid],rev);ck(comm,tostring(res));eq(store:Get(uid).Aquarium.Construction.PublicRooms.StarterHall,true);eq(store:Get(uid).Aquarium.Rooms.StarterHall,nil);ck(R.Forecast(store:Get(uid),at).VisitorsPerMin>0)
eq(service:GetPublicPlot('Plot01').VisibleVisitorTarget,0);runtime.Public=true;ck(service:GetPublicPlot('Plot01').VisibleVisitorTarget>0)
-- A fully confirmed poor balance is a rejection with no paid bit/debit.
local poor=102;local poorState=store:Get(poor);local nextPiece=nil
for _,k in ipairs(domain.PublicOrder)do if domain:Quote(poorState,k,nil)then nextPiece=k;break end end;ck(nextPiece)
ck(store:Transact(poor,'fixture:empty-wallet','exact-fixture-empty-wallet',function(v)v.Coins=0;return true,{Kind='FixtureOnly'}end))
denied(poor,cmd(poor,'BuyConstructionPiece',{PieceId=nextPiece}),'InsufficientCoins')
-- A genuine native verifier yield followed by a distinct confirmed write
-- cannot spend from its stale pre-yield revision.
ck(store:Transact(poor,'fixture:restore-wallet','exact-fixture-restore-wallet',function(v)v.Coins=60;return true,{Kind='FixtureOnly'}end))
local priorCheck=runtime.CanPurchase;local stale=store:Get(poor);local before=b.Writes
runtime.CanPurchase=function(self,user,admission,key,revision)
 ck(store:Transact(user,'fixture:interleave-write','exact-fixture-interleave-write',function(v)v.Preferences.ReducedMotion=not v.Preferences.ReducedMotion;return true,{Kind='FixtureOnly'}end))
 return priorCheck(self,user,admission,key,revision)
end
local out=service:ApplyOwner(poor,cmd(poor,'BuyConstructionPiece',{PieceId=nextPiece}));eq(out.Ok,false);eq(out.Reason,'StaleConstructionRevision');eq(store:Get(poor).Coins,stale.Coins);eq(store:Get(poor).Aquarium.Construction.PurchasedBits,stale.Aquarium.Construction.PurchasedBits);eq(b.Writes,before+1)
runtime.CanPurchase=priorCheck
-- Wrong owner/plot payload cannot reach new paid authorization.
denied(poor,cmd(poor,'BuyConstructionPiece',{PieceId=nextPiece,PlotId='Plot01'}),'BadPayload')
denied(poor,cmd(poor,'BuyConstructionPiece',{PieceId=nextPiece,OwnerUserId=uid}),'BadPayload')
local staleGen=cmd(poor,'BuyConstructionPiece',{PieceId=nextPiece});staleGen.Generation+=1;denied(poor,staleGen,'StalePlot')
-- Disabled-schema server cannot overwrite existing V4; no free old rooms.
ck(service:Release(uid,gens[uid]));local legacyStore=newStore(false);local a,r=legacyStore:Acquire(uid);ck(not a);eq(r,'ConstructionModeUnavailable');eq(b.Data.User_101.Data.SchemaVersion,4)
-- Actual closed V3 owner transaction replay after durable schema migration.
local legacyUid=999;local v3Store=newStore(false)
local function manager(st,rt)return A.new({Store=st,Clock=function()return at end,AuthorizeOwner=function(_,action,payload)return Context.Authorize(ctx,action,payload,nil)end,IsDocked=function()return true end,CanCapture=function()return true end,ConstructionRuntime=rt})end
local v3=manager(v3Store,nil);local opened,ad=v3:Admit(legacyUid);ck(opened)
ck(v3Store:Transact(legacyUid,'fixture:v3-wallet','fixture:v3-wallet',function(v)v.Coins=2000;v.Aquarium.XP=3000;v.Aquarium.Level=C.GetLevel(3000);return true,{Kind='FixtureOnly'}end))
local oldOrder={Generation=ad.Generation,Sequence=v3Store:Get(legacyUid).NextSequence,RequestId='closed-v3-tank',Action='BuyTank',Payload={TankId='TankStarterC'}}
local oldResult=v3:ApplyOwner(legacyUid,oldOrder);ck(oldResult.Ok,tostring(oldResult.Reason));local oldSaved=v3Store:Get(legacyUid);eq(oldSaved.Coins,2000-C.OptionalTanks.TankStarterC.Cost);ck(v3:Release(legacyUid,ad.Generation))
local v4Store=newStore(true);local v4=manager(v4Store,runtime);local readmitted,newAd=v4:Admit(legacyUid);ck(readmitted);oldOrder.Generation=newAd.Generation
local migratedCurrent=v4Store:Get(legacyUid);eq(migratedCurrent.SchemaVersion,4);eq(migratedCurrent.Coins,oldSaved.Coins);ck(migratedCurrent.Aquarium.Tanks.TankStarterC)
local beforeReplay=b.Writes;local replay=v4:ApplyOwner(legacyUid,oldOrder);ck(replay.Ok and replay.Replayed);eq(replay.Result.CoinsSpent,oldResult.Result.CoinsSpent);eq(b.Writes,beforeReplay);eq(v4Store:Get(legacyUid).Coins,oldSaved.Coins)
local freshRetired=v4:ApplyOwner(legacyUid,{Generation=newAd.Generation,Sequence=migratedCurrent.NextSequence,RequestId='fresh-retired',Action='BuyTank',Payload={TankId='TankStarterC'}});ck(not freshRetired.Ok);eq(freshRetired.Reason,'GranularConstructionRequired');eq(b.Writes,beforeReplay)
-- No fake native construction proof can be accepted through owner remote.
local deniedRemote=service:ApplyOwner(102,cmd(102,'CommissionConstruction',{}));ck(not deniedRemote.Ok);eq(deniedRemote.Reason,'BadRequest')
print('V12 granular construction actual service/profile/receipt/lease six plot proof: '..n..' checks; '..b.Writes..' actual durable fixture writes')
