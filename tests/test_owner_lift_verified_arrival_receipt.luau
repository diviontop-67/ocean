--!nonstrict
local P=require('../src/overhaul_world/OwnerLiftStreamingPolicy')
local Runtime=require('../src/overhaul_world/OwnerLiftStreamingRuntime')
local n=0;local function ck(v,m)n+=1;assert(v,m or ('assert '..n))end;local function eq(a,b)ck(a==b,tostring(a)..' ~= '..tostring(b))end
local function make(enable)
 local wire={};local prepared={};local physical={};local opening={};local observations=0;local deny=false;local d={}
 local function ctxt(plot,actor,actors)
  return {PlotId=plot,PlotGeneration=1,RouteRevision=7,SourceSHA256=string.rep('a',64),LayoutSHA256=string.rep('b',64),ActorIds=actors or {actor},CurrentFloor='F01',DestinationFloor='F04',BoardingVerified=true,AllPassengersAuthorized=true,CurrentDockVerified=true,ReturnRefugeVerified=true,DestinationPermitted=true,TravelMode='StackPhysical',ProtectedArrivalVerified=true,OriginZoneId='zone:'..plot..':F01',DestinationZoneId='zone:'..plot..':F04',OriginDockY=10,MotionStopY=60,DestinationDockY=60,CriticalMarkerIds={'Landing:F04'},CriticalAssetIds={},NoCriticalAssets=true,DestinationPosition={X=100,Y=60,Z=25}}
 end
 prepared.a=ctxt('P1','a',{'a','b'});prepared.c=ctxt('P2','c')
 function d:ReadBoardedContext(a)return prepared[a]end
 function d:PinCabAndRefuges()return true end;function d:BeginPhysicalRide()return true end;function d:BeginPhysicalReturn()return true end;function d:OpenVerifiedReturn()return true end;function d:OpenVerifiedDestination()return not deny end;function d:ReleaseVerifiedPins()return true end
 function d:ReadPhysicalSample(r)return physical[r.Lease.PlotId]end
 function d:ReadVerifiedDestinationOpening(r)observations+=1;return opening[r.Lease.PlotId]end
 local io=Runtime.NewServerIO({Schedule=function(fn)fn()end,ResolvePlayer=function()return {RequestStreamAroundAsync=function()end}end,Vector=function(x,y,z)return {X=x,Y=y,Z=z}end,IsWarmStillAuthorized=function()return true end,EnableVerifiedArrivalReceipts=enable,Send=function(a,ev,...)wire[#wire+1]={a,ev,...};return true end})
 local s=P.newServer(d,io)
 local function sample(r,dock)
  return {Token=r.Token,LeaseKey=r.LeaseKey,PhysicalSampleVerified=true,ReturnPinIntact=true,CurrentLeaseAuthorized=true,DestinationStillPermitted=true,AllRidingActorsVerified=true,MotionStopFloor=dock and r.Target or nil,MotionStopY=60,CabSealed=true,GuardInterlockVerified=true,DockedFloor=dock and r.Target or nil,DockedZoneId=dock and r.DestinationZoneId or nil,CabDeckY=60,CabSpeedZero=dock,SupportVerified=true,DoorAlignmentVerified=true,LandingRefugeVerified=true,ReturnOpeningAuthorized=true,ActualExitedOrRemoved={},SafeToReleasePins=false}
 end
 local function actual(r,actors)
  local a=sample(r,true);a.ActualDestinationDoorOpenVerified=true;a.ActualDestinationDockVerified=true;a.ActualDestinationDoorwayProtectedVerified=true;a.ActualPresentActors=actors or {a=true,b=true,c=true};return a
 end
 local function events()local out={};for _,v in ipairs(wire)do if v[2]=='Lift.Arrival'then out[#out+1]=v end end;return out end
 return {S=s,Wire=wire,Driver=d,Physical=physical,Opening=opening,Context=prepared,Sample=sample,Actual=actual,Events=events,Reads=function()return observations end,Deny=function(value)deny=value end,IO=io}
end
-- Existing operation when optional receipt seam not configured: no read or event.
do local f=make(false);ck(f.IO.NotifyVerifiedDestinationOpened==nil);local t=f.S:Start('a','F04',0);local r=f.S.Rides.P1;f.S:ReportClientReadiness('a',t,r.LeaseKey,true);f.S:ReportClientReadiness('b',t,r.LeaseKey,true);f.Physical.P1=f.Sample(r,true);f.Opening.P1=f.Actual(r);f.S:Tick(.2);eq(r.Phase,'OpenDestination');eq(f.Reads(),0);eq(#f.Events(),0) end
-- Readiness and actual destination door command are insufficient by themselves.
do local f=make(true);local s=f.S;local t=s:Start('a','F04',0);local r=s.Rides.P1;local key=r.LeaseKey;f.Opening.P1=f.Actual(r);f.Physical.P1=f.Sample(r,false);s:Tick(.1);eq(f.Reads(),0);eq(#f.Events(),0);s:ReportClientReadiness('a',t,key,true);f.Physical.P1=f.Sample(r,true);s:Tick(.2);eq(r.Phase,'WaitingDocked');eq(f.Reads(),0);s:ReportClientReadiness('b',t,key,true);f.Opening.P1.ActualDestinationDoorOpenVerified=false;s:Tick(.4);eq(r.Phase,'OpenDestination');eq(#f.Events(),0);f.Opening.P1.ActualDestinationDoorOpenVerified=true;s:Tick(.6);eq(#f.Events(),0);s:Tick(.81);eq(#f.Events(),2)
 for _,e in ipairs(f.Events())do eq(e[1],e[3].ActorId);eq(e[3].Token,t);eq(e[3].LeaseKey,key);eq(e[3].OriginFloorId,'F01');eq(e[3].DestinationFloorId,'F04');eq(e[3].Phase,'OpenDestination');eq(e[3].ReturnOrLobby,false);ck(e[3].ActualDestinationDoorOpenVerified and e[3].ActualDestinationDockVerified)end
 for i=1,20 do s:Tick(.81+i*.2)end;eq(#f.Events(),2);ck(f.Reads()<=3)
 f.Physical.P1.SafeToReleasePins=true;f.Physical.P1.ActualExitedOrRemoved={a=true,b=true};s:Tick(5.2);eq(s.Rides.P1,nil);eq(#f.Events(),2)
 local lastArrival,lastCancel=0,0;for i,e in ipairs(f.Wire)do if e[2]=='Lift.Arrival'then lastArrival=i elseif e[2]=='CancelWarm'then lastCancel=i end end;ck(lastArrival>0 and lastArrival<lastCancel)end
-- Fresh exact door/dock/lease/guard identity for each candidate, even after phase open.
for _,mut in ipairs({function(a)a.Token+=1 end,function(a)a.LeaseKey='stale'end,function(a)a.PhysicalSampleVerified=false end,function(a)a.CurrentLeaseAuthorized=false end,function(a)a.ReturnPinIntact=false end,function(a)a.DestinationStillPermitted=false end,function(a)a.ActualDestinationDoorOpenVerified=false end,function(a)a.ActualDestinationDockVerified=false end,function(a)a.ActualDestinationDoorwayProtectedVerified=false end,function(a)a.GuardInterlockVerified=false end,function(a)a.DockedZoneId='wrong'end,function(a)a.DockedFloor='F01'end,function(a)a.CabDeckY+=.5 end,function(a)a.CabSpeedZero=false end,function(a)a.SupportVerified=false end,function(a)a.DoorAlignmentVerified=false end,function(a)a.LandingRefugeVerified=false end,function(a)a.ActualPresentActors=nil end})do local f=make(true);local s=f.S;local t=s:Start('c','F04',0);local r=s.Rides.P2;s:ReportClientReadiness('c',t,r.LeaseKey,true);f.Physical.P2=f.Sample(r,true);f.Opening.P2=f.Actual(r);mut(f.Opening.P2);s:Tick(.2);eq(r.Phase,'OpenDestination');eq(#f.Events(),0);f.Opening.P2=f.Actual(r);s:Tick(.45);eq(#f.Events(),1);eq(f.Events()[1][1],'c')end
-- Actual admitted individual rider absent: only present passenger hears arrival.
do local f=make(true);local s=f.S;local t=s:Start('a','F04',0);local r=s.Rides.P1;s:ReportClientReadiness('a',t,r.LeaseKey,true);s:ReportClientReadiness('b',t,r.LeaseKey,true);f.Physical.P1=f.Sample(r,true);f.Opening.P1=f.Actual(r,{a=true,b=false});s:Tick(.2);eq(#f.Events(),1);eq(f.Events()[1][1],'a');f.Opening.P1.ActualPresentActors.b=true;s:Tick(.45);eq(#f.Events(),1)end
-- Timeout/return, stale/reassigned or rejected opening never emits arrival.
do local f=make(true);local s=f.S;ck(s:Start('c','F04',0));local r=s.Rides.P2;f.Physical.P2=f.Sample(r,true);f.Opening.P2=f.Actual(r);s:Tick(.2);s:Tick(8.3);eq(r.Phase,'Returning');local p=f.Sample(r,true);p.DockedFloor=r.Origin;p.DockedZoneId=r.OriginZoneId;p.CabDeckY=r.OriginDockY;f.Physical.P2=p;s:Tick(8.6);eq(r.Phase,'OpenOrigin');eq(#f.Events(),0);eq(f.Reads(),0)end
-- Never invent a completion if driver never supplies reliable open proof; bounded reads.
do local f=make(true);local s=f.S;local t=s:Start('c','F04',0);local r=s.Rides.P2;s:ReportClientReadiness('c',t,r.LeaseKey,true);f.Physical.P2=f.Sample(r,true);s:Tick(.2);eq(r.Phase,'OpenDestination');for i=1,200 do s:Tick(.2+i*.1)end;ck(f.Reads()<=26);eq(#f.Events(),0);ck(s.Rides.P2~=nil)end
-- Isolate runtime wire eligibility; not a generic arbitrary command channel.
do local f=make(true);ck(not f.IO:NotifyVerifiedDestinationOpened('a',{ActorId='b',Phase='OpenDestination',ActualDestinationDoorOpenVerified=true,ActualDestinationDockVerified=true,ReturnOrLobby=false}));ck(not f.IO:NotifyVerifiedDestinationOpened('a',{ActorId='a',Phase='OpenOrigin',ActualDestinationDoorOpenVerified=true,ActualDestinationDockVerified=true,ReturnOrLobby=false}));eq(#f.Events(),0)end
-- Reject malformed standalone transport receipts independently of UI.
do local f=make(true);local r={ActorId='a',Token=1,LeaseKey=P.LeaseKey(f.Context.a),OriginFloorId='F01',DestinationFloorId='F04',Phase='OpenDestination',ActualDestinationDoorOpenVerified=true,ActualDestinationDockVerified=true,ReturnOrLobby=false};for _,m in ipairs({function(q)q.Token=0/0 end,function(q)q.Token=math.huge end,function(q)q.LeaseKey='bad'end,function(q)q.DestinationFloorId='F01'end,function(q)q.OriginFloorId='F07'end,function(q)q.Unknown='bad'end})do local c=table.clone(r);m(c);ck(not f.IO:NotifyVerifiedDestinationOpened('a',c))end;eq(#f.Events(),0);ck(f.IO:NotifyVerifiedDestinationOpened('a',r));eq(#f.Events(),1)end
ck(not P.NativeReleaseAllowed and not Runtime.NativeReleaseAllowed);print('PASS exact verified arrival receipt source-only lifecycle',n)
