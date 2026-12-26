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
	local data=Rig.Get(model:GetAttribute("TT_V12FrameId"));if not root or not data then return nil end
	local entries={}
	for _,name in ipairs(data.Leaves)do
		local motor=root:FindFirstChild("TT_CaptureRig_"..name)
		if not motor or not motor:IsA("Motor6D")or motor.Part0~=root or not motor.Part1 then return nil end
		local rest=motor.C0
		entries[name]={Motor=motor,Rest=rest,Offset=data.Nodes[name].IdleRoot:Inverse()*rest}
	end
	return {Root=root,Data=data,Entries=entries,Modules={},Revision=nil}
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
 local phase=model:GetAttribute("TT_V12VisualPhase")or "IDLE"
 local mode=model:GetAttribute("TT_V12VisualBossMode")
 local revision=model:GetAttribute("TT_V12VisualRevision")or 0
 local target=model:GetAttribute("TT_V12VisualAim")
 local aimPhase=isAim(phase,mode)
 if revision~=x.Revision or phase~=x.Phase or mode~=x.BossMode then
  local at=model:GetAttribute("TT_V12VisualPhaseAt")
  local ending=model:GetAttribute("TT_V12VisualPhaseEndsAt")
  if type(at)~="number"or type(ending)~="number"or at~=at or ending~=ending or at>now+.25 or ending<at then at=now;ending=now+.35 end
  local wasAim=isAim(x.Phase,x.BossMode)
  local prior=x.VisualLocals
  local start=Rig.Preset(x.Data,Rig.PhaseStart(phase,mode))
  x.From=prior or x.Locals or start
  x.Grasp=nil;x.Handoff=nil;x.NetRetract=nil
  if phase=="RETRIEVING"and mode~="Tether"then
   -- Preserve the actually displayed corrected open pose at the winning
   -- edge. Late join reconstructs the same accepted aim and elapsed stage.
   if not prior and not x.Locals then x.From=correction(x.Data,start,target)end
   x.Grasp=correction(x.Data,Rig.Preset(x.Data,"Closed"),target)
   if x.Data.DualNet then x.Handoff=Rig.Preset(x.Data,"Handoff");x.NetRetract=Rig.Preset(x.Data,"NetRetract")end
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
  x.At=if x.Locals then now else at
  x.End=math.max(x.At+.045,ending);x.ServerAt=at;x.ServerEnd=ending
  x.Revision=revision;x.Phase=phase;x.BossMode=mode
 end
 local raw=math.clamp((now-x.At)/math.max(.045,x.End-x.At),0,1)
 x.Progress=raw
 x.Locals=phasePose(x,raw)
 local blend=1-math.exp(-math.clamp(dt,0,.1)*12)
 if aimPhase and typeof(target)=="Vector3"then
  x.Aim=if x.Aim then x.Aim:Lerp(target,blend)else target
  x.AimWeight=(x.AimWeight or 0)+(1-(x.AimWeight or 0))*blend
 else x.AimWeight=(x.AimWeight or 0)*(1-blend)end
 local localVisual=x.Locals
 if x.Aim and x.AimWeight>.001 then localVisual=Aim.Apply(x.Data,x.Locals,x.Aim,x.AimWeight)end
 x.VisualLocals=localVisual
	if localVisual.SonarPivot then
		-- Slow decorative native rotation, independent of capture state.
		-- Reduced motion freezes the displayed angle; resuming begins at that
		-- angle rather than snapping to a distant absolute-time rotation.
		local cycle=2*math.pi
		if self.ReducedMotion then
			x.SonarAngle=x.SonarAngle or 0;x.SonarFrozen=true
		else
			if x.SonarFrozen then x.SonarOffset=(x.SonarAngle-now*.42)%cycle;x.SonarFrozen=false end
			x.SonarAngle=(now*.42+(x.SonarOffset or 0))%cycle
		end
		if localVisual==x.Locals then localVisual=table.clone(localVisual)end
		localVisual.SonarPivot=x.Data.Nodes.SonarPivot.Poses.Idle*CFrame.Angles(0,x.SonarAngle,0)
	end
	local roots=Rig.Compose(x.Data,localVisual)
	-- Only actual composed artist marker poses are exposed for client
	-- transfer presentation, never used by CaptureRules/physics.
	x.MarkerRoots={CaptureContact=roots.CaptureContact}
	if x.Data.DualNet then
		x.MarkerRoots.ClawContact=roots.CaptureClawContact
		x.MarkerRoots.NetContact=roots.CaptureNetContact
		x.MarkerRoots.NetStow=roots.CaptureNetStow
	end
	x.VisualAt=now
	for name,entry in pairs(x.Entries)do
		if entry.Motor.Parent then entry.Motor.Transform=entry.Rest:Inverse()*roots[name]*entry.Offset end
	end
	self:_updateModules(model,x,now)
end
function Client:GetCaptureMarkers(root,vehicleId,ownerUid)
 if not root or not root.Parent or not root:IsA("BasePart")or type(vehicleId)~="string"or #vehicleId==0
  or type(ownerUid)~="number"then return nil end
 local model=root.Parent;local x=self.Models[model]
 if not x or x.Root~=root or model:FindFirstChild("SubRoot")~=root or model:GetAttribute("TT_V12RigReady")~=true
  or model:GetAttribute("TT_V12VehicleId")~=vehicleId or model:GetAttribute("TT_V12OwnerUserId")~=ownerUid
  or x.Revision~=(model:GetAttribute("TT_V12VisualRevision")or 0)
  or x.Phase~=(model:GetAttribute("TT_V12VisualPhase")or "IDLE")or x.BossMode~=model:GetAttribute("TT_V12VisualBossMode")or not x.MarkerRoots then return nil end
 local now=self.World:GetServerTimeNow()
 if type(x.VisualAt)~="number"or now-x.VisualAt>.25 or now-x.VisualAt<-.20 then return nil end
 for _,entry in pairs(x.Entries)do
  if entry.Motor.Parent~=root or not entry.Motor.Part1 or not entry.Motor.Part1:IsDescendantOf(model)then return nil end
 end
 local function world(cf)return if typeof(cf)=="CFrame"then root.CFrame*cf else nil end
 local r=x.MarkerRoots;local contact=world(r.CaptureContact)
 if not contact then return nil end
 local dual=x.Data.DualNet==true and r.ClawContact~=nil and r.NetContact~=nil and r.NetStow~=nil
 return {CaptureContact=contact,ClawContact=if dual then world(r.ClawContact)else nil,
  NetContact=if dual then world(r.NetContact)else nil,NetStow=if dual then world(r.NetStow)else nil,
  DualNet=dual,Phase=x.Phase,BossMode=x.BossMode,Revision=x.Revision,At=x.ServerAt,EndsAt=x.ServerEnd,Progress=x.Progress}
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
			local valid=model.Parent==folder and x.Root.Parent==model
			if valid then for _,entry in pairs(x.Entries)do if entry.Motor.Parent~=x.Root or not entry.Motor.Part1 or not entry.Motor.Part1:IsDescendantOf(model)then valid=false;break end end end
			if not valid then for slot,b in pairs(x.Modules)do resetModule(x.Root,slot,b)end;self.Models[model]=nil end
		end
	end
	local now=self.World:GetServerTimeNow()
	for model,x in pairs(self.Models)do self:_update(model,x,now,dt)end
	self.Status:Update(now,dt)
end
function Client:Destroy()
	if self.Link then self.Link:Disconnect();self.Link=nil end
	if self.Status then self.Status:Destroy();self.Status=nil end
	for _,x in pairs(self.Models)do for _,e in pairs(x.Entries)do if e.Motor.Parent then e.Motor.Transform=CFrame.new()end end;for slot,b in pairs(x.Modules)do resetModule(x.Root,slot,b)end end
	table.clear(self.Models)
end
return Client
