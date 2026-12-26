--!nonstrict
-- Animated original stylized water surface. Authority/region/collision stays
-- unchanged. Two scrolling cell-pattern layers and small local crest models.
local Builder=require(script.Parent.WorldBuilder)
local Config=require(script.Parent.WorldConfig)
local Rules=require(script.Parent.WorldEventVisualRules)
local Surface={};Surface.__index=Surface
local function folders()
	local rs=game:GetService("ReplicatedStorage");local tt=rs:FindFirstChild("TempestTide");local v=tt and tt:FindFirstChild("V12");return v and v:FindFirstChild("Templates")
end
local function textureId(vfx,key)
	local x=vfx and vfx:FindFirstChild(key)
	if x and x:GetAttribute("TT_VerifiedVFX")==true and (x:IsA("Texture") or x:IsA("Decal")) and x.Texture~="" then return x.Texture end
	return nil
end
local function softAlpha(model,alpha)
	for _,p in ipairs(model:GetDescendants()) do if p:IsA("BasePart") then p.LocalTransparencyModifier=math.clamp(alpha,0,1) end end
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
function Surface:_scanSurfaces()
	local world=self.worldProvider();local folder=world and world:FindFirstChild("WaterSurfaces")
	local t=self.templatesProvider();local vfx=t and t:FindFirstChild("VFX")
	for p,record in pairs(self.textures)do
		if not folder or not p.Parent or not p:IsDescendantOf(folder) then
			for _,tex in ipairs(record)do tex:Destroy() end;self.textures[p]=nil
		end
	end
	if not folder then return end
	local overlay=textureId(vfx,"WaterSurface_CellOverlay")
	for _,p in ipairs(folder:GetChildren())do if p:IsA("BasePart")then
		local water=p:GetAttribute("WaterType")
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

function Surface:_art(key,scale)
	local t=self.templatesProvider();local world=t and t:FindFirstChild("World")
	if not world then return nil end
	self:_root()
	local variant=self.mobile and world:FindFirstChild(key.."_LOD1") and key.."_LOD1" or key
	local m=Builder.CloneVisualTemplate(world,variant,self.root,CFrame.new(),scale)
	if not m then return nil end
	local entry={Model=m,Rest=m:GetPivot(),Scale=m:GetScale()};softAlpha(m,1);return entry
end
function Surface:_crests(cp,region,now,desc,localStorm)
	local near=region~=nil and cp.Y>=-14 and cp.Y<40
	if not near then for _,e in pairs(self.crests) do softAlpha(e.Model,1) end;return end
	local reduced=self.reducedMotion()==true
	local base=self.mobile and 5 or 9
	local count=base+(if localStorm>.22 and not reduced then (self.mobile and 2 or 4)else 0)
	for i,e in pairs(self.crests)do if i>count then softAlpha(e.Model,1)end end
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
				if rockLand then softAlpha(e.Model,1)
				else
					local storm=Rules.SurfaceStorm(desc,now,p,atRegion.Id)
					-- Extra storm-only visual nodes disappear at its actual edge.
					if i>base and storm<=.16 then softAlpha(e.Model,1)
					else
						local scale=1+storm*(if reduced then .16 else .42)
						local step=math.floor(scale*20+.5)/20
						if e.LastStormScale~=step then e.Model:ScaleTo(e.Scale*step);e.LastStormScale=step end
						local sway=if reduced then 0 else math.sin(now*.57+i)*.09+storm*math.sin(now*.87+i*.70)*.26
						local cf=CFrame.new(x,-.32+sway+storm*.16,z)*CFrame.Angles(0,.52+math.sin(i*.73)*.45,0)
						e.Model:PivotTo(cf*CFrame.new(e.Rest.Position*step)*e.Rest.Rotation)
						softAlpha(e.Model,.58-storm*.28)
					end
				end
			else softAlpha(e.Model,1) end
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
		if self.swirl then softAlpha(self.swirl.Model,1) end;return
	end
	if not self.swirl and now>=(self.swirlRetryAt or 0)then
		self.swirlRetryAt=now+3
		self.swirl=self:_art("FX_WaterSwirl_A",math.clamp(desc.Radius/7.9,2.7,7.6))
		if self.swirl then self.swirl.Id=desc.EventId end
	end
	if self.swirl then
		local yaw=now*(self.reducedMotion()==true and .34 or .72)
		self.swirl.Model:PivotTo(CFrame.new(center)*CFrame.Angles(0,yaw,0)*self.swirl.Rest)
		softAlpha(self.swirl.Model,.22)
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
	local camera=self.cameraProvider();if not camera then return end
	dt=math.clamp(tonumber(dt) or 0,0,.2);self.last+=dt;self.scan+=dt
	if self.scan>=1.3 then self.scan=0;self:_scanSurfaces() end
	if self.last< (self.mobile and .09 or .055) then return end;local elapsed=self.last;self.last=0
	local now=self.now();local cp=camera.CFrame.Position;local region=Config.RegionAt(Vector3.new(cp.X,math.min(cp.Y,0),cp.Z))
	local desc=self.eventProvider();local storm=Rules.SurfaceStorm(desc,now,cp,region and region.Id or nil)
	for p,record in pairs(self.textures) do
		local localStorm=if region and p:GetAttribute("WaterType")==region.WaterType then storm else 0
		for i,tex in ipairs(record) do
			local highlight=tex.Name=="TT_V12SurfaceHighlight"
			local baseSpeed=if highlight then -.23 else .44
			local speed=baseSpeed*(1+localStorm*(if self.reducedMotion()==true then .26 else .80))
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
	self:_crests(cp,region,now,desc,storm);self:_eventSwirl(desc,now,cp)
	for i=#self.splashes,1,-1 do
		local e=self.splashes[i];local f=(now-e.Born)/e.Duration
		if f>=1 then e.Model:Destroy();table.remove(self.splashes,i)
		else
			local growth=.35+.88*math.sin(math.pi*.5*math.clamp(f*1.6,0,1))
			e.Model:ScaleTo(e.Scale*growth)
			e.Model:PivotTo(CFrame.new(e.Origin)*CFrame.Angles(0,e.Yaw,0)*CFrame.new(e.Rest.Position*growth)*e.Rest.Rotation)
			softAlpha(e.Model,.16+math.max(0,f-.38)*1.30)
		end
	end
end
function Surface:Start()
	if self.connection then return end;self.connection=game:GetService("RunService").Heartbeat:Connect(function(dt)self:Update(dt)end)
end
function Surface:Stop()
	if self.connection then self.connection:Disconnect();self.connection=nil end
	for _,record in pairs(self.textures) do for _,tex in ipairs(record) do tex:Destroy() end end
	self.textures={};self.textureOffsets=setmetatable({}, {__mode="k"});self.crests={};self.crestRetry={};self.splashes={};self.seen={};self.swirl=nil;self.swirlEventId=nil;self.swirlRetryAt=0;self.scan=1.3;self.last=.1
	if self.root then self.root:Destroy();self.root=nil end
end
return Surface
