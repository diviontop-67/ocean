--!nonstrict
-- New local creature presentation and manual input adapter. Receipts are
-- rendered only from SubCaptureState; this controller never owns fish/rewards.
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local Workspace=game:GetService("Workspace")
local UIS=game:GetService("UserInputService")
local Gui=game:GetService("GuiService")
local Players=game:GetService("Players")
local function ownerKey() local p=Players.LocalPlayer;return p and (p:GetAttribute("TT_V12OwnerKey") or p.UserId) end
local shared=RS:WaitForChild("SubcaptureShared")
local Capture=require(shared:WaitForChild("CaptureRules"))
local Catalog=require(shared:WaitForChild("CreatureCatalog"))
local AquariumCatalog=require(RS:WaitForChild("AquariumShared"):WaitForChild("AquariumCatalog"))
local Motion=require(shared:WaitForChild("CreatureMotion"))
local ArtTemplates=require(shared:WaitForChild("CreatureArtTemplates"))
local ControlVfx=require(shared:WaitForChild("CreatureVfxClient"))
local EncounterVfx=require(shared:WaitForChild("CreatureReactionVfxClient"))
local EncounterVisualRules=require(shared:WaitForChild("CreatureReactionVfxRules"))
local Timing=require(shared:WaitForChild("CreatureVfxTiming"))
local ArcadeRules=require(shared:WaitForChild("ArcadeControlRules"))
local Pods=require(RS:WaitForChild("SubmarineShared"):WaitForChild("SubmarinePodPresentation"))
local Frustum=require(RS:WaitForChild("OverhaulWorldShared"):WaitForChild("VisualFrustum"))
local vrOK,VR=pcall(function()return game:GetService("VRService")end)
local renderSerial=0
local Client={}
Client.__index=Client
local function captureView(camera)
 local ok,vr=pcall(function()if vrOK and VR then return VR.VREnabled end;return nil end)
 return Frustum.Capture(camera,if ok then vr else nil)
end
local PALETTE={
	PEBBLEFIN={Color3.fromRGB(244,137,58),Color3.fromRGB(255,227,172),Color3.fromRGB(48,177,170)},
	DARTFIN={Color3.fromRGB(93,166,199),Color3.fromRGB(202,232,239),Color3.fromRGB(251,203,65)},
	BRISTLEBACK={Color3.fromRGB(236,94,66),Color3.fromRGB(255,191,110),Color3.fromRGB(31,120,122)},
	NEEDLEFIN={Color3.fromRGB(64,133,201),Color3.fromRGB(171,125,211),Color3.fromRGB(255,137,72)},
	ANCHORJAW={Color3.fromRGB(106,155,93),Color3.fromRGB(165,170,151),Color3.fromRGB(80,220,217)},
	GLOWGILL={Color3.fromRGB(83,75,166),Color3.fromRGB(168,212,231),Color3.fromRGB(103,255,207)},
 ZEBRAANGELFISH={Color3.fromRGB(222,223,213),Color3.fromRGB(239,236,220),Color3.fromRGB(28,32,38)},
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
	local zebra=id=="ZEBRAANGELFISH";local height=l*(zebra and 1.22 or oval and .53 or .32)
 local width=height*(zebra and .18 or .8)
	local body=makePart(m,"Body",Vector3.new(l*.68,height,width),CFrame.new(l*.05,0,0),pal[1],Enum.PartType.Ball)
	m.PrimaryPart=body
	makePart(m,"Belly",Vector3.new(l*.55,height*.5,if zebra then width*.82 else height*.66),CFrame.new(l*.03,-height*.18,0),pal[2],Enum.PartType.Ball)
	local tail=makePart(m,"Tail",Vector3.new(l*.25,height*.82,height*.19),CFrame.new(-l*.39,0,0),pal[3],Enum.PartType.Ball)
	for _,sign in ipairs({-1,1}) do
		makePart(m,"Eye",Vector3.new(height*.26,height*.26,height*.12),CFrame.new(l*.23,height*.11,sign*width*.425),Color3.fromRGB(15,32,47),Enum.PartType.Ball)
		makePart(m,"EyeGlint",Vector3.new(height*.08,height*.08,height*.07),CFrame.new(l*.23+height*.045,height*.14,sign*width*.50),Color3.fromRGB(255,255,255),Enum.PartType.Ball)
	end
 if zebra then
  for i=1,3 do makePart(m,"QA Zebra band",Vector3.new(l*.055,height*.70,width*.90),CFrame.new(l*(.22-i*.14),0,0),pal[3],Enum.PartType.Ball)end
 end
	for i=1,(id=="BRISTLEBACK" and 5 or id=="MIREMAW" and 8 or 1) do
		local x=l*.27-i*l*.45/(id=="MIREMAW" and 8 or 5)
		local h=id=="MIREMAW" and height*.32 or height*.24
		makePart(m,"Dorsal",Vector3.new(l*.1,h,height*.12),CFrame.new(x,height*.48,0),pal[3],Enum.PartType.Ball)
	end
	m:PivotTo(CFrame.new())
	return m,tail
end
local function cloneModel(source)
	local clone=source:Clone()
	if clone:IsA("Model") then return clone end
	local model=Instance.new("Model");clone.Parent=model;model.PrimaryPart=clone
	return model
end
local function makeSegments(folder,count,label)
	local out={}
	for i=1,count do
		local p=makePart(folder,label..i,Vector3.one*.08,CFrame.new(),Color3.fromRGB(255,199,83))
		p.Material=Enum.Material.Neon;p.Transparency=1;out[i]=p
	end
	return out
end
local function clearSegments(parts)
	for _,p in ipairs(parts or {}) do p.Transparency=1 end
end
local function drawArc(parts,center,right,up,radius,halfArc,width,color,alpha)
	if not parts then return end
	local n=#parts
	for i,p in ipairs(parts) do
		local a=-halfArc+(i-1)*2*halfArc/n;local b=-halfArc+i*2*halfArc/n
		local p1=center+radius*(right*math.cos(a)+up*math.sin(a))
		local p2=center+radius*(right*math.cos(b)+up*math.sin(b))
		p.Size=Vector3.new(width,width,math.max(.01,(p2-p1).Magnitude));p.CFrame=CFrame.lookAt((p1+p2)*.5,p2)
		p.Color=color;p.Transparency=1-alpha
	end
end
local function drawDashedGuide(parts,v)
	local n=#parts;local scale=Timing.GuidanceScale(true)
	for i,p in ipairs(parts) do
		local a=(i-1)*math.pi*2/n+.08;local b=i*math.pi*2/n-.08
		local p1=v.Center+v.Pose.RightVector*(v.Radius.X*scale*math.cos(a))+v.Pose.UpVector*(v.Radius.Y*scale*math.sin(a))
		local p2=v.Center+v.Pose.RightVector*(v.Radius.X*scale*math.cos(b))+v.Pose.UpVector*(v.Radius.Y*scale*math.sin(b))
		p.Size=Vector3.new(.045,.045,math.max(.012,(p2-p1).Magnitude));p.CFrame=CFrame.lookAt((p1+p2)*.5,p2)
		p.Color=Color3.fromRGB(172,222,232);p.Transparency=.42
	end
end
local function makeVisual(folder,e,library,lod,allowFallback)
	local sp=Catalog.Get(e.SpeciesId)
	local template,art=ArtTemplates.Resolve(library,sp.Model,lod)
	local model,tail
	if template then model=cloneModel(template) elseif allowFallback then model,tail=fallback(e.SpeciesId) else return nil end
	model.Name=e.Id
	for _,p in ipairs(model:GetDescendants()) do if p:IsA("BasePart") then basePart(p) end end
	local _,size=model:GetBoundingBox()
 local nativeLength=art and art.NativeLength or size.X
	if nativeLength>.05 then model:ScaleTo(model:GetScale()*e.Length/nativeLength) end
	model.Parent=folder;model:PivotTo(CFrame.new(e.Position))
	local rig=Motion.Bind(model,art)
	local parts={}
	for _,part in ipairs(model:GetDescendants()) do if part:IsA("BasePart") then table.insert(parts,part) end end
	local seed=0
	for i=1,#e.Id do seed=(seed*31+string.byte(e.Id,i))%997 end
	local hi=Instance.new("Highlight");hi.Name="SelectedFish";hi.FillTransparency=.85;hi.OutlineColor=Color3.fromRGB(255,222,104)
	hi.OutlineTransparency=.15;hi.DepthMode=Enum.HighlightDepthMode.Occluded;hi.Adornee=model;hi.Enabled=false;hi.Parent=model
	-- Attack cues share one bounded local pool rather than one permanent
	-- translucent volume (and arc segments) per visible creature.
	return {Model=model,Tail=tail,Rig=rig,Parts=parts,MotionPhase=seed/997*math.pi*2,Highlight=hi,Snapshot=e,LastSeen=0,Template=template~=nil,Art=art,LOD=lod}
end
local function destroyVisual(x)
	if x.Model then x.Model:Destroy() end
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
local function makePod(folder,row,templates,allowFallback)
	local sp=Catalog.Get(row.SpeciesId)
	if not sp or typeof(row.Pose)~="CFrame" then return nil end
	local template,art=ArtTemplates.Resolve(templates,sp.Model,2)
	local model
	if template then model=cloneModel(template) elseif allowFallback then model=fallback(row.SpeciesId) else return nil end
	model.Name="SecuredSpecimen_"..tostring(row.Slot)
	for _,p in ipairs(model:GetDescendants()) do if p:IsA("BasePart") then basePart(p) end end
	local _,size=model:GetBoundingBox()
	local maxLength=type(row.MaxLength)=="number" and math.clamp(row.MaxLength,.2,18) or row.Slot=="Boss" and 4.0 or 1.10
	local scale=maxLength*(Catalog.Scale(row.SizeClass)/1.18)/math.max(.05,art and art.NativeLength or size.X)
	if type(row.MaxHeight)=="number" then scale=math.min(scale,row.MaxHeight/math.max(.05,size.Y)) end
	if type(row.MaxWidth)=="number" then scale=math.min(scale,row.MaxWidth/math.max(.05,size.Z)) end
	model:ScaleTo(model:GetScale()*scale)
	model.Parent=folder;model:PivotTo(row.Pose*CFrame.Angles(0,math.pi*.5,0))
	local rig=Motion.Bind(model)
 return {Model=model,Rig=rig,SpeciesId=row.SpeciesId,SizeClass=row.SizeClass,Count=row.Count,Slot=row.Slot,OwnerUid=row.OwnerUid,Attachment=row.Attachment,LastRenderedPosition=row.Pose.Position}
end
local function finiteSnapshot(s)
	return type(s)=="table" and type(s.ServerTime)=="number" and s.ServerTime==s.ServerTime and math.abs(s.ServerTime)<math.huge and type(s.Phase)=="string"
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
 return ArtTemplates.Readiness(folder,Catalog.TemplateKeys(),false)
end
-- Actual source hash and native structure readiness is separately observable;
-- ordinary legacy art and Studio QA blockouts never count as the new artwork.
function Client.ValidateApprovedTemplates(folder)
 return ArtTemplates.Readiness(folder,Catalog.TemplateKeys(),true)
end
function Client.new(opts)
	assert(opts and opts.RequestRemote and opts.StateRemote,"Capture client remotes required")
	local valid,missing=Client.ValidateTemplates(opts.Templates)
	assert(valid or opts.AllowFallback==true,"Creature imports missing/unskinned: "..table.concat(missing,", "))
	local self=setmetatable({},Client)
	self.O=opts;self.Links={};self.Visuals={};self.PodVisuals={};self.RemoteRoots={};self.SonarBlips={};self.Sequence=0;self.Selected=nil;self.State={Phase="IDLE",ServerTime=0}
	self.LocalAim=nil;self.LastAimSend=0;self.LastAim=nil
	self.SelectionSerial=0;self.ExplicitSelection=nil;self.ManualSelection=nil
	self.LastClaimMarker=nil;self.PendingCaptureCue=nil;self.ReceiptCue=nil;self.SeenCaptureReceipts={}
	self.Folder=Instance.new("Folder");self.Folder.Name="TT_V12_CreaturePresentation";self.Folder.Parent=opts.Parent or Workspace
	self.Volume=makePart(self.Folder,"ExactCaptureVolume",Vector3.one,CFrame.new(),Color3.fromRGB(70,218,206),Enum.PartType.Ball)
	self.Volume.Material=Enum.Material.ForceField;self.Volume.Transparency=1
	self.Anchor=makePart(self.Folder,"MiremawPlate",Vector3.one,CFrame.new(),Color3.fromRGB(255,213,85),Enum.PartType.Ball);self.Anchor.Material=Enum.Material.Neon;self.Anchor.Transparency=1
 self.PlateLight=Instance.new("PointLight");self.PlateLight.Name="VerifiedMiremawPlateGlint"
 self.PlateLight.Color=Color3.fromRGB(255,190,85);self.PlateLight.Range=4.8;self.PlateLight.Brightness=.65
 self.PlateLight.Shadows=false;self.PlateLight.Enabled=false;self.PlateLight.Parent=self.Anchor
	self.Tether=makePart(self.Folder,"ContainmentTether",Vector3.one,CFrame.new(),Color3.fromRGB(83,221,183));self.Tether.Material=Enum.Material.Neon;self.Tether.Transparency=1
	self.SnapRing=makeSegments(self.Folder,12,"SnapWindowRing")
	self.GuideRing=makeSegments(self.Folder,10,"OptionalGuideOnly")
	self.SonarRing=makeSegments(self.Folder,12,"SonarPulse")
	self.ControlVfx=ControlVfx.new(self.Folder,{GetControlOrigin=opts.GetControlOrigin,GetOtherControlOrigin=opts.GetOtherControlOrigin or (opts.GetControlOrigin and function(uid,slot,vehicleId,cueId)return opts.GetControlOrigin(slot,uid,vehicleId,cueId)end),OnEffect=opts.OnControlEffect})
	self.EncounterVfx=EncounterVfx.new(self.Folder,{Mobile=UIS.TouchEnabled and not UIS.KeyboardEnabled})
	local link=opts.StateRemote.OnClientEvent:Connect(function(snapshot) self:_accept(snapshot) end);table.insert(self.Links,link)
	if opts.ResultRemote then table.insert(self.Links,opts.ResultRemote.OnClientEvent:Connect(function(ack)
		self:_acceptAck(ack)
	end)) end
	-- The vehicle camera commits at Camera + 1. Wake the actual current
 -- frustum after that update, not an unordered old RenderStepped pose.
 renderSerial+=1;self.RenderName="TT_V12CreaturePresentation_"..renderSerial
 Run:BindToRenderStep(self.RenderName,Enum.RenderPriority.Camera.Value+2,function()self:_draw()end)
	return self
end
function Client:_activeActor(candidate)
	local a=candidate or (self.O.VehicleState and self.O.VehicleState())
	if type(a)~="table" or (a.Phase~="Flight" and a.Phase~="Capture")
		or a.OwnerUserId~=ownerKey() or a.WorldSessionId~=Workspace:GetAttribute("TT_V12WorldSessionId")
		or type(a.ExpeditionId)~="string" or #a.ExpeditionId==0 or not Capture.Device(a.FrameId) then return nil end
	-- A removed/streamed-out carrier cannot own a visible local capture
	-- session. The repeated authoritative snapshots restore it when ready.
	if self.O.GetVehicleRoot and not self.O.GetVehicleRoot() then return nil end
	return a
end
function Client:_matches(s,a)
	a=a or self:_activeActor()
	return a~=nil and type(s)=="table" and s.SessionId==a.ExpeditionId
		and s.ExpeditionId==a.ExpeditionId and s.FrameId==a.FrameId
		and (s.WorldSessionId==nil or s.WorldSessionId==a.WorldSessionId)
end
function Client:_clearSession()
	self.State={Phase="IDLE",ServerTime=0,CaptureEnabled=false}
	self.Sequence=0;self.Selected=nil;self.ExplicitSelection=nil;self.ManualSelection=nil;self.LocalAim=nil;self.LastAim=nil;self.LastAimSend=0;self.LastError=nil
	self.LastBossMode=nil;self.LastAckSequence=0;self.LastSonarAt=nil;self.SonarScan=nil;self.LastSonarRigAt=nil;self.NextSonarRigTry=nil;self.LastRequestErrorSequence=nil
	self.LastClaimMarker=nil;self.PendingCaptureCue=nil;self.ReceiptCue=nil;self.SeenCaptureReceipts={}
	if self.EncounterVfx then self.EncounterVfx:Clear() end
	for id,x in pairs(self.Visuals) do destroyVisual(x);self.Visuals[id]=nil end
	for _,x in ipairs(self.SonarBlips) do x.Part:Destroy() end;table.clear(self.SonarBlips)
	clearSegments(self.SonarRing);clearSegments(self.SnapRing);clearSegments(self.GuideRing)
	for _,p in ipairs({self.Volume,self.Anchor,self.Tether}) do p.Transparency=1 end
 if self.PlateLight then self.PlateLight.Enabled=false end
	self.ControlVfx:Update({},Workspace:GetServerTimeNow(),true)
end
function Client:ObserveVehicle(candidate)
	local a=self:_activeActor(candidate)
	local expedition=a and a.ExpeditionId or nil
	if expedition~=self.ObservedExpedition then
		self.ObservedExpedition=expedition;self:_clearSession();self:_syncPods();self:_publish()
	end
	return a
end
function Client:_acceptAck(ack)
	if type(ack)~="table" or not self:_matches(self.State) or ack.SessionId~=self.State.SessionId
		or type(ack.Sequence)~="number" or ack.Sequence%1~=0 or ack.Sequence<1 or ack.Sequence>self.Sequence
		or ack.Sequence<=(self.LastAckSequence or 0) then return false end
	self.LastAckSequence=ack.Sequence
	if ack.Accepted==false then self.LastError=ack.Reason;self.LastRequestErrorSequence=ack.Sequence;self:_publish() end
	return true
end
function Client:_accept(s)
	local actor=self:ObserveVehicle()
	if not finiteSnapshot(s) then return false end
	if not actor then self:_syncPods();return false end
	-- SubState and SubCaptureState are separate remotes. Drop a capture
	-- packet received before its actual vehicle state; the server repeats
	-- current snapshots at 10 Hz. Never switch trip identity based on it.
	if not self:_matches(s,actor) or type(s.Sequence)~="number" or s.Sequence%1~=0 or s.Sequence<0 or s.Sequence>2147483647
		or (s.SessionId==self.State.SessionId and (s.ServerTime<self.State.ServerTime or s.Sequence<(self.State.Sequence or 0))) then return false end
	self.State=s;self.Sequence=math.max(self.Sequence,s.Sequence)
	if s.Phase~="AIM" or self.LastBossMode~=s.BossMode then self.LocalAim=s.LocalAim;self.LastAim=nil elseif not self.LocalAim then self.LocalAim=s.LocalAim end
	self.LastBossMode=s.BossMode
	if s.Target then
		if self.ExplicitSelection and self.ExplicitSelection.Id~=s.Target.Id then self.ExplicitSelection=nil end
  if self.ManualSelection and self.ManualSelection.Id~=s.Target.Id then self.ManualSelection=nil end
		self.Selected=s.Target.Id
	end
	local observed={}
	for _,e in ipairs(s.Creatures or {}) do
		local species=Catalog.Get(e.SpeciesId)
		if type(e.Id)=="string" and species and Capture.FiniteVector(e.Position) and e.State~="CAPTURED" then
			-- Restore the catalog fields omitted from live creature rows before
			-- publishing the snapshot to visuals, HUD and targeting.
			e.Name=species.Name
			e.Rarity=species.Rarity
			e.WaterType=species.WaterType
			e.Length=species.Length*Catalog.Scale(e.SizeClass)
			e.StaggerThreshold=species.StaggerThreshold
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
	if self.ExplicitSelection then
		local selected=self.Visuals[self.ExplicitSelection.Id]
		if self.Selected~=self.ExplicitSelection.Id or not selected or selected.Snapshot.Claimed==true then self.ExplicitSelection=nil end
	end
 if self.ManualSelection then
  local selected=self.Visuals[self.ManualSelection.Id]
  if self.Selected~=self.ManualSelection.Id or not selected or selected.Snapshot.Claimed==true then self.ManualSelection=nil end
 end
	self.LastError=nil;self.LastRequestErrorSequence=nil;self:_syncPods();self:_syncSonar(s)
	-- A visible pod celebration is strictly downstream of a confirmed durable
	-- receipt and the exact chamber used by an actual local retrieval. No
	-- visual success from the provisional closure, saving state or old trip.
	local result=s.Result
	if type(result)=="table" and result.Outcome=="Secured" and type(result.ReceiptId)=="string" and #result.ReceiptId>0 then
		self.SeenCaptureReceipts=self.SeenCaptureReceipts or {}
		if not self.SeenCaptureReceipts[result.ReceiptId] then
			self.SeenCaptureReceipts[result.ReceiptId]=true
			local m=self.LastClaimMarker
			if m and m.SessionId==s.SessionId and m.SpeciesId==result.SpeciesId then self.PendingCaptureCue={Result=result,Marker=m,Expires=s.ServerTime+.65}end
			self.LastClaimMarker=nil
		end
	elseif s.Phase=="IDLE" or s.Phase=="MISSED" or s.Phase=="CHALLENGE" then self.LastClaimMarker=nil end
	self:_publish();return true
end
function Client:_syncSonar(s)
 local now=Workspace:GetServerTimeNow()
 local actor=self:_activeActor();local scan=EncounterVisualRules.SonarWindow(s,now)
 if not self:_matches(s,actor)or now-s.ServerTime<-.20 or now-s.ServerTime>.70 then return end
 if s.SensorAvailable~=true or not scan or scan.At>s.ServerTime+.10 then
  self.SonarScan=nil;for _,x in ipairs(self.SonarBlips)do x.Part:Destroy()end;table.clear(self.SonarBlips)
  return
 end
 if self.LastSonarAt and scan.At<=self.LastSonarAt then return end
 scan.Trip=actor.ExpeditionId;scan.VehicleId=actor.VehicleId;scan.Generation=actor.Generation;scan.Owner=actor.OwnerUserId;scan.WorldSessionId=actor.WorldSessionId;scan.FrameId=actor.FrameId;scan.Rows={};scan.AudioHints={}
 self.LastSonarAt=scan.At;self.SonarScan=scan;self.NextSonarRigTry=nil
 for _,x in ipairs(self.SonarBlips) do x.Part:Destroy() end
 table.clear(self.SonarBlips)
 local mobile=UIS.TouchEnabled and not UIS.KeyboardEnabled
 -- Server final accepted response cap eight, desktop/mobile share identities.
 -- No independent re-query or exact fish position: these are anonymous bins.
 local specials=0
 local signals=type(s.Sonar)=="table"and s.Sonar or {}
 for i=1,math.min(8,#signals)do
  local echo=EncounterVisualRules.SonarEcho(signals[i],scan)
  if echo and now<echo.ExpiresAt then
   local special=echo.SignalKind=="Research"or echo.SignalKind=="Event"
   if special then if specials>=2 then continue end;specials+=1 end
   local threat=if special then (if echo.SignalKind=="Research"then "Research"else "Event")elseif ({Calm=true,Defensive=true,Elusive=true,Giant=true})[echo.Threat]then echo.Threat else "Signal"
   local size=if special then "Echo"elseif ({["Small signal"]=true,["Medium signal"]=true,["Large signal"]=true,["Giant signal"]=true})[echo.SizeHint]then echo.SizeHint else "Unknown"
   local color=echo.SignalKind=="Research"and Color3.fromRGB(239,219,144)or echo.SignalKind=="Event"and Color3.fromRGB(159,171,244)
    or threat=="Giant"and Color3.fromRGB(235,180,244)or threat=="Defensive"and Color3.fromRGB(255,190,92)or Color3.fromRGB(100,226,218)
   local pose=CFrame.new(echo.Position)*(special and CFrame.Angles(0,0,math.pi/4)or CFrame.new())
   local part=makePart(self.Folder,"ApproximateSonarSignal",Vector3.one*(special and .48 or .32),pose,color,special and Enum.PartType.Block or Enum.PartType.Ball)
   part.Material=Enum.Material.Neon;part.Transparency=1
   local label,gui
   if #self.SonarBlips<(mobile and 2 or 4)then
    gui=Instance.new("BillboardGui");gui.Name="SonarClue";gui.Adornee=part;gui.Size=UDim2.fromOffset(114,37);gui.StudsOffset=Vector3.new(0,.85,0);gui.AlwaysOnTop=false;gui.MaxDistance=135;gui.Enabled=false;gui.Parent=part
    label=Instance.new("TextLabel");label.Size=UDim2.fromScale(1,1);label.BackgroundColor3=Color3.fromRGB(17,43,58);label.BackgroundTransparency=.22;label.TextColor3=Color3.fromRGB(238,251,250);label.Font=Enum.Font.GothamMedium;label.TextSize=11
    label.Text=threat.." · ~"..tostring(math.floor(echo.Distance)).."m\n"..size
    label.Parent=gui;local round=Instance.new("UICorner");round.CornerRadius=UDim.new(0,7);round.Parent=label
   end
   table.insert(self.SonarBlips,{Part=part,Label=label,Gui=gui,ReturnAt=echo.ReturnAt,ExpiresAt=echo.ExpiresAt})
   table.insert(scan.Rows,{Position=echo.Position,SignalKind=echo.SignalKind,ReturnAt=echo.ReturnAt,ExpiresAt=echo.ExpiresAt})
   -- Keep existing generic accepted sonar cue semantics for audio without
   -- forwarding original Hint/Rarity or any contact coordinate to the HUD.
   table.insert(scan.AudioHints,{SignalKind=echo.SignalKind,Threat=threat,SizeHint=size})
  end
 end
end
-- A detached, owner-only projection of the very same accepted world blips.
-- Never read the distance-visible creature registry, raw sonar Hint/Rarity,
-- target identity, or an exact physical contact position. Pending returns
-- stay absent from map output until their original accepted return time.
function Client:_currentSonar(a,now)
 local s=self.State;local scan=self.SonarScan
 if not a or not self:_matches(s,a)or s.SensorAvailable~=true or type(scan)~="table"or type(now)~="number"or now~=now or math.abs(now)>1e12
  or scan.Trip~=a.ExpeditionId or scan.VehicleId~=a.VehicleId or scan.Generation~=a.Generation or scan.Owner~=a.OwnerUserId
  or scan.WorldSessionId~=a.WorldSessionId or scan.FrameId~=a.FrameId or s.SonarAt~=scan.At or now<scan.At-.10 or now>=scan.EndsAt then return nil end
 return scan
end
function Client:GetSonarProjection()
 local now=Workspace:GetServerTimeNow();local scan=self:_currentSonar(self:_activeActor(),now)
 if not scan then return nil end
 local rows={}
 for _,r in ipairs(scan.Rows or {})do
  if now>=r.ReturnAt and now<r.ExpiresAt then rows[#rows+1]={Position=r.Position,SignalKind=r.SignalKind,ReturnAt=r.ReturnAt,ExpiresAt=r.ExpiresAt} end
 end
 return {At=scan.At,Origin=scan.Origin,Range=scan.Range,EndsAt=scan.EndsAt,Trip=scan.Trip,VehicleId=scan.VehicleId,
  Generation=scan.Generation,Owner=scan.Owner,WorldSessionId=scan.WorldSessionId,Rows=rows}
end
local function appendPodRows(rows,root,uid)
 if not root then return end
 for _,slot in ipairs(Pods.Slots(root)) do
  local species=root:GetAttribute("TT_PodSpecies_"..slot)
  local size=root:GetAttribute("TT_PodSize_"..slot)
  local count=root:GetAttribute("TT_PodCount_"..slot)
  local pose,attachment=Pods.MarkerPose(root,slot)
  if attachment and Catalog.Get(species) and Catalog.ValidSize(size) and type(count)=="number" and count>=1 then
   table.insert(rows,{OwnerUid=uid,Slot=slot,SpeciesId=species,SizeClass=size,Count=count,Pose=pose,Attachment=attachment})
  end
 end
end
function Client:_syncPods()
	local myId=ownerKey()
	local rows=self.O.GetPodState and self.O.GetPodState() or nil
	if not rows and self.O.GetVehicleRoot then
		rows={};appendPodRows(rows,self.O.GetVehicleRoot(),myId)
	end
	rows=rows or {}
	-- Real replicated roots only; observer never reads another player's
	-- private profile. Public pod identity was authored by durable server
	-- ledger and exact imported specimen markers. Distance/cap bound clones.
	table.clear(self.RemoteRoots)
	local folder=Workspace:FindFirstChild("V12Submarines")
	local cam=Workspace.CurrentCamera
	if folder and cam then
		local candidates={}
		for _,model in ipairs(folder:GetChildren()) do
			local uid=model:GetAttribute("TT_V12OwnerUserId");local root=model:FindFirstChild("SubRoot")
			if type(uid)=="number" and uid~=myId and root and root:IsA("BasePart") then
				local distance=(root.Position-cam.CFrame.Position).Magnitude
				if distance<=90 then self.RemoteRoots[uid]=root;table.insert(candidates,{Uid=uid,Root=root,Distance=distance}) end
			end
		end
		table.sort(candidates,function(a,b)return a.Distance<b.Distance end)
		for _,c in ipairs(candidates) do appendPodRows(rows,c.Root,c.Uid) end
	end
	local seen={};local count=0
	local cap=UIS.TouchEnabled and not UIS.KeyboardEnabled and 18 or 28
 for _,row in ipairs(rows) do
  if type(row)=="table" and Catalog.Get(row.SpeciesId) and Catalog.ValidSize(row.SizeClass) then
   local uid=row.OwnerUid or myId
   local rowRoot=if uid==myId and self.O.GetVehicleRoot then self.O.GetVehicleRoot() else self.RemoteRoots[uid]
   local pose,attachment=Pods.MarkerPose(rowRoot,row.Slot)
   -- Even an optional local row provider must resolve the exact current
   -- authorized marker. Never use a guessed pose or phantom extra pod.
   if attachment and typeof(pose)=="CFrame" and type(row.Count)=="number" and row.Count>=1 then
    count+=1;if count>cap then break end
    row.OwnerUid=uid;row.Pose=pose;row.Attachment=attachment
    local key=tostring(uid).."/"..tostring(row.Slot);seen[key]=true
    local x=self.PodVisuals[key]
    if x and (x.SpeciesId~=row.SpeciesId or x.SizeClass~=row.SizeClass or x.Count~=row.Count) then Motion.Reset(x.Rig);x.Model:Destroy();x=nil end
    if not x then x=makePod(self.Folder,row,self.O.Templates,self.O.AllowFallback==true);self.PodVisuals[key]=x end
    if x then x.Attachment=attachment end
   end
  end
 end
	for key,x in pairs(self.PodVisuals) do if not seen[key] then Motion.Reset(x.Rig);x.Model:Destroy();self.PodVisuals[key]=nil end end
end
local function canEnterTarget(view,target,actor)
 if view.Phase~="IDLE"or not target or target.Claimed or (target.CaptureCooldownUntil or 0)>(view.ServerTime or 0)
  or not ((target.SpeciesId=="MIREMAW"and (view.LargePodCount or 0)<(view.LargePodCapacity or 0))
   or (target.SpeciesId~="MIREMAW"and (view.PodCount or 0)<(view.PodCapacity or 0)))then return false,nil end
 local mode=target.SpeciesId=="MIREMAW"and "Tether"or nil
 local d=actor and Capture.Device(actor.FrameId,mode)
 local point=target.AnchorPoint or target.Position
 if not d or not actor.Pose or not Capture.FiniteVector(point)then return false,nil end
 local limit=d.Reach+d.Radius.Magnitude+4
 return (point-actor.Pose.Position).Magnitude<=limit,limit
end
local function massFits(view,target,actor)
 if not target or not actor or view.CargoOverLimit==true or target.WaterType~=actor.WaterType then return false end
 local boss=target.SpeciesId=="MIREMAW"
 if boss and actor.FrameId~="KRAKEN-04"then return false end
 local mass=AquariumCatalog.SpecimenMassGrams(target.SpeciesId,target.SizeClass,1,nil)
 local used=if boss then view.LargePodMassKg else view.PodMassKg
 local cap=if boss then view.LargePodMassCapacityKg else view.PodMassCapacityKg
 if not mass or type(used)~="number"or used~=used or used<0 or used>1e9 or type(cap)~="number"or cap~=cap or cap<=0 or cap>1e9 then return false end
 -- The server's canonical mass is integer grams. DTO kg is a display
 -- representation of the same exact count, never a new client estimate.
 return math.floor(used*1000+.5)+mass<=math.floor(cap*1000+.5)
end
function Client:GetView()
	local view=table.clone(self.State)
 local actor=self:_activeActor()
 -- UI/audio state never receives raw accepted sonar rows carrying Hint.
 -- The timed chart provider has a separate strictly anonymous coordinate
 -- projection; audio only needs the already accepted generic cue classes.
 view.Sonar={}
 local scan=self:_currentSonar(actor,Workspace:GetServerTimeNow())
 if scan then for _,hint in ipairs(scan.AudioHints or {})do view.Sonar[#view.Sonar+1]=table.clone(hint)end end
 if actor and self:_matches(view,actor)then
  view.ActionScope={OwnerUserId=actor.OwnerUserId,WorldSessionId=actor.WorldSessionId,VehicleId=actor.VehicleId,Generation=actor.Generation,ExpeditionId=actor.ExpeditionId,FrameId=actor.FrameId}
 end
	local x=self.Selected and self.Visuals[self.Selected]
	view.SelectedTarget=x and x.Snapshot or nil
 local target=view.Target or view.SelectedTarget
 local visible=target and self:GetGuideVisibleTarget(target.Id)~=nil or false
 view.ManualTargetVisible=visible
 view.CanEnter=visible and canEnterTarget(view,view.SelectedTarget,actor)and massFits(view,view.SelectedTarget,actor)or false
	if type(view.Control)=="table"and type(view.Control.Slots)=="table"then
		view.Control=table.clone(view.Control);view.Control.Slots={}
		for _,slot in ipairs(self.State.Control.Slots) do
   if type(slot)~="table"then continue end
			local copy=table.clone(slot);local definition=ArcadeRules.Get(copy.WeaponId)
			copy.CanUseSelected=false
			if definition and target and actor and actor.Pose and visible and not target.Claimed then
				local offset=actor.Pose:PointToObjectSpace(target.AnchorPoint or target.Position)
				local dist=offset.Magnitude
				if dist>definition.Range or dist<.05 then copy.ContextReason="OutOfRange"
				elseif -offset.Z/dist<definition.Front then copy.ContextReason="FaceTarget"
				elseif target.State=="STUNNED" or target.State=="RESTRAINED" then copy.ContextReason="AlreadyExposed"
				else copy.CanUseSelected=true end
			else copy.ContextReason=if target then "TargetNotVisible" else "SelectTargetFirst" end
			table.insert(view.Control.Slots,copy)
		end
	end
	view.LocalAim=self.LocalAim or self.State.LocalAim
	view.LastRequestError=self.LastError
	view.LastRequestErrorSequence=self.LastRequestErrorSequence
	return view
end
function Client:_publish() if self.O.OnState then self.O.OnState(self:GetView()) end end
function Client:SelectTarget(id,explicit)
	local actor=self:_activeActor()
	if not self:_matches(self.State,actor) or self.State.Phase~="IDLE" then return false end
	local x=self.Visuals[id]
	if not x or x.Snapshot.Claimed then return false end
	self.Selected=id;self.ExplicitSelection=nil;self.ManualSelection=nil
	-- Only the explicit successful screen/controller pick can stamp this
	-- provenance. An automatically replicated Target must never soft-focus.
	if explicit==true and actor and type(actor.VehicleId)=="string"and #actor.VehicleId>0
		and type(actor.Generation)=="number"and actor.Generation>=1 and actor.Generation%1==0 then
		self.SelectionSerial=(self.SelectionSerial or 0)+1
		local token={Id=id,Serial=self.SelectionSerial,VehicleId=actor.VehicleId,Generation=actor.Generation,
			ExpeditionId=actor.ExpeditionId,WorldSessionId=actor.WorldSessionId,FrameId=actor.FrameId}
  self.ExplicitSelection=token;self.ManualSelection=token
	end
	self:_publish();return true
end
function Client:SelectAtScreenPoint(screen,coordinateSpace)
	if typeof(screen)~="Vector2" or not self:_matches(self.State) or self.State.Phase~="IDLE" then return false end
	if coordinateSpace~=nil and coordinateSpace~="Viewport" and coordinateSpace~="CoreUI" then return false end
	-- Touch InputObject.Position includes the Roblox GUI inset (CoreUI).
	-- Mouse GetMouseLocation and the gamepad camera centre use viewport pixels.
	-- Project in the caller's exact space; never offset the actual world ray.
	local coreUI=coordinateSpace=="CoreUI"
	local camera=Workspace.CurrentCamera;if not camera then return false end
	-- Same physical solid inclusion as authoritative ClearPath. Invisible
	-- carrier roots, fish cosmetics and noncollidable decor never obstruct
	-- a manual screen pick; actual rocks/terrain still do.
	local world=Workspace:FindFirstChild("TempestTideV12World")
	if not world then return false end
	local include={world};local terrain=Workspace:FindFirstChildOfClass("Terrain");if terrain then table.insert(include,terrain) end
	local params=RaycastParams.new();params.FilterType=Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances=include;params.IgnoreWater=true;params.RespectCanCollide=true
	local best,bestDistance=nil,math.huge
	for id,x in pairs(self.Visuals) do
		local p,onScreen
		if coreUI then p,onScreen=camera:WorldToScreenPoint(x.Snapshot.Position)
		else p,onScreen=camera:WorldToViewportPoint(x.Snapshot.Position)end
		if onScreen and p.Z>0 and not x.Snapshot.Claimed then
			local dist=(Vector2.new(p.X,p.Y)-screen).Magnitude
			local radius=math.clamp(x.Snapshot.Length/p.Z*camera.ViewportSize.Y*.44,28,78)
			if dist<=radius and dist<bestDistance then
				local delta=x.Snapshot.Position-camera.CFrame.Position
				local hit=Workspace:Raycast(camera.CFrame.Position,delta,params)
				if not hit or hit.Distance>=delta.Magnitude-.2 then best,bestDistance=id,dist end
			end
		end
	end
	return best and self:SelectTarget(best,true) or false
end
function Client:Send(action,extra)
	if not self:_matches(self.State) then return false end
	local p={Action=action,SessionId=self.State.SessionId}
	if self.State.Phase=="CHALLENGE"then
		if action=="ChallengeHold"then
			local c=self.State.Challenge
			if type(c)~="table"or type(extra)~="table"or type(c.Id)~="string"or #c.Id<1 or #c.Id>128
				or extra.ChallengeId~=c.Id or type(extra.Held)~="boolean"then return false end
			for k in pairs(extra)do if k~="ChallengeId"and k~="Held"then return false end end
			p.ChallengeId=c.Id;p.Held=extra.Held
		elseif action~="Cancel"then return false
		else if type(extra)=="table"and next(extra)~=nil then return false end end
	elseif action=="ChallengeHold"then return false
	elseif action=="DeployLure"then
		local actor=self:_activeActor();local id=type(extra)=="table"and extra.SpeciesId
		local sp=type(id)=="string"and Catalog.Get(id)
		local ready=self.State.LureReadyAt
		if not actor or actor.Phase~="Flight"or self.State.Phase~="IDLE"or not sp or sp.Boss
		 or type(self.State.LureRecipes)~="table"or self.State.LureRecipes[id]~=true
		 or type(ready)~="number"or ready~=ready or ready<0 or ready>Workspace:GetServerTimeNow()then return false end
		for k in pairs(extra)do if k~="SpeciesId"then return false end end
		p.SpeciesId=id
	else
		for k,v in pairs(extra or {}) do if k=="TargetId" or k=="Aim" or k=="Intent" or k=="Slot" then p[k]=v end end
	end
	if action=="Enter" then
		if not self.Selected or not self:GetView().CanEnter then return false end
		p.TargetId=self.Selected
	elseif action=="Grab" then p.Aim=self.LocalAim or self.State.LocalAim
	elseif action=="Control" and p.Intent~="Release" then p.TargetId=self.State.Target and self.State.Target.Id or self.Selected;if not p.TargetId then return false end end
	self.Sequence+=1;p.Sequence=self.Sequence
	self.O.RequestRemote:FireServer(p);return true,p.Sequence
end
function Client:SetAim(wanted)
	if not self:_matches(self.State) or self.State.Phase~="AIM" then return false end
	local normalized=clampAim(self.State.FrameId,wanted,self.State.BossMode)
	if not normalized then return false end
	self.LocalAim=normalized
	-- An idle gamepad runs the aim adapter every frame. Never send a
	-- redundant unchanged reticle (or consume the shared action budget).
	-- A manual Grab always carries the exact latest local aim.
	if (not self.LastAim or (normalized-self.LastAim).Magnitude>.005) and os.clock()-self.LastAimSend>=.11 then
		self.LastAimSend=os.clock();self.LastAim=normalized;self:Send("Aim",{Aim=normalized})
	end
	return true
end
function Client:AimDelta(x,y,depth)
	if type(x)~="number" or type(y)~="number" or type(depth)~="number" then return false end
	local a=self.LocalAim or self.State.LocalAim
	if not a then return false end
	local gain=self.State.ActiveAbility=="SteadyGrip" and .66 or 1
	if self.State.FrameId=="GUPPY-01" then gain/=math.clamp(self.State.RoleScale or 1,1,1.26) end
	return self:SetAim(a+gain*Vector3.new(math.clamp(x,-1,1),math.clamp(y,-1,1),-math.clamp(depth,-1,1)))
end
local function directMarker(root,name)
 if not root or not root.Parent then return nil end
 local found=nil
 for _,a in ipairs(root:GetChildren())do if a.Name==name and a:IsA("Attachment")then if found then return nil end;found=a end end
 return found
end
local function clearVisualLine(a,b)
 if not Capture.FiniteVector(a)or not Capture.FiniteVector(b)then return false end
 local d=b-a;if d.Magnitude<.05 then return false end
 local world=Workspace:FindFirstChild("TempestTideV12World");if not world then return false end
 local include={world};local terrain=Workspace:FindFirstChildOfClass("Terrain");if terrain then table.insert(include,terrain)end
 local params=RaycastParams.new();params.FilterType=Enum.RaycastFilterType.Include;params.FilterDescendantsInstances=include;params.IgnoreWater=true;params.RespectCanCollide=true
 local hit=Workspace:Raycast(a,d,params);return not hit or hit.Distance>=d.Magnitude-.12
end
-- Explicitly selected, presently visible, same-trip focus candidate only.
-- The camera can disable this provider without spending a single raycast.
-- This does not pick a target, aim, move, steer, grant or send input.
function Client:GetVisibleFocus(allowed)
 local token=self.ExplicitSelection
 local function retire()self.ExplicitSelection=nil;return nil end
 if not token then return nil end
 if allowed==false then return retire()end
 local actor=self:_activeActor();local s=self.State
 if not self:_matches(s,actor)or s.Phase~="IDLE"or actor.Phase~="Flight"
  or self.Selected~=token.Id or actor.VehicleId~=token.VehicleId or actor.Generation~=token.Generation
  or actor.ExpeditionId~=token.ExpeditionId or actor.WorldSessionId~=token.WorldSessionId or actor.FrameId~=token.FrameId then return retire()end
 local x=self.Visuals[token.Id];local e=x and x.Snapshot
 if not x or not e or e.Id~=token.Id or e.Claimed or e.State=="CAPTURED"or e.State=="QUARANTINED"
  or not x.Model or x.Model.Parent~=self.Folder or (not x.Template and not self.O.AllowFallback) then return retire()end
 local now=Workspace:GetServerTimeNow()
 if type(x.LastSeen)~="number"or x.LastSeen~=x.LastSeen or type(s.ServerTime)~="number"or s.ServerTime~=s.ServerTime
  or type(now)~="number"or now~=now or math.abs(now)>1e12
  or now-x.LastSeen>.45 or now-x.LastSeen<-.20 or now-s.ServerTime>.45 or now-s.ServerTime<-.20 then return retire()end
 local eligible,limit=canEnterTarget(s,e,actor)
 if not eligible or not limit then return retire()end
 local cam=Workspace.CurrentCamera;local root=self.O.GetVehicleRoot and self.O.GetVehicleRoot()
 if not cam or not root or not root.Parent or not root:IsA("BasePart")or root.Name~="SubRoot"
  or root.Parent:GetAttribute("TT_V12VehicleId")~=actor.VehicleId
  or root.Parent:GetAttribute("TT_V12OwnerUserId")~=actor.OwnerUserId then return retire()end
 local realVisible=false
 for _,p in ipairs(x.Parts or {})do
  if p.Parent and p.Transparency<.98 and p.LocalTransparencyModifier<.98 then realVisible=true;break end
 end
 if not realVisible then return retire()end
 local ok,pivot=pcall(function()return x.Model:GetPivot()end)
 local pos=ok and typeof(pivot)=="CFrame"and pivot.Position or nil
 if not Capture.FiniteVector(pos)or (pos-actor.Pose.Position).Magnitude>limit then return retire()end
 local p,onScreen=cam:WorldToViewportPoint(pos)
 if not onScreen or not Capture.FiniteVector(p)or p.Z<=0 then return retire()end
 -- Both actual view and vehicle must have a clear line to the actual
 -- displayed fish; no focus on hidden, through-cover or stale positions.
 if not clearVisualLine(cam.CFrame.Position,pos)or not clearVisualLine(root.CFrame.Position,pos)then return retire()end
 return {Id=token.Id,SelectionSerial=token.Serial,WorldSessionId=token.WorldSessionId,ExpeditionId=token.ExpeditionId,
  VehicleId=token.VehicleId,Generation=token.Generation,FrameId=token.FrameId,Position=pos,ServerTime=x.LastSeen,
  RangeLimit=limit,Eligible=true,Visible=true}
end
-- Exact manually selected *currently displayed* fish only. Read-only;
-- disabling soft focus never invalidates the separate manual pick. No
-- automatic target, no offscreen edge/through-rock world guide, and no
-- raw distance-visible registry location. AIM may use the same manual ID.
function Client:GetGuideVisibleTarget(id)
 local token=self.ManualSelection;local a=self:_activeActor();local s=self.State
 if type(id)~="string"or not token or token.Id~=id or self.Selected~=id or not a or typeof(a.Pose)~="CFrame"or not Capture.FiniteVector(a.Pose.Position)or not self:_matches(s,a)
  or a.VehicleId~=token.VehicleId or a.Generation~=token.Generation or a.ExpeditionId~=token.ExpeditionId
  or a.WorldSessionId~=token.WorldSessionId or a.FrameId~=token.FrameId
  or not(s.Phase=="IDLE"and a.Phase=="Flight"or s.Phase=="AIM"and a.Phase=="Capture"and s.Target and s.Target.Id==id)then return nil end
 local x=self.Visuals[id];local e=x and x.Snapshot
 if not x or not e or e.Id~=id or e.Claimed==true or e.State=="CAPTURED"or e.State=="QUARANTINED"
  or e.WaterType~=a.WaterType or not x.Model or x.Model.Parent~=self.Folder or not(x.Template or self.O.AllowFallback==true)then return nil end
 local now=Workspace:GetServerTimeNow()
 if type(now)~="number"or now~=now or math.abs(now)>1e12 or type(x.LastSeen)~="number"or x.LastSeen~=x.LastSeen or type(s.ServerTime)~="number"or s.ServerTime~=s.ServerTime
  or now-x.LastSeen>.45 or now-x.LastSeen<-.20 or now-s.ServerTime>.45 or now-s.ServerTime<-.20 then return nil end
 local root=self.O.GetVehicleRoot and self.O.GetVehicleRoot();local cam=Workspace.CurrentCamera
 if not root or not root.Parent or not root:IsA("BasePart")or root.Name~="SubRoot"or not cam
  or root.Parent:GetAttribute("TT_V12VehicleId")~=a.VehicleId or root.Parent:GetAttribute("TT_V12OwnerUserId")~=a.OwnerUserId then return nil end
 local present=false
 for _,p in ipairs(x.Parts or {})do if p.Parent and p.Transparency<.98 and p.LocalTransparencyModifier<.98 then present=true;break end end
 if not present then return nil end
 local ok,pivot=pcall(function()return x.Model:GetPivot()end);local pos=ok and typeof(pivot)=="CFrame"and pivot.Position or nil
 if not Capture.FiniteVector(pos)or (pos-a.Pose.Position).Magnitude>115 then return nil end
 local projection,onScreen=cam:WorldToViewportPoint(pos)
 if not onScreen or not Capture.FiniteVector(projection)or projection.Z<=0 then return nil end
 local contact=e.AnchorPoint or e.Position
 if not Capture.FiniteVector(contact)or not clearVisualLine(cam.CFrame.Position,pos)or not clearVisualLine(root.CFrame.Position,contact)then return nil end
 return pos
end
local function claimRootMatches(root,window,actor,localOwnerId)
 if not root or not root.Parent or not root:IsA("BasePart")or root.Name~="SubRoot"then return false end
 local model=root.Parent
 if model:FindFirstChild("SubRoot")~=root or model:GetAttribute("TT_V12OwnerUserId")~=window.Owner
  or model:GetAttribute("TT_V12VehicleId")~=window.VehicleId or model:GetAttribute("TT_V12FrameId")~=window.FrameId then return false end
 local expedition=model:GetAttribute("TT_V12VisualExpeditionId")
 if window.Owner==localOwnerId then
  return actor~=nil and actor.Phase=="Capture"and actor.OwnerUserId==window.Owner and actor.VehicleId==window.VehicleId
   and actor.ExpeditionId==window.SessionId and actor.FrameId==window.FrameId and (expedition==nil or expedition==window.SessionId)
 end
 return model:GetAttribute("TT_V12Phase")=="Capture"and expedition==window.SessionId
end
function Client:_draw()
	-- Defensive same-frame cleanup if the physical carrier disappears
	-- before the next replicated vehicle event.
	self:ObserveVehicle()
	local now=Workspace:GetServerTimeNow()
	local lag=math.clamp(now-(self.State.ServerTime or now),0,.15)
	local player=Players.LocalPlayer;local osOk,osReduced=pcall(function()return Gui.ReducedMotionEnabled end)
	local reduced=(osOk and osReduced==true) or player:GetAttribute("TT_ReducedMotion")==true
	local reactionRows={};local owner=ownerKey();local cam=Workspace.CurrentCamera
	local eye=cam and cam.CFrame.Position or nil;local view=captureView(cam)
	local freshEncounter=type(self.State.ServerTime)=="number" and now-self.State.ServerTime<=.55 and now-self.State.ServerTime>=-.20
	local actor=self.O.VehicleState and self.O.VehicleState()
	local bossContainmentCue=nil
	for id,x in pairs(self.Visuals) do
		local e=x.Snapshot;local sp=Catalog.Get(e.SpeciesId)
		local p=e.Position+(e.Velocity or Vector3.zero)*lag
		local h=e.Heading or Vector3.new(0,0,-1)
		if h.Magnitude<.001 then h=Vector3.new(0,0,-1) end
		local displayed=p
		local alpha=0;local acceptedTransfer=false
		local window=if freshEncounter then EncounterVisualRules.TransferWindow(e,now)else nil
		if window then
			acceptedTransfer=true
			local root=if window.Owner==owner and self.O.GetVehicleRoot then self.O.GetVehicleRoot() else self.RemoteRoots[window.Owner]
			local validRoot=claimRootMatches(root,window,actor,owner)
			local markers=nil
			if validRoot then
				-- Optional actual native moving contact. No inferred net,
				-- end effector, or geometry from a missing artist marker.
				if type(self.O.GetCaptureMarkers)=="function"then
					local ok,m=pcall(self.O.GetCaptureMarkers,root,window.VehicleId,window.Owner)
					if ok and type(m)=="table"then markers=m end
				end
				-- Only the real winning retrieval pins a future durable
				-- pod receipt cue. Its socket is not a visible travel path.
				local prior=x.ClaimMarker
				if window.Owner==owner and self.LastClaimMarker and self.LastClaimMarker.ClaimAt==window.ClaimAt
					and self.LastClaimMarker.SessionId==window.SessionId and self.LastClaimMarker.VehicleId==window.VehicleId then prior=self.LastClaimMarker end
				local marker=EncounterVisualRules.PinClaimMarker(prior,root,window.ClaimAt,window.Owner,e.SpeciesId,window.SessionId,Pods.MarkerPose,Pods.NextEmpty,window.VehicleId)
				x.ClaimMarker=marker
				if marker and window.Owner==owner then self.LastClaimMarker=marker end
			end
			local pose=EncounterVisualRules.TransferPose(e,window,markers,reduced)
			if pose then
				displayed=pose.Position;h=pose.Heading;alpha=pose.Alpha
				x.LastTransfer={ClaimAt=window.ClaimAt,Owner=window.Owner,VehicleId=window.VehicleId,SessionId=window.SessionId,
					Position=displayed,Heading=h,Alpha=alpha}
			end
			if window.Owner==owner and e.SpeciesId=="MIREMAW"and validRoot and Capture.FiniteVector(e.AnchorPoint)then
				bossContainmentCue={Position=e.AnchorPoint,Progress=window.Fraction}
			end
		elseif not freshEncounter and e.Claimed==true and e.ClaimStage=="Retrieving" then
			-- Never advance a stale transfer on the client clock, and never
			-- repin it to an old/replaced carrier. Hold only its last exact
			-- accepted cosmetic state until authoritative visibility returns.
			local last=x.LastTransfer
			if last and last.ClaimAt==e.ClaimAt and last.Owner==e.ClaimOwner and last.VehicleId==e.ClaimVehicleId and last.SessionId==e.ClaimExpeditionId then
				displayed=last.Position;h=last.Heading;alpha=last.Alpha;acceptedTransfer=true
			end
		else
			-- Exclusive pre-skill stabilization and errors/releases are
			-- deliberately still-visible real fish, not provisional captures.
			x.LastTransfer=nil;x.ClaimMarker=nil
		end
		local hidden=alpha>=.99
  local reacted=type(e.ReactionUntil)=="number" and now<e.ReactionUntil
  local fleeing=type(e.FleeUntil)=="number"and e.FleeUntil>now
  -- Only an uneventful ordinary cruise can sleep. All explicit targets,
  -- current selection, boss, claim/transfer, warning/attack/hold/recovery,
  -- escape, reaction, and event presentation retain their original rate.
  -- Keep actual old rendered bound as well as current extrapolated one:
  -- never leave a stale pose where it has entered the new camera view.
  local protected=not freshEncounter or e.SpeciesId=="MIREMAW"or self.Selected==id or (self.State.Target and self.State.Target.Id==id)
   or e.Claimed==true or acceptedTransfer or e.State~="CRUISE"or e.Telegraph~=nil or e.Hold~=nil or e.BossBeat~=nil
   or reacted or fleeing or e.EventCue~=nil or x.LastAppliedAlpha~=alpha
  local radius=x.Rig and x.Rig.VisualRadius
  local asleep=not protected and Frustum.CanSleep(view,displayed,radius,x.DisplayedPosition,radius)
  -- Build the same accepted cue row once. Only a real, explicitly
  -- verified optional giant rig can consume the extra pose; all ordinary
  -- fish and legacy rigs keep their existing tick/operation budgets.
  local row=nil;local bossPose=nil
  local usesExtras=x.Rig and x.Rig.ExtraEntries and #x.Rig.ExtraEntries>0
  if e.SpeciesId=="MIREMAW"and usesExtras then
   if freshEncounter and not hidden then row=EncounterVisualRules.Describe(e,now,owner,eye,displayed,actor)end
   bossPose=Motion.BossPose(e.State,row,freshEncounter,acceptedTransfer)
  end
  if not asleep then
   local basis=CFrame.lookAt(displayed,displayed+h)*CFrame.Angles(0,math.pi*.5,0)
   x.Model:PivotTo(basis);x.DisplayedPosition=displayed
   local ratio=(e.Velocity and e.Velocity.Magnitude or 0)/math.max(.1,sp.Speed)
   Motion.Apply(x.Rig,e.SpeciesId,now,x.MotionPhase,acceptedTransfer and "CAPTURE" or fleeing and "ESCAPE" or e.State,ratio,reduced,reacted,x.LOD==0 and 30 or x.LOD==1 and 18 or 12,bossPose)
  end
  -- Cleanup and accepted presentation state are not culled. Avoid writing
  -- unchanged cosmetics on every frame, even for an awake fish.
  if not asleep or x.LastAppliedAlpha~=alpha then
   for _,part in ipairs(x.Parts) do if part.LocalTransparencyModifier~=alpha then part.LocalTransparencyModifier=alpha end end
  end
  x.LastAppliedAlpha=alpha
  local highlight=not hidden and (self.Selected==id or e.EventCue=="GlowMarkings" or e.State=="TELL" or e.State=="STUNNED" or reacted)
  local color=e.State=="TELL" and Color3.fromRGB(255,165,67) or e.State=="STUNNED" and Color3.fromRGB(99,237,213) or self.Selected==id and Color3.fromRGB(255,222,104) or Color3.fromRGB(124,247,210)
  if x.Highlight.Enabled~=highlight then x.Highlight.Enabled=highlight end
  if x.Highlight.OutlineColor~=color then x.Highlight.OutlineColor=color end
  if x.Highlight.FillTransparency~=.94 then x.Highlight.FillTransparency=.94 end
		if freshEncounter and not hidden then
			if not usesExtras or e.SpeciesId~="MIREMAW"then row=EncounterVisualRules.Describe(e,now,owner,eye,displayed,actor)end
			if row then
				if row.Mode=="HOLDING" then
					local root=if row.HoldOwner==owner and self.O.GetVehicleRoot then self.O.GetVehicleRoot()else self.RemoteRoots[row.HoldOwner]
					-- A held owner key alone is not enough: an old attack must
					-- never latch to a replacement vehicle or a new expedition.
					local model=root and root.Parent
					if root and root:IsA("BasePart")and model and row.HoldId and row.HoldVehicleId and row.HoldExpeditionId
					 and model:FindFirstChild("SubRoot")==root and model:GetAttribute("TT_V12OwnerUserId")==row.HoldOwner
					 and model:GetAttribute("TT_V12VehicleId")==row.HoldVehicleId and model:GetAttribute("TT_V12VisualExpeditionId")==row.HoldExpeditionId then
						if row.HoldOwner~=owner or (actor and actor.VehicleId==row.HoldVehicleId and actor.ExpeditionId==row.HoldExpeditionId)then
							row.Latch=EncounterVisualRules.RootSurface(root.CFrame,root.Size,row.Origin)
						end
					end
					if not row.Latch or not clearVisualLine(row.Origin,row.Latch)then row.Latch=nil end
				end
				table.insert(reactionRows,row)
			end
		end
	end
	local pending=self.PendingCaptureCue
	if pending then
		local marker=pending.Marker;local root=self.O.GetVehicleRoot and self.O.GetVehicleRoot()
		if now>=pending.Expires or root~=marker.Root or not root or not root.Parent then self.PendingCaptureCue=nil
		else
			local pose,attachment=Pods.MarkerPose(root,marker.Slot)
			-- Public pod presence is only authored from durable server profile.
			if typeof(pose)=="CFrame" and attachment==marker.Attachment and root:GetAttribute("TT_PodSpecies_"..marker.Slot)==pending.Result.SpeciesId then
				self.ReceiptCue={Result=pending.Result,Marker=marker,Started=now};self.PendingCaptureCue=nil
			end
		end
	end
	local cue=self.ReceiptCue
	if cue then
		local marker=cue.Marker;local root=self.O.GetVehicleRoot and self.O.GetVehicleRoot()
		local pose,attachment
		if root==marker.Root then pose,attachment=Pods.MarkerPose(root,marker.Slot)end
		local row=if attachment==marker.Attachment then EncounterVisualRules.Receipt(cue.Result,pose,cue.Started,now)else nil
		if row then table.insert(reactionRows,row)else self.ReceiptCue=nil end
	end
	if freshEncounter and actor and self:_matches(self.State,actor) then
		local lure=EncounterVisualRules.LureRow(self.State.Lure,actor,now,eye)
		if lure then table.insert(reactionRows,lure)end
	end
	self.EncounterVfx:Update(reactionRows,now,reduced)
	clearSegments(self.SonarRing)
	local scan=self.SonarScan
	if scan and (not actor or not self:_matches(self.State,actor)or self.State.SensorAvailable~=true or scan.Trip~=actor.ExpeditionId or scan.VehicleId~=actor.VehicleId
		or scan.Generation~=actor.Generation or scan.Owner~=actor.OwnerUserId or scan.WorldSessionId~=actor.WorldSessionId or scan.FrameId~=actor.FrameId)then
		self.SonarScan=nil;scan=nil;for _,x in ipairs(self.SonarBlips)do x.Part:Destroy()end;table.clear(self.SonarBlips)
	end
	if scan and now<scan.At+.95 then
		local pulse=(now-scan.At)/.95
		if pulse>=0 and pulse<1 then
			drawArc(self.SonarRing,scan.Origin,Vector3.xAxis,Vector3.zAxis,math.max(.45,scan.Range*pulse),math.pi,.055,Color3.fromRGB(99,225,236),.30*(1-pulse))
			-- Retry only for the same still-fresh accepted scan while an actual
			-- native rig streams in. A missing marker never creates a tool.
			if self.O.OnAcceptedSonar and self.LastSonarRigAt~=scan.At and now>=(self.NextSonarRigTry or 0)then
				self.NextSonarRigTry=now+.10
				local root=self.O.GetVehicleRoot and self.O.GetVehicleRoot()
				if root and self.O.OnAcceptedSonar(root,actor,scan.At)==true then self.LastSonarRigAt=scan.At end
			end
		end
	end
	for i=#self.SonarBlips,1,-1 do
		local x=self.SonarBlips[i];local left=x.ExpiresAt-now
		if left<=0 then x.Part:Destroy();table.remove(self.SonarBlips,i)
		elseif now<x.ReturnAt then x.Part.Transparency=1;if x.Gui then x.Gui.Enabled=false end
		else
			local fade=math.clamp(1-left,0,1);x.Part.Transparency=.15+.80*fade
			if x.Gui then x.Gui.Enabled=true end
			if x.Label then x.Label.TextTransparency=fade;x.Label.BackgroundTransparency=.22+.78*fade end
		end
	end
	if scan and now>=scan.EndsAt then self.SonarScan=nil end
	local v=self.State.Volume
	clearSegments(self.SnapRing);clearSegments(self.GuideRing)
	if self.State.Phase=="AIM" and self.LocalAim and self.O.VehicleState then
		local a=self.O.VehicleState()
		if a and a.Pose then v=Capture.ToWorld(a.Pose,self.LocalAim,Capture.Device(self.State.FrameId,self.State.BossMode),self.State.ActiveAbility,self.State.RoleScale) end
	end
	if v and (self.State.Phase=="AIM" or self.State.Phase=="DEPLOY") then
		self.Volume.Size=v.Radius*2;self.Volume.CFrame=v.Pose;self.Volume.Transparency=.85
		self.Volume.Color=Color3.fromRGB(58,205,209)
		if self.State.Phase=="AIM" and player:GetAttribute("TT_SubAimAssist")==true then drawDashedGuide(self.GuideRing,v) end
		if self.State.FrameId=="MANTA-02" and self.State.Phase=="AIM" and self.State.Target then
			local deploy=Capture.Device("MANTA-02").Deploy/math.clamp(self.State.RoleScale or 1,1,1.26)
			if self.State.ActiveAbility=="FlashSnap" then deploy*=.68 end
			local prediction=self.State.Target.Position+(self.State.Target.Velocity or Vector3.zero)*deploy
			local likely,q=Capture.InVolume(v,prediction)
			-- Predictive timing guide only. Actual fish can change position
			-- before closure, so the server still decides exact contact.
			local radius=math.max(v.Radius.X,v.Radius.Y)*(1+.30*math.clamp(q,0,2))
			drawArc(self.SnapRing,self.State.Target.Position,v.Pose.RightVector,v.Pose.UpVector,radius,math.pi,.055,likely and Color3.fromRGB(255,220,110) or Color3.fromRGB(188,231,247),.64)
		elseif self.State.FrameId=="MANTA-02" and self.State.Phase=="DEPLOY" then
			local start=self.State.PhaseStartedAt or self.State.ServerTime
			local progress=math.clamp((now-start)/math.max(.015,self.State.PhaseEndsAt-start),0,1)
			local radius=math.max(v.Radius.X,v.Radius.Y)*(1.38-.38*progress)
			drawArc(self.SnapRing,v.Center,v.Pose.RightVector,v.Pose.UpVector,radius,math.pi,.09,Color3.fromRGB(253,219,109),.83)
		end
		if self.State.Target and Capture.InVolume(v,(self.State.Target.AnchorPoint or self.State.Target.Position)) then self.Volume.Color=Color3.fromRGB(255,219,106) end
	else self.Volume.Transparency=1 end
 for key,x in pairs(self.PodVisuals) do
  local root=x.Attachment and x.Attachment.Parent
  local pose,attachment=Pods.MarkerPose(root,x.Slot)
  if attachment==x.Attachment and typeof(pose)=="CFrame" then
   -- Actual attachment identity and cleanup stay evaluated each frame.
   -- Local cargo and the giant capsule are always awake; distant remote
   -- pod cosmetics may sleep only with both actual poses proven outside.
   local radius=x.Rig and x.Rig.VisualRadius
   local asleep=type(x.OwnerUid)=="number"and x.OwnerUid~=owner and x.SpeciesId~="MIREMAW"
    and Frustum.CanSleep(view,pose.Position,radius,x.LastRenderedPosition,radius)
   if not asleep then
    x.Model:PivotTo(pose*CFrame.Angles(0,math.pi*.5+math.sin(now*.7)*.13,0));x.LastRenderedPosition=pose.Position
    Motion.Apply(x.Rig,x.SpeciesId,now,0,"POD",.5,reduced,false,18)
   end
  else
   -- Optional rank/grade changed or exact imported marker streamed out.
   -- Never leave a visible specimen floating at old world coordinates.
   Motion.Reset(x.Rig);x.Model:Destroy();self.PodVisuals[key]=nil
  end
 end
	local effects={}
	for _,fx in ipairs(self.State.Control and self.State.Control.Effects or {}) do table.insert(effects,fx) end
	for _,fx in ipairs(self.State.NearbyControlEffects or {}) do table.insert(effects,fx) end
	self.ControlVfx:Update(effects,now,reduced)
	local target=self.State.Target
	local plate=target and target.AnchorPoint
	if bossContainmentCue and bossContainmentCue.Progress<.93 and self.State.Phase=="RETRIEVING"then
		-- Local accepted final containment cue at the true plate; no new
		-- collision volume or success flash. Reuse the existing ring set.
		local q=bossContainmentCue.Progress
		drawArc(self.SnapRing,bossContainmentCue.Position,Vector3.xAxis,Vector3.zAxis,1.7+1.4*q,math.pi,.08,Color3.fromRGB(100,210,231),.56*(1-q))
	end
 local plateGlow=false
	if plate and target.Claimed~=true and (target.State=="RECOVERY" or target.State=="STUNNED" or self.State.Phase=="TETHER") then
		self.Anchor.Size=Vector3.one*1.3;self.Anchor.CFrame=CFrame.new(plate);self.Anchor.Transparency=.25
  local visual=self.Visuals[target.Id]
  -- Never move the authoritative plate cue onto an animated mesh.
  -- Optional light only illuminates the actually aligned authored plate.
  if self.PlateLight and freshEncounter and target.SpeciesId=="MIREMAW"and visual and visual.Art and visual.Art.Mode=="Approved"then
   plateGlow=Motion.BossPlateAligned(visual.Rig,target.BossProgress,plate,.8)
  end
	else self.Anchor.Transparency=1 end
 if self.PlateLight then
  self.PlateLight.Enabled=plateGlow
  self.PlateLight.Brightness=if reduced then .35 else .65
 end
	if self.State.Phase=="TETHER" and plate and actor and actor.Pose then
		local root=self.O.GetVehicleRoot and self.O.GetVehicleRoot()
		local anchor=directMarker(root,"TetherVisualAnchor")
		-- Actual imported rig publishes this direct-root marker. No guessed
		-- line from the middle of the hull if the marker is missing/blocked.
		local p=anchor and anchor.WorldPosition;local delta=p and (plate-p)
		if delta and delta.Magnitude>.05 and clearVisualLine(p,plate) then
			self.Tether.Size=Vector3.new(.11,.11,delta.Magnitude);self.Tether.CFrame=CFrame.lookAt((p+plate)*.5,plate)
			local t=self.State.Tether
			self.Tether.Color=t and t.State=="DANGER" and Color3.fromRGB(248,104,74) or t and t.State=="WARNING" and Color3.fromRGB(251,195,66) or Color3.fromRGB(81,224,191)
			self.Tether.Transparency=.13
		else self.Tether.Transparency=1 end
	else self.Tether.Transparency=1 end
end
function Client:Destroy()
 if self.RenderName then Run:UnbindFromRenderStep(self.RenderName);self.RenderName=nil end
	for _,c in ipairs(self.Links) do c:Disconnect() end
	table.clear(self.Links);for _,x in pairs(self.Visuals) do destroyVisual(x) end;table.clear(self.Visuals)
	for _,x in pairs(self.PodVisuals) do Motion.Reset(x.Rig);x.Model:Destroy() end;table.clear(self.PodVisuals)
	self.ControlVfx:Destroy();self.EncounterVfx:Destroy();self.Folder:Destroy()
end
return Client
