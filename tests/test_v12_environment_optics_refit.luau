--!nonstrict
-- Actual native instance paths for local optics. No published texture IDs or
-- renderer/final GPU claims; raycast and services are injected explicitly.
local fs=require("@lune/fs");local luau=require("@lune/luau");local r=require("@lune/roblox")
local n=0;local function chk(x,msg)n+=1;assert(x,msg or tostring(n))end
local function eq(a,b,m)chk(a==b,(m or "")..tostring(a).." ~= "..tostring(b))end
local function v(x,y,z)return r.Vector3.new(x,y,z)end
local workspace=r.Instance.new("Workspace");local rs=r.Instance.new("Folder");local light=r.Instance.new("Lighting");local vr={VREnabled=false}
light.FogColor=r.Color3.new(.5,.6,.7);light.FogStart=12;light.FogEnd=230
local names,cache={},{}
for _,f in ipairs(fs.readDir("src/overhaul_world"))do if f:match("%.luau$")then local k=f:gsub("%.luau$","");names[k]=k end end
local function load(k)
 if cache[k]then return cache[k]end
 local env={script={Parent=names},require=load,workspace=workspace,game={GetService=function(_,s)return ({ReplicatedStorage=rs,Lighting=light,VRService=vr})[s]end},Instance=r.Instance,Enum=r.Enum,Vector3=r.Vector3,Vector2=r.Vector2,CFrame=r.CFrame,Color3=r.Color3,NumberRange=r.NumberRange,NumberSequence=r.NumberSequence,NumberSequenceKeypoint=r.NumberSequenceKeypoint,ColorSequence=r.ColorSequence,UDim2=r.UDim2,UDim=r.UDim}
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
chk(count>0 and count<=8,"bounded sampled light shafts")
chk(casts<=18,"initial full optical step caps sun plus whole caustic tiles")
-- Pending floor work is spread over optical ticks; no repeated casts after
-- all nine actual center/corner projections have been verified.
for i=1,4 do local prior=casts;amb:_rays(cp,zone,region,nil,now+i*.05);chk(casts-prior<=10,"pending tiles use bounded complete five-ray validations")end
local casts1=casts;amb:_rays(cp,zone,region,nil,now+.25);eq(casts,casts1,"settled optical cache avoids per-frame occlusion raycasts")
local projected=0
for _,patch in ipairs(amb.caustics)do if patch.Valid then projected+=1;eq(patch.Texture2.Texture,"fixture://FX_CausticFine","distinct fine counterflow");chk(patch.Texture.Transparency<1,"caustic actual projection visible")end end
eq(projected,9,"all nine actual floor patches converge after bounded work")
-- A removed native source is invalid immediately; no visible card may
-- linger at the old floor. Reappearance can be validated anew.
floor.Parent=nil;local prior=casts;amb:_rays(cp,zone,region,nil,now+.30)
chk(casts-prior<=18,"invalidated source still obeys cast budget")
for _,patch in ipairs(amb.caustics)do chk(not patch.Valid,"withdrawn source never leaves floating caustic")end
floor.Parent=habitats
for i=1,7 do local before=casts;amb:_rays(cp,zone,region,nil,now+.30+i*.10);chk(casts-before<=18,"rebind optical burst remains bounded")end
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

-- Actual presenter consumer: a private crest keeps its geometry and alpha
-- while both old and new full conservative bounds lie outside one padded
-- plane. Turning the camera instantly resumes the correct raw-time pose.
local F=load("VisualFrustum")
local function cameraAt(point,direction)
 local vertical=64;local size=r.Vector2.new(1600,900)
 local diagonal=math.deg(2*math.atan(math.tan(math.rad(vertical)*.5)*math.sqrt(1+(size.X/size.Y)^2)))
 return {CFrame=r.CFrame.lookAt(point,point+direction),FieldOfView=vertical,DiagonalFieldOfView=diagonal,ViewportSize=size,FieldOfViewMode={Name="Vertical"},ProjectionType={Name="Perspective"},ViewStretch=1}
end
local eye=v(245,5,95);local forward=cameraAt(eye,v(1,0,0));local backward=cameraAt(eye,v(-1,0,0))
local crestSurface=S.new({mobile=false});local calls={}
crestSurface._art=function(self,key,scale)
 local p=r.Instance.new("Part");p.LocalTransparencyModifier=1
 local id=#calls+1;calls[id]=0
 return {Rest=r.CFrame.new(),Scale=scale,Extent=2,TestPart=p,Model={GetDescendants=function()return {p}end,ScaleTo=function()end,Destroy=function()p:Destroy()end,PivotTo=function()calls[id]+=1 end}}
end
local crestRegion=C.RegionAt(v(eye.X,0,eye.Z))
crestSurface:_crests(eye,crestRegion,200,nil,0,false,F.Capture(forward,false))
local paused={}
local prev=table.clone(calls)
crestSurface:_crests(eye,crestRegion,200.05,nil,0,false,F.Capture(forward,false))
for i,e in pairs(crestSurface.crests)do
 if e.Alpha and e.Alpha<1 and calls[i]==prev[i]then
  paused[i]=true;chk(math.abs(e.TestPart.LocalTransparencyModifier-.58)<1e-5,"behind cosmetic remains visible in geometry, unchanged alpha")
 end
end
chk(next(paused)~=nil,"actual crest pose work spared behind padded camera")
prev=table.clone(calls)
crestSurface:_crests(eye,crestRegion,200.10,nil,0,false,F.Capture(backward,false))
local resumed=false
for i in pairs(paused)do if calls[i]>prev[i]then resumed=true end end
chk(resumed,"fast camera turn wakes real crest pose")
prev=table.clone(calls)
crestSurface:_crests(eye,crestRegion,200.15,nil,0,false,nil)
for i,e in pairs(crestSurface.crests)do if e.Alpha<1 then chk(calls[i]>prev[i],"missing or unsupported camera always updates active crest")end end
for _,e in pairs(crestSurface.crests)do e.Model:Destroy()end

-- Shared plant/harbor models must never be hidden or destroyed: frustum only
-- sleeps optional pivots. Actual resting transform is retained and wake uses
-- real server-clock phase, with VR or missing metadata fail-open.
local plantMoves,buoyMoves=0,0
local plant={Parent=true};local buoy={Parent=true}
local far=r.CFrame.new(170,-20,95)
local buoyFar=r.CFrame.new(170,0,95)
local sleepy=A.new({modelPivot={Set=function(m,_)if m==plant then plantMoves+=1 else buoyMoves+=1 end end}})
sleepy.plants[plant]={Origin=far,Rest=far,Relative=r.CFrame.new(),Phase=.6,Extent=2,LastPosition=far.Position}
sleepy.buoys[buoy]={Rest=buoyFar,Extent=2,LastPosition=buoyFar.Position}
sleepy:_ambientMotion(300,forward);eq(plantMoves,0);eq(buoyMoves,0)
chk(plant.Parent and buoy.Parent,"actual plant and navigation silhouette not hidden")
sleepy:_ambientMotion(300.05,backward);eq(plantMoves,1);eq(buoyMoves,1)
vr.VREnabled=true;sleepy:_ambientMotion(300.1,forward);eq(plantMoves,2);eq(buoyMoves,2);vr.VREnabled=false
sleepy:Stop();eq(plantMoves,3,"plant restored on teardown");eq(buoyMoves,3,"buoy restored on teardown")
print("V12 original environment optics refit native fixture: "..n.." checks passed")
