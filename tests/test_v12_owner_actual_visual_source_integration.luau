--!nonstrict
-- Exact actual source V4/363 candidate registry, no native asset IDs.
local C=require("../src/aquarium/AquariumCatalog")
local P=require("../src/aquarium/AquariumProfile")
local D=require("../src/aquarium/AquariumConstructionDomain")
local Policy=require("../src/aquarium/OwnerAquariumFloorPresentationPolicy")
local Data=require("../src/aquarium/OwnerAquariumActualVisualManifestData")
local Layout=require("../src/aquarium/OwnerAquariumModularLayoutData")
local Integration=require("../src/aquarium/OwnerAquariumSourceIntegration")
local Graph=require("../src/overhaul_world/OwnerTidelightProtectedVisitorGraphData")
local d=D.new({PricingApprovalSHA256=D.SourceSHA256})
local n=0;local function ck(x,m)n+=1;assert(x,m or ("check "..n))end;local function eq(a,b,m)ck(a==b,(m or "").." expected "..tostring(b).." got "..tostring(a))end
eq(Data.SourceSHA256,Layout.SourceSHA256);eq(Data.LayoutSHA256,Layout.LayoutSHA256);eq(Data.NativeCommissioned,false);eq(Data.ExcludedIllustrativePreviewBodyMeshCount,182)
local compiled,why=Policy.Compile(Data,d);ck(compiled,why)
local eligible={};local protected=0
for _,g in ipairs(Data.Groups)do
 if g.Role=="PaidVisual" then ck(g.ClientVisualOnly and g.IndependentPhysicalAuthority and d.Rows[g.PaidId]);eligible[g.Id]=g
 else ck(g.ClientVisualOnly==false and g.PaidId==nil);protected+=1 end
end
eq(compiled.ProtectedUntouchedCount,protected)
-- Actual bridge has the exact graph/authority identity. No native driver
-- is created: dependency fixtures are inert and BindNative remains false.
local bridge,err=Integration.new({GraphData=Graph,AquariumService={},SourceReader={},FloorPresentationPolicy=Policy,PresentationCompiled=compiled,Domain=d})
ck(bridge,err);eq(Integration.Expected.OwnerSourceSHA256,Data.SourceSHA256);eq(Integration.Expected.InteriorSourceSHA256,Data.ExactActualInteriorSourceSHA256)
local p=P.New(701,1700500100,nil,d)
local ctx={OwnerUserId=701,ViewerUserId=701,ViewerKind="Owner",PlotId="Plot01",PlotGeneration=1,RouteRevision=2,SourceSHA256=Data.SourceSHA256,LayoutSHA256=Data.LayoutSHA256,ProfileRevision=p.Revision,LayoutRevision=0,CurrentFloorId="F01",ActualCurrentFloorVerified=true,AuthorizedRooms={StarterHall=true},Mobile=false}
local st=Policy.new(compiled,d);local empty=st:Preview(p,ctx);eq(#empty.CurrentNearGroups,0);ck(empty.ProtectedServerSourceUntouched)
local old=P.New(701,1700500100);old.Aquarium.Rooms={};old.Aquarium.Tanks={};old.Aquarium.XP=3000;old.Aquarium.Level=C.GetLevel(3000);old.ResearchStars=16;old.Tier=4;old.Milestones.SaltwaterSurvey=true;old.Milestones.DeepGrottoSurvey=true;old.Milestones.Miremaw=true;old.Milestones.MiremawRewardBanked=true;old.Trophies.MiremawKeeper=true
for room,def in pairs(C.Rooms)do old.Aquarium.Rooms[room]=true;for _,tid in ipairs(def.Tanks)do old.Aquarium.Tanks[tid]=P.Copy(C.Tanks[tid])end end
old.Aquarium.Tanks.TankStarterC=P.Copy(C.Tanks.TankStarterC)
local full=P.Reconcile(old,701,1700500100,d);ck(full and P.Validate(full,701,d));ctx.ProfileRevision=full.Revision
local expected=0;for _,g in pairs(eligible)do if g.FloorId=="F01" then expected+=1 end end
local plan=st:Preview(full,ctx);eq(#plan.CurrentNearGroups,expected);ck(expected>0)
for _,g in ipairs(plan.CurrentNearGroups)do ck(eligible[g.Id] and eligible[g.Id].FloorId=="F01")end
ctx.AuthorizedRooms.ReefWing=true;ctx.TrustedLiftTarget={Token=12,LeaseKey=plan.LeaseKey,Origin="F01",Target="F02",TravelMode="StackPhysical",Phase="Traveling",ServerAuthorizedTarget=true}
local warm=st:Preview(full,ctx);eq(#warm.CurrentNearGroups,expected);eq(warm.TargetWarmMetadata.FloorId,"F02");eq(#warm.AdjacentFarGroups,0);eq(warm.NativeActivationAllowed,false)
local native,reason=Integration.BindNative();eq(native,nil);ck(reason)
print("Exact actual modular source visibility + authority bridge "..n.." assertions, "..protected.." physically protected source rows, "..expected.." current F01 decorative copy candidates, no native activation.")

local bad=P.Copy(Data);bad.ManifestSHA256=string.rep("a",64);local _,reject=Policy.Compile(bad,d);eq(reject,"WrongExactActualVisualManifest")
bad=P.Copy(Data);bad.Schema="changed";_,reject=Policy.Compile(bad,d);eq(reject,"WrongExactActualVisualManifest")
bad=P.Copy(Data);bad.ExactManifestCandidateRoleCounts.PaidVisual+=1;_,reject=Policy.Compile(bad,d);eq(reject,"WrongExactActualVisualManifest")
bad=P.Copy(Data);bad.Groups[2].NearTriangles=999;_,reject=Policy.Compile(bad,d);eq(reject,"WrongExactActualVisualManifest")
ck(Policy.Compile(P.Copy(Data),d),"exact copy is equivalent to frozen module")
print("Exact generated visual manifest identity regression PASS")
