--!nonstrict
-- Anonymous, local game-sonar presentation. The authoritative service has
-- already checked live trip, true registry contact, water and solid LOS.
-- Never return the precise contact point, entity ID, or a selection key.
local V=if script then Vector3 else require("@lune/roblox").Vector3
local Cue={}
Cue.Cooldown=5
Cue.TTL=6
Cue.PulseSeconds=.95
Cue.MaxContacts=8 -- same accepted/visible set on desktop, touch and gamepad
Cue.MaxSpecials=2
Cue.MaxSpecialReach=65
local function finite(n)return type(n)=="number"and n==n and math.abs(n)<1e12 end
local function vector(v)
 return typeof(v)=="Vector3"and finite(v.X)and finite(v.Y)and finite(v.Z)and math.abs(v.X)<1e5 and math.abs(v.Y)<1e5 and math.abs(v.Z)<1e5
end
function Cue.Range(value)
 if value==nil then return 90 end
 if not finite(value) then return nil end
 return math.clamp(value,30,150)
end
function Cue.Echo(origin,position,range,reach,storm,now,kind,hint,threat,size)
 if not vector(origin)or not vector(position)or not finite(now)or not finite(range)or range<30 or range>150
  or not finite(reach)or reach<=0 or reach>range or (kind~="Creature"and kind~="Research"and kind~="Event")then return nil end
 local delta=position-origin;local distance=delta.Magnitude
 if not finite(distance)or distance>reach then return nil end
 local distanceBin=if storm then 16 else 8
 local angleBin=if storm then math.pi/4 else math.pi/6
 -- A rounded outer bin can exceed a genuine accepted radius (116 in a
 -- 116-stud scan used to render at 120). Bound both normal & special cues.
 local bin=math.min(reach,math.max(distanceBin,math.floor(distance/distanceBin+.5)*distanceBin))
 local yaw=math.atan2(delta.X,delta.Z);yaw=math.floor(yaw/angleBin+.5)*angleBin
 local y=math.clamp(math.floor(delta.Y/12+.5)*12,-bin,bin)
 local horizontal=math.sqrt(math.max(0,bin*bin-y*y))
 local bearing=V.new(math.sin(yaw)*horizontal,y,math.cos(yaw)*horizontal)
 -- Approximate radial return matches the single accepted expanding ring.
 -- Keep absolute expiry measured from acceptance, not arrival/render time.
 return {SignalKind=kind,Hint=hint,Threat=threat,SizeHint=size,Distance=bin,Bearing=bearing,
  ReturnAt=now+Cue.PulseSeconds*(bin/range),ExpiresAt=now+Cue.TTL}
end
return Cue
