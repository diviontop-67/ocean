--!nonstrict
-- PDF-derived optical appearance on real Lune native fixture instances.
-- No Studio GPU render, gameplay admission, external asset or real data.
local fs=require('@lune/fs');local luau=require('@lune/luau');local r=require('@lune/roblox')
local n=0;local function ck(x,msg)n+=1;assert(x,msg or 'depth lighting '..n)end
local function eq(a,b,msg)ck(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a))end
local function near(a,b,eps,msg)ck(math.abs(a-b)<=(eps or .0001),msg or ('near '..tostring(a)..' '..tostring(b)))end
local function v(x,y,z)return r.Vector3.new(x,y,z)end
local function obj(class,name,parent)local x=r.Instance.new(class);x.Name=name;x.Parent=parent;return x end
local workspace=r.Instance.new('Workspace');local rs=r.Instance.new('Folder');local lighting=r.Instance.new('Lighting')
local names,cache={},{}
for _,file in ipairs(fs.readDir('src/overhaul_world'))do if file:match('%.luau$')then local key=file:gsub('%.luau$','');names[key]=key end end
local function load(key)
 if cache[key]then return cache[key]end
 local env={script={Parent=names},require=load,workspace=workspace,game={GetService=function(_,s)return ({ReplicatedStorage=rs,Lighting=lighting,VRService={VREnabled=false},CollectionService={GetTagged=function()return {}end}})[s]end},
 Instance=r.Instance,Enum=r.Enum,Vector3=r.Vector3,Vector2=r.Vector2,CFrame=r.CFrame,Color3=r.Color3,NumberRange=r.NumberRange,NumberSequence=r.NumberSequence,NumberSequenceKeypoint=r.NumberSequenceKeypoint,ColorSequence=r.ColorSequence,UDim2=r.UDim2,UDim=r.UDim}
 local m=luau.load(fs.readFile('src/overhaul_world/'..key..'.luau'),{environment=env})();cache[key]=m;return m
end
local O,C,A=load('WorldOpticsRules'),load('WorldConfig'),load('WorldAmbience')
for _,event in ipairs({'calm','Stormfront','SiltBloom','Whirlpool'})do
 for _,sun in ipairs({0,.08,.4,.75,1})do
  local lastSun,lastDark,lastFog=1,0,1
  for depth=0,145 do
   local p=O.DepthPresentation(depth,sun,event,.8,false,false)
   ck(p.Sunlight<=lastSun+1e-10 and p.Darkness>=lastDark-1e-10 and p.FogDistance<=lastFog+1e-10,'monotonic depth appearance')
   ck(p.Sunlight>=0 and p.Sunlight<=1 and p.Darkness>=0 and p.Darkness<=1)
   ck(p.DiffuseFactor>=.025 and p.DiffuseFactor<=.725 and p.SpecularFactor>=.085 and p.SpecularFactor<=.785)
   ck(p.FogDistance>=.34 and p.FogDistance<=1 and p.FogStart>=1.7 and p.FogStart<=5)
   ck(p.BloomIntensity>=0 and p.BloomIntensity<=.23 and p.BloomSize==22)
   if depth>=65 then eq(p.Sunlight,0,'true dark layer has no ambient sun')end
   lastSun,lastDark,lastFog=p.Sunlight,p.Darkness,p.FogDistance
  end
 end
end
ck(O.DepthPresentation(0/0,.8,nil,0)==nil)
ck(O.DepthPresentation(12,math.huge,nil,0)==nil)
ck(O.DepthPresentation(18,.8,'SiltBloom',1).Sunlight<O.DepthPresentation(18,.8,nil,0).Sunlight)
local dark=O.DepthPresentation(85,.94,nil,0,false,false)
local mobile=O.DepthPresentation(85,.94,nil,0,true,false)
local reduced=O.DepthPresentation(85,.94,nil,0,false,true)
ck(mobile.BloomIntensity<dark.BloomIntensity and reduced.BloomIntensity<dark.BloomIntensity)
for _,handheld in ipairs({false,true})do for _,quiet in ipairs({false,true})do
 for depth=0,145 do
  local medium=O.ParticleMediumProfile(depth,'SiltBloom',1,handheld,quiet)
  local normal=O.ParticleMediumProfile(depth,nil,0,handheld,quiet)
  near(medium.MoteRate+medium.BubbleRate,normal.MoteRate+normal.BubbleRate,1e-6)
  ck(medium.MoteRate>=normal.MoteRate and medium.BubbleRate>=0)
  ck(medium.MoteInfluence>=.25 and medium.MoteInfluence<=.81 and medium.MoteEmission>=.03-1e-9)
 end
end end
ck(O.ParticleMediumProfile(90,nil,0,false,false).MoteInfluence>.8)

-- Phase remains continuous across the user's setting toggle at a large epoch.
local epoch=1.8e9+123
local phase=O.AdvanceCausticPhase(nil,epoch,false)
local function circularDelta(a,b,size)return math.min((a-b)%size,(b-a)%size)end
for i=1,240 do
 local nextPhase=O.AdvanceCausticPhase(phase,epoch+i*.05,i%3==0)
 ck(circularDelta(nextPhase.CoarseU,phase.CoarseU,15)<=.01601)
 ck(circularDelta(nextPhase.FineU,phase.FineU,21)<=.00753)
 phase=nextPhase
end
eq(O.AdvanceCausticPhase(phase,0/0,false),phase)
local resumed=O.AdvanceCausticPhase(phase,epoch+999,false);ck(circularDelta(resumed.CoarseU,phase.CoarseU,15)<=.16001)
-- Exact native properties and authored atmosphere are preserved when leaving.
lighting.Ambient=r.Color3.fromRGB(118,124,129);lighting.OutdoorAmbient=r.Color3.fromRGB(150,161,168)
lighting.Brightness=2.4;lighting.EnvironmentDiffuseScale=.8;lighting.EnvironmentSpecularScale=.7
lighting.FogColor=r.Color3.fromRGB(190,210,220);lighting.FogStart=18;lighting.FogEnd=440
local at=obj('Atmosphere','AuthoredAtmosphere',lighting);at.Density=.17;at.Haze=.33;at.Glare=.19;at.Offset=.03
at.Color=r.Color3.fromRGB(190,220,230);at.Decay=r.Color3.fromRGB(150,170,180)
local baseline={Ambient=lighting.Ambient,OutdoorAmbient=lighting.OutdoorAmbient,Brightness=lighting.Brightness,EnvironmentDiffuseScale=lighting.EnvironmentDiffuseScale,EnvironmentSpecularScale=lighting.EnvironmentSpecularScale,FogColor=lighting.FogColor,FogStart=lighting.FogStart,FogEnd=lighting.FogEnd}
local atmosphereBaseline={Density=at.Density,Haze=at.Haze,Glare=at.Glare,Offset=at.Offset,Color=at.Color,Decay=at.Decay}
local world=obj('Model',C.WorldModelName,workspace);local habitats=obj('Folder','Habitats',world);local block=obj('Part','OpaqueHabitatFixture',habitats);block.CanQuery=true
local reg=obj('Folder','VFX',rs);local tex=obj('Texture','FX_GodRay_Gradient',reg);tex.Texture='fixture://verified-gradient';tex:SetAttribute('TT_VerifiedVFX',true)
for _,key in ipairs({'FX_WaterMote','FX_AquaBubble'})do local t=obj('Texture',key,reg);t.Texture='fixture://'..key;t:SetAttribute('TT_VerifiedVFX',true)end
local cam:any={CFrame=r.CFrame.new(245,-11,95)};local now=epoch;local reducedMotion=false;local casts=0
local amb=A.new({mobile=false,worldProvider=function()return world end,cameraProvider=function()return cam end,vfxTemplates=function()return reg end,now=function()return now end,
 reducedMotion=function()return reducedMotion end,sunProvider=function()return v(.2,.95,.1)end,
 raycast=function(origin,direction)casts+=1;return {Position=origin+direction*.5,Normal=v(0,1,0),Instance=block}end})
amb:_init()
local function grade(key,pos,impact)
 local region=C.RegionAt(pos)
 ck(region~=nil,'actual wet camera')
 for _=1,100 do amb:_grade(key,impact,.15,0,pos,region)end
end
grade('Sunlit',v(245,-11,95))
local shallowBrightness=lighting.Brightness;local shallowFog=lighting.FogEnd;local shallowAmbient=lighting.Ambient
ck(shallowBrightness>.7 and shallowBrightness<2.4 and shallowFog>100)
grade('Rootmaze',v(175,-35,303.1))
ck(lighting.Brightness<shallowBrightness and lighting.FogEnd<shallowFog and lighting.Ambient.G<shallowAmbient.G)
grade('Saltglass',v(285,-24,-260));local salt=lighting.FogColor
grade('Rootmaze',v(175,-35,303.1));ck(lighting.FogColor~=salt,'distinct real biomes')
grade('DeepGrotto',v(150,-83,480))
near(lighting.Brightness,0,.001);ck(lighting.Ambient.G<.055 and lighting.OutdoorAmbient.B<.085)
ck(lighting.EnvironmentDiffuseScale<.03 and lighting.EnvironmentSpecularScale<.065 and lighting.FogEnd<55)
ck(at.Density>.30 and at.Density<=.48 and at.Glare<.001)
ck(amb.depthBloom and amb.depthBloom.Enabled and amb.depthBloom.Intensity<=.231 and amb.depthBloom.Size==22)
for _,kind in ipairs({'Stormfront','SiltBloom','Whirlpool'})do
 grade('DeepGrotto',v(150,-83,480),{Kind=kind,Intensity=1})
 near(lighting.Brightness,0,.001)
 ck(math.max(lighting.FogColor.R,lighting.FogColor.G,lighting.FogColor.B)<.14,'weather cannot illuminate dark water')
 ck(lighting.FogEnd<55,'deep event fog does not increase visibility')
end
-- Owner's blue-water art direction: actual evaluated Fog/Atmosphere/Ambient
-- use blue rather than an olive/gray cast. Former verified deep baseline is
-- retained as an independent luminance ceiling; sunlight and distance never
-- loosen. These are source/native-shaped fixtures, not Roblox GPU captures.
local function luminance(c)return .2126*c.R+.7152*c.G+.0722*c.B end
local function blue(c,label)
 ck(c.B>c.G and c.G>c.R,label..' is blue-dominant')
end
local paletteSamples={{'Sunlit',v(245,-11,95)},{'Saltglass',v(285,-24,-260)},{'Rootmaze',v(175,-35,303.1)},{'DeepGrotto',v(150,-83,480)}}
local _,elevation=O.RefractedSunDirection(v(.2,.95,.1))
local previousFogLuminance=math.huge
for _,row in ipairs(paletteSamples)do
 local key,pos=row[1],row[2];grade(key,pos)
 blue(lighting.FogColor,key..' fog');blue(at.Color,key..' atmosphere');blue(lighting.Ambient,key..' ambient');blue(lighting.OutdoorAmbient,key..' outdoor ambient')
 ck(luminance(lighting.FogColor)<previousFogLuminance,key..' depth contrast retained');previousFogLuminance=luminance(lighting.FogColor)
 local depth=O.DepthPresentation(-pos.Y,elevation,nil,0,false,false)
 near(lighting.Brightness,baseline.Brightness*depth.Sunlight,.0015)
 near(lighting.EnvironmentDiffuseScale,baseline.EnvironmentDiffuseScale*depth.DiffuseFactor,.0015)
 near(lighting.EnvironmentSpecularScale,baseline.EnvironmentSpecularScale*depth.SpecularFactor,.0015)
 if key=='DeepGrotto'then
  local oldFog=r.Color3.fromRGB(60,111,126):Lerp(r.Color3.fromRGB(5,13,18),.95)
  ck(luminance(lighting.FogColor)<=luminance(oldFog)+.0005,'blue deep hue never raises former approved deep visibility')
  ck(luminance(lighting.Ambient)<=luminance(r.Color3.fromRGB(4,11,14))+.0005)
  ck(luminance(lighting.OutdoorAmbient)<=luminance(r.Color3.fromRGB(7,16,20))+.0005)
  near(lighting.Brightness,0,.001);eq(depth.Sunlight,0);eq(O.CausticTransmission(83,elevation,nil,0),0)
  for _,weather in ipairs({{'Stormfront',r.Color3.fromRGB(7,18,25),.48},{'SiltBloom',r.Color3.fromRGB(18,25,15),.64},{'Whirlpool',r.Color3.fromRGB(8,21,24),.30}})do
   grade('DeepGrotto',pos,{Kind=weather[1],Intensity=1})
   blue(lighting.FogColor,weather[1]..' deep fog')
   ck(luminance(lighting.FogColor)<=luminance(oldFog:Lerp(weather[2],weather[3]))+.0005,'weather cannot lift approved deep luminance')
   near(lighting.Brightness,0,.001);ck(lighting.FogEnd<55)
  end
 end
end
grade('DeepGrotto',v(150,-83,480))

amb:_syncOpticsTextures()
amb:_waterMotes(v(150,-83,480),C.RegionAt(v(150,-83,480)),{Kind='SiltBloom',Intensity=1},now)
ck(amb.moteEmitter.Enabled and amb.bubbleEmitter.Enabled and amb.moteEmitter.LightInfluence>.8 and amb.moteEmitter.LightEmission<.04)
ck((amb.moteEmitter.Rate+amb.bubbleEmitter.Rate)*amb.moteEmitter.Lifetime.Max<=24)

local foreign=obj('BloomEffect','AuthoredBloom',lighting);foreign.Intensity=.63;foreign.Enabled=true
amb:_grade('DeepGrotto',nil,.15,0,v(150,-83,480),C.RegionAt(v(150,-83,480)))
eq(amb.depthBloom.Enabled,false);near(foreign.Intensity,.63);eq(foreign.Enabled,true)
foreign:Destroy();grade('DeepGrotto',v(150,-83,480))
ck(amb.depthBloom.Enabled)
-- Lamp beam uses the real ready rig's direct authored front markers;
-- visual hit only against actual habitat. No new SpotLight or fake asset.
local model=obj('Model','ReadyLampModel',world)
model:SetAttribute('TT_V12RigReady',true);model:SetAttribute('TT_V12FrameId','GUPPY-01');model:SetAttribute('TT_V12VehicleId','fixture');model:SetAttribute('TT_V12Generation',1)
local root=obj('Part','SubRoot',model);root.CFrame=r.CFrame.new(150,-83,480)
for i,name in ipairs({'Searchlight_L','Searchlight_R'})do local a=obj('Attachment',name,root);a.CFrame=r.CFrame.new(if i==1 then -2.25 else 2.25,.08,-3.59)end
local state={VehicleId='fixture',Generation=1,Phase='Flight',SearchLightBright=true}
amb:_checkMarkers(root);local before=casts;amb:_headlights(state,root,v(150,-83,480),true)
eq(casts-before,2,'only two local desktop rays per sampled step')
local function activeShafts()local count=0;for _,q in pairs(amb.lampShafts)do if q.Beam.Enabled then count+=1 end end;return count end
eq(activeShafts(),2)
for _,q in pairs(amb.lampShafts)do
 ck(q.Path.Distance>3 and q.Path.Distance<14 and q.Beam.Attachment0.Parent.Parent==root)
 ck(q.End.CanCollide==false and q.End.CanQuery==false and q.End.CanTouch==false)
 eq(q.Beam.Texture,'fixture://verified-gradient');eq(q.Beam.TextureSpeed,0);eq(q.Beam.Attachment1.Parent,q.End)
end
before=casts;for _=1,8 do now+=.01;amb:_headlights(state,root,v(150,-83,480),true)end
eq(casts,before,'cached lamp samples avoid raycast per visual frame')
root.CFrame=root.CFrame+r.Vector3.new(2.2,0,0);amb:_headlights(state,root,v(152.2,-83,480),true);eq(activeShafts(),0,'moved root never uses expired path')
now+=.14;amb:_headlights(state,root,v(152.2,-83,480),true);eq(activeShafts(),2)
reducedMotion=true;now+=.14;before=casts;amb:_headlights(state,root,v(152.2,-83,480),true);eq(casts-before,1);eq(activeShafts(),1)
tex:SetAttribute('TT_VerifiedVFX',false);amb:_syncOpticsTextures();eq(activeShafts(),0,'withdrawn texture does not invent another')
for _,light in ipairs(amb.searchlights)do ck(light.Enabled and light.Brightness==3,'original real spotlight unchanged')end
-- Entire local environment returns to its original native values when the
-- camera is absent, then can re-enter/leave without leaked lighting objects.
amb.running=true;cam=nil;amb:Update(.1)
for key,value in pairs(baseline)do
 if type(value)=='number'then near(lighting[key],value,.0001,key)else eq(lighting[key],value,key)end
end
for key,value in pairs(atmosphereBaseline)do
 if type(value)=='number'then near(at[key],value,.0001,key)else eq(at[key],value,key)end
end
eq(amb.depthBloom.Enabled,false);eq(amb.grade.TintColor,r.Color3.new(1,1,1))
cam={CFrame=r.CFrame.new(0,12,0)};for _=1,60 do now+=.1;amb:Update(.1)end
near(lighting.Brightness,baseline.Brightness);eq(lighting.Ambient,baseline.Ambient)
amb:Stop();eq(lighting:FindFirstChild('TT_V12DepthGlow'),nil);eq(lighting:FindFirstChild('TT_V12WaterGrade'),nil)
for key,value in pairs(baseline)do if type(value)=='number'then near(lighting[key],value,.0001,key)else eq(lighting[key],value,key)end end
-- Authored bloom from initial state is neither cloned nor mutated.
foreign=obj('BloomEffect','OriginalExistingBloom',lighting);foreign.Intensity=.47;foreign.Enabled=true
local mobileAmb=A.new({mobile=true,worldProvider=function()return world end,sunProvider=function()return v(.2,.95,.1)end,vfxTemplates=function()return reg end})
mobileAmb:_init();eq(mobileAmb.depthBloom,nil)
mobileAmb:_grade('DeepGrotto',nil,.15,0,v(150,-83,480),C.RegionAt(v(150,-83,480)))
mobileAmb:Stop();eq(foreign.Parent,lighting);near(foreign.Intensity,.47);eq(foreign.Enabled,true)
-- Work-count probe: when a fixed dark target has converged, the newly
-- controlled Lighting properties never receive repeated setters.
local writes=0;local props={Ambient=baseline.Ambient,OutdoorAmbient=baseline.OutdoorAmbient,Brightness=baseline.Brightness,EnvironmentDiffuseScale=baseline.EnvironmentDiffuseScale,EnvironmentSpecularScale=baseline.EnvironmentSpecularScale}
local proxy=setmetatable({},{__index=function(_,key)return props[key]end,__newindex=function(_,key,value)writes+=1;props[key]=value end})
local probe=A.new({mobile=false});probe.lighting=proxy;probe.saved={DepthLight=table.clone(props)}
local target=O.DepthPresentation(100,1,nil,0,false,false)
local shallow={Ambient=r.Color3.fromRGB(52,78,92),Outdoor=r.Color3.fromRGB(72,107,119)}
for _=1,120 do probe:_applyDepthLights(target,shallow,1)end
local transitionWrites=writes;eq(transitionWrites,5)
for _=1,600 do probe:_applyDepthLights(target,shallow,.15)end
eq(writes,transitionWrites,'zero redundant native setters after convergence')
probe:_applyDepthLights(nil,shallow,1);eq(writes,transitionWrites+5)
for _=1,600 do probe:_applyDepthLights(nil,shallow,.15)end
eq(writes,transitionWrites+5,'restored dry scene remains write-free')
print('Depth visual work: 600 stable underwater samples → 0 repeated new lighting setters; 600 restored dry samples → 0; two/one cached visual lamp casts per refresh')
print('PDF depth lighting + actual local source optics lifecycle: '..n..' checks; no GPU/FPS or native Studio claim')
