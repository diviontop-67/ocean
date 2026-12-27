-- Actual source metadata + actual native-shaped Lune Roblox Instance graph.
-- Test-only numeric strings are ephemeral offline fixture stand-ins. Never
-- use these as asset IDs or interpret this as actual Studio import proof.
local rb=require("@lune/roblox");local fs=require("@lune/fs");local luau=require("@lune/luau")
local I,V,CF=rb.Instance,rb.Vector3,rb.CFrame
CFrame,Vector3,Instance=CF,V,I
local Verifier=require("./NativeSubmarineImportVerifier")
local Index=require("./SubmarineImportIndex")
local Rig=require("../../../ocean_v12_capture_visual_candidate/src/submarine/SubmarineVisualRig")
local sourceDir=I.new("Folder")
local modules={SubmarineImportIndex=Index}
local idxModule=I.new("ModuleScript");idxModule.Name="SubmarineImportIndex";idxModule.Parent=sourceDir
local verifierScript=I.new("ModuleScript");verifierScript.Name="NativeSubmarineImportVerifier";verifierScript.Parent=sourceDir
local c=0;local function ck(v,m)c+=1;assert(v,m or "check "..c)end
local function v(a)return V.new(table.unpack(a))end
local function cf(a)return CF.new(table.unpack(a))end
local function mul(a,b)return V.new(a.X*b.X,a.Y*b.Y,a.Z*b.Z)end
local function clamp(a)return V.new(math.max(.001,a.X),math.max(.001,a.Y),math.max(.001,a.Z))end
local function eq(a,b)return (a-b).Magnitude<.0002 end
local function sameCF(a,b)return eq(a.Position,b.Position)and eq(a.XVector,b.XVector)and eq(a.YVector,b.YVector)end
local function keys(t)local a={};for k in pairs(t)do table.insert(a,k)end;table.sort(a);return a end
local function contract(row)
 local load:any=require;local d=load("./"..row.Module);modules[row.Module]=d
 local x=I.new("ModuleScript");x.Name=row.Module;x.Parent=sourceDir
 return d
end
local fixtureId=0
local function fixture(d,axis,markerMode)
 local old=I.new("Model");old.Name="Imported_"..d.Key
 local origin=CF.new(112,-14,27)*CF.Angles(.13,.47,-.21)
 local raw=if axis=="AuthorPosX"then CF.Angles(0,-math.pi*.5,0)else CF.new()
 local root
 if markerMode then
  root=I.new("Part");root.Name="SubRoot";root.Transparency=1;root.CFrame=origin;root.Parent=old
  for name,x in pairs(d.Markers)do if name~="SubRoot"then
   local a=I.new("Attachment");a.Name=name;a.CFrame=raw*cf(x.IdleRoot);a.Parent=root
  end end
 end
 local receipt={Schema="TempestTideNativeImportReceiptV1",FrameId=d.FrameId,Variant=d.Variant,AssetSHA256=d.AssetSHA256,RigSHA256=d.RigSHA256,
  SourceFileSHA256Checked=true,NativeAppearanceReviewed=true,SourceImportRecord="ISOLATED LUNE FIXTURE ONLY",MeshIds={}}
 local j=0
 for _,name in ipairs(keys(d.Meshes))do
  j+=1;fixtureId+=1;local x=d.Meshes[name]
  -- Explicit signed-permutation native leaf orientation and either artist
  -- node or actual recentered mesh origin, from exact source rig data.
  local orient=if j%3==0 then CF.Angles(0,math.pi*.5,0)else CF.new()
  local rawSize=v(x.Bounds.size);local size=mul(rawSize,v(x.IdleScale))
  local pos=if j%2==0 then mul(v(x.Bounds.center),v(x.IdleScale))else V.zero
  if j%3==0 then size=V.new(size.Z,size.Y,size.X);rawSize=V.new(rawSize.Z,rawSize.Y,rawSize.X)end
  local leaf=I.new("MeshPart");leaf.Name=name
  leaf.Size=clamp(size);leaf.MeshSize=rawSize;leaf.CFrame=origin*raw*cf(x.IdleRoot)*CF.new(pos)*orient
  leaf.MeshId="rbxassetid://"..tostring(7000000+fixtureId) -- offline only
  leaf.TextureID="";leaf.DoubleSided=true;leaf.Transparency=0
  leaf.Parent=old;receipt.MeshIds[name]=tostring(7000000+fixtureId)
 end
 return old,receipt,{Axis=axis,Origin=if root then nil else origin},root,origin
end
local cases,all=0,0
local dG
for _,key in ipairs(keys(Index.Items))do
 local row=Index.Items[key];local d=contract(row)
 if key=="GUPPY-01_Near"then dG=d end
 local expected=Verifier.Expected(d.FrameId,d.Variant)
 ck(expected.MeshCount==d.MeshCount and expected.MarkerCount==d.MarkerCount and expected.AssetSHA256==d.AssetSHA256)
 for _,axis in ipairs({"AuthorPosX","RuntimeNegZ"})do
  local model,receipt,opt,root,origin=fixture(d,axis,axis=="AuthorPosX")
  local result=Verifier.Verify(model,receipt,opt)
  ck(result.Ok,table.concat(result.Errors,"; "))
  ck(result.MeshCount==d.MeshCount and result.ImportedMarkerCount==(if root then d.MarkerCount else 0))
  ck(result.NativeBinaryDigestVerified==false and result.OperatorProvenanceOnly==true)
  for _,native in ipairs(result.NativeRows)do
   ck(native.MeshId==receipt.MeshIds[native.Name]and native.ArtistMaterial==d.Meshes[native.Name].Material)
   ck(native.Moving==d.Meshes[native.Name].Moving)
   ck(native.AxisMap[1]~=native.AxisMap[2]and native.AxisMap[3]~=native.AxisMap[1]and native.AxisMap[3]~=native.AxisMap[2])
   all+=1
  end
  cases+=1
  ck(model:GetAttribute("TT_SubRigImportVerified")==nil)
  ck(model:GetAttribute("TT_NativeImportGeometryVerified")==nil)
  model:Destroy()
 end
end
ck(cases==16 and all==2060)
local model,receipt,opt,marker,origin=fixture(dG,"AuthorPosX",true)
local function deny(reason,m,r,o)
 local q=Verifier.Verify(m or model,r or receipt,o or opt)
 ck(not q.Ok,reason.." unexpectedly accepted")
 local found=false;for _,msg in ipairs(q.Errors)do if msg:find(reason,1,true)then found=true end end
 ck(found,reason.." missing from "..table.concat(q.Errors,"; "))
end
local leaf=model:FindFirstChild(keys(dG.Meshes)[1]);local actualId=leaf.MeshId
local wrong=table.clone(receipt);wrong.MeshIds=table.clone(receipt.MeshIds)
wrong.SourceFileSHA256Checked=false;deny("SourceProvenanceNotConfirmed",nil,wrong);wrong.SourceFileSHA256Checked=true
wrong.NativeAppearanceReviewed=false;deny("SourceProvenanceNotConfirmed",nil,wrong);wrong.NativeAppearanceReviewed=true
wrong.AssetSHA256=string.rep("a",64);deny("SourceProvenanceNotConfirmed",nil,wrong);wrong.AssetSHA256=receipt.AssetSHA256
wrong.MeshIds[leaf.Name]=nil;deny("MissingIndependentMeshId",nil,wrong)
wrong.MeshIds[leaf.Name]="https://other.example/asset";deny("InvalidIndependentMeshId",nil,wrong)
wrong.MeshIds[leaf.Name]="700000000000";deny("NativeMeshIdMismatch",nil,wrong)
leaf.MeshId="";deny("NativeMeshIdMismatch");leaf.MeshId=actualId
local oldMeshSize=leaf.MeshSize;leaf.MeshSize=V.new(0,0,0);deny("NativeMeshContentBoundsMismatchOrNotLoaded")
leaf.MeshSize=V.new(50,.01,.01);deny("NativeMeshContentBoundsMismatchOrNotLoaded");leaf.MeshSize=oldMeshSize
leaf.HasSkinnedMesh=true;deny("UnexpectedOrUnavailableSkinProof");leaf.HasSkinnedMesh=false
local bone=I.new("Bone");bone.Name="UnexpectedNativeBone";bone.Parent=leaf;deny("UnexpectedBone");bone:Destroy()
local orig=leaf.CFrame;leaf.CFrame=orig*CF.Angles(.23,.37,.13);deny("NativeLocalAxisNotSignedPermutation");leaf.CFrame=orig+V.new(2,0,0);deny("NativeRestMismatch");leaf.CFrame=orig
leaf.Transparency=1;deny("InvisibleNativeLeaf");leaf.Transparency=0
leaf.DoubleSided=false;deny("ArtistLeafMustBeDoubleSided");leaf.DoubleSided=true
local opaque
for name,x in pairs(dG.Meshes)do if x.AlphaMode=="OPAQUE"then opaque=model:FindFirstChild(name);break end end
opaque.Transparency=.5;deny("UnexpectedOpaqueMaterialTransparency");opaque.Transparency=0
local oldSize=leaf.Size;leaf.Size=oldSize*2;deny("NativeRestSizeMismatch");leaf.Size=oldSize
leaf.TextureID="rbxassetid://99";deny("UnexpectedTexture");leaf.TextureID=""
local surface=I.new("SurfaceAppearance");surface.ColorMap="rbxassetid://99";surface.Parent=leaf;deny("UnexpectedTextureMap");surface:Destroy()
local extra=leaf:Clone();extra.Name="WrongNet";extra.Parent=model;deny("UnexpectedNativeMesh");extra.Name=leaf.Name;deny("DuplicateNativeMesh");extra:Destroy()
leaf.Parent=nil;deny("MissingNativeMesh");leaf.Parent=model
local scriptNode=I.new("Script");scriptNode.Parent=model;deny("UnexpectedNativeObject");scriptNode:Destroy()
local duplicate=I.new("Part");duplicate.Name="SubRoot";duplicate.Transparency=1;duplicate.CFrame=marker.CFrame;duplicate.Parent=model;deny("DuplicateNativeMarker");duplicate:Destroy()
local a=marker:FindFirstChild("CaptureClawContact");local original=a.CFrame;a.CFrame=original+V.new(1,0,0);deny("NativeMarkerRestMismatch");a.CFrame=original
deny("ExplicitOriginConflictsWithSubRoot",nil,nil,{Axis="AuthorPosX",Origin=origin+V.new(2,0,0)})
deny("NativeRestMismatch",nil,nil,{Axis="RuntimeNegZ"})
local markerParent=marker.Parent;marker.Parent=nil;deny("ExactImportedSubRootOrExplicitArtistOriginRequired")
ck(Verifier.Verify(model,receipt,{Axis="AuthorPosX",Origin=origin}).Ok)
marker.Parent=markerParent
ck(Verifier.Verify(model,receipt,opt).Ok)
-- Actual native commit functions in a Lune native-shaped DataModel seam.
-- No Roblox Studio/live place/user account or real asset IDs involved.
local function folder(parent,name)local f=I.new("Folder");f.Name=name;f.Parent=parent;return f end
local workspace=folder(nil,"Workspace");local rs=folder(nil,"ReplicatedStorage");local ss=folder(nil,"ServerStorage")
local run={Studio=true,Edit=true,Running=false}
function run:IsStudio()return self.Studio end
function run:IsEdit()return self.Edit end
function run:IsRunning()return self.Running end
local services={Workspace=workspace,ReplicatedStorage=rs,ServerStorage=ss,RunService=run}
local game={PlaceId=0,GameId=0};function game:GetService(n)return assert(services[n])end
local env={script=verifierScript,game=game,CFrame=CF,Vector3=V,Instance=I,require=function(m)local value=assert(modules[m.Name],"missing actual fixture module "..m.Name);return value end}
local native=luau.load(fs.readFile("NativeSubmarineImportVerifier.luau"),{environment=env})()
local function opts(mode)return {Axis=opt.Axis,Origin=opt.Origin,Mode=mode,Confirm="LOCAL_QA_CLONE_ONLY"}end
model.Parent=workspace
local sourceParent=model.Parent;local sourcePartCount=#model:GetDescendants()
local ok,why=native.CommitLocalQA(model,receipt,opts("Stage"));ck(not ok and why=="ExactSubmarineQAPlaceRequired")
workspace:SetAttribute("TT_SubmarineQA",true);workspace:SetAttribute("TT_GameplayExperience","SubmarineV12")
local badOpt=opts("Stage");badOpt.Confirm=nil;ok,why=native.CommitLocalQA(model,receipt,badOpt);ck(not ok and why=="ExplicitLocalQAConfirmationRequired")
game.PlaceId=1;ok,why=native.CommitLocalQA(model,receipt,opts("Stage"));ck(not ok and why=="LocalUnpublishedStudioEditOnly")
game.PlaceId=0;game.GameId=1;ok,why=native.CommitLocalQA(model,receipt,opts("Stage"));ck(not ok and why=="LocalUnpublishedStudioEditOnly")
game.GameId=0;run.Running=true;ok,why=native.CommitLocalQA(model,receipt,opts("Stage"));ck(not ok and why=="LocalUnpublishedStudioEditOnly")
run.Running=false;run.Edit=false;ok,why=native.CommitLocalQA(model,receipt,opts("Stage"));ck(not ok);run.Edit=true
run.Studio=false;ok,why=native.CommitLocalQA(model,receipt,opts("Stage"));ck(not ok);run.Studio=true
ck(not ss:FindFirstChild("TempestTideSubmarineImportReview"),"refusals never create folders")
ck(not Verifier.CommitLocalQA(model,receipt,opts("Stage")),"offline direct call cannot run edits")
ok,why=native.CommitLocalQA(model,receipt,opts("ActivateAdaptive"));ck(not ok and tostring(why):find("MissingExactFolder"))
local staged
ok,staged=native.CommitLocalQA(model,receipt,opts("Stage"));ck(ok,if type(staged)=="table"then table.concat(staged.Errors or {}, "; ")else tostring(staged))
ck(staged.Name=="GUPPY-01_Near_VerifiedReview"and staged.Parent==ss:FindFirstChild("TempestTideSubmarineImportReview"))
ck(staged:GetAttribute("TT_SubRigAssetSHA256")==nil and staged:GetAttribute("TT_SubRigImportVerified")==nil)
ck(staged:GetAttribute("TT_NativeImportStatus")=="VerifiedReviewOnly"and staged:GetAttribute("TT_NativeImportGeometryVerified")==true)
ck(staged.PrimaryPart==staged:FindFirstChild("SubRoot")and staged.PrimaryPart.Transparency==1)
for _,x in ipairs(staged:GetChildren())do if x:IsA("MeshPart")then
 ck(x.MeshId==model:FindFirstChild(x.Name).MeshId and x.Anchored and x.Massless and not x.CanCollide and not x.CanTouch and not x.CanQuery)
end end
ck(model.Parent==sourceParent and #model:GetDescendants()==sourcePartCount and model:GetAttribute("TT_SubRigImportVerified")==nil and sameCF(leaf.CFrame,orig))
ok,why=native.CommitLocalQA(model,receipt,opts("Stage"));ck(not ok and tostring(why):find("DoNotOverwrite"))
local subs=folder(folder(folder(folder(rs,"TempestTide"),"V12"),"Templates"),"Submarines")
local legacy=I.new("Model");legacy.Name="GUPPY-01";legacy.Parent=subs;legacy:SetAttribute("TT_SubAxis","RuntimeNegZ")
local oldRig=Rig.Get("GUPPY-01")
local lm=I.new("Part");lm.Name="SubRoot";lm.Parent=legacy
for name,x in pairs(oldRig.Meshes)do local p=I.new("MeshPart");p.Name=name;p.Size=clamp(v(x.Bounds.size));p.CFrame=x.IdleRoot*CF.new(v(x.Bounds.center));p.Parent=legacy end
local shared=folder(rs,"SubmarineShared");local rigModule=I.new("ModuleScript");rigModule.Name="SubmarineVisualRig";rigModule.Parent=shared
modules.SubmarineVisualRig=Rig
local wrongNative=table.clone(receipt);wrongNative.MeshIds=table.clone(receipt.MeshIds);wrongNative.MeshIds[leaf.Name]=nil
ok,why=native.CommitLocalQA(model,wrongNative,opts("ActivateAdaptive"));ck(not ok and type(why)=="table"and not why.Ok)
ck(not subs:FindFirstChild("GUPPY-01_InternalNet"))
local active,rep
ok,active,rep=native.CommitLocalQA(model,receipt,opts("ActivateAdaptive"))
ck(ok,if type(active)=="table"then table.concat(active.Errors or {}, "; ")else tostring(active))
ck(active.Parent==subs and active.Name=="GUPPY-01_InternalNet"and subs:FindFirstChild("GUPPY-01")==legacy)
ck(active:GetAttribute("TT_SubRigAssetSHA256")==dG.AssetSHA256 and active:GetAttribute("TT_SubRigImportVerified")==true)
ck(active:GetAttribute("TT_NativeImportStatus")=="AdaptiveQAReady"and Rig.SelectTemplate(subs,"GUPPY-01")==active)
ck(rep.NativeBinaryDigestVerified==false)
ok,why=native.CommitLocalQA(model,receipt,opts("ActivateAdaptive"));ck(not ok and tostring(why):find("DoNotOverwrite"))
local manta=modules.ImportContract_MANTA_02_Near;local mm,mr,mo=fixture(manta,"RuntimeNegZ",false);mm.Parent=workspace;mo.Mode="ActivateAdaptive";mo.Confirm="LOCAL_QA_CLONE_ONLY"
ok,why=native.CommitLocalQA(mm,mr,mo);ck(not ok and why=="OnlyExactGuppyNearAdapterSupported")
mo.Mode="Stage";ok,why=native.CommitLocalQA(mm,mr,mo);ck(ok and why:GetAttribute("TT_SubRigImportVerified")==nil)
print("OFFLINE NATIVE-SHAPED SUBMARINE IMPORT VERIFIER",c,"checks;",cases,"actual source variant/axis fixtures;",all,"real artist mesh rows; no native upload")
