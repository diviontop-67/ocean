-- Exact 81 real source variants, native-shaped readonly import fixture.
-- These references and parts are synthetic test shapes, never Roblox assets.
local rb=require("@lune/roblox")
local V,CF=rb.Vector3,rb.CFrame
Vector3,CFrame=V,CF
local M=require("../src/overhaul_world/OceanStaticArtManifest")
local A=require("../src/overhaul_world/OceanStaticArtAdmission")
local checks=0
local function ck(v,message)checks+=1;assert(v,message or tostring(checks))end
local function node(class,name)
 local o={ClassName=class,Name=name,Children={},Attrs={},Archivable=true}
 function o:IsA(c)return c==self.ClassName or (c=="BasePart"and(self.ClassName=="MeshPart"or self.ClassName=="Part"))end
 function o:GetChildren()return table.clone(self.Children)end
 function o:GetDescendants()
  local all={};local function recurse(x)for _,d in ipairs(x.Children)do all[#all+1]=d;recurse(d)end end;recurse(self);return all
 end
 function o:GetAttribute(k)return self.Attrs[k]end
 function o:SetAttribute(k,v)self.Attrs[k]=v end
 function o:Add(d)self.Children[#self.Children+1]=d;d.Parent=self;return d end
 function o:Remove(d)local i=table.find(self.Children,d);assert(i);table.remove(self.Children,i);d.Parent=nil end
 return o
end
local world=node("Workspace","World")
world:SetAttribute("TT_SubmarineQA",true);world:SetAttribute("TT_StaticArtPreflightRequested",true)
local run={IsStudio=function()return true end}
local templates=node("Folder","Templates")
local legacy=templates:Add(node("Folder","World"))
local legacyModel=legacy:Add(node("Model","StormglassIslandBase"))
local registry=templates:Add(node("Folder","OceanStaticArtCandidates"))
local near=registry:Add(node("Folder","Near"));local far=registry:Add(node("Folder","LOD1"))
local record={}
local partCount=0;local splitRef=nil;local orientedRef={}
local function geometry(model,key,ordinal,b,n)
 local p=node("MeshPart",key.."_"..ordinal)
 if n.SourceBasis then
  local source=n.SourceBasis
  local rep=if partCount%2==0 then "AuthoredNodeBasis"else "BakedRootBasis"
  if rep=="AuthoredNodeBasis"then
   b=if ordinal==0 then source.LocalBounds else source.PrimitiveLocalBounds[ordinal]
   p.CFrame=model.Pivot*CF.new(table.unpack(source.Translation))*CF.Angles(0,source.Yaw,0)*CF.new((b[1]+b[4])*.5,(b[2]+b[5])*.5,(b[3]+b[6])*.5)
  else p.CFrame=model.Pivot*CF.new((b[1]+b[4])*.5,(b[2]+b[5])*.5,(b[3]+b[6])*.5)end
  p:SetAttribute("TT_StaticArtRepresentation",rep)
  orientedRef[rep]=orientedRef[rep]or p
 else p.CFrame=model.Pivot*CF.new((b[1]+b[4])*.5,(b[2]+b[5])*.5,(b[3]+b[6])*.5)end
 p.Size=V.new(math.max(.001,b[4]-b[1]),math.max(.001,b[5]-b[2]),math.max(.001,b[6]-b[3]))
 p.MeshId="rbxasset://fixture/static_source_mesh";p.Anchored=true;p.CanCollide=false;p.CanQuery=false;p.CanTouch=false
 p:SetAttribute("TT_StaticArtNodeId",key);p:SetAttribute("TT_StaticArtPrimitiveOrdinal",ordinal)
 p:SetAttribute("TT_StaticArtMeshVerified",true)
 partCount+=1
 return p
end
local i=0
for key,family in pairs(M.Entries)do
 record[key]={}
 for tier,s in pairs(family)do
  i+=1
  local model=(if tier=="Near"then near else far):Add(node("Model",s.NativeName))
  -- Real local source origin observed with arbitrarily translated and rotated
  -- native staging world placement. Model pivot is not bbox-centering.
  model.Pivot=CF.new(i*2,.5-i*.3,-i*3)*CF.Angles(.045,math.rad((i*7)%360),-.03)
  function model:GetPivot()return self.Pivot end
  model:SetAttribute("TT_StaticArtImportVerified",true)
  model:SetAttribute("TT_StaticArtOriginVerified",true)
  model:SetAttribute("TT_StaticArtSourceSHA256",s.SourceSHA256)
  model:SetAttribute("TT_StaticArtEditionDigest",s.EditionDigest)
  local first=nil
  for name,n in pairs(s.Nodes)do
   if #n.PrimitiveBounds>1 and (i%2==0 or splitRef==nil)then
    local group=model:Add(node("Model",name))
    for ord,b in ipairs(n.PrimitiveBounds)do
     local p=group:Add(geometry(model,name,ord,b,n));first=first or p
     splitRef=splitRef or {Model=model,Part=p,Key=key,Tier=tier}
    end
   else first=first or nil;local p=model:Add(geometry(model,name,0,n.Bounds,n));first=first or p end
  end
  record[key][tier]={Model=model,Part=first}
 end
end
ck(i==81 and M.FamilyCount==41,"Actual all-source variant inventory")
local function runPreflight(req,priv,override)
 return A.Preflight({Requested=req,PrivateStudio=priv,Templates=templates,RunService=override or run,Workspace=world})
end
local function safe(out)
 ck(out.Admitted==false and out.LegacyFallback==true and out.NativeParityRequired==true,"Stage1 never activates/suppresses legacy")
end
local off=runPreflight(false,true);safe(off);ck(off.Status=="Disabled")
off=runPreflight(true,false);safe(off);ck(off.Status=="PrivateStudioRequired")
off=runPreflight(true,true,{IsStudio=function()return false end});safe(off);ck(off.Status=="PrivateStudioRequired")
world:SetAttribute("TT_SubmarineQA",false);off=runPreflight(true,true);safe(off);ck(off.Status=="PrivateStudioRequired");world:SetAttribute("TT_SubmarineQA",true)
world:SetAttribute("TT_StaticArtPreflightRequested",false);off=runPreflight(true,true);safe(off);ck(off.Status=="PrivateStudioRequired");world:SetAttribute("TT_StaticArtPreflightRequested",true)
templates:Remove(registry);off=runPreflight(true,true);safe(off);ck(off.Status=="MissingCandidateRegistry");templates:Add(registry)
local all=runPreflight(true,true);safe(all)
ck(all.Status=="CheckedNonAdmitting"and all.ReadyVariants==81 and all.ReadyPairs==40 and all.ExpectedVariants==81,"All exact real geometry identities from actual data")
local ct=0
for key,family in pairs(M.Entries)do for tier,row in pairs(family)do
 local r=all.Reports[key][tier]
 ck(r.SourceAndBoundsPassed==true and r.NativeVerified==false and r.Admitted==false and #r.Failures==0 and r.VerifiedNodeCount==row.NodeCount,key..tier)
 ck(r.SourceSHA256==row.SourceSHA256 and r.EditionDigest==row.EditionDigest and r.Policy==row.Policy)
 ct+=r.CheckedMeshParts
end end
ck(ct==partCount,"Actual combined or split imported part identities")
ck(legacyModel.Parent==legacy and #legacy:GetChildren()==1,"Original registry never cloned, modified or hidden")
local meta=A.GetSourceMetadata("StormglassIslandBase","Near")
local val=meta.Bounds[1];meta.Bounds[1]=0;ck(A.GetSourceMetadata("StormglassIslandBase","Near").Bounds[1]==val,"Detached metadata bounds")
ck(A.GetSourceMetadata("StormglassIslandBase","LOD1")==nil and A.GetSourceMetadata("Missing","Near")==nil)
ck(A.GetSourceMetadata("Landmark_SunkenTerrace_A","Near").Policy=="ScenicProposed")
ck(A.GetSourceMetadata("Distant_Leviathan_Fossil_A","Near").Policy=="ExteriorVisualCandidate")
ck(A.GetSourceMetadata("Habitat_GiantClam_A","Near").Policy=="DecorativeNoncollidableCandidate")
ck(A.GetSourceMetadata("Habitat_SpongeChimneys_A","LOD1").Policy=="DecorativeNoncollidableCandidate")
ck(orientedRef.AuthoredNodeBasis~=nil and orientedRef.BakedRootBasis~=nil,"Actual optional source both explicitly recognized native representation alternatives")
local rotated=orientedRef.AuthoredNodeBasis
local rep=rotated:GetAttribute("TT_StaticArtRepresentation")
rotated:SetAttribute("TT_StaticArtRepresentation",nil)
local rotatedResult=runPreflight(true,true);safe(rotatedResult)
ck(rotatedResult.ReadyVariants==80 and rotatedResult.Reports.IslandPalm_A.Near.SourceAndBoundsPassed==true,"Optional rotated source without explicit attestation rejected independently")
rotated:SetAttribute("TT_StaticArtRepresentation","BakedRootBasis");rotatedResult=runPreflight(true,true);safe(rotatedResult)
ck(rotatedResult.ReadyVariants==80,"Cannot substitute baked-root marker for actually rotated native basis")
rotated:SetAttribute("TT_StaticArtRepresentation",rep)
local rsz=rotated.Size;rotated.Size=rsz*1.14;rotatedResult=runPreflight(true,true);safe(rotatedResult)
ck(rotatedResult.ReadyVariants==80,"Rotated exact source local-size mismatch")
rotated.Size=rsz
local target=record.IslandPalm_A.Near
local function rejected(status)
 local out=runPreflight(true,true);safe(out)
 ck(out.Reports.IslandPalm_A.Near.Status==status,"Unsafe exact model must fail only itself: "..out.Reports.IslandPalm_A.Near.Status)
 ck(out.Reports.IslandPalm_A.PairReady==false and out.Reports.IslandPalm_A.LOD1.SourceAndBoundsPassed==true and out.Reports.StormglassIslandBase.Near.SourceAndBoundsPassed==true,"No broad rejection/far replacement or cross-template activation")
 return out
end
local old=target.Model:GetAttribute("TT_StaticArtSourceSHA256")
target.Model:SetAttribute("TT_StaticArtSourceSHA256",string.rep("0",64));rejected("UnverifiedSourceEdition");target.Model:SetAttribute("TT_StaticArtSourceSHA256",old)
old=target.Model:GetAttribute("TT_StaticArtEditionDigest");target.Model:SetAttribute("TT_StaticArtEditionDigest",string.rep("1",64));rejected("UnverifiedSourceEdition");target.Model:SetAttribute("TT_StaticArtEditionDigest",old)
target.Model:SetAttribute("TT_StaticArtOriginVerified",false);rejected("UnverifiedSourceEdition");target.Model:SetAttribute("TT_StaticArtOriginVerified",true)
local origin=target.Model.Pivot;target.Model.Pivot=origin*CF.new(.5,0,0);rejected("RejectedNativeCandidate");target.Model.Pivot=origin
local pose=target.Part.CFrame;target.Part.CFrame=pose+V.new(.5,0,0);rejected("RejectedNativeCandidate");target.Part.CFrame=pose
target.Part.CFrame=pose*CF.Angles(0,.1,0);rejected("RejectedNativeCandidate");target.Part.CFrame=pose
local sz=target.Part.Size;target.Part.Size=sz*1.2;rejected("RejectedNativeCandidate");target.Part.Size=sz
target.Part.CanCollide=true;rejected("RejectedNativeCandidate");target.Part.CanCollide=false
target.Part.CanQuery=true;rejected("RejectedNativeCandidate");target.Part.CanQuery=false
local id=target.Part.MeshId;target.Part.MeshId="";rejected("RejectedNativeCandidate");target.Part.MeshId=id
target.Part.ClassName="Part";rejected("RejectedNativeCandidate");target.Part.ClassName="MeshPart"
local evil=target.Model:Add(node("WeldConstraint","Unexpected"));rejected("RejectedNativeCandidate");target.Model:Remove(evil)
local uncloneable=target.Model:Add(node("Folder","BrokenNativeGroup"));uncloneable.Archivable=false;rejected("RejectedNativeCandidate");target.Model:Remove(uncloneable)
local holder=target.Part.Parent;holder:Remove(target.Part);rejected("RejectedNativeCandidate");holder:Add(target.Part)
local double=near:Add(node("Model","IslandPalm_A"));rejected("AmbiguousNativeCandidate");near:Remove(double)
local sr=assert(splitRef);local oldOrdinal=sr.Part:GetAttribute("TT_StaticArtPrimitiveOrdinal")
sr.Part:SetAttribute("TT_StaticArtPrimitiveOrdinal",0)
local wrong=runPreflight(true,true);safe(wrong)
ck(wrong.Reports[sr.Key][sr.Tier].Status=="RejectedNativeCandidate","No combined/split ambiguity");sr.Part:SetAttribute("TT_StaticArtPrimitiveOrdinal",oldOrdinal)
registry:Remove(far);local partial=runPreflight(true,true);safe(partial)
ck(partial.ReadyVariants==41 and partial.ReadyPairs==0 and partial.Reports.IslandPalm_A.Near.SourceAndBoundsPassed==true and partial.Reports.IslandPalm_A.LOD1.Status=="MissingNativeCandidate","Missing far tier leaves exact near candidate and legacy live fallback")
registry:Add(far)
local extra=registry:Add(node("Folder","Unexpected"))
local bad=runPreflight(true,true);safe(bad);ck(bad.Status=="MalformedCandidateRegistry");registry:Remove(extra)
local restored=runPreflight(true,true);safe(restored)
ck(restored.ReadyVariants==81 and restored.ReadyPairs==40 and partCount==ct)
print("PASS exact non-admitting static ocean preflight",checks,"source families",M.FamilyCount,"variants",M.VariantCount,"native-shaped parts",ct)
