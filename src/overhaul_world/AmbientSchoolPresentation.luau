--!nonstrict
-- Background decorative fish schools. Reuses deterministic legacy school
-- simulation math only, not its obsolete rod fish catalogue/white part fallback.
-- Never registers with sonar, guard, capture or reward; kept out of reach.
local Config=require(script.Parent.WorldConfig)
local Frustum=require(script.Parent.VisualFrustum)
local P={};P.__index=P
local function templates()
	local rs=game:GetService("ReplicatedStorage");local tt=rs:FindFirstChild("TempestTide");local v=tt and tt:FindFirstChild("V12");local t=v and v:FindFirstChild("Templates");return t and t:FindFirstChild("Creatures")
end
local function schoolModule()
	local rs=game:GetService("ReplicatedStorage");local s=rs:FindFirstChild("UnderwaterShared");local m=s and s:FindFirstChild("UnderwaterFishSchool")
	if m then local ok,r=pcall(require,m);if ok then return r end end
	return nil
end
local function vrEnabled()return game:GetService("VRService").VREnabled end
local function finite(n)return type(n)=="number"and n==n and math.abs(n)<math.huge end
local sites={
	{Id="ShelfBackgroundSchoolA",Zone="SunlitShelf",Water="Freshwater",Species="Koi",Key="Fish_Pebblefin_A",Home=Vector3.new(201,-11,104),Half=Vector3.new(8,2.5,10),DepthMin=7,DepthMax=15,Floor=-27,Seed=16281,Scale=.53},
	{Id="ShelfBackgroundSchoolB",Zone="SunlitShelf",Water="Freshwater",Species="Koi",Key="Fish_Pebblefin_A",Home=Vector3.new(-130,-12,190),Half=Vector3.new(9,2.5,9),DepthMin=8,DepthMax=18,Floor=-27,Seed=47312,Scale=.48},
	{Id="RootBackgroundSchoolA",Zone="Rootmaze",Water="Freshwater",Species="Mackerel",Key="Fish_Dartfin_A",Home=Vector3.new(304,-27,116),Half=Vector3.new(9,3,9),DepthMin=22,DepthMax=34,Floor=-55,Seed=56312,Scale=.45},
	{Id="ReefBackgroundSchoolA",Zone="SaltglassReach",Water="Saltwater",Species="ReefFish",Key="Fish_Glowgill_A",Home=Vector3.new(278,-13,-269),Half=Vector3.new(11,3,10),DepthMin=8,DepthMax=19,Floor=-48,Seed=78124,Scale=.50},
	{Id="ReefBackgroundSchoolB",Zone="SaltglassReach",Water="Saltwater",Species="ReefFish",Key="Fish_Needlefin_A",Home=Vector3.new(351,-14,-306),Half=Vector3.new(8,2.5,10),DepthMin=9,DepthMax=20,Floor=-48,Seed=58134,Scale=.45},
}
function P.new(opts)
	opts=opts or {};return setmetatable({mobile=opts.mobile==true,templatesProvider=opts.templatesProvider or templates,school=opts.schoolModule or schoolModule(),cameraProvider=opts.cameraProvider or function()return workspace.CurrentCamera end,actorPositionProvider=opts.actorPositionProvider or function()return nil end,now=opts.now or function()return workspace:GetServerTimeNow()end,vrProvider=opts.vrProvider or vrEnabled,modelOps=opts.modelOps,entries={},retry={},last=.45,move=0,visibleCount=0},P)
end
-- Validate the complete deterministic center box inflated by the actual
-- measured imported fish bounds and analytic offsets, not a center-only
-- habitat check. Decorative school data is never registered as real fish.
function P.SiteEnvelope(site,horizontal,vertical)
 if not site or not finite(horizontal)or not finite(vertical)or horizontal<=0 or vertical<=0 then return false end
 local h=Vector3.new(site.Half.X+horizontal,0,site.Half.Z+horizontal)
 local minY=math.max(site.Floor+1.5,-site.DepthMax)-vertical;local maxY=-site.DepthMin+vertical
 local zone=Config.GetZone(site.Zone);local floor=Config.MaxFloorInBox(site.Home,h)
 if not zone or zone.WaterType~=site.Water or not Config.ZoneContainsBox(site.Zone,site.Home,h)or not floor or minY<floor+.25 or minY<zone.MinY or maxY>zone.MaxY or maxY>-.25 then return false end
 -- Actual nondecorative landmark proxies remain protected even when a
 -- school is only a client silhouette. Existing decorative plant tops
 -- have an explicit VisualHeight; use conservative bound for solid set.
 for _,prop in ipairs(Config.HabitatSites)do if prop.ZoneId==site.Zone then
  local height=prop.VisualHeight or prop.AvoidRadius*1.6
  if minY<prop.Position.Y+height then
   local dx=math.max(0,math.abs(prop.Position.X-site.Home.X)-h.X);local dz=math.max(0,math.abs(prop.Position.Z-site.Home.Z)-h.Z)
   if dx*dx+dz*dz<prop.AvoidRadius^2 then return false end
  end
 end end
 return true,{Half=h,MinY=minY,MaxY=maxY,Floor=floor}
end
function P:_root()
	if not self.root or not self.root.Parent then self.root=Instance.new("Folder");self.root.Name="ClientV12BackgroundSchools";self.root.Parent=workspace end
end
function P:_buildSchool(site,pending)
	if type(self.school)~="table"or type(self.school.new)~="function"then return nil end
	local templateRoot=self.templatesProvider();local model0=templateRoot and (templateRoot:FindFirstChild(site.Key.."_LOD2") or templateRoot:FindFirstChild(site.Key.."_LOD1"))
	if not model0 or not (model0:IsA("Model") or model0:IsA("MeshPart")) then return nil end
	self:_root();local count=self.mobile and 4 or 6
	local spec={id=site.Id,zoneId=site.Zone,species=site.Species,seed=site.Seed,home=site.Home,halfExtents=site.Half,count=count,minDepth=site.DepthMin,maxDepth=site.DepthMax,floorY=site.Floor,stepHz=8,fleeRadius=38}
	local sim=self.school.new(spec)
 if type(sim)~="table"or type(sim.getCenter)~="function"or type(sim.update)~="function"or type(sim.getFishTransform)~="function"or type(sim.offAt)~="table"or type(sim.offAmp)~="table"then return nil end
 local fish={};local radius,horizontal,vertical=0,0,0;local boundKnown=true
	for i=1,count do
		local m=Instance.new("Model");pending[#pending+1]=m;m.Name=site.Id.."_"..i
  local clone=model0:Clone();if not clone then return nil end;clone.Parent=m
		for _,x in ipairs(m:GetDescendants()) do
			if x:IsA("BasePart") then x.CanCollide=false;x.CanTouch=false;x.CanQuery=false;x.Anchored=true;x.CastShadow=false
			elseif x:IsA("Script") or x:IsA("LocalScript") or x:IsA("ModuleScript") then x:Destroy() end
		end
		m:SetAttribute("TT_BackgroundOnly",true)
		local function bounds()if self.modelOps then return self.modelOps.Bounds(m)else return m:GetBoundingBox()end end
  local _,size=bounds();local desired=site.Scale*(site.Key=="Fish_Needlefin_A" and 2.5 or 2.0)
  if size.X>0 then
   if self.modelOps then self.modelOps.Scale(m,desired/size.X)else m:ScaleTo(m:GetScale()*desired/size.X)end
   local box,scaled=bounds();local pivot=if self.modelOps then self.modelOps.GetPivot(m)else m:GetPivot()
   fish[i]={Model=m,Relative=pivot:ToObjectSpace(box)}
   -- getFishOffset is a rotated static offset plus bounded analytic sway.
   -- The entire rigid fish silhouette is enclosed in its measured box.
   local off=sim.offAt and sim.offAt[i];local amp=sim.offAmp and sim.offAmp[i]
   if typeof(off)=="Vector3"and finite(off.Magnitude)and finite(amp)and amp>=0 and typeof(scaled)=="Vector3"and finite(scaled.Magnitude)and scaled.Magnitude>0 then
    local body=scaled.Magnitude*.5
    radius=math.max(radius,off.Magnitude+amp*1.03+body)
    horizontal=math.max(horizontal,math.sqrt(off.X*off.X+off.Z*off.Z)+amp*.97+body)
    vertical=math.max(vertical,math.abs(off.Y)+amp*.35+body)
   else boundKnown=false end
  else m:Destroy();pending[#pending]=nil end
	end
	local safe,envelope=P.SiteEnvelope(site,horizontal,vertical)
 if not boundKnown or not safe or radius<=0 then return nil end
 for _,f in pairs(fish)do f.Model.Parent=self.root end
 return {Site=site,Sim=sim,Fish=fish,Visible=true,ForcePose=true,VisualRadius=radius,Envelope=envelope}
end
function P:_school(site)
 local pending={}
 local ok,result=pcall(self._buildSchool,self,site,pending)
 if ok and result then return result end
 for _,m in ipairs(pending)do m:Destroy()end
 return nil
end
function P:_hide(e)
	for _,f in pairs(e.Fish) do f.Model.Parent=nil end;e.Visible=false
end
function P:_show(e)
	self:_root();for _,f in pairs(e.Fish) do f.Model.Parent=self.root end;e.Visible=true;e.ForcePose=true
end
function P.CanShow(center,cameraPosition,actorPosition,mobile,radius)
	local cameraDistance=(center-cameraPosition).Magnitude
	-- Use actual sub center (not offset chase camera) to guard all decoy members.
	local actorDistance=actorPosition and (center-actorPosition).Magnitude or cameraDistance-18
	return cameraDistance<=(mobile and 115 or 155) and cameraDistance>=38 and actorDistance>=56+(radius or 0)
end
function P:_scan(cp)
	if not self.school then self.school=schoolModule() end
	local region=Config.RegionAt(cp);local opts={};local actor=self.actorPositionProvider();if typeof(actor)~="Vector3" then actor=nil end
	if region then
		for _,s in ipairs(sites) do
			local prior=self.entries[s.Id];local center=prior and prior.Sim:getCenter()or s.Home;local d=(center-cp).Magnitude
			-- Background fish are deliberately visible only beyond actual capture radius.
			-- Approaching them never creates or removes any collectible; sonar remains real.
			if s.Water==region.WaterType and P.CanShow(center,cp,actor,self.mobile,prior and prior.VisualRadius or 14) then opts[#opts+1]={Site=s,D=d} end
		end
	end
	table.sort(opts,function(a,b)return a.D<b.D end)
	local keep={};local maxGroups=self.mobile and 2 or 3;local visible=0
	for i=1,math.min(maxGroups,#opts) do
		local site=opts[i].Site;local e=self.entries[site.Id]
		if not e then
   local r=self.retry[site.Id];local now=self.now()
   if not r or now<r.Start or now>=r.At then
    e=self:_school(site)
    if e then self.entries[site.Id]=e;self.retry[site.Id]=nil
    else local n=if r then r.Failures+1 else 1;self.retry[site.Id]={Start=now,At=now+math.min(30,1.5*2^math.min(n-1,5)),Failures=n}end
   end
  end
		if e and P.CanShow(e.Sim:getCenter(),cp,actor,self.mobile,e.VisualRadius)then keep[site.Id]=true;if not e.Visible then self:_show(e)end;visible+=#e.Fish elseif e and e.Visible then self:_hide(e)end
	end
	for id,e in pairs(self.entries) do if not keep[id] and e.Visible then self:_hide(e) end end
	self.visibleCount=visible
end
function P:Update(dt)
	local cam=self.cameraProvider();if not cam then return end
	dt=math.clamp(tonumber(dt) or 0,0,.15);self.last+=dt;self.move+=dt
	local cp=cam.CFrame.Position;local actor=self.actorPositionProvider();if typeof(actor)~="Vector3" then actor=nil end
	if self.last>=.45 then self.last=0;self:_scan(cp) end
	for _,e in pairs(self.entries) do
		-- Only the visible few deterministic centers are stepped; no per-fish simulation.
		if e.Visible then
			e.Sim:update(dt,cp,nil)
			-- Protect the near capture volume even if a group center wandered toward the sub.
			if not P.CanShow(e.Sim:getCenter(),cp,actor,self.mobile,e.VisualRadius)then self:_hide(e);self.visibleCount=math.max(0,self.visibleCount-#e.Fish)end
		end
	end
	local due=self.move>=(self.mobile and .075 or .05)
 if due then self.move=0 end
 local now,view;local captured=false
 for _,e in pairs(self.entries) do if e.Visible then
  local center=e.Sim:getCenter()
  -- Continue the exact center simulation above even if every member's
  -- cosmetic transform sleeps. No camera-based reparenting or reset.
  if not captured then local ok,vr=pcall(self.vrProvider);view=Frustum.Capture(cam,if ok then vr else nil);captured=true end
  local asleep=not e.ForcePose and Frustum.CanSleep(view,center,e.VisualRadius,e.LastRenderedCenter,e.VisualRadius)
  -- On the first frame returning to the view, commit current absolute
  -- time even between normal pose ticks; never replay a frozen phase.
  if not asleep and (due or e.ForcePose or e.Asleep)then
   now=now or self.now()
   for i,f in pairs(e.Fish) do
    local transform=e.Sim:getFishTransform(i,now)*CFrame.Angles(0,math.pi/2,0)
    if self.modelOps then self.modelOps.Pivot(f.Model,transform*f.Relative:Inverse())else f.Model:PivotTo(transform*f.Relative:Inverse())end
   end
   e.LastRenderedCenter=center;e.ForcePose=nil
  end
  e.Asleep=asleep
 end end
end
function P:Start()
	if self.connection then return end;self.connection=game:GetService("RunService").Heartbeat:Connect(function(dt)self:Update(dt)end)
end
function P:Stop()
	if self.connection then self.connection:Disconnect();self.connection=nil end
	for _,e in pairs(self.entries) do for _,f in pairs(e.Fish) do f.Model:Destroy() end end;self.entries={};self.retry={};self.visibleCount=0
	if self.root then self.root:Destroy();self.root=nil end
end
return P
