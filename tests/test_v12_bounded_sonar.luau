-- Deterministic cue boundary + actual server capture/registry integration.
-- Solid LOS adapter is the authoritative test substitute for native raycast;
-- final engine/terrain visibility still requires Roblox Studio.
local rb=require("@lune/roblox")
local V,C=rb.Vector3,rb.CFrame
local Cue=require("../src/subcapture/SonarCueRules")
local Encounter=require("../src/subcapture/CreatureEncounterService")
local Service=require("../src/subcapture/SubCaptureService")
local n=0
local function check(v,m) assert(v,m or "sonar invariant");n+=1 end
local function near(a,b,e)return math.abs(a-b)<(e or .0002)end
check(Cue.MaxContacts==8 and Cue.MaxSpecials==2 and Cue.Cooldown==5 and Cue.TTL==6 and Cue.PulseSeconds==.95)
check(Cue.Range(nil)==90 and Cue.Range(999)==150 and Cue.Range(0)==30 and Cue.Range(0/0)==nil and Cue.Range(math.huge)==nil)
local origin=V.new(0,-14,0)
for _,storm in ipairs({false,true})do
 for _,range in ipairs({30,31,45,64,65,77,89,90,95,111,116,138,150})do
  for j=0,120 do
   local angle=j*.618033*math.pi*2;local elevation=math.sin(j*.9)
   local direction=V.new(math.sin(angle)*math.sqrt(1-elevation*elevation),elevation,math.cos(angle)*math.sqrt(1-elevation*elevation))
   local dist=(range-.01)*(j/120)
   local pos=origin+direction*dist
   local row=Cue.Echo(origin,pos,range,range,storm,100,"Creature","Common","Calm","Small signal")
   check(row~=nil,"actual in-range contact")
   check(row.Distance<=range and row.Distance>0 and near(row.Bearing.Magnitude,row.Distance),"rounded radius never exceeds accepted range")
   check(near(row.ReturnAt,100+.95*row.Distance/range,1e-8)and row.ReturnAt<=100+.95 and row.ExpiresAt==106,"exact cosmetic return and immutable accepted TTL")
   check(row.Id==nil and row.TargetId==nil and row.Position==nil and row.SpeciesId==nil,"anonymous echo only")
   check(Cue.Echo(origin,origin+direction*(range+.02),range,range,storm,100,"Creature","Common","Calm","Small signal")==nil,"real out-of-range rejected")
  end
  local reach=math.min(range,65)
  local special=Cue.Echo(origin,origin+V.new(reach-.01,0,0),range,reach,storm,100,"Research","Special","Research","Research echo")
  check(special.Distance<=reach and special.ReturnAt<=100+.95*reach/range+.000001)
 end
end
local calm=Cue.Echo(origin,origin+V.new(116,0,0),116,116,false,100,"Creature","Common","Calm","Small signal")
local storm=Cue.Echo(origin,origin+V.new(89,0,0),90,90,true,100,"Creature","Common","Calm","Small signal")
local special=Cue.Echo(origin,origin+V.new(64.9,0,0),90,65,true,100,"Research","Special","Research","Research echo")
check(calm.Distance==116 and storm.Distance==90 and special.Distance<=65,"reproduced original outer-bin range regression")
check(Cue.Echo(origin,V.new(0/0,0,0),90,90,false,100,"Creature","Common","Calm","Small signal")==nil)
check(Cue.Echo(origin,origin,90,90,false,math.huge,"Creature","Common","Calm","Small signal")==nil)
-- Genuine current registry; >8 contacts + actual special precedence + hidden
-- nearest and over-cap fish must not masquerade as research proof.
local now=100
local uid=701
local a={OwnerUserId=uid,WorldSessionId="actual-local-sonar",VehicleId="sub-701",ExpeditionId="sub-701:trip:1",FrameId="GUPPY-01",
 Generation=2,Pose=C.new(origin),Position=origin,Phase="Flight",WaterType="Freshwater",RegionId="StormglassBasin",Hull=100,SonarRange=116}
local owner={OwnerUserId=uid,Generation=3,ActiveFrame="GUPPY-01",PodCount=0,PodCapacity=3}
local admission={Generation=3};local plotGeneration=3
local vehicle={}
function vehicle:GetState(u)return if u==uid then a else nil end
function vehicle:GetPlotGeneration(u,g)return if u==uid and g==a.Generation then plotGeneration else nil end
local aquarium={}
function aquarium:GetAdmission(u)return if u==uid then admission else nil end
function aquarium:GetOwnerState(u)return if u==uid then owner else nil end
local blocked={};local blockAll=false;local specialBlocked=false;local rays=0
local function clear(_,_,e,_actor)
 rays+=1
 return not blockAll and not (e and blocked[e.Id]) and not (not e and specialBlocked)
end
local enc=Encounter.new({Now=function()return now end,WorldId=a.WorldSessionId,ClearPath=clear})
for _,z in ipairs({"SunlitShelf","Rootmaze","DeepGrotto","SaltglassReach"})do
 enc:AddZone({Id=z,WaterType=z=="SaltglassReach"and"Saltwater"or"Freshwater",Center=origin,HalfExtents=V.new(150,20,150)})
end
local function spawn(species,z,offset,extra)
 local v={SpeciesId=species,ZoneId=z,Position=origin+offset,SizeClass="Standard",Seed=9}
 for k,x in pairs(extra or {})do v[k]=x end
 return assert(enc:Spawn(v))
end
local hidden=spawn("PEBBLEFIN","SunlitShelf",V.new(0,0,2));blocked[hidden.Id]=true
local locked=spawn("PEBBLEFIN","SunlitShelf",V.new(0,0,3))
local claimed=spawn("PEBBLEFIN","SunlitShelf",V.new(0,0,4));claimed.Claim="other-receipt"
local foreign=spawn("MIREMAW","DeepGrotto",V.new(0,0,4),{PrivateOwner=uid+1})
local wrongBoss=spawn("MIREMAW","DeepGrotto",V.new(0,0,4),{PrivateOwner=uid})
local sameWater={}
for i=1,9 do
 sameWater[i]=spawn("DARTFIN","Rootmaze",V.new(3+i*3,0,3))
end
local distant=spawn("PEBBLEFIN","SunlitShelf",V.new(50,0,0))
local outside=spawn("PEBBLEFIN","SunlitShelf",V.new(118,0,0))
local salt=spawn("NEEDLEFIN","SaltglassReach",V.new(0,0,5))
local siteEnabled=true
local function sites()
 return {OwnerUserId=uid,WorldSessionId=a.WorldSessionId,VehicleGeneration=a.Generation,PlotGeneration=3,
  Sites=if siteEnabled then {
   {Available=true,Completed=false,WaterType="Freshwater",Position=origin+V.new(9,0,0)},
   {Available=true,Completed=false,WaterType="Freshwater",Position=origin+V.new(15,0,0)},
   {Available=true,Completed=false,WaterType="Freshwater",Position=origin+V.new(65.1,0,0)},
   {Available=true,Completed=false,WaterType="Saltwater",Position=origin+V.new(1,0,0)}
  }else {}}
end
local proof={}
local svc=Service.new({Now=function()return now end,ClearPath=clear,Vehicle=vehicle,Aquarium=aquarium,Encounter=enc,
 SonarSites=sites,CanTarget=function(_,_,e)return e~=locked end,OnSonar=function(u,p)check(u==uid);table.insert(proof,p);return true end})
local seq=0
local function req(action,extra,session,who)
 seq+=1;local p={SessionId=session or a.ExpeditionId,Sequence=seq,Action=action}
 for k,v in pairs(extra or {})do p[k]=v end
 return svc:Handle(who or uid,p)
end
check(req("Sonar") and #proof==1)
local view=svc:Snapshot(uid)
check(view.SensorAvailable==true and view.SonarReadyAt==now+Cue.Cooldown,"actual authenticated sensor availability independent of cooldown")
check(#view.Sonar==8 and view.Sonar[1].SignalKind=="Research" and view.Sonar[2].SignalKind=="Research","genuine special priority, same mobile/desktop cap")
check(proof[1].Count==6 and proof[1].ObservedZones.Rootmaze==true and not proof[1].ObservedZones.SunlitShelf and proof[1].HasPebblefin==false,
 "only actual final accepted displayed contacts; hidden/locked/claimed/foreign/over-cap never prove research")
for i=1,6 do
 local actual=sameWater[i]
 local row=view.Sonar[i+2]
 local expected=Cue.Echo(origin,actual.Position,116,116,false,now,"Creature","Uncommon","Defensive","Medium signal")
 check(row.SignalKind=="Creature" and row.Bearing==expected.Bearing and row.Distance==expected.Distance,"closest eligible visible real fish order")
end
check(rays<=12,"single scan bounded LOS work, stop after final accepted cap")
view.Sonar[3].Distance=999
check(svc:Snapshot(uid).Sonar[3].Distance~=999,"detached accepted DTO")
check(not req("Sonar",{TargetId=distant.Id})and #proof==1,"cannot request hidden target")
now=104.999;check(not req("Sonar")and#proof==1,"no pre-cooldown scan")
now=105;specialBlocked=true;for _,e in ipairs(sameWater)do blocked[e.Id]=true end
check(req("Sonar")and#proof==2 and #svc:Snapshot(uid).Sonar==1)
check(proof[2].Count==1 and proof[2].HasPebblefin and proof[2].ObservedZones.SunlitShelf and not proof[2].ObservedZones.Rootmaze,
 "previously over-cap fish contributes only when truly emitted; obstructed specials/contacts removed")
now=111;check(#svc:Snapshot(uid).Sonar==0,"exact six-second expiry")
blockAll=true
check(req("Sonar")and#svc:Snapshot(uid).Sonar==0 and proof[3].Count==0 and not proof[3].HasPebblefin and next(proof[3].ObservedZones)==nil,
 "accepted empty true scan does not fabricate discovery")
now=116;local pre=#proof;a.Generation=3
check(not req("Sonar")and#proof==pre and svc:Snapshot(uid).SonarAt==nil,"same string, replaced generation cannot reuse scan session")
a.Generation=2;admission.Generation=4
check(not req("Sonar")and#proof==pre and svc:Snapshot(uid).SonarAt==nil,"revoked plot lease no scan/snapshot")
admission.Generation=3;plotGeneration=4
check(not req("Sonar"),"wrong actual vehicle plot generation")
plotGeneration=3;a.Hull=0;check(not req("Sonar"),"dead hull no sonar");local dead=svc:Snapshot(uid);check(dead.SensorAvailable==false and (dead.SonarReadyAt==0 or dead.SonarReadyAt==nil),"dead owner cannot advertise sensor readiness")
a.Hull=100;a.WorldSessionId="wrong";check(not req("Sonar"),"wrong actual world identity")
a.WorldSessionId="actual-local-sonar";a.VehicleId="wrong";check(not req("Sonar"),"same expedition text not same actor")
a.VehicleId="sub-701";a.OwnerUserId=702;check(not req("Sonar"),"wrong actual owner denied")
a.OwnerUserId=uid;check(not req("Sonar",nil,"foreign-expedition"),"stale request")
enc.Options.WorldId="other-world";check(not req("Sonar")and#proof==pre,"mismatched registry world cannot provide echo proof");enc.Options.WorldId=a.WorldSessionId
local oldPose=a.Pose;a.Pose=C.new(0,0,0);check(not req("Sonar"),"non-submerged unaccepted pose");a.Pose=oldPose
check(not req("Sonar",nil,a.ExpeditionId,uid+1),"other owner cannot reuse trip")
a.SonarRange=0/0;check(not req("Sonar"),"bad accepted actor range fails closed")
a.SonarRange=116;local s=svc.Sessions[uid];s.Phase="CHALLENGE";check(not req("Sonar")and#proof==pre,"active stabilization disallows a new sonar scan")
s.Phase="IDLE";a.ExpeditionId="sub-701:trip:2";a.Phase="Flight";blockAll=false
seq=0;check(req("Sonar")and svc:Snapshot(uid).ExpeditionId==a.ExpeditionId and svc:Snapshot(uid).SensorAvailable==true,"new genuine current trip owns its own scan")
a.Phase="Docked";check(svc:Snapshot(uid).SensorAvailable==false,"nonflight explicit false sensor availability")
print(("V12 anonymous bounded sonar + actual registry/lease/proof: %d checks"):format(n))
