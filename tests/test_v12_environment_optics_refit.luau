--!nonstrict
-- Actual native instance paths for local optics. No published texture IDs or
-- renderer/final GPU claims; raycast and services are injected explicitly.
local fs=require("@lune/fs");local luau=require("@lune/luau");local r=require("@lune/roblox")
local n=0;local function chk(x,msg)n+=1;assert(x,msg or tostring(n))end
local function eq(a,b,m)chk(a==b,(m or "")..tostring(a).." ~= "..tostring(b))end
local function v(x,y,z)return r.Vector3.new(x,y,z)end
local workspace=r.Instance.new("Workspace");local rs=r.Instance.new("Folder");local light=r.Instance.new("Lighting")
light.FogColor=r.Color3.new(.5,.6,.7);light.FogStart=12;light.FogEnd=230
local names,cache={},{}
for _,f in ipairs(fs.readDir("src/overhaul_world"))do if f:match("%.luau$")then local k=f:gsub("%.luau$","");names[k]=k end end
local function load(k)
 if cache[k]then return cache[k]end
 local env={script={Parent=names},require=load,workspace=workspace,game={GetService=function(_,s)return ({ReplicatedStorage=rs,Lighting=light})[s]end},Instance=r.Instance,Enum=r.Enum,Vector3=r.Vector3,Vector2=r.Vector2,CFrame=r.CFrame,Color3=r.Color3,NumberRange=r.NumberRange,NumberSequence=r.NumberSequence,NumberSequenceKeypoint=r.NumberSequenceKeypoint,ColorSequence=r.ColorSequence,UDim2=r.UDim2,UDim=r.UDim}
 local m=luau.load(fs.readFile("src/overhaul_world/"..k..".luau"),{environment=env})();cache[k]=m;return m
end
local O,C,A,S=load("WorldOpticsRules"),load("WorldConfig"),load("WorldAmbience"),load("WorldSurfacePresentation")
for j=0,10 do
 local storm=j/10;local prev=1
 for i=0,100 do
  local p=O.SurfaceProfile(i/100,storm,false)
  chk(p.Fresnel<=prev+1e-12 and p.Fresnel>=.0203 and p.Modifier>0 and p.Modifier<1,"bounded monotonic Fresnel")
  chk(p.ColorTransparency>=.07 and p.HighlightTransparency>=.30,"bounded opacity")
  prev=p.Fresnel
 end
end
chk(O.SurfaceProfile(-1,0,false).Modifier>O.SurfaceProfile(0,0,false).Modifier,"looking through water clearer")
chk(O.SurfaceProfile(-1,1,false).Modifier<O.SurfaceProfile(-1,0,false).Modifier,"actual storm opacity")
for i=0,63 do
 local a,b=O.ShorePoint(i,C.GroundY),O.ShorePoint(i+1,C.GroundY)
 chk(a.Y==b.Y and a.Y>.025 and (a-b).Magnitude>.1 and (a-b).Magnitude<50,"actual waterline segment continuous")
end
chk((O.ShorePoint(64,C.GroundY)-O.ShorePoint(0,C.GroundY)).Magnitude<.001,"watertight perimeter")
local function obj(class,name,parent)local x=r.Instance.new(class);x.Name=name;x.Parent=parent;return x end
local world=obj("Model",C.WorldModelName,workspace);local surfaces=obj("Folder","WaterSurfaces",world)
local water=obj("Part","FreshwaterSurface",surfaces);water:SetAttribute("WaterType","Freshwater");water.Transparency=.4;water.LocalTransparencyModifier=.16
local home=obj("Model","HomeIsland",world);local art=obj("Model","Visual",home);art:SetAttribute("TT_ArtKey","StormglassIslandBase");art:SetAttribute("TT_AuthoredArt",true)
local templates=obj("Folder","Templates",rs);local reg=obj("Folder","VFX",templates)
local function tex(key)local t=obj("Texture",key,reg);t.Texture="fixture://"..key;t:SetAttribute("TT_VerifiedVFX",true);return t end
for _,key in ipairs({"WaterSurface_Fresh_Color","WaterSurface_CellOverlay","FX_ShoreFoam","FX_StormShelf","FX_GodRay_Gradient","FX_CausticPattern","FX_CausticFine","FX_WaterMote","FX_AquaBubble","FX_RainStreak"})do tex(key)end
local cam={CFrame=r.CFrame.lookAt(v(-135,12,0),v(-132,0,0))};local now=10;local desc
local surface=S.new({mobile=true,worldProvider=function()return world end,templatesProvider=function()return templates end,cameraProvider=function()return cam end,now=function()return now end,eventProvider=function()return desc end})
surface:_scanSurfaces()
eq(#surface.textures[water],3,"verified mobile water texture count")
surface:Update(.1);chk(water.LocalTransparencyModifier>.16,"local alpha compositing");chk(math.abs(water.Transparency-.4)<1e-5,"no base water opacity mutation")
chk(#surface.shorePool>0 and #surface.shorePool<=6,"actual shoreline mobile pool")
for _,e in ipairs(surface.shorePool)do chk(e.Part.CanCollide==false and e.Part.CanQuery==false and e.Texture.Transparency<1,"noncollision actual shore card")end
art:SetAttribute("TT_AuthoredArt",false);surface:_scanSurfaces();surface:Update(.1)
for _,e in ipairs(surface.shorePool)do eq(e.Texture.Transparency,1,"no authored foam for graybox")end
local original=#surface.shorePool;art:SetAttribute("TT_AuthoredArt",true);surface:_scanSurfaces();surface:Update(.1);eq(#surface.shorePool,original,"reuses pooled foam")
desc={Kind="Stormfront",Phase="Warning",RegionId="StormglassBasin",Center=v(314,-16,116),Radius=88,WarningAt=0,StartsAt=15,EndsAt=90}
cam.CFrame=r.CFrame.lookAt(v(190,8,116),v(314,8,116));surface:Update(.1);chk(surface.shelf and surface.shelf.Gui.Enabled,"approaching actual storm shelf")
cam.CFrame=r.CFrame.new(314,-10,116);surface:Update(.1);eq(surface.shelf.Gui.Enabled,false,"storm shelf not underwater")
desc=nil;cam=nil;surface:Update(.1);chk(math.abs(water.LocalTransparencyModifier-.16)<1e-5,"camera loss restores original local surface alpha")
surface:Stop();chk(math.abs(water.LocalTransparencyModifier-.16)<1e-5,"stop preserves original transparency")
eq(surface.root,nil)
local habitats=obj("Folder","Habitats",world);local floor=obj("Part","HabitatFloorCollision",habitats);local obstacle=obj("Part","RockOccluder",habitats)
local casts=0;local cp=v(245,-11,95);local zone=C.ZoneAt(cp);local region=C.RegionAt(cp)
chk(zone~=nil and region~=nil,"canonical authored water location")
local amb=A.new({mobile=false,worldProvider=function()return world end,vfxTemplates=function()return reg end,sunProvider=function()return v(.2,.94,.1)end,
 raycast=function(origin,direction)
  casts+=1
  if math.abs(direction.X)+math.abs(direction.Z)>.1 then return {Position=origin+direction*.35,Normal=v(0,1,0),Instance=obstacle}end
  return {Position=v(origin.X,zone.FloorY,origin.Z),Normal=v(0,1,0),Instance=floor}
 end})
amb:_init();amb:_syncOpticsTextures();amb:_rays(cp,zone,region,nil,now)
local count=0
for _,ray in ipairs(amb.rays)do if ray.Beam.Enabled then count+=1;chk(ray.B.Position.Y>zone.FloorY*.8,"shaft blocked by actual occluding hit");eq(ray.Beam.TextureMode,r.Enum.TextureMode.Stretch);eq(ray.Beam.TextureSpeed,0)end end
chk(count>0 and count<=8,"bounded sampled light shafts");local casts1=casts
amb:_rays(cp,zone,region,nil,now+.05);eq(casts,casts1,"no per-frame occlusion raycast")
local projected=0
for _,patch in ipairs(amb.caustics)do if patch.Valid then projected+=1;eq(patch.Texture2.Texture,"fixture://FX_CausticFine","distinct fine counterflow");chk(patch.Texture.Transparency<1,"caustic actual projection visible")end end
chk(projected>0 and projected<=9,"bounded actual floor patches")
amb:_waterMotes(cp,region,nil,now)
chk(amb.moteEmitter and amb.bubbleEmitter,"verified native emitter object created")
chk(amb.moteEmitter.Rate*amb.moteEmitter.Lifetime.Max+amb.bubbleEmitter.Rate*amb.bubbleEmitter.Lifetime.Max<=24,"bounded live soft particles")
for _,p in ipairs(amb.bubbles)do eq(p.Transparency,1,"no double fallback geometry")end
amb:_stormRain(v(314,8,116),1,{SurfaceDirection=v(1,0,0)},now)
chk(amb.rainEmitter and amb.rainEmitter.Enabled,"verified native rain emitter")
chk(amb.rainEmitter.Rate*amb.rainEmitter.Lifetime.Max<=36,"bounded rain particles")
amb:_stormRain(v(314,-8,116),0,nil,now);eq(amb.rainEmitter.Enabled,false)
amb:_hideOptics();eq(amb.moteEmitter.Enabled,false);eq(amb.bubbleEmitter.Enabled,false)
for _,ray in ipairs(amb.rays)do eq(ray.Beam.Enabled,false)end
amb:Stop();eq(amb.root,nil)
print("V12 original environment optics refit native fixture: "..n.." checks passed")
