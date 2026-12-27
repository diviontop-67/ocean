-- Exact measured artist metadata + native-shaped fixture. Deliberately no
-- real Roblox asset IDs, no production import verification claim. Numeric
-- identifiers below are synthetic native-shaped Lune fixture values only.
local rb=require("@lune/roblox")
CFrame,Vector3,Instance=rb.CFrame,rb.Vector3,rb.Instance
local Rig=require("../src/submarine/SubmarineVisualRig")
local Client=require("../src/submarine/SubmarineRigClient")
local Net=require("../src/submarine/SubmarineAdaptiveNetRules")
local Manifest=require("../src/submarine/SubmarineAdaptiveRigManifest")
local Frames=require("../src/submarine/SubmarineAdaptiveRigFrames")
local Creature=require("../src/subcapture/CreatureRules")
local Capture=require("../src/subcapture/CaptureRules")
local Vfx=require("../src/subcapture/CreatureReactionVfxRules")
local Adapter=require("../src/submarine/SubmarineWorldAdapter")
local n=0;local function ck(v,m)n+=1;assert(v,m)end
local function v(a)return Vector3.new(table.unpack(a))end
local function mul(a,b)return Vector3.new(a.X*b.X,a.Y*b.Y,a.Z*b.Z)end
local function near(a,b,e)return (a-b).Magnitude<(e or .0005)end
local function cf(a)return CFrame.new(table.unpack(a))end
local function nearcf(a,b,e)return near(a.Position,b.Position,e) and near(a.RightVector,b.RightVector,e) and near(a.UpVector,b.UpVector,e)end
local id="GUPPY-01";local sha=Manifest.AssetSHA256
local d=Rig.Get(id,sha)
ck(d and d.InternalAdaptive and d.DualNet and d.AssetSHA256==sha and d.NativeRigSHA256==Manifest.RigSHA256,"actual optional verified rig and exact artist digest")
ck(not Rig.Get(id,string.rep("0",64)) and not Rig.Get("MANTA-02",sha),"exact source identity required")
ck(Rig.Get(id) and not Rig.Get(id).InternalAdaptive,"existing legacy default unchanged")
local base=Net.Fit("PEBBLEFIN","Standard")
ck(base and near(base,d.BaselineScale),"actual baseline matches canonical fish fit")
local leaves=0
for name in pairs(d.ScaleLeaves)do leaves+=1;ck(d.Meshes[name]and d.Nodes[name].Leaf,"actual 8 named flexible leaf geometry")end
ck(leaves==8)
for i=1,59 do
 local pose,scales=Rig.SampleAdaptive(d,54+(i-1)*.5,base)
 for name,arr in pairs(Frames.CFrames)do ck(nearcf(pose[name],cf(arr[i]),.0001),"measured artist baseline half-frame unchanged: "..name)end
 for name,arr in pairs(Frames.Scales)do ck(near(scales[name],v(arr[i]),.0001),"measured artist flexible baseline unchanged")end
end
for _,species in ipairs({"PEBBLEFIN","DARTFIN","BRISTLEBACK","ANCHORJAW"})do
 for _,size in ipairs({"Small","Standard","Large"})do
  local fit=Net.Fit(species,size);ck(fit and Net.VerifiedScale(fit),"12 legal canonical visual dimensions")
  for i=1,59 do
   local pose,scales=Rig.SampleAdaptive(d,54+(i-1)*.5,fit)
   local ref,refs=Rig.SampleAdaptive(d,54+(i-1)*.5,base)
   for name,root in pairs(pose)do
    if not d.ScaleLeaves[name]and name~="CaptureNetLid_L" and name~="CaptureNetStow"then ck(nearcf(root,ref[name],.0001),"rigid pose never changes: "..name)end
   end
   for name in pairs(d.ScaleLeaves)do
    local a=scales[name];ck(a.X>=.289 and a.Z>=.239)
    if i<=23 or i>=39 then ck(near(a,d.Nodes[name].PoseScales.Idle,.0001),"outside expansion intervals compact")end
    if i==27 or i==33 then
     local target=if d.Nodes[name].Parent=="CaptureNetFold_L"then fit else Vector3.new(fit.X,fit.Y,math.min(1,fit.Z))
     ck(near(a,target,.0001),"actual handoff/captured capacity size")
    end
   end
   if i==27 then
    local roots=Rig.Compose(d,pose);ck(near(roots.CaptureClawContact.Position,roots.CaptureNetContact.Position,.0002),"real handoff meets actual net contact")
    ck(math.abs((roots.CaptureNetStow.Position-roots.CaptureNetContact.Position).Magnitude-Net.Shift(fit))<.0002,"real stow offset fits specimen")
   end
  end
 end
end
for _,species in ipairs({"NEEDLEFIN","GLOWGILL","MIREMAW","missing"})do ck(not Net.Fit(species,"Large"),"invalid/boss no adaptive size")end
ck(not Net.VerifiedScale(Vector3.new(2,2,7)) and not Net.Fit("PEBBLEFIN","Huge"),"arbitrary client-like size denied")
local folder=Instance.new("Folder");folder.Name="V12Submarines"
local reg=Instance.new("Folder")
local legacy=Instance.new("Model");legacy.Name=id;legacy.Parent=reg
local serial=910000
local function fixture(axes)
 local m=Instance.new("Model");m.Name="GUPPY-01_InternalNet"
 m:SetAttribute("TT_SubAxis",axes)
 m:SetAttribute("TT_SubRigAssetSHA256",sha);m:SetAttribute("TT_SubRigImportVerified",true)
 m:SetAttribute("TT_NativeImportRigSHA256",d.NativeRigSHA256)
 local marker=Instance.new("Part");marker.Name="SubRoot";marker.Transparency=1;marker.CFrame=CFrame.new(7,-6,8)*CFrame.Angles(.2,.3,.1);marker.Parent=m
 local rot=if axes=="AuthorPosX"then CFrame.Angles(0,-math.pi*.5,0)else CFrame.new()
 local j=0
 for name,x in pairs(d.Meshes)do
  j+=1;serial+=1
  local part=Instance.new("MeshPart");part.Name=name;local raw=v(x.Bounds.size);local size=mul(raw,x.IdleScale)
  local permute=d.ScaleLeaves[name]or j%3==0
  local orientation=if permute then CFrame.Angles(0,math.pi*.5,0)else CFrame.new()
  if permute then raw=Vector3.new(raw.Z,raw.Y,raw.X);size=Vector3.new(size.Z,size.Y,size.X)end
  part.Size=Vector3.new(math.max(.001,size.X),math.max(.001,size.Y),math.max(.001,size.Z))
  -- The actual native importer may bake raw or compact folded artist scale
  -- into content (with uniform unit conversion). Both exact cases tested.
  part.MeshSize=(if j%2==0 then raw else size)*1.7
  part.MeshId="rbxassetid://"..tostring(serial)
  part:SetAttribute("TT_SubRigNativeMeshId",tostring(serial))
  part.CFrame=marker.CFrame*rot*x.IdleRoot*CFrame.new(mul(v(x.Bounds.center),x.IdleScale))*orientation
  part.CanCollide=false;part.CanTouch=false;part.CanQuery=false;part.Massless=true;part.Parent=m
 end
 return m,marker
end
ck(Rig.SelectTemplate(reg,id)==legacy)
local source,marker=fixture("AuthorPosX");source.Parent=reg
ck(Rig.ValidateTemplate(source,id),"genuine full artist near names/axes/compact sizes")
ck(Rig.SelectTemplate(reg,id)==source,"only exact verified optional native variant selected")
source:SetAttribute("TT_SubRigImportVerified",false);ck(Rig.SelectTemplate(reg,id)==legacy)
source:SetAttribute("TT_SubRigImportVerified",true)
source:SetAttribute("TT_SubRigAssetSHA256",string.rep("0",64));ck(Rig.SelectTemplate(reg,id)==legacy)
source:SetAttribute("TT_SubRigAssetSHA256",sha)
local name=next(d.ScaleLeaves);local mesh=source:FindFirstChild(name);local original=mesh.CFrame
local static
for k in pairs(d.Meshes)do if not d.ScaleLeaves[k]and not d.Nodes[k]then static=source:FindFirstChild(k);break end end
if not static then for k in pairs(d.Meshes)do if not d.ScaleLeaves[k]and not d.Nodes[k].Leaf then static=source:FindFirstChild(k);break end end end
ck(static~=nil,"witness static hull leaf separately from flexible net")
local function deny(label)
 ck(not Rig.ValidateTemplate(source,id)and Rig.SelectTemplate(reg,id)==legacy,label)
end
source:SetAttribute("TT_NativeImportRigSHA256",nil);deny("missing exact independent rig digest")
source:SetAttribute("TT_NativeImportRigSHA256",string.rep("7",64));deny("wrong rig digest")
source:SetAttribute("TT_NativeImportRigSHA256",d.NativeRigSHA256)
for _,part in ipairs({mesh,static})do
 local witness=part:GetAttribute("TT_SubRigNativeMeshId");local meshId=part.MeshId;local size=part.MeshSize
 part:SetAttribute("TT_SubRigNativeMeshId",nil);deny("missing actual native per-leaf proof "..part.Name)
 part:SetAttribute("TT_SubRigNativeMeshId","rbxassetid://0");deny("invalid numeric native proof")
 part:SetAttribute("TT_SubRigNativeMeshId",witness)
 part.MeshId="rbxassetid://998877";deny("actual mesh asset mismatch")
 part.MeshId="";deny("empty actual mesh identifier");part.MeshId=meshId
 part.MeshSize=Vector3.zero;deny("unloaded actual mesh content")
 part.MeshSize=Vector3.new(40,.0001,.0001);deny("adjustable Part.Size alone cannot forge actual content")
 part.MeshSize=size
 part.HasSkinnedMesh=true;deny("unexpected skin");part.HasSkinnedMesh=false
 local bad=Instance.new("Bone");bad.Parent=part;deny("unexpected native Bone");bad:Destroy()
 local dup=part:Clone();dup.Parent=source;deny("duplicate expected mesh leaf");dup:Destroy()
 ck(Rig.ValidateTemplate(source,id),"restored correct leaf witness")
end
for _,class in ipairs({"Script","LocalScript","ModuleScript","Motor6D","WeldConstraint","HingeConstraint","AnimationController","Humanoid","Animator","ProximityPrompt","SpecialMesh"})do
 local bad=Instance.new(class);bad.Parent=source;deny("unexpected exact rig object "..class);bad:Destroy()
end
local a=Instance.new("Attachment");a.Name="CaptureNetStow";a.Parent=marker
local a2=a:Clone();a2.Parent=marker;deny("duplicate authored marker");a2:Destroy()
a.Name="FakeNativeMarker";deny("unexpected marker");a:Destroy()
local twin=source:Clone();twin.Parent=reg;ck(Rig.SelectTemplate(reg,id)==legacy,"duplicate exact optional template rejected");twin:Destroy()
legacy.Parent=nil;twin=source:Clone();twin.Parent=reg;ck(Rig.SelectTemplate(reg,id)==nil,"duplicate with no fallback denied");twin:Destroy();legacy.Parent=reg
local saved=static.CFrame;static.CFrame=saved*CFrame.Angles(.2,.3,.11);deny("wrong static signed axis");static.CFrame=saved
ck(Rig.SelectTemplate(reg,id)==source,"valid optional remains selected after adversarial checks")
mesh.CFrame=original*CFrame.Angles(.30,.2,.15);ck(not Rig.ValidateTemplate(source,id),"arbitrary native anisotropic rotation rejected")
mesh.CFrame=original;local oldSize=mesh.Size;mesh.Size=oldSize*2;ck(not Rig.ValidateTemplate(source,id),"wrong folded native size rejected");mesh.Size=oldSize
local unexpected=Instance.new("MeshPart");unexpected.Name="FakeNet";unexpected.Parent=source;ck(Rig.SelectTemplate(reg,id)==legacy);unexpected:Destroy()
mesh.Parent=nil;ck(Rig.SelectTemplate(reg,id)==legacy);mesh.Parent=source
local duplicate=marker:Clone();duplicate.Parent=source;ck(not Rig.ValidateTemplate(source,id),"ambiguous native root marker denied");duplicate:Destroy()
local second=fixture("RuntimeNegZ");ck(Rig.ValidateTemplate(second,id),"native runtime axis exact accepted");second:Destroy()
local model=Instance.new("Model");model:SetAttribute("TT_V12FrameId",id);model:SetAttribute("TT_V12OwnerUserId",11);model:SetAttribute("TT_V12VehicleId","fixture");model:SetAttribute("TT_V12Generation",1)
local root=Instance.new("Part");root.Name="SubRoot";root.CFrame=CFrame.new(22,-30,7)*CFrame.Angles(.1,.2,.3);root.Size=Vector3.new(6.5,6,12);root.Parent=model;model.Parent=folder
local rootPose,rootSize=root.CFrame,root.Size
local delta=Adapter.authorTransform(root.CFrame,marker.CFrame,"AuthorPosX")
for _,p in ipairs(source:GetDescendants())do if p:IsA("BasePart")then p.CFrame=delta*p.CFrame end end
source.Name="AuthoredVisual";source.Parent=model
ck(Rig.Bind(root,source,id),"native named exact passive art rig bound")
ck(model:GetAttribute("TT_V12RigAssetRevision")==sha)
local now=6000;local world={}
function world:FindFirstChild(k)return if k=="V12Submarines"then folder else nil end
function world:GetServerTimeNow()return now end
local run={PreSimulation={Connect=function()return{Disconnect=function()end}end}}
local client=Client.new(world,run)
local t="trip-1";local fish=Creature.New({Id="fish",Seed=123,SpeciesId="ANCHORJAW",ZoneId="Rootmaze",SizeClass="Large",Center=Vector3.new(0,-30,0),HalfExtents=Vector3.new(10,10,10)},now)
local ending
local function state(phase,target,at,trip)
 local snap={Phase=phase,FrameId=id,ExpeditionId=trip or t,PhaseStartedAt=at or now,PhaseEndsAt=ending or now+.4,Target=target,LocalAim=Vector3.new(0,-1.25,-10.75)}
 Rig.SetServerState(model,snap,now)
 return snap
end
local function step(dt)now+=dt;client:Update(dt)end
ck(Creature.Claim(fish,"receipt-not-shared",11,now,now+10,"Stabilizing","fixture",t,id))
state("CHALLENGE",Creature.Snapshot(fish));ck(model:GetAttribute("TT_V12VisualNetScale")==nil)
step(.21);local x=client.Models[model];ck(x~=nil,"native-shaped optional art binds")
for k,b in pairs(x.Entries)do
 ck(b.Native and b.Native.Part==b.Motor.Part1 and Rig.NativeStylizedMeshId(b.Native.Part)==b.Native.NativeId,"all actual moving leaves carry independent proof")
 if b.Adaptive then ck(near(b.Adaptive.Part.Size,b.Adaptive.OriginalSize),"net compact before skill win")end
end
local at=now;ending=at+Capture.Device(id).Retrieve
ck(Creature.BeginRetrieve(fish,"receipt-not-shared",11,at,ending,"fixture",t,id))
local trueTarget=Creature.Snapshot(fish);local bad=table.clone(trueTarget);bad.ClaimExpeditionId="old"
state("RETRIEVING",bad,at);ck(model:GetAttribute("TT_V12VisualNetScale")==nil)
bad=table.clone(trueTarget);bad.Length=90;state("RETRIEVING",bad,at);ck(model:GetAttribute("TT_V12VisualNetScale")==nil)
bad=table.clone(trueTarget);bad.ClaimOwner=12;state("RETRIEVING",bad,at);ck(model:GetAttribute("TT_V12VisualNetScale")==nil)
state("RETRIEVING",trueTarget,at)
ck(near(model:GetAttribute("TT_V12VisualNetScale"),Net.Fit("ANCHORJAW","Large")),"actual claim publishes only canonical bounded fit")
local rev=model:GetAttribute("TT_V12VisualRevision");state("RETRIEVING",trueTarget,at);ck(model:GetAttribute("TT_V12VisualRevision")==rev,"same accepted capture doesn't restart")
now=at+.52*(ending-at);client:Update(.02)
x=client.Models[model];ck(x.Fit and math.abs(x.Progress-.52)<.00001,"late/normal observer uses exact accepted elapsed claim")
local markers=client:GetCaptureMarkers(root,"fixture",11);ck(markers and markers.DualNet and markers.InternalAdaptive and markers.ExpeditionId==t,"truthful actual marker state")
source:SetAttribute("TT_NativeImportRigSHA256",nil);ck(not client:GetCaptureMarkers(root,"fixture",11),"replica without exact rig digest never exposes transfer")
source:SetAttribute("TT_NativeImportRigSHA256",d.NativeRigSHA256)
local proof=mesh:GetAttribute("TT_SubRigNativeMeshId");mesh:SetAttribute("TT_SubRigNativeMeshId",nil)
ck(not client:GetCaptureMarkers(root,"fixture",11),"stale actual moving leaf witness never exposes transfer")
mesh:SetAttribute("TT_SubRigNativeMeshId",proof)
ck(client:GetCaptureMarkers(root,"fixture",11).DualNet,"restored same exact current native marker")
model:SetAttribute("TT_V12VisualNetTrip","stale")
ck(client:GetCaptureMarkers(root,"fixture",11)==nil,"partially replicated stale trip never exposes true prior net")
model:SetAttribute("TT_V12VisualNetTrip",t)
local roots=Rig.Compose(d,x.VisualLocals)
for name,b in pairs(x.Entries)do
 if b.Adaptive then
  local wanted,sz=Rig.AdaptiveLeafPose(b.Adaptive,roots[name],x.Scales[name])
  ck(near(b.Adaptive.Part.Size,sz,.0002),"actual exact native anisotropic dimension permutation")
  ck(nearcf(b.Rest*b.Motor.Transform,wanted,.0002),"actual native recentered mesh offset scales with artist leaf")
 end
end
ck(nearcf(root.CFrame,rootPose) and root.Size==rootSize,"never changes authoritative carrier geometry")
local w=Vfx.TransferWindow(trueTarget,now);local p=Vfx.TransferPose(trueTarget,w,markers,false);ck(p and p.Mode=="DualNet" and p.Alpha<.01,"accepted handoff provisional, not premature fade")
local wrong=table.clone(markers);wrong.ExpeditionId="other";ck(Vfx.TransferPose(trueTarget,w,wrong,false).Mode=="NoMarker","stale net marker never transfers")
now=at+.69*(ending-at);client:Update(.02)
markers=client:GetCaptureMarkers(root,"fixture",11);p=Vfx.TransferPose(trueTarget,Vfx.TransferWindow(trueTarget,now),markers,false);ck(p.Alpha>.999,"fish already hidden INSIDE genuine captured bag before folds enter hull")
state("IDLE",nil,now);client:Update(.02)
for k,b in pairs(x.Entries)do if b.Adaptive then ck(near(b.Adaptive.Part.Size,b.Adaptive.OriginalSize),"canceled claim immediately restores inside compact state")end end
ck(not model:GetAttribute("TT_V12VisualNetScale") and not client:GetCaptureMarkers(root,"fixture",11).DualNet)
client:Destroy()
for _,b in pairs(x.Entries)do if b.Adaptive then ck(near(b.Adaptive.Part.Size,b.Adaptive.OriginalSize),"teardown preserves compact native leaf size")end end
-- Late observer sees real accepted elapsed handoff, not a fresh deployment.
Creature.ClearClaim(fish)
at=now;ending=at+Capture.Device(id).Retrieve
ck(Creature.Claim(fish,"new-receipt-not-shared",11,now,now+10,"Stabilizing","fixture",t,id))
ck(Creature.BeginRetrieve(fish,"new-receipt-not-shared",11,at,ending,"fixture",t,id))
state("RETRIEVING",Creature.Snapshot(fish),at)
local late=Client.new(world,run);now=at+.53*(ending-at);late:Update(.21)
local lx=late.Models[model]
ck(lx and lx.Fit and math.abs(lx.Progress-.53)<.00001,"late observer directly reconstructs actual authored handoff")
local moved=0
for _,b in pairs(lx.Entries)do if b.Adaptive and not near(b.Adaptive.Part.Size,b.Adaptive.OriginalSize,.001)then moved+=1 end end
ck(moved==8,"all actual flexible leaves stretch only during valid winning handoff")
late:Destroy()
for _,b in pairs(lx.Entries)do if b.Adaptive then ck(near(b.Adaptive.Part.Size,b.Adaptive.OriginalSize),"active expanded teardown restores compact native leaf size")end end
ck(root.Size==rootSize and nearcf(root.CFrame,rootPose),"late and teardown never change actual authority body")
-- Streamed incomplete static leaf must also block binding, not merely
-- the deforming net. The old legacy model and physical root untouched.
local missing=static:GetAttribute("TT_SubRigNativeMeshId");static:SetAttribute("TT_SubRigNativeMeshId",nil)
local partial=Client.new(world,run);partial:Update(.21);ck(not partial.Models[model],"missing static witness prevents client readiness")
static:SetAttribute("TT_SubRigNativeMeshId",missing);partial:Update(.21);ck(partial.Models[model]~=nil)
static.Parent=nil;partial:Update(.21);ck(not partial.Models[model],"static stream-out invalidates actual native client binding")
static.Parent=source;partial:Update(.21);ck(partial.Models[model]~=nil,"exact restored library content rebinds")
local bx=partial.Models[model].Entries[name].Adaptive;ck(not near(mesh.Size,bx.OriginalSize,.001),"currently actual expanded net")
local savedWitness=mesh:GetAttribute("TT_SubRigNativeMeshId")
mesh:SetAttribute("TT_SubRigNativeMeshId",nil);partial:Update(.21)
ck(not partial.Models[model] and near(mesh.Size,bx.OriginalSize,.001),"proof loss invalidates binding and restores same compact clone")
mesh:SetAttribute("TT_SubRigNativeMeshId",savedWitness);partial:Update(.21)
ck(partial.Models[model]~=nil,"restored exact moving witness can rebind")
partial:Destroy();ck(root.Size==rootSize and nearcf(root.CFrame,rootPose))
print("V12 actual adaptive internal net",n,"checks; 59 half-frames, 12 genuine ordinary fits, actual claim/axis/import/Motor6D/presentation fixture; no native upload")
