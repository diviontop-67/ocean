-- Capture-side integration contract for canonical leased Aquarium mass/escrow
-- adapter. Exact mixed-size real target membership, no client kg, no late
-- settled-trip resurrection. Durable economics tested in Aquarium suite.
local R=require("@lune/roblox");local V,C=R.Vector3,R.CFrame
local CaptureRules=require("../src/subcapture/CaptureRules")
local Encounter=require("../src/subcapture/CreatureEncounterService")
local Service=require("../src/subcapture/SubCaptureService")
local CompleteChallenge=require('./helpers/CompleteCaptureChallenge')
local n=0;local function check(x,l)assert(x,l);n+=1 end
local function fixture(frame)
	local now=100;local actor={OwnerUserId=1,WorldSessionId="world",VehicleId="sub",ExpeditionId="sub:trip:1",Generation=1,FrameId=frame,Phase="Flight",Pose=C.new(0,-10,0),WaterType="Freshwater",Velocity=V.zero}
	local vehicle={};function vehicle:GetState()return actor end;function vehicle:SetCaptureMode(_,_,on)actor.Phase=on and "Capture" or "Flight";return true end
	local owner={Generation=9,ActiveFrame=frame,PodCount=frame=="TORTOISE-03" and 6 or 0,PodCapacity=frame=="TORTOISE-03" and 7 or 3,PodMassKg=frame=="TORTOISE-03" and 32 or 0,PodMassCapacityKg=frame=="TORTOISE-03" and 36 or 18}
	local svc;local A={Calls={},Fail=false}
	function A:GetAdmission()return {Generation=9}end;function A:GetOwnerState()return owner end
	local function mass(size,count,hist)
		if hist then local s,m,l=string.match(hist,"^(%d+)/(%d+)/(%d+)$");return tonumber(s)*1.5+tonumber(m)*2+tonumber(l)*2.6 end
		return ({Small=1.5,Standard=2,Large=2.6})[size]*(count or 1)
	end
	function A:CanSecureSpecimen(uid,gen,frameId,species,size,count,hist,expedition)
		check(expedition==actor.ExpeditionId,"actual expedition passed to canonical capacity")
		local kg=mass(size,count,hist)
		if owner.PodMassKg+kg>owner.PodMassCapacityKg then return false,"CargoWeightFull",{UsedKg=owner.PodMassKg,CapacityKg=owner.PodMassCapacityKg,AttemptKg=kg}end
		return true
	end
	function A:SecureSpecimen(uid,gen,receipt,species,size,frameId,count,quality,hist,expedition)
		table.insert(self.Calls,{Receipt=receipt,Histogram=hist,Expedition=expedition,Count=count or 1})
		if actor.Phase=="Crash" then check(svc:CanSettleCrashReceipt(uid,gen,frameId,receipt,expedition),"exact accepted crash receipt barrier") end
		if self.Fail then return false,"SavePending" end
		local kg=mass(size,count,hist);owner.PodMassKg+=kg;owner.PodCount+=1
		return true,{SpecimenId="spec/"..receipt,ReceiptId=receipt,MassGrams=math.round(kg*1000),MassKg=kg}
	end
	local enc=Encounter.new({Now=function()return now end,WorldId="mass-test",ClearPath=function()return true end})
	enc:AddZone({Id="SunlitShelf",WaterType="Freshwater",Center=V.new(0,-10,0),HalfExtents=V.new(60,8,60)})
	local successToasts=0
	svc=Service.new({Now=function()return now end,Vehicle=vehicle,Aquarium=A,Encounter=enc,ClearPath=function()return true end,Spawn=function(f)f()end,
		OnSecured=function()successToasts+=1 end})
	local seq=0
	local function req(action,p)
		seq+=1;local q={Action=action,SessionId=svc:Snapshot(1).SessionId,Sequence=seq}
		for k,val in pairs(p or {})do q[k]=val end
		return svc:Handle(1,q)
	end
	local function step(dt)now+=dt;enc:SetActors({actor});svc:Step({1})end
	local function spawn(size,offset,school)
		return enc:Spawn({SpeciesId="PEBBLEFIN",ZoneId="SunlitShelf",Position=actor.Pose:PointToWorldSpace(CaptureRules.DefaultAim(frame)+offset),SizeClass=size,SchoolId=school,Seed=1})
	end
	return {A=A,Actor=actor,Owner=owner,Svc=svc,Enc=enc,Req=req,Step=step,Spawn=spawn,Toasts=function()return successToasts end}
end
do
	local f=fixture("TORTOISE-03")
	local primary=f.Spawn("Standard",V.zero,"school")
	local nearHeavy=f.Spawn("Large",V.new(1.1,0,0),"school")
	local small=f.Spawn("Small",V.new(-1.3,0,0),"school")
	local other=f.Spawn("Standard",V.new(2.2,0,0),"school")
	check(f.Req("Enter",{TargetId=primary.Id}) and f.Req("Grab"),"actual weighted sweep")
	f.Step(.75)
	check(primary.Claim and small.Claim and not nearHeavy.Claim and not other.Claim,"greedy exact same-school actual sizes skip overweight and keep smaller")
	check(primary.ClaimStage=='Stabilizing'and small.ClaimStage=='Stabilizing'and #f.A.Calls==0,'mixed-size pre-skill reservation is not a seal')
	local won,why=CompleteChallenge(function()return f.Svc:Snapshot(1)end,f.Req,f.Step);check(won,tostring(why));check(#f.A.Calls==0 and primary.ClaimStage=='Retrieving'and small.ClaimStage=='Retrieving','genuine skill begins exact group retrieval')
	f.Step(1.0)
	check(#f.A.Calls==1 and f.A.Calls[1].Histogram=="1/1/0" and f.A.Calls[1].Count==2,"actual histogram preserved in single seal")
	check(f.Owner.PodCount==7 and f.Owner.PodMassKg==35.5,"separate number and kg")
	local result=f.Svc:Snapshot(1).Result
	check(result.MassKg==3.5 and result.MassGrams==3500 and result.SchoolSizes=="1/1/0","actual durable weight result")
end
do
	local f=fixture("GUPPY-01");f.Owner.PodMassKg=17
	local e=f.Spawn("Standard",V.zero)
	check(not f.Req("Enter",{TargetId=e.Id}),"actual kg full despite free slots")
	local v=f.Svc:Snapshot(1)
	check(v.PodMassKg==17 and v.PodMassCapacityKg==18 and v.CapacityDetail.AttemptKg==2,"actual readable weight capacity detail")
	check(not f.Req("Enter",{TargetId=e.Id,MassKg=0}),"client mass spoof rejected")
end
do
	local f=fixture("GUPPY-01");local fish=f.Spawn("Standard",V.zero)
	check(f.Svc:Snapshot(1).SessionId=="sub:trip:1","compact exact voyage session")
	check(f.Req("Enter",{TargetId=fish.Id}) and f.Req("Grab"),"accepted valid voyage catch")
	f.Step(.5);local won,why=CompleteChallenge(function()return f.Svc:Snapshot(1)end,f.Req,f.Step);check(won,tostring(why));check(#f.A.Calls==0,'no pre-retrieval save');f.A.Fail=true;f.Step(.7)
	check(f.Svc:HasPendingCapture(1,"sub:trip:1") and not f.Svc:CrashCargoReady(1,"sub:trip:1"),"quote blocked by unresolved exact sealed receipt")
	f.Actor.Phase="Crash";check(f.Svc:OnCrash(1,1,"sub:trip:1"),"authoritative crash marks pending same voyage")
	check(not f.Svc:MarkCrashResolved(1,"sub:trip:1"),"cannot resolve quote prematurely")
	check(f.Svc:CanSettleCrashReceipt(1,9,"GUPPY-01",f.A.Calls[1].Receipt,"sub:trip:1"),"immutable trusted prior seal authorized")
	check(not f.Svc:CanSettleCrashReceipt(1,9,"GUPPY-01","forged","sub:trip:1"),"no new crash capture authority")
	f.A.Fail=false;f.Step(2.1)
	check(f.Svc:CrashCargoReady(1,"sub:trip:1") and f.Owner.PodCount==1 and fish.State=="CAPTURED","same exact receipt settles into crash voyage before escrow")
	check(f.Toasts()==0,"crash settlement never sends successful catch toast")
	check(f.A.Calls[1].Receipt==f.A.Calls[2].Receipt and f.A.Calls[2].Expedition=="sub:trip:1","immutable receipt/voyage retry")
	check(f.Svc:MarkCrashResolved(1,"sub:trip:1"),"actual escrow decision closes old voyage")
	check(not f.Svc:CanSettleCrashReceipt(1,9,"GUPPY-01",f.A.Calls[1].Receipt,"sub:trip:1"),"resolved escrow cannot resurrect stale receipt")
	f.Actor.Phase="Flight";f.Actor.ExpeditionId="sub:trip:2"
	check(f.Svc:Snapshot(1).SessionId=="sub:trip:2","new exact expedition session")
	check(not f.Svc:Handle(1,{SessionId="sub:trip:1",Sequence=99,Action="Grab"}),"old voyage request rejected")
end
print("V12 capture-side weighted collection and crash escrow contract checks:",n)
