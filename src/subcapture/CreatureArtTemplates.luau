--!nonstrict
-- Explicit optional native-import contract for the actual approved creature
-- source. Source SHA is an importer's attestation, NOT proof of native upload.
-- Nothing here changes fish registration, hit/catch dimensions or rewards.
local Manifest=if script and script.Parent then require(script.Parent.CreatureArtManifest)else require("./CreatureArtManifest")
local V=if script then Vector3 else require("@lune/roblox").Vector3
local A={}
local ATTR_VERIFIED="TT_CreatureArtVerified"
local ATTR_SHA="TT_CreatureArtSourceSHA256"
local ATTR_AXIS="TT_CreatureArtAxis"
local ATTR_MESH="TT_CreatureArtMeshId"
local function finite(x)return type(x)=="number"and x==x and math.abs(x)<math.huge end
local function vec(x)return typeof(x)=="Vector3"and finite(x.X)and finite(x.Y)and finite(x.Z)end
local function assetId(value)
 -- Studio-imported actual mesh references, not invented placeholder IDs.
 if type(value)~="string" then return false end
 local id=value:match("^rbxassetid://(%d+)$")or value:match("^https?://www%.roblox%.com/asset/%?id=(%d+)$")
 return id~=nil and #id<=20 and id:match("[1-9]")~=nil
end
local function inspect(source,key,expected,approved,operatorIds)
 if not(source:IsA("Model")or source:IsA("MeshPart"))then return nil,"NotModel"end
 local descendants=source:GetDescendants()
 -- Bounded, read-only structural check. A historical trusted unmarked rig
 -- can still use its previous body/fin playback, but never the new extras.
 if #descendants>512 then return nil,"TooManyNodes"end
 local meshes,leaves,bones={}, {},0
 if source:IsA("MeshPart")then table.insert(meshes,source)end
 for _,d in ipairs(descendants)do
  if d:IsA("Script")or d:IsA("LocalScript")or d:IsA("ModuleScript")then return nil,"ExecutableDescendant"end
  if d:IsA("MeshPart")then table.insert(meshes,d)
  elseif d:IsA("BasePart")then table.insert(leaves,d)
  elseif d:IsA("Bone")then bones+=1 end
 end
 if #meshes==0 or #meshes>4 or bones==0 or bones>144 then return nil,"MissingSkin"end
 if not approved then return {Mode="Legacy",Key=key},"LegacyStructureOnly"end
 if not expected or #meshes~=#expected.Meshes or #leaves>0 then return nil,"UnexpectedMeshLeaves"end
 local root=source:GetPivot()
 if typeof(root)~="CFrame"or not vec(root.Position)then return nil,"InvalidPivot"end
 local mn=V.new(math.huge,math.huge,math.huge);local mx=-mn
 local byName={};local nativeBounds={}
 for _,m in ipairs(meshes)do
  if byName[m.Name]or m.HasSkinnedMesh~=true or not assetId(m.MeshId)or not vec(m.Size)or math.min(m.Size.X,m.Size.Y,m.Size.Z)<=0 then return nil,"InvalidMesh"end
  local attested=if operatorIds then operatorIds[m.Name]else m:GetAttribute(ATTR_MESH)
  if not assetId(attested)or attested~=m.MeshId then return nil,"NativeMeshIdMismatch"end
  byName[m.Name]=m
  -- Actual oriented part corners in the deliberate source +X model pivot.
  -- No GetBoundingBox orientation heuristic, no guessed import rescale.
  local cf=root:ToObjectSpace(m.CFrame)
  local lo=V.new(math.huge,math.huge,math.huge);local hi=-lo
  for _,x in ipairs({-1,1})do for _,y in ipairs({-1,1})do for _,z in ipairs({-1,1})do
   local p=cf:PointToWorldSpace(V.new(x*m.Size.X,y*m.Size.Y,z*m.Size.Z)*.5)
   if not vec(p)then return nil,"InvalidBounds"end
   lo=V.new(math.min(lo.X,p.X),math.min(lo.Y,p.Y),math.min(lo.Z,p.Z));hi=V.new(math.max(hi.X,p.X),math.max(hi.Y,p.Y),math.max(hi.Z,p.Z))
  end end end
  nativeBounds[m.Name]={Size=hi-lo,Center=(lo+hi)*.5}
  mn=V.new(math.min(mn.X,lo.X),math.min(mn.Y,lo.Y),math.min(mn.Z,lo.Z));mx=V.new(math.max(mx.X,hi.X),math.max(mx.Y,hi.Y),math.max(mx.Z,hi.Z))
 end
 local size=mx-mn
 if not vec(size)or size.X<=.05 then return nil,"InvalidBounds"end
 local scale=size.X/expected.Size.X
 if not finite(scale)or scale<.005 or scale>100 then return nil,"InvalidScale"end
 -- The importer may uniformly rescale all leaves. Explicit origin,
 -- proportions and all rest joint bases must still match the source.
 if (size/scale-expected.Size).Magnitude>math.max(.04,expected.Size.X*.035)
  or ((mn+mx)*.5/scale-expected.Center).Magnitude>math.max(.035,expected.Size.X*.018)then return nil,"BoundsMismatch"end
 local expectedCount=0;for _ in pairs(expected.Joints)do expectedCount+=1 end
 if bones~=expectedCount*#meshes then return nil,"UnexpectedBoneCount"end
 for _,name in ipairs(expected.Meshes)do
  local leaf=byName[name];if not leaf then return nil,"MissingExactMesh"end
  local actual= nativeBounds[name];local expectedLeaf=expected.MeshBounds[name]
  if (actual.Size/scale-expectedLeaf.Size).Magnitude>math.max(.04,expected.Size.X*.022)
   or (actual.Center/scale-expectedLeaf.Center).Magnitude>math.max(.035,expected.Size.X*.012)then return nil,"LeafBoundsMismatch:"..name end
  local byJoint={}
  for _,b in ipairs(leaf:GetDescendants())do
   if b:IsA("Bone")then
    if byJoint[b.Name]then return nil,"DuplicateJoint"end
    byJoint[b.Name]=b
   end
  end
  for joint,spec in pairs(expected.Joints)do
   local b=byJoint[joint]
   if not b then return nil,"MissingJoint:"..joint end
   local parent=if spec.Parent==""then leaf else byJoint[spec.Parent]
   if b.Parent~=parent then return nil,"JointParent:"..joint end
   -- A pre-posed/animated import is not an attested neutral rest rig.
   local transform=b.Transform
   if typeof(transform)~="CFrame"or transform.Position.Magnitude>.0001
    or (transform.RightVector-V.xAxis).Magnitude>.001 or (transform.UpVector-V.yAxis).Magnitude>.001 then return nil,"NonRestJoint:"..joint end
   local pos=root:PointToObjectSpace(b.WorldCFrame.Position)/scale
   local tolerance=if joint:match("^PlateAnchor_")then .11 else math.max(.035,expected.Size.X*.007)
   if not vec(pos)or (pos-spec.Position).Magnitude>tolerance then return nil,"JointRestMismatch:"..joint end
  end
 end
 return {Mode="Approved",Key=key,SourceSHA=expected.SHA,NativeLength=size.X,LeafCount=#meshes,
  BossExtras=expected.Family=="Creature_Miremaw_A"},"ApprovedStructure"
end
-- Read-only operator preflight for an explicitly imported original file.
-- The genuine native MeshIds must be supplied exactly, per skin leaf. A
-- successful result does not stamp attributes, upload, or publish anything.
function A.VerifyNativeImport(source,key,operatorIds)
 if not source or type(key)~="string"or not Manifest[key]or type(operatorIds)~="table"then return nil,"InvalidImportProof"end
 local ok,contract,reason=pcall(function()
  if source.Name~=key then return nil,"WrongTemplateName"end
  local expected=Manifest[key]
  local count=0
  for name,id in pairs(operatorIds)do
   count+=1
   if count>#expected.Meshes or not table.find(expected.Meshes,name)or not assetId(id)then return nil,"InvalidImportProof"end
  end
  if count~=#expected.Meshes then return nil,"InvalidImportProof"end
  return inspect(source,key,expected,true,operatorIds)
 end)
 if not ok then return nil,"InspectionFailed"end
 return contract,reason
end
-- No asset is promoted just because it shares a convenient model name.
-- Invalid/partial attestation never silently degrades to an approved rig.
function A.Validate(source,key)
 if not source or type(key)~="string"or not Manifest[key]then return nil,"UnknownTemplate"end
 local ok,contract,reason=pcall(function()
  if source.Name~=key then return nil,"WrongTemplateName"end
  local mark,sha,axis=source:GetAttribute(ATTR_VERIFIED),source:GetAttribute(ATTR_SHA),source:GetAttribute(ATTR_AXIS)
  local tagged=mark~=nil or sha~=nil or axis~=nil
  if tagged and (mark~=true or sha~=Manifest[key].SHA or axis~="AuthorPosX")then return nil,"AttestationMismatch"end
  return inspect(source,key,Manifest[key],tagged)
 end)
 if not ok then return nil,"InspectionFailed"end
 return contract,reason
end
function A.Find(folder,key)
 if not folder or not Manifest[key]then return nil,nil end
 -- No ambiguity from duplicate exact names in a published registry.
 local found
 for _,child in ipairs(folder:GetChildren())do
  if child.Name==key then if found then return nil,nil end;found=child end
 end
 local capability=A.Validate(found,key)
 if capability then return found,capability end
 return nil,nil
end
-- Prefer the requested known variant; then the exact near rig and remaining
-- variants. This is visual fallback only; a missing import isn't a new fish.
function A.Resolve(folder,key,lod)
 local suffix=if lod==1 then "_LOD1"elseif lod==2 then "_LOD2"else ""
 local tried={};local legacy,legacyContract
 for _,v in ipairs({key..suffix,key,key.."_LOD1",key.."_LOD2"})do
  if not tried[v] then
   tried[v]=true
   local model,contract=A.Find(folder,v)
   if model then
    if contract.Mode=="Approved"then return model,contract end
    if not legacy then legacy,legacyContract=model,contract end
   end
  end
 end
 return legacy,legacyContract
end
function A.Readiness(folder,keys,approvedOnly)
 local missing={}
 local requested,available={},{ }
 -- Index direct children once for this synchronous readiness check only.
 -- A duplicate exact name is ambiguous even if one copy has valid metadata.
 -- Do not retain either the index or native inspection results: the next
 -- call must observe renamed/replaced imports and changed rig evidence.
 local byName
 for _,key in ipairs(keys)do
  requested[key]=true
  local capability
  if folder and Manifest[key]then
   if not byName then
    byName={}
    for _,child in ipairs(folder:GetChildren())do
     local name=child.Name
     if Manifest[name]then
      if byName[name]~=nil then byName[name]=false else byName[name]=child end
     end
    end
   end
   local source=byName[key]
   if source then capability=A.Validate(source,key)end
  end
  if not capability or (approvedOnly and capability.Mode~="Approved")then table.insert(missing,key)else available[key]=true end
 end
 -- The canonical production family bundle asks for Near and both optional
 -- distance tiers. Resolve already chooses a structurally validated tier
 -- among these same exact names. Keep the explicit approved-source QA
 -- readiness and single-key checks strict; no fabricated template fallback.
 if not approvedOnly then
  local required={}
  for _,key in ipairs(missing)do
   local base=key:gsub("_LOD[12]$","")
   local bundle=requested[base]and requested[base.."_LOD1"]and requested[base.."_LOD2"]
   local familyReady=available[base]or available[base.."_LOD1"]or available[base.."_LOD2"]
   if not bundle or not familyReady then required[#required+1]=key end
  end
  missing=required
 end
 return #missing==0,missing
end
return A
