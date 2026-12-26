--!nonstrict
-- Local chart/compass guidance. The chosen point is never sent to the
-- server, changes no vehicle pose, and is not an obstacle-routing engine.
-- All water boundaries/certification and gate dimensions use live shared
-- configuration, not a second hand-drawn map.
local function sibling(name)
 if script and script.Parent then return require(script.Parent:WaitForChild(name))end
 return require("./"..name)
end
local C=sibling("SubmarineConfig")
local W=if script and script.Parent then require(game:GetService("ReplicatedStorage"):WaitForChild("OverhaulWorldShared"):WaitForChild("WorldConfig"))else require("../overhaul_world/WorldConfig")
local MapRules=if script and script.Parent then require(game:GetService("ReplicatedStorage"):WaitForChild("OverhaulUI"):WaitForChild("OverhaulUIMapRules"))else require("../overhaul_ui/OverhaulUIMapRules")
local native=if Vector3==nil then require("@lune/roblox")else nil
local V=Vector3 or native.Vector3
local N={}
local function finite(x)return type(x)=="number"and x==x and math.abs(x)<math.huge end
local function vector(p)return typeof(p)=="Vector3"and finite(p.X)and finite(p.Y)and finite(p.Z)end
local function identity(s)
 return type(s)=="table"and type(s.VehicleId)=="string"and #s.VehicleId>0 and #s.VehicleId<=256
  and type(s.WorldSessionId)=="string"and #s.WorldSessionId>0 and #s.WorldSessionId<=256
  and finite(s.Generation)and s.Generation>=0 and s.Generation==math.floor(s.Generation)and s.Generation<4294967296
  and C.getFrame(s.FrameId)~=nil
end
local function active(s)return s.Phase=="Flight"or s.Phase=="Capture"end
local function validTrip(trip)return type(trip)=="string"and #trip>0 and #trip<=256 end
function N.CanOpen(s)
 return identity(s)and s.CrashRecoveryPending~=true and(s.Phase=="Docked"or active(s)and validTrip(s.ExpeditionId))
end
local function origin(s)
 if not N.CanOpen(s)then return nil end
 local p=if s.Phase=="Docked"then s.DockPosition else s.Position
 if not vector(p)then return nil end
 return p
end
local function inOpening(p,h)
 local g=W.Gate
 -- Small clearance from the actual conservative aperture; the server's
 -- full swept hull/rotation/solid collision checks remain authoritative.
 local margin=.35
 return p.X-h.X>=g.MinX+margin and p.X+h.X<=g.MaxX-margin
  and p.Y-h.Y>=g.MinY+margin and p.Y+h.Y<=g.MaxY-margin
end
function N.ValidateDestination(s,p)
 local frame=if type(s)=="table"then C.getFrame(s.FrameId)else nil
 if not frame or not vector(p)then return false,"InvalidWaypoint"end
 -- Exactly the same source-derived shoreline and floor guards as the
 -- chart's click conversion. Revalidate rather than trust UI input.
 local ok,why=MapRules.ValidateWaypoint(W,{Frame=frame,FrameId=s.FrameId,WorldSessionId=s.WorldSessionId,Phase=s.Phase},p)
 if not ok then return false,why end
 local g=W.Gate;local half=frame.BodySize*.5
 if math.abs(p.Z-g.BoundaryZ)<g.HalfLength+half.Z and not inOpening(p,half)then return false,"UseWaterGate"end
 return true,nil
end
local function safeName(name)
 if type(name)~="string"then return "WAYPOINT"end
 name=name:gsub("[%c<>]",""):sub(1,32)
 return if #name>0 then name else "WAYPOINT"
end
local function side(p)return if p.Z<W.Gate.BoundaryZ then -1 else 1 end
local function gatePoint(signed,distance)return V.new(W.Gate.Center.X,W.Gate.Center.Y,W.Gate.BoundaryZ+signed*distance)end
local function canCrossDirect(frame,p,q,half)
 if not W.CanTraverse(frame,p,q,half)then return false end
 -- Existing wall proxy is a slab around the boundary, not an infinitely
 -- thin plane. Keep the center well aligned from first hull contact until
 -- last clearance, not merely at the exact plane interception.
 local width=W.Gate.HalfLength+half.Z
 local a=p.Z;local dz=q.Z-a
 if math.abs(dz)<.001 then return false end
 local t0=(W.Gate.BoundaryZ-width-a)/dz
 local t1=(W.Gate.BoundaryZ+width-a)/dz
 local lo,hi=math.max(0,math.min(t0,t1)),math.min(1,math.max(t0,t1))
 if hi<lo then return false end
 return inOpening(p+(q-p)*lo,half)and inOpening(p+(q-p)*hi,half)
end
function N.New(s,p,name)
 local start=origin(s)
 if not start then return nil,"MapUnavailable"end
 local frame=C.getFrame(s.FrameId)
 local ok,why=N.ValidateDestination(s,p)
 if not ok then return nil,why end
 if not W.CanOccupy(frame,start)then return nil,"InvalidCurrentRegion"end
 return {
  Position=p,Name=safeName(name),FrameId=s.FrameId,VehicleId=s.VehicleId,
  Generation=s.Generation,WorldSessionId=s.WorldSessionId,ExpeditionId=s.ExpeditionId,PendingDeparture=s.Phase=="Docked",
 },nil
end
function N.Matches(route,s)
 if type(route)~="table"or not N.CanOpen(s)or route.FrameId~=s.FrameId or route.VehicleId~=s.VehicleId
  or route.Generation~=s.Generation or route.WorldSessionId~=s.WorldSessionId then return false end
 -- A chart planned at the dock may be carried into exactly the next
 -- accepted expedition. A route made at sea belongs to that expedition,
 -- not just the vehicle generation (which can survive many trips).
 if route.PendingDeparture then
  if s.Phase=="Docked"then return s.ExpeditionId==route.ExpeditionId end
  return active(s)and s.ExpeditionId~=route.ExpeditionId
 end
 return active(s)and s.ExpeditionId==route.ExpeditionId
end
function N.Observe(route,s)
 if not N.Matches(route,s)then return false end
 if route.PendingDeparture and active(s)then
  route.PendingDeparture=false;route.ExpeditionId=s.ExpeditionId
 end
 return true
end
function N.Resolve(route,s)
 if not N.Matches(route,s)then return nil,"MapUnavailable"end
 local start=origin(s);if not start then return nil,"InvalidCurrentRegion"end
 local dest=route.Position;local frame=C.getFrame(s.FrameId)
 local ok,why=N.ValidateDestination(s,dest)
 if not ok then return nil,why end
 if not W.CanOccupy(frame,start)then return nil,"InvalidCurrentRegion"end
 local pside,dside=side(start),side(dest)
 local half=frame.BodySize*.5
 local clearance=W.Gate.HalfLength+half.Z+2
 local approach=gatePoint(pside,clearance)
 local exit=gatePoint(dside,clearance)
 local targetInOpening=math.abs(dest.Z-W.Gate.BoundaryZ)<=clearance and inOpening(dest,half)
 local crossingTarget=if targetInOpening then dest else exit
 local path={dest};local viaGate=false
 if pside~=dside then
  -- Route is intentionally indicative, not steering. Always approach
  -- the channel from its own side unless a near/aligned actual position
  -- can cross the full slab with clear centerline nominal hull extents.
  if not(W.CanOccupy(frame,approach)and W.CanOccupy(frame,crossingTarget)and W.CanTraverse(frame,approach,crossingTarget,half))then
   return nil,"GateRequiresCertifiedFrame"
  end
  viaGate=true
  local near=math.abs(start.Z-W.Gate.BoundaryZ)<=clearance+4
  path=if near and canCrossDirect(frame,start,crossingTarget,half)then {crossingTarget} else {approach,crossingTarget}
  if (crossingTarget-dest).Magnitude>.01 then path[#path+1]=dest end
 elseif not targetInOpening and math.abs(start.Z-W.Gate.BoundaryZ)<clearance-1
  and inOpening(start,half)then
  -- Whole hull clears the actual passage before the chart points sideways.
  viaGate=true;path={exit,dest}
 end
 local nextPoint=path[1]
 local delta=nextPoint-start
 local distance=delta.Magnitude;local total=distance
 for i=2,#path do total+=(path[i]-path[i-1]).Magnitude end
 local bearing=nil
 if math.abs(delta.X)+math.abs(delta.Z)>.001 then bearing=(math.deg(math.atan2(delta.X,-delta.Z))+360)%360 end
 return {
  Position=dest,Next=nextPoint,Name=route.Name,NextName=if viaGate then "SALTGLASS GATE"else route.Name,
  Distance=distance,RouteDistance=total,ViaGate=viaGate,Bearing=bearing,Pending=s.Phase=="Docked",
  Arrived=not viaGate and distance<=3,Path=path,
 },nil
end
function N.NavigationState(s,waypoint)
 local p=origin(s)
 if not p then return nil end
 local forward=if typeof(s.Pose)=="CFrame"then s.Pose.LookVector else nil
 local heading=nil
 if vector(forward)and math.abs(forward.X)+math.abs(forward.Z)>.001 then heading=(math.deg(math.atan2(forward.X,-forward.Z))+360)%360 end
 return {Position=p,Forward=forward,LookVector=forward,Heading=heading,Phase=s.Phase,FrameId=s.FrameId,Frame=C.getFrame(s.FrameId),
  Generation=s.Generation,WorldSessionId=s.WorldSessionId,VehicleId=s.VehicleId,ExpeditionId=s.ExpeditionId,
  DockPosition=s.DockPosition,RegionId=s.RegionId,WaterType=s.WaterType,DepthMeters=s.DepthMeters,Waypoint=waypoint}
end
return N
