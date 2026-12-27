-- Actual quantitative distinct frame roles + live client input mapping.
local rb=require("@lune/roblox")
Vector3,CFrame,Vector2,Enum=rb.Vector3,rb.CFrame,rb.Vector2,rb.Enum
local Config=require("../src/submarine/SubmarineConfig")
local F=require("../src/submarine/SubmarineFlightMath")
local Capture=require("../src/subcapture/CaptureRules")
local Client=require("../src/submarine/SubmarineClientController")
local Service=require("../src/submarine/SubmarineSessionService")
local checks=0
local function check(v,m)checks+=1;assert(v,m)end
local function input(fields)local q=F.neutral();for k,v in pairs(fields)do q[k]=v end;return q end
local results={}
for id,frame in pairs(Config.Frames)do
 local pose=CFrame.new(0,-30,0);local s=F.new(pose)
 for _=1,120 do s=F.step(s,input({Surge=1}),frame,{AutoStabilise=false},1/30)end
 local speed=s.Velocity.Magnitude
 local initial=s.Pose.Position
 for _=1,60 do s=F.step(s,F.neutral(),frame,{AutoStabilise=false},1/30)end
 local stop=(s.Pose.Position-initial).Magnitude
 local turn=F.new(pose);local accumulated=0
 for _=1,180 do
  local prior=turn.Pose.LookVector
  turn=F.step(turn,input({Yaw=1}),frame,{AutoStabilise=false},1/30)
  accumulated+=math.acos(math.clamp(prior:Dot(turn.Pose.LookVector),-1,1))
 end
 local cap=F.new(pose)
 for _=1,100 do cap=F.step(cap,input({Surge=1}),frame,{Capture=true,AutoStabilise=false},1/30)end
 check(math.abs(speed-frame.ForwardSpeed)<.001,"actual stable speed matches role")
 check(cap.Velocity.Magnitude<=frame.ForwardSpeed*frame.CaptureScale+.001,"capture automatically slower")
 results[id]={Speed=speed,Stop=stop,Degrees=math.deg(accumulated),CaptureSpeed=cap.Velocity.Magnitude,Hull=frame.Hull,Shield=frame.Shield,Pods=frame.OrdinaryCapacity}
 print(string.format("%s speed %.2f, coast %.2f, yaw6s %.1f°, capture speed %.2f, hull/shield %d/%d, ordinary pods%d",id,speed,stop,math.deg(accumulated),cap.Velocity.Magnitude,frame.Hull,frame.Shield,frame.OrdinaryCapacity))
end
local g,m,t,k=results["GUPPY-01"],results["MANTA-02"],results["TORTOISE-03"],results["KRAKEN-04"]
check(m.Speed>g.Speed and g.Speed>k.Speed and k.Speed>t.Speed,"interceptor fastest, scout nimble, collector/containment slower")
check(m.Degrees>g.Degrees and g.Degrees>k.Degrees and k.Degrees>t.Degrees,"distinct actual turning authority")
check(t.Hull>k.Hull and k.Hull>g.Hull and g.Hull>m.Hull,"collector most durable; interceptor fragile")
check(t.Pods==7 and g.Pods==3 and m.Pods==2 and k.Pods==2,"actual cargo tradeoff")
check(Capture.Device("MANTA-02").Deploy<Capture.Device("GUPPY-01").Deploy and Capture.Device("TORTOISE-03").Radius.X>Capture.Device("GUPPY-01").Radius.X,"role capture devices distinctly faster vs wider")
check(Config.Frames["GUPPY-01"].Water.Freshwater and not Config.Frames["GUPPY-01"].Water.Saltwater and Config.Frames["MANTA-02"].Water.Saltwater and not Config.Frames["MANTA-02"].Water.Freshwater,"distinct water certificates")
check(Config.Frames["KRAKEN-04"].DeepPressure and not Config.Frames["TORTOISE-03"].DeepPressure and Config.Frames["KRAKEN-04"].LargeCapacity==1,"only specialist can contain giant specimen/deep pressure")
-- Actual controller key decode, axis holding, and analog Southpaw preset
-- on a native-shaped fake input service. No Studio GUI/gamepad claim.
local events={}
local player={UserId=1,GetAttribute=function()return nil end}
local padClock=50
local world={GetAttribute=function()return nil end,GetServerTimeNow=function()return padClock end}
local fleet={Parent=world};local attrs={TT_V12VehicleId="roles:1",TT_V12OwnerUserId=1,TT_V12Generation=1,TT_V12FrameId="GUPPY-01"}
local model={Parent=fleet,IsA=function(_,k)return k=="Model"end,GetAttribute=function(_,k)return attrs[k]end}
local root={Parent=model,IsA=function(_,k)return k=="BasePart"end}
function model:FindFirstChild(k)return k=="SubRoot"and root or nil end
function fleet:GetChildren()return {model}end
function world:FindFirstChild(k)return k=="V12Submarines"and fleet or nil end

local pad={}
local uis={GamepadEnabled=true,GetFocusedTextBox=function()return nil end,GetGamepadState=function()return pad end}
local c=Client.new({Player=player,World=world,UserInputService=uis,RunService={},Remotes={SubRelease={FireServer=function(_,g,e)table.insert(events,{g,e})end},SubAction={FireServer=function(_,p)table.insert(events,p)end}},Settings={Sensitivity=1}})
c.Started=true;c.State={Phase="Flight",Generation=1,InputEpoch=1,VehicleId="roles:1",OwnerUserId=1,FrameId="GUPPY-01"}
local function key(name)return {KeyCode=Enum.KeyCode[name],UserInputType=Enum.UserInputType.Keyboard}end
c:_began(key("W"),false)
check(c.Sources.Surge.Key_W==1,"default W real surge source")
c:_ended(key("W"));check(c.Sources.Surge.Key_W==nil,"release neutral")
local remap=table.clone(c.Bindings);remap.Forward="S";remap.Reverse="W"
check(c:setControlBindings(remap,"Standard"),"confirmed remap swap changes actual decoder")
c:_began(key("W"),false);check(c.Sources.Surge.Key_W==-1,"remapped W reverse now actual")
c:_ended(key("W"));c:_began(key("S"),false);check(c.Sources.Surge.Key_S==1,"remapped S forward actual")
local malformed=table.clone(remap);malformed.Forward="W"
check(not c:setControlBindings(malformed,"Standard"),"duplicate key map rejected locally")
malformed=table.clone(remap);malformed.Menu="Escape"
check(not c:setControlBindings(malformed,"Standard"),"reserved escape not remappable")
check(c:setControlBindings(remap,"Southpaw")and c.Sources.Surge==nil,"preset change clears all held sources")
pad={
 {KeyCode=Enum.KeyCode.Thumbstick1,Position=Vector3.new(.7,0,0),UserInputState=Enum.UserInputState.Change},
 {KeyCode=Enum.KeyCode.Thumbstick2,Position=Vector3.new(0,.8,0),UserInputState=Enum.UserInputState.Change},
}
c:_gamepad(.05)
check(c.Sources.Surge.Pad>.7 and (c.Sources.Strafe.Pad or 0)==0 and c.Sources.Yaw.Pad>.5,"Southpaw right analog translates and left analog steers")
check(c:setControlBindings(remap,"Standard"),"standard restored")
c:_gamepad(.05);check(c.Sources.Strafe.Pad>.5 and c.Sources.Pitch.Pad>.7,"standard left translate/right steer")
-- Mobile free-screen gestures do not consume handled HUD touches and
-- select only a deliberate stationary tap. Actual pan/pinch camera path.
local gestures={}
c.CaptureAction=function(name,value)table.insert(gestures,{Name=name,Value=value});return true end
local tap={KeyCode=Enum.KeyCode.ButtonA,UserInputType=Enum.UserInputType.Touch,Position=Vector3.new(300,220,0)}
c:_began(tap,true);c:_ended(tap);check(#gestures==0,"processed HUD touch never steals fish selection")
c:_began(tap,false);c:_ended(tap)
check(#gestures==1 and gestures[1].Name=="SelectTouch"and gestures[1].Value==Vector2.new(300,220),"actual stationary touch selects exact screen point")
local yaw=c.Camera.OrbitYaw
c:_began(tap,false);tap.Position=Vector3.new(360,250,0);c:_changed(tap,false);c:_ended(tap)
check(c.Camera.OrbitYaw~=yaw and #gestures==1,"drag orbits, no accidental selection")
local a={KeyCode=Enum.KeyCode.ButtonA,UserInputType=Enum.UserInputType.Touch,Position=Vector3.new(200,220,0)}
local b={KeyCode=Enum.KeyCode.ButtonA,UserInputType=Enum.UserInputType.Touch,Position=Vector3.new(320,220,0)}
local zoom=c.Camera.Zoom
c:_began(a,false);c:_began(b,false);b.Position=Vector3.new(390,220,0);c:_changed(b,false);c:_ended(b);c:_ended(a)
check(c.Camera.Zoom<zoom and #gestures==1,"two free fingers pinch-zoom without firing a selection")
-- Manual reticle forward reach is actual, not body movement or an auto hit.
c.Context="Capture";c.State.Phase="Capture";c.CapturePresentation={Phase="AIM"}
local aimCalls={};c.AimDelta=function(x,y,z)table.insert(aimCalls,{x,y,z})end
local alt=true;uis.IsKeyDown=function(_,k)return alt and k==Enum.KeyCode.LeftAlt end
local wheel={UserInputType=Enum.UserInputType.MouseWheel,Position=Vector3.new(0,0,1),KeyCode=Enum.KeyCode.ButtonA}
local oldZoom=c.Camera.Zoom
c:_changed(wheel,false);check(#aimCalls==1 and aimCalls[1][3]>.5 and c.Camera.Zoom==oldZoom,"Alt-wheel actual capture depth, no camera zoom")
alt=false;c:_changed(wheel,false)
check(#aimCalls==1 and c.Camera.Zoom<oldZoom,"plain wheel remains camera zoom")
pad={{KeyCode=Enum.KeyCode.Thumbstick2,Position=Vector3.new(0,.8,0),UserInputState=Enum.UserInputState.Change},
 {KeyCode=Enum.KeyCode.ButtonL2,Position=Vector3.new(0,0,.8),UserInputState=Enum.UserInputState.Change}}
c:_gamepad(.05)
local last=aimCalls[#aimCalls];check(last[2]==0 and last[3]>.05,"capture left trigger + aim stick genuinely controls reach")
c:_began(key("One"),false);check(gestures[#gestures].Name=="Slot1","keyboard 1 chooses real gear action")
c:_began({KeyCode=Enum.KeyCode.ButtonR1,UserInputType=Enum.UserInputType.Gamepad1},false)
check(gestures[#gestures].Name=="Slot2","capture shoulder chooses gear instead of normal roll")
c.State.ExpeditionId="actual-trip";c.CapturePresentation={Phase="AIM",SessionId="actual-trip",Hold={EndsAt=52.5,ExpectedSide=1}}
local before=#gestures
pad={{KeyCode=Enum.KeyCode.ButtonR1,Position=Vector3.zero,UserInputState=Enum.UserInputState.Begin}}
c:_began({KeyCode=Enum.KeyCode.ButtonR1,UserInputType=Enum.UserInputType.Gamepad1},false);c:_gamepad(.05)
check(#gestures==before and c.Sources.Roll.Pad==1,"actual active Hold prioritizes shoulder roll instead of gear")
pad={{KeyCode=Enum.KeyCode.ButtonL1,Position=Vector3.zero,UserInputState=Enum.UserInputState.Begin}}
c:_gamepad(.05);check(c.Sources.Roll.Pad==-1,"opposite shoulder enables real alternating escape")
padClock=53;c:_gamepad(.05);check(not c.Sources.Roll or not c.Sources.Roll.Pad or c.Sources.Roll.Pad==0,"expired hold roll stops")
c:_began({KeyCode=Enum.KeyCode.ButtonL1,UserInputType=Enum.UserInputType.Gamepad1},false);check(gestures[#gestures].Name=="Slot1","expired Hold restores normal gear selection")
c.CapturePresentation.Hold.EndsAt=55;c.CapturePresentation.SessionId="old-trip";before=#gestures
c:_began({KeyCode=Enum.KeyCode.ButtonR1,UserInputType=Enum.UserInputType.Gamepad1},false);check(#gestures==before+1 and gestures[#gestures].Name=="Slot2","stale expedition Hold never steals normal gear")
-- Trusted actual Dash/Sweep nudge and hold descent respect same service.
local now=10
local svc=Service.new({Now=function()return now end,WorldSessionId="impact-test",DockPose=function()return CFrame.new(0,-25,0)end,
 RegionAt=function()return {Id="Fresh",WaterType="Freshwater"}end,FilterMotion=function(_,_,_,x)return x end,
 CreateVehicle=function(_,_,pose)return {Root={Pose=pose}}end,MoveVehicle=function(h,p)h.Root.Pose=p;return true end,
 DestroyVehicle=function()end,CurrentAdmission=function()return true end,CanBoard=function()return true end,OnBoard=function()return true end,
 OnExit=function()return true end,OwnsFrame=function()return true end})
check(svc:Admit(1,{PlotId="Plot01",Generation=1},"GUPPY-01"),"impact fixture actual admission")
local v=svc:GetState(1);check(svc:HandleAction(1,{Generation=v.Generation,RequestId=1,Action="Board"}),"impact fixture actual board")
check(not svc:ApplyImpactDrift(1,v.Generation,Vector3.new(-5,-25,0),"Untrusted"),"untrusted kind has no extra movement")
check(svc:ApplyImpactDrift(1,v.Generation,Vector3.new(-5,-25,0),"Creature:Dash"),"actual trusted enemy dash accepted")
for _=1,12 do now+=1/30;svc:Step(1/30)end
v=svc:GetState(1);check(v.Position.X>.10 and v.Position.X<1.2,"small actual collision-filtered drift, not teleport")
check(svc:ApplyMovementModifier(1,v.Generation,"CreatureHold",.55,now+.8),"actual timed grip")
local y=v.Position.Y
for _=1,12 do now+=1/30;svc:Step(1/30)end
check(svc:GetState(1).Position.Y<y-.15,"bounded grip descent")
check(svc:ClearMovementModifier(1,v.Generation,"CreatureHold"),"exact trusted release")
svc:ApplyDamage(1,v.Generation,100,"Creature:Sweep");svc:ApplyDamage(1,v.Generation,100,"Creature:Sweep")
check(svc:GetState(1).Phase=="Crash"and not svc:ApplyImpactDrift(1,v.Generation,Vector3.new(-5,-25,0),"Creature:Sweep"),"no additional attack drift after zero hull")
svc:Destroy()
print("V1.2 ROLES/REMAP",checks,"checks")
