--!nonstrict
-- Source-only, default-off. Driver is a server-owned physical lift service,
-- not a client Remote or a readiness attribute. No purchase or physics changes.
local M = {}
M.NativeReleaseAllowed = false
local FLOOR = {F01=true,F02=true,F03=true,F04=true,F05=true}
local PROBE = .2
local TRAVEL_LIMIT, DOCK_LIMIT, NEAR = 45, 8, 1.5
local MAX_CRITICAL, MAX_PASSENGERS = 32, 4
local function finite(v) return type(v)=="number" and v==v and math.abs(v)<math.huge end
-- All deadlines use one monotonically rebased trusted clock per controller.
-- If the raw clock epoch moves backward, keep elapsed time already observed
-- and resume from its new epoch. The rollback itself contributes no time;
-- actual arrival/recovery proof remains the only authorization.
local function monotonicClock(self,raw)
 local offset=self.ClockOffset or 0
 if self.ClockRaw~=nil and raw<self.ClockRaw then offset=self.ClockNow-raw end
 local now=raw+offset
 if not finite(offset)or not finite(now)then return nil end
 if self.ClockNow~=nil then now=math.max(now,self.ClockNow)end
 self.ClockRaw=raw;self.ClockOffset=offset;self.ClockNow=now;return now
end
local function integer(v) return finite(v) and v>=0 and v%1==0 and v<2^53 end
local function validId(v) return type(v)=="string" and #v>0 and #v<=128 and not string.find(v,"|",1,true) end
local function sha(v) return type(v)=="string" and #v==64 and string.match(v,"^[a-f0-9]+$")~=nil end
local function validFloor(v) return type(v)=="string" and FLOOR[v]~=nil end
local function call(o,n,...)
 local f=o and o[n]; if type(f)~="function" then return false,nil end
 return pcall(f,o,...)
end
local function truth(o,n,...) local ok,v=call(o,n,...); return ok and v==true end
local function leaseKey(c)
 if type(c)~="table" or not validId(c.PlotId) or not integer(c.PlotGeneration) or not integer(c.RouteRevision) or not sha(c.SourceSHA256) or not sha(c.LayoutSHA256) then return nil end
 return table.concat({c.PlotId,tostring(c.PlotGeneration),tostring(c.RouteRevision),c.SourceSHA256,c.LayoutSHA256},"|")
end
local function ids(a,max,nonempty)
 if type(a)~="table" or #a>max or (nonempty and #a==0) then return nil end
 local out, seen,n={},{},0
 for k,v in pairs(a) do if not integer(k) or k<1 or k>#a or not validId(v) or seen[v] then return nil end; seen[v]=true; out[k]=v;n+=1 end
 if n~=#a then return nil end
 return out
end
local function plan(c)
 local markers=ids(c.CriticalMarkerIds,MAX_CRITICAL,true)
 local assets=ids(c.CriticalAssetIds,MAX_CRITICAL,false)
 if not markers or not assets or not validId(c.DestinationZoneId) then return nil end
 -- Empty asset list is legal only when authoritative commissioning explicitly
 -- certifies there are no mandatory content fetches. Markers are never optional.
 if #assets==0 and c.NoCriticalAssets~=true then return nil end
 local p=c.DestinationPosition
 if type(p)~="table" or not finite(p.X) or not finite(p.Y) or not finite(p.Z) then return nil end
 return {CriticalMarkerIds=markers,CriticalAssetIds=assets,DestinationPosition={X=p.X,Y=p.Y,Z=p.Z},NoCriticalAssets=c.NoCriticalAssets==true,DestinationZoneId=c.DestinationZoneId}
end
function M.LeaseKey(c) return leaseKey(c) end
function M.PlanLocalDecor(current,target,last,travelling,mobile,measured,verifiedFarTriangles,adjacentWindowVerified)
 -- Only client-owned decorative render copies, never server instances,
 -- collisions, owner shell, actors, landing/cabin/return guards or models.
 if not validFloor(current) then return nil end
 local near={[current]=true};local warmTarget: string?=nil
 if travelling and validFloor(target)and target~=current then warmTarget=target end
 local far={}; local budget=mobile and 450000 or 580000
 -- Old compact tower budgets are NOT reused for larger independent zones.
 -- Missing exact measurements disable optional far retention, not travel.
 local known=type(measured)=="table" and integer(measured.Shared)
 local cost=known and measured.Shared or 0
 if known then for f in pairs(near) do if not integer(measured[f]) or measured[f]<=0 then known=false;break end;cost+=measured[f] end end
 if known and not mobile and adjacentWindowVerified==true and validFloor(last) and last~=warmTarget and math.abs((tonumber(string.sub(last,2))or -99)-(tonumber(string.sub(current,2))or -99))==1 and not near[last] and integer(measured[last]) and integer(verifiedFarTriangles) and verifiedFarTriangles>0 and verifiedFarTriangles<=measured[last] and cost+verifiedFarTriangles<=budget then far[last]=true;cost+=verifiedFarTriangles end
 return {Near=near,Far=far,WarmTarget=warmTarget,WarmTargetCriticalOnly=warmTarget~=nil,EstimatedSourceTriangles=known and cost or nil,Budget=budget,OverBudget=if known then cost>budget else nil,AuthoritativeInstancesUntouched=true}
end
local Server={};Server.__index=Server
function M.newServer(driver,io)
 assert(type(driver)=="table" and type(io)=="table")
 return setmetatable({Driver=driver,IO=io,Rides={},ByActor={},NextToken=0,LastTick=-math.huge},Server)
end
local function overlay(self,r,id,on)
 if r.Overlay[id]==on then return end
 if truth(self.IO,"SetLiftLoadingVisible",id,on,r.Token,r.Target) then r.Overlay[id]=on end
end
local function hideAll(self,r) for _,id in ipairs(r.Actors) do overlay(self,r,id,false) end end
local function returning(self,r,reason)
 -- The old plot-generation pin is deliberately retained even if ownership
 -- changes. Reassignment must queue behind this lease until verified exit.
 if r.Phase=="Returning" or r.Phase=="RecoveryRequired" or r.Phase=="OpenOrigin" or r.Phase=="OpenDestination" or r.Phase=="LobbyReturning" or r.Phase=="LobbyOpen" or r.Phase=="LobbyOpenReturn" then return end
 hideAll(self,r);r.Reason=reason;r.Phase="Returning";r.Ready={}
 for _,id in ipairs(r.Actors) do call(self.IO,"CancelWarm",id,r.Token,r.LeaseKey) end
 -- Driver must check occupants/doors and perform real return motion; false
 -- may mean uncertain partial motion, never release automatically.
 if r.Kind=="Lobby" then
  r.Phase="LobbyReturning";if not truth(self.Driver,"BeginGuardedLobbyReturn",r,r.OriginZoneId) then r.Phase="RecoveryRequired" end
 elseif not truth(self.Driver,"BeginPhysicalReturn",r,r.Origin) then r.Phase="RecoveryRequired" end
end
function Server:Start(actor,target,now)
 if not validId(actor) or not validFloor(target) or not finite(now) or self.ByActor[actor] then return nil,"busy-or-invalid" end
 now=monotonicClock(self,now);if now==nil then return nil,"invalid-clock"end
 local ok,c=call(self.Driver,"ReadBoardedContext",actor,target)
 if not ok or type(c)~="table" or c.BoardingVerified~=true or c.AllPassengersAuthorized~=true or c.CurrentDockVerified~=true or c.ReturnRefugeVerified~=true or c.DestinationPermitted~=true then return nil,"unverified-board-or-permission" end
 local lk=leaseKey(c); local actors=ids(c.ActorIds,MAX_PASSENGERS,true); local p=plan(c)
 if not validId(c.OriginZoneId) or not validId(c.DestinationZoneId) or c.OriginZoneId==c.DestinationZoneId or not finite(c.OriginDockY) or not finite(c.MotionStopY) or not finite(c.DestinationDockY) or c.ProtectedArrivalVerified~=true or c.TravelMode~="StackPhysical" or math.abs(c.MotionStopY-c.DestinationDockY)>.0001 then return nil,"unverified-independent-zone-interface" end
 if not lk or not actors or not p or not validFloor(c.CurrentFloor) or c.CurrentFloor==target or c.DestinationFloor~=target or self.Rides[c.PlotId] then return nil,"invalid-or-busy-context" end
 local has=false;for _,id in ipairs(actors) do if self.ByActor[id] then return nil,"occupied-actor" end;if id==actor then has=true end end
 if not has then return nil,"not-boarded" end
 self.NextToken+=1
 local r={Token=self.NextToken,LeaseKey=lk,Lease={PlotId=c.PlotId,PlotGeneration=c.PlotGeneration,RouteRevision=c.RouteRevision,SourceSHA256=c.SourceSHA256,LayoutSHA256=c.LayoutSHA256},Actors=actors,Origin=c.CurrentFloor,Target=target,OriginZoneId=c.OriginZoneId,DestinationZoneId=c.DestinationZoneId,OriginDockY=c.OriginDockY,MotionStopY=c.MotionStopY,DestinationDockY=c.DestinationDockY,Started=now,LastSample=now,Phase="Pinning",Ready={},Overlay={},Plan=p}
 self.Rides[c.PlotId]=r;for _,id in ipairs(actors) do self.ByActor[id]=r end
 -- Pin tiny shared cab/return+destination landing safety per actor BEFORE
 -- movement. No streaming wait, no yield on admission or movement call.
 if not truth(self.Driver,"PinCabAndRefuges",r) then returning(self,r,"pin-failed");return nil,"pin-failed-held" end
 if not truth(self.Driver,"BeginPhysicalRide",r,target) then returning(self,r,"movement-failed");return nil,"movement-failed-held" end
 r.Phase="Traveling"
 for _,id in ipairs(actors) do
  overlay(self,r,id,false)
  -- Engine warming is independent of real motion, no wait or readiness grant.
  call(self.IO,"StartWarm",id,r.Token,r.LeaseKey,target,p)
 end
 return r.Token,"started"
end
-- Exterior and remote interior lobby are distinct same-place zones. This
-- guarded paired vestibule is the ONLY source-authorized handoff interface;
-- it never accepts raw coordinates, a PlaceId, CFrame or client authorization.
function Server:StartLobbyTransition(actor,direction,now)
 if not validId(actor) or (direction~="Enter" and direction~="Exit") or not finite(now) or self.ByActor[actor] then return nil,"busy-or-invalid" end
 now=monotonicClock(self,now);if now==nil then return nil,"invalid-clock"end
 local ok,c=call(self.Driver,"ReadVerifiedLobbyTransition",actor,direction)
 if not ok or type(c)~="table" or c.SourceRefugeVerified~=true or c.PairedDestinationProtected~=true or c.DestinationPermitted~=true or c.SamePlaceVerified~=true or c.Direction~=direction then return nil,"unverified-facade-lobby-interface" end
 local lk=leaseKey(c);local p=plan(c)
 if not lk or not p or not validId(c.OriginZoneId) or not validId(c.DestinationZoneId) or c.OriginZoneId==c.DestinationZoneId or self.Rides[c.PlotId] then return nil,"invalid-or-busy-context" end
 self.NextToken+=1
 local r={Kind="Lobby",Token=self.NextToken,LeaseKey=lk,Lease={PlotId=c.PlotId,PlotGeneration=c.PlotGeneration,RouteRevision=c.RouteRevision,SourceSHA256=c.SourceSHA256,LayoutSHA256=c.LayoutSHA256},Actors={actor},Origin="F01",Target="F01",OriginZoneId=c.OriginZoneId,DestinationZoneId=c.DestinationZoneId,Direction=direction,Started=now,Phase="LobbyWarming",Ready={},Overlay={},Plan=p}
 self.Rides[c.PlotId]=r;self.ByActor[actor]=r
 if not truth(self.Driver,"PinAndSecurePairedVestibules",r) then returning(self,r,"vestibule-pin-failed");return nil,"pin-failed-held" end
 overlay(self,r,actor,false);call(self.IO,"StartWarm",actor,r.Token,r.LeaseKey,"F01",p)
 return r.Token,"started"
end
function Server:ReportClientReadiness(actor,token,key,ready)
 local r=self.ByActor[actor]
 if not r or r.Token~=token or r.LeaseKey~=key or type(ready)~="boolean" or (r.Phase~="Traveling" and r.Phase~="WaitingDocked" and r.Phase~="LobbyWarming" and r.Phase~="LobbyHandoff" ) then return false end
 r.Ready[actor]=ready;return true
end
function Server:Cancel(actor,reason)
 local r=self.ByActor[actor];if not r then return false end
 returning(self,r,reason=="disconnect" and "disconnect" or "cancelled");return true
end
local function phaseIs(r,phase) return r.Phase==phase end
local function allReady(r) for _,id in ipairs(r.Actors) do if r.Ready[id]~=true then return false end end;return true end
local function sampleValid(r,s)
 return type(s)=="table" and s.Token==r.Token and s.LeaseKey==r.LeaseKey and s.PhysicalSampleVerified==true and s.ReturnPinIntact==true
end
local function motionStopOK(s,r)
 return s.MotionStopFloor==r.Target and finite(s.MotionStopY) and math.abs(s.MotionStopY-r.MotionStopY)<=.04 and s.CabSpeedZero==true and s.CabSealed==true and s.GuardInterlockVerified==true
end
local function dockOK(s,f,zone,y)
 return s.DockedFloor==f and s.DockedZoneId==zone and finite(s.CabDeckY) and math.abs(s.CabDeckY-y)<=.04 and s.CabSpeedZero==true and s.SupportVerified==true and s.DoorAlignmentVerified==true and s.GuardInterlockVerified==true and s.LandingRefugeVerified==true
end
-- Optional trusted presentation receipt, never a motion/door/pin command.
-- The real driver must freshly observe both destination doors physically open,
-- exact current cabin/dock/lease, and the actual admitted rider's presence.
-- A successful OpenVerifiedDestination command or client readiness alone is
-- not an arrival sound. This observer is inert unless future commissioned IO
-- and driver each explicitly provide their separate seams.
local function observeVerifiedArrival(self,r,now)
 if r.Kind~=nil or r.Phase~="OpenDestination" or type(self.IO.NotifyVerifiedDestinationOpened)~="function" or type(self.Driver.ReadVerifiedDestinationOpening)~="function" then return end
 local state=r.ArrivalPresentation
 if not state then state={Started=now,NextProbe=now,Sent={}};r.ArrivalPresentation=state end
 if state.Done or now-state.Started>5 or now<state.NextProbe then return end
 state.NextProbe=now+.2
 local any=false;for _,actor in ipairs(r.Actors) do if not state.Sent[actor] and self.ByActor[actor]==r and r.Ready[actor]==true then any=true;break end end
 if not any then state.Done=true;return end
 local ok,s=call(self.Driver,"ReadVerifiedDestinationOpening",r)
 if not ok or not sampleValid(r,s) or s.CurrentLeaseAuthorized~=true or s.DestinationStillPermitted~=true
  or s.ActualDestinationDoorOpenVerified~=true or s.ActualDestinationDockVerified~=true
  or s.ActualDestinationDoorwayProtectedVerified~=true or not dockOK(s,r.Target,r.DestinationZoneId,r.DestinationDockY)
  or type(s.ActualPresentActors)~="table" or r.Phase~="OpenDestination" or self.Rides[r.Lease.PlotId]~=r
  or leaseKey(r.Lease)~=r.LeaseKey or not validFloor(r.Origin) or not validFloor(r.Target) or r.Origin==r.Target then return end
 for _,actor in ipairs(r.Actors) do
  -- Retain exact per-ride identity. No receipt for a disconnected/absent
  -- rider. Mark before transport to prevent double sound even if send fails.
  if r.Phase=="OpenDestination" and self.Rides[r.Lease.PlotId]==r and leaseKey(r.Lease)==r.LeaseKey and not state.Sent[actor] and self.ByActor[actor]==r and r.Ready[actor]==true then
   if s.ActualPresentActors[actor]==true then
    state.Sent[actor]=true
    local receipt={ActorId=actor,Token=r.Token,LeaseKey=r.LeaseKey,OriginFloorId=r.Origin,DestinationFloorId=r.Target,Phase="OpenDestination",ActualDestinationDoorOpenVerified=true,ActualDestinationDockVerified=true,ReturnOrLobby=false}
    call(self.IO,"NotifyVerifiedDestinationOpened",actor,receipt)
   elseif s.ActualPresentActors[actor]==false then state.Sent[actor]=true end
  end
 end
end
local function releasedActors(r,s)
 local safe=type(s.ActualExitedOrRemoved)=="table" and s.ActualExitedOrRemoved or {}
 for _,id in ipairs(r.Actors) do if safe[id]~=true then return false end end
 return true
end
function Server:Tick(now)
 if not finite(now)then return end
 now=monotonicClock(self,now);if now==nil or now-self.LastTick<.099 then return end
 self.LastTick=now
 for plot,r in pairs(self.Rides) do
  local ok,s=call(self.Driver,"ReadPhysicalSample",r)
  local valid=ok and sampleValid(r,s)
  if r.Phase=="LobbyWarming" or r.Phase=="LobbyHandoff" then
   if not valid or s.CurrentLeaseAuthorized~=true or s.DestinationStillPermitted~=true or s.PairedVestibuleSafetyVerified~=true or s.ActorSecuredInAuthorizedVestibule~=true then returning(self,r,"vestibule-proof-or-lease-lost")
   else
    local actor=r.Actors[1]
    -- An actually confirmed traversable threshold, not mere proximity or
    -- a fake loading screen. No UI until transition attempts to depart.
    overlay(self,r,actor,s.ActualThresholdWaiting==true and not allReady(r))
    if r.Phase=="LobbyWarming" and allReady(r) and s.SourceVestibuleSealedVerified==true and s.DestinationVestibuleProtected==true then
     if truth(self.Driver,"BeginGuardedLobbyHandoff",r,r.DestinationZoneId) then r.Phase="LobbyHandoff" end
    elseif r.Phase=="LobbyHandoff" and allReady(r) and s.ActualPairedArrivalVerified==true and s.ActualArrivalZoneId==r.DestinationZoneId and s.DestinationVestibuleProtected==true then
     if truth(self.Driver,"OpenVerifiedLobbyArrival",r,r.DestinationZoneId) then r.Phase="LobbyOpen";hideAll(self,r) end
    end
    if not phaseIs(r,"LobbyOpen") and now-r.Started>=DOCK_LIMIT then returning(self,r,"vestibule-timeout") end
   end
  elseif r.Kind=="Lobby" and (r.Phase=="LobbyReturning" or r.Phase=="RecoveryRequired") then
   if valid and s.ActualPairedReturnVerified==true and s.ActualArrivalZoneId==r.OriginZoneId and s.SourceRefugeProtected==true and s.ReturnOpeningAuthorized==true then
    if truth(self.Driver,"OpenVerifiedLobbyReturn",r,r.OriginZoneId) then r.Phase="LobbyOpenReturn";hideAll(self,r) end
   end
  elseif r.Phase=="Traveling" or r.Phase=="WaitingDocked" then
   if not valid or s.CurrentLeaseAuthorized~=true or s.DestinationStillPermitted~=true or s.AllRidingActorsVerified~=true then returning(self,r,"physical-proof-or-lease-lost")
   else
    local stopped=motionStopOK(s,r)
    if r.Phase=="Traveling" or r.Phase=="WaitingDocked" then
     if stopped then r.DockedAt=r.DockedAt or now;r.Phase="WaitingDocked"
     elseif r.DockedAt then returning(self,r,"motion-stop-proof-lost") end
    end
    if r.Phase=="Traveling" or r.Phase=="WaitingDocked" then
     local near=stopped or (finite(s.SecondsToArrival) and s.SecondsToArrival>=0 and s.SecondsToArrival<=NEAR)
     for _,id in ipairs(r.Actors) do overlay(self,r,id,near and r.Ready[id]~=true) end
     -- Every indoor floor is an independent larger logical zone in one
     -- physical aligned stack. The moving cab actually reaches the target
     -- zone; no per-floor teleport or fake transfer. Exterior-to-remote
     -- lobby access is a separate uncommissioned interface, never this ride.
     if r.Phase=="WaitingDocked" and stopped and allReady(r) and dockOK(s,r.Target,r.DestinationZoneId,r.DestinationDockY) then
      if truth(self.Driver,"OpenVerifiedDestination",r,r.Target) then r.Phase="OpenDestination";hideAll(self,r) end
     end
     if not phaseIs(r,"OpenDestination") and ((r.DockedAt and now-r.DockedAt>=DOCK_LIMIT) or now-r.Started>=TRAVEL_LIMIT) then returning(self,r,"readiness-or-travel-timeout") end
    end
   end
  elseif r.Phase=="Returning" or r.Phase=="RecoveryRequired" then
   if valid and dockOK(s,r.Origin,r.OriginZoneId,r.OriginDockY) and s.ReturnOpeningAuthorized==true then
    if truth(self.Driver,"OpenVerifiedReturn",r,r.Origin) then r.Phase="OpenOrigin";hideAll(self,r) end
   end
  end
  -- Ordered before CancelWarm; never required for safe resource release.
  observeVerifiedArrival(self,r,now)
  -- Even cancellation/disconnection cannot drop the old cab/landing lease
  -- until authoritative actual exit OR actor removal of every rider, at a
  -- physically safe dock/refuge. Never infer exit from absence of client.
  if valid and (r.Phase=="OpenDestination" or r.Phase=="OpenOrigin" or r.Phase=="RecoveryRequired" or r.Phase=="LobbyOpen" or r.Phase=="LobbyOpenReturn") and s.SafeToReleasePins==true and releasedActors(r,s) then
   hideAll(self,r)
   if truth(self.Driver,"ReleaseVerifiedPins",r) then
    for _,id in ipairs(r.Actors) do self.ByActor[id]=nil;call(self.IO,"CancelWarm",id,r.Token,r.LeaseKey) end
    self.Rides[plot]=nil
   end
  end
 end
end

local Client={};Client.__index=Client
function M.newClient(io) return setmetatable({IO=io,Highest=0,Active=nil,LastProbe=-math.huge,Workers={},WorkerCount=0},Client) end
function Client:StartWarm(token,key,floor,p)
 if not integer(token) or token<=self.Highest or type(key)~="string" or not validFloor(floor) or type(p)~="table" then return false end
 -- The wire lease is a canonical bounded tuple, not arbitrary object data.
 if #key>512 then return false end
 local plot,generation,revision,source,layout=string.match(key,"^([^|]+)|(%d+)|(%d+)|([a-f0-9]+)|([a-f0-9]+)$")
 if not plot or leaseKey({PlotId=plot,PlotGeneration=tonumber(generation),RouteRevision=tonumber(revision),SourceSHA256=source,LayoutSHA256=layout})~=key then return false end
 local pp=plan(p);if not pp then return false end
 self.Highest=token;self.Active={Token=token,LeaseKey=key,Floor=floor,Plan=pp,Reported=nil};self.LastProbe=-math.huge
 call(self.IO,"SetLiftLoadingVisible",false,token,floor)
 return true
end
function Client:Cancel(token,key)
 local a=self.Active;if not a or a.Token~=token or a.LeaseKey~=key then return false end
 self.Active=nil;call(self.IO,"SetLiftLoadingVisible",false,token,a.Floor);call(self.IO,"RetireLiftLoading",token);return true
end
function Client:ShowLoading(visible,token,floor)
 local a=self.Active;if not a or token~=a.Token or floor~=a.Floor or type(visible)~="boolean" then return false end
 -- If our exact readiness just became true, suppress stale delayed overlay.
 return truth(self.IO,"SetLiftLoadingVisible",visible and a.Reported~=true,token,floor)
end
function Client:Tick(now)
 local a=self.Active;if not a or not finite(now)then return end
 now=monotonicClock(self,now);if now==nil or now-self.LastProbe<PROBE-.000001 then return end
 self.LastProbe=now
 -- ContentProvider may hang indefinitely. Reserve a second bounded
 -- worker for a replacement lease; never create unbounded abandoned work.
 -- No completed/failed preload grants readiness; live proofs below do.
 if self.WorkerCount<2 and not a.PreloadStarted and now>=(a.RetryPreloadAt or -math.huge) then
  a.PreloadStarted=true;local job={Token=a.Token};self.Workers[job]=true;self.WorkerCount+=1
  local function done()
   if self.Workers[job]then self.Workers[job]=nil;self.WorkerCount-=1 end
  end
  local ok,v=call(self.IO,"BeginCriticalPreload",a.Plan.CriticalAssetIds,done)
  if not ok or v~=true then done();a.PreloadStarted=false;a.RetryPreloadAt=now+1 end
 end
 local ready=truth(self.IO,"LeaseMatches",a.LeaseKey,a.Token,a.Floor,a.Plan.DestinationZoneId)
 if ready then for _,id in ipairs(a.Plan.CriticalMarkerIds) do if not truth(self.IO,"ObserveCriticalMarker",id,a.LeaseKey,a.Floor,a.Plan.DestinationZoneId) then ready=false;break end end end
 if ready then for _,id in ipairs(a.Plan.CriticalAssetIds) do if not truth(self.IO,"AssetSucceeded",id) then ready=false;break end end end
 if ready~=a.Reported and truth(self.IO,"ReportReadiness",a.Token,a.LeaseKey,ready) then
  a.Reported=ready;if ready then call(self.IO,"SetLiftLoadingVisible",false,a.Token,a.Floor) end
 end
end
-- This separate explicit gate prevents accidental native binding through
-- source-only tests or a current project bootstrap.
function M.BindNative() return nil,"native-commissioning-required" end
return M
