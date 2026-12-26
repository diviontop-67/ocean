local R=require("@lune/roblox");local V,C=R.Vector3,R.CFrame
local Catalog=require("../src/subcapture/CreatureCatalog")
local Rules=require("../src/subcapture/CaptureRules")
local Encounter=require("../src/subcapture/CreatureEncounterService")
local Service=require("../src/subcapture/SubCaptureService")
local Motion=require("../src/subcapture/CreatureMotion")
local FX=require("../src/subcapture/CreatureVfxTiming")
local CompleteChallenge=require("./helpers/CompleteCaptureChallenge")
local n=0;local function check(x,l)assert(x,l);n+=1 end
check(#Catalog.TemplateKeys()==21,"exact six plus boss three LOD keys")
local function fixture(frame,water,zone,ability)
	local now=100;local d=Rules.Device(frame)
	local actor={OwnerUserId=1,WorldSessionId="device-test",VehicleId="sub",ExpeditionId="sub:trip:1",Generation=1,Hull=100,FrameId=frame,Phase="Flight",Pose=C.new(0,-10,0),WaterType=water,RegionId=water=="Freshwater" and "StormglassBasin" or "SaltglassReach",Velocity=V.zero,ActiveAbility=ability,AbilityEndsAt=200}
	local v={Consumed=0};function v:GetState()return actor end
	function v:SetCaptureMode(_,_,on)actor.Phase=on and "Capture" or "Flight";return true end
	function v:GetPlotGeneration()return 5 end
	function v:ConsumeAbility(_,_,which)
		if actor.ActiveAbility~=which or actor.Phase~="Capture" then return false end
		actor.ActiveAbility=nil;v.Consumed+=1;return true
	end
	local aq={Awards={}}
	function aq:GetAdmission()return {Generation=5}end
	function aq:GetOwnerState()return {Generation=5,ActiveFrame=frame,PodCount=#self.Awards,PodCapacity=d.Capacity}end
	function aq:GetFrameTuning()return {RoleScale=1.26}end
	function aq:SecureSpecimen(uid,gen,receipt,species,size,fd,count,quality)table.insert(self.Awards,{Id=receipt,Species=species,Count=count or 1,Quality=quality});return true,{SpecimenId="pod/"..receipt,ReceiptId=receipt}end
	local event=nil
	local enc=Encounter.new({Now=function()return now end,WorldId="device-test",ClearPath=function()return true end,Environment=function()return event end})
	enc:AddZone({Id=zone,WaterType=water,Center=V.new(0,-10,0),HalfExtents=V.new(100,8,100)})
	local service=Service.new({Now=function()return now end,Vehicle=v,Encounter=enc,Aquarium=aq,ClearPath=function()return true end,Spawn=function(f)f()end})
	local seq=0
	local function req(action,extra)
		seq+=1;local p={Action=action,SessionId=service:Snapshot(1).SessionId,Sequence=seq}
		for k,val in pairs(extra or {}) do p[k]=val end
		return service:Handle(1,p)
	end
	local function step(dt)now+=dt;enc:SetActors({actor});service:Step({1})end
	local function spawn(species,offset,school)
		return enc:Spawn({SpeciesId=species,ZoneId=zone,Position=actor.Pose:PointToWorldSpace(Rules.DefaultAim(frame)+offset),SizeClass="Standard",SchoolId=school,Seed=32})
	end
	local function win() return CompleteChallenge(function()return service:Snapshot(1)end,req,step) end
	return {Win=win,Actor=actor,Vehicle=v,Aq=aq,Enc=enc,Service=service,Req=req,Step=step,Spawn=spawn,Now=function()return now end,Event=function(e)event=e end}
end
do
	local f=fixture("MANTA-02","Saltwater","SaltglassReach","FlashSnap")
	local e=f.Spawn("GLOWGILL",V.zero)
	check(f.Req("Enter",{TargetId=e.Id}),"Manta enter actual salt target")
	check(f.Vehicle.Consumed==0,"aim doesn't consume one-use ability")
	check(f.Service:Snapshot(1).MantaTiming.WindowLikely==true,"predictive Manta timing guide from actual closure")
	check(f.Req("Grab"),"deliberate snap")
	check(f.Vehicle.Consumed==1,"only valid deploy consumes")
	local view=f.Service:Snapshot(1)
	check(view.Phase=="DEPLOY" and view.PhaseEndsAt-f.Now()<.16,"Manta role+flash actual shorter closure")
	f.Step(.18);check(f.Service:Snapshot(1).Phase=="CHALLENGE","actual snap contact reserves")
	check(f.Win(),"Manta ordinary fish skill required")
	f.Step(.7);check(#f.Aq.Awards==1 and e.State=="CAPTURED","one living specimen")
end
do
	local f=fixture("TORTOISE-03","Freshwater","SunlitShelf","WideSweep")
	local main=f.Spawn("PEBBLEFIN",V.zero,"school-a")
	local n1=f.Spawn("PEBBLEFIN",V.new(1.8,0,0),"school-a")
	local n2=f.Spawn("PEBBLEFIN",V.new(-3.9,0,0),"school-a")
	local outside=f.Spawn("PEBBLEFIN",V.new(6.2,0,0),"school-a")
	local different=f.Spawn("PEBBLEFIN",V.new(.5,0,0),"school-b")
	check(f.Req("Enter",{TargetId=main.Id}),"Tortoise enter explicit school")
	local before=f.Service:Snapshot(1).Volume
	check(before.Radius.X>Rules.Device("TORTOISE-03").Radius.X,"exact visible role+WideSweep volume")
	check(f.Req("Grab") and f.Vehicle.Consumed==1,"accepted wide sweep consumes")
	local active=f.Service:Snapshot(1).Volume
	check(math.abs(before.Radius.X-active.Radius.X)<1e-5,"visible volume equals frozen closure volume")
	f.Step(.75);check(main.Claim and n1.Claim and n2.Claim and not outside.Claim and not different.Claim,"only actual same-school members inside closure")
	check(main.ClaimStage=="Stabilizing" and n1.ClaimStage=="Stabilizing" and n2.ClaimStage=="Stabilizing","one real school challenge for exact members")
	check(f.Win(),"Tortoise school skill required");f.Step(1.0)
	check(#f.Aq.Awards==1 and f.Aq.Awards[1].Count==3,"school counted as one immutable pod token")
	check(outside.State~="CAPTURED" and different.State~="CAPTURED","no phantom group award")
end
do
	local f=fixture("KRAKEN-04","Freshwater","SunlitShelf")
	local e=f.Spawn("PEBBLEFIN",V.zero)
	check(f.Req("Enter",{TargetId=e.Id}) and f.Req("Grab"),"ordinary Kraken containment")
	f.Step(.6);check(f.Win(),"ordinary Kraken skill required");f.Step(1.2)
	check(#f.Aq.Awards==1 and f.Aq.Awards[1].Species=="PEBBLEFIN","ordinary Kraken pod independent boss")
end
-- Mandatory skill on the exact ordinary roster, including a passive school
-- fish, the elusive Glowgill, and every defensive species after real exposure.
for _,id in ipairs(Catalog.Order) do
	local def=Catalog.Get(id);local frame=def.WaterType=="Saltwater" and "MANTA-02" or "GUPPY-01"
	if not def.Passive then
		local f=fixture(frame,def.WaterType,def.Zones[1]);local e=f.Spawn(id,V.zero)
		check(f.Req("Enter",{TargetId=e.Id}) and not f.Service:Snapshot(1).CaptureEnabled,"hostile must expose or recover before eligible")
		check(f.Req("Grab"),"deliberate early attempt possible")
		f.Step(.8);check(f.Service:Snapshot(1).Phase=="MISSED" and #f.Aq.Awards==0 and not e.Claim,"unexposed hostile cannot skip skill prerequisite")
	end
	local f=fixture(frame,def.WaterType,def.Zones[1]);local e=f.Spawn(id,V.zero)
	if not def.Passive then check(f.Enc:ApplyControl(e.Id,def.Guard,def.StaggerThreshold) and e.State=="STUNNED","real defensive state exposed") end
	check(f.Req("Enter",{TargetId=e.Id}) and f.Req("Grab"),"actual six-species contact "..id)
	f.Step(.8)
	local snap=f.Service:Snapshot(1)
	check(snap.Phase=="CHALLENGE" and snap.Challenge and e.ClaimStage=="Stabilizing" and #f.Aq.Awards==0,"every ordinary fish requires actual skill "..id)
	check(f.Win(),"actual skill solved "..id)
	check(e.ClaimStage=="Retrieving" and #f.Aq.Awards==0,"accepted skill still not durable "..id)
	f.Step(1.3)
	check(#f.Aq.Awards==1 and f.Aq.Awards[1].Species==id and e.State=="CAPTURED","actual authoritative reward "..id)
end
do
	local f=fixture("GUPPY-01","Freshwater","SunlitShelf")
	f.Spawn("PEBBLEFIN",V.new(0,0,-4))
	f.Event({Kind="Stormfront",Phase="Active",StartsAt=90,EndsAt=200,RegionId="StormglassBasin",WaterType="Freshwater",Center=V.new(0,-10,0),Radius=50,DepthMin=-25,DepthMax=-3})
	check(f.Enc:EventAt(f.Actor.Pose.Position,"Freshwater","StormglassBasin")=="Stormfront","exact active event scope")
	check(f.Enc:EventAt(V.new(51,-10,0),"Freshwater","StormglassBasin")==nil,"outside event radius")
	check(f.Enc:EventAt(V.new(0,-30,0),"Freshwater","StormglassBasin")==nil,"outside depth")
	check(f.Enc:EventAt(V.new(0,-10,0),"Saltwater","SaltglassReach")==nil,"different water/region")
	check(f.Req("Sonar"),"actual storm sonar")
	local storm=f.Service:Snapshot(1).Sonar
	check(#storm==1 and storm[1].Distance%16==0,"storm coarsens clue only")
	check(storm[1].Threat=="Calm" and storm[1].SizeHint and f.Service:Snapshot(1).SonarOrigin==f.Actor.Pose.Position,"actual anonymous sonar clue origin, threat and size")
	f.Step(5.1);f.Event(nil);check(f.Req("Sonar"),"clear sonar ready")
	check(#f.Service:Snapshot(1).Sonar==#storm,"same real fish roster unaffected")
end
for _,id in ipairs({"PEBBLEFIN","DARTFIN","BRISTLEBACK","NEEDLEFIN","ANCHORJAW","GLOWGILL","MIREMAW"}) do
	local p=Motion.Profiles[id]
	check(p and p.Hz>0,"unique motion profile")
	local maxCruise,maxStun,maxReduced=0,0,0
	for i=1,100 do
		local t=i*.07
		maxCruise=math.max(maxCruise,math.abs(Motion.Angle(id,"Tail",2,1,t,0,"CRUISE",1,false,false)))
		maxStun=math.max(maxStun,math.abs(Motion.Angle(id,"Tail",2,1,t,0,"STUNNED",1,false,false)))
		maxReduced=math.max(maxReduced,math.abs(Motion.Angle(id,"Tail",2,1,t,0,"CRUISE",1,true,false)))
	end
	check(maxCruise>maxStun*3 and maxCruise>maxReduced and maxCruise<math.rad(43),"actual bounded state/reduced motion")
	local a=Motion.Angle(id,"Tail",2,1,.315,0,"CRUISE",1,false,false)
	local b=Motion.Angle(id,"Tail",2,1,.315+1/p.Hz,0,"CRUISE",1,false,false)
	check(math.abs(a-b)<1e-5,"deterministic loop seam")
end
for _,k in ipairs({"Bubble","Sonic","PaddedTether","Arc"}) do
	local a=FX.Sample(k,"Impact",.1,false)
	local b=FX.Sample(k,"Impact",.9,false)
	local reduced=FX.Sample(k,"Impact",.1,true)
	check(a.Opacity>b.Opacity and a.Radius<b.Radius and reduced.Radius<a.Radius and reduced.Glints<a.Glints,"control cue decay/accessibility")
end
do
	local d=Rules.Device("GUPPY-01");local v=Rules.ToWorld(C.new(),Rules.DefaultAim("GUPPY-01"),d)
	local outside=v.Pose:PointToWorldSpace(V.new(d.Radius.X*1.08,0,0))
	check(FX.GuidanceScale(false)==1 and FX.GuidanceScale(true)==1.12,"optional local guidance scale")
	check(not Rules.InVolume(v,outside),"inside dashed guide but outside true server hit volume still misses")
	check(Rules.ValidateAim("GUPPY-01",V.new(0,-1.25,-13.94)),"actual authored reach valid independent of guide")
end
print("V12 device, school, event and presentation timing checks: "..n)
