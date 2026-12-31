--!nonstrict
local fs=require("@lune/fs");local serde=require("@lune/serde")
local C=require("../src/aquarium/AquariumCatalog");local D=require("../src/aquarium/AquariumConstructionDomain");local P=require("../src/aquarium/AquariumProfile");local M=require("../src/aquarium/OwnerAquariumModularFloorPolicy")
local d=D.new({PricingApprovalSHA256=D.SourceSHA256})
local spec=require("../src/aquarium/OwnerAquariumModularLayoutData")
local exact=serde.decode("json",fs.readFile("docs/overhaul/OWNER_LARGE_MODULAR_LAYOUT_POLICY_INPUT_V2.json"))
local function same(a,b)if type(a)~=type(b)then return false end;if type(a)~="table"then return a==b end;for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
assert(same(spec,exact) and table.isfrozen(spec),"generated actual layout must match exact source fixture")
local compiled,why=M.Compile(spec,d);assert(compiled,tostring(why))
local p=P.New(100,1700500100,nil,d);local view,err=M.Read(compiled,d,p,nil);assert(view,tostring(err))
local n=0;for _ in pairs(view.BlueprintPositions) do n+=1 end;assert(n==34);assert(spec.Assets["CanonicalSource:TankStarterC"].Depth==28)
assert(view.HistoricalPurchasedCount==0 and next(view.ActiveOwnedCandidates)==nil)
print("Exact measured modular World plan source compile verified: all 34 historical fit witnesses, 5 floors, "..view.Geometry.VisitedGridCells.." reachable conservative samples, native=false.")
-- Each of the nine ordinary canonical tanks can in fact move to at least
-- one different snapped location on the exact measured floor proposal.
local old=P.New(101,1700500100);old.Aquarium.Rooms={};old.Aquarium.Tanks={};old.Aquarium.XP=3000;old.Aquarium.Level=C.GetLevel(3000);old.ResearchStars=16;old.Tier=4;old.Milestones.SaltwaterSurvey=true;old.Milestones.DeepGrottoSurvey=true;old.Milestones.Miremaw=true;old.Milestones.MiremawRewardBanked=true;old.Trophies.MiremawKeeper=true
for room,def in pairs(C.Rooms) do
 old.Aquarium.Rooms[room]=true;for _,tid in ipairs(def.Tanks) do old.Aquarium.Tanks[tid]=P.Copy(C.Tanks[tid]) end
 for i=1,4 do old.Aquarium.Decorations[("Decor_%s_%02d"):format(room,i)]={DecorId=({"RiverPlant","ReefCoral","ViewingBench","GlowLamp"})[i],Rotation=0} end
end
old.Aquarium.Tanks.TankStarterC=P.Copy(C.Tanks.TankStarterC)
local full=P.Reconcile(old,101,1700500100,d);assert(full and P.Validate(full,101,d))
local base=M.Read(compiled,d,full,nil);assert(base.HistoricalPurchasedCount==884)
local floors={StarterHall="F01",ReefWing="F02",RiverGallery="F03",BrineGallery="F03",DeepDome="F04",ApexHall="F05"}
local actualAlternates=0
for tid,tank in pairs(C.Tanks) do
 local f=floors[tank.RoomId];local pos=base.BlueprintPositions[tid]
 local ctx={OwnerUserId=101,PlotId="Plot03",PlotGeneration=21,RouteRevision=7,SourceSHA256=spec.SourceSHA256,LayoutSHA256=spec.LayoutSHA256,ProfileRevision=full.Revision,CurrentFloorId=f}
 local found=false
 for _,dir in ipairs({{4,0},{-4,0},{0,4},{0,-4}})do
  local result,reason=M.PreviewMoves(compiled,d,full,base.Record,ctx,{ExpectedLayoutRevision=0,ExpectedProfileRevision=full.Revision,Moves={{ObjectId=tid,AssetId=pos.AssetId,X=pos.X+dir[1],Z=pos.Z+dir[2],Yaw=pos.Yaw}}})
  if tid=="TankApexA" then assert(not result and reason=="ImmutableSourceOrUnknownAsset")
  elseif result then found=true;assert(result.Preview.HistoricalPurchasedCount==884 and result.Preview.ActiveOwnedCandidates[tid]);assert(result.Preview.Geometry.VerifiedBFSFloorCount==1 and result.AllOtherFloorsReusedPriorExactValidation);actualAlternates+=1;break end
 end
 if tid~="TankApexA" then assert(found,"No alternate valid source-plan snapped position for "..tid) end
end
assert(actualAlternates==9)
local first=spec.Defaults.TankStarterA;local ctx={OwnerUserId=100,PlotId="Plot01",PlotGeneration=4,RouteRevision=7,SourceSHA256=spec.SourceSHA256,LayoutSHA256=spec.LayoutSHA256,ProfileRevision=p.Revision,CurrentFloorId="F01"}
local ghost,why=M.PreviewMoves(compiled,d,p,view.Record,ctx,{ExpectedLayoutRevision=0,ExpectedProfileRevision=p.Revision,Moves={{ObjectId="TankStarterA",AssetId=first.AssetId,X=first.X-4,Z=first.Z,Yaw=0}}})
assert(ghost and ghost.ReservationOnlyObjectIds[1]=="TankStarterA" and ghost.Preview.ActiveOwnedCandidates.TankStarterA==nil and ghost.Preview.HistoricalPurchasedCount==0,tostring(why))
print("Exact measured plan: all 9 ordinary tanks have alternate validated snapped locations, fixed Apex protected, future Starter witness zero grant.")

local baseline=assert(M.Read(compiled,d,p,nil))
local corrupt=P.Copy(baseline.Record);local apex=P.Copy(baseline.BlueprintPositions.TankApexA);apex.X=-80;corrupt.Positions.TankApexA=apex
local bad,reason=M.Read(compiled,d,p,corrupt);assert(not bad and reason=="ImmutableCanonicalTank",tostring(reason))
local unchanged=P.Copy(baseline.Record);unchanged.Positions.TankApexA=P.Copy(baseline.BlueprintPositions.TankApexA);assert(M.Read(compiled,d,p,unchanged))
print("Immutable stored Apex geometry regression PASS")
