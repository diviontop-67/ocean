--!nonstrict
-- Server-authored Stormfront, Whirlpool and Silt Bloom environmental visuals.
-- All local cosmetic instances, no physics/hit decisions or fake event clocks.
local R=require(script.Parent.WorldEventVisualRules)
local Config=require(script.Parent.WorldConfig)
local Optics=require(script.Parent.WorldOpticsRules)
local P={};P.__index=P
local C={Aqua=Color3.fromRGB(100,229,222),Foam=Color3.fromRGB(223,249,236),Current=Color3.fromRGB(107,186,205),Amber=Color3.fromRGB(255,191,91),Silt=Color3.fromRGB(158,132,87),Olive=Color3.fromRGB(124,143,92),Dark=Color3.fromRGB(49,104,128)}
local function part(parent,name,shape,material)
	local p=Instance.new("Part");p.Name=name;p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.CastShadow=false
	p.Transparency=1;p.Material=material or Enum.Material.SmoothPlastic;p.Size=Vector3.one;p.Color=C.Aqua
	if shape then p.Shape=shape end;p.Parent=parent;return p
end
local function vector(v)return Vector3.new(v.X,v.Y,v.Z)end
local function write(p,k,v)
 local old=p[k]
 if type(old)=="number"and type(v)=="number"then
  if math.abs(old-v)>1e-5 then p[k]=v end
 elseif old~=v then p[k]=v end
end
local function strip(p,a,b,width,depth,color,alpha)
	local delta=b-a
	if delta.Magnitude<.001 then write(p,"Transparency",1);return end
	p.CFrame=CFrame.lookAt((a+b)*.5,b);write(p,"Size",Vector3.new(width,depth,delta.Magnitude));write(p,"Color",color);write(p,"Transparency",math.clamp(alpha,0,1))
end
function P.new(opts)
	opts=opts or {};return setmetatable({mobile=opts.mobile==true,now=opts.now or function()return workspace:GetServerTimeNow()end,
		cameraProvider=opts.cameraProvider or function()return workspace.CurrentCamera end,reducedMotion=opts.reducedMotion or function()return false end,
		onCue=opts.onCue,session=nil,revision=-1,snapshot=nil,last=.06,impact={Phase="Hidden",Intensity=0,Visible=false},lastCue=nil},P)
end
function P:_init()
	if self.root and self.root.Parent then return end
	local root=Instance.new("Folder");root.Name="ClientV12EnvironmentalVFX";root.Parent=workspace;self.root=root
	local budget=R.Budget(self.mobile)
	self.rings={};self.surface={};self.motes={};self.clouds={}
	for i=1,budget.Rings do self.rings[i]=part(root,"Boundary_"..i,nil,Enum.Material.Neon) end
	for i=1,budget.Surface do self.surface[i]=part(root,"SurfaceRibbon_"..i,nil,Enum.Material.SmoothPlastic) end
	for i=1,budget.Motes do self.motes[i]=part(root,"CurrentMote_"..i,Enum.PartType.Ball) end
	for i=1,budget.Clouds do self.clouds[i]=part(root,"SoftSediment_"..i,Enum.PartType.Ball) end
end
function P:_hide()
 self.ringKey=nil
	for _,list in ipairs({self.rings or {},self.surface or {},self.motes or {},self.clouds or {}}) do for _,p in ipairs(list) do write(p,"Transparency",1)end end
end
function P:SetSession(session)
	if session~=self.session then
		self.session=session;self.revision=-1;self.snapshot=nil;self.lastCue=nil;self.visualKey=nil;self.wasVisible=false
		self.impact={Phase="Hidden",Intensity=0,Visible=false};self:_hide()
	end
end
function P:ApplySnapshot(dto,expectedSession)
	if expectedSession~=nil then self:SetSession(expectedSession) end
	local ok,reason=R.Validate(dto,self.session,self.revision)
	if not ok then return false,reason end
	if self.snapshot and dto.Revision==self.revision then return true,"Unchanged" end
	self.revision=dto.Revision;self.snapshot=table.clone(dto);return true
end
function P:Impact() return self.impact end
function P:CurrentDescriptor() return self.snapshot and table.clone(self.snapshot) or nil end
function P:_ring(e,t,phase,fade)
 local warning=phase=="Warning";local alpha=1-fade*(warning and .68 or .25)
 -- The warning boundary is exact server radius/height and does not move.
 -- Only pulse/fade opacity changes. Never camera-cull its critical outline.
 local key=self.ringKey
 if not key or key.Id~=e.EventId or key.Warning~=warning or key.Center~=e.Center
  or key.Radius~=e.Radius or key.Min~=e.DepthMin or key.Max~=e.DepthMax then
  local c=vector(e.Center);local n=#self.rings;local radius=e.Radius*(warning and 1 or .92)
  local y=math.max(e.DepthMin+2,math.min(e.DepthMax-1,c.Y))
  for i,p in ipairs(self.rings)do
   local a=(i-1)*math.pi*2/n;local b=(i-.35)*math.pi*2/n
   local A=Vector3.new(c.X+math.cos(a)*radius,y,c.Z+math.sin(a)*radius)
   local B=Vector3.new(c.X+math.cos(b)*radius,y,c.Z+math.sin(b)*radius)
   strip(p,A,B,warning and .46 or .24,.065,warning and C.Amber or C.Aqua,alpha)
  end
  self.ringKey={Id=e.EventId,Warning=warning,Center=e.Center,Radius=e.Radius,Min=e.DepthMin,Max=e.DepthMax}
 else
  for _,p in ipairs(self.rings)do write(p,"Transparency",alpha)end
 end
end
function P:_whirlpool(e,t,fade,reduced)
	local c=vector(e.Center);local n=#self.surface
	local speed=reduced and .32 or .75;local phase=math.max(0,t-e.StartsAt)*speed
	-- A broad visible spiral with two alternating value layers. Geometry shifts
	-- around actual center, never gives fake attraction/damage to players.
	for i,p in ipairs(self.surface) do
		local f=(i-1)/(n-1);local f2=math.min(1,f+.80/(n-1))
		local a=f*math.pi*4.1+phase;local b=f2*math.pi*4.1+phase
		local ra=e.Radius*(.91-.75*f);local rb=e.Radius*(.91-.75*f2)
		local A=Vector3.new(c.X+math.cos(a)*ra,.16+.18*math.sin(f*4),c.Z+math.sin(a)*ra)
		local B=Vector3.new(c.X+math.cos(b)*rb,.16+.18*math.sin(f2*4),c.Z+math.sin(b)*rb)
		strip(p,A,B,math.max(.30,e.Radius*.026*(1-f*.45)),.075,i%3==0 and C.Foam or C.Aqua,1-fade*(i%3==0 and .68 or .46))
	end
	for i,p in ipairs(self.motes) do
		local f=((i*0.617)+t*.055)%1;local ang=i*math.pi*.618+t*speed*(.5+f)
		local r=e.Radius*(.16+.72*f);local y=e.DepthMin+(e.DepthMax-e.DepthMin)*((i*.179+t*.035)%1)
		p.Position=Vector3.new(c.X+math.cos(ang)*r,y,c.Z+math.sin(ang)*r)
		p.Size=Vector3.new(.28,.31,.30)*(1.0+f*.45);write(p,"Color",i%4==0 and C.Foam or C.Aqua);write(p,"Transparency",1-fade*.57)
	end
end
function P:_storm(e,t,fade,reduced)
	local c=vector(e.Center);local dir=e.Direction and vector(e.Direction) or nil
	if dir then dir=Vector3.new(dir.X,0,dir.Z).Unit end
	for i,p in ipairs(self.surface) do
		local a=i*2.399;local r=e.Radius*math.sqrt((i-.5)/#self.surface)*.88
		local shift=(t*(reduced and .6 or 1.3)+i*3.7)%12-6
		local center=c+Vector3.new(math.cos(a)*r,0,math.sin(a)*r)
		if dir then center+=dir*shift end
		local d=dir or Vector3.new(math.cos(a),0,math.sin(a))
		local side=Vector3.new(-d.Z,0,d.X)
		local length=7+4*math.sin(i*1.43);local at=Vector3.new(center.X,.15+math.sin(i*1.34+t*.8)*.21,center.Z)
		strip(p,at-side*length*.5,at+side*length*.5,.37,.095,i%4==0 and C.Foam or C.Current,1-fade*(i%4==0 and .46 or .27))
	end
	if dir then
		for i,p in ipairs(self.motes) do
			local a=i*2.399;local r=e.Radius*.83*math.sqrt((i-.5)/#self.motes);local drift=((t*2.4+i*4)%12)-6
			local y=e.DepthMin+(e.DepthMax-e.DepthMin)*((i*.137+t*.015)%1)
			local q=Vector3.new(c.X+math.cos(a)*r,y,c.Z+math.sin(a)*r)+dir*drift
			p.CFrame=CFrame.lookAt(q,q+dir);write(p,"Size",Vector3.new(.12,.12,.55+(i%3)*.16));write(p,"Color",C.Current);write(p,"Transparency",1-fade*.53)
		end
	end
end
function P:_silt(e,t,fade,reduced)
	local c=vector(e.Center);local dir=e.Direction and vector(e.Direction) or nil
	local speed=reduced and .27 or .48
	if dir then dir=Vector3.new(dir.X,0,dir.Z).Unit end
	for i,p in ipairs(self.clouds) do
		local a=i*2.399;local r=e.Radius*.57*math.sqrt((i-.5)/#self.clouds)
		local drift=((t*speed+i*2.9)%11)-5.5
		local at=c+Vector3.new(math.cos(a)*r,-5+(i%3)*4,math.sin(a)*r)
		if dir then at+=dir*drift end
		p.Position=at;p.Size=Vector3.new(e.Radius*.36,e.Radius*.17,e.Radius*.29)*(1+.12*math.sin(i+t*.30))
		write(p,"Color",i%2==0 and C.Silt or C.Olive)
		-- Very soft silhouette, no black screen or continuous white pop.
		write(p,"Transparency",1-fade*.085)
	end
	for i,p in ipairs(self.motes) do
		local a=i*2.399+t*.025;local r=e.Radius*.78*math.sqrt((i-.5)/#self.motes)
		local y=e.DepthMin+(e.DepthMax-e.DepthMin)*((i*.121+t*.035)%1)
		local at=Vector3.new(c.X+math.cos(a)*r,y,c.Z+math.sin(a)*r)
		if dir then at+=dir*((i+t*speed)%7-3.5) end
		p.Position=at;write(p,"Size",Vector3.one*(.13+(i%5)*.03));write(p,"Color",i%3==0 and C.Foam or C.Silt);write(p,"Transparency",1-fade*.54)
	end
end
function P:Update(dt)
	self.last+=math.clamp(tonumber(dt) or 0,0,.2);if self.last<(self.mobile and .085 or .045) then return end;self.last=0
	local cam=self.cameraProvider();local e=self.snapshot;local now=self.now()
	if not cam or not e then if self.wasVisible then self:_hide() end;self.wasVisible=false;self.impact={Phase="Hidden",Intensity=0,Visible=false};return end
	local cp=cam.CFrame.Position
	-- A surface camera still belongs to the region beneath it, so a genuine storm
	-- can be seen from the launch dock without inventing a second event.
	local region=Optics.CameraRegion(Config,cp)
	local impact=R.Sample(e,now,cp,region and region.Id or nil);impact.Kind=e.Kind;impact.EventId=e.EventId
	self.impact=impact
	if not impact.Visible or impact.Phase=="Hidden" then if self.wasVisible then self:_hide() end;self.wasVisible=false;return end
	self:_init();local key=e.EventId..":"..impact.Phase;if not self.wasVisible or self.visualKey~=key then self:_hide() end;self.wasVisible=true;self.visualKey=key;local reduced=self.reducedMotion()==true
	local phase,fade=impact.Phase,impact.Fade
	if phase=="Warning" then self:_ring(e,now,phase,fade)
	else
		if e.Kind=="Whirlpool" then self:_whirlpool(e,now,fade,reduced)
		elseif e.Kind=="Stormfront" then self:_storm(e,now,fade,reduced)
		elseif e.Kind=="SiltBloom" then self:_silt(e,now,fade,reduced) end
		if e.Kind~="Stormfront" then self:_ring(e,now,phase,fade) end
	end
	if self.onCue and (phase=="Warning" or phase=="Active") then
		local k=e.EventId..":"..phase
		local t0=phase=="Warning" and e.WarningAt or e.StartsAt
		if self.lastCue~=k and now-t0<=3 then self.lastCue=k;pcall(self.onCue,e.Kind,phase,vector(e.Center),e.EventId) end
	end
end
function P:Start()
	if self.connection then return end
	self.connection=game:GetService("RunService").Heartbeat:Connect(function(dt)self:Update(dt)end)
end
function P:Stop()
	if self.connection then self.connection:Disconnect();self.connection=nil end
	if self.root then self.root:Destroy();self.root=nil end;self.rings={};self.surface={};self.motes={};self.clouds={}
	self.snapshot=nil;self.session=nil;self.revision=-1;self.impact={Phase="Hidden",Intensity=0,Visible=false};self.lastCue=nil;self.visualKey=nil;self.wasVisible=false;self.ringKey=nil
end
return P
