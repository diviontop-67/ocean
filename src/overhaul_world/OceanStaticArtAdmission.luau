--!nonstrict
-- Isolated static source-edition preflight. No changes to the original
-- WorldArtBounds, legacy Templates.World, live visibility or collision.
-- Even an exact private native-shaped preflight is not physical admission.
local Manifest=if script and script.Parent then require(script.Parent.OceanStaticArtManifest)else require("./OceanStaticArtManifest")
local A={}
local function finite(x)return type(x)=="number"and x==x and math.abs(x)<math.huge end
local function privateRequest(opts)
 if opts.PrivateStudio~=true then return false end
 local ok,allowed=pcall(function()
  -- Native execution always uses actual engine services, not caller flags.
  local run,world
  if game then run=game:GetService("RunService");world=game:GetService("Workspace")
  else run=opts.RunService;world=opts.Workspace end -- isolated headless fixture
  return run~=nil and world~=nil and run:IsStudio()==true and world:GetAttribute("TT_SubmarineQA")==true
   and world:GetAttribute("TT_StaticArtPreflightRequested")==true
 end)
 return ok and allowed==true
end
local function meshReference(p)
 local ok,ref=pcall(function()return p.MeshId end)
 return ok and type(ref)=="string"and #ref<=256 and
  (ref:match("^rbxassetid://[1-9]%d*$")~=nil or ref:match("^rbxasset://[%w%-%._/%s]+$")~=nil)
end
local function completeBounds(p,origin,expectedYaw)
 -- Compute observed local CFrame from actual pivot; canonical identity
 -- nodes remain exact; only the separate explicitly oriented fauna review
 -- allows a known authored yaw or separately attested baked-root basis.
 local ok,cf,size=pcall(function()return origin:ToObjectSpace(p.CFrame),p.Size end)
 if not ok or typeof(cf)~="CFrame"or typeof(size)~="Vector3"then return nil,"InvalidNativePose"end
 if not finite(size.X)or not finite(size.Y)or not finite(size.Z)or math.min(size.X,size.Y,size.Z)<=0 then return nil,"InvalidNativeSize"end
 local pos=cf.Position;local right,up,look=cf.RightVector,cf.UpVector,cf.LookVector
 if not finite(pos.X)or not finite(pos.Y)or not finite(pos.Z)then return nil,"InvalidNativePosition"end
 local basis=CFrame.Angles(0,expectedYaw or 0,0)
 if (right-basis.RightVector).Magnitude>.001 or (up-basis.UpVector).Magnitude>.001 or (look-basis.LookVector).Magnitude>.001 then
  return nil,"NativeNodeBasisMismatch"
 end
 local h=size*.5
 -- Include bounded accepted rotation rounding in observed world bounds.
 local ex=math.abs(right.X)*h.X+math.abs(up.X)*h.Y+math.abs(look.X)*h.Z
 local ey=math.abs(right.Y)*h.X+math.abs(up.Y)*h.Y+math.abs(look.Y)*h.Z
 local ez=math.abs(right.Z)*h.X+math.abs(up.Z)*h.Y+math.abs(look.Z)*h.Z
 return {pos.X-ex,pos.Y-ey,pos.Z-ez,pos.X+ex,pos.Y+ey,pos.Z+ez},nil,size
end
local function expectedRepresentation(row,n,ord,part)
 local baked=if ord==0 then n.Bounds else n.PrimitiveBounds[ord]
 local source=n.SourceBasis
 if not source then return baked,0,nil end
 if row.Policy~="DecorativeNoncollidableCandidate"then return nil,0,"UnexpectedRotatedSource"end
 local rep=part:GetAttribute("TT_StaticArtRepresentation")
 if rep=="BakedRootBasis"then return baked,0,nil end
 if rep~="AuthoredNodeBasis"then return nil,0,"MissingExactNativeRepresentation"end
 local b=if ord==0 then source.LocalBounds else source.PrimitiveLocalBounds[ord]
 local center=Vector3.new((b[1]+b[4])*.5,(b[2]+b[5])*.5,(b[3]+b[6])*.5)
 local size=Vector3.new(b[4]-b[1],b[5]-b[2],b[6]-b[3])
 local basis=CFrame.Angles(0,source.Yaw,0);local pos=basis:VectorToWorldSpace(center)+Vector3.new(table.unpack(source.Translation))
 local half=size*.5;local rx,ry,rz=basis.RightVector,basis.UpVector,basis.LookVector
 local ex=math.abs(rx.X)*half.X+math.abs(ry.X)*half.Y+math.abs(rz.X)*half.Z
 local ey=math.abs(rx.Y)*half.X+math.abs(ry.Y)*half.Y+math.abs(rz.Y)*half.Z
 local ez=math.abs(rx.Z)*half.X+math.abs(ry.Z)*half.Y+math.abs(rz.Z)*half.Z
 -- For an actual preserved node basis, native Size is the local node box,
 -- whose root-space oriented box can exceed the actual source vertex AABB.
 -- Compare that exact representation and signed basis, not arbitrary tilt
 -- or a generic broad envelope; raw source metadata stays the actual AABB.
 return {pos.X-ex,pos.Y-ey,pos.Z-ez,pos.X+ex,pos.Y+ey,pos.Z+ez},source.Yaw,nil,size
end
local function sameBounds(actual,expected)
 -- Exact source-space dimensions, with small absolute importer rounding
 -- allowance at both ends. Do not accept historical 12% fit or normalization.
 -- Large structural floors may require .06 stud total per bound at most.
 for i=1,3 do
  local tol=.035+math.min(.025,(expected[i+3]-expected[i])*.0003)
  if not finite(actual[i])or not finite(actual[i+3])or math.abs(actual[i]-expected[i])>tol or math.abs(actual[i+3]-expected[i+3])>tol then return false end
 end
 return true
end
local function unionBounds(a,b)
 if not a then return table.clone(b)end
 for i=1,3 do a[i]=math.min(a[i],b[i]);a[i+3]=math.max(a[i+3],b[i+3])end
 return a
end
local function metadata(row)
 return {Key=row.Key,Tier=row.Tier,NativeName=row.NativeName,Policy=row.Policy,Bounds=table.clone(row.Bounds),
  Triangles=row.Triangles,NodeCount=row.NodeCount,PrimitiveCount=row.PrimitiveCount,LargestMeshTriangles=row.LargestMeshTriangles,
  EmbeddedImages=row.EmbeddedImages,Bytes=row.Bytes,SourceSHA256=row.SourceSHA256,EditionDigest=row.EditionDigest,
  SourcePath=row.SourcePath,NativeVerified=false,Admitted=false,LegacyFallback=true}
end
function A.GetSourceMetadata(key,tier)
 if type(key)~="string"or type(tier)~="string"then return nil end
 local family=Manifest.Entries[key];local row=family and family[tier]
 return if row then metadata(row)else nil
end
local function variant(row,source,duplicate)
 local out=metadata(row);out.Status="MissingNativeCandidate";out.CheckedMeshParts=0;out.Failures={};out.FailureCount=0
 local function fail(reason)
  out.FailureCount+=1
  if #out.Failures<12 then out.Failures[#out.Failures+1]=reason end
 end
 if duplicate then out.Status="AmbiguousNativeCandidate";return out end
 if not source then return out end
 if not source:IsA("Model")or source.Archivable~=true then out.Status="WrongNativeCandidateClass";return out end
 if source:GetAttribute("TT_StaticArtImportVerified")~=true or source:GetAttribute("TT_StaticArtOriginVerified")~=true
  or source:GetAttribute("TT_StaticArtSourceSHA256")~=row.SourceSHA256 or source:GetAttribute("TT_StaticArtEditionDigest")~=row.EditionDigest then
  out.Status="UnverifiedSourceEdition";return out
 end
 local ok,origin=pcall(function()return source:GetPivot()end)
 if not ok or typeof(origin)~="CFrame"or not finite(origin.Position.X)or not finite(origin.Position.Y)or not finite(origin.Position.Z)then
  out.Status="InvalidSourceOrigin";return out
 end
 local nodes=source:GetDescendants()
 if #nodes>row.PrimitiveCount*8+32 then out.Status="CandidateDescendantLimit";return out end
 local seen={};local full=nil;local expectedFull=nil
 for _,d in ipairs(nodes)do
  if d:IsA("BasePart")then
   local name,ord=d:GetAttribute("TT_StaticArtNodeId"),d:GetAttribute("TT_StaticArtPrimitiveOrdinal")
   local n=if type(name)=="string"then row.Nodes[name]else nil
   if not n or not finite(ord)or ord%1~=0 or ord<0 or ord>#n.PrimitiveBounds then
    fail("UnknownNodeOrPrimitive:"..tostring(d.Name))
   elseif not d:IsA("MeshPart")or d.Archivable~=true or not meshReference(d)or d:GetAttribute("TT_StaticArtMeshVerified")~=true then
    fail("MissingExactVerifiedMesh:"..name)
   elseif d.Anchored~=true or d.CanCollide~=false or d.CanQuery~=false or d.CanTouch~=false then
    fail("ActiveStagingGeometry:"..name)
   else
    local group=seen[name];if not group then group={Count=0,Parts={}};seen[name]=group end
    if group.Parts[ord] then fail("DuplicatePrimitive:"..name)
    else
     local expected,yaw,representationError,expectedSize=expectedRepresentation(row,n,ord,d)
     if not expected then fail((representationError or "InvalidSourceRepresentation")..":"..name..":"..ord)
     else
      local b,why,size=completeBounds(d,origin,yaw)
      local sizeMatches=true
      if expectedSize and size then
       for _,axis in ipairs({"X","Y","Z"})do if math.abs(size[axis]-expectedSize[axis])>.035+math.min(.025,expectedSize[axis]*.0003)then sizeMatches=false;break end end
      end
      if not b or not sameBounds(b,expected)or not sizeMatches then fail((why or "ExactLocalBoundsMismatch")..":"..name..":"..ord)
      else
       group.Parts[ord]=true;group.Count+=1;out.CheckedMeshParts+=1;full=unionBounds(full,b);expectedFull=unionBounds(expectedFull,expected)
      end
     end
    end
   end
  -- Static GLBs contain only mesh geometry with material children and
  -- optional grouping Models/Folders. No arbitrary joints, controllers,
  -- prompts, emitters, scripts, animator or interactive objects in staging.
  elseif not (d:IsA("Model")or d:IsA("Folder")or d:IsA("SurfaceAppearance")or d:IsA("Decal")or d:IsA("Texture"))then
   fail("UnexpectedNativeDescendant:"..tostring(d.ClassName))
  elseif d.Archivable~=true then fail("UncloneableNativeDescendant:"..tostring(d.Name))
  end
 end
 local count=0
 for name,n in pairs(row.Nodes)do
  local g=seen[name]
  if not g then fail("MissingAuthoredMeshNode:"..name)
  elseif g.Count==1 and g.Parts[0]then count+=1
  elseif g.Count==#n.PrimitiveBounds and not g.Parts[0]then
   local complete=true;for ord=1,#n.PrimitiveBounds do if not g.Parts[ord]then complete=false;break end end
   if complete then count+=1 else fail("IncompletePrimitiveSet:"..name)end
  else fail("MixedOrIncompletePrimitiveSet:"..name)end
 end
 if count~=row.NodeCount then fail("IncompleteNodeCoverage")end
 if full and row.Policy~="DecorativeNoncollidableCandidate"and not sameBounds(full,row.Bounds)then fail("WholeModelActualSourceBoundsMismatch")end
 if not full or not expectedFull or not sameBounds(full,expectedFull)then fail("WholeModelSourceOriginBoundsMismatch")end
 if out.FailureCount>0 then out.Status="RejectedNativeCandidate";return out end
 out.Status="ExactMetadataAndNativeBoundsPassed_ParityPending"
 out.SourceAndBoundsPassed=true
 out.VerifiedNodeCount=count
 -- Metadata/observed native bounds only. Never imply visual texture,
 -- engine shape/collision or actual gameplay placement parity.
 return out
end
local function uniqueFolder(parent,name)
 local f=nil
 for _,d in ipairs(parent:GetChildren())do if d.Name==name then if f then return nil,true end;f=d end end
 if f and not f:IsA("Folder")then return nil,true end
 return f,false
end
function A.Preflight(opts)
 local out={Status="Disabled",Admitted=false,LegacyFallback=true,NativeParityRequired=true,Reports={},ReadyVariants=0,ReadyPairs=0,ExpectedVariants=0,UnexpectedNames={},ManifestDigest=nil}
 if type(opts)~="table"or opts.Requested~=true then return out end
 if not privateRequest(opts)then out.Status="PrivateStudioRequired";return out end
 out.ManifestDigest=Manifest.ManifestDigest;out.ExpectedVariants=Manifest.VariantCount
 local templates=opts.Templates
 if not templates or not templates:IsA("Folder")then out.Status="MissingCandidateRegistry";return out end
 local registry,ambiguous=uniqueFolder(templates,"OceanStaticArtCandidates")
 if ambiguous then out.Status="MalformedCandidateRegistry";return out end
 if not registry then out.Status="MissingCandidateRegistry";return out end
 local near,badNear=uniqueFolder(registry,"Near");local far,badFar=uniqueFolder(registry,"LOD1")
 if badNear or badFar or #registry:GetChildren()>(if near then 1 else 0)+(if far then 1 else 0)then out.Status="MalformedCandidateRegistry";return out end
 local expectedNear,expectedFar={},{}
 for _,family in pairs(Manifest.Entries)do
  expectedNear[family.Near.NativeName]=true
  if family.LOD1 then expectedFar[family.LOD1.NativeName]=true end
 end
 local function index(tierRoot,expected)
  local map,duplicates={},{}
  if tierRoot then for _,d in ipairs(tierRoot:GetChildren())do
   if not expected[d.Name]then
    if #out.UnexpectedNames<20 then out.UnexpectedNames[#out.UnexpectedNames+1]=d.Name end
   elseif map[d.Name]then duplicates[d.Name]=true
   else map[d.Name]=d end
  end end
  return map,duplicates
 end
 local nmap,ndup=index(near,expectedNear);local fmap,fdup=index(far,expectedFar)
 for key,family in pairs(Manifest.Entries)do
  local report={}
  local function check(tier,row,map,dups)
   local ok,res=pcall(variant,row,map[row.NativeName],dups[row.NativeName])
   if not ok then local why=tostring(res):sub(1,160);res=metadata(row);res.Status="NativeCandidateReadError";res.Failures={why};res.FailureCount=1 end
   if res.SourceAndBoundsPassed==true then out.ReadyVariants+=1 end
   report[tier]=res
  end
  check("Near",family.Near,nmap,ndup)
  if family.LOD1 then
   check("LOD1",family.LOD1,fmap,fdup)
   report.PairReady=report.Near.SourceAndBoundsPassed==true and report.LOD1.SourceAndBoundsPassed==true
   if report.PairReady then out.ReadyPairs+=1 end
  else report.PairReady=false end
  out.Reports[key]=report
 end
 out.Status="CheckedNonAdmitting"
 return out
end
return A
