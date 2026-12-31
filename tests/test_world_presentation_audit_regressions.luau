--!nonstrict
-- Source-only world presentation fault injection; no gameplay, asset uploads,
-- or real native renderer timing. Native-shaped instances with clone counters.
local fs=require("@lune/fs");local luau=require("@lune/luau");local r=require("@lune/roblox")
local n=0;local function ck(v,m)n+=1;assert(v,m or tostring(n))end
local function eq(a,b)ck(a==b,tostring(a).." ~= "..tostring(b))end
local root=r.Instance.new("Folder");local world=r.Instance.new("Model");world.Parent=root
local registry=r.Instance.new("Folder");registry.Parent=root
local requested="AquariumRoom_StarterHall";local src=r.Instance.new("Model");src.Name=requested.."_LOD1";src.Parent=registry
local clock,clones=0,0;local allow=true
local builder={ArtStatistics={[requested]={Triangles=200},[requested.."_LOD1"]={Triangles=60}}}
function builder.CloneVisualTemplate(reg,key,parent)
 clones+=1;if not allow then return nil end
 local m=r.Instance.new("Model");m.Parent=parent;return m
end
local config={WorldModelName="world",GroundY=0,RegionAt=function()return {WaterType="Freshwater"}end}
local tagSet={}
local tags={GetTagged=function()return {}end,HasTag=function(_,art)return tagSet[art]==true end}
local libs={WorldBuilder=builder,WorldConfig=config,VisualFrustum={}}
local names={};for _,fn in ipairs(fs.readDir("src/overhaul_world"))do if fn:match("%.luau$")then names[fn:gsub("%.luau$","")]=fn:gsub("%.luau$","")end end
local function load(k)
 if libs[k]then return libs[k]end
 local f=luau.load(fs.readFile("src/overhaul_world/"..k..".luau"),{environment={script={Parent=names},require=function(name)return load(name)end,game={GetService=function(_,service)if service=="CollectionService"then return tags end;return nil end},workspace=root,Instance=r.Instance,Vector3=r.Vector3,CFrame=r.CFrame,Color3=r.Color3,Enum=r.Enum}})
 libs[k]=f();return libs[k]
end
local LOD=load("WorldVisualLOD");local cam={CFrame=r.CFrame.new()}
local lod=LOD.new({mobile=true,worldProvider=function()return world end,registryProvider=function()return registry end,cameraProvider=function()return cam end})
lod.running=true;lod.worldRef=world;lod.tagScan=-100
local entries={}
for i=1,30 do
 local art=r.Instance.new("Model");art.Name="TestArt"..i;art.Parent=world;local m=r.Instance.new("Part");m.LocalTransparencyModifier=0;m.Parent=art
 local origin=r.CFrame.new(300+i,0,0)
 art:SetAttribute("TT_AuthoredArt",true);art:SetAttribute("TT_ArtKey",requested);art:SetAttribute("TT_AssetOrigin",origin);art:SetAttribute("TT_AssetScale",1);tagSet[art]=true
 local e={Art=art,Key=requested,Origin=origin,Scale=1,Parts={m},Saved={},State="Detailed"}
 lod.entries[art]=e;entries[#entries+1]=e
end
local prior=0
for i=1,70 do lod:Update(.3);ck(clones-prior<=3,"mobile visual clone batch exceeded cap");prior=clones end
eq(clones,30);for _,e in ipairs(entries)do eq(e.State,"LOD1")end
-- Always restore original detailed art immediately when the optional clone fails.
local e=entries[1];lod:_set(e,"Detailed",registry)
allow=false;local original=clones;lod.clock=200;lod:_set(e,"LOD1",registry);eq(clones,original+1);eq(e.State,"Detailed")
for i=1,8 do lod.clock=200+i*.3;lod:_set(e,"LOD1",registry)end;eq(clones,original+1)
lod.clock=203.1;lod:_set(e,"LOD1",registry);eq(clones,original+2)
lod.clock=206.2;lod:_set(e,"LOD1",registry);eq(clones,original+2)
src:Destroy();src=r.Instance.new("Model");src.Name=requested.."_LOD1";src.Parent=registry
allow=true;lod:_set(e,"LOD1",registry);eq(clones,original+3);eq(e.State,"LOD1")
lod:Stop()
-- Desktop uses its separate six-job Heartbeat cap; complete all thirty
-- actual template replacements without changing the source distance pass.
local desktop=LOD.new({mobile=false,worldProvider=function()return world end,registryProvider=function()return registry end,cameraProvider=function()return cam end})
desktop.running=true;desktop.worldRef=world;desktop.tagScan=-100
for _,entry in ipairs(entries)do desktop:_register(entry.Art)end
prior=clones;local desktopStart=clones
for i=1,15 do desktop:Update(1/60);ck(clones-prior<=6,"desktop clone batch exceeded cap");prior=clones end
eq(clones-desktopStart,30);eq(desktop:Measure().LOD1,30);desktop:Stop()
-- Source replacement, exact tag/metadata retirement, and moving camera
-- while deferred work exists must retain the native-looking original.
local currentWorld,currentRegistry=world,registry
local queued=LOD.new({mobile=true,worldProvider=function()return currentWorld end,registryProvider=function()return currentRegistry end,cameraProvider=function()return cam end})
queued.running=true;queued.worldRef=world;queued.tagScan=-100;cam.CFrame=r.CFrame.new()
for i=1,18 do
 local art=r.Instance.new("Model");art.Name="QueuedArt"..i;art.Parent=world;local part=r.Instance.new("Part");part.LocalTransparencyModifier=0;part.Parent=art
 local origin=r.CFrame.new(300+i*24,0,0)
 art:SetAttribute("TT_AuthoredArt",true);art:SetAttribute("TT_ArtKey",requested);art:SetAttribute("TT_AssetOrigin",origin);art:SetAttribute("TT_AssetScale",1);tagSet[art]=true
 queued:_register(art)
end
local initial=clones;queued:Update(1/60);eq(clones-initial,3);ck(#queued.pendingClones>=6)
local nearEntry=queued.pendingClones[queued.cloneHead].Entry
local keyChanged=queued.pendingClones[queued.cloneHead+1].Entry
local tagRemoved=queued.pendingClones[queued.cloneHead+2].Entry
local retired=queued.pendingClones[queued.cloneHead+3].Entry
queued:_remove(retired.Art)
cam.CFrame=r.CFrame.new(nearEntry.Origin.Position);keyChanged.Art:SetAttribute("TT_ArtKey","UnrelatedArt");tagSet[tagRemoved.Art]=nil
initial=clones;queued:Update(1/60);eq(clones,initial)
for _,entry in ipairs({nearEntry,keyChanged,tagRemoved,retired})do eq(entry.State,"Detailed");eq(entry.Parts[1].LocalTransparencyModifier,0);eq(entry.Clone,nil)end
-- Replacing the template while work for the old registry child is queued
-- must not clone it or hide the originals awaiting a fresh policy.
src:Destroy();src=r.Instance.new("Model");src.Name=requested.."_LOD1";src.Parent=registry
cam.CFrame=r.CFrame.new();initial=clones;local stale=queued.pendingClones[queued.cloneHead+1].Entry
queued:Update(1/60);eq(clones,initial);eq(stale.State,"Detailed");eq(stale.Clone,nil);eq(stale.Parts[1].LocalTransparencyModifier,0)
local otherRegistry=r.Instance.new("Folder");otherRegistry.Parent=root
currentRegistry=otherRegistry;queued:Update(1/60);eq(clones,initial);eq(#queued.pendingClones,0)
currentRegistry=registry;queued.last=.65;queued:Update(1/60);ck(#queued.pendingClones>0);initial=clones
local otherWorld=r.Instance.new("Model");otherWorld.Parent=root;currentWorld=otherWorld;queued:Update(1/60)
eq(clones,initial);eq(#queued.pendingClones,0);queued:Stop();otherWorld:Destroy();otherRegistry:Destroy()
print("PASS deferred camera, tag/metadata, registry child and world invalidation",n)
-- Non-Archivable or nil clones must not throw or accumulate unreachable models.
local Ambient=load("AmbientSchoolPresentation");local V=r.Vector3
local fakeModel={IsA=function(_,k)return k=="Model"end,Clone=function()clones+=1;return nil end}
local fakeFolder={FindFirstChild=function()return fakeModel end}
local sim={getCenter=function()return V.new(201,-11,104)end,update=function()end,getFishTransform=function()return r.CFrame.new()end,offAt={},offAmp={}}
local ambient=Ambient.new({mobile=true,templatesProvider=function()return fakeFolder end,schoolModule={new=function()return sim end},now=function()return clock end})
local cp=V.new(201,-11,194)
local before=clones;ambient:_scan(cp);ck(clones>before,"failed template attempted once");local failed=clones
for i=1,6 do clock=i*.2;ambient:_scan(cp)end;eq(clones,failed)
clock=1.6;ambient:_scan(cp);ck(clones>failed)
ambient:Stop();eq(next(ambient.retry),nil)
local partial=Ambient.new({templatesProvider=function()return fakeFolder end,schoolModule={new=function()return {}end},now=function()return clock end})
before=clones;partial:_scan(cp);eq(clones,before);partial:Stop()
print("PASS bounded world clone scheduling, replacement/backoff, ambient fault admission and cleanup "..n.." checks")
-- Capacity-rejected decorative splash must not poison identity.
local Surface=load("WorldSurfacePresentation")
local spl=setmetatable({seen={},splashes={{}},mobile=true,cameraProvider=function()return cam end,now=function()return 17 end,_art=function()return {}end},Surface)
ck(not spl:Splash(V.new(0,0,0),1,"actual-splash"));eq(spl.seen["actual-splash"],nil)
spl.splashes={};ck(spl:Splash(V.new(0,0,0),1,"actual-splash"));ck(spl.seen["actual-splash"]);ck(not spl:Splash(V.new(0,0,0),1,"actual-splash"))
-- Invalid numeric sample must clear old pose; rejected reduced motion request
-- does not cancel an earlier accepted effect.
local Motion=load("HarborMotion");local pose={Old=42};ck(not Motion.sample("idle",math.huge,pose,false));eq(next(pose),nil)
local fx=Motion.effects(1);local target={};local restored,applied=0,0
local function apply()applied+=1;return true end
local function restore()restored+=1 end
ck(fx.play(target,"lift",0,apply,restore,false));ck(not fx.play(target,"lift",0,apply,restore,true));eq(restored,0);fx.tick(.1);eq(applied,1);fx.clear();eq(restored,1)
print("PASS world presentation audit including cosmetic retry and motion regressions "..n.." checks")
-- Reopening the same local exhibit presentation session does not lose its
-- legitimate first arrival accent to an earlier, stopped presentation.
local Exhibit=load("AquariumExhibitPresentation")
local stopped=setmetatable({arrivalStamp="Plot01/1/specimen",entries={},seenPlots={},publicRosterCache={},privateCache={}},Exhibit)
stopped:Stop();eq(stopped.arrivalStamp,nil)
print("PASS same-session display restart regression "..n.." checks")
