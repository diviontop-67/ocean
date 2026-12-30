--!nonstrict
-- Real canonical owner state and source policies; only physical station/player
-- and read-only native layout readers are explicit server-side fixture doubles.
local C=require("../src/aquarium/AquariumCatalog")
local P=require("../src/aquarium/AquariumProfile")
local D=require("../src/aquarium/AquariumConstructionDomain")
local Slots=require("../src/aquarium/PlotRegistry")
local Policy=require("../src/aquarium/OwnerAquariumModularFloorPolicy")
local Data=require("../src/aquarium/OwnerAquariumModularLayoutData")
local Floor=require("../src/aquarium/OwnerAquariumFloorPresentationPolicy")
local Visual=require("../src/aquarium/OwnerAquariumActualVisualManifestData")
local Integration=require("../src/aquarium/OwnerAquariumSourceIntegration")
local Graph=require("../src/overhaul_world/OwnerTidelightProtectedVisitorGraphData")
local Bridge=require("../src/aquarium/OwnerAquariumDesignPreviewBridge")
local Rules=require("../src/overhaul_ui/OverhaulAquariumDesignRules")
local n=0;local function ck(v,msg)n+=1;assert(v,msg or ("assertion "..n))end
local function eq(a,b)ck(a==b,tostring(a).." != "..tostring(b))end
local function same(a,b)
 if type(a)~=type(b)then return false end;if type(a)~="table"then return a==b end
 for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true
end
local d=D.new({PricingApprovalSHA256=D.SourceSHA256});local compiled=assert(Policy.Compile(Data,d));local vis=assert(Floor.Compile(Visual,d))
local owner,fresh,tm=101,102,1700500100
local legacy=P.New(owner,tm);legacy.Aquarium.Rooms={};legacy.Aquarium.Tanks={};legacy.Aquarium.XP=3000;legacy.Aquarium.Level=C.GetLevel(3000);legacy.ResearchStars=16;legacy.Tier=4;legacy.Milestones.SaltwaterSurvey=true;legacy.Milestones.DeepGrottoSurvey=true;legacy.Milestones.Miremaw=true;legacy.Milestones.MiremawRewardBanked=true;legacy.Trophies.MiremawKeeper=true
for room,v in pairs(C.Rooms)do legacy.Aquarium.Rooms[room]=true;for _,tid in ipairs(v.Tanks)do legacy.Aquarium.Tanks[tid]=P.Copy(C.Tanks[tid])end;for i=1,4 do legacy.Aquarium.Decorations[("Decor_%s_%02d"):format(room,i)]={DecorId=({"RiverPlant","ReefCoral","ViewingBench","GlowLamp"})[i],Rotation=0}end end
legacy.Aquarium.Tanks.TankStarterC=P.Copy(C.Tanks.TankStarterC)
local profiles={[owner]=assert(P.Reconcile(legacy,owner,tm,d)),[fresh]=P.New(fresh,tm,nil,d)}
eq(assert(Policy.Read(compiled,d,profiles[owner],nil)).HistoricalPurchasedCount,884);eq(assert(Policy.Read(compiled,d,profiles[fresh],nil)).HistoricalPurchasedCount,0)
local actors={};local players={}
function players:GetPlayerByUserId(uid)return actors[uid]end
local function player(uid)local q={UserId=uid,Parent=players};function q:IsA(class)return class=="Player"end;actors[uid]=q;return q end
local a,b=player(owner),player(fresh)
local slots=Slots.new(6);local admissions={};for _,uid in ipairs({owner,fresh})do local ok,x=slots:Reserve(uid);ck(ok);ck(slots:Activate(uid,x.Generation));admissions[uid]=slots:GetAdmission(uid)end
local service={Plots=slots,Store={}};local active={[owner]=true,[fresh]=true}
function service:GetAdmission(uid)return slots:GetAdmission(uid)end
function service.Store:HasActiveLease(uid)return active[uid]==true end
function service.Store:Get(uid)return if profiles[uid]then P.Copy(profiles[uid])else nil end
function service:GetConstructionWorldState(plotId)local q=slots:GetPlot(plotId);if q and q.Ready and profiles[q.UserId]then return {OwnerUserId=q.UserId,PlotId=q.PlotId,Generation=q.Generation,Revision=profiles[q.UserId].Revision}end end
local states={}
for _,uid in ipairs({owner,fresh})do states[uid]={Floor="F01",RouteRevision=5,LayoutRevision=0,ViewRooms={StarterHall=true},BuildRooms={StarterHall=true},Station=true,BuildLeaseId="Design:"..uid,ReadVerified=true}end
local graph=Graph.CopySourceGraph()
local sourceReader={}
function sourceReader:ReadActualPlotSource(plotId)
 local ad=slots:GetPlot(plotId);if not ad or not ad.Ready then return nil end;local st=states[ad.UserId];local e=Integration.Expected;local site=Integration.SourcePlotCandidate(plotId)
 local q={ExactInstalledSourceLeaseVerified=true,OwnerUserId=ad.UserId,PlotId=plotId,PlotGeneration=ad.Generation,RouteRevision=st.RouteRevision,SourceSHA256=e.OwnerSourceSHA256,LayoutSHA256=e.LayoutSHA256,WorldOriginVerified=true,ExteriorOrigin=site.ExteriorOrigin,RemoteOrigin=site.RemoteOrigin,ExteriorYaw=site.ExteriorYaw,RemoteYaw=0,Floors={},InstalledPublicExhibitViews={}}
 for k,v in pairs(e)do if k~="OwnerSourceSHA256"then q[k]=v end end
 for f,z in pairs(graph.Floors)do q.Floors[f]={ZoneId=plotId..":"..f,VerifiedPublicRooms={},VerifiedPublicEdgeIds={},VerifiedAnchorIds={},ActualFloorInstalledVerified=true,ActualPublicRouteVerified=true,ActualProtectedRouteReady=true,ActualLiftDockSourceReady=true,PublicScenicAnchorId=z.ScenicAnchorId,ExactCriticalMarkerIds={f..":landing"},ExactCriticalAssetIds={},NoCriticalAssetsVerified=true}end
 return q
end
local function key(uid)local ad=slots:GetAdmission(uid);return table.concat({ad.PlotId,tostring(ad.Generation),tostring(states[uid].RouteRevision),Data.SourceSHA256,Data.LayoutSHA256},"|")end
function sourceReader:ReadActualViewerFloor(plotId,uid)
 local st=states[uid];local ad=slots:GetAdmission(uid);if not st or not ad or plotId~=ad.PlotId then return nil end
 return {ViewerUserId=uid,LeaseKey=key(uid),ActualCurrentFloorVerified=true,ActualZoneId=plotId..":"..st.Floor,CurrentFloorId=st.Floor,ViewerKind="Owner",ActualOwnerRoomAccessVerified=true,LayoutRevision=st.LayoutRevision,Mobile=false,AuthorizedRooms=P.Copy(st.ViewRooms),ActualRide=st.Ride}
end
local source=assert(Integration.new({AquariumService=service,SourceReader=sourceReader,GraphData=Graph,FloorPresentationPolicy=Floor,PresentationCompiled=vis,Domain=d}))
local station={};local stationHook=nil
function station:ReadOwnerDesignStation(actor,plotId,floor)
 if stationHook then stationHook(actor)end;local uid=actor.UserId;local st=states[uid];local ad=slots:GetAdmission(uid);if not ad then return nil end
 return {ActualOwnerDesignStationVerified=st.Station,CurrentInteractionPermitted=st.Station,OwnerUserId=uid,PlotId=plotId,PlotGeneration=ad.Generation,RouteRevision=st.RouteRevision,ProfileRevision=profiles[uid].Revision,LayoutRevision=st.LayoutRevision,SourceSHA256=Data.SourceSHA256,LayoutSHA256=Data.LayoutSHA256,CurrentFloorId=floor,BuildLeaseId=st.BuildLeaseId,ExactDesignStationId=plotId..":"..floor..":DesignStation",AuthorizedBuildRooms=P.Copy(st.BuildRooms)}
end
local reader={};local readHook=nil
function reader:ReadVerifiedLayout(uid,plotId,generation,sha)
 if readHook then readHook(uid)end;local st=states[uid];return{ReadVerified=st.ReadVerified,OwnerUserId=uid,PlotId=plotId,PlotGeneration=generation,LayoutSHA256=sha,Revision=st.LayoutRevision,Record=st.Record}
end
local clock=0
eq(Bridge.new({}),nil)
local bridge=assert(Bridge.new({AquariumService=service,SourceIntegration=source,DesignStationReader=station,LayoutReader=reader,Domain=d,Compiled=compiled,Players=players,Clock=function()return clock end}))
local function snap(actor)clock+=1;return bridge:Snapshot(actor)end
local function peek(actor,r)clock+=1;return bridge:Preview(actor,r)end
local function deny(actor,reason)local v,e=snap(actor);eq(v,nil);eq(e,reason)end
local sf={FloorId=true,LayoutRevision=true,ProfileRevision=true,GridStepUnits=true,UnitsPerStud=true,CoordinateLimitUnits=true,Options=true,Positions=true,SourceOnly=true,NativeActivationAllowed=true}
local rf={Ok=true,Reason=true,FloorId=true,PriorLayoutRevision=true,ExpectedProfileRevision=true,Moves=true,SourceOnly=true,NativeActivationAllowed=true,ReservationOnlyObjectIds=true}
local function checkedSnapshot(actor)
 local s,why=snap(actor);ck(s,tostring(why));ck(Rules.snapshot(s));for k in pairs(s)do ck(sf[k],k)end;eq(s.NativeActivationAllowed,false);eq(s.SourceOnly,true);return s
end
local function checkedReply(actor,req)
 local v,e=peek(actor,req);ck(v,tostring(e));for k in pairs(v)do ck(rf[k],k)end;eq(v.NativeActivationAllowed,false);eq(v.SourceOnly,true);ck(same(req.Moves,v.Moves));return v
end
local function request(uid,id0,dx,dz,revision)
 local x=Data.Defaults[id0];return {ExpectedLayoutRevision=states[uid].LayoutRevision,ExpectedProfileRevision=revision or profiles[uid].Revision,Moves={{ObjectId=id0,AssetId=x.AssetId,X=x.X+dx,Z=x.Z+dz,Yaw=x.Yaw}}}
end
local before=P.Copy(profiles)
local bad={UserId=owner,Parent=players};function bad:IsA(c)return c=="Player"end
deny(bad,"OwnerPlotUnavailable")
local ss=checkedSnapshot(a);eq(ss.FloorId,"F01")
local owned=checkedReply(a,request(owner,"TankStarterA",-4,0));eq(owned.Ok,true);eq(#owned.ReservationOnlyObjectIds,0)
local ns=checkedSnapshot(b);eq(#ns.Options,3);local reserve=checkedReply(b,request(fresh,"TankStarterA",-4,0));eq(reserve.Ok,true);eq(reserve.ReservationOnlyObjectIds[1],"TankStarterA")
eq(bridge.Work.ProfileCopies,2);ck(same(profiles,before))
for _=1,16 do checkedSnapshot(a)end;eq(bridge.Work.ProfileCopies,2)
-- Actual separate owner plot budgets: 4 instant requests, next denied.
clock+=1;for _=1,4 do ck(bridge:Snapshot(a))end
local denied,why=bridge:Snapshot(a);eq(denied,nil);eq(why,"DesignRateLimited");ck(bridge:Snapshot(b))
local count=bridge.Work.PreviewEvaluations
local malformed=request(owner,"TankStarterA",-4,0);malformed.OwnerUserId=fresh
denied,why=peek(a,malformed);eq(denied,nil);eq(why,"MalformedMoveBatch");eq(bridge.Work.PreviewEvaluations,count)
local sparse=request(owner,"TankStarterA",-4,0);sparse.Moves[3]=P.Copy(sparse.Moves[1]);sparse.Moves[1]=nil
denied,why=peek(a,sparse);eq(denied,nil);eq(why,"MalformedMoveBatch")
-- F3 both owned/visible, but station authorized only River branch.
states[owner].Floor="F03";states[owner].ViewRooms={RiverGallery=true,BrineGallery=true};states[owner].BuildRooms={RiverGallery=true}
ss=checkedSnapshot(a);eq(ss.FloorId,"F03");ck(#ss.Options>0)
for _,o in ipairs(ss.Options)do eq(C.Tanks[o.ObjectId] and C.Tanks[o.ObjectId].RoomId or C.DecorationSockets[o.ObjectId],"RiverGallery")end
denied,why=peek(a,request(owner,"TankBrineA",4,0));eq(denied,nil);eq(why,"UnverifiedBuildBranch")
local river=nil;for _,dir in ipairs({{4,0},{-4,0},{0,4},{0,-4}})do local v=checkedReply(a,request(owner,"TankRiverA",dir[1],dir[2]));if v.Ok then river=v;break end end;ck(river)
states[owner].BuildRooms={BrineGallery=true};states[owner].ViewRooms={RiverGallery=true};deny(a,"UnverifiedOwnerDesignStation")
states[owner].Floor="F01";states[owner].BuildRooms={StarterHall=true};states[owner].ViewRooms={StarterHall=true}
local oldRevision=profiles[owner].Revision;profiles[owner].Revision+=1;ck(P.Validate(profiles[owner],owner,d))
local stale=checkedReply(a,request(owner,"TankStarterA",-4,0,oldRevision));eq(stale.Ok,false);eq(stale.Reason,"StaleOwnerProfile");eq(bridge.Work.ProfileCopies,3)
-- Real occupied canonical tank cannot be moved, even from formerly free UI.
local empty=P.Copy(profiles[owner]);local occupied=P.Copy(empty);occupied.Revision+=1
local sid="Specimen_101_1";occupied.Specimens[sid]={Id=sid,SpeciesId="PEBBLEFIN",SizeClass="Small",Quality="Secure",Count=1,CapturedAt=tm,Location="Exhibited",TankId="TankStarterA",MassGrams=C.SpecimenMassGrams("PEBBLEFIN","Small",1,nil)}
occupied.SpecimenHighWater=1;occupied.NextSpecimen=2;occupied.FishIndex.PEBBLEFIN={FirstAt=tm,BestSize="Small",Count=1};occupied.Aquarium.Tanks.TankStarterA.SpecimenId=sid;ck(P.Validate(occupied,owner,d))
profiles[owner]=occupied
ss=checkedSnapshot(a);local blocked=false
for _,o in ipairs(ss.Options)do if o.ObjectId=="TankStarterA"then eq(o.Movable,false);eq(o.BlockReason,"OccupiedTankCannotMove");blocked=true end end;ck(blocked)
local moveOccupied=checkedReply(a,request(owner,"TankStarterA",-4,0));eq(moveOccupied.Ok,false);eq(moveOccupied.Reason,"OccupiedTankCannotMove")
empty.Revision=occupied.Revision+1;profiles[owner]=empty;ck(P.Validate(empty,owner,d))

states[owner].Station=false;deny(a,"UnverifiedOwnerDesignStation");states[owner].Station=true
states[owner].ReadVerified=false;deny(a,"UnverifiedLayoutRead");states[owner].ReadVerified=true
states[owner].LayoutRevision=1;deny(a,"UnverifiedLayoutRead");states[owner].LayoutRevision=0
stationHook=function()coroutine.yield()end;deny(a,"UnverifiedOwnerDesignStation");stationHook=nil
readHook=function()coroutine.yield()end;deny(a,"UnverifiedLayoutRead");readHook=nil
active[owner]=false;deny(a,"OwnerPlotUnavailable");active[owner]=true

local floorKey=key(owner);states[owner].Ride={Token=9,Phase="Traveling",LeaseKey=floorKey,Origin="F01",Target="F02",Lease={PlotId=admissions[owner].PlotId,PlotGeneration=admissions[owner].Generation,RouteRevision=states[owner].RouteRevision,SourceSHA256=Data.SourceSHA256,LayoutSHA256=Data.LayoutSHA256},Actors={tostring(owner)}}
deny(a,"UnverifiedOwnerDesignStation");states[owner].Ride=nil
-- Actual route revision changes during second trusted layout read.
local reads=0;readHook=function(uid)if uid==owner then reads+=1;if reads==2 then states[owner].RouteRevision+=1 end end end
denied,why=peek(a,request(owner,"TankStarterA",-4,0));eq(denied,nil);eq(why,"StaleDesignContext");readHook=nil
-- Provider returns same table but mutates in-place; the prior snapshot is
-- copied and the exact same-revision layout drift must fail.
local v=assert(Policy.Read(compiled,d,profiles[owner],nil));local pos=Data.Defaults.TankStarterA
v.Record.Positions.TankStarterA={AssetId=pos.AssetId,X=pos.X-4,Z=pos.Z,Yaw=pos.Yaw};v.Record.Revision=1
states[owner].Record=v.Record;states[owner].LayoutRevision=1
reads=0;readHook=function(uid)if uid==owner then reads+=1;if reads==2 then states[owner].Record.Positions.TankStarterA.X+=4 end end end
denied,why=peek(a,request(owner,"TankStarterA",-8,0));eq(denied,nil);eq(why,"StaleDesignContext");readHook=nil
states[owner].Record=nil;states[owner].LayoutRevision=0
-- Owner generation invalidated during final synchronous station snapshot.
local calls=0;stationHook=function(actor)if actor==a then calls+=1;if calls==2 then ck(slots:Release(owner,admissions[owner].Generation))end end end
denied,why=peek(a,request(owner,"TankStarterA",-4,0));eq(denied,nil);eq(why,"StaleDesignContext");stationHook=nil
deny(a,"OwnerPlotUnavailable")
ck(checkedSnapshot(b));eq(assert(Policy.Read(compiled,d,profiles[fresh],nil)).HistoricalPurchasedCount,0);eq(assert(Policy.Read(compiled,d,profiles[owner],nil)).HistoricalPurchasedCount,884)
before[owner].Revision+=3;ck(same(profiles,before),"canonical profile or receipts changed")
local commit,reason=bridge:Commit(a,request(owner,"TankStarterA",-4,0));eq(commit,false);eq(reason,"NativeModularLayoutDisabled")
eq(Bridge.BindNative(),nil);eq(Bridge.NativeActivationAllowed,false);eq(Bridge.SourceOnly,true)
local buckets=0;for _ in pairs(bridge.Budget)do buckets+=1 end;ck(buckets<=6)
print("PASS actual owner design authority bridge",n,"assertions; real canonical 884/10 layout + PlotRegistry + source integration, bounded previews, no native/store/price/grant writes")
