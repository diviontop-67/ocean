local P=require('../src/overhaul_world/OwnerLiftStreamingPolicy')
local R=require('../src/overhaul_world/OwnerLiftStreamingRuntime')
local count=0
local function ck(v,msg)count+=1;assert(v,msg or 'check failed '..count)end
local function eq(a,b,msg)ck(a==b,msg or (tostring(a)..' != '..tostring(b)))end
local function ctx(plot,actor,target,origin,actors)
 return {PlotId=plot,PlotGeneration=2,RouteRevision=6,SourceSHA256=string.rep('a',64),LayoutSHA256=string.rep('b',64),ActorIds=actors or {actor},CurrentFloor=origin or 'F01',DestinationFloor=target,BoardingVerified=true,AllPassengersAuthorized=true,CurrentDockVerified=true,ReturnRefugeVerified=true,DestinationPermitted=true,CriticalMarkerIds={'Landing:'..target,'Doors:'..target},CriticalAssetIds={'rbxassetid://123'},DestinationPosition={X=128,Y=32,Z=-400},OriginZoneId=plot..":"..(origin or "F01"),DestinationZoneId=plot..":"..target,OriginDockY=11,MotionStopY=72,DestinationDockY=72,ProtectedArrivalVerified=true,TravelMode="StackPhysical"}
end
local function fixture(multi)
 local calls,contexts,samples={}, {}, {};local fail:{[string]:boolean}={}
 local function add(s)calls[#calls+1]=s end
 contexts.a=ctx('P1','a','F04','F01',multi and {'a','b'} or nil)
 contexts.c=ctx('P2','c','F05','F02')
 local d={}
 function d:ReadBoardedContext(actor,target)return contexts[actor]end
 function d:PinCabAndRefuges(r)add('pin:'..r.Lease.PlotId);return not fail.pin end
 function d:BeginPhysicalRide(r,f)add('move:'..f);return not fail.move end
 function d:BeginPhysicalReturn(r,f)add('return:'..f);return not fail.ret end
 function d:ReadPhysicalSample(r)return samples[r.Lease.PlotId]end
 function d:BeginGuardedDestinationHandoff(r,z)add("handoff:"..z);return not fail.handoff end
 function d:OpenVerifiedDestination(r,f)add('open:'..f);return not fail.open end
 function d:OpenVerifiedReturn(r,f)add('openReturn:'..f);return not fail.returnOpen end
 function d:ReleaseVerifiedPins(r)add('release:'..r.Lease.PlotId);return not fail.release end
 local io={}
 function io:SetLiftLoadingVisible(a,v,t,f)add('overlay:'..a..':'..tostring(v));return true end
 function io:StartWarm(a,t,k,f,p)add('warm:'..a..':'..f);return true end
 function io:CancelWarm(a,t,k)add('cancelwarm:'..a);return true end
 return P.newServer(d,io),calls,contexts,samples,fail
end
local function sample(r,f,eta)
 return {Token=r.Token,LeaseKey=r.LeaseKey,PhysicalSampleVerified=true,ReturnPinIntact=true,CurrentLeaseAuthorized=true,DestinationStillPermitted=true,AllRidingActorsVerified=true,MotionStopFloor=f,MotionStopY=r.MotionStopY,CabSealed=true,PairedHandoffRouteVerified=true,DockedFloor=f,DockedZoneId=f==r.Origin and r.OriginZoneId or r.DestinationZoneId,CabDeckY=f==r.Origin and r.OriginDockY or r.DestinationDockY,PairedArrivalTransferVerified=true,PairedReturnTransferVerified=true,CabSpeedZero=f~=nil,SupportVerified=true,DoorAlignmentVerified=true,GuardInterlockVerified=true,LandingRefugeVerified=true,SecondsToArrival=eta,ReturnOpeningAuthorized=true,SafeToReleasePins=false,ActualExitedOrRemoved={}}
end
local function has(list,value)for _,x in ipairs(list)do if x==value then return true end end return false end
-- Pin, actual motion, then asynchronous warm. No wait or loading at departure.
local s,c,contexts,sm=fixture(true);local token=s:Start('a','F04',0);eq(token,1);eq(c[1],'pin:P1');eq(c[2],'move:F04');eq(c[3],'overlay:a:false');eq(c[4],'warm:a:F04');eq(c[6],'warm:b:F04');ck(not has(c,'overlay:a:true'))
local ride=s.Rides.P1;eq(ride.Phase,'Traveling');eq(s:Start('a','F04',0),nil)
local token2=s:Start('c','F05',0);eq(token2,2);local ride2=s.Rides.P2
sm.P1=sample(ride,nil,3);sm.P2=sample(ride2,nil,5);s:Tick(1);ck(not has(c,'overlay:a:true'))
sm.P1.SecondsToArrival=1.5;s:Tick(1.2);ck(has(c,'overlay:a:true'));ck(has(c,'overlay:b:true'));ck(not has(c,'overlay:c:true'))
ck(not s:ReportClientReadiness('c',token,ride.LeaseKey,true));ck(not s:ReportClientReadiness('a',token,'wrong',true));ck(not s:ReportClientReadiness('a',token+1,ride.LeaseKey,true));ck(s:ReportClientReadiness('a',token,ride.LeaseKey,true));s:Tick(1.4);eq(ride.Overlay.a,false);eq(ride.Overlay.b,true)
-- Physical docking but a second passenger not ready: hold guard. Then exact
-- ready, open immediately next bounded sample, verify actual exits before release.
sm.P1=sample(ride,'F04',0);s:Tick(2);eq(ride.Phase,'WaitingDocked');ck(not has(c,'open:F04'));ck(s:ReportClientReadiness('b',token,ride.LeaseKey,true));s:Tick(2.2);eq(ride.Phase,'OpenDestination');ck(has(c,'open:F04'))
sm.P1.SafeToReleasePins=true;sm.P1.ActualExitedOrRemoved.a=true;s:Tick(2.4);ck(s.Rides.P1~=nil);s:Cancel('a','disconnect');eq(ride.Phase,'OpenDestination');sm.P1.ActualExitedOrRemoved.b=true;s:Tick(2.6);eq(s.Rides.P1,nil);ck(s.ByActor.a==nil and s.ByActor.b==nil);ck(s.Rides.P2==ride2)
-- Client warm success early gives no overlay; false physical proof cannot open.
local s2,c2,ctx2,sm2=fixture();local t=s2:Start('a','F04',0);local r=s2.Rides.P1;s2:ReportClientReadiness('a',t,r.LeaseKey,true);sm2.P1=sample(r,'F04',0);sm2.P1.GuardInterlockVerified=false;s2:Tick(.2);ck(not has(c2,'open:F04'));ck(not has(c2,'overlay:a:true'));sm2.P1.GuardInterlockVerified=true;s2:Tick(.4);eq(r.Phase,'OpenDestination')
-- Actual aligned stack stop still cannot open into wrong plot's region,
-- or absent actual target landing/refuge/dock support.
local zz,zc,zctx,zsm=fixture();local zt=zz:Start('a','F04',0);local zr=zz.Rides.P1;zz:ReportClientReadiness('a',zt,zr.LeaseKey,true);zsm.P1=sample(zr,'F04',0);zsm.P1.DockedZoneId='other-owner-zone';zz:Tick(.2);eq(zr.Phase,'WaitingDocked');ck(not has(zc,'open:F04'));zsm.P1.DockedZoneId=zr.DestinationZoneId;zsm.P1.CabDeckY=zr.DestinationDockY+1;zz:Tick(.4);ck(not has(zc,'open:F04'));zsm.P1.CabDeckY=zr.DestinationDockY;zsm.P1.SupportVerified=false;zz:Tick(.6);ck(not has(zc,'open:F04'));zsm.P1.SupportVerified=true;zz:Tick(.8);eq(zr.Phase,'OpenDestination')
-- No stream readiness reported at physical dock: 8 sec exact hold, real return.
local s3,c3,cx3,sm3=fixture();local t3=s3:Start('a','F04',0);local r3=s3.Rides.P1;sm3.P1=sample(r3,'F04',0);s3:Tick(1);s3:Tick(8.99);eq(r3.Phase,'WaitingDocked');s3:Tick(9.1);eq(r3.Phase,'Returning');ck(has(c3,'return:F01'));ck(not has(c3,'release:P1'));ck(not s3:ReportClientReadiness('a',t3,r3.LeaseKey,true));sm3.P1=sample(r3,'F01',0);s3:Tick(9.3);eq(r3.Phase,'OpenOrigin');sm3.P1.SafeToReleasePins=true;sm3.P1.ActualExitedOrRemoved.a=true;s3:Tick(9.5);eq(s3.Rides.P1,nil)
-- Failures preserve actual recovery lease, no unverified release or open.
for _,fault in ipairs({'pin','move','ret','open','release'})do
 local ss,cc,cx,sam,fail=fixture();fail[fault]=true;local tt=ss:Start('a','F04',0);local rr=ss.Rides.P1;ck(rr~=nil)
 if fault=='ret' then ss:Cancel('a','disconnect');eq(rr.Phase,'RecoveryRequired');ck(rr~=nil)
 elseif fault=='pin' or fault=='move' then eq(tt,nil);eq(rr.Phase,'Returning');ck(not has(cc,'warm:a:F04'))
 else ck(tt~=nil);ss:ReportClientReadiness('a',tt,rr.LeaseKey,true);sam.P1=sample(rr,'F04',0);ss:Tick(.2);ss:Tick(.4);if fault=='open' then eq(rr.Phase,'WaitingDocked')else eq(rr.Phase,'OpenDestination');sam.P1.SafeToReleasePins=true;sam.P1.ActualExitedOrRemoved.a=true;ss:Tick(.6);ck(ss.Rides.P1~=nil)end end
end
for _,field in ipairs({'BoardingVerified','AllPassengersAuthorized','CurrentDockVerified','ReturnRefugeVerified','DestinationPermitted'}) do local ss,cc,cx=fixture();cx.a[field]=false;eq(ss:Start('a','F04',0),nil);eq(#cc,0) end
for _,key in ipairs({'CurrentLeaseAuthorized','DestinationStillPermitted','AllRidingActorsVerified','PhysicalSampleVerified','ReturnPinIntact'}) do local ss,cc,cx,sa=fixture();local tt=ss:Start('a','F04',0);local rr=ss.Rides.P1;ss:ReportClientReadiness('a',tt,rr.LeaseKey,true);sa.P1=sample(rr,'F04');sa.P1[key]=false;ss:Tick(.2);eq(rr.Phase,'Returning');ck(not has(cc,'open:F04'));ck(not has(cc,'release:P1')) end
for _,mutation in ipairs({function(x)x.PlotGeneration=-1 end,function(x)x.RouteRevision=0/0 end,function(x)x.SourceSHA256='bad' end,function(x)x.CriticalMarkerIds={}end,function(x)x.CriticalMarkerIds={'same','same'}end,function(x)x.CriticalAssetIds={}end,function(x)x.ActorIds={'b'}end,function(x)x.DestinationPosition={X=0/0,Y=5,Z=0}end})do local ss,cc,cx=fixture();mutation(cx.a);eq(ss:Start('a','F04',0),nil);eq(#cc,0)end
-- Exterior/lobby paired source interface is distinct from the actual lifts.
-- Same-place guard transfer, no client target coordinate, readiness + actual
-- destination proof, old lease held until real safe exit/return.
local function lobbyFixture(direction)
 local ss,cc,cx,sa,fail=fixture();local d=ss.Driver
 function d:ReadVerifiedLobbyTransition(actor,dir)
  local c0=ctx('P1',actor,'F01','F01');c0.SourceRefugeVerified=true;c0.PairedDestinationProtected=true;c0.SamePlaceVerified=true;c0.Direction=dir;c0.OriginZoneId=dir=='Enter' and 'ExteriorP1' or 'RemoteLobbyP1';c0.DestinationZoneId=dir=='Enter' and 'RemoteLobbyP1' or 'ExteriorP1';if fail.context then c0.SamePlaceVerified=false end;return c0
 end
 function d:PinAndSecurePairedVestibules(r)cc[#cc+1]='vestibule-pin';return not fail.pin end
 function d:BeginGuardedLobbyHandoff(r,z)cc[#cc+1]='vestibule-handoff:'..z;return not fail.handoff end
 function d:OpenVerifiedLobbyArrival(r,z)cc[#cc+1]='vestibule-open:'..z;return not fail.open end
 function d:BeginGuardedLobbyReturn(r,z)cc[#cc+1]='vestibule-return:'..z;return not fail.ret end
 function d:OpenVerifiedLobbyReturn(r,z)cc[#cc+1]='vestibule-open-return:'..z;return true end
 return ss,cc,sa,fail
end
local function ls(r,waiting)
 local t=sample(r,nil,0);t.PairedVestibuleSafetyVerified=true;t.ActorSecuredInAuthorizedVestibule=true;t.ActualThresholdWaiting=waiting;t.SourceVestibuleSealedVerified=true;t.DestinationVestibuleProtected=true;t.SourceRefugeProtected=true;return t
end
for _,direction in ipairs({'Enter','Exit'})do
 local ss,cc,sa,fail=lobbyFixture(direction);eq(ss:StartLobbyTransition('a','bad',0),nil);local t=ss:StartLobbyTransition('a',direction,0);ck(t~=nil);local rr=ss.Rides.P1;eq(cc[1],'vestibule-pin');ck(not has(cc,'move:F01'));eq(ss:Start('a','F04',0),nil);sa.P1=ls(rr,false);ss:Tick(.2);ck(not has(cc,'overlay:a:true'));sa.P1.ActualThresholdWaiting=true;ss:Tick(.4);ck(has(cc,'overlay:a:true'));ck(not has(cc,'vestibule-handoff:'..rr.DestinationZoneId));ck(ss:ReportClientReadiness('a',t,rr.LeaseKey,true));ss:Tick(.6);eq(rr.Phase,'LobbyHandoff');eq(rr.Overlay.a,false);ss:Tick(.8);ck(not has(cc,'vestibule-open:'..rr.DestinationZoneId));sa.P1.ActualPairedArrivalVerified=true;sa.P1.ActualArrivalZoneId='wrong';ss:Tick(1);ck(not has(cc,'vestibule-open:'..rr.DestinationZoneId));sa.P1.ActualArrivalZoneId=rr.DestinationZoneId;ss:Tick(1.2);eq(rr.Phase,'LobbyOpen');ck(ss.Rides.P1~=nil);sa.P1.SafeToReleasePins=true;sa.P1.ActualExitedOrRemoved.a=true;ss:Tick(1.4);eq(ss.Rides.P1,nil)
end
local sl,cl,ssl,fl=lobbyFixture('Enter');fl.context=true;eq(sl:StartLobbyTransition('a','Enter',0),nil);fl.context=false;local lt=sl:StartLobbyTransition('a','Enter',0);local lr=sl.Rides.P1;ssl.P1=ls(lr,true);sl:Tick(.2);sl:Tick(8);eq(lr.Phase,'LobbyReturning');ck(not sl:ReportClientReadiness('a',lt,lr.LeaseKey,true));ck(not has(cl,'release:P1'));ssl.P1.ActualPairedReturnVerified=true;ssl.P1.ActualArrivalZoneId=lr.OriginZoneId;sl:Tick(8.2);eq(lr.Phase,'LobbyOpenReturn');ssl.P1.SafeToReleasePins=true;ssl.P1.ActualExitedOrRemoved.a=true;sl:Tick(8.4);eq(sl.Rides.P1,nil)
-- Client final assets AND actual marker presence, never callback alone.
local events,work={},{};local markers=false;local assets=false;local lease=true;local overlays={};local clientIO={}
function clientIO:BeginCriticalPreload(ids,done)work[#work+1]=done;return true end
function clientIO:LeaseMatches(...)return lease end
function clientIO:ObserveCriticalMarker(...)return markers end
function clientIO:AssetSucceeded(...)return assets end
function clientIO:ReportReadiness(t,k,v)events[#events+1]={t,v};return true end
function clientIO:SetLiftLoadingVisible(v,t,f)overlays[#overlays+1]={v,t,f};return true end
function clientIO:RetireLiftLoading(t)overlays[#overlays+1]={"retired",t};return true end
local cl=P.newClient(clientIO);local p=ctx('P1','a','F04','F01');local k=P.LeaseKey(p)
ck(cl:StartWarm(1,k,'F04',p));cl:Tick(0);eq(#events,1);eq(events[1][2],false);eq(#work,1);ck(cl:ShowLoading(true,1,'F04'));eq(overlays[#overlays][1],true)
cl:Tick(.1);eq(#work,1);eq(#events,1);work[1]();cl:Tick(.2);eq(#events,1);markers=true;cl:Tick(.4);eq(#events,1);assets=true;cl:Tick(.6);eq(events[#events][2],true);eq(overlays[#overlays][1],false)
ck(cl:ShowLoading(true,1,'F04'));eq(overlays[#overlays][1],false);lease=false;cl:Tick(.8);eq(events[#events][2],false);ck(cl:Cancel(1,k));eq(overlays[#overlays][1],"retired");ck(not cl:StartWarm(1,k,'F04',p));ck(not cl:StartWarm(2,'invalid','F04',p));ck(cl:StartWarm(2,k,'F04',p));cl:Tick(1);eq(#work,2);ck(cl:Cancel(2,k));ck(cl:StartWarm(3,k,'F04',p));cl:Tick(1.2);eq(#work,3);ck(cl:Cancel(3,k));ck(cl:StartWarm(4,k,'F04',p));cl:Tick(1.3);eq(#work,3);work[2]();cl:Tick(1.5);eq(#work,4);work[2]();eq(cl.WorkerCount,2);work[3]();work[4]();eq(cl.WorkerCount,0);ck(not cl:ShowLoading(true,2,'F04'));ck(not cl:Cancel(2,k))
-- Native-shaped mock tests: completion cannot grant readiness; bounded
-- stream worker and cancelled/latest plan, successful final status exact.
local scheduled,wire,requests={}, {}, {};local allow=true
local player={};function player:RequestStreamAroundAsync(pos,timeout)requests[#requests+1]={pos,timeout}end
local io=R.NewServerIO({Schedule=function(fn)scheduled[#scheduled+1]=fn end,ResolvePlayer=function()return player end,Vector=function(x,y,z)return {x,y,z}end,IsWarmStillAuthorized=function()return allow end,Send=function(actor,event,...)wire[#wire+1]={actor,event,...};return true end})
ck(io:StartWarm('a',1,k,'F04',p));ck(io:StartWarm('a',2,k,'F04',p));eq(#scheduled,1);ck(io:CancelWarm('a',1,k));scheduled[1]();eq(#requests,0);eq(#scheduled,2);scheduled[2]();eq(#requests,1);eq(requests[1][2],8);eq(#wire,3);eq(io.Jobs.a,nil)
local status='Pending';local cp={};function cp:GetAssetFetchStatus()return status end;function cp:PreloadAsync(ids,callback)for _,id in ipairs(ids)do callback(id,'Success')end end
local complete=0;local cio=R.NewClientIO({ContentProvider=cp,AssetFetchSuccess='Success',Schedule=function(fn)fn()end});ck(cio:BeginCriticalPreload({'rbxassetid://123'},function()complete+=1 end));eq(complete,1);ck(not cio:AssetSucceeded('rbxassetid://123'));status='Success';ck(cio:AssetSucceeded('rbxassetid://123'));status='Failure';ck(not cio:AssetSucceeded('rbxassetid://123'))
-- Every floor pair and device budget: no all-floor preload, optional prior
-- decor-only far memory only if measured and inside budget.
for _,cur in ipairs({'F01','F02','F03','F04','F05'}) do for _,target in ipairs({'F01','F02','F03','F04','F05'}) do for _,last in ipairs({'F01','F02','F03','F04','F05'})do for _,mobile in ipairs({true,false})do for _,travel in ipairs({true,false})do
 local a=P.PlanLocalDecor(cur,target,last,travel,mobile,{Shared=2000,F01=50000,F02=55000,F03=60000,F04=65000,F05=70000},10000,true);ck(a.AuthoritativeInstancesUntouched);ck(a.Near[cur]);local n=0;for _ in pairs(a.Near)do n+=1 end;eq(n,1);eq(a.WarmTarget,travel and cur~=target and target or nil);eq(a.WarmTargetCriticalOnly,travel and cur~=target);if target~=cur then ck(not a.Near[target])end;for f in pairs(a.Far)do ck(not mobile);ck(not a.Near[f]);ck(f~=a.WarmTarget);ck(math.abs((tonumber(f:sub(2))or -99)-(tonumber(cur:sub(2))or -99))==1);ck((a.EstimatedSourceTriangles or math.huge)<=a.Budget)end
end end end end end
local unknown=P.PlanLocalDecor('F01','F02','F03',true,false,nil,1000);eq(unknown.EstimatedSourceTriangles,nil);eq(next(unknown.Far),nil);ck(unknown.Near.F01 and not unknown.Near.F02);eq(unknown.WarmTarget,"F02");ck(unknown.WarmTargetCriticalOnly)
local noWindow=P.PlanLocalDecor("F02","F05","F01",true,false,{Shared=10,F01=1000,F02=1000,F03=1000,F04=1000,F05=1000},10,false);eq(next(noWindow.Far),nil);eq(noWindow.WarmTarget,"F05");eq(noWindow.Near.F05,nil)
ck(not P.NativeReleaseAllowed and not R.NativeReleaseAllowed);eq(P.BindNative(),nil);eq(R.BindNative(),nil)
print('PASS owner lift streaming policy + engine-shaped adapters',count)

-- A trusted time epoch can restart: do not stall source-only readiness or
-- synthesize travel time. Actual immutable physical proof still gates opening.
do
 local clockSrv,calls,_,samples=fixture()
 local t=assert(clockSrv:Start("a","F04",100));local ride=clockSrv.Rides.P1
 samples.P1=sample(ride,nil,3);clockSrv:Tick(101);eq(ride.Phase,"Traveling")
 ck(clockSrv:ReportClientReadiness("a",t,ride.LeaseKey,true));samples.P1=sample(ride,"F04",0)
 clockSrv:Tick(4);clockSrv:Tick(4.25)
 eq(ride.Phase,"OpenDestination","verified arrival must resume after clock rollback")
 ck(has(calls,"open:F04"));ck(clockSrv.Rides.P1==ride,"actual exit remains required")
end
do
 local clockSrv,calls,_,samples=fixture()
 assert(clockSrv:Start("a","F04",100));local ride=clockSrv.Rides.P1
 samples.P1=sample(ride,"F04",0);clockSrv:Tick(104);eq(ride.Phase,"WaitingDocked")
 clockSrv:Tick(1);clockSrv:Tick(8.8);eq(ride.Phase,"WaitingDocked","no invented elapsed time after rollback")
 clockSrv:Tick(9.1);eq(ride.Phase,"Returning","original dock timeout resumes on new epoch")
 ck(has(calls,"return:F01"));ck(clockSrv.Rides.P1==ride and not has(calls,"release:P1"))
end
do
 local events,works={},0;local ready=false;local io={}
 function io:BeginCriticalPreload(_,done)works+=1;if works==1 then return false end;done();return true end
 function io:LeaseMatches()return true end
 function io:ObserveCriticalMarker()return ready end
 function io:AssetSucceeded()return ready end
 function io:ReportReadiness(token,_,ok)table.insert(events,{token,ok});return true end
 function io:SetLiftLoadingVisible()return true end
 function io:RetireLiftLoading()return true end
 local client=P.newClient(io);local plan0=ctx("P1","a","F04","F01");ck(client:StartWarm(1,P.LeaseKey(plan0),"F04",plan0))
 client:Tick(100);eq(works,1);eq(events[#events][2],false)
 client:Tick(10);client:Tick(10.5);eq(works,1,"retry backoff survives rollback without early worker")
 ready=true;client:Tick(11.1);eq(works,2);eq(events[#events][2],true,"live independent readiness resumes")
 eq(client.WorkerCount,0)
end
print("PASS verified lift clock-epoch reset, timeout and client readiness/backoff")
