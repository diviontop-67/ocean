-- Actual final artist near manifests, native-shaped Roblox Instance fixtures,
-- real runtime selector/binder/client/aim/marker and old/adaptive fallbacks.
-- Synthetic numeric MeshIds are isolated fixture values only, never native.
local rb=require("@lune/roblox");local fs=require("@lune/fs");local serde=require("@lune/serde")
CFrame,Vector3,Instance=rb.CFrame,rb.Vector3,rb.Instance
local Rig=require("../src/submarine/SubmarineVisualRig")
local Client=require("../src/submarine/SubmarineRigClient")
local Aim=require("../src/submarine/SubmarineAimPresentation")
local Adapter=require("../src/submarine/SubmarineWorldAdapter")
local Capture=require("../src/subcapture/CaptureRules")
local Hangar=require("../src/submarine/SubmarineHangarPreview")
local Manifest=require("../src/submarine/SubmarineStylizedRigManifest")
local Adaptive=require("../src/submarine/SubmarineAdaptiveRigManifest")
local n=0;local function ck(v,m)n+=1;assert(v,m or "check "..n)end
local function v(a)return Vector3.new(table.unpack(a))end
local function cf(a)return CFrame.new(table.unpack(a))end
local function eq(a,b,e)return (a-b).Magnitude<(e or .0002)end
local function poseEq(a,b,e)return eq(a.Position,b.Position,e)and eq(a.RightVector,b.RightVector,e)and eq(a.UpVector,b.UpVector,e)end
local function clamp(u)return Vector3.new(math.max(.001,u.X),math.max(.001,u.Y),math.max(.001,u.Z))end
local function read(id)
 local x=id:gsub("-","_")
 return serde.decode("json",fs.readFile("art/ocean_checkpoint_02/proof/submarines/"..x.."/"..x.."_rig.json"))
end
local frames={"MANTA-02","TORTOISE-03","KRAKEN-04"}
local expectedCount={["MANTA-02"]=106,["TORTOISE-03"]=143,["KRAKEN-04"]=127}
local allMoving=0;local artRows=0
local reg=Instance.new("Folder");reg.Name="Templates"
local idCounter=100000
local function fixture(d,axis,style)
 local source=Instance.new("Model");source.Name=if style then d.TemplateName else d.FrameId
 source:SetAttribute("TT_SubAxis",axis)
 if style then
  source:SetAttribute("TT_SubRigAssetSHA256",d.AssetSHA256);source:SetAttribute("TT_SubRigImportVerified",true)
  source:SetAttribute("TT_NativeImportRigSHA256",d.NativeRigSHA256)
 end
 local marker=Instance.new("Part");marker.Name="SubRoot";marker.Transparency=1;marker.CFrame=CFrame.new(8,3,-12)*CFrame.Angles(.07,.28,-.16)
 marker.Parent=source
 local raw=if axis=="AuthorPosX"then CFrame.Angles(0,-math.pi*.5,0)else CFrame.new()
 local j=0
 for name,x in pairs(d.Meshes)do
  j+=1;idCounter+=1
  local p=Instance.new("MeshPart");p.Name=name
  local size=v(x.Bounds.size)
  local origin=if j%2==0 then v(x.Bounds.center)else Vector3.zero
  local rot=if j%3==0 then CFrame.Angles(0,math.pi*.5,0)else CFrame.new()
  if j%3==0 then size=Vector3.new(size.Z,size.Y,size.X)end
  p.Size=clamp(size);p.MeshSize=size
  p.CFrame=marker.CFrame*raw*x.IdleRoot*CFrame.new(origin)*rot
  p.CanCollide=false;p.CanQuery=false;p.CanTouch=false;p.Massless=true;p.Parent=source
  p.MeshId="rbxassetid://"..tostring(idCounter) -- fixture-only offline
  if style then p:SetAttribute("TT_SubRigNativeMeshId",tostring(idCounter))end
 end
 return source,marker
end
local nativeFolder=Instance.new("Folder");nativeFolder.Name="V12Submarines"
local now=1800000
local world={};function world:FindFirstChild(k)return if k=="V12Submarines"then nativeFolder else nil end;function world:GetServerTimeNow()return now end
local run={PreSimulation={Connect=function()return{Disconnect=function()end}end}}
local client=Client.new(world,run)
local ctxs={}
for j,id in ipairs(frames)do
 local expected=Manifest[id];local data=Rig.Get(id,expected.AssetSHA256)
 local old=Rig.Get(id);ck(old and not old.VerifiedStylized and not old.AssetSHA256)
 ck(data and data.VerifiedStylized and not data.InternalAdaptive and not data.DualNet and data.AssetSHA256==expected.AssetSHA256)
 ck(data.NativeRigSHA256==expected.RigSHA256 and data.TemplateName==id.."_Stylized")
 ck(not Rig.Get(id,string.rep("1",64))and not Rig.Get(id,Adaptive.AssetSHA256)and not Rig.Get("GUPPY-01",expected.AssetSHA256))
 local artist=read(id)
 local mc=0
 for name,mesh in pairs(data.Meshes)do
  mc+=1;local node=artist.rigNodes[name];ck(node and node.kind=="MESH" and poseEq(mesh.IdleRoot,cf(node.poses.Idle.rootCFrame),.0001))
  ck(eq(v(mesh.Bounds.size),v(node.meshBoundsLocalRuntime.size),.0001))
 end
 ck(mc==expectedCount[id]);artRows+=mc
 for _,phase in ipairs({"Idle","AimOpen","Closed","Retrieve"})do
  local pose=Rig.Preset(data,phase);local roots=Rig.Compose(data,pose)
  for name,root in pairs(roots)do ck(poseEq(root,cf(artist.rigNodes[name].poses[phase].rootCFrame),.0002),"actual authored root "..id..name..phase)end
 end
 ck((Rig.Compose(data,Rig.Preset(data,"AimOpen")).CaptureContact.Position).Magnitude<=Capture.Device(id).Reach+.01,"actual contact not outside old reach")
 allMoving+=data.LeafCount
 -- Actual exact prior model remains a valid fallback.
 local legacy=fixture(old,"RuntimeNegZ",false);legacy.Parent=reg
 ck(Rig.SelectTemplate(reg,id)==legacy and Rig.ValidateTemplate(legacy,id))
 local axis=if j%2==1 then "AuthorPosX"else "RuntimeNegZ"
 local template,marker=fixture(data,axis,true);template.Parent=reg
 local valid,why=Rig.ValidateTemplate(template,id);ck(valid,"actual full stylized native rest "..tostring(why))
 ck(Rig.SelectTemplate(reg,id)==template and Hangar.SelectTemplate(reg,id)==template,"same approved flight+garage actual model")
 local movingName=data.Leaves[1];local leaf=template:FindFirstChild(movingName);local oldId=leaf:GetAttribute("TT_SubRigNativeMeshId")
 leaf:SetAttribute("TT_SubRigNativeMeshId",nil);ck(Rig.SelectTemplate(reg,id)==legacy,"missing independent actual receipt falls back");leaf:SetAttribute("TT_SubRigNativeMeshId",oldId)
 local seen=leaf.MeshId;leaf.MeshId="rbxassetid://9";ck(Rig.SelectTemplate(reg,id)==legacy,"actual unexpected ID falls back");leaf.MeshId=seen
 local size=leaf.MeshSize;leaf.MeshSize=Vector3.zero;ck(Rig.SelectTemplate(reg,id)==legacy,"unloaded content falls back");leaf.MeshSize=size
 leaf.HasSkinnedMesh=true;ck(Rig.SelectTemplate(reg,id)==legacy);leaf.HasSkinnedMesh=false
 local rest=leaf.CFrame;leaf.CFrame=rest*CFrame.Angles(.23,.31,.17);ck(Rig.SelectTemplate(reg,id)==legacy,"native arbitrary basis rejected");leaf.CFrame=rest
 local orig=leaf.Size;leaf.Size=orig*2;ck(Rig.SelectTemplate(reg,id)==legacy);leaf.Size=orig
 local s=template:GetAttribute("TT_NativeImportRigSHA256");template:SetAttribute("TT_NativeImportRigSHA256",nil);ck(Rig.SelectTemplate(reg,id)==legacy);template:SetAttribute("TT_NativeImportRigSHA256",s)
 local s2=template:GetAttribute("TT_SubRigAssetSHA256");template:SetAttribute("TT_SubRigAssetSHA256",string.rep("0",64));ck(Rig.SelectTemplate(reg,id)==legacy);template:SetAttribute("TT_SubRigAssetSHA256",s2)
 template:SetAttribute("TT_SubRigImportVerified",false);ck(Rig.SelectTemplate(reg,id)==legacy);template:SetAttribute("TT_SubRigImportVerified",true)
 local extra=Instance.new("MeshPart");extra.Name="UnknownFakeVisual";extra.Parent=template;ck(Rig.SelectTemplate(reg,id)==legacy);extra:Destroy()
 local bone=Instance.new("Bone");bone.Parent=leaf;ck(Rig.SelectTemplate(reg,id)==legacy);bone:Destroy()
 local dup=template:Clone();dup.Parent=reg;ck(Rig.SelectTemplate(reg,id)==legacy,"ambiguous native variant fallback");dup:Destroy()
 leaf.Parent=nil;ck(Rig.SelectTemplate(reg,id)==legacy);leaf.Parent=template
 ck(Rig.SelectTemplate(reg,id)==template)
 -- Actual model clone transformation uses the existing verified adapter
 -- author basis, source native rest (not synthetic rig), and actual Bind.
 local model=Instance.new("Model");model:SetAttribute("TT_V12FrameId",id);model:SetAttribute("TT_V12OwnerUserId",200+j);model:SetAttribute("TT_V12VehicleId","verified-"..id)
 model:SetAttribute("TT_V12Generation",1)
 local root=Instance.new("Part");root.Name="SubRoot";root.CFrame=CFrame.new(40*j,-18,5)*CFrame.Angles(.06,.2*j,.1);root.Size=Vector3.new(9,7,16);root.Parent=model;model.PrimaryPart=root;model.Parent=nativeFolder
 local clone=template:Clone();clone.Name="AuthoredVisual";local cm=clone:FindFirstChild("SubRoot")
 local delta=Adapter.authorTransform(root.CFrame,cm.CFrame,axis)
 for _,p in ipairs(clone:GetDescendants())do if p:IsA("BasePart")then p.CFrame=delta*p.CFrame end end
 clone.Parent=model
 local b,moving=Rig.Bind(root,clone,id);ck(b,tostring(moving));ck(model:GetAttribute("TT_V12RigAssetRevision")==data.AssetSHA256)
 ck(model:GetAttribute("TT_V12RigLeafCount")==data.LeafCount)
 local motors=0;for _,m in ipairs(root:GetChildren())do if m:IsA("Motor6D")then ck(moving[m.Part1]and Rig.NativeStylizedMeshId(m.Part1));motors+=1 end end
 ck(motors==data.LeafCount,"exact real moving leaves bound once")
 for name,node in pairs(data.Nodes)do
  if name=="CaptureMount"or name:match("^Hardpoint_[LR]$")or name:match("_SpecimenCenter$")or name:match("_BubbleExit$")or name:match("^Searchlight_")or name:match("^UtilitySocket_")or name=="SonarPivot"or name=="HullStatus"or name=="TetherVisualAnchor"or name=="BossContainmentSocket"then
   local a=root:FindFirstChild(name);ck(a and a:IsA("Attachment")and poseEq(a.CFrame,node.IdleRoot,.0001),"exact actual fitted marker "..name)
  end
 end
 local sizes={}
 for _,p in ipairs(clone:GetDescendants())do if p:IsA("MeshPart")then sizes[p]=p.Size end end
 local device=Capture.Device(id);local target=Vector3.new(1.2,device.NeutralY,-(device.MinForward+device.Reach)*.5);ck(Capture.ValidateAim(id,target))
 ctxs[j]={Id=id,Data=data,Model=model,Root=root,Clone=clone,Owner=200+j,Vehicle="verified-"..id,Trip="trip-"..id,Target=target,Sizes=sizes,Start=root.CFrame,Size=root.Size}
end
ck(allMoving==65 and artRows==376)
local function state(c,phase,mode,duration)
 Rig.SetServerState(c.Model,{Phase=phase,ExpeditionId=c.Trip,PhaseStartedAt=now,PhaseEndsAt=now+(duration or .5),LocalAim=c.Target,BossMode=mode},now)
end
local function advance(dt,steps)for _=1,steps do now+=dt;client:Update(dt)end end
local function verify(c)
 local x=client.Models[c.Model];ck(x and x.Data.AssetSHA256==c.Data.AssetSHA256)
 local locals=x.VisualLocals
 if locals.SonarPivot then locals=table.clone(locals);locals.SonarPivot=x.Data.Nodes.SonarPivot.Poses.Idle*CFrame.Angles(0,x.SonarAngle or 0,0)end
 local roots=Rig.Compose(x.Data,locals)
 for name,e in pairs(x.Entries)do
  ck(e.Stylized and e.Stylized.Part==e.Motor.Part1)
  ck(poseEq(e.Rest*e.Motor.Transform,roots[name]*e.Offset,.0003),"exact current composed actual moving leaf")
 end
 for p,size in pairs(c.Sizes)do ck(p.Size==size,"rigid visual never changes any native leaf dimensions")end
 ck(c.Root.Size==c.Size and poseEq(c.Root.CFrame,c.Start),"carrier collision/body never changes")
 local m=client:GetCaptureMarkers(c.Root,c.Vehicle,c.Owner)
 ck(m and not m.DualNet and not m.InternalAdaptive and not m.NetContact and poseEq(m.CaptureContact,c.Root.CFrame*roots.CaptureContact,.0002),"actual nonadaptive marker retained")
 return x
end
for _,c in ipairs(ctxs)do state(c,"IDLE")end
advance(.21,1)
for _,phase in ipairs({"AIM","DEPLOY","CHALLENGE","RETRIEVING","RESULT","MISSED","IDLE"})do
 for _,c in ipairs(ctxs)do state(c,phase,nil,if phase=="RETRIEVING"then Capture.Device(c.Id).Retrieve else .5)end
 for _=1,20 do advance(1/30,1);for _,c in ipairs(ctxs)do verify(c)end end
end
local kraken=ctxs[3];state(kraken,"TETHER","Tether",.7);advance(.12,5);verify(kraken)
for _,c in ipairs(ctxs)do state(c,"IDLE");end;advance(.21,3)
for _,c in ipairs(ctxs)do
 local actor={OwnerUserId=c.Owner,VehicleId=c.Vehicle,Generation=1,FrameId=c.Id,ExpeditionId=c.Trip,Phase="Flight"}
 ck(client:AcceptSonar(c.Root,actor,now),"genuine exact accepted scan on actual stylized sonar marker")
 c.Actor=actor
end
advance(.25,1)
for _,c in ipairs(ctxs)do local x=verify(c);ck(x.SonarAngle>.01,"actual authored sonar rotates after accepted scan")end
local test=ctxs[1];local x=verify(test);local entry=x.Entries[x.Data.Leaves[1]];local leaf=entry.Motor.Part1
ck(client:GetCaptureMarkers(test.Root,"foreign",test.Owner)==nil)
local old=leaf:GetAttribute("TT_SubRigNativeMeshId");leaf:SetAttribute("TT_SubRigNativeMeshId","99")
ck(client:GetCaptureMarkers(test.Root,test.Vehicle,test.Owner)==nil,"stale per-leaf ID cannot expose marker")
advance(.21,1);ck(client.Models[test.Model]==nil,"changed actual native leaf identity drops visual binding")
leaf:SetAttribute("TT_SubRigNativeMeshId",old);advance(.21,1);verify(test)
local visual=test.Clone;local static
for name,p in pairs(client.Models[test.Model].NativeLeaves)do if not test.Data.Nodes[name]or not test.Data.Nodes[name].Leaf then static=p;break end end
ck(static~=nil);static.Parent=nil
advance(.21,1);ck(client.Models[test.Model]==nil,"stream partial approved hull refuses marker binding")
static.Parent=visual;advance(.21,1);verify(test)
local active=test.Model:GetAttribute("TT_V12RigAssetRevision");test.Model:SetAttribute("TT_V12RigAssetRevision",string.rep("2",64))
ck(client:GetCaptureMarkers(test.Root,test.Vehicle,test.Owner)==nil)
ck(not client:AcceptSonar(test.Root,test.Actor,now),"stale optional source revision cannot animate sonar")
advance(.21,1);ck(client.Models[test.Model]==nil)
 test.Model:SetAttribute("TT_V12RigAssetRevision",active);advance(.21,1);verify(test)
-- Actual late observer must bind known artist rig at accepted elapsed state
-- using original nonadaptive phase behavior. No forged durable state.
client:Destroy()
for _,c in ipairs(ctxs)do state(c,"RETRIEVING",nil,Capture.Device(c.Id).Retrieve)end
local late=Client.new(world,run);now+=.32;late:Update(.21)
for _,c in ipairs(ctxs)do
 local l=late.Models[c.Model];ck(l and math.abs(l.Progress-.32/Capture.Device(c.Id).Retrieve)<.0001 and l.Phase=="RETRIEVING"and l.Data.VerifiedStylized,"late exact actual existing per-frame retrieval clock")
 ck(late:GetCaptureMarkers(c.Root,c.Vehicle,c.Owner).DualNet==false)
end
late:Destroy()
for _,c in ipairs(ctxs)do for p,size in pairs(c.Sizes)do ck(p.Size==size)end end
print("V12 verified stylized rigid fleet",n,"checks; 3 exact near models, 376 source mesh leaves/65 moving, legacy fallback and unchanged GUPPY")
