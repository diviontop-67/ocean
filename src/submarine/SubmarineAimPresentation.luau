--!nonstrict
-- Cosmetic articulation from the verified artist rig and an already
-- server-authorized body-local capture aim. No hit tests, authority,
-- range grants, physics or weapon behavior. Each rigid joint stays mounted.
local Aim={}
local function finite(n)return type(n)=="number" and n==n and math.abs(n)<1e5 end
local function finiteVec(v)return typeof(v)=="Vector3" and finite(v.X) and finite(v.Y) and finite(v.Z) end
local function rot(cf)return CFrame.fromMatrix(Vector3.new(0,0,0),cf.RightVector,cf.UpVector,-cf.LookVector)end
local function rootOf(data,locals,name)
 local node=data.Nodes[name];if not node or not locals[name]then return nil end
 if node.Parent then
  local p=rootOf(data,locals,node.Parent);return if p then p*locals[name]else nil
 end
 return locals[name]
end
-- Clamp steering around the cosmetic mount's forward arc. A server-legal
-- root-centered aim can be farther sideways from that offset mount than
-- the visually articulated object can follow; preserve that truthful slack.
local function boundedDirection(v,maxAngle)
 if v.Magnitude<1e-5 then return Vector3.new(0,0,-1),true end
 local u=v.Unit;local f=Vector3.new(0,0,-1)
 local dot=math.clamp(f:Dot(u),-1,1)
 local minDot=math.cos(maxAngle)
 if dot>=minDot then return u,false end
 local side=u-f*dot
 if side.Magnitude<1e-5 then side=Vector3.new(1,0,0)end
 return f*minDot+side.Unit*math.sin(maxAngle),true
end
local function between(a,b)
 local av=a.Unit;local bv=b.Unit
 local c=math.clamp(av:Dot(bv),-1,1);local axis=av:Cross(bv)
 if axis.Magnitude<1e-6 then
  if c>0 then return CFrame.new()end
  axis=av:Cross(Vector3.new(0,1,0))
  if axis.Magnitude<1e-6 then axis=av:Cross(Vector3.new(1,0,0))end
 end
 return CFrame.fromAxisAngle(axis.Unit,math.acos(c))
end
local function blendJoint(from,to,t,keepTranslation)
 local v=from:Lerp(to,t)
 return if keepTranslation then CFrame.new(from.Position)*rot(v)else v
end
local function family(data)
 if data.Nodes.CaptureYaw and data.Nodes.CaptureShoulder then return "Guppy" end
 if data.Nodes.CaptureShoulder_L and data.Nodes.CaptureShoulder_R then return "Manta" end
 if data.Nodes.ScoopPivot then return "Tortoise" end
 if data.Nodes.ContainmentPivot then return "Kraken" end
 return nil
end
-- In a real authored capture hierarchy, the distance from mount to end
-- follows the existing folded -> extended motion, not arbitrary scaling.
-- Bisection samples only 3-4 CFrames per iteration, not the full mesh set.
local function solveFold(data,locals,fields,path,desired,weight,useCurrent,allowTranslate)
 local before={}
 local idle={};local extended={}
 for _,n in ipairs(fields)do
  local node=data.Nodes[n];if not node or not locals[n]then return nil end
  before[n]=locals[n];idle[n]=node.Poses.Idle
  extended[n]=if useCurrent then before[n]else node.Poses.AimOpen
 end
 local function evaluate(t,store)
  local candidate={}
  for _,n in ipairs(fields)do
   local c=blendJoint(idle[n],extended[n],t,not allowTranslate)
   candidate[n]=if allowTranslate then c else CFrame.new(before[n].Position)*rot(c)
  end
  local product=CFrame.new()
  for _,n in ipairs(path)do product*=candidate[n]or locals[n]end
  if store then return candidate end
  return product.Position.Magnitude
 end
 local a,b=evaluate(0,false),evaluate(1,false)
 local lower,upper=math.min(a,b),math.max(a,b)
 local t
 if math.abs(b-a)<1e-5 then t=1
 elseif desired<=lower then t=if a<b then 0 else 1
 elseif desired>=upper then t=if a>b then 0 else 1
 else
  local lo,hi=0,1
  for _=1,10 do
   local m=(lo+hi)*.5;local d=evaluate(m,false)
   if (d<desired)==(b>a) then lo=m else hi=m end
  end
  t=(lo+hi)*.5
 end
 local target=evaluate(t,true)
 for _,n in ipairs(fields)do locals[n]=blendJoint(before[n],target[n],weight,not allowTranslate)end
 return lower,upper
end
function Aim.Apply(data,locals,aim,weight)
 if type(data)~="table"or type(locals)~="table"or not finiteVec(aim)or not finite(weight)then return locals end
 weight=math.clamp(weight,0,1)
 if weight<=0 then return locals end
 local kind=family(data);if not kind then return locals end
 local pivotName=if kind=="Guppy"then "CaptureYaw"else "CaptureBase"
 local pivot=data.Nodes[pivotName];if not pivot or not locals[pivotName]or not locals.CaptureContact then return locals end
 local initial=rootOf(data,locals,pivotName);if not initial then return locals end
 local parent=if pivot.Parent then rootOf(data,locals,pivot.Parent)else CFrame.new()
 if not parent then return locals end
 local delta=aim-initial.Position
 if delta.Magnitude<.05 then return locals end
 local out=table.clone(locals)
 local wanted=delta.Magnitude
 local rangeMin,rangeMax=nil,nil
 -- Guppy keeps every fixed pivot translation and applies only the
 -- artist's real folded/open shoulder/elbow/head rotations. It never
 -- detaches telescoping geometry or stretches the arm to reach.
 if kind=="Guppy"then
  rangeMin,rangeMax=solveFold(data,out,{"CaptureShoulder","CaptureElbow","CaptureHead"},{"CaptureShoulder","CaptureElbow","CaptureHead","CaptureContact"},wanted,weight,false,false)
 elseif kind=="Tortoise"then
  -- ScoopPivot was explicitly authored with bounded extension & tilt.
  rangeMin,rangeMax=solveFold(data,out,{"ScoopPivot"},{"ScoopPivot","CaptureContact"},wanted,weight,false,true)
 elseif kind=="Kraken"then
  -- Only the artist's ordinary padded containment extension. A distant
  -- boss tether uses its separate fictional VFX, never a stretched net.
  rangeMin,rangeMax=solveFold(data,out,{"ContainmentPivot"},{"ContainmentPivot","CaptureContact"},wanted,weight,false,true)
 elseif kind=="Manta"then
  -- The shared contact marker is animated directly in root-space, while
  -- mirrored twin links remain seated on the same CaptureBase. Blend
  -- the actual folded->current pose over its authored marker interval.
  local contact=data.Nodes.CaptureContact
  local idle=contact.Poses.Idle;local current=out.CaptureContact
  local a=(idle.Position-initial.Position).Magnitude;local b=(current.Position-initial.Position).Magnitude
  rangeMin,rangeMax=math.min(a,b),math.max(a,b)
  local t=if math.abs(b-a)<1e-5 then 1 else math.clamp((wanted-a)/(b-a),0,1)
  for _,suffix in ipairs({"_L","_R"})do
   for _,stem in ipairs({"CaptureShoulder","CaptureElbow","CaptureHead"})do
    local name=stem..suffix;local n=data.Nodes[name]
    if n and out[name]then
     local target=blendJoint(n.Poses.Idle,out[name],t,true)
     out[name]=blendJoint(out[name],target,weight,true)
    end
   end
  end
  out.CaptureContact=current:Lerp(idle:Lerp(current,t),weight)
 end
 local oldPivot=rootOf(data,out,pivotName);local oldContact=rootOf(data,out,"CaptureContact")
 if not oldPivot or not oldContact then return locals end
 local currentVec=parent:VectorToObjectSpace(oldContact.Position-oldPivot.Position)
 local targetVec=parent:VectorToObjectSpace(aim-oldPivot.Position)
 if currentVec.Magnitude<1e-5 or targetVec.Magnitude<1e-5 then return locals end
 local direction,clamped=boundedDirection(targetVec,math.rad(65))
 local localPivot=out[pivotName]
 local desiredRot=between(currentVec,direction)*rot(localPivot)
 out[pivotName]=CFrame.new(localPivot.Position)*rot(localPivot):Lerp(desiredRot,weight)
 -- Manta alone has a sibling marker (not a CaptureBase descendant).
 -- Keep the cosmetic shared contact marker following the identical rigid
 -- mount correction; no change to the authoritative capture volume.
 if kind=="Manta"then
  local newPivot=rootOf(data,out,pivotName)
  local markerParent=data.Nodes.CaptureContact.Parent
  local cp=if markerParent then rootOf(data,out,markerParent)else CFrame.new()
  if newPivot and cp then out.CaptureContact=cp:ToObjectSpace(newPivot*oldPivot:ToObjectSpace(oldContact))end
 end
 local final=rootOf(data,out,"CaptureContact")
 return out, {Kind=kind,Requested=aim,VisualContact=final and final.Position or oldContact.Position,
  Error=(aim-(final and final.Position or oldContact.Position)).Magnitude,
  MinAuthoredRange=rangeMin,MaxAuthoredRange=rangeMax,DirectionClamped=clamped==true}
end
return Aim
