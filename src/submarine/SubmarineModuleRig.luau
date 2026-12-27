--!nonstrict
-- Exact procedural fantasy decorative module visual pose data. No physics,
-- target calculations, cooldowns, projectile mechanics or gameplay authority.
local source=if script and script.Parent then require(script.Parent:WaitForChild("SubmarineModuleRigManifest"))else require("./SubmarineModuleRigManifest")
-- Optional source-only art revision. Partial Studio sync leaves the exact
-- historical artist manifest usable, never waits for the new data.
local stylized=nil
if script and script.Parent then
 local m=script.Parent:FindFirstChild("SubmarineStylizedModuleManifest")
 if m and m:IsA("ModuleScript")then local ok,v=pcall(require,m);if ok then stylized=v end end
else stylized=require("./SubmarineStylizedModuleManifest")end
local Rig={};local cache={}
local VARIANT="StylizedNear"
local A_VARIANT="TT_ModuleArtVariant"
local A_SHA="TT_ModuleArtAssetSHA256"
local A_RIG="TT_ModuleArtRigSHA256"
local A_PROOF="TT_ModuleArtImportVerified"
local A_LOG="TT_ModuleArtSourceImportRecord"
local A_MESH="TT_ModuleArtNativeMeshId"
local A_BOUND="TT_ModuleRigAssetRevision"
local PACKET="88ec49026c24d17e1a200fa1627b12f7f7ce0b63b16eed94ad51a0bb10fc4c95"
local function approved(id)
 if type(stylized)~="table"or stylized.Schema~="StylizedModuleNearV1"or stylized.SourcePacketSHA256~=PACKET or type(stylized.Items)~="table"then return nil end
 local d=stylized.Items[id]
 if type(d)~="table"or d.Id~=id or d.Variant~=VARIANT or type(d.AssetSHA256)~="string"or #d.AssetSHA256~=64 or type(d.RigSHA256)~="string"or #d.RigSHA256~=64 or type(d.Nodes)~="table"or type(d.Meshes)~="table"or type(d.Markers)~="table"or d.SampleCount~=36 or d.FPS~=30 then return nil end
 return d
end
local function sourceLog(x)return type(x)=="string"and #x>=3 and #x<=240 and x:find("%S")~=nil end
local function revision(model,id)
 local v=model:GetAttribute(A_VARIANT);local sha=model:GetAttribute(A_SHA);local rig=model:GetAttribute(A_RIG);local proof=model:GetAttribute(A_PROOF);local log=model:GetAttribute(A_LOG)
 if v==nil and sha==nil and rig==nil and proof==nil and log==nil then return true,nil end
 local d=approved(id)
 if not d or v~=VARIANT or sha~=d.AssetSHA256 or rig~=d.RigSHA256 or proof~=true or not sourceLog(log)then return false,nil end
 return true,sha
end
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
 if p:IsA("Bone")then return nil end
 if p:IsA("Attachment")then
  if p.Parent and p.Parent:IsA("BasePart")then return p.Parent.CFrame*p.CFrame end
  return p.WorldCFrame
 end
 return if p:IsA("BasePart")then p.CFrame else nil
end
function Rig.Get(id,artRevision)
 if type(id)~="string"then return nil end
 local src=if artRevision==nil then source[id]else approved(id)
 if not src or (artRevision~=nil and src.AssetSHA256~=artRevision)then return nil end
 local key=artRevision or id
 if cache[key]then return cache[key]end
 local d={Nodes={},Meshes={},Order={},Leaves={},SampleCount=src.SampleCount,FPS=src.FPS,
  EffectOrigin=vec(src.EffectOrigin),Source=src.Source,LeafCount=src.LeafCount,ArtRevision=artRevision}
 if artRevision then
  d.RigSHA256=src.RigSHA256;d.TemplateName=src.TemplateName;d.Markers={};d.MarkerCount=src.MarkerCount;d.MeshCount=src.MeshCount
  for name,a in pairs(src.Markers)do d.Markers[name]=cf(a);if not d.Markers[name]then return nil end end
 end
 for name,v in pairs(src.Meshes)do
  local root=cf(v.IdleRoot);if not root or not v.Bounds or not v.Bounds.size or not v.Bounds.center then return nil end
  d.Meshes[name]={IdleRoot=root,Bounds=v.Bounds,AlphaMode=v.AlphaMode,DoubleSided=v.DoubleSided}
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
 cache[key]=d;return d
end
function Rig.Duration(id,artRevision)
 local d=Rig.Get(id,artRevision);return if d then(d.SampleCount-1)/d.FPS else 0
end
-- Sample the real baked local clip at normalized progress; compose only
-- the moving descendants and required marker nodes, never stretch parts.
-- Optional accessibility weight applies before composition so a reduced
-- moving effect origin stays exactly attached to the displayed module.
function Rig.Sample(id,t,weight,artRevision)
 local d=Rig.Get(id,artRevision);if not d or not finite(t)then return nil end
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
-- Independent source-import receipt and measured native properties. Never
-- manufacture a Roblox ID, inspect attack behavior or infer permission from
-- a same-named model. Native binary contents are not hashable here; exact
-- source-file digest/appearance are operator attestations, and every actual
-- loaded native leaf ID + signed pose + size/aspect is separately checked.
local function assetId(value)
 if type(value)~="string"or #value>64 then return nil end
 local n=value:match("^([1-9]%d*)$")or value:match("^rbxassetid://([1-9]%d*)$")
 return if n and #n<=20 then n else nil
end
local function get(p,k)local ok,v=pcall(function()return p[k]end);return if ok then v else nil end
local function validCF(x)
 if typeof(x)~="CFrame"then return false end
 for _,n in ipairs({x:GetComponents()})do if not finite(n)then return false end end
 return true
end
local function validVec(x)return typeof(x)=="Vector3"and finite(x.X)and finite(x.Y)and finite(x.Z)end
local function noTexture(x)return x==nil or x==""or x=="0"or x=="rbxassetid://0"end
local function noContent(p,k)
 local x=get(p,k);if x==nil then return true end
 local ok,kind=pcall(function()return x.SourceType end)
 return ok and tostring(kind)=="Enum.ContentSourceType.None"
end
local function closeBasis(a,b)
 return math.max((a.XVector-b.XVector).Magnitude,(a.YVector-b.YVector).Magnitude,(a.ZVector-b.ZVector).Magnitude)<=.025
end
local function axisSize(offset,size)
 local x,seen={},{};local n={size.X,size.Y,size.Z}
 for i,v in ipairs({offset.XVector,offset.YVector,offset.ZVector})do
  local a={math.abs(v.X),math.abs(v.Y),math.abs(v.Z)}
  local j=if a[1]>=a[2]and a[1]>=a[3]then 1 elseif a[2]>=a[3]then 2 else 3
  if a[j]<.9995 or seen[j]then return nil end
  seen[j]=true;x[i]=n[j]
 end
 return Vector3.new(table.unpack(x))
end
local function exactNative(model,d,mountWorld,delta,ids,axisOverride)
 if not model or not model:IsA("Model")then return false,"MissingModuleTemplate"end
 if model.Archivable~=true then return false,"ModuleArtNotArchivable"end
 local all=model:GetDescendants();if #all>192 then return false,"ModuleArtTooManyNodes"end
 local meshes,markers={},{};local mc,nc=0,0
 for _,p in ipairs(all)do
  local name=p.Name
  if p.Archivable~=true then return false,"ModuleArtNotArchivable:"..name end
  if p:IsA("Bone")then return false,"ModuleArtUnexpectedBone:"..name
  elseif p:IsA("MeshPart")then
   if not d.Meshes[name]or meshes[name]then return false,"ModuleArtUnexpectedMesh:"..name end
   meshes[name]=p;mc+=1
  elseif p:IsA("BasePart")or p:IsA("Attachment")then
   if not d.Markers[name]or markers[name]then return false,"ModuleArtUnexpectedMarker:"..name end
   if p:IsA("BasePart")and (p.Transparency~=1 or p.CanCollide or p.CanTouch or p.CanQuery)then return false,"ModuleArtVisibleOrPhysicalMarker:"..name end
   markers[name]=p;nc+=1
  elseif (not p:IsA("Model")and not p:IsA("Folder"))or d.Markers[name]or d.Meshes[name]then return false,"ModuleArtUnexpectedObject:"..name end
 end
 if mc~=d.MeshCount or nc~=d.MarkerCount then return false,"ModuleArtExactNodeCount"end
 local axis=axisOverride or model:GetAttribute("TT_SubAxis")
 if axis~="AuthorPosX"and axis~="RuntimeNegZ"then return false,"MissingModuleAxis"end
 local rootPose=markerPose(markers.ModuleRoot)
 if not validCF(rootPose)then return false,"MissingModuleAxis"end
 if not mountWorld and not delta then
  mountWorld=CFrame.new();delta=if axis=="AuthorPosX"then CFrame.Angles(0,math.pi*.5,0)*rootPose:Inverse()else rootPose:Inverse()
 end
 if not validCF(mountWorld)or not validCF(delta)then return false,"ModuleArtInvalidMount"end
 for name,c in pairs(d.Markers)do
  local p=markerPose(markers[name]);if not validCF(p)then return false,"ModuleArtMissingMarker:"..name end
  local rest=mountWorld:ToObjectSpace(delta*p)
  -- ModuleRoot is the explicit axis anchor itself.
  if (rest.Position-c.Position).Magnitude>.025 or (name~="ModuleRoot"and not closeBasis(rest,c))then return false,"ModuleArtMarkerPose:"..name end
 end
 local matched={}
 for name,n in pairs(d.Meshes)do
  local p=meshes[name];if not p then return false,"ModuleArtMissingMesh:"..name end
  local actual=assetId(get(p,"MeshId"));local expected=assetId(if ids then ids[name]else p:GetAttribute(A_MESH))
  if not actual or actual~=expected then return false,"ModuleArtMeshId:"..name end
  if get(p,"HasSkinnedMesh")~=false or not noTexture(get(p,"TextureID"))or not noContent(p,"TextureContent")then return false,"ModuleArtNotRigidSolidColor:"..name end
  if p.CanCollide or p.CanTouch or p.CanQuery then return false,"ModuleArtPhysicalLeaf:"..name end
  if not finite(p.Transparency)or p.Transparency<0 or p.Transparency>=.995 or (n.AlphaMode=="OPAQUE"and p.Transparency>.02)then return false,"ModuleArtTransparency:"..name end
  if n.DoubleSided and p.DoubleSided~=true then return false,"ModuleArtDoubleSided:"..name end
  if not validCF(p.CFrame)or not validVec(p.Size)then return false,"ModuleArtBadTransform:"..name end
  local rest=mountWorld:ToObjectSpace(delta*p.CFrame);local offset=n.IdleRoot:Inverse()*rest
  local center=vec(n.Bounds.center);local size=axisSize(offset,vec(n.Bounds.size))
  if not size then return false,"ModuleArtSignedAxis:"..name end
  if math.min(offset.Position.Magnitude,(offset.Position-center).Magnitude)>math.max(.018,size.Magnitude*.025)then return false,"ModuleArtRestPose:"..name end
  local a,b=p.Size,size
  if math.min(a.X,a.Y,a.Z)<=0 or math.abs(a.X-b.X)>math.max(.008,b.X*.06)or math.abs(a.Y-b.Y)>math.max(.008,b.Y*.06)or math.abs(a.Z-b.Z)>math.max(.008,b.Z*.06)then return false,"ModuleArtRestSize:"..name end
  local m=get(p,"MeshSize")
  if not validVec(m)or math.min(m.X,m.Y,m.Z)<0 or math.max(m.X,m.Y,m.Z)<=.00001 or math.max(b.X,b.Y,b.Z)<=.00001 or (m/math.max(m.X,m.Y,m.Z)-b/math.max(b.X,b.Y,b.Z)).Magnitude>.06 then return false,"ModuleArtMeshContentBounds:"..name end
  if d.Nodes[name]and d.Nodes[name].Leaf then matched[name]=p end
 end
 return true,matched,d
end
-- Read-only operator preflight. A receipt obtained independently from the
-- actual import log is mandatory. Never use the candidate's own attributes
-- as evidence for this operator attestation. No mutation or publication.
function Rig.VerifyNativeCandidate(model,id,receipt,axis)
 local raw=approved(id)
 if not raw or type(receipt)~="table"or receipt.Schema~="TempestTideNativeModuleImportReceiptV1"or receipt.ItemId~=id or receipt.Variant~=VARIANT
  or receipt.AssetSHA256~=raw.AssetSHA256 or receipt.RigSHA256~=raw.RigSHA256 or receipt.SourceFileSHA256Checked~=true or receipt.NativeAppearanceReviewed~=true
  or not sourceLog(receipt.SourceImportRecord)or type(receipt.MeshIds)~="table"or (axis~="AuthorPosX"and axis~="RuntimeNegZ")then return false,"ModuleArtSourceReceipt"end
 for name,v in pairs(receipt.MeshIds)do if not raw.Meshes[name]or not assetId(v)then return false,"ModuleArtSourceReceiptMesh"end end
 local d=Rig.Get(id,raw.AssetSHA256);if not d then return false,"ModuleArtSourceManifest"end
 local ok,why=exactNative(model,d,nil,nil,receipt.MeshIds,axis)
 if not ok then return false,why end
 return true,{AssetSHA256=raw.AssetSHA256,RigSHA256=raw.RigSHA256,Variant=VARIANT,TemplateName=d.TemplateName,MeshCount=d.MeshCount,MarkerCount=d.MarkerCount,NativeBinaryDigestVerified=false,OperatorProvenanceOnly=true}
end
-- New art is optional and can never shadow the historical model on a
-- failed or partial import. Ambiguous duplicate names are not selected.
local function unique(folder,name)
 if not folder then return nil end
 local result=nil
 for _,p in ipairs(folder:GetChildren())do if p.Name==name then if result then return nil end;result=p end end
 return result
end
function Rig.SelectTemplate(folder,id,legacyOnly)
 local d=if legacyOnly then nil else approved(id)
 local candidate=d and unique(folder,d.TemplateName)
 if candidate and candidate:IsA("Model")then
  local ok,rev=revision(candidate,id)
  if ok and rev==d.AssetSHA256 then
   local success,accepted=pcall(Rig.ValidateTemplate,candidate,id)
   if success and accepted then return candidate,rev end
  end
 end
 local legacy=unique(folder,id)
 if legacy and legacy:IsA("Model")then
  local ok,rev=revision(legacy,id)
  if ok and rev==nil and Rig.ValidateTemplate(legacy,id)then return legacy,nil end
 end
 return nil,nil
end
-- Validate every actual authored mesh name, bounds and rest center.
-- A native import may place the MeshPart at its mesh node or bounds center;
-- retain that fixed importer offset when animating. Other transforms fail.
function Rig.ValidateTemplate(model,id,mountWorld,delta)
 if not model or not model:IsA("Model")then return false,"MissingModuleTemplate"end
 local verified,artRevision=revision(model,id);if not verified then return false,"ModuleArtUnverifiedRevision"end
 local d=Rig.Get(id,artRevision);if not d then return false,"UnknownModuleManifest"end
 if artRevision then return exactNative(model,d,mountWorld,delta,nil,nil)end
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
 clone:SetAttribute("TT_ModuleRigLeafCount",d.LeafCount);clone:SetAttribute("TT_ModuleRigId",id);clone:SetAttribute(A_BOUND,d.ArtRevision)
 return true,moving
end
-- Client resolves the current replicated cosmetic clone by exact identity.
-- No AnimationId, no server action or physics update is required.
function Rig.ClientBinding(root,clone,id)
 if not root or not clone or clone:GetAttribute("TT_ModuleRigReady")~=true or clone:GetAttribute("TT_ModuleRigId")~=id then return nil end
 local verified,rev=revision(clone,id);if not verified or clone:GetAttribute(A_BOUND)~=rev then return nil end
 local d=Rig.Get(id,rev);if not d or (rev and clone:GetAttribute("TT_ModuleRigLeafCount")~=d.LeafCount)then return nil end
 local mount=clone:GetAttribute("TT_ModuleMountLocal")
 if typeof(mount)~="CFrame"then return nil end
 local entries={}
 for _,name in ipairs(d.Leaves)do
  local motor=clone:FindFirstChild("TT_ModuleRig_"..name,true)
  if not motor or not motor:IsA("Motor6D")or motor.Part0~=root or not motor.Part1 or not motor.Part1:IsDescendantOf(clone)then return nil end
  local rest=motor.C0
  if rev then
   local part=motor.Part1
   if motor:GetAttribute("TT_V12ModuleLeaf")~=name or motor.Parent~=part or part.Name~=name or not part:IsA("MeshPart")or part.CanCollide or part.CanTouch or part.CanQuery or not part.Massless
    or assetId(get(part,"MeshId"))==nil or assetId(get(part,"MeshId"))~=assetId(part:GetAttribute(A_MESH))then return nil end
  end
  entries[name]={Motor=motor,Rest=rest,Offset=(mount*d.Nodes[name].IdleRoot):Inverse()*rest}
 end
 local slot=clone.Name:match("^TT_EquippedCosmetic([12])$")
 local token=clone:GetAttribute("TT_ModuleBindingToken")
 -- A standalone rig fixture may have no equip slot. A real equipped
 -- replica must wait for its opaque clone identity before binding.
 if slot and (type(token)~="string"or token=="")then return nil end
 local binding={Root=root,Clone=clone,Id=id,Data=d,Mount=mount,Entries=entries,Slot=slot,Token=token,ArtRevision=rev}
 Rig.ResolveOrigin(binding)
 return binding
end
-- Also used by the local/observer decorative event renderer. A lookup
-- must not guess which same-named slot attachment belongs to a clone.
function Rig.FindOrigin(root,clone,slot)
 if slot~=1 and slot~=2 and slot~="1"and slot~="2"then return nil end
 if not root or not root.Parent or not clone or clone.Parent~=root.Parent or clone.Name~="TT_EquippedCosmetic"..slot
  or clone:GetAttribute("TT_ModuleRigReady")~=true then return nil end
 local ok,rev=revision(clone,clone:GetAttribute("TT_ModuleRigId"))
 if not ok or rev~=clone:GetAttribute(A_BOUND)then return nil end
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
 local ok,rev=revision(binding.Clone,binding.Id)
 if not ok or rev~=binding.ArtRevision or binding.Clone:GetAttribute(A_BOUND)~=rev or binding.Clone:GetAttribute("TT_ModuleBindingToken")~=binding.Token then return nil end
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
 local verified,rev=revision(binding.Clone,binding.Id)
 if not verified or rev~=binding.ArtRevision or binding.Clone:GetAttribute(A_BOUND)~=rev then return false end
 for _,e in pairs(binding.Entries)do if not e.Motor.Parent or e.Motor.Part0~=binding.Root or not e.Motor.Part1 or not e.Motor.Part1:IsDescendantOf(binding.Clone)then return false end end
 return true
end
-- t is purely cosmetic normalized clip progress from an already accepted
-- presentation cue; weight can be reduced for accessibility.
function Rig.PoseClient(binding,t,weight)
 if not Rig.IsLive(binding)or not finite(t)then return false end
 weight=if finite(weight)then math.clamp(weight,0,1)else 1
 local roots=Rig.Sample(binding.Id,t,weight,binding.ArtRevision);if not roots then return false end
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
  local roots=Rig.Sample(binding.Id,0,nil,binding.ArtRevision)
  if roots and roots.EffectOrigin then origin.CFrame=binding.Mount*roots.EffectOrigin end
 end
end
return Rig
