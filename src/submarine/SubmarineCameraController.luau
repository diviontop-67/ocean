--!nonstrict
local function sibling(name)
	if script and script.Parent then return require(script.Parent:WaitForChild(name))end
	return require("./"..name)
end
local Math=sibling("SubmarineCameraMath")
local Soft=sibling("SubmarineSoftFocusRules")
local Camera={};Camera.__index=Camera
local ACTIVE={Flight=true,Capture=true,Docking=true,Crash=true}
function Camera.new(opts)
	local self=setmetatable({},Camera)
	self.World=assert(opts.World);self.Player=assert(opts.Player);self.Settings=opts.Settings or {}
	self.Heading=nil;self.OrbitYaw=0;self.OrbitPitch=math.rad(16);self.Zoom=24
	self.Position=nil;self.Focus=nil;self.Owned=nil;self.Rays=nil;self.ImpactAge=math.huge;self.Health=nil
	self.Soft=Soft.new();self.SoftProvider=opts.SoftFocusProvider;self.SoftEnabled=opts.SoftFocusEnabledProvider
	self.NativeReducedMotion=opts.ReducedMotionProvider
	return self
end
function Camera:SuppressSoftFocus()Soft.Manual(self.Soft)end
function Camera:orbitBy(yaw,pitch)
	if math.abs(yaw)>1e-4 or math.abs(pitch)>1e-4 then self:SuppressSoftFocus()end
	self.OrbitYaw=(self.OrbitYaw+yaw+math.pi)%(2*math.pi)-math.pi
	self.OrbitPitch=math.clamp(self.OrbitPitch+pitch,math.rad(-67),math.rad(72))
end
function Camera:zoomBy(delta)
	if math.abs(delta)>1e-4 then self:SuppressSoftFocus()end
	self.Zoom=math.clamp(self.Zoom+delta,12,54)
end
function Camera:resetOrbit()
	self:SuppressSoftFocus()
	self.OrbitYaw=0;self.OrbitPitch=math.rad(16);self.Zoom=24
end
function Camera:_acquire(cam)
	if self.Owned and self.Owned.Camera==cam then return end
	self:release()
	self.Owned={Camera=cam,Type=cam.CameraType,Subject=cam.CameraSubject,Fov=cam.FieldOfView,Focus=cam.Focus,CFrame=cam.CFrame}
	cam.CameraType=Enum.CameraType.Scriptable
	self.Position=nil;self.Focus=nil;self.Heading=nil;self.ImpactAge=math.huge;self.Health=nil
end
function Camera:release()
	Soft.Stop(self.Soft)
	local old=self.Owned;self.Owned=nil;self.Position=nil;self.Focus=nil;self.Heading=nil;self.ImpactAge=math.huge;self.Health=nil
	if old==nil then return end
	-- Only restore the camera we actually acquired. Don't overwrite a new
	-- title/character camera if another owner already took over.
	if self.World.CurrentCamera==old.Camera and old.Camera.CameraType==Enum.CameraType.Scriptable then
		pcall(function()
			old.Camera.FieldOfView=old.Fov;old.Camera.Focus=old.Focus
			old.Camera.CameraType=old.Type
			local character=self.Player.Character
			local hum=character and character:FindFirstChildOfClass("Humanoid")
			old.Camera.CameraSubject=if old.Subject and old.Subject.Parent then old.Subject else hum
			if old.Type==Enum.CameraType.Scriptable then old.Camera.CFrame=old.CFrame end
		end)
	end
end
function Camera:_params()
	local worldModel=self.World:FindFirstChild("TempestTideV12World")
	if self.Rays and self.RayWorld==worldModel then return self.Rays end
	self.RayWorld=worldModel
	local params=RaycastParams.new();params.FilterType=Enum.RaycastFilterType.Include
	local include={};if worldModel then include[#include+1]=worldModel end
	local terrain=self.World:FindFirstChildOfClass("Terrain");if terrain then include[#include+1]=terrain end
	params.FilterDescendantsInstances=include;params.IgnoreWater=true;params.RespectCanCollide=true
	self.Rays=params;return params
end
function Camera:_clearance(goal,focus,pose,size)
	local delta=goal-focus
	local hit=self.World:Raycast(focus,delta,self:_params())
	if hit==nil then return goal,true end
	if delta.Magnitude<1e-4 then return goal,false end
	local candidate=focus+delta.Unit*math.max(.25,hit.Distance-.45)
	-- Never solve an occlusion by putting the camera inside the vehicle.
	if (candidate-pose.Position).Magnitude<Math.minimumDistance(size)then return goal,false end
	return candidate,true
end
-- The provider knows the exact explicitly picked visual fish and current
-- client LOS/eligibility. It can retire the token cheaply when allowed=false.
-- Never substitute the old server target position or look behind cover.
function Camera:_nativeReduced()
	local ok,value=pcall(function()
		if type(self.NativeReducedMotion)=="function"then return self.NativeReducedMotion()end
		if not self.NativeGui then self.NativeGui=game:GetService("GuiService")end
		return self.NativeGui.ReducedMotionEnabled
	end)
	return ok and value==true
end
function Camera:_softOffset(dt,state,rootPosition,baseFocus,cameraPosition,reducedMotion)
 if type(self.SoftProvider)~="function"then Soft.Stop(self.Soft);return Vector3.zero end
 local reduced=reducedMotion==true
 local contextAllowed=false
 if type(self.SoftEnabled)=="function"then local ok,value=pcall(self.SoftEnabled);contextAllowed=ok and value==true end
 local enabled=self.Settings.AimAssist==true and self.Player:GetAttribute("TT_SubAimAssist")~=false and not reduced and contextAllowed
  and (state.Phase=="Flight"or state.Phase=="Capture")and state.CrashRecoveryPending~=true
 local allowed=Soft.Offer(self.Soft,dt,enabled)
 local ok,row=pcall(self.SoftProvider,allowed)
 if not ok then row=nil end
 return Soft.Step(self.Soft,dt,state,row,self.World:GetServerTimeNow(),allowed,baseFocus,cameraPosition,rootPosition)
end
function Camera:update(dt,state,root,frame,_targetPosition,presentation)
	local cam=self.World.CurrentCamera
	if cam==nil or not state or not ACTIVE[state.Phase]or not root or root.Parent==nil
		or self.World:GetAttribute("StormMenuActive")==true then self:release();return end
	self:_acquire(cam)
	local pose=root.CFrame;local size=frame.BodySize
	self.Heading=Math.updateHeading(self.Heading,pose.LookVector,dt)
	local capturing=state.Phase=="Capture"
	local phase=presentation and presentation.Phase
	local result=presentation and presentation.Result
	local reducedMotion=self.Settings.ReducedMotion==true or self.Player:GetAttribute("TT_ReducedMotion")==true or self:_nativeReduced()
	local emphasizing=not reducedMotion
		and ((capturing and (phase=="DEPLOY"or phase=="RETRIEVING"))
			or(phase=="RESULT"and result and result.Outcome=="Secured"and type(presentation.PhaseEndsAt)=="number"
			and self.World:GetServerTimeNow()<presentation.PhaseEndsAt and state.Phase=="Flight"))
	-- Actual capture phase still controls the existing external shot and
	-- modest FOV/zoom. The raw targetPosition is legacy presentation input,
	-- not a visibility/selection proof; never use it to track an entity.
	-- Optional verified manual focus is a separate final look-only bias.
	local focusOffset=pose.LookVector*(if emphasizing then 3.8 elseif capturing then 3.5 else 1.1)
	local targetZoom=math.max(Math.minimumDistance(size)+1,self.Zoom*(if emphasizing then .74 elseif capturing then .80 else 1))
	local goal,focus=Math.goal(pose,size,self.Heading,self.OrbitYaw,self.OrbitPitch,targetZoom,focusOffset)
	local clear,good=self:_clearance(goal,focus,pose,size)
	if not good then
		-- Try several external side views if the chosen chase direction is
		-- against a rock. In enclosed geometry prefer occlusion over a
		-- first-person/cockpit camera.
		for _,offset in ipairs({math.pi*.28,-math.pi*.28,math.pi*.5,-math.pi*.5,math.pi})do
			local alt=Math.goal(pose,size,self.Heading,self.OrbitYaw+offset,self.OrbitPitch,targetZoom,focusOffset)
			local corrected,ok=self:_clearance(alt,focus,pose,size)
			if ok then clear=corrected;good=true;break end
		end
	end
	if not good then
		-- Try vertical external views before accepting an obstructed chase
		-- direction; especially important in the certified narrow cove gate.
		for _,vertical in ipairs({math.rad(45),math.rad(-40),math.rad(65),math.rad(-62)})do
			for _,yaw in ipairs({0,math.pi*.5,-math.pi*.5,math.pi})do
				local alt=Math.goal(pose,size,self.Heading,self.OrbitYaw+yaw,vertical,Math.minimumDistance(size)+1,focusOffset)
				local corrected,ok=self:_clearance(alt,focus,pose,size)
				if ok then clear=corrected;good=true;break end
			end
			if good then break end
		end
		if not good and self.Position then
			local old=Math.safeExternal(self.Position,pose.Position,size,-pose.LookVector)
			local corrected,ok=self:_clearance(old,focus,pose,size)
			if ok then clear=corrected;good=true end
		end
	end
	local alpha=1-math.exp(-math.clamp(dt,0,.1)*8)
	local lookAlpha=1-math.exp(-math.clamp(dt,0,.1)*10)
	self.Position=if self.Position then self.Position:Lerp(clear,alpha)else clear
	self.Focus=if self.Focus then self.Focus:Lerp(focus,lookAlpha)else focus
	-- Interpolation between two external view points can chord through
	-- the body; reassert true conservative outside envelope every frame.
	self.Position=Math.safeExternal(self.Position,pose.Position,size,-pose.LookVector)
	local canFollow=self.Settings.RollFollow==true or self.Player:GetAttribute("TT_SubCameraRollFollow")==true
	local view=Math.look(self.Position,self.Focus,pose.UpVector,canFollow)
	local health=if type(state.Hull)=="number"and type(state.Shield)=="number"then state.Hull+state.Shield else nil
	if self.HealthGeneration==state.Generation and self.Health and health and health<self.Health then
		self.ImpactAge=0;self.ImpactDamage=self.Health-health
	end
	self.HealthGeneration=state.Generation;self.Health=health
	self.ImpactAge+=math.clamp(dt,0,.1)
	local reduced=reducedMotion or self.Settings.ReducedShake==true or self.Player:GetAttribute("TT_SubReducedShake")==true
	if reduced then self.ImpactAge=math.huge end
	local offset=Math.damageOffset(self.ImpactAge,self.ImpactDamage or 0,reduced)
	local renderPosition=Math.safeExternal(self.Position+view:VectorToWorldSpace(offset),pose.Position,size,-pose.LookVector)
	-- Smoothing can cut across a wall between two valid camera positions.
	-- Correct the actual shaken shot, falling back to the tested endpoint.
	if good and (renderPosition-clear).Magnitude>.001 then
		local corrected,ok=self:_clearance(renderPosition,focus,pose,size)
		if not ok then
			self.Position=clear;renderPosition=clear
		elseif corrected~=renderPosition then
			-- Keep transient shake and its collision correction out of the smoothing history.
			renderPosition=corrected
		end
	end
	-- Keep the base camera/clearance, orbit, FOV and damage translation
	-- identical. Only the final look point can receive the small verified
	-- optional bias; no input/aim/root state is ever modified.
	local renderFocus=self.Focus+self:_softOffset(dt,state,pose.Position,self.Focus,renderPosition,reducedMotion)
	cam.CFrame=Math.look(renderPosition,renderFocus,pose.UpVector,canFollow)
	cam.Focus=CFrame.new(renderFocus)
	local desiredFov=if emphasizing then 57 elseif capturing then 61 else 67
	cam.FieldOfView+=(desiredFov-cam.FieldOfView)*alpha
end
function Camera:destroy()self:release()end
return Camera
