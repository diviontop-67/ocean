--!nonstrict
-- Sole server state owner for V1.2 arcade submarine movement/lifecycle.
-- No remote, Instance construction, persistence or clock side effects here:
-- those trusted adapters are injected by the single bootstrap.
local function shared(name)
	if script and script.Parent then
		local sibling=script.Parent:FindFirstChild(name)
		if sibling then return require(sibling) end
		return require(game:GetService("ReplicatedStorage"):WaitForChild("SubmarineShared"):WaitForChild(name))
	end
	return require("./"..name)
end
local C=shared("SubmarineConfig")
local F=shared("SubmarineFlightMath")
local P=shared("SubmarineInputProtocol")

local Service={}
Service.__index=Service
local MOD=4294967296
local ACTIVE={Flight=true,Capture=true}
local ACTIONS={Board=true,Dock=true,AutoStabilise=true,ReLevel=true,UseAbility=true,SearchLight=true}
local function finite(x)return type(x)=="number"and x==x and math.abs(x)<math.huge end
local function uint(x)return finite(x)and x>=0 and x<MOD and x==math.floor(x)end
local function uidValid(uid)return finite(uid)and uid==math.floor(uid)and uid~=0 end -- Studio may have negative synthetic UserIds
local function safe(fn,...)
	if type(fn)~="function"then return false,nil end
	return pcall(fn,...)
end
local function newer(a,b)
	if b==nil then return true end
	local delta=(a-b)%MOD;return delta>0 and delta<MOD*.5
end

-- Required deps: Now, WorldSessionId, DockPose(uid,plot,frame,preference)
-- -> CFrame/Region; RegionAt(position), FilterMotion(uid,frame,old,new),
-- CreateVehicle(uid,frame,pose,id,generation) -> {Root}, MoveVehicle(handle,pose),
-- DestroyVehicle(handle), CurrentAdmission(uid,plotGeneration), CanBoard,
-- OnBoard/OnExit, PublishState/PublishResult. Callbacks used in Step MUST
-- be non-yielding (save/unload handoffs schedule their own durable work).
function Service.new(deps)
	assert(type(deps)=="table"and type(deps.Now)=="function","trusted clock required")
	assert(type(deps.WorldSessionId)=="string"and #deps.WorldSessionId>0 and #deps.WorldSessionId<=128,"world identity required")
	for _,key in ipairs({"DockPose","RegionAt","FilterMotion","CreateVehicle","MoveVehicle","DestroyVehicle","CurrentAdmission","CanBoard","OnBoard","OnExit"})do
		assert(type(deps[key])=="function","missing trusted submarine adapter "..key)
	end
	local self=setmetatable({},Service)
	self.Deps=deps;self.WorldSessionId=deps.WorldSessionId;self.Owners={};self.Plots={};self.Generations={}
	self.Count=0;self.Accumulator=0;self.PublishAccumulator=0;self.Destroyed=false
	self.Stats={Steps=0,RejectedMotion=0,AcceptedInput=0,RejectedInput=0,ExpiredInput=0,Admissions=0,Removals=0}
	return self
end
function Service:_now()return self.Deps.Now()end
function Service:_admitted(s)
	if self.Destroyed or s==nil then return false end
	local ok,value=safe(self.Deps.CurrentAdmission,s.Uid,s.PlotGeneration,s.PlotId)
	return ok and value==true
end
function Service:_current(uid,generation)
	local s=self.Owners[uid]
	if s==nil or s.Generation~=generation or not self:_admitted(s)then return nil end
	return s
end
function Service:_bump(s)
	s.Revision+=1
end
function Service:_neutral(s,now)
	P.reset(s.Lease,now);self:_bump(s)
end
function Service:_phase(s,phase,now)
	if s.Phase==phase then return end
	s.Phase=phase;self:_neutral(s,now);s.Motion.RelevelTarget=nil;s.BlockReason=nil
	if not ACTIVE[phase] then s.Modifiers={};s.CreatureHold=nil;s.ImpactVelocity=nil;s.ImpactUntil=0;s.ActiveAbility=nil;s.AbilityEndsAt=0
	elseif phase~="Capture"and s.ActiveAbility and C.Abilities[s.ActiveAbility].CaptureOnly then s.ActiveAbility=nil;s.AbilityEndsAt=0 end
	safe(self.Deps.OnPhaseChanged,s.Uid,s.Generation,phase)
end
function Service:_region(position)
	local ok,r=safe(self.Deps.RegionAt,position)
	if not ok or type(r)~="table"or type(r.Id)~="string"or type(r.WaterType)~="string"then return nil end
	return r
end
function Service:_depth(position)
	return math.max(0,(C.SeaY-position.Y)*C.DepthMetersPerStud)
end
function Service:_canDock(s)
	return ACTIVE[s.Phase]==true and (s.Motion.Pose.Position-s.DockPose.Position).Magnitude<=C.DockRadius
		and s.Motion.Velocity.Magnitude<=C.DockMaxSpeed
end
function Service:_canBoard(s)
	if s.Phase~="Docked"then return false,"OwnDockBoardingRequired"end
	if s.DockBusy then return false,"DockBusy"end
	if not self:_admitted(s)then return false,"AdmissionUnavailable"end
	local ok,value,reason=safe(self.Deps.CanBoard,s.Uid,s.PlotId,s.DockPose,s.Frame.Id,s.Handle)
	if not ok then return false,"BoardingUnavailable"end
	if value~=true then return false,type(reason)=="string"and reason or "OwnDockBoardingRequired"end
	return true,nil
end
function Service:_snapshot(s)
	local region=self:_region(s.Motion.Pose.Position)
	local canBoard,boardReason=self:_canBoard(s)
	local leaseActive=ACTIVE[s.Phase]==true and s.Lease.ReceivedAt~=nil and self:_now()-s.Lease.ReceivedAt<=s.Lease.Seconds
	local drive=if leaseActive then math.clamp(Vector3.new(s.Lease.Input.Strafe,s.Lease.Input.Heave,s.Lease.Input.Surge).Magnitude,0,1)else 0
	return table.freeze({
		OwnerUserId=s.Uid,WorldSessionId=self.WorldSessionId,VehicleId=s.VehicleId,
		Generation=s.Generation,InputEpoch=s.Lease.Epoch,Revision=s.Revision,
		FrameId=s.Frame.Id,Phase=s.Phase,Pose=s.Motion.Pose,Position=s.Motion.Pose.Position,
		Velocity=s.Motion.Velocity,DriveActivity=drive,DriveSurge=if leaseActive then s.Lease.Input.Surge else 0,RegionId=if region then region.Id else "Unknown",
		WaterType=if region then region.WaterType else "Unknown",DepthMeters=self:_depth(s.Motion.Pose.Position),
		Hull=s.Hull,Shield=s.Shield,HullMax=s.Frame.Hull,ShieldMax=s.Frame.Shield,
		SonarRange=s.Frame.SonarRange or 90,RoleScale=s.Frame.RoleScale or 1,OrdinaryCapacity=s.Frame.OrdinaryCapacity,LargeCapacity=s.Frame.LargeCapacity,PressureResistance=s.Frame.PressureResistance or 0,
		AutoStabilise=s.AutoStabilise,SearchLightBright=s.SearchLightBright,DockId=s.PlotId,CanBoard=canBoard,BoardReason=boardReason,CanDock=self:_canDock(s),
		DockDistance=(s.Motion.Pose.Position-s.DockPose.Position).Magnitude,DockPosition=s.DockPose.Position,DockBusy=s.DockBusy==true,
		LastAckSequence=s.Lease.Sequence,BlockReason=s.BlockReason,
		CrashSequence=s.CrashSequence,CrashEndsAt=s.CrashEndsAt,LastRecovery=s.LastRecovery,
		ExpeditionId=s.ExpeditionId,CrashRecoveryId=s.CrashRecoveryId,CrashRecoveryPending=s.CrashRecoveryId~=nil,
		Ability=s.Frame.Ability,ActiveAbility=if s.ActiveAbility and self:_now()<s.AbilityEndsAt then s.ActiveAbility else nil,
		AbilityEndsAt=s.AbilityEndsAt,AbilityReadyAt=s.AbilityReadyAt,
		AbilityReady=ACTIVE[s.Phase]==true and (s.Phase=="Capture"or not C.Abilities[s.Frame.Ability].CaptureOnly) and self:_now()>=s.AbilityReadyAt,
	})
end
function Service:GetState(uid)
	local s=self.Owners[uid];return if s and self:_admitted(s)then self:_snapshot(s)else nil
end
function Service:GetAllStates()
	local out={}
	for _,s in pairs(self.Owners)do if self:_admitted(s)then out[#out+1]=self:_snapshot(s)end end
	table.sort(out,function(a,b)return a.OwnerUserId<b.OwnerUserId end)
	return out
end
-- Server-only read projections for bookkeeping. Match GetAllStates'
-- ordering and live admission gate without building pilot/region DTOs.
function Service:GetAdmittedOwnerIds()
	local out={}
	for uid,s in pairs(self.Owners)do if self:_admitted(s)then out[#out+1]=uid end end
	table.sort(out)
	return out
end
function Service:GetCurrentRoot(uid)
	local s=self.Owners[uid]
	return if s and self:_admitted(s)then s.Handle.Root else nil
end
function Service:GetVehicleRoot(uid,generation)
	local s=self:_current(uid,generation)
	return if s then s.Handle.Root else nil
end
function Service:GetPlotGeneration(uid,generation)
	local s=self:_current(uid,generation);return if s then s.PlotGeneration else nil
end
function Service:IsActive(uid,generation)
	local s=self:_current(uid,generation);return s~=nil and ACTIVE[s.Phase]==true
end
function Service:CanCapture(uid,generation)
	local s=self:_current(uid,generation);return s~=nil and s.Phase=="Capture" and s.Hull>0
end
function Service:IsDocked(uid,generation)
	local s=self:_current(uid,generation)
	return s~=nil and s.Phase=="Docked"
		and (s.Motion.Pose.Position-s.DockPose.Position).Magnitude<=.15 and s.Motion.Velocity.Magnitude<=.2
end
function Service:_publish(s)
	if self:_admitted(s)then self:_bump(s);safe(self.Deps.PublishState,s.Uid,self:_snapshot(s))end
end
function Service:_result(s,requestId,ok,reason)
	local result={RequestId=requestId,Ok=ok,Reason=reason,Generation=s.Generation,
		InputEpoch=s.Lease.Epoch,Revision=s.Revision,WorldSessionId=self.WorldSessionId}
	safe(self.Deps.PublishResult,s.Uid,result)
	return ok,reason,result
end
function Service:_nextGeneration(uid)
	local nextValue=((self.Generations[uid]or 0)+1)%MOD
	if nextValue==0 then nextValue=1 end
	return nextValue
end
-- Actual leased, owned profile modifiers (the base catalog is immutable).
-- Never let malformed tuning expand the conservative flight bounds.
function Service:_tunedFrame(uid,plotGen,id)
	local base=C.getFrame(id);if not base then return nil end
	if type(self.Deps.FrameTuning)~="function"then return base end
	local ok,t=safe(self.Deps.FrameTuning,uid,plotGen,id)
	if not ok or type(t)~="table"then return nil end
	local function ranged(name,lo,hi)local x=t[name];if not finite(x)or x<lo or x>hi then return nil end;return x end
	local accel=ranged("AccelerationScale",1,1.20);local turn=ranged("TurnScale",.90,1)
	local role=ranged("RoleScale",1,1.26);local shield=ranged("ShieldBonus",0,20)
	local hull=ranged("HullBonus",0,26);local sonar=ranged("SonarRange",90,116)
	local pod=ranged("OrdinaryPodBonus",0,3);local pressure=ranged("PressureResistance",0,.35)
	if not accel or not turn or not role or not shield or not hull or not sonar or not pod or pod%1~=0 or not pressure then return nil end
	if id~="KRAKEN-04"and (hull~=0 or pressure~=0)then return nil end
	local frame=table.clone(base)
	-- Frame rank/level's one capture-role modifier is consumed only by
	-- CaptureService. It must not secretly buff every movement axis.
	frame.RoleScale=role
	frame.Accel=base.Accel*accel
	frame.TurnAccel=base.TurnAccel*turn
	frame.YawRate=base.YawRate*turn;frame.PitchRate=base.PitchRate*turn;frame.RollRate=base.RollRate*turn
	frame.Hull=base.Hull+hull;frame.Shield=base.Shield+shield
	frame.SonarRange=sonar;frame.OrdinaryCapacity=base.OrdinaryCapacity+pod;frame.PressureResistance=pressure
	return table.freeze(frame)
end
function Service:RefreshFrameTuning(uid,generation)
	local s=self:_current(uid,generation)
	if not s or s.Phase~="Docked"or s.DockBusy or not self:IsDocked(uid,generation)then return false,"DockRequired"end
	local frame=self:_tunedFrame(uid,s.PlotGeneration,s.Frame.Id)
	if not frame then return false,"FrameTuningUnavailable"end
	s.Frame=frame;s.Hull=frame.Hull;s.Shield=frame.Shield;self:_bump(s);self:_publish(s)
	return true,"Applied"
end
function Service:_prepare(uid,admission,frameId,preference)
	local frame=self:_tunedFrame(uid,admission.Generation,frameId)
	if not frame then return nil,"FrameTuningUnavailable" end
	-- The actual selected, owned frame comes from the trusted profile.
	local ok,owned=safe(self.Deps.OwnsFrame,uid,admission.Generation,frameId)
	if not ok or owned~=true then return nil,"FrameNotOwned" end
	local got,dockPose=safe(self.Deps.DockPose,uid,admission.PlotId,frame,preference)
	if not got or not F.finitePose(dockPose)then return nil,"DockUnavailable" end
	local region=self:_region(dockPose.Position)
	if not region then return nil,"InvalidDockRegion" end
	local allowed,why=C.canOccupy(frame,region.WaterType,self:_depth(dockPose.Position),region.DeepPressure)
	if not allowed then return nil,why end
	local generation=self:_nextGeneration(uid)
	local id=self.WorldSessionId..":"..tostring(uid)..":"..tostring(generation)
	local made,handle=safe(self.Deps.CreateVehicle,uid,frame,dockPose,id,generation)
	if not made or type(handle)~="table"or handle.Root==nil then return nil,"VehicleUnavailable" end
	local now=self:_now()
	local prefOk,stabilise=safe(self.Deps.AutoStabilisePreference,uid,admission.Generation)
	local pendingOk,recovery=safe(self.Deps.PendingCrashRecovery,uid,admission.Generation)
	local recoveryId=if pendingOk and type(recovery)=="string"and #recovery<=128 then recovery else nil
	return {
		Uid=uid,PlotId=admission.PlotId,PlotGeneration=admission.Generation,
		Generation=generation,VehicleId=id,Handle=handle,Frame=frame,DockPose=dockPose,
		Motion=F.new(dockPose),Lease=P.new(generation,now,C.MaxReceiveRate,C.InputLeaseSeconds),
		Phase="Docked",Revision=1,Hull=frame.Hull,Shield=frame.Shield,
		LastDamageAt=-math.huge,AutoStabilise=if prefOk and type(stabilise)=="boolean"then stabilise else true,SearchLightBright=true,Modifiers={},
		ActiveAbility=nil,AbilityEndsAt=0,AbilityReadyAt=0,ImpactVelocity=nil,ImpactUntil=0,
		ActionLast=nil,ActionReceipt=nil,ActionWindowAt=now,ActionCount=0,
		DockBusy=recoveryId~=nil,DockSerial=0,DockReceipt=nil,BlockReason=nil,CrashSequence=0,CrashEndsAt=0,LastRecovery=if recoveryId then "Crash"else nil,
		ExpeditionSerial=0,ExpeditionId=nil,CrashRecoveryId=recoveryId,
	},nil
end
function Service:Admit(uid,admission,frameId,preference)
	if self.Destroyed or not uidValid(uid)or type(admission)~="table"or not uint(admission.Generation)
		or not table.find(C.PlotIds,admission.PlotId)then return false,"InvalidAdmission" end
	local existing=self.Owners[uid]
	if existing then
		if existing.PlotGeneration==admission.Generation and existing.PlotId==admission.PlotId and self:_admitted(existing)then
			return true,"AlreadyAdmitted",self:_snapshot(existing)
		end
		return false,"ExistingAdmission"
	end
	if self.Count>=C.MaxPlayers or self.Plots[admission.PlotId]~=nil then return false,"ServerFullOrPlotOccupied" end
	local current,valid=safe(self.Deps.CurrentAdmission,uid,admission.Generation,admission.PlotId)
	if not current or valid~=true then return false,"InvalidAdmission" end
	local s,why=self:_prepare(uid,admission,frameId or C.DefaultFrame,preference)
	if not s then return false,why end
	-- Creation is synchronous; confirm actual still-admitted owner before
	-- publishing the vehicle. Failed race never leaves an orphan model.
	if not self:_admitted(s) or self.Owners[uid] or self.Plots[s.PlotId] or self.Count>=C.MaxPlayers then
		safe(self.Deps.DestroyVehicle,s.Handle);return false,"AdmissionChanged"
	end
	self.Owners[uid]=s;self.Plots[s.PlotId]=uid;self.Count+=1
	self.Generations[uid]=s.Generation;self.Stats.Admissions+=1
	self:_publish(s)
	return true,"Admitted",self:_snapshot(s)
end
-- Only trusted aquarium selection after actual dock/profile transaction.
function Service:SetFrame(uid,generation,frameId,preference)
	local old=self:_current(uid,generation)
	if not old or old.Phase~="Docked"or old.DockBusy or not self:IsDocked(uid,generation)then return false,"DockRequired" end
	local s,why=self:_prepare(uid,{PlotId=old.PlotId,Generation=old.PlotGeneration},frameId,preference)
	if not s then return false,why end
	if self:_current(uid,generation)~=old then safe(self.Deps.DestroyVehicle,s.Handle);return false,"AdmissionChanged" end
	s.AutoStabilise=old.AutoStabilise;s.SearchLightBright=old.SearchLightBright;s.AbilityReadyAt=old.AbilityReadyAt
	self.Owners[uid]=s;self.Generations[uid]=s.Generation
	safe(self.Deps.DestroyVehicle,old.Handle);self:_publish(s)
	return true,"Selected",self:_snapshot(s)
end
function Service:HandleInput(uid,payload)
	local s=self.Owners[uid]
	if not s then self.Stats.RejectedInput+=1;return false,"NoVehicle" end
	local ok,why=P.accept(s.Lease,payload,self:_admitted(s)and ACTIVE[s.Phase]==true,self:_now())
	if ok then self.Stats.AcceptedInput+=1 else self.Stats.RejectedInput+=1 end
	return ok,why
end
function Service:HandleRelease(uid,generation,epoch)
	local s=self.Owners[uid]
	if not s then return false,"NoVehicle" end
	local ok,why=P.release(s.Lease,generation,epoch,self:_admitted(s)and ACTIVE[s.Phase]==true,self:_now())
	if ok then self:_bump(s);self:_publish(s)end
	return ok,why
end
function Service:SetCaptureMode(uid,generation,enabled)
	local s=self:_current(uid,generation)
	if not s or type(enabled)~="boolean"or not ACTIVE[s.Phase]then return false,"FlightRequired" end
	local wanted=if enabled then "Capture"else "Flight"
	if s.Phase~=wanted then
		self:_phase(s,wanted,self:_now());self:_publish(s)
	end
	return true,"Ok"
end
function Service:_startDockTransaction(s,reason)
	s.DockSerial+=1
	s.DockReceipt=s.VehicleId..":dock:"..tostring(s.DockSerial)
	-- M1 adapter may have no economic transaction; production must inject
	-- OnDocked and later acknowledge completion with exact receipt.
	s.DockBusy=type(self.Deps.OnDocked)=="function"
	if s.DockBusy then
		local ok,accepted=safe(self.Deps.OnDocked,s.Uid,s.Generation,s.PlotGeneration,s.DockReceipt,reason,s.ExpeditionId,s.CrashSequence)
		if not ok or accepted==false then s.DockBusy=true end
	end
	self:_bump(s)
end
function Service:RecoverDockPods(uid,generation)
	local s=self:_current(uid,generation)
	if not s or not self:IsDocked(uid,generation)or s.DockBusy or s.LastRecovery=="Crash"then return false,"DockRequired"end
	self:_startDockTransaction(s,"RecoveredPods");self:_publish(s);return true,"Pending"
end
function Service:CompleteDockTransaction(uid,generation,receipt,ok)
	local s=self:_current(uid,generation)
	if not s or s.Phase~="Docked"or receipt~=s.DockReceipt or type(ok)~="boolean"then return false,"StaleDock" end
	if ok and s.CrashRecoveryId~=nil then return false,"CrashRecoveryPending"end
	-- Failed durable delivery stays visibly pending; sealed pods remain safe
	-- in the owner profile, no invented unload success or double credit.
	s.DockBusy=not ok;self:_bump(s);self:_publish(s);return true,"Ok"
end
-- The durable crash decision may outlive the crashed vehicle and
-- reconnect. Only a server-confirmed matching choice unlocks boarding.
function Service:MarkCrashRecovery(uid,generation,dockReceipt,recoveryId)
	local s=self:_current(uid,generation)
	if not s or s.Phase~="Docked"or s.DockReceipt~=dockReceipt or type(recoveryId)~="string"or #recoveryId<1 or #recoveryId>128 then return false,"StaleCrashRecovery"end
	s.DockBusy=true;s.CrashRecoveryId=recoveryId;self:_bump(s);self:_publish(s)
	return true,"RecoveryPending"
end
function Service:ResolveCrashRecovery(uid,generation,recoveryId)
	local s=self:_current(uid,generation)
	if not s or s.Phase~="Docked"or s.CrashRecoveryId~=recoveryId or type(recoveryId)~="string"then return false,"StaleCrashRecovery"end
	s.CrashRecoveryId=nil;s.DockBusy=false;s.DockReceipt=nil;self:_bump(s);self:_publish(s)
	return true,"RecoveryResolved"
end
function Service:_atDock(s,reason)
	local moved,accepted=safe(self.Deps.MoveVehicle,s.Handle,s.DockPose)
	if not moved or accepted~=true then s.BlockReason="DockUnavailable";self:_publish(s);return false end
	s.Motion=F.new(s.DockPose);s.Hull=s.Frame.Hull;s.Shield=s.Frame.Shield;s.LastDamageAt=-math.huge
	self:_phase(s,"Docked",self:_now())
	safe(self.Deps.OnExit,s.Uid,s.Handle,self:_snapshot(s),reason)
	self:_startDockTransaction(s,if s.LastRecovery=="Crash"then "Crash"else reason);self:_publish(s);return true
end
-- Genuine zero-hull incident: input dies immediately; the actual
-- authoritative carrier follows a short bounded sink before the same
-- idempotent safe dock transaction. No preview teleport or extra damage.
function Service:StartCrash(uid,generation,reason)
	local s=self:_current(uid,generation)
	if not s or not ACTIVE[s.Phase]or s.Hull>0 then return false,"CrashNotRequired"end
	s.CrashSequence+=1;s.CrashEndsAt=self:_now()+C.CrashSeconds;s.LastRecovery="Crash"
	s.Motion.Velocity=Vector3.zero;s.Motion.Angular=Vector3.zero
	self:_phase(s,"Crash",self:_now())
	safe(self.Deps.OnEmergency,s.Uid,s.Generation,reason)
	safe(self.Deps.OnCrashStarted,s.Uid,s.Generation,s.PlotGeneration,s.ExpeditionId,s.CrashSequence)
	self:_publish(s);return true,"CrashStarted"
end
function Service:EmergencyRecall(uid,generation,reason)
	local s=self:_current(uid,generation)
	if not s or s.Phase=="Docked"or s.Phase=="Recall"then return false,"NotUnderway" end
	self:_phase(s,"Recall",self:_now())
	safe(self.Deps.OnEmergency,s.Uid,s.Generation,reason)
	-- Explicit game emergency recall is deliberately a safe dock transition,
	-- not ordinary control or a client-requestable movement shortcut.
	return self:_atDock(s,"EmergencyRecall"),"RecallRequested"
end
function Service:ApplyDamage(uid,generation,amount,reason)
	local s=self:_current(uid,generation)
	if not s or not ACTIVE[s.Phase]or not finite(amount)or amount<=0 or amount>100
		or type(reason)~="string"or #reason>64 or #reason==0 then return false,"InvalidDamage" end
	-- Limited certified environmental hazard resistance, not creature combat immunity.
	if reason=="Whirlpool"or reason=="DeepPressure"then amount*=1-(s.Frame.PressureResistance or 0)end
	local beforeHull=s.Hull;local absorbed=math.min(s.Shield,amount);s.Shield-=absorbed
	s.Hull=math.max(0,s.Hull-(amount-absorbed));s.LastDamageAt=self:_now();self:_bump(s)
	safe(self.Deps.OnDamageApplied,s.Uid,absorbed,beforeHull-s.Hull,reason)
	if s.Hull<=0 then self:StartCrash(uid,generation,reason)else self:_publish(s)end
	return true,"Applied"
end
function Service:SetAutoStabilisePreference(uid,generation,value)
	local s=self:_current(uid,generation)
	if not s or type(value)~="boolean"then return false end
	s.AutoStabilise=value;self:_bump(s);self:_publish(s);return true
end
function Service:GetControlIntent(uid,generation)
	local s=self:_current(uid,generation)
	if not s or not ACTIVE[s.Phase]or not s.Lease.ReceivedAt or self:_now()-s.Lease.ReceivedAt>s.Lease.Seconds then return nil end
	return table.freeze(table.clone(s.Lease.Input))
end
-- Trusted actual creature-hit motion feedback, a small fictional game
-- drift through the same movement sweep, never a position override.
function Service:ApplyImpactDrift(uid,generation,sourcePosition,kind)
	local s=self:_current(uid,generation)
	local allowed={["Creature:Dash"]=true,["Creature:Sweep"]=true}
	if not s or not ACTIVE[s.Phase]or not allowed[kind]or not F.finiteVector(sourcePosition)then return false end
	local d=s.Motion.Pose.Position-sourcePosition
	local horizontal=Vector3.new(d.X,0,d.Z)
	if horizontal.Magnitude<.01 then return false end
	s.ImpactVelocity=horizontal.Unit*2.1+Vector3.new(0,.18,0);s.ImpactUntil=self:_now()+.55
	return true
end
-- Server-only short exclusive fictional encounter hold token. No remote
-- accepts these fields, no arbitrary position, force or rotation request.
local HOLD_BEATS={Hold=0,Clamp=1,Lift=2,Roll=3,Dive=4}
local function holdKey(x,max)
	return type(x)=="string"and #x>=1 and #x<=(max or 128)and string.match(x,"^[%w_./:%-]+$")~=nil
end
local function clearHold(s)
	s.CreatureHold=nil;s.Modifiers.CreatureHold=nil
end
local function liveHold(s,now)
	local h=s.CreatureHold
	if h and (not ACTIVE[s.Phase]or s.Hull<=0 or h.ExpeditionId~=s.ExpeditionId or now>=h.EndsAt)then clearHold(s);return nil end
	return h
end
local function matchingHold(h,exp,target,id)
	return h~=nil and h.ExpeditionId==exp and h.TargetId==target and h.Id==id
end
function Service:BeginCreatureHold(uid,generation,expeditionId,targetId,holdId,endsAt,beat)
	local s=self:_current(uid,generation);local now=self:_now();beat=beat or "Hold"
	if not s or not ACTIVE[s.Phase]or s.Hull<=0 or not holdKey(expeditionId)or expeditionId~=s.ExpeditionId
		or not holdKey(targetId)or not holdKey(holdId)or not finite(endsAt)or endsAt<=now or endsAt-now>5.001
		or(beat~="Hold"and beat~="Clamp")then return false,"InvalidHold"end
	local h=liveHold(s,now)
	if h then
		if matchingHold(h,expeditionId,targetId,holdId)and math.abs(h.EndsAt-endsAt)<1e-5 and h.Boss==(beat=="Clamp")then return true,"AlreadyHeld"end
		return false,"AlreadyHeld"
	end
	-- Same original balanced movement modifier, now tied to exact
	-- expedition and unique attack instead of a replaceable generic alias.
	local applied=self:ApplyMovementModifier(uid,generation,"CreatureHold",.55,endsAt)
	if not applied then return false,"HoldUnavailable"end
	s.CreatureHold={Id=holdId,TargetId=targetId,ExpeditionId=expeditionId,EndsAt=endsAt,Beat=beat,Boss=beat=="Clamp",
		MotionUntil=if beat=="Clamp"then math.min(endsAt,now+.45)else endsAt}
	return true,"Held"
end
function Service:IsCreatureHoldCurrent(uid,generation,expeditionId,targetId,holdId)
	local s=self:_current(uid,generation)
	return s~=nil and matchingHold(liveHold(s,self:_now()),expeditionId,targetId,holdId)
end
function Service:SetCreatureHoldMotion(uid,generation,expeditionId,targetId,holdId,beat,beatEndsAt)
	local s=self:_current(uid,generation);local now=self:_now()
	local h=s and liveHold(s,now);local order=HOLD_BEATS[beat]
	if not s or not matchingHold(h,expeditionId,targetId,holdId)or not h.Boss or not order or order<1
		or not finite(beatEndsAt)or beatEndsAt<=now or beatEndsAt>h.EndsAt+1e-5 or beatEndsAt-now>1.801 then return false,"StaleHoldBeat"end
	local old=HOLD_BEATS[h.Beat]
	if order<old or (order==old and beatEndsAt>h.MotionUntil+1e-5)then return false,"StaleHoldBeat"end
	-- Correct current phase can skip a missed old beat on a server hitch;
	-- never replay a stale/reversed beat or extend the fixed hold expiry.
	h.Beat=beat;h.MotionUntil=math.min(beatEndsAt,h.EndsAt)
	return true,"BeatAccepted"
end
function Service:ReleaseCreatureHold(uid,generation,expeditionId,targetId,holdId)
	local s=self:_current(uid,generation)
	if not s or not matchingHold(liveHold(s,self:_now()),expeditionId,targetId,holdId)then return false,"StaleHold"end
	clearHold(s);return true,"Released"
end
function Service:ClearMovementModifier(uid,generation,key)
	local s=self:_current(uid,generation)
	if not s or not ACTIVE[s.Phase]or type(key)~="string"then return false end
	if key=="CreatureHold"and liveHold(s,self:_now())then return false,"ExactHoldRequired"end
	s.Modifiers[key]=nil;return true
end
function Service:ApplyMovementModifier(uid,generation,key,scale,expiresAt)
	local s=self:_current(uid,generation);local now=self:_now()
	if not s or not ACTIVE[s.Phase]or type(key)~="string"or #key<1 or #key>64
		or not finite(scale)or scale<.25 or scale>1 or not finite(expiresAt)
		or expiresAt<=now or expiresAt-now>15 then return false,"InvalidModifier" end
	if key=="CreatureHold"and liveHold(s,now)then return false,"ExactHoldRequired"end
	local count=0;for _ in pairs(s.Modifiers)do count+=1 end
	if count>=8 and s.Modifiers[key]==nil then return false,"ModifierCapacity" end
	s.Modifiers[key]={Scale=scale,Expires=expiresAt};return true,"Applied"
end
-- Trusted capture closure/deployment consumes one-use effects once. The
-- service never accepts a client declaration that an ability succeeded.
function Service:ConsumeAbility(uid,generation,name)
	local s=self:_current(uid,generation);local a=C.Abilities[name]
	if not s or not a or not a.SingleUse or s.Phase~="Capture"or s.ActiveAbility~=name or self:_now()>=s.AbilityEndsAt then
		return false,"AbilityUnavailable"
	end
	s.ActiveAbility=nil;s.AbilityEndsAt=0;self:_bump(s);self:_publish(s);return true,"Consumed"
end
function Service:_action(s,action,value,now)
	if action=="Board"then
		if value~=nil then return false,"UnexpectedValue" end
		local ready,reason=self:_canBoard(s)
		if not ready then return false,reason end
		-- Checkpoint recovery can confirm a fleet edit without delivering
		-- its original action response. Always launch with durable tuning.
		local frame=self:_tunedFrame(s.Uid,s.PlotGeneration,s.Frame.Id)
		if not frame then return false,"FrameTuningUnavailable"end
		local ok,accepted,boardReason=safe(self.Deps.OnBoard,s.Uid,s.Handle,self:_snapshot(s))
		if not ok or accepted~=true then return false,if ok and type(boardReason)=="string"then boardReason else "BoardingUnavailable"end
		s.Frame=frame;s.Hull=frame.Hull;s.Shield=frame.Shield
		-- Flight changes are trip-local; each genuinely accepted launch
		-- uses the current durable comfort default, not the previous override.
		local prefOk,stabilise=safe(self.Deps.AutoStabilisePreference,s.Uid,s.PlotGeneration)
		s.AutoStabilise=if prefOk and type(stabilise)=="boolean"then stabilise else true
		s.CrashEndsAt=0;s.LastRecovery=nil;s.ExpeditionSerial+=1;s.ExpeditionId=s.VehicleId..":trip:"..tostring(s.ExpeditionSerial)
		self:_phase(s,"Flight",now);return true,"Boarded"
	elseif action=="Dock"then
		if value~=nil then return false,"UnexpectedValue" end
		if not self:_canDock(s)then return false,"ReturnToOwnDockSlowly" end
		s.DockingAt=now;self:_phase(s,"Docking",now);return true,"Docking"
		elseif action=="AutoStabilise"then
		if type(value)~="boolean"or not ACTIVE[s.Phase]then return false,"FlightRequired" end
		s.AutoStabilise=value;self:_bump(s);return true,"Ok"
	elseif action=="SearchLight"then
		if not ACTIVE[s.Phase]or type(value)~="boolean"then return false,"FlightRequired"end
		s.SearchLightBright=value;self:_bump(s);return true,"Ok"
	elseif action=="UseAbility"then
		if value~=nil or not ACTIVE[s.Phase]then return false,"FlightRequired"end
		-- The authoritative capture phase can reserve an exclusive skill
		-- window. Do not let the separate SubAction remote bypass it.
		if type(self.Deps.CanUseAbility)=="function"then
			local called,allowed=safe(self.Deps.CanUseAbility,s.Uid,s.Generation,s.ExpeditionId)
			if not called or allowed~=true then return false,"CaptureChallengeActive"end
		end
		local id=s.Frame.Ability;local a=C.Abilities[id]
		if not a or (a.CaptureOnly and s.Phase~="Capture")then return false,"CaptureRequired"end
		if now<s.AbilityReadyAt then return false,"AbilityCooling"end
		s.ActiveAbility=id;s.AbilityEndsAt=now+a.Duration;s.AbilityReadyAt=now+a.Cooldown
		self:_bump(s);return true,"Activated"
	elseif action=="ReLevel"then
		if value~=nil or not ACTIVE[s.Phase]then return false,"FlightRequired" end
		s.Motion=F.requestRelevel(s.Motion);self:_bump(s);return true,"Releveling"
	end
	return false,"UnknownAction"
end
function Service:HandleAction(uid,payload)
	local s=self.Owners[uid]
	if not s or not self:_admitted(s)then return false,"NoVehicle" end
	local now=self:_now()
	if now-s.ActionWindowAt>=1 then s.ActionWindowAt=now;s.ActionCount=0 end
	if s.ActionCount>=C.ActionRate then return false,"RateLimited" end
	s.ActionCount+=1
	if type(payload)~="table"or not uint(payload.Generation)or not uint(payload.RequestId)
		or payload.Generation~=s.Generation or type(payload.Action)~="string"or not ACTIONS[payload.Action]then
		return false,"MalformedOrStaleAction"
	end
	for k in pairs(payload)do if k~="Generation"and k~="RequestId"and k~="Action"and k~="Value"then return false,"UnexpectedField" end end
	local requestId=payload.RequestId
	if s.ActionLast==requestId and s.ActionReceipt then
		local receipt=s.ActionReceipt
		safe(self.Deps.PublishResult,uid,receipt);return receipt.Ok,receipt.Reason,receipt
	end
	if not newer(requestId,s.ActionLast)then return false,"StaleAction" end
	local ok,why=self:_action(s,payload.Action,payload.Value,now)
	s.ActionLast=requestId
	local _,_,receipt=self:_result(s,requestId,ok,why)
	s.ActionReceipt=receipt;self:_publish(s);return ok,why,receipt
end

function Service:_move(s,candidate,dt)
	-- World adapter is authoritative for the exact physics collision and
	-- certification/vertical bounds. Fail closed on missing or bad result.
	local ok,filtered=safe(self.Deps.FilterMotion,s.Uid,s.Frame,s.Motion,candidate,dt)
	local maxTravel=(s.Frame.ForwardSpeed+12)*dt+.10
	if not ok or type(filtered)~="table"or not F.finitePose(filtered.Pose)
		or not F.finiteVector(filtered.Velocity)or not F.finiteVector(filtered.Angular)
		or filtered.Velocity.Magnitude>s.Frame.ForwardSpeed+12
		or filtered.Angular.Magnitude>6
		or (filtered.Pose.Position-s.Motion.Pose.Position).Magnitude>maxTravel then
		self.Stats.RejectedMotion+=1;s.Motion.Velocity=Vector3.zero;s.Motion.Angular=Vector3.zero
		return false
	end
	local previousRotation=s.Motion.Pose-s.Motion.Pose.Position
	local nextRotation=filtered.Pose-filtered.Pose.Position
	local _,angle=previousRotation:ToObjectSpace(nextRotation):ToAxisAngle()
	if not finite(angle)or angle>6*dt+.025 then
		self.Stats.RejectedMotion+=1;s.Motion.Velocity=Vector3.zero;s.Motion.Angular=Vector3.zero
		return false
	end
	local region=self:_region(filtered.Pose.Position)
	local can=region and C.canOccupy(s.Frame,region.WaterType,self:_depth(filtered.Pose.Position),region.DeepPressure)
	if not can then
		self.Stats.RejectedMotion+=1;s.Motion.Velocity=Vector3.zero;s.Motion.Angular=Vector3.zero
		return false
	end
	local moved,accepted=safe(self.Deps.MoveVehicle,s.Handle,filtered.Pose)
	if not moved or accepted==false then
		self.Stats.RejectedMotion+=1;s.Motion.Velocity=Vector3.zero;s.Motion.Angular=Vector3.zero
		return false
	end
	s.Motion=filtered
	s.BlockReason=if type(filtered.BlockReason)=="string"and #filtered.BlockReason<=64 then filtered.BlockReason else nil
	self:_bump(s);return true
end
function Service:_stepOwner(s,dt,now)
	if not self:_admitted(s)then return false end
	if type(self.Deps.IsLiving)=="function"and s.Phase~="Docked"and s.Phase~="Recall"then
		local ok,living=safe(self.Deps.IsLiving,s.Uid)
		if not ok or living~=true then self:EmergencyRecall(s.Uid,s.Generation,"AvatarUnavailable");return true end
	end
	if s.ActiveAbility and now>=s.AbilityEndsAt then s.ActiveAbility=nil;s.AbilityEndsAt=0;self:_bump(s);self:_publish(s)end
	if P.tick(s.Lease,now)then self.Stats.ExpiredInput+=1;self:_bump(s);self:_publish(s)end
	if ACTIVE[s.Phase]then
		local h=liveHold(s,now)
		local scale=1
		for key,m in pairs(s.Modifiers)do
			if now>=m.Expires then s.Modifiers[key]=nil else scale=math.min(scale,m.Scale)end
		end
		local ok,current=safe(self.Deps.ExternalCurrent,s.Uid,s.Generation,s.Motion.Pose.Position)
		current=if ok and F.finiteVector(current)then current else Vector3.zero
		if s.ImpactVelocity and now<s.ImpactUntil then current+=s.ImpactVelocity*math.clamp((s.ImpactUntil-now)/.55,0,1)
		else s.ImpactVelocity=nil end
		local rollBias=0
		if h and now<h.MotionUntil then
			-- Small authored virtual current beats. Vertical displacement
			-- always goes through the existing swept world motion, and
			-- pilot input/actual escape remains live through every beat.
			if h.Beat=="Hold"then current+=Vector3.new(0,-1,0)
			elseif h.Beat=="Clamp"then current+=Vector3.new(0,-.7,0)
			elseif h.Beat=="Lift"then current+=Vector3.new(0,2.0,0)
			elseif h.Beat=="Roll"then
				local side=if #h.Id%2==0 then 1 else -1
				local right=s.Motion.Pose.RightVector
				current+=Vector3.new(right.X,0,right.Z)*(.65*side);rollBias=.30*side
			elseif h.Beat=="Dive"then current+=Vector3.new(0,-2.2,0)end
		elseif not h and s.Modifiers.CreatureHold then
			-- Retained server-only ordinary modifier compatibility.
			current+=Vector3.new(0,-1.0,0)
		end
		if s.ActiveAbility=="AnchorLock"then current*=.55;rollBias*=.55 end
		ok=true
		local candidate=F.step(s.Motion,s.Lease.Input,s.Frame,{
			AutoStabilise=s.AutoStabilise,Capture=s.Phase=="Capture",SpeedScale=scale,
			Current=if ok and F.finiteVector(current)then current else Vector3.zero,ExternalRoll=rollBias,
		},dt)
		self:_move(s,candidate,dt)
		if now-s.LastDamageAt>=C.ShieldRechargeDelay and s.Shield<s.Frame.Shield then
			s.Shield=math.min(s.Frame.Shield,s.Shield+C.ShieldRechargePerSecond*dt);self:_bump(s)
		end
	elseif s.Phase=="Crash"then
		if now>=s.CrashEndsAt then
			self:_phase(s,"Recall",now)
			self:_atDock(s,"EmergencyRecall")
		else
			-- This is an actual bounded cosmetic recovery motion through the
			-- same solid/certification sampler as ordinary flight. If a floor
			-- or rating stops descent, remain there before safe recall.
			local candidate=table.clone(s.Motion)
			candidate.Velocity=Vector3.new(0,-C.CrashSinkSpeed,0)
			candidate.Angular=Vector3.new(-.22,0,.10)
			local rotation=CFrame.Angles(-.22*dt,0,.10*dt)
			candidate.Pose=(s.Motion.Pose+candidate.Velocity*dt)*rotation
			self:_move(s,candidate,dt)
		end
	elseif s.Phase=="Recall"then
		self:_atDock(s,"EmergencyRecall")
	elseif s.Phase=="Docking"then
		local candidate,done=F.stepDock(s.Motion,s.DockPose,dt,C.DockAlignSpeed,C.DockAlignAngular)
		local moved=self:_move(s,candidate,dt)
		local _,actualAngle=(s.Motion.Pose-s.Motion.Pose.Position):ToObjectSpace(s.DockPose-s.DockPose.Position):ToAxisAngle()
		if moved and done and (s.Motion.Pose.Position-s.DockPose.Position).Magnitude<.10 and actualAngle<.025 then self:_atDock(s,"Return")
		elseif now-(s.DockingAt or now)>C.DockTimeout then self:_phase(s,"Flight",now);self:_publish(s)end
	end
	return true
end
function Service:Step(rawDt)
	if self.Destroyed or not finite(rawDt)or rawDt<=0 then return end
	local now=self:_now()
	self.Accumulator=math.min(self.Accumulator+rawDt,C.FixedStep*C.MaxSubsteps)
	while self.Accumulator+1e-8>=C.FixedStep do
		self.Accumulator=math.max(0,self.Accumulator-C.FixedStep)
		self.Stats.Steps+=1
		local stale={}
		for uid,s in pairs(self.Owners)do if not self:_stepOwner(s,C.FixedStep,now)then stale[#stale+1]={uid,s.Generation}end end
		for _,q in ipairs(stale)do self:Remove(q[1],q[2],"AdmissionLost")end
		self.PublishAccumulator+=C.FixedStep
		if self.PublishAccumulator+1e-8>=1/C.StateHz then
			self.PublishAccumulator=0
			for _,s in pairs(self.Owners)do self:_publish(s)end
		end
	end
end
function Service:Remove(uid,generation,reason)
	local s=self.Owners[uid]
	if not s or s.Generation~=generation then return false,"StaleRemoval" end
	self.Owners[uid]=nil;self.Plots[s.PlotId]=nil;self.Count-=1
	P.reset(s.Lease,self:_now());self.Stats.Removals+=1
	-- Snapshot need not be currently admitted for the scoped avatar restore.
	safe(self.Deps.OnExit,uid,s.Handle,{Generation=s.Generation,DockId=s.PlotId,VehicleId=s.VehicleId},reason or "Removed")
	safe(self.Deps.DestroyVehicle,s.Handle);safe(self.Deps.OnRemoved,uid,s.PlotGeneration,s.Generation,reason)
	return true,"Removed"
end
function Service:Destroy()
	if self.Destroyed then return end
	local list={};for uid,s in pairs(self.Owners)do list[#list+1]={uid,s.Generation}end
	for _,q in ipairs(list)do self:Remove(q[1],q[2],"Destroy")end
	self.Destroyed=true
end
return Service
