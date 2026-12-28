-- Pure presentation only. These transient Lune numeric reference strings
-- model a native import receipt; NOT real IDs, Studio evidence or grants.
local rb=require('@lune/roblox');CFrame,Vector3,Instance=rb.CFrame,rb.Vector3,rb.Instance
local Rig=require('../src/submarine/SubmarineModuleRig')
local Manifest=require('../src/submarine/SubmarineStylizedModuleManifest')
local Cosmetic=require('../src/submarine/SubmarineCosmeticGear')
local Preview=require('../src/submarine/SubmarineHangarPreview')
local Fleet=require('../src/submarine/SubmarineVisualRig')
local checks,index=0,0
local function ck(b,m)checks+=1;assert(b,m or tostring(checks))end
local function v(a)return Vector3.new(table.unpack(a))end
local function approx(a,b)return (a.Position-b.Position).Magnitude<.00015 and (a.XVector-b.XVector).Magnitude<.00015 and (a.YVector-b.YVector).Magnitude<.00015 end
local keys={'BubbleRepeater','SonicDisruptor','TetherHarpoon','ArcLance'}
local folders=Instance.new('Folder');folders.Name='Modules'
local near,old,receipts,author={},{},{},{}
local function template(id,axis,new,markersAsAttachments)
 local row=Manifest.Items[id];local d=Rig.Get(id,if new then row.AssetSHA256 else nil)
 local model=Instance.new('Model');model.Name=if new then row.TemplateName else id;model:SetAttribute('TT_SubAxis',axis)
 local root=Instance.new('Part');root.Name='ModuleRoot';root.CFrame=CFrame.new(2,8,-9)*CFrame.Angles(.13,.55,-.2);root.Transparency=1;root.CanCollide=false;root.CanTouch=false;root.CanQuery=false;root.Parent=model
 local basis=if axis=='AuthorPosX'then CFrame.Angles(0,-math.pi*.5,0)else CFrame.new()
 local receipt={Schema='TempestTideNativeModuleImportReceiptV1',ItemId=id,Variant='StylizedNear',AssetSHA256=row.AssetSHA256,RigSHA256=row.RigSHA256,SourceFileSHA256Checked=true,NativeAppearanceReviewed=true,SourceImportRecord='ISOLATED OFFLINE SHAPED TEST ONLY',MeshIds={}}
 if new then
  for n,c in pairs(d.Markers)do if n~='ModuleRoot'then
   local p=Instance.new(if markersAsAttachments then 'Attachment'else 'Part');p.Name=n
   if markersAsAttachments then p.CFrame=basis*c;p.Parent=root else p.CFrame=root.CFrame*basis*c;p.Transparency=1;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.Parent=model end
  end end
 end
 local num=0
 for n,m in pairs(d.Meshes)do
  num+=1;index+=1
  local p=Instance.new('MeshPart');p.Name=n;p.Size=v(m.Bounds.size)
  local center=if num%2==0 then v(m.Bounds.center)else Vector3.zero
  local rotate=CFrame.new()
  if new and num%3==0 then rotate=CFrame.Angles(0,math.pi*.5,0);p.Size=Vector3.new(p.Size.Z,p.Size.Y,p.Size.X)end
  p.CFrame=root.CFrame*basis*m.IdleRoot*CFrame.new(center)*rotate
  if new then
   p.MeshSize=p.Size;p.MeshId='rbxassetid://'..tostring(8000000+index);p.HasSkinnedMesh=false;p.TextureID='';p.DoubleSided=true
   p.Transparency=if m.AlphaMode=='BLEND'then .62 else 0;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false
   receipt.MeshIds[n]=tostring(8000000+index)
  end
  p.Parent=model
 end
 return model,receipt
end
local function stamp(m,r)
 m:SetAttribute('TT_ModuleArtVariant',r.Variant);m:SetAttribute('TT_ModuleArtAssetSHA256',r.AssetSHA256);m:SetAttribute('TT_ModuleArtRigSHA256',r.RigSHA256);m:SetAttribute('TT_ModuleArtSourceImportRecord',r.SourceImportRecord);m:SetAttribute('TT_ModuleArtImportVerified',true)
 for n,i in pairs(r.MeshIds)do m:FindFirstChild(n,true):SetAttribute('TT_ModuleArtNativeMeshId',i)end
end
local function verify(m,id,r,axis)
 local ok,why=Rig.VerifyNativeCandidate(m,id,r,axis);ck(ok,tostring(why));ck(why.NativeBinaryDigestVerified==false and why.OperatorProvenanceOnly==true);ck(m:GetAttribute('TT_ModuleArtImportVerified')==nil,'read-only verification');return why
end
for i,id in ipairs(keys)do
 local row=Manifest.Items[id];ck(Rig.Get(id,'invalid')==nil and Rig.Get(id,row.AssetSHA256).Source==row.Source)
 local legacy=template(id,'RuntimeNegZ',false,false);legacy.Parent=folders;old[id]=legacy
 for _,axis in ipairs({'AuthorPosX','RuntimeNegZ'})do
  local model,r=template(id,axis,true,axis=='AuthorPosX');model.Parent=folders
  ck(Rig.SelectTemplate(folders,id)==legacy,'unstamped candidate falls back');local e=verify(model,id,r,axis)
  ck(e.MeshCount==row.MeshCount and e.MarkerCount==row.MarkerCount)
  local bad=table.clone(r);bad.AssetSHA256=string.rep('0',64);ck(not Rig.VerifyNativeCandidate(model,id,bad,axis))
  bad=table.clone(r);bad.MeshIds=table.clone(r.MeshIds);bad.MeshIds.Unknown='1';ck(not Rig.VerifyNativeCandidate(model,id,bad,axis))
  bad=table.clone(r);bad.Variant='StylizedLOD1';ck(not Rig.VerifyNativeCandidate(model,id,bad,axis),'only exact near variant admitted')
  stamp(model,r);local found,rev=Rig.SelectTemplate(folders,id);ck(found==model and rev==row.AssetSHA256,'exact new variant selected')
  ck(Rig.SelectTemplate(folders,id,true)==legacy,'explicit legacy retry unchanged')
  local leafName=next(row.Meshes);local leaf=model:FindFirstChild(leafName,true)
  local function no(m)
   ck(Rig.SelectTemplate(folders,id)==legacy,m);ck(not Rig.ValidateTemplate(model,id),'wrong variant never accepts as legacy')
  end
  model:SetAttribute('TT_ModuleArtAssetSHA256',string.rep('0',64));no('wrong asset SHA');model:SetAttribute('TT_ModuleArtAssetSHA256',r.AssetSHA256)
  model:SetAttribute('TT_ModuleArtRigSHA256',string.rep('1',64));no('wrong rig digest');model:SetAttribute('TT_ModuleArtRigSHA256',r.RigSHA256)
  model:SetAttribute('TT_ModuleArtSourceImportRecord','');no('missing import record');model:SetAttribute('TT_ModuleArtSourceImportRecord',r.SourceImportRecord)
  local mem=leaf:GetAttribute('TT_ModuleArtNativeMeshId');leaf:SetAttribute('TT_ModuleArtNativeMeshId','999');no('wrong native ID proof');leaf:SetAttribute('TT_ModuleArtNativeMeshId',mem)
  local oldMeshSize=leaf.MeshSize;leaf.MeshSize=Vector3.new(0,0,0);no('unloaded native mesh');leaf.MeshSize=Vector3.new(30,.001,.001);no('native mesh content aspect');leaf.MeshSize=oldMeshSize
  local pose=leaf.CFrame;leaf.CFrame=pose*CFrame.Angles(.23,.15,.12);no('noncanonical signed import axes');leaf.CFrame=pose*CFrame.new(1.3,0,0);no('wrong actual rest');leaf.CFrame=pose
  leaf.CanCollide=true;no('visual art cannot collide');leaf.CanCollide=false
  leaf.HasSkinnedMesh=true;no('unexpected skin');leaf.HasSkinnedMesh=false
  leaf.TextureID='rbxassetid://1';no('unexpected texture map');leaf.TextureID=''
  leaf.DoubleSided=false;no('actual double sided source expected');leaf.DoubleSided=true
  leaf.Archivable=false;no('partial clone impossible');leaf.Archivable=true
  local dup=leaf:Clone();dup.Parent=model;no('duplicate leaf');dup:Destroy()
  local shadow=Instance.new('Folder');shadow.Name='ModuleRoot';shadow.Parent=model;no('container cannot shadow exact marker');shadow:Destroy()
  model.Archivable=false;no('source model must clone intact');model.Archivable=true
  local extra=Instance.new('LocalScript');extra.Parent=model;no('executables not allowed');extra:Destroy()
  local marker=model:FindFirstChild('EffectOrigin',true);local c=marker.CFrame;marker.CFrame=c*CFrame.new(0,0,.5);no('exact marker mismatch');marker.CFrame=c
  local parent=marker.Parent;marker.Parent=nil;no('missing marker');marker.Parent=parent
  local ambiguous=model:Clone();ambiguous.Parent=folders;ck(Rig.SelectTemplate(folders,id)==legacy,'duplicate candidate name fails closed');ambiguous:Destroy()
  ck(Rig.SelectTemplate(folders,id)==model,'repaired candidate selected')
  if axis=='RuntimeNegZ'then near[id]=model;receipts[id]=r else author[id]=model;model.Parent=nil end
 end
end
ck(Cosmetic.ValidateTemplates(folders))
-- Actual native-shaped owner cosmetic adapter, no item/authority mutation.
local carrier=Instance.new('Model');local root=Instance.new('Part');root.Name='SubRoot';root.CFrame=CFrame.new(-2,15,4)*CFrame.Angles(.1,-.2,.31);root.Parent=carrier
local art=Instance.new('Model');art.Name='AuthoredVisual';art.Parent=carrier
for j=1,2 do local name=if j==1 then 'Hardpoint_L'else 'Hardpoint_R';local part=Instance.new('Part');part.Name=name..'_ProtectiveCap';part.Parent=art;local m=Instance.new('Attachment');m.Name=name;m.CFrame=CFrame.new(if j==1 then -2.1 else 2.1,2,0);m.Parent=root end
local gear=Cosmetic.new(folders,function()return 10 end)
for _,axis in ipairs({"RuntimeNegZ","AuthorPosX"})do for i,id in ipairs(keys)do
 local selected=if axis=="RuntimeNegZ"then near[id]else author[id]
 local other=if axis=="RuntimeNegZ"then author[id]else near[id]
 other.Parent=nil;selected.Parent=folders
 local row=Manifest.Items[id];local slot=(i%2)+1;local ownerItem={ItemId='offline_fixture_'..i,WeaponId=id,Level=2}
 local original=root.CFrame;ck(gear:Refresh(root,slot,ownerItem),'verified variant mounted by actual owner path')
 local model=carrier:FindFirstChild('TT_EquippedCosmetic'..slot);ck(model and model:GetAttribute('TT_ModuleRigAssetRevision')==row.AssetSHA256)
 local binding=Rig.ClientBinding(root,model,id);ck(binding and binding.ArtRevision==row.AssetSHA256 and Rig.IsLive(binding));ck(binding.Data==Rig.Get(id,row.AssetSHA256))
 local origin=Rig.FindOrigin(root,model,slot);ck(origin and origin==binding.Origin)
 ck(approx(origin.CFrame,binding.Mount*Rig.Sample(id,0,nil,row.AssetSHA256).EffectOrigin))
 for j=0,35 do
  local ok,roots=Rig.PoseClient(binding,j/35,.75);ck(ok)
  local expected=Rig.Sample(id,j/35,.75,row.AssetSHA256)
  for n,e in pairs(binding.Entries)do
   ck(approx(e.Rest*e.Motor.Transform,binding.Mount*expected[n]*e.Offset),'actual cosmetic Motor6D follows exact pose')
   ck(approx(roots[n],expected[n]))
  end
 end
 Rig.ResetClient(binding);ck(root.CFrame==original and ownerItem.Level==2)
 local prev=model:GetAttribute('TT_ModuleRigAssetRevision');model:SetAttribute('TT_ModuleRigAssetRevision',nil);ck(not Rig.ClientBinding(root,model,id)and not Rig.IsLive(binding)and not Rig.FindOrigin(root,model,slot)and not Rig.ResolveOrigin(binding));model:SetAttribute('TT_ModuleRigAssetRevision',prev)
 ck(gear:Refresh(root,slot,ownerItem)and carrier:FindFirstChild('TT_EquippedCosmetic'..slot)==model,'same accepted item uses same exact clone')
 ck(gear:Refresh(root,slot,nil));ck(not carrier:FindFirstChild('TT_EquippedCosmetic'..slot)and not Rig.IsLive(binding))
 -- Full runtime fallback still mounts original art if a candidate is invalid.
 selected:SetAttribute('TT_ModuleArtImportVerified',false);ck(gear:Refresh(root,slot,ownerItem))
 local legacy=carrier:FindFirstChild('TT_EquippedCosmetic'..slot);ck(legacy and legacy:GetAttribute('TT_ModuleRigAssetRevision')==nil and Rig.ClientBinding(root,legacy,id));ck(gear:Refresh(root,slot,nil))
 selected:SetAttribute('TT_ModuleArtImportVerified',true)
end
end
-- Actual Garage preview consumes same resolver and real historical frame
-- mount geometry, while owner DTO remains immutable and no extra slot exists.
for _,axis in ipairs({'RuntimeNegZ','AuthorPosX'})do
 local frameId='GUPPY-01';local frame=Instance.new('Model');frame:SetAttribute('TT_SubAxis',axis)
 local basis=if axis=='AuthorPosX'then CFrame.Angles(0,-math.pi*.5,0)else CFrame.new()
local f=Fleet.Get(frameId);local sub=Instance.new('Part');sub.Name='SubRoot';sub.CFrame=CFrame.new(7,8,9);sub.Parent=frame
for name,m in pairs(f.Meshes)do local p=Instance.new('MeshPart');p.Name=name;p.Size=v(m.Bounds.size);p.CFrame=sub.CFrame*basis*m.IdleRoot*CFrame.new(v(m.Bounds.center));p.Parent=frame end
local Gear=require('../src/aquarium/GearCatalog');local owner={OwnerUserId=7,Tier=1,FishIndex={},OwnedFrames={[frameId]={Rank=1}},Gear=Gear.New(7)};ck(Gear.Validate(owner,7),'real fixed starter gear')
local dto=Gear.View(owner);local firstId,secondId=dto.Loadouts[frameId].Slot1,dto.Loadouts[frameId].Slot2;ck(firstId~=secondId and dto.Inventory[firstId].WeaponId=='BubbleRepeater'and dto.Inventory[secondId].WeaponId=='BubbleRepeater','actual two distinct fixed starter items')
local handle,reason=Preview.Attach(frame,frameId,dto,function(id)return Rig.SelectTemplate(folders,id)end,1);ck(handle,tostring(reason))
for slot=1,2 do local r=handle.Slots[slot];ck(r.Mounted and r.Model:GetAttribute('TT_ModuleArtAssetSHA256')==Manifest.Items[r.WeaponId].AssetSHA256);for _,p in ipairs(r.Model:GetDescendants())do if p:IsA('BasePart')then ck(p.Anchored and not p.CanCollide and not p.CanTouch and not p.CanQuery,'preview strictly inert')end end end
ck(dto.Loadouts[frameId].Slot1==firstId and dto.Loadouts[frameId].Slot2==secondId and dto.Inventory[firstId].Level==1 and dto.Inventory[secondId].Level==1,'owner unchanged')
handle:Destroy();frame:Destroy()
end
carrier:Destroy();folders:Destroy()
-- Run the actual optional local operator tool against isolated shaped services.
local fs=require('@lune/fs');local luau=require('@lune/luau');local rs=Instance.new('Folder');local ws=Instance.new('Folder')
local function folder(parent,name)local n=Instance.new('Folder');n.Name=name;n.Parent=parent;return n end
local shared=folder(rs,'SubmarineShared');local rigScript=Instance.new('ModuleScript');rigScript.Name='SubmarineModuleRig';rigScript.Parent=shared
local staged=folder(folder(folder(folder(rs,'TempestTide'),'V12'),'Templates'),'Modules')
local legacy=template('BubbleRepeater','RuntimeNegZ',false,false);legacy.Parent=staged
local incoming,receipt=template('BubbleRepeater','AuthorPosX',true,true)
local run={Studio=false,Running=false};function run:IsStudio()return self.Studio end;function run:IsRunning()return self.Running end
local serviceReads=0;local gameStub:any={PlaceId=0,GameId=0};function gameStub:GetService(name)serviceReads+=1;return ({RunService=run,Workspace=ws,ReplicatedStorage=rs})[name]end
local op=luau.load(fs.readFile('tools/native_studio/NativeStylizedEquipmentImportVerifier.luau'),{environment={game=gameStub,require=function(m)ck(m==rigScript);return Rig end}})()
ck(not op.Verify(incoming,receipt,'AuthorPosX'));run.Studio=true;ws:SetAttribute('TT_SubmarineQA',true);run.Running=true
ck(not op.Verify(incoming,receipt,'AuthorPosX'));run.Running=false
-- Actual private tool must refuse every non-0/0 identity, even Studio
-- Edit+QA with a valid source receipt and explicit local confirmation.
local blockedIdentities:any={{98704929584390,0},{0,10791409101},{98704929584390,10791409101},{12345,67890},{'0',0},{0,'0'},{nil,0},{0,nil}}
for _,ids in ipairs(blockedIdentities)do
 gameStub.PlaceId=ids[1];gameStub.GameId=ids[2];local readsBefore=serviceReads
 local valid,why=op.Verify(incoming,receipt,'AuthorPosX');ck(not valid and why=='PrivateUnpublishedQAOnly','non-0/0 verify denied')
 local stagedOk,stageWhy=op.InstallClone(incoming,receipt,'AuthorPosX','INSTALL VERIFIED STYLIZED MODULE PREVIEW');ck(not stagedOk and stageWhy=='PrivateUnpublishedQAOnly','non-0/0 candidate staging denied')
 ck(serviceReads==readsBefore,'linked place guard never inspects game services')
 ck(#staged:GetChildren()==1 and legacy.Parent==staged and incoming:GetAttribute('TT_ModuleArtImportVerified')==nil,'linked place guard changes nothing')
end
gameStub.PlaceId=0;gameStub.GameId=0
ck(op.Verify(incoming,receipt,'AuthorPosX'));ck(not op.InstallClone(incoming,receipt,'AuthorPosX','incorrect'))
local ok,installed=op.InstallClone(incoming,receipt,'AuthorPosX','INSTALL VERIFIED STYLIZED MODULE PREVIEW');ck(ok and installed~=incoming and installed.Parent==staged and installed.Name==Manifest.Items.BubbleRepeater.TemplateName)
ck(incoming:GetAttribute('TT_ModuleArtImportVerified')==nil and legacy.Parent==staged,'original and fallback unchanged')
ck(Rig.SelectTemplate(staged,'BubbleRepeater')==installed and Rig.SelectTemplate(staged,'BubbleRepeater',true)==legacy)
ck(not op.InstallClone(incoming,receipt,'AuthorPosX','INSTALL VERIFIED STYLIZED MODULE PREVIEW'),'existing candidate never replaced');installed:Destroy();ck(Rig.SelectTemplate(staged,'BubbleRepeater')==legacy)
rs:Destroy();ws:Destroy();incoming:Destroy()
print('V1.2 OPTIONAL STYLIZED MODULE ART '..checks..' checks; offline native-shaped receipt + exact legacy fallback, cosmetic-only')
