local Roblox=require("@lune/roblox");local V,C=Roblox.Vector3,Roblox.CFrame
local Boss=require("../src/subcapture/MiremawRules")
local Capture=require("../src/subcapture/CaptureRules")
local Encounter=require("../src/subcapture/CreatureEncounterService")
local Service=require("../src/subcapture/SubCaptureService")
local World=require("../src/overhaul_world/WorldConfig")
local n=0;local function check(x,l) assert(x,l);n+=1 end
do
 for stage=1,2 do
  local t=Boss.Begin(0,stage)
  for i=1,200 do Boss.Step(t,i*.1,false) end
  check(t.Progress==0,"AFK cannot tether")
  t=Boss.Begin(0,stage);local done=nil
  for i=1,300 do
   local now=i*.1
   Boss.SetIntent(t,(t.Tension>.62 or t.Pulling) and "Ease" or t.Tension<.25 and "Steady" or "Pull",now)
   done=Boss.Step(t,now,false)
   if done then break end
  end
  check(done=="Complete" and t.Progress==1,"skill-readable tether "..stage)
 end
 local t=Boss.Begin(0,1)
 local r
 for i=1,100 do Boss.SetIntent(t,"Pull",i*.1);r=Boss.Step(t,i*.1,false);if r then break end end
 check(r=="Snapped","ignoring danger fails")
end
local now=10
local enc=Encounter.new({Now=function() return now end,WorldId="boss-unit-test",ClearPath=function() return true end})
enc:ConfigureWorld(World)
local total=0;local species={}
for _,e in pairs(enc.Entities) do total+=1;species[e.SpeciesId]=(species[e.SpeciesId] or 0)+1 end
check(total==32 and species.PEBBLEFIN==8 and species.DARTFIN==7 and species.ANCHORJAW==6,"actual world canonical 32 fish")
local actor={OwnerUserId=8,WorldSessionId="boss-world",VehicleId="kraken",Generation=1,FrameId="KRAKEN-04",Phase="Flight",WaterType="Freshwater",Pose=C.new(580,-78,-253),Velocity=V.zero}
local aPos=World.MiremawAnchor;actor.Pose=C.new(aPos.X,aPos.Y,aPos.Z)
check(not enc:EnsureBoss(8,actor,false),"locked boss never spawned")
local boss=enc:EnsureBoss(8,actor,true)
check(boss and boss.PrivateOwner==8 and not enc:CanSee(9,boss),"boss private and eligible")
local vehicle={};function vehicle:GetState(uid) return uid==8 and actor or nil end
function vehicle:SetCaptureMode(uid,gen,on) actor.Phase=on and "Capture" or "Flight";return gen==1 end
local aq={Award=0}
function aq:GetAdmission(uid) return {Generation=77} end
function aq:GetOwnerState(uid) return {Generation=77,ActiveFrame="KRAKEN-04",PodCount=0,PodCapacity=2,LargePodCount=0,LargePodCapacity=1} end
function aq:CanStartMiremaw(uid,generation) return uid==8 and generation==77 end
function aq:SecureSpecimen(uid,generation,key,species,size,frame,count,quality)
 check(uid==8 and generation==77 and species=="MIREMAW" and frame=="KRAKEN-04","actual boss award args")
 self.Award+=1;return true,{SpecimenId="Boss/"..key,ReceiptId=key}
end
local service=Service.new({Now=function() return now end,Vehicle=vehicle,Aquarium=aq,Encounter=enc,
 ClearPath=function() return true end,Spawn=function(f)f()end})
local seq=0
local function req(action,extra)
 seq+=1;local payload={Action=action,SessionId=service:Snapshot(8).SessionId,Sequence=seq}
 for k,v in pairs(extra or {}) do payload[k]=v end
 return service:Handle(8,payload)
end
local function step(dt) now+=dt;service:Step({8}) end
local function placeAim(mode)
 local point=Boss.AnchorPoint(boss);local aim=Capture.DefaultAim("KRAKEN-04",mode)
 actor.Pose=C.new(point-aim)
 return aim
end
for stage=1,2 do
 boss.State="RECOVERY";boss.StateEndsAt=now+8
 local aim=placeAim("Tether")
 if stage==1 then check(req("Enter",{TargetId=boss.Id}),"enter private boss") end
 check(req("Aim",{Aim=aim}),"aim exposed real plate")
 check(req("Grab"),"manual attach attempt")
 step(.6);check(service:Snapshot(8).Phase=="TETHER","actual attach")
 check(not req("Cancel"),"cannot silently cancel attached tether")
 for i=1,300 do
  local view=service:Snapshot(8)
  if view.Phase~="TETHER" then break end
  local t=view.Tether;local intent=(t.Tension>.62 or t.Pulling) and "Ease" or t.Tension<.25 and "Steady" or "Pull"
  req("Reel",{Intent=intent});step(.1)
 end
 check(boss.BossProgress==stage and aq.Award==0,"stage progressed but no automatic specimen")
end
check(service:Snapshot(8).BossMode=="Containment","two plates expose containment")
local aim=placeAim("Containment")
check(req("Aim",{Aim=aim}) and req("Grab"),"manual final containment")
step(.6);check(service:Snapshot(8).Phase=="RETRIEVING","manual valid containment")
step(1.2);check(boss.State=="CAPTURED" and aq.Award==1,"exactly one boss pod")
print("V12 Miremaw/world checks: "..n)
