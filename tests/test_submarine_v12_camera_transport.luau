-- Actual pure flight/camera and authoritative adapter entry tests.
-- Lune fixture is NOT a Roblox Studio physics/replication smoke test.
local rb=require("@lune/roblox")
local luau=require("@lune/luau")
local fs=require("@lune/fs")
CFrame,Vector3=rb.CFrame,rb.Vector3
local C=require("../src/submarine/SubmarineConfig")
local Flight=require("../src/submarine/SubmarineFlightMath")
local Camera=require("../src/submarine/SubmarineCameraMath")
local Protocol=require("../src/submarine/SubmarineInputProtocol")
local Adapter=require("../src/submarine/SubmarineWorldAdapter")
local World=luau.load(fs.readFile("src/overhaul_world/WorldConfig.luau"),{environment={Vector3=Vector3}})()
local Context=require("../src/submarine/SubmarineInteractionContext")
local Service=require("../src/submarine/SubmarineSessionService")
local checks=0
local function check(v,m)checks+=1;assert(v,m)end
local function near(a,b,e)return math.abs(a-b)<(e or 1e-5)end
local function axisAngle(a,b)local _,angle=(a-a.Position):ToObjectSpace(b-b.Position):ToAxisAngle();return math.abs(angle)end
local function delta(a,b)return (a.Position-b.Position).Magnitude+axisAngle(a,b)end
local function finite(v)return v.X==v.X and v.Y==v.Y and v.Z==v.Z and v.Magnitude<1e5 end
local function control(q)local t=Flight.neutral();for k,v in pairs(q)do t[k]=v end;return t end
-- Dense camera sampling over three axes, inverted and zenith transitions.
local maxHeadingStep,maxFallbackError=0,0
for _,frame in pairs(C.Frames)do
 local heading=nil
 local prevHeading=nil
 local smoothPos=nil
 for i=0,1440 do
  local t=i/30
  local pose=CFrame.new(220+math.sin(t)*4,-25+math.sin(t*.9)*3,30)*CFrame.Angles(t*.61,t*.81,-t*.99)
  heading=Camera.updateHeading(heading,pose.LookVector,1/30)
  if prevHeading then
   local d=math.abs(heading-prevHeading);maxHeadingStep=math.max(maxHeadingStep,d)
   check(d<.075,"no snap yaw when inverted/near vertical")
  end
  prevHeading=heading
  local pos,focus=Camera.goal(pose,frame.BodySize,heading,math.sin(t)*math.pi,math.cos(t)*math.rad(65),12+30*(.5+.5*math.sin(t*.5)))
  check(finite(pos)and finite(focus),"camera goal finite on continuous six-axis pose")
  check((pos-pose.Position).Magnitude>=Camera.minimumDistance(frame.BodySize)-2e-4,"external camera never enters body")
  smoothPos=if smoothPos then smoothPos:Lerp(pos,.25)else pos
  smoothPos=Camera.safeExternal(smoothPos,pose.Position,frame.BodySize,-pose.LookVector)
  check((smoothPos-pose.Position).Magnitude>=Camera.minimumDistance(frame.BodySize)-2e-4,"interpolated camera chord cannot enter hull")
  local horizon=Camera.look(smoothPos,focus,pose.UpVector,false)
  check(finite(horizon.UpVector)and horizon.UpVector.Y>=-1e-4,"horizon readable through inversion")
  local follow=Camera.look(smoothPos,focus,pose.UpVector,true)
  check(finite(follow.LookVector)and math.abs(follow.RightVector:Dot(follow.UpVector))<1e-4,"optional roll-follow camera orthonormal")
 end
 local vertical=Camera.updateHeading(1.2,Vector3.yAxis,1/30)
 check(near(vertical,1.2),"holds readable heading at vertical")
end
for i=0,300 do
 local age=i*.001;local v=Camera.damageOffset(age,100,false)
 check(v.Magnitude<=.34,"actual damage response bounded")
 check(Camera.damageOffset(age,100,true)==Vector3.zero,"reduced motion/shake exact zero")
 if age>=.28 then check(v==Vector3.zero,"impact ends, no continuous shake")end
end
-- Source marker transform parity at actual full 3D vehicle pose.
do
 local desired=CFrame.new(170,-12,55)*CFrame.Angles(.7,1.9,2.4)
 local source=CFrame.new(4,1,8)*CFrame.Angles(.3,-.2,.5)
 local rawMount=source*CFrame.new(4.2,-1.25,0)
 local deltaRaw=Adapter.authorTransform(desired,source,"AuthorPosX")
 local localMount=desired:ToObjectSpace(deltaRaw*rawMount)
 maxFallbackError=(localMount.Position-Vector3.new(0,-1.25,-4.2)).Magnitude
 check(maxFallbackError<1e-4,"raw author +X aligns exactly once to runtime -Z / actual guppy mount")
 local runtime=Adapter.authorTransform(desired,source,"RuntimeNegZ")
 check(delta(runtime*source,desired)<1e-4,"already-oriented template not rotated twice")
 check(Adapter.authorTransform(desired,source,"Unknown")==nil,"unlabelled template fails closed")
end
-- Real WorldConfig plus injected strict native spatial contract. These
-- fixtures exercise the actual adapter; no claim of native Studio contact.
local A=setmetatable({WorldConfig=World,Raycast={},Overlap={},Stats={Sweeps=0,OverlapChecks=0,Blocked=0}},Adapter)
local collision=false
A.Workspace={
 Blockcast=function(_,pose,size,dir,params)
  check(typeof(pose)=="CFrame"and typeof(size)=="Vector3"and typeof(dir)=="Vector3"and params==A.Raycast,"native sweep argument shape")
  if collision then return {Distance=dir.Magnitude*.5,Normal=Vector3.xAxis}end
 end,
 GetPartBoundsInBox=function(_,pose,size,params)
  check(typeof(pose)=="CFrame"and typeof(size)=="Vector3"and params==A.Overlap,"native overlap argument shape")
  return if collision=="Rotate"then {true}else {}
 end,
}
local function from(p)return Flight.new(CFrame.new(p))end
local function candidate(old,p,angle)
 local t=table.clone(old);t.Pose=CFrame.new(p)*CFrame.Angles(0,angle or 0,0);t.Velocity=(p-old.Pose.Position)*30;return t
end
local k=C.Frames["KRAKEN-04"];local g=C.Frames["GUPPY-01"]
local old=from(Vector3.new(235,-10,-144.7))
local out=A:FilterMotion(1,k,old,candidate(old,Vector3.new(235,-10,-145.3),0),1/30)
check(out.Pose.Position.Z< -145,"dual-certified actual oriented gate crossing")
out=A:FilterMotion(1,g,old,candidate(old,Vector3.new(235,-10,-145.3),0),1/30)
check(out.Pose.Position.Z>=-145 and out.BlockReason~=nil,"unauthorized salinity boundary blocked")
old=from(Vector3.new(218,-10,-144.7))
out=A:FilterMotion(1,k,old,candidate(old,Vector3.new(218,-10,-145.3),0),1/30)
check(out.Pose.Position.Z>=-145,"oriented hull cannot clip gate jamb")
old=from(Vector3.new(200,-12,10));collision=true
out=A:FilterMotion(1,g,old,candidate(old,Vector3.new(199,-12,10),0),1/30)
check(out.Pose.Position.X>199.5 and near(out.Velocity.X,0),"solid wall projection removes into-wall component")
collision="Rotate"
out=A:FilterMotion(1,g,old,candidate(old,old.Pose.Position,.06),1/30)
check(axisAngle(out.Pose,old.Pose)<1e-5 and out.BlockReason=="RotationObstruction","actual mid-rotation obstruction blocks rotation")
collision=false
-- Long fixed-step invariant trace with input held and renewed at each
-- identical 0.10s boundary, independently varying real heartbeat chunks.
local function trajectory(chunk)
 local t=0
 local root={Pose=CFrame.new(260,-30,60)}
 local svc=Service.new({Now=function()return t end,WorldSessionId="fixture",DockPose=function()return root.Pose end,
  RegionAt=function()return {Id="Fresh",WaterType="Freshwater"}end,FilterMotion=function(_,_,_,candidate)return candidate end,
  CreateVehicle=function()return {Root=root}end,MoveVehicle=function(h,p)h.Root.Pose=p;return true end,
  DestroyVehicle=function()end,CurrentAdmission=function()return true end,CanBoard=function()return true end,
  OnBoard=function()return true end,OnExit=function()return true end,OwnsFrame=function()return true end})
 check(svc:Admit(1,{Generation=1,PlotId="Plot01"},"GUPPY-01"),"trace admitted")
 local s=svc:GetState(1)
 check(svc:HandleAction(1,{Generation=s.Generation,RequestId=1,Action="Board"}),"trace boarded")
 s=svc:GetState(1)
 check(svc:HandleAction(1,{Generation=s.Generation,RequestId=2,Action="AutoStabilise",Value=false}),"trace full unconstrained flight")
 for i=1,600 do
  s=svc:GetState(1)
  local phase=i*.1
  local input={Generation=s.Generation,InputEpoch=s.InputEpoch,Sequence=i,
   Surge=math.sin(phase*.43),Strafe=math.cos(phase*.38),Heave=math.sin(phase*.29),
   Pitch=math.cos(phase*.81),Yaw=math.sin(phase*.67),Roll=math.cos(phase*.73)}
  check(svc:HandleInput(1,input),"renew exact accepted manual command")
  for _,d in ipairs(chunk)do t+=d;svc:Step(d)end
 end
 local state=svc:GetState(1);local n=svc.Stats.Steps;svc:Destroy()
 return state,n
end
local steady,n1=trajectory({1/30,1/30,1/30})
local jitter,n2=trajectory({.011,.077,.012})
check(n1==1800 and n2==1800,"actual fixed-step count independently equal")
local stepDiff=delta(steady.Pose,jitter.Pose)
check(stepDiff<1e-3 and (steady.Velocity-jitter.Velocity).Magnitude<1e-3,"60s combined six-DOF invariant to heartbeat chunking")
-- Packet adversary including reliable stale-release floods and replay.
local lease=Protocol.new(1,5,35,.35)
local p={Generation=1,InputEpoch=lease.Epoch,Sequence=1,Surge=1}
check(not Protocol.accept(lease,{Generation=1,InputEpoch=lease.Epoch,Sequence=1,OwnerUserId=2},true,5),"UID injection rejected")
check(Protocol.accept(lease,p,true,5),"valid normalized packet")
check(not Protocol.accept(lease,p,true,5.01),"replay no refresh")
local epoch=lease.Epoch
check(Protocol.release(lease,1,epoch,true,5.02),"reliable release neutral")
check(not Protocol.accept(lease,p,true,5.03),"old epoch fails")
for i=1,3 do check(Protocol.release(lease,1,lease.Epoch,true,5.04+i*.01),"bounded valid releases")end
local before=lease.Epoch
for i=1,100 do check(not Protocol.release(lease,1,lease.Epoch,true,5.2),"reliable flood refused")end
check(lease.Epoch==before and lease.Input.Surge==0,"reliable release spam cannot churn epochs")
check(Protocol.accept(lease,{Generation=1,InputEpoch=lease.Epoch,Sequence=2,Surge=1},true,6.1),"resume fresh")
check(Protocol.tick(lease,6.5)and lease.Input.Surge==0,"actual deadman neutral on focus/network loss")
-- Both actual boot entry chunks must return immediately in legacy mode,
-- before even requesting Players, stores, new modules, or remotes.
local loaded=0
for _,path in ipairs({"src/submarine/SubmarineBootstrap.server.luau","src/submarine/SubmarineClient.client.luau"})do
 local game={GetService=function(_,name)check(name=="Workspace","legacy V12 entry touches only Workspace mode");loaded+=1;return{GetAttribute=function()return nil end}end}
 luau.load(fs.readFile(path),{environment={game=game}})()
end
check(loaded==2,"both actual entries inert in legacy mode")
-- Actual legacy gameplay entries must be similarly inert in explicit V12.
local legacy={"src/server/ShipSystemServer.luau","src/server/StormOceanServer.luau","src/server/StormWeatherDirectorServer.luau","src/server/StormLightningServer.luau","src/server/TunnelEnvironmentServer.luau","src/server/UnderwaterServer.luau","src/server/FishingService.server.luau","src/server/WorldNetworkAuthority.server.luau","src/gameplay_server/GameplayBootstrap.server.luau","src/client/ShipClient.luau","src/client/StormOceanClient.luau","src/client/StormLightningClient.luau","src/client/TunnelClientBoot.luau","src/client/WorldRevealClient.luau","src/client/UnderwaterClient.luau","src/client/FishingClient.client.luau","src/gameplay_client/GameplayClient.client.luau"}
for _,path in ipairs(legacy)do
 local game={GetService=function(_,name)check(name=="Workspace","V12 legacy entry side-effect guard "..path);return{GetAttribute=function()return "SubmarineV12" end}end}
 luau.load(fs.readFile(path),{environment={game=game}})()
end
for _,v in ipairs({"Legacy","SubmarineV12"})do
 local game={GetService=function()return{GetAttribute=function()return v end}end}
 local cfg=luau.load(fs.readFile("src/voyage/VoyageConfig.luau"),{environment={game=game}})()
 check(cfg.MaxCrew==(if v=="SubmarineV12"then 6 else 4)and cfg.DefaultCapacity==cfg.MaxCrew,"actual mode-specific crew cap")
end
print(string.format("V1.2 CAMERA/TRANSPORT: %d checks, heading max %.3f rad/frame, raw marker error %.8f stud, fixed-step 60s pose delta %.8f (%d/%d steps)",checks,maxHeadingStep,maxFallbackError,stepDiff,n1,n2))
