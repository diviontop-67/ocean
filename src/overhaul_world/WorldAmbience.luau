--!nonstrict
-- Local atmospheric polish for v1.2 stylized underwater exploration and shared
-- aquarium. No gameplay state, no old realistic wave/character-swim loops.
local Config=require(script.Parent.WorldConfig)
local Optics=require(script.Parent.WorldOpticsRules)
local Frustum=require(script.Parent.VisualFrustum)
local ArtBounds=require(script.Parent.WorldArtBounds)
local A={};A.__index=A
local function rgb(r,g,b)return Color3.fromRGB(r,g,b)end
local BLENDS={
	Dock={Fog=rgb(194,219,218),FogEnd=460,Tint=rgb(255,250,238),Bright=.03,Sat=-.04,Density=.13,Haze=.30},
	Aquarium={Fog=rgb(204,224,216),FogEnd=360,Tint=rgb(255,247,231),Bright=.045,Sat=-.04,Density=.06,Haze=.12},
	Sunlit={Fog=rgb(84,166,214),FogEnd=182,Tint=rgb(214,236,251),Bright=.022,Sat=-.08,Density=.17,Haze=.47,Ambient=rgb(64,108,143),Outdoor=rgb(95,143,178)},
	Rootmaze={Fog=rgb(65,139,181),FogEnd=156,Tint=rgb(199,222,247),Bright=-.012,Sat=-.09,Density=.21,Haze=.60,Ambient=rgb(49,92,128),Outdoor=rgb(75,119,155)},
	DeepGrotto={Fog=rgb(60,111,126),FogEnd=135,Tint=rgb(209,231,239),Bright=-.020,Sat=-.10,Density=.24,Haze=.69,Ambient=rgb(52,78,92),Outdoor=rgb(72,107,119)},
	Saltglass={Fog=rgb(74,157,207),FogEnd=192,Tint=rgb(206,233,252),Bright=.016,Sat=-.045,Density=.17,Haze=.46,Ambient=rgb(53,107,149),Outdoor=rgb(81,147,185)},
}
local function finite(n)return type(n)=="number" and n==n and n~=math.huge and n~=-math.huge end
-- Avoid repeated native setters on immutable/unchanged local visual props.
-- Small float tolerance accommodates native single-precision reflection.
local function write(obj,key,value,epsilon)
 local old=obj[key]
 if type(value)=="number" and type(old)=="number"then
  if math.abs(old-value)>(epsilon or 1e-5)then obj[key]=value end
 elseif typeof(value)=="Color3" and typeof(old)=="Color3" and epsilon then
  if math.max(math.abs(old.R-value.R),math.abs(old.G-value.G),math.abs(old.B-value.B))>epsilon then obj[key]=value end
 elseif old~=value then obj[key]=value end
end
-- Capture and restore only this client's underwater lighting properties.
-- Do not change native lighting style, clock, shadows, or authored effects.
local DEPTH_LIGHT_KEYS={"Ambient","OutdoorAmbient","Brightness","EnvironmentDiffuseScale","EnvironmentSpecularScale"}
local function hidePart(p)
 if p.Transparency<1 then p.Transparency=1 end
end
local function part(parent,name,shape)
	local p=Instance.new("Part");p.Name=name;p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.CastShadow=false;p.Transparency=1;p.Size=Vector3.one;p.CFrame=CFrame.new();p.Position=Vector3.zero
	if shape then p.Shape=shape end;p.Parent=parent;return p
end
local function vfxTemplates()
	local rs=game:GetService("ReplicatedStorage");local tt=rs:FindFirstChild("TempestTide");local v=tt and tt:FindFirstChild("V12");local t=v and v:FindFirstChild("Templates")
	return t and t:FindFirstChild("VFX")
end
local function actualTexture(reg,key)
	local x=reg and reg:FindFirstChild(key);if not x or x:GetAttribute("TT_VerifiedVFX")~=true then return nil end
	if (x:IsA("Texture") or x:IsA("Decal") or x:IsA("Beam") or x:IsA("ParticleEmitter")) and x.Texture~="" then return x.Texture end
	return nil
end
function A.new(opts)
	opts=opts or {};return setmetatable({mobile=opts.mobile==true,reducedMotion=opts.reducedMotion or function()return false end,
		eventProvider=opts.eventProvider or function()return nil end,hullEventProvider=opts.hullEventProvider or function()return nil end,vehicleProvider=opts.vehicleProvider or function()return nil,nil end,
		cameraProvider=opts.cameraProvider or function()return workspace.CurrentCamera end,worldProvider=opts.worldProvider or function()return workspace:FindFirstChild(Config.WorldModelName)end,now=opts.now or function()return workspace:GetServerTimeNow()end,
		audio=opts.audio,vfxTemplates=opts.vfxTemplates or vfxTemplates,sunProvider=opts.sunProvider,raycast=opts.raycast,modelPivot=opts.modelPivot,markerPosition=opts.markerPosition,acc=.05,slow=1.5,spawnRate=0,trailCursor=0,remoteTrailCursor=0,surfaceCursor=0,burstCursor=0,observerSamples={},observerActive={},observerAt=0,observerCarry=0,crashCarry=0,bubbles={},trails={},surfaceWakes={},bursts={},rays={},caustics={},plants={},buoys={},lastRoot=nil,markerCache={},searchlights={},rain={},drive=0,running=false},A)
end
function A:_init()
	if self.root and self.root.Parent then return end
 if self.grade then self:_restoreLocalGrade();self.grade:Destroy();self.grade=nil end
 if self.depthBloom then self.depthBloom:Destroy();self.depthBloom=nil end
 self.root=Instance.new("Folder");self.root.Name="ClientV12WorldAmbience";self.root.Parent=workspace
	local light=game:GetService("Lighting");self.lighting=light;self.saved={FogColor=light.FogColor,FogStart=light.FogStart,FogEnd=light.FogEnd,DepthLight={}}
 for _,key in ipairs(DEPTH_LIGHT_KEYS)do
  local ok,value=pcall(function()return light[key]end)
  if ok and (finite(value) or typeof(value)=="Color3")then self.saved.DepthLight[key]=value end
 end
 self.depthLightingActive=false
 -- Local restrained bloom only when no authored one exists. No fake
 -- emissive asset or extra illumination; keep existing effects intact.
 if not light:FindFirstChildOfClass("BloomEffect")then
  local ok,bloom=pcall(function()
   local effect=Instance.new("BloomEffect");effect.Name="TT_V12DepthGlow"
   effect.Enabled=false;effect.Intensity=0;effect.Size=self.mobile and 14 or 22;effect.Threshold=1.18
   effect.Parent=light;return effect
  end)
  if ok then self.depthBloom=bloom end
 end
	self.atmosphere=light:FindFirstChildOfClass("Atmosphere")
	if self.atmosphere then local at=self.atmosphere;self.saved.Atmosphere={Density=at.Density,Offset=at.Offset,Color=at.Color,Decay=at.Decay,Haze=at.Haze,Glare=at.Glare} end
	local cc=Instance.new("ColorCorrectionEffect");cc.Name="TT_V12WaterGrade";cc.TintColor=Color3.new(1,1,1);cc.Brightness=0;cc.Saturation=0;cc.Contrast=0;cc.Parent=light;self.grade=cc
	local vfx=self.vfxTemplates();local rayTexture=actualTexture(vfx,"FX_GodRay_Gradient");local caustic=actualTexture(vfx,"FX_CausticPattern")
 self.lampShaftTexture=rayTexture;self.lampShafts={};self.lampShaftNext=nil
	for i=1,(self.mobile and 4 or 8) do
		local a=part(self.root,"RayTop_"..i);local b=part(self.root,"RayBottom_"..i)
		local aa=Instance.new("Attachment");aa.Parent=a;local ab=Instance.new("Attachment");ab.Parent=b
		local beam=Instance.new("Beam");beam.Name="SubsurfaceSunShaft";beam.Attachment0=aa;beam.Attachment1=ab;beam.FaceCamera=true;beam.Enabled=false
		beam.Width0=.45;beam.Width1=5.2;beam.Segments=2;beam.Color=ColorSequence.new(rgb(178,235,233),rgb(126,200,215))
		beam.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.98),NumberSequenceKeypoint.new(.22,.87),NumberSequenceKeypoint.new(.68,.95),NumberSequenceKeypoint.new(1,1)})
		beam.LightEmission=.23;beam.LightInfluence=0;beam.Brightness=.70;beam.Parent=a
		beam.Texture=rayTexture or "";beam.TextureMode=Enum.TextureMode.Stretch;beam.TextureSpeed=0;beam.TextureLength=1
		self.rays[i]={A=a,B=b,Beam=beam}
	end
	for i=1,(self.mobile and 4 or 9) do
		local p=part(self.root,"SeabedCaustic_"..i);p.Size=Vector3.new(15,.035,15);local tex=nil;local tex2=nil
		if caustic then
			tex=Instance.new("Texture");tex.Name="ProceduralCaustic";tex.Face=Enum.NormalId.Top;tex.Texture=caustic;tex.Color3=rgb(198,244,238);tex.StudsPerTileU=15;tex.StudsPerTileV=15;tex.Transparency=1;tex.Parent=p
			if not self.mobile then tex2=tex:Clone();tex2.Name="CausticCounterflow";tex2.Color3=rgb(177,226,237);tex2.StudsPerTileU=21;tex2.StudsPerTileV=21;tex2.Parent=p end
		end
		self.caustics[i]={Part=p,Texture=tex,Texture2=tex2,Valid=false,Depth=0}
	end
	for i=1,(self.mobile and 10 or 24) do local p=part(self.root,"WaterMote_"..i,Enum.PartType.Ball);p.Color=i%3==0 and rgb(228,249,239)or rgb(154,216,214);self.bubbles[i]=p end
	for i=1,(self.mobile and 12 or 26) do self.trails[i]={Part=part(self.root,"ThrusterBubble_"..i,Enum.PartType.Ball),Life=0} end
	for i=1,(self.mobile and 4 or 8) do self.surfaceWakes[i]={Part=part(self.root,"SurfaceBubbleWake_"..i),Life=0} end
	for i=1,(self.mobile and 9 or 16) do self.bursts[i]={Part=part(self.root,"ConfirmedRewardGlow_"..i,Enum.PartType.Ball),Life=0} end
end
local function styleAt(pos)
	if pos.Y>1 then
		for _,slot in pairs(Config.PlotCenters) do
			if math.abs(pos.X-slot.Position.X)<=Config.PlotSize.X*.5 and math.abs(pos.Z-slot.Position.Z)<=Config.PlotSize.Z*.5 and pos.Y<15 then return "Aquarium",nil,nil end
		end
		return "Dock",nil,nil
	end
	local region=Config.RegionAt(pos);local zone=Config.ZoneAt(pos)
 if not region then return "Dock",nil,nil end
	if region.WaterType=="Saltwater" then return "Saltglass",zone,region end
	if zone and zone.Id=="DeepGrotto" or region and pos.Y< -62 then return "DeepGrotto",zone,region end
	if zone and zone.Id=="Rootmaze" then return "Rootmaze",zone,region end
	-- Any camera outside authored water yet below Y0 should remain clear rather than
	-- retain old storm/grotto darkness.
	return "Sunlit",zone,region
end
-- The visual weather grade can be wider than a physical acoustic space.
-- Region sound keys derive from actual world/room data, not the visual tint.
-- A reserved expansion pad is not an indoor tank. The old whole-plot/above-
-- water fallback also mislabeled distant open water as the dock.
local function audioRegionAt(pos,world)
	if not world or not world.Parent or typeof(pos)~="Vector3" or not(finite(pos.X) and finite(pos.Y) and finite(pos.Z)) then return nil end
	if pos.Y<=Config.WaterlineY then
		local reg=Config.RegionAt(pos);if not reg then return nil end
		local zone=Config.ZoneAt(pos)
		if reg.WaterType=="Saltwater" then return "Saltwater" end
		if zone and zone.Id=="DeepGrotto" or pos.Y< -62 then return "DeepGrotto" end
		if zone and zone.Id=="Rootmaze" then return "Rootmaze" end
		return "Freshwater"
	end
	local plots=world:FindFirstChild("Plots")
	if plots and pos.Y>Config.PlotFloorY+.15 and pos.Y<Config.PlotFloorY+14 then
		for id,slot in pairs(Config.PlotCenters)do
			-- These are the canonical two exact plot orientations (0 / 180).
			local flip=slot.Yaw==180 and -1 or 1
			local x,z=(pos.X-slot.Position.X)*flip,(pos.Z-slot.Position.Z)*flip
			local y=pos.Y-slot.Position.Y
			if math.abs(x)<=Config.PlotSize.X*.5 and math.abs(z)<=Config.PlotSize.Z*.5 then
				local plot=plots:FindFirstChild(id);local actualRooms=plot and plot:FindFirstChild("Rooms")
				if actualRooms then
					for _,rid in ipairs(Config.RoomOrder)do
						local r=Config.Rooms[rid]
						if math.abs(x-r.Center.X)<r.Size.X*.5-.18 and math.abs(z-r.Center.Z)<r.Size.Z*.5-.18 and y<r.Size.Y-.1 then
							local room=actualRooms:FindFirstChild(rid)
							if room and room:GetAttribute("Unlocked")==true and room:GetAttribute("RoomId")==rid then
								for _,tid in ipairs(r.Tanks)do
									local tank=room:FindFirstChild(tid)
									if tank and tank:IsA("Model") and tank:GetAttribute("TankId")==tid and tank:GetAttribute("RoomId")==rid and tank:FindFirstChild("FishBounds") then return "Aquarium" end
								end
							end
						end
					end
				end
			end
		end
	end
	-- Near-island shoreline margins and actual east-launch dock extension.
	-- The final pontoon extends to X216.5; keep the nearby open-air harbor bed
	-- only within an intentional acoustic margin of those built walkways.
	local island=Config.Island
	local nearIsland=math.abs(pos.X-island.Center.X)<=island.HalfExtents.X+14 and math.abs(pos.Z-island.Center.Z)<=island.HalfExtents.Z+14
	local nearPier=pos.X>=119 and pos.X<=232 and math.abs(pos.Z)<=29
	if nearIsland or nearPier then return "Dock" end
	-- Outside the authored water plane, there is no fictitious ocean bed.
	local water=Config.RegionAt(Vector3.new(pos.X,Config.WaterlineY,pos.Z))
	if water then return "OpenWater" end
	return nil
end
A.AudioRegionAt=audioRegionAt
function A:_resetRegionCue()
	if self.audio and (self.audioRegion~=nil or self.audioWorld~=nil) then self.audio:SetRegion(nil,0) end
	self.audioRegion=nil;self.audioWorld=nil;self.audioCandidate=nil;self.audioCandidateAt=nil;self.audioRegionNext=nil
end
function A:_regionCue(pos,now)
	if not self.audio then return end
	local world=self.worldProvider()
	if world~=self.audioWorld then
		self:_resetRegionCue()
		self.audioWorld=world;self.audioRegion=audioRegionAt(pos,world)
		self.audioCandidate=self.audioRegion;self.audioCandidateAt=now;self.audioRegionNext=now+.22
		self.audio:SetRegion(self.audioRegion,self.audioRegion and 1 or 0);return
	end
	if not world or not world.Parent then self:_resetRegionCue();return end
	if now<(self.audioRegionNext or -math.huge) then return end
	self.audioRegionNext=now+.22
	local candidate=audioRegionAt(pos,world)
	if candidate~=self.audioCandidate then self.audioCandidate=candidate;self.audioCandidateAt=now end
	-- Approximately 0.44s of stable context before crossfading. Suppress rapid
	-- camera near-doorway/surface jitter and let verified assets retry in place.
	if candidate~=self.audioRegion and now-(self.audioCandidateAt or now)>=.30 then self.audioRegion=candidate end
	self.audio:SetRegion(self.audioRegion,self.audioRegion and 1 or 0)
end
function A:_restoreDepthLights()
 local light=self.lighting;local saved=self.saved and self.saved.DepthLight
 if light and saved then for _,key in ipairs(DEPTH_LIGHT_KEYS)do
  if saved[key]~=nil then pcall(function()write(light,key,saved[key])end)end
 end end
 self.depthLightingActive=false
 if self.depthBloom then write(self.depthBloom,"Enabled",false);write(self.depthBloom,"Intensity",0)end
end
function A:_restoreLocalGrade()
 self:_restoreDepthLights()
 local light=self.lighting;local saved=self.saved
 if light and saved then
  light.FogColor=saved.FogColor;light.FogStart=saved.FogStart;light.FogEnd=saved.FogEnd
  if self.atmosphere and self.atmosphere.Parent==light and saved.Atmosphere then
   for k,value in pairs(saved.Atmosphere)do self.atmosphere[k]=value end
  end
 end
 if self.grade then
  write(self.grade,"TintColor",Color3.new(1,1,1));write(self.grade,"Brightness",0)
  write(self.grade,"Saturation",0);write(self.grade,"Contrast",0)
 end
end
local function readDepthLight(light,key)return light[key]end
local function blendDepthLight(light,key,old,target,alpha,restoring)
 if typeof(old)=="Color3"and typeof(target)=="Color3"then
  local difference=math.max(math.abs(old.R-target.R),math.abs(old.G-target.G),math.abs(old.B-target.B))
  if difference>.0005 then light[key]=old:Lerp(target,alpha);return false elseif restoring and old~=target then light[key]=target end
 elseif finite(old)and finite(target)then
  if math.abs(old-target)>.001 then light[key]=old+(target-old)*alpha;return false elseif restoring and old~=target then light[key]=target end
 end
 return true
end
function A:_applyDepthLights(profile,p,alpha)
 local light=self.lighting;local saved=self.saved and self.saved.DepthLight
 if not light or not saved then return end
 local targets=saved
 if profile then
  self.depthLightingActive=true
  local dark=profile.Darkness
  targets=self.depthLightTargets or {};self.depthLightTargets=targets
  targets.Ambient=p.Ambient:Lerp(rgb(4,11,14),dark)
  targets.OutdoorAmbient=p.Outdoor:Lerp(rgb(7,16,20),dark)
  targets.Brightness=saved.Brightness and math.max(0,saved.Brightness*profile.Sunlight)
  targets.EnvironmentDiffuseScale=saved.EnvironmentDiffuseScale and saved.EnvironmentDiffuseScale*profile.DiffuseFactor
  targets.EnvironmentSpecularScale=saved.EnvironmentSpecularScale and saved.EnvironmentSpecularScale*profile.SpecularFactor
 end
 if profile or self.depthLightingActive then
  local settled=true
  for _,key in ipairs(DEPTH_LIGHT_KEYS)do
   local target=targets[key]
   if saved[key]~=nil and target~=nil then
    local ok,old=pcall(readDepthLight,light,key)
    if ok then
     local mixed,done=pcall(blendDepthLight,light,key,old,target,alpha,not profile)
     if not mixed or not done then settled=false end
    end
   end
  end
  if not profile and settled then self.depthLightingActive=false end
 end
 local bloom=self.depthBloom
 if bloom and bloom.Parent==light then
  -- A newly streamed authored bloom also suppresses ours. Never stack.
  local foreign=false
  for _,child in ipairs(light:GetChildren())do if child~=bloom and child:IsA("BloomEffect")then foreign=true;break end end
  local target=if profile and not foreign then profile.BloomIntensity else 0
  local nextValue=bloom.Intensity+(target-bloom.Intensity)*alpha
  if foreign or (not profile and nextValue<.001)then nextValue=0 end
  write(bloom,"Intensity",nextValue,.0001);write(bloom,"Enabled",nextValue>.001)
  if profile and not foreign then write(bloom,"Size",profile.BloomSize);write(bloom,"Threshold",profile.BloomThreshold,.0001)end
 end
end
function A:_grade(key,impact,dt,surfaceStorm,cp,region)
	local p=BLENDS[key];local numeric=tonumber(impact and impact.Intensity);local intensity=math.clamp(finite(numeric)and numeric or 0,0,1)
 local fog,tint,brightness,fogEnd,density,haze=p.Fog,p.Tint,p.Bright,p.FogEnd,p.Density,p.Haze
 local profile
 if region and cp.Y<-.15 and p.Ambient then
  local ok,sun=pcall(function()return self.sunProvider and self.sunProvider() or self.lighting:GetSunDirection()end)
  local _,elevation=Optics.RefractedSunDirection(ok and sun or nil)
  profile=Optics.DepthPresentation(math.max(0,Config.WaterlineY-cp.Y),elevation or 0,impact and impact.Kind,intensity,self.mobile,self.reducedMotion()==true)
  if profile then
   fog=fog:Lerp(rgb(5,13,18),profile.Darkness*.95);tint=tint:Lerp(rgb(209,235,237),profile.Darkness*.35)
   brightness+=profile.GradeBrightness;fogEnd=math.max(32,fogEnd*profile.FogDistance)
   density+=profile.DensityAdd;haze+=profile.HazeAdd
  end
 end
 -- Weather may add turbidity and hue, never luminous fog to sunless water.
 -- Preserve the blue shallow palette; attenuate event fog color in
 -- the same transition to the dark layer.
 local weatherDark=if profile then math.clamp((Config.WaterlineY-cp.Y-30)/35,0,1)else 0
 if impact and impact.Kind=="Stormfront" then fog=fog:Lerp(rgb(65,121,148):Lerp(rgb(7,18,25),weatherDark),intensity*.48);tint=tint:Lerp(rgb(169,204,220),intensity*.42);brightness-=intensity*.045;fogEnd*=1-intensity*.24;density+=intensity*.06
 elseif impact and impact.Kind=="SiltBloom" then fog=fog:Lerp(rgb(111,132,150):Lerp(rgb(17,22,24),weatherDark),intensity*.64);tint=tint:Lerp(rgb(198,214,230),intensity*.43);fogEnd=math.max(profile and 32 or 88,fogEnd*(1-intensity*.42));density+=intensity*.055;haze+=intensity*.23
 elseif impact and impact.Kind=="Whirlpool" then fog=fog:Lerp(rgb(83,165,180):Lerp(rgb(8,21,24),weatherDark),intensity*.30);fogEnd*=1-intensity*.09 end
	-- Exterior storm grade is separate from the underwater current/optics
	-- intensity, so an above-water camera can see an actual approaching storm.
	local skyStorm=math.clamp(tonumber(surfaceStorm)or 0,0,1)
 if skyStorm>0 then
		fog=fog:Lerp(rgb(78,101,118),skyStorm*.72);tint=tint:Lerp(rgb(168,193,207),skyStorm*.68)
		brightness-=skyStorm*.19;fogEnd*=1-skyStorm*.42;density+=skyStorm*.095;haze+=skyStorm*.44
	end
	local alpha=1-math.exp(-math.max(0,dt)*2.66);local light=self.lighting
 write(self.grade,"TintColor",self.grade.TintColor:Lerp(tint,alpha),.0001)
 write(self.grade,"Brightness",self.grade.Brightness+(brightness-self.grade.Brightness)*alpha,.00005)
 write(self.grade,"Saturation",self.grade.Saturation+(p.Sat-self.grade.Saturation)*alpha,.00005)
 write(self.grade,"Contrast",self.grade.Contrast+((profile and profile.GradeContrast or .035)-self.grade.Contrast)*alpha,.00005)
 write(light,"FogColor",light.FogColor:Lerp(fog,alpha),.0001)
 write(light,"FogStart",math.max(0,light.FogStart+((profile and profile.FogStart or 12)-light.FogStart)*alpha),.005)
 self:_applyDepthLights(profile,p,alpha)
 write(light,"FogEnd",light.FogEnd+(fogEnd-light.FogEnd)*alpha,.01)
	-- Roblox ignores Fog* when Atmosphere exists. Change only supported properties
	-- of the captured instance and restore them on teardown.
	if self.atmosphere and self.atmosphere.Parent==light then
		local at=self.atmosphere
  write(at,"Color",at.Color:Lerp(fog,alpha),.0001);write(at,"Decay",at.Decay:Lerp(tint,alpha),.0001)
  write(at,"Density",at.Density+(math.clamp(density,0,profile and .48 or .35)-at.Density)*alpha,.00005)
  write(at,"Haze",at.Haze+(math.clamp(haze,0,1.5)-at.Haze)*alpha,.00005)
  write(at,"Glare",at.Glare+((profile and .05*profile.Sunlight or .05)-at.Glare)*alpha,.00005);write(at,"Offset",at.Offset+(.08-at.Offset)*alpha,.00005)
	end
end
-- Local-only native sky changes. Never replace any authored Sky, lighting
-- clock or global weather object. Keep original values and restore exactly.
function A:_restoreStormSky()
	local s=self.stormSky
	if not s then return end
	if s.Exposure~=nil then pcall(function()self.lighting.ExposureCompensation=s.Exposure end)end
	local clouds=s.Clouds
	if clouds then
		if s.OwnClouds then clouds:Destroy()
		elseif clouds.Parent then pcall(function()
			clouds.Cover=s.Cover;clouds.Density=s.Density;clouds.Color=s.Color;clouds.Enabled=s.Enabled
		end)end
	end
	self.stormSky=nil
end
function A:_surfaceSky(level)
	if level<=.001 then self:_restoreStormSky();return end
	if not self.stormSky then
		local s={}
		local got,exposure=pcall(function()return self.lighting.ExposureCompensation end)
		if got and finite(exposure)then s.Exposure=exposure end
		local terrain=workspace:FindFirstChildOfClass("Terrain")
		if terrain then
			local clouds=terrain:FindFirstChildOfClass("Clouds")
			if clouds then
				local ok=pcall(function()s.Cover=clouds.Cover;s.Density=clouds.Density;s.Color=clouds.Color;s.Enabled=clouds.Enabled end)
				if ok then s.Clouds=clouds end
			else
				local ok,c=pcall(function()
					local n=Instance.new("Clouds");n.Name="ClientV12StormfrontClouds"
					n.Cover=0;n.Density=.25;n.Color=rgb(214,226,231);n.Enabled=true;n.Parent=terrain;return n
				end)
				if ok and c then s.Clouds=c;s.OwnClouds=true;s.Cover=0;s.Density=.25;s.Color=rgb(214,226,231);s.Enabled=true end
			end
		end
		self.stormSky=s
	end
	local s=self.stormSky
	-- Native cloud and lighting writes need not run each frame at the same
	-- stable event intensity. Keep small smooth quantized increments.
	level=math.floor(level*200+.5)/200
	if s.LastLevel==level then return end;s.LastLevel=level
	if s.Exposure~=nil then pcall(function()self.lighting.ExposureCompensation=math.clamp(s.Exposure-level*.55,-5,5)end)end
	if s.Clouds and s.Clouds.Parent then pcall(function()
		s.Clouds.Enabled=true
		s.Clouds.Cover=s.Cover+(math.max(s.Cover,.88)-s.Cover)*level
		s.Clouds.Density=s.Density+(math.max(s.Density,.83)-s.Density)*level
		s.Clouds.Color=s.Color:Lerp(rgb(82,101,117),level*.83)
	end)end
end
-- Native geometry streaks are original, light and pooled. They never emit
-- under water or inside the aquarium, have no collisions or external IDs.
-- Verified textures are optional; no fabricated asset IDs. Emitters replace
-- geometric fallback, never add a second layer. Rate × max Lifetime bounds
-- desktop and handheld live particles near the player.
function A:_emitterOff(e)
 if not e then return end
 if e.Enabled then e.Enabled=false;pcall(function()e:Clear()end)end
end
function A:_opticEmitter(parent,name,texture,kind)
 local e=Instance.new("ParticleEmitter")
 local ok=pcall(function()
  e.Name=name;e.Texture=texture;e.Enabled=false;e.LightEmission=.16;e.LightInfluence=.25;e.Rate=0;e.Acceleration=Vector3.zero;e.LockedToPart=false
  e.Shape=Enum.ParticleEmitterShape.Box;e.ShapeStyle=Enum.ParticleEmitterShapeStyle.Volume
  e.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.2,.45),NumberSequenceKeypoint.new(.72,.68),NumberSequenceKeypoint.new(1,1)})
  if kind=="rain"then
   e.Lifetime=NumberRange.new(.45,.64);e.Speed=NumberRange.new(22,30);e.EmissionDirection=Enum.NormalId.Bottom
   e.Size=NumberSequence.new(1.2);e.Orientation=Enum.ParticleOrientation.VelocityParallel;e.Squash=NumberSequence.new(-.7);e.SpreadAngle=Vector2.new(6,6)
  else
   local bubble=kind=="bubble";e.EmissionDirection=Enum.NormalId.Top;e.Speed=NumberRange.new(.18,.48);e.Lifetime=NumberRange.new(1.9,2.8)
   e.Size=NumberSequence.new(bubble and .18 or .095);e.SpreadAngle=Vector2.new(32,32)
   e.Color=ColorSequence.new(bubble and rgb(193,236,234)or rgb(173,218,206))
  end
  e.Parent=parent
 end)
 if not ok then e:Destroy();return nil end
 return e
end
function A:_stormRain(cp,level,impact,now)
 if self.rainId and level>.16 and cp.Y>.25 then
  if not self.rainEmitterRoot then self.rainEmitterRoot=part(self.root,"LocalSoftRainVolume");self.rainEmitterRoot.Size=Vector3.new(42,.1,42)end
  if not self.rainEmitter then self.rainEmitter=self:_opticEmitter(self.rainEmitterRoot,"AirborneRain",self.rainId,"rain")end
  local e=self.rainEmitter
  if e then
   write(self.rainEmitterRoot,"Position",cp+Vector3.new(0,13,0));write(e,"Texture",self.rainId)
   local d=impact and impact.SurfaceDirection;local wind=typeof(d)=="Vector3"and Vector3.new(d.X,0,d.Z)or Vector3.new(.7,0,.3)
   write(e,"Acceleration",wind*8-Vector3.yAxis*15)
   write(e,"Rate",(self.mobile and 25 or 54)*level*(self.reducedMotion()==true and .5 or 1),.01);write(e,"Enabled",true)
   for _,p in ipairs(self.rain)do hidePart(p)end;return
  end
 end
 self:_emitterOff(self.rainEmitter)
	local reduced=self.reducedMotion()==true
	local limit=self.mobile and 18 or 36;if reduced then limit=math.floor(limit*.5)end
	local visible=if level>.16 then math.min(limit,math.max(1,math.floor(limit*level+.5)))else 0
	if visible>0 then
		for i=#self.rain+1,visible do
			local p=part(self.root,"StormfrontRain_"..i);p.Material=Enum.Material.SmoothPlastic
			p.Color=rgb(183,218,229);self.rain[i]=p
		end
	end
	local wind=Vector3.new(.7,0,.3);local d=impact and impact.SurfaceDirection
	if typeof(d)=="Vector3" then local horizontal=Vector3.new(d.X,0,d.Z);if horizontal.Magnitude>.05 then wind=horizontal.Unit end end
	local fall=if reduced then 19 else 34
	local gx=math.floor(cp.X/16+.5)*16;local gz=math.floor(cp.Z/16+.5)*16
	local top=math.max(20,cp.Y+22);local bottom=math.max(.8,cp.Y-8);local height=math.max(1,top-bottom)
 local velocity=Vector3.new(wind.X*7,-fall,wind.Z*7).Unit
	for i,p in ipairs(self.rain)do
		if i>visible then hidePart(p)
		else
			local phase=(now*fall/30+i*.61803398875)%1
			local x=gx+((i*7.271)%40-20)+wind.X*phase*4.5
			local z=gz+((i*13.127)%40-20)+wind.Z*phase*4.5
			local pos=Vector3.new(x,top-height*phase,z)
			local length=(reduced and .48 or .90)+(i%3)*.18+level*.30
   write(p,"Size",Vector3.new(.037+(i%2)*.014,.037,length))
			p.CFrame=CFrame.lookAt(pos,pos+velocity);write(p,"Transparency",math.clamp(.76-level*.20+(i%4)*.036,.40,.89))
		end
	end
end
function A:_opticalCast(origin,displacement,habitats)
 if not habitats then return nil end
 if self.raycast then return self.raycast(origin,displacement,habitats)end
 if self.opticalHabitat~=habitats then
  local q=RaycastParams.new();q.FilterType=Enum.RaycastFilterType.Include;q.FilterDescendantsInstances={habitats};q.IgnoreWater=true
  self.opticalRayParams=q;self.opticalHabitat=habitats
 end
 return workspace:Raycast(origin,displacement,self.opticalRayParams)
end
-- Validate true ray-hit parts, including native source replacement and
-- movement. No projected card from an expired/removed/incompatible hit.
local function hitSignature(instance)
 local ok,cf,size,query=pcall(function()return instance.CFrame,instance.Size,instance.CanQuery end)
 if ok then return {Pose=cf,Size=size,Query=query}end
 return nil
end
local function oneHit(instance,signature,habitats)
 if not instance or not instance.Parent or not instance:IsDescendantOf(habitats)then return false end
 if signature then
  local sig=hitSignature(instance)
  if not sig or sig.Pose~=signature.Pose or sig.Size~=signature.Size or sig.Query~=signature.Query then return false end
 end
 return true
end
local function validHit(row,habitats)
 if not row.Hit then return true end -- cached miss; remain hidden until next validation.
 if not oneHit(row.Hit,row.Signature,habitats)then return false end
 for _,extra in ipairs(row.ExtraHits or {})do if not oneHit(extra.Hit,extra.Signature,habitats)then return false end end
 return true
end
local function trustedBed(instance)
 return instance and instance:GetAttribute("TT_RadialNativeFloor")==true
end
local function realBedPoint(hit)
 if not hit or not hit.Instance or not trustedBed(hit.Instance)then return false end
 local expected=Config.FloorAt(hit.Position)
 return expected~=nil and math.abs(hit.Position.Y-expected)<=.32 and hit.Normal.Y>.57
end
function A:_watchOpticalHabitat(habitats)
 if self.opticalWatch==habitats then return end
 for _,link in ipairs(self.opticalConnections or {})do link:Disconnect()end
 self.opticalConnections={};self.opticalWatch=habitats;self.opticalDirty=true
 if habitats then
  -- Fresh collidable geometry streaming in/out can invalidate a formerly
  -- clear light path before its normal refresh. No extra raycasts per object.
  local function dirty(node)
   if node:IsA("BasePart")then self.opticalDirty=true end
  end
  for _,name in ipairs({"DescendantAdded","DescendantRemoving"})do
   local ok,link=pcall(function()return habitats[name]:Connect(dirty)end)
   if ok and link then self.opticalConnections[#self.opticalConnections+1]=link end
  end
 end
end
function A:_clearCausticWork()
 self.causticGrid=nil;self.causticCache={};self.causticWanted=nil
 for _,c in ipairs(self.caustics)do c.Valid=false;c.Record=nil end
end
function A:_projectCaustics(cp,zone,now,habitats,region)
 local haveTexture=false
 for _,c in ipairs(self.caustics)do if c.Texture then haveTexture=true;break end end
 if not haveTexture or not region or not habitats then if self.causticGrid~=nil then self:_clearCausticWork()end;return end
 if self.causticHabitat~=habitats then
  self:_clearCausticWork();self.causticHabitat=habitats
  if not self.raycast then
   local q=RaycastParams.new();q.FilterType=Enum.RaycastFilterType.Include;q.FilterDescendantsInstances={habitats};q.IgnoreWater=true;self.causticRayParams=q
  end
 end
 local params=self.causticRayParams
 local function cast(a,b)if self.raycast then return self.raycast(a,b,habitats)end;return workspace:Raycast(a,b,params)end
 local n=self.mobile and 2 or 3
 local gx,gz=math.floor(cp.X/15+.5)*15,math.floor(cp.Z/15+.5)*15
 local grid=tostring(Config.Version)..":"..region.Id..":"..tostring(gx)..":"..tostring(gz)
 if self.causticGrid~=grid or not self.causticWanted then
  self.causticGrid=grid;self.causticWanted={}
  for i,c in ipairs(self.caustics)do
   local x=gx+((i-1)%n-math.floor(n/2))*15
   local z=gz+(math.floor((i-1)/n)-math.floor(n/2))*15
   local water=Config.RegionFootprintAt(x,z);local bed=water and Config.FloorAt(x,z)
   if water and water.Id==region.Id and bed and bed>=-55.3 and Config.RegionContainsDisk(region.Id,Vector3.new(x,0,z),2.5)then
    self.causticWanted[i]={X=x,Z=z,Floor=bed,Key=grid:match("^[^:]*:[^:]*")..":"..tostring(x)..":"..tostring(z)..":"..tostring(bed)}
   else c.Valid=false;c.Record=nil end
  end
 end
 local cache=self.causticCache or {};self.causticCache=cache
 local due={};local freshness=self.mobile and .64 or .55
 -- At most 2 whole tiles on desktop / 1 on mobile at each optical step.
 -- Center+four corners are atomic validation, never an unverified full
 -- floor card. Keep a very short grace for a still-present old hit.
 local grace=freshness+.30
 local function apply(c,row)
  if c.Record~=row then
   c.Record=row
   if row and row.Pose then
    write(c.Part,"CFrame",row.Pose);write(c.Part,"Size",Vector3.new(row.Size,.035,row.Size))
    c.Depth=row.Depth;c.WorldX=row.X;c.WorldZ=row.Z
   end
  end
  c.Valid=row~=nil and row.Pose~=nil
 end
 for i,c in ipairs(self.caustics)do
  local w=self.causticWanted[i]
  if c.Texture and w then
   local row=cache[w.Key]
   if row and not validHit(row,habitats)then cache[w.Key]=nil;row=nil end
   local age=row and now-row.At or math.huge
   if age<0 then cache[w.Key]=nil;row=nil;age=math.huge end
   apply(c,if age<=grace then row else nil)
   if age>=freshness then
    due[#due+1]={Card=c,Wanted=w,Age=age,Distance=(w.X-cp.X)^2+(w.Z-cp.Z)^2}
   end
  else apply(c,nil)end
 end
 table.sort(due,function(a,b)
  if a.Age~=b.Age then return a.Age>b.Age end
  return a.Distance<b.Distance or a.Distance==b.Distance and a.Wanted.Key<b.Wanted.Key
 end)
 -- A raycast burst can never exceed ten/five for caustic tiles, plus
 -- eight/four actual sun shafts. Missing hits remain invisible.
 for i=1,math.min(#due,self.mobile and 1 or 2)do
  local work=due[i];local w=work.Wanted;local x,z=w.X,w.Z
  local displacement=Vector3.new(0,w.Floor-6,0)
  local hit=cast(Vector3.new(x,1,z),displacement)
  local row={At=now}
  if hit and hit.Normal.Y>.57 and hit.Instance and hit.Instance.Parent and hit.Instance:IsDescendantOf(habitats)then
   local radial=trustedBed(hit.Instance);local normal=hit.Normal;local right=normal:Cross(Vector3.zAxis)
   if right.Magnitude>.01 and (not radial or realBedPoint(hit))then
    right=right.Unit;local back=right:Cross(normal).Unit
    local size=if radial or hit.Instance.Name=="HabitatFloorCollision"then 14.2 else 3.2
    local contributors={};local known={[hit.Instance]=true}
    if size>5 then
     local half=size*.5
     for _,o in ipairs({{-half,-half},{half,-half},{-half,half},{half,half}})do
      local q=hit.Position+right*o[1]+back*o[2]
      local water=Config.RegionFootprintAt(q);local floor=water and Config.FloorAt(q)
      if not water or water.Id~=region.Id or not floor then size=3.2;break end
      local sample=cast(Vector3.new(q.X,1,q.Z),Vector3.new(0,floor-6,0))
      local same=sample and sample.Instance==hit.Instance
      local adjacent=radial and sample and realBedPoint(sample)and sample.Instance.Parent and sample.Instance:IsDescendantOf(habitats)
      if not(same or adjacent)or sample.Normal:Dot(normal)<.965 or math.abs((sample.Position-hit.Position):Dot(normal))>.30 then size=3.2;break end
      if not known[sample.Instance]then known[sample.Instance]=true;contributors[#contributors+1]={Hit=sample.Instance,Signature=hitSignature(sample.Instance)}end
     end
    end
    local fits=true
    if size<=5 and radial then
     -- Analytic conservative check for the small fallback when a large
     -- five-ray card crosses a crease or actual shore. No extra casts.
     local half=size*.5
     for _,o in ipairs({{-half,-half},{half,-half},{-half,half},{half,half}})do
      local q=hit.Position+right*o[1]+back*o[2];local water=Config.RegionFootprintAt(q);local bed=water and Config.FloorAt(q)
      if not water or water.Id~=region.Id or not bed or math.abs(q.Y-bed)>.46 then fits=false;break end
     end
    end
    if fits then
     row.Pose=CFrame.fromMatrix(hit.Position+normal*.095,right,normal,back)
     row.Size=size;row.Depth=math.max(0,-hit.Position.Y);row.X=hit.Position.X;row.Z=hit.Position.Z
     row.Hit=hit.Instance;row.Signature=hitSignature(hit.Instance);row.ExtraHits=if size>5 then contributors else nil
    end
   end
  end
  cache[w.Key]=row;apply(work.Card,row)
 end
 -- Short bounded cell cache; adjacent camera-cell moves can reuse already
 -- validated tiles. No unbounded geography history, even during teleport.
 local countCache=0;local oldest={}
 for key,row in pairs(cache)do
  if now-row.At>grace or now<row.At then cache[key]=nil
  else countCache+=1;oldest[#oldest+1]={Key=key,At=row.At}end
 end
 if countCache>36 then
  table.sort(oldest,function(a,b)return a.At<b.At or a.At==b.At and a.Key<b.Key end)
  for i=1,countCache-36 do cache[oldest[i].Key]=nil end
 end
end
function A:_rays(cp,zone,region,impact,now)
	local sun=self.sunProvider and self.sunProvider() or self.lighting:GetSunDirection();local ray,sunElevation=Optics.RefractedSunDirection(sun)
	local reduced=self.reducedMotion()==true
	local k=impact and impact.Kind or nil;local intensity=impact and math.clamp(tonumber(impact.Intensity) or 0,0,1) or 0
	local depth=math.max(0,-cp.Y);local transmit=Optics.LightTransmission(depth,sunElevation or 0,k,intensity)
	local visible=ray~=nil and region~=nil and cp.Y<-.15 and depth<52 and transmit>.035 and (not zone or zone.Id~="DeepGrotto")
	local gx=math.floor(cp.X/18+.5)*18;local gz=math.floor(cp.Z/18+.5)*18
	-- Light starts above mean waterline and points through water along the
	-- actual refracted sun direction. Endpoints respect real local floor.
	local localFloor=Config.FloorAt(cp)
	if ray then ray=Vector3.new(ray.X,ray.Y,ray.Z) end
 local habitatWorld=self.worldProvider();local habitats=habitatWorld and habitatWorld:FindFirstChild("Habitats")
 self:_watchOpticalHabitat(habitats)
 if self.opticalDirty then
  self.opticalDirty=false;self.rayGrid=nil;self:_clearCausticWork()
  for _,r in ipairs(self.rays)do r.Path=nil end
 end
 local grid=tostring(Config.Version)..":"..tostring(gx)..":"..tostring(gz)..":"..tostring(region and region.Id)
 for _,r in ipairs(self.rays)do
  if r.Path and r.Path.Hit and (not habitats or not validHit(r.Path,habitats))then self.rayGrid=nil;break end
 end
 local refresh=visible and (self.rayGrid~=grid or self.rayHabitat~=habitats or now>=(self.rayNext or 0))
 if refresh then self.rayGrid=grid;self.rayHabitat=habitats;self.rayNext=now+(self.mobile and .65 or .50)end
 for i,r in ipairs(self.rays) do
  if refresh then
   r.Path=nil
   local a=i*2.399;local rad=8+(i%3)*8
   local bx,bz=gx+math.cos(a)*rad,gz+math.sin(a)*rad
   local water=Config.RegionFootprintAt(bx,bz);local floor=water and Config.FloorAt(bx,bz)
   if water and water.Id==region.Id and floor then
    local endY=math.max(floor+.3,-54);local bottom=Vector3.new(bx,endY,bz)
    local distance=(endY-.25)/ray.Y;local top=bottom-ray*distance
    local topRegion=Config.RegionFootprintAt(top);local endRegion=Config.RegionAt(bottom)
    local half=Vector3.new(math.abs(top.X-bottom.X)*.5,0,math.abs(top.Z-bottom.Z)*.5)
    if topRegion and endRegion and topRegion.Id==region.Id and endRegion.Id==region.Id and Config.RegionContainsBox(region.Id,(top+bottom)*.5,half)then
     local hit=self:_opticalCast(top,bottom-top,habitats)
     if hit and typeof(hit.Position)=="Vector3"then
      distance=math.clamp((hit.Position-top):Dot(ray)-.13,0,distance);bottom=top+ray*distance
     end
     if distance>2 then
      local instance=hit and hit.Instance
      r.Path={Top=top,Bottom=bottom,Hit=instance,Signature=instance and hitSignature(instance)or nil}
     end
    end
   end
  end
  if visible and r.Path then
   write(r.A,"Position",r.Path.Top);write(r.B,"Position",r.Path.Bottom)
   local shimmer=reduced and 0 or math.sin(now*.37+i*.67)*.08
   write(r.Beam,"Width0",.85+(i%3)*.29+shimmer,.002);write(r.Beam,"Width1",5.7+(i%3)*1.3+shimmer,.002)
   write(r.Beam,"Brightness",.80*transmit+.15,.0005);write(r.Beam,"LightEmission",.17)
   local body=math.clamp(.985-.37*transmit,.64,.98)
   if r.BodyAlpha==nil or math.abs(r.BodyAlpha-body)>=.001 then
    r.BodyAlpha=body
    r.Beam.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.99),NumberSequenceKeypoint.new(.20,body),NumberSequenceKeypoint.new(.70,math.min(.985,body+.12)),NumberSequenceKeypoint.new(1,1)})
   end
   write(r.Beam,"Enabled",true)
  else write(r.Beam,"Enabled",false);if not visible then r.Path=nil end end
 end
 if not visible then self.rayGrid=nil end
	-- Sparse projected caustics, real surface sampled at low rate and flowing
	-- texture offsets at visual rate. No screen-space overlay.
 if visible and localFloor and cp.Y-localFloor<42 then self:_projectCaustics(cp,zone,now,habitats,region)
 elseif self.causticGrid~=nil then self:_clearCausticWork()end
	self.causticPhase=Optics.AdvanceCausticPhase(self.causticPhase,now,reduced)
 local phase=self.causticPhase
 for _,c in ipairs(self.caustics) do
  if c.Texture and c.Valid and visible and phase then
			local transmission=Optics.CausticTransmission(c.Depth,sunElevation or 0,k,intensity)
   write(c.Part,"Transparency",transmission>.018 and .995 or 1)
   write(c.Texture,"Color3",rgb(198,244,238))
   write(c.Texture,"Transparency",math.clamp(.99-.67*transmission^.60,.34,1),.0005)
   write(c.Texture,"OffsetStudsU",((c.WorldX or 0)+phase.CoarseU)%15,.0005)
   write(c.Texture,"OffsetStudsV",((c.WorldZ or 0)+phase.CoarseV)%15,.0005)
   if c.Texture2 then
    write(c.Texture2,"Color3",rgb(177,226,237));write(c.Texture2,"Transparency",math.clamp(.99-.37*transmission^.72,.60,1),.0005)
    write(c.Texture2,"OffsetStudsU",((c.WorldX or 0)+phase.FineU)%21,.0005)
    write(c.Texture2,"OffsetStudsV",((c.WorldZ or 0)+phase.FineV)%21,.0005)
   end
		else
			hidePart(c.Part);if c.Texture then write(c.Texture,"Transparency",1)end;if c.Texture2 then write(c.Texture2,"Transparency",1)end
		end
	end
end

local function wetEmitterBox(cp,region)
 for _,h in ipairs({12,8,4,1.8})do
  local half=Vector3.new(h,2,h)
  if Config.RegionContainsBox(region.Id,cp,half)then
   local floor=Config.MaxFloorInBox(cp,half)
   if floor and floor<-.8 then
    local hy=math.min(2,(-floor-.5)*.5);local low=floor+hy+.25;local high=-hy-.25
    if low<=high then return Vector3.new(cp.X,math.clamp(cp.Y-2,low,high),cp.Z),Vector3.new(h*2,hy*2,h*2)end
   end
  end
 end
 return nil
end

function A:_waterMotes(cp,region,impact,now)
	local underwater=region~=nil and cp.Y<0 and cp.Y>=-145
 local reduced=self.reducedMotion()==true
 local center,extent;if underwater and cp.Y< -3 then center,extent=wetEmitterBox(cp,region)end
 if center and extent and (self.moteId or self.bubbleId)then
  if not self.ambientEmitterRoot then self.ambientEmitterRoot=part(self.root,"LocalMicroParticleVolume");self.ambientEmitterRoot.Size=Vector3.new(24,4,24)end
  write(self.ambientEmitterRoot,"Position",center);write(self.ambientEmitterRoot,"Size",extent)
  if self.moteId and not self.moteEmitter then self.moteEmitter=self:_opticEmitter(self.ambientEmitterRoot,"WaterMicroParticles",self.moteId,"mote")end
  if self.bubbleId and not self.bubbleEmitter then self.bubbleEmitter=self:_opticEmitter(self.ambientEmitterRoot,"SmallRisingBubbles",self.bubbleId,"bubble")end
  local used=false
  local medium=Optics.ParticleMediumProfile(math.max(0,-cp.Y),impact and impact.Kind,impact and impact.Intensity,self.mobile,reduced)
  if self.moteId and self.moteEmitter and medium then
   local e=self.moteEmitter;write(e,"Texture",self.moteId);write(e,"Rate",medium.MoteRate,.01)
   write(e,"LightInfluence",medium.MoteInfluence,.001);write(e,"LightEmission",medium.MoteEmission,.001)
   write(e,"Enabled",true);used=true
  else self:_emitterOff(self.moteEmitter)end
  if self.bubbleId and self.bubbleEmitter and medium then
   local e=self.bubbleEmitter;write(e,"Texture",self.bubbleId);write(e,"Rate",medium.BubbleRate,.01)
   write(e,"LightInfluence",medium.BubbleInfluence,.001);write(e,"LightEmission",medium.BubbleEmission,.001)
   write(e,"Enabled",true);used=true
  else self:_emitterOff(self.bubbleEmitter)end
  if used then for _,p in ipairs(self.bubbles)do hidePart(p)end;return end
 else self:_emitterOff(self.moteEmitter);self:_emitterOff(self.bubbleEmitter)end
	for i,p in ipairs(self.bubbles) do
		if underwater then
			local a=i*2.399;local rr=6+(i%7)*2.3
			local y=cp.Y-7+((i*.91+now*(reduced and .34 or .59))%13)
			local x=math.floor(cp.X/5)*5+math.cos(a)*rr;local z=math.floor(cp.Z/5)*5+math.sin(a)*rr
			local at=Vector3.new(x+.35*math.sin(now*.5+i),y,z+.22*math.cos(now*.4+i))
   local r=if y<-.20 then Config.RegionAt(at)else nil
   if r and r.Id==region.Id then
    p.Position=at
    write(p,"Size",Vector3.one*(.07+(i%5)*.025))
    write(p,"Transparency",.72+(i%4)*.045)
			else hidePart(p)end
		else hidePart(p)end
	end
end
local function motionVec(x)
 return typeof(x)=="Vector3"and finite(x.X)and finite(x.Y)and finite(x.Z)
end
local function activeMotion(phase)return phase=="Flight"or phase=="Capture"end
-- Artist-defined Searchlight markers are housing centers. The visible lens
-- protrusion along the actual forward -Z axis is .3725 GUPPY/.400 KRAKEN and
-- .2225 MANTA/TORTOISE studs in build_fleet.py. Start just past that lens, not
-- inside its opaque shell: shadowed headlights otherwise illuminate nothing.
local LAMP_OFFSETS={["GUPPY-01"]=.40,["MANTA-02"]=.25,["TORTOISE-03"]=.25,["KRAKEN-04"]=.43}
local function lampModel(root)
 local m=root and root.Parent
 if m and m.Parent and root:IsA("BasePart")and root.Name=="SubRoot"and m:IsA("Model")and m:FindFirstChild("SubRoot")==root and m:GetAttribute("TT_V12RigReady")==true then
  local offset=LAMP_OFFSETS[m:GetAttribute("TT_V12FrameId")]
  if offset then return m,offset end
 end
 return nil,nil
end
local function validLampMarker(root,a)
 return a and a.Parent==root and a:IsA("Attachment")and(a.Name=="Searchlight_L"or a.Name=="Searchlight_R")
  and motionVec(a.CFrame.Position)and a.CFrame.Position.Z<-.05 and a.CFrame.LookVector:Dot(-Vector3.zAxis)>.85
end
local function dropLamp(l)
 -- A streamed-out author socket can destroy the light before this
 -- client reconcile. Destruction is idempotent even on that edge.
 pcall(function()
  local emitter=l.Parent
  if emitter and emitter:IsA("Attachment")and emitter.Name=="ClientV12LampEmission"then emitter:Destroy()else l:Destroy()end
 end)
end
local function clearLampMap(list)
 for _,l in pairs(list or {})do dropLamp(l)end
end
function A:_reconcileLampMap(root,prior,remote)
 prior=prior or {};local nextLights={};local ordered={};local named={}
 local _,offset=lampModel(root)
 if offset then
  -- Two known direct child sockets; no descendant search or fake lamp when
  -- the real visual has not streamed / passed the import gate.
  for _,a in ipairs(root:GetChildren())do
   if validLampMarker(root,a)and not named[a.Name]then
    named[a.Name]=true
    local l=prior[a];local emitter=l and l.Parent
    if not emitter or emitter.Parent~=a then
     if l then dropLamp(l)end
     emitter=Instance.new("Attachment");emitter.Name="ClientV12LampEmission";emitter.CFrame=CFrame.new(0,0,-offset);emitter.Parent=a
     l=Instance.new("SpotLight");l.Name="ClientV12Searchlight";l.Face=Enum.NormalId.Front
     l.Angle=58;l.Range=0;l.Brightness=0;l.Enabled=false;l.Color=rgb(221,243,238)
     -- Only the local desktop pair may cast shadows. No dynamic shadow
     -- cost for observer lamps or low-end mobile.
     l.Shadows=not(self.mobile or remote);l.Parent=emitter
    end
    nextLights[a]=l;ordered[#ordered+1]=l
   end
  end
 end
 for a,l in pairs(prior)do if nextLights[a]~=l then dropLamp(l)end end
 return nextLights,ordered
end
function A:_checkMarkers(root)
 local now=self.now()
 if root==self.lastRoot and now<(self.markerRetryAt or 0)then return end
 self.markerRetryAt=now+1.1;self.lastRoot=root;self.markerCache={}
 if root and root.Parent then
  for _,a in ipairs(root:GetChildren())do
   if a:IsA("Attachment")and a.Name:match("_BubbleExit$")and #self.markerCache<4 then self.markerCache[#self.markerCache+1]=a end
  end
 end
 self.searchlightByAttachment,self.searchlights=self:_reconcileLampMap(root,self.searchlightByAttachment,false)
end
local function lampAvailable(root,cp,distance)
 local m=lampModel(root);local p=m and root.CFrame.Position
 if not p or not motionVec(p)or p.Y>=Config.WaterlineY-.08 or not Config.RegionAt(p)or (p-cp).Magnitude>distance then return nil end
 return m
end
function A:_setLampMap(root,map,on,bright,remote)
 for a,l in pairs(map or {})do
  local emit=l.Parent
  if not emit or emit.Parent~=a then
   dropLamp(l);map[a]=nil;continue
  end
  local enable=false
  if on and validLampMarker(root,a)and emit and emit.Parent==a then
   local origin=(root.CFrame*a.CFrame*emit.CFrame).Position
   enable=origin.Y<Config.WaterlineY-.08 and Config.RegionAt(origin)~=nil
  end
  -- A proper directional cone for normal navigation, still a soft low
  -- beam when the player dims their lamps. These don't query or reveal
  -- hidden fish, loot, or map data.
  local b=if not enable then 0 elseif bright then (if remote then 1.50 elseif self.mobile then 2.65 else 3.0)else (if remote then .27 else .40)
  local range=if bright then (if remote then 42 elseif self.mobile then 52 else 64)else (if remote then 18 elseif self.mobile then 22 else 26)
  if l.Enabled~=enable then l.Enabled=enable end
  if l.Brightness~=b then l.Brightness=b end
  if l.Range~=range then l.Range=range end
 end
end
function A:_clearObserverLamps()
 local prior=self.observerLamp
 if prior then clearLampMap(prior.Lights);self.observerLamp=nil end
end
function A:_setObserverLampTarget(row)
 local prior=self.observerLamp
 if not row or not prior or prior.Root~=row.Root or prior.Id~=row.Id or prior.Generation~=row.Generation then
  self:_clearObserverLamps()
  if not row then return end
  prior={Root=row.Root,Id=row.Id,Generation=row.Generation,Lights={}}
  self.observerLamp=prior
 end
 prior.Lights=self:_reconcileLampMap(prior.Root,prior.Lights,true)
end
-- Visible local navigation-lamp scatter in thick water. Reuse verified
-- gradient texture and the real lamp emitter; this is only a soft Beam,
-- never a dynamic light, target scan, hit effect or physics query outside
-- the same visual habitat geometry. Two/one pooled proxy endpoints.
function A:_hideLampShafts()
 for _,row in pairs(self.lampShafts or {})do write(row.Beam,"Enabled",false);row.Path=nil end
 self.lampShaftNext=nil
end
local function clearLampDistance(origin,direction,distance,region)
 -- Conservative whole visual corridor (+ margin) must stay in authored
 -- water above its highest true seabed, including radial transitions.
 for _=1,4 do
  local finish=origin+direction*distance
  local margin=math.min(2.1,distance*.085)
  local extent=Vector3.new(math.abs(finish.X-origin.X)*.5+margin,0,math.abs(finish.Z-origin.Z)*.5+margin)
  local center=(origin+finish)*.5
  if distance>=3 and math.max(origin.Y,finish.Y)<-margin-.12 and Config.RegionContainsBox(region.Id,center,extent) then
   local floor=Config.MaxFloorInBox(center,extent)
   if floor and math.min(origin.Y,finish.Y)>floor+margin+.12 then return distance end
  end
  distance*=.60
 end
 return nil
end
function A:_lampVolumes(root,on,bright,cp,now)
 if not on or not self.lampShaftTexture or not self.root or cp.Y> -12 or not finite(now) then self:_hideLampShafts();return end
 local world=self.worldProvider();local habitats=world and world:FindFirstChild("Habitats")
 local viewer=Config.RegionAt(cp)
 if not viewer or not habitats or not habitats.Parent then self:_hideLampShafts();return end
 local reduced=self.reducedMotion()==true;local cap=if self.mobile or reduced then 1 else 2
 local due=not self.lampShaftNext or now>=self.lampShaftNext
 if due then self.lampShaftNext=now+(self.mobile and .18 or .12)end
 local used={}
 local names={"Searchlight_L","Searchlight_R"}
 local live=0
 for _,name in ipairs(names)do
  local socket=root:FindFirstChild(name)
  local lamp=socket and self.searchlightByAttachment and self.searchlightByAttachment[socket]
  local emitter=lamp and lamp.Parent
  if live>=cap or not lamp or not lamp.Enabled or not emitter or emitter.Parent~=socket or not validLampMarker(root,socket)then continue end
  live+=1;used[name]=true
  local row=self.lampShafts[name]
  if not row then
   local endpoint=part(self.root,"LocalLampScatterEnd_"..name)
   local attachment=Instance.new("Attachment");attachment.Parent=endpoint
   local beam=Instance.new("Beam");beam.Name="LocalLampWaterScatter";beam.FaceCamera=true;beam.Enabled=false
   beam.Width0=.14;beam.Width1=1;beam.Segments=3;beam.TextureMode=Enum.TextureMode.Stretch;beam.TextureSpeed=0;beam.TextureLength=1
   beam.Color=ColorSequence.new(rgb(237,241,224),rgb(153,211,210));beam.Attachment0=emitter;beam.Attachment1=attachment;beam.Texture=self.lampShaftTexture
   beam.LightEmission=.12;beam.LightInfluence=0;beam.Brightness=.50;beam.Parent=endpoint
   row={End=endpoint,Beam=beam};self.lampShafts[name]=row
  end
  local pose=root.CFrame*socket.CFrame*emitter.CFrame
  local origin,direction=pose.Position,pose.LookVector
  local region=Config.RegionAt(origin)
  if not region or region.Id~=viewer.Id then row.Path=nil;write(row.Beam,"Enabled",false);continue end
  local path=row.Path
  if path and (path.Emitter~=emitter or path.Habitats~=habitats or path.Bright~=bright or self.opticalDirty or (path.Origin-origin).Magnitude>1.7 or path.Direction:Dot(direction)<.985 or (path.Hit and not validHit(path,habitats))) then row.Path=nil;path=nil end
  if due then
   local distance=clearLampDistance(origin,direction,if bright then (self.mobile and 22 or 28)else 11,region)
   row.Path=nil
   if distance then
    local hit=self:_opticalCast(origin,direction*distance,habitats)
    if hit and typeof(hit.Position)=="Vector3"then distance=math.clamp((hit.Position-origin):Dot(direction)-.2,0,distance)end
    if distance>=3 then
     local instance=hit and hit.Instance
     row.Path={Emitter=emitter,Habitats=habitats,Bright=bright,Origin=origin,Direction=direction,End=origin+direction*distance,
      Distance=distance,Hit=instance,Signature=instance and hitSignature(instance)or nil}
     path=row.Path
    else path=nil end
   else path=nil end
  end
  if path then
   local beam=row.Beam
   write(row.End,"Position",path.End);write(beam,"Attachment0",emitter);write(beam,"Texture",self.lampShaftTexture)
   write(beam,"Width1",math.min(4.2,path.Distance*.17),.005)
   local dark=math.clamp((-cp.Y-12)/46,0,1)
   local opacity=(.055+.095*dark)*(bright and 1 or .38)*(reduced and .70 or 1)
   if row.Opacity==nil or math.abs(row.Opacity-opacity)>.002 then
    row.Opacity=opacity
    beam.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.18,1-opacity),NumberSequenceKeypoint.new(.68,1-opacity*.42),NumberSequenceKeypoint.new(1,1)})
   end
   write(beam,"Enabled",true)
  else write(row.Beam,"Enabled",false)end
 end
 for name,row in pairs(self.lampShafts)do if not used[name]then write(row.Beam,"Enabled",false);row.Path=nil end end
end
function A:_headlights(state,root,cp,fresh)
 local m=lampAvailable(root,cp,self.mobile and 65 or 88)
 local active=fresh and state and m and activeMotion(state.Phase)
  and type(state.VehicleId)=="string"and #state.VehicleId>0 and #state.VehicleId<=128
  and finite(state.Generation)and state.Generation>=1 and state.Generation==math.floor(state.Generation)
  and state.VehicleId==m:GetAttribute("TT_V12VehicleId")and state.Generation==m:GetAttribute("TT_V12Generation")
  and type(state.SearchLightBright)=="boolean"
 self:_setLampMap(root,self.searchlightByAttachment,active,state and state.SearchLightBright==true)
 self:_lampVolumes(root,active,state and state.SearchLightBright==true,cp,self.now())
 local observer=self.observerLamp
 if observer then
  local other=lampAvailable(observer.Root,cp,42)
  local bright=other and other:GetAttribute("TT_V12SearchLightBright")
  if self.mobile or not other or observer.Root==root or not activeMotion(other:GetAttribute("TT_V12Phase"))
   or other:GetAttribute("TT_V12VehicleId")~=observer.Id or other:GetAttribute("TT_V12Generation")~=observer.Generation or type(bright)~="boolean"then
   self:_clearObserverLamps()
  else self:_setLampMap(observer.Root,observer.Lights,true,bright,true)end
 end
end
local function motionMarker(root,a)
 -- Native imported marker is rooted at the exact authored exit. Never
 -- invent a rear socket on missing/streaming geometry.
 if not root or not a or not a:IsA("Attachment")or a.Parent~=root then return nil end
 local cf=root.CFrame*a.CFrame
 if cf.LookVector:Dot(-root.CFrame.LookVector)<.45 then return nil end
 return cf
end
local function hideMotion(e)
 e.Life=0;e.SourceRoot=nil
 if e.Hidden then return end
 e.Hidden=true;hidePart(e.Part)
 if e.Billboard then write(e.Billboard,"Enabled",false)end
 if e.Texture then write(e.Texture,"Transparency",1)end
end
function A:_syncMotionTextures(now)
 if now<(self.motionTextureAt or 0)then return end
 self.motionTextureAt=now+1.3
 local reg=self.vfxTemplates()
 self.motionBubbleTexture=actualTexture(reg,"FX_SubBubble_Rim")or actualTexture(reg,"FX_AquaBubble")
 self.motionWakeTexture=actualTexture(reg,"FX_SubWake_Ripple")
end
function A:_drawBubble(e,size,opacity)
 local p=e.Part;local tex=self.motionBubbleTexture;e.Hidden=false
 p.Size=Vector3.one*size
 if tex then
  if not e.Billboard then
   local gui=Instance.new("BillboardGui");gui.Name="VerifiedBubbleRim";gui.Adornee=p;gui.AlwaysOnTop=false;gui.MaxDistance=90;gui.Enabled=false;gui.Parent=p
   local img=Instance.new("ImageLabel");img.Name="Rim";img.BackgroundTransparency=1;img.Size=UDim2.fromScale(1,1);img.Image="";img.ImageColor3=Color3.new(1,1,1);img.Parent=gui
   e.Billboard=gui;e.Image=img
  end
  hidePart(p);write(e.Billboard,"Enabled",true);e.Billboard.Size=UDim2.fromScale(size*1.45,size*1.45)
  write(e.Image,"Image",tex);write(e.Image,"ImageColor3",p.Color);e.Image.ImageTransparency=1-math.clamp(opacity,0,1)
 else
  if e.Billboard then write(e.Billboard,"Enabled",false)end
  -- Source-free soft, small physical sphere until real atlas is imported.
  p.Transparency=1-math.clamp(opacity*.68,0,1)
 end
end
function A:_surfacePop(position,direction,now)
 if not motionVec(position)or not motionVec(direction) or not Config.RegionAt(Vector3.new(position.X,Config.WaterlineY-.09,position.Z)) then return end
 if #self.surfaceWakes==0 then return end
 self.surfaceCursor=self.surfaceCursor%#self.surfaceWakes+1
 local e=self.surfaceWakes[self.surfaceCursor];e.Hidden=false
 e.Life=.55;e.Max=e.Life;e.Position=Vector3.new(position.X,Config.WaterlineY+.025,position.Z)
 local flat=Vector3.new(direction.X,0,direction.Z)
 e.Direction=if flat.Magnitude>.01 then flat.Unit else Vector3.zAxis
 e.Part.CFrame=CFrame.lookAt(e.Position,e.Position+e.Direction)
 e.Part.Color=rgb(202,241,231);e.Part.Material=Enum.Material.SmoothPlastic
end
function A:_spawnMotionBubble(root,markers,strength,drive,remote,crash)
 if not root or not root.Parent or #markers==0 or not finite(strength)or strength<=0 then return false end
 local total=#self.trails;local localCount=if self.mobile then 8 else 18
 if total<=localCount then return false end
 local idx
 if remote then self.remoteTrailCursor=self.remoteTrailCursor%(total-localCount)+1;idx=localCount+self.remoteTrailCursor
 else self.trailCursor=self.trailCursor%localCount+1;idx=self.trailCursor end
 local a=markers[(idx-1)%#markers+1];local cf=motionMarker(root,a)
 if not cf then return false end
 local pos=if self.markerPosition then self.markerPosition(a)else cf.Position
 if not motionVec(pos)or pos.Y>=Config.WaterlineY-.035 or not Config.RegionAt(pos) then return false end
 local e=self.trails[idx];local reduced=self.reducedMotion()==true
 local seed=(idx*2.399+math.floor((self.now()%1000)*11)*.71)
 local side=math.sin(seed)*(.22+.23*strength)
 local fwd=if crash then .65 else 1.20+3.8*strength+math.clamp(drive,0,1)*.70
 e.Position=pos+cf.LookVector*.10
 e.Velocity=cf.LookVector*fwd+cf.RightVector*side+Vector3.new(0,if crash then 1.8 else .55+.65*strength,0)
 e.Life=if reduced then .60 else .70+.11*(idx%4)+(if crash then .26 else 0)
 e.Max=e.Life;e.Hidden=false;e.SourceRoot=root;e.Remote=remote==true;e.Crash=crash==true
 e.BaseSize=(if crash then .205 else .150)+.055*(idx%4)+.088*strength
 e.Part.Shape=Enum.PartType.Ball;e.Part.Material=Enum.Material.SmoothPlastic
 e.Part.Color=if crash then rgb(181,230,230)elseif remote then rgb(172,217,214)else rgb(190,237,231)
 return true
end
function A:_sampleObserverMotion(cp,ownRoot,now)
 -- Carriers are anchored kinematic proxies, so AssemblyLinearVelocity is
 -- not a truthful observer speed. Measure their public world displacement
 -- at a bounded cadence, never publish or infer raw steering/throttle.
 if now<self.observerAt then return end
 self.observerAt=now+.22
 local folder=workspace:FindFirstChild("V12Submarines")
 local prev=self.observerSamples;local nextSamples={};local candidates={};local lamps={};local scanned=0
 if folder then for _,model in ipairs(folder:GetChildren())do
  if scanned>=6 then break end
  if model:IsA("Model")and model:GetAttribute("TT_V12RigReady")==true then
   scanned+=1
   local root=model:FindFirstChild("SubRoot");local vid=model:GetAttribute("TT_V12VehicleId");local gen=model:GetAttribute("TT_V12Generation")
   local phase=model:GetAttribute("TT_V12Phase")
   if root and root~=ownRoot and root:IsA("BasePart")and root.Parent==model and type(vid)=="string"and #vid>0 and finite(gen)
    and #vid<=128 and gen>=1 and gen==math.floor(gen) and (activeMotion(phase)or phase=="Crash")then
    local cf=root.CFrame;local p=cf.Position;local distance=(p-cp).Magnitude
    if not self.mobile and distance<=42 and activeMotion(phase)and type(model:GetAttribute("TT_V12SearchLightBright"))=="boolean"
     and lampAvailable(root,cp,42)then
     lamps[#lamps+1]={Root=root,Id=vid,Generation=gen,Distance=distance}
    end
    if p.Y<-.35 and distance<=(if self.mobile then 36 else 62)then
     local oldSample=prev[model];local row={Root=root,Pos=p,At=now,Id=vid,Generation=gen,Phase=phase,Distance=distance}
     nextSamples[model]=row
     if oldSample and oldSample.Root==root and oldSample.Id==vid and oldSample.Generation==gen then
      local delta=now-oldSample.At
      if delta>.10 and delta<.65 then
       local vel=(p-oldSample.Pos)/delta
       if motionVec(vel)and vel.Magnitude<=58 then
        local forward=math.max(0,vel:Dot(cf.LookVector))
        row.Crash=phase=="Crash"and model:GetAttribute("TT_V12Hull")==0 and (activeMotion(oldSample.Phase)or oldSample.Crash==true)
        row.Strength=if row.Crash and vel.Y<-.8 then .42 elseif activeMotion(phase)and activeMotion(oldSample.Phase)then math.clamp((forward-2.0)/22,0,.60)else 0
        if row.Strength>.05 then
         row.Markers={}
         for _,a in ipairs(root:GetChildren())do if a:IsA("Attachment")and a.Name:match("_BubbleExit$")and #row.Markers<4 and motionMarker(root,a)then row.Markers[#row.Markers+1]=a end end
         table.sort(row.Markers,function(a,b)return a.Name<b.Name end)
         if #row.Markers>0 then candidates[#candidates+1]=row end
        end
       end
      end
     end
    end
   end
  end
 end end
 table.sort(candidates,function(a,b)return a.Distance<b.Distance end)
 self.observerSamples=nextSamples;self.observerActive={}
 for i=1,math.min(self.mobile and 1 or 2,#candidates)do self.observerActive[i]=candidates[i]end
 table.sort(lamps,function(a,b)return a.Distance<b.Distance end)
 self:_setObserverLampTarget(lamps[1])
end
function A:_motionStep(dt,cp,now)
 for _,e in ipairs(self.trails)do
  if e.Life>0 and e.SourceRoot and e.SourceRoot.Parent then
   local previous=e.Position
   e.Life=math.max(0,e.Life-dt)
   e.Velocity=e.Velocity*math.exp(-dt*1.6)+Vector3.new(0,(if e.Crash then 1.65 else .85)*dt,0)
   e.Position+=e.Velocity*dt
   local ratio=math.clamp(1-e.Life/e.Max,0,1)
   if previous.Y<Config.WaterlineY-.03 and e.Position.Y>=Config.WaterlineY-.03 then
    self:_surfacePop(e.Position,e.Velocity,now);hideMotion(e)
   elseif e.Life<=0 or e.Position.Y>=Config.WaterlineY-.03 or (e.Position-cp).Magnitude>(if self.mobile then 53 else 85)then hideMotion(e)
   else
    e.Part.Position=e.Position
    local fade=math.min(1,ratio/.12)*math.max(0,1-ratio)^.67
    self:_drawBubble(e,e.BaseSize*(.82+.53*ratio),fade*(if e.Remote then .80 else .96))
   end
  else hideMotion(e) end
 end
 for _,e in ipairs(self.surfaceWakes)do
  if e.Life>0 then
   e.Life=math.max(0,e.Life-dt);local u=math.clamp(1-e.Life/e.Max,0,1)
   if e.Life<=0 or (e.Position-cp).Magnitude>72 then hideMotion(e)else
    local p=e.Part;local length=.28+1.18*u;local width=.20+.48*u
    p.Size=Vector3.new(width,.025,length)
    if self.motionWakeTexture then
     if not e.Texture then local t=Instance.new("Texture");t.Name="VerifiedSurfaceRipple";t.Face=Enum.NormalId.Top;t.Texture="";t.Parent=p;e.Texture=t end
     hidePart(p);write(e.Texture,"Texture",self.motionWakeTexture);e.Texture.StudsPerTileU=width;e.Texture.StudsPerTileV=length;e.Texture.Transparency=.44+.56*u
    else
     if e.Texture then write(e.Texture,"Transparency",1)end
     p.Transparency=.71+.29*u
    end
   end
  else hideMotion(e)end
 end
end
function A:_clearMotionEffects()
 self:_setLampMap(nil,self.searchlightByAttachment,false,false);self:_clearObserverLamps();self:_hideLampShafts()
 for _,pool in ipairs({self.trails,self.surfaceWakes,self.bursts})do for _,e in ipairs(pool)do hideMotion(e)end end
 self.observerActive={};self.observerSamples={};self.observerAt=0;self.spawnRate=0;self.observerCarry=0;self.crashCarry=0;self.crash=nil;self.localMotionState=nil;self.localMotionAt=nil
end
function A:_thrusters(dt,now,cp)
 local state,root=self.vehicleProvider();local drive,surge,forward=0,0,0
 if state~=self.localMotionState then self.localMotionState=state;self.localMotionAt=now end
 local fresh=self.localMotionAt~=nil and now-self.localMotionAt<=.62
 local active=fresh and state and root and root.Parent and activeMotion(state.Phase)and root.CFrame.Position.Y<-.35
 if active and motionVec(state.Velocity)then
  if finite(state.DriveActivity)then drive=math.clamp(state.DriveActivity,0,1)end
  if finite(state.DriveSurge)then surge=math.clamp(state.DriveSurge,0,1)end
  forward=math.max(0,state.Velocity:Dot(root.CFrame.LookVector))
 end
 self:_checkMarkers(root)
 if self.audio then
  -- Normal motion stays silent. Preserve genuine accepted current cue.
  local acousticActive=state and root and root.Parent and activeMotion(state.Phase)
  if not acousticActive then self.lastHullSample=nil
  elseif not self.lastHullSample or now-self.lastHullSample>=.1 then
   self.lastHullSample=now;self.audio:OnCurrentStress(state,self.hullEventProvider())
  end
 end
 self:_syncMotionTextures(now)
 local reduced=self.reducedMotion()==true
 local strength=math.clamp((forward-1.0)/12,0,1)*surge
 if active and surge>.09 and strength>.035 and #self.markerCache>0 and (root.CFrame.Position-cp).Magnitude<=65 then
  self.spawnRate=math.min(2,self.spawnRate+dt*(self.mobile and 10.5 or 19.5)*(if reduced then .50 else 1)*strength)
  while self.spawnRate>=1 do self.spawnRate-=1;self:_spawnMotionBubble(root,self.markerCache,strength,drive,false,false)end
 else self.spawnRate=0 end
 -- A fresh actual crash uses existing root/marker coordinates as it sinks.
 local cr=self.crash
 if cr and state and root==cr.Root and state.Phase=="Crash"and state.Hull==0 and finite(state.CrashEndsAt)and now<state.CrashEndsAt and now<cr.Until and root.Parent then
  self.crashCarry=math.min(2,self.crashCarry+dt*(self.mobile and 5 or 9)*(if reduced then .45 else 1))
  while self.crashCarry>=1 do self.crashCarry-=1;self:_spawnMotionBubble(root,self.markerCache,.72,0,false,true)end
 else self.crash=nil;self.crashCarry=0 end
 self:_sampleObserverMotion(cp,root,now)
 self:_headlights(state,root,cp,fresh)
 local remote=self.observerActive
 if #remote>0 then
  local r=remote[(self.remoteTrailCursor%#remote)+1]
  self.observerCarry=math.min(1.5,self.observerCarry+dt*(self.mobile and 3.6 or 6.7)*(if reduced then .45 else 1)*math.max(.25,r.Strength))
  if self.observerCarry>=1 then
   self.observerCarry-=1
   local m=r.Root.Parent
   if m and m:GetAttribute("TT_V12VehicleId")==r.Id and m:GetAttribute("TT_V12Generation")==r.Generation and m:GetAttribute("TT_V12Phase")==r.Phase
    and (r.Root.CFrame.Position-r.Pos).Magnitude<=2+58*math.max(0,now-r.At) then
    self:_spawnMotionBubble(r.Root,r.Markers,r.Strength,0,true,r.Crash)
   end
  end
 else self.observerCarry=0 end
 self.drive=drive
 self:_motionStep(dt,cp,now)
end
function A:_getPivot(m) if self.modelPivot then return self.modelPivot.Get(m) end;return m:GetPivot() end
function A:_setPivot(m,cf) if self.modelPivot then self.modelPivot.Set(m,cf) else m:PivotTo(cf) end end
local function decorativeBound(model,pivot,origin,key,scale)
 local authored=ArtBounds.Bounds[key]
 if not authored or typeof(origin)~="CFrame"or not finite(scale)or scale<=0 then return nil end
 local ok,cf,size=pcall(function()return model:GetBoundingBox()end)
 if ok and typeof(cf)=="CFrame"and typeof(size)=="Vector3"then
  -- Server-replicated decorative model may be awaiting a mesh descendant.
  -- Use authored maximum radius as well as actual observed bound; never
  -- shrink to partial streamed geometry.
  local lo,hi=authored[1],authored[2]
  local maxCorner=Vector3.new(math.max(math.abs(lo.X),math.abs(hi.X)),math.max(math.abs(lo.Y),math.abs(hi.Y)),math.max(math.abs(lo.Z),math.abs(hi.Z)))
  local authoredExtent=(origin.Position-pivot.Position).Magnitude+maxCorner.Magnitude*scale*1.12
  return math.max(authoredExtent,(cf.Position-pivot.Position).Magnitude+size.Magnitude*.5)
 end
 return nil
end
function A:_refreshPlants(cp)
	local world=self.worldProvider()
	if self.motionWorld~=world then
		for art,e in pairs(self.plants)do if art.Parent then self:_setPivot(art,e.Rest) end end;self.plants={}
		for m,e in pairs(self.buoys)do if m.Parent then self:_setPivot(m,e.Rest)end end;self.buoys={}
		self.motionWorld=world
	end
	if not world then return end
	local collection=game:GetService("CollectionService");local candidates={}
	for _,art in ipairs(collection:GetTagged("TT_V12WorldArt")) do
		local k=art:GetAttribute("TT_ArtKey")
		if art:IsDescendantOf(world) and (k=="Habitat_FreshReeds_A" or k=="Habitat_SeaKelp_A" or k=="Habitat_GrottoGlow_A") then
			local origin=art:GetAttribute("TT_AssetOrigin")
			if typeof(origin)=="CFrame" then local d=(origin.Position-cp).Magnitude;if d<80 then candidates[#candidates+1]={Art=art,Origin=origin,Distance=d} end end
		end
	end
	table.sort(candidates,function(a,b)return a.Distance<b.Distance end)
	local keep={}
	for i=1,math.min(self.mobile and 5 or 9,#candidates) do
		local c=candidates[i];keep[c.Art]=true
  if not self.plants[c.Art]then
   local rest=self:_getPivot(c.Art)
   self.plants[c.Art]={Origin=c.Origin,Rest=rest,Relative=c.Origin:Inverse()*rest,Phase=i*.73,Extent=decorativeBound(c.Art,rest,c.Origin,c.Art:GetAttribute("TT_ArtKey"),c.Art:GetAttribute("TT_AssetScale")),LastPosition=rest.Position}
  end
	end
	for art,e in pairs(self.plants) do if not keep[art] then if art.Parent then self:_setPivot(art,e.Rest) end;self.plants[art]=nil end end
	local buoys=world:FindFirstChild("HarborBuoys")
	if buoys then for _,m in ipairs(buoys:GetChildren())do
  if m:IsA("Model")and not self.buoys[m]then
   local rest=self:_getPivot(m);self.buoys[m]={Rest=rest,Extent=decorativeBound(m,rest,m:GetAttribute("TT_OriginalCFrame"),"HarborBuoy_A",1),LastPosition=rest.Position}
  end
 end end
end
function A:_ambientMotion(now,camera)
 local reduced=self.reducedMotion()==true
 local ok,vr=pcall(function()return game:GetService("VRService").VREnabled end)
 local view=Frustum.Capture(camera,if ok then vr else nil)
 for art,e in pairs(self.plants)do if art.Parent then
  local swing=(reduced and .006 or .026)*math.sin(now*.75+e.Phase)
  local pose=e.Origin*CFrame.Angles(swing,0,swing*.65)*e.Relative
  if not Frustum.CanSleep(view,pose.Position,e.Extent,e.LastPosition,e.Extent,24)then
   self:_setPivot(art,pose);e.LastPosition=pose.Position
  end
 else self.plants[art]=nil end end
 for m,e in pairs(self.buoys)do if m.Parent then
  local cf=e.Rest;local phase=(cf.Position.X+cf.Position.Z)*.17
  local bob=math.sin(now*1.5+phase)*(reduced and .05 or .17)
  local pose=cf*CFrame.new(0,bob,0)*CFrame.Angles(reduced and 0 or .024*math.sin(now*1.2+phase),0,0)
  -- Only tiny decorative bob may sleep; the actual navigation object,
  -- marker and collision always remain present with its true silhouette.
  if not Frustum.CanSleep(view,pose.Position,e.Extent,e.LastPosition,e.Extent,36)then
   self:_setPivot(m,pose);e.LastPosition=pose.Position
  end
 else self.buoys[m]=nil end end
end
function A:Burst(kind,position,crashRoot)
 if self.CameraHidden or not motionVec(position)then return end
 self:_init()
 local exits={};local statusMarker=nil
 if kind=="Crash"and crashRoot and crashRoot.Parent then
  for _,a in ipairs(crashRoot:GetChildren())do
   if a:IsA("Attachment")and a.Name:match("_BubbleExit$")and motionMarker(crashRoot,a)and #exits<4 then exits[#exits+1]=a
   elseif a:IsA("Attachment")and a.Name=="HullStatus"then statusMarker=crashRoot.CFrame*a.CFrame end
  end
  table.sort(exits,function(a,b)return a.Name<b.Name end)
 end
 local reduced=self.reducedMotion()==true
 local count=kind=="Crash"and (if reduced then (self.mobile and 4 or 6)else (self.mobile and 9 or 16))or (kind=="RoomUnlock"and (self.mobile and 7 or 13)or (self.mobile and 4 or 7))
 local color=kind=="RoomUnlock"and rgb(250,213,129)or (kind=="Crash"and rgb(174,231,230)or rgb(147,235,224))
 for i=1,count do
  self.burstCursor=self.burstCursor%#self.bursts+1
  local e=self.bursts[self.burstCursor];e.Hidden=false;local a=i*2.399;local crash=kind=="Crash"
  if e.Billboard then e.Billboard.Enabled=false end
  e.Kind=if crash then (if not reduced and i%4==0 then "CrashSpark"else "CrashBubble")else kind
  local spark=e.Kind=="CrashSpark";local spread=if crash then .65+(i%4)*.32 else (if kind=="RoomUnlock"then 3.4 else 1.2)
  local at=nil
  if crash then
   if spark and statusMarker then at=statusMarker
   elseif #exits>0 then at=motionMarker(crashRoot,exits[(i-1)%#exits+1])
   elseif statusMarker then at=statusMarker end
  end
  if at then
   -- System-stress flecks near the real status light; displaced bubbles
   -- at actual thruster vents. This is not a directional collision cue.
   e.Position=at.Position+Vector3.new(math.cos(a)*.16,.12+(i%3)*.07,math.sin(a)*.16)
   e.Velocity=Vector3.new(math.cos(a)*spread,if spark then .75 else 1.4+(i%4)*.42,math.sin(a)*spread)
   if not spark then e.Position+=at.LookVector*.10;e.Velocity+=at.LookVector*.45 end
  else
   -- Accepted server origin still makes a modest displacement if the
   -- model has not streamed yet; no fictitious attachment location.
   e.Position=position+Vector3.new(math.cos(a)*(if crash then .65 else .5),if crash then -.20+(i%3)*.15 else 1.0,math.sin(a)*(if crash then .65 else .5))
   e.Velocity=Vector3.new(math.cos(a)*spread,if crash then (if spark then .65 else 1.4+(i%4)*.42)else 1.1+math.sin(a*2)*.4,math.sin(a)*spread)
  end
  e.Life=if crash then (if spark then .30+.06*(i%3)else .88+(i%5)*.13)else .55+(i%3)*.12
  e.Max=e.Life;e.BaseSize=(if crash then .16 else .09)+(i%4)*.055;e.Part.Shape=if spark then Enum.PartType.Block else Enum.PartType.Ball
  e.Part.Color=if spark then rgb(248,186,92)else color;e.Part.Material=if crash and not spark then Enum.Material.SmoothPlastic else Enum.Material.Neon
 end
end
function A:CrashBurst(position,id)
 if not motionVec(position)or type(id)~="string"or #id<1 or #id>160 or id==self.lastCrashId then return false end
 self.lastCrashId=id
 if self.CameraHidden then return true end
 -- Called only by the fresh accepted server crash receipt. Audio plays
 -- independently; no invented collision or additional camera shake.
 local state,root=self.vehicleProvider();local now=self.now();local actualRoot=nil
 if state and root and root.Parent and state.Phase=="Crash"and state.Hull==0 and finite(state.CrashEndsAt)and now<state.CrashEndsAt and (root.CFrame.Position-position).Magnitude<5.5 then
  self.crash={Root=root,Until=math.min(state.CrashEndsAt,now+1.7)};actualRoot=root
 end
 self:Burst("Crash",position,actualRoot)
 return true
end
function A:_burstStep(dt)
 for _,e in ipairs(self.bursts)do
  if e.Life>0 then
   e.Life=math.max(0,e.Life-dt);local f=math.clamp(1-e.Life/e.Max,0,1)
   if e.Kind=="CrashBubble"then
    e.Velocity=e.Velocity*math.exp(-dt*1.10)+Vector3.new(0,1.3*dt,0);e.Position+=e.Velocity*dt
    if e.Position.Y>=Config.WaterlineY-.035 then self:_surfacePop(e.Position,e.Velocity,self.now());hideMotion(e)
    else e.Part.Position=e.Position;self:_drawBubble(e,e.BaseSize*(1+.7*f),math.max(0,1-f)^.70*.90)end
   elseif e.Kind=="CrashSpark"then
    e.Position+=e.Velocity*dt
    if e.Velocity.Magnitude>.01 then e.Part.CFrame=CFrame.lookAt(e.Position,e.Position+e.Velocity)end
    e.Part.Size=Vector3.new(.045,.045,.18+.32*(1-f));e.Part.Transparency=.31+.69*f
   else
    e.Position+=e.Velocity*dt;e.Part.Position=e.Position;e.Part.Size=Vector3.one*(.10+.10*math.sin(f*math.pi));e.Part.Transparency=.30+.68*f
   end
  else hideMotion(e)end
 end
end
function A:_hideOptics()
 for _,r in ipairs(self.rays)do write(r.Beam,"Enabled",false);r.Path=nil end;self.rayGrid=nil
 self:_clearCausticWork()
 for _,c in ipairs(self.caustics)do hidePart(c.Part);if c.Texture then write(c.Texture,"Transparency",1)end;if c.Texture2 then write(c.Texture2,"Transparency",1)end end
 for _,p in ipairs(self.bubbles)do hidePart(p)end
 if self.moteEmitter then self:_emitterOff(self.moteEmitter)end
 if self.bubbleEmitter then self:_emitterOff(self.bubbleEmitter)end
 if self.rainEmitter then self:_emitterOff(self.rainEmitter)end
end
function A:_syncOpticsTextures()
	local reg=self.vfxTemplates();local rayId=actualTexture(reg,"FX_GodRay_Gradient");local causticId=actualTexture(reg,"FX_CausticPattern")
 local fineId=actualTexture(reg,"FX_CausticFine")or causticId
 self.lampShaftTexture=rayId
 if not rayId then self:_hideLampShafts()end
 self.moteId=actualTexture(reg,"FX_WaterMote");self.bubbleId=actualTexture(reg,"FX_AquaBubble");self.rainId=actualTexture(reg,"FX_RainStreak")
	for _,r in ipairs(self.rays)do
		if r.Beam.Texture~=(rayId or "")then
			r.Beam.Texture=rayId or ""
			if rayId then r.Beam.TextureMode=Enum.TextureMode.Stretch;r.Beam.TextureLength=1;r.Beam.TextureSpeed=0 end
		end
	end
	for _,c in ipairs(self.caustics)do
		if not causticId then
			if c.Texture then c.Texture:Destroy();c.Texture=nil end
			if c.Texture2 then c.Texture2:Destroy();c.Texture2=nil end
			c.Valid=false
		else
			if c.Texture and c.Texture.Parent~=c.Part then c.Texture:Destroy();c.Texture=nil end
			if not c.Texture then
				local tex=Instance.new("Texture");tex.Name="ProceduralCaustic";tex.Face=Enum.NormalId.Top
				tex.Texture=causticId;tex.Color3=rgb(198,244,238);tex.StudsPerTileU=15;tex.StudsPerTileV=15;tex.Transparency=1;tex.Parent=c.Part;c.Texture=tex
			end
			if c.Texture.Texture~=causticId then c.Texture.Texture=causticId end
			if not self.mobile then
				if c.Texture2 and c.Texture2.Parent~=c.Part then c.Texture2:Destroy();c.Texture2=nil end
				if not c.Texture2 then
					c.Texture2=c.Texture:Clone();c.Texture2.Name="CausticCounterflow";c.Texture2.Color3=rgb(177,226,237);c.Texture2.StudsPerTileU=21;c.Texture2.StudsPerTileV=21;c.Texture2.Parent=c.Part
				end
				if c.Texture2.Texture~=fineId then c.Texture2.Texture=fineId end
			end
		end
	end
end
function A:Update(dt)
	if not self.running then return end
	dt=math.clamp(tonumber(dt) or 0,0,.15);self.acc+=dt;self.slow+=dt
	local camera=self.cameraProvider()
 if not camera then
  if not self.CameraHidden then
   self.CameraHidden=true;self.gradeKey=nil;self.gradeElapsed=0
   self:_hideOptics();self:_clearMotionEffects();self:_restoreStormSky();self:_restoreLocalGrade()
   for _,p in ipairs(self.rain)do hidePart(p)end
   if self.audio then self:_resetRegionCue();self.audio:SetEvent(nil,0)end;self.lastHullSample=nil
  end
  return
 end
 self.CameraHidden=false
	self:_init();local cp=camera.CFrame.Position;local key,zone,region=styleAt(cp);local impact=self.eventProvider();local now=self.now()
	local surfaceStorm=if cp.Y>.25 and key~="Aquarium"then math.clamp(tonumber(impact and impact.SurfaceStorm)or 0,0,1)else 0
 -- Only the continuous visual grade is paced. Preserve actual audio cue
 -- context, event phase/identity changes, native sky and local vehicle effects.
 self.gradeElapsed=(self.gradeElapsed or 0)+dt
 local gradeKey=key..":"..tostring(impact and impact.EventId)..":"..tostring(impact and impact.Phase)..":"..tostring(surfaceStorm>0)
 if self.gradeKey~=gradeKey or self.gradeElapsed>=(self.mobile and .07 or .045)then
  self:_grade(key,impact,self.gradeElapsed,surfaceStorm,cp,region);self.gradeElapsed=0;self.gradeKey=gradeKey
 end
 if self.audio then
  self:_regionCue(cp,now)
  local intensity=impact and math.clamp(tonumber(impact.Intensity)or 0,0,1)or 0
  self.audio:SetEvent(impact and impact.Kind or nil,math.max(intensity,surfaceStorm),surfaceStorm>0)
 end
 self:_surfaceSky(surfaceStorm)
	if surfaceStorm<=.16 then self:_emitterOff(self.rainEmitter);for _,p in ipairs(self.rain)do hidePart(p)end end
	self:_thrusters(dt,now,cp);self:_burstStep(dt)
	if self.slow>=1.3 then
		self.slow=0;self:_refreshPlants(cp)
		self:_syncOpticsTextures()
	end
	if self.acc>=(self.mobile and .075 or .05) then self.acc=0;self:_rays(cp,zone,region,impact,now);self:_waterMotes(cp,region,impact,now);self:_ambientMotion(now,camera);self:_stormRain(cp,surfaceStorm,impact,now)end
end
function A:Start()
	if self.running then return end;self.running=true
	self.connection=game:GetService("RunService").Heartbeat:Connect(function(dt)self:Update(dt)end)
end
function A:Stop()
	self.running=false;if self.connection then self.connection:Disconnect();self.connection=nil end
	for art,e in pairs(self.plants) do if art.Parent then self:_setPivot(art,e.Rest) end end;self.plants={}
	for m,e in pairs(self.buoys)do if m.Parent then self:_setPivot(m,e.Rest)end end;self.buoys={}
	clearLampMap(self.searchlightByAttachment);self:_clearObserverLamps();self.searchlights={};self.searchlightByAttachment={};self.markerCache={};self.lastRoot=nil;self.markerRetryAt=0
	self:_restoreStormSky()
 self:_restoreLocalGrade()
 if self.grade then self.grade:Destroy();self.grade=nil end
 if self.depthBloom then self.depthBloom:Destroy();self.depthBloom=nil end
 self.causticPhase=nil;self.lampShafts={};self.lampShaftTexture=nil;self.lampShaftNext=nil
	if self.audio then self:_resetRegionCue();self.audio:SetEvent(nil,0) end;self.lastHullSample=nil
	if self.root then self.root:Destroy();self.root=nil end
	self.rays={};self.caustics={};self.bubbles={};self.trails={};self.surfaceWakes={};self.bursts={};self.rain={}
	self.opticalHabitat=nil;self.opticalRayParams=nil;self.rayGrid=nil;self.rayHabitat=nil;self.causticGrid=nil;self.ambientEmitterRoot=nil;self.moteEmitter=nil;self.bubbleEmitter=nil;self.rainEmitter=nil;self.rainEmitterRoot=nil;self.moteId=nil;self.bubbleId=nil;self.rainId=nil
	self.motionWorld=nil;self.causticHabitat=nil;self.causticRayParams=nil;self.lastCrashId=nil;self.CameraHidden=false;self.gradeKey=nil;self.gradeElapsed=0
 self:_watchOpticalHabitat(nil);self:_clearCausticWork();self.opticalDirty=false
	self.slow=1.5;self.acc=.05;self.spawnRate=0;self.drive=0;self.observerSamples={};self.observerActive={};self.observerAt=0;self.observerCarry=0;self.crashCarry=0;self.crash=nil;self.motionTextureAt=0;self.motionBubbleTexture=nil;self.motionWakeTexture=nil;self.localMotionState=nil;self.localMotionAt=nil
end
return A
