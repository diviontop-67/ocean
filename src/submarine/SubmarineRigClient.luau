--!nonstrict
-- Every client renders the same authoritative capture phase on imported
-- cosmetic Motor6Ds. Transform is local-only, never writes the carrier.
local Rig=if script and script.Parent then require(script.Parent:WaitForChild("SubmarineVisualRig"))else require("./SubmarineVisualRig")
local Aim=if script and script.Parent then require(script.Parent:WaitForChild("SubmarineAimPresentation"))else require("./SubmarineAimPresentation")
local ModuleRig=if script and script.Parent then require(script.Parent:WaitForChild("SubmarineModuleRig"))else require("./SubmarineModuleRig")
local StatusPresentation=if script and script.Parent then require(script.Parent:WaitForChild("SubmarineStatusPresentation"))else require("./SubmarineStatusPresentation")
local Client={};Client.__index=Client
function Client.new(world,run)
	local self=setmetatable({World=world,Run=run,Models={},Elapsed=0,ReducedMotion=false},Client)
	self.Status=StatusPresentation.new(world,function()return self.ReducedMotion end)
	self.Link=run.PreSimulation:Connect(function(dt)self:Update(dt)end)
	return self
end
function Client:_bind(model)
	if model:GetAttribute("TT_V12RigReady")~=true then return nil end
	local root=model:FindFirstChild("SubRoot")
	local data=Rig.Get(model:GetAttribute("TT_V12FrameId"),model:GetAttribute("TT_V12RigAssetRevision"));if not root or not data then return nil end
	local entries={};local nativeLeaves,nativeVisual,nativeIds
 if data.VerifiedStylized or data.InternalAdaptive then
  -- Atomic server visual clone; an incomplete/unloaded client replica
  -- is not ready to expose artist contact until its exact meshes arrive.
  nativeVisual=model:FindFirstChild("AuthoredVisual")
  if not nativeVisual or not nativeVisual:IsA("Model")or nativeVisual:GetAttribute("TT_SubRigAssetSHA256")~=data.AssetSHA256
   or nativeVisual:GetAttribute("TT_SubRigImportVerified")~=true or nativeVisual:GetAttribute("TT_NativeImportRigSHA256")~=data.NativeRigSHA256 then return nil end
  nativeLeaves={};nativeIds={}
  for _,p in ipairs(nativeVisual:GetDescendants())do
   if p:IsA("MeshPart")then
    local id=Rig.NativeStylizedMeshId(p)
    if not data.Meshes[p.Name]or nativeLeaves[p.Name]or not id
     or p.CanCollide or p.CanTouch or p.CanQuery or not p.Massless then return nil end
    nativeLeaves[p.Name]=p;nativeIds[p.Name]=id
   elseif data.InternalAdaptive and (p:IsA("Bone")or p:IsA("LuaSourceContainer")or p:IsA("JointInstance")
    or p:IsA("Constraint")or p:IsA("WeldConstraint")or p:IsA("Animator")or p:IsA("AnimationController")or p:IsA("Humanoid"))then return nil end
  end
  for name in pairs(data.Meshes)do if not nativeLeaves[name]then return nil end end
 end
 for _,name in ipairs(data.Leaves)do
		local motor=root:FindFirstChild("TT_CaptureRig_"..name)
		if not motor or not motor:IsA("Motor6D")or motor.Part0~=root or not motor.Part1 then return nil end
		local rest=motor.C0
		local part=motor.Part1
  local binding=nil;local rigid=nil;local native=nil
  if data.VerifiedStylized then
   if part~=nativeLeaves[name]then return nil end
   rigid=Rig.StylizedBinding(data,name,part,rest);if not rigid then return nil end
   native=rigid
  elseif data.InternalAdaptive then
   if part~=nativeLeaves[name]then return nil end
   native=Rig.NativeAdaptiveBinding(data,name,part,rest);if not native then return nil end
   if data.ScaleLeaves[name]then binding=native end
  end
  entries[name]={Motor=motor,Rest=rest,Offset=data.Nodes[name].IdleRoot:Inverse()*rest,Adaptive=binding,Stylized=rigid,Native=native}
 end
 return {Root=root,Data=data,Entries=entries,Modules={},Revision=nil,NativeLeaves=nativeLeaves,NativeVisual=nativeVisual,NativeIds=nativeIds}
end
local function nativeVisualCurrent(model,x)
 if not x.NativeLeaves then return true end
 local v=x.NativeVisual
 if x.Data.AssetSHA256~=model:GetAttribute("TT_V12RigAssetRevision")or not v or v.Parent~=model then return false end
 if x.Data.InternalAdaptive then
  return v:GetAttribute("TT_SubRigAssetSHA256")==x.Data.AssetSHA256 and v:GetAttribute("TT_SubRigImportVerified")==true
   and v:GetAttribute("TT_NativeImportRigSHA256")==x.Data.NativeRigSHA256
 end
 return true
end
local function resetModule(_,_,b)
	-- ModuleRig binds the actual clone-specific origin object. Reset must
	-- not look up a replacement module's attachment by reused slot name.
	ModuleRig.ResetClient(b)
end
function Client:_updateModules(model,x,now)
	for slot=1,2 do
		local clone=model:FindFirstChild("TT_EquippedCosmetic"..slot)
		local b=x.Modules[slot]
		if b and (b.Clone~=clone or not ModuleRig.IsLive(b))then resetModule(x.Root,slot,b);x.Modules[slot]=nil;b=nil end
		if not b and clone then b=ModuleRig.ClientBinding(x.Root,clone,clone:GetAttribute("TT_ModuleRigId"));x.Modules[slot]=b end
		if b then
			local cue=clone:GetAttribute("TT_ModuleCueId")
			local start,ending=clone:GetAttribute("TT_ModuleCueStart"),clone:GetAttribute("TT_ModuleCueEnd")
			if cue and type(start)=="number"and type(ending)=="number"and now>=start-.10 and now<=math.max(start+.20,ending)then
				local maxSpan=math.max(.20,math.min(ModuleRig.Duration(b.Id),ending-start))
				local ok,roots=ModuleRig.PoseClient(b,math.clamp((now-start)/maxSpan,0,1),if self.ReducedMotion then .45 else 1)
				local origin=ModuleRig.ResolveOrigin(b)
				if ok and roots and roots.EffectOrigin and origin and origin:IsA("Attachment")then origin.CFrame=b.Mount*roots.EffectOrigin end
				b.LastCue=cue
			elseif b.LastCue then
				resetModule(x.Root,slot,b);b.LastCue=nil
			end
		end
	end
end
local function correction(data,locals,target)
 if typeof(target)=="Vector3"then return Aim.Apply(data,locals,target,1)end
 return locals
end
local function isAim(phase,mode)
 return mode~="Tether"and (phase=="AIM"or phase=="DEPLOY"or phase=="CHALLENGE")
end
local function phasePose(x,raw)
 if x.Data.InternalAdaptive then
  local compact=Rig.CompactScales(x.Data)
  if x.Phase~="RETRIEVING"or not x.Grasp then return Rig.Blend(x.Data,x.From,x.To,Rig.Smooth(raw)),compact end
  if not x.Fit then
   if raw<=.25 then return Rig.Blend(x.Data,x.From,x.Grasp,Rig.Smooth(raw/.25)),compact end
   return Rig.Blend(x.Data,x.Grasp,x.To,Rig.Smooth((raw-.25)/.75)),compact
  end
  if raw<=.20 then return Rig.Blend(x.Data,x.From,x.Grasp,Rig.Smooth(raw/.20)),compact end
  local frame=if raw<=.52 then 54+13*(raw-.20)/.32 elseif raw<=.86 then 67+12*(raw-.52)/.34 else 79+4*(raw-.86)/.14
  local locals,scales=Rig.SampleAdaptive(x.Data,frame,x.Fit)
  -- The measured net coordinates are fixed by the carved bay. Correct
  -- only the claw's previous accepted aim, then settle to the exact
  -- measured common handoff before that fish enters the opened basket.
  if frame<65 then
   local blend=1-Rig.Smooth((frame-54)/11)
   for _,name in ipairs({"CaptureYaw","CaptureShoulder","CaptureElbow","CaptureHead"})do
    if locals[name]and x.Grasp[name]then
     local delta=x.Data.Nodes[name].Poses.Closed:Inverse()*x.Grasp[name]
     locals[name]=locals[name]*CFrame.new():Lerp(delta,blend)
    end
   end
  end
  return locals,scales
 end
 if x.Phase~="RETRIEVING"or not x.Grasp then
  return Rig.Blend(x.Data,x.From,x.To,Rig.Smooth(raw))
 end
 -- Only the accepted win enters RETRIEVING. Close the actual gripper,
 -- then fold to its own authored Retrieve pose. Optional future dual
 -- handoff uses its real additional poses, never synthesized net geometry.
 if x.Data.DualNet and x.Handoff and x.NetRetract then
  if raw<=.20 then return Rig.Blend(x.Data,x.From,x.Grasp,Rig.Smooth(raw/.20))
  elseif raw<=.52 then return Rig.Blend(x.Data,x.Grasp,x.Handoff,Rig.Smooth((raw-.20)/.32))
  elseif raw<=.86 then return Rig.Blend(x.Data,x.Handoff,x.NetRetract,Rig.Smooth((raw-.52)/.34))
  else return Rig.Blend(x.Data,x.NetRetract,x.To,Rig.Smooth((raw-.86)/.14))end
 end
 if raw<=.25 then return Rig.Blend(x.Data,x.From,x.Grasp,Rig.Smooth(raw/.25))end
 return Rig.Blend(x.Data,x.Grasp,x.To,Rig.Smooth((raw-.25)/.75))
end
function Client:_update(model,x,now,dt)
 if not nativeVisualCurrent(model,x)then return end
 local phase=model:GetAttribute("TT_V12VisualPhase")or "IDLE"
 local mode=model:GetAttribute("TT_V12VisualBossMode")
 local revision=model:GetAttribute("TT_V12VisualRevision")or 0
 local target=model:GetAttribute("TT_V12VisualAim")
 local aimPhase=isAim(phase,mode)
 local trip=model:GetAttribute("TT_V12VisualExpeditionId")
 local fit=nil
 if x.Data.InternalAdaptive and phase=="RETRIEVING"and mode==nil and type(trip)=="string"and #trip>0 and trip==model:GetAttribute("TT_V12VisualNetTrip")then
  local at=model:GetAttribute("TT_V12VisualPhaseAt")
  local ending=model:GetAttribute("TT_V12VisualPhaseEndsAt")
  local netAt=model:GetAttribute("TT_V12VisualNetClaimAt")
  local netEnd=model:GetAttribute("TT_V12VisualNetClaimEnd")
  if type(at)=="number"and type(ending)=="number"and at==netAt and ending==netEnd
   and ending-at>=.045 and ending-at<=2.5 and now>=at-.20 and now<=ending+.10 then
   fit=Rig.VerifiedAdaptiveScale(model:GetAttribute("TT_V12VisualNetScale"))
  end
 end
 local sameFit=if fit then x.Fit~=nil and (x.Fit-fit).Magnitude<.0001 else x.Fit==nil
 if revision~=x.Revision or phase~=x.Phase or mode~=x.BossMode or (x.Data.InternalAdaptive and (not sameFit or trip~=x.Trip))then
  local at=model:GetAttribute("TT_V12VisualPhaseAt")
  local ending=model:GetAttribute("TT_V12VisualPhaseEndsAt")
  if type(at)~="number"or type(ending)~="number"or at~=at or ending~=ending or at>now+.25 or ending<at then at=now;ending=now+.35 end
  local wasAim=isAim(x.Phase,x.BossMode)
  local prior=x.VisualLocals
  if x.Data.InternalAdaptive and (x.Fit and not fit or x.Trip and trip~=x.Trip)then
   -- Interrupted or replaced claims must leave the real hatch closed and
   -- compact bag fully inside, without interpolating through hull walls.
   prior=Rig.Preset(x.Data,"Idle");x.Locals=prior
  end
  local start=Rig.Preset(x.Data,Rig.PhaseStart(phase,mode))
  x.From=prior or x.Locals or start
  x.Grasp=nil;x.Handoff=nil;x.NetRetract=nil
  if phase=="RETRIEVING"and mode~="Tether"then
   -- Preserve the actually displayed corrected open pose at the winning
   -- edge. Late join reconstructs the same accepted aim and elapsed stage.
   if not prior and not x.Locals then x.From=correction(x.Data,start,target)end
   x.Grasp=correction(x.Data,Rig.Preset(x.Data,"Closed"),target)
   if x.Data.DualNet and not x.Data.InternalAdaptive then x.Handoff=Rig.Preset(x.Data,"Handoff");x.NetRetract=Rig.Preset(x.Data,"NetRetract")end
   x.AimWeight=0
  elseif wasAim and not aimPhase then
   x.AimWeight=0
  elseif not x.Locals and phase=="MISSED"then
   x.From=correction(x.Data,start,target);x.AimWeight=0
  elseif aimPhase and wasAim then
   -- While both phases hold the identical open artist preset, retain the
   -- prior uncorrected local state so aim correction isn't applied twice.
   x.From=x.Locals or start
  end
  x.To=Rig.Preset(x.Data,Rig.PhaseTarget(phase,mode))
  x.At=if x.Data.InternalAdaptive and fit then at elseif x.Locals then now else at
  x.End=math.max(x.At+.045,ending);x.ServerAt=at;x.ServerEnd=ending
  x.Revision=revision;x.Phase=phase;x.BossMode=mode;x.Fit=fit;x.Trip=trip
 end
 local raw=math.clamp((now-x.At)/math.max(.045,x.End-x.At),0,1)
 x.Progress=raw
 x.Locals,x.Scales=phasePose(x,raw)
 local blend=1-math.exp(-math.clamp(dt,0,.1)*12)
 if aimPhase and typeof(target)=="Vector3"then
  x.Aim=if x.Aim then x.Aim:Lerp(target,blend)else target
  x.AimWeight=(x.AimWeight or 0)+(1-(x.AimWeight or 0))*blend
 else x.AimWeight=(x.AimWeight or 0)*(1-blend)end
 local localVisual=x.Locals
 if x.Aim and x.AimWeight>.001 then localVisual=Aim.Apply(x.Data,x.Locals,x.Aim,x.AimWeight)end
 x.VisualLocals=localVisual
	if localVisual.SonarPivot then
		-- Real accepted scan only, never a perpetual idle spinner. Preserve
		-- the physical artist hinge and existing Motor6D offsets. A reduced
		-- motion toggle stops the actual displayed angle without restarting.
		local cycle=2*math.pi
		x.SonarAngle=x.SonarAngle or 0
		local scan=x.SonarScan
		if scan and (self.ReducedMotion or model:GetAttribute("TT_V12VisualExpeditionId")~=scan.Trip
			or model:GetAttribute("TT_V12Generation")~=scan.Generation or model:GetAttribute("TT_V12VehicleId")~=scan.VehicleId) then
			x.SonarScan=nil;scan=nil
		end
		if scan then
			local q=math.clamp((now-scan.Start)/math.max(.01,scan.End-scan.Start),0,1)
			x.SonarAngle=(scan.From+cycle*Rig.Smooth(q))%cycle
			if q>=1 then x.SonarAngle=scan.From;x.SonarScan=nil end
		end
		if localVisual==x.Locals then localVisual=table.clone(localVisual)end
		localVisual.SonarPivot=x.Data.Nodes.SonarPivot.Poses.Idle*CFrame.Angles(0,x.SonarAngle,0)
	end
	local roots=Rig.Compose(x.Data,localVisual)
	-- Only actual composed artist marker poses are exposed for client
	-- transfer presentation, never used by CaptureRules/physics.
	x.MarkerRoots={CaptureContact=roots.CaptureContact}
	if x.Data.DualNet and (not x.Data.InternalAdaptive or x.Fit)then
		x.MarkerRoots.ClawContact=roots.CaptureClawContact
		x.MarkerRoots.NetContact=roots.CaptureNetContact
		x.MarkerRoots.NetStow=roots.CaptureNetStow
	end
	x.VisualAt=now
	for name,entry in pairs(x.Entries)do
		if entry.Motor.Parent and entry.Motor.Part1 and entry.Motor.Part1:IsDescendantOf(model)then
   if entry.Adaptive then
    local b=entry.Adaptive;local p=b.Part
    if entry.Motor.Part1==p and p.Massless and not p.CanCollide and not p.CanQuery and not p.CanTouch then
     local goal,size=Rig.AdaptiveLeafPose(b,roots[name],x.Scales[name]or b.IdleScale)
     if (p.Size-size).Magnitude>.0001 then p.Size=size end
     entry.Motor.Transform=entry.Rest:Inverse()*goal
    end
   elseif not entry.Native or entry.Motor.Part1==entry.Native.Part and not entry.Native.Part.CanCollide
    and not entry.Native.Part.CanTouch and not entry.Native.Part.CanQuery and entry.Native.Part.Massless then
    entry.Motor.Transform=entry.Rest:Inverse()*roots[name]*entry.Offset
   end
  end
	end
	self:_updateModules(model,x,now)
end
-- Accepted owner-only scanner choreography. This method has no authority,
-- no independent scan clock and no fallback geometry or gameplay effects.
function Client:AcceptSonar(root,actor,scanAt)
 if not root or not root.Parent or not root:IsA("BasePart")or type(actor)~="table"
  or type(scanAt)~="number"or scanAt~=scanAt or scanAt<0 or scanAt>1e12
  or type(actor.ExpeditionId)~="string"or #actor.ExpeditionId<1
  or type(actor.VehicleId)~="string"or #actor.VehicleId<1
  or type(actor.Generation)~="number"or actor.Generation%1~=0 or actor.Generation<1
  or type(actor.OwnerUserId)~="number"or (actor.Phase~="Flight"and actor.Phase~="Capture") then return false end
 local now=self.World:GetServerTimeNow()
 if now-scanAt<-.10 or now-scanAt>.95 then return false end
 local model=root.Parent;local x=self.Models[model]
 if not x or x.Root~=root or model.Parent~=self.World:FindFirstChild("V12Submarines")
  or model:FindFirstChild("SubRoot")~=root or model:GetAttribute("TT_V12RigReady")~=true
  or model:GetAttribute("TT_V12VehicleId")~=actor.VehicleId or model:GetAttribute("TT_V12OwnerUserId")~=actor.OwnerUserId
  or model:GetAttribute("TT_V12Generation")~=actor.Generation or model:GetAttribute("TT_V12FrameId")~=actor.FrameId
  or model:GetAttribute("TT_V12VisualExpeditionId")~=actor.ExpeditionId then return false end
 if not nativeVisualCurrent(model,x)then return false end
 local pivot=x.Data.Nodes.SonarPivot;local marker=root:FindFirstChild("SonarPivot")
 if not pivot or not marker or not marker:IsA("Attachment")or marker.Parent~=root
  or (marker.CFrame.Position-pivot.IdleRoot.Position).Magnitude>.001 then return false end
 local leaves=0
 for name,entry in pairs(x.Entries)do
  local node=x.Data.Nodes[name]
  for _=1,#x.Data.Order do
   if not node or not node.Parent then break end
   if node.Parent=="SonarPivot"then
    if entry.Motor.Parent~=root or not entry.Motor.Part1 or not entry.Motor.Part1:IsDescendantOf(model)then return false end
    if entry.Native and (entry.Motor.Part1~=entry.Native.Part or Rig.NativeStylizedMeshId(entry.Motor.Part1)~=entry.Native.NativeId)then return false end
    leaves+=1;break
   end
   node=x.Data.Nodes[node.Parent]
  end
 end
 if leaves==0 then return false end
 if x.SonarTrip==actor.ExpeditionId and x.LastSonarAt and scanAt<=x.LastSonarAt then return scanAt==x.LastSonarAt end
 x.SonarTrip=actor.ExpeditionId;x.LastSonarAt=scanAt
 -- Too-late delivery still permits the one accepted ring/echo from the
 -- actual server clock, but must not violently replay a physical scan.
 x.SonarScan=nil
 if not self.ReducedMotion and now-scanAt<=.40 then
  x.SonarScan={Trip=actor.ExpeditionId,Generation=actor.Generation,VehicleId=actor.VehicleId,
   Start=math.max(now,scanAt),End=scanAt+.95,From=x.SonarAngle or 0}
 end
 return true
end
function Client:GetCaptureMarkers(root,vehicleId,ownerUid)
 if not root or not root.Parent or not root:IsA("BasePart")or type(vehicleId)~="string"or #vehicleId==0
  or type(ownerUid)~="number"then return nil end
 local model=root.Parent;local x=self.Models[model]
 if not x or x.Root~=root or model:FindFirstChild("SubRoot")~=root or model:GetAttribute("TT_V12RigReady")~=true
  or model:GetAttribute("TT_V12VehicleId")~=vehicleId or model:GetAttribute("TT_V12OwnerUserId")~=ownerUid
  or x.Revision~=(model:GetAttribute("TT_V12VisualRevision")or 0)
  or x.Phase~=(model:GetAttribute("TT_V12VisualPhase")or "IDLE")or x.BossMode~=model:GetAttribute("TT_V12VisualBossMode")or not x.MarkerRoots then return nil end
 if not nativeVisualCurrent(model,x)then return nil end
 local now=self.World:GetServerTimeNow()
 if type(x.VisualAt)~="number"or now-x.VisualAt>.25 or now-x.VisualAt<-.20 then return nil end
 for name,entry in pairs(x.Entries)do
  local p=entry.Motor.Part1
  if entry.Motor.Parent~=root or entry.Motor.Part0~=root or not p or p.Name~=name or not p:IsDescendantOf(model) then return nil end
  if entry.Adaptive and (p~=entry.Adaptive.Part or p.CanCollide or p.CanTouch or p.CanQuery or not p.Massless)then return nil end
  if entry.Native and (p~=entry.Native.Part or p.CanCollide or p.CanTouch or p.CanQuery or not p.Massless
   or Rig.NativeStylizedMeshId(p)~=entry.Native.NativeId)then return nil end
 end
 if x.Data.InternalAdaptive and x.Fit then
  local replicated=Rig.VerifiedAdaptiveScale(model:GetAttribute("TT_V12VisualNetScale"))
  if not replicated or (replicated-x.Fit).Magnitude>.0001 or x.Trip~=model:GetAttribute("TT_V12VisualNetTrip")
   or x.ServerAt~=model:GetAttribute("TT_V12VisualNetClaimAt")or x.ServerEnd~=model:GetAttribute("TT_V12VisualNetClaimEnd")then return nil end
 end
 local function world(cf)return if typeof(cf)=="CFrame"then root.CFrame*cf else nil end
 local r=x.MarkerRoots;local contact=world(r.CaptureContact)
 if not contact then return nil end
 local dual=x.Data.DualNet==true and (not x.Data.InternalAdaptive or x.Fit~=nil and x.Trip==model:GetAttribute("TT_V12VisualExpeditionId"))and r.ClawContact~=nil and r.NetContact~=nil and r.NetStow~=nil
 return {CaptureContact=contact,ClawContact=if dual then world(r.ClawContact)else nil,
  NetContact=if dual then world(r.NetContact)else nil,NetStow=if dual then world(r.NetStow)else nil,
  DualNet=dual,InternalAdaptive=dual and x.Data.InternalAdaptive==true,ExpeditionId=x.Trip,Phase=x.Phase,BossMode=x.BossMode,Revision=x.Revision,At=x.ServerAt,EndsAt=x.ServerEnd,Progress=x.Progress}
end
local function resetEntries(x)
 for _,e in pairs(x.Entries)do
  if e.Motor.Parent==x.Root and e.Motor.Part0==x.Root and (not e.Native or e.Motor.Part1==e.Native.Part)then
   e.Motor.Transform=CFrame.new()
   local b=e.Adaptive
   -- Restore only the exact previously bound passive clone leaf, including
   -- when its witness vanishes during streaming. Never touch a replacement.
   if b and e.Motor.Part1==b.Part and b.Part.Parent and not b.Part.CanCollide and not b.Part.CanQuery and not b.Part.CanTouch and b.Part.Massless then b.Part.Size=b.OriginalSize end
  end
 end
end
function Client:Update(dt)
	self.Elapsed+=dt
	local folder=self.World:FindFirstChild("V12Submarines")
	if self.Elapsed>=.20 then
		self.Elapsed=0
		if folder then for _,model in ipairs(folder:GetChildren())do
			if not self.Models[model]and model:IsA("Model")then self.Models[model]=self:_bind(model)end
		end end
		for model,x in pairs(self.Models)do
			local valid=model.Parent==folder and x.Root.Parent==model and x.Data.AssetSHA256==model:GetAttribute("TT_V12RigAssetRevision")
			if valid and x.NativeLeaves then
    valid=nativeVisualCurrent(model,x)
    if valid then for name,part in pairs(x.NativeLeaves)do
     if not part.Parent or not part:IsDescendantOf(x.NativeVisual)
      or x.Data.InternalAdaptive and (Rig.NativeStylizedMeshId(part)~=x.NativeIds[name]or not part.Massless or part.CanTouch or part.CanCollide or part.CanQuery)then valid=false;break end
    end end
   end
   if valid then for name,entry in pairs(x.Entries)do
    local p=entry.Motor.Part1
    if entry.Motor.Parent~=x.Root or entry.Motor.Part0~=x.Root or not p or p.Name~=name or not p:IsDescendantOf(model)
     or entry.Adaptive and (p~=entry.Adaptive.Part or not p.Massless or p.CanTouch or p.CanCollide or p.CanQuery)
     or entry.Native and (p~=entry.Native.Part or not p.Massless or p.CanTouch or p.CanCollide or p.CanQuery or Rig.NativeStylizedMeshId(p)~=entry.Native.NativeId)then valid=false;break end
   end end
			if not valid then resetEntries(x);for slot,b in pairs(x.Modules)do resetModule(x.Root,slot,b)end;self.Models[model]=nil end
		end
	end
	local now=self.World:GetServerTimeNow()
	for model,x in pairs(self.Models)do self:_update(model,x,now,dt)end
	self.Status:Update(now,dt)
end
function Client:Destroy()
	if self.Link then self.Link:Disconnect();self.Link=nil end
	if self.Status then self.Status:Destroy();self.Status=nil end
	for _,x in pairs(self.Models)do resetEntries(x);for slot,b in pairs(x.Modules)do resetModule(x.Root,slot,b)end end
	table.clear(self.Models)
end
return Client
