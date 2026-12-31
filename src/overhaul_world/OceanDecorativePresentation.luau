--!nonstrict
-- Optional LOCAL art only. No creature records, hit targets, remotes, IDs, or
-- environment authority. Missing/unverified imported art simply stays absent.
local Config=require(script.Parent.WorldConfig)
local Frustum=require(script.Parent.VisualFrustum)
local P={};P.__index=P
local TAU=2*math.pi
local v=Vector3.new
local ROOT_NAME="ClientV12OceanDecor"
local KEY="Ambient_Jellyfish_A"
local MAX_RIGS=4 -- glTF primitive-split MeshParts may duplicate a complete skeleton
local MAX_ANGLE=.63 -- entire Bell -> A -> B analytic Euler path, radians
local VISUAL_RADIUS=7.2 -- conservative rest-sphere + maximum rotational displacement
local SITE_RADIUS=10.5 -- full visual radius plus the entire analytic drift
local sites={
 {Id="JellyReefWest",ZoneId="SaltglassReach",Position=v(205,-18,-263),Phase=.37},
 {Id="JellyReefSouth",ZoneId="SaltglassReach",Position=v(249,-22,-288),Phase=1.71},
 {Id="JellyReefMiddle",ZoneId="SaltglassReach",Position=v(304,-20,-271),Phase=2.88},
 {Id="JellyReefEast",ZoneId="SaltglassReach",Position=v(368,-18,-308),Phase=4.23},
 {Id="JellyReefNorth",ZoneId="SaltglassReach",Position=v(266,-19,-210),Phase=5.67},
 {Id="JellyReefChannel",ZoneId="SaltglassReach",Position=v(350,-19,-230),Phase=3.36},
}
P.Sites=sites
P.VisualRadius=VISUAL_RADIUS;P.SiteRadius=SITE_RADIUS
function P.Limits(mobile)
 return {Jelly=mobile and 2 or 4,Combined=mobile and 8 or 18,Bones=mobile and 72 or 144,Glow=mobile and 2 or 4,Hz=mobile and 12 or 18}
end
local function finite(n)return type(n)=="number"and n==n and math.abs(n)<math.huge end
local function vec(x)return typeof(x)=="Vector3"and finite(x.X)and finite(x.Y)and finite(x.Z)end
local function positiveSize(x)return vec(x)and x.X>0 and x.Y>0 and x.Z>0 end
local function registry()
 local rs=game:GetService("ReplicatedStorage");local tt=rs:FindFirstChild("TempestTide");local v12=tt and tt:FindFirstChild("V12");local t=v12 and v12:FindFirstChild("Templates")
 return t and t:FindFirstChild("World")
end
local function checkedSite(site)
 if not Config.IsSpawnSiteSafe(site,SITE_RADIUS)then return false end
 return Config.WaterSegment(site.Position,site.Position,SITE_RADIUS,SITE_RADIUS,"SaltglassReach","SaltglassReach")==true
end
P.SiteSafe=checkedSite
function P.Pose(site,t,reduced)
 local p=site.Phase;local f=if reduced then p else t*TAU/3+p
 local slow=if reduced then p else t*TAU/23+p
 -- Bell buoyancy pulse & slow drifting, upright marine silhouette. No
 -- physics-integrated drift that could leave the certified local envelope.
 local pos=site.Position+v(2.2*math.sin(slow),.65*math.sin(f)+.3*math.cos(slow),1.8*math.cos(slow))
 return CFrame.new(pos)*CFrame.Angles(.055*math.sin(slow),p+.16*math.sin(slow),.04*math.cos(slow)),f
end
local function skeleton(root,entries)
 -- Permit importer numeric suffixes, never arbitrary partial skeletons.
 -- Native split meshes may retain exact duplicate names or Blender suffixes.
 local function boneName(b)return (b.Name:gsub("%.%d%d%d$",""))end
 local nodes={[boneName(root)]=root};local count=1
 for _,b in ipairs(root:GetDescendants())do
  if b:IsA("Bone")then
   local key=boneName(b);if nodes[key] then return false end
   nodes[key]=b;count+=1
  end
 end
 if count~=19 or root.Parent==nil or not root.Parent:IsA("MeshPart")or not nodes.Bell or not nodes.Oral or nodes.Bell.Parent~=root or nodes.Oral.Parent~=root then return false end
 local function add(b,kind,i)
  local base=b.Transform
  if typeof(base)~="CFrame"or not vec(base.Position)or base.Position.Magnitude>.05 then return false end
  entries[#entries+1]={Bone=b,Base=base,Kind=kind,Index=i};return true
 end
 if not add(nodes.Bell,"Bell",0)or not add(nodes.Oral,"Oral",0)then return false end
 for i=1,8 do
  local a=nodes[string.format("Tentacle_%02d_A",i)]
  local b=nodes[string.format("Tentacle_%02d_B",i)]
  if not a or not b or a.Parent~=nodes.Bell or b.Parent~=a or not add(a,"A",i-1)or not add(b,"B",i-1)then return false end
 end
 return true
end
-- The only adapter is model bounding/pivot operations in Lune, whose native
-- Model methods are unavailable. Actual Instance class and bone hierarchy
-- checks, transforms, security flags, and light parenting run unchanged.
function P.Bind(model,ops)
 local box,size;if ops then box,size=ops.Bounds(model)else box,size=model:GetBoundingBox()end
 local pivot=if ops then ops.GetPivot(model)else model:GetPivot()
 if typeof(box)~="CFrame"or typeof(pivot)~="CFrame"or not positiveSize(size)then return nil end
 -- Authored GLB rest dimensions (both variants 2.60~2.66 x 2.96 x 2.61~2.65).
 -- Do not resize an unknown skin or accept a giant/misaligned import.
 if math.abs(size.X-2.64)>.30 or math.abs(size.Y-2.962)>.30 or math.abs(size.Z-2.63)>.30 or size.Magnitude*.5>2.65 then return nil end
 local entries,roots={},{};local meshes,total=0,0
 for _,b in ipairs(model:GetDescendants())do
  if b:IsA("BasePart")then if not b:IsA("MeshPart")then return nil end;meshes+=1
  elseif b:IsA("Bone")then
   total+=1
   if b.Name:gsub("%.%d%d%d$","")=="BodyRoot"then roots[#roots+1]=b end
   -- Independently derive the actual rest joint position (no virtual bone).
   local cf=b.CFrame*b.Transform;local parent=b.Parent;local depth=0
   while parent and parent:IsA("Bone")do cf=parent.CFrame*parent.Transform*cf;parent=parent.Parent;depth+=1;if depth>4 then return nil end end
   if not parent or not parent:IsA("MeshPart")or not vec(cf.Position)or ((parent.CFrame*cf).Position-box.Position).Magnitude>3.3 then return nil end
  elseif b:IsA("Script")or b:IsA("LocalScript")or b:IsA("ModuleScript")or b:IsA("Humanoid")or b:IsA("AnimationController")or b:IsA("ProximityPrompt")or b:IsA("ClickDetector")or b:IsA("Sound")or b:IsA("Light")or b:IsA("ParticleEmitter")then
   -- This asset is an inert skin, not an arbitrary local executable model.
   return nil
  end
 end
 if meshes<1 or meshes>MAX_RIGS or #roots<1 or #roots>MAX_RIGS or total~=#roots*19 then return nil end
 for _,root in ipairs(roots)do if not skeleton(root,entries)then return nil end end
 -- Max weighted vertex displacement <= .63*(2.65+3.3), plus 2.65
 -- rest radius <7.2. No Transform scaling or translation is introduced.
 assert(2.65+MAX_ANGLE*(2.65+3.3)<VISUAL_RADIUS)
 return {Entries=entries,Relative=pivot:ToObjectSpace(box)}
end
local function animate(rig,f,reduced)
 for _,e in ipairs(rig.Entries)do
  local kind=e.Kind;local i=e.Index;local x,y,z=0,0,0
  if not reduced then
   if kind=="Bell"then x=.02*math.sin(f);z=.012*math.cos(f)
   elseif kind=="Oral"then x=.08*math.sin(f);y=.06*math.sin(f+.5);z=.05*math.cos(f)
   else
    local k=kind=="A"and 0 or 1;local amp=k==0 and .12 or .19
    x=amp*math.sin(f-i*.47-k*.8);y=.04*math.sin(f+i*.34);z=amp*.65*math.cos(f-i*.43-k*.6)
   end
  end
  e.Bone.Transform=e.Base*CFrame.Angles(x,y,z)
 end
end
local function visibleMesh(mesh)
 if not mesh or not mesh.Parent or not mesh:IsA("MeshPart")then return false end
 local ok,visible=pcall(function()return mesh.Transparency<.95 and mesh.LocalTransparencyModifier<.95 end)
 return ok and visible
end
local function verifiedGlow(mesh,key,appearance)
 if not visibleMesh(mesh)or mesh.Name~=key.."_Crystal_1"or mesh:GetAttribute("TT_DeepCrystalGlowVerified")~=true then return false end
 local s=appearance or mesh:FindFirstChildOfClass("SurfaceAppearance")
 if not s or s.Parent~=mesh then return false end
 -- EmissiveMaskContent is import/PluginSecurity; never read or write it
 -- here. The marker records actual import verification, and the ordinary
 -- readable strength must still be positive. No fake texture assignment.
 local ok,strength=pcall(function()return s.EmissiveStrength end)
 return ok and finite(strength)and strength>0,s
end
-- The two existing actual GLB variants use the exact Body node, whose
-- four authored marine materials carry emissive factors. Native import
-- is independent: an absent/non-emissive SurfaceAppearance never gets a
-- synthetic light. Split-triangle importer suffixes are permitted only
-- on this exact named body, not arbitrary décor. The verified jelly
-- source and existing rig validator remain the admission gate.
local function verifiedJellyGlow(mesh,key,appearance)
 if not visibleMesh(mesh)or mesh.Name:gsub("%.%d%d%d$","")~=key.."_Body" then return false end
 local s=appearance or mesh:FindFirstChildOfClass("SurfaceAppearance")
 if not s or s.Parent~=mesh then return false end
 local ok,strength=pcall(function()return s.EmissiveStrength end)
 return ok and finite(strength)and strength>0,s
end
function P.new(opts)
 opts=opts or {}
 local mobile=opts.mobile==true
 local safe={};for _,s in ipairs(sites)do if checkedSite(s)then safe[#safe+1]=s end end
 local glowSites={};for _,s in ipairs(Config.HabitatSites)do if s.ZoneId=="DeepGrotto"and (s.Template=="Habitat_GrottoGlow_A"or s.Template=="Habitat_GrottoGarden_A")then glowSites[#glowSites+1]=s end end
 return setmetatable({limits=P.Limits(mobile),mobile=mobile,sites=safe,glowSites=glowSites,
  templatesProvider=opts.templatesProvider or registry,cameraProvider=opts.cameraProvider or function()return workspace.CurrentCamera end,
  worldProvider=opts.worldProvider or function()return workspace:FindFirstChild(Config.WorldModelName)end,
  actorPositionProvider=opts.actorPositionProvider or function()return nil end,schoolCount=opts.schoolCount or function()return 0 end,
  visibleArtProvider=opts.visibleArtProvider or function()return nil end,reducedMotion=opts.reducedMotion or function()return false end,
  now=opts.now or function()return workspace:GetServerTimeNow()end,vrProvider=opts.vrProvider or function()return game:GetService("VRService").VREnabled end,
  modelOps=opts.modelOps,slots={},lights={},lightKinds={},glowCandidates={},scan=.8,tick=0,clock=0,retryAt=0,stats={Visible=0,Bones=0,Lights=0,PoseWrites=0,BoneWrites=0,Clones=0,Scans=0,JellyLights=0,CrystalLights=0,GlowAssignments=0}},P)
end
function P:_root()
 local ok,parent=pcall(function()return self.root and self.root.Parent end)
 if not ok or not parent then
  self.root=Instance.new("Folder");self.root.Name=ROOT_NAME;self.root.Parent=workspace
 end
 return self.root
end
local function hide(slot)
 pcall(function()if slot.Model.Parent then slot.Model.Parent=nil end end)
 slot.Site=nil;slot.LastCenter=nil;slot.LastReduced=nil;slot.Force=true
end
function P:_clearSlots()
 for _,slot in ipairs(self.slots)do pcall(function()slot.Model:Destroy()end)end
 self.slots={};self.stats.Visible=0;self.stats.Bones=0
end
function P:_clone(source,key)
 local model=Instance.new("Model");model.Name=key.."_Local"
 local ok,rig=pcall(function()
  local imported=source:Clone();if not imported then return nil end
  imported.Parent=model
  for _,p in ipairs(model:GetDescendants())do
   if p:IsA("BasePart")then p.Anchored=true;p.CanCollide=false;p.CanTouch=false;p.CanQuery=false;p.CastShadow=false end
  end
  return P.Bind(model,self.modelOps)
 end)
 if not ok or not rig then model:Destroy();return nil end
 model:SetAttribute("TT_BackgroundOnly",true)
 self.stats.Clones+=1
 -- Resolve at most one genuine emissive body per validated local clone;
 -- no descendant scan in the update loop and no light on the template.
 local anchor,appearance
 for _,p in ipairs(model:GetDescendants())do
  local verified,app=verifiedJellyGlow(p,key)
  if verified and (not anchor or p.Name<anchor.Name)then anchor=p;appearance=app end
 end
 return {Model=model,Rig=rig,Force=true,JellyGlowMesh=anchor,JellyGlowAppearance=appearance}
end
function P:_source()
 local reg=self.templatesProvider()
 if not reg then return nil end
 local function verified(key)
  local source=reg:FindFirstChild(key)
  if source and (source:IsA("Model")or source:IsA("MeshPart"))and source.Archivable and source:GetAttribute("TT_AmbientJellyfishVerified")==true then return source,key end
  return nil
 end
 local source,key=verified(KEY.."_LOD1")
 if source then return source,key end
 if not self.mobile then return verified(KEY)end
 return nil
end
local function eligible(site,cp,actor,mobile,existing)
 local d=(site.Position-cp).Magnitude
 -- More than a capture radius away; no fake capture/contact cues. Small
 -- hysteresis only at far camera cutoff, never the near actor guard.
 return d<=((mobile and 115 or 155)+(existing and 6 or 0)) and d>=18 and (site.Position-actor).Magnitude>=42+SITE_RADIUS
end
function P:_room()
 local n=self.schoolCount()
 -- Unknown budget is fail-closed, not an invitation to add more art.
 if not finite(n)or n<0 then return 0 end
 return math.max(0,math.min(self.limits.Jelly,self.limits.Combined-math.ceil(n)))
end
function P:_scanJelly(cp,actor,room,world)
 local source,key=self:_source()
 if source~=self.source then self:_clearSlots();self.source=source;self.sourceKey=key;self.retryAt=0 end
 if not source then return end
 if not cp or not actor or not world or room<=0 then for _,s in ipairs(self.slots)do hide(s)end;return end
 local a,b=Config.RegionAt(cp),Config.RegionAt(actor)
 if not a or not b or a.WaterType~="Saltwater"or b.WaterType~="Saltwater"then for _,s in ipairs(self.slots)do hide(s)end;return end
 local desired,existing={},{ }
 for _,s in ipairs(self.slots)do if s.Site then existing[s.Site]=true end end
 for _,site in ipairs(self.sites)do
  if eligible(site,cp,actor,self.mobile,existing[site])then desired[#desired+1]={Site=site,D=(site.Position-cp).Magnitude-(existing[site]and 5 or 0)}end
 end
 table.sort(desired,function(x,y)return if x.D==y.D then x.Site.Id<y.Site.Id else x.D<y.D end)
 local cap=math.min(room,#desired,key==KEY and 2 or self.limits.Jelly)
 local claimed,keep={},{}
 for i=1,cap do keep[desired[i].Site]=true end
 local bones=0
 for _,s in ipairs(self.slots)do
  if s.Site and keep[s.Site]and not claimed[s.Site]and bones+#s.Rig.Entries<=self.limits.Bones then bones+=#s.Rig.Entries;claimed[s.Site]=true else hide(s)end
 end
 for i=1,cap do
  local site=desired[i].Site
  if not claimed[site]then
   local slot
   for _,s in ipairs(self.slots)do if not s.Site then slot=s;break end end
   if not slot and #self.slots<cap and self.clock>=self.retryAt then
    slot=self:_clone(source,key)
    if slot then self.slots[#self.slots+1]=slot else self.retryAt=self.clock+2 end
   end
   if slot and bones+#slot.Rig.Entries<=self.limits.Bones then slot.Site=site;slot.Force=true;bones+=#slot.Rig.Entries end
  end
 end
end
function P:_setLight(i,mesh,kind)
 local light=self.lights[i]
 if not mesh then
  if light then pcall(function()if light.Parent then light.Enabled=false;light.Parent=nil end end)end
  return
 end
 kind=kind or "Crystal"
 local function attach()
  local changed=light.Parent~=mesh or self.lightKinds[i]~=kind
  if changed then
   if light.Enabled then light.Enabled=false end
   -- Reuse exactly the same global glow pool. Gentle, non-shadowing
   -- jelly accent rather than a second light or a neon halo.
   if self.lightKinds[i]~=kind then
    local jelly=kind=="Jelly"
    light.Name=if jelly then "TT_LocalJellyAccent"else "TT_LocalCrystalAccent"
    light.Color=if jelly then Color3.fromRGB(103,218,207)else Color3.fromRGB(42,151,255)
    light.Range=if jelly then 7 else 12
    light.Brightness=if jelly then .24 else .65
    light.Shadows=false
    self.lightKinds[i]=kind
   end
   if light.Parent~=mesh then light.Parent=mesh end
   self.stats.GlowAssignments+=1
  end
  if not light.Enabled then light.Enabled=true end
 end
 -- A streamed/destroyed source also destroys its client child. Reuse the
 -- owned light whenever possible; replace only if that instance is dead.
 if light and pcall(attach)then return end
 if light then pcall(function()light:Destroy()end)end
 light=Instance.new("PointLight");light.Enabled=false
 self.lights[i]=light;self.lightKinds[i]=nil
 if not pcall(attach)then light:Destroy();self.lights[i]=nil;self.lightKinds[i]=nil end
end
function P:_scanGlow(cp,world)
 local candidates={}
 local retained={}
 for _,item in pairs(self.glowCandidates)do if item.Kind=="Jelly"then retained[item.Slot]=true end end
 local jellyProfile=false
 local region=cp and Config.RegionAt(cp)
 local zone=region and Config.ZoneFootprintAt(cp)
 -- Deep habitat only, below water; actual art may not yet be imported.
 if world and zone and zone.Id=="DeepGrotto"and cp.Y<0 then
  local habitats=world:FindFirstChild("Habitats");local deep=habitats and habitats:FindFirstChild("DeepGrotto")
  if deep then for _,site in ipairs(self.glowSites)do
   if (site.Position-cp).Magnitude<=(self.mobile and 43 or 60)then
    local prop=deep:FindFirstChild(site.Id)
    local source=prop and prop:FindFirstChild("Visual")
    local art=source and self.visibleArtProvider(source)
    local key=art and art:GetAttribute("TT_ArtKey")
    if art and art.Parent and art:GetAttribute("TT_AuthoredArt")==true and (key==site.Template or key==site.Template.."_LOD1")then
     -- Only 10 known placed crystal gardens; no workspace scan or guessed
     -- floating blue lights. Exact named mesh is a genuine imported anchor.
     local mesh=art:FindFirstChild(key.."_Crystal_1",true)
     local ok,appearance=verifiedGlow(mesh,key)
     if ok then candidates[#candidates+1]={Kind="Crystal",Mesh=mesh,Key=key,Appearance=appearance,Art=art,Source=source,World=world,Distance=(mesh.Position-cp).Magnitude,Tie=site.Id}end
    end
   end
  end end
 elseif world and region and region.WaterType=="Saltwater"and cp.Y<0 then
  jellyProfile=true
  for _,slot in ipairs(self.slots)do
   local mesh=slot.JellyGlowMesh
   local d=slot.LastCenter and (slot.LastCenter-cp).Magnitude
   local safe,ok,app=pcall(function()
    if slot.Site and not slot.Asleep and slot.Model.Parent==self.root and d and d<=(self.mobile and 105 or 135)and mesh and mesh:IsDescendantOf(slot.Model)then
     return verifiedJellyGlow(mesh,self.sourceKey,slot.JellyGlowAppearance)
    end
    return false
   end)
   if safe and ok then candidates[#candidates+1]={Kind="Jelly",Mesh=mesh,Key=self.sourceKey,Appearance=app,Slot=slot,World=world,Distance=d-(retained[slot]and 5 or 0),Tie=slot.Site.Id}end
  end
 end
 table.sort(candidates,function(x,y)return if x.Distance==y.Distance then x.Tie<y.Tie else x.Distance<y.Distance end)
 self.glowCandidates={}
 -- Existing emissive material/bloom remains visible on every verified
 -- jelly. Only the nearest one/two bodies receive actual local lights,
 -- half the already-existing total cap, not a separate budget.
 local limit=if jellyProfile then (self.mobile and 1 or 2)else self.limits.Glow
 for i=1,self.limits.Glow do
  local item=i<=limit and candidates[i]or nil
  if item then self.glowCandidates[i]=item end
  self:_setLight(i,item and item.Mesh,item and item.Kind)
 end
end
local function readParent(x)return x and x.Parent end
local function verifiedSource(x)return x and x.Parent and x:GetAttribute("TT_AmbientJellyfishVerified")==true end
function P:Update(dt)
 dt=if finite(dt)then math.clamp(dt,0,.3)else 0
 self.clock+=dt;self.scan+=dt;self.tick+=dt
 local cam=self.cameraProvider()
 local cp=cam and cam.CFrame.Position;local actor=self.actorPositionProvider()
 if not vec(cp)then cp=nil end;if not vec(actor)then actor=nil end
 local room=self:_room()
 local world=self.worldProvider()
 local worldOK,worldParent=pcall(readParent,world)
 if not worldOK or not worldParent then world=nil end
 if world~=self.worldRef then
  self:_clearSlots();self.worldRef=world;self.scan=.8
  if self.root then pcall(function()self.root:Destroy()end);self.root=nil end
 end
 local scanDue=self.scan>=.8
 if scanDue then
  self.scan=0;self.stats.Scans+=1
  self:_scanJelly(cp,actor,room,world)
 end
 local due=self.tick>=1/self.limits.Hz;if due then self.tick=0 end
 local reduced=self.reducedMotion()==true;local visible,bones=0,0
 local view,now;local captured=false
 -- Immediate safety hides even between the 0.8s discovery/placement scans.
 local cameraRegion=if world and cp and #self.slots>0 then Config.RegionAt(cp)else nil
 local actorRegion=if actor and #self.slots>0 then Config.RegionAt(actor)else nil
 local validWater=cameraRegion and actorRegion and cameraRegion.WaterType=="Saltwater"and actorRegion.WaterType=="Saltwater"
 local sourceOK,sourceValid=pcall(verifiedSource,if #self.slots>0 then self.source else nil)
 sourceValid=sourceOK and sourceValid
 local failed={}
 for _,s in ipairs(self.slots)do if s.Site then
  if not sourceValid or not validWater or visible>=room or not eligible(s.Site,cp,actor,self.mobile,true)or bones+#s.Rig.Entries>self.limits.Bones then hide(s)
  else
   now=now or self.now();if not finite(now)then now=0 end
   local pose,f=P.Pose(s.Site,now,reduced)
   if not captured then local ok,vr=pcall(self.vrProvider);view=Frustum.Capture(cam,if ok then vr else nil);captured=true end
   local alive,parent=pcall(function()return s.Model.Parent end)
   local sleeping=alive and parent and not s.Force and s.LastReduced==reduced and Frustum.CanSleep(view,pose.Position,VISUAL_RADIUS,s.LastCenter,VISUAL_RADIUS)
   local change=s.Force or not alive or s.LastReduced~=reduced or not parent or (not reduced and (due or s.Asleep))
   if not sleeping and change then
    local ok=pcall(function()
     for _,e in ipairs(s.Rig.Entries)do if not e.Bone:IsDescendantOf(s.Model)then error("Lost authored bone")end end
     animate(s.Rig,f,reduced)
     if self.modelOps then self.modelOps.Pivot(s.Model,pose*s.Rig.Relative:Inverse())else s.Model:PivotTo(pose*s.Rig.Relative:Inverse())end
     if not s.Model.Parent then s.Model.Parent=self:_root()end
    end)
    if ok then
     s.LastCenter=pose.Position;s.LastReduced=reduced;s.Force=false
     self.stats.PoseWrites+=1;self.stats.BoneWrites+=#s.Rig.Entries
    else hide(s);failed[s]=true;self.retryAt=self.clock+2 end
   end
   s.Asleep=sleeping
   if s.Site then visible+=1;bones+=#s.Rig.Entries end
  end
 end end
 for i=#self.slots,1,-1 do if failed[self.slots[i]]then pcall(function()self.slots[i].Model:Destroy()end);table.remove(self.slots,i)end end
 self.stats.Visible=visible;self.stats.Bones=bones
 -- Scan accents only after a genuine clone has completed this update's
 -- pose and admission. Immediate visibility validation still runs on
 -- the tiny owned pool between discovery scans.
 if scanDue then self:_scanGlow(cp,world)end
 local lights,jellyLights,crystalLights=0,0,0
 local glowWater=world and cp and next(self.glowCandidates)and(cameraRegion or Config.RegionAt(cp))
 local glowZone;local zoneChecked=false
 for i=1,self.limits.Glow do
  local item=self.glowCandidates[i]
  local ok,valid=pcall(function()
   if not(item and glowWater and cp.Y<0 and item.World==world and self.lights[i]and self.lights[i].Parent==item.Mesh)then return false end
   if item.Kind=="Jelly" then
    local slot=item.Slot
    return sourceValid and validWater and glowWater.WaterType=="Saltwater"and slot.Site and not slot.Asleep and slot.Model.Parent==self.root
     and slot.LastCenter and (slot.LastCenter-cp).Magnitude<=(self.mobile and 111 or 141)
     and item.Mesh:IsDescendantOf(slot.Model)and verifiedJellyGlow(item.Mesh,item.Key,item.Appearance)
   end
   if not zoneChecked then glowZone=Config.ZoneFootprintAt(cp);zoneChecked=true end
   return glowZone and glowZone.Id=="DeepGrotto"and item.Art.Parent and self.visibleArtProvider(item.Source)==item.Art
    and (item.Mesh.Position-cp).Magnitude<=(self.mobile and 49 or 66)and verifiedGlow(item.Mesh,item.Key,item.Appearance)
  end)
  if ok and valid then
   lights+=1
   if item.Kind=="Jelly"then jellyLights+=1 else crystalLights+=1 end
  else self:_setLight(i,nil);self.glowCandidates[i]=nil end
 end
 self.stats.Lights=lights;self.stats.JellyLights=jellyLights;self.stats.CrystalLights=crystalLights

end
function P:Measure()return table.clone(self.stats)end
function P:Start()
 if self.connection then return end
 self.connection=game:GetService("RunService").Heartbeat:Connect(function(dt)self:Update(dt)end)
end
function P:Stop()
 if self.connection then self.connection:Disconnect();self.connection=nil end
 self:_clearSlots();self.source=nil;self.sourceKey=nil;self.worldRef=nil;self.glowCandidates={}
 for _,light in pairs(self.lights)do pcall(function()light:Destroy()end)end
 self.lights={};self.lightKinds={};self.stats.Lights=0;self.stats.JellyLights=0;self.stats.CrystalLights=0
 if self.root then pcall(function()self.root:Destroy()end);self.root=nil end
 self.scan=.8;self.tick=0;self.retryAt=0
end
return P
