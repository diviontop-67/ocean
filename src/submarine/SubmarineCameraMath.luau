--!strict
-- Third-person external camera geometry, intentionally independent of the
-- unrestricted physical submarine orientation. No vehicle pose writes.
local M={}
local PI=math.pi
local function wrap(x:number):number return (x+PI)%(2*PI)-PI end
local function safeUnit(v:Vector3,fallback:Vector3):Vector3 return if v.Magnitude>.0001 then v.Unit else fallback end
function M.updateHeading(previous:number?,look:Vector3,dt:number):number
	local h=Vector3.new(look.X,0,look.Z)
	-- Hold last readable horizontal heading near vertical inversion;
	-- crossing zenith/nadir cannot snap the view 180 degrees.
	if h.Magnitude<.16 then return previous or 0 end
	local target=math.atan2(h.X,-h.Z)
	if previous==nil then return target end
	local elapsed=math.clamp(dt,0,.1)
	local a=1-math.exp(-elapsed*4.5)
	-- A zenith crossing may reverse the projected heading by π.
	-- Cap camera pursuit angular speed as well as exponential damping.
	return previous+math.clamp(wrap(target-previous)*a,-2.2*elapsed,2.2*elapsed)
end
function M.minimumDistance(size:Vector3):number
	-- Outside the actual conservative oriented hull at every angle.
	return size.Magnitude*.5+2.5
end
function M.goal(pose:CFrame,size:Vector3,heading:number,orbitYaw:number,orbitPitch:number,distance:number,focusOffset:Vector3?):(Vector3,Vector3)
	local focus=pose.Position+(focusOffset or pose.LookVector*1.1)
	local pitch=math.clamp(orbitPitch,math.rad(-67),math.rad(72))
	local angle=heading+orbitYaw
	local d=math.clamp(distance,M.minimumDistance(size),54)
	local back=Vector3.new(-math.sin(angle)*math.cos(pitch),math.sin(pitch),math.cos(angle)*math.cos(pitch))
	local position=focus+back*d
	local delta=position-pose.Position
	local minimum=M.minimumDistance(size)
	if delta.Magnitude<minimum then position=pose.Position+safeUnit(delta,back)*minimum end
	return position,focus
end
function M.safeExternal(position:Vector3,center:Vector3,size:Vector3,fallback:Vector3):Vector3
	local diff=position-center
	local minimum=M.minimumDistance(size)
	return if diff.Magnitude<minimum then center+safeUnit(diff,fallback)*minimum else position
end
function M.look(position:Vector3,focus:Vector3,bodyUp:Vector3,rollFollow:boolean):CFrame
	local forward=safeUnit(focus-position,Vector3.new(0,0,-1))
	local reference=if rollFollow then bodyUp else Vector3.yAxis
	local projected=reference-forward*reference:Dot(forward)
	if projected.Magnitude<.08 then
		local y=Vector3.yAxis-forward*forward.Y
		projected=if y.Magnitude>.08 then y else Vector3.xAxis-forward*forward.X
	end
	return CFrame.lookAt(position,focus,safeUnit(projected,Vector3.yAxis))
end
-- Bounded local camera response to an actual replicated damage delta.
-- No perpetual shake, no effect on flight pose, exact zero for comfort.
function M.damageOffset(age:number,damage:number,reduced:boolean):Vector3
	if reduced or age<0 or age>=.28 or damage<=0 then return Vector3.zero end
	local envelope=(1-age/.28)^2*math.min(.30,.055+damage*.003)
	return Vector3.new(math.sin(age*39)*envelope,math.sin(age*31)*envelope*.45,0)
end
return M
