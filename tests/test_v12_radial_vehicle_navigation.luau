-- Actual authoritative adapter and local guidance on the canonical radial
-- world. Engine query outcomes are controlled; not a native Studio claim.
local rb=require("@lune/roblox")
Vector3,CFrame=rb.Vector3,rb.CFrame
local W=require("../src/overhaul_world/WorldConfig")
local C=require("../src/submarine/SubmarineConfig")
local A=require("../src/submarine/SubmarineWorldAdapter")
local Nav=require("../src/submarine/SubmarineMapNavigation")
local V=Vector3.new
local n=0
local function check(value,message)n+=1;assert(value,message or ("radial check "..n))end
local function body(frame,p,rotation)
 return CFrame.new(p)*(rotation or CFrame.identity)
end
-- Independent exhaustive corner sampling across simultaneous translation,
-- yaw, pitch and roll, including tiny nonzero turns. Check both canonical
-- world AABB and the inset native sweep shape around the true interpolated
-- center. For moving boxes the relative shape is sampled continuously.
local cornerCount=0
for _,frame in pairs(C.Frames)do
 local h=frame.BodySize*.5
 for i=1,80 do
  local t=i*.19
  local from=CFrame.new(310,-24,210)*CFrame.Angles(math.sin(t)*.7,math.cos(t*.9)*1.6,math.sin(t*.63)*1.1)
  local scale=if i%4==0 then .00004 elseif i%4==1 then .06 elseif i%4==2 then .5 else 1
  local to=(from+V(math.sin(t)*.9,math.cos(t)*.6,math.sin(t*.6)*1.1))*CFrame.Angles(math.cos(t*.7)*scale,math.sin(t)*scale,math.cos(t*.4)*scale)
  local swept,size,extent=A.sweptShape(from,to,frame.BodySize)
  local nativeHalf=size*.985*.5
  for j=0,16 do
   local cf=from:Lerp(to,j/16)
   for _,sx in ipairs({-1,1})do for _,sy in ipairs({-1,1})do for _,sz in ipairs({-1,1})do
    local offset=V(h.X*sx,h.Y*sy,h.Z*sz)
    local world=cf:VectorToWorldSpace(offset)
    check(math.abs(world.X)<=extent.X+.0001 and math.abs(world.Y)<=extent.Y+.0001 and math.abs(world.Z)<=extent.Z+.0001,"full hull corner missing from analytic angular sweep")
    local nativeCorner=swept:VectorToObjectSpace(world*.985)
    check(math.abs(nativeCorner.X)<=nativeHalf.X+.0001 and math.abs(nativeCorner.Y)<=nativeHalf.Y+.0001 and math.abs(nativeCorner.Z)<=nativeHalf.Z+.0001,"rotating inset hull corner missing from native sweep")
    cornerCount+=1
   end end end
  end
 end
end
local world=rb.Instance.new("Model")
local habitats=rb.Instance.new("Model");habitats.Name="Habitats";habitats.Parent=world
local seabed=rb.Instance.new("Model");seabed.Name="RadialSeabed";seabed.Parent=habitats
local floor=rb.Instance.new("WedgePart");floor.Parent=seabed;floor:SetAttribute("TT_V12RadialFloor",true);floor:SetAttribute("TT_RadialNativeFloor",true)
local other=rb.Instance.new("Part");other.Parent=seabed
local impostor=floor:Clone();impostor.Parent=habitats
local singleTag=rb.Instance.new("WedgePart");singleTag.Parent=seabed;singleTag:SetAttribute("TT_V12RadialFloor",true)
local overlapRows={};local castHit=false;local casts=0
local ws={GetPartBoundsInBox=function()return overlapRows end,Blockcast=function(_,pose,size,delta)
 casts+=1;check(typeof(pose)=="CFrame"and typeof(size)=="Vector3"and typeof(delta)=="Vector3","actual native spatial query shape")
 if castHit then return {Distance=delta.Magnitude*.5,Normal=-delta.Unit}end
 return nil
end}
local spatial=setmetatable({WorldConfig=W,World=world,Workspace=ws,Raycast={},Overlap={},Stats={Sweeps=0,OverlapChecks=0,Blocked=0}},A)
local g=C.Frames["GUPPY-01"];local k=C.Frames["KRAKEN-04"];local m=C.Frames["MANTA-02"]
local pose=CFrame.new(250,-12,80)
overlapRows={floor}
check(not spatial:_solidOverlap(pose,g.BodySize,true),"verified generated slope broadphase only may be ignored after canonical floor proof")
check(spatial:_solidOverlap(pose,g.BodySize,false),"no exemption without canonical proof")
for _,p in ipairs({other,impostor,singleTag})do overlapRows={floor,p};check(spatial:_solidOverlap(pose,g.BodySize,true),"second real solid or untrusted tag is never ignored")end
local function move(frame,a,b,velocity)
 local old={Pose=a,Velocity=Vector3.zero,Angular=Vector3.zero}
 local candidate={Pose=b,Velocity=velocity or (b.Position-a.Position),Angular=V(0,1,0)}
 return spatial:FilterMotion(17,frame,old,candidate,1/30)
end
overlapRows={floor};castHit=true
local old=body(g,V(250,-12,80));local dest=body(g,V(252,-12,80))
local moved=move(g,old,dest)
check(moved.BlockReason=="SolidObstruction"and moved.Pose.Position.X>250 and moved.Pose.Position.X<252,"actual native slope hit remains authoritative despite broadphase exemption")
castHit=false;overlapRows={floor,other}
moved=move(g,old,dest);check(moved.Pose==old and moved.BlockReason=="SolidObstruction","actual second native prop blocks full result")
overlapRows={floor};moved=move(g,old,dest);check(moved.Pose==dest and not moved.BlockReason,"analytic clearance permits true clear water near slope false-positive")
overlapRows={};local beforeCasts=casts
local function rejected(frame,a,b,why)
 check(W.CanOccupy(frame,a.Position,A.halfExtents(a,frame.BodySize)),"fixture starts genuinely certified "..why)
 local r=move(frame,a,b)
 check(r.Pose.Position==a.Position and r.BlockReason~=nil,"unsafe hull motion denied: "..why)
end
rejected(g,body(g,V(250,-12,80)),body(g,V(250,-.5,80)),"surface underside")
rejected(g,body(g,V(250,-12,80)),body(g,V(250,-25,80)),"floor clearance")
rejected(g,body(g,V(-150,-12,30)),body(g,V(185,-12,30)),"two valid endpoints, land chord")
rejected(g,body(g,V(400,-43,40)),body(g,V(470,-69,40)),"whole hull deep pressure")
rejected(g,body(g,V(235,-10,-130)),body(g,V(235,-10,-181)),"uncertified full gate")
rejected(k,body(k,V(220,-14,-122)),body(k,V(220,-14,-145)),"gate wall at side")
rejected(k,body(k,V(555,-78,90)),body(k,V(577,-78,90)),"outer circular edge")
check(casts==beforeCasts,"canonical invalid movement never calls native cast")
local gateFrom=body(k,V(235,-14,-122));local gateTo=body(k,V(235,-14,-169))
check(move(k,gateFrom,gateTo).Pose==gateTo,"actual aligned dual-certified whole hull fits gate")
local turnFrom=body(k,V(235,-14,-145));local turnTo=body(k,V(235,-14,-145),CFrame.Angles(0,math.pi/2,0))
check(move(k,turnFrom,turnTo).Pose==turnFrom,"turn's complete conservative swept width cannot cut gate post")
-- Every unchanged real launch marker including salt admission, all four
-- eligible frames, and all six independently owned plots.
local launches=0
for _,frame in pairs(C.Frames)do
 for water,markers in pairs({Freshwater=W.Launches,Saltwater=W.SaltLaunches})do
  if frame.Water[water]==true then
   for _,marker in pairs(markers)do
    local launch=CFrame.lookAt(marker.Position,marker.Position+marker.Forward)
    check(spatial:_canPosition(frame,launch.Position,nil,A.halfExtents(launch,frame.BodySize)),"all exact owned launch hulls certify")
    launches+=1
   end
  end
 end
end
check(launches==30,"four frames and six actual freshwater/salt markers")
local function state(fr,p)
 return {FrameId=fr.Id,VehicleId="route-world:7:1",Generation=1,WorldSessionId="route-world",ExpeditionId="route-world:7:1:trip:1",Phase="Flight",Position=p,Pose=CFrame.new(p)}
end
local function provePath(fr,start,dest,view)
 check(view and #view.Path>=1 and #view.Path<=12,"bounded actual route returned")
 local p=start;local total=0
 for _,q in ipairs(view.Path)do
  check(W.CanTraverse(fr,p,q,W.LevelHullExtent(fr)),"every advertised path leg has true continuous whole-hull proof")
  total+=(q-p).Magnitude;p=q
 end
 check(p==dest and math.abs(total-view.RouteDistance)<.01,"actual exact endpoint and honest full path distance")
end
local paths=0
for _,pair in ipairs({
 {g,V(-150,-12,30),V(185,-12,30)}, {g,V(185,-12,30),V(-150,-12,30)},
 {k,V(-156,-12,20),V(300,-20,-260)}, {k,V(300,-20,-260),V(-156,-12,20)},
 {k,V(205,-12,80),V(461.33,-78.5,205.4)}, {k,V(461.33,-78.5,205.4),V(205,-12,80)},
 {m,V(285,-18,-260),V(208,-20,-191)},
})do
 local fr,start,goal=pair[1],pair[2],pair[3]
 local s=state(fr,start);local r,why=Nav.New(s,goal,"Certified route")
 check(r,tostring(start).." -> "..tostring(goal)..": "..tostring(why))
 local view,reason=Nav.Resolve(r,s)
 check(view,reason);provePath(fr,start,goal,view);paths+=1
 if not W.CanTraverse(fr,start,goal,W.LevelHullExtent(fr))then check(#view.Path>1,"not a fictitious unsafe direct route")end
 -- Follow actual path stages with fresh positions; no stale route proof is
 -- reused if its current first leg is no longer certifiable.
 for _,nextPoint in ipairs(view.Path)do
  s.Position=nextPoint;s.Pose=CFrame.new(nextPoint)
  local current,err=Nav.Resolve(r,s);check(current,err);provePath(fr,nextPoint,goal,current)
 end
 local arrived=Nav.Resolve(r,s);check(arrived.Arrived,"arrived only at real destination")
end
-- Long-leg repeated UI/heartbeat queries do not run the bounded graph again.
local s=state(g,V(240,-12,65));local goal=V(265,-12,100)
local route=assert(Nav.New(s,goal,"Open water"))
local original=W.CanTraverse;local calls=0
W.CanTraverse=function(...)calls+=1;return original(...)end
local view=assert(Nav.Resolve(route,s));check(route.Cache and route.Cache.Proof and route.Cache.Proof.Margin>0,"actual expanded corridor cached")
local initialCalls=calls
for i=1,100 do
 s.Position=V(240,-12,65):Lerp(goal,i/110)+V(.09,0,-.08)
 local next=Nav.Resolve(route,s);check(next and next.Next==goal,"bounded live inset deviation remains on certified corridor")
end
check(calls==initialCalls,"100 moving within certified corridor resolutions make no repeated geometry sweep/graph")
s.Position=V(249,-12,135);check(Nav.Resolve(route,s)~=nil and calls>initialCalls,"out-of-corridor start is freshly certified")
W.CanTraverse=original
-- A live but invalid all-yaw position must hide guidance (no stale cache).
s.Position=V(244,-.5,80);check(Nav.Resolve(route,s)==nil,"invalid present hull suspends guide")
s.Position=V(244,-12,80);check(Nav.Resolve(route,s)~=nil,"safe current hull restores same destination")
world:Destroy()
print("Radial full hull/native adapter and actual manual guidance:",n,"checks,",cornerCount,"independent sampled rotating corners,",launches,"launch poses,",paths,"certified routes; 100 cached moving reads")
