-- Actual new v1.2 catalog/rules/services, pure Lune with authoritative dependency
-- fakes. No tests call a legacy rod-fishing function or fake client grant.
local R=require("@lune/roblox")
local V,C=R.Vector3,R.CFrame
local Catalog=require("../src/subcapture/CreatureCatalog")
local Capture=require("../src/subcapture/CaptureRules")
local Rules=require("../src/subcapture/CreatureRules")
local Encounter=require("../src/subcapture/CreatureEncounterService")
local Service=require("../src/subcapture/SubCaptureService")
local CompleteChallenge=require("./helpers/CompleteCaptureChallenge")
local n=0
local function check(v,label)
	assert(v,label);n+=1
end
local function near(a,b,e) return math.abs(a-b)<(e or 1e-5) end
local function v(x,y,z) return V.new(x,y,z) end
for _,id in ipairs(Catalog.Order) do
	local s=Catalog.Get(id)
	check(s and s.Sell>0 and s.Attraction>0 and s.Guard>0,id)
	check(Catalog.InZone(id,s.Zones[1],s.WaterType),"correct habitat")
	check(not Catalog.InZone(id,s.Zones[1],"Brackish"),"reject wrong salinity")
end
check(#Catalog.Order==6 and Catalog.Get("MIREMAW").Boss,"six + one boss")
check(Catalog.Get("PEBBLEFIN").Sell==53 and Catalog.Get("GLOWGILL").Attraction==22,"exact GDD")
for _,frame in ipairs({"GUPPY-01","MANTA-02","TORTOISE-03","KRAKEN-04"}) do
	local d=Capture.Device(frame)
	check(Capture.ValidateAim(frame,Capture.DefaultAim(frame)),"default aim")
	check(not Capture.ValidateAim(frame,v(0,0,d.Reach)),"no rear grab")
	check(not Capture.ValidateAim(frame,v(0,0,-d.Reach-.1)),"reach bounded")
	check(not Capture.ValidateAim(frame,v(99,0,-d.MinForward)),"cone bounded")
	check(not Capture.ValidateAim(frame,v(0/0,0,-10)),"NaN rejected")
	for i=0,36 do
		local pose=C.new(30,-18,14)*C.Angles(i*.34,i*.2,i*.47)
		local aim=Capture.DefaultAim(frame)
		local vol=Capture.ToWorld(pose,aim,d)
		local yes,q=Capture.InVolume(vol,vol.Center)
		check(yes and near(q,0) and Capture.Quality(q)=="Perfect","center rotation invariant")
		local inside=vol.Pose:PointToWorldSpace(v(d.Radius.X*.98,0,0))
		local hit,score=Capture.InVolume(vol,inside)
		check(hit and Capture.Quality(score)=="Secure","edge secure")
		check(not Capture.InVolume(vol,vol.Pose:PointToWorldSpace(v(d.Radius.X*1.03,0,0))),"outside misses")
	end
end
local function enemy(id,now)
	return Rules.New({Id="new"..id,SpeciesId=id,ZoneId=Catalog.Get(id).Zones[1],
		Center=v(0,-12,0),HalfExtents=v(30,8,30),Position=v(0,-12,-10),Seed=3},now or 0)
end
do
	local e=enemy("DARTFIN")
	check(not Capture.Eligible(Catalog.Get(e.SpeciesId),e,0,"GUPPY-01"),"active hostile not exposed")
	local ok,r=Rules.ApplyControl(e,1,1,100)
	check(ok and r=="Flinch" and e.State=="CRUISE" and e.Guard>0,"stagger alone no full expose")
	check(not Rules.ApplyControl(e,1.2,100,100),"stagger resistance")
	ok,r=Rules.ApplyControl(e,2,100,100)
	check(ok and r=="Exposed" and e.State=="STUNNED" and e.Guard==0,"zero guard exposes but does not own")
	check(Capture.Eligible(Catalog.Get(e.SpeciesId),e,2.1,"GUPPY-01"),"exposed manually catchable")
	check(not Rules.ApplyControl(e,2.2,100,100),"cannot extend stun")
	Rules.Step(e,5,nil,nil,{})
	check(e.State=="RECOVERY" and e.Guard>0 and e.ResistanceUntil>5,"recovers without dying")
	check(not Rules.ApplyControl(e,5.1,100,100),"post-stun resistance")
	check(Rules.Claim(e,"one") and not Rules.Claim(e,"two"),"exclusive claim")
	check(not Rules.Release(e,"two",6) and Rules.Release(e,"one",6),"foreign release fails")
	check(Rules.Claim(e,"three") and Rules.Secure(e,"three",7),"actual secure")
	check(not Rules.ApplyControl(e,8,9,9),"captured cannot reengage")
	local failed=enemy("DARTFIN")
	check(Rules.ApplyControl(failed,1,100,100) and failed.Guard==0,"genuine exposed hostile")
	check(Rules.Claim(failed,"skill",1,1,nil,"Stabilizing","ship","trip","GUPPY-01") and Rules.Release(failed,"skill",7),"failed hostile stabilization released")
	check(failed.Guard==math.ceil(Catalog.Get("DARTFIN").Guard*.52) and failed.ResistanceUntil>=9.1 and failed.State=="RECOVERY","release restores normal defensive recovery rather than permanent zero Guard")
end
do
	for _,name in ipairs({"DARTFIN","BRISTLEBACK","NEEDLEFIN","ANCHORJAW","GLOWGILL"}) do
		local e=enemy(name)
		local s=Catalog.Get(name)
		local a={UserId=1,Position=v(0,-12,-6),ZoneId=e.ZoneId,WaterType=e.WaterType,BrightLight=true,Speed=5}
		local damage=0
		local cb={Clear=function() return true end,Damage=function() damage+=1 end}
		Rules.Step(e,8,a,function() return a end,cb)
		check(e.State=="TELL" and e.Telegraph.Kind==s.Behavior,"visible tell "..name)
		for j=1,100 do Rules.Step(e,8+j*.05,a,function() return a end,cb) end
		check(damage<=1 and (name~="GLOWGILL" or damage==0),"non-chain, non-damaging escape")
	end
end
local function fixture()
	local now=100
	local snapshots,owners={},{}
	for i=1,2 do
		snapshots[i]={OwnerUserId=i,WorldSessionId="server",Generation=1,VehicleId="sub"..i,
			FrameId="GUPPY-01",ExpeditionId="sub"..i..":trip:1",Hull=100,Phase="Flight",Pose=C.new(0,-10,0),WaterType="Freshwater",Velocity=v(0,0,0)}
		owners[i]={ActiveFrame="GUPPY-01",Generation=i+12,PodCount=0,PodCapacity=3}
	end
	local vehicle={}
	function vehicle:GetState(uid) return snapshots[uid] end
	function vehicle:SetCaptureMode(uid,generation,on)
		if snapshots[uid].Generation~=generation then return false end
		snapshots[uid].Phase=on and "Capture" or "Flight";return true
	end
	local aquarium={calls={},seen={},Fail=nil}
	function aquarium:GetAdmission(uid) return {Generation=owners[uid].Generation} end
	function aquarium:GetOwnerState(uid) return owners[uid] end
	function aquarium:SecureSpecimen(uid,generation,receiptId,species,size,frame,count,quality)
		table.insert(self.calls,{uid=uid,id=receiptId,species=species,quality=quality,count=count})
		if self.Fail then return false,self.Fail end
		if self.seen[receiptId] then return true,self.seen[receiptId] end
		local record={SpecimenId="pod/"..receiptId,ReceiptId=receiptId}
		self.seen[receiptId]=record;owners[uid].PodCount+=1
		return true,record
	end
	local clear=true
	local enc=Encounter.new({Now=function() return now end,ClearPath=function() return clear end,WorldId="server"})
	enc:AddZone({Id="SunlitShelf",WaterType="Freshwater",Center=v(0,-10,0),HalfExtents=v(60,8,60)})
	local outcomes={}
	local s=Service.new({Now=function() return now end,OnCaptureOutcome=function(_,r)table.insert(outcomes,r)end,ClearPath=function() return clear end,
		Vehicle=vehicle,Aquarium=aquarium,Encounter=enc,Spawn=function(f) f() end})
	local target=enc:Spawn({SpeciesId="PEBBLEFIN",ZoneId="SunlitShelf",Position=v(0,-11.25,-10.75),SizeClass="Standard",Seed=10})
	local seq={0,0}
	local function request(uid,action,extra)
		seq[uid]+=1
		local p={SessionId=s:Snapshot(uid).SessionId,Sequence=seq[uid],Action=action}
		for k,val in pairs(extra or {}) do p[k]=val end
		return s:Handle(uid,p)
	end
	local function advance(dt)
		now+=dt;s:Step({1,2})
	end
	local function win(uid) return CompleteChallenge(function()return s:Snapshot(uid)end,function(action,extra)return request(uid,action,extra)end,advance) end
	return {win=win,service=s,enc=enc,target=target,aquarium=aquarium,owners=owners,actors=snapshots,request=request,advance=advance,
		setClear=function(x) clear=x end,outcomes=outcomes}
end
do
	local f=fixture()
	check(f.request(1,"Sonar"),"accepted sonar")
	check(#f.service:Snapshot(1).Sonar>0,"approximate clue")
	check(not f.request(1,"Sonar"),"sonar cooldown")
	check(f.request(1,"Enter",{TargetId=f.target.Id}),"enter real target")
	check(f.service:Snapshot(1).Phase=="AIM","aim state")
	check(not f.request(1,"Aim",{Aim=v(0,0,-50)}),"reject spoofed reach")
	check(f.request(1,"Grab"),"manual deploy")
	check(#f.aquarium.calls==0,"no award at press")
	check(#f.outcomes==1 and f.outcomes[1].Outcome=="Attempt","aggregate actual accepted attempt only")
	f.advance(.49)
	check(f.service:Snapshot(1).Phase=="CHALLENGE" and f.target.Claim and f.target.ClaimStage=="Stabilizing" and not f.target.ClaimAt and not f.target.ClaimEndsAt,"actual contact only reserves")
	check(#f.aquarium.calls==0 and not f.service:Snapshot(1).Result,"no sealed pod before skill/retrieval")
	check(f.win(1),"actual skill success via normalized hold/release inputs")
	check(f.service:Snapshot(1).Phase=="RETRIEVING" and f.target.ClaimStage=="Retrieving" and f.target.ClaimAt and f.target.ClaimEndsAt,"only real skill win starts transfer")
	f.service:_commit(1,f.service.Sessions[1])
	check(#f.aquarium.calls==0 and not f.service.Pending[1],"even server commit cannot bypass actual retrieval deadline")
	f.advance(.66)
	check(f.service:Snapshot(1).Result.Outcome=="Secured" and f.owners[1].PodCount==1,"committed actual pod")
	check(f.target.State=="CAPTURED" and #f.aquarium.calls==1,"target cannot be reused")
	check(#f.outcomes==2 and f.outcomes[2].Outcome=="Success" and f.outcomes[2].AttemptId==f.outcomes[1].AttemptId,"aggregate actual durable success and immutable dedupe")
end
do
	local f=fixture()
	check(f.request(1,"Enter",{TargetId=f.target.Id}) and f.request(1,"Grab"),"deploy")
	f.target.Position=v(5,-10,-10.75)
	f.advance(.5)
	check(f.service:Snapshot(1).Reason=="MissedVolume" and #f.aquarium.calls==0 and not f.target.Claim,"closure moving target miss")
	check(#f.outcomes==2 and f.outcomes[2].Outcome=="Miss","aggregate real miss only")
	f.target.Position=v(0,-11.25,-10.75)
	local early,why=f.request(1,"Enter",{TargetId=f.target.Id})
	check(not early and why=="Retracting","device retracting after missed volume")
	f.request(1,"Cancel")
	local retry,reason=f.request(1,"Enter",{TargetId=f.target.Id})
	check(not retry and reason=="Retracting","cancel must preserve device reset")
end
do
	local f=fixture()
	check(f.request(1,"Enter",{TargetId=f.target.Id}) and f.request(1,"Grab"),"deploy before obstruction")
	f.setClear(false);f.advance(.5)
	check(f.service:Snapshot(1).Reason=="Obstructed","closure LOS recheck")
end
do
	local f=fixture()
	check(f.request(1,"Enter",{TargetId=f.target.Id}) and f.request(1,"Grab"),"first deploy")
	check(f.request(2,"Enter",{TargetId=f.target.Id}) and f.request(2,"Grab"),"second deploy")
	f.advance(.5);check(f.win(f.target.ClaimOwner),"exclusive owner must win skill");f.advance(.7)
	check(f.owners[1].PodCount+f.owners[2].PodCount==1 and #f.aquarium.calls==1,"one immutable target, one owner")
end
do
	local f=fixture()
	f.aquarium.Fail="SavePending"
	check(f.request(1,"Enter",{TargetId=f.target.Id}) and f.request(1,"Grab"),"enter for pending save")
	f.advance(.5);check(f.win(1),"actual pending fixture requires skill");f.advance(.7)
	check(f.service:Snapshot(1).Saving and f.target.Claim and not f.service:Snapshot(1).Result,"pending not falsely successful")
	check(not f.request(2,"Enter",{TargetId=f.target.Id}),"exclusive pending save claim")
	f.aquarium.Fail=nil;f.advance(2.01)
	check(#f.aquarium.calls==2 and f.aquarium.calls[1].id==f.aquarium.calls[2].id,"same receipt retried")
	check(f.owners[1].PodCount==1 and f.target.State=="CAPTURED","pending eventually safely acknowledged")
end
do
	local f=fixture();f.owners[1].PodCount=3
	check(not f.request(1,"Enter",{TargetId=f.target.Id}),"pod full")
	check(not f.service:Handle(2,{SessionId="stale",Sequence=1,Action="Enter",TargetId=f.target.Id}),"stale session")
	check(not f.service:Handle(2,{SessionId=f.service:Snapshot(2).SessionId,Sequence=1,Action="Grant",SpecimenId="fake"}),"no grant action")
end
do
	local f=fixture()
	check(f.request(1,"Enter",{TargetId=f.target.Id}) and f.request(1,"Grab"),"deploy for cancel")
	f.advance(.5)
	check(f.target.Claim and f.request(1,"Cancel") and not f.target.Claim,"cancel before sealed releases")
	f.advance(1)
	check(#f.aquarium.calls==0,"no cancelled award")
end
do
 local f=fixture();check(f.request(1,"Enter",{TargetId=f.target.Id}) and f.request(1,"Grab"),"skill schema fixture");f.advance(.5)
 local view=f.service:Snapshot(1);local id=view.Challenge.Id
 check(view.Target.ClaimStage=="Stabilizing" and view.Target.ClaimVehicleId==f.actors[1].VehicleId and view.Target.ClaimAt==nil and view.Target.ClaimEndsAt==nil,"observer provisional claim exact identity and no fake transfer")
 check(f.service:IsChallengeActive(1,1,f.actors[1].ExpeditionId) and not f.service:IsChallengeActive(1,2,f.actors[1].ExpeditionId) and not f.service:IsChallengeActive(1,1,"wrong-trip"),"trusted ability lock uses exact generation")
 check(not Rules.Secure(f.target,f.target.Claim,view.ServerTime),"provisional claim cannot be directly secured")
 check(not f.request(1,"ChallengeHold",{ChallengeId=id,Held=true,Progress01=1}),"no client score")
 check(not f.request(1,"ChallengeHold",{ChallengeId=id,Held=1}),"strict boolean hold")
 check(not f.request(1,"ChallengeHold",{ChallengeId="old",Held=true}),"wrong challenge rejected")
 check(not f.request(1,"Sonar") and not f.request(1,"Grab") and not f.request(1,"Aim",{Aim=v(0,0,-10)}) and not f.request(1,"Control",{TargetId=f.target.Id,Slot=1,Intent="Tap"}),"active challenge cannot be bypassed by other actions")
 check(not f.request(2,"Enter",{TargetId=f.target.Id}),"exclusive provisional claim")
 f.service:_commit(1,f.service.Sessions[1]);check(#f.aquarium.calls==0 and not f.service.Pending[1],"even trusted premature commit guard")
 check(f.request(1,"ChallengeHold",{ChallengeId=id,Held=true}),"actual hold accepted")
 f.advance(.5);check(not f.service:Snapshot(1).Challenge.Held,"missed heartbeat expires")
 for _=1,80 do f.advance(.125) end
 check(#f.aquarium.calls==0 and not f.target.Claim and f.actors[1].Phase=="Flight" and not f.service:IsChallengeActive(1,1,f.actors[1].ExpeditionId),"idle/held lease timeout never awards, mode cleared")
 local w=f.enc:WindowStatus(1,f.target);check(w.CooldownUntil>f.service:Snapshot(1).ServerTime and f.target.TimeoutFleeUntil~=nil,"actual skill failure natural flee and cooldown")
 check(not f.request(1,"Enter",{TargetId=f.target.Id}),"same owner cannot immediately restart skill")
 check(f.request(2,"Enter",{TargetId=f.target.Id}),"other owner has independent window")
end
do
 local f=fixture();check(f.request(1,"Enter",{TargetId=f.target.Id}) and f.request(1,"Grab"),"skill obstruction fixture");f.advance(.5)
 f.setClear(false);f.advance(.1)
 check(f.service:Snapshot(1).Reason=="Obstructed" and not f.target.Claim and #f.aquarium.calls==0,"actual cover interrupts reservation")
end
do
 local f=fixture();check(f.request(1,"Enter",{TargetId=f.target.Id}) and f.request(1,"Grab"),"final geometry fixture");f.advance(.5)
 f.actors[1].Pose=f.actors[1].Pose*C.new(3,0,0)
 local ok,why=f.win(1);check(not ok and why=="MissedVolume" and not f.target.Claim and #f.aquarium.calls==0,"real skill alone cannot capture outside true final volume")
end
do
 local f=fixture();check(f.request(1,"Enter",{TargetId=f.target.Id}) and f.request(1,"Grab"),"capacity revalidation fixture");f.advance(.5)
 f.owners[1].PodCount=3
 local ok,why=f.win(1);check(not ok and why=="PodsFull" and not f.target.Claim and #f.aquarium.calls==0,"capacity revalidated after skill, no phantom pod")
end
do
 local f=fixture();check(f.request(1,"Enter",{TargetId=f.target.Id}) and f.request(1,"Grab"),"exit after skill fixture");f.advance(.5);check(f.win(1),"real win before retrieve")
 f.actors[1].Phase="Flight";f.advance(2)
 check(not f.target.Claim and #f.aquarium.calls==0 and not f.service.Pending[1],"phase exit before actual retrieval invalidates unsealed claim")
end
print("SubCapture checks passed: "..n)
