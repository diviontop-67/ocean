--!nonstrict
-- Server-only capture orchestration. One authoritative device attempt per
-- active vehicle; exact closure-time geometry; claim held until durable pod
-- ledger acknowledges the same unique receipt. No client-reported catches.
local Catalog=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CreatureCatalog")) else require("./CreatureCatalog")
local Rules=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CreatureRules")) else require("./CreatureRules")
local Capture=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("CaptureRules")) else require("./CaptureRules")
local Boss=if script then require(game:GetService("ReplicatedStorage"):WaitForChild("SubcaptureShared"):WaitForChild("MiremawRules")) else require("./MiremawRules")
local V=if script then Vector3 else require("@lune/roblox").Vector3
local Service={}
Service.__index=Service
local function validId(id) return type(id)=="string" and #id>0 and #id<=128 end
local function seqValid(n) return type(n)=="number" and n==n and n>=1 and n<=2147483647 and n%1==0 end
local function sessionKey(a)
	if not a then return nil end
	return tostring(a.WorldSessionId)..":"..tostring(a.Generation)..":"..tostring(a.VehicleId)
end
local function isActive(a) return a and (a.Phase=="Flight" or a.Phase=="Capture") end
local function device(s) return Capture.Device(s.FrameId,s.BossMode) end
local function reasonOf(r) return type(r)=="table" and r.Reason or (type(r)=="string" and r or "SaveUnavailable") end
function Service.new(o)
	assert(type(o)=="table" and type(o.Now)=="function" and type(o.ClearPath)=="function","SubCapture requires authoritative clock/LOS")
	assert(o.Vehicle and o.Encounter and o.Aquarium,"Missing authoritative dependencies")
	local self=setmetatable({},Service)
	self.O=o;self.Sessions={};self.Pending={};self.Live=true
	self.RequestBudget={};self.LastPublish={}
	return self
end
function Service:_mode(uid,s,value)
	if self.O.Vehicle.SetCaptureMode then return self.O.Vehicle:SetCaptureMode(uid,s.Generation,value) end
	return false
end
function Service:_owner(uid,s)
	local owner=self.O.Aquarium:GetOwnerState(uid)
	if not owner or owner.ActiveFrame~=s.FrameId then return nil,"OwnerNotReady" end
	local admission=self.O.Aquarium:GetAdmission(uid)
	if not admission or owner.Generation~=admission.Generation then return nil,"OwnerNotReady" end
	if s.PlotGeneration and s.PlotGeneration~=admission.Generation then return nil,"StaleAdmission" end
	return owner,admission.Generation
end
function Service:_new(uid,a)
	local s={SessionId=sessionKey(a),FrameId=a.FrameId,Generation=a.Generation,Phase="IDLE",
		PhaseEndsAt=0,Sequence=0,Aim=Capture.DefaultAim(a.FrameId),NextSonarAt=0,Sonar={},Reason=nil}
	local adm=self.O.Aquarium:GetAdmission(uid)
	s.PlotGeneration=adm and adm.Generation
	self.Sessions[uid]=s
	return s
end
function Service:_release(s)
	if s.Claimed then
		for _,e in ipairs(s.Claimed) do self.O.Encounter:Release(e,s.ReceiptId) end
	end
	s.Claimed=nil;s.ReceiptId=nil;s.Quality=nil;s.Count=nil
end
function Service:_reset(uid,s,reason)
 if s.Tether then
  local e=self.O.Encounter:Get(s.TargetId)
  if e and e.State=="RESTRAINED" then e.State="RECOVERY";e.StateSince=self.O.Now();e.StateEndsAt=e.StateSince+2 end
 end
	if self.Pending[uid] then return false end
	self:_release(s)
	s.Phase="IDLE";s.PhaseEndsAt=0;s.TargetId=nil;s.Result=nil;s.Reason=reason;s.BossMode=nil;s.Tether=nil;s.Aim=Capture.DefaultAim(s.FrameId)
	self:_mode(uid,s,false)
	return true
end
function Service:_merc(uid,a)
	local s=self.Sessions[uid]
	if not isActive(a) or not Capture.Device(a.FrameId) then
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
function Service:_capacity(uid,s,species)
	local owner,why=self:_owner(uid,s)
	if not owner then return false,why end
	local d=device(s)
	if species and species.Boss then
		return s.FrameId=="KRAKEN-04" and (owner.LargePodCount or 0)<(owner.LargePodCapacity or 1),"ContainmentFull"
	end
	local capacity=owner.PodCapacity or d.Capacity
	if type(capacity)~="number" or type(owner.PodCount)~="number" then return false,"OwnerNotReady" end
	return owner.PodCount<capacity,"PodsFull"
end
function Service:_setResult(uid,s,result,reason,now)
	s.Result=result;s.Reason=reason
	s.Phase=result and "RESULT" or "MISSED"
	s.PhaseEndsAt=now+(result and 1.0 or device(s).Reset)
	if result then self:_mode(uid,s,false) end
end
function Service:_miss(uid,s,reason,now)
	self:_release(s)
	self:_setResult(uid,s,nil,reason,now)
	return false,reason
end
function Service:_commit(uid,s)
	if self.Pending[uid] or not s.Claimed or #s.Claimed<1 then return end
	local p={Uid=uid, Session=s,InitialAt=self.O.Now(), ReceiptId=s.ReceiptId, SpeciesId=s.Claimed[1].SpeciesId,
		SizeClass=s.Claimed[1].SizeClass,Count=s.Count,Quality=s.Quality,NextAt=self.O.Now(),InFlight=false}
	self.Pending[uid]=p;s.Saving=true;s.Reason="SecuringPod"
	self:_trySave(p)
end
function Service:_trySave(p)
	if p.InFlight or self.O.Now()<p.NextAt then return end
	p.InFlight=true
	local spawn=self.O.Spawn or task.spawn
	spawn(function()
		local s=p.Session
		local admission=self.O.Aquarium:GetAdmission(p.Uid)
		local generation=admission and p.Uncertain and admission.Generation or s.PlotGeneration
		local confirmed=nil
		if self.O.Aquarium.GetCaptureReceipt then local ok,r=pcall(self.O.Aquarium.GetCaptureReceipt,self.O.Aquarium,p.Uid,p.ReceiptId);if ok then confirmed=r end end
		local callOk,ok,receipt
		if confirmed then callOk,ok,receipt=true,true,confirmed
		else callOk,ok,receipt=pcall(self.O.Aquarium.SecureSpecimen,self.O.Aquarium,p.Uid,generation,p.ReceiptId,p.SpeciesId,p.SizeClass,s.FrameId,p.Count,p.Quality) end
		p.InFlight=false
		if self.Pending[p.Uid]~=p then return end
		local now=self.O.Now()
		if callOk and ok and type(receipt)=="table" and validId(receipt.SpecimenId) then
			for _,e in ipairs(s.Claimed or {}) do self.O.Encounter:Secure(e,s.ReceiptId) end
			s.Claimed=nil;s.Saving=false;self.Pending[p.Uid]=nil
			self:_setResult(p.Uid,s,{Outcome="Secured",SpecimenId=receipt.SpecimenId,ReceiptId=receipt.ReceiptId or p.ReceiptId,
				SpeciesId=p.SpeciesId,SizeClass=p.SizeClass,Quality=p.Quality,Count=p.Count or 1},nil,now)
			if self.O.OnSecured then pcall(self.O.OnSecured,p.Uid,s.Result) end
		else
			local why=callOk and reasonOf(receipt) or "SavePending"
			if p.Uncertain and not admission and now-p.InitialAt>=120 then
				-- Old immutable ID is retired, never given to another player. If
				-- the remote write succeeded the durable receipt remains theirs.
				for _,e in ipairs(s.Claimed or {}) do self.O.Encounter:Quarantine(e,s.ReceiptId) end
				s.Claimed=nil;s.Saving=false;self.Pending[p.Uid]=nil;self.Sessions[p.Uid]=nil
				return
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
	if a.Phase~="Capture" or sessionKey(a)~=s.SessionId then return self:_miss(uid,s,"SessionChanged",now) end
	local e,why=self:_target(uid,a,s.TargetId)
	if not e then return self:_miss(uid,s,why,now) end
	local species=Catalog.Get(e.SpeciesId)
	local volume=Capture.ToWorld(a.Pose,s.Aim,d,s.ActiveAbility)
	local eligible,whyEligible
	local contact=e.Position
	if species.Boss then eligible,whyEligible=Boss.Window(e,now);contact=Boss.AnchorPoint(e)
	else eligible,whyEligible=Capture.Eligible(species,e,now,s.FrameId) end
	if not eligible then return self:_miss(uid,s,whyEligible,now) end
	local hit,q=Capture.InVolume(volume,contact)
	if not hit then return self:_miss(uid,s,"MissedVolume",now) end
	if not self.O.ClearPath(a.Pose.Position,contact,e,a) then return self:_miss(uid,s,"Obstructed",now) end
	local can,reason=self:_capacity(uid,s,species)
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
	if not self.O.Encounter:Claim(e,receiptId) then return self:_miss(uid,s,"Unavailable",now) end
	s.Claimed={e};s.ReceiptId=receiptId;s.Quality=Capture.Quality(q)
	if d.Kind=="Scoop" and e.SchoolId then
		for _,other in ipairs(self.O.Encounter:Search(uid,volume.Center,a.WaterType,12,20,false)) do
			if #s.Claimed>=7 then break end
			if other~=e and other.SchoolId==e.SchoolId and other.SpeciesId==e.SpeciesId and
				Capture.Eligible(species,other,now,s.FrameId) and Capture.InVolume(volume,other.Position) and
				self.O.ClearPath(a.Pose.Position,other.Position,other,a) and self.O.Encounter:Claim(other,receiptId)
			then table.insert(s.Claimed,other) end
		end
		if #s.Claimed>1 then s.Count=#s.Claimed end
	end
	s.Phase="RETRIEVING";s.PhaseEndsAt=now+d.Retrieve;s.Reason=nil
	return true
end
function Service:Handle(uid,payload)
	if not self.Live or type(uid)~="number" or uid~=uid or uid<=0 or uid%1~=0 or uid==math.huge or type(payload)~="table" then return false,"InvalidRequest" end
	local now=self.O.Now()
	if not self:_budget(uid,now) then return false,"RateLimited" end
	local a=self.O.Vehicle:GetState(uid)
	local s=self:_merc(uid,a)
	if not s then return false,"NotInFlight" end
	if payload.SessionId~=s.SessionId or not seqValid(payload.Sequence) or payload.Sequence<=s.Sequence then return false,"StaleRequest" end
	if self.Pending[uid] then return false,"SecuringPod" end
	local action=payload.Action
	if action~="Sonar" and action~="Enter" and action~="Aim" and action~="Grab" and action~="Cancel" and action~="Reel" then return false,"InvalidAction" end
	s.Sequence=payload.Sequence
	local d=device(s)
	if action=="Reel" then
		if s.Phase~="TETHER" or not s.Tether or not Boss.SetIntent(s.Tether,payload.Intent,now) then return false,"InvalidTetherInput" end
		return true
	elseif action=="Sonar" then
		if now<s.NextSonarAt then return false,"SonarCooling" end
		s.NextSonarAt=now+5
		local range=a.SonarRange or 90
		s.Sonar={}
		local hasPebblefin=false
		for _,e in ipairs(self.O.Encounter:Search(uid,a.Pose.Position,a.WaterType,math.clamp(range,30,150),16,false)) do
			if e.SpeciesId=="PEBBLEFIN" then hasPebblefin=true end
			local v=e.Position-a.Pose.Position
			local bin=math.max(8,math.floor(v.Magnitude/8+.5)*8)
			-- Approximate bearing, never precise capture coordinates from sonar.
			local yaw=math.atan2(v.X,v.Z);yaw=math.floor(yaw/(math.pi/6)+.5)*(math.pi/6)
			local y=math.clamp(math.floor(v.Y/12+.5)*12,-bin,bin)
			local h=math.sqrt(math.max(0,bin*bin-y*y))
			table.insert(s.Sonar,{Hint=Catalog.Get(e.SpeciesId).Rarity,Distance=bin,Bearing=V.new(math.sin(yaw)*h,y,math.cos(yaw)*h),ExpiresAt=now+6})
		end
		if self.O.OnSonar then pcall(self.O.OnSonar,uid,{SessionId=s.SessionId,Sequence=s.Sequence,HasPebblefin=hasPebblefin,Count=#s.Sonar}) end
		return true
	elseif action=="Cancel" then
		if s.Phase=="IDLE" then return true end
		if s.Phase=="TETHER" then return false,"TetherAttached" end
		return self:_reset(uid,s,nil)
	elseif action=="Enter" then
		if s.Phase~="IDLE" and s.Phase~="RESULT" and s.Phase~="MISSED" then return false,"Busy" end
		if s.Phase=="MISSED" and now<s.PhaseEndsAt then return false,"Retracting" end
		if not validId(payload.TargetId) then return false,"InvalidTarget" end
		local e,why=self:_target(uid,a,payload.TargetId)
		if not e then return false,why end
		local species=Catalog.Get(e.SpeciesId)
		local can,reason=self:_capacity(uid,s,species)
		if not can then return false,reason end
		local contact=e.Position
		if species.Boss then
			if e.PrivateOwner~=uid or not self.O.Aquarium.CanStartMiremaw or not self.O.Aquarium:CanStartMiremaw(uid,s.PlotGeneration) then return false,"BossLocked" end
			s.BossMode=e.BossProgress<2 and "Tether" or "Containment"
			d=device(s);contact=Boss.AnchorPoint(e)
		else s.BossMode=nil;d=device(s) end
		if (contact-a.Pose.Position).Magnitude>d.Reach+d.Radius.Magnitude+4 then return false,"OutsideReach" end
		if not self.O.ClearPath(a.Pose.Position,contact,e,a) then return false,"Obstructed" end
		local moved=self:_mode(uid,s,true)
		if moved==false then return false,"CaptureModeUnavailable" end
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
		local can,reason=self:_capacity(uid,s,Catalog.Get(e.SpeciesId))
		if not can then return false,reason end
		-- Actual eligibility and contact are checked only at the later close
		-- frame. The fish moves naturally after deploying; no RNG on contact.
		s.Phase="DEPLOY";s.PhaseEndsAt=now+d.Deploy;s.Reason=nil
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
		result=Boss.Step(s.Tether,now,lock)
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
	for _,p in pairs(self.Pending) do self:_trySave(p) end
	for _,uid in ipairs(uidList or {}) do
		local a=self.O.Vehicle:GetState(uid);local s=self:_merc(uid,a)
		if self.O.Encounter.EnsureBoss then
			local eligible=false
			if s and a.FrameId=="KRAKEN-04" and self.O.Aquarium.CanStartMiremaw then
				eligible=self.O.Aquarium:CanStartMiremaw(uid,s.PlotGeneration)==true
			end
			self.O.Encounter:EnsureBoss(uid,a,eligible)
		end
		if s and not self.Pending[uid] then
			if s.Phase=="TETHER" then self:_stepTether(uid,a,s,now)
			elseif s.Phase=="DEPLOY" and now>=s.PhaseEndsAt then self:_close(uid,a,s,now)
			elseif s.Phase=="RETRIEVING" and now>=s.PhaseEndsAt then self:_commit(uid,s)
			elseif s.Phase=="MISSED" and now>=s.PhaseEndsAt then
				if a.Phase=="Capture" and self.O.Encounter:CanSee(uid,self.O.Encounter:Get(s.TargetId)) then
					s.Phase="AIM";s.Reason=nil
				else self:_reset(uid,s,nil) end
			elseif s.Phase=="RESULT" and now>=s.PhaseEndsAt then self:_reset(uid,s,nil)
			elseif (s.Phase=="AIM" or s.Phase=="DEPLOY" or s.Phase=="RETRIEVING") and a.Phase~="Capture" then
				self:_reset(uid,s,"CaptureExited")
			end
		end
	end
end
function Service:Snapshot(uid)
	local a=self.O.Vehicle:GetState(uid)
	local s=self:_merc(uid,a)
	if not s then return {Phase="IDLE",ServerTime=self.O.Now(),CaptureEnabled=false,Reason="NotInFlight"} end
	local now=self.O.Now();local d=device(s)
	local e=self.O.Encounter:Get(s.TargetId)
	local target=self.O.Encounter:CanSee(uid,e) and Rules.Snapshot(e) or nil
	if target and Catalog.Get(e.SpeciesId).Boss then target.AnchorPoint=Boss.AnchorPoint(e);target.Restraint=2-e.BossProgress end
	local owner=self.O.Aquarium:GetOwnerState(uid)
	local volume=s.Aim and Capture.ToWorld(a.Pose,s.Aim,d,s.ActiveAbility) or nil
	local enabled=false;local reason=s.Reason
	if s.Phase=="AIM" and e then
		local eligible,why
		if Catalog.Get(e.SpeciesId).Boss then eligible,why=Boss.Window(e,now) else eligible,why=Capture.Eligible(Catalog.Get(e.SpeciesId),e,now,s.FrameId) end
		local cap,capReason=self:_capacity(uid,s,Catalog.Get(e.SpeciesId))
		enabled=eligible and cap
		if not enabled then reason=not cap and capReason or why end
	end
	local creatures=self.O.Encounter:Visible(uid,a.Pose.Position,a.WaterType)
	for _,c in ipairs(creatures) do if c.SpeciesId=="MIREMAW" then local real=self.O.Encounter:Get(c.Id);c.AnchorPoint=Boss.AnchorPoint(real) end end
	local sonar={}
	for _,b in ipairs(s.Sonar) do if now<b.ExpiresAt then table.insert(sonar,b) end end
	return {SessionId=s.SessionId,ServerTime=now,Phase=s.Phase,FrameId=s.FrameId,Target=target,Volume=volume,
		Creatures=creatures,CaptureEnabled=enabled,Reason=reason,
		PhaseEndsAt=s.PhaseEndsAt,Result=s.Result,Sonar=sonar,SonarReadyAt=s.NextSonarAt,
		PodCount=owner and owner.PodCount or 0,PodCapacity=owner and owner.PodCapacity or d.Capacity,LargePodCount=owner and owner.LargePodCount or 0,LargePodCapacity=owner and owner.LargePodCapacity or d.LargeCapacity or 0,
		Saving=s.Saving==true,Sequence=s.Sequence,LocalAim=s.Aim,BossMode=s.BossMode,Tether=Boss.Snapshot(s.Tether)}
end
function Service:RemovePlayer(uid)
	-- A pending durable write retains its server claim. Otherwise the attempt
	-- was never sealed and it can safely be released on disconnect.
	local s=self.Sessions[uid]
	if s and not self.Pending[uid] then self:_reset(uid,s,"Disconnected");self.Sessions[uid]=nil end
	self.RequestBudget[uid]=nil
end
return Service
