--!nonstrict
-- Standalone private Studio Edit verifier. No asset import, no Internet,
-- no asset ID assignment, no publishing, no gameplay or remote changes.
local RB=if script then nil else require("@lune/roblox")
local CF=if script then CFrame else RB.CFrame
local V=if script then Vector3 else RB.Vector3
local I=if script then Instance else RB.Instance
local function unique(parent,name)
 if not parent then return nil,"MissingParent" end
 local found
 for _,o in ipairs(parent:GetChildren())do if o.Name==name then
  if found then return nil,"Duplicate:"..name end
  found=o
 end end
 return found,nil
end
local function sibling(name)
 if script then
  local m,why=unique(script.Parent,name)
  if not m or not m:IsA("ModuleScript")then error(why or "MissingImportContract:"..name)end
  return require(m)
 end
 local localLoader:any=require
 return localLoader("./"..name)
end
local function freeze(t,seen)
 if type(t)~="table"then return t end
 seen=seen or {};if seen[t]then return t end;seen[t]=true
 for _,v in pairs(t)do freeze(v,seen)end
 if not table.isfrozen(t)then table.freeze(t)end;return t
end
local Index=freeze((sibling("SubmarineImportIndex")))
local Verifier={}
local contracts={}
local function contract(frame,variant)
 if type(frame)~="string"or type(variant)~="string"then return nil,"BadFrameOrVariant"end
 local key=frame.."_"..variant;local row=Index.Items[key]
 if not row then return nil,"UnknownSource"end
 if contracts[key]then return contracts[key]end
 local ok,d=pcall(sibling,row.Module)
 if not ok or type(d)~="table"then return nil,"MissingContract:"..row.Module end
 if d.Schema~="TempestTideSubmarineNativeImportV1"or d.Key~=key or d.AssetSHA256~=row.AssetSHA256
  or d.RigSHA256~=row.RigSHA256 or d.BinSHA256~=row.BinSHA256 or d.FrameId~=frame or d.Variant~=variant
  or d.MeshCount~=row.MeshCount or d.MarkerCount~=row.MarkerCount or d.MovingMeshCount~=row.MovingMeshCount
  or d.ActivateAdaptive~=row.ActivateAdaptive or d.BoneCount~=0 or d.Textures~=0 then return nil,"ContractMismatch"end
 local n,m,tri,maxTri,moving=0,0,0,0,0
 for name,x in pairs(d.Meshes)do
  n+=1;tri+=x.Triangles;maxTri=math.max(maxTri,x.Triangles);moving+=if x.Moving then 1 else 0
  if not table.find(row.MeshNames,name)or x.Triangles<=0 or x.Triangles>=20000 then return nil,"ContractMeshMismatch:"..name end
 end
 for name in pairs(d.Markers)do m+=1;if not table.find(row.MarkerNames,name)then return nil,"ContractMarkerMismatch:"..name end end
 if n~=d.MeshCount or m~=d.MarkerCount or tri~=d.TotalTriangles or maxTri~=d.MaxLeafTriangles or moving~=d.MovingMeshCount then return nil,"ContractCountMismatch"end
 if d.ActivateAdaptive then
  local a=d.AdaptiveContract
  if not a or #a.ScaleLeaves~=8 or d.StateFrames.Idle~=1 or d.StateFrames.BayOpen~=57 or d.StateFrames.Handoff~=67
   or d.StateFrames.NetCaptured~=70 or d.StateFrames.NetRetract~=79 or d.StateFrames.Retrieve~=83 then return nil,"ContractAdaptiveMismatch"end
 end
 contracts[key]=freeze(d);return contracts[key]
end
local function sortedKeys(t)local keys={};for k in pairs(t)do table.insert(keys,k)end;table.sort(keys);return keys end
local function finite(n)return type(n)=="number"and n==n and math.abs(n)<1e8 end
local function validVector(v)
 return typeof(v)=="Vector3"and finite(v.X)and finite(v.Y)and finite(v.Z)
end
local function validCF(c)
 if typeof(c)~="CFrame"then return false end
 for _,v in ipairs({c:GetComponents()})do if not finite(v)then return false end end
 return true
end
local function vec(a)return V.new(a[1],a[2],a[3])end
local function cframe(a)return CF.new(table.unpack(a))end
local function times(a,b)return V.new(a.X*b.X,a.Y*b.Y,a.Z*b.Z)end
local function array(v)return {v.X,v.Y,v.Z}end
local function basisError(a,b)
 return math.max((a.XVector-b.XVector).Magnitude,(a.YVector-b.YVector).Magnitude,(a.ZVector-b.ZVector).Magnitude)
end
-- Canonicalize only actual positive decimal content IDs. No number
-- conversions (large asset IDs must not be rounded), no arbitrary URLs.
local function assetId(v)
 if type(v)~="string"or #v>64 then return nil end
 local n=v:match("^([1-9]%d*)$")or v:match("^rbxassetid://([1-9]%d*)$")
 if not n or #n>20 then return nil end
 return n
end
local function noTexture(v)return v==nil or v==""or v=="rbxassetid://0"or v=="0"end
local function noContent(obj,property)
 local ok,value=pcall(function()return obj[property]end)
 -- Old clients do not expose Content objects; legacy string properties
 -- are independently checked. New clients fail on object/opaque/URI maps.
 if not ok or value==nil then return true end
 local good,source=pcall(function()return value.SourceType end)
 return not good or tostring(source)=="Enum.ContentSourceType.None"
end
local function get(obj,prop)local ok,v=pcall(function()return obj[prop]end);if ok then return v end;return nil end
local function markerPose(o)
 if not o then return nil end
 if o:IsA("Bone")then return nil end
 if o:IsA("BasePart")then return o.CFrame end
 if o:IsA("Attachment")then
  local p=o.Parent
  if p and p:IsA("BasePart")then return p.CFrame*o.CFrame end
  return get(o,"WorldCFrame")
 end
 return nil
end
local function axisMap(offset)
 local map,seen={},{}
 for i,v in ipairs({offset.XVector,offset.YVector,offset.ZVector})do
  local a={math.abs(v.X),math.abs(v.Y),math.abs(v.Z)}
  local j=if a[1]>=a[2]and a[1]>=a[3]then 1 elseif a[2]>=a[3]then 2 else 3
  if not finite(a[j])or a[j]<.9995 or seen[j]then return nil end
  map[i]=j;seen[j]=true
 end
 return map
end
local function mapped(v,map)local a={v.X,v.Y,v.Z};return V.new(a[map[1]],a[map[2]],a[map[3]])end
local function sizeFits(a,b)
 if not validVector(a)or not validVector(b)or math.min(a.X,a.Y,a.Z)<=0 then return false end
 local d=a-b
 return math.abs(d.X)<=math.max(.008,b.X*.06)and math.abs(d.Y)<=math.max(.008,b.Y*.06)and math.abs(d.Z)<=math.max(.008,b.Z*.06)
end
local function aspectFits(a,b)
 if not validVector(a)or not validVector(b)or math.min(a.X,a.Y,a.Z)<0 then return false end
 local am=math.max(a.X,a.Y,a.Z);local bm=math.max(b.X,b.Y,b.Z)
 if am<.00001 or bm<.00001 then return false end
 return (a/am-b/bm).Magnitude<=.06
end
local function info(d)
 return {FrameId=d.FrameId,Variant=d.Variant,AssetSHA256=d.AssetSHA256,RigSHA256=d.RigSHA256,
  MeshCount=d.MeshCount,MarkerCount=d.MarkerCount,MovingMeshCount=d.MovingMeshCount,ModelFilename=d.ModelFilename,
  MaxLeafTriangles=d.MaxLeafTriangles,ActivateAdaptive=d.ActivateAdaptive==true,
  MeshNames=sortedKeys(d.Meshes),MarkerNames=sortedKeys(d.Markers)}
end
function Verifier.Expected(frame,variant)
 local d,why=contract(frame,variant);if not d then return nil,why end
 return info(d)
end
-- Read only. Explicit operator receipt is not learned from the model itself.
-- Result is detached diagnostic data, never a grant. Use exact source
-- import log/ID mapping recorded independently, not copied from a random
-- candidate presented as proof.
local function inspect(model,receipt,options)
 local errors,evidence,records={},{},{}
 local report={Ok=false,Errors=errors,NativeRows=evidence,SourcePacketSHA256=Index.SourcePacketSHA256,OperatorProvenanceOnly=true,NativeBinaryDigestVerified=false}
 local function bad(reason)if #errors<256 then table.insert(errors,reason)end end
 if type(receipt)~="table"or type(options)~="table"then bad("MissingExplicitReceiptOrOptions");return report end
 local d,why=contract(receipt.FrameId,receipt.Variant)
 if not d then bad(why);return report end
 report.Expected=info(d)
 if receipt.Schema~="TempestTideNativeImportReceiptV1"or receipt.AssetSHA256~=d.AssetSHA256 or receipt.RigSHA256~=d.RigSHA256
  or receipt.SourceFileSHA256Checked~=true or receipt.NativeAppearanceReviewed~=true
  or type(receipt.SourceImportRecord)~="string"or #receipt.SourceImportRecord<3 or #receipt.SourceImportRecord>240 or not receipt.SourceImportRecord:find("%S") then
  bad("SourceProvenanceNotConfirmed")
 end
 local ids=receipt.MeshIds
 if type(ids)~="table"then bad("MissingIndependentMeshIds");return report end
 local invalidKeys={}
 for k,id in pairs(ids)do
  if type(k)~="string"or not d.Meshes[k]or not assetId(id)then table.insert(invalidKeys,if type(k)=="string"then k else "<nonstring>"..type(k))end
 end
 table.sort(invalidKeys);for _,k in ipairs(invalidKeys)do bad("InvalidIndependentMeshId:"..k)end
 for _,name in ipairs(sortedKeys(d.Meshes))do
  if not assetId(ids[name])then bad("MissingIndependentMeshId:"..name)end
 end
 if typeof(model)~="Instance"or not model:IsA("Model")then bad("ActualModelRequired");return report end
 local axis=options.Axis
 if axis~="AuthorPosX"and axis~="RuntimeNegZ"then bad("ExplicitImportAxisRequired");return report end
 local descendants=model:GetDescendants()
 if #descendants>512 then bad("UnexpectedImportObjectCount");return report end
 local leaves,markers,appearances={},{},{}
 for _,o in ipairs(descendants)do
  local name=o.Name
  if o:IsA("Bone")then bad("UnexpectedBone:"..name) -- all four sources are rigid, no skins
  elseif o:IsA("MeshPart")then
   if not d.Meshes[name]then bad("UnexpectedNativeMesh:"..name)
   elseif leaves[name]then bad("DuplicateNativeMesh:"..name)
   else leaves[name]=o end
  elseif o:IsA("BasePart")or o:IsA("Attachment")then
   if not d.Markers[name]then bad("UnexpectedNativeMarkerOrPart:"..name)
   elseif markers[name]then bad("DuplicateNativeMarker:"..name)
   else
    markers[name]=o
    if o:IsA("BasePart")and o.Transparency<1 then bad("VisibleNonMeshMarker:"..name)end
   end
  elseif o:IsA("SurfaceAppearance")then
   local parent=o.Parent
   if not parent or not parent:IsA("MeshPart")or appearances[parent]then bad("UnexpectedSurfaceAppearance:"..name)
   else appearances[parent]=o end
   for _,field in ipairs({"ColorMap","MetalnessMap","NormalMap","RoughnessMap","TexturePack"})do
    if not noTexture(get(o,field))then bad("UnexpectedTextureMap:"..field..":"..name)end
   end
   for _,field in ipairs({"ColorMapContent","MetalnessMapContent","NormalMapContent","RoughnessMapContent","TexturePackContent","EmissiveMaskContent"})do
    if not noContent(o,field)then bad("UnexpectedTextureContent:"..field..":"..name)end
   end
  elseif not o:IsA("Model")and not o:IsA("Folder")then
   -- No executable scripts, AnimationControllers, joints, constraints,
   -- unexpected decals/meshes or prompts on the verified native source.
   bad("UnexpectedNativeObject:"..o.ClassName..":"..name)
  end
 end
 local actualOrigin=markerPose(markers.SubRoot)
 local supplied=options.Origin
 if supplied~=nil and not validCF(supplied)then bad("InvalidExplicitOrigin");return report end
 if supplied and actualOrigin and ((supplied.Position-actualOrigin.Position).Magnitude>.002 or basisError(supplied,actualOrigin)>.002)then bad("ExplicitOriginConflictsWithSubRoot");return report end
 local root=actualOrigin or supplied
 if not validCF(root)then bad("ExactImportedSubRootOrExplicitArtistOriginRequired");return report end
 local delta=if axis=="AuthorPosX"then CF.Angles(0,math.pi*.5,0)*root:Inverse()else root:Inverse()
 report.Axis=axis;report.ActualRootMarker=actualOrigin~=nil;report.ImportedMarkerCount=0
 local mMatched=0
 for _,name in ipairs(sortedKeys(markers))do
  mMatched+=1
  local p=markerPose(markers[name]);local n=d.Markers[name]
  -- SubRoot is the reference itself; the raw axis correction converts
  -- its basis to runtime. Other genuine marker poses must match the
  -- actual artist matrices. A missing imported empty is recreated only
  -- later from exact metadata after all native meshes have passed.
  if name~="SubRoot"then
   if not validCF(p)then bad("InvalidMarkerPose:"..name)
   else
    local actual=delta*p;local expected=cframe(n.IdleRoot)
    if (actual.Position-expected.Position).Magnitude>.025 or basisError(actual,expected)>.025 then bad("NativeMarkerRestMismatch:"..name)end
   end
  end
 end
 report.ImportedMarkerCount=mMatched
 local maxPos,maxSize,maxAspect=0,0,0
 for _,name in ipairs(sortedKeys(d.Meshes))do
  local leaf=leaves[name];local expected=d.Meshes[name]
  if not leaf then bad("MissingNativeMesh:"..name);continue end
  local id=assetId(get(leaf,"MeshId"));local wanted=assetId(ids[name])
  if not id or id~=wanted then bad("NativeMeshIdMismatch:"..name)end
  if get(leaf,"HasSkinnedMesh")~=false then bad("UnexpectedOrUnavailableSkinProof:"..name)end
  if not noTexture(get(leaf,"TextureID"))or not noContent(leaf,"TextureContent")then bad("UnexpectedTexture:"..name)end
  local transparency=get(leaf,"Transparency")
  if not finite(transparency)or transparency>=.995 or transparency<0 then bad("InvisibleNativeLeaf:"..name)
  elseif expected.AlphaMode=="OPAQUE"and transparency>.02 then bad("UnexpectedOpaqueMaterialTransparency:"..name)end
  local rest=delta*leaf.CFrame
  if not validCF(rest)or not validVector(leaf.Size)then bad("NonFiniteNativeTransform:"..name);continue end
  local artist=cframe(expected.IdleRoot)
  local offset=artist:Inverse()*rest;local map=axisMap(offset)
  if not map then bad("NativeLocalAxisNotSignedPermutation:"..name);continue end
  local raw=vec(expected.Bounds.size);local scale=vec(expected.IdleScale)
  local folded=times(raw,scale);local target=mapped(folded,map);local actual=leaf.Size
  local center=times(vec(expected.Bounds.center),scale)
  local posError=math.min(offset.Position.Magnitude,(offset.Position-center).Magnitude)
  maxPos=math.max(maxPos,posError)
  maxSize=math.max(maxSize,(actual-target).Magnitude)
  if posError>math.max(.018,target.Magnitude*.025)then bad("NativeRestMismatch:"..name)end
  if not sizeFits(actual,target)then bad("NativeRestSizeMismatch:"..name)end
  -- Check native mesh-content bound aspect in addition to adjustable Part
  -- Size. Import may bake uniform unit scaling and folded deformation,
  -- so accept either actual raw or actual folded authored proportions.
  local meshSize=get(leaf,"MeshSize");local rawMapped=mapped(raw,map)
  if not aspectFits(meshSize,rawMapped)and not aspectFits(meshSize,target)then bad("NativeMeshContentBoundsMismatchOrNotLoaded:"..name)end
  if validVector(meshSize)and math.max(meshSize.X,meshSize.Y,meshSize.Z)>0 then
   local a=meshSize/math.max(meshSize.X,meshSize.Y,meshSize.Z)
   local b=rawMapped/math.max(rawMapped.X,rawMapped.Y,rawMapped.Z)
   local c=target/math.max(target.X,target.Y,target.Z)
   maxAspect=math.max(maxAspect,math.min((a-b).Magnitude,(a-c).Magnitude))
  end
  -- The true woven sheets/flat markings cannot be backface-culled.
  if expected.DoubleSided and get(leaf,"DoubleSided")~=true then bad("ArtistLeafMustBeDoubleSided:"..name)end
  local color=get(leaf,"Color")
  local colorData=if typeof(color)=="Color3"then {color.R,color.G,color.B}else nil
  table.insert(evidence,{Name=name,MeshId=id,ArtistMaterial=expected.Material,ArtistBaseColorLinear=table.clone(expected.Color),ArtistAlphaMode=expected.AlphaMode,ArtistDoubleSided=expected.DoubleSided,Moving=expected.Moving,Size=array(actual),
   MeshSize=if validVector(meshSize)then array(meshSize)else nil,Rest={rest:GetComponents()},AxisMap=map,
   NativeColor=colorData,NativeTransparency=transparency,NativeDoubleSided=get(leaf,"DoubleSided")})
  records[name]={Part=leaf,Rest=rest}
 end
 report.MeshCount=#evidence;report.MaxRestPositionError=maxPos;report.MaxPartSizeError=maxSize;report.MaxContentAspectError=maxAspect
 report.Ok=#errors==0 and report.MeshCount==d.MeshCount
 return report,d,records
end
function Verifier.Verify(model,receipt,options)local result=inspect(model,receipt,options);table.sort(result.Errors);return result end
-- No writes to the original import. Generate only a detached clone of
-- actual native imported MeshParts, with exact authored origin/markers.
-- All cosmetic clone parts are passive; no new MeshId or mesh geometry.
local function passive(p)
 p.Anchored=true;p.Massless=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false
end
local function buildModel(d,records,reviewName)
 local out=I.new("Model");out.Name=reviewName
 for _,name in ipairs(sortedKeys(records))do
  local r=records[name];local p=r.Part:Clone()
  if not p then out:Destroy();return nil,"MeshCloneFailed:"..name end
  for _,child in ipairs(p:GetDescendants())do
   if not child:IsA("SurfaceAppearance")then child:Destroy()end
  end
  p.Name=name;p.CFrame=r.Rest;passive(p);p.Parent=out
 end
 local origin=I.new("Part");origin.Name="SubRoot";origin.Size=V.new(.12,.12,.12);origin.CFrame=CF.new();origin.Transparency=1;origin.CastShadow=false;passive(origin);origin.Parent=out;out.PrimaryPart=origin
 origin:SetAttribute("TT_NativeImportAuthoredMarker",true)
 for _,name in ipairs(sortedKeys(d.Markers))do
  if name~="SubRoot"then
   local a=I.new("Attachment");a.Name=name;a.CFrame=cframe(d.Markers[name].IdleRoot);a:SetAttribute("TT_NativeImportAuthoredMarker",true);a.Parent=origin
  end
 end
 out:SetAttribute("TT_SubAxis","RuntimeNegZ")
 out:SetAttribute("TT_NativeImportFrame",d.FrameId);out:SetAttribute("TT_NativeImportVariant",d.Variant)
 out:SetAttribute("TT_NativeImportSourceSHA256",d.AssetSHA256);out:SetAttribute("TT_NativeImportRigSHA256",d.RigSHA256)
 out:SetAttribute("TT_NativeImportGeometryVerified",true)
 return out
end
local function folder(parent,name)
 local x,why=unique(parent,name);if why then return nil,why end
 if not x or not x:IsA("Folder")then return nil,"MissingExactFolder:"..name end
 return x
end
local function qaGuard(options)
 if not script then return false,"NativeEditOnly"end
 if type(options)~="table"or options.Confirm~="LOCAL_QA_CLONE_ONLY"then return false,"ExplicitLocalQAConfirmationRequired"end
 local run=game:GetService("RunService")
 local ws=game:GetService("Workspace")
 if not run:IsStudio()or not run:IsEdit()or run:IsRunning()or game.PlaceId~=0 or game.GameId~=0 then return false,"LocalUnpublishedStudioEditOnly"end
 if ws:GetAttribute("TT_SubmarineQA")~=true or ws:GetAttribute("TT_GameplayExperience")~="SubmarineV12"then return false,"ExactSubmarineQAPlaceRequired"end
 return true
end
-- Explicit optional write in a LOCAL, UNSAVED 0/0 Studio QA copy only.
-- Stage never activates a template. ActivateAdaptive is additionally
-- gated on the installed exact authored visual runtime and never
-- replaces the legacy model/template or a prior verified candidate.
function Verifier.CommitLocalQA(model,receipt,options)
 local allowed,why=qaGuard(options);if not allowed then return false,why end
 if options.Mode~="Stage"and options.Mode~="ActivateAdaptive"then return false,"ExplicitStageOrAdaptiveRequired"end
 local ws=game:GetService("Workspace");local ss=game:GetService("ServerStorage");local rs=game:GetService("ReplicatedStorage")
 if typeof(model)~="Instance"or (not model:IsDescendantOf(ws)and not model:IsDescendantOf(ss))then return false,"ChooseActualLocalImportedModel"end
 local report,d,records=inspect(model,receipt,options);table.sort(report.Errors)
 if not report.Ok then return false,report end
 local target,name,rig
 if options.Mode=="ActivateAdaptive"then
  if not d.ActivateAdaptive then return false,"OnlyExactGuppyNearAdapterSupported"end
  local tempest,why=folder(rs,"TempestTide");if not tempest then return false,why end
  local v12,why=folder(tempest,"V12");if not v12 then return false,why end
  local templates,why=folder(v12,"Templates");if not templates then return false,why end
  target,why=folder(templates,"Submarines");if not target then return false,why end
  local legacy=unique(target,"GUPPY-01")
  if not legacy or not legacy:IsA("Model")then return false,"RetainExistingLegacyGuppyFallback"end
  local shared,why=folder(rs,"SubmarineShared");if not shared then return false,why end
  local mod=unique(shared,"SubmarineVisualRig");if not mod or not mod:IsA("ModuleScript")then return false,"ExactAdaptiveRuntimeNotInstalled"end
  local ok,r=pcall(require,mod)
  if not ok or type(r)~="table"or type(r.Get)~="function"or type(r.ValidateTemplate)~="function"then return false,"ExactAdaptiveRuntimeNotInstalled"end
  local good,data=pcall(r.Get,d.FrameId,d.AssetSHA256)
  if not good or not data or data.InternalAdaptive~=true or data.AssetSHA256~=d.AssetSHA256 or data.LeafCount~=d.MovingMeshCount then return false,"ExactAdaptiveRuntimeRevisionMismatch"end
  if legacy:GetAttribute("TT_SubRigAssetSHA256")~=nil then return false,"WrongLegacyFallbackIdentity"end
  local oldCall,oldValid=pcall(r.ValidateTemplate,legacy,d.FrameId)
  if not oldCall or not oldValid then return false,"ExistingLegacyFallbackNotValidated"end
  rig=r;name="GUPPY-01_InternalNet"
 else
  local existing,why=unique(ss,"TempestTideSubmarineImportReview")
  if why then return false,why end
  if existing and not existing:IsA("Folder")then return false,"ReviewFolderNameCollision"end
  target=existing -- defer creating folder until detached clone validation
  name=d.Key.."_VerifiedReview"
 end
 if target then local existing,why=unique(target,name);if existing or why then return false,"DoNotOverwrite:"..name end end
 local built,clone,reason=pcall(buildModel,d,records,name)
 if not built or not clone then return false,reason or "DetachedCloneFailed"end
 -- Recheck actual copied MeshIds, transformed geometry and markers before
 -- any native DataModel parenting. Source ID receipt still independently
 -- required; do not manufacture a new receipt from the clone.
 local recheck=Verifier.Verify(clone,receipt,{Axis="RuntimeNegZ"})
 if not recheck.Ok then clone:Destroy();return false,recheck end
 if rig then
  clone:SetAttribute("TT_SubRigAssetSHA256",d.AssetSHA256)
  clone:SetAttribute("TT_SubRigImportVerified",true)
  local ok,valid,msg=pcall(rig.ValidateTemplate,clone,d.FrameId)
  if not ok or not valid then clone:Destroy();return false,"InstalledAdaptiveRuntimeRejected:"..tostring(msg)end
  clone:SetAttribute("TT_NativeImportStatus","AdaptiveQAReady")
 else clone:SetAttribute("TT_NativeImportStatus","VerifiedReviewOnly")end
 -- Revalidate exact private place after work before commit. No overwrite.
 local allowed,why=qaGuard(options);if not allowed then clone:Destroy();return false,why end
 local createdFolder=false
 if not target then
  local found,why=unique(ss,"TempestTideSubmarineImportReview")
  if found or why then clone:Destroy();return false,"ReviewFolderChanged"end
  target=I.new("Folder");target.Name="TempestTideSubmarineImportReview";createdFolder=true
 else
  local found,why=unique(target,name)
  if found or why then clone:Destroy();return false,"TargetChanged"end
  if rig then
   local tempest=folder(rs,"TempestTide");local v12=folder(tempest,"V12");local templates=folder(v12,"Templates")
   if folder(templates,"Submarines")~=target then clone:Destroy();return false,"NativeDestinationChanged"end
  elseif folder(ss,"TempestTideSubmarineImportReview")~=target then clone:Destroy();return false,"NativeDestinationChanged"end
 end
 clone.Parent=target
 if createdFolder then target.Parent=ss end
 return true,clone,report
end
return Verifier
