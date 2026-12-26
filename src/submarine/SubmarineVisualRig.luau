--!nonstrict
-- Cosmetic hierarchy reconstruction directly from artist's verified GLB
-- marker transform manifest. No animation asset ID or gameplay capture.
local manifest=if script and script.Parent then require(script.Parent:WaitForChild("SubmarineRigManifest"))else require("./SubmarineRigManifest")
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
function Rig.Get(id)
	if cache[id]then return cache[id]end
	local src=manifest[id];if not src then return nil end
	local data={FrameId=id,Nodes={},Order={},Leaves={},Meshes={},LeafCount=src.LeafCount,Source=src.Source}
	for name,node in pairs(src.Meshes or {})do data.Meshes[name]={IdleRoot=cf(node.IdleRoot),Bounds=node.Bounds}end
	for name,node in pairs(src.Nodes)do
		local converted={Parent=node.Parent,Leaf=node.Leaf==true,Animated=node.Animated==true,Poses={},IdleRoot=cf(node.IdleRoot),Bounds=node.Bounds}
		for key,a in pairs(node.Poses)do converted.Poses[key]=cf(a)end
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
	data.DualNet=Rig.HasDualNet(data);cache[id]=data;return data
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
-- Verify actual imported dimensions and rest placement. MeshPart origins
-- may be the artist node or actual bounds center; preserve either offset.
function Rig.ValidateTemplate(source,id,rootPose,delta)
	local data=Rig.Get(id);if not data then return false,"MissingRigManifest"end
	if not source or not source:IsA("Model")then return false,"MissingTemplate"end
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
	local matched={}
	for name,n in pairs(data.Meshes)do
		local leaf=names[name]
		if not leaf or not leaf:IsA("MeshPart")then return false,"MissingRigLeaf:"..name end
		local rest=rootPose:ToObjectSpace(delta*leaf.CFrame)
		local expected=n.IdleRoot;local bounds=n.Bounds
		if not bounds or not bounds.size or not bounds.center then return false,"MissingMeshBounds:"..name end
		local size=vec(bounds.size)
		local center=expected:PointToWorldSpace(vec(bounds.center))
		local err=math.min((rest.Position-center).Magnitude,(rest.Position-expected.Position).Magnitude)
		if err>math.max(.35,size.Magnitude*.055)then return false,"RigRestMismatch:"..name end
		local a,b=sortSize(leaf.Size),sortSize(size)
		for i=1,3 do if math.abs(a[i]-b[i])>math.max(.12,b[i]*.12)then return false,"RigScaleMismatch:"..name end end
		if data.Nodes[name]and data.Nodes[name].Leaf then matched[name]={Part=leaf,Rest=rest,Offset=expected:Inverse()*rest}end
	end
	return true,matched,data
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
 if model:GetAttribute("TT_V12VisualExpeditionId")~=expedition then model:SetAttribute("TT_V12VisualExpeditionId",expedition)end
 if model:GetAttribute("TT_V12VisualPhase")~=phase or model:GetAttribute("TT_V12VisualBossMode")~=mode then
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
