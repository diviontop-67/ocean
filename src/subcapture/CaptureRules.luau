--!nonstrict
-- Shared, deterministic device geometry. Client draws this exact volume;
-- server alone evaluates it at actual closure time. Roblox local -Z is forward.
local Capture = {}
local V3 = if script then Vector3 else require("@lune/roblox").Vector3
local CF = if script then CFrame else require("@lune/roblox").CFrame
local function v3(x,y,z) return V3.new(x,y,z) end
local function finite(n) return type(n)=="number" and n==n and math.abs(n)<1e5 end
function Capture.FiniteVector(v)
	return typeof(v)=="Vector3" and finite(v.X) and finite(v.Y) and finite(v.Z)
end
Capture.Devices = {
	["GUPPY-01"]={Kind="Claw", NeutralY=-1.25, Reach=14, MinForward=7.5, Cone=math.rad(40), Radius=v3(1.8,1.8,2.2), Deploy=.48, Retrieve=.65, Reset=1.5, Capacity=3},
	["MANTA-02"]={Kind="Pincer", NeutralY=-.65, Reach=12, MinForward=7.0, Cone=math.rad(39), Radius=v3(1.5,1.4,1.9), Deploy=.25, Retrieve=.54, Reset=1.25, Capacity=2},
	["TORTOISE-03"]={Kind="Scoop", NeutralY=-.45, Reach=13, MinForward=9, Cone=math.rad(37), Radius=v3(3.7,2.1,2.8), Deploy=.70, Retrieve=.95, Reset=1.6, Capacity=7},
	["KRAKEN-04"]={Kind="Containment", NeutralY=-.80, Reach=12.0, MinForward=8.0, Cone=math.rad(42), Radius=v3(3.1,2.7,3.0), Deploy=.55, Retrieve=1.1, Reset=1.6, Capacity=2, LargeCapacity=1},
}
Capture.BossTether={Kind="Tether",NeutralY=-.18,Reach=21,MinForward=8,Cone=math.rad(42),Radius=v3(3.1,2.7,3.0),Deploy=.55,Retrieve=1.1,Reset=1.6,Capacity=2,LargeCapacity=1}
function Capture.Device(id,mode)
 if id=="KRAKEN-04" and mode=="Tether" then return Capture.BossTether end
 return Capture.Devices[id]
end
function Capture.WindowSeconds(species,frameId)
	if not species or species.Boss or type(species.CaptureSeconds)~="number" then return nil end
	local base=species.CaptureSeconds
	local lo,hi=species.Rarity=="Common" and 5 or species.Rarity=="Uncommon" and 7 or 10,
		species.Rarity=="Common" and 8 or species.Rarity=="Uncommon" and 12 or 18
	local factor=frameId=="MANTA-02" and .90 or frameId=="TORTOISE-03" and 1.05 or 1
	return math.floor(math.clamp(base*factor,lo,hi)*10+.5)/10
end
function Capture.ValidateAim(frameId, aim, mode)
	local d=Capture.Device(frameId,mode)
	if not d or not Capture.FiniteVector(aim) then return false,"InvalidAim" end
	local f=-aim.Z
	if f<d.MinForward or aim.Magnitude>d.Reach+1e-4 then return false,"OutsideReach" end
	if math.sqrt(aim.X*aim.X+aim.Y*aim.Y)>f*math.tan(d.Cone)+1e-4 then return false,"OutsideArc" end
	return true
end
function Capture.DefaultAim(frameId,mode)
	local d=Capture.Device(frameId,mode)
	return d and v3(0,d.NeutralY or 0,-(d.MinForward+d.Reach)*.5) or nil
end
function Capture.ToWorld(pose, localAim, device, ability, roleScale)
	if typeof(pose)~="CFrame" or not Capture.FiniteVector(localAim) or not device then return nil end
	local rx,ry,rz=device.Radius.X,device.Radius.Y,device.Radius.Z
	local scale=type(roleScale)=="number" and roleScale==roleScale and math.clamp(roleScale,1,1.26) or 1
	if device.Kind=="Scoop" then rx*=1+(scale-1)*.40;ry*=1+(scale-1)*.16 end
	-- Wide Sweep alters this explicit volume only; not an automatic capture.
	if ability=="WideSweep" and device.Kind=="Scoop" then rx*=1.12;ry*=1.08 end
	return {Kind="Ellipsoid", Pose=pose*CF.new(localAim), Center=pose:PointToWorldSpace(localAim), Radius=v3(rx,ry,rz), Reach=device.Reach}
end
function Capture.InVolume(volume, worldPoint)
	if not volume or not Capture.FiniteVector(worldPoint) then return false, math.huge end
	local offset=volume.Pose:PointToObjectSpace(worldPoint)
	local r=volume.Radius
	local q=(offset.X/r.X)^2+(offset.Y/r.Y)^2+(offset.Z/r.Z)^2
	return q<=1+1e-6, q
end
function Capture.Quality(q)
	return q<=0.25 and "Perfect" or "Secure"
end
function Capture.Eligible(species, entityState, now, frameId)
	local d=Capture.Device(frameId)
	if not d or not species or type(entityState)~="table" then return false,"InvalidTarget" end
	if entityState.State=="CAPTURED" or entityState.Claim~=nil then return false,"Unavailable" end
	if species.Boss then
		if frameId~="KRAKEN-04" then return false,"KrakenRequired" end
		return false,"ContainmentSequenceRequired"
	end
	if species.Passive then
		return entityState.State~="ESCAPE" and entityState.State~="ACTIVE", "TargetMoving"
	end
	if entityState.State=="STUNNED" and now<entityState.StateEndsAt then return true end
	if entityState.State=="RECOVERY" and now<entityState.StateEndsAt then return true end
	return false,"ReadAttackOrExpose"
end
return Capture
