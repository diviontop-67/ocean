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
	local data={Nodes={},Order={},Leaves={},Meshes={},LeafCount=src.LeafCount,Source=src.Source}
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
	cache[id]=data;return data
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
function Rig.PhaseTarget(phase)
	if phase=="AIM"then return "AimOpen"
	elseif phase=="DEPLOY"or phase=="TETHER"then return "Closed"
	elseif phase=="RETRIEVING"then return "Retrieve"end
	return "Idle"
end
function Rig.PhaseStart(phase)
	if phase=="DEPLOY"then return "AimOpen"
	elseif phase=="RETRIEVING"or phase=="MISSED"or phase=="TETHER"then return "Closed"end
	return "Idle"
end
function Rig.SetServerState(model,snapshot,now)
	if not model or model:GetAttribute("TT_V12RigReady")~=true then return end
	local phase=snapshot and snapshot.Phase or "IDLE"
	if model:GetAttribute("TT_V12VisualPhase")~=phase then
		model:SetAttribute("TT_V12VisualPhase",phase);model:SetAttribute("TT_V12VisualPhaseAt",now)
		local ending=snapshot and snapshot.PhaseEndsAt or 0
		if type(ending)~="number"or ending<=now then ending=now+(if phase=="AIM"then .4 else .35)end
		model:SetAttribute("TT_V12VisualPhaseEndsAt",ending)
		model:SetAttribute("TT_V12VisualRevision",(model:GetAttribute("TT_V12VisualRevision")or 0)+1)
	end
	-- Exact capture sphere remains owned by CaptureService; this is
	-- presentation state only, never another hit/reach calculation.
	if snapshot and typeof(snapshot.LocalAim)=="Vector3"then model:SetAttribute("TT_V12VisualAim",snapshot.LocalAim)
	else model:SetAttribute("TT_V12VisualAim",nil)end
end
return Rig
