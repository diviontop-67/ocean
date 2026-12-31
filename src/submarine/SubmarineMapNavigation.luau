--!nonstrict
-- Local chart/compass guidance. The chosen point is never sent to the
-- server or changes any vehicle pose. Paths certify shared water geometry;
-- native obstacle clearance and manual steering remain authoritative.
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
local FAILED_ROUTE_REPLAN_SECONDS=.5 -- pure local chart only; never move a vehicle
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
function N.ValidateDestination(s,p)
 local frame=if type(s)=="table"then C.getFrame(s.FrameId)else nil
 if not frame or not vector(p)then return false,"InvalidWaypoint"end
 -- Exactly the same canonical full-hull guard as the chart click.
 local ok,why=MapRules.ValidateWaypoint(W,{Frame=frame,FrameId=s.FrameId,WorldSessionId=s.WorldSessionId,Phase=s.Phase},p)
 if not ok then return false,why end
 return W.CanOccupy(frame,p,W.LevelHullExtent(frame))
end
local function safeName(name)
 if type(name)~="string"then return "WAYPOINT"end
 name=name:gsub("[%c<>]",""):sub(1,32)
 return if #name>0 then name else "WAYPOINT"
end
local function side(p)return if p.Z<W.Gate.BoundaryZ then -1 else 1 end
local function gatePoint(signed,distance)return V.new(W.Gate.Center.X,W.Gate.Center.Y,W.Gate.BoundaryZ+signed*distance)end
local function gateClearance(half)return W.Gate.HalfLength+half.Z+2 end
local function insideChannel(p,half)return math.abs(p.Z-W.Gate.BoundaryZ)<gateClearance(half)-1 end
local function append(path,p)
 if #path==0 or (path[#path]-p).Magnitude>.001 then path[#path+1]=p end
end
-- Deterministic bounded plan in the current water body. Direct and shallow
-- alternatives first; only then a small graph around the actual land bounds.
-- AABB nodes are hints, not proof: EVERY edge must pass canonical CanTraverse.
local function planSide(frame,start,dest,half)
 if W.CanTraverse(frame,start,dest,half)then return {dest}end
 local ownSide=side(start)
 if ownSide~=side(dest)then return nil end
 local cruiseY=-math.max(10,half.Y+2)
 local a=V.new(start.X,cruiseY,start.Z);local b=V.new(dest.X,cruiseY,dest.Z)
 if W.CanTraverse(frame,start,a,half)and W.CanTraverse(frame,a,b,half)and W.CanTraverse(frame,b,dest,half)then
  local path={};if (a-start).Magnitude>.001 then append(path,a)end;append(path,b);append(path,dest);return path
 end
 local nodes={start,dest}
 local function add(p)
  if side(p)~=ownSide or not W.CanOccupy(frame,p,half)then return end
  for _,q in ipairs(nodes)do if (p-q).Magnitude<.01 then return end end
  nodes[#nodes+1]=p
 end
 add(a);add(b)
 if ownSide==1 then
  local island=W.Island;local c,h=island.Center,island.HalfExtents
  local x=h.X+half.X+4;local z=h.Z+half.Z+4
  for _,sx in ipairs({-1,0,1})do
   for _,sz in ipairs({-1,0,1})do
    if sx~=0 or sz~=0 then add(V.new(c.X+sx*x,cruiseY,c.Z+sz*z))end
   end
  end
  local radius=math.sqrt(h.X^2+h.Z^2)+math.max(half.X,half.Z)+8
  for _,deg in ipairs({15,45,75,105,135,165})do
   local angle=math.rad(deg);add(V.new(radius*math.cos(angle),cruiseY,radius*math.sin(angle)))
  end
  add(V.new(W.Gate.Center.X,cruiseY,0))
 end
 local costs,parents,visited={[1]=0},{},{}
 for _=1,#nodes do
  local i=nil;local best=math.huge
  for k=1,#nodes do if not visited[k]and costs[k]and costs[k]<best then i=k;best=costs[k]end end
  if not i then break end
  if i==2 then
   local path={};local j=2
   while j~=1 do
    table.insert(path,1,nodes[j]);j=parents[j]
    if not j or #path>MapRules.MaxRouteLegs then return nil end
   end
   return path
  end
  visited[i]=true
  for j=2,#nodes do
   if not visited[j]then
    local cost=best+(nodes[j]-nodes[i]).Magnitude
    if cost<(costs[j]or math.huge)and W.CanTraverse(frame,nodes[i],nodes[j],half)then costs[j]=cost;parents[j]=i end
   end
  end
 end
 return nil
end
local function plan(frame,start,dest,half)
 local fromSide,toSide=side(start),side(dest)
 local clearance=gateClearance(half)
 local approach=gatePoint(fromSide,clearance);local exit=gatePoint(toSide,clearance)
 local path,gates={},{}
 local function addLegs(a,b)
  if (a-b).Magnitude<.001 then return true end
  local legs=planSide(frame,a,b,half)
  if not legs then return false end
  for _,p in ipairs(legs)do append(path,p)end
  return true
 end
 if fromSide~=toSide then
  local crossingTarget=if insideChannel(dest,half)then dest else exit
  if not W.CanTraverse(frame,approach,crossingTarget,half)then return nil,"GateRequiresCertifiedFrame"end
  if math.abs(start.Z-W.Gate.BoundaryZ)<=clearance+4 and W.CanTraverse(frame,start,crossingTarget,half)then
   append(path,crossingTarget);gates[crossingTarget]=true
  else
   if not addLegs(start,approach)then return nil,"RouteUnavailable"end
   append(path,approach);gates[approach]=true
   append(path,crossingTarget);gates[crossingTarget]=true
  end
  if not addLegs(crossingTarget,dest)then return nil,"RouteUnavailable"end
 elseif insideChannel(start,half)and not insideChannel(dest,half)then
  -- No sideways guide before the entire hull clears the physical gate.
  if not W.CanTraverse(frame,start,exit,half)then return nil,"RouteUnavailable"end
  append(path,exit);gates[exit]=true
  if not addLegs(exit,dest)then return nil,"RouteUnavailable"end
 elseif not addLegs(start,dest)then return nil,"RouteUnavailable"end
 if #path==0 then path={dest}end
 if #path>MapRules.MaxRouteLegs then return nil,"RouteUnavailable"end
 return {Path=path,Gates=gates},nil
end
-- Cache only a certified first leg, allowing a small deviation within a
-- proven expanded corridor. Other legs remain immutable certified geometry.
-- If the live hull leaves this corridor, its actual new segment must pass
-- CanTraverse again before exposing any guidance.
local function firstLeg(cache,frame,start,half)
 local target=cache.Path[1];local previous=cache.Proof
 if previous and previous.To==target then
  local delta=target-previous.From
  local t=if delta.Magnitude>.001 then math.clamp((start-previous.From):Dot(delta)/delta:Dot(delta),0,1)else 0
  if (start-(previous.From+delta*t)).Magnitude<=previous.Margin then return true end
 end
 local margin=.8;local expanded=half+V.new(margin,margin,margin)
 if not W.CanTraverse(frame,start,target,expanded)then
  margin=0
  if not W.CanTraverse(frame,start,target,half)then return false end
 end
 cache.Proof={From=start,To=target,Margin=margin}
 return true
end
function N.New(s,p,name)
 local start=origin(s)
 if not start then return nil,"MapUnavailable"end
 local frame=C.getFrame(s.FrameId)
 local ok,why=N.ValidateDestination(s,p)
 if not ok then return nil,why end
 if not W.CanOccupy(frame,start,W.LevelHullExtent(frame))then return nil,"InvalidCurrentRegion"end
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
 local extent=W.LevelHullExtent(frame)
 local half=V.new(extent.X,extent.Y,extent.Z)
 if not W.CanOccupy(frame,start,half)then return nil,"InvalidCurrentRegion"end
 local cache=route.Cache
 if cache then
  -- Crossing/clearing a gate may occur before the previous visual update.
  -- Do not send the player backwards toward a stage already passed.
  if side(start)==side(dest)then
   for _,stage in ipairs(cache.Path)do
    if cache.Gates[stage]and side(stage)~=side(start)then cache=nil;break end
   end
  end
  if cache and #cache.Path>1 and (start-dest).Magnitude<=3 then cache=nil end
 end
 if cache then
  while #cache.Path>1 and (start-cache.Path[1]).Magnitude<=2 do
   local old=cache.Path[1];local nextPoint=cache.Path[2]
   if not W.CanTraverse(frame,start,nextPoint,half)then break end
   table.remove(cache.Path,1);cache.Gates[old]=nil;cache.Proof=nil
  end
  if not firstLeg(cache,frame,start,half)then cache=nil end
 end
 if not cache then
  local fail=route.FailedFrom
  if fail then
   -- Drifting across a two-stud boundary must not restart the full graph
   -- search every Heartbeat. Keep showing no route until it is certified.
   local now=os.clock()
   if (start-fail).Magnitude<2 or (route.FailedAt and now>=route.FailedAt and now-route.FailedAt<FAILED_ROUTE_REPLAN_SECONDS) then
    return nil,route.FailedReason or "RouteUnavailable"
   end
  end
  local why
  cache,why=plan(frame,start,dest,half)
  if not cache or not firstLeg(cache,frame,start,half)then
   route.Cache=nil;route.FailedFrom=start;route.FailedAt=os.clock();route.FailedReason=why or "RouteUnavailable";return nil,route.FailedReason
  end
  route.FailedFrom=nil;route.FailedAt=nil;route.FailedReason=nil;route.Cache=cache
 end
 local path=table.clone(cache.Path);local viaGate=false
 for _,p in ipairs(path)do if cache.Gates[p]then viaGate=true;break end end
 local nextPoint=path[1]
 local delta=nextPoint-start
 local distance=delta.Magnitude;local total=distance
 for i=2,#path do total+=(path[i]-path[i-1]).Magnitude end
 local bearing=nil
 if math.abs(delta.X)+math.abs(delta.Z)>.001 then bearing=(math.deg(math.atan2(delta.X,-delta.Z))+360)%360 end
 return {
  Position=dest,Next=nextPoint,Name=route.Name,NextName=if viaGate then "SALTGLASS GATE"else route.Name,
  Distance=distance,RouteDistance=total,ViaGate=viaGate,Bearing=bearing,Pending=s.Phase=="Docked",
  Arrived=(dest-start).Magnitude<=3,Path=path,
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
