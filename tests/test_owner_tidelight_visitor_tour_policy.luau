local V=require('../src/overhaul_world/OwnerTidelightVisitorTourPolicy')
local n=0;local function ck(v,m)n+=1;assert(v,m or tostring(n))end;local function eq(a,b)ck(a==b,tostring(a)..' != '..tostring(b))end
local floors={'F01','F02','F03','F04','F05'}
local function make()
 local c={ActorId='visitor-a',OwnerUserId=12345,ProfileRevision=12,ActualAvailabilityLeaseVerified=true,PlotId='Plot01',PlotGeneration=4,RouteRevision=8,SourceSHA256=string.rep('a',64),LayoutSHA256=string.rep('b',64),PhysicalRouteProofSHA256=string.rep('c',64),TrustedActualRouteGraph=true,PublicAdmissionVerified=true,ExactActorAdmissionVerified=true,StartOutside=true,StartAnchorId='outside',ExteriorAnchorId='outside',ExteriorZoneId='public-exterior',ExteriorPairedEntryVerified=true,EntryPairProofId='pair-proof',PhysicalLiftCommissioned=true,PhysicalLiftRouteProofId='physical-lift-proof',VisitFloorIds=floors,Floors={},Exhibits={}}
 for i,f in ipairs(floors)do
  local y=64+({.2,24.2,50.2,78.2,110.2})[i];local z={Accessible=true,PublicOpen=true,PhysicalRouteVerified=true,ZoneId=f..'-owned-plot',DeckY=y,ArrivalAnchorId=f..'-lift',FrontArrivalAnchorId=f..'-front',ScenicAnchorId=f..'-view',PhysicalLiftDockProofId=f..'-dock-proof',Anchors={},Edges={}}
  for j,a in ipairs({'front','lift','view'})do z.Anchors[f..'-'..a]={Position={X=j*20,Y=y,Z=j*4},ProofId=f..'-anchor-'..a,SupportVerified=true}end
  for j,ab in ipairs({{'front','lift'},{'lift','view'}})do local id0=f..'-edge-'..j;z.Edges[id0]={From=f..'-'..ab[1],To=f..'-'..ab[2],Bidirectional=true,PhysicalProofVerified=true,NoBuildRequired=true,MinClearance=3.1,Length=22}end
  c.Floors[f]=z;c.Exhibits[f..'-fish']={Available=true,EffectiveOwnedOrPublic=true,PhysicalViewVerified=true,FloorId=f,AnchorId=f..'-view',ProofId=f..'-view-proof'}
 end
 return c
end
ck(not V.NativeReleaseAllowed);eq(V.BindNative(),nil)
local c=make();local tour,why=V.BuildDefaultTour(c);eq(why,'ok');ck(#tour>20 and #tour<96);local plan=V.ValidateTour(c,tour);ck(plan);eq(plan.Steps[1].Kind,'PairedLobbyEnter');eq(plan.Steps[#plan.Steps].Kind,'PairedLobbyExit');local counts={};for _,s in ipairs(plan.Steps)do counts[s.Kind]=(counts[s.Kind]or 0)+1 end;eq(counts.Board,5);eq(counts.Ride,5);eq(counts.Exit,5);eq(counts.Inspect,5)
for _,kind in ipairs({'Walk','Board','Ride','Exit','Inspect','PairedLobbyEnter','PairedLobbyExit'})do
 local t={};for i,s in ipairs(tour)do t[i]=table.clone(s)end
 for _,s in ipairs(t)do if s.Kind==kind then s.ProofId='bad';break end end
 eq(V.ValidateTour(c,t),nil)
end
for _,field in ipairs({'TrustedActualRouteGraph','ActualAvailabilityLeaseVerified','PublicAdmissionVerified','ExactActorAdmissionVerified','ExteriorPairedEntryVerified','PhysicalLiftCommissioned'})do local q=make();q[field]=false;eq(V.BuildDefaultTour(q),nil)end
for _,field in ipairs({'Accessible','PublicOpen','PhysicalRouteVerified'})do local q=make();q.Floors.F03[field]=false;eq(V.BuildDefaultTour(q),nil)end
local q=make();q.VisitFloorIds={'F01'};q.PhysicalLiftCommissioned=false;local t0=V.BuildDefaultTour(q);ck(t0);for _,s in ipairs(t0)do ck(s.Kind~='Ride')end
q=make();q.Floors.F02.Edges['F02-edge-2'].MinClearance=2.99;eq(V.BuildDefaultTour(q),nil)
q=make();q.Floors.F02.Anchors['F02-view'].Position.Y=0;eq(V.BuildDefaultTour(q),nil)
q=make();q.Floors.F02.ZoneId=q.Floors.F01.ZoneId;eq(V.BuildDefaultTour(q),nil)
q=make();q.Exhibits['F03-fish'].EffectiveOwnedOrPublic=false;local noInspect=V.BuildDefaultTour(q);ck(noInspect);for _,r in ipairs(noInspect)do ck(r.ExhibitId~='F03-fish')end
local function fixture(fail)
 local context=make();local obs=nil;local log={};local d={}
 function d:ReadTrustedTour(actor)if actor~=context.ActorId then return nil end;return context,nil end
 function d:PinReturnAndBeginStep(r,s)log[#log+1]='pin:'..s.Kind;return not fail.pin end
 function d:BeginActualTypedStep(r,s)log[#log+1]='begin:'..s.Kind;return not fail.begin end
 function d:ReadActualVisitorObservation(r)return obs end
 function d:RecoverToVerifiedRefuge(r)log[#log+1]='recover';return true end
 function d:ReleaseVerifiedVisitorPins(r)log[#log+1]='release';return not fail.release end
 return V.newController(d),function(v)obs=v end,log
end
local function done(r,s)
 return {ActorId=r.Plan.ActorId,Token=r.Token,LeaseKey=r.Plan.LeaseKey,Index=r.Index,ReturnPinIntact=true,RoutePermissionStillValid=true,Completed=true,ExactActorPhysicalObservation=true,ActualFloorId=s.ToFloor or s.FloorId,ActualZoneId=s.ToZoneId or s.ZoneId,ActualAnchorId=s.ToAnchor,SupportVerified=true,ActualInspectionComplete=true,ActualCabActorBoarded=true,ActualCabSeatReserved=true,CabReturnPinned=true,PhysicalCabinId="actual-physical-cab-1",PhysicalCabLeaseToken=r.CabLeaseToken or (r.Token*100+r.Index),PhysicallyDockedFloorId=s.Kind=='Board'and s.FromFloor or s.ToFloor,DoorInterlockVerified=true,ActualDockSupportVerified=true,ActualCabActorExited=true,ExactPairedArrivalVerified=true,ActualSafeExitOrExactActorRemoval=s.Kind=='PairedLobbyExit'}
end
-- Drive every typed step using mock *actual* driver evidence. No time-only
-- advance or fake vertical interpolation, and no release until physical exit.
local service,setObs,log=fixture({});local tok=service:Admit('visitor-a',0);ck(tok);local r=service.Active['visitor-a'];local now=0
for i,s in ipairs(r.Plan.Steps)do
 eq(r.Index,i);local o=done(r,s);o.Completed=false;setObs(o);now+=.21;service:Tick(now);eq(r.Index,i);o.Completed=true
 if s.Kind=='Ride'then o.PhysicallyDockedFloorId=s.FromFloor;now+=.21;service:Tick(now);eq(r.Index,i);o.PhysicallyDockedFloorId=s.ToFloor;local tok=o.PhysicalCabLeaseToken;o.PhysicalCabLeaseToken=tok+10000;now+=.21;service:Tick(now);eq(r.Index,i);o.PhysicalCabLeaseToken=tok end
 if s.Kind=='Exit'then o.ActualCabActorExited=false;now+=.21;service:Tick(now);eq(r.Index,i);o.ActualCabActorExited=true end
 if s.Kind=='Inspect'then now+=s.Dwell end
 setObs(o);now+=.21;service:Tick(now)
 if i<#r.Plan.Steps then eq(r.Index,i+1)end
end
eq(service.Active['visitor-a'],nil);eq(log[#log],'release')
local sc,ss,ll=fixture({});local t=sc:Admit('visitor-a',0);local rr=sc.Active['visitor-a'];local a=done(rr,rr.Plan.Steps[1]);a.LeaseKey='old';ss(a);sc:Tick(.2);eq(rr.Phase,'Recovering');ck(sc.Active['visitor-a']~=nil);a.LeaseKey=rr.Plan.LeaseKey;a.ActualSafeExitOrExactActorRemoval=false;ss(a);sc:Tick(.4);ck(sc.Active['visitor-a']~=nil);a.ActualSafeExitOrExactActorRemoval=true;sc:Tick(.6);eq(sc.Active['visitor-a'],nil);eq(ll[#ll],'release')
-- Per-view perception is separate. Same-floor exact actual pose only; no
-- moving-cab phantom visitor and no rendering before own zone streamed.
local v=make();v.FloorId='F04';v.ZoneId=v.Floors.F04.ZoneId;v.LocalStreamReady=true;v.ExactCurrentZoneVerified=true;local list={};for i=1,12 do list[i]={ActorId=string.format('a%02d',i),LeaseKey=V.LeaseKey(v),ActualPoseVerified=true,ActualFloorId='F04',ActualZoneId=v.ZoneId,SourceStreamReady=true}end
eq(#V.SelectVisibleActualActors(v,list,true),6);eq(#V.SelectVisibleActualActors(v,list,false),8);for i=1,12 do list[i].ActualFloorId='F03'end;eq(#V.SelectVisibleActualActors(v,list,false),0);for i=1,12 do list[i].ActualFloorId='F04';list[i].InMovingCab=true end;eq(#V.SelectVisibleActualActors(v,list,true),0);v.ActualCabinViewVerified=true;v.PhysicalCabLeaseToken=17;v.PhysicalCabinId='actual-cab';for i=1,12 do list[i].PhysicalCabinId='actual-cab';list[i].PhysicalCabLeaseToken=17 end;eq(#V.SelectVisibleActualActors(v,list,true),6);v.PhysicalCabLeaseToken=18;eq(#V.SelectVisibleActualActors(v,list,true),0);v.LocalStreamReady=false;eq(#V.SelectVisibleActualActors(v,list,true),0)
-- Exact ACTUAL source-verified graph compiled from the 48 parent source
-- centerlines, not our synthetic fixture. All floors connected after exact
-- intersections; 83 segments, 66 anchors; no generated vertical or shortcut.
local Graph=require('../src/overhaul_world/OwnerTidelightProtectedVisitorGraphData')
local g=Graph.CopySourceGraph();ck(not Graph.NativeReleaseAllowed);eq(Graph.GraphJSONSHA256,'31cb1cdb7ceac9599512187687db909dc91adfbc8e0727fc817208f34b2346af');eq(g.ExactActualFinalPopulatedSourceSHA256,'3b92dc055b603beb9c628703e441f2177852f844cef3d54345f897ec573f0e99');eq(g.ExactParentSourceEdgeCount,48);eq(g.ExactSplitEdgeCount,83)
local actual=make();actual.SourceSHA256=g.ExactActualFinalPopulatedSourceSHA256;actual.LayoutSHA256=g.CombinedAuthorityLayoutSHA256;actual.PhysicalRouteProofSHA256=g.ActualParentGraphPhysicalProofSHA256;actual.PhysicalLiftRouteProofId=g.PhysicalLiftRouteProofId;actual.EntryPairProofId=g.EntryPairProofId;actual.Exhibits={};local total=0;local nodes=0
for _,f in ipairs(floors)do local z=g.Floors[f];ck(not z.Accessible and not z.PublicOpen and not z.NativePhysicalCommissioned);z.ZoneId='verified-world-zone-'..f;z.DeckY=64+z.RelativeDeckY;z.Accessible=true;z.PublicOpen=true;for _,a in pairs(z.Anchors)do a.Position.Y+=64;nodes+=1 end;for _,e in pairs(z.Edges)do total+=1;ck(e.PhysicalProofVerified and e.MinClearance>=3 and #e.ExactParentEdgeIds>=1);ck(z.Anchors[e.From]~=nil and z.Anchors[e.To]~=nil);eq(z.Anchors[e.From].Position.Y,z.Anchors[e.To].Position.Y)end;actual.Floors[f]=z end
eq(total,83);eq(nodes,66);local actualTour,reason=V.BuildDefaultTour(actual);eq(reason,'ok');ck(actualTour);ck(#actualTour<=96);local ap=V.ValidateTour(actual,actualTour);ck(ap);local passedF5Tunnel=false;for _,step in ipairs(ap.Steps)do if step.Kind=='Walk'and step.FloorId=='F05'and step.ToAnchor==actual.Floors.F05.ScenicAnchorId then passedF5Tunnel=true end end;ck(passedF5Tunnel);eq(ap.AdmissionProfileRevision,12);eq(ap.OwnerUserId,12345)
local second=Graph.CopySourceGraph();ck(not second.Floors.F01.Accessible);eq(second.Floors.F01.Anchors[second.Floors.F01.ArrivalAnchorId].Position.Y,.2);local originalLease=V.LeaseKey(actual);actual.ProfileRevision+=1;eq(V.LeaseKey(actual),originalLease);actual.RouteRevision+=1;ck(V.LeaseKey(actual)~=originalLease)
print('PASS typed visitor tour policy',n)

local broken={pin=true};local svc,observe,trace=fixture(broken)
local no,why=svc:Admit('visitor-a',0);eq(no,nil);eq(why,"physical-start-failed-recovering")
local active=svc.Active['visitor-a'];ck(active);eq(active.Phase,"Recovering");local observation=done(active,active.Plan.Steps[1]);observation.ReturnPinIntact=false;observation.ActualSafeExitOrExactActorRemoval=false;observe(observation)
svc:Tick(.2);ck(svc.Active['visitor-a']);svc:Tick(1.2);eq(trace[#trace],"recover");ck(svc.Active['visitor-a'])
observation.ActualSafeExitOrExactActorRemoval=true;broken.release=true;svc:Tick(1.5);ck(svc.Active['visitor-a']);broken.release=false;svc:Tick(1.8);eq(svc.Active['visitor-a'],nil);eq(svc.PlotCounts[active.Plan.PlotId],0)
print("Lost-pin no synthetic release and failed admission regression PASS")

-- Source clock rollback cannot keep a visitor pinned indefinitely after
-- exact authority changes. Resume actual observations, never fake removal.
do
 local service,observe=fixture({})
 ck(service:Admit("visitor-a",100));local active=service.Active["visitor-a"]
 local observation=done(active,active.Plan.Steps[1]);observe(observation);service:Tick(101);eq(active.Index,2)
 observation=done(active,active.Plan.Steps[2]);observation.RoutePermissionStillValid=false;observation.ActualSafeExitOrExactActorRemoval=false;observe(observation)
 service:Tick(4);service:Tick(4.25);eq(active.Phase,"Recovering");ck(service.Active["visitor-a"])
 observation.ReturnPinIntact=false;observation.ActualSafeExitOrExactActorRemoval=true;observe(observation)
 service:Tick(4.5);eq(service.Active["visitor-a"],nil);eq(service.PlotCounts[active.Plan.PlotId],0)
end
print("PASS verified visitor recovery/release after source clock epoch reset")
