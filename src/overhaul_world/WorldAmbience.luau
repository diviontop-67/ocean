--!nonstrict
-- Local atmospheric polish for v1.2 stylized underwater exploration and shared
-- aquarium. No gameplay state, no old realistic wave/character-swim loops.
local Config=require(script.Parent.WorldConfig)
local Optics=require(script.Parent.WorldOpticsRules)
local A={};A.__index=A
local function rgb(r,g,b)return Color3.fromRGB(r,g,b)end
local BLENDS={
	Dock={Fog=rgb(194,219,218),FogEnd=460,Tint=rgb(255,250,238),Bright=.03,Sat=-.04,Density=.13,Haze=.30},
	Aquarium={Fog=rgb(204,224,216),FogEnd=360,Tint=rgb(255,247,231),Bright=.045,Sat=-.04,Density=.06,Haze=.12},
	Sunlit={Fog=rgb(87,173,175),FogEnd=182,Tint=rgb(205,244,233),Bright=.025,Sat=-.04,Density=.19,Haze=.50},
	Rootmaze={Fog=rgb(73,135,136),FogEnd=156,Tint=rgb(187,228,216),Bright=-.015,Sat=-.08,Density=.24,Haze=.62},
	DeepGrotto={Fog=rgb(58,96,125),FogEnd=135,Tint=rgb(171,203,231),Bright=-.025,Sat=-.10,Density=.27,Haze=.72},
	Saltglass={Fog=rgb(76,166,201),FogEnd=192,Tint=rgb(197,231,251),Bright=.02,Sat=-.02,Density=.18,Haze=.46},
}
local function finite(n)return type(n)=="number" and n==n and n~=math.huge and n~=-math.huge end
local function part(parent,name,shape)
	local p=Instance.new("Part");p.Name=name;p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.CastShadow=false;p.Transparency=1;p.Size=Vector3.one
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
		audio=opts.audio,vfxTemplates=opts.vfxTemplates or vfxTemplates,sunProvider=opts.sunProvider,raycast=opts.raycast,modelPivot=opts.modelPivot,markerPosition=opts.markerPosition,acc=.05,slow=1.5,spawnRate=0,trailCursor=0,burstCursor=0,bubbles={},trails={},bursts={},rays={},caustics={},plants={},buoys={},lastRoot=nil,markerCache={},searchlights={},sonarParts={},rain={},drive=0,causticScan=1,running=false},A)
end
function A:_init()
	if self.root and self.root.Parent then return end
	self.root=Instance.new("Folder");self.root.Name="ClientV12WorldAmbience";self.root.Parent=workspace
	local light=game:GetService("Lighting");self.lighting=light;self.saved={FogColor=light.FogColor,FogStart=light.FogStart,FogEnd=light.FogEnd}
	self.atmosphere=light:FindFirstChildOfClass("Atmosphere")
	if self.atmosphere then local at=self.atmosphere;self.saved.Atmosphere={Density=at.Density,Offset=at.Offset,Color=at.Color,Decay=at.Decay,Haze=at.Haze,Glare=at.Glare} end
	local cc=Instance.new("ColorCorrectionEffect");cc.Name="TT_V12WaterGrade";cc.Parent=light;self.grade=cc
	local vfx=self.vfxTemplates();local rayTexture=actualTexture(vfx,"FX_GodRay_Gradient");local caustic=actualTexture(vfx,"FX_CausticPattern")
	for i=1,(self.mobile and 4 or 8) do
		local a=part(self.root,"RayTop_"..i);local b=part(self.root,"RayBottom_"..i)
		local aa=Instance.new("Attachment");aa.Parent=a;local ab=Instance.new("Attachment");ab.Parent=b
		local beam=Instance.new("Beam");beam.Name="SubsurfaceSunShaft";beam.Attachment0=aa;beam.Attachment1=ab;beam.FaceCamera=true;beam.Enabled=false
		beam.Width0=.45;beam.Width1=5.2;beam.Segments=2;beam.Color=ColorSequence.new(rgb(178,235,233),rgb(126,200,215))
		beam.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.98),NumberSequenceKeypoint.new(.22,.87),NumberSequenceKeypoint.new(.68,.95),NumberSequenceKeypoint.new(1,1)})
		beam.LightEmission=.23;beam.LightInfluence=0;beam.Brightness=.70;beam.Parent=a
		beam.Texture=rayTexture or "";if rayTexture then beam.TextureSpeed=.08;beam.TextureLength=14 end
		self.rays[i]={A=a,B=b,Beam=beam}
	end
	for i=1,(self.mobile and 4 or 9) do
		local p=part(self.root,"SeabedCaustic_"..i);p.Size=Vector3.new(15,.035,15);local tex=nil;local tex2=nil
		if caustic then
			tex=Instance.new("Texture");tex.Name="ProceduralCaustic";tex.Face=Enum.NormalId.Top;tex.Texture=caustic;tex.StudsPerTileU=15;tex.StudsPerTileV=15;tex.Transparency=1;tex.Parent=p
			if not self.mobile then tex2=tex:Clone();tex2.Name="CausticCounterflow";tex2.StudsPerTileU=21;tex2.StudsPerTileV=21;tex2.Parent=p end
		end
		self.caustics[i]={Part=p,Texture=tex,Texture2=tex2,Valid=false,Depth=0}
	end
	for i=1,(self.mobile and 10 or 24) do self.bubbles[i]=part(self.root,"WaterMote_"..i,Enum.PartType.Ball) end
	for i=1,(self.mobile and 12 or 26) do self.trails[i]={Part=part(self.root,"ThrusterBubble_"..i,Enum.PartType.Ball),Life=0} end
	for i=1,(self.mobile and 9 or 16) do self.bursts[i]={Part=part(self.root,"ConfirmedRewardGlow_"..i,Enum.PartType.Ball),Life=0} end
	for i=1,(self.mobile and 14 or 30) do self.sonarParts[i]=part(self.root,"AcceptedSonarWave_"..i,nil) end
end
local function styleAt(pos)
	if pos.Y>1 then
		for _,slot in pairs(Config.PlotCenters) do
			if math.abs(pos.X-slot.Position.X)<=Config.PlotSize.X*.5 and math.abs(pos.Z-slot.Position.Z)<=Config.PlotSize.Z*.5 and pos.Y<15 then return "Aquarium",nil,nil end
		end
		return "Dock",nil,nil
	end
	local region=Config.RegionAt(pos);local zone=Config.ZoneAt(pos)
	if region and region.WaterType=="Saltwater" then return "Saltglass",zone,region end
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
function A:_grade(key,impact,dt,surfaceStorm,cp,now)
	local p=BLENDS[key];local intensity=impact and math.clamp(tonumber(impact.Intensity) or 0,0,1) or 0
	local fog,tint,brightness,fogEnd,density,haze=p.Fog,p.Tint,p.Bright,p.FogEnd,p.Density,p.Haze
	if impact and impact.Kind=="Stormfront" then fog=fog:Lerp(rgb(65,121,148),intensity*.48);tint=tint:Lerp(rgb(169,204,220),intensity*.42);brightness-=intensity*.045;fogEnd*=1-intensity*.24;density+=intensity*.06
	elseif impact and impact.Kind=="SiltBloom" then fog=fog:Lerp(rgb(132,146,112),intensity*.64);tint=tint:Lerp(rgb(215,217,179),intensity*.43);fogEnd=math.max(88,fogEnd*(1-intensity*.42));density+=intensity*.055;haze+=intensity*.23
	elseif impact and impact.Kind=="Whirlpool" then fog=fog:Lerp(rgb(83,165,180),intensity*.30);fogEnd*=1-intensity*.09 end
	-- Exterior storm grade is separate from the underwater current/optics
	-- intensity, so an above-water camera can see an actual approaching storm.
	local skyStorm=math.clamp(tonumber(surfaceStorm)or 0,0,1)
	if skyStorm>0 then
		fog=fog:Lerp(rgb(78,101,118),skyStorm*.72);tint=tint:Lerp(rgb(168,193,207),skyStorm*.68)
		brightness-=skyStorm*.19;fogEnd*=1-skyStorm*.42;density+=skyStorm*.095;haze+=skyStorm*.44
	end
	local alpha=math.clamp(dt*2.6,0,1);local light=self.lighting
	self.grade.TintColor=self.grade.TintColor:Lerp(tint,alpha)
	self.grade.Brightness+=(brightness-self.grade.Brightness)*alpha;self.grade.Saturation+=(p.Sat-self.grade.Saturation)*alpha
	self.grade.Contrast+=(.035-self.grade.Contrast)*alpha
	light.FogColor=light.FogColor:Lerp(fog,alpha);light.FogStart=math.max(0,light.FogStart+(12-light.FogStart)*alpha)
	light.FogEnd+=(fogEnd-light.FogEnd)*alpha
	-- Roblox ignores Fog* when Atmosphere exists. Change only supported properties
	-- of the captured instance and restore them on teardown.
	if self.atmosphere and self.atmosphere.Parent==light then
		local at=self.atmosphere;at.Color=at.Color:Lerp(fog,alpha);at.Decay=at.Decay:Lerp(tint,alpha)
		at.Density+=(math.clamp(density,0,.35)-at.Density)*alpha;at.Haze+=(haze-at.Haze)*alpha
		at.Glare+=(0.05-at.Glare)*alpha;at.Offset+=(.08-at.Offset)*alpha
	end
	if self.audio then self:_regionCue(cp,now);self.audio:SetEvent(impact and impact.Kind or nil,math.max(intensity,skyStorm),skyStorm>0) end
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
function A:_stormRain(cp,level,impact,now)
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
	for i,p in ipairs(self.rain)do
		if i>visible then p.Transparency=1
		else
			local phase=(now*fall/30+i*.61803398875)%1
			local x=gx+((i*7.271)%40-20)+wind.X*phase*4.5
			local z=gz+((i*13.127)%40-20)+wind.Z*phase*4.5
			local pos=Vector3.new(x,top-height*phase,z)
			local velocity=Vector3.new(wind.X*7,-fall,wind.Z*7).Unit
			local length=(reduced and .48 or .90)+(i%3)*.18+level*.30
			p.Size=Vector3.new(.037+(i%2)*.014,.037,length)
			p.CFrame=CFrame.lookAt(pos,pos+velocity);p.Transparency=math.clamp(.76-level*.20+(i%4)*.036,.40,.89)
		end
	end
end
function A:_projectCaustics(cp,zone)
	local world=self.worldProvider();local habitats=world and world:FindFirstChild("Habitats")
	local haveTexture=false;for _,c in ipairs(self.caustics) do if c.Texture then haveTexture=true;break end end
	if not haveTexture or not zone or not habitats then for _,c in ipairs(self.caustics) do c.Valid=false end;return end
	if self.causticHabitat~=habitats then
		if not self.raycast then
			local q=RaycastParams.new();q.FilterType=Enum.RaycastFilterType.Include;q.FilterDescendantsInstances={habitats};q.IgnoreWater=true;self.causticRayParams=q
		end
		self.causticHabitat=habitats
	end
	local params=self.causticRayParams;local n=self.mobile and 2 or 3
	local function cast(a,b) if self.raycast then return self.raycast(a,b,habitats) end;return workspace:Raycast(a,b,params) end
	local h,cen=zone.HalfExtents,zone.Center
	for i,c in ipairs(self.caustics) do
		c.Valid=false
		if c.Texture then
			local ix=(i-1)%n-math.floor(n/2);local iz=math.floor((i-1)/n)-math.floor(n/2)
			local x=math.floor(cp.X/15+.5)*15+ix*15;local z=math.floor(cp.Z/15+.5)*15+iz*15
			if math.abs(x-cen.X)<h.X-3 and math.abs(z-cen.Z)<h.Z-3 then
				local hit=cast(Vector3.new(x,1,z),Vector3.new(0,zone.FloorY-5,0))
				if hit and hit.Normal.Y>.76 then
					local size=hit.Instance.Name=="HabitatFloorCollision" and 14.2 or 3.2
					-- A small actual ray-grid verifies floor patch corners share the same
					-- surface. Rock ledges receive smaller planar projected patches rather
					-- than floating full-size caustic cards through geometry.
					if size>5 then
						local half=size*.45
						for _,o in ipairs({{-half,-half},{half,-half},{-half,half},{half,half}}) do
							local p=cast(Vector3.new(x+o[1],1,z+o[2]),Vector3.new(0,zone.FloorY-5,0))
							if not p or p.Instance~=hit.Instance or math.abs(p.Position.Y-hit.Position.Y)>.30 then size=3.2;break end
						end
					end
					local normal=hit.Normal;local right=normal:Cross(Vector3.zAxis)
					if right.Magnitude>.01 then
						right=right.Unit;local back=right:Cross(normal).Unit
						c.Part.CFrame=CFrame.fromMatrix(hit.Position+normal*.095,right,normal,back)
						c.Part.Size=Vector3.new(size,.035,size);c.Depth=math.max(0,-hit.Position.Y);c.Valid=true
					end
				end
			end
		end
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
	local endY=zone and math.max(zone.FloorY+.3,-54) or -44
	if ray then ray=Vector3.new(ray.X,ray.Y,ray.Z) end
	for i,r in ipairs(self.rays) do
		if visible then
			local a=i*2.399;local rad=8+(i%3)*8
			local bottom=Vector3.new(gx+math.cos(a)*rad,endY,gz+math.sin(a)*rad)
			local distance=(endY-.25)/ray.Y
			local top=bottom-ray*distance
			local sway=reduced and 0 or math.sin(now*.27+i)*.54
			r.A.Position=top+Vector3.new(sway,.02,0);r.B.Position=bottom+Vector3.new(sway*.5,0,.2*sway)
			r.Beam.Width0=.50+(i%3)*.24;r.Beam.Width1=4.5+(i%3)*1.2;r.Beam.Brightness=.90*transmit+.15
			local body=math.clamp(.97-.27*transmit,.70,.98)
			r.Beam.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.99),NumberSequenceKeypoint.new(.20,body),NumberSequenceKeypoint.new(.66,math.min(.98,body+.14)),NumberSequenceKeypoint.new(1,1)})
			r.Beam.Enabled=true
		else r.Beam.Enabled=false end
	end
	-- Sparse projected caustics, real surface sampled at low rate and flowing
	-- texture offsets at visual rate. No screen-space overlay.
	if visible and zone and cp.Y-zone.FloorY<42 and self.causticScan>=.45 then
		self.causticScan=0;self:_projectCaustics(cp,zone)
	elseif not visible or not zone then for _,c in ipairs(self.caustics) do c.Valid=false end end
	for _,c in ipairs(self.caustics) do
		if c.Texture and c.Valid and visible then
			local transmission=Optics.CausticTransmission(c.Depth,sunElevation or 0,k,intensity)
			c.Part.Transparency=transmission>.018 and .995 or 1
			c.Texture.Transparency=math.clamp(.98-transmission*.43,.57,1)
			c.Texture.OffsetStudsU=now*.24%15;c.Texture.OffsetStudsV=now*.16%15
			if c.Texture2 then c.Texture2.Transparency=math.clamp(.99-transmission*.24,.72,1);c.Texture2.OffsetStudsU=(-now*.13)%21;c.Texture2.OffsetStudsV=(now*.09)%21 end
		else
			c.Part.Transparency=1;if c.Texture then c.Texture.Transparency=1 end;if c.Texture2 then c.Texture2.Transparency=1 end
		end
	end
end

function A:_waterMotes(cp,region,impact,now)
	local underwater=region~=nil and cp.Y<0 and cp.Y>=-145
	local reduced=self.reducedMotion()==true
	for i,p in ipairs(self.bubbles) do
		if underwater then
			local a=i*2.399;local rr=6+(i%7)*2.3
			local y=cp.Y-7+((i*.91+now*(reduced and .34 or .59))%13)
			local x=math.floor(cp.X/5)*5+math.cos(a)*rr;local z=math.floor(cp.Z/5)*5+math.sin(a)*rr
			if y<-.20 then
				p.Position=Vector3.new(x+.35*math.sin(now*.5+i),y,z+.22*math.cos(now*.4+i));p.Size=Vector3.one*(.07+(i%5)*.025)
				p.Color=i%3==0 and rgb(228,249,239) or rgb(154,216,214)
				p.Transparency=.72+(i%4)*.045
			else p.Transparency=1 end
		else p.Transparency=1 end
	end
end
function A:SonarPulse(origin,range,eventId)
	if typeof(origin)~="Vector3" or not finite(range) or range<10 or range>200 then return false end
	if eventId and eventId==self.lastSonarId then return false end
	self:_init();self.lastSonarId=eventId;self.sonar={Origin=origin,Range=range,Born=self.now(),Duration=.83}
	if self.audio then self.audio:PlayCue("Sonar.Ping",origin,eventId and "Sonar:"..tostring(eventId) or nil,.88) end
	return true
end
function A:_sonarStep(now)
	local son=self.sonar
	if not son then for _,p in ipairs(self.sonarParts) do p.Transparency=1 end;return end
	local t=(now-son.Born)/son.Duration
	if t>=1 then self.sonar=nil;for _,p in ipairs(self.sonarParts) do p.Transparency=1 end;return end
	local r=2+(son.Range-2)*t^.84;local n=self.mobile and #self.sonarParts or 20
	local alpha=.28 + .69*t
	for i,p in ipairs(self.sonarParts) do
		local plane=i<=n and 0 or 1;local k=plane==0 and i or i-n;local segments=plane==0 and n or (#self.sonarParts-n)
		local a=(k-1)*math.pi*2/segments;local b=(k-.16)*math.pi*2/segments
		local c=son.Origin
		local A0=plane==0 and c+Vector3.new(math.cos(a)*r,0,math.sin(a)*r) or c+Vector3.new(math.cos(a)*r,math.sin(a)*r,0)
		local B0=plane==0 and c+Vector3.new(math.cos(b)*r,0,math.sin(b)*r) or c+Vector3.new(math.cos(b)*r,math.sin(b)*r,0)
		p.CFrame=CFrame.lookAt((A0+B0)*.5,B0);p.Size=Vector3.new(plane==0 and .19 or .12,.045,(B0-A0).Magnitude)
		p.Color=plane==0 and rgb(127,240,231) or rgb(63,165,190);p.Material=Enum.Material.Neon;p.Transparency=math.clamp(alpha+(plane==1 and .16 or 0),0,1)
	end
end
function A:_checkMarkers(root)
	local now=self.now()
	if root==self.lastRoot and now<(self.markerRetryAt or 0) then return end
	self.markerRetryAt=now+1.1
	self.lastRoot=root;self.markerCache={}
	-- Late rig attachments may appear one socket at a time on the same root.
	-- Reconcile every bounded interval instead of permanently accepting a
	-- partial rig or destroying stable lights on every scan.
	local prior=self.searchlightByAttachment or {};local nextLights={};local list={};local named={}
	if root and root.Parent then
		for _,x in ipairs(root:GetDescendants()) do
			if x:IsA("Attachment") and x.Name:match("_BubbleExit$") and #self.markerCache<4 then
				self.markerCache[#self.markerCache+1]=x
			elseif x:IsA("Attachment") and (x.Name=="Searchlight_L" or x.Name=="Searchlight_R") and not named[x.Name] then
				named[x.Name]=true
				local l=prior[x]
				if not l or l.Parent~=x then
					if l then l:Destroy() end
					l=Instance.new("SpotLight");l.Name="ClientV12Searchlight";l.Angle=48;l.Range=self.mobile and 37 or 52;l.Brightness=0
					l.Color=rgb(208,240,244);l.Shadows=false;l.Parent=x
				end
				nextLights[x]=l;list[#list+1]=l
			end
		end
	end
	for x,l in pairs(prior)do if nextLights[x]~=l then l:Destroy() end end
	self.searchlightByAttachment=nextLights;self.searchlights=list
end

function A:_thrusters(dt,now)
	local state,root=self.vehicleProvider();local drive,surge=0,0
	if state and root and root.Parent and (state.Phase=="Flight" or state.Phase=="Capture") and root.Position.Y<-.5 then
		if finite(state.DriveActivity) then drive=math.clamp(state.DriveActivity,0,1) end
		if finite(state.DriveSurge) then surge=math.clamp(state.DriveSurge,0,1) end
	end
	self:_checkMarkers(root)
	local search=state and root and (state.Phase=="Flight" or state.Phase=="Capture")
	for _,light in ipairs(self.searchlights) do light.Enabled=search==true;light.Brightness=search and (state.SearchLightBright~=false and 1.30 or .20) or 0 end
	if self.audio then
  -- Normal motion stays silent. A single current-stress cue may be presented
  -- at a genuine accepted strong current; cadence bounds descriptor copies.
  local active=state and root and root.Parent and (state.Phase=="Flight"or state.Phase=="Capture")
  if not active then self.lastHullSample=nil
  elseif not self.lastHullSample or now-self.lastHullSample>=.1 then
   self.lastHullSample=now;self.audio:OnCurrentStress(state,self.hullEventProvider())
  end
 end
	if root and #self.markerCache>0 and surge>.10 then
		self.spawnRate+=dt*(self.mobile and 6 or 13)*surge
		while self.spawnRate>=1 do
			self.spawnRate-=1;self.trailCursor=(self.trailCursor%#self.trails)+1
			local e=self.trails[self.trailCursor];local marker=self.markerCache[(self.trailCursor-1)%#self.markerCache+1]
			if marker.Parent then
				e.Life=.78+.14*(self.trailCursor%4);e.Max=e.Life;e.Position=self.markerPosition and self.markerPosition(marker) or marker.WorldPosition
				e.Velocity=-root.CFrame.LookVector*(2.1+drive*3.3)+Vector3.new(0,.45+.11*(self.trailCursor%3),0)
				e.Part.Color=rgb(170,234,232);e.Part.Size=Vector3.one*.19
			end
		end
	end
	self.drive=drive
	for _,e in ipairs(self.trails) do
		if e.Life>0 then
			e.Life=math.max(0,e.Life-dt);e.Position+=e.Velocity*dt;e.Part.Position=e.Position
			local ratio=1-e.Life/e.Max;e.Part.Size=Vector3.one*(.12+ratio*.18)
			e.Part.Transparency=.43+ratio*.53
		else e.Part.Transparency=1 end
	end
end
function A:_getPivot(m) if self.modelPivot then return self.modelPivot.Get(m) end;return m:GetPivot() end
function A:_setPivot(m,cf) if self.modelPivot then self.modelPivot.Set(m,cf) else m:PivotTo(cf) end end
function A:_refreshPlants(cp)
	local world=self.worldProvider()
	if self.motionWorld~=world then
		for art,e in pairs(self.plants)do if art.Parent then self:_setPivot(art,e.Rest) end end;self.plants={}
		for m,cf in pairs(self.buoys)do if m.Parent then self:_setPivot(m,cf) end end;self.buoys={}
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
		local c=candidates[i];keep[c.Art]=true;if not self.plants[c.Art] then self.plants[c.Art]={Origin=c.Origin,Rest=self:_getPivot(c.Art),Phase=i*.73} end
	end
	for art,e in pairs(self.plants) do if not keep[art] then if art.Parent then self:_setPivot(art,e.Rest) end;self.plants[art]=nil end end
	local buoys=world:FindFirstChild("HarborBuoys")
	if buoys then for _,m in ipairs(buoys:GetChildren()) do if m:IsA("Model") and not self.buoys[m] then self.buoys[m]=self:_getPivot(m) end end end
end
function A:_ambientMotion(now)
	local reduced=self.reducedMotion()==true
	for art,e in pairs(self.plants) do if art.Parent then
		local swing=(reduced and .006 or .026)*math.sin(now*.75+e.Phase)
		self:_setPivot(art,e.Origin*CFrame.Angles(swing,0,swing*.65)*e.Origin:Inverse()*e.Rest)
	else self.plants[art]=nil end end
	for m,cf in pairs(self.buoys) do if m.Parent then
		local phase=(cf.Position.X+cf.Position.Z)*.17;local bob=math.sin(now*1.5+phase)*(reduced and .05 or .17)
		self:_setPivot(m,cf*CFrame.new(0,bob,0)*CFrame.Angles(reduced and 0 or .024*math.sin(now*1.2+phase),0,0))
	else self.buoys[m]=nil end end
end
function A:Burst(kind,position)
	if typeof(position)~="Vector3" then return end
	self:_init()
	local count=kind=="Crash" and (self.mobile and 9 or 16) or (kind=="RoomUnlock" and (self.mobile and 7 or 13) or (self.mobile and 4 or 7))
	local color=kind=="RoomUnlock" and rgb(250,213,129) or (kind=="Crash" and rgb(116,207,222) or rgb(147,235,224))
	for i=1,count do
		self.burstCursor=(self.burstCursor%#self.bursts)+1
		local e=self.bursts[self.burstCursor];local a=i*math.pi*2/count
		local spread=kind=="Crash" and 5.4 or (kind=="RoomUnlock" and 3.4 or 1.2)
		e.Position=position+Vector3.new(math.cos(a)*(kind=="Crash" and 1.2 or .5),kind=="Crash" and -.25 or 1.0,math.sin(a)*(kind=="Crash" and 1.2 or .5));e.Velocity=Vector3.new(math.cos(a)*spread,1.1+math.sin(a*2)*.4,math.sin(a)*spread)
		e.Life=(kind=="Crash" and 1.12 or .55)+(i%3)*.12;e.Max=e.Life;e.Part.Color=color;e.Part.Material=Enum.Material.Neon;e.Part.Size=Vector3.one*.13
	end
end
function A:CrashBurst(position,id)
	if typeof(position)~="Vector3" or type(id)~="string" or id==self.lastCrashId then return false end
	self.lastCrashId=id
	-- Non-lethal visual displacement from a real server crash only; no
	-- invented collision, full-screen flash, fake damage or extra control.
	self:Burst("Crash",position)
	return true
end

function A:_burstStep(dt)
	for _,e in ipairs(self.bursts) do
		if e.Life>0 then
			e.Life=math.max(0,e.Life-dt);e.Position+=e.Velocity*dt;e.Part.Position=e.Position
			local f=1-e.Life/e.Max;e.Part.Size=Vector3.one*(.10+.10*math.sin(f*math.pi));e.Part.Transparency=.30+.68*f
		else e.Part.Transparency=1 end
	end
end
function A:_syncOpticsTextures()
	local reg=self.vfxTemplates();local rayId=actualTexture(reg,"FX_GodRay_Gradient");local causticId=actualTexture(reg,"FX_CausticPattern")
	for _,r in ipairs(self.rays)do
		if r.Beam.Texture~=(rayId or "")then
			r.Beam.Texture=rayId or ""
			if rayId then r.Beam.TextureLength=14;r.Beam.TextureSpeed=.08 end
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
				tex.Texture=causticId;tex.StudsPerTileU=15;tex.StudsPerTileV=15;tex.Transparency=1;tex.Parent=c.Part;c.Texture=tex
			end
			if c.Texture.Texture~=causticId then c.Texture.Texture=causticId end
			if not self.mobile then
				if c.Texture2 and c.Texture2.Parent~=c.Part then c.Texture2:Destroy();c.Texture2=nil end
				if not c.Texture2 then
					c.Texture2=c.Texture:Clone();c.Texture2.Name="CausticCounterflow";c.Texture2.StudsPerTileU=21;c.Texture2.StudsPerTileV=21;c.Texture2.Parent=c.Part
				end
				if c.Texture2.Texture~=causticId then c.Texture2.Texture=causticId end
			end
		end
	end
end
function A:Update(dt)
	if not self.running then return end
	dt=math.clamp(tonumber(dt) or 0,0,.15);self.acc+=dt;self.slow+=dt;self.causticScan+=dt
	local camera=self.cameraProvider();if not camera then self:_restoreStormSky();for _,p in ipairs(self.rain)do p.Transparency=1 end;if self.audio then self:_resetRegionCue();self.audio:SetEvent(nil,0) end;self.lastHullSample=nil;return end
	self:_init();local cp=camera.CFrame.Position;local key,zone,region=styleAt(cp);local impact=self.eventProvider();local now=self.now()
	local surfaceStorm=if cp.Y>.25 and key~="Aquarium"then math.clamp(tonumber(impact and impact.SurfaceStorm)or 0,0,1)else 0
	self:_grade(key,impact,dt,surfaceStorm,cp,now);self:_surfaceSky(surfaceStorm)
	if surfaceStorm<=.16 then for _,p in ipairs(self.rain)do p.Transparency=1 end end
	self:_thrusters(dt,now);self:_burstStep(dt);self:_sonarStep(now)
	if self.slow>=1.3 then
		self.slow=0;self:_refreshPlants(cp)
		self:_syncOpticsTextures()
	end
	if self.acc>=(self.mobile and .075 or .05) then self.acc=0;self:_rays(cp,zone,region,impact,now);self:_waterMotes(cp,region,impact,now);self:_ambientMotion(now);self:_stormRain(cp,surfaceStorm,impact,now)end
end
function A:Start()
	if self.running then return end;self.running=true
	self.connection=game:GetService("RunService").Heartbeat:Connect(function(dt)self:Update(dt)end)
end
function A:Stop()
	self.running=false;if self.connection then self.connection:Disconnect();self.connection=nil end
	for art,e in pairs(self.plants) do if art.Parent then self:_setPivot(art,e.Rest) end end;self.plants={}
	for m,cf in pairs(self.buoys) do if m.Parent then self:_setPivot(m,cf) end end;self.buoys={}
	for _,l in ipairs(self.searchlights) do l:Destroy() end;self.searchlights={};self.searchlightByAttachment={};self.markerCache={};self.lastRoot=nil;self.markerRetryAt=0
	self:_restoreStormSky()
	if self.grade then self.grade:Destroy();self.grade=nil end
	if self.lighting and self.saved then
		self.lighting.FogColor=self.saved.FogColor;self.lighting.FogStart=self.saved.FogStart;self.lighting.FogEnd=self.saved.FogEnd
		if self.atmosphere and self.atmosphere.Parent==self.lighting and self.saved.Atmosphere then for k,value in pairs(self.saved.Atmosphere) do self.atmosphere[k]=value end end
	end
	if self.audio then self:_resetRegionCue();self.audio:SetEvent(nil,0) end;self.lastHullSample=nil
	if self.root then self.root:Destroy();self.root=nil end
	self.rays={};self.caustics={};self.bubbles={};self.trails={};self.bursts={};self.sonarParts={};self.rain={};self.sonar=nil
	self.motionWorld=nil;self.causticHabitat=nil;self.causticRayParams=nil;self.lastSonarId=nil;self.lastCrashId=nil
	self.slow=1.5;self.causticScan=1;self.acc=.05;self.spawnRate=0;self.drive=0
end
return A
