--!nonstrict
-- Native-shaped regression: actual source GLB-derived skeleton names, local
-- quaternion transforms and exact joint hierarchy; Lune lacks Model native
-- bounds/PivotTo and Bone WorldCFrame, so only bounding/pivot native methods
-- are explicitly adapted. All bones, SurfaceAppearance & Points are Instances.
local fs=require("@lune/fs");local luau=require("@lune/luau");local r=require("@lune/roblox");local serde=require("@lune/serde")
local v=r.Vector3.new;local CF=r.CFrame;local I=r.Instance
local n=0;local function ck(x,msg)n+=1;assert(x,msg or ("check "..n))end
local function eq(a,b,msg)ck(a==b,(msg or "").." "..tostring(a).." ~= "..tostring(b))end
local source=(serde.decode("json",fs.readFile("tests/fixtures/v12_jellyfish_authored_rig.json")))
local LOD=source.Ambient_Jellyfish_A_LOD1
eq(#LOD.Bones,19);eq(LOD.Triangles,1694);eq(source.Ambient_Jellyfish_A.Triangles,3770)
local w=I.new("Workspace")
local reg=I.new("Folder");reg.Name="World"
local world=I.new("Model");world.Parent=w
local h=I.new("Model");h.Name="Habitats";h.Parent=world
local deep=I.new("Model");deep.Name="DeepGrotto";deep.Parent=h
local ended,started=0,0
local run={Heartbeat={Connect=function(_,callback)started+=1;return {Disconnect=function()ended+=1 end,Callback=callback}end}}
local services={RunService=run,VRService={VREnabled=false}}
local cache={}
local function load(name)
 if cache[name]then return cache[name]end
 local code=fs.readFile("src/overhaul_world/"..name..".luau")
 local env={script={Parent={WorldConfig="WorldConfig",VisualFrustum="VisualFrustum"}},require=load,workspace=w,game={GetService=function(_,s)return services[s]end},Instance=I,Color3=r.Color3,Vector3=r.Vector3,CFrame=CF,Enum=r.Enum}
 local result=luau.load(code,{environment=env})();cache[name]=result;return result
end
local P=load("OceanDecorativePresentation");local Config=load("WorldConfig")
local radius=P.SiteRadius
local safe=0
for _,site in ipairs(P.Sites)do
 if P.SiteSafe(site)then safe+=1 end
 for t=0,180,1/3 do
  local pose=P.Pose(site,t,false)
  ck((pose.Position-site.Position).Magnitude+P.VisualRadius<radius,"absolute entire analytic drift bound")
 end
end
ck(safe>=5,"at least five actual certified Saltglass sites; got "..safe)
local function makeSource(key,rigCopies,malformed,bioStrength)
 local data=source[key]
 local m=I.new("Model");m.Name=key;m:SetAttribute("TT_AmbientJellyfishVerified",true)
 local min,max=v(table.unpack(data.Min)),v(table.unpack(data.Max));local sz=max-min
 for j=1,rigCopies do
  local mesh=I.new("MeshPart");mesh.Name=if bioStrength~=nil then key.."_Body"..(if j==1 then ""else string.format(".%03d",j-1))else "OriginalSkin_"..j;mesh.Size=sz;mesh.CFrame=CF.new();mesh.Parent=m
  if bioStrength~=nil then mesh.Transparency=0;mesh.LocalTransparencyModifier=0;local app=I.new("SurfaceAppearance");app.EmissiveStrength=bioStrength;app.Parent=mesh end
  local byName={}
  for _,d in ipairs(data.Bones)do
   local b=I.new("Bone");b.Name=d.Name
   local t,q=d.Translation,d.Rotation
   b.CFrame=CF.new(t[1],t[2],t[3],q[1],q[2],q[3],q[4]);b.Transform=CF.new()
   byName[d.Name]=b
  end
  for _,d in ipairs(data.Bones)do local b=byName[d.Name];b.Parent=if d.Parent then byName[d.Parent]else mesh end
  if malformed=="missing"then byName.Tentacle_01_B:Destroy()
  elseif malformed=="offset"then byName.Tentacle_01_B.CFrame=CF.new(999,0,0)
  elseif malformed=="hierarchy"then byName.Tentacle_01_B.Parent=byName.Bell end
 end
 if malformed=="placeholder"then local p=I.new("Part");p.Parent=m end
 if malformed=="script"then local p=I.new("LocalScript");p.Parent=m end
 if malformed=="marker"then m:SetAttribute("TT_AmbientJellyfishVerified",nil)end
 m.Parent=reg
 return m
end
local writes=0
local function bounds(m)
 local child=m:GetChildren()[1]
 local key=child and child.Name;local data=source[key]or LOD
 return CF.new((v(table.unpack(data.Min))+v(table.unpack(data.Max)))*.5),v(table.unpack(data.Max))-v(table.unpack(data.Min))
end
local ops={Bounds=bounds,GetPivot=function()return CF.new()end,Pivot=function(_,_)writes+=1 end}
local actor=v(285,-18,-184)
local cam={CFrame=CF.lookAt(v(285,-18,-180),v(285,-18,-285)),ViewportSize=r.Vector2.new(844,390),FieldOfView=70,DiagonalFieldOfView=120,FieldOfViewMode={Name="Vertical"},ProjectionType={Name="Perspective"},ViewStretch=1}
local t=0;local schools=0;local reduced=false;local cameraAvailable=true;local actorAvailable=true
local function create(mobile,custom)
 local opts={mobile=mobile,templatesProvider=function()return reg end,worldProvider=function()return world end,cameraProvider=function()return cameraAvailable and cam or nil end,actorPositionProvider=function()return actorAvailable and actor or nil end,
  schoolCount=function()return schools end,reducedMotion=function()return reduced end,now=function()return t end,vrProvider=function()return false end,modelOps=ops}
 for k,value in pairs(custom or {})do opts[k]=value end
 return P.new(opts)
end
local function step(p,count,dt)
 for _=1,count do t+=dt;p:Update(dt)end
end
local p=create(true);p:Start();p:Start();eq(started,1);step(p,20,.1);eq(p:Measure().Visible,0);eq(#p.slots,0);eq(p.root,nil)
-- Wrong slot/malformed/placeholder/unsafe executable all fail without fake Part.
for _,kind in ipairs({"missing","offset","hierarchy","placeholder","script","marker"})do
 local m=makeSource("Ambient_Jellyfish_A_LOD1",1,kind);step(p,30,.1);eq(p:Measure().Visible,0,kind);eq(#p.slots,0,kind);m:Destroy();step(p,10,.1)
end
local near=makeSource("Ambient_Jellyfish_A",1)
step(p,15,.1);eq(p:Measure().Visible,0,"mobile never silently uses expensive fallback")
local good=makeSource("Ambient_Jellyfish_A_LOD1",1)
step(p,20,.1);eq(p:Measure().Visible,2);eq(p:Measure().Bones,36);eq(#p.slots,2);eq(p:Measure().Clones,2)
for _,s in ipairs(p.slots)do
 ck(s.Model.Parent==p.root);eq(s.Model:GetAttribute("TT_BackgroundOnly"),true)
 for _,d in ipairs(s.Model:GetDescendants())do if d:IsA("BasePart")then ck(d.Anchored and not d.CanCollide and not d.CanTouch and not d.CanQuery and not d.CastShadow)end end
end
local first=p.slots[1].Rig.Entries[3].Bone.Transform
step(p,6,.1);ck(p.slots[1].Rig.Entries[3].Bone.Transform~=first,"real Bone animation writes")
schools=7;step(p,1,.01);eq(p:Measure().Visible,1,"shared mobile ambient total <= 8")
schools=8;step(p,1,.01);eq(p:Measure().Visible,0)
schools=0;step(p,12,.1);eq(p:Measure().Visible,2);eq(p:Measure().Clones,2,"reuse same slots")
reduced=true;step(p,5,.1);local stats=p:Measure();step(p,40,.1)
eq(p:Measure().PoseWrites,stats.PoseWrites,"settled reduced-motion has zero writes")
eq(p:Measure().BoneWrites,stats.BoneWrites)
reduced=false;step(p,4,.1)
local before=p:Measure();cam.CFrame=CF.lookAt(cam.CFrame.Position,cam.CFrame.Position+v(0,0,1));step(p,40,.1)
ck(p:Measure().BoneWrites-before.BoneWrites<40*36/5,"wholly offscreen conservative sleep")
cam.CFrame=CF.lookAt(cam.CFrame.Position,cam.CFrame.Position+v(0,0,-1));before=p:Measure();step(p,1,.01)
ck(p:Measure().BoneWrites>before.BoneWrites,"resume absolute phase immediately")
actor=v(249,-22,-288);step(p,1,.01)
for _,slot in ipairs(p.slots)do if slot.Site then ck((slot.Site.Position-actor).Magnitude>=42+radius,"immediate near-actor guard")end end
actor=v(285,-18,-184);step(p,12,.1);eq(p:Measure().Visible,2)
cameraAvailable=false;step(p,1,.01);eq(p:Measure().Visible,0);cameraAvailable=true;step(p,15,.1)
actorAvailable=false;step(p,1,.01);eq(p:Measure().Visible,0);actorAvailable=true;step(p,15,.1)
world.Parent=nil;step(p,1,.01);eq(p:Measure().Visible,0);eq(#p.slots,0);world.Parent=w;step(p,15,.1);eq(p:Measure().Visible,2)
good:SetAttribute("TT_AmbientJellyfishVerified",false);step(p,1,.01);eq(p:Measure().Visible,0,"withdrawn import evidence immediate retire")
step(p,12,.1);eq(#p.slots,0)
good:Destroy();near:Destroy()
-- Exact GLB multi-primitive splitting: four complete skin copies; bounded
-- real transform count (one mobile, two desktop), never a partial skeleton.
local split=makeSource("Ambient_Jellyfish_A_LOD1",4)
step(p,20,.1);eq(p:Measure().Visible,1);eq(p:Measure().Bones,72);ck(#p.slots<=2)
p:Stop();p:Stop();eq(ended,1);eq(p.root,nil);eq(#p.slots,0)
local desktop=create(false);step(desktop,20,.1);eq(desktop:Measure().Visible,2);eq(desktop:Measure().Bones,144)
split:Destroy();step(desktop,15,.1);eq(desktop:Measure().Visible,0);eq(#desktop.slots,0)
local good2=makeSource("Ambient_Jellyfish_A_LOD1",1)
step(desktop,20,.1);ck(desktop:Measure().Visible>=3);ck(desktop:Measure().Visible<=4)
local detached=desktop.slots[1];detached.Rig.Entries[3].Bone:Destroy();step(desktop,4,.1)
ck(not table.find(desktop.slots,detached),"broken rig quarantined and destroyed");step(desktop,25,.1);ck(desktop:Measure().Visible>=3)
desktop:Stop();good2:Destroy()
-- No fake glow without the real currently visible imported crystal mesh.
local active={}
local function crystal(site,verified,key)
 local prop=I.new("Model");prop.Name=site.Id;prop.Parent=deep
 local art=I.new("Model");art.Name="Visual";art:SetAttribute("TT_ArtKey",key or site.Template);art:SetAttribute("TT_AuthoredArt",true);art.Parent=prop
 local mesh=I.new("MeshPart");mesh.Name=(key or site.Template).."_Crystal_1";mesh.CFrame=CF.new(site.Position+v(0,3,0));mesh.Position=mesh.CFrame.Position;mesh.Transparency=0;mesh.LocalTransparencyModifier=0
 mesh:SetAttribute("TT_DeepCrystalGlowVerified",verified);mesh.Parent=art
 local surface=I.new("SurfaceAppearance");surface.EmissiveStrength=1.65;surface.Parent=mesh
 active[art]=art;return art,mesh,surface
end
local gs={};for _,s in ipairs(Config.HabitatSites)do if s.ZoneId=="DeepGrotto" and (s.Template=="Habitat_GrottoGlow_A"or s.Template=="Habitat_GrottoGarden_A")then gs[#gs+1]=s end end
ck(#gs==10)
cam.CFrame=CF.new(gs[1].Position+v(0,12,0))
actor=cam.CFrame.Position
local glow=create(true,{visibleArtProvider=function(a)return active[a]end})
step(glow,12,.1);eq(glow:Measure().Lights,0)
local art,mesh,surf=crystal(gs[1],false);step(glow,12,.1);eq(glow:Measure().Lights,0)
mesh:SetAttribute("TT_DeepCrystalGlowVerified",true);surf.EmissiveStrength=0;step(glow,12,.1);eq(glow:Measure().Lights,0)
surf.EmissiveStrength=1.65;step(glow,12,.1);eq(glow:Measure().Lights,1)
local light=glow.lights[1];eq(light.Parent,mesh);ck(light.Enabled and not light.Shadows and light.Range<=12 and light.Brightness<=.9)
local writesBefore=glow:Measure().PoseWrites;step(glow,100,.1);eq(glow.lights[1],light);eq(glow:Measure().PoseWrites,writesBefore);eq(glow:Measure().Visible,0)
mesh.LocalTransparencyModifier=1;step(glow,1,.01);eq(glow:Measure().Lights,0);eq(light.Parent,nil)
mesh.LocalTransparencyModifier=0;step(glow,12,.1);eq(glow.lights[1],light);eq(light.Parent,mesh)
active[art]=nil;step(glow,1,.01);eq(glow:Measure().Lights,0)
active[art]=art;step(glow,12,.1);eq(glow:Measure().Lights,1)
-- Actual destroyed mesh destroys child light; must safely rebind a new native
-- light to the replacement rather than throw on reparenting a dead child.
mesh:Destroy();step(glow,2,.1);eq(glow:Measure().Lights,0)
local newmesh=I.new("MeshPart");newmesh.Name=gs[1].Template.."_Crystal_1";newmesh.CFrame=CF.new(gs[1].Position);newmesh.Position=gs[1].Position;newmesh.Transparency=0;newmesh.LocalTransparencyModifier=0;newmesh:SetAttribute("TT_DeepCrystalGlowVerified",true);newmesh.Parent=art
local news=I.new("SurfaceAppearance");news.EmissiveStrength=1.4;news.Parent=newmesh
step(glow,12,.1);eq(glow:Measure().Lights,1);eq(glow.lights[1].Parent,newmesh)
-- Current LOD replacement may be in the local LOD folder, not server world.
local replica=I.new("Model");replica:SetAttribute("TT_ArtKey",gs[1].Template.."_LOD1");replica:SetAttribute("TT_AuthoredArt",true);replica.Parent=w
local rp=newmesh:Clone();rp.Name=gs[1].Template.."_LOD1_Crystal_1";rp.Parent=replica
active[art]=replica;step(glow,1,.01);eq(glow:Measure().Lights,0)
step(glow,12,.1);eq(glow:Measure().Lights,1);eq(glow.lights[1].Parent,rp)
ck(newmesh:FindFirstChild("TT_LocalCrystalAccent")==nil)
active[art]=art;replica:Destroy();step(glow,12,.1);eq(glow:Measure().Lights,1);eq(glow.lights[1].Parent,newmesh)
-- Traverse every actual crystal placement with overlapping visible influence
-- and inspect every owned light. No global map clone or unbounded pool.
for j=2,#gs do crystal(gs[j],true)end
local glowD=create(false,{visibleArtProvider=function(a)return active[a]end})
for _,s in ipairs(gs)do
 for angle=0,6,1 do
  cam.CFrame=CF.new(s.Position+v(22*math.cos(angle),10,22*math.sin(angle)))
  step(glow,12,.1);step(glowD,12,.1)
  ck(glow:Measure().Lights<=2 and #glow.lights<=2)
  ck(glowD:Measure().Lights<=4 and #glowD.lights<=4)
 end
end
glowD:Stop()
cam.CFrame=CF.new(v(0,4,0));step(glow,1,.01);eq(glow:Measure().Lights,0)
glow:Stop();eq(next(glow.lights),nil);eq(newmesh:FindFirstChild("TT_LocalCrystalAccent"),nil)
eq(#w:GetChildren(),1,"all local folders destroyed; actual world preserved")
-- Actual GLB Body node name and observed emissive import evidence.
-- No change to the existing crystal cap: jelly accents share the same
-- pool, are opt-in by real material and disappear immediately.
actor=v(285,-18,-184);cam.CFrame=CF.lookAt(v(285,-18,-180),v(285,-18,-285))
local noEmission=makeSource("Ambient_Jellyfish_A_LOD1",1,nil,0)
local jb=create(true);step(jb,20,.1);eq(jb:Measure().Lights,0,"zero verified emissive strength must never fake a local glow")
noEmission:Destroy();step(jb,12,.1)
local bio=makeSource("Ambient_Jellyfish_A_LOD1",1,nil,.8)
step(jb,20,.1)
ck(jb:Measure().JellyLights>0,"real verified emissive jelly body must add a subtle local accent")
ck(jb:Measure().JellyLights<=1 and #jb.lights<=2,"only nearest verified jelly, half existing mobile glow pool")
eq(jb:Measure().CrystalLights,0)
for _,light in ipairs(jb.lights)do
 if light.Parent then
  eq(light.Name,"TT_LocalJellyAccent");ck(light.Parent.Name=="Ambient_Jellyfish_A_LOD1_Body")
  ck(light.Parent:IsDescendantOf(jb.root)and not light:IsDescendantOf(bio),"owned light belongs to the local verified clone only")
  ck(light.Enabled and not light.Shadows and light.Range==7 and light.Brightness<=.25)
 end
end
reduced=true;step(jb,12,.1)
local beforeGlow=jb:Measure().GlowAssignments
step(jb,60,.1);eq(jb:Measure().GlowAssignments,beforeGlow,"settled visible reduced-motion light assignments remain idle")
for _,slot in ipairs(jb.slots)do if slot.JellyGlowAppearance then slot.JellyGlowAppearance.EmissiveStrength=0 end end
step(jb,1,.01);eq(jb:Measure().Lights,0,"withdrawn actual emissive strength immediate off")
for _,slot in ipairs(jb.slots)do if slot.JellyGlowAppearance then slot.JellyGlowAppearance.EmissiveStrength=.8 end end
step(jb,12,.1);ck(jb:Measure().Lights>0,"restored actual evidence reuses pool after bounded scan")
for _,slot in ipairs(jb.slots)do if slot.JellyGlowMesh then slot.JellyGlowMesh.LocalTransparencyModifier=1 end end
step(jb,1,.01);eq(jb:Measure().Lights,0,"hidden native body cannot shed ghost illumination")
for _,slot in ipairs(jb.slots)do if slot.JellyGlowMesh then slot.JellyGlowMesh.LocalTransparencyModifier=0 end end
step(jb,12,.1);ck(jb:Measure().Lights>0)
cam.CFrame=CF.lookAt(cam.CFrame.Position,cam.CFrame.Position+v(0,0,1))
step(jb,2,.1);eq(jb:Measure().Lights,0,"wholly offscreen local jelly cannot light the visible view")
cam.CFrame=CF.lookAt(cam.CFrame.Position,cam.CFrame.Position+v(0,0,-1))
step(jb,12,.1);ck(jb:Measure().Lights>0)
cameraAvailable=false;step(jb,1,.01);eq(jb:Measure().Lights,0);cameraAvailable=true;step(jb,12,.1)
schools=8;step(jb,1,.01);eq(jb:Measure().Visible,0);eq(jb:Measure().Lights,0,"shared ambient admission still governs accent")
schools=0;step(jb,12,.1);ck(jb:Measure().Lights>0)
bio:SetAttribute("TT_AmbientJellyfishVerified",false);step(jb,1,.01);eq(jb:Measure().Lights,0,"revoked import marker immediately disables accent")
bio:Destroy();jb:Stop();eq(next(jb.lights),nil);eq(#w:GetChildren(),1)
reduced=false
local bioDesktop=makeSource("Ambient_Jellyfish_A_LOD1",1,nil,.8)
local jd=create(false);step(jd,20,.1);ck(jd:Measure().JellyLights>0 and jd:Measure().JellyLights<=2 and #jd.lights<=4,"desktop uses at most 2 of existing 4-light pool")
for _,slot in ipairs(jd.slots)do if slot.JellyGlowAppearance then slot.JellyGlowAppearance:Destroy()end end
step(jd,20,.1);eq(jd:Measure().Lights,0,"destroyed material retires its actual light without ghost or crash")
bioDesktop:Destroy();jd:Stop();eq(next(jd.lights),nil);eq(#w:GetChildren(),1)
print("PASS actual optional ocean decoration: "..n.." assertions; "..safe.." certified reef sites, strict imported skin and verified visible crystal, fixed bounded pools/no leaks")
