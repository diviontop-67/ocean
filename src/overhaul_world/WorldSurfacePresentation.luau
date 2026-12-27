--!nonstrict
-- Animated original stylized water surface. Authority/region/collision stays
-- unchanged. Two scrolling cell-pattern layers and small local crest models.
local Builder=require(script.Parent.WorldBuilder)
local Config=require(script.Parent.WorldConfig)
local Rules=require(script.Parent.WorldEventVisualRules)
local Optics=require(script.Parent.WorldOpticsRules)
local Frustum=require(script.Parent.VisualFrustum)
local Surface={};Surface.__index=Surface
local function folders()
	local rs=game:GetService("ReplicatedStorage");local tt=rs:FindFirstChild("TempestTide");local v=tt and tt:FindFirstChild("V12");return v and v:FindFirstChild("Templates")
end
local function textureId(vfx,key)
	local x=vfx and vfx:FindFirstChild(key)
	if x and x:GetAttribute("TT_VerifiedVFX")==true and (x:IsA("Texture") or x:IsA("Decal")) and x.Texture~="" then return x.Texture end
	return nil
end
-- The cloned visual belongs solely to this presenter; its descendants are
-- frozen at clone time. Cache the actual parts (not template assumptions).
local function softAlpha(entry,alpha)
 alpha=math.clamp(alpha,0,1)
 if entry.Alpha==alpha then return end
 if not entry.Parts then
  entry.Parts={}
  for _,p in ipairs(entry.Model:GetDescendants())do if p:IsA("BasePart")then entry.Parts[#entry.Parts+1]=p end end
 end
 for _,p in ipairs(entry.Parts)do p.LocalTransparencyModifier=alpha end
 entry.Alpha=alpha
end
local function write(obj,key,value)
 local old=obj[key]
 if type(value)=="number" and type(old)=="number" then
  if math.abs(old-value)>1e-5 then obj[key]=value end
 elseif old~=value then obj[key]=value end
end
-- Native shoreline geometry is immutable; compute once per module, not
-- every camera-cell scan. Distances still follow the actual camera.
local shoreline={}
for i=0,63 do
 local a,b=Optics.ShorePoint(i,Config.GroundY),Optics.ShorePoint(i+1,Config.GroundY)
 local center=(a+b)*.5;local tangent=(b-a).Unit;local out=tangent:Cross(Vector3.yAxis)
 if out:Dot(center)<0 then tangent=-tangent;out=-out end
 if not(center.X>120 and math.abs(center.Z)<29)then
  shoreline[#shoreline+1]={C=center,Tangent=tangent,Out=out,Length=(b-a).Magnitude*.995,I=i}
 end
end
function Surface.new(opts)
	opts=opts or {}
	return setmetatable({mobile=opts.mobile==true,worldProvider=opts.worldProvider or function()return workspace:FindFirstChild(Config.WorldModelName)end,templatesProvider=opts.templatesProvider or folders,
		cameraProvider=opts.cameraProvider or function()return workspace.CurrentCamera end,now=opts.now or function()return workspace:GetServerTimeNow()end,
		reducedMotion=opts.reducedMotion or function()return false end,eventProvider=opts.eventProvider or function()return nil end,
		textures={},textureOffsets=setmetatable({}, {__mode="k"}),crests={},crestRetry={},splashes={},last=.1,scan=1.3,seen={} },Surface)
end
function Surface:_root()
	if not self.root or not self.root.Parent then self.root=Instance.new("Folder");self.root.Name="ClientV12WaterSurface";self.root.Parent=workspace end
end
function Surface:_restoreSurface(p)
 local value=self.surfaceOriginal and self.surfaceOriginal[p]
 if value~=nil then pcall(function()p.LocalTransparencyModifier=value end) end
end
function Surface:_hideLocalWater()
 for p in pairs(self.surfaceOriginal or {})do self:_restoreSurface(p) end
 for _,f in ipairs(self.shorePool or {})do write(f.Texture,"Transparency",1)end
 if self.shelf then write(self.shelf.Gui,"Enabled",false)end
 for _,e in pairs(self.crests)do softAlpha(e,1)end
 if self.swirl then softAlpha(self.swirl,1)end
 for _,e in ipairs(self.splashes)do softAlpha(e,1)end
 for _,record in pairs(self.textures)do for _,t in ipairs(record)do write(t,"Transparency",1)end end
end
function Surface:_scanSurfaces()
	local world=self.worldProvider();local folder=world and world:FindFirstChild("WaterSurfaces")
	local t=self.templatesProvider();local vfx=t and t:FindFirstChild("VFX")
	for p,record in pairs(self.textures)do
		if not folder or not p.Parent or not p:IsDescendantOf(folder) then
			for _,tex in ipairs(record)do tex:Destroy() end;self.textures[p]=nil
		end
	end
	self.surfaceOriginal=self.surfaceOriginal or {}
 for p in pairs(self.surfaceOriginal)do
  if not folder or not p.Parent or not p:IsDescendantOf(folder) then self:_restoreSurface(p);self.surfaceOriginal[p]=nil end
 end
 local home=world and world:FindFirstChild("HomeIsland");local art=home and home:FindFirstChild("Visual")
 self.authoredShore=art~=nil and art:GetAttribute("TT_AuthoredArt")==true and art:GetAttribute("TT_ArtKey")=="StormglassIslandBase"
 self.foamId=textureId(vfx,"FX_ShoreFoam")
 self.shelfId=textureId(vfx,"FX_StormShelf")
 local overlay=textureId(vfx,"WaterSurface_CellOverlay")
 if not folder then return end
	for _,p in ipairs(folder:GetChildren())do if p:IsA("BasePart")then
		local water=p:GetAttribute("WaterType")
  if water=="Freshwater" or water=="Saltwater" then
   if self.surfaceOriginal[p]==nil then local ok,value=pcall(function()return p.LocalTransparencyModifier end);self.surfaceOriginal[p]=ok and value or 0 end
  elseif self.surfaceOriginal[p]~=nil then self:_restoreSurface(p);self.surfaceOriginal[p]=nil end
		local color=if water=="Freshwater" or water=="Saltwater" then textureId(vfx,water=="Freshwater"and "WaterSurface_Fresh_Color"or "WaterSurface_Salt_Color")else nil
		local record=self.textures[p] or {};local desired={};local existing={}
		if color then
			for _,face in ipairs({Enum.NormalId.Top,Enum.NormalId.Bottom})do
				desired["TT_V12SurfaceColor:"..face.Name]={Name="TT_V12SurfaceColor",Id=color,Face=face}
				if overlay and (not self.mobile or face==Enum.NormalId.Top)then
					desired["TT_V12SurfaceHighlight:"..face.Name]={Name="TT_V12SurfaceHighlight",Id=overlay,Face=face}
				end
			end
		end
		-- Replication/source replacement may arrive after the primary color
		-- texture. Reconcile only our owned instances; never duplicate layers.
		for i=#record,1,-1 do
			local x=record[i];local key=x.Name..":"..x.Face.Name;local need=desired[key]
			if not need or x.Parent~=p or x.Texture~=need.Id or existing[key] then x:Destroy();table.remove(record,i)
			else existing[key]=true end
		end
		local desiredKeys={};for k in pairs(desired)do desiredKeys[#desiredKeys+1]=k end;table.sort(desiredKeys)
		for _,key in ipairs(desiredKeys)do local need=desired[key];if not existing[key]then
			local x=Instance.new("Texture");x.Name=need.Name;x.Texture=need.Id;x.Face=need.Face
			if need.Name=="TT_V12SurfaceHighlight"then
				x.Color3=Color3.fromRGB(161,235,240);x.StudsPerTileU=45;x.StudsPerTileV=45;x.Transparency=.69
			else
				x.Color3=Color3.new(1,1,1);x.StudsPerTileU=38;x.StudsPerTileV=38;x.Transparency=need.Face==Enum.NormalId.Top and .12 or .28
			end
			x.Parent=p;record[#record+1]=x
		end end
		table.sort(record,function(a,b)if a.Name~=b.Name then return a.Name<b.Name end;return a.Face.Name<b.Face.Name end)
		if #record>0 then self.textures[p]=record else self.textures[p]=nil end
	end end
end

local function localCard(root,name)
 local p=Instance.new("Part");p.Name=name;p.Anchored=true;p.CanCollide=false;p.CanQuery=false;p.CanTouch=false;p.CastShadow=false;p.Transparency=1;p.Parent=root
 return p
end
function Surface:_shore(cp,now,storm,reduced)
 self.shorePool=self.shorePool or {}
 if not self.foamId or not self.authoredShore or cp.Y< -12 or cp.Y>42 then
  for _,f in ipairs(self.shorePool)do write(f.Texture,"Transparency",1)end;return
 end
 self:_root()
 local grid=math.floor(cp.X/12)..":"..math.floor(cp.Z/12)
 if grid~=self.shoreGrid or now>=(self.shoreNext or 0) then
  self.shoreGrid=grid;self.shoreNext=now+.55;local candidates={}
  for _,segment in ipairs(shoreline)do
   local d=(segment.C-cp).Magnitude
   if d<95 then candidates[#candidates+1]={Segment=segment,D=d,I=segment.I}end
  end
  table.sort(candidates,function(a,b)return a.D==b.D and a.I<b.I or a.D<b.D end)
  self.shoreCandidates=candidates
 end
 local count=math.min(#(self.shoreCandidates or {}),self.mobile and 6 or 12)
 for i=#self.shorePool+1,count do
  local p=localCard(self.root,"ShorelineLace_"..i);local tex=Instance.new("Texture");tex.Face=Enum.NormalId.Top;tex.Texture="";tex.StudsPerTileU=1;tex.StudsPerTileV=1;tex.OffsetStudsU=0;tex.Transparency=1;tex.Parent=p
  self.shorePool[i]={Part=p,Texture=tex}
 end
 for i,f in ipairs(self.shorePool)do
  local c=self.shoreCandidates[i]
  if i>count or not c then write(f.Texture,"Transparency",1)
  else
   local segment=c.Segment;local width=4.3+storm*1.2
   local t=f.Texture
   if f.Segment~=segment or f.Width~=width then
    f.Part.Size=Vector3.new(segment.Length,.025,width)
    f.Part.CFrame=CFrame.fromMatrix(segment.C+segment.Out*(width*.28),segment.Tangent,Vector3.yAxis,segment.Out)
    write(f.Part,"Transparency",.995)
    write(t,"StudsPerTileU",segment.Length);write(t,"StudsPerTileV",width)
    write(t,"OffsetStudsU",c.I*.39%segment.Length)
    f.Segment=segment;f.Width=width
   end
   write(t,"Texture",self.foamId)
   local pulse=reduced and 0 or math.sin(now*.56+c.I*.41)*.07
   write(t,"Transparency",math.clamp(.37+pulse+math.max(0,c.D-58)*.011-storm*.13,.20,.98))
  end
 end
end
function Surface:_stormShelf(cp,region,now,desc,storm)
 local phase=Rules.Phase(desc,now)
 local show=self.shelfId and desc and desc.Kind=="Stormfront"and (phase=="Warning"or phase=="Active")and region and region.Id==desc.RegionId and cp.Y>.25 and cp.Y<85
 local center=show and Vector3.new(desc.Center.X,0,desc.Center.Z) or nil
 local distance=center and (Vector3.new(cp.X,0,cp.Z)-center).Magnitude or 0
 if not show or distance<desc.Radius*.80 or distance>desc.Radius+190 then if self.shelf then write(self.shelf.Gui,"Enabled",false)end;return end
 self:_root()
 if not self.shelf then
  local p=localCard(self.root,"ApproachingStormShelf")
  local g=Instance.new("BillboardGui");g.Name="StormShelf";g.AlwaysOnTop=false;g.LightInfluence=.35;g.MaxDistance=350;g.Enabled=false;g.Size=UDim2.fromScale(1,1);g.Parent=p
  local im=Instance.new("ImageLabel");im.Size=UDim2.fromScale(1,1);im.BackgroundTransparency=1;im.Image="";im.Parent=g
  self.shelf={Part=p,Gui=g,Image=im}
 end
 local f=self.shelf;local direction=(Vector3.new(cp.X,0,cp.Z)-center).Unit
 f.Part.Position=center+direction*(desc.Radius*.52)+Vector3.new(0,38+desc.Radius*.08,0)
 write(f.Gui,"Size",UDim2.new(desc.Radius*2.4,0,48+desc.Radius*.2,0))
 write(f.Image,"Image",self.shelfId)
 local approach=math.clamp(1-(distance-desc.Radius)/190,0,1)
 local warning=phase=="Warning" and math.clamp((now-desc.WarningAt)/math.max(1,desc.StartsAt-desc.WarningAt),0,1)or 1
 f.Image.ImageTransparency=math.clamp(1-approach*.84*(.25+.75*warning)*(1-storm*.38),.12,1)
 write(f.Gui,"Enabled",true)
end
function Surface:_art(key,scale)
	local t=self.templatesProvider();local world=t and t:FindFirstChild("World")
	if not world then return nil end
	self:_root()
	local variant=self.mobile and world:FindFirstChild(key.."_LOD1") and key.."_LOD1" or key
	local m=Builder.CloneVisualTemplate(world,variant,self.root,CFrame.new(),scale)
	if not m then return nil end
	local entry={Model=m,Rest=m:GetPivot(),Scale=m:GetScale()}
 if key=="FX_WaterCrest_A"then
  -- Use the actual imported bound about its true pivot. Unsupported or
  -- absent bounds simply disable sleeping for this optional clone.
  local ok,box,size=pcall(function()return m:GetBoundingBox()end)
  if ok and typeof(box)=="CFrame"and typeof(size)=="Vector3"then
   entry.Extent=(box.Position-entry.Rest.Position).Magnitude+size.Magnitude*.5
  end
 end
 softAlpha(entry,1);return entry
end
function Surface:_crests(cp,region,now,desc,localStorm,reduced,view)
	local near=region~=nil and cp.Y>=-14 and cp.Y<40
	if not near then for _,e in pairs(self.crests) do softAlpha(e,1) end;return end
 if reduced==nil then reduced=self.reducedMotion()==true end
	local base=self.mobile and 5 or 9
	local count=base+(if localStorm>.22 and not reduced then (self.mobile and 2 or 4)else 0)
	for i,e in pairs(self.crests)do if i>count then softAlpha(e,1)end end
	for i=1,count do
		local e=self.crests[i]
		if not e and now>=(self.crestRetry[i] or 0) then e=self:_art("FX_WaterCrest_A",.68+(i%3)*.13);self.crests[i]=e;if not e then self.crestRetry[i]=now+3 end end
		if e then
			-- Same world grid and verified crest mesh. More/larger brighter
			-- crests only within the actual Stormfront visual footprint.
			local gx=math.floor(cp.X/22+.5)*22;local gz=math.floor(cp.Z/22+.5)*22
			local ix,iz=(i-1)%3-1,math.floor((i-1)/3)-1
			if i>9 then ix=if i%2==0 then -2 else 2;iz=math.floor((i-10)/2)*2-1 end
			local basePosition=Vector3.new(gx+ix*22,0,gz+iz*22)
			local baseRegion=Config.RegionAt(basePosition)
			local weather=Rules.SurfaceStorm(desc,now,basePosition,baseRegion and baseRegion.Id or nil)
			-- Two stable raw-time frequencies are mixed by weather. Never multiply
			-- Unix-epoch time by a changing speed (would jump as the camera moves).
			local offset=math.sin(now*.45+i*.63)*2.4+weather*math.sin(now*.83+i*.43)*(if reduced then .35 else 1.6)
			local x=basePosition.X+offset;local z=basePosition.Z+math.cos(now*.28+i*.8)*3+weather*math.sin(now*.53+i*.79)*(if reduced then .3 else 1.5)
			local p=Vector3.new(x,0,z);local atRegion=Config.RegionAt(p)
			if atRegion and atRegion.Id==region.Id and (p-cp).Magnitude<76 then
				local rockLand=math.abs(x)<Config.Island.HalfExtents.X and math.abs(z)<Config.Island.HalfExtents.Z
				if rockLand then softAlpha(e,1)
				else
					local storm=Rules.SurfaceStorm(desc,now,p,atRegion.Id)
					-- Extra storm-only visual nodes disappear at its actual edge.
					if i>base and storm<=.16 then softAlpha(e,1)
					else
						local scale=1+storm*(if reduced then .16 else .42)
						local step=math.floor(scale*20+.5)/20
						local sway=if reduced then 0 else math.sin(now*.57+i)*.09+storm*math.sin(now*.87+i*.70)*.26
						local cf=CFrame.new(x,-.32+sway+storm*.16,z)*CFrame.Angles(0,.52+math.sin(i*.73)*.45,0)*CFrame.new(e.Rest.Position*step)*e.Rest.Rotation
       local radius=e.Extent and e.Extent*step
       -- Optional crest animation alone may sleep. The full old and new
       -- swept spheres must be outside the SAME padded plane, and near
       -- turns/waves always update; no object is hidden by camera angle.
       if not Frustum.CanSleep(view,cf.Position,radius,e.LastPivotPosition,e.LastRadius,24)then
        if e.LastStormScale~=step then e.Model:ScaleTo(e.Scale*step);e.LastStormScale=step end
        e.Model:PivotTo(cf);e.LastPivotPosition=cf.Position;e.LastRadius=radius
       end
       softAlpha(e,.58-storm*.28)
					end
				end
			else softAlpha(e,1) end
		end
	end
end

function Surface:_eventSwirl(desc,now,cp)
	local active=desc and desc.Kind=="Whirlpool" and Rules.Phase(desc,now)=="Active"
	if not active then
		if self.swirl then self.swirl.Model:Destroy();self.swirl=nil end
		self.swirlEventId=nil;self.swirlRetryAt=0;return
	end
	if self.swirlEventId~=desc.EventId then
		if self.swirl then self.swirl.Model:Destroy();self.swirl=nil end
		self.swirlEventId=desc.EventId;self.swirlRetryAt=0
	end
	local center=Vector3.new(desc.Center.X,0,desc.Center.Z)
	if cp.Y< -35 or (center-cp).Magnitude>desc.Radius+120 then
		if self.swirl then softAlpha(self.swirl,1) end;return
	end
	if not self.swirl and now>=(self.swirlRetryAt or 0)then
		self.swirlRetryAt=now+3
		self.swirl=self:_art("FX_WaterSwirl_A",math.clamp(desc.Radius/7.9,2.7,7.6))
		if self.swirl then self.swirl.Id=desc.EventId end
	end
	if self.swirl then
		local yaw=now*(self.reducedMotion()==true and .34 or .72)
		self.swirl.Model:PivotTo(CFrame.new(center)*CFrame.Angles(0,yaw,0)*self.swirl.Rest)
		softAlpha(self.swirl,.22)
	end
end

function Surface:Splash(origin,strength,id)
	if typeof(origin)~="Vector3" or type(id)~="string" or self.seen[id] then return false end
	local camp=self.cameraProvider();if not camp then return false end
	local pos=Vector3.new(origin.X,0,origin.Z)
	if (camp.CFrame.Position-pos).Magnitude>100 then return false end
	self.seen[id]=true;local keys=0;for _ in pairs(self.seen) do keys+=1 end
	if keys>48 then self.seen={[id]=true} end
	if #self.splashes>= (self.mobile and 1 or 2) then return false end
	local scale=math.clamp(tonumber(strength) or 1,.45,4)
	local e=self:_art("FX_WaterSplash_A",scale)
	if not e then return false end
	e.Origin=pos;e.Born=self.now();e.Duration=.66;e.Yaw=(#self.splashes+1)*.91
	self.splashes[#self.splashes+1]=e;return true
end
function Surface:OnEventCue(kind,phase,position,eventId)
	if phase~="Active" or (kind~="Whirlpool" and kind~="Stormfront") then return false end
	-- Server-authored event begins; one local stylized surface splash at actual
	-- event X/Z waterline. No fabricated hit or damage.
	return self:Splash(position,kind=="Whirlpool" and 3.4 or 2.1,"SurfaceEvent:"..tostring(eventId))
end
function Surface:Update(dt)
	local camera=self.cameraProvider()
 if not camera then
  if not self.CameraHidden then self:_hideLocalWater();self.CameraHidden=true end
  return
 end
 self.CameraHidden=false
	dt=math.clamp(tonumber(dt) or 0,0,.2);self.last+=dt;self.scan+=dt
	if self.scan>=1.3 then self.scan=0;self:_scanSurfaces() end
	if self.last< (self.mobile and .09 or .055) then return end;local elapsed=self.last;self.last=0
	local now=self.now();local cp=camera.CFrame.Position;local region=Config.RegionAt(Vector3.new(cp.X,math.min(cp.Y,0),cp.Z))
	local desc=self.eventProvider();local storm=Rules.SurfaceStorm(desc,now,cp,region and region.Id or nil)
 local reduced=self.reducedMotion()==true
 local lookY=camera.CFrame.LookVector.Y;local underwater=cp.Y<0
 local profiles={}
 local function profileAt(level)
  local profile=profiles[level]
  if not profile then profile=Optics.SurfaceProfile(lookY,level,underwater);profiles[level]=profile end
  return profile
 end
	for p,original in pairs(self.surfaceOriginal or {})do
  if p.Parent then
   local level=region and p:GetAttribute("WaterType")==region.WaterType and storm or 0
   local profile=profileAt(level)
   local target=original+(1-original)*profile.Modifier
   local ok,value=pcall(function()return p.LocalTransparencyModifier end)
   if not ok or math.abs(value-target)>.005 then p.LocalTransparencyModifier=target end
  end
 end
 for p,record in pairs(self.textures) do
		local localStorm=if region and p:GetAttribute("WaterType")==region.WaterType then storm else 0
		for i,tex in ipairs(record) do
			local highlight=tex.Name=="TT_V12SurfaceHighlight"
			local baseSpeed=if highlight then -.23 else .44
			local speed=baseSpeed*(1+localStorm*(if reduced then .16 else .80))*(reduced and .22 or 1)
   local profile=profileAt(localStorm)
   write(tex,"Transparency",highlight and profile.HighlightTransparency or profile.ColorTransparency)
			local offset=self.textureOffsets[tex]
			if not offset then offset={U=(now*baseSpeed+i*4)%tex.StudsPerTileU,V=(now*baseSpeed*.57)%tex.StudsPerTileV};self.textureOffsets[tex]=offset end
			-- Advance phase continuously while the canonical weather strength
			-- changes; differing local detail budgets cannot create time jumps.
			offset.U=(offset.U+elapsed*speed)%tex.StudsPerTileU;offset.V=(offset.V+elapsed*speed*.57)%tex.StudsPerTileV
			tex.OffsetStudsU=offset.U;tex.OffsetStudsV=offset.V
			-- Tint only our locally owned verified Texture layers; never mutate
			-- the underlying authoritative region plane or shared asset material.
			local base=if highlight then Color3.fromRGB(161,235,240)else Color3.new(1,1,1)
			local target=base:Lerp(Color3.fromRGB(88,133,159),localStorm*(if highlight then .34 else .58))
			if tex.Color3~=target then tex.Color3=target end
		end
	end
	self:_shore(cp,now,storm,reduced);self:_stormShelf(cp,region,now,desc,storm)
 local vrOK,vr=pcall(function()return game:GetService("VRService").VREnabled end)
 local view=Frustum.Capture(camera,if vrOK then vr else nil)
	self:_crests(cp,region,now,desc,storm,reduced,view);self:_eventSwirl(desc,now,cp)
	for i=#self.splashes,1,-1 do
		local e=self.splashes[i];local f=(now-e.Born)/e.Duration
		if f>=1 then e.Model:Destroy();table.remove(self.splashes,i)
		else
			local growth=.35+.88*math.sin(math.pi*.5*math.clamp(f*1.6,0,1))
			e.Model:ScaleTo(e.Scale*growth)
			e.Model:PivotTo(CFrame.new(e.Origin)*CFrame.Angles(0,e.Yaw,0)*CFrame.new(e.Rest.Position*growth)*e.Rest.Rotation)
			softAlpha(e,.16+math.max(0,f-.38)*1.30)
		end
	end
end
function Surface:Start()
	if self.connection then return end;self.connection=game:GetService("RunService").Heartbeat:Connect(function(dt)self:Update(dt)end)
end
function Surface:Stop()
	if self.connection then self.connection:Disconnect();self.connection=nil end
	self:_hideLocalWater();self.surfaceOriginal={};self.shorePool={};self.shoreCandidates=nil;self.shoreGrid=nil;self.shoreNext=nil;self.shelf=nil
	for _,record in pairs(self.textures) do for _,tex in ipairs(record) do tex:Destroy() end end
	self.textures={};self.textureOffsets=setmetatable({}, {__mode="k"});self.crests={};self.crestRetry={};self.splashes={};self.seen={};self.swirl=nil;self.swirlEventId=nil;self.swirlRetryAt=0;self.scan=1.3;self.last=.1;self.CameraHidden=false
	if self.root then self.root:Destroy();self.root=nil end
end
return Surface
