-- Pure and injected six-owner server fixture; no real Studio contacts or replication claim.
local rb=require("@lune/roblox")
Vector3,CFrame=rb.Vector3,rb.CFrame
script={}
local C=require("../src/submarine/SubmarineConfig")
local F=require("../src/submarine/SubmarineFlightMath")
local P=require("../src/submarine/SubmarineInputProtocol")
local S=require("../src/submarine/SubmarineSessionService")
local checks=0
local function check(v,m)checks+=1;assert(v,m)end
local function near(a,b,e)return math.abs(a-b)<(e or 1e-5)end
local function angleBetween(a,b)return math.acos(math.clamp(a:Dot(b),-1,1))end
local function control(fields)
 local v=F.neutral();for k,x in pairs(fields or {})do v[k]=x end;return v
end
local frame=C.Frames["GUPPY-01"];check(C.MaxPlayers==6 and #C.PlotIds==6,"latest six personal plots")
check(C.Frames["GUPPY-01"].Energy==4 and C.Frames["KRAKEN-04"].LargeCapacity==1 and frame.LargeCapacity==0,"final frame and boss capacity")
check(not C.canOccupy(frame,"Saltwater",10) and C.canOccupy(frame,"Freshwater",40),"freshwater gate")
check(C.canOccupy(C.Frames["MANTA-02"],"Saltwater",10)and not C.canOccupy(C.Frames["MANTA-02"],"Freshwater",10),"direct salt specialist")
check(not C.canOccupy(frame,"Freshwater",61)and not C.canOccupy(frame,"Freshwater",50,true),"depth and pressure restrictions")
local dt=1/30
for _,axis in ipairs({"Yaw","Pitch","Roll"})do
 for _,sign in ipairs({-1,1})do
  local st=F.new(CFrame.new(0,-25,0));local total=0;local u=control({[axis]=sign})
  local prior=st.Pose
  for _=1,240 do
   st=F.step(st,u,frame,{AutoStabilise=false},dt)
   local v=if axis=="Roll" then st.Pose.UpVector else st.Pose.LookVector
   local old=if axis=="Roll" then prior.UpVector else prior.LookVector
   total+=angleBetween(v,old)
   check(F.finitePose(st.Pose) and F.finiteVector(st.Angular),"finite full rotation")
   check(math.abs(st.Pose.RightVector:Dot(st.Pose.UpVector))<1e-5 and math.abs(st.Pose.LookVector:Dot(st.Pose.UpVector))<1e-5,"orthogonal full rotation")
   check((st.Pose.Position-prior.Position).Magnitude<1e-5,"rotation only never translates")
   prior=st.Pose
  end
  check(total>math.pi*4,"both signs actually exceed two complete rotations on "..axis)
  print(string.format("%s sign %+d unwrapped %.1f degrees",axis,sign,math.deg(total)))
 end
end
for _,key in ipairs({"Surge","Strafe","Heave"})do
 for _,sign in ipairs({-1,1})do
  local st=F.new(CFrame.new(0,-25,0));local initial=st.Pose.Position
  for _=1,90 do st=F.step(st,control({[key]=sign}),frame,{AutoStabilise=false},dt)end
  local delta=st.Pose.Position-initial
  local component=if key=="Surge"then -delta.Z elseif key=="Strafe"then delta.X else delta.Y
  check(component*sign>20,"local translational sign "..key)
  local previous=st.Velocity.Magnitude
  st=F.step(st,F.neutral(),frame,{},dt)
  check(st.Velocity.Magnitude<previous and st.Velocity.Magnitude>0,"released thrust retains gentle momentum")
 end
end
local diagonal=F.new(CFrame.new(0,-25,0))
for _=1,180 do
 diagonal=F.step(diagonal,control({Surge=1,Strafe=1,Heave=1}),frame,{},dt)
 check(diagonal.Velocity.Magnitude<=frame.ForwardSpeed+.001,"diagonal no super-speed")
end
local inverted=F.new(CFrame.new(0,-25,0)*CFrame.Angles(0,0,math.pi))
for _=1,60 do inverted=F.step(inverted,control({Heave=1}),frame,{AutoStabilise=false},dt)end
check(inverted.Pose.Position.Y< -40,"upside-down local heave physically follows its own orientation")
-- Automatic comfort never clamps yaw or pitch. Roll only when released.
local pose=CFrame.new(0,-25,0)*CFrame.Angles(0,.8,0)*CFrame.Angles(1.1,0,1.7)
local st=F.new(pose);local forward=st.Pose.LookVector
for _=1,240 do st=F.step(st,F.neutral(),frame,{AutoStabilise=true},dt)end
check(st.Pose.LookVector:Dot(forward)>.9999,"AutoStabilise roll-only preserves full pitch/yaw")
local desiredUp=(Vector3.yAxis-forward*forward:Dot(Vector3.yAxis)).Unit
check(st.Pose.UpVector:Dot(desiredUp)>.995,"comfort gently levels roll")
local vertical=F.new(CFrame.new(0,-25,0)*CFrame.Angles(math.pi*.5,0,math.pi))
for _=1,150 do
 local old=vertical.Pose
 vertical=F.step(vertical,F.neutral(),frame,{AutoStabilise=true},dt)
 check(F.finitePose(vertical.Pose)and angleBetween(old.LookVector,vertical.Pose.LookVector)<.005,"vertical no singular roll/pitch snap")
end
local rel=F.requestRelevel(F.new(CFrame.new(0,-25,0)*CFrame.Angles(2.1,1.2,2.6)))
local initial=rel.Pose.Position
for _=1,300 do
 local prev=rel.Pose
 rel=F.step(rel,F.neutral(),frame,{AutoStabilise=false},dt)
 check((rel.Pose.Position-initial).Magnitude<1e-5 and angleBetween(prev.LookVector,rel.Pose.LookVector)<.07,"smooth no-translation ReLevel")
end
check(rel.Pose.UpVector.Y>.998 and math.abs(rel.Pose.LookVector.Y)<.01,"one press actually resolves upright orientation")
local no=F.requestRelevel(F.new(pose))
no=F.step(no,control({Pitch=1}),frame,{},dt);check(no.RelevelTarget==nil,"manual rotation cancels ReLevel")
local travel,capture=F.new(CFrame.new(0,-25,0)),F.new(CFrame.new(0,-25,0))
for _=1,90 do
 travel=F.step(travel,control({Surge=1}),frame,{},dt)
 capture=F.step(capture,control({Surge=1}),frame,{Capture=true},dt)
end
check(capture.Velocity.Magnitude>1 and capture.Velocity.Magnitude<travel.Velocity.Magnitude*.3,"capture slows but preserves useful physical corrections")
local dock=F.new(CFrame.new(2,-10,3)*CFrame.Angles(0,.8,0))
local done=false
for _=1,200 do dock,done=F.stepDock(dock,CFrame.new(0,-10,0),dt,5,1.6);if done then break end end
check(done and (dock.Pose.Position-Vector3.new(0,-10,0)).Magnitude<.01,"bounded dock align converges")
-- Remote sanitizer/order/lease.
local lease=P.new(1,10,3,.35)
local function packet(seq,epoch,overrides)
 local q={Generation=1,InputEpoch=epoch or lease.Epoch,Sequence=seq,Surge=1}
 for k,v in pairs(overrides or {})do q[k]=v end;return q
end
check(not P.accept(lease,packet(1),false,10),"wrong owner is forbidden")
check(not P.accept(lease,packet(1,nil,{Pose=CFrame.new()}),true,10),"remote cannot set CFrame")
check(not P.accept(lease,packet(1,nil,{Pitch=0/0}),true,10.01),"nonfinite command rejected")
check(P.accept(lease,packet(1),true,10.02),"valid packet accepted")
check(not P.accept(lease,packet(2),true,10.03),"malformed flood counted within same limit")
check(P.tick(lease,10.5)and lease.Input.Surge==0,"deadman neutral true")
local previousEpoch=(lease.Epoch-1)%4294967296
check(not P.accept(lease,packet(3,previousEpoch),true,11.2),"stale epoch denied")
check(P.accept(lease,packet(4294967295),true,11.21),"uint32 max")
check(P.accept(lease,packet(0),true,11.22),"uint wrap")
check(P.release(lease,1,lease.Epoch,true,11.3) and lease.Input.Surge==0,"reliable release neutral/reissue")
-- Real service with six distinct trusted world callbacks and no fake
-- client ownership. FilterMotion clips at one actual fixture boundary.
local now=1000;local admissions={};local models={};local moves=0;local publishes=0
local onboard={};local exits=0;local destroyed=0;local dockReceipts={}
for uid=1,7 do admissions[uid]={Generation=uid,PlotId=C.PlotIds[uid]or "Plot01"}end
local svc=S.new({
 Now=function()return now end,WorldSessionId="fixture-world-6",
 CurrentAdmission=function(uid,g,plot)return admissions[uid]~=nil and admissions[uid].Generation==g and admissions[uid].PlotId==plot end,
 OwnsFrame=function(_,_,id)return id=="GUPPY-01"end,
 DockPose=function(uid)return CFrame.new(uid*24,-10,0)end,
 RegionAt=function(p)return {Id="Fresh",WaterType=if p.X>320 then "Saltwater"else "Freshwater"}end,
 CreateVehicle=function(uid,fr,pose,id,g)local h={Root={Owner=uid,Pose=pose},Id=id};models[id]=h;return h end,
 MoveVehicle=function(handle,pose)check(not handle.Destroyed,"never writes destroyed root");handle.Root.Pose=pose;moves+=1;return true end,
 DestroyVehicle=function(handle)handle.Destroyed=true;models[handle.Id]=nil;destroyed+=1 end,
 FilterMotion=function(uid,fr,old,candidate,delta)
  -- Exact fixture wall at z=-40; no pose snap through it.
  if candidate.Pose.Position.Z< -40 then
   local copy=table.clone(old);copy.Velocity=Vector3.zero;copy.Angular=Vector3.zero;return copy
  end
  return candidate
 end,
 CanBoard=function(uid)return uid~=7 end,
 OnBoard=function(uid)onboard[uid]=true;return true end,
 OnExit=function(uid)onboard[uid]=false;exits+=1 end,
 OnDocked=function(uid,g,pg,receipt,reason)dockReceipts[uid]={G=g,R=receipt,Reason=reason,P=pg};return true end,
 PublishState=function(uid,state)check(uid==state.OwnerUserId and state.WorldSessionId=="fixture-world-6","targeted own state");publishes+=1 end,
 PublishResult=function(uid,result)check(type(uid)=="number"and result.WorldSessionId=="fixture-world-6","target own action result")end,
})
for uid=1,6 do local ok,why=svc:Admit(uid,admissions[uid],"GUPPY-01");check(ok,why)end
check(svc.Count==6 and not svc:Admit(7,admissions[7],"GUPPY-01"),"six slot cap and duplicate plot")
local function action(uid,id,name,value)
 local state=svc:GetState(uid)
 return svc:HandleAction(uid,{Generation=state.Generation,RequestId=id,Action=name,Value=value})
end
for uid=1,6 do check(action(uid,1,"Board"),"own six physical boarding")end
local sequence={}
for _=1,170 do
 now+=dt
 for uid=1,6 do
  if math.floor((now-1000)*30+.5)%2==0 then
   local state=svc:GetState(uid);sequence[uid]=(sequence[uid]or 0)+1
   local ok=svc:HandleInput(uid,{Generation=state.Generation,InputEpoch=state.InputEpoch,Sequence=sequence[uid],Surge=1,Yaw=if uid%2==0 then .25 else 0})
   check(ok,"legal per-owner held control")
  end
 end
 svc:Step(dt)
 for uid=1,6 do local q=svc:GetState(uid)
  check(q~=nil and q.Position.Z>=-40.01 and q.OwnerUserId==uid,"real fixture solid wall and no cross-owner")
 end
end
local one,two=svc:GetState(1),svc:GetState(2)
check(one.Position.Z< -25 and (one.Position-two.Position).Magnitude>15,"distinct active vehicles move independently")
check(not svc:HandleInput(7,{Generation=one.Generation,InputEpoch=one.InputEpoch,Sequence=1,Surge=-1}),"nonowner has no vehicle to drive")
check(not svc:HandleAction(1,{Generation=one.Generation,RequestId=10,Action="Dock",Value=Vector3.zero}),"no arbitrary dock target")
check(not action(1,11,"CaptureMode",true),"raw client cannot bypass actual capture service")
check(svc:SetCaptureMode(1,one.Generation,true),"trusted capture explicit owner state")
local new=svc:GetState(1);check(new.Phase=="Capture"and new.InputEpoch~=one.InputEpoch,"phase change invalidates flight epoch")
check(not svc:HandleInput(1,{Generation=one.Generation,InputEpoch=one.InputEpoch,Sequence=sequence[1]+1,Surge=1}),"old input after phase rejected")
check(svc:CanCapture(1,new.Generation) and not svc:CanCapture(2,two.Generation),"trusted capture context only active selected owner")
check(svc:ApplyDamage(1,new.Generation,30,"Fixture"),"trusted fictional damage")
new=svc:GetState(1);check(new.Shield==20 and new.Hull==100,"shield first")
check(svc:ApplyDamage(1,new.Generation,100,"Fixture"),"bounded game hit")
check(svc:ApplyDamage(1,new.Generation,50,"Fixture"),"bounded game hit causes recall")
new=svc:GetState(1);local crashedY=new.Position.Y
check(new.Phase=="Crash"and new.Hull==0 and new.CrashEndsAt>now,"actual zero hull begins noncontrollable sink")
check(not svc:HandleInput(1,{Generation=new.Generation,InputEpoch=new.InputEpoch,Sequence=1,Surge=1}),"crash neutral lease denies all pilot input")
check(not svc:ApplyDamage(1,new.Generation,10,"Fixture"),"no extra damage or duplicate crash")
for _=1,30 do now+=dt;svc:Step(dt)end
check(svc:GetState(1).Phase=="Crash"and svc:GetState(1).Position.Y<crashedY-1,"actual bounded sink before return")
for _=1,60 do now+=dt;svc:Step(dt)end
new=svc:GetState(1);check(new.Phase=="Docked"and new.Hull==100 and new.DockBusy and new.LastRecovery=="Crash"and dockReceipts[1].Reason=="Crash","actual crash then safe dock, transaction pending")
check(not action(1,12,"Board"),"can't board while durable unload unresolved")
check(not svc:CompleteDockTransaction(1,new.Generation,"bad",true),"stale receipt rejected")
check(svc:MarkCrashRecovery(1,new.Generation,dockReceipts[1].R,"escrow-fixture"),"actual matching authoritative crash choice gate")
check(not svc:ResolveCrashRecovery(1,new.Generation,"wrong-escrow"),"unrelated recovery cannot unlock boarding")
check(svc:GetState(1).DockBusy and svc:GetState(1).CrashRecoveryPending,"persistent exact recovery decision blocks next voyage")
check(svc:ResolveCrashRecovery(1,new.Generation,"escrow-fixture"),"exact confirmed durable Recover/Leave clears gate only")
local oldExpedition=new.ExpeditionId
check(action(1,13,"Board"),"player can board again after successful durable recovery choice")
check(svc:GetState(1).ExpeditionId~=oldExpedition,"unique new trip invalidates old capture session")
check(action(1,14,"Dock"),"actual near and slow dock accepted")
for _=1,30 do now+=dt;svc:Step(dt) end
check(svc:GetState(1).Phase=="Docked","continuous docking phase actually completes")
local g=svc:GetState(3).Generation;check(not svc:Remove(3,g+1),"stale removal cannot destroy active vehicle")
check(svc:Remove(3,g,"Leave") and svc.Count==5 and destroyed==1,"owner cleanup only own vehicle")
admissions[3]=nil;admissions[7]={Generation=9,PlotId="Plot03"}
check(svc:Admit(7,admissions[7],"GUPPY-01")and svc.Count==6,"released slot can be safely reused")
now+=.5;svc:Step(.05);check(svc.Stats.ExpiredInput>0,"held input dead man exercised")
svc:Destroy()
check(svc.Count==0 and next(models)==nil and exits>=6 and moves>200 and publishes>100,"six-owner cleanup no leaks")
print(string.format("V1.2 FLIGHT/SIX-OWNER CONTRACT: %d checks, %d fixed steps, %d root moves, %d targeted publishes",checks,svc.Stats.Steps,moves,publishes))
