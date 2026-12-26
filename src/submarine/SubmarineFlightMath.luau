--!strict
-- Pure deterministic six-axis arcade flight. Local axes +X starboard,
-- +Y up, -Z forward. No CFrame position is accepted from remote input.
local F={}
export type Input={Surge:number,Strafe:number,Heave:number,Yaw:number,Pitch:number,Roll:number,Brake:number}
export type State={
	Pose:CFrame,Velocity:Vector3,Angular:Vector3,Horizontal:Vector3,
	RelevelTarget:CFrame?,RollSign:number,
}
export type Profile={
	ForwardSpeed:number,ReverseSpeed:number,StrafeSpeed:number,HeaveSpeed:number,
	Accel:number,IdleAccel:number,TurnAccel:number,YawRate:number,
	PitchRate:number,RollRate:number,CaptureScale:number,
}
export type Options={
	AutoStabilise:boolean?,Capture:boolean?,SpeedScale:number?,Current:Vector3?,ExternalRoll:number?,
}

local ZERO=Vector3.zero
local Y=Vector3.yAxis
local X=Vector3.xAxis
local NORTH=Vector3.new(0,0,-1)
local function finite(n:any): boolean
	return type(n)=="number" and n==n and math.abs(n)<math.huge
end
function F.finiteVector(v:any): boolean
	return typeof(v)=="Vector3" and finite(v.X) and finite(v.Y) and finite(v.Z)
end
function F.finitePose(cf:any): boolean
	if typeof(cf)~="CFrame" then return false end
	for _,n in ipairs({cf:GetComponents()}) do if not finite(n) then return false end end
	return true
end
local function number(n:any,fallback:number): number return if finite(n) then n else fallback end
local function axis(n:any): number return math.clamp(number(n,0),-1,1) end
local function flat(v:Vector3): Vector3 return Vector3.new(v.X,0,v.Z) end
local function safeUnit(v:Vector3,fallback:Vector3):Vector3
	return if v.Magnitude>1e-6 then v.Unit else fallback
end
local function approach(v:Vector3,target:Vector3,maxStep:number):Vector3
	local difference=target-v;local distance=difference.Magnitude
	if distance<=maxStep or distance<1e-6 then return target end
	return v+difference*(math.max(maxStep,0)/distance)
end
local function smooth(x:number):number
	x=math.clamp(x,0,1);return x*x*(3-2*x)
end
local function orthonormal(cf:CFrame):CFrame
	local r=safeUnit(cf.RightVector,X)
	local u=safeUnit(cf.UpVector-r*cf.UpVector:Dot(r),Y)
	local b=safeUnit(r:Cross(u),Vector3.zAxis)
	u=safeUnit(b:Cross(r),Y)
	return CFrame.fromMatrix(cf.Position,r,u,b)
end
function F.neutral():Input
	return {Surge=0,Strafe=0,Heave=0,Yaw=0,Pitch=0,Roll=0,Brake=0}
end
function F.new(pose:CFrame):State
	assert(F.finitePose(pose),"invalid initial submarine pose")
	return {Pose=orthonormal(pose),Velocity=ZERO,Angular=ZERO,
		Horizontal=safeUnit(flat(pose.LookVector),NORTH),RelevelTarget=nil,RollSign=1}
end
function F.requestRelevel(state:State):State
	local s=table.clone(state)
	local heading=safeUnit(flat(state.Pose.LookVector),state.Horizontal)
	s.RelevelTarget=CFrame.lookAt(ZERO,heading,Y)
	return s
end

-- Signed desired roll correction about VEHICLE forward (-Z), independent
-- of yaw and pitch; no unique gravity reference when pointing vertical.
function F.rollCorrection(pose:CFrame,lastSign:number): (number,number)
	local f=pose.LookVector
	local goal=Y-f*f:Dot(Y)
	local strength=smooth(goal.Magnitude/.30)
	if goal.Magnitude<1e-6 then return 0,lastSign end
	goal=goal.Unit
	local u=pose.UpVector
	local cross=f:Dot(u:Cross(goal))
	local dot=math.clamp(u:Dot(goal),-1,1)
	local sign=if math.abs(cross)>1e-5 then (if cross>0 then 1 else -1) else lastSign
	local angle=if math.abs(cross)<1e-5 and dot<-.9999 then math.pi*sign else math.atan2(cross,dot)
	return angle*strength,sign
end

function F.step(state:State,input:Input,profile:Profile,opts:Options?,rawDt:number):State
	local dt=math.clamp(number(rawDt,0),0,.1)
	if dt<=0 then return table.clone(state) end
	local options=opts or {}
	local s=table.clone(state)
	local cf=state.Pose
	local capture=options.Capture==true
	local speedScale=math.clamp(number(options.SpeedScale,1),0,1)
	local captureScale=if capture then math.clamp(profile.CaptureScale,.05,.5) else 1
	local physicalScale=speedScale*captureScale
	local surge,strafe,heave=axis(input.Surge),axis(input.Strafe),axis(input.Heave)
	-- Normalize an analog command vector before multiplying per-axis speeds.
	-- Diagonal inputs never grant extra speed nor outrun a frame's role.
	local raw=Vector3.new(strafe,heave,-surge)
	if raw.Magnitude>1 then raw=raw.Unit end
	local forwardSpeed=if surge>=0 then profile.ForwardSpeed else profile.ReverseSpeed
	local localTarget=Vector3.new(raw.X*profile.StrafeSpeed,raw.Y*profile.HeaveSpeed,raw.Z*forwardSpeed)*physicalScale
	local current=if F.finiteVector(options.Current) then options.Current :: Vector3 else ZERO
	-- External event current is an explicit trusted virtual gameplay input,
	-- bounded independently; no arbitrary client vector or pose is accepted.
	if current.Magnitude>8 then current=current.Unit*8 end
	local brake=math.clamp(number(input.Brake,0),0,1)
	local desired=cf:VectorToWorldSpace(localTarget*(1-brake))+current
	local accelerating=raw.Magnitude>.01
	local accel=if accelerating then profile.Accel else profile.IdleAccel
	if capture then accel=math.max(accel,profile.IdleAccel*1.2) end
	accel=accel+(profile.Accel*1.1-accel)*brake
	s.Velocity=approach(state.Velocity,desired,accel*dt)

	local pitch,yaw,roll=axis(input.Pitch),axis(input.Yaw),axis(input.Roll)
	local manual=math.max(math.abs(pitch),math.abs(yaw),math.abs(roll))>.055
	if manual then s.RelevelTarget=nil end
	local rotationScale=if capture then .32 else 1
	local angularTarget=Vector3.new(pitch*profile.PitchRate,-yaw*profile.YawRate,-roll*profile.RollRate)*rotationScale
	if s.RelevelTarget~=nil then
		local from=cf-cf.Position
		local relative=from:ToObjectSpace(s.RelevelTarget)
		local rotAxis,angle=relative:ToAxisAngle()
		if angle<.012 and state.Angular.Magnitude<.10 then
			s.RelevelTarget=nil;angularTarget=ZERO
		elseif F.finiteVector(rotAxis) and finite(angle) then
			angularTarget=rotAxis*math.min(1.6,angle*3.0)
		end
	elseif options.AutoStabilise~=false and math.abs(roll)<.035 then
		local correction,sign=F.rollCorrection(cf,state.RollSign)
		s.RollSign=sign
		angularTarget+=Vector3.new(0,0,-math.clamp(correction*2.7,-profile.RollRate*.75,profile.RollRate*.75))
	end
	-- A trusted short creature-gameplay effect may contribute to the
	-- existing local roll target, never to client input or root position.
	-- Before inertia, so a persistent beat cannot accumulate every tick.
	angularTarget+=Vector3.new(0,0,math.clamp(number(options.ExternalRoll,0),-.30,.30))
	-- Inertia is finite. Explicit roll correction is about local forward;
	-- actual manual yaw/pitch remain independent at all orientations.
	local maxAngular=profile.TurnAccel*dt*(if capture then 1.25 else 1)
	s.Angular=approach(state.Angular,angularTarget,maxAngular)
	local angularSpeed=s.Angular.Magnitude
	local rotation=cf-cf.Position
	if angularSpeed>1e-7 then rotation=rotation*CFrame.fromAxisAngle(s.Angular.Unit,angularSpeed*dt) end
	local newPosition=cf.Position+s.Velocity*dt
	s.Pose=orthonormal(CFrame.new(newPosition)*rotation)
	if flat(s.Pose.LookVector).Magnitude>.12 then s.Horizontal=flat(s.Pose.LookVector).Unit end
	return s
end

-- Dock aligns through the same bounded positional/angular response, not a
-- direct teleport. Pure helper; server still sweeps/validates the candidate.
function F.stepDock(state:State,target:CFrame,dt:number,linearSpeed:number,angularSpeed:number): (State,boolean)
	local s=table.clone(state);dt=math.clamp(number(dt,0),0,.1)
	local difference=target.Position-state.Pose.Position
	local distance=difference.Magnitude
	local direction=safeUnit(difference,ZERO)
	local vTarget=direction*math.min(linearSpeed,distance*3)
	s.Velocity=approach(state.Velocity,vTarget,math.max(linearSpeed*4,1)*dt)
	local displacement=s.Velocity*dt
	if distance<=.05 then displacement=ZERO
	elseif displacement:Dot(direction)>distance then displacement=direction*distance end
	local rotation=state.Pose-state.Pose.Position
	local goal=target-target.Position
	local rotAxis,angle=rotation:ToObjectSpace(goal):ToAxisAngle()
	local turn=math.min(angularSpeed,angle*4)*dt
	if turn>1e-7 then rotation=rotation*CFrame.fromAxisAngle(rotAxis,math.min(turn,angle)) end
	s.Angular=if dt>0 and turn>0 then rotAxis*(math.min(turn,angle)/dt) else ZERO
	s.Pose=orthonormal(CFrame.new(state.Pose.Position+displacement)*rotation)
	s.RelevelTarget=nil
	local done=(target.Position-s.Pose.Position).Magnitude<.075 and angle<.02 and s.Velocity.Magnitude<.16
	if done then s.Pose=target;s.Velocity=ZERO;s.Angular=ZERO end -- final sub-8cm-equivalent alignment
	return s,done
end
return F
