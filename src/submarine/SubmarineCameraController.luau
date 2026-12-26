--!nonstrict
local function sibling(name)
	if script and script.Parent then return require(script.Parent:WaitForChild(name))end
	return require("./"..name)
end
local Math=sibling("SubmarineCameraMath")
local Camera={};Camera.__index=Camera
local ACTIVE={Flight=true,Capture=true,Docking=true}
function Camera.new(opts)
	local self=setmetatable({},Camera)
	self.World=assert(opts.World);self.Player=assert(opts.Player);self.Settings=opts.Settings or {}
	self.Heading=nil;self.OrbitYaw=0;self.OrbitPitch=math.rad(16);self.Zoom=24
	self.Position=nil;self.Focus=nil;self.Owned=nil;self.Rays=nil
	return self
end
function Camera:orbitBy(yaw,pitch)
	self.OrbitYaw=(self.OrbitYaw+yaw+math.pi)%(2*math.pi)-math.pi
	self.OrbitPitch=math.clamp(self.OrbitPitch+pitch,math.rad(-67),math.rad(72))
end
function Camera:zoomBy(delta)self.Zoom=math.clamp(self.Zoom+delta,12,54)end
function Camera:resetOrbit()
	self.OrbitYaw=0;self.OrbitPitch=math.rad(16);self.Zoom=24
end
function Camera:_acquire(cam)
	if self.Owned and self.Owned.Camera==cam then return end
	self:release()
	self.Owned={Camera=cam,Type=cam.CameraType,Subject=cam.CameraSubject,Fov=cam.FieldOfView,Focus=cam.Focus,CFrame=cam.CFrame}
	cam.CameraType=Enum.CameraType.Scriptable
	self.Position=nil;self.Focus=nil;self.Heading=nil
end
function Camera:release()
	local old=self.Owned;self.Owned=nil;self.Position=nil;self.Focus=nil;self.Heading=nil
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
function Camera:update(dt,state,root,frame,targetPosition)
	local cam=self.World.CurrentCamera
	if cam==nil or not state or not ACTIVE[state.Phase]or not root or root.Parent==nil
		or self.World:GetAttribute("StormMenuActive")==true then self:release();return end
	self:_acquire(cam)
	local pose=root.CFrame;local size=frame.BodySize
	self.Heading=Math.updateHeading(self.Heading,pose.LookVector,dt)
	local capturing=state.Phase=="Capture"
	-- Actual server-approved capture target focus is optional; bounded so
	-- a remote/UI cannot move the camera far away from its own sub.
	local focusOffset=pose.LookVector*(if capturing then 3.5 else 1.1)
	if capturing and typeof(targetPosition)=="Vector3"then
		local v=targetPosition-pose.Position
		if v.Magnitude<=20 then focusOffset+=v*.32 end
	end
	local targetZoom=math.max(Math.minimumDistance(size)+1,self.Zoom*(if capturing then .80 else 1))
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
	local alpha=1-math.exp(-math.clamp(dt,0,.1)*8)
	local lookAlpha=1-math.exp(-math.clamp(dt,0,.1)*10)
	self.Position=if self.Position then self.Position:Lerp(clear,alpha)else clear
	self.Focus=if self.Focus then self.Focus:Lerp(focus,lookAlpha)else focus
	-- Interpolation between two external view points can chord through
	-- the body; reassert true conservative outside envelope every frame.
	self.Position=Math.safeExternal(self.Position,pose.Position,size,-pose.LookVector)
	local canFollow=self.Settings.RollFollow==true or self.Player:GetAttribute("TT_SubCameraRollFollow")==true
	cam.CFrame=Math.look(self.Position,self.Focus,pose.UpVector,canFollow)
	cam.Focus=CFrame.new(self.Focus)
	local desiredFov=if capturing then 61 else 67
	cam.FieldOfView+=(desiredFov-cam.FieldOfView)*alpha
end
function Camera:destroy()self:release()end
return Camera
