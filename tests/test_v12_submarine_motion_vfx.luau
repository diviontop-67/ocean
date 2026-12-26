--!nonstrict
-- Actual native-shaped WorldAmbience motion code, exact authored bubble
-- marker rigs and source-only texture import gates. No Studio image upload.
local fs=require("@lune/fs");local luau=require("@lune/luau");local r=require("@lune/roblox")
local serde=require("@lune/serde");local process=require("@lune/process")
CFrame,Vector3,Color3,Instance,Enum=r.CFrame,r.Vector3,r.Color3,r.Instance,r.Enum
local Rig=require("../src/submarine/SubmarineVisualRig")
local n=0;local function check(x,m)n+=1;assert(x,m or ("check "..n))end
local function eq(a,b,m)check(a==b,m or (tostring(a).." ~= "..tostring(b)))end
local v=r.Vector3.new;local cf=r.CFrame.new;local root=r.Instance.new("Workspace");root.Name="Workspace"
local light=r.Instance.new("Lighting");light.FogColor=r.Color3.fromRGB(101,151,171);light.FogStart=0;light.FogEnd=170
local rs=r.Instance.new("Folder")
local services={Lighting=light,ReplicatedStorage=rs}
local files={};local cache={}
for _,f in ipairs(fs.readDir("src/overhaul_world"))do if f:match("%.luau$")then local key=f:gsub("%.luau$","");files[key]=key end end
local function load(name)
 if cache[name]then return cache[name]end
 local env={script={Parent=files},require=load,game={GetService=function(_,key)return services[key]end},workspace=root,
  Instance=r.Instance,Enum=r.Enum,Color3=r.Color3,Vector3=r.Vector3,Vector2=r.Vector2,CFrame=r.CFrame,UDim2=r.UDim2,UDim=r.UDim,
  NumberSequence=r.NumberSequence,NumberSequenceKeypoint=r.NumberSequenceKeypoint,ColorSequence=r.ColorSequence}
 cache[name]=luau.load(fs.readFile("src/overhaul_world/"..name..".luau"),{environment=env})();return cache[name]
end
local A=load("WorldAmbience")
local folder=r.Instance.new("Folder");folder.Name="V12Submarines";folder.Parent=root
local registry=r.Instance.new("Folder")
local function verified(name)
 local t=r.Instance.new("Texture");t.Name=name;t.Texture="fixture://"..name;t:SetAttribute("TT_VerifiedVFX",true);t.Parent=registry;return t
end
local bubble=verified("FX_SubBubble_Rim");local ripple=verified("FX_SubWake_Ripple")
local function vehicle(name,frame,p)
 local rig=Rig.Get(frame);local m=r.Instance.new("Model");m.Name=name;m.Parent=folder
 m:SetAttribute("TT_V12RigReady",true);m:SetAttribute("TT_V12VehicleId",name);m:SetAttribute("TT_V12Generation",1);m:SetAttribute("TT_V12FrameId",frame);m:SetAttribute("TT_V12Phase","Flight");m:SetAttribute("TT_V12Hull",100)
 local rp=r.Instance.new("Part");rp.Name="SubRoot";rp.Anchored=true;rp.CFrame=cf(p);rp.Size=v(6.5,6,12);rp.Parent=m;m.PrimaryPart=rp
 local exits={}
 for key,node in pairs(rig.Nodes)do
  if key:match("_BubbleExit$")or key:match("^Searchlight_[LR]$")then
   local a=r.Instance.new("Attachment");a.Name=key;a.CFrame=node.IdleRoot;a.Parent=rp
   if key:match("_BubbleExit$")then exits[#exits+1]=a end
  end
 end
 local h=r.Instance.new("Attachment");h.Name="HullStatus";h.CFrame=rig.Nodes.HullStatus.IdleRoot;h.Parent=rp
 check(#exits>0,"exact actual authored motion exit");return m,rp,exits
end
local function pack(v0)return {v0.X,v0.Y,v0.Z}end
local diagnostics={}
for _,mobile in ipairs({true,false})do
 local own,rp,exits=vehicle("Own"..tostring(mobile),"GUPPY-01",v(245,-13,112))
 local remote,rr,rexits=vehicle("Observer"..tostring(mobile),"MANTA-02",v(257,-13,112))
 local state={VehicleId=own.Name,Generation=1,Phase="Flight",Hull=100,DriveActivity=.8,DriveSurge=.8,Velocity=v(0,0,-15),Position=rp.CFrame.Position,SearchLightBright=false}
 local now=1.8e9;local reduced=false;local camera=rp.CFrame.Position+v(9,5,9)
 local amb=A.new({mobile=mobile,reducedMotion=function()return reduced end,now=function()return now end,
  vehicleProvider=function()return state,rp end,vfxTemplates=function()return registry end,cameraProvider=function()return {CFrame=cf(camera)}end})
 amb:_init()
 eq(#amb.trails,mobile and 12 or 26);eq(#amb.surfaceWakes,mobile and 4 or 8)
 local function tick(dt,moveOwn,moveOther,fresh)
  now+=dt
  if fresh~=false then state=table.clone(state)end
  if moveOwn then rp.CFrame=rp.CFrame+state.Velocity*dt end
  if moveOther then rr.CFrame=rr.CFrame+v(0,0,-12)*dt end
  state.Position=rp.CFrame.Position;camera=rp.CFrame.Position+v(9,5,9)
  amb:_thrusters(dt,now,camera);amb:_burstStep(dt)
 end
 local function count(pool,predicate)
  local c=0;for _,e in ipairs(pool)do if e.Life>0 and (not predicate or predicate(e))then c+=1 end end;return c
 end
 local function snap(label)
  if mobile then return end
  local out={Frame="GUPPY-01",Label=label,Root={rp.CFrame:GetComponents()},Bubbles={},Bursts={},Surface={}}
  for _,e in ipairs(amb.trails)do if e.Life>0 and not e.Remote then out.Bubbles[#out.Bubbles+1]={Position=pack(rp.CFrame:PointToObjectSpace(e.Position)),Size=e.Part.Size.X,Opacity=if e.Image then 1-e.Image.ImageTransparency else 1-e.Part.Transparency,Crash=e.Crash}end end
  for _,e in ipairs(amb.bursts)do if e.Life>0 then out.Bursts[#out.Bursts+1]={Position=pack(rp.CFrame:PointToObjectSpace(e.Position)),Size=pack(e.Part.Size),Velocity=pack(rp.CFrame:VectorToObjectSpace(e.Velocity)),Kind=e.Kind,Opacity=if e.Image and e.Billboard.Enabled then 1-e.Image.ImageTransparency else 1-e.Part.Transparency}end end
  for _,e in ipairs(amb.surfaceWakes)do if e.Life>0 then out.Surface[#out.Surface+1]={Position=pack(rp.CFrame:PointToObjectSpace(e.Position)),Size=pack(e.Part.Size)}end end
  diagnostics[#diagnostics+1]=out
 end
 for _=1,16 do tick(.075,true,true,true)end
 local localLimit=mobile and 8 or 18;local remoteLimit=mobile and 4 or 8
 check(count(amb.trails,function(e)return not e.Remote end)>0 and count(amb.trails,function(e)return not e.Remote end)<=localLimit,"real accepted forward source active, local pool cap")
 check(count(amb.trails,function(e)return e.Remote end)>0 and count(amb.trails,function(e)return e.Remote end)<=remoteLimit,"actual replicated displacement, separate nearest observer budget")
 local found=false
 for _,e in ipairs(amb.trails)do if e.Life>0 and not e.Remote then
  check(e.SourceRoot==rp and rp.CFrame:PointToObjectSpace(e.Position).Z>exits[1].CFrame.Position.Z,"actual aft authored exit outside hull")
  check(e.Billboard and e.Billboard.Enabled and e.Image.Image=="fixture://FX_SubBubble_Rim","verified texture actually used by pooled visual")
  found=true
 end end;check(found)
 snap("Accepted forward motion")
 local cursor=amb.trailCursor
 -- Positive command upon no real forward speed cannot fabricate a trail.
 state.Velocity=v(0,0,0);for _=1,10 do tick(.10,false,false,true)end;eq(amb.trailCursor,cursor,"no stationary thrust trail")
 state.Velocity=v(0,0,8);state.DriveSurge=-1;for _=1,8 do tick(.10,false,false,true)end;eq(amb.trailCursor,cursor,"no reverse aft exhaust")
 state.Velocity=v(0,0,-15);state.DriveSurge=.8;state.Phase="Docked";for _=1,5 do tick(.10,false,false,true)end;eq(amb.trailCursor,cursor,"no dock exhaust")
 -- Stale accepted state may initially finish visible particles, then must
 -- not keep emitting after bounded freshness.
 state.Phase="Flight";tick(.10,false,false,true)
 for _=1,8 do tick(.10,false,false,false)end
 cursor=amb.trailCursor;for _=1,8 do tick(.10,false,false,false)end;eq(amb.trailCursor,cursor,"no indefinite stale accepted input")
 -- Observer teleport and dock invalidate pending remote wakes.
 remote:SetAttribute("TT_V12Phase","Docked");rr.CFrame=rr.CFrame+v(0,0,-100);local rc=amb.remoteTrailCursor
 for _=1,8 do tick(.10,false,false,true)end;eq(amb.remoteTrailCursor,rc,"observer docking/teleport no fake wake")
 for _=1,11 do tick(.10,false,false,true)end
 check(count(amb.trails,function(e)return e.Remote end)==0,"observer trails expire")
 -- Exact texture revocation falls back to geometry, no unverified ID.
 bubble:SetAttribute("TT_VerifiedVFX",false);for _=1,17 do tick(.10,false,false,true)end
 found=false;for _,e in ipairs(amb.trails)do if e.Life>0 and not e.Remote then check(not e.Billboard or not e.Billboard.Enabled,"revoked billboard not visible");found=true end end;check(found)
 bubble:SetAttribute("TT_VerifiedVFX",true)
 -- Source marker at actual near-surface waterline; bubble pops at shared
 -- exact waterline and yields strictly bounded thin ripple, never flies in air.
 rp.CFrame=cf(245,-.26,112);camera=rp.CFrame.Position+v(5,4,5)
 amb:_syncMotionTextures(now+1.5)
 check(amb:_spawnMotionBubble(rp,exits,.8,.8,false,false))
 local e=amb.trails[amb.trailCursor];e.Velocity=v(0,2,0)
 amb:_motionStep(.15,camera,now);amb:_motionStep(.15,camera,now+.15)
 check(e.Life==0 and count(amb.surfaceWakes)>0,"waterline-only bubble pop")
 for _,w in ipairs(amb.surfaceWakes)do if w.Life>0 then check(math.abs(w.Position.Y-.025)<.001 and w.Texture and w.Texture.Texture=="fixture://FX_SubWake_Ripple","actual verified shallow ripple")end end
 snap("Surface bubble pop")
 -- Fresh crash follows same real root and source marker while sinking.
 rp.CFrame=cf(245,-13,112);state.Phase="Crash";state.Hull=0;state.CrashEndsAt=now+2.4;state.Velocity=v(0,-5.5,0);camera=rp.CFrame.Position+v(8,5,8)
 check(amb:CrashBurst(rp.CFrame.Position,"authorized:crash:1"));check(not amb:CrashBurst(rp.CFrame.Position,"authorized:crash:1"))
 eq(count(amb.bursts,function(e)return e.Kind=="CrashSpark"end),mobile and 2 or 4,"small bounded sparks")
 check(count(amb.bursts,function(e)return e.Kind=="CrashBubble"end)>0,"crash bubble cluster")
 for _,e in ipairs(amb.bursts)do if e.Life>0 then
  local p=rp.CFrame:PointToObjectSpace(e.Position)
  if e.Kind=="CrashSpark"then check((p-rp.HullStatus.CFrame.Position).Magnitude<.5,"spark at real exterior status marker, not interior origin")
  elseif e.Kind=="CrashBubble"then check(p.Z>=exits[1].CFrame.Position.Z-.4,"crash bubbles start at actual aft vent")end
 end end
 for _=1,4 do tick(.075,true,false,true)end;snap("Accepted sinking crash")
 check(count(amb.trails,function(e)return e.Crash and not e.Remote end)>0,"actual sinking root plume")
 reduced=true
 for _=1,16 do tick(.10,true,false,true)end
 state.CrashEndsAt=now+2.4
 check(amb:CrashBurst(rp.CFrame.Position,"authorized:crash:2"));eq(count(amb.bursts,function(e)return e.Kind=="CrashSpark"end),0,"reduced motion no crash sparks")
 amb:_clearMotionEffects();eq(count(amb.trails),0);eq(count(amb.bursts),0);eq(count(amb.surfaceWakes),0)
 amb:Stop();eq(#amb.trails,0);eq(#amb.surfaceWakes,0);eq(amb.root,nil)
 own:Destroy();remote:Destroy()
end
-- Every real authored frame has a paired forward work-light rig. Verify
-- exterior lens offset, true accepted mode, geometry/depth/identity guards,
-- shadow and nearest observer budgets with exact manifest marker transforms.
local lampOffsets={["GUPPY-01"]=.40,["MANTA-02"]=.25,["TORTOISE-03"]=.25,["KRAKEN-04"]=.43}
local headlightDiagnostics={}
for _,mobile in ipairs({true,false})do for _,frame in ipairs({"GUPPY-01","MANTA-02","TORTOISE-03","KRAKEN-04"})do
 local own,rp=vehicle("LampOwn"..frame,frame,v(245,-15,112))
 rp.CFrame=rp.CFrame*r.CFrame.Angles(math.rad(-7),math.rad(31),math.rad(5))
 local close,cr=vehicle("LampClose"..frame,"GUPPY-01",v(248,-15,116))
 local far,fr=vehicle("LampFar"..frame,"MANTA-02",v(266,-15,118))
 close:SetAttribute("TT_V12SearchLightBright",true);far:SetAttribute("TT_V12SearchLightBright",false)
 local state={VehicleId=own.Name,Generation=1,Phase="Flight",SearchLightBright=true,Velocity=v(0,0,0),Position=rp.CFrame.Position}
 local now=1.8e9+17;local camera=rp.CFrame.Position+v(1,3,5);local cameraPresent=true;local reduced=false
 local amb=A.new({mobile=mobile,reducedMotion=function()return reduced end,now=function()return now end,
  vehicleProvider=function()return state,rp end,vfxTemplates=function()return registry end,cameraProvider=function()if cameraPresent then return {CFrame=cf(camera)}end end})
 amb:_init()
 local function tick(dt,fresh)
  now+=dt;if fresh~=false then state=table.clone(state)end;amb:_thrusters(dt,now,camera)
 end
 local function enabled(map)
  local count=0;for _,l in pairs(map or {})do if l.Enabled then count+=1 end end;return count
 end
 tick(.05,true)
 eq(enabled(amb.searchlightByAttachment),2,"every exact frame has two functional owner lights even at rest")
 local proof={Frame=frame,Mobile=mobile,Lamps={}}
 for a,l in pairs(amb.searchlightByAttachment)do
  eq(a.Parent,rp);check(a.Name=="Searchlight_L"or a.Name=="Searchlight_R")
  eq(l.Face,r.Enum.NormalId.Front);eq(l.Shadows,not mobile);eq(l.Parent.Parent,a)
  eq(l.Parent.Name,"ClientV12LampEmission");check(math.abs(l.Parent.CFrame.Position.Z+lampOffsets[frame])<1e-5)
  local w=rp.CFrame*a.CFrame*l.Parent.CFrame
  check(w.LookVector:Dot(rp.CFrame.LookVector)>.99999,"correct light faces forward through yaw, pitch and roll")
  check((w.Position-rp.CFrame.Position):Dot(rp.CFrame.LookVector)>3.5,"emission at actual front housing lens")
  check(l.Angle==58 and l.Range==(mobile and 52 or 64)and l.Brightness>=2.6 and l.Brightness<=3.01)
  proof.Lamps[#proof.Lamps+1]={Marker=a.Name,RootPosition=pack((a.CFrame*l.Parent.CFrame).Position),Look=pack(a.CFrame.LookVector),Angle=l.Angle,Range=l.Range,Brightness=l.Brightness,Shadows=l.Shadows}
 end
 headlightDiagnostics[#headlightDiagnostics+1]=proof
 if mobile then eq(amb.observerLamp,nil,"mobile never creates observer dynamic lights")
 else
  eq(amb.observerLamp.Root,cr,"nearest valid observer only");eq(enabled(amb.observerLamp.Lights),2)
  for _,l in pairs(amb.observerLamp.Lights)do check(not l.Shadows and l.Range==42 and l.Brightness<=1.5,"observer lights are weaker, no dynamic shadows")end
 end
 state.SearchLightBright=false;tick(.08,true)
 for _,l in pairs(amb.searchlightByAttachment)do check(l.Enabled and math.abs(l.Brightness-.40)<1e-5 and l.Range==(mobile and 22 or 26),"accepted dim mode short navigation beam")end
 reduced=true;state.SearchLightBright=true;tick(.08,true);eq(enabled(amb.searchlightByAttachment),2,"steady functional lights persist ReducedMotion")
 state.Generation=2;tick(.08,true);eq(enabled(amb.searchlightByAttachment),0,"stale accepted generation never lights another vehicle")
 state.Generation=1;tick(.08,true);eq(enabled(amb.searchlightByAttachment),2)
 tick(.7,false);eq(enabled(amb.searchlightByAttachment),0,"stale owner state disables emission")
 tick(.05,true);eq(enabled(amb.searchlightByAttachment),2)
 state.Phase="Docked";tick(.05,true);eq(enabled(amb.searchlightByAttachment),0)
 state.Phase="Crash";tick(.05,true);eq(enabled(amb.searchlightByAttachment),0)
 state.Phase="Flight";tick(.05,true);eq(enabled(amb.searchlightByAttachment),2)
 local pose=rp.CFrame;rp.CFrame=cf(v(245,.4,112));tick(.05,true);eq(enabled(amb.searchlightByAttachment),0,"no headlight out of water")
 rp.CFrame=cf(v(1000000,-15,112));tick(.05,true);eq(enabled(amb.searchlightByAttachment),0,"outside authored region")
 rp.CFrame=pose;tick(.05,true);eq(enabled(amb.searchlightByAttachment),2)
 local original=rp:FindFirstChild("Searchlight_L");local oldLight=amb.searchlightByAttachment[original]
 original:Destroy()
 tick(.05,true);eq(enabled(amb.searchlightByAttachment),1,"streamed-out marker immediately disabled")
 local repl=r.Instance.new("Attachment");repl.Name="Searchlight_L";repl.CFrame=Rig.Get(frame).Nodes.Searchlight_L.IdleRoot;repl.Parent=rp
 tick(1.15,true);eq(enabled(amb.searchlightByAttachment),2,"late actual marker rebound")
 check(amb.searchlightByAttachment[repl]~=oldLight)
 own:SetAttribute("TT_V12RigReady",false);tick(.05,true);eq(enabled(amb.searchlightByAttachment),0,"withdrawn approved rig disables")
 own:SetAttribute("TT_V12RigReady",true);tick(.05,true);eq(enabled(amb.searchlightByAttachment),2)
 if not mobile then
  close:SetAttribute("TT_V12SearchLightBright",false);tick(.05,true)
  for _,l in pairs(amb.observerLamp.Lights)do check(l.Enabled and math.abs(l.Brightness-.27)<1e-5 and l.Range==18)end
  close:SetAttribute("TT_V12SearchLightBright",nil);tick(.05,true);eq(amb.observerLamp,nil,"missing public mode never guessed")
  tick(.23,true);eq(amb.observerLamp.Root,fr,"next actual nearby observer possible only on bounded reconciliation")
  fr.CFrame=cf(v(300,-15,112));tick(.05,true);eq(amb.observerLamp,nil,"observer exits support range immediately")
 end
 cameraPresent=false;amb.running=true;amb:Update(.05);eq(enabled(amb.searchlightByAttachment),0,"camera loss disables own lights");eq(amb.observerLamp,nil)
 amb:Stop();eq(#amb.searchlights,0);eq(amb.observerLamp,nil);eq(repl:FindFirstChild("ClientV12LampEmission"),nil)
 own:Destroy();close:Destroy();far:Destroy()
end end
local bootstrap=fs.readFile("src/submarine/SubmarineBootstrap.server.luau")
check(bootstrap:find('model:SetAttribute("TT_V12SearchLightBright",state.SearchLightBright==true)',1,true),"replicates existing accepted visible mode only")
if process.env.TT_MOTION_VFX_DIAGNOSTIC then
 -- Optional real 24-Hz trace for the offline diagnostic video. Every
 -- displayed sprite/ripple/streak comes from the exact runtime pool.
 local own,rp,exits=vehicle("VideoOwn","GUPPY-01",v(245,-13,132))
 local now=1.8e9+40;local camera=rp.CFrame.Position+v(9,5,9)
 local state={VehicleId=own.Name,Generation=1,Phase="Flight",Hull=100,DriveActivity=.9,DriveSurge=.9,Velocity=v(0,0,-15),Position=rp.CFrame.Position}
 local amb=A.new({mobile=false,now=function()return now end,reducedMotion=function()return false end,
  vehicleProvider=function()return state,rp end,vfxTemplates=function()return registry end,cameraProvider=function()return {CFrame=cf(camera)}end})
 amb:_init()
 local frames={}
 local function record(kind,time,statusBind)
  local d={Kind=kind,Time=time,Root={rp.CFrame:GetComponents()},Bubbles={},Bursts={},Surface={},Contours={}}
  for i,e in ipairs(amb.trails)do if e.Life>0 and not e.Remote then d.Bubbles[#d.Bubbles+1]={Index=i,Position=pack(rp.CFrame:PointToObjectSpace(e.Position)),Size=e.Part.Size.X,Opacity=if e.Image and e.Billboard.Enabled then 1-e.Image.ImageTransparency else 1-e.Part.Transparency,Crash=e.Crash}end end
  for i,e in ipairs(amb.bursts)do if e.Life>0 then d.Bursts[#d.Bursts+1]={Index=i,Position=pack(rp.CFrame:PointToObjectSpace(e.Position)),Size=pack(e.Part.Size),Velocity=pack(rp.CFrame:VectorToObjectSpace(e.Velocity)),Kind=e.Kind,Opacity=if e.Image and e.Billboard.Enabled then 1-e.Image.ImageTransparency else 1-e.Part.Transparency}end end
  for i,e in ipairs(amb.surfaceWakes)do if e.Life>0 then d.Surface[#d.Surface+1]={Index=i,Position=pack(rp.CFrame:PointToObjectSpace(e.Position)),Size=pack(e.Part.Size),Opacity=if e.Texture then 1-e.Texture.Transparency else 1-e.Part.Transparency}end end
  if statusBind then
   for _,pool in ipairs({statusBind.ShieldRing or {},statusBind.HullStreaks or {},statusBind.AbilityRing or {}})do for _,p in ipairs(pool)do
    if p.Transparency<.98 then local c=rp.CFrame:ToObjectSpace(p.CFrame)
     d.Contours[#d.Contours+1]={Position=pack(c.Position),Direction=pack(c.LookVector),Size=pack(p.Size),Color={p.Color.R,p.Color.G,p.Color.B},Opacity=1-p.Transparency}
    end
   end end
  end
  frames[#frames+1]=d
 end
 local function step(kind,i)
  local dt=1/24;now+=dt;state=table.clone(state);rp.CFrame=rp.CFrame+state.Velocity*dt;state.Position=rp.CFrame.Position;camera=state.Position+v(9,5,9)
  amb:_thrusters(dt,now,camera);amb:_burstStep(dt);record(kind,i*dt,nil)
 end
 for i=1,55 do step("Propulsion",i)end
 -- Actual fresh crash state and bounded descent.
 state.Phase="Crash";state.Hull=0;state.CrashEndsAt=now+2.4;state.Velocity=v(0,-5.5,0);amb:CrashBurst(rp.CFrame.Position,"VideoOwn:crash:1")
 for i=1,43 do step("Crash",i)end
 amb:_clearMotionEffects()
 -- Near-surface wake originates at the same exact aft marker and uses
 -- actual damped buoyant integration, then the authored waterline pop.
 rp.CFrame=cf(245,-.19,132);camera=rp.CFrame.Position+v(9,5,9)
 state.Phase="Flight";state.Hull=100;state.Velocity=v(0,0,0);state.DriveSurge=0
 amb:_spawnMotionBubble(rp,exits,.85,0,false,false)
 for i=1,32 do
  now+=1/24;amb:_motionStep(1/24,camera,now);record("Surface",i/24,nil)
 end
 amb:_clearMotionEffects();rp.CFrame=cf(245,-13,132);camera=rp.CFrame.Position+v(9,5,9)
 -- Actual native status marker contour data on same provisional GUPPY art.
 local Status=require("../src/submarine/SubmarineStatusPresentation");local d=Rig.Get("GUPPY-01")
 for _,name in ipairs({"HullStatus","CaptureMount"})do if not rp:FindFirstChild(name)then local a=r.Instance.new("Attachment");a.Name=name;a.CFrame=d.Nodes[name].IdleRoot;a.Parent=rp end end
 own:SetAttribute("TT_V12Phase","Capture");own:SetAttribute("TT_V12Hull",100);own:SetAttribute("TT_V12HullMax",100);own:SetAttribute("TT_V12Shield",50);own:SetAttribute("TT_V12ShieldMax",50)
 local status=Status.new(root,function()return false end,{cameraPosition=function()return camera end})
 status:Update(now,.21)
 for i=1,58 do
  now+=1/24
  if i==7 then own:SetAttribute("TT_V12Shield",25)
  elseif i==24 then own:SetAttribute("TT_V12Hull",65)
  elseif i==41 then own:SetAttribute("TT_V12ActiveAbility","SteadyGrip");own:SetAttribute("TT_V12AbilityEndsAt",now+3)end
  status:Update(now,1/24);record("Status",i/24,status.Models[own])
 end
 status:Destroy();amb:Stop();own:Destroy()
 fs.writeFile(process.env.TT_MOTION_VFX_DIAGNOSTIC,serde.encode("json",{Snapshots=diagnostics,FrameTrace=frames,FPS=24,Headlights=headlightDiagnostics},true))
end
folder:Destroy();registry:Destroy();light:Destroy();root:Destroy();rs:Destroy()
print("Actual authored-exit submarine motion VFX: "..n.." checks; mobile/desktop local+observer cap, invalid/docked/reverse/stale/teleport gates, verified texture revocation, surface pop, crash and reduced-motion cleanup")
