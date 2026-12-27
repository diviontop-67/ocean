-- Real v1.2 submarine session, actual world config, creature registry and
-- leased aquarium/profile persistence. Only native assembly/world adapter and
-- durable backend are deterministic test doubles; no live Studio claim.
local rb=require("@lune/roblox")
Vector3,CFrame=rb.Vector3,rb.CFrame
local Vehicle=require("../src/submarine/SubmarineSessionService")
local World=require("../src/overhaul_world/WorldConfig")
local Adapter=require("../src/submarine/SubmarineWorldAdapter")
local spatial=setmetatable({WorldConfig=World,Workspace={Blockcast=function()return nil end,GetPartBoundsInBox=function()return {}end},Raycast={},Overlap={},Stats={Sweeps=0,OverlapChecks=0,Blocked=0}},Adapter)
local Catalog=require("../src/subcapture/CreatureCatalog")
local Encounter=require("../src/subcapture/CreatureEncounterService")
local Capture=require("../src/subcapture/SubCaptureService")
local CaptureRules=require("../src/subcapture/CaptureRules")
local CompleteChallenge=require("./helpers/CompleteCaptureChallenge")
local Aquarium=require("../src/aquarium/AquariumService")
local ProfileStore=require("../src/aquarium/ProfileStore")
local Profile=require("../src/aquarium/AquariumProfile")
local n=0;local function check(x,l)assert(x,l);n+=1 end
local now=1000
local token=0
local db={Rows={},FailAfter=false}
function db:GetAsync(k)return Profile.Copy(self.Rows[k])end
function db:UpdateAsync(k,f)local r=f(Profile.Copy(self.Rows[k]));if r then self.Rows[k]=Profile.Copy(r)end;if self.FailAfter then self.FailAfter=false;error("induced response lost after durable write")end;return Profile.Copy(r)end
local store=ProfileStore.new({Backend=db,StoreName=ProfileStore.StoreName,Clock=function()return math.floor(now)end,Token=function()token+=1;return "lease-"..token end,LegacyReader=function()return true,{Version=1,Status="Complete"}end})
local vehicle,capture,aquarium
local deathProof={}
local securedNotices=0
aquarium=Aquarium.new({Store=store,Clock=function()return math.floor(now)end,Capacity=6,
	AuthorizeOwner=function(uid,action,payload)
		if action=="ResolveCrash" then local a=vehicle:GetState(uid);return a and a.Phase=="Docked" and a.CrashRecoveryId==payload.EscrowId end
		return true
	end,
	IsDocked=function(uid,g)local s=vehicle and vehicle:GetState(uid);return s and vehicle:GetPlotGeneration(uid,s.Generation)==g and vehicle:IsDocked(uid,s.Generation)end,
	CanCapture=function(uid,g,frame,exp)local s=vehicle and vehicle:GetState(uid);return s and s.FrameId==frame and s.ExpeditionId==exp and vehicle:GetPlotGeneration(uid,s.Generation)==g and vehicle:CanCapture(uid,s.Generation)end,
	VerifyExpedition=function(uid,g,exp)
		local s=vehicle and vehicle:GetState(uid);local d=deathProof[uid]
		return s and vehicle:GetPlotGeneration(uid,s.Generation)==g and s.ExpeditionId==exp or d and d.PlotGeneration==g and d.ExpeditionId==exp
	end,
	VerifyCrash=function(uid,g,exp,receipt)
		local d=deathProof[uid];return d and d.PlotGeneration==g and d.ExpeditionId==exp and d.ReceiptId==receipt
	end,
	CanSettleCrashReceipt=function(...)return capture and capture:CanSettleCrashReceipt(...)end,
	CanSettleRetrievedReceipt=function(...)return capture and capture:CanSettleRetrievedReceipt(...)end,
	VerifyGearUse=function(...)return capture and capture:VerifyAcceptedGearUse(...)end})
local function vec(x)return typeof(x)=="Vector3" and x or Vector3.new(x.X,x.Y,x.Z)end
local docks={}
-- Mirrors the production bootstrap's sequencing: do not start an escrow
-- transaction until the exact authoritative pre-death pending receipt resolves.
-- No actual Roblox/DataStore services or real currency are contacted.
local function settleDeath(uid)
	local d=deathProof[uid]
	if not d then return end
	if not d.Result and capture:CrashCargoReady(uid,d.ExpeditionId) then
		local ok,receipt=aquarium:PrepareCrashCargo(uid,d.PlotGeneration,d.ReceiptId,d.ExpeditionId)
		if ok then d.Result=receipt;assert(capture:MarkCrashResolved(uid,d.ExpeditionId)) end
	end
	if d.Result and d.DockReceipt and not d.GateAttached then
		local owner=aquarium:GetOwnerState(uid)
		if owner.CrashRecovery then assert(vehicle:MarkCrashRecovery(uid,d.Generation,d.DockReceipt,owner.CrashRecovery.EscrowId))
		else assert(vehicle:CompleteDockTransaction(uid,d.Generation,d.DockReceipt,true)) end
		d.GateAttached=true
	end
end
vehicle=Vehicle.new({Now=function()return now end,WorldSessionId="actual-v12-loop",CanUseAbility=function(u,g,exp)return capture~=nil and not capture:IsChallengeActive(u,g,exp)end,
	CurrentAdmission=function(uid,g,plot)local a=aquarium:GetAdmission(uid);return a and a.Generation==g and a.PlotId==plot end,
	OwnsFrame=function(uid,g,id)local p=aquarium:GetOwnerState(uid);return p and p.Generation==g and p.OwnedFrames[id]~=nil end,
	FrameTuning=function(uid,g,id)return aquarium:GetFrameTuning(uid,g,id)end,
	DockPose=function(uid,plot,frame)
		local launch=World.Launches[plot];local p=vec(launch.Position);local cf=CFrame.lookAt(p,p+vec(launch.Forward));docks[uid]=cf;return cf
	end,
	RegionAt=function(p)return World.RegionAt(p)end,
	CreateVehicle=function(uid,fr,p,id,g)return {Root={Pose=p,Uid=uid,Id=id}}end,
	MoveVehicle=function(handle,p)handle.Root.Pose=p;return true end,
	DestroyVehicle=function(handle)handle.Destroyed=true end,
	FilterMotion=function(uid,frame,old,candidate,dt)
		-- Actual authoritative spatial filter. Native cast responses are empty
		-- in this pure fixture; structural hit geometry is tested separately.
		return spatial:FilterMotion(uid,frame,old,candidate,dt)
	end,
	CanBoard=function()return true end,OnBoard=function()return true end,OnExit=function()end,
	OnCrashStarted=function(uid,gen,plotGen,exp,seq)
		assert(not deathProof[uid])
		deathProof[uid]={Uid=uid,Generation=gen,PlotGeneration=plotGen,ExpeditionId=exp,ReceiptId=exp..":crash:"..seq}
		assert(capture:OnCrash(uid,gen,exp));settleDeath(uid);return true
	end,
	OnDocked=function(uid,gen,plotGen,receipt,reason,exp)
		if reason=="Crash" then
			local d=assert(deathProof[uid]);assert(d.ExpeditionId==exp and d.Generation==gen)
			d.DockReceipt=receipt;settleDeath(uid);return true
		end
		local ok=aquarium:Unload(uid,plotGen,receipt,exp)
		vehicle:CompleteDockTransaction(uid,gen,receipt,ok==true)
		return true
	end})
for uid=101,106 do
	local ok,a=aquarium:Admit(uid);check(ok,"six real leased admissions")
	check(vehicle:Admit(uid,a,"GUPPY-01"),"six actual submarine sessions")
end
local uid=104
local s=vehicle:GetState(uid)
check(s.DockId=="Plot04","actual deterministic world plot4")
check(vehicle:HandleAction(uid,{Generation=s.Generation,RequestId=1,Action="Board"}),"actual board action")
local enc=Encounter.new({Now=function()return now end,WorldId="actual-v12-loop",ClearPath=function()return true end})
enc:ConfigureWorld(World)
local sonarProof=nil
capture=Capture.new({Now=function()return now end,Vehicle=vehicle,Aquarium=aquarium,Encounter=enc,ClearPath=function()return true end,Spawn=function(f)f()end,OnSonar=function(_,p)sonarProof=p;return true end,OnSecured=function()securedNotices+=1 end,OnCrashCaptureSettled=function(u)settleDeath(u)end})
local reqSeq=0
local function request(action,p)
	reqSeq+=1;local view=capture:Snapshot(uid)
	local q={Action=action,SessionId=view.SessionId,Sequence=reqSeq}
	for k,v in pairs(p or {})do q[k]=v end
	return capture:Handle(uid,q)
end
local inputSeq=0;local stepIndex=0;local dt=1/30;local allIds={101,102,103,104,105,106}
local function tick(input)
	now+=dt;stepIndex+=1
	local a=vehicle:GetState(uid)
	if input and a and (a.Phase=="Flight" or a.Phase=="Capture") and stepIndex%2==0 then
		inputSeq+=1;local q={Generation=a.Generation,InputEpoch=a.InputEpoch,Sequence=inputSeq}
		for k,v in pairs(input)do q[k]=v end
		local ok,why=vehicle:HandleInput(uid,q);assert(ok,tostring(why))
	end
	vehicle:Step(dt)
	if stepIndex%3==0 then enc:SetActors(vehicle:GetAllStates());enc:Step();capture:Step(allIds);settleDeath(uid) end
end
local function completeSkill()
 for i=1,45 do
  local view=capture:Snapshot(uid)
  if view.Phase=="CHALLENGE"then break end
  if view.Phase~="DEPLOY"then return false,view.Reason or view.Phase end
  tick({Brake=1})
 end
 local view=capture:Snapshot(uid);if view.Phase~="CHALLENGE"then return false,view.Reason or view.Phase end
 check(view.Challenge and view.Challenge.Progress01<1 and not view.Saving,"real exclusive stabilization before any pending receipt")
 local ok,why=CompleteChallenge(function()return capture:Snapshot(uid)end,request,function(seconds)for _=1,math.ceil(seconds/dt)do tick({Brake=1})end end)
 if ok then check(capture:Snapshot(uid).Phase=="RETRIEVING","confirmed genuine timing win begins separate retrieval")end
 return ok,why
end
for i=1,4 do tick({})end
check(request("Sonar"),"actual sonar in flight")
check(sonarProof and sonarProof.HasPebblefin,"actual first species proof from world school")
local initial=vehicle:GetState(uid)
local candidates=enc:Search(uid,initial.Pose.Position,initial.WaterType,90,16,false)
local target
for _,e in ipairs(candidates)do if e.SpeciesId=="PEBBLEFIN"then target=e;break end end
check(target~=nil,"actual world target exists")
local function moveToward(goal)
	local a=vehicle:GetState(uid)
	local localDelta=a.Pose:VectorToObjectSpace(goal-a.Pose.Position)
	local dist=localDelta.Magnitude
	if dist<.28 then return {Brake=1},dist end
	return {Surge=math.clamp(-localDelta.Z/7,-.9,.9),Strafe=math.clamp(localDelta.X/7,-.9,.9),Heave=math.clamp(localDelta.Y/5,-.8,.8)},dist
end
-- Use actual bounded held flight input to approach; this is an automated
-- test player's controls, not a production auto-catch or auto-target feature.
local enter=false
for i=1,540 do
	local a=vehicle:GetState(uid)
	local aim=CaptureRules.DefaultAim(a.FrameId)
	local desired=target.Position-a.Pose:VectorToWorldSpace(aim)
	local input,dist=moveToward(desired);tick(input)
	local q=vehicle:GetState(uid)
	if dist<.9 and q.Velocity.Magnitude<2 then
		local actual=q.Pose:PointToObjectSpace(target.Position)
		if CaptureRules.ValidateAim(q.FrameId,actual) then
			enter=request("Enter",{TargetId=target.Id})
			if enter then break end
		end
	end
end
check(enter and vehicle:GetState(uid).Phase=="Capture","actual full flight approach and explicit capture transition")
local successful=false
for attempt=1,6 do
	for i=1,10 do tick({Brake=1})end
	local a=vehicle:GetState(uid)
	local aim=a.Pose:PointToObjectSpace(target.Position+target.Velocity*.48)
	if CaptureRules.ValidateAim(a.FrameId,aim) then
		check(request("Aim",{Aim=aim}),"actual manual aim accepted")
		check(request("Grab",{Aim=aim}),"actual manual closure command")
		local won=completeSkill()
		if won then for i=1,42 do tick({Brake=1})end end
		if aquarium:GetOwnerState(uid).PodCount>0 then successful=true;break end
	else
		local desired=target.Position-a.Pose:VectorToWorldSpace(CaptureRules.DefaultAim(a.FrameId))
		for i=1,25 do local input=moveToward(desired);tick(input)end
	end
	for i=1,52 do tick({Brake=1})end
end
check(successful,"actual moving fish closure and committed pod via real vehicle state")
local cargo=aquarium:GetOwnerState(uid)
check(cargo.PodCount==1 and cargo.PodFishCount==1 and cargo.PodMassKg>0 and cargo.PodMassKg<=cargo.PodMassCapacityKg and cargo.PodMassCapacityKg==18,"actual distinct occupied pods, fish count and kg")
check(securedNotices==1,"one confirmed first capture notification")
check(aquarium:GetOwnerState(uid).FishIndex.PEBBLEFIN~=nil,"actual index")
for _,other in ipairs(allIds)do if other~=uid then check(aquarium:GetOwnerState(other).PodCount==0,"other five owners unaffected")end end
for i=1,25 do tick({Brake=1})end
local docked=false
for i=1,600 do
	local a=vehicle:GetState(uid)
	if a.Phase=="Docked" then docked=true;break end
	local input,dist=moveToward(docks[uid].Position);tick(input)
	a=vehicle:GetState(uid)
	if a.CanDock and a.Phase=="Flight" then check(vehicle:HandleAction(uid,{Generation=a.Generation,RequestId=2,Action="Dock"}),"actual docking request");break end
end
for i=1,220 do tick(nil);if vehicle:GetState(uid).Phase=="Docked" then docked=true;break end end
check(docked and not vehicle:GetState(uid).DockBusy,"actual flight dock alignment and durable unload")
local profile=aquarium:GetOwnerState(uid)
local specimen
for id,row in pairs(profile.Specimens)do specimen=id;check(row.Location=="Stored","durable stored after dock")end
check(specimen and profile.PodCount==0,"stored once, pod emptied")
local tank
for id,row in pairs(profile.Aquarium.Tanks)do if row.WaterType=="Freshwater" then tank=id;break end end
local r=aquarium:ApplyOwner(uid,{Action="Exhibit",Sequence=profile.NextSequence,RequestId="first-exhibit",Generation=profile.Generation,Payload={SpecimenId=specimen,TankId=tank}})
check(r.Ok and aquarium:GetOwnerState(uid).Aquarium.VisitorsPerMin>0,"actual exhibit and attraction forecast")
-- Actual second expedition: accepted control/hold snapshot and light setting,
-- then a genuine zero-hull crash while one valid living specimen's durable
-- acknowledgement is lost. This uses the same real vehicle/lease/registry.
local a=vehicle:GetState(uid)
check(vehicle:HandleAction(uid,{Generation=a.Generation,RequestId=3,Action="Board"}),"reboard after actual dock")
a=vehicle:GetState(uid)
check(vehicle:HandleAction(uid,{Generation=a.Generation,RequestId=4,Action="SearchLight",Value=false}) and not vehicle:GetState(uid).SearchLightBright,"actual dim searchlight owner action")
check(vehicle:HandleAction(uid,{Generation=a.Generation,RequestId=5,Action="SearchLight",Value=true}) and vehicle:GetState(uid).SearchLightBright,"actual restore light owner action")
inputSeq+=1
check(vehicle:HandleInput(uid,{Generation=a.Generation,InputEpoch=a.InputEpoch,Sequence=inputSeq,Roll=.7,Surge=.5}),"actual validated hold-escape control lease")
local intent=vehicle:GetControlIntent(uid,a.Generation)
check(intent and intent.Roll==.7 and intent.Surge==.5,"actual allowed roll/thrust intent")
check(vehicle:HandleRelease(uid,a.Generation,a.InputEpoch) and vehicle:GetControlIntent(uid,a.Generation)==nil,"actual release clears stale intent")
for i=1,4 do tick({Brake=1})end
a=vehicle:GetState(uid)
local nextFish=enc:Spawn({SpeciesId="PEBBLEFIN",ZoneId="SunlitShelf",Position=a.Pose:PointToWorldSpace(CaptureRules.DefaultAim("GUPPY-01")),SizeClass="Standard",Seed=991})
check(nextFish and request("Enter",{TargetId=nextFish.Id}) and request("Grab"),"actual second manual closure")
local skill2,reason2=completeSkill();check(skill2,"actual second skill completion: "..tostring(reason2))
check(nextFish.Claim and capture:Snapshot(uid).Phase=="RETRIEVING","actual second fish exclusively claimed")
db.FailAfter=true
for i=1,22 do tick({Brake=1})end
check(capture:Snapshot(uid).Saving and aquarium:GetOwnerState(uid).PodCount==0,"durable write response lost, no premature success")
local pending=assert(capture.Pending[uid]);local crashTrip=pending.ExpeditionId;local pendingId=pending.ReceiptId
check(crashTrip==vehicle:GetState(uid).ExpeditionId and pendingId~=nil,"actual immutable expedition receipt")
a=vehicle:GetState(uid);local before=a.Position.Y
check(vehicle:ApplyDamage(uid,a.Generation,100,"Creature:Burst"),"actual shield-first trusted damage")
check(vehicle:GetState(uid).Hull>0 and vehicle:GetState(uid).Shield==0,"shield absorbed before actual hull")
check(vehicle:ApplyDamage(uid,a.Generation,100,"Creature:Burst"),"actual zero hull accepted")
local crash=vehicle:GetState(uid)
check(crash.Phase=="Crash" and crash.Hull==0 and crash.CrashEndsAt>now,"actual timed Crash starts")
check(capture:HasPendingCapture(uid,crashTrip) and not capture:CrashCargoReady(uid,crashTrip),"actual crash barrier waits for ambiguous pre-death receipt")
check(not deathProof[uid].Result and not aquarium:GetOwnerState(uid).CrashRecovery,"no quote while pending durable catch is unresolved")
check(not vehicle:ApplyDamage(uid,a.Generation,10,"Creature:Burst"),"no extra damage during Crash")
check(not vehicle:HandleInput(uid,{Generation=a.Generation,InputEpoch=a.InputEpoch,Sequence=inputSeq+1,Surge=1}),"crash invalidates old control lease")
for i=1,23 do tick(nil)end
check(vehicle:GetState(uid).Phase=="Crash" and vehicle:GetState(uid).Position.Y<before-.1,"actual bounded physical sink in Crash")
check(nextFish.Claim or nextFish.State=="CAPTURED","crash cannot discard pending immutable living claim")
for i=1,150 do tick(nil);if vehicle:GetState(uid).Phase=="Docked" and vehicle:GetState(uid).CrashRecoveryId then break end end
local recovered=vehicle:GetState(uid);local final=aquarium:GetOwnerState(uid)
check(recovered.Phase=="Docked" and recovered.Hull>0 and recovered.LastRecovery=="Crash" and recovered.DockBusy and recovered.CrashRecoveryId,"actual free repair, explicit cargo choice blocks boarding")
check(final.Specimens[specimen] and final.Specimens[specimen].Location=="Exhibited","previous exhibit survives crash")
local escrow=assert(final.CrashRecovery)
local escrowId=escrow.EscrowId
local escrowSpecimen=escrow.Specimens[1].Id
check(escrow.Count==1 and escrow.MassKg==2 and escrow.ExpeditionId==crashTrip and escrow.Cost==math.max(1,math.ceil(final.Coins/10)),"actual exact cargo and 10% in-game quote")
check(final.PodCount==0 and final.PodMassKg==0 and final.Specimens[escrowSpecimen].Location=="CrashEscrow","current cargo inaccessible until explicit choice")
check(nextFish.State=="CAPTURED" and securedNotices==1 and not capture:HasPendingCapture(uid,crashTrip),"actual lost acknowledgement reconciled into exact crash trip, no success toast")
check(aquarium:GetCaptureReceipt(uid,pendingId)==nil,"old capture acknowledgement blocked after escrow")
local late,why=aquarium:SecureSpecimen(uid,final.Generation,pendingId,pending.SpeciesId,pending.SizeClass,pending.Session.FrameId,pending.Count,pending.Quality,pending.SchoolSizes,crashTrip)
check(not late and why=="ExpeditionFinalized","late duplicate cannot resurrect cargo")
check(not vehicle:HandleAction(uid,{Generation=recovered.Generation,RequestId=6,Action="Board"}),"reboard blocked during explicit choice")
-- Confirm recovery only from the actual dock gate. The same command after
-- lost durable response can be replayed, but it cannot double-debit.
local pay={Action="ResolveCrash",Sequence=final.NextSequence,RequestId="confirm-crash-recover",Generation=final.Generation,Payload={EscrowId=escrowId,Choice="Recover"}}
local coins=final.Coins
db.FailAfter=true
local result=aquarium:ApplyOwner(uid,pay)
check(not result.Ok and result.Reason=="SavePending" and aquarium:GetOwnerState(uid).Coins==coins,"fee acknowledgement lost, no apparent double charge")
result=aquarium:ApplyOwner(uid,pay)
check(result.Ok and result.Result.CoinsSpent==escrow.Cost and result.Result.Count==1,"actual explicit 10% recovery")
final=aquarium:GetOwnerState(uid)
check(final.Coins==coins-escrow.Cost+result.Result.CoinsAwarded and final.Specimens[escrowSpecimen].Location=="Stored" and not final.CrashRecovery,"one fee and exact returned specimen")
local repeatPay=aquarium:ApplyOwner(uid,pay)
check(repeatPay.Ok and repeatPay.Replayed and aquarium:GetOwnerState(uid).Coins==final.Coins,"same confirmed receipt replay no duplicate payment")
check(vehicle:ResolveCrashRecovery(uid,recovered.Generation,escrowId),"confirmed recovery releases actual boarding gate")
deathProof[uid]=nil
-- Third expedition: durable ordinary capture, then identical actual zero
-- Hull crash. Decline must lose only this exact current trip, never previous
-- exhibited or repurchased specimens. No payment is authorized.
a=vehicle:GetState(uid)
check(vehicle:HandleAction(uid,{Generation=a.Generation,RequestId=7,Action="Board"}),"board new expedition after explicit recovery")
for i=1,4 do tick({Brake=1})end
a=vehicle:GetState(uid)
local thirdTrip=a.ExpeditionId
check(thirdTrip~=crashTrip,"new unique trip after crash choice")
local third=enc:Spawn({SpeciesId="PEBBLEFIN",ZoneId="SunlitShelf",Position=a.Pose:PointToWorldSpace(CaptureRules.DefaultAim("GUPPY-01")),SizeClass="Small",Seed=992})
check(third and request("Enter",{TargetId=third.Id}) and request("Grab"),"third manual capture")
local skill3,reason3=completeSkill();check(skill3,"actual third skill completion: "..tostring(reason3))
for i=1,50 do tick({Brake=1})end
final=aquarium:GetOwnerState(uid)
check(final.PodCount==1 and final.PodFishCount==1 and final.PodMassKg==1.5,"actual third durable pod and exact small mass")
local lost
for id,row in pairs(final.Specimens)do if row.Location=="Pod" and row.ExpeditionId==thirdTrip then lost=id end end
check(lost and securedNotices==2,"one ordinary acknowledged capture")
a=vehicle:GetState(uid)
check(vehicle:ApplyDamage(uid,a.Generation,100,"Creature:Burst") and vehicle:ApplyDamage(uid,a.Generation,100,"Creature:Burst"),"third actual shield depletion and zero Hull")
for i=1,120 do tick(nil);if vehicle:GetState(uid).Phase=="Docked" and vehicle:GetState(uid).CrashRecoveryId then break end end
a=vehicle:GetState(uid);final=aquarium:GetOwnerState(uid)
check(a.CrashRecoveryId and final.CrashRecovery and final.CrashRecovery.Specimens[1].Id==lost,"third crash quotes only current trip")
local leaveCoins=final.Coins
local left=aquarium:ApplyOwner(uid,{Action="ResolveCrash",Sequence=final.NextSequence,RequestId="confirm-crash-leave",Generation=final.Generation,Payload={EscrowId=a.CrashRecoveryId,Choice="Leave"}})
check(left.Ok and left.Result.CoinsSpent==0 and left.Result.LostIds[1]==lost,"actual decline loses only current cargo without fee")
final=aquarium:GetOwnerState(uid)
check(not final.Specimens[lost] and final.Coins==leaveCoins and not final.CrashRecovery and final.PodCount==0,"declined current expedition removed")
check(final.Specimens[specimen].Location=="Exhibited" and final.Specimens[escrowSpecimen].Location=="Stored","previous successful exhibit and recovered cargo unaffected")
check(vehicle:ResolveCrashRecovery(uid,a.Generation,a.CrashRecoveryId),"confirmed decline releases boarding gate")
for _,other in ipairs(allIds)do if other~=uid then check(aquarium:GetOwnerState(other).PodCount==0 and not aquarium:GetOwnerState(other).CrashRecovery,"crash doesn't affect other owners")end end
-- Fourth trip deliberately exercises the original bad interleaving even
-- if the production normal-dock barrier cannot be reached: a checkpoint
-- observes the durable write before capture receives its acknowledgment,
-- and this fixture's OnDocked calls Unload immediately. The defensive
-- capture-side guard MUST never release that same already banked entity.
deathProof[uid]=nil
a=vehicle:GetState(uid)
check(vehicle:HandleAction(uid,{Generation=a.Generation,RequestId=8,Action="Board"}),"board after declined crash recovery")
for i=1,4 do tick({Brake=1})end
a=vehicle:GetState(uid)
local fourthTrip=a.ExpeditionId
local fourth=enc:Spawn({SpeciesId="PEBBLEFIN",ZoneId="SunlitShelf",Position=a.Pose:PointToWorldSpace(CaptureRules.DefaultAim("GUPPY-01")),SizeClass="Standard",Seed=993})
check(fourth and request("Enter",{TargetId=fourth.Id}) and request("Grab"),"actual fourth manual capture")
local skill4,reason4=completeSkill();check(skill4,"actual fourth skill completion: "..tostring(reason4))
db.FailAfter=true
for i=1,22 do tick({Brake=1})end
local latePending=assert(capture.Pending[uid])
check(latePending.ExpeditionId==fourthTrip and latePending.Uncertain and fourth.Claim,"actual lost-after-write receipt pending")
check(aquarium:Checkpoint(uid),"actual background checkpoint confirms durable capture")
local committed=aquarium:GetCaptureReceipt(uid,latePending.ReceiptId)
check(committed and aquarium:GetOwnerState(uid).PodCount==1,"durable exact receipt known before capture retries")
a=vehicle:GetState(uid)
check(vehicle:EmergencyRecall(uid,a.Generation,"AvatarUnavailable"),"actual ordinary nondeath return during pending ack")
check(aquarium:GetOwnerState(uid).Specimens[committed.SpecimenId].Location=="Stored","exact normal trip banked by adversarial early finalize")
check(not aquarium:GetCaptureReceipt(uid,latePending.ReceiptId),"finalized exact trip does not acknowledge old capture receipt")
for i=1,75 do tick(nil)end
check(not capture.Pending[uid] and not fourth.Claim and not enc:CanSee(uid,fourth),"defensive finalized pending quarantine prevents duplicate recapture")
check(aquarium:GetOwnerState(uid).Specimens[committed.SpecimenId].Location=="Stored","ordinary previous durable catch remains banked")
print("Real V12 flight/capture/exhibit, actual weight, crash choices and late-receipt quarantine:",n,"simulation seconds",math.floor(now-1000))
