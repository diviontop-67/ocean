--!nonstrict
-- Cosmetic hierarchy reconstruction directly from artist's verified GLB
-- marker transform manifest. No animation asset ID or gameplay capture.
local manifest=if script and script.Parent then require(script.Parent:WaitForChild("SubmarineRigManifest"))else require("./SubmarineRigManifest")
local adaptiveManifest=if script and script.Parent then require(script.Parent:WaitForChild("SubmarineAdaptiveRigManifest"))else require("./SubmarineAdaptiveRigManifest")
local adaptiveFrames=if script and script.Parent then require(script.Parent:WaitForChild("SubmarineAdaptiveRigFrames"))else require("./SubmarineAdaptiveRigFrames")
local stylizedManifest=if script and script.Parent then require(script.Parent:WaitForChild("SubmarineStylizedRigManifest"))else require("./SubmarineStylizedRigManifest")
local Net=if script and script.Parent then require(script.Parent:WaitForChild("SubmarineAdaptiveNetRules"))else require("./SubmarineAdaptiveNetRules")
local Rig={}
local cache={}
local function finite(x)return type(x)=="number"and x==x and math.abs(x)<1e5 end
local function cf(a)
	if type(a)~="table"or #a~=12 then return nil end
	for _,n in ipairs(a)do if not finite(n)then return nil end end
	return CFrame.new(table.unpack(a))
end
local function vec(a)return Vector3.new(a[1],a[2],a[3])end
local function sortSize(v)local t={v.X,v.Y,v.Z};table.sort(t);return t end
local function markerPose(p)
	if not p then return nil end
	if p:IsA("Attachment")then return p.WorldCFrame end
	return if p:IsA("BasePart")then p.CFrame else nil
end
local function positiveVec(a)
 if type(a)~="table"or #a~=3 then return nil end
 for _,v in ipairs(a)do if not finite(v)or v<=0 or v>100 then return nil end end
 return vec(a)
end
function Rig.Get(id,revision)
 local adaptive=revision~=nil and id=="GUPPY-01"
 local stylized=revision~=nil and id~="GUPPY-01"
 if adaptive and (type(revision)~="string"or #revision~=64
  or adaptiveManifest.Schema~="InternalAdaptiveNetV1"or adaptiveManifest.AssetSHA256~=revision
  or adaptiveManifest.TestFixture==true or adaptiveFrames.AssetSHA256~=revision)then return nil end
 local selected=if stylized then stylizedManifest[id]else nil
 if stylized and (not selected or selected.Schema~="VerifiedStylizedRigidV1"or selected.FrameId~=id
  or type(revision)~="string"or #revision~=64 or selected.AssetSHA256~=revision or selected.TemplateName~=id.."_Stylized")then return nil end
 local key=revision or id
 if cache[key]then return cache[key]end
 local src=if adaptive then adaptiveManifest elseif stylized then selected else manifest[id];if not src then return nil end
	local data={FrameId=id,Nodes={},Order={},Leaves={},Meshes={},LeafCount=src.LeafCount,Source=src.Source}
	for name,node in pairs(src.Meshes or {})do
  data.Meshes[name]={IdleRoot=cf(node.IdleRoot),Bounds=node.Bounds,IdleScale=if adaptive then positiveVec(node.IdleScale)else nil}
  if not data.Meshes[name].IdleRoot or adaptive and not data.Meshes[name].IdleScale then return nil end
 end
	for name,node in pairs(src.Nodes)do
		local converted={Parent=node.Parent,Leaf=node.Leaf==true,Animated=node.Animated==true,Poses={},IdleRoot=cf(node.IdleRoot),Bounds=node.Bounds}
		for pose,a in pairs(node.Poses)do converted.Poses[pose]=cf(a)end
  if adaptive then
   converted.IdleScale=positiveVec(node.IdleScale)
   converted.PoseScales={}
   for pose,a in pairs(node.PoseScales)do converted.PoseScales[pose]=positiveVec(a)end
   if not converted.IdleScale or not converted.PoseScales.Idle then return nil end
   for pose in pairs(src.StateFrames)do
    converted.Poses[pose]=converted.Poses[pose]or converted.Poses.Idle
    converted.PoseScales[pose]=converted.PoseScales[pose]or converted.PoseScales.Idle
   end
  end
		if not converted.IdleRoot or not converted.Poses.Idle or not converted.Poses.AimOpen or not converted.Poses.Closed or not converted.Poses.Retrieve then return nil end
		data.Nodes[name]=converted
	end
	local visited,visiting={},{}
	local function add(name)
		if visited[name]then return true end
		local n=data.Nodes[name];if not n or visiting[name]then return false end
		visiting[name]=true
		if n.Parent and not add(n.Parent)then return false end
		visiting[name]=nil;visited[name]=true;data.Order[#data.Order+1]=name
		if n.Leaf then data.Leaves[#data.Leaves+1]=name end
		return true
	end
	local names={};for n in pairs(data.Nodes)do names[#names+1]=n end;table.sort(names)
	for _,n in ipairs(names)do if not add(n)then return nil end end
	if #data.Leaves~=src.LeafCount then return nil end
	data.DualNet=Rig.HasDualNet(data)
 if stylized then
  if data.DualNet or not data.Nodes.CaptureContact or not data.Nodes.CaptureBase or not data.Nodes.SubRoot
   or type(src.RigSHA256)~="string"or #src.RigSHA256~=64 then return nil end
  local expected={Idle=1,AimOpen=45,Closed=54,Retrieve=83}
  for pose,frame in pairs(expected)do if src.StateFrames[pose]~=frame then return nil end end
  data.VerifiedStylized=true;data.AssetSHA256=revision;data.NativeRigSHA256=src.RigSHA256;data.TemplateName=src.TemplateName
 end
 if adaptive then
  local b=positiveVec(src.BaselineScale)
  local f=adaptiveFrames
  if not data.DualNet or not b or not Net.VerifiedScale(b)
   or type(src.RigSHA256)~="string"or #src.RigSHA256~=64
   or f.Start~=54 or f.End~=83 or f.Step~=.5 or f.Count~=59 then return nil end
  local exact={Idle=1,AimOpen=45,Closed=54,BayOpen=57,NetExit=60,NetSwing=62,NetOutside=65,Handoff=67,NetCaptured=70,NetContract=73,NetReturnSwing=75,NetEntry=76,NetRetract=79,Retrieve=83}
  for pose,frame in pairs(exact)do if src.StateFrames[pose]~=frame then return nil end end
  if not data.Nodes.CaptureNetBayDoor_L or not data.Nodes.CaptureNetFold_L or not data.Nodes.CaptureNetLid_L then return nil end
  local tracks,scales,scaleLeaves={},{},{}
  if #src.ScaleLeaves~=8 then return nil end
  for _,name in ipairs(src.ScaleLeaves)do
   local n=data.Nodes[name]
   if not n or not n.Leaf or scaleLeaves[name]or not f.Scales[name]
    or (n.Parent~="CaptureNetFold_L"and n.Parent~="CaptureNetLid_L")then return nil end
   scaleLeaves[name]=true
  end
  for name,rows in pairs(f.CFrames)do
   if not data.Nodes[name]or #rows~=59 then return nil end
   local arr={};for i,row in ipairs(rows)do arr[i]=cf(row);if not arr[i]then return nil end end;tracks[name]=arr
  end
  for name,rows in pairs(f.Scales)do
   if not scaleLeaves[name]or #rows~=59 then return nil end
   local arr={};for i,row in ipairs(rows)do arr[i]=positiveVec(row);if not arr[i]then return nil end end;scales[name]=arr
  end
  if not tracks.CaptureNetBayDoor_L or not tracks.CaptureNetStow or not tracks.CaptureNetLid_L then return nil end
  data.InternalAdaptive=true;data.AssetSHA256=revision;data.NativeRigSHA256=src.RigSHA256;data.TemplateName="GUPPY-01_InternalNet"
  data.ScaleLeaves=scaleLeaves;data.BaselineScale=b
  data.Frames=tracks;data.ScaleFrames=scales
 end
 cache[key]=data;return data
end
-- Optional future dual-arm presentation capability. The currently verified
-- GUPPY has only one central claw; no actual net exists in its manifest.
-- Enable handoff only when the independently authored final GLB has BOTH
-- moving hierarchies, exact contact/stow markers and complete additional
-- pose sets for every native-bound node. Never construct a placeholder net.
function Rig.HasDualNet(data)
 if not data or data.FrameId~="GUPPY-01"then return false end
 local n=data.Nodes
 if not n.CaptureYaw or not n.CaptureNetPivot_L or not n.CaptureClawContact
  or not n.CaptureNetContact or not n.CaptureNetStow then return false end
 local function below(name,ancestor)
  local node=n[name]
  for _=1,#data.Order do
   if not node or not node.Parent then return false end
   if node.Parent==ancestor then return true end
   node=n[node.Parent]
  end
  return false
 end
 if not below("CaptureClawContact","CaptureYaw")or not below("CaptureNetContact","CaptureNetPivot_L")
  or not below("CaptureNetStow","CaptureNetPivot_L")then return false end
 local claw,net=false,false
 for _,leaf in ipairs(data.Leaves)do
  if below(leaf,"CaptureYaw")then claw=true end
  if below(leaf,"CaptureNetPivot_L")then net=true end
 end
 if not claw or not net then return false end
 for _,name in ipairs(data.Order)do local poses=n[name].Poses;if not poses.Handoff or not poses.NetRetract then return false end end
 return true
end
function Rig.Preset(data,pose)
	local out={}
	for _,n in ipairs(data.Order)do out[n]=data.Nodes[n].Poses[pose]end
	return out
end
function Rig.Blend(data,from,to,alpha)
	alpha=math.clamp(alpha,0,1)
	local out={}
	for _,n in ipairs(data.Order)do out[n]=from[n]:Lerp(to[n],alpha)end
	return out
end
function Rig.Compose(data,locals)
	local roots={}
	for _,n in ipairs(data.Order)do
		local p=data.Nodes[n].Parent
		roots[n]=if p then roots[p]*locals[n]else locals[n]
	end
	return roots
end
function Rig.Smooth(x)
	x=math.clamp(x,0,1);return x*x*(3-2*x)
end
-- Flexible mesh vertices are recorded unscaled in the artist's local
-- basis. Native MeshParts may use a different signed-permutation axis
-- basis and may be recentered. Retain those exact offsets, not sorted
-- dimension ratios (which would stretch the wrong axis).
local function times(a,b)return Vector3.new(a.X*b.X,a.Y*b.Y,a.Z*b.Z)end
local function over(a,b)return Vector3.new(a.X/b.X,a.Y/b.Y,a.Z/b.Z)end
local function axisMap(offset)
 local out,seen={},{}
 for i,v in ipairs({offset.RightVector,offset.UpVector,-offset.LookVector})do
  local raw={math.abs(v.X),math.abs(v.Y),math.abs(v.Z)}
  local a=if raw[1]>=raw[2]and raw[1]>=raw[3]then 1 elseif raw[2]>=raw[3]then 2 else 3
  if raw[a]<.9995 or seen[a]then return nil end
  seen[a]=true;out[i]=a
 end
 return out
end
local function mapped(v,map)local a={v.X,v.Y,v.Z};return Vector3.new(a[map[1]],a[map[2]],a[map[3]])end
function Rig.AdaptiveBinding(data,name,part,rest)
 local n=data.Meshes[name];if not n or not data.ScaleLeaves[name]then return nil end
 local offset=n.IdleRoot:Inverse()*rest;local map=axisMap(offset)
 if not map or not n.IdleScale or not n.Bounds or not n.Bounds.size or not n.Bounds.center then return nil end
 local size=mapped(times(vec(n.Bounds.size),n.IdleScale),map)
 local actual=part.Size;local err=actual-size
 if math.abs(err.X)>math.max(.008,size.X*.07)or math.abs(err.Y)>math.max(.008,size.Y*.07)or math.abs(err.Z)>math.max(.008,size.Z*.07)then return nil end
 local center=times(vec(n.Bounds.center),n.IdleScale)
 if math.min((offset.Position-center).Magnitude,offset.Position.Magnitude)>math.max(.018,size.Magnitude*.025)then return nil end
 return {OriginalSize=actual,Offset=offset,AxisMap=map,IdleScale=n.IdleScale,Part=part}
end
-- New optional variants have an independently verified actual native leaf ID
-- on each MeshPart. A matching artist SHA alone is not proof of native
-- content. Never manufacture IDs or accept skinned substitutes.
local function assetId(value)
 if type(value)~="string"or #value>64 then return nil end
 local id=value:match("^([1-9]%d*)$")or value:match("^rbxassetid://([1-9]%d*)$")
 if not id or #id>20 then return nil end
 return id
end
function Rig.NativeStylizedMeshId(part)
 if not part or not part:IsA("MeshPart")then return nil end
 local ok,actual,skinned,mesh=pcall(function()return part.MeshId,part.HasSkinnedMesh,part.MeshSize end)
 if not ok or skinned~=false or typeof(mesh)~="Vector3"or not finite(mesh.X)or not finite(mesh.Y)or not finite(mesh.Z)
  or math.min(mesh.X,mesh.Y,mesh.Z)<0 or math.max(mesh.X,mesh.Y,mesh.Z)<.00001 then return nil end
 local id=assetId(actual);local recorded=assetId(part:GetAttribute("TT_SubRigNativeMeshId"))
 return if id and recorded==id then id else nil
end
local function validSize(v)return typeof(v)=="Vector3"and finite(v.X)and finite(v.Y)and finite(v.Z)end
function Rig.StylizedBinding(data,name,part,rest)
 if not data.VerifiedStylized or not part or part.Name~=name then return nil end
 local id=Rig.NativeStylizedMeshId(part);local n=data.Meshes[name]
 if not id or not n or not n.Bounds or not n.Bounds.size or not n.Bounds.center then return nil end
 local offset=n.IdleRoot:Inverse()*rest;local map=axisMap(offset)
 if not map then return nil end
 local size=mapped(vec(n.Bounds.size),map);local actual=part.Size
 if not validSize(actual)or math.min(actual.X,actual.Y,actual.Z)<=0 then return nil end
 local err=actual-size
 if math.abs(err.X)>math.max(.008,size.X*.06)or math.abs(err.Y)>math.max(.008,size.Y*.06)or math.abs(err.Z)>math.max(.008,size.Z*.06)then return nil end
 local center=vec(n.Bounds.center)
 if math.min((offset.Position-center).Magnitude,offset.Position.Magnitude)>math.max(.018,size.Magnitude*.025)then return nil end
 -- Actual loaded MeshSize aspect is independent of adjustable Part.Size.
 -- Uniform importer unit conversion is acceptable; a guessed object
 -- resized to the artist bbox with the wrong content does not pass.
 local ok,mesh=pcall(function()return part.MeshSize end)
 if not ok or not validSize(mesh)or math.min(mesh.X,mesh.Y,mesh.Z)<0 then return nil end
 local am=math.max(mesh.X,mesh.Y,mesh.Z);local bm=math.max(size.X,size.Y,size.Z)
 if am<.00001 or bm<.00001 or (mesh/am-size/bm).Magnitude>.06 then return nil end
 return {Part=part,NativeId=id,Offset=offset}
end
-- The adaptive native import has both unscaled artist mesh geometry and
-- the compact authored Idle scale. Studio may bake either into MeshSize;
-- only those two actual proportions (under the proved signed axis map)
-- pass. Part.Size must still fit the compact authored rest dimensions.
function Rig.NativeAdaptiveBinding(data,name,part,rest)
 if not data.InternalAdaptive or not part or part.Name~=name then return nil end
 local id=Rig.NativeStylizedMeshId(part);local n=data.Meshes[name]
 if not id or not n or not n.IdleScale or not n.Bounds or not n.Bounds.size or not n.Bounds.center then return nil end
 local offset=n.IdleRoot:Inverse()*rest;local map=axisMap(offset)
 if not map then return nil end
 local raw=mapped(vec(n.Bounds.size),map)
 local size=mapped(times(vec(n.Bounds.size),n.IdleScale),map)
 local actual=part.Size
 if not validSize(actual)or math.min(actual.X,actual.Y,actual.Z)<=0 then return nil end
 local err=actual-size
 if math.abs(err.X)>math.max(.008,size.X*.06)or math.abs(err.Y)>math.max(.008,size.Y*.06)or math.abs(err.Z)>math.max(.008,size.Z*.06)then return nil end
 local center=times(vec(n.Bounds.center),n.IdleScale)
 if math.min((offset.Position-center).Magnitude,offset.Position.Magnitude)>math.max(.018,size.Magnitude*.025)then return nil end
 local ok,mesh=pcall(function()return part.MeshSize end)
 if not ok or not validSize(mesh)or math.min(mesh.X,mesh.Y,mesh.Z)<0 then return nil end
 local am=math.max(mesh.X,mesh.Y,mesh.Z);local rm=math.max(raw.X,raw.Y,raw.Z);local bm=math.max(size.X,size.Y,size.Z)
 if math.min(am,rm,bm)<.00001 or math.min((mesh/am-raw/rm).Magnitude,(mesh/am-size/bm).Magnitude)>.06 then return nil end
 local binding=if data.ScaleLeaves[name]then Rig.AdaptiveBinding(data,name,part,rest)else {Part=part,Offset=offset}
 if not binding then return nil end
 binding.NativeId=id
 return binding
end
function Rig.AdaptiveLeafPose(binding,root,scale)
 local ratio=over(scale,binding.IdleScale)
 local v=binding.Offset
 local pose=root*CFrame.new(times(v.Position,ratio))*v.Rotation
 return pose,times(binding.OriginalSize,mapped(ratio,binding.AxisMap))
end
-- The actual authored 60Hz deforming bag path. Only the eight approved
-- flexible leaves and their measured hinge/stow offsets vary by specimen
-- size. The rigid mechanisms, aperture, and hull remain unchanged.
function Rig.SampleAdaptive(data,frame,fit)
 if not data.InternalAdaptive or not finite(frame)or not Net.VerifiedScale(fit)then return nil end
 local index=math.clamp((frame-54)*2+1,1,59);local lo=math.floor(index);local hi=math.min(59,lo+1);local a=index-lo
 local locals=Rig.Preset(data,"Idle");local scales={}
 for name,t in pairs(data.Frames)do locals[name]=t[lo]:Lerp(t[hi],a)end
 local sample
 for name,t in pairs(data.ScaleFrames)do
  local v=t[lo]:Lerp(t[hi],a);scales[name]=v
  if data.Nodes[name].Parent=="CaptureNetFold_L"then sample=v end
 end
 if not sample then return nil end
 local compact=Net.Compact;local base=data.BaselineScale
 local u=math.clamp((sample.Z-compact.Z)/(base.Z-compact.Z),0,1)
 local desired=compact:Lerp(fit,u);local oldShift=Net.Shift(base)*u;local shift=Net.Shift(fit)*u
 local dz=desired.Z-sample.Z;local dr=desired.Y-sample.Y;local ds=shift-oldShift
 local function translated(name,delta)local p=locals[name];locals[name]=CFrame.new(p.Position+delta)*p.Rotation end
 for name in pairs(data.ScaleLeaves)do
  local old=scales[name]
  if data.Nodes[name].Parent=="CaptureNetFold_L"then
   scales[name]=Vector3.new(desired.X,desired.Y,desired.Z)
   translated(name,Vector3.new(0,0,.425*dz+ds))
  else scales[name]=Vector3.new(desired.X,desired.Y,old.Z+(math.min(1,fit.Z)-math.min(1,base.Z))*u)end
 end
 translated("CaptureNetLid_L",Vector3.new(0,1.48*.92*dr,-(1.68-.425)*dz+ds))
 translated("CaptureNetStow",Vector3.new(0,0,ds))
 return locals,scales
end
function Rig.VerifiedAdaptiveScale(v)return Net.VerifiedScale(v)end
function Rig.CompactScales(data)
 local scales={};if data.InternalAdaptive then for name in pairs(data.ScaleLeaves)do scales[name]=data.Nodes[name].PoseScales.Idle end end
 return scales
end
-- Verify actual imported dimensions and rest placement. MeshPart origins
-- may be the artist node or actual bounds center; preserve either offset.
function Rig.ValidateTemplate(source,id,rootPose,delta)
	if not source or not source:IsA("Model")then return false,"MissingTemplate"end
 local sha=source:GetAttribute("TT_SubRigAssetSHA256")
 if sha~=nil and source:GetAttribute("TT_SubRigImportVerified")~=true then return false,if id=="GUPPY-01"then "UnverifiedAdaptiveImport"else "UnverifiedStylizedImport"end
 local data=Rig.Get(id,sha);if not data then return false,"MissingRigManifest"end
 if (data.InternalAdaptive or data.VerifiedStylized) and source:GetAttribute("TT_NativeImportRigSHA256")~=data.NativeRigSHA256 then return false,if data.InternalAdaptive then "UnverifiedAdaptiveRigSource"else "UnverifiedStylizedRigSource"end
 if not rootPose or not delta then
		local marker=markerPose(source:FindFirstChild("SubRoot",true));local axis=source:GetAttribute("TT_SubAxis")
		if not marker or(axis~="RuntimeNegZ"and axis~="AuthorPosX")then return false,"MissingRootAxis"end
		rootPose=CFrame.new()
		delta=if axis=="AuthorPosX"then CFrame.Angles(0,math.pi*.5,0)*marker:Inverse()else marker:Inverse()
	end
	local names={}
	for _,p in ipairs(source:GetDescendants())do if p:IsA("BasePart")then
		if names[p.Name]~=nil then names[p.Name]=false else names[p.Name]=p end
	end end
	if data.InternalAdaptive or data.VerifiedStylized then
  local rootCount=0;local nativeMarkers={}
  for _,o in ipairs(source:GetDescendants())do
   if o.Name=="SubRoot"and(o:IsA("BasePart")or o:IsA("Attachment"))then rootCount+=1 end
   if o:IsA("LuaSourceContainer")then return false,"UnexpectedRigScript"end
   if (o:IsA("Bone")or o:IsA("JointInstance")or o:IsA("WeldConstraint")or o:IsA("Constraint")
    or o:IsA("AnimationController")or o:IsA("Humanoid")or o:IsA("Animator"))then return false,if data.InternalAdaptive then "UnexpectedAdaptiveRigObject:"..o.Name else "UnexpectedStylizedRigObject:"..o.Name end
   if o:IsA("MeshPart")then
    if not data.Meshes[o.Name]then return false,"UnexpectedRigMesh:"..o.Name end
    if not Rig.NativeStylizedMeshId(o)then return false,"MissingVerifiedNativeMeshId:"..o.Name end
    if script and o.MeshId==""then return false,"MissingActualMesh:"..o.Name end
   elseif data.VerifiedStylized and o:IsA("Attachment")and not data.Nodes[o.Name]then return false,"UnexpectedStylizedMarker:"..o.Name
   elseif data.InternalAdaptive and o:IsA("Attachment")then
    if not data.Nodes[o.Name] or nativeMarkers[o.Name]then return false,"UnexpectedOrDuplicateAdaptiveMarker:"..o.Name end
    nativeMarkers[o.Name]=true
   elseif o:IsA("BasePart") and (o.Name~="SubRoot"or o.Transparency<1)then return false,"UnexpectedRigPart:"..o.Name
   elseif data.InternalAdaptive and not (o:IsA("BasePart")or o:IsA("Model")or o:IsA("Folder")or o:IsA("SurfaceAppearance"))then return false,"UnexpectedAdaptiveRigObject:"..o.Name end
  end
  if rootCount~=1 then return false,"AmbiguousRigRoot"end
 end
 local matched={}
 for name,n in pairs(data.Meshes)do
		local leaf=names[name]
		if not leaf or not leaf:IsA("MeshPart")then return false,"MissingRigLeaf:"..name end
		local rest=rootPose:ToObjectSpace(delta*leaf.CFrame)
		local expected=n.IdleRoot;local bounds=n.Bounds
		if not bounds or not bounds.size or not bounds.center then return false,"MissingMeshBounds:"..name end
		local size=vec(bounds.size)
  local rawCenter=vec(bounds.center)
  if data.InternalAdaptive then size=times(size,n.IdleScale);rawCenter=times(rawCenter,n.IdleScale)end
  local center=expected:PointToWorldSpace(rawCenter)
		local err=math.min((rest.Position-center).Magnitude,(rest.Position-expected.Position).Magnitude)
		if err>math.max(.35,size.Magnitude*.055)then return false,"RigRestMismatch:"..name end
		if data.VerifiedStylized and not Rig.StylizedBinding(data,name,leaf,rest)then return false,"StylizedNativeRestMismatch:"..name end
  if data.InternalAdaptive and not Rig.NativeAdaptiveBinding(data,name,leaf,rest)then return false,"AdaptiveNativeRestMismatch:"..name end
  local a,b=sortSize(leaf.Size),sortSize(size)
  for i=1,3 do if math.abs(a[i]-b[i])>math.max(.12,b[i]*.12)then return false,"RigScaleMismatch:"..name end end
  if data.Nodes[name]and data.Nodes[name].Leaf then matched[name]={Part=leaf,Rest=rest,Offset=expected:Inverse()*rest}end
	end
	return true,matched,data
end
-- Optional new native variant has an explicit distinct registry name, an
-- exact authored asset revision and a trusted import-verification flag.
-- A missing/invalid variant never replaces the previously verified rig.
function Rig.SelectTemplate(registry,id)
 if not registry then return nil end
 if id=="GUPPY-01"then
  local candidate=nil;local duplicate=false
  for _,o in ipairs(registry:GetChildren())do if o.Name=="GUPPY-01_InternalNet"then
   if candidate then duplicate=true;break end
   candidate=o
  end end
  if not duplicate and candidate and candidate:GetAttribute("TT_SubRigAssetSHA256")==adaptiveManifest.AssetSHA256
    and candidate:GetAttribute("TT_SubRigImportVerified")==true and Rig.ValidateTemplate(candidate,id)then return candidate end
 else
  local row=stylizedManifest[id]
  if row then
   local candidate=nil;local duplicate=false
   for _,o in ipairs(registry:GetChildren())do if o.Name==row.TemplateName then
    if candidate then duplicate=true;break end
    candidate=o
   end end
   if not duplicate and candidate and candidate:GetAttribute("TT_SubRigAssetSHA256")==row.AssetSHA256
    and candidate:GetAttribute("TT_SubRigImportVerified")==true and Rig.ValidateTemplate(candidate,id)then return candidate end
  end
 end
 local fallback=registry:FindFirstChild(id)
 if fallback and fallback:GetAttribute("TT_SubRigAssetSHA256")==nil then return fallback end
 return nil
end
-- Only clone-local joints touched. Each moving leaf gets exactly one root
-- Motor6D; static assembly welds exclude that leaf.
function Rig.Bind(root,visual,id)
	local valid,matched,data=Rig.ValidateTemplate(visual,id,root.CFrame,CFrame.new())
	if not valid then return false,matched end
	local moving={}
	for _,m in pairs(matched)do moving[m.Part]=true end
	for _,node in ipairs(visual:GetDescendants())do
		if (node:IsA("JointInstance")or node:IsA("WeldConstraint"))and(moving[node.Part0]or moving[node.Part1])then node:Destroy()end
	end
	for name,item in pairs(matched)do
		local motor=Instance.new("Motor6D")
		motor.Name="TT_CaptureRig_"..name;motor.Part0=root;motor.Part1=item.Part
		motor.C0=item.Rest;motor.C1=CFrame.new();motor.Transform=CFrame.new()
		motor:SetAttribute("TT_V12RigLeaf",name);motor.Parent=root
	end
	-- Recreate non-rendering markers exactly even if Studio importer drops GLTF
	-- empty nodes. The manifest positions are independently verified artist data.
	for name,node in pairs(data.Nodes)do
		if name=="CaptureMount"or name:match("^Hardpoint_[LR]$")or name:match("_SpecimenCenter$")or name:match("_BubbleExit$")or name:match("^Searchlight_")or name:match("^UtilitySocket_")or name=="SonarPivot"or name=="HullStatus"or name=="TetherVisualAnchor"or name=="BossContainmentSocket"then
			local att=Instance.new("Attachment");att.Name=name;att.CFrame=node.IdleRoot;att.Parent=root
		end
	end
	root.Parent:SetAttribute("TT_V12RigAssetRevision",data.AssetSHA256)
	root.Parent:SetAttribute("TT_V12RigReady",true)
	root.Parent:SetAttribute("TT_V12RigLeafCount",data.LeafCount)
	return true,moving
end
function Rig.PhaseTarget(phase,bossMode)
 -- Stabilization/CHALLENGE is not a successful physical grab. Remain open
 -- and aligned. Only an accepted RETRIEVING phase closes then retracts.
 -- The giant's long fictional tether is separate from its short petals.
 if bossMode=="Tether"or phase=="TETHER"then return "Idle"end
 if phase=="AIM"or phase=="DEPLOY"or phase=="CHALLENGE"then return "AimOpen"
 elseif phase=="RETRIEVING"then return "Retrieve"end
 return "Idle"
end
function Rig.PhaseStart(phase,bossMode)
 if bossMode=="Tether"or phase=="TETHER"then return "Idle"end
 if phase=="DEPLOY"or phase=="CHALLENGE"or phase=="RETRIEVING"or phase=="MISSED"then return "AimOpen"end
 return "Idle"
end
local function timeNumber(t)return type(t)=="number"and t==t and t>=0 and t<1e12 end
function Rig.SetServerState(model,snapshot,now)
 if not model or model:GetAttribute("TT_V12RigReady")~=true then return end
 local phase=snapshot and snapshot.Phase or "IDLE"
 local mode=snapshot and snapshot.BossMode
 if mode~="Tether"and mode~="Containment"then mode=nil end
 local expedition=snapshot and snapshot.ExpeditionId
 if type(expedition)~="string"or #expedition==0 or #expedition>128 then expedition=nil end
 -- Public visible carrier identity only, not a receipt or a hidden target.
 -- An observer must never attach an old trip's claimed fish to the current
 -- carrier simply because the same owner/vehicle is still present.
 local tripChanged=model:GetAttribute("TT_V12VisualExpeditionId")~=expedition
 if tripChanged then model:SetAttribute("TT_V12VisualExpeditionId",expedition)end
 local changed=false
 if model:GetAttribute("TT_V12RigAssetRevision")==adaptiveManifest.AssetSHA256 and adaptiveManifest.AssetSHA256~=nil then
  local fit,at,ending=Net.ForClaim(model,snapshot,now)
  local oldFit=model:GetAttribute("TT_V12VisualNetScale")
  local sameFit=if fit then typeof(oldFit)=="Vector3"and (oldFit-fit).Magnitude<.0001 else oldFit==nil
  changed=not sameFit
   or model:GetAttribute("TT_V12VisualNetClaimAt")~=at or model:GetAttribute("TT_V12VisualNetClaimEnd")~=ending
   or model:GetAttribute("TT_V12VisualNetTrip")~=(if fit then expedition else nil)
  if changed then
   model:SetAttribute("TT_V12VisualNetTrip",if fit then expedition else nil)
   model:SetAttribute("TT_V12VisualNetScale",fit)
   model:SetAttribute("TT_V12VisualNetClaimAt",at)
   model:SetAttribute("TT_V12VisualNetClaimEnd",ending)
  end
 end
 if model:GetAttribute("TT_V12VisualPhase")~=phase or model:GetAttribute("TT_V12VisualBossMode")~=mode or changed or tripChanged then
  local at=snapshot and snapshot.PhaseStartedAt
  if not timeNumber(at)or at>now+.20 then at=now end
  local ending=snapshot and snapshot.PhaseEndsAt
  if not timeNumber(ending)or ending<=at then ending=now+(if phase=="AIM"then .4 else .35)end
  -- Actual accepted server timestamps; late observers can immediately
  -- choose the correct elapsed closure/retrieval pose, never start over.
  model:SetAttribute("TT_V12VisualPhase",phase);model:SetAttribute("TT_V12VisualBossMode",mode)
  model:SetAttribute("TT_V12VisualPhaseAt",at);model:SetAttribute("TT_V12VisualPhaseEndsAt",ending)
  model:SetAttribute("TT_V12VisualRevision",(model:GetAttribute("TT_V12VisualRevision")or 0)+1)
 end
	-- Exact capture sphere remains owned by CaptureService; this is
	-- presentation state only, never another hit/reach calculation.
	if snapshot and typeof(snapshot.LocalAim)=="Vector3"then model:SetAttribute("TT_V12VisualAim",snapshot.LocalAim)
	else model:SetAttribute("TT_V12VisualAim",nil)end
end
return Rig
