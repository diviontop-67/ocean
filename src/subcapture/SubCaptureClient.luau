--!nonstrict
-- New local creature presentation and manual input adapter. Receipts are
-- rendered only from SubCaptureState; this controller never owns fish/rewards.
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local Workspace=game:GetService("Workspace")
local UIS=game:GetService("UserInputService")
local Players=game:GetService("Players")
local shared=RS:WaitForChild("SubcaptureShared")
local Capture=require(shared:WaitForChild("CaptureRules"))
local Catalog=require(shared:WaitForChild("CreatureCatalog"))
local Client={}
Client.__index=Client
local PALETTE={
	PEBBLEFIN={Color3.fromRGB(244,137,58),Color3.fromRGB(255,227,172),Color3.fromRGB(48,177,170)},
	DARTFIN={Color3.fromRGB(93,166,199),Color3.fromRGB(202,232,239),Color3.fromRGB(251,203,65)},
	BRISTLEBACK={Color3.fromRGB(236,94,66),Color3.fromRGB(255,191,110),Color3.fromRGB(31,120,122)},
	NEEDLEFIN={Color3.fromRGB(64,133,201),Color3.fromRGB(171,125,211),Color3.fromRGB(255,137,72)},
	ANCHORJAW={Color3.fromRGB(106,155,93),Color3.fromRGB(165,170,151),Color3.fromRGB(80,220,217)},
	GLOWGILL={Color3.fromRGB(83,75,166),Color3.fromRGB(168,212,231),Color3.fromRGB(103,255,207)},
	MIREMAW={Color3.fromRGB(28,87,80),Color3.fromRGB(108,137,70),Color3.fromRGB(255,183,61)},
}
local function basePart(p)
	p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.CastShadow=false
	p:SetAttribute("TT_CreaturePresentation",true)
end
local function makePart(parent,name,size,cf,color,shape)
	local p=Instance.new("Part");p.Name=name;p.Size=size;p.CFrame=cf;p.Color=color
	p.Material=Enum.Material.SmoothPlastic;if shape then p.Shape=shape end;basePart(p);p.Parent=parent
	return p
end
local function fallback(id)
	-- Explicit greybox visual fallback until verified authored local meshes are
	-- imported. Recognizable color/silhouette; never confused with old fish.
	local sp=Catalog.Get(id);local pal=PALETTE[id] or PALETTE.PEBBLEFIN
	local m=Instance.new("Model");m.Name="CaptureFallback_"..id
	local l=sp.Length;local oval=(id=="PEBBLEFIN" or id=="BRISTLEBACK" or id=="ANCHORJAW")
	local height=l*(oval and .53 or .32)
	local body=makePart(m,"Body",Vector3.new(l*.68,height,height*.8),CFrame.new(l*.05,0,0),pal[1],Enum.PartType.Ball)
	m.PrimaryPart=body
	makePart(m,"Belly",Vector3.new(l*.55,height*.5,height*.66),CFrame.new(l*.03,-height*.18,0),pal[2],Enum.PartType.Ball)
	local tail=makePart(m,"Tail",Vector3.new(l*.25,height*.82,height*.19),CFrame.new(-l*.39,0,0),pal[3],Enum.PartType.Ball)
	for _,sign in ipairs({-1,1}) do
		makePart(m,"Eye",Vector3.new(height*.26,height*.26,height*.12),CFrame.new(l*.23,height*.11,sign*height*.34),Color3.fromRGB(15,32,47),Enum.PartType.Ball)
		makePart(m,"EyeGlint",Vector3.new(height*.08,height*.08,height*.07),CFrame.new(l*.23+height*.045,height*.14,sign*height*.4),Color3.fromRGB(255,255,255),Enum.PartType.Ball)
	end
	for i=1,(id=="BRISTLEBACK" and 5 or id=="MIREMAW" and 8 or 1) do
		local x=l*.27-i*l*.45/(id=="MIREMAW" and 8 or 5)
		local h=id=="MIREMAW" and height*.32 or height*.24
		makePart(m,"Dorsal",Vector3.new(l*.1,h,height*.12),CFrame.new(x,height*.48,0),pal[3],Enum.PartType.Ball)
	end
	m:PivotTo(CFrame.new())
	return m,tail
end
local function findTemplate(folder,key)
	if not folder then return nil end
	local source=folder:FindFirstChild(key)
	if source and (source:IsA("Model") or source:IsA("MeshPart")) then
		if source:IsA("MeshPart") or source:FindFirstChildWhichIsA("BasePart",true) then return source end
	end
end
local function cloneModel(source)
	local clone=source:Clone()
	if clone:IsA("Model") then return clone end
	local model=Instance.new("Model");clone.Parent=model;model.PrimaryPart=clone
	return model
end
local function makeVisual(folder,e,library,lod,allowFallback)
	local sp=Catalog.Get(e.SpeciesId)
	local template=findTemplate(library,sp.Model..(lod==0 and "" or "_LOD"..lod)) or findTemplate(library,sp.Model)
	local model,tail
	if template then model=cloneModel(template) elseif allowFallback then model,tail=fallback(e.SpeciesId) else return nil end
	model.Name=e.Id
	for _,p in ipairs(model:GetDescendants()) do if p:IsA("BasePart") then basePart(p) end end
	local _,size=model:GetBoundingBox()
	if size.X>.05 then model:ScaleTo(model:GetScale()*e.Length/size.X) end
	model.Parent=folder;model:PivotTo(CFrame.new(e.Position))
	local bones={}
	for _,b in ipairs(model:GetDescendants()) do
		if b:IsA("Bone") then
			local name=b.Name:gsub("%.%d%d%d$","")
			local ix=tonumber(name:match("^Tail_(%d+)$")) or tonumber(name:match("^Spine_(%d+)$"))
			if ix and #bones<48 then table.insert(bones,{Bone=b,Index=ix,Tail=name:sub(1,4)=="Tail"}) end
		end
	end
	local hi=Instance.new("Highlight");hi.Name="SelectedFish";hi.FillTransparency=.85;hi.OutlineColor=Color3.fromRGB(255,222,104)
	hi.OutlineTransparency=.15;hi.DepthMode=Enum.HighlightDepthMode.Occluded;hi.Adornee=model;hi.Enabled=false;hi.Parent=model
	local telegraph=makePart(folder,"AttackTell",Vector3.one,CFrame.new(),Color3.fromRGB(255,153,67))
	telegraph.Material=Enum.Material.Neon;telegraph.Transparency=1
	return {Model=model,Tail=tail,Bones=bones,Highlight=hi,Telegraph=telegraph,Snapshot=e,LastSeen=0,Template=template~=nil,LOD=lod}
end
local function destroyVisual(x)
	if x.Model then x.Model:Destroy() end;if x.Telegraph then x.Telegraph:Destroy() end
end
local function chooseLod(e,previous,selected)
	local cam=Workspace.CurrentCamera
	if not cam or selected then return 0 end
	local mobile=UIS.TouchEnabled and not UIS.KeyboardEnabled
	local dist=(e.Position-cam.CFrame.Position).Magnitude
	local near=mobile and 23 or 32
	local middle=mobile and 48 or 65
	if e.SpeciesId=="MIREMAW" then near*=1.5;middle*=1.5 end
	-- Hysteresis prevents repeated clone churn when orbiting a threshold.
	if previous==0 and dist<near+5 then return 0 end
	if previous==1 and dist>near-5 and dist<middle+6 then return 1 end
	if previous==2 and dist>middle-6 then return 2 end
	return dist<near and 0 or dist<middle and 1 or 2
end
local function finiteSnapshot(s)
	return type(s)=="table" and type(s.ServerTime)=="number" and s.ServerTime==s.ServerTime and type(s.Phase)=="string"
end
local function clampAim(frame,v,mode)
	local d=Capture.Device(frame,mode)
	if not d or not Capture.FiniteVector(v) then return nil end
	local forward=math.clamp(-v.Z,d.MinForward,d.Reach-.001)
	local maxSide=math.min(forward*math.tan(d.Cone),math.sqrt(math.max(0,d.Reach^2-forward^2)))
	local side=Vector2.new(v.X,v.Y)
	if side.Magnitude>maxSide then side=side.Unit*maxSide end
	return Vector3.new(side.X,side.Y,-forward)
end
function Client.ValidateTemplates(folder)
	local missing={}
	for _,key in ipairs(Catalog.TemplateKeys()) do
		local template=findTemplate(folder,key)
		local mesh=template and (template:IsA("MeshPart") and template or template:FindFirstChildWhichIsA("MeshPart",true))
		local bone=template and template:FindFirstChildWhichIsA("Bone",true)
		if not mesh or not bone then table.insert(missing,key) end
	end
	return #missing==0,missing
end
function Client.new(opts)
	assert(opts and opts.RequestRemote and opts.StateRemote,"Capture client remotes required")
	local valid,missing=Client.ValidateTemplates(opts.Templates)
	assert(valid or opts.AllowFallback==true,"Creature imports missing/unskinned: "..table.concat(missing,", "))
	local self=setmetatable({},Client)
	self.O=opts;self.Links={};self.Visuals={};self.Sequence=0;self.Selected=nil;self.State={Phase="IDLE",ServerTime=0}
	self.LocalAim=nil;self.LastAimSend=0;self.LastAim=nil
	self.Folder=Instance.new("Folder");self.Folder.Name="TT_V12_CreaturePresentation";self.Folder.Parent=opts.Parent or Workspace
	self.Volume=makePart(self.Folder,"ExactCaptureVolume",Vector3.one,CFrame.new(),Color3.fromRGB(70,218,206),Enum.PartType.Ball)
	self.Volume.Material=Enum.Material.ForceField;self.Volume.Transparency=1
	self.Anchor=makePart(self.Folder,"MiremawPlate",Vector3.one,CFrame.new(),Color3.fromRGB(255,213,85),Enum.PartType.Ball);self.Anchor.Material=Enum.Material.Neon;self.Anchor.Transparency=1
	self.Tether=makePart(self.Folder,"ContainmentTether",Vector3.one,CFrame.new(),Color3.fromRGB(83,221,183));self.Tether.Material=Enum.Material.Neon;self.Tether.Transparency=1
	local link=opts.StateRemote.OnClientEvent:Connect(function(snapshot) self:_accept(snapshot) end);table.insert(self.Links,link)
	if opts.ResultRemote then table.insert(self.Links,opts.ResultRemote.OnClientEvent:Connect(function(ack)
		if type(ack)=="table" and ack.SessionId==self.State.SessionId and ack.Accepted==false then self.LastError=ack.Reason;self:_publish() end
	end)) end
	table.insert(self.Links,Run.RenderStepped:Connect(function() self:_draw() end))
	return self
end
function Client:_accept(s)
	if not finiteSnapshot(s) or s.ServerTime<self.State.ServerTime then return end
	if s.SessionId~=self.State.SessionId then
		self.Sequence=0;self.Selected=nil;self.LocalAim=nil;self.LastAim=nil
		for id,x in pairs(self.Visuals) do destroyVisual(x);self.Visuals[id]=nil end
	end
	self.State=s;self.Sequence=math.max(self.Sequence,s.Sequence or 0)
	if s.Phase~="AIM" or self.LastBossMode~=s.BossMode then self.LocalAim=s.LocalAim;self.LastAim=nil elseif not self.LocalAim then self.LocalAim=s.LocalAim end
	self.LastBossMode=s.BossMode
	if s.Target then self.Selected=s.Target.Id end
	local observed={}
	for _,e in ipairs(s.Creatures or {}) do
		if type(e.Id)=="string" and Catalog.Get(e.SpeciesId) and Capture.FiniteVector(e.Position) and e.State~="CAPTURED" then
			observed[e.Id]=true
			local x=self.Visuals[e.Id]
			local selected=(self.Selected==e.Id or s.Target and s.Target.Id==e.Id)
			local lod=chooseLod(e,x and x.LOD,selected)
			if x and x.LOD~=lod then destroyVisual(x);x=nil end
			if not x then x=makeVisual(self.Folder,e,self.O.Templates,lod,self.O.AllowFallback==true);self.Visuals[e.Id]=x end
			if x then x.Snapshot=e;x.LastSeen=s.ServerTime end
		end
	end
	for id,x in pairs(self.Visuals) do if not observed[id] then destroyVisual(x);self.Visuals[id]=nil end end
	if self.Selected and not observed[self.Selected] and not s.Target then self.Selected=nil end
	self.LastError=nil;self:_publish()
end
function Client:GetView()
	local view=table.clone(self.State)
	local x=self.Selected and self.Visuals[self.Selected]
	view.SelectedTarget=x and x.Snapshot or nil
	view.CanEnter=false
	if view.Phase=="IDLE" and view.SelectedTarget and not view.SelectedTarget.Claimed and ((view.SelectedTarget.SpeciesId=="MIREMAW" and (view.LargePodCount or 0)<(view.LargePodCapacity or 0)) or (view.SelectedTarget.SpeciesId~="MIREMAW" and (view.PodCount or 0)<(view.PodCapacity or 0))) then
		local state=self.O.VehicleState and self.O.VehicleState()
		local mode=view.SelectedTarget.SpeciesId=="MIREMAW" and "Tether" or nil
		local d=state and Capture.Device(state.FrameId,mode) or nil
		if d and state.Pose then
			view.CanEnter=((view.SelectedTarget.AnchorPoint or view.SelectedTarget.Position)-state.Pose.Position).Magnitude<=d.Reach+d.Radius.Magnitude+4
		end
	end
	view.LocalAim=self.LocalAim or self.State.LocalAim
	view.LastRequestError=self.LastError
	return view
end
function Client:_publish() if self.O.OnState then self.O.OnState(self:GetView()) end end
function Client:SelectTarget(id)
	if self.State.Phase~="IDLE" then return false end
	local x=self.Visuals[id]
	if not x or x.Snapshot.Claimed then return false end
	self.Selected=id;self:_publish();return true
end
function Client:SelectAtScreenPoint(screen)
	if typeof(screen)~="Vector2" or self.State.Phase~="IDLE" then return false end
	local camera=Workspace.CurrentCamera;if not camera then return false end
	local best,bestDistance=nil,math.huge
	for id,x in pairs(self.Visuals) do
		local p,onScreen=camera:WorldToViewportPoint(x.Snapshot.Position)
		if onScreen and p.Z>0 and not x.Snapshot.Claimed then
			local dist=(Vector2.new(p.X,p.Y)-screen).Magnitude
			local radius=math.clamp(x.Snapshot.Length/p.Z*camera.ViewportSize.Y*.44,28,78)
			if dist<=radius and dist<bestDistance then
				local params=RaycastParams.new();params.FilterType=Enum.RaycastFilterType.Exclude
				local ignore={self.Folder}
				local character=Players.LocalPlayer and Players.LocalPlayer.Character
				if character then table.insert(ignore,character) end
				params.FilterDescendantsInstances=ignore
				local delta=x.Snapshot.Position-camera.CFrame.Position
				local hit=Workspace:Raycast(camera.CFrame.Position,delta,params)
				if not hit or hit.Distance>=delta.Magnitude-.2 then best,bestDistance=id,dist end
			end
		end
	end
	return best and self:SelectTarget(best) or false
end
function Client:Send(action,extra)
	if not self.State.SessionId then return false end
	local p={Action=action,SessionId=self.State.SessionId}
	for k,v in pairs(extra or {}) do if k=="TargetId" or k=="Aim" or k=="Intent" then p[k]=v end end
	if action=="Enter" then
		if not self.Selected or not self:GetView().CanEnter then return false end
		p.TargetId=self.Selected
	elseif action=="Grab" then p.Aim=self.LocalAim or self.State.LocalAim end
	self.Sequence+=1;p.Sequence=self.Sequence
	self.O.RequestRemote:FireServer(p);return true
end
function Client:SetAim(wanted)
	if self.State.Phase~="AIM" then return false end
	local normalized=clampAim(self.State.FrameId,wanted,self.State.BossMode)
	if not normalized then return false end
	self.LocalAim=normalized
	if os.clock()-self.LastAimSend>=.075 then
		self.LastAimSend=os.clock();self.LastAim=normalized;self:Send("Aim",{Aim=normalized})
	end
	return true
end
function Client:AimDelta(x,y,depth)
	if type(x)~="number" or type(y)~="number" or type(depth)~="number" then return false end
	local a=self.LocalAim or self.State.LocalAim
	if not a then return false end
	return self:SetAim(a+Vector3.new(math.clamp(x,-1,1),math.clamp(y,-1,1),-math.clamp(depth,-1,1)))
end
function Client:_draw()
	local now=Workspace:GetServerTimeNow()
	local lag=math.clamp(now-(self.State.ServerTime or now),0,.15)
	local reduced=game:GetService("Players").LocalPlayer:GetAttribute("TT_ReducedMotion")==true
	for id,x in pairs(self.Visuals) do
		local e=x.Snapshot;local sp=Catalog.Get(e.SpeciesId)
		local p=e.Position+(e.Velocity or Vector3.zero)*lag
		local h=e.Heading or Vector3.new(0,0,-1)
		if h.Magnitude<.001 then h=Vector3.new(0,0,-1) end
		local basis=CFrame.lookAt(p,p+h)*CFrame.Angles(0,math.pi*.5,0)
		-- The authored mesh points along +X; runtime look frame is -Z.
		x.Model:PivotTo(basis);x.Highlight.Enabled=self.Selected==id
		local stalled=e.State=="STUNNED" or e.Claimed
		local phase=now*(sp.CruiseHz or 1.5)*math.pi*2
		local amp=stalled and .18 or e.State=="ACTIVE" and 1.35 or 1
		if reduced then amp*=.65 end
		for _,b in ipairs(x.Bones) do
			local a=math.sin(phase-b.Index*.78)*(b.Tail and .24 or .10)*amp
			b.Bone.Transform=CFrame.Angles(0,0,a)
		end
		local tel=e.Telegraph
		local t=x.Telegraph
		if tel and now<tel.EndsAt and Capture.FiniteVector(tel.Origin) and Capture.FiniteVector(tel.TargetPoint) then
			if tel.Kind=="Burst" or tel.Kind=="Sweep" then
				t.Shape=Enum.PartType.Ball;t.Size=Vector3.one*math.max(2,tel.Radius*2);t.CFrame=CFrame.new(tel.Origin);t.Transparency=.92
			elseif tel.Kind=="Ranged" and now>=tel.ActiveAt then
				local f=math.clamp((now-tel.ActiveAt)/math.max(.01,tel.EndsAt-tel.ActiveAt),0,1)
				t.Shape=Enum.PartType.Ball;t.Size=Vector3.one*.56;t.CFrame=CFrame.new(tel.Origin:Lerp(tel.TargetPoint,f));t.Transparency=.17
			elseif tel.Kind=="Escape" then
				t.Shape=Enum.PartType.Ball;t.Size=Vector3.one*.35;t.CFrame=CFrame.new(e.Position);t.Transparency=.3
			else
				local dest=tel.TargetPoint;local len=(dest-tel.Origin).Magnitude
				t.Shape=Enum.PartType.Block;t.Size=Vector3.new(.17,.17,math.max(.1,len));t.CFrame=CFrame.lookAt((dest+tel.Origin)*.5,dest);t.Transparency=.38
			end
		else t.Transparency=1 end
	end
	local v=self.State.Volume
	if self.State.Phase=="AIM" and self.LocalAim and self.O.VehicleState then
		local a=self.O.VehicleState()
		if a and a.Pose then v=Capture.ToWorld(a.Pose,self.LocalAim,Capture.Device(self.State.FrameId,self.State.BossMode)) end
	end
	if v and (self.State.Phase=="AIM" or self.State.Phase=="DEPLOY") then
		self.Volume.Size=v.Radius*2;self.Volume.CFrame=v.Pose;self.Volume.Transparency=.85
		self.Volume.Color=Color3.fromRGB(58,205,209)
		if self.State.Target and Capture.InVolume(v,(self.State.Target.AnchorPoint or self.State.Target.Position)) then self.Volume.Color=Color3.fromRGB(255,219,106) end
	else self.Volume.Transparency=1 end
	local target=self.State.Target
	local plate=target and target.AnchorPoint
	if plate and (target.State=="RECOVERY" or target.State=="STUNNED" or self.State.Phase=="TETHER") then
		self.Anchor.Size=Vector3.one*1.3;self.Anchor.CFrame=CFrame.new(plate);self.Anchor.Transparency=.25
	else self.Anchor.Transparency=1 end
	local actor=self.O.VehicleState and self.O.VehicleState()
	if self.State.Phase=="TETHER" and plate and actor and actor.Pose then
		local p=actor.Pose.Position;local delta=plate-p
		if delta.Magnitude>.05 then
			self.Tether.Size=Vector3.new(.11,.11,delta.Magnitude);self.Tether.CFrame=CFrame.lookAt((p+plate)*.5,plate)
			local t=self.State.Tether
			self.Tether.Color=t and t.State=="DANGER" and Color3.fromRGB(248,104,74) or t and t.State=="WARNING" and Color3.fromRGB(251,195,66) or Color3.fromRGB(81,224,191)
			self.Tether.Transparency=.13
		else self.Tether.Transparency=1 end
	else self.Tether.Transparency=1 end
end
function Client:Destroy()
	for _,c in ipairs(self.Links) do c:Disconnect() end
	table.clear(self.Links);for _,x in pairs(self.Visuals) do destroyVisual(x) end;table.clear(self.Visuals)
	self.Folder:Destroy()
end
return Client
