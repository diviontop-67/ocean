--!nonstrict
local fs=require("@lune/fs");local serde=require("@lune/serde");local C=require("../src/aquarium/AquariumCatalog");local P=require("../src/aquarium/AquariumProfile");local D=require("../src/aquarium/AquariumConstructionDomain");local Policy=require("../src/aquarium/OwnerAquariumModularFloorPolicy");local Adapter=require("../src/aquarium/OwnerAquariumDesignServerProjection")
local spec=require("../src/aquarium/OwnerAquariumModularLayoutData");local d=D.new({PricingApprovalSHA256=D.SourceSHA256});local compiled=assert(Policy.Compile(spec,d))
local n=0;local function ck(x,m)n+=1;assert(x,m or ("check "..n))end;local function eq(a,b,m)ck(a==b,(m or "").." expected "..tostring(b).." got "..tostring(a))end
local p=P.New(100,1700500100,nil,d);local ctx={OwnerUserId=100,PlotId="Plot01",PlotGeneration=4,RouteRevision=7,SourceSHA256=spec.SourceSHA256,LayoutSHA256=spec.LayoutSHA256,ProfileRevision=p.Revision,CurrentFloorId="F01"}
local snap,why=Adapter.Snapshot(compiled,d,p,nil,ctx);ck(snap,why);eq(#snap.Options,3);eq(#snap.Positions,3);eq(snap.NativeActivationAllowed,false);eq(snap.OwnerUserId,nil);eq(snap.HistoricalPurchasedCount,nil);eq(snap.Record,nil);eq(snap.Profile,nil)
for _,o in ipairs(snap.Options)do eq(o.ReservationOnly,true);eq(o.Kind,"Tank");ck(o.Movable)end
local a=spec.Defaults.TankStarterA;local request={ExpectedLayoutRevision=0,ExpectedProfileRevision=p.Revision,Moves={{ObjectId="TankStarterA",AssetId=a.AssetId,X=a.X-4,Z=a.Z,Yaw=0}}}
local reply,err=Adapter.PreviewReply(compiled,d,p,nil,ctx,request);ck(reply,err);eq(reply.Ok,true);eq(reply.ReservationOnlyObjectIds[1],"TankStarterA");eq(reply.Record,nil);eq(reply.Preview,nil);eq(reply.OwnerUserId,nil);eq(reply.NativeActivationAllowed,false)
eq(p.Aquarium.Construction.PurchasedBits,d:EmptyBits());eq(next(p.Aquarium.Tanks),nil)
local forbidden=P.Copy(request);forbidden.Moves[1].X=0;local denied=Adapter.PreviewReply(compiled,d,p,nil,ctx,forbidden);eq(denied.Ok,false);eq(denied.Reason,"OutsideCompatibleBuildZone")
local malicious=P.Copy(request);malicious.Coins=0;local reject,reason=Adapter.PreviewReply(compiled,d,p,nil,ctx,malicious);eq(reject,nil);eq(reason,"MalformedMoveBatch")
local forged=P.Copy(ctx);forged.OwnerUserId=101;reject,reason=Adapter.Snapshot(compiled,d,p,nil,forged);eq(reject,nil);eq(reason,"UnverifiedLayoutContext")
-- Exact canonical old full public aquarium + historical decorations.
local old=P.New(100,1700500100);old.Aquarium.Rooms={};old.Aquarium.Tanks={};old.Aquarium.XP=3000;old.Aquarium.Level=C.GetLevel(3000);old.ResearchStars=16;old.Tier=4;old.Milestones.SaltwaterSurvey=true;old.Milestones.DeepGrottoSurvey=true;old.Milestones.Miremaw=true;old.Milestones.MiremawRewardBanked=true;old.Trophies.MiremawKeeper=true
for room,def in pairs(C.Rooms)do old.Aquarium.Rooms[room]=true;for _,tid in ipairs(def.Tanks)do old.Aquarium.Tanks[tid]=P.Copy(C.Tanks[tid])end;for i=1,4 do old.Aquarium.Decorations[("Decor_%s_%02d"):format(room,i)]={DecorId=({"RiverPlant","ReefCoral","ViewingBench","GlowLamp"})[i],Rotation=0}end end
old.Aquarium.Tanks.TankStarterC=P.Copy(C.Tanks.TankStarterC);local full=P.Reconcile(old,100,1700500100,d);ck(full and P.Validate(full,100,d));ctx.ProfileRevision=full.Revision
local both=Adapter.Snapshot(compiled,d,full,nil,ctx);eq(#both.Options,7);eq(#both.Positions,7)
for _,o in ipairs(both.Options)do eq(o.ReservationOnly,false);eq(o.Movable,true)end
ctx.CurrentFloorId="F05";local apex=Adapter.Snapshot(compiled,d,full,nil,ctx);local found=false
for _,o in ipairs(apex.Options)do if o.ObjectId=="TankApexA"then found=true;eq(o.Movable,false);eq(o.BlockReason,"ImmutableCanonicalTank")end end;ck(found)
local yes,why=Adapter.Commit();eq(yes,false);eq(why,"NativeModularLayoutDisabled")
print("Actual measured V2 owner builder safe server DTO "..n.." assertions; no native writes, no profile/receipt/price leakage or reservation grant.")
