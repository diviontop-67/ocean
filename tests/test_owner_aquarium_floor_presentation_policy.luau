--!nonstrict
local C=require("../src/aquarium/AquariumCatalog");local P=require("../src/aquarium/AquariumProfile");local D=require("../src/aquarium/AquariumConstructionDomain");local M=require("../src/aquarium/OwnerAquariumFloorPresentationPolicy")
local d=D.new({PricingApprovalSHA256=D.SourceSHA256});local n=0;local function ck(x,m)n+=1;assert(x,m or ("check "..n))end;local function eq(a,b,m)ck(a==b,(m or "").." expected "..tostring(b).." got "..tostring(a))end
local source=string.rep("a",64);local layout=string.rep("b",64);local hash=string.rep("c",64);local manifest={NativeCommissioned=false,SourceSHA256=source,LayoutSHA256=layout,ManifestSHA256=hash,Groups={}}
local function group(id,role,floor,room,paid,decorSocket,decor,far,ntri)
 local g={Id=id,FloorId=floor,RoomId=room,Role=role,PaidId=paid,DecorSocketId=decorSocket,DecorId=decor,NearSHA256=hash,NearTriangles=ntri or 900,ClientVisualOnly=true,IndependentPhysicalAuthority=true}
 if far then g.FarSHA256=hash;g.FarTriangles=400 end;table.insert(manifest.Groups,g);return g
end
local function protected(id,role)table.insert(manifest.Groups,{Id=id,Role=role,ClientVisualOnly=false})end
protected("LiftCabin","ProtectedServerSource");protected("WetMarker","ProtectedServerSource");protected("ReturnGuard","ProtectedServerSource");protected("OuterShell","ExteriorImmutableSource")
group("A_Visual","PaidVisual","F01","StarterHall","Exhibit:TankStarterA:BasePlate",nil,nil,true)
group("A_PrivateFloor","PaidVisual","F01","StarterHall","StarterHall:Bay:02_01:Foundation",nil,nil,true)
group("Starter_Default","NeutralBaselineVisual","F01","StarterHall",nil,nil,nil,true)
group("Starter_PurchasedPlant","OwnedDecorationVisual","F01","StarterHall",nil,"Decor_StarterHall_01","RiverPlant",true)
group("Reef_Visual","PaidVisual","F02","ReefWing","Exhibit:TankReefA:TankBase",nil,nil,true)
group("Reef_NearOnly","NeutralBaselineVisual","F02","ReefWing")
group("River_Visual","PaidVisual","F03","RiverGallery","Exhibit:TankRiverA:TankBase",nil,nil,true)
group("Brine_Visual","PaidVisual","F03","BrineGallery","Exhibit:TankBrineA:TankBase",nil,nil,true)
group("Apex_Visual","PaidVisual","F05","ApexHall","Exhibit:TankApexA:LowerRecessedPlinth",nil,nil,true)
local comp,err=M.Compile(manifest,d);ck(comp~=nil,err);eq(comp.ProtectedUntouchedCount,4)
local bad=P.Copy(manifest);bad.Groups[1].PaidId="StarterHall:Bay:02_01:Foundation";local _,why=M.Compile(bad,d);eq(why,"ProtectedSourceCannotBeCulledOrCharged")
bad=P.Copy(manifest);bad.Groups[5].RoomId="BrineGallery";bad.Groups[5].FloorId="F03";_,why=M.Compile(bad,d);eq(why,"HistoricalPayerMismatch")
bad=P.Copy(manifest);bad.Groups[5].IndependentPhysicalAuthority=false;_,why=M.Compile(bad,d);eq(why,"UnverifiedDecorativeVisualSource")
local time=1700500100
local function profile(uid,all)
 local p=P.New(uid,time);if all then
  p.Aquarium.Rooms={};p.Aquarium.Tanks={};p.Aquarium.XP=3000;p.Aquarium.Level=C.GetLevel(3000);p.ResearchStars=16;p.Tier=4;p.Milestones.SaltwaterSurvey=true;p.Milestones.DeepGrottoSurvey=true;p.Milestones.Miremaw=true;p.Milestones.MiremawRewardBanked=true;p.Trophies.MiremawKeeper=true
  for r,v in pairs(C.Rooms)do p.Aquarium.Rooms[r]=true;for _,id in ipairs(v.Tanks)do p.Aquarium.Tanks[id]=P.Copy(C.Tanks[id])end end;p.Aquarium.Tanks.TankStarterC=P.Copy(C.Tanks.TankStarterC)
 end
 p.Aquarium.Decorations.Decor_StarterHall_01={DecorId="RiverPlant",Rotation=0};local q=P.Reconcile(p,uid,time,d);ck(q and P.Validate(q,uid,d));return q
end
local p=profile(101,true)
local function ctx(owner,viewer,kind,floor,rooms)
 return {OwnerUserId=owner.OwnerUserId,ViewerUserId=viewer,ViewerKind=kind,PlotId="Plot01",PlotGeneration=7,RouteRevision=2,SourceSHA256=source,LayoutSHA256=layout,ProfileRevision=owner.Revision,LayoutRevision=3,CurrentFloorId=floor,ActualCurrentFloorVerified=true,AuthorizedRooms=rooms,Mobile=false}
end
local c=ctx(p,101,"Owner","F01",{StarterHall=true,ReefWing=true})
local st=M.new(comp,d);local plan,why=st:Preview(p,c);ck(plan~=nil,why);eq(#plan.CurrentNearGroups,4);eq(#plan.AdjacentFarGroups,0);eq(plan.NativeActivationAllowed,false);ck(plan.ProtectedServerSourceUntouched and plan.AllOtherClientDecorDormant)
for _=1,300 do eq(st:Preview(p,c),plan)end;eq(st.Work.PlanBuilds,1);eq(st.Work.SourceRowsScanned,4)
local lease=plan.LeaseKey;c.TrustedLiftTarget={Token=71,LeaseKey=lease,Origin="F01",Target="F02",TravelMode="StackPhysical",Phase="Traveling",ServerAuthorizedTarget=true}
local warm=st:Preview(p,c);eq(#warm.CurrentNearGroups,4);eq(warm.TargetWarmMetadata.FloorId,"F02");eq(#warm.AdjacentFarGroups,0);eq(warm.TargetWarmMetadata.OnlyCriticalSourceFromLift,true);eq(st.Work.SourceRowsScanned,8)
c.TrustedLiftTarget.Token=72;c.TrustedLiftTarget.Target="F05";_,why=st:Preview(p,c);eq(why,"TargetFloorNotAuthorized")
c.TrustedLiftTarget=nil;c.VerifiedVisibleAdjacentFloor={LeaseKey=lease,FloorId="F02",VisibleWindowGeometryVerified=true}
local far=st:Preview(p,c);eq(#far.CurrentNearGroups,4);eq(#far.AdjacentFarGroups,1);eq(far.AdjacentFarGroups[1].Id,"Reef_Visual");eq(far.FarTriangles,400)
c.VerifiedVisibleAdjacentFloor.FloorId="F05";_,why=st:Preview(p,c);eq(why,"UnverifiedAdjacentWindow")
c.VerifiedVisibleAdjacentFloor=nil;c.CurrentFloorId="F03";c.AuthorizedRooms={RiverGallery=true};local branch=st:Preview(p,c);eq(#branch.CurrentNearGroups,1);eq(branch.CurrentNearGroups[1].Id,"River_Visual")
local fresh=P.New(102,time,nil,d);local fctx=ctx(fresh,102,"Owner","F01",{StarterHall=true});local fp=st:Preview(fresh,fctx);eq(#fp.CurrentNearGroups,1);eq(fp.CurrentNearGroups[1].Id,"Starter_Default")
local publicctx=ctx(fresh,201,"Public","F01",{StarterHall=true});local pp=st:Preview(fresh,publicctx);eq(#pp.CurrentNearGroups,0)
local fake=ctx(fresh,201,"Owner","F01",{StarterHall=true});_,why=st:Preview(fresh,fake);eq(why,"InvalidTrustedPresentationContext")
for i=1,6 do
 local q=profile(600+i,true);local c2=ctx(q,q.OwnerUserId,"Owner","F03",{BrineGallery=true});c2.PlotId="Plot0"..i;c2.PlotGeneration=i
 local r=M.new(comp,d):Preview(q,c2);eq(#r.CurrentNearGroups,1);eq(r.CurrentNearGroups[1].Id,"Brine_Visual");ck(string.find(r.LeaseKey,c2.PlotId,1,true))
end
st:Retire();local _,r=M.BindNative();eq(r,"NativeFloorPresentationCommissioningRequired")
print("Source-only owner floor visibility "..n.." assertions, 300 unchanged view requests shared exact plan (one scan), current Near/target metadata only, protected sources untouched.")
-- Even an accidentally reused profile table cannot preserve stale visual
-- ownership; canonical bits/decor/public signatures participate in cache.
local stable=P.Copy(p);local stableCtx=ctx(stable,101,"Owner","F01",{StarterHall=true})
local cache=M.new(comp,d);eq(#cache:Preview(stable,stableCtx).CurrentNearGroups,4)
stable.Aquarium.Decorations.Decor_StarterHall_01=nil
eq(#cache:Preview(stable,stableCtx).CurrentNearGroups,3);eq(cache.Work.PlanBuilds,2)
-- Visitor source availability derives public/stocked canonical candidate only,
-- never accepts a client public-room/rights claim or creates a native proof.
local scope={OwnerUserId=p.OwnerUserId,PlotId="Plot01",PlotGeneration=7,RouteRevision=2,ProfileRevision=p.Revision,SourceSHA256=source,LayoutSHA256=layout,ActualLeaseVerified=true}
local available,why=M.PublicTourAvailability(comp,d,p,scope);ck(available,tostring(why));eq(available.NativeActivationAllowed,false);eq(next(available.CandidatePublicTanks),nil);ck(available.PublicRooms.StarterHall)
local stocked=P.Copy(p);local sid="Specimen_101_1";stocked.Specimens[sid]={Id=sid,SpeciesId="PEBBLEFIN",SizeClass="Small",Quality="Secure",Count=1,CapturedAt=time,Location="Exhibited",TankId="TankStarterA",MassGrams=C.SpecimenMassGrams("PEBBLEFIN","Small",1,nil)};stocked.SpecimenHighWater=1;stocked.NextSpecimen=2;stocked.FishIndex.PEBBLEFIN={FirstAt=time,BestSize="Small",Count=1};stocked.Aquarium.Tanks.TankStarterA.SpecimenId=sid
ck(P.Validate(stocked,101,d));local av=M.PublicTourAvailability(comp,d,stocked,scope);eq(av.CandidatePublicTanks.TankStarterA.FishCount,1);eq(av.CandidatePublicTanks.TankStarterA.FloorId,"F01");ck(av.RequiresActualRouteAndDockProof);eq(av.CandidatePublicTanks.TankStarterA.SpecimenId,nil)
local forged=P.Copy(scope);forged.PublicRooms={ApexHall=true};local denied,reason=M.PublicTourAvailability(comp,d,stocked,forged);eq(denied,nil);eq(reason,"InvalidTrustedTourContext")
print("Public tour candidate projection and same-table cache ownership regression: total "..n.." assertions")
