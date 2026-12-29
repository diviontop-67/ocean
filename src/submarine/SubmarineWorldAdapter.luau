--!nonstrict
-- Native Roblox server adapter. Anchored kinematic arcade hull; one
-- invisible oriented box is the actual movement sweep, art is decorative.
-- No client ownership or writes to other player's assembly.
local Rig=if script and script.Parent then require(game:GetService("ReplicatedStorage"):WaitForChild("SubmarineShared"):WaitForChild("SubmarineVisualRig"))else require("./SubmarineVisualRig")
local Adapter={}
Adapter.__index=Adapter
local function finite(x)return type(x)=="number"and x==x and math.abs(x)<math.huge end
local function finitePose(cf)
	if typeof(cf)~="CFrame"then return false end
	for _,v in ipairs({cf:GetComponents()})do if not finite(v)then return false end end
	return true
end
local function rotation(cf)return cf-cf.Position end
local function withPos(cf,p)return CFrame.new(p)*rotation(cf)end
local function halfExtents(cf,size)
	local h=size*.5;local r,u,b=cf.RightVector,cf.UpVector,-cf.LookVector
	return Vector3.new(math.abs(r.X)*h.X+math.abs(u.X)*h.Y+math.abs(b.X)*h.Z,
		math.abs(r.Y)*h.X+math.abs(u.Y)*h.Y+math.abs(b.Y)*h.Z,
		math.abs(r.Z)*h.X+math.abs(u.Z)*h.Y+math.abs(b.Z)*h.Z)
end
Adapter.halfExtents=halfExtents
-- Use basis differences rather than trace/acos, which can round tiny real
-- turns down to zero near the identity in native single precision.
local function rotationAngle(a,b)
 local r=(a.RightVector-b.RightVector).Magnitude;local u=(a.UpVector-b.UpVector).Magnitude;local f=(a.LookVector-b.LookVector).Magnitude
 return 2*math.asin(math.clamp(math.sqrt((r*r+u*u+f*f)/8),0,1))
end
local function maxv(a,b)return Vector3.new(math.max(a.X,b.X),math.max(a.Y,b.Y),math.max(a.Z,b.Z))end
-- A rotating root is contained by a box at its midpoint orientation, expanded
-- by the maximum chord displacement of ANY corner to that orientation.
-- Keep the existing native contact inset, adding the angular margin outside it.
local function sweptShape(before,sought,size)
	local angle=rotationAngle(before,sought)
	if angle==0 then return before,size,maxv(halfExtents(before,size),halfExtents(sought,size)),false end
	local midpoint=withPos(before:Lerp(sought,.5),before.Position)
	local pad=2*(size*.5).Magnitude*math.sin(angle*.25)+.00005
	local shapeSize=size+Vector3.one*(2*pad/.985)
	local extent=maxv(halfExtents(midpoint,shapeSize),maxv(halfExtents(before,size),halfExtents(sought,size)))
	return midpoint,shapeSize,extent,true
end
Adapter.sweptShape=sweptShape
local function allParts(model)
	local parts={}
	for _,node in ipairs(model:GetDescendants())do if node:IsA("BasePart")then parts[#parts+1]=node end end
	return parts
end
local function markerCFrame(marker)
	if marker==nil then return nil end
	if marker:IsA("Attachment")then return marker.WorldCFrame end
	if marker:IsA("BasePart")then return marker.CFrame end
	return nil
end
-- Exact, independently testable coordinate mapping. An unlabelled template
-- is rejected rather than silently applying the axis change twice.
function Adapter.authorTransform(pose,marker,axis)
	if not finitePose(pose)or not finitePose(marker)then return nil end
	if axis=="RuntimeNegZ"then return pose*marker:Inverse()
	elseif axis=="AuthorPosX"then return pose*CFrame.Angles(0,math.pi*.5,0)*marker:Inverse()end
	return nil
end
local function decorate(part,color,material)
	part.Anchored=false;part.Massless=true;part.CanCollide=false;part.CanTouch=false;part.CanQuery=false
	if color then part.Color=color end;if material then part.Material=material end
end
local function weld(root,child)
	local w=Instance.new("WeldConstraint");w.Name="V12ArtWeld";w.Part0=root;w.Part1=child;w.Parent=root
end
-- Preserve authored rigid/articulated joint components. Only one new
-- root weld per disconnected BasePart graph, never weld a child across an
-- existing Motor6D hinge and stop its intended animation.
local function weldComponents(root,parts,visual,moving)
	local parent={}
	for _,p in ipairs(parts)do if not moving[p]then parent[p]=p end end
	local function find(x)
		local p=parent[x];if p==nil then return nil end
		while p~=parent[p]do p=parent[p]end
		parent[x]=p;return p
	end
	local function union(a,b)
		local pa,pb=find(a),find(b);if pa and pb and pa~=pb then parent[pb]=pa end
	end
	local motorChild={}
	for _,j in ipairs(visual:GetDescendants())do
		if j:IsA("JointInstance")or j:IsA("WeldConstraint")then
			union(j.Part0,j.Part1)
			if j:IsA("Motor6D")and j.Part1~=nil then motorChild[j.Part1]=true end
		end
	end
	local selected={}
	for _,p in ipairs(parts)do
		local component=find(p)
		if component==nil then continue end
		local previous=selected[component]
		-- Prefer a non-moving base of the authored Motor6D tree. The
		-- component remains articulated rather than anchoring a moving leaf.
		if previous==nil or (motorChild[previous]and not motorChild[p])then selected[component]=p end
	end
	for _,p in pairs(selected)do weld(root,p)end
end
local function buildGreybox(root,model,frame,pose)
	local visual=Instance.new("Model");visual.Name="GreyboxVisual";visual:SetAttribute("TT_Greybox",true);visual.Parent=model
	local palette=if frame.Id=="GUPPY-01"then Color3.fromRGB(239,181,46)
		elseif frame.Id=="MANTA-02"then Color3.fromRGB(49,191,224)
		elseif frame.Id=="TORTOISE-03"then Color3.fromRGB(230,134,58)else Color3.fromRGB(88,72,150)
	local teal=Color3.fromRGB(23,71,85);local orange=Color3.fromRGB(244,120,45)
	local function part(name,size,offset,color,kind,material)
		local p=Instance.new("Part");p.Name=name;p.Size=size
		if kind then p.Shape=kind end
		decorate(p,color,material or Enum.Material.SmoothPlastic)
		p.CFrame=pose*offset;p.Parent=visual;weld(root,p);return p
	end
	local size=frame.BodySize
	part("PlaceholderBody",Vector3.new(size.X*.94,size.Y*.82,size.Z*.93),CFrame.new(),palette,Enum.PartType.Ball)
	part("PlaceholderKeel",Vector3.new(size.X*.80,size.Y*.35,size.Z*.82),CFrame.new(0,-size.Y*.27,0),teal)
	local canopy=part("Canopy",Vector3.new(size.X*.70,size.Y*.62,size.Z*.43),
		CFrame.new(0,size.Y*.12,-size.Z*.22),Color3.fromRGB(92,210,230),Enum.PartType.Ball,Enum.Material.Glass)
	canopy.Transparency=.20
	part("PortFin",Vector3.new(size.X*.34,.32,size.Z*.46),CFrame.new(-size.X*.56,0,size.Z*.1),teal)
	part("StarboardFin",Vector3.new(size.X*.34,.32,size.Z*.46),CFrame.new(size.X*.56,0,size.Z*.1),teal)
	part("RearDrive",Vector3.new(2.2,2.2,1.3),CFrame.new(0,0,size.Z*.48),teal,Enum.PartType.Ball)
	part("RearGlow",Vector3.new(1.1,1.1,.3),CFrame.new(0,0,size.Z*.57),Color3.fromRGB(79,226,228),nil,Enum.Material.Neon)
	-- Explicit nonfunctional soft capture-tool blockout, not a weapon.
	part("CaptureArmBlockout",Vector3.new(.8,.8,2.4),CFrame.new(0,-1.25,-size.Z*.42),teal)
	part("CapturePivotBlockout",Vector3.new(1.25,1.25,1.25),CFrame.new(0,-1.25,-size.Z*.60),orange,Enum.PartType.Ball)
	part("CaptureFingerLeftBlockout",Vector3.new(.46,.55,1.4),CFrame.new(-.55,-1.25,-size.Z*.71)*CFrame.Angles(0,.3,0),orange)
	part("CaptureFingerRightBlockout",Vector3.new(.46,.55,1.4),CFrame.new(.55,-1.25,-size.Z*.71)*CFrame.Angles(0,-.3,0),orange)
	part("CaptureFingerTopBlockout",Vector3.new(.52,.48,1.1),CFrame.new(0,-.62,-size.Z*.73),orange)
	for i=1,math.min(frame.OrdinaryCapacity,7)do
		local x=((i-1)%2==0 and 1 or -1)*size.X*.34
		local z=size.Z*.15+(math.floor((i-1)/2)%3)*size.Z*.09
		local p=part("Pod"..i,Vector3.new(.85,1.1,1.5),CFrame.new(x,size.Y*.22,z),Color3.fromRGB(139,235,239),Enum.PartType.Ball,Enum.Material.Glass);p.Transparency=.28
	end
	return visual
end

function Adapter.new(opts)
	local self=setmetatable({},Adapter)
	self.World=assert(opts.World);self.Workspace=assert(opts.Workspace)
	self.WorldConfig=assert(opts.WorldConfig);self.PlayerForUid=assert(opts.PlayerForUid)
	self.Templates=opts.Templates;self.AllowFallback=opts.AllowFallback==true
	self.Avatars={};self.Stats={Sweeps=0,OverlapChecks=0,Blocked=0,Authored=0,Greybox=0}
	local folder=self.Workspace:FindFirstChild("V12Submarines")
	if folder==nil then folder=Instance.new("Folder");folder.Name="V12Submarines";folder.Parent=self.Workspace end
	self.Folder=folder
	-- Include only trusted authored world solids and terrain; exclude all
	-- players/other subs/cosmetics to avoid PvP body blocking or visuals.
	local include={self.World}
	local terrain=self.Workspace:FindFirstChildOfClass("Terrain")
	if terrain then table.insert(include,terrain)end
	self.Raycast=RaycastParams.new();self.Raycast.FilterType=Enum.RaycastFilterType.Include
	self.Raycast.FilterDescendantsInstances=include;self.Raycast.IgnoreWater=true;self.Raycast.RespectCanCollide=true
	self.Overlap=OverlapParams.new();self.Overlap.FilterType=Enum.RaycastFilterType.Include
	self.Overlap.FilterDescendantsInstances=include;self.Overlap.RespectCanCollide=true
	-- Query every local overlapping solid: filtering a single radial-floor
	-- broadphase false positive must never conceal another real obstacle.
	self.Overlap.MaxParts=0
	return self
end
function Adapter:RegionAt(position)
	return self.WorldConfig.RegionAt(position)
end
function Adapter:_dockFolder(frame,preference)
	local salt=frame.Water.Saltwater==true and(frame.Water.Freshwater~=true or preference=="Saltwater")
	return self.World:FindFirstChild(if salt then "SaltLaunches"else "Launches")
end
function Adapter:DockPose(_,plotId,frame,preference)
	local f=self:_dockFolder(frame,preference)
	local marker=f and f:FindFirstChild(plotId)
	return markerCFrame(marker)
end
function Adapter:_solidOverlap(pose,size,floorCertified)
	self.Stats.OverlapChecks+=1
	local hits=self.Workspace:GetPartBoundsInBox(pose,size*.985,self.Overlap)
	if #hits==0 then return false end
	-- Native PartBoundsInBox is broadphase, so a real sloped wedge may have
	-- an AABB above its physical top. Only the exact generated canonical
	-- floor subtree is exempt after the analytic whole-body floor check;
	-- all other native solids, including a second hit, stay authoritative.
	local habitats=floorCertified==true and self.World and self.World:FindFirstChild("Habitats")
	local floor=habitats and habitats:FindFirstChild("RadialSeabed")
	if not floor then return true end
	for _,hit in ipairs(hits)do
		if typeof(hit)~="Instance"or hit:GetAttribute("TT_V12RadialFloor")~=true or hit:GetAttribute("TT_RadialNativeFloor")~=true or not hit:IsDescendantOf(floor)then return true end
	end
	return false
end
function Adapter:_canPosition(frame,p,past,extent)
 local ok,why
 if past and past~=p then ok,why=self.WorldConfig.CanTraverse(frame,past,p,extent)
 else ok,why=self.WorldConfig.CanOccupy(frame,p,extent)end
 if not ok then return false,why or "RegionBoundary"end
 return true,nil
end
function Adapter:FilterMotion(_,frame,old,candidate,dt)
	local out=table.clone(candidate);local before=old.Pose;local sought=candidate.Pose
	local size=frame.BodySize
	if not finitePose(before)or not finitePose(sought)then
		out.Pose=before;out.Velocity=Vector3.zero;out.Angular=Vector3.zero;out.BlockReason="InvalidPosition";self.Stats.Blocked+=1
		return out
	end
	local desiredVelocity=out.Velocity
	local function attempt(goal)
		local sweep,shapeSize,extent,turning=sweptShape(before,goal,size)
		local permitted,reason=self:_canPosition(frame,goal.Position,before.Position,extent)
		if not permitted then return nil,reason end
		local displacement=goal.Position-before.Position;local length=displacement.Magnitude
		local position=goal.Position;local velocity=desiredVelocity;local blocked=nil
		-- Expanded midpoint orientation encloses the complete angular sweep,
		-- even before the actual native translational cast. No arbitrary
		-- endpoint-only rotation through a prop or gate post.
		if turning and self:_solidOverlap(sweep,shapeSize,true)then return nil,"RotationObstruction"end
		if length>1e-6 then
			self.Stats.Sweeps+=1
			local hit=self.Workspace:Blockcast(sweep,shapeSize*.985,displacement,self.Raycast)
			if hit then
				local distance=math.clamp(hit.Distance-.12,0,length)
				position=before.Position+displacement.Unit*distance
				local normal=hit.Normal
				if typeof(normal)=="Vector3"and normal.Magnitude>.5 then
					local into=velocity:Dot(normal);if into<0 then velocity-=normal*into end
				else velocity=Vector3.zero end
				blocked="SolidObstruction"
			end
		end
		local moved=(position-before.Position).Magnitude>.0001
		if turning and self:_solidOverlap(withPos(sweep,position),shapeSize,true)then return nil,"RotationObstruction"end
		local pose=withPos(goal,position)
		if (turning or moved)and self:_solidOverlap(pose,size,true)then return nil,if turning then "RotationObstruction"else "SolidObstruction"end
		-- The full certified sweep also contained any clipped prefix. Recheck
		-- the actual final oriented hull, never blindly trust a native hit.
		if (turning or blocked)and not self:_canPosition(frame,position,nil,halfExtents(pose,size))then return nil,"RegionBoundary"end
		return {Pose=pose,Velocity=velocity,Turned=turning,BlockReason=blocked},nil
	end
	local result,reason=attempt(sought)
	local angle=rotationAngle(before,sought)
	if not result and angle>0 then
		-- A tight boundary may permit translation at the old orientation
		-- but not the requested turn, or allow a stationary turn away from
		-- the obstacle. Both are freshly certified, never position clamps.
		local translated=attempt(withPos(before,sought.Position))
		if translated and (translated.Pose.Position-before.Position).Magnitude>.0001 then
			result=translated;out.Angular=Vector3.zero
		else
			local rotated=attempt(withPos(sought,before.Position))
			if rotated then result=rotated;result.Velocity=Vector3.zero
			elseif translated then result=translated;result.Velocity=Vector3.zero;out.Angular=Vector3.zero end
		end
	end
	if result then
		out.Pose=result.Pose;out.Velocity=result.Velocity
		out.BlockReason=result.BlockReason or reason
		if angle>0 and not result.Turned then out.Angular=Vector3.zero end
	else
		out.Pose=before;out.Velocity=Vector3.zero;out.Angular=Vector3.zero
		out.BlockReason=reason or "RegionBoundary"
	end
	if out.BlockReason then self.Stats.Blocked+=1 end
	local flat=Vector3.new(out.Pose.LookVector.X,0,out.Pose.LookVector.Z)
	if flat.Magnitude>.12 then out.Horizontal=flat.Unit else out.Horizontal=old.Horizontal end
	return out
end

function Adapter:_authored(root,model,frame,pose)
	local source=Rig.SelectTemplate(self.Templates,frame.Id)
	if not source or not source:IsA("Model")then return nil end
	local clone=source:Clone();clone.Name="AuthoredVisual"
	local marker=clone:FindFirstChild("SubRoot",true)
	local axis=source:GetAttribute("TT_SubAxis")
	local ref=markerCFrame(marker)
	local delta=Adapter.authorTransform(pose,ref,axis)
	local parts=allParts(clone)
	if not delta or #parts<1 or #parts>256 then clone:Destroy();return nil end
	for _,p in ipairs(parts)do
		if not finitePose(p.CFrame)or p.Size.Magnitude>150 then clone:Destroy();return nil end
	end
	-- Transform all art as one assembly; do not write CFrames while the
	-- clone is attached to the carrier. Model:PivotTo preserves imported
	-- hierarchy and existing articulation.
	local success=pcall(function()clone:PivotTo(delta*clone:GetPivot())end)
	if not success then clone:Destroy();return nil end
	for _,p in ipairs(parts)do decorate(p);if p==marker then p.Transparency=1 end end
	clone.Parent=model
	local valid,moving=Rig.Bind(root,clone,frame.Id)
	if not valid then clone:Destroy();return nil end
	weldComponents(root,parts,clone,moving)
	return clone
end
local function streamingEnabled(workspace)
	local ok,value=pcall(function()return workspace and workspace.StreamingEnabled end)
	return ok and value==true
end
function Adapter:_publishCarrier(model,uid)
	-- Native streaming settings are place configuration. Only one real
	-- small carrier is retained for its own player, never the whole world.
	local streaming=streamingEnabled(self.Workspace)
	local owner=nil
	if streaming then pcall(function()model.ModelStreamingMode=Enum.ModelStreamingMode.Atomic end)end
	model.Parent=self.Folder
	if streaming then
		local player=self.PlayerForUid(uid)
		if player then
			local ok=pcall(function()
				model.ModelStreamingMode=Enum.ModelStreamingMode.PersistentPerPlayer
				model:AddPersistentPlayer(player)
			end)
			if ok then owner=player
			else pcall(function()model.ModelStreamingMode=Enum.ModelStreamingMode.Atomic end)end
		end
	end
	return owner
end
function Adapter:CreateVehicle(uid,frame,pose,id,generation)
	if not finitePose(pose)then return nil end
	local permitted=self:_canPosition(frame,pose.Position,nil,halfExtents(pose,frame.BodySize))
	if not permitted or self:_solidOverlap(pose,frame.BodySize,true)then return nil end
	local model=Instance.new("Model");model.Name="Submarine_"..tostring(uid).."_"..tostring(generation)
	model:SetAttribute("TT_V12OwnerUserId",uid);model:SetAttribute("TT_V12VehicleId",id)
	model:SetAttribute("TT_V12Generation",generation);model:SetAttribute("TT_V12FrameId",frame.Id)
	local root=Instance.new("Part");root.Name="SubRoot";root.Size=frame.BodySize
	root.CFrame=pose;root.Transparency=1;root.Anchored=true;root.CanCollide=false
	root.CanTouch=false;root.CanQuery=true;root.CastShadow=false;root.RootPriority=127
	root.Parent=model;model.PrimaryPart=root
	local visual=self:_authored(root,model,frame,pose)
	local sourceKind
	if visual then sourceKind="Authored";self.Stats.Authored+=1
	elseif self.AllowFallback then visual=buildGreybox(root,model,frame,pose);sourceKind="Greybox";self.Stats.Greybox+=1
	else model:Destroy();return nil end
	model:SetAttribute("TT_V12TemplateStatus",sourceKind)
	local marker=visual:FindFirstChild("CaptureMount",true)or visual:FindFirstChild("CaptureBase",true)
	local att=root:FindFirstChild("CaptureMount")
	if not att then
		att=Instance.new("Attachment");att.Name="CaptureMount"
		local markerPose=markerCFrame(marker)
		att.CFrame=if finitePose(markerPose)then pose:ToObjectSpace(markerPose)
			else CFrame.new(0,-1.25,if frame.Id=="GUPPY-01"then -4.20 else -frame.BodySize.Z*.37)
		att.Parent=root
	end
	local streamingOwner=self:_publishCarrier(model,uid)
	return {Root=root,Model=model,Id=id,TemplateStatus=sourceKind,StreamingOwner=streamingOwner}
end
function Adapter:MoveVehicle(handle,pose)
	if not handle or not handle.Root or handle.Root.Parent==nil or not finitePose(pose)then return false end
	handle.Root.CFrame=pose -- incremental authoritative root pose only
	return true
end
function Adapter:DestroyVehicle(handle)
	if handle and handle.Model then
		if handle.StreamingOwner then
			pcall(function()handle.Model:RemovePersistentPlayer(handle.StreamingOwner)end);handle.StreamingOwner=nil
		end
		handle.Model:Destroy()
	end
end
local function avatarParts(player)
	local char=player and player.Character
	local hrp=char and char:FindFirstChild("HumanoidRootPart")
	local hum=char and char:FindFirstChildOfClass("Humanoid")
	if not(char and hrp and hrp:IsA("BasePart")and hum and hum.Health>0)then return nil end
	-- Never anchor/place an avatar while welded to any external assembly.
	if hum.SeatPart~=nil or hum.Sit or hrp.AssemblyRootPart==nil
		or not hrp.AssemblyRootPart:IsDescendantOf(char)then return nil end
	return char,hrp,hum
end
function Adapter:IsLiving(uid)
	local p=self.PlayerForUid(uid);local ch=p and p.Character
	local hum=ch and ch:FindFirstChildOfClass("Humanoid")
	if hum==nil or hum.Health<=0 then return false end
	local pilot=self.Avatars[uid]
	-- A healthy replacement character can arrive between simulation ticks;
	-- it must not silently inherit the old pilot's voyage or streaming focus.
	return pilot==nil or (pilot.Player==p and pilot.Character==ch and pilot.Humanoid==hum
		and ch:FindFirstChild("HumanoidRootPart")==pilot.Root)
end
function Adapter:CanBoard(uid,handle)
	local char,hrp=avatarParts(self.PlayerForUid(uid))
	local point=self.World:FindFirstChild("BoardingPoint")
	if not char or not point or not point:IsA("BasePart")or self.Avatars[uid] then return false,"OwnDockBoardingRequired" end
	-- The exact same strict model/readiness gate used at actual boarding.
	-- QA greyboxes continue to use their explicitly enabled fallback only.
	if type(handle)~="table"or not handle.Model or not handle.Root or handle.Root.Parent~=handle.Model then return false,"SubmarineUnavailable"end
	if not self.AllowFallback then
		local visualReady=handle.Model:GetAttribute("TT_V12EquippedVisualReady")
		if visualReady~=true then return false,if visualReady==false then "EquippedVisualUnavailable"else "SubmarineUnavailable"end
	end
	if (hrp.Position-point.Position).Magnitude>18 then return false,"OwnDockBoardingRequired"end
	return true,nil
end
function Adapter:PlaceAvatar(uid,plotId)
	local char,hrp=avatarParts(self.PlayerForUid(uid))
	local spawns=self.World:FindFirstChild("PlotSpawns");local marker=spawns and spawns:FindFirstChild(plotId)
	if not char or not marker or not marker:IsA("BasePart")then return false end
	-- Explicit session admission/respawn home spawn, not vehicle navigation.
	hrp.CFrame=marker.CFrame;hrp.AssemblyLinearVelocity=Vector3.zero;hrp.AssemblyAngularVelocity=Vector3.zero
	return true
end
function Adapter:OnBoard(uid,handle)
	local ready,reason=self:CanBoard(uid,handle)
	if not ready then return false,reason end
	local player=self.PlayerForUid(uid)
	local char,hrp,hum=avatarParts(player)
	if not char then return false end
	local data={Character=char,Root=hrp,Humanoid=hum,Anchored=hrp.Anchored,WalkSpeed=hum.WalkSpeed,
		AutoRotate=hum.AutoRotate,JumpHeight=hum.JumpHeight,JumpPower=hum.JumpPower,
		Player=player,Focus=player.ReplicationFocus,Parts={},Decals={}}
	-- Acquire focus before hiding/freezing the avatar. A stream-enabled
	-- board with a failed focus write does not strand an invisible pilot.
	local focused=pcall(function()player.ReplicationFocus=handle.Root end)
	if focused and player.ReplicationFocus==handle.Root then data.InstalledFocus=handle.Root
	elseif streamingEnabled(self.Workspace)then return false,"SubmarineUnavailable"end
	-- The avatar is hidden/frozen at the safe dock, NOT physically
	-- welded to the moving anchored sub (no shared body/ownership bug).
	hrp.Anchored=true;hum.AutoRotate=false;hum.WalkSpeed=0;hum.JumpHeight=0;hum.JumpPower=0
	for _,p in ipairs(char:GetDescendants())do
		if p:IsA("BasePart")then data.Parts[p]={p.Transparency,p.CanCollide,p.CanTouch,p.CanQuery};p.Transparency=1;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false
		elseif p:IsA("Decal")or p:IsA("Texture")then data.Decals[p]=p.Transparency;p.Transparency=1 end
	end
	local function hideAdded(p)
		if not data.Parts[p]and p:IsA("BasePart")then
			data.Parts[p]={p.Transparency,p.CanCollide,p.CanTouch,p.CanQuery};p.Transparency=1;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false
		elseif not data.Decals[p]and(p:IsA("Decal")or p:IsA("Texture"))then data.Decals[p]=p.Transparency;p.Transparency=1 end
	end
	data.DescendantConnection=char.DescendantAdded:Connect(hideAdded)
	self.Avatars[uid]=data
	return true
end
function Adapter:OnExit(uid,_,state,reason)
	local data=self.Avatars[uid];self.Avatars[uid]=nil
	local player=self.PlayerForUid(uid)
	if data and player==data.Player and data.InstalledFocus and player.ReplicationFocus==data.InstalledFocus then
		local previous=data.Focus
		-- A removed old focus or changed owner cannot be restored. Leave
		-- any newer engine/game focus untouched instead of clearing it.
		local valid=previous~=nil and self.Workspace and previous:IsDescendantOf(self.Workspace)
		pcall(function()player.ReplicationFocus=if valid then previous else nil end)
	end
	if data==nil then return end
	if data.DescendantConnection then data.DescendantConnection:Disconnect()end
	-- Restore only the exact captured avatar; a respawn is a different
	-- assembly and receives ordinary safe home spawn from bootstrap.
	if player==data.Player and player.Character==data.Character and data.Character.Parent~=nil then
		for part,values in pairs(data.Parts)do if part.Parent~=nil and part:IsDescendantOf(data.Character)then
			part.Transparency=values[1];part.CanCollide=values[2];part.CanTouch=values[3];part.CanQuery=values[4]
		end end
		for d,t in pairs(data.Decals)do if d.Parent~=nil then d.Transparency=t end end
		local hum,hrp=data.Humanoid,data.Root
		if hum.Parent and hrp.Parent then
			hum.WalkSpeed=data.WalkSpeed;hum.AutoRotate=data.AutoRotate;hum.JumpHeight=data.JumpHeight;hum.JumpPower=data.JumpPower
			-- The character normally remained at the exact safe boarding
			-- point. Use a validated nearby exit only on explicit disembark.
			local exit=self.World:FindFirstChild("BoardingExit")
			if exit and exit:IsA("BasePart")and state and state.DockId and (reason=="Return"or reason=="EmergencyRecall")and hum.Health>0
				and hum.SeatPart==nil and hrp.AssemblyRootPart and hrp.AssemblyRootPart:IsDescendantOf(data.Character)then
				hrp.CFrame=exit.CFrame;hrp.AssemblyLinearVelocity=Vector3.zero;hrp.AssemblyAngularVelocity=Vector3.zero
			end
			hrp.Anchored=data.Anchored
		end
	end
end
return Adapter
