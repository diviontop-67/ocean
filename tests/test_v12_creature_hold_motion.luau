-- Actual vehicle Service, pure flight and actual WorldAdapter swept filter.
-- WorldConfig is real; native collision query responses are deterministic
-- fixture planes, not a claim of Studio physics or authored boss geometry.
local rb=require("@lune/roblox")
Vector3,CFrame=rb.Vector3,rb.CFrame
local S=require("../src/submarine/SubmarineSessionService")
local F=require("../src/submarine/SubmarineFlightMath")
local C=require("../src/submarine/SubmarineConfig")
local W=require("../src/overhaul_world/WorldConfig")
local Adapter=require("../src/submarine/SubmarineWorldAdapter")
local n=0;local function check(ok,why)assert(ok,why);n+=1 end
local frame=C.Frames["KRAKEN-04"]
local dt=C.FixedStep
-- Default trust boundary: zero/malformed optional roll cannot alter prior
-- free six-axis movement. A hostile nonfinite or enormous option is bounded.
do
 local a=F.new(CFrame.new(0,-25,0));local b=F.new(a.Pose)
 for i=1,140 do
  local input=F.neutral();input.Yaw=math.sin(i*.13);input.Roll=math.cos(i*.19);input.Surge=.3
  a=F.step(a,input,frame,{AutoStabilise=false},dt);b=F.step(b,input,frame,{AutoStabilise=false,ExternalRoll=0},dt)
  check(a.Pose==b.Pose and a.Velocity==b.Velocity and a.Angular==b.Angular,"zero trusted effect leaves prior flight byte-equivalent")
 end
 a,b=F.new(CFrame.new(0,-25,0)),F.new(CFrame.new(0,-25,0))
 for i=1,90 do
  a=F.step(a,F.neutral(),frame,{AutoStabilise=false,ExternalRoll=99},dt)
  b=F.step(b,F.neutral(),frame,{AutoStabilise=false,ExternalRoll=.3},dt)
  check(a.Pose==b.Pose and a.Angular.Magnitude<=.300001 and a.Pose.Position==Vector3.new(0,-25,0),"bounded roll target, finite inertia, no fake translation")
 end
end
local now=1000
local stageCeiling=nil;local blockRoll=false
local workspace={}
function workspace:Blockcast(before,size,displacement)
 -- Mock actual engine sweep result for one fixture carrier only. Exact
 -- WorldAdapter consumes hit distance/normal and applies existing clearance.
 if stageCeiling and before.Position.X<458 and displacement.Y>0 and before.Position.Y+displacement.Y>stageCeiling then
  local t=math.clamp((stageCeiling-before.Position.Y)/displacement.Y,0,1)
  return {Distance=displacement.Magnitude*t,Normal=Vector3.new(0,-1,0)}
 end
 return nil
end
function workspace:GetPartBoundsInBox(pose,size)
 if blockRoll and pose.Position.X<458 and math.abs(pose.RightVector.Y)>.045 then return {{FixtureSolid=true}}end
 return {}
end
local adapter=setmetatable({WorldConfig=W,Workspace=workspace,Raycast={},Overlap={},Stats={Sweeps=0,OverlapChecks=0,Blocked=0}},Adapter)
local handles={};local generations={};local plotted={}
local svc=S.new({Now=function()return now end,WorldSessionId="test-ecology-hold",
 DockPose=function(uid)return CFrame.new(445+(uid-1)*8,-82,242)end,RegionAt=function(p)return W.RegionAt(p)end,
 FilterMotion=function(uid,fr,old,candidate,d)return adapter:FilterMotion(uid,fr,old,candidate,d)end,
 CreateVehicle=function(uid,fr,pose,id,g)local h={Root={Pose=pose},Id=id};handles[uid]=h;return h end,
 MoveVehicle=function(h,p)h.Root.Pose=p;return true end,DestroyVehicle=function(h)h.Dead=true end,
 CurrentAdmission=function(uid,g,plot)return generations[uid]==g and plotted[uid]==plot end,OwnsFrame=function()return true end,
 CanBoard=function()return true end,OnBoard=function()return true end,OnExit=function()return true end,
 AutoStabilisePreference=function()return false end})
local actionSerial={};local inputSerial={}
local function act(uid,action,value)
 local v=svc:GetState(uid);actionSerial[uid]=(actionSerial[uid]or 0)+1
 return svc:HandleAction(uid,{Generation=v.Generation,RequestId=actionSerial[uid],Action=action,Value=value})
end
local function input(uid,axes)
 local v=svc:GetState(uid);local old=inputSerial[uid]
 if not old or old.Epoch~=v.InputEpoch then old={Epoch=v.InputEpoch,Seq=0};inputSerial[uid]=old end
 old.Seq+=1;local q={Generation=v.Generation,InputEpoch=v.InputEpoch,Sequence=old.Seq}
 for k,val in pairs(axes)do q[k]=val end
 return svc:HandleInput(uid,q)
end
local function advance(seconds,commands)
 local count=math.floor(seconds/dt+.5)
 for i=1,count do
  local prev={}
  for uid=1,6 do prev[uid]=svc:GetState(uid).Position end
  if commands and i%2==1 then for uid,axes in pairs(commands)do check(input(uid,axes),"live manual roll/thrust input still accepted")end end
  now+=dt;svc:Step(dt)
  for uid=1,6 do
   local v=svc:GetState(uid)
   check(F.finitePose(v.Pose)and (v.Position-prev[uid]).Magnitude<=1.25 and W.CanOccupy(frame,v.Position,Adapter.halfExtents(v.Pose,frame.BodySize)),"bounded accepted per-step pose and certified depth/water")
   check(handles[uid].Root.Pose==v.Pose,"actual accepted root pose, not visual teleport")
  end
 end
end
for uid=1,6 do
 generations[uid]=1;plotted[uid]=string.format("Plot%02d",uid)
 check(svc:Admit(uid,{Generation=1,PlotId=plotted[uid]},"KRAKEN-04"),"six actual isolated owner carriers in deep-water certified fixture")
 check(act(uid,"Board"),"actual accepted board")
end
local function identity(uid,id,target)
 local v=svc:GetState(uid);return v.Generation,v.ExpeditionId,target or("boss/"..uid),id or ("boss/"..uid..":hold:1")
end
local function begin(uid,id,beat,duration,target)
 local g,x,t,h=identity(uid,id,target);return svc:BeginCreatureHold(uid,g,x,t,h,now+(duration or 4),beat or "Clamp")
end
local function current(uid,id,target)local g,x,t,h=identity(uid,id,target);return svc:IsCreatureHoldCurrent(uid,g,x,t,h)end
local function beat(uid,name,ends,id,target)local g,x,t,h=identity(uid,id,target);return svc:SetCreatureHoldMotion(uid,g,x,t,h,name,ends)end
local function release(uid,id,target)local g,x,t,h=identity(uid,id,target);return svc:ReleaseCreatureHold(uid,g,x,t,h)end
local start=now;local totalEnd=start+4
for uid=1,6 do check(begin(uid),"actual unique boss latch token across all six owners")end
local g,x,t,h=identity(1)
check(svc:BeginCreatureHold(1,g,x,t,h,totalEnd,"Clamp"),"same exact accepted hold idempotent")
check(not svc:BeginCreatureHold(1,g,x,t,h,totalEnd+.2,"Clamp"),"same ID cannot extend original expiry")
check(not begin(1,"wrong-hold"),"cannot replace active accepted hold")
check(not svc:BeginCreatureHold(1,g,"foreign:trip",t,h,totalEnd,"Clamp"),"incorrect expedition never latches")
check(not svc:BeginCreatureHold(1,g,x,t,h,now+99,"Lift"),"invalid initial beat/unbounded time denied")
check(not beat(1,"Surge",now+.2),"arbitrary motion beat denied")
check(not beat(1,"Lift",totalEnd+1),"beat cannot extend total expiry")
check(not svc:ClearMovementModifier(1,g,"CreatureHold")and not svc:ApplyMovementModifier(1,g,"CreatureHold",.9,now+2),"generic legacy modifier cannot overwrite or release exact hold")
local pre=svc:GetState(1);check(not act(1,"BeginCreatureHold",true),"no client action starts a hold")
check(not input(1,{ExternalRoll=1}),"no client input field for external effect")
-- Actual licensed game ability, not a raw motion field. The other five
-- owners prove their distinct tokens/positions are unaffected.
check(act(2,"UseAbility"),"actual AnchorLock accepted in flight")
advance(.40)
local down=svc:GetState(1).Position.Y
check(down<pre.Position.Y-.05 and down>pre.Position.Y-.45,"small actual clamp movement")
for uid=1,6 do check(beat(uid,"Lift",start+1.45),"exact accepted lift beat")end
local y1,y2=svc:GetState(1).Position.Y,svc:GetState(2).Position.Y
advance(1.0)
local lifted=svc:GetState(1).Position.Y-y1
local anchorLift=svc:GetState(2).Position.Y-y2
check(lifted>.8 and lifted<2.1 and anchorLift>0 and anchorLift<lifted*.75,"real bounded lift with true AnchorLock attenuation")
for uid=1,6 do check(beat(uid,"Roll",start+2.35),"exact accepted roll beat")end
check(not beat(1,"Clamp",now+.2),"beat cannot regress")
local r1=svc:GetState(1).Pose.RightVector.Y
advance(.9)
local r2=svc:GetState(1).Pose.RightVector.Y
check(math.abs(r2-r1)>.12 and math.abs(r2-r1)<.34,"real bounded roll through inertia, not camera/pose lock")
for uid=1,6 do check(beat(uid,"Dive",totalEnd),"exact accepted dive beat")end
local top=svc:GetState(1).Position.Y
advance(1.4)
check(svc:GetState(1).Position.Y<top-1.2 and svc:GetState(1).Position.Y>top-3.3,"real bounded dive within certified water")
-- Early exact release on one owner does not disturb peers; current manual
-- roll/thrust escape input lease is genuine and remains usable.
advance(.04,{[1]={Surge=.4,Roll=.8}})
local intent=svc:GetControlIntent(1,g)
check(intent and intent.Surge==.4 and intent.Roll==.8,"ordinary existing actual escape axes remain trusted")
check(release(1),"exact early hold release")
check(not current(1)and current(3)and current(6),"exact scoped release, peers still held")
advance(.40)
for uid=1,6 do check(not current(uid),"absolute expiry automatically clears all tokens")end
check(adapter.Stats.Sweeps>400 and adapter.Stats.OverlapChecks>0,"actual world adapter sweeps and rotation overlap checks were exercised")
-- New same-target hold must not be released by the old attack token.
check(begin(1,"boss/1:hold:2"),"new deliberate same-target token")
check(not release(1)and current(1,"boss/1:hold:2"),"old release cannot clear new same-target hold")
local end2=now+4;local start2=now
stageCeiling=svc:GetState(1).Position.Y+.24
local hits=adapter.Stats.Blocked
advance(.4);check(beat(1,"Lift",start2+1.45,"boss/1:hold:2"),"second exact lift")
advance(1.0)
check(svc:GetState(1).Position.Y<=stageCeiling+1e-4 and adapter.Stats.Blocked>hits,"existing actual sweep stops accepted lift at solid fixture ceiling")
stageCeiling=nil
check(beat(1,"Roll",start2+2.35,"boss/1:hold:2"),"second exact roll")
blockRoll=true;hits=adapter.Stats.Blocked
advance(.7)
check(adapter.Stats.Blocked>hits,"actual rotated moving hull overlap can stop hold roll")
blockRoll=false
check(release(1,"boss/1:hold:2"),"second exact release")
-- An ordinary short Anchorjaw-style hold uses the old small downward
-- modifier, and terminal phase/death invalidates all hold/motion tokens.
check(begin(1,"ordinary/1:hold:3","Hold",2.5,"anchor/1"),"ordinary exact hold retains bounded modifier")
local oldY=svc:GetState(1).Position.Y
advance(.6)
check(svc:GetState(1).Position.Y<oldY-.25,"ordinary actual descent retained")
local v=svc:GetState(1);local oldTrip=v.ExpeditionId
for _=1,3 do svc:ApplyDamage(1,v.Generation,100,"Creature:Hold")end
check(svc:GetState(1).Phase=="Crash"and not current(1,"ordinary/1:hold:3","anchor/1"),"actual zero health clears exact hold and movement")
check(not begin(1,"postcrash"),"cannot latch crashed carrier")
-- Allow the existing trusted sink/dock recovery (this fixture's deep dock
-- is a synthetic starting berth; no production teleport was introduced).
for _=1,100 do now+=dt;svc:Step(dt);if svc:GetState(1).Phase=="Docked"then break end end
check(svc:GetState(1).Phase=="Docked"and act(1,"Board"),"ordinary existing recovery permits new test trip")
local v2=svc:GetState(1)
check(v2.ExpeditionId~=oldTrip and not svc:BeginCreatureHold(1,v2.Generation,oldTrip,t,h,now+4,"Clamp"),"stale prior voyage cannot latch new carrier")
svc:Destroy()
print("V1.2 exact six-owner creature hold and actual world swept movement",n,"checks")

-- Second fixture: real private Miremaw registry and actual attack cycle,
-- actual accepted Vehicle damage/hold/beat callbacks. No state/phase/time
-- authoring or forced monster pose; a simulated player boards a certified
-- test berth near the actual arena then remains still/chooses real input.
do
 local Encounter=require("../src/subcapture/CreatureEncounterService")
 local t=2000;local svc2,enc
 local worldMock={Blockcast=function()return nil end,GetPartBoundsInBox=function()return {}end}
 local spatial=setmetatable({WorldConfig=W,Workspace=worldMock,Raycast={},Overlap={},Stats={Sweeps=0,OverlapChecks=0,Blocked=0}},Adapter)
 local berth=CFrame.new(W.MiremawAnchor)
 local lastRoot
 svc2=S.new({Now=function()return t end,WorldSessionId="actual-ecology-attack",DockPose=function()return berth end,
  RegionAt=function(p)return W.RegionAt(p)end,FilterMotion=function(uid,fr,old,cand,d)return spatial:FilterMotion(uid,fr,old,cand,d)end,
  CreateVehicle=function(uid,fr,pose)local h={Root={Pose=pose}};lastRoot=h.Root;return h end,MoveVehicle=function(h,pose)h.Root.Pose=pose;return true end,DestroyVehicle=function()end,
  CurrentAdmission=function(uid,g,p)return uid==77 and g==1 and p=="Plot01"end,
  OwnsFrame=function()return true end,CanBoard=function()return true end,OnBoard=function()return true end,OnExit=function()return true end,AutoStabilisePreference=function()return false end})
 check(svc2:Admit(77,{Generation=1,PlotId="Plot01"},"KRAKEN-04"),"actual certified private boss test admission")
 check(svc2:HandleAction(77,{Generation=svc2:GetState(77).Generation,RequestId=1,Action="Board"}),"actual arena fixture board")
 local hits,accepted,finished=0,0,0;local acknowledged={}
 enc=Encounter.new({Now=function()return t end,WorldId="actual-ecology-attack",ClearPath=function()return true end,
  ValidPosition=function(pos,_,zone)return zone~=nil and W.RegionAt(pos)~=nil end,
  Damage=function(uid,gen,amount,reason,target,trip)
   local a=svc2:GetState(uid);local e=enc:Get(target)
   if not a or a.Generation~=gen or a.ExpeditionId~=trip or not e or e.WaterType~=a.WaterType or e.PrivateOwner~=uid then return false end
   local ok=svc2:ApplyDamage(uid,gen,amount,reason)
   if ok then hits+=1;svc2:ApplyImpactDrift(uid,gen,e.Position,reason)end
   local after=svc2:GetState(uid)
   return ok and after and after.Generation==gen and after.ExpeditionId==trip and after.Hull>0 and(after.Phase=="Flight"or after.Phase=="Capture")or false
  end,
  Hold=function(uid,gen,untilTime,target,trip,id,kind)
   local ok=svc2:BeginCreatureHold(uid,gen,trip,target,id,untilTime,kind)
   if ok then accepted+=1 end;return ok
  end,
  IsHoldCurrent=function(uid,gen,trip,target,id)return svc2:IsCreatureHoldCurrent(uid,gen,trip,target,id)end,
  ResolveHold=function(uid,gen,trip,target,id)
   if not svc2:IsCreatureHoldCurrent(uid,gen,trip,target,id)then return nil end
   local i=svc2:GetControlIntent(uid,gen);local state=svc2:GetState(uid)
   if not i and state.ActiveAbility~="AnchorLock"then return nil end
   local v=if i then table.clone(i)else{Roll=0,Surge=0};v.ActiveAbility=state.ActiveAbility;return v
  end,
  SetCreatureHoldMotion=function(uid,gen,trip,target,id,beat,endAt)
   local ok=svc2:SetCreatureHoldMotion(uid,gen,trip,target,id,beat,endAt)
   if ok then acknowledged[beat]=true end;return ok
  end,
  ReleaseHold=function(uid,gen,trip,target,id)local ok=svc2:ReleaseCreatureHold(uid,gen,trip,target,id);if ok then finished+=1 end;return ok end})
 enc.World=W
 enc:AddZone(W.GetZone("DeepGrotto"))
 enc:SetActors(svc2:GetAllStates())
 local boss=enc:EnsureBoss(77,svc2:GetState(77),true)
 check(boss~=nil and boss.PrivateOwner==77 and boss.PrivateExpedition==svc2:GetState(77).ExpeditionId,"actual private Miremaw encounter in certified arena")
 local seq=0;local ticks=0;local skipped=false;local firstHoldStart=nil;local secondHoldStart=nil;local maxProgress=0;local flipped=false
 local lastHoldId=nil;local firstSide=nil;local observed={};local completeFirst=false
 local function tick()
  ticks+=1;t+=dt
  local a=svc2:GetState(77)
  if ticks%2==0 then
   seq+=1;local q={Generation=a.Generation,InputEpoch=a.InputEpoch,Sequence=seq,Brake=1}
   if secondHoldStart and boss.HoldOwner==77 then q.Brake=0;q.Surge=.31;q.Roll=boss.HoldExpectedSide*.75 end
   check(svc2:HandleInput(77,q),"actual continuous test player input lease")
  end
  svc2:Step(dt)
  if ticks%3==0 then enc:SetActors(svc2:GetAllStates());enc:Step()end
  local v=svc2:GetState(77);check(lastRoot.Pose==v.Pose and W.CanOccupy(frame,v.Position,Adapter.halfExtents(v.Pose,frame.BodySize)),"actual paired encounter/vehicle stays in certified bounds")
 end
 for _=1,2400 do
  tick()
  if not skipped and boss.State=="TELL"and boss.Telegraph and boss.Telegraph.Kind=="Sweep"then
   local h0=hits;local tell=boss.Telegraph
   -- Simulated server missed the entire visible warning. No late damage,
   -- no ghost latching after hitch. No pose changes in this skip.
   t=tell.EndsAt+.25;enc:SetActors(svc2:GetAllStates());enc:Step()
   check(hits==h0 and not boss.HoldOwner and boss.State=="RECOVERY","actual skipped warning causes no late hit or latch")
   skipped=true
  end
  if boss.HoldOwner==77 then
   -- Vehicle runs 30Hz while actual encounter reconciliation is 10Hz.
   -- Local absolute expiry must stop movement immediately, even during
   -- the bounded interval before the next registry tick clears the cue.
   if ticks%3==0 or t<boss.HoldEndsAt then check(svc2:IsCreatureHoldCurrent(77,boss.HoldGeneration,boss.HoldExpeditionId,boss.Id,boss.HoldId),"actual creature hold exists only with exact live vehicle token")
   else check(not svc2:IsCreatureHoldCurrent(77,boss.HoldGeneration,boss.HoldExpeditionId,boss.Id,boss.HoldId),"vehicle expired safely before next creature tick")end
   if not firstHoldStart then firstHoldStart=t;lastHoldId=boss.HoldId end
   if boss.HoldId==lastHoldId then
    if boss.BossBeat then observed[boss.BossBeat.Kind]=true end
   else
    if not secondHoldStart then secondHoldStart=t;firstSide=boss.HoldExpectedSide end
    maxProgress=math.max(maxProgress,boss.HoldProgress or 0);if boss.HoldExpectedSide~=firstSide then flipped=true end
   end
  elseif firstHoldStart and not completeFirst then
   completeFirst=true
   check(observed.Clamp and observed.Lift and observed.Roll and observed.Dive and acknowledged.Lift and acknowledged.Roll and acknowledged.Dive,"real registry sequence publishes all four accepted bounded beats")
   check(t-firstHoldStart<=4.25,"unescaped hold releases within exact max duration")
  elseif secondHoldStart then
   check(accepted==2 and maxProgress>.65 and flipped and t-secondHoldStart<3.0,"actual alternating accepted roll/thrust escapes second hold early")
   break
  end
 end
 check(skipped and completeFirst and secondHoldStart~=nil and flipped and maxProgress>.65 and not boss.HoldOwner and hits>=2,"actual attack sequence, true hit-only latch and early live escape completed")
 check(finished>=1 and not svc2:IsCreatureHoldCurrent(77,svc2:GetState(77).Generation,svc2:GetState(77).ExpeditionId,boss.Id,lastHoldId),"actual completed hold never lingers")
 svc2:Destroy()
 print("V1.2 actual private boss telegraph→hold→four beats→release and alternate early escape",n,"total checks")
end
