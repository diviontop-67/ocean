--!nonstrict
-- Exact procedural fantasy decorative module visual pose data. No physics,
-- target calculations, cooldowns, projectile mechanics or gameplay authority.
local source=if script and script.Parent then require(script.Parent:WaitForChild("SubmarineModuleRigManifest"))else require("./SubmarineModuleRigManifest")
local Rig={};local cache={}
local function finite(n)return type(n)=="number"and n==n and math.abs(n)<1e5 end
local function cf(a)
 if type(a)~="table"or #a~=12 then return nil end
 for _,v in ipairs(a)do if not finite(v)then return nil end end
 return CFrame.new(table.unpack(a))
end
local function vec(a)return Vector3.new(a[1],a[2],a[3])end
local function sorted(v)local x={v.X,v.Y,v.Z};table.sort(x);return x end
local function markerPose(p)
 if not p then return nil end
 if p:IsA("Attachment")then return p.WorldCFrame end
 return if p:IsA("BasePart")then p.CFrame else nil
end
function Rig.Get(id)
 if cache[id]then return cache[id]end
 local src=source[id];if not src then return nil end
 local d={Nodes={},Meshes={},Order={},Leaves={},SampleCount=src.SampleCount,FPS=src.FPS,
  EffectOrigin=vec(src.EffectOrigin),Source=src.Source,LeafCount=src.LeafCount}
 for name,v in pairs(src.Meshes)do
  local root=cf(v.IdleRoot);if not root or not v.Bounds or not v.Bounds.size or not v.Bounds.center then return nil end
  d.Meshes[name]={IdleRoot=root,Bounds=v.Bounds}
 end
 for name,v in pairs(src.Nodes)do
  local loc=cf(v.Local);local root=cf(v.IdleRoot);if not loc or not root then return nil end
  local n={Parent=v.Parent,Local=loc,IdleRoot=root,Leaf=v.Leaf==true}
  if v.Samples then
   if #v.Samples~=d.SampleCount then return nil end
   n.Samples={}
   for i,a in ipairs(v.Samples)do n.Samples[i]=cf(a);if not n.Samples[i]then return nil end end
  end
  d.Nodes[name]=n
 end
 local active,seen={},{}
 local function add(name)
  if seen[name]then return true end
  local n=d.Nodes[name];if not n or active[name]then return false end
  active[name]=true
  if n.Parent and not add(n.Parent)then return false end
  active[name]=nil;seen[name]=true;d.Order[#d.Order+1]=name
  if n.Leaf then d.Leaves[#d.Leaves+1]=name end
  return true
 end
 local names={};for n in pairs(d.Nodes)do names[#names+1]=n end;table.sort(names)
 for _,n in ipairs(names)do if not add(n)then return nil end end
 if #d.Leaves~=d.LeafCount or d.SampleCount<2 or d.FPS~=30 then return nil end
 cache[id]=d;return d
end
function Rig.Duration(id)
 local d=Rig.Get(id);return if d then(d.SampleCount-1)/d.FPS else 0
end
-- Sample the real baked local clip at normalized progress; compose only
-- the moving descendants and required marker nodes, never stretch parts.
-- Optional accessibility weight applies before composition so a reduced
-- moving effect origin stays exactly attached to the displayed module.
function Rig.Sample(id,t,weight)
 local d=Rig.Get(id);if not d or not finite(t)then return nil end
 weight=if finite(weight)then math.clamp(weight,0,1)else 1
 local f=1+math.clamp(t,0,1)*(d.SampleCount-1)
 local i=math.floor(f);local j=math.min(d.SampleCount,i+1);local w=f-i
 local roots={}
 for _,name in ipairs(d.Order)do
  local n=d.Nodes[name];local loc=if n.Samples then n.Local:Lerp(n.Samples[i]:Lerp(n.Samples[j],w),weight)else n.Local
  roots[name]=if n.Parent then roots[n.Parent]*loc else loc
 end
 return roots
end
-- Validate every actual authored mesh name, bounds and rest center.
-- A native import may place the MeshPart at its mesh node or bounds center;
-- retain that fixed importer offset when animating. Other transforms fail.
function Rig.ValidateTemplate(model,id,mountWorld,delta)
 local d=Rig.Get(id);if not d then return false,"UnknownModuleManifest"end
 if not model or not model:IsA("Model")then return false,"MissingModuleTemplate"end
 if not mountWorld or not delta then
  local axis=model:GetAttribute("TT_SubAxis");local marker=markerPose(model:FindFirstChild("ModuleRoot",true))
  if not marker or (axis~="AuthorPosX"and axis~="RuntimeNegZ")then return false,"MissingModuleAxis"end
  mountWorld=CFrame.new()
  delta=if axis=="AuthorPosX"then CFrame.Angles(0,math.pi*.5,0)*marker:Inverse()else marker:Inverse()
 end
 local names={}
 for _,p in ipairs(model:GetDescendants())do if p:IsA("BasePart")then
  if names[p.Name]~=nil then names[p.Name]=false else names[p.Name]=p end
 end end
 local matched={}
 for name,n in pairs(d.Meshes)do
  local leaf=names[name]
  if not leaf or not leaf:IsA("MeshPart")then return false,"MissingModuleLeaf:"..name end
  local rest=mountWorld:ToObjectSpace(delta*leaf.CFrame)
  local size=vec(n.Bounds.size);local center=n.IdleRoot:PointToWorldSpace(vec(n.Bounds.center))
  local err=math.min((rest.Position-center).Magnitude,(rest.Position-n.IdleRoot.Position).Magnitude)
  if err>math.max(.08,size.Magnitude*.07)then return false,"ModuleRestMismatch:"..name end
  local a,b=sorted(leaf.Size),sorted(size)
  for i=1,3 do if math.abs(a[i]-b[i])>math.max(.05,b[i]*.12)then return false,"ModuleScaleMismatch:"..name end end
  if d.Nodes[name]and d.Nodes[name].Leaf then matched[name]=leaf end
 end
 return true,matched,d
end
-- Call after clone's entire art has been normalized to the approved
-- cosmetic mount pose. No carrier physics changes. Clone-owned joints
-- disappear when unequipped. Static art gets root welds separately.
function Rig.Bind(root,clone,id,mountWorld)
 if not root or not mountWorld then return false,"MissingMount"end
 local ok,matched,d=Rig.ValidateTemplate(clone,id,mountWorld,CFrame.new())
 if not ok then return false,matched end
 local moving={};for _,p in pairs(matched)do moving[p]=true end
 for _,n in ipairs(clone:GetDescendants())do
  if (n:IsA("JointInstance")or n:IsA("WeldConstraint"))and(moving[n.Part0]or moving[n.Part1])then n:Destroy()end
 end
 for name,p in pairs(matched)do
  local m=Instance.new("Motor6D");m.Name="TT_ModuleRig_"..name;m.Part0=root;m.Part1=p
  m.C0=root.CFrame:ToObjectSpace(p.CFrame);m.C1=CFrame.new();m.Transform=CFrame.new()
  m:SetAttribute("TT_V12ModuleLeaf",name);m.Parent=p
 end
 clone:SetAttribute("TT_ModuleRigReady",true);clone:SetAttribute("TT_ModuleMountLocal",root.CFrame:ToObjectSpace(mountWorld))
 clone:SetAttribute("TT_ModuleRigLeafCount",d.LeafCount);clone:SetAttribute("TT_ModuleRigId",id)
 return true,moving
end
-- Client resolves the current replicated cosmetic clone by exact identity.
-- No AnimationId, no server action or physics update is required.
function Rig.ClientBinding(root,clone,id)
 local d=Rig.Get(id)
 if not d or not root or not clone or clone:GetAttribute("TT_ModuleRigReady")~=true or clone:GetAttribute("TT_ModuleRigId")~=id then return nil end
 local mount=clone:GetAttribute("TT_ModuleMountLocal")
 if typeof(mount)~="CFrame"then return nil end
 local entries={}
 for _,name in ipairs(d.Leaves)do
  local motor=clone:FindFirstChild("TT_ModuleRig_"..name,true)
  if not motor or not motor:IsA("Motor6D")or motor.Part0~=root or not motor.Part1 or not motor.Part1:IsDescendantOf(clone)then return nil end
  local rest=motor.C0
  entries[name]={Motor=motor,Rest=rest,Offset=(mount*d.Nodes[name].IdleRoot):Inverse()*rest}
 end
 local slot=clone.Name:match("^TT_EquippedCosmetic([12])$")
 local token=clone:GetAttribute("TT_ModuleBindingToken")
 -- A standalone rig fixture may have no equip slot. A real equipped
 -- replica must wait for its opaque clone identity before binding.
 if slot and (type(token)~="string"or token=="")then return nil end
 local binding={Root=root,Clone=clone,Id=id,Data=d,Mount=mount,Entries=entries,Slot=slot,Token=token}
 Rig.ResolveOrigin(binding)
 return binding
end
-- Also used by the local/observer decorative event renderer. A lookup
-- must not guess which same-named slot attachment belongs to a clone.
function Rig.FindOrigin(root,clone,slot)
 if slot~=1 and slot~=2 and slot~="1"and slot~="2"then return nil end
 if not root or not root.Parent or not clone or clone.Parent~=root.Parent or clone.Name~="TT_EquippedCosmetic"..slot
  or clone:GetAttribute("TT_ModuleRigReady")~=true then return nil end
 local token=clone:GetAttribute("TT_ModuleBindingToken")
 if type(token)~="string"or token==""then return nil end
 local name="TT_ControlEffectOrigin"..slot;local found=nil
 for _,child in ipairs(root:GetChildren())do
  if child:IsA("Attachment")and child.Name==name and child:GetAttribute("TT_ModuleBindingToken")==token then
   if found then return nil end
   found=child
  end
 end
 return found
end
function Rig.ResolveOrigin(binding)
 if not binding or not binding.Slot or not binding.Token then return nil end
 local root=binding.Root;local name="TT_ControlEffectOrigin"..binding.Slot
 local previous=binding.Origin
 if previous and previous.Parent==root and previous:IsA("Attachment")and previous.Name==name
  and previous:GetAttribute("TT_ModuleBindingToken")==binding.Token then return previous end
 -- Replica ancestry/attribute delivery may be reordered. Never pick a
 -- different clone's same-named attachment. Retry as soon as ours arrives.
 binding.Origin=Rig.FindOrigin(root,binding.Clone,binding.Slot)
 return binding.Origin
end
function Rig.IsLive(binding)
 if not binding or not binding.Root.Parent or binding.Clone.Parent~=binding.Root.Parent then return false end
 if binding.Slot and binding.Clone:GetAttribute("TT_ModuleBindingToken")~=binding.Token then return false end
 for _,e in pairs(binding.Entries)do if not e.Motor.Parent or e.Motor.Part0~=binding.Root or not e.Motor.Part1 or not e.Motor.Part1:IsDescendantOf(binding.Clone)then return false end end
 return true
end
-- t is purely cosmetic normalized clip progress from an already accepted
-- presentation cue; weight can be reduced for accessibility.
function Rig.PoseClient(binding,t,weight)
 if not Rig.IsLive(binding)or not finite(t)then return false end
 weight=if finite(weight)then math.clamp(weight,0,1)else 1
 local roots=Rig.Sample(binding.Id,t,weight);if not roots then return false end
 for name,e in pairs(binding.Entries)do
  local desired=e.Rest:Inverse()*binding.Mount*roots[name]*e.Offset
  e.Motor.Transform=if weight<=0 then CFrame.new()else desired
 end
 return true,roots
end
function Rig.ResetClient(binding)
 if not binding then return end
 for _,e in pairs(binding.Entries)do if e.Motor.Parent then e.Motor.Transform=CFrame.new()end end
 -- Use the exact attachment object captured with this cosmetic clone,
 -- never a same-named replacement origin from a newer equipped clone.
 local origin=binding.Origin
 if origin and origin.Parent==binding.Root and origin:GetAttribute("TT_ModuleBindingToken")==binding.Token then
  local roots=Rig.Sample(binding.Id,0)
  if roots and roots.EffectOrigin then origin.CFrame=binding.Mount*roots.EffectOrigin end
 end
end
return Rig
