--!nonstrict
-- Pure, local presentation inputs for accepted fish/encounter state only.
-- All positions, boundaries, attack phases and clocks come from authoritative
-- DTOs. No damage, path prediction, catch decision or client remote is here.
local V = if script then Vector3 else require("@lune/roblox").Vector3
local CF = if script then CFrame else require("@lune/roblox").CFrame
local R={}
local kinds={Dash=true,Burst=true,Ranged=true,Hold=true,Escape=true,Sweep=true,MudBurst=true}
local species={PEBBLEFIN=true,DARTFIN=true,BRISTLEBACK=true,NEEDLEFIN=true,ANCHORJAW=true,GLOWGILL=true,MIREMAW=true}
local function finite(x)return type(x)=="number" and x==x and math.abs(x)<math.huge end
local function vec(x)return typeof(x)=="Vector3" and finite(x.X) and finite(x.Y) and finite(x.Z) end
R.Finite=finite;R.Vector=vec
function R.Smooth(x)x=math.clamp(x,0,1);return x*x*(3-2*x)end
function R.Unit(v,fallback)
 if vec(v) and v.Magnitude>.001 then return v.Unit end
 return fallback or V.new(0,0,-1)
end
function R.Basis(direction)
 local f=R.Unit(direction);local up=(math.abs(f:Dot(V.yAxis))>.94) and V.xAxis or V.yAxis
 local side=f:Cross(up).Unit;return f,side,side:Cross(f).Unit
end
function R.PointOnArc(center,a,b,r,t)return center+r*(a*math.cos(t)+b*math.sin(t))end
-- A true actual carrier collision root surface, not a fabricated art socket.
-- No remote/physics use, only visual end of an already-confirmed fish hold.
function R.RootSurface(pose,size,from)
 if typeof(pose)~="CFrame" or not vec(size) or not vec(from) or math.min(size.X,size.Y,size.Z)<=.02 then return nil end
 local q=pose:PointToObjectSpace(from)
 if q.Magnitude<.05 then return nil end
 local h=size*.5;local t=math.huge
 for _,axis in ipairs({"X","Y","Z"})do if math.abs(q[axis])>1e-5 then t=math.min(t,h[axis]/math.abs(q[axis]))end end
 if not finite(t) then return nil end
 return pose:PointToWorldSpace(q*t)
end
-- Pin the exact first authorized marker for a specific accepted retrieval.
-- Pod attrs may replicate before the durable result; never silently switch
-- to the next empty chamber on that final stale claimed frame.
function R.PinClaimMarker(prior,root,claimAt,owner,speciesId,sessionId,resolve,nextEmpty,vehicleId)
 if not finite(claimAt)or type(resolve)~="function"or type(nextEmpty)~="function"then return nil,nil end
 if prior and prior.ClaimAt==claimAt and prior.Owner==owner and prior.SpeciesId==speciesId and prior.SessionId==sessionId then
  if prior.Root~=root or prior.VehicleId~=vehicleId then return prior,nil end
  local pose,attachment=resolve(root,prior.Slot)
  if attachment==prior.Attachment and typeof(pose)=="CFrame"then return prior,pose end
  return prior,nil -- lost exact marker: never substitute another during this claim.
 end
 if not root then return nil,nil end
 local slot=nextEmpty(root,speciesId=="MIREMAW");if not slot then return nil,nil end
 local pose,attachment=resolve(root,slot);if typeof(pose)~="CFrame"or not attachment then return nil,nil end
 return {Root=root,ClaimAt=claimAt,Owner=owner,SpeciesId=speciesId,SessionId=sessionId,VehicleId=vehicleId,Slot=slot,Attachment=attachment},pose
end
local frames={["GUPPY-01"]=true,["MANTA-02"]=true,["TORTOISE-03"]=true,["KRAKEN-04"]=true}
local function identity(v,limit)return type(v)=="string"and #v>=1 and #v<=limit end
-- ClaimStage is the decisive server presentation boundary. A pre-skill
-- exclusive stabilization has NO retrieval clock and must never move,
-- hide, pin a pod, or appear secured. Missing stage is not a legacy grant.
function R.TransferWindow(e,now)
 if type(e)~="table"or e.Claimed~=true or e.ClaimStage~="Retrieving"or not finite(now)
  or not species[e.SpeciesId]or not frames[e.ClaimFrameId]or not vec(e.Position)
  or not finite(e.ClaimOwner)or e.ClaimOwner<=0 or e.ClaimOwner%1~=0
  or not identity(e.ClaimVehicleId,128)or not identity(e.ClaimExpeditionId,128)
  or not finite(e.ClaimAt)or not finite(e.ClaimEndsAt)or e.ClaimAt<0
  or e.ClaimEndsAt-e.ClaimAt<.045 or e.ClaimEndsAt-e.ClaimAt>2.5
  or now<e.ClaimAt-.20 then return nil end
 return {Owner=e.ClaimOwner,VehicleId=e.ClaimVehicleId,SessionId=e.ClaimExpeditionId,FrameId=e.ClaimFrameId,
  ClaimAt=e.ClaimAt,ClaimEndsAt=e.ClaimEndsAt,Fraction=math.clamp((now-e.ClaimAt)/(e.ClaimEndsAt-e.ClaimAt),0,1),
  SpeciesId=e.SpeciesId}
end
local function marker(value)
 if typeof(value)=="CFrame"and vec(value.Position)then return value.Position end
 return nil
end
-- Pure cosmetic path from the accepted fish position to genuine composed
-- capture-device contacts only. A pod's durable socket is not a travel
-- waypoint; dragging fish visibly across solid hulls is never necessary.
function R.TransferPose(e,window,markers,reduced)
 if not window or not vec(e.Position)then return nil end
 local source=e.Position
 local h=R.Unit(e.Heading);local f=window.Fraction;local pos=source;local target=nil
 local alpha=0
 if e.SpeciesId=="MIREMAW"then
  -- A real 60-stud leviathan cannot travel through a little submarine's
  -- rear chamber. Only final accepted containment fades its body in place.
  -- Actual capsule contents still wait for the successful durable receipt.
  alpha=R.Smooth(math.clamp((f-.30)/.62,0,1))
  return {Position=source,Heading=h,Alpha=alpha,Mode="BossContainment"}
 end
 local t=f;local contact=nil
 if type(markers)=="table"and markers.Phase=="RETRIEVING"and finite(markers.At)and finite(markers.EndsAt)
  and math.abs(markers.At-window.ClaimAt)<=.20 and math.abs(markers.EndsAt-window.ClaimEndsAt)<=.20
  and finite(markers.Progress)then
  t=math.clamp(markers.Progress,0,1)
  contact=marker(markers.CaptureContact)
 end
 local claw=contact
 if contact and markers.DualNet==true and window.FrameId=="GUPPY-01"then
  local c,n,s=marker(markers.ClawContact),marker(markers.NetContact),marker(markers.NetStow)
  if c and n and s then
   if t<=.20 then target=c;pos=source:Lerp(c,R.Smooth(t/.20))
   elseif t<=.52 then target=n;pos=c:Lerp(n,R.Smooth((t-.20)/.32))
   elseif t<=.86 then target=s;pos=n:Lerp(s,R.Smooth((t-.52)/.34))
   else pos=s;target=s end
   alpha=R.Smooth(math.clamp((math.max(f,t)-.79)/.17,0,1))
   if target and (target-pos).Magnitude>.04 then h=R.Unit(target-pos,h)end
   return {Position=pos,Heading=h,Alpha=alpha,Mode="DualNet"}
  end
 end
 if claw then
  -- Only after the actual winning rig begins closing do we move into the
  -- instrument; the rest tracks its same real folding contact, not a
  -- guessed destination. Fading into containment is purely provisional.
  target=claw;pos=source:Lerp(claw,R.Smooth(math.clamp(t/.25,0,1)))
  alpha=R.Smooth(math.clamp((math.max(f,t)-.70)/.25,0,1))
  if (claw-pos).Magnitude>.04 then h=R.Unit(claw-pos,h)end
  return {Position=pos,Heading=h,Alpha=alpha,Mode="AuthoredContact"}
 end
 -- Real accepted transfer, but native marker isn't available/streamed.
 -- Preserve the true creature position and fade there; no false net,
 -- claw, pod path or guessed marker. Stabilizing never reaches this path.
 alpha=R.Smooth(math.clamp((f-.76)/.20,0,1))
 return {Position=source,Heading=h,Alpha=alpha,Mode="NoMarker"}
end
function R.Describe(e,now,viewerUid,eye,displayed)
 if type(e)~="table" or not finite(now) or type(e.Id)~="string" or #e.Id<1 or #e.Id>160 or not species[e.SpeciesId] or not vec(e.Position) or e.Claimed==true then return nil end
 if not vec(displayed) then displayed=e.Position end
 local dist=if vec(eye) then (e.Position-eye).Magnitude else 0
 local giant=e.SpeciesId=="MIREMAW";local tel=e.Telegraph;local len=if finite(e.Length) then math.clamp(e.Length,.5,65) else 3
 local row={Id=e.Id,Position=displayed,Length=len,SpeciesId=e.SpeciesId,Distance=dist,Velocity=if vec(e.Velocity)then e.Velocity else V.zero,Heading=R.Unit(e.Heading),Giant=giant,Priority=0}
 if type(tel)=="table" and kinds[tel.Kind] and vec(tel.Origin) and vec(tel.TargetPoint) and vec(tel.Direction) and finite(tel.Radius) and (tel.Radius>0 or (tel.Kind=="Escape"and tel.Radius==0)) and tel.Radius<=24
 and finite(tel.StartsAt) and finite(tel.ActiveAt) and finite(tel.EndsAt) and tel.StartsAt<=tel.ActiveAt and tel.ActiveAt<=tel.EndsAt and tel.EndsAt-tel.StartsAt<=12
 and now>=tel.StartsAt-.10 and now<tel.EndsAt and dist<=(giant and 115 or 75)then
  local mode=e.State
  if not (mode=="TELL"or mode=="ACTIVE"or mode=="HOLDING"or mode=="ESCAPE")then return nil end
  if mode=="HOLDING" and (tel.Kind~="Hold" or type(e.Hold)~="table"or not finite(e.Hold.Owner)or not finite(e.Hold.EndsAt)or now>=e.Hold.EndsAt)then return nil end
  if mode=="ESCAPE"and tel.Kind~="Escape"then return nil end
  -- Never predict the active event from clock alone: only accepted ACTIVE
  -- snapshot advances the cosmetic action. A late TELL stays a warning.
  if mode=="ACTIVE" or mode=="ESCAPE" then if now<tel.ActiveAt-.10 then return nil end end
  row.Kind=tel.Kind;row.Mode=mode;row.Origin=tel.Origin;row.Target=tel.TargetPoint;row.Direction=R.Unit(tel.Direction)
  row.Radius=tel.Radius -- exact server-approved visual boundary, never enlarged.
  row.Targeted=finite(viewerUid) and tel.TargetUserId==viewerUid
  row.Progress=if mode=="TELL" then math.clamp((now-tel.StartsAt)/math.max(.01,tel.ActiveAt-tel.StartsAt),0,1)else math.clamp((now-tel.ActiveAt)/math.max(.01,tel.EndsAt-tel.ActiveAt),0,1)
  row.Priority=(row.Targeted and 8 or 0)+(giant and 4 or 0)+(mode=="HOLDING" and 5 or mode=="ACTIVE" and 3 or 2)
  row.HoldOwner=mode=="HOLDING" and e.Hold.Owner or nil;row.HoldProgress=mode=="HOLDING" and math.clamp(finite(e.Hold.Progress)and e.Hold.Progress or 0,0,1)or nil
  return row
 end
 -- A real failed capture sets a short reaction, and timed expiry gives an
 -- actual 2.4-second fleeing motion. Show the initial wake only, not a
 -- persistent effect for the entire personal recapture cooldown.
 local endAt=nil;local start=nil
 if finite(e.FleeUntil) and now<e.FleeUntil then start=e.FleeUntil-2.4;endAt=start+.76
 elseif e.ReactionKind=="MissEscape" and finite(e.ReactionUntil) and now<e.ReactionUntil then start=e.ReactionUntil-.45;endAt=e.ReactionUntil end
 if finite(start) and finite(endAt) and now>=start-.05 and now<endAt and dist<=55 then
  row.Kind="Escape";row.Mode="FLEE";row.Progress=math.clamp((now-start)/math.max(.01,endAt-start),0,1);row.Priority=1;return row
 end
 return nil
end
function R.Receipt(receipt,pose,start,now)
 if type(receipt)~="table"or receipt.Outcome~="Secured"or type(receipt.ReceiptId)~="string"or #receipt.ReceiptId==0 or not species[receipt.SpeciesId]or typeof(pose)~="CFrame"or not finite(start)or not finite(now)or now<start-.02 or now>=start+.74 then return nil end
 return {Id="receipt/"..receipt.ReceiptId,Kind="Receipt",Mode="RESULT",Position=pose.Position,Pose=pose,Giant=receipt.SpeciesId=="MIREMAW",Perfect=receipt.Quality=="Perfect",Priority=20,Distance=0,Progress=math.clamp((now-start)/.74,0,1)}
end
function R.Select(rows,mobile)
 local byId={};local list={}
 for _,r in ipairs(rows or {})do if type(r)=="table"and type(r.Id)=="string"and finite(r.Priority)and finite(r.Distance)then local p=byId[r.Id];if not p or r.Priority>p.Priority then byId[r.Id]=r end end end
 for _,r in pairs(byId)do table.insert(list,r)end
 table.sort(list,function(a,b)if a.Priority~=b.Priority then return a.Priority>b.Priority end;if a.Distance~=b.Distance then return a.Distance<b.Distance end;return a.Id<b.Id end)
 local cap=mobile and 4 or 6;while #list>cap do table.remove(list)end;return list
end
R.Budget={Mobile=4,Desktop=6,PartsPerSet=22}
return R
