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
function Client:_update(model,x,now,dt)
	local phase=model:GetAttribute("TT_V12VisualPhase")or "IDLE"
	local revision=model:GetAttribute("TT_V12VisualRevision")or 0
	local target=model:GetAttribute("TT_V12VisualAim")
	local aimPhase=phase=="AIM"or phase=="DEPLOY"or phase=="TETHER"
	if revision~=x.Revision or phase~=x.Phase then
		local at=model:GetAttribute("TT_V12VisualPhaseAt")
		local ending=model:GetAttribute("TT_V12VisualPhaseEndsAt")
		if type(at)~="number"or type(ending)~="number"then at=now;ending=now+.35 end
		local wasAim=x.Phase=="AIM"or x.Phase=="DEPLOY"or x.Phase=="TETHER"
		-- Capture the actually displayed corrected hinge pose before folding.
		-- Blending from the uncorrected preset while dropping AimWeight
		-- would produce a visible first-retrieval-frame discontinuity.
		x.From=if wasAim and not aimPhase and x.VisualLocals then x.VisualLocals else (x.Locals or Rig.Preset(x.Data,Rig.PhaseStart(phase)))
		if wasAim and not aimPhase then x.AimWeight=0
		elseif not x.Locals and (phase=="RETRIEVING"or phase=="MISSED")and typeof(target)=="Vector3"then
			x.From=Aim.Apply(x.Data,x.From,target,1);x.AimWeight=0
		end
		x.To=Rig.Preset(x.Data,Rig.PhaseTarget(phase))
		x.At=if x.Locals then now else at
		x.End=math.max(x.At+.045,ending)
		x.Revision=revision;x.Phase=phase
	end
	local alpha=Rig.Smooth((now-x.At)/math.max(.045,x.End-x.At))
	x.Locals=Rig.Blend(x.Data,x.From,x.To,alpha)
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
	for name,entry in pairs(x.Entries)do
		if entry.Motor.Parent then entry.Motor.Transform=entry.Rest:Inverse()*roots[name]*entry.Offset end
	end
	self:_updateModules(model,x,now)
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
