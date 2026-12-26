local R=require("@lune/roblox");local V,C=R.Vector3,R.CFrame
local Catalog=require("../src/subcapture/CreatureCatalog")
local Rules=require("../src/subcapture/CaptureRules")
local Encounter=require("../src/subcapture/CreatureEncounterService")
local Capture=require("../src/subcapture/SubCaptureService")
local Metrics=require("../src/aquarium/GameplayMetrics")
local CompleteChallenge=require("./helpers/CompleteCaptureChallenge")
local n=0;local function check(x,l)assert(x,l);n+=1 end
for _,id in ipairs(Catalog.Order) do
	local s=Catalog.Get(id)
	for _,frame in ipairs({"GUPPY-01","MANTA-02","TORTOISE-03","KRAKEN-04"}) do
		local duration=Rules.WindowSeconds(s,frame)
		check(duration>= (s.Rarity=="Common" and 5 or s.Rarity=="Uncommon" and 7 or 10) and duration<= (s.Rarity=="Common" and 8 or s.Rarity=="Uncommon" and 12 or 18),"species/device visible target duration")
	end
end
check(Rules.WindowSeconds(Catalog.Get("MIREMAW"),"KRAKEN-04")==nil,"boss separate phasing, no ordinary capture timer")
local function fixture()
	local now=100
	local actors,owners={},{}
	for uid=1,2 do actors[uid]={OwnerUserId=uid,WorldSessionId="world",VehicleId="sub"..uid,Generation=1,FrameId="GUPPY-01",ExpeditionId="sub"..uid..":trip:1",Hull=100,Phase="Flight",Pose=C.new(0,-10,0),WaterType="Freshwater",Velocity=V.zero};owners[uid]={Generation=uid,ActiveFrame="GUPPY-01",PodCount=0,PodCapacity=3} end
	local vehicle={ModeChanges=0};function vehicle:GetState(uid)return actors[uid]end
	function vehicle:SetCaptureMode(uid,gen,on) if gen~=actors[uid].Generation then return false end;self.ModeChanges+=1;actors[uid].Phase=on and "Capture" or "Flight";return true end
	local aq={Calls={},Seen={},Fail=false};function aq:GetOwnerState(uid)return owners[uid]end;function aq:GetAdmission(uid)return {Generation=owners[uid].Generation}end
	function aq:SecureSpecimen(uid,gen,receipt,species,size,frame,count,quality)
		table.insert(self.Calls,receipt)
		if self.Fail then return false,"SavePending" end
		if self.Seen[receipt] then return true,self.Seen[receipt] end
		local result={SpecimenId="s/"..receipt,ReceiptId=receipt};self.Seen[receipt]=result;owners[uid].PodCount+=1;return true,result
	end
	local enc=Encounter.new({Now=function()return now end,WorldId="world",ClearPath=function()return true end})
	enc:AddZone({Id="SunlitShelf",WaterType="Freshwater",Center=V.new(0,-10,0),HalfExtents=V.new(60,8,60)})
	local e=enc:Spawn({SpeciesId="PEBBLEFIN",ZoneId="SunlitShelf",Position=V.new(0,-11.25,-10.75),SizeClass="Standard",Seed=1})
	local other=enc:Spawn({SpeciesId="PEBBLEFIN",ZoneId="SunlitShelf",Position=V.new(3,-11.25,-10.75),SizeClass="Standard",Seed=2})
	local metrics={}
	local aggregate=Metrics.new({Now=function()return now end})
	for uid=1,2 do aggregate:Admit(uid,{OwnerUserId=uid,FishIndex={}}, {}) end
	local svc=Capture.new({Now=function()return now end,Vehicle=vehicle,Aquarium=aq,Encounter=enc,ClearPath=function()return true end,Spawn=function(f)f()end,OnCaptureOutcome=function(uid,r)table.insert(metrics,{Uid=uid,R=r});aggregate:CaptureOutcome(uid,r)end})
	local seq={0,0}
	local function req(uid,action,extra)
		seq[uid]+=1
		local p={SessionId=svc:Snapshot(uid).SessionId,Sequence=seq[uid],Action=action}
		for k,val in pairs(extra or {}) do p[k]=val end
		return svc:Handle(uid,p)
	end
	local function advance(dt,motion)
		now+=dt;enc:SetActors({actors[1],actors[2]});if motion then enc:Step() end;svc:Step({1,2})
	end
	local function reconnect(uid)
		svc:RemovePlayer(uid);actors[uid].Generation+=1;actors[uid].VehicleId=actors[uid].VehicleId.."r";actors[uid].ExpeditionId=actors[uid].VehicleId..":trip:1";actors[uid].Phase="Flight";seq[uid]=0
	end
	local function win(uid) return CompleteChallenge(function()return svc:Snapshot(uid)end,function(action,extra)return req(uid,action,extra)end,advance) end
	return {Win=win,Svc=svc,Aq=aq,Vehicle=vehicle,Actors=actors,Owners=owners,E=e,Other=other,Enc=enc,Req=req,Advance=advance,Reconnect=reconnect,Now=function()return now end,Metrics=metrics,Aggregate=aggregate}
end
do
	local f=fixture();check(f.Req(1,"Sonar"),"real sonar does not start timer");f.Advance(2)
	check(f.Svc:Snapshot(1).CaptureDeadline==nil,"no pre-Enter expiry")
	check(f.Req(1,"Enter",{TargetId=f.E.Id}),"actual accepted Enter")
	local view=f.Svc:Snapshot(1);local deadline=view.CaptureDeadline
	check(deadline==f.Now()+8 and view.WindowStartedAt==f.Now() and view.CaptureRemaining==8,"common exact server deadline")
	f.Advance(2);check(f.Req(1,"Cancel") and f.Req(1,"Enter",{TargetId=f.E.Id}),"cancel/re-enter allowed without renewal")
	check(f.Svc:Snapshot(1).CaptureDeadline==deadline,"same immutable deadline")
	f.Advance(1);check(f.Req(1,"Cancel") and f.Req(1,"Enter",{TargetId=f.Other.Id}),"different explicit target independent")
	check(f.Req(1,"Cancel") and f.Req(1,"Enter",{TargetId=f.E.Id}),"return to first target")
	check(f.Svc:Snapshot(1).CaptureDeadline==deadline,"alternating targets cannot reset")
	local stale=f.Svc:Snapshot(1).SessionId;f.Reconnect(1)
	check(f.Req(1,"Enter",{TargetId=f.E.Id}) and f.Svc:Snapshot(1).CaptureDeadline==deadline,"same-server reconnect cannot reset")
	check(not f.Svc:Handle(1,{SessionId=stale,Sequence=100,Action="Grab"}),"stale vehicle request rejected")
	f.Advance(deadline-f.Now())
	view=f.Svc:Snapshot(1)
	check(view.Phase=="MISSED" and view.Reason=="CaptureWindowExpired" and f.Actors[1].Phase=="Flight","exact expiry returns real Flight")
	check(view.CaptureRemaining==0 and f.E.TimeoutFleeUntil>f.Now() and not f.E.Claim,"actual fish flee, no claim")
	local p=f.E.Position
	for _=1,7 do f.Advance(.1,true) end
	check(f.E.Position.Z<p.Z-.15,"actual server fish swims away visibly")
	f.Advance(1)
	local changes=f.Vehicle.ModeChanges
	check(not f.Req(1,"Enter",{TargetId=f.E.Id}) and f.Vehicle.ModeChanges==changes,"personal cooldown rejects without capture-mode churn")
	check(#f.Aq.Calls==0,"timeout cannot grant")
	check(f.Aggregate:Snapshot().Metrics.CaptureAttempt.Count==1 and f.Aggregate:Snapshot().Metrics.CaptureMiss.Count==1,"actual local aggregate captures timeout without coordinates or duplicate")
	f.Advance(deadline+8-f.Now()+.05)
	f.Actors[1].Pose=C.new(f.E.Position-Rules.DefaultAim("GUPPY-01"))
	check(f.Req(1,"Enter",{TargetId=f.E.Id}) and f.Svc:Snapshot(1).CaptureDeadline>deadline+8,"actual cooldown completed, reacquire new window")
end
do
	local f=fixture();check(f.Req(1,"Enter",{TargetId=f.E.Id}),"enter late boundary fixture")
	f.Advance(7.8)
	check(not f.Req(1,"Grab") and not f.Svc:Snapshot(1).CaptureEnabled,"too little time for actual closure")
	f.Advance(.2);check(f.Svc:Snapshot(1).Reason=="CaptureWindowExpired","late grab never extends timer")
end
do
	local f=fixture();check(f.Req(1,"Enter",{TargetId=f.E.Id}),"valid boundary fixture")
	local deadline=f.Svc:Snapshot(1).CaptureDeadline
	f.Advance(8-Rules.Device("GUPPY-01").Deploy)
	check(f.Req(1,"Grab"),"exact last valid closing timestamp")
	f.Advance(Rules.Device("GUPPY-01").Deploy+.06)
	check(f.E.Claim and f.Svc:Snapshot(1).Phase=="CHALLENGE" and f.Svc:Snapshot(1).CaptureDeadline==nil,"valid scheduled contact gets independent skill deadline")
	check(f.Win(1),"skill remains playable after original aim boundary")
	f.Advance(.7)
	check(f.Owners[1].PodCount==1 and f.E.State=="CAPTURED","sealed award may complete after window")
end
do
	local f=fixture();check(f.Req(1,"Enter",{TargetId=f.E.Id}),"first owner window");f.Advance(6)
	check(f.Req(2,"Enter",{TargetId=f.E.Id}),"independent later owner window")
	f.Advance(1.6);check(f.Req(2,"Grab"),"other actual closure")
	f.Advance(.5)
	check(f.Svc:Snapshot(1).Reason=="CaptureWindowExpired" and f.E.Claim and f.E.ClaimOwner==2,"one owner expiry never invalidates another's claim")
	check(f.Win(2),"independent other owner must win actual skill");f.Advance(.8);check(f.Owners[1].PodCount==0 and f.Owners[2].PodCount==1,"one actual durable owner unaffected")
end
do
	local f=fixture();f.Aq.Fail=true
	check(f.Req(1,"Enter",{TargetId=f.E.Id}) and f.Req(1,"Grab"),"pending secure fixture")
	f.Advance(.5);check(f.Win(1),"actual skill before pending");f.Advance(.7)
	check(f.E.Claim and f.Svc:Snapshot(1).Saving,"pending save holds claim")
	f.Actors[1].Phase="Crash";f.Advance(8)
	check(f.E.Claim and not f.E.TimeoutFleeUntil and f.Owners[1].PodCount==0,"crash/expiry cannot erase or reassign pending durable claim")
	f.Aq.Fail=false;f.Advance(2.2)
	check(f.Owners[1].PodCount==1 and f.E.State=="CAPTURED" and f.Aq.Calls[1]==f.Aq.Calls[#f.Aq.Calls],"crash pending retry same receipt and safe pod")
end
print("V12 timed capture window/expiry/reconnect/crash checks:",n)
