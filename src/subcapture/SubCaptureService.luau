--!nonstrict
-- Server-only capture orchestration. One authoritative device attempt per
-- active vehicle; exact closure-time geometry; claim held until durable pod
-- ledger acknowledges the same unique receipt. No client-reported catches.
local Catalog=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CreatureCatalog")) else require("./CreatureCatalog")
local Rules=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CreatureRules")) else require("./CreatureRules")
local Capture=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CaptureRules")) else require("./CaptureRules")
local Skill=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CaptureSkillRules")) else require("./CaptureSkillRules")
local Boss=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("MiremawRules")) else require("./MiremawRules")
local SonarCue=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("SonarCueRules")) else require("./SonarCueRules")
local ArcadeControl=if script then require(script.Parent:WaitForChild("ArcadeControlService")) else require("./ArcadeControlService")
local Service={}
Service.__index=Service
local function validId(id) return type(id)=="string" and #id>0 and #id<=128 end
local function seqValid(n) return type(n)=="number" and n==n and n>=1 and n<=2147483647 and n%1==0 end
local actionKeys={Sonar={},DeployLure={SpeciesId=true},Enter={TargetId=true},Aim={Aim=true},Grab={Aim=true},Cancel={},ChallengeHold={ChallengeId=true,Held=true},Reel={Intent=true},Control={TargetId=true,Slot=true,Intent=true}}
local function validPayload(p)
	if type(p)~="table" or not validId(p.SessionId) or not seqValid(p.Sequence) or type(p.Action)~="string" then return false end
	local keys=actionKeys[p.Action];if not keys then return false end
	local count=0
	for k in pairs(p) do
		count+=1
		if count>7 or (k~="Action" and k~="SessionId" and k~="Sequence" and not keys[k]) then return false end
	end
	if p.Action=="Enter" then return validId(p.TargetId) end
	if p.Action=="DeployLure" then local species=Catalog.Get(p.SpeciesId);return species~=nil and species.Boss~=true end
	if p.Action=="Aim" then return Capture.FiniteVector(p.Aim) end
	if p.Action=="Grab" then return p.Aim==nil or Capture.FiniteVector(p.Aim) end
	if p.Action=="ChallengeHold" then return validId(p.ChallengeId) and type(p.Held)=="boolean" end
	if p.Action=="Reel" then return type(p.Intent)=="string" and (p.Intent=="Ease" or p.Intent=="Steady" or p.Intent=="Pull") end
	if p.Action=="Control" then
		return (p.Slot==1 or p.Slot==2) and (p.Intent=="Tap" or p.Intent=="Hold" or p.Intent=="Release") and
			(p.Intent=="Release" and (p.TargetId==nil or validId(p.TargetId)) or validId(p.TargetId))
	end
	return true
end
local function sessionKey(a)
	if not a then return nil end
	if validId(a.ExpeditionId) then return a.ExpeditionId end
	return tostring(a.WorldSessionId)..":"..tostring(a.Generation)..":"..tostring(a.VehicleId)
end
local function isActive(a) return a and (a.Phase=="Flight" or a.Phase=="Capture") end
local function device(s) return Capture.Device(s.FrameId,s.BossMode) end
local function reasonOf(r) return type(r)=="table" and r.Reason or (type(r)=="string" and r or "SaveUnavailable") end
local eventNames={Stormfront="Stormfront",Whirlpool="Whirlpool",SiltBloom="Silt bloom"}
local function finite(n)return type(n)=="number" and n==n and math.abs(n)<1e12 end
local function positiveId(n)return finite(n) and n>=1 and n%1==0 end
local function currentTrip(a)
	if not validId(a.ExpeditionId) or not validId(a.VehicleId) then return false end
	local prefix=a.VehicleId..":trip:"
	if a.ExpeditionId:sub(1,#prefix)~=prefix then return false end
	local trip=a.ExpeditionId:sub(#prefix+1)
	return trip:match("^%d+$")~=nil and positiveId(tonumber(trip))
end
local function challengeActionAllowed(phase,action)
	return phase~="CHALLENGE" or action=="ChallengeHold" or action=="Cancel"
end
function Service:_visibleEcho(origin,position,entity,actor)
	if not Capture.FiniteVector(position) then return false end
	local ok,clear=pcall(self.O.ClearPath,origin,position,entity,actor)
	return ok and clear==true
end
function Service:_sonarSpecials(uid,a,s,range,storm,now)
	-- At most two actionable environmental clues. Only the existing server
	-- research/event owners can supply them. They are never capture targets,
	-- never counted in FirstContact proof, and cannot grant a reward.
	local origin=a.Pose.Position;local reach=math.min(range,SonarCue.MaxSpecialReach)
	local found={}
	if self.O.SonarSites then
		local ok,view=pcall(self.O.SonarSites,uid)
		if ok and type(view)=="table" and view.OwnerUserId==uid and view.WorldSessionId==a.WorldSessionId
			and view.VehicleGeneration==a.Generation and view.PlotGeneration==s.PlotGeneration then
			for _,site in ipairs(type(view.Sites)=="table" and view.Sites or {}) do
				if site.Available==true and site.Completed~=true and site.WaterType==a.WaterType
					and Capture.FiniteVector(site.Position) then
					local dist=(site.Position-origin).Magnitude
					if dist<=reach and self:_visibleEcho(origin,site.Position,nil,a) then table.insert(found,{Position=site.Position,Distance=dist,Kind="Research",Name="Research echo"}) end
				end
			end
		end
	end
	if self.O.Environment then
		local ok,event=pcall(self.O.Environment)
		if ok and type(event)=="table" and event.WorldSessionId==a.WorldSessionId and event.Phase=="Active"
			and type(event.StartsAt)=="number" and type(event.EndsAt)=="number" and now>=event.StartsAt and now<event.EndsAt
			and event.RegionId==a.RegionId and event.WaterType==a.WaterType and eventNames[event.Kind]
			and Capture.FiniteVector(event.Center) then
			local dist=(event.Center-origin).Magnitude
			if dist<=reach and self:_visibleEcho(origin,event.Center,nil,a) then table.insert(found,{Position=event.Center,Distance=dist,Kind="Event",Name=eventNames[event.Kind]}) end
		end
	end
	table.sort(found,function(x,y)
		if x.Distance~=y.Distance then return x.Distance<y.Distance end
		if x.Kind~=y.Kind then return x.Kind<y.Kind end
		if x.Position.X~=y.Position.X then return x.Position.X<y.Position.X end
		if x.Position.Y~=y.Position.Y then return x.Position.Y<y.Position.Y end
		return x.Position.Z<y.Position.Z
	end)
	for i=1,math.min(#found,SonarCue.MaxSpecials) do
		local row=found[i]
		local echo=SonarCue.Echo(origin,row.Position,range,reach,storm,now,row.Kind,"Special",row.Kind,row.Name)
		if echo then table.insert(s.Sonar,echo) end
	end
end
function Service.new(o)
	assert(type(o)=="table" and type(o.Now)=="function" and type(o.ClearPath)=="function","SubCapture requires authoritative clock/LOS")
	assert(o.Vehicle and o.Encounter and o.Aquarium,"Missing authoritative dependencies")
	local self=setmetatable({},Service)
	self.O=table.clone(o)
	-- All capture, sonar, tether and fictional gear contact shares the
	-- configured encounter's true continuous same-water geometry BEFORE
	-- the existing native solid ray. Actor depth/certificate and actual
	-- reach/volume/ownership checks remain in their original owners.
	self.O.ClearPath=function(from,to,entity,actor)
		if o.Encounter.WaterPath and not o.Encounter:WaterPath(from,to)then return false end
		return o.ClearPath(from,to,entity,actor)
	end
	if o.Environment and o.Encounter.SetEnvironmentProvider then o.Encounter:SetEnvironmentProvider(o.Environment)end
	self.Sessions={};self.Pending={};self.ClosedVoyages={};self.Live=true
	self.RequestBudget={};self.LastPublish={}
	self.Control=ArcadeControl.new({Now=o.Now,Encounter=o.Encounter,Aquarium=o.Aquarium,ClearPath=self.O.ClearPath,OnUse=o.OnControlUse,OnProgress=o.OnControlProgress,Spawn=o.Spawn})
	return self
end
function Service:_mode(uid,s,value)
	if self.O.Vehicle.SetCaptureMode then return self.O.Vehicle:SetCaptureMode(uid,s.Generation,value) end
	return false
end
function Service:_owner(uid,s,owner)
	owner=owner or (if type(self.O.Aquarium.GetCaptureState)=="function" then self.O.Aquarium:GetCaptureState(uid) else self.O.Aquarium:GetOwnerState(uid))
	if not owner or owner.ActiveFrame~=s.FrameId then return nil,"OwnerNotReady" end
	local admission=self.O.Aquarium:GetAdmission(uid)
	if not admission or owner.Generation~=admission.Generation then return nil,"OwnerNotReady" end
	if self.O.Vehicle.GetPlotGeneration and self.O.Vehicle:GetPlotGeneration(uid,s.Generation)~=admission.Generation then return nil,"StaleAdmission" end
	if s.PlotGeneration and s.PlotGeneration~=admission.Generation then return nil,"StaleAdmission" end
	return owner,admission.Generation
end
-- Sensor and lure requests bind the actual current owner, admitted lease
-- and immutable vehicle/trip, not just a client-supplied session string.
function Service:_sensorOwner(uid,a,s,owner)
	if not a or not s or a.OwnerUserId~=uid or not isActive(a) or a.CrashRecoveryPending==true
		or not finite(a.Hull) or a.Hull<=0 or not validId(a.WorldSessionId)
		or not currentTrip(a) or not positiveId(a.Generation)
		or not self.O.Encounter.Options or self.O.Encounter.Options.WorldId~=a.WorldSessionId
		or a.WorldSessionId~=s.WorldSessionId or a.ExpeditionId~=s.ExpeditionId or a.VehicleId~=s.VehicleId
		or a.Generation~=s.Generation or a.FrameId~=s.FrameId or sessionKey(a)~=s.SessionId
		or not positiveId(s.PlotGeneration) or not a.Pose or not Capture.FiniteVector(a.Pose.Position) or a.Pose.Position.Y>=0
		or (a.WaterType~="Freshwater" and a.WaterType~="Saltwater") then return nil,"StaleVehicle" end
	local world=self.O.Encounter.World
	if world then
		local region=world.RegionAt(a.Pose.Position)
		if not region or region.WaterType~=a.WaterType or (a.RegionId and a.RegionId~=region.Id)then return nil,"StaleVehicle"end
	end
	local current,why=self:_owner(uid,s,owner)
	if not current then return nil,why end
	if current.OwnerUserId~=nil and current.OwnerUserId~=uid then return nil,"OwnerNotReady" end
	return current
end
function Service:_baitRecipes(uid,s)
	if not self.O.Aquarium.GetBaitUnlocks then return nil end
	local proof=self.O.Aquarium:GetBaitUnlocks(uid,s.PlotGeneration)
	if type(proof)~="table" or type(proof.Recipes)~="table" then return nil end
	local recipes={}
	for _,id in ipairs(Catalog.Order) do if proof.Recipes[id]==true then recipes[id]=true end end
	return recipes
end
function Service:_lureView(uid,a,s,now)
	if not self.O.Encounter.LureFor or not self.O.Encounter.LureReadyAt then return nil,nil,nil end
	local recipes=self:_baitRecipes(uid,s)
	if not recipes then return nil,nil,nil end
	local ready=self.O.Encounter:LureReadyAt(uid)
	if not finite(ready) or ready<now then ready=0 end
	local row=self.O.Encounter:LureFor(uid,a)
	local lure=nil
	if type(row)=="table" and validId(row.Id) and recipes[row.SpeciesId]==true and row.OwnerUserId==uid
		and row.VehicleId==a.VehicleId and row.ExpeditionId==a.ExpeditionId and row.Generation==a.Generation
		and row.WorldSessionId==a.WorldSessionId and Capture.FiniteVector(row.Position)
		and finite(row.StartedAt) and finite(row.EndsAt) and row.StartedAt<=now and row.EndsAt>now
		and row.EndsAt-row.StartedAt<=12.001 then
		-- Explicit projection, no fish IDs, hidden positions, mutable registry
		-- or recipe evidence shared with another owner.
		lure={Id=row.Id,SpeciesId=row.SpeciesId,Position=row.Position,StartedAt=row.StartedAt,EndsAt=row.EndsAt,
			OwnerUserId=uid,VehicleId=a.VehicleId,ExpeditionId=a.ExpeditionId,Generation=a.Generation,WorldSessionId=a.WorldSessionId}
	end
	return recipes,ready,lure
end
function Service:_new(uid,a)
	local s={SessionId=sessionKey(a),ExpeditionId=a.ExpeditionId,WorldSessionId=a.WorldSessionId,FrameId=a.FrameId,Generation=a.Generation,VehicleId=a.VehicleId,Phase="IDLE",SkillSerial=0,
		PhaseEndsAt=0,Sequence=0,Aim=Capture.DefaultAim(a.FrameId),NextSonarAt=0,Sonar={},Reason=nil}
	local adm=self.O.Aquarium:GetAdmission(uid)
	s.PlotGeneration=adm and adm.Generation
	s.RoleScale=1
	if self.O.Aquarium.GetFrameTuning and adm then
		local tuning=self.O.Aquarium:GetFrameTuning(uid,adm.Generation,a.FrameId)
		if type(tuning)=="table" and type(tuning.RoleScale)=="number" and tuning.RoleScale==tuning.RoleScale then s.RoleScale=math.clamp(tuning.RoleScale,1,1.26) end
	end
	self.Sessions[uid]=s
	return s
end
function Service:_release(s)
	if s.Claimed then
		for _,e in ipairs(s.Claimed) do self.O.Encounter:Release(e,s.ReceiptId) end
	end
	s.Claimed=nil;s.ReceiptId=nil;s.Quality=nil;s.Count=nil;s.SchoolSizes=nil;s.Challenge=nil;s.SkillWon=nil
end
function Service:_abandon(uid,s)
	local skill=s.Challenge~=nil or s.SkillWon==true
	local target=skill and self.O.Encounter:Get(s.TargetId)
	local a=skill and self.O.Vehicle:GetState(uid)
	self:_release(s)
	if target and self.O.Encounter.FailCaptureChallenge then
		self.O.Encounter:FailCaptureChallenge(uid,target,a and a.Pose and a.Pose.Position)
	end
	return skill
end
function Service:_reset(uid,s,reason)
 if s.Tether then
  local e=self.O.Encounter:Get(s.TargetId)
  if e and e.State=="RESTRAINED" then e.State="RECOVERY";e.StateSince=self.O.Now();e.StateEndsAt=e.StateSince+2 end
 end
	if self.Pending[uid] then return false end
	local wasSkill=self:_abandon(uid,s)
	if wasSkill and s.AttemptId and not s.AttemptOutcome then s.AttemptOutcome="Miss";self:_outcome(uid,s,"Miss",reason or "Cancelled") end
	s.Phase="IDLE";s.PhaseEndsAt=0;s.TargetId=nil;s.Result=nil;s.Reason=reason;s.BossMode=nil;s.Tether=nil;s.ActiveAbility=nil;s.AttemptId=nil;s.AttemptOutcome=nil;s.CaptureDeadline=nil;s.WindowStartedAt=nil;s.WindowId=nil;s.Aim=Capture.DefaultAim(s.FrameId)
	self:_mode(uid,s,false)
	return true
end
function Service:_merc(uid,a)
	local s=self.Sessions[uid]
	if not isActive(a) or not Capture.Device(a.FrameId) then
		if a and a.Phase=="Crash" and s and self.Pending[uid] then self.Pending[uid].CrashPending=true end
		if s and not self.Pending[uid] then self:_reset(uid,s,"Returned");self.Sessions[uid]=nil end
		return nil
	end
	if s and s.SessionId~=sessionKey(a) then
		if self.Pending[uid] then return nil end
		self:_reset(uid,s,"SessionChanged");s=nil
	end
	return s or self:_new(uid,a)
end
function Service:_budget(uid,now)
	local b=self.RequestBudget[uid] or {At=now,Tokens=24}
	b.Tokens=math.min(24,b.Tokens+math.max(0,now-b.At)*16);b.At=now
	self.RequestBudget[uid]=b
	if b.Tokens<1 then return false end
	b.Tokens-=1
	return true
end
function Service:_target(uid,a,id)
	local e=self.O.Encounter:Get(id)
	if not self.O.Encounter:CanSee(uid,e) or e.Claim then return nil,"Unavailable" end
	if e.WaterType~=a.WaterType then return nil,"CertificationRequired" end
	if type(self.O.CanTarget)=="function" and not self.O.CanTarget(uid,a,e) then return nil,"TargetLocked" end
	return e
end
function Service:_capacity(uid,s,species,speciesId,sizeClass,count,schoolSizes)
	local owner,why=self:_owner(uid,s)
	if not owner then return false,why end
	local d=device(s)
	if species and species.Boss then
		if s.FrameId~="KRAKEN-04" or (owner.LargePodCount or 0)>=(owner.LargePodCapacity or 1) then return false,"ContainmentFull" end
	else
		local capacity=owner.PodCapacity or d.Capacity
		if type(capacity)~="number" or type(owner.PodCount)~="number" then return false,"OwnerNotReady" end
		if owner.PodCount>=capacity then return false,"PodsFull" end
	end
	-- Exact canonical integer game mass/count/water check is supplied by the
	-- leased Aquarium owner service. No client kg/size can be submitted.
	if self.O.Aquarium.CanSecureSpecimen and speciesId and sizeClass then
		local ok,capacityWhy,detail=self.O.Aquarium:CanSecureSpecimen(uid,s.PlotGeneration,s.FrameId,speciesId,sizeClass,count or 1,schoolSizes,s.ExpeditionId)
		if not ok then
			local reason=reasonOf(capacityWhy)
			s.CapacityDetail=type(detail)=="table" and detail or type(capacityWhy)=="table" and capacityWhy or nil
			return false,reason
		end
	end
	s.CapacityDetail=nil
	return true
end
function Service:_setResult(uid,s,result,reason,now)
	s.Result=result;s.Reason=reason
	s.Phase=result and "RESULT" or "MISSED"
	s.PhaseEndsAt=now+(result and 1.0 or device(s).Reset)
	-- Cancelling exits aim immediately, but cannot retract the device faster.
	if not result then s.DeviceReadyAt=s.PhaseEndsAt end
	if result then self:_mode(uid,s,false) end
end
function Service:_outcome(uid,s,outcome,extra)
	if not self.O.OnCaptureOutcome or not s.AttemptId then return end
	local e=self.O.Encounter:Get(s.TargetId)
	local record={AttemptId=s.AttemptId,Outcome=outcome,SessionId=s.SessionId,SpeciesId=e and e.SpeciesId or s.AttemptSpecies,IsBoss=s.AttemptSpecies=="MIREMAW"}
	if record.IsBoss then record.BossEncounterId=s.TargetId end
	if extra then record.Reason=extra end
	pcall(self.O.OnCaptureOutcome,uid,record)
end
function Service:_miss(uid,s,reason,now)
	local wasSkill=self:_abandon(uid,s)
	s.ActiveAbility=nil
	if s.AttemptId and not s.AttemptOutcome then s.AttemptOutcome="Miss";self:_outcome(uid,s,"Miss",reason) end
	self:_setResult(uid,s,nil,reason,now)
	if wasSkill then self:_mode(uid,s,false) end
	return false,reason
end
function Service:_expireWindow(uid,a,s,now)
	-- Timed aim window can only expire an unsealed attempt. A real closure
	-- that has already claimed/captured a fish follows durable retrieval.
	if self.Pending[uid] or s.Claimed or not s.CaptureDeadline then return false end
	local e=self.O.Encounter:Get(s.TargetId)
	if e and self.O.Encounter.ExpireCaptureWindow then self.O.Encounter:ExpireCaptureWindow(uid,e,a and a.Pose.Position) end
	if not s.AttemptId or s.AttemptOutcome then
		s.AttemptId="timeout/"..tostring(s.WindowId or s.TargetId)
		s.AttemptOutcome=nil;s.AttemptSpecies=e and e.SpeciesId or s.AttemptSpecies
		self:_outcome(uid,s,"Attempt")
	end
	s.AttemptOutcome="Miss";self:_outcome(uid,s,"Miss","CaptureWindowExpired")
	s.ActiveAbility=nil;s.Result=nil;s.Reason="CaptureWindowExpired";s.Phase="MISSED";s.PhaseEndsAt=now+1.5
	s.DeviceReadyAt=math.max(s.DeviceReadyAt or 0,s.PhaseEndsAt)
	self:_mode(uid,s,false)
	return true
end
function Service:_commit(uid,s)
	local now=self.O.Now()
	if self.Pending[uid] or s.Phase~="RETRIEVING" or not s.Claimed or #s.Claimed<1 or now<s.PhaseEndsAt then return end
	local a=self.O.Vehicle:GetState(uid)
	local valid,why=self:_validateClaim(uid,a,s,"Retrieving",false)
	if not valid then return self:_miss(uid,s,why,self.O.Now()) end
	if not Catalog.Get(s.Claimed[1].SpeciesId).Boss and s.SkillWon~=true then return self:_miss(uid,s,"SkillRequired",self.O.Now()) end
	local p={Uid=uid, Session=s,InitialAt=self.O.Now(), ExpeditionId=s.ExpeditionId, ReceiptId=s.ReceiptId, SpeciesId=s.Claimed[1].SpeciesId,
		SizeClass=s.Claimed[1].SizeClass,Count=s.Count,Quality=s.Quality,SchoolSizes=s.SchoolSizes,NextAt=self.O.Now(),InFlight=false}
	self.Pending[uid]=p;s.Saving=true;s.Reason="SecuringPod"
	self:_trySave(p)
end
function Service:_retirePending(p)
	local s=p.Session
	for _,e in ipairs(s.Claimed or {}) do self.O.Encounter:Quarantine(e,s.ReceiptId) end
	s.Claimed=nil;s.Saving=false;self.Pending[p.Uid]=nil;p.InFlight=false
	self.Sessions[p.Uid]=nil
	local a=self.O.Vehicle:GetState(p.Uid)
	if isActive(a) and sessionKey(a)==s.SessionId then self:_mode(p.Uid,s,false) end
end
function Service:_trySave(p)
	if p.InFlight or self.O.Now()<p.NextAt then return end
	p.InFlight=true
	local spawn=self.O.Spawn or task.spawn
	spawn(function()
		local s=p.Session
		if p.ExpeditionId and self.ClosedVoyages[p.Uid]==p.ExpeditionId then
			self:_retirePending(p);return
		end
		local admission=self.O.Aquarium:GetAdmission(p.Uid)
		local generation=admission and p.Uncertain and admission.Generation or s.PlotGeneration
		local confirmed=nil
		if self.O.Aquarium.GetCaptureReceipt then local ok,r=pcall(self.O.Aquarium.GetCaptureReceipt,self.O.Aquarium,p.Uid,p.ReceiptId);if ok then confirmed=r end end
		local callOk,ok,receipt
		if confirmed then callOk,ok,receipt=true,true,confirmed
		else callOk,ok,receipt=pcall(self.O.Aquarium.SecureSpecimen,self.O.Aquarium,p.Uid,generation,p.ReceiptId,p.SpeciesId,p.SizeClass,s.FrameId,p.Count,p.Quality,p.SchoolSizes,p.ExpeditionId) end
		p.InFlight=false
		if self.Pending[p.Uid]~=p then return end
		local now=self.O.Now()
		if callOk and ok and type(receipt)=="table" and validId(receipt.SpecimenId) then
			for _,e in ipairs(s.Claimed or {}) do self.O.Encounter:Secure(e,s.ReceiptId) end
			s.Claimed=nil;s.Saving=false;s.SkillWon=nil;s.Challenge=nil;self.Pending[p.Uid]=nil
			if p.CrashPending then
				-- This exact pre-crash retrieved receipt is now durable; the
				-- crash-escrow barrier may proceed. No stale successful-catch
				-- toast or auto-unload can resurrect it after the choice.
				self.Sessions[p.Uid]=nil
				if self.O.OnCrashCaptureSettled then pcall(self.O.OnCrashCaptureSettled,p.Uid,p.ExpeditionId,p.ReceiptId) end
				return
			end
			self:_setResult(p.Uid,s,{Outcome="Secured",SpecimenId=receipt.SpecimenId,ReceiptId=receipt.ReceiptId or p.ReceiptId,
				SpeciesId=p.SpeciesId,SizeClass=p.SizeClass,Quality=p.Quality,Count=p.Count or 1,SchoolSizes=p.SchoolSizes,MassGrams=receipt.MassGrams,MassKg=receipt.MassKg,FirstDiscovery=receipt.FirstDiscovery==true},nil,now)
			if s.AttemptId and not s.AttemptOutcome then s.AttemptOutcome="Success";self:_outcome(p.Uid,s,"Success") end
			-- Server observers receive exact durable provenance separately; the
			-- public result is unchanged and never carries this private receipt.
			if self.O.OnSecured then pcall(self.O.OnSecured,p.Uid,s.Result,receipt) end
		else
			local why=callOk and reasonOf(receipt) or "SavePending"
			if why=="ExpeditionFinalized" or (p.Uncertain and why=="CrashRecoveryRequired") then
				-- A normal/legacy dock may already have banked a capture
				-- whose durable acknowledgment was lost. A finalized trip
				-- intentionally hides old receipts; never return that same
				-- immutable creature to the live registry, even on reconnect.
				self:_retirePending(p);return
			end
			if p.Uncertain and not admission and now-p.InitialAt>=120 then
				-- Old immutable ID is retired, never given to another player. If
				-- the remote write succeeded the durable receipt remains theirs.
				self:_retirePending(p);return
			end
			-- A yielding/wrapped durable store failure can be ambiguous. Keep
			-- the same receipt and exclusive claim until verified, never replay
			-- with a different ID and never report success prematurely.
			if why=="SavePending" or why=="SaveUnavailable" or why=="Retry" or why=="ProfileBusy" or why=="ProfileUnavailable" or why=="LeaseExpired" or why=="LeaseLost" or (why=="StalePlot" and p.Uncertain) or not callOk then
				p.Uncertain=true;p.NextAt=now+2;s.Reason="SavePending"
			else
				s.Saving=false;self.Pending[p.Uid]=nil
				self:_miss(p.Uid,s,why,now)
			end
		end
	end)
end
function Service:_close(uid,a,s,now)
	local d=device(s)
	if a.Phase~="Capture" or a.Generation~=s.Generation or a.VehicleId~=s.VehicleId or a.FrameId~=s.FrameId or a.ExpeditionId~=s.ExpeditionId or sessionKey(a)~=s.SessionId then return self:_miss(uid,s,"SessionChanged",now) end
	local e,why=self:_target(uid,a,s.TargetId)
	if not e then return self:_miss(uid,s,why,now) end
	local species=Catalog.Get(e.SpeciesId)
	local volume=Capture.ToWorld(a.Pose,s.Aim,d,s.ActiveAbility,s.RoleScale)
	local eligible,whyEligible
	local contact=e.Position
	if species.Boss then eligible,whyEligible=Boss.Window(e,now);contact=Boss.AnchorPoint(e)
	else eligible,whyEligible=Capture.Eligible(species,e,now,s.FrameId) end
	local hit,q=Capture.InVolume(volume,contact)
	if not eligible then
		if hit and self.O.Encounter.OnMiss and self.O.ClearPath(a.Pose.Position,contact,e,a) then self.O.Encounter:OnMiss(e,a.Pose.Position,uid) end
		return self:_miss(uid,s,whyEligible,now)
	end
	if not hit then if self.O.Encounter.OnMiss then self.O.Encounter:OnMiss(e,a.Pose.Position,uid) end;return self:_miss(uid,s,"MissedVolume",now) end
	if not self.O.ClearPath(a.Pose.Position,contact,e,a) then return self:_miss(uid,s,"Obstructed",now) end
	local can,reason=self:_capacity(uid,s,species,e.SpeciesId,e.SizeClass,1)
	if not can then return self:_miss(uid,s,reason,now) end
	if species.Boss and e.BossProgress<2 then
		s.Tether=Boss.Begin(now,e.BossProgress+1)
		s.Phase="TETHER";s.PhaseEndsAt=0;s.Reason=nil
		e.State="RESTRAINED";e.StateSince=now;e.StateEndsAt=now+28;e.Telegraph=nil;e.HitConsumed=true
		return true
	end
	local receiptId="capture/"..e.Id
	-- IDs originate exclusively in the server encounter registry. All sweep
	-- members are claimed synchronously before persistence can yield.
	local stage=species.Boss and "Retrieving" or "Stabilizing"
	local claimEnd=species.Boss and now+d.Retrieve or nil
	if not self.O.Encounter:Claim(e,receiptId,uid,now,claimEnd,stage,a.VehicleId,s.ExpeditionId,s.FrameId) then return self:_miss(uid,s,"Unavailable",now) end
	s.Claimed={e};s.ReceiptId=receiptId;s.Quality=Capture.Quality(q)
	if d.Kind=="Scoop" and e.SchoolId then
		local histogram={Small=0,Standard=0,Large=0};histogram[e.SizeClass]+=1
		local function code() return string.format("%d/%d/%d",histogram.Small,histogram.Standard,histogram.Large) end
		for _,other in ipairs(self.O.Encounter:Search(uid,volume.Center,a.WaterType,12,20,false)) do
			if #s.Claimed>=7 then break end
			if other~=e and other.SchoolId==e.SchoolId and other.SpeciesId==e.SpeciesId and Catalog.ValidSize(other.SizeClass) and
				Capture.Eligible(species,other,now,s.FrameId) and Capture.InVolume(volume,other.Position) and
				self.O.ClearPath(a.Pose.Position,other.Position,other,a)
			then
				histogram[other.SizeClass]+=1
				local fits=self:_capacity(uid,s,species,e.SpeciesId,e.SizeClass,#s.Claimed+1,code())
				if fits and self.O.Encounter:Claim(other,receiptId,uid,now,claimEnd,stage,a.VehicleId,s.ExpeditionId,s.FrameId) then table.insert(s.Claimed,other)
				else histogram[other.SizeClass]-=1 end
			end
		end
		if #s.Claimed>1 then s.Count=#s.Claimed;s.SchoolSizes=code() end
	end
	s.CapacityDetail=nil
	if species.Boss then
		s.Phase="RETRIEVING";s.PhaseStartedAt=now;s.PhaseEndsAt=now+d.Retrieve;s.Reason=nil
	else
		-- Actual guard/recovery, true volume, capacity and LOS already passed.
		-- Ordinary fish MUST now win their separate, reversible skill window.
		-- The original aim timer is consumed, not silently restarted.
		s.SkillSerial=(s.SkillSerial or 0)+1
		local challengeId="skill/"..tostring(s.SkillSerial)
		local seed=e.Seed+(e.WindowSerial or 0)*113+s.SkillSerial*37
		s.Challenge=Skill.Begin(e.SpeciesId,challengeId,seed,now)
		if not s.Challenge then return self:_miss(uid,s,"SkillUnavailable",now) end
		s.CaptureDeadline=nil;s.WindowStartedAt=nil;s.WindowId=nil
		s.Phase="CHALLENGE";s.PhaseStartedAt=now;s.PhaseEndsAt=s.Challenge.EndsAt;s.Reason=nil
	end
	return true
end
function Service:_validateClaim(uid,a,s,stage,geometry)
	if not a or a.Phase~="Capture" or a.Generation~=s.Generation or a.VehicleId~=s.VehicleId or a.FrameId~=s.FrameId or a.ExpeditionId~=s.ExpeditionId or sessionKey(a)~=s.SessionId then return false,"SessionChanged" end
	if not s.Claimed or #s.Claimed<1 or #s.Claimed>7 then return false,"Unavailable" end
	local primary=s.Claimed[1];local species=Catalog.Get(primary.SpeciesId)
	if not species or (s.Count or 1)~=#s.Claimed then return false,"Unavailable" end
	local histogram={Small=0,Standard=0,Large=0}
	local volume=geometry and Capture.ToWorld(a.Pose,s.Aim,device(s),s.ActiveAbility,s.RoleScale) or nil
	local reach=device(s).Reach+device(s).Radius.Magnitude+4
	for _,e in ipairs(s.Claimed) do
		if self.O.Encounter:Get(e.Id)~=e or not self.O.Encounter:CanSee(uid,e) or e.WaterType~=a.WaterType or e.SpeciesId~=primary.SpeciesId or e.Claim~=s.ReceiptId or e.ClaimOwner~=uid or e.ClaimStage~=stage or e.ClaimVehicleId~=a.VehicleId or e.ClaimExpeditionId~=s.ExpeditionId or e.ClaimFrameId~=s.FrameId then return false,"Unavailable" end
		if not Catalog.ValidSize(e.SizeClass) or (#s.Claimed>1 and (not primary.SchoolId or e.SchoolId~=primary.SchoolId)) then return false,"Unavailable" end
		histogram[e.SizeClass]+=1
		-- While stabilizing, a real departure/cover breaks the attempt. At
		-- successful closure recheck every exact contact volume, including every
		-- reserved school member. Already-retrieving specimens are within the
		-- accepted device and need no new world contact after the close.
		if stage=="Stabilizing" then
			if (e.Position-a.Pose.Position).Magnitude>reach then return false,"OutsideReach" end
			if not self.O.ClearPath(a.Pose.Position,e.Position,e,a) then return false,"Obstructed" end
			if geometry and not Capture.InVolume(volume,e.Position) then return false,"MissedVolume" end
		end
	end
	if #s.Claimed>1 and s.SchoolSizes~=string.format("%d/%d/%d",histogram.Small,histogram.Standard,histogram.Large) then return false,"Unavailable" end
	-- Validate the exact authoritative capacity at both transition boundaries;
	-- don't repeatedly clone the economy DTO on every hold heartbeat.
	if geometry or stage=="Retrieving" then return self:_capacity(uid,s,species,primary.SpeciesId,primary.SizeClass,s.Count or 1,s.SchoolSizes) end
	return true
end
function Service:_stepChallenge(uid,a,s,now)
	if not s.Challenge then return self:_miss(uid,s,"SkillUnavailable",now) end
	local can,why=self:_validateClaim(uid,a,s,"Stabilizing",false)
	if not can then return self:_miss(uid,s,why,now) end
	local result=Skill.Advance(s.Challenge,now)
	if not result then return true end
	if result~="Complete" then return self:_miss(uid,s,result,now) end
	can,why=self:_validateClaim(uid,a,s,"Stabilizing",true)
	if not can then return self:_miss(uid,s,why,now) end
	local d=device(s)
	-- Synchronous exact registry transition, no yield or reward. Only after
	-- the genuine server skill win can any observer animate final transfer.
	for _,e in ipairs(s.Claimed) do
		if not self.O.Encounter:BeginRetrieve(e,s.ReceiptId,uid,now,now+d.Retrieve,a.VehicleId,s.ExpeditionId,s.FrameId) then return self:_miss(uid,s,"Unavailable",now) end
	end
	s.SkillWon=true;s.Challenge=nil;s.Phase="RETRIEVING";s.PhaseStartedAt=now;s.PhaseEndsAt=now+d.Retrieve;s.Reason=nil
	return true
end
function Service:IsChallengeActive(uid,generation,expeditionId)
	local s=self.Sessions[uid];local a=self.O.Vehicle:GetState(uid)
	return s~=nil and s.Phase=="CHALLENGE" and s.Challenge~=nil and s.Generation==generation and s.ExpeditionId==expeditionId and a~=nil and a.Generation==generation and a.VehicleId==s.VehicleId and a.FrameId==s.FrameId and a.ExpeditionId==expeditionId and a.Phase=="Capture" and sessionKey(a)==s.SessionId
end
function Service:Handle(uid,payload)
	if not self.Live or type(uid)~="number" or uid~=uid or uid<=0 or uid%1~=0 or uid==math.huge or type(payload)~="table" then return false,"InvalidRequest" end
	local now=self.O.Now()
	if not self:_budget(uid,now) then return false,"RateLimited" end
	if not validPayload(payload) then return false,"InvalidRequest" end
	local a=self.O.Vehicle:GetState(uid)
	local s=self:_merc(uid,a)
	if not s then return false,"NotInFlight" end
	if payload.SessionId~=s.SessionId or not seqValid(payload.Sequence) or payload.Sequence<=s.Sequence then return false,"StaleRequest" end
	if self.Pending[uid] then return false,"SecuringPod" end
	if s.CaptureDeadline and now>=s.CaptureDeadline and (s.Phase=="AIM" or s.Phase=="DEPLOY" or s.Phase=="MISSED" and s.Reason~="CaptureWindowExpired") then
		-- A scheduled valid closing frame at/before deadline may finish
		-- during the next bounded server step; do not cancel it from a late input.
		if not (s.Phase=="DEPLOY" and s.PhaseEndsAt<=s.CaptureDeadline and now-s.CaptureDeadline<=.15) then
			self:_expireWindow(uid,a,s,now);return false,"CaptureWindowExpired"
		end
	end
	local action=payload.Action
	if not actionKeys[action] then return false,"InvalidAction" end
	s.Sequence=payload.Sequence
	local d=device(s)
	if not challengeActionAllowed(s.Phase,action) then return false,"CaptureBusy" end
	if action=="ChallengeHold" then
		if s.Phase~="CHALLENGE" or not s.Challenge or payload.ChallengeId~=s.Challenge.Id then return false,"StaleChallenge" end
		local ok,reason=self:_stepChallenge(uid,a,s,now)
		if not ok then return false,reason end
		if s.Phase=="RETRIEVING" then return true end
		return Skill.SetHeld(s.Challenge,payload.Held,now)
	elseif action=="Control" then
		if s.Phase~="IDLE" and s.Phase~="AIM" and payload.Intent~="Release" then return false,"CaptureBusy" end
		local targetId=payload.TargetId
		if s.Phase=="AIM" and targetId~=s.TargetId and payload.Intent~="Release" then return false,"SelectTargetFirst" end
		return self.Control:Handle(uid,a,s.SessionId,s.PlotGeneration,payload.Slot,targetId,payload.Intent)
	elseif action=="Reel" then
		if s.Phase~="TETHER" or not s.Tether or not Boss.SetIntent(s.Tether,payload.Intent,now) then return false,"InvalidTetherInput" end
		return true
	elseif action=="DeployLure" then
		if s.Phase~="IDLE" or a.Phase~="Flight" or (self.O.Encounter.HoldFor and self.O.Encounter:HoldFor(uid)) then return false,"CaptureBusy" end
		local owner,why=self:_sensorOwner(uid,a,s)
		if not owner then return false,why end
		local recipes=self:_baitRecipes(uid,s)
		if not recipes or recipes[payload.SpeciesId]~=true then return false,"RecipeLocked" end
		if not self.O.Encounter.DeployLure then return false,"LureUnavailable" end
		local ok,result=self.O.Encounter:DeployLure(uid,a,payload.SpeciesId)
		return ok==true,if ok then nil else result
	elseif action=="Sonar" then
		local owner,why=self:_sensorOwner(uid,a,s)
		if not owner then return false,why end
		if now<s.NextSonarAt then return false,"SonarCooling" end
		local range=SonarCue.Range(a.SonarRange)
		if not range or not finite(now) then return false,"SonarUnavailable" end
		-- Stage the prospective accepted pulse locally. Its exact emitted proof
		-- must be retained by the research owner BEFORE publishing or starting
		-- cooldown; a saturated proof lane is explicit backpressure, not loss.
		local scan={PlotGeneration=s.PlotGeneration,Sonar={}}
		local origin=a.Pose.Position
		local storm=self.O.Encounter.EventAt and self.O.Encounter:EventAt(origin,a.WaterType,a.RegionId)=="Stormfront"
		-- Closest genuine special clues reserve <=2 slots. Every platform
		-- displays the same final eight accepted contacts. Build research
		-- proof only from the exact emitted creature rows, never from hidden,
		-- out-of-range, over-cap or obstructed preliminary candidates.
		self:_sonarSpecials(uid,a,scan,range,storm,now)
		local count,hasPebblefin=0,false;local observedZones={}
		local seen={}
		-- The actual registry hard-caps 128 entities and Search sorts by
		-- distance/immutable ID. Scan once per accepted five-second pulse;
		-- blocked near candidates cannot hide a legitimate farther echo.
		for _,e in ipairs(self.O.Encounter:Search(uid,origin,a.WaterType,range,128,false)) do
			if #scan.Sonar>=SonarCue.MaxContacts then break end
			local definition=Catalog.Get(e.SpeciesId)
			if not definition or not validId(e.Id) or seen[e.Id] or self.O.Encounter:Get(e.Id)~=e
				or not self.O.Encounter:CanSee(uid,e) or e.Claim or e.WaterType~=a.WaterType
				or not Catalog.InZone(e.SpeciesId,e.ZoneId,a.WaterType) or not Catalog.ValidSize(e.SizeClass)
				or not Capture.FiniteVector(e.Position) or (e.Position-origin).Magnitude>range then continue end
			if definition.Boss and (e.PrivateOwner~=uid or e.PrivateExpedition~=a.ExpeditionId or a.FrameId~="KRAKEN-04"
				or not self.O.Aquarium.CanStartMiremaw or self.O.Aquarium:CanStartMiremaw(uid,s.PlotGeneration)~=true) then continue end
			if type(self.O.CanTarget)=="function" and not self.O.CanTarget(uid,a,e) then continue end
			if not self:_visibleEcho(origin,e.Position,e,a) then continue end
			local threat=definition.Boss and "Giant" or definition.Behavior=="Escape" and "Elusive" or definition.Passive and "Calm" or "Defensive"
			local size=definition.Boss and "Giant signal" or e.SizeClass=="Large" and "Large signal" or e.SizeClass=="Small" and "Small signal" or "Medium signal"
			local echo=SonarCue.Echo(origin,e.Position,range,range,storm,now,"Creature",definition.Rarity,threat,size)
			if echo then
				seen[e.Id]=true;table.insert(scan.Sonar,echo);count+=1
				if e.SpeciesId=="PEBBLEFIN" then hasPebblefin=true end
				if not definition.Boss then observedZones[e.ZoneId]=true end
			end
		end
		if self.O.OnSonar then
			local called,accepted,why=pcall(self.O.OnSonar,uid,{SessionId=s.SessionId,Sequence=s.Sequence,HasPebblefin=hasPebblefin,Count=count,ObservedZones=observedZones})
			if not called or accepted~=true then return false,if called and type(why)=="string"then why else "ResearchUnavailable" end
		end
		s.NextSonarAt=now+SonarCue.Cooldown;s.SonarAt=now;s.SonarOrigin=origin;s.SonarRangeEffective=range;s.Sonar=scan.Sonar
		return true
	elseif action=="Cancel" then
		if s.Phase=="IDLE" then return true end
		if s.Phase=="TETHER" then return false,"TetherAttached" end
		return self:_reset(uid,s,nil)
	elseif action=="Enter" then
		if s.Phase~="IDLE" and s.Phase~="RESULT" and s.Phase~="MISSED" then return false,"Busy" end
		if now<(s.DeviceReadyAt or 0) then return false,"Retracting" end
		if not validId(payload.TargetId) then return false,"InvalidTarget" end
		local e,why=self:_target(uid,a,payload.TargetId)
		if not e then return false,why end
		local species=Catalog.Get(e.SpeciesId)
		local can,reason=self:_capacity(uid,s,species,e.SpeciesId,e.SizeClass,1)
		if not can then return false,reason end
		local contact=e.Position
		if species.Boss then
			if e.PrivateOwner~=uid or not self.O.Aquarium.CanStartMiremaw or not self.O.Aquarium:CanStartMiremaw(uid,s.PlotGeneration) then return false,"BossLocked" end
			s.BossMode=e.BossProgress<2 and "Tether" or "Containment"
			d=device(s);contact=Boss.AnchorPoint(e)
		else s.BossMode=nil;d=device(s) end
		if (contact-a.Pose.Position).Magnitude>d.Reach+d.Radius.Magnitude+4 then return false,"OutsideReach" end
		if not self.O.ClearPath(a.Pose.Position,contact,e,a) then return false,"Obstructed" end
		if not species.Boss and self.O.Encounter.CanOpenCaptureWindow then
			local canWindow,whyWindow=self.O.Encounter:CanOpenCaptureWindow(uid,e,a.Pose.Position)
			if not canWindow then return false,whyWindow end
		end
		local moved=self:_mode(uid,s,true)
		if moved==false then return false,"CaptureModeUnavailable" end
		s.CaptureDeadline=nil;s.WindowStartedAt=nil;s.WindowId=nil
		if not species.Boss then
			local duration=Capture.WindowSeconds(species,s.FrameId)
			local valid,window,whyWindow=self.O.Encounter:OpenCaptureWindow(uid,e,duration,a.Pose.Position)
			if not valid then self:_mode(uid,s,false);return false,whyWindow end
			s.CaptureDeadline=window.Deadline;s.WindowStartedAt=window.StartedAt;s.WindowId=window.Id
		end
		s.Phase="AIM";s.TargetId=e.Id;s.Aim=Capture.DefaultAim(s.FrameId,s.BossMode);s.Result=nil;s.Reason=nil;s.PhaseEndsAt=0
		return true
	elseif action=="Aim" then
		if s.Phase~="AIM" or a.Phase~="Capture" then return false,"NotAiming" end
		local valid,why=Capture.ValidateAim(s.FrameId,payload.Aim,s.BossMode)
		if not valid then return false,why end
		s.Aim=payload.Aim;s.Reason=nil
		return true
	elseif action=="Grab" then
		if s.Phase~="AIM" or a.Phase~="Capture" then return false,"NotAiming" end
		if payload.Aim~=nil then
			local valid,why=Capture.ValidateAim(s.FrameId,payload.Aim,s.BossMode)
			if not valid then return false,why end
			s.Aim=payload.Aim
		end
		local e,why=self:_target(uid,a,s.TargetId)
		if not e then return false,why end
		local can,reason=self:_capacity(uid,s,Catalog.Get(e.SpeciesId),e.SpeciesId,e.SizeClass,1)
		if not can then return false,reason end
		-- Actual eligibility and contact are checked only at the later close
		-- frame. The fish moves naturally after deploying; no RNG on contact.
		-- Bind the trusted signature ability to this accepted deploy only;
		-- consume the actual one-use charge via vehicle authority.
		s.ActiveAbility=nil
		local ability=a.ActiveAbility
		local deploy=d.Deploy
		if s.FrameId=="MANTA-02" then deploy/=s.RoleScale end
		if ability=="FlashSnap" and s.FrameId=="MANTA-02" then deploy*=.68 end
		if s.CaptureDeadline and now+deploy>s.CaptureDeadline+1e-6 then return false,"WindowClosing" end
		if (ability=="FlashSnap" or ability=="WideSweep") and self.O.Vehicle.ConsumeAbility and self.O.Vehicle:ConsumeAbility(uid,s.Generation,ability) then
			s.ActiveAbility=ability
		elseif ability=="FlashSnap" and s.FrameId=="MANTA-02" then
			deploy/=.68
			if s.CaptureDeadline and now+deploy>s.CaptureDeadline+1e-6 then return false,"WindowClosing" end
		end
		s.Phase="DEPLOY";s.PhaseStartedAt=now;s.PhaseEndsAt=now+deploy;s.Reason=nil
		s.AttemptId=s.SessionId.."/capture/"..tostring(s.Sequence);s.AttemptOutcome=nil;s.AttemptSpecies=e.SpeciesId
		self:_outcome(uid,s,e.SpeciesId=="MIREMAW" and "MiremawAttempt" or "Attempt")
		return true
	end
	return false,"InvalidAction"
end
function Service:_stepTether(uid,a,s,now)
	local e=self.O.Encounter:Get(s.TargetId)
	local point=e and Boss.AnchorPoint(e)
	local result
	if not e or e.PrivateOwner~=uid or a.Phase~="Capture" or not point or (point-a.Pose.Position).Magnitude>Capture.BossTether.Reach+6 or not self.O.ClearPath(a.Pose.Position,point,e,a) then
		result="TetherReleased"
	else
		local lock=a.ActiveAbility=="AnchorLock" or a.AnchorLockActive==true
		result=Boss.Step(s.Tether,now,lock,s.RoleScale)
		if self.O.Vehicle.ApplyMovementModifier then self.O.Vehicle:ApplyMovementModifier(uid,s.Generation,"MiremawTether",lock and .90 or .72,now+.25) end
	end
	if not result then return end
	s.Tether=nil
	if e then
		e.StateSince=now;e.Telegraph=nil
		if result=="Complete" then
			e.BossProgress+=1;e.Guard=math.max(1,600-300*e.BossProgress)
			if e.BossProgress>=2 then
				e.State="RECOVERY";e.StateEndsAt=now+5.5;s.BossMode="Containment";s.Reason="ContainmentReady"
			else
				e.State="CRUISE";e.StateEndsAt=0;e.NextAttackAt=now+1.5;s.Reason="SecondPlate"
			end
			s.Aim=Capture.DefaultAim(s.FrameId,s.BossMode);s.Phase="AIM";s.PhaseEndsAt=0
			return
		end
		e.State="RECOVERY";e.StateEndsAt=now+2.5;e.NextAttackAt=now+3
	end
	self:_miss(uid,s,result,now)
end
function Service:Step(uidList)
	local now=self.O.Now()
	self.Control:TickLedger()
	for _,p in pairs(self.Pending) do self:_trySave(p) end
	local seen={}
	for _,uid in ipairs(uidList or {}) do seen[uid]=true end
	local absent={}
	for uid in pairs(self.Sessions) do if not seen[uid] and not self.Pending[uid] then table.insert(absent,uid) end end
	for _,uid in ipairs(absent) do self:RemovePlayer(uid) end
	if self.O.Encounter.RetirePrivateBoss then
		local departed={}
		for uid in pairs(self.O.Encounter.PrivateBoss or {}) do if not seen[uid] then table.insert(departed,uid) end end
		for _,uid in ipairs(departed) do self.O.Encounter:RetirePrivateBoss(uid) end
	end
	for _,uid in ipairs(uidList or {}) do
		local a=self.O.Vehicle:GetState(uid);local s=self:_merc(uid,a)
		if self.O.Encounter.EnsureBoss then
			local eligible=false
			if s and a.FrameId=="KRAKEN-04" and self.O.Aquarium.CanStartMiremaw then
				eligible=self.O.Aquarium:CanStartMiremaw(uid,s.PlotGeneration)==true
			end
			self.O.Encounter:EnsureBoss(uid,a,eligible)
		end
		if s then self.Control:Step(uid,a,s.SessionId,s.PlotGeneration,not self.Pending[uid] and (s.Phase=="IDLE" or s.Phase=="AIM")) else self.Control:Remove(uid) end
		if s and not self.Pending[uid] then
			if (s.Phase=="AIM" or s.Phase=="DEPLOY" or s.Phase=="CHALLENGE" or s.Phase=="RETRIEVING") and a.Phase~="Capture" then self:_reset(uid,s,"CaptureExited")
			elseif s.Phase=="TETHER" then self:_stepTether(uid,a,s,now)
			elseif s.Phase=="CHALLENGE" then self:_stepChallenge(uid,a,s,now)
			elseif s.Phase=="DEPLOY" and now>=s.PhaseEndsAt and (not s.CaptureDeadline or s.PhaseEndsAt<=s.CaptureDeadline+1e-6 and now-s.CaptureDeadline<=.15) then self:_close(uid,a,s,now)
			elseif s.CaptureDeadline and now>=s.CaptureDeadline and (s.Phase=="AIM" or s.Phase=="DEPLOY" or s.Phase=="MISSED" and s.Reason~="CaptureWindowExpired") then self:_expireWindow(uid,a,s,now)
			elseif s.Phase=="RETRIEVING" and now>=s.PhaseEndsAt then self:_commit(uid,s)
			elseif s.Phase=="MISSED" and now>=s.PhaseEndsAt then
				if a.Phase=="Capture" and self.O.Encounter:CanSee(uid,self.O.Encounter:Get(s.TargetId)) then
					s.Phase="AIM";s.Reason=nil
				else self:_reset(uid,s,nil) end
			elseif s.Phase=="RESULT" and now>=s.PhaseEndsAt then self:_reset(uid,s,nil)
			end
		end
	end
end
function Service:Snapshot(uid)
	local a=self.O.Vehicle:GetState(uid)
	local s=self:_merc(uid,a)
	if not s then return {Phase="IDLE",ServerTime=self.O.Now(),CaptureEnabled=false,SensorAvailable=false,Reason="NotInFlight"} end
	local now=self.O.Now();local d=device(s)
	local e=self.O.Encounter:Get(s.TargetId)
	local target=self.O.Encounter:CanSee(uid,e) and Rules.Snapshot(e) or nil
	if target and Catalog.Get(e.SpeciesId).Boss then target.AnchorPoint=Boss.AnchorPoint(e);target.Restraint=2-e.BossProgress end
	local owner=if type(self.O.Aquarium.GetCaptureState)=="function" then self.O.Aquarium:GetCaptureState(uid) else self.O.Aquarium:GetOwnerState(uid)
	local activeAbility=s.Phase=="AIM" and a.ActiveAbility or s.ActiveAbility
	local volume=s.Aim and Capture.ToWorld(a.Pose,s.Aim,d,activeAbility,s.RoleScale) or nil
	local w=e and self.O.Encounter.WindowStatus and self.O.Encounter:WindowStatus(uid,e)
	if target then target.CaptureCooldownUntil=w and w.CooldownUntil or 0 end
	local enabled=false;local reason=s.Reason
	if s.Phase=="AIM" and e then
		local eligible,why
		if Catalog.Get(e.SpeciesId).Boss then eligible,why=Boss.Window(e,now) else eligible,why=Capture.Eligible(Catalog.Get(e.SpeciesId),e,now,s.FrameId) end
		local cap,capReason=self:_capacity(uid,s,Catalog.Get(e.SpeciesId),e.SpeciesId,e.SizeClass,1)
		enabled=eligible and cap
		if not enabled then reason=not cap and capReason or why end
		local deploy=d.Deploy
		if s.FrameId=="MANTA-02" then deploy/=s.RoleScale;if a.ActiveAbility=="FlashSnap" then deploy*=.68 end end
		if s.CaptureDeadline and now+deploy>s.CaptureDeadline then enabled=false;reason="WindowClosing" end
	end
	local creatures=self.O.Encounter:Visible(uid,a.Pose.Position,a.WaterType)
	for _,c in ipairs(creatures) do
		local real=self.O.Encounter:Get(c.Id)
		if c.SpeciesId=="MIREMAW" then c.AnchorPoint=Boss.AnchorPoint(real);c.CanCatchNow=Boss.Window(real,now)
		else c.CanCatchNow=Capture.Eligible(Catalog.Get(c.SpeciesId),real,now,s.FrameId) end
	end
	local mantaTiming=nil
	if s.FrameId=="MANTA-02" and s.Phase=="AIM" and e and volume then
		local close=d.Deploy/s.RoleScale
		if a.ActiveAbility=="FlashSnap" then close*=.68 end
		local predicted=e.Position+e.Velocity*close
		local inside,score=Capture.InVolume(volume,predicted)
		mantaTiming={PredictedAt=now+close,WindowLikely=inside,Score=score}
	end
	local sonar={}
	local sensorOwner=self:_sensorOwner(uid,a,s,owner)
	if sensorOwner then
		for _,b in ipairs(s.Sonar) do if now<b.ExpiresAt then table.insert(sonar,table.clone(b)) end end
	end
	local lureRecipes,lureReadyAt,lure=nil,nil,nil
	if sensorOwner then lureRecipes,lureReadyAt,lure=self:_lureView(uid,a,s,now) end
	return {SessionId=s.SessionId,ExpeditionId=s.ExpeditionId,ServerTime=now,Phase=s.Phase,FrameId=s.FrameId,Target=target,Volume=volume,
		Creatures=creatures,CaptureEnabled=enabled,Reason=reason,
		PhaseStartedAt=s.PhaseStartedAt,PhaseEndsAt=s.PhaseEndsAt,Challenge=Skill.Snapshot(s.Challenge,now),Result=s.Result,Sonar=sonar,SensorAvailable=sensorOwner~=nil,SonarReadyAt=if sensorOwner then s.NextSonarAt else 0,SonarAt=if sensorOwner then s.SonarAt else nil,SonarOrigin=if sensorOwner then s.SonarOrigin else nil,SonarRange=if sensorOwner then s.SonarRangeEffective else nil,
		LureRecipes=lureRecipes,LureReadyAt=lureReadyAt,Lure=lure,
		PodCount=owner and owner.PodCount or 0,PodCapacity=owner and owner.PodCapacity or d.Capacity,LargePodCount=owner and owner.LargePodCount or 0,LargePodCapacity=owner and owner.LargePodCapacity or d.LargeCapacity or 0,PodMassKg=owner and owner.PodMassKg,PodMassCapacityKg=owner and owner.PodMassCapacityKg,LargePodMassKg=owner and owner.LargePodMassKg,LargePodMassCapacityKg=owner and owner.LargePodMassCapacityKg,PodFishCount=owner and owner.PodFishCount,LargePodFishCount=owner and owner.LargePodFishCount,CargoOverLimit=owner and owner.CargoOverLimit==true,CapacityDetail=s.CapacityDetail,
		Saving=s.Saving==true,Sequence=s.Sequence,LocalAim=s.Aim,BossMode=s.BossMode,Tether=Boss.Snapshot(s.Tether),ActiveAbility=activeAbility,RoleScale=s.RoleScale,AbilityEndsAt=a.AbilityEndsAt,AbilityReadyAt=a.AbilityReadyAt,Control=self.Control:Snapshot(uid,a,s.SessionId,owner,s.PlotGeneration),NearbyControlEffects=self.Control:NearbyEffects(uid,a.Pose.Position,a.WaterType),Hold=self.O.Encounter.HoldFor and self.O.Encounter:HoldFor(uid) or nil,MantaTiming=mantaTiming,CaptureDeadline=s.CaptureDeadline,CaptureRemaining=s.CaptureDeadline and math.max(0,s.CaptureDeadline-now) or nil,WindowStartedAt=s.WindowStartedAt,WindowDuration=s.CaptureDeadline and s.WindowStartedAt and s.CaptureDeadline-s.WindowStartedAt or nil,WindowActive=s.CaptureDeadline~=nil and now<s.CaptureDeadline and (s.Phase=="AIM" or s.Phase=="DEPLOY" or s.Phase=="MISSED")}
end
function Service:OnCrash(uid,generation,expeditionId)
	local s=self.Sessions[uid]
	if not s or s.Generation~=generation or (expeditionId and s.ExpeditionId~=expeditionId) then return false end
	if self.O.Encounter.RemoveLure then self.O.Encounter:RemoveLure(uid) end
	local p=self.Pending[uid]
	if p then
		p.CrashPending=true
		return true,"PendingReceipt"
	end
	self:_reset(uid,s,"Crashed");self.Sessions[uid]=nil
	return true,"UnsealedReleased"
end
function Service:HasPendingCapture(uid,expeditionId)
	local p=self.Pending[uid]
	return p~=nil and (not expeditionId or p.ExpeditionId==expeditionId)
end
function Service:PendingExpeditionId(uid)
	local p=self.Pending[uid]
	return p and p.ExpeditionId or nil
end
function Service:CrashCargoReady(uid,expeditionId) return self.Pending[uid]==nil end
function Service:CanSettleRetrievedReceipt(uid,plotGeneration,frameId,receiptId,expeditionId)
	local p=self.Pending[uid]
	-- This is an exact server-created post-retrieval pending record, never
	-- a client authorization. A phase exit between scheduling and the
	-- durable write cannot invalidate an already completed retrieval.
	return p~=nil and validId(expeditionId) and p.ReceiptId==receiptId and p.ExpeditionId==expeditionId and
		p.Session.PlotGeneration==plotGeneration and p.Session.FrameId==frameId and self.ClosedVoyages[uid]~=expeditionId
end
function Service:CanSettleCrashReceipt(uid,plotGeneration,frameId,receiptId,expeditionId)
	local p=self.Pending[uid]
	return p~=nil and p.CrashPending==true and self:CanSettleRetrievedReceipt(uid,plotGeneration,frameId,receiptId,expeditionId)
end
function Service:MarkCrashResolved(uid,expeditionId)
	if not validId(expeditionId) or self:HasPendingCapture(uid,expeditionId) then return false end
	self.ClosedVoyages[uid]=expeditionId;return true
end
function Service:OnCreatureHit(uid,generation,kind)
	local s=self.Sessions[uid]
	if not s or s.Generation~=generation or (s.Phase~="DEPLOY" and s.Phase~="CHALLENGE") or self.Pending[uid] then return false end
	if kind=="Burst" or kind=="MudBurst" or kind=="Hold" then self:_miss(uid,s,"InterruptedByAttack",self.O.Now());return true end
	return false
end
function Service:VerifyAcceptedGearUse(uid,generation,itemId,amount,proof) return self.Control:VerifyAcceptedGearUse(uid,generation,itemId,amount,proof) end
function Service:HasPendingGearUse(uid) return self.Control:HasPending(uid) end
function Service:FlushGearUse(uid) return self.Control:FlushUser(uid) end
function Service:DetachLostLease(uid,plotGeneration)
	-- Only the verified terminal-token-loss bootstrap may use this. No
	-- unresolved accepted receipt is re-authorized under a replacement lease.
	local p=self.Pending[uid];local s=self.Sessions[uid]
	if p and (p.Session.PlotGeneration~=plotGeneration or p.InFlight) then return false end
	if s and s.PlotGeneration~=plotGeneration then return false end
	if not self.Control:DetachProgress(uid,plotGeneration) then return false end
	if p then self:_retirePending(p) -- immutable unknown outcome: quarantine, no reusable fish
	elseif s then self:_reset(uid,s,"LeaseLost");self.Sessions[uid]=nil end
	if self.O.Encounter.RetirePrivateBoss then self.O.Encounter:RetirePrivateBoss(uid) end
	if self.O.Encounter.RemoveLure then self.O.Encounter:RemoveLure(uid) end
	self.Control:Remove(uid);self.RequestBudget[uid]=nil
	return true
end
function Service:RemovePlayer(uid)
	-- A pending durable write retains its server claim. Otherwise the attempt
	-- was never sealed and it can safely be released on disconnect.
	local s=self.Sessions[uid]
	if s and not self.Pending[uid] then self:_reset(uid,s,"Disconnected");self.Sessions[uid]=nil end
	if self.O.Encounter.RetirePrivateBoss then self.O.Encounter:RetirePrivateBoss(uid) end
	if self.O.Encounter.RemoveLure then self.O.Encounter:RemoveLure(uid) end
	self.RequestBudget[uid]=nil;self.Control:FlushUser(uid);self.Control:Remove(uid)
end
return Service
