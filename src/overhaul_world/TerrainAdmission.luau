--!nonstrict
-- Explicit private Stage-1 admission verifier. No asset upload, no cloning,
-- no native collision registration, no visibility change, no live config
-- injection. Even a full source/template PASS is NOT proof of native hull
-- fidelity or near visibility: genuine native parity must be checked next.
local A={}
local Index=if script and script.Parent then require(script.Parent.TerrainGeometryIndex)else require("./TerrainGeometryIndex")
local Loader=if script and script.Parent then require(script.Parent.TerrainDataLoader)else require("./TerrainDataLoader")
local Geometry=if script and script.Parent then require(script.Parent.TerrainConvexRules)else require("./TerrainConvexRules")
local Placement=if script and script.Parent then require(script.Parent.TerrainPlacementValidator)else require("./TerrainPlacementValidator")
local function finite(x)return type(x)=="number"and x==x and math.abs(x)<math.huge end
local function unique(parent,name,class)
 if not parent then return nil end
 local found=nil
 for _,child in ipairs(parent:GetChildren())do
  if child.Name==name then if found then return nil end;found=child end
 end
 return if found and found:IsA(class)then found else nil
end
local function attest(root,sourceSHA)
 return root~=nil and root:GetAttribute("TT_TerrainCandidateDigest")==Index.CandidateDigest
  and root:GetAttribute("TT_TerrainImportVerified")==true
  and (sourceSHA==nil or root:GetAttribute("TT_TerrainSourceSHA256")==sourceSHA)
end
local function meshReference(p)
 local success,ref=pcall(function()return p.MeshId end)
 if not success or type(ref)~="string"or #ref<4 or #ref>256 then return false end
 -- An actual imported mesh reference is required, never a dimension-only
 -- Part or an empty synthetic MeshPart. This does not resolve an asset id
 -- nor prove remote bytes/permission; exact importer attestation is separate.
 return ref:match("^rbxassetid://[1-9]%d*$")~=nil or ref:match("^rbxasset://[%w%-%._/%s]+$")~=nil
end
local function worldBounds(p)
 local ok,cf,size=pcall(function()return p.CFrame,p.Size end)
 if not ok or typeof(cf)~="CFrame"or typeof(size)~="Vector3" then return nil end
 if not finite(size.X)or not finite(size.Y)or not finite(size.Z)or math.min(size.X,size.Y,size.Z)<=0 then return nil end
 local h=size*.5;local x,y,z=cf.RightVector,cf.UpVector,cf.LookVector;local c=cf.Position
 local ex=math.abs(x.X)*h.X+math.abs(y.X)*h.Y+math.abs(z.X)*h.Z
 local ey=math.abs(x.Y)*h.X+math.abs(y.Y)*h.Y+math.abs(z.Y)*h.Z
 local ez=math.abs(x.Z)*h.X+math.abs(y.Z)*h.Y+math.abs(z.Z)*h.Z
 if not finite(c.X+ex)or not finite(c.Y+ey)or not finite(c.Z+ez)then return nil end
 return {c.X-ex,c.Y-ey,c.Z-ez,c.X+ex,c.Y+ey,c.Z+ez}
end
local function boundsMatch(p,b)
 local a=worldBounds(p);if not a or type(b)~="table"or #b~=6 then return false end
 -- World-coordinate authored blocks, no generic PivotTo/rescale correction.
 -- Tight enough to reject even a single shifted near/LOD/collision node;
 -- small native import rounding and surface thickness are tolerated only
 -- for *preflight*, never a native physical shape fidelity certificate.
 for i=1,3 do local tol=.08+math.min(.04,(b[i+3]-b[i])*.001)
  if math.abs(a[i]-b[i])>tol or math.abs(a[i+3]-b[i+3])>tol then return false end
 end
 return true
end
local function validPart(p,proxy)
 if not p:IsA("MeshPart")or p.Archivable~=true or p:GetAttribute("TT_TerrainMeshVerified")~=true or not meshReference(p)then return false,"MissingVerifiedMesh"end
 if p.Anchored~=true or p.CanCollide~=false or p.CanTouch~=false or p.CanQuery~=false then return false,"StagingPartActive"end
 if proxy then
  -- Native Hull is a *candidate* for the original convex source component.
  -- Its actual Roblox implementation is checked later, not inferred here.
  local ok,val=pcall(function()return p.CollisionFidelity.Name end)
  if not ok or val~="Hull"then return false,"ProxyMustBeHullCandidate"end
 end
 return true
end
local function unsafe(d)
 return d:IsA("Script")or d:IsA("LocalScript")or d:IsA("ModuleScript")or d:IsA("JointInstance")or d:IsA("WeldConstraint")
  or d:IsA("Humanoid")or d:IsA("Animator")or d:IsA("Sound")or d:IsA("ParticleEmitter")or d:IsA("ClickDetector")or d:IsA("ProximityPrompt")or d:IsA("RemoteEvent")or d:IsA("RemoteFunction")
end
local function fail(result,id,reason)
 result.FailureCount+=1
 if #result.Failures<24 then result.Failures[#result.Failures+1]={Id=id,Reason=reason}end
end
-- Expected mapping is exact native attested node id + actual primitive ordinal.
-- Importer may preserve one combined geometry part (ordinal 0) or split
-- materials into exact measured primitives (1..N), never fuzzy suffix/name guess.
local function verifyModel(root,expected,count,primitiveCount,proxy,result,label)
 local groups={};local nodes=root:GetDescendants()
 if #nodes>primitiveCount*9+200 then fail(result,label,"TemplateDescendantBudgetExceeded");return end
 for _,d in ipairs(nodes)do
  if unsafe(d)then fail(result,label,"UnsafeTemplateChild:"..d.ClassName)
  elseif d:IsA("BasePart")then
   local id=d:GetAttribute("TT_TerrainNodeId");local ordinal=d:GetAttribute("TT_TerrainPrimitiveOrdinal")
   if type(id)~="string"or not expected[id]or not finite(ordinal)or ordinal%1~=0 or ordinal<0 or ordinal>#expected[id][2]then
    fail(result,label,"UnknownNodeOrPrimitive:"..tostring(d.Name))
   else
    local good,why=validPart(d,proxy)
    if not good then fail(result,id,why)
    else
     local g=groups[id];if not g then g={Count=0,Parts={}};groups[id]=g end
     if g.Parts[ordinal]then fail(result,id,"DuplicatePrimitive")
     else
      g.Count+=1;g.Parts[ordinal]=d
      local b=if ordinal==0 then expected[id][1]else expected[id][2][ordinal]
      if not boundsMatch(d,b)then fail(result,id,"WorldBoundsMismatch:"..ordinal)end
      result.MeshParts+=1
     end
    end
   end
  end
 end
 local seen=0
 for id,r in pairs(expected)do
  local g=groups[id]
  if not g then fail(result,id,"MissingNativeNode")
  elseif g.Count==1 and g.Parts[0]then seen+=1
  elseif g.Count==#r[2] and not g.Parts[0]then
   local complete=true;for i=1,#r[2]do if not g.Parts[i]then complete=false;break end end
   if complete then seen+=1 else fail(result,id,"MissingExactPrimitive")end
  else fail(result,id,"MixedOrIncompleteNativePrimitiveSet")end
 end
 if seen~=count then fail(result,label,"IncompleteNativeNodeCoverage")end
 if proxy then result.ProxyNodes+=seen else result.VisualNodes+=seen end
end
function A.Preflight(opts)
 local result={Status="Disabled",Admitted=false,SourcePreview=false,NativeParityRequired=true,FailureCount=0,Failures={},VisualNodes=0,ProxyNodes=0,MeshParts=0,Geometry=nil}
 if type(opts)~="table"or opts.Requested~=true then return result end
 if opts.PrivateStudio~=true then result.Status="PrivateStudioRequired";return result end
 result.CandidateDigest=Index.CandidateDigest
 local templates=opts.Templates
 if not templates or not templates:IsA("Folder")then result.Status="MissingTerrainRegistry";return result end
 -- Direct exact named separate registries. A truthy flag on Workspace,
 -- a model-looking placeholder, or a source-data table is not enough.
 local root=unique(templates,"TerrainVisuals","Folder");local collision=unique(templates,"TerrainCollisionCandidate","Model")
 local near=unique(root,"Near","Folder");local far=unique(root,"LOD1","Folder")
 if not near or not far or not root or not collision then result.Status="MissingTerrainRegistry";return result end
 if not attest(root,nil)or not attest(collision,Index.ProxySHA256)then result.Status="UnverifiedTerrainRegistry";return result end
 local ok,err=pcall(function()
  for _,tier in ipairs({"Near","LOD1"})do
   local tierRoot=if tier=="Near"then near else far
   if #tierRoot:GetChildren()~=#Index.VisualRegions then fail(result,tier,"UnexpectedRegionCount")end
   for _,region in ipairs(Index.VisualRegions)do
    local meta=Loader.Visual(tier,region);local registry=unique(tierRoot,region,"Model")
    if not meta or not registry then fail(result,tier..":"..region,"MissingRegionTemplate")
    elseif not attest(registry,meta.SHA256)then fail(result,tier..":"..region,"RegionSourceAttestationMismatch")
    else
     local pc=0;for _,row in pairs(meta.Nodes)do pc+=#row[2]end
     verifyModel(registry,meta.Nodes,meta.Count,pc,false,result,tier..":"..region)
    end
   end
  end
  -- Visual failure short-circuits all exact collision data loading and
  -- placement analysis. The default current world never clones anything.
  if result.FailureCount>0 then result.Status="RejectedVisualTemplates";return end
  local g=Geometry.new()
  local expected={};local count=0
  for fid in pairs(Index.FormationIndex)do
   local rows=g:ComponentsFor(fid)
   if not rows then fail(result,fid,"MissingExactCollisionSource")else
    for _,c in ipairs(rows)do
     if expected[c[1]]then fail(result,c[1],"DuplicateCollisionSource")else expected[c[1]]={c[2],{c[2]}};count+=1 end
    end
   end
  end
  if count~=Index.ComponentCount then fail(result,"Proxy","CollisionSourceCountMismatch")end
  verifyModel(collision,expected,count,count,true,result,"Proxy")
  if result.FailureCount>0 then g:Destroy();result.Status="RejectedCollisionTemplates";return end
  local placement=Placement.ValidateCanonical(opts.WorldConfig,g,opts.Frames);g:Destroy()
  result.Placement=placement
  if not placement.Passed then result.Status="RejectedSourcePlacement";return end
  assert(result.VisualNodes==1119 and result.ProxyNodes==1850,"IncompleteTemplateCoverage")
  result.Status="TemplatesAndSourcePassed_NativeParityPending";result.SourcePreview=true
 end)
 if not ok then result.Status="PreflightError";fail(result,"TerrainPreflight",tostring(err):sub(1,200))end
 return result
end
return A
