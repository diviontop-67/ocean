--!nonstrict
-- Cosmetic game-camera focus only. Never writes a camera, vehicle, input,
-- capture state, aim/reticle position or remote. One explicit selection token
-- is either softly framed or retired. No target enumeration or reacquisition.
local V=Vector3
local F={}
F.MaxAge=.45
F.FutureTolerance=.20
F.MaxRange=30
F.MaxOffset=2.4
F.MaxAngle=math.rad(5)
F.ManualHold=.18
local function finite(v)return type(v)=="number"and v==v and math.abs(v)<1e12 end
local function vector(v)return typeof(v)=="Vector3"and finite(v.X)and finite(v.Y)and finite(v.Z)end
local function whole(v,low,high)return finite(v)and v%1==0 and v>=low and v<=high end
local function id(v,max)return type(v)=="string"and #v>0 and #v<=(max or 256)end
local function validIdentity(a)
 return type(a)=="table"and id(a.WorldSessionId)and id(a.VehicleId)and id(a.ExpeditionId)and id(a.FrameId,48)and whole(a.Generation,0,4294967295)
end
local function copyIdentity(a)
 return {WorldSessionId=a.WorldSessionId,VehicleId=a.VehicleId,ExpeditionId=a.ExpeditionId,FrameId=a.FrameId,Generation=a.Generation}
end
local function matches(a,b)
 return a~=nil and type(b)=="table"and a.WorldSessionId==b.WorldSessionId and a.VehicleId==b.VehicleId and a.ExpeditionId==b.ExpeditionId and a.FrameId==b.FrameId and a.Generation==b.Generation
end
function F.new()
 return {Identity=nil,Serial=0,TargetId=nil,Blocked=false,Active=false,Offset=V.zero,ManualRemaining=0}
end
function F.Stop(s)
 if s.Serial>0 then s.Blocked=true end
 s.Active=false;s.Offset=V.zero
 return V.zero
end
function F.Manual(s)
 F.Stop(s);s.ManualRemaining=F.ManualHold
end
function F.Offer(s,dt,externalAllowed)
 local elapsed=if finite(dt)then math.clamp(dt,0,.1)else 0
 s.ManualRemaining=math.max(0,(s.ManualRemaining or 0)-elapsed)
 return externalAllowed==true and s.ManualRemaining<=0
end
local function syncIdentity(s,actor)
 if not validIdentity(actor)then F.Stop(s);return false end
 if not matches(s.Identity,actor)then
  s.Identity=copyIdentity(actor);s.Serial=0;s.TargetId=nil;s.Blocked=false;s.Active=false;s.Offset=V.zero
 end
 return true
end
local function token(row)
 return type(row)=="table"and id(row.Id)and whole(row.SelectionSerial,1,4294967295)
end
function F.Validate(actor,row,now,rootPosition)
 if not validIdentity(actor)or not matches(actor,row)or not token(row) then return false,"Identity" end
 if (actor.Phase~="Flight"and actor.Phase~="Capture")or actor.CrashRecoveryPending==true or not finite(actor.Hull)or actor.Hull<=0 then return false,"Inactive"end
 if row.Eligible~=true or row.Visible~=true then return false,"NotVisibleEligible" end
 if not finite(now)or not finite(row.ServerTime)or now-row.ServerTime>F.MaxAge or now-row.ServerTime< -F.FutureTolerance then return false,"Stale"end
 if not vector(row.Position)or not finite(row.RangeLimit)or row.RangeLimit<=0 or typeof(actor.Pose)~="CFrame" then return false,"InvalidPosition"end
 local maxRange=math.min(F.MaxRange,row.RangeLimit)
 if (row.Position-actor.Pose.Position).Magnitude>maxRange+.001 then return false,"Range"end
 if rootPosition~=nil and (not vector(rootPosition)or (row.Position-rootPosition).Magnitude>maxRange+.001)then return false,"Range"end
 return true
end
-- A small perpendicular look offset, never a chase-position correction.
-- Limit the actual visual angle even when an ordinary chase camera zooms.
function F.Desired(target,baseFocus,cameraPosition)
 if not vector(target)or not vector(baseFocus)or not vector(cameraPosition)then return nil end
 local look=baseFocus-cameraPosition
 local length=look.Magnitude
 if length<.1 then return nil end
 local forward=look/length
 local toward=target-cameraPosition
 if toward.Magnitude<.1 or toward:Dot(forward)<=.1 then return nil end
 local delta=target-baseFocus
 local lateral=delta-forward*delta:Dot(forward)
 local cap=math.min(F.MaxOffset,length*math.tan(F.MaxAngle))
 local wanted=lateral*.14
 if wanted.Magnitude>cap then wanted=wanted.Unit*cap end
 return wanted,forward,cap
end
function F.Step(s,dt,actor,row,now,allowed,baseFocus,cameraPosition,rootPosition)
 if not syncIdentity(s,actor)then return V.zero end
 -- New serial = new explicit player selection, not a per-packet refresh.
 -- Stale, nonmatching or replaced identities never arm a look.
 if not matches(s.Identity,row)or not token(row) then return F.Stop(s) end
 if row.SelectionSerial<s.Serial or (row.SelectionSerial==s.Serial and row.Id~=s.TargetId)then return F.Stop(s)end
 if row.SelectionSerial>s.Serial then
  s.Serial=row.SelectionSerial;s.TargetId=row.Id;s.Blocked=false;s.Active=false;s.Offset=V.zero
 end
 if allowed~=true or s.ManualRemaining>0 or s.Blocked then return F.Stop(s)end
 if not F.Validate(actor,row,now,rootPosition)then return F.Stop(s)end
 local wanted,forward,cap=F.Desired(row.Position,baseFocus,cameraPosition)
 if not wanted then return F.Stop(s)end
 local elapsed=if finite(dt)then math.clamp(dt,0,.1)else 0
 local alpha=1-math.exp(-elapsed*7)
 local offset=s.Offset:Lerp(wanted,alpha)
 -- Previous offset may have been calculated against a different horizon
 -- or zoom. Reproject onto the current camera's lateral plane and cap.
 offset-=forward*offset:Dot(forward)
 if offset.Magnitude>cap then offset=offset.Unit*cap end
 s.Offset=offset;s.Active=true;return offset
end
return F
