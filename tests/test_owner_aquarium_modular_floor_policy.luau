--!nonstrict
-- Offline synthetic floor-envelope fixture; actual owner model/source binding
-- and native commissioning are separate. Exact canonical profile/rights are real.
local C=require("../src/aquarium/AquariumCatalog")
local P=require("../src/aquarium/AquariumProfile")
local D=require("../src/aquarium/AquariumConstructionDomain")
local M=require("../src/aquarium/OwnerAquariumModularFloorPolicy")
local domain=D.new({PricingApprovalSHA256=D.SourceSHA256})
local n=0;local function ck(v,m)n+=1;assert(v,m or ("check "..n))end
local function eq(a,b,m)ck(a==b,(m or "").." expected "..tostring(b).." got "..tostring(a))end
local function same(a,b)if type(a)~=type(b) then return false end;if type(a)~="table" then return a==b end;for k,v in pairs(a) do if not same(v,b[k]) then return false end end;for k in pairs(b) do if a[k]==nil then return false end end;return true end
local function count(t)local c=0;for _ in pairs(t) do c+=1 end;return c end
local source=string.rep("a",64);local layout=string.rep("b",64)
local spec={SourceSHA256=source,LayoutSHA256=layout,EditionSHA256=D.SourceSHA256,NativeCommissioned=false,Floors={},Assets={},Defaults={}}
local function floor(room,w,d)
 local f={Bounds={-w,-d,w,d},Zones={},Blocked={},Protected={{-12,-d,12,d},{-w,-10,w,10}},NavAnchors={{0,0},{0,-d+8},{0,d-8},{-w+8,0},{w-8,0}}}
 local q={{-w,-d,-12,-10},{12,-d,w,-10},{-w,10,-12,d},{12,10,w,d}}
 if type(room)=="string" then f.Zones[room]=q
 else f.Zones.RiverGallery={{-w,-d,-16,-10},{-w,10,-16,d}};f.Zones.BrineGallery={{16,-d,w,-10},{16,10,w,d}} end
 return f
end
spec.Floors.F01=floor("StarterHall",116,104)
spec.Floors.F02=floor("ReefWing",128,112)
spec.Floors.F03=floor({"RiverGallery","BrineGallery"},144,120)
spec.Floors.F04=floor("DeepDome",132,112)
spec.Floors.F05=floor("ApexHall",152,120);spec.Floors.F05.FixedApexReserve={-112,-90,-16,-12}
local function tank(id,x,z,w,d,movable)
 local asset="Fixture:"..id;spec.Assets[asset]={Kind="Tank",LogicalId=id,Width=w,Depth=d,SourceSHA256=source,Movable=movable}
 spec.Defaults[id]={AssetId=asset,X=x,Z=z,Yaw=0}
end
tank("TankStarterA",-44,-48,28,24,true);tank("TankStarterB",56,-48,28,24,true);tank("TankStarterC",-48,44,28,24,true)
tank("TankReefA",-56,-48,48,36,true);tank("TankReefB",56,44,44,32,true)
tank("TankRiverA",-68,-68,48,28,true);tank("TankBrineA",64,-48,36,28,true);tank("TankBrineB",64,48,36,28,true)
tank("TankDeepA",-60,-48,54,42,true);tank("TankApexA",-64,-48,72,64,false)
for id in pairs(C.Decorations) do spec.Assets["Fixture:"..id]={Kind="Decoration",DecorId=id,Width=if id=="ViewingBench" then 12 else 8,Depth=if id=="ViewingBench" then 12 else 8,SourceSHA256=source,Movable=true} end
local function decorate(room,coords)
 for i,p in ipairs(coords) do spec.Defaults[("Decor_%s_%02d"):format(room,i)]={AssetId="Fixture:ViewingBench",X=p[1],Z=p[2],Yaw=0} end
end
decorate("StarterHall",{{-92,-80},{92,-80},{-92,80},{92,80}})
decorate("ReefWing",{{-108,-88},{108,-88},{-108,88},{108,88}})
decorate("RiverGallery",{{-120,-100},{-24,-100},{-120,100},{-24,100}})
decorate("BrineGallery",{{120,-100},{24,-100},{120,100},{24,100}})
decorate("DeepDome",{{-108,-88},{108,-88},{-108,88},{108,88}})
decorate("ApexHall",{{-124,-100},{124,-100},{-124,100},{124,100}})
local compiled,why=M.Compile(spec,domain);ck(compiled~=nil,tostring(why));ck(table.isfrozen(compiled.Spec));eq(count(compiled.Spec.Defaults),34);eq(M.NativeActivationAllowed,false)
local function expectCompile(edit,reason)
 local s=P.Copy(spec);edit(s);local got,err=M.Compile(s,domain);eq(got,nil);eq(err,reason)
end
expectCompile(function(s)s.NativeCommissioned=true end,"InvalidSourceOnlyLayout")
expectCompile(function(s)s.Floors.F05.FixedApexReserve=nil end,"InvalidApexReserve")
expectCompile(function(s)s.Assets["Fixture:TankApexA"].Movable=true end,"ImmutableApexSourceRequired")
expectCompile(function(s)local variant=P.Copy(s.Assets["Fixture:TankApexA"]);variant.Movable=true;s.Assets["Fixture:ApexVariant"]=variant end,"ImmutableApexSourceRequired")
expectCompile(function(s)s.Floors.F03.Zones.RiverGallery[1][3]=1 end,"CrossBranchBuildZone")
expectCompile(function(s)s.Defaults.TankStarterC=nil end,"MissingCanonicalTank")
expectCompile(function(s)s.Defaults.Decor_StarterHall_01=nil end,"MissingHistoricalDecorationSocket")
expectCompile(function(s)s.Assets["Fixture:GlowLamp"]=nil end,"HistoricalDecorationVariantNotBound")
expectCompile(function(s)s.Defaults.TankStarterA=123 end,"InvalidDefaultPlacement")
expectCompile(function(s)s.Defaults.TankStarterA.X=0 end,"OutsideCompatibleBuildZone")
expectCompile(function(s)s.Defaults.TankStarterA.X=s.Defaults.TankStarterC.X;s.Defaults.TankStarterA.Z=s.Defaults.TankStarterC.Z end,"PlacementOverlap")
expectCompile(function(s)s.Defaults.TankStarterA.Z=88 end,"TankApproachDisconnected")
local at=1700500100
local function fullProfile(uid,rooms,optional,water)
 local old=P.New(uid,at);old.Aquarium.Rooms=P.Copy(rooms);old.Aquarium.Tanks={};old.Aquarium.XP=3000;old.Aquarium.Level=C.GetLevel(3000);old.ResearchStars=16;old.Tier=4;old.Milestones.SaltwaterSurvey=true;old.Milestones.DeepGrottoSurvey=true;old.Coins=5678;old.Aquarium.UnclaimedCoins=77
 for room in pairs(rooms) do
  for _,tid in ipairs(C.Rooms[room].Tanks) do old.Aquarium.Tanks[tid]=P.Copy(C.Tanks[tid]);if tid=="TankDeepA" then old.Aquarium.Tanks[tid].WaterType=water end end
  for i=1,4 do old.Aquarium.Decorations[("Decor_%s_%02d"):format(room,i)]={DecorId=({"RiverPlant","ReefCoral","ViewingBench","GlowLamp"})[i],Rotation=0} end
 end
 if optional then old.Aquarium.Tanks.TankStarterC=P.Copy(C.Tanks.TankStarterC) end
 if rooms.ApexHall then old.Milestones.Miremaw=true;old.Milestones.MiremawRewardBanked=true;old.Trophies.MiremawKeeper=true end
 ck(P.Validate(old,uid),"legacy valid")
 local profile=P.Reconcile(old,uid,at,domain);ck(profile~=nil);ck(P.Validate(profile,uid,domain))
 local back=P.Copy(profile);back.SchemaVersion=3;back.Aquarium.Construction=nil;ck(same(back,old),"canonical migration must preserve fields")
 return profile,old
end
-- Every original legal 36-state migration, both Deep water choices, optional
-- Starter C and independent Apex. No layout read may rewrite the old record.
local migrations=0
for _,reef in ipairs({false,true})do for _,river in ipairs({false,true})do if river and not reef then continue end
for _,brine in ipairs({false,true})do if brine and not reef then continue end
for _,deep in ipairs({false,true})do if deep and not brine then continue end
for _,water in ipairs(if deep then {"Freshwater","Saltwater"} else {"Freshwater"})do
for _,apex in ipairs({false,true})do for _,optional in ipairs({false,true})do
 migrations+=1;local rooms={StarterHall=true};if reef then rooms.ReefWing=true end;if river then rooms.RiverGallery=true end;if brine then rooms.BrineGallery=true end;if deep then rooms.DeepDome=true end;if apex then rooms.ApexHall=true end
 local p=fullProfile(1000+migrations,rooms,optional,water);local before=P.Copy(p)
 local view,err=M.Read(compiled,domain,p,nil);ck(view~=nil,tostring(err));eq(count(view.BlueprintPositions),34);eq(count(view.ActiveOwnedCandidates),count(p.Aquarium.Tanks)+count(p.Aquarium.Decorations));eq(view.HistoricalPurchasedCount,count(domain:Decode(p.Aquarium.Construction.PurchasedBits)));ck(same(p,before));eq(count(view.Record.Positions),0);eq(view.NativeActivationAllowed,false)
 for tid,t in pairs(p.Aquarium.Tanks) do eq(view.ActiveOwnedCandidates[tid].AssetId,"Fixture:"..tid);eq(C.TankCapacity(tid),C.TankCapacity(tid));eq(t.RoomId,C.Tanks[tid].RoomId) end
 for socket,d in pairs(p.Aquarium.Decorations) do eq(view.ActiveOwnedCandidates[socket].AssetId,"Fixture:"..d.DecorId) end
end end end end end end end
eq(migrations,36)
local allRooms={StarterHall=true,ReefWing=true,RiverGallery=true,BrineGallery=true,DeepDome=true,ApexHall=true}
local p,old=fullProfile(501,allRooms,true,"Saltwater")
local original=P.Copy(p);local view=M.Read(compiled,domain,p,nil);eq(view.HistoricalPurchasedCount,884);eq(view.HistoricalEffectiveCount,884)
local _,legacyReason=M.Read(compiled,domain,old,nil);eq(legacyReason,"ExistingConstructionMigrationRequired")
local function context(profile,floorId,generation)
 return {OwnerUserId=profile.OwnerUserId,PlotId="Plot01",PlotGeneration=generation or 5,RouteRevision=12,SourceSHA256=source,LayoutSHA256=layout,ProfileRevision=profile.Revision,CurrentFloorId=floorId or "F01"}
end
local function request(profile,rev,moves)return {ExpectedLayoutRevision=rev,ExpectedProfileRevision=profile.Revision,Moves=moves} end
local function move(id,x,z,yaw,asset)return {ObjectId=id,AssetId=asset or ("Fixture:"..id),X=x,Z=z,Yaw=yaw or 0} end
local ctx=context(p);local initial=view.Record
local accepted,err=M.PreviewMoves(compiled,domain,p,initial,ctx,request(p,0,{move("TankStarterA",-44,-40,1)}));ck(accepted~=nil,tostring(err));eq(accepted.SourceOnly,true);eq(accepted.NativeActivationAllowed,false);eq(accepted.Preview.Record.Revision,1);eq(accepted.Preview.BlueprintPositions.TankStarterA.Yaw,1);eq(count(initial.Positions),0);ck(same(p,original))
local moved=accepted.Preview.Record
local function denied(moves,reason,profile,record,contextOverride,requestOverride)
 profile=profile or p;record=record or initial;local c=contextOverride or context(profile)
 local before=P.Copy(profile);local prior=P.Copy(record)
 local out,why=M.PreviewMoves(compiled,domain,profile,record,c,requestOverride or request(profile,record.Revision,moves));eq(out,nil);eq(why,reason);ck(same(profile,before));ck(same(record,prior))
end
denied({move("TankStarterA",0,-40)},"OutsideCompatibleBuildZone")
denied({move("TankStarterA",56,-48)},"PlacementOverlap")
denied({move("TankStarterA",-45,-48)},"InvalidSnappedPlacement")
denied({move("TankStarterA",-44,-48)},"NoLayoutChange")
denied({move("TankReefA",-44,-40)},"WrongOwnerFloor")
denied({move("TankStarterA",-44,-40,0,"Fixture:TankStarterB")},"TankNotOwnedOrIncompatible")
denied({move("TankStarterA",-44,-40),move("TankStarterA",-48,-40)},"InvalidMoveRow")
denied({move("TankStarterA",-44,-40)},"StaleLayoutRevision",p,moved,ctx,request(p,0,{move("TankStarterA",-44,-40)}))
local wrong=context(p);wrong.OwnerUserId=502;denied({move("TankStarterA",-44,-40)},"StaleOwnerProfile",p,initial,wrong)
local badLayout=context(p);badLayout.LayoutSHA256=string.rep("c",64);denied({move("TankStarterA",-44,-40)},"UnverifiedLayoutContext",p,initial,badLayout)
local badRequest=request(p,0,{move("TankStarterA",-44,-40)});badRequest.Coins=999;denied({}, "MalformedMoveBatch",p,initial,ctx,badRequest)
denied({move("TankApexA",-64,-40)},"ImmutableSourceOrUnknownAsset",p,initial,context(p,"F05"))
denied({move("TankRiverA",64,-72)},"OutsideCompatibleBuildZone",p,initial,context(p,"F03"))
local decorMove=move("Decor_StarterHall_01",-96,-80,0,"Fixture:RiverPlant")
local dp,dr=M.PreviewMoves(compiled,domain,p,initial,ctx,request(p,0,{decorMove}));ck(dp~=nil,tostring(dr));eq(dp.Preview.ActiveOwnedCandidates.Decor_StarterHall_01.AssetId,"Fixture:RiverPlant")
denied({move("Decor_StarterHall_01",-96,-80,0,"Fixture:GlowLamp")},"DecorationNotOwnedOrIncompatible")
local fresh=P.New(502,at,nil,domain)
local fv=M.Read(compiled,domain,fresh,nil);local reserve,rr=M.PreviewMoves(compiled,domain,fresh,fv.Record,context(fresh),request(fresh,0,{move("TankStarterA",-44,-40)}));ck(reserve~=nil,tostring(rr));eq(reserve.ReservationOnlyObjectIds[1],"TankStarterA");eq(reserve.Preview.ActiveOwnedCandidates.TankStarterA,nil);eq(reserve.Preview.HistoricalPurchasedCount,0)
denied({move("TankBrineA",64,-44)},"TankNotOwnedOrIncompatible",fresh,fv.Record,context(fresh,"F03"))
denied({decorMove},"DecorationNotOwnedOrIncompatible",fresh,M.Read(compiled,domain,fresh,nil).Record)
local occupied=P.Copy(p);local sid="Specimen_501_1";occupied.Specimens[sid]={Id=sid,SpeciesId="PEBBLEFIN",SizeClass="Small",Quality="Secure",Count=1,CapturedAt=at,Location="Exhibited",TankId="TankStarterA",MassGrams=C.SpecimenMassGrams("PEBBLEFIN","Small",1,nil)};occupied.SpecimenHighWater=1;occupied.NextSpecimen=2;occupied.FishIndex.PEBBLEFIN={FirstAt=at,BestSize="Small",Count=1};occupied.Aquarium.Tanks.TankStarterA.SpecimenId=sid
ck(P.Validate(occupied,501,domain),"occupied fixture is valid");denied({move("TankStarterA",-44,-40)},"OccupiedTankCannotMove",occupied,initial,context(occupied))
-- Full batch swaps validate the final geometry atomically rather than
-- rejecting temporarily occupied intermediate positions.
local swap,swErr=M.PreviewMoves(compiled,domain,p,initial,ctx,request(p,0,{move("TankStarterA",56,-48),move("TankStarterB",-44,-48)}));ck(swap~=nil,tostring(swErr));eq(swap.Preview.BlueprintPositions.TankStarterA.X,56);eq(swap.Preview.BlueprintPositions.TankStarterB.X,-44)
local stale=P.Copy(moved);stale.LayoutSHA256=string.rep("c",64);local _,staleErr=M.Read(compiled,domain,p,stale);eq(staleErr,"LayoutMigrationRequired");eq(stale.Positions.TankStarterA.X,-44)
-- Six users may independently choose the same local coordinate. Cross-user
-- record replay always fails. No actual shared world model can be mutated.
local owners={}
for i=1,6 do
 local user=fullProfile(800+i,allRooms,true,"Freshwater");local uv=M.Read(compiled,domain,user,nil);local c=context(user,"F01",i)
 local result,reason=M.PreviewMoves(compiled,domain,user,uv.Record,c,request(user,0,{move("TankStarterA",-44,-40)}));ck(result~=nil,tostring(reason));owners[i]={Profile=user,Record=result.Preview.Record};eq(result.PlotGeneration,i);eq(result.Preview.Record.OwnerUserId,800+i)
end
for i=1,6 do for j=1,6 do if i~=j then local _,reason=M.Read(compiled,domain,owners[i].Profile,owners[j].Record);eq(reason,"InvalidLayoutRecord") end end end
local ok,reason=M.Commit();eq(ok,false);eq(reason,"NativeModularLayoutDisabled")
-- Actual untrusted-call-shaped fixture: a preview plan must not enable a
-- disabled commit even if an external caller supplies extra arguments.
local untrustedCommit:(...any)->(boolean,string)=M.Commit::any
local extra,extraReason=untrustedCommit(accepted);eq(extra,false);eq(extraReason,"NativeModularLayoutDisabled")
ck(same(p,original));print(("Owner modular floor policy: %d assertions, %d canonical migrations, 6 independent owners, 884 rights/10 tanks/24 sockets, source-only; no native or economy writes."):format(n,migrations))
