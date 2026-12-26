local R=require("@lune/roblox");local V,C=R.Vector3,R.CFrame
local Rules=require("../src/subcapture/CreatureRules")
local Catalog=require("../src/subcapture/CreatureCatalog")
local Encounter=require("../src/subcapture/CreatureEncounterService")
local Service=require("../src/subcapture/SubCaptureService")
local CompleteChallenge=require("./helpers/CompleteCaptureChallenge")
local n=0;local function check(x,l)assert(x,l);n+=1 end
local function holdFixture()
	local e=Rules.New({Id="anchor-test",SpeciesId="ANCHORJAW",ZoneId="Rootmaze",Center=V.new(0,-20,-8),HalfExtents=V.new(20,8,20),Position=V.new(0,-20,-8),Seed=3},0)
	local victim={UserId=3,Position=V.new(0,-20,-4),WaterType="Freshwater",ZoneId="Rootmaze",Speed=0}
	local hits,releases,comes=0,0,0;local intent=nil
	local cb={Clear=function()return true end,Damage=function()hits+=1;return true end,Hold=function()comes+=1;return true end,ReleaseHold=function()releases+=1 end,ResolveHold=function()return intent end}
	local t=8
	local function step()t+=.05;Rules.Step(e,t,victim,function()return victim end,cb)end
	step();check(e.State=="TELL","actual visible grapple telegraph first")
	for i=1,80 do step();if e.HoldOwner then break end end
	check(e.HoldOwner==3 and e.State=="HOLDING" and hits==1 and comes==1,"one actual latch/damage/modifier")
	return {E=e,Step=step,Set=function(x)intent=x end,Counts=function()return hits,releases,comes end,Now=function()return t end}
end
do
	local f=holdFixture();local start=f.Now();local first=f.E.HoldExpectedSide;local switched=false
	for i=1,50 do
		f.Set({Roll=f.E.HoldExpectedSide or 0,Surge=.7})
		f.Step()
		if f.E.HoldExpectedSide and f.E.HoldExpectedSide~=first then switched=true end
		if not f.E.HoldOwner then break end
	end
	local hit,release=f.Counts()
	check(switched and not f.E.HoldOwner and f.Now()-start<2.5,"sustained alternating accepted held input escapes early")
	check(hit==1 and release==1 and f.E.State=="RECOVERY","no repeated damage and actual release")
end
do
	local f=holdFixture()
	for i=1,52 do f.Step()end
	local hit,release=f.Counts()
	check(not f.E.HoldOwner and hit==1 and release==1,"AFK clamp timeout bounded, no control deadlock")
end
do
	local f=holdFixture()
	local ok,r=Rules.ApplyControl(f.E,f.Now(),0,100)
	check(ok and r=="Interrupted","server nonlethal stagger can interrupt actual hold")
	f.Step();local _,release=f.Counts()
	check(not f.E.HoldOwner and release==1,"interrupt releases actual hold modifier")
end
do
	local e=Rules.New({Id="glow-test",SpeciesId="GLOWGILL",ZoneId="SaltglassReach",Center=V.new(0,-20,-8),HalfExtents=V.new(20,8,20),Position=V.new(0,-20,-8),Seed=3},0)
	local a={UserId=3,Position=V.new(0,-20,-4),WaterType="Saltwater",ZoneId="SaltglassReach",Speed=1,BrightLight=false}
	Rules.Step(e,8,a,function()return a end,{Clear=function()return true end})
	check(e.State=="CRUISE","dim slow approach does not force escape")
	a.BrightLight=true;Rules.Step(e,8.05,a,function()return a end,{Clear=function()return true end})
	check(e.State=="TELL" and e.Telegraph.Kind=="Escape","bright light causes readable defensive reaction")
end
do
	local e=Rules.New({Id="miss",SpeciesId="PEBBLEFIN",ZoneId="SunlitShelf",Center=V.new(0,-10,-10),HalfExtents=V.new(30,8,30),Position=V.new(0,-10,-10),Seed=1},0)
	Rules.OnMiss(e,V.new(0,-10,0),1)
	check(e.ReactionKind=="MissEscape" and e.MissDirection.Z<0 and e.MissUntil>1,"actual miss cues escape without damage")
end
do
 local now=20;local hits={}
 local enc=Encounter.new({Now=function()return now end,WorldId="retaliation",ClearPath=function()return true end,
  Damage=function(uid,gen,amount,reason)table.insert(hits,uid)end})
 enc:AddZone({Id="SunlitShelf",WaterType="Freshwater",Center=V.new(0,-10,0),HalfExtents=V.new(30,8,30)})
 local enemy=enc:Spawn({SpeciesId="DARTFIN",ZoneId="SunlitShelf",Position=V.new(0,-10,0),SizeClass="Standard",Seed=3})
 local one={OwnerUserId=1,Generation=1,Phase="Flight",Pose=C.new(0,-10,-9),WaterType="Freshwater",Velocity=V.zero}
 local two={OwnerUserId=2,Generation=1,Phase="Flight",Pose=C.new(0,-10,3),WaterType="Freshwater",Velocity=V.zero}
 enc:SetActors({one,two})
 check(enc:ApplyControlForActor(1,enemy.Id,5,3,"Bubble",0),"actual control provokes appropriate hostile")
 now+=1.05;enc:Step()
 check(enemy.State=="TELL" and enemy.TargetUserId==1 and #hits==0,"provoked attacker targets actual responsible player, visible warning first")
 one.Pose=C.new(14,-10,-9)
 for i=1,40 do now+=.05;enc:SetActors({one,two});enc:Step() end
 check(#hits==0,"manual dodge avoids actual lunge, no collateral hit")
end
local now=100
local actor={OwnerUserId=1,WorldSessionId="w",VehicleId="v",Generation=1,FrameId="GUPPY-01",Phase="Flight",Pose=C.new(0,-10,0),WaterType="Freshwater",Velocity=V.zero}
local vehicle={};function vehicle:GetState()return actor end;function vehicle:SetCaptureMode(_,_,on)actor.Phase=on and "Capture" or "Flight";return true end
local aq={Award=0};function aq:GetAdmission()return {Generation=5}end;function aq:GetOwnerState()return {Generation=5,ActiveFrame="GUPPY-01",PodCount=0,PodCapacity=3}end
function aq:SecureSpecimen()self.Award+=1;return true,{SpecimenId="one"}end
local enc=Encounter.new({Now=function()return now end,WorldId="interrupt",ClearPath=function()return true end})
enc:AddZone({Id="SunlitShelf",WaterType="Freshwater",Center=V.new(0,-10,0),HalfExtents=V.new(60,8,60)})
local e=enc:Spawn({SpeciesId="PEBBLEFIN",ZoneId="SunlitShelf",Position=V.new(0,-11.25,-10.75),SizeClass="Standard",Seed=5})
local svc=Service.new({Now=function()return now end,Vehicle=vehicle,Encounter=enc,Aquarium=aq,ClearPath=function()return true end,Spawn=function(f)f()end})
local seq=0
local function req(action,extra)
	seq+=1;local p={SessionId=svc:Snapshot(1).SessionId,Sequence=seq,Action=action};for k,v in pairs(extra or {})do p[k]=v end;return svc:Handle(1,p)
end
check(req("Enter",{TargetId=e.Id}) and req("Grab"),"manual preclosure")
check(not svc:OnCreatureHit(1,2,"Burst"),"stale generation cannot interrupt")
check(svc:OnCreatureHit(1,1,"Burst") and svc:Snapshot(1).Reason=="InterruptedByAttack","actual area hit interrupts only preclosure")
now+=1.6;svc:Step({1})
check(req("Grab"),"retry readable after cooldown")
now+=.5;svc:Step({1})
check(e.Claim and e.ClaimStage=="Stabilizing" and svc:OnCreatureHit(1,1,"Burst"),"actual area hit can interrupt unsealed skill")
check(not e.Claim and aq.Award==0 and actor.Phase=="Flight","interrupted reservation released without award")
now+=8.1;svc:Step({1})
check(req("Enter",{TargetId=e.Id}) and req("Grab"),"reacquire after actual cooldown")
now+=.5;svc:Step({1})
local function advance(dt)now+=dt;svc:Step({1})end
check(CompleteChallenge(function()return svc:Snapshot(1)end,req,advance),"win real skill before actual protected retrieve")
check(e.Claim and e.ClaimStage=="Retrieving" and not svc:OnCreatureHit(1,1,"Burst"),"successful close protected during accepted retrieval")
now+=.8;svc:Step({1})
check(aq.Award==1 and e.State=="CAPTURED","actual valid captured reward preserved")
print("V12 species choreography/hold/miss/interrupt checks:",n)
