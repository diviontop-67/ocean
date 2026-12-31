--!nonstrict
-- Client-only genuine R15 visitor pool. A single currently visited aquarium,
-- not 6 plot populations. No reward or pathfinding transaction per NPC.
local Rules=require(script.Parent.VisitorRouteRules)
local Motion=require(script.Parent.HarborMotion)
local Config=require(script.Parent.WorldConfig)
local Frustum=require(script.Parent.VisualFrustum)
local Presentation={};Presentation.__index=Presentation

local function finite(n) return type(n)=="number" and n==n and n~=math.huge and n~=-math.huge end
local function findWorld()
	return workspace:FindFirstChild(Config.WorldModelName)
end
local function findTemplates()
	local rs=game:GetService("ReplicatedStorage");local tt=rs:FindFirstChild("TempestTide");local v12=tt and tt:FindFirstChild("V12");local templates=v12 and v12:FindFirstChild("Templates")
	return templates and templates:FindFirstChild("VisitorAvatars") or nil
end
local function cleanRig(m)
	if not m or not m:IsA("Model") or m.Archivable~=true or m:GetAttribute("TT_GenuineR15Visitor")~=true then return false end
	local h=m:FindFirstChildOfClass("Humanoid");local root=m:FindFirstChild("HumanoidRootPart")
	if not h or h.RigType~=Enum.HumanoidRigType.R15 or not root or not root:IsA("BasePart") then return false end
	local joints,meshParts=0,0
	for _,x in ipairs(m:GetDescendants()) do
		if x.Archivable~=true then return false end
		if x:IsA("Motor6D") or x:IsA("AnimationConstraint") then joints+=1 end
		if x:IsA("MeshPart") then meshParts+=1 end
	end
	return joints>=13 and meshParts>=12
end
local function distanceXZ(a,b)
	local dx,dz=a.X-b.X,a.Z-b.Z;return math.sqrt(dx*dx+dz*dz)
end
local function visibleNames()
	return {"Visitor_Casual_A","Visitor_Casual_B","Visitor_Explorer_A","Visitor_Collector_A","Visitor_AnimalLover_A","Visitor_Explorer_B","Visitor_Collector_B","Visitor_AnimalLover_B"}
end
function Presentation.new(options)
	options=options or {}
	local self=setmetatable({},Presentation)
	self.worldProvider=options.worldProvider or findWorld;self.templatesProvider=options.templatesProvider or findTemplates
	self.cameraProvider=options.cameraProvider or function() return workspace.CurrentCamera end
 local ok,vr=pcall(function()return game:GetService("VRService")end)
 self.vrProvider=options.vrProvider or function()
  local success,value=pcall(function()return if ok and vr then vr.VREnabled else nil end)
  return if success then value else nil
 end
	self.mobile=options.mobile==true;self.reducedMotion=options.reducedMotion or function() return false end
	self.staffProvider=options.staffProvider;self.canReact=options.canReact or function()return true end;self.onReaction=options.onReaction;self.poseAdapter=options.poseAdapter;self.pool={};self.rigRetry={};self.elapsed=0;self.scan=.45;self.visibleCount=0
	self.activePlot=nil;self.activeGeneration=nil;self.activeRevision=nil;self.activeTarget=nil;self.activeRouteSignature=nil;self.routes={};self.routeKeys={};self.routeInputs=nil;self.prepared=nil;self.connection=nil;self.poseConnection=nil
	return self
end

local function entryMarker(plot)
	local m=plot:FindFirstChild("Markers");return m and m:FindFirstChild("Entrance")
end
function Presentation:_choosePlot(cameraPosition)
	local world=self.worldProvider();local plots=world and world:FindFirstChild("Plots")
	if not plots then return nil end
	local best=nil;local bestDist=math.huge
	for _,plot in ipairs(plots:GetChildren()) do
		if plot:IsA("Model") and plot:GetAttribute("Occupied")==true and (tonumber(plot:GetAttribute("VisitorTarget")) or 0)>0 then
			local m=entryMarker(plot)
			if m and m:IsA("BasePart") then
				local slot=Config.GetPlot(plot.Name)
				-- Plot center is canonical, not a bounding box that changes with room builds.
				local center=slot and slot.Position or m.Position
				local dist=distanceXZ(center,cameraPosition)
				if math.abs(cameraPosition.Y-Config.GroundY)<19 and dist<57 and dist<bestDist then best=plot;bestDist=dist end
			end
		end
	end
	-- Hysteresis while current plot remains near: do not flicker at shared path edge.
	if self.activePlot and self.activePlot.Parent==plots and self.activePlot:GetAttribute("Occupied")==true and (tonumber(self.activePlot:GetAttribute("VisitorTarget")) or 0)>0 then
		local slot=Config.GetPlot(self.activePlot.Name);local d=slot and distanceXZ(slot.Position,cameraPosition) or math.huge
		if math.abs(cameraPosition.Y-Config.GroundY)<19 and d<62 and d<bestDist+8 then return self.activePlot end
	end
	return best
end

local function roomPoint(room,index)
	local path=room and room:FindFirstChild("VisitorPath");local p=path and path:FindFirstChild(string.format("Point%02d",index))
	return p and p:IsA("BasePart") and p.Position or nil
end
local function occupiedTanks(plot)
	local rooms=plot:FindFirstChild("Rooms");local out={}
	if not rooms then return out end
	for _,rid in ipairs({"StarterHall","ReefWing","BrineGallery","RiverGallery","DeepDome","ApexHall"}) do
		local room=rooms:FindFirstChild(rid)
		if room and room:GetAttribute("Unlocked")==true then
			for _,tid in ipairs(Config.Rooms[rid].Tanks) do
				local t=room:FindFirstChild(tid)
				if t and type(t:GetAttribute("SpecimenSpeciesId"))=="string" then
					local interact=t:FindFirstChild("Interact");local bounds=t:FindFirstChild("FishBounds")
					if interact and bounds and interact:IsA("BasePart") and bounds:IsA("BasePart") then
						out[#out+1]={Room=room,RoomId=rid,TankId=tid,Position=interact.Position,LookAt=bounds.Position,Species=t:GetAttribute("SpecimenSpeciesId")}
					end
				end
			end
		end
	end
	return out
end
-- Exact inexpensive readiness fingerprint. Capture actual streamed positions,
-- unlocks and occupied tanks once per scan; build arrays and string signatures
-- only when inputs really changed. Public revision alone is never sufficient.
-- New unified hall has a different route geometry, including the dry
-- Apex tunnel. Never reuse the historical hardcoded wing waypoints.
function Presentation.ConstructionRoute(plot,target)
 if plot:GetAttribute("TT_ConstructionInstalled")~=true then return nil end
 local tank=target.Room and target.Room:FindFirstChild(target.TankId)
 if not tank or tank:GetAttribute("TT_ConstructionPublicTank")~=true or tank:GetAttribute("TT_ConstructionPublicGeneration")~=plot:GetAttribute("PlotGeneration")or tank:GetAttribute("TT_ConstructionPublicRevision")~=plot:GetAttribute("PlotRevision")then return nil end
 local route=tank:FindFirstChild("VerifiedVisitorRoute")
 if not route or not route:IsA("Folder")or route:GetAttribute("TT_ConstructionRouteVerified")~=true or route:GetAttribute("Generation")~=plot:GetAttribute("PlotGeneration")or route:GetAttribute("Revision")~=plot:GetAttribute("PlotRevision")then return nil end
 local children=route:GetChildren();if #children<2 or #children>32 then return nil end
 local out={}
 for i=1,#children do
  local p=route:FindFirstChild(string.format("Point%02d",i))
  if not p or not p:IsA("BasePart")or p.CanCollide or not p.Anchored then return nil end
  out[#out+1]={Position=p.CFrame.Position}
 end
 local entry=entryMarker(plot)
 if not entry or (out[1].Position-entry.CFrame.Position).Magnitude>.05 or(out[#out].Position-target.Position).Magnitude>.05 then return nil end
 out[#out]={Position=target.Position,Inspect=true,LookAt=target.LookAt,Species=target.Species,InspectKey=target.TankId,Dwell=3.0}
 for i=#out-1,1,-1 do out[#out+1]={Position=out[i].Position}end
 return out
end
local function routeInputs(plot,targets)
 local entrance=entryMarker(plot);local rooms=plot:FindFirstChild("Rooms")
 local inputs={if entrance and entrance:IsA("BasePart")then entrance.Position else false}
 for _,rid in ipairs(Config.RoomOrder)do
  local room=rooms and rooms:FindFirstChild(rid)
  inputs[#inputs+1]=room and room:GetAttribute("Unlocked")==true or false
  inputs[#inputs+1]=roomPoint(room,1)or false
  inputs[#inputs+1]=roomPoint(room,2)or false
 end
 for _,t in ipairs(targets)do
  if plot:GetAttribute("TT_GranularConstruction")==true then
   local rows=Presentation.ConstructionRoute(plot,t);inputs[#inputs+1]=rows~=nil
   if rows then for _,p in ipairs(rows)do inputs[#inputs+1]=p.Position end end
  end
  inputs[#inputs+1]=t.RoomId;inputs[#inputs+1]=t.TankId
  inputs[#inputs+1]=t.Position;inputs[#inputs+1]=t.LookAt;inputs[#inputs+1]=t.Species
 end
 return inputs
end
local function sameInputs(a,b)
 if not a or #a~=#b then return false end
 for i,value in ipairs(b)do if a[i]~=value then return false end end
 return true
end
local function routePoints(plot,target)
 if plot:GetAttribute("TT_GranularConstruction")==true then return Presentation.ConstructionRoute(plot,target)end
	local entrance=entryMarker(plot);local rooms=plot:FindFirstChild("Rooms");local starter=rooms and rooms:FindFirstChild("StarterHall")
	if not entrance or not entrance:IsA("BasePart") or not starter or starter:GetAttribute("Unlocked")~=true then return nil end
	local pts={}
	local function add(p) if p then pts[#pts+1]={Position=p};return true end;return false end
	if not add(entrance.Position) or not add(roomPoint(starter,1)) or not add(roomPoint(starter,2)) then return nil end
	-- Cross from reception toward the actual room socket, in the central clear aisle.
	local slot=Config.GetPlot(plot.Name);if not slot then return nil end
	local cf=CFrame.new(slot.Position)*CFrame.Angles(0,math.rad(slot.Yaw),0)
	add((cf*CFrame.new(0,.16,-19)).Position)
	if target.RoomId=="ReefWing" or target.RoomId=="RiverGallery" then
		add((cf*CFrame.new(-14.9,.16,-19)).Position)
		local wing=rooms:FindFirstChild("ReefWing");if not wing or wing:GetAttribute("Unlocked")~=true then return nil end
		if not add(roomPoint(wing,1))then return nil end
		if target.RoomId=="RiverGallery" then
			-- Around the rear tank via genuine 3.5+ stud side aisle, then
			-- through aligned rear/front doorway onto the River Gallery route.
			local rcf=cf*CFrame.new(Config.Rooms.ReefWing.Center)
			add((rcf*CFrame.new(7.2,.16,0)).Position);add((rcf*CFrame.new(7.2,.16,12.6)).Position)
			add((rcf*CFrame.new(0,.16,12.6)).Position);add((rcf*CFrame.new(0,.16,13.8)).Position)
			if not add(roomPoint(target.Room,1))then return nil end
		else if not add(roomPoint(wing,2))then return nil end end
	elseif target.RoomId=="BrineGallery" or target.RoomId=="DeepDome" then
		add((cf*CFrame.new(14.9,.16,-19)).Position)
		local wing=rooms:FindFirstChild("BrineGallery");if not wing or wing:GetAttribute("Unlocked")~=true then return nil end
		if not add(roomPoint(wing,1))then return nil end
		if target.RoomId=="DeepDome" then
			local rcf=cf*CFrame.new(Config.Rooms.BrineGallery.Center)
			add((rcf*CFrame.new(-7.2,.16,0)).Position);add((rcf*CFrame.new(-7.2,.16,12.6)).Position)
			add((rcf*CFrame.new(0,.16,12.6)).Position);add((rcf*CFrame.new(0,.16,13.8)).Position)
			if not add(roomPoint(target.Room,1))then return nil end
		else if not add(roomPoint(wing,2))then return nil end end
	elseif target.RoomId=="ApexHall" then
		add((cf*CFrame.new(0,.16,-5)).Position);if not add(roomPoint(target.Room,1))then return nil end
	end
	pts[#pts+1]={Position=target.Position,Inspect=true,LookAt=target.LookAt,Species=target.Species,InspectKey=target.TankId,Dwell=3.0}
	-- Return along exactly the known path in reverse, no teleport through walls.
	for i=#pts-1,1,-1 do pts[#pts+1]={Position=pts[i].Position} end
	return pts
end
local function routeSignature(target,points)
	-- Canonical order, exact streamed marker coordinates and actual specimen.
	-- Changes in unrelated economy revision cannot restart NPC routes.
	local pieces={target.TankId,target.Species,tostring(target.LookAt)}
	for _,p in ipairs(points)do pieces[#pieces+1]=tostring(p.Position)end
	return table.concat(pieces,"|")
end

function Presentation:_hide(entry)
	if entry.model.Parent then entry.model.Parent=nil end
	if entry.label then entry.label.Enabled=false end
	if entry.bubble then entry.bubble.Enabled=false end
	entry.active=false;entry.sample=nil;entry.lastPose=nil;entry.lastCommittedPose=nil;entry.poseAwake=nil
end
function Presentation:_ensureRoot()
	if not self.root or not self.root.Parent then
		local f=Instance.new("Folder");f.Name="ClientV12AquariumVisitors";f.Parent=workspace;self.root=f
	end
end
local function makeBillboard(model,head,name,line1,line2,size,offset)
	local gui=Instance.new("BillboardGui");gui.Name=name;gui.Adornee=head;gui.Size=size;gui.StudsOffset=offset;gui.AlwaysOnTop=false;gui.MaxDistance=20;gui.Enabled=false
	local card=Instance.new("Frame");card.Size=UDim2.fromScale(1,1);card.BackgroundColor3=Color3.fromRGB(13,47,61);card.BackgroundTransparency=.22;card.BorderSizePixel=0;card.Parent=gui
	local corner=Instance.new("UICorner");corner.CornerRadius=UDim.new(0,9);corner.Parent=card
	local text=Instance.new("TextLabel");text.Name="Line1";text.Text=line1;text.Size=UDim2.new(1,-4,0.56,0);text.Position=UDim2.fromOffset(2,1);text.BackgroundTransparency=1;text.Font=Enum.Font.GothamBold;text.TextColor3=Color3.fromRGB(246,248,237);text.TextScaled=true;text.Parent=card
	if line2 then
		local second=Instance.new("TextLabel");second.Text=line2;second.Size=UDim2.new(1,-4,.39,0);second.Position=UDim2.new(0,2,.56,0);second.BackgroundTransparency=1;second.Font=Enum.Font.Gotham;second.TextColor3=Color3.fromRGB(158,224,219);second.TextScaled=true;second.Parent=card
	else text.Size=UDim2.new(1,-6,1,-4);text.Position=UDim2.fromOffset(3,2) end
	gui.Parent=model;return gui,text
end
function Presentation:_makeEntry(index)
 local folder=self.templatesProvider();if not folder then return nil end
 local retry=self.rigRetry[index]
 if retry and retry.Folder==folder and self.elapsed<retry.At then return nil end
	local options=visibleNames();local template,clone=nil,nil
	for i=0,#options-1 do
		local k=options[((index-1+i)%#options)+1];local candidate=folder:FindFirstChild(k)
		if cleanRig(candidate) then
			local ok,copy=pcall(function()return candidate:Clone()end)
			if ok and copy and cleanRig(copy) then template=candidate;clone=copy;break end
			if ok and copy then copy:Destroy()end
		end
	end
	if not template then
  local failures=if retry and retry.Folder==folder then retry.Failures+1 else 1
  self.rigRetry[index]={Folder=folder,Failures=failures,At=self.elapsed+math.min(12,1.5*2^math.min(failures-1,3))};return nil
 end
 self.rigRetry[index]=nil
	clone.Name=string.format("Visitor%02d",index)
	local h=clone:FindFirstChildOfClass("Humanoid");local root=clone:FindFirstChild("HumanoidRootPart");clone.PrimaryPart=root
	h.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None;h.AutoRotate=false;h.WalkSpeed=0
	local joints={};local bodyRadius=0
 for _,d in ipairs(clone:GetDescendants()) do
		if d:IsA("Motor6D") or d:IsA("AnimationConstraint") then joints[d.Name]=d
  elseif d:IsA("BasePart")then
   local r=(d.CFrame.Position-root.CFrame.Position).Magnitude+d.Size.Magnitude*.5
   if finite(r)then bodyRadius=math.max(bodyRadius,r)else bodyRadius=math.huge end
   d.CanCollide=false;d.CanTouch=false;d.CanQuery=false;d.Massless=true;d.Anchored=(d==root)
			-- Crowd shadows are costly and don't affect social readability.
			if self.mobile then d.CastShadow=false end
		elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") then d:Destroy() end
	end
	local head=clone:FindFirstChild("Head")
	local label=makeBillboard(clone,head,"VisitorLabel",tostring(template:GetAttribute("DisplayName") or "Visitor"),tostring(template:GetAttribute("VisitorType") or "Guest"),UDim2.fromOffset(128,33),Vector3.new(0,1.26,0))
	local bubble,bubbleText=makeBillboard(clone,head,"VisitorReaction","Look at that!",nil,UDim2.fromOffset(145,27),Vector3.new(0,2.06,0))
	local entry={poseBuffer={},model=clone,root=root,joints=joints,label=label,bubble=bubble,bubbleText=bubbleText,active=false,
		groundOffset=math.clamp(tonumber(template:GetAttribute("TT_VisitorGroundOffset")) or 2.8,1.3,4.5),
		-- Conservative root sphere includes stretched limbs, accessories, and
  -- the two billboards; uncertain/oversized rigs simply fail open.
  poseRadius=if finite(bodyRadius) then math.max(5,bodyRadius*1.7+2)else math.huge,
  typeName=template:GetAttribute("VisitorType") or "Visitor",stateTime=0,lastInspect=nil,lastCueAt=-1000}
	self.pool[index]=entry;return entry
end
function Presentation:_refresh(cameraPosition)
	local plot=self:_choosePlot(cameraPosition)
	local generation=plot and plot:GetAttribute("PlotGeneration") or nil
	local revision=plot and plot:GetAttribute("PlotRevision") or nil
	local changed=plot~=self.activePlot or generation~=self.activeGeneration
	if changed then
		for _,entry in pairs(self.pool) do self:_hide(entry);entry.lastInspect=nil;entry.stateTime=0 end
		self.activePlot=plot;self.activeGeneration=generation;self.activeRevision=nil;self.activeRouteSignature=nil;self.routeInputs=nil;self.prepared=nil;self.routes={};self.routeKeys={}
	end
	if not plot then self.visibleCount=0;return end
	local target=Rules.VisibleCount(plot:GetAttribute("VisitorTarget"),self.mobile,true)
	-- A public revision is not a replication-readiness watermark. Inspect
	-- actual occupied tanks and complete required path markers at this bounded
	-- cadence, then rebuild only when the available route geometry changes.
 local targets=occupiedTanks(plot)
 local inputs=routeInputs(plot,targets)
 local prepared=self.prepared
 local signature=self.activeRouteSignature
 if not prepared or not sameInputs(self.routeInputs,inputs)then
  prepared={};local signatures={}
  for _,tank in ipairs(targets)do
   local pts=routePoints(plot,tank)
   if pts then local key=routeSignature(tank,pts);prepared[#prepared+1]={Points=pts,Key=key};signatures[#signatures+1]=key end
  end
  signature=table.concat(signatures,";")
  self.routeInputs=inputs;self.prepared=prepared
 end
	if changed or target~=self.activeTarget or signature~=self.activeRouteSignature then
		local routes,keys={},{}
		for i=1,target do
			local t=prepared[((i-1)%math.max(1,#prepared))+1]
			if t then
				keys[i]=t.Key
				routes[i]=if self.routeKeys[i]==t.Key then self.routes[i]else Rules.Build(t.Points,2.9+(i%3)*.23)
			end
		end
		for i,e in pairs(self.pool)do
			if not changed and self.routeKeys[i]~=keys[i]then self:_hide(e);e.lastInspect=nil;e.resetRoute=true end
		end
		self.routes=routes;self.routeKeys=keys;self.activeTarget=target;self.activeRouteSignature=signature
	end
	self.activeRevision=revision
	self:_ensureRoot();local visible=0
	for i=1,8 do
		local e=self.pool[i]
		if i<=target and self.routes[i] then
			if not e then e=self:_makeEntry(i) end
			if e then
				if not e.active then e.model.Parent=self.root;e.active=true;e.stateTime=if e.resetRoute then 0 else (i-1)*5.1;e.resetRoute=nil;e.lastInspect=nil end
				visible+=1
			end
		elseif e then self:_hide(e) end
	end
	self.visibleCount=visible
end
local function writeTransform(joint,transform)joint.Transform=transform end
local function setJoint(entry,name,x,y,z)
	local j=entry.joints[name]
	if j and j.Parent then pcall(writeTransform,j,CFrame.Angles(x or 0,y or 0,z or 0)) end
end
local gestures={greet="reception",point="point",listen="listen",acknowledge="acknowledge"}
local function releaseStaff(self)
 local actor=self.staff
 if not actor then return end
 self.staff=nil
 for name,joint in pairs(actor.joints) do
  if joint.Parent then pcall(writeTransform,joint,actor.rest[name]) end
 end
end
local function applyStaff(actor,name,x,y,z)
 local joint=actor.joints[name]
 if joint and joint.Parent then pcall(writeTransform,joint,actor.rest[name]*CFrame.Angles(x or 0,y or 0,z or 0)) end
end
local function staffPose(self,reduced)
 if reduced then releaseStaff(self);return end
 local ok,model,chat=pcall(self.staffProvider)
 if not ok then releaseStaff(self);return end
 local actor=self.staff
 if actor and (not model or actor.model~=model or actor.chat~=chat or not model.Parent) then
  releaseStaff(self);actor=nil
 end
 if not model or not model.Parent or not chat then return end
 if not actor then
  if chat.UnavailableRig==model then return end
  local joints,rest={},{}
  for _,joint in ipairs(model:GetDescendants()) do
   if (joint.Name=="Neck" or joint.Name=="Waist" or joint.Name=="RightShoulder" or joint.Name=="RightElbow") and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then
    joints[joint.Name]=joint;rest[joint.Name]=joint.Transform
   end
  end
  if not joints.Neck or not joints.RightShoulder or not joints.RightElbow then chat.UnavailableRig=model;return end
  actor={model=model,chat=chat,joints=joints,rest=rest,pose={}}
  self.staff=actor
 end
 if not actor.clip or actor.intent~=chat.Motion then
  actor.intent=chat.Motion;actor.clip=gestures[chat.Motion] or "listen";actor.at=self.elapsed
 end
 local clip=Motion.Clips[actor.clip]
 if not clip.Loop and self.elapsed-actor.at>=clip.Duration then
  actor.clip="listen";actor.at=self.elapsed
 end
 local pose=actor.pose
 Motion.sample(actor.clip,self.elapsed-actor.at,pose,false)
 applyStaff(actor,"Neck",pose.NeckX,pose.NeckY,0)
 applyStaff(actor,"Waist",pose.WaistX,pose.WaistY,pose.WaistZ)
 applyStaff(actor,"RightShoulder",pose.RightShoulder,0,pose.RightRoll)
 applyStaff(actor,"RightElbow",pose.RightElbow,0,0)
end
function Presentation:ApplyPoses()
 if self.visibleCount==0 and not self.staff then
  if not self.staffProvider or self.elapsed<(self.staffProbeAt or 0)then return end
  self.staffProbeAt=self.elapsed+.15
 end
 local ok,reduced=pcall(self.reducedMotion)
 reduced=not ok or reduced==true
 -- A temporarily unavailable merchant rig/provider must never suppress
 -- independent visitor pose commits.
 if self.staffProvider and not pcall(staffPose,self,reduced) then releaseStaff(self)end
	if self.visibleCount==0 then return end
	for _,e in pairs(self.pool) do if e.active and e.sample and e.poseAwake~=false then
		local sample=e.sample
		local stride=sample.Walking and math.sin(e.stateTime*7.8) or 0
		local step=sample.Walking and math.cos(e.stateTime*7.8) or 0
		local amp=reduced and .33 or .53
		setJoint(e,"LeftHip",stride*amp,0,.035)
		setJoint(e,"RightHip",-stride*amp,0,-.035)
		setJoint(e,"LeftKnee",math.max(0,-step)*.46,0,0)
		setJoint(e,"RightKnee",math.max(0,step)*.46,0,0)
		setJoint(e,"LeftAnkle",-stride*.13,0,0);setJoint(e,"RightAnkle",stride*.13,0,0)
		local inspect=sample.Inspect
		local pose=e.poseBuffer
		local key=if inspect then (if e.typeName=="Collector" then "study" elseif e.typeName=="Explorer" then "showFish" else "lean") else "idle"
		local clock=if inspect then math.clamp(sample.SegmentProgress,0,1)*Motion.Clips[key].Duration else e.stateTime
		Motion.sample(key,clock,pose,reduced or sample.Walking)
		setJoint(e,"LeftShoulder",-stride*.40+(pose.LeftShoulder or 0),0,-.055+(pose.LeftRoll or 0))
		setJoint(e,"RightShoulder",stride*.40+(pose.RightShoulder or 0),0,.055+(pose.RightRoll or 0))
		setJoint(e,"RightElbow",pose.RightElbow or 0,0,0)
		setJoint(e,"LeftElbow",pose.LeftElbow or 0,0,0)
		setJoint(e,"Waist",pose.WaistX or 0,step*.035,pose.WaistZ or 0)
		setJoint(e,"Neck",pose.NeckX or 0,pose.NeckY or 0)
	end end
end
function Presentation:Update(dt)
	if not finite(dt) or dt<0 then return end
	dt=math.min(dt,.15);self.elapsed+=dt;self.scan+=dt
	local cam=self.cameraProvider();if not cam then return end
 local cp=cam.CFrame.Position
 if self.scan>=.45 then self.scan=0;self:_refresh(cp) end
 -- Scan/reacquire at the original cadence, including first visible pose
 -- in this same update; do not query projection/VR for an empty crowd.
 if self.visibleCount==0 then return end
 local vrOK,vr=pcall(self.vrProvider)
 local view=Frustum.Capture(cam,if vrOK then vr else nil)
	for i,e in pairs(self.pool) do if e.active then
		local route=self.routes[i]
		if route then
			e.stateTime+=dt
			local sample=Rules.Sample(route,e.stateTime);e.sample=sample
			if sample then
				local p=sample.Position+Vector3.new(0,e.groundOffset+(sample.Walking and math.abs(math.sin(e.stateTime*7.8))*.045 or 0),0)
				local target=sample.LookAt
				local look=Vector3.new(target.X,p.Y,target.Z)
    local prior=e.lastPose;local pose
    if (look-p).Magnitude>.02 then
     local wanted=CFrame.lookAt(p,look)
     prior=prior or(not self.poseAdapter and e.model:GetPivot())or wanted
     pose=CFrame.new(p)*prior.Rotation:Lerp(wanted.Rotation,math.clamp(dt*9,0,1))
    else
     prior=prior or(not self.poseAdapter and e.model:GetPivot())or CFrame.new(p)
     pose=CFrame.new(p)*prior.Rotation
    end
    -- Keep the exact continuous route/rotation clock even in sleep.
    -- Require *both* simulated and last displayed full body bounds outside
    -- the same padded plane so a stale visible model can never be stranded.
    e.lastPose=pose
    local last=e.lastCommittedPose
    e.poseAwake=not Frustum.CanSleep(view,p,e.poseRadius,last and last.Position,e.poseRadius,18)
    if e.poseAwake then
     if self.poseAdapter then self.poseAdapter(e.model,pose)else e.model:PivotTo(pose)end
     e.lastCommittedPose=pose
    end
    local dist=(p-cp).Magnitude
    local labelEnabled=dist<=13 and(i%2==1 or sample.Inspect)
    if e.label.Enabled~=labelEnabled then e.label.Enabled=labelEnabled end
				-- A reaction only when a visitor actually stops at a populated exhibit.
				if sample.Inspect and sample.InspectKey~=nil and e.lastInspect~=sample.InspectKey then
					e.lastInspect=sample.InspectKey
					if self.elapsed-e.lastCueAt>10 and dist<=18 and self.elapsed>=(self.nextBark or 0) and self.canReact() then
						self.nextBark=self.elapsed+12
						self.barkIndex=(self.barkIndex or 0)%4+1
						e.lastCueAt=self.elapsed
						e.bubbleUntil=self.elapsed+1.7
						e.bubbleText.Text=({"Look at those fins!","Did you see that turn?","What a swimmer!","I could watch all day!"})[self.barkIndex]
						if self.onReaction then pcall(self.onReaction,p) end
					end
				elseif not sample.Inspect then e.lastInspect=nil end
				local bubbleEnabled=sample.Inspect and dist<=18 and(e.bubbleUntil or 0)>self.elapsed and self.canReact()
    if e.bubble.Enabled~=bubbleEnabled then e.bubble.Enabled=bubbleEnabled end
			end
		else self:_hide(e) end
	end end
end
function Presentation:Start()
	if self.connection then return end
	local run=game:GetService("RunService")
	self.connection=run.Heartbeat:Connect(function(dt) self:Update(dt) end)
	-- Modern Roblox procedural animation is applied in PreSimulation for both joint systems.
	self.poseConnection=run.PreSimulation:Connect(function() self:ApplyPoses() end)
end
function Presentation:Stop()
 releaseStaff(self);self.staffProbeAt=nil
	if self.connection then self.connection:Disconnect();self.connection=nil end
	if self.poseConnection then self.poseConnection:Disconnect();self.poseConnection=nil end
	for _,entry in pairs(self.pool) do entry.model:Destroy() end
	self.pool={};self.rigRetry={};self.routes={};self.routeKeys={};self.activePlot=nil;self.activeGeneration=nil;self.activeRevision=nil;self.activeTarget=nil;self.activeRouteSignature=nil;self.routeInputs=nil;self.prepared=nil;self.visibleCount=0
	if self.root then self.root:Destroy();self.root=nil end
end
return Presentation
