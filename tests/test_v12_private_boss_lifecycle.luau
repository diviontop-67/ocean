-- Regression for real private encounter accumulation across admitted owner
-- churn, exact expedition identity, and immutable pending receipt ownership.
local rb=require("@lune/roblox");local V,C=rb.Vector3,rb.CFrame
local World=require("../src/overhaul_world/WorldConfig")
local Encounter=require("../src/subcapture/CreatureEncounterService")
local Capture=require("../src/subcapture/SubCaptureService")
local Rules=require("../src/subcapture/CaptureRules")
local Boss=require("../src/subcapture/MiremawRules")
local now=1000;local n=0;local function check(x,m)assert(x,m);n+=1 end
local function clock()return now end
local actors={};local permitted={};local uncertain=true;local awards=0
local anchor=V.new(World.MiremawAnchor.X,World.MiremawAnchor.Y,World.MiremawAnchor.Z)
local enc=Encounter.new({Now=clock,ClearPath=function()return true end,WorldId="boss-lifecycle"})
enc:ConfigureWorld(World)
local initial=enc:_count();check(initial==32,"canonical ordinary population")
local vehicle={}
function vehicle:GetState(uid)return actors[uid]end
function vehicle:GetPlotGeneration()return 1 end
function vehicle:SetCaptureMode(uid,gen,on)
 local a=actors[uid];if not a or a.Generation~=gen then return false end;a.Phase=on and "Capture"or"Flight";return true
end
local aquarium={}
function aquarium:GetAdmission()return {Generation=1}end
function aquarium:GetOwnerState()return {Generation=1,ActiveFrame="KRAKEN-04",PodCount=0,PodCapacity=2,LargePodCount=0,LargePodCapacity=1}end
function aquarium:CanStartMiremaw(uid)return permitted[uid]~=false end
function aquarium:SecureSpecimen(uid,gen,receipt,species,size,frame,count,quality,hist,exp)
 check(species=="MIREMAW" and frame=="KRAKEN-04" and (count or 1)==1 and type(exp)=="string","exact boss capture authority")
 if uncertain then return false,"SavePending"end
 awards+=1;permitted[uid]=false;return true,{SpecimenId="boss/"..receipt,ReceiptId=receipt}
end
local svc=Capture.new({Now=clock,ClearPath=function()return true end,Vehicle=vehicle,Encounter=enc,Aquarium=aquarium,Spawn=function(f)f()end})
local function step(ids,dt)
 now+=dt;local arr={};for _,uid in ipairs(ids)do if actors[uid]then table.insert(arr,actors[uid])end end
 enc:SetActors(arr);enc:Step();svc:Step(ids)
end
local function arrive(uid,gen,trip)
 gen=gen or 1;trip=trip or 1;local id="boss-lifecycle:"..uid..":"..gen
 actors[uid]={OwnerUserId=uid,WorldSessionId="boss-lifecycle",VehicleId=id,ExpeditionId=id..":trip:"..trip,Generation=gen,FrameId="KRAKEN-04",Phase="Flight",Hull=140,WaterType="Freshwater",Pose=C.new(anchor),Velocity=V.zero}
 step({uid},0)
 local boss=enc:Get(enc.PrivateBoss[uid]);check(boss and boss.PrivateOwner==uid and boss.PrivateExpedition==actors[uid].ExpeditionId,"actual eligible private boss exact trip")
 return boss
end
local function leave(uid)
 actors[uid]=nil;svc:RemovePlayer(uid);step({},0)
end
local one=arrive(1001);one.BossProgress=1;leave(1001)
check(enc:Get(one.Id)==nil and enc.PrivateBoss[1001]==nil,"unclaimed departing boss immediately removed")
local again=arrive(1001,2,1)
check(again.Id~=one.Id and again.BossProgress==0,"same owner rejoin cannot inherit progress")
again.BossProgress=1
local fresh=arrive(1001,2,2)
check(fresh.Id~=again.Id and fresh.BossProgress==0 and enc:Get(again.Id)==nil,"same carrier fresh voyage exact reset")
-- Admission lost without the normal disconnect callback.
actors[1001]=nil;step({},0)
check(enc:Get(fresh.Id)==nil and svc.Sessions[1001]==nil,"absent owner sweep")
for i=1002,1101 do
 local e=arrive(i);check(enc:_count()<=initial+1,"one active private boss")
 leave(i);check(enc:_count()==initial and enc:Get(e.Id)==nil,"100 churn cycles do not exhaust registry")
end
-- Hold an actual accepted containment retrieval and simulate datastore loss.
local uid=1102;local pendingBoss=arrive(uid);pendingBoss.BossProgress=2;pendingBoss.State="RECOVERY";pendingBoss.StateEndsAt=now+8
local aim=Rules.DefaultAim("KRAKEN-04","Containment")
actors[uid].Pose=C.new(Boss.AnchorPoint(pendingBoss)-aim)
local seq=0
local function req(action,extra)
 seq+=1;local p={Action=action,SessionId=actors[uid].ExpeditionId,Sequence=seq};for k,v in pairs(extra or {})do p[k]=v end
 return svc:Handle(uid,p)
end
check(req("Enter",{TargetId=pendingBoss.Id}) and req("Grab",{Aim=aim}),"actual manual boss containment")
-- Capture service closes at real deadline; avoid advancing creature movement
-- in the deterministic test before the centered manual closure.
now+=.6;svc:Step({uid})
check(pendingBoss.Claim and svc:Snapshot(uid).Phase=="RETRIEVING","real exclusive retrieval")
now+=1.2;svc:Step({uid})
local p=assert(svc.Pending[uid]);check(pendingBoss.Claim==p.ReceiptId and p.Uncertain and awards==0,"ambiguous pending exact receipt")
check(svc:CanSettleRetrievedReceipt(uid,1,"KRAKEN-04",p.ReceiptId,p.ExpeditionId),"actual retrieved receipt proof independent of later flight phase")
check(not svc:CanSettleRetrievedReceipt(uid,2,"KRAKEN-04",p.ReceiptId,p.ExpeditionId) and not svc:CanSettleRetrievedReceipt(uid,1,"KRAKEN-04",p.ReceiptId,p.ExpeditionId.."/new"),"wrong admission/trip denied")
check(not svc:CanSettleCrashReceipt(uid,1,"KRAKEN-04",p.ReceiptId,p.ExpeditionId),"ordinary pending is not crash proof")
leave(uid)
check(enc:Get(pendingBoss.Id)==pendingBoss and pendingBoss.Claim==p.ReceiptId and pendingBoss.RetireAfterClaim,"departing accepted pending retained exclusively")
local newId="boss-lifecycle:"..uid..":2"
actors[uid]={OwnerUserId=uid,WorldSessionId="boss-lifecycle",VehicleId=newId,ExpeditionId=newId..":trip:1",Generation=2,FrameId="KRAKEN-04",Phase="Flight",Hull=140,WaterType="Freshwater",Pose=C.new(anchor),Velocity=V.zero}
step({uid},0)
check(enc.PrivateBoss[uid]==pendingBoss.Id and svc:Snapshot(uid).Phase=="IDLE","new trip cannot inherit or spawn around pending claim")
uncertain=false;step({uid},2.2)
check(awards==1 and pendingBoss.State=="CAPTURED" and enc:Get(pendingBoss.Id)==nil and enc.PrivateBoss[uid]==nil and not svc.Pending[uid],"exact pending receipt resolves once, private entity retired")
check(enc:_count()==initial,"registry healthy after pending departure")
print("V12 private boss lifecycle and accepted retrieval proof:",n)
