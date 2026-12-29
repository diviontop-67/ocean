--!nonstrict
-- Offline Lune fixture using actual Roblox Instance Sound/Folder objects.
-- Playback edges are injected because Lune is not a Roblox audio client.
local fs=require("@lune/fs");local luau=require("@lune/luau");local r=require("@lune/roblox")
local Music=luau.load(fs.readFile("src/overhaul_world/WorldMusic.luau"),{environment={}})()
local registry=r.Instance.new("Folder")
local root=r.Instance.new("SoundService")
local now=1800000000;local volume=nil;local authorized=false;local menu=false
local loaded=true;local healthy=true;local connectionCount=0;local disconnections=0;local probes=0
local plays=0;local pauses=0;local resumes=0;local stops=0;local n=0
local function check(x,m)n+=1;assert(x,m or ("check "..n))end
local function eq(a,b,m)check(a==b,m or (tostring(a).." ~= "..tostring(b)))end
local function options()
 return {registry=function()probes+=1;return registry end,root=function()return root end,
  now=function()return now end,authorized=function()return authorized end,menuInactive=function()return menu end,volume=function()return volume end,
  makeSound=function()return r.Instance.new("Sound")end,
  heartbeat=function(fn)connectionCount+=1;return {Disconnect=function()disconnections+=1 end}end,
  playSound=function(s)plays+=1 end,pauseSound=function(s)pauses+=1 end,resumeSound=function(s)resumes+=1 end,stopSound=function(s)stops+=1 end,
  isLoaded=function(s)return loaded end,isPlaying=function(s)return healthy end}
end
local function make(id,verified)
 local s=r.Instance.new("Sound");s.Name="Music_ExplorationLoop";s.SoundId=id;s:SetAttribute("TT_VerifiedCue",verified);s.Parent=registry;return s
end
local a=Music.new(options());a:Start();a:Start();eq(connectionCount,1);eq(plays,0);eq(probes,0)
local function tick(dt)now+=dt;a:Update(dt)end
local function run(seconds)for _=1,math.floor(seconds*10+.5)do tick(.1)end end
local function childCount()return #root:GetChildren()end
local function noMusic()eq(plays,0);eq(a.Sound,nil);eq(childCount(),0)end
-- Missing registry, no authorized session, title active: never Play.
authorized=true;run(2);noMusic();eq(probes,0)
menu=true;run(2);noMusic();eq(probes,1)
run(1.5);noMusic();eq(probes,1)
-- Strict fixture-only positive asset strings; no such ID is written to source,
-- registry manifests or any production code.
local missing=make("",true);run(4);noMusic();missing:Destroy()
local unverified=make("rbxassetid://123456789",false);run(4);noMusic();unverified:Destroy()
local bad=make("fixture://not-approved",true);run(4);noMusic();bad:Destroy()
local valid=make("rbxassetid://123456789",true)
local duplicate=make("rbxassetid://123456789",true);run(4);noMusic();duplicate:Destroy()
menu=false;run(10);noMusic();menu=true;run(4)
eq(plays,1);eq(childCount(),1);local original=a.Sound;check(original~=valid);check(original.Looped);eq(original.PlaybackSpeed,1);eq(original.SoundGroup,nil);eq(original.Volume,0)
-- Even with a verified source, missing saved slider never audibly defaults.
run(2);eq(original.Volume,0);eq(plays,1)
volume=.7;run(4);check(original.Volume>.250 and original.Volume<.253);eq(plays,1)
volume=0;tick(.1);eq(original.Volume,0);eq(a.Sound,original);eq(plays,1);eq(pauses,0)
volume=1;run(4);check(original.Volume>.359 and original.Volume<=.36);eq(childCount(),1);eq(plays,1)
volume=0/0;tick(.1);eq(original.Volume,0);volume=.5;run(2);check(original.Volume>.17 and original.Volume<.18)
-- Title temporarily returns: immediate silent pause, no repeated pause or
-- restart, no new loop. Resume exactly same Sound.
menu=false;tick(.1);eq(pauses,1);eq(original.Volume,0);run(6);eq(pauses,1);eq(plays,1);eq(resumes,0)
menu=true;tick(.1);eq(resumes,1);eq(plays,1);eq(a.Sound,original);run(2);check(original.Volume>.17)
-- Current template replacement must stay one owner. Revocation stops and
-- missing template remains silent until a newly verified source arrives.
valid:SetAttribute("TT_VerifiedCue",false);run(4.1);eq(a.Sound,nil);eq(childCount(),0);eq(plays,1)
valid:Destroy();valid=make("rbxassetid://987654321",true);run(4.1);eq(plays,2);check(a.Sound~=original);eq(childCount(),1)
local b=a.Sound;authorized=false;tick(.1);eq(a.Sound,nil);eq(childCount(),0);run(3);eq(plays,2)
authorized=true;menu=false;tick(.1);eq(plays,2);menu=true;tick(.1);eq(plays,3);eq(childCount(),1);check(a.Sound~=b)
-- Failure grace and retry bounded. An unloaded source creates at most one
-- clone per attempt, never silently swaps to some other music.
loaded=false;healthy=false;run(18.2);eq(childCount(),0);eq(plays,3);run(17);eq(plays,3);loaded=true;healthy=true;run(1.1);eq(plays,4);eq(childCount(),1)
-- Duplicate module owner stops old singleton, not double-play.
local second=Music.new(options());second:Start();eq(a.Sound,nil);eq(a.Running,false);eq(disconnections,1);eq(connectionCount,2);eq(childCount(),1);eq(plays,5)
a:Update(.1);eq(plays,5);second:Stop();second:Stop();eq(disconnections,2);eq(childCount(),0)
valid:Destroy();registry:Destroy();root:Destroy()
print("Actual WorldMusic independent lifecycle: "..n.." assertions; "..plays.." deliberately bounded fixture Play edges; no real audio IDs or native playback")
-- Execute actual central client's tiny constructor block (not a duplicated
-- policy), using native-shaped player/world objects and accepted settings.
local clientSource=fs.readFile("src/submarine/SubmarineClient.client.luau")
local i=assert(clientSource:find("local music=ownVisual(WorldMusic.new({",1,true))
local j=assert(clientSource:find("local eventVisual=",i,true))
local ownAt=assert(clientSource:find("local function ownVisual(",1,true))
local ownEnd=assert(clientSource:find("\n",ownAt,true))
local cleanupAt=assert(clientSource:find("local cleaned=false\ncleanup=function()",1,true))
local cleanupEnd=assert(clientSource:find("\nif UIS.TouchEnabled then previousOrientation=",cleanupAt,true))
local startAt=assert(clientSource:find("for _,visual in ipairs(visuals)do if not live()then cleanup();return end;visual:Start()end",j,true))
local startEnd=assert(clientSource:find("\n",startAt,true))
-- Execute the source-owned registration, actual constructor, guarded Start
-- and complete idempotent cleanup, not simply a string assertion that the
-- old table-based registration happens to exist.
local constructor="local visuals={}\n"..clientSource:sub(cleanupAt,cleanupEnd-1).."\n"..clientSource:sub(ownAt,ownEnd-1)
 .."\n"..clientSource:sub(i,j-1).."\nlocal function startVisuals()\n"..clientSource:sub(startAt,startEnd-1)
 .."\nend\nreturn music,visuals,startVisuals,cleanup"
local ws=r.Instance.new("Workspace");local players=r.Instance.new("Players");local p=r.Instance.new("Player");p.Parent=players
local settings={MusicVolume=.25,SfxVolume=0,AmbienceVolume=0}
ws:SetAttribute("TT_GameplayExperience","SubmarineV12");ws:SetAttribute("TT_SubmarineRuntimeReady",true)
ws:SetAttribute("TT_V12WorldSessionId","world-session");p:SetAttribute("TT_V12OwnerKey",71);p:SetAttribute("VoyageMode","Game")
local function bind(profile,qa,available)
 local actualOpts;local connected,disconnected=0,0
 local pg=r.Instance.new("Folder");pg:SetAttribute("TT_SubmarineClientReady",true)
 local owner,visuals,start,cleanup=luau.load(constructor,{environment={
  WorldMusic={new=function(opts)
   actualOpts=opts
   -- Native playback is still explicitly absent in this fixture. Use the
   -- actual music module with a missing registry and counted heartbeat.
   opts.registry=function()return nil end
   opts.now=function()return now end
   opts.heartbeat=function()connected+=1;return {Disconnect=function()disconnected+=1 end}end
   return Music.new(opts)
  end},
  profile=profile,settings=settings,Workspace=ws,Players=players,player=p,sid="world-session",qa=qa,
  connections={},pg=pg,live=function()return available~=false end,
 }})()
 local function counts()return connected,disconnected end
 return actualOpts,owner,visuals,start,cleanup,counts,pg
end
local pre=bind(nil,false);check(not pre.authorized());eq(pre.volume(),nil)
local bound=bind({},false);check(bound.authorized());eq(bound.volume(),.25);check(bound.menuInactive())
settings.SfxVolume=1;settings.AmbienceVolume=1;eq(bound.volume(),.25);settings.MusicVolume=0;eq(bound.volume(),0)
for _,key in ipairs({"MenuAudioActive","StormMenuActive"})do ws:SetAttribute(key,true);check(not bound.menuInactive());ws:SetAttribute(key,false);check(bound.menuInactive())end
ws:SetAttribute("TT_V12WorldSessionId","other");check(not bound.authorized());ws:SetAttribute("TT_V12WorldSessionId","world-session")
p:SetAttribute("VoyageMode","Lobby");check(not bound.authorized());check(bind({},true).authorized());p:SetAttribute("VoyageMode","Game")
local _,owned,owners,startOwned,stopOwned,countOwned,ownedGui=bind({},false)
eq(#owners,1);eq(owners[1],owned)
startOwned();startOwned();check(owned.Running);local joined,left=countOwned();eq(joined,1);eq(left,0)
stopOwned();stopOwned();check(not owned.Running);eq(owned.Sound,nil);eq(ownedGui:GetAttribute("TT_SubmarineClientReady"),nil)
joined,left=countOwned();eq(joined,1);eq(left,1);ownedGui:Destroy()
local _,waiting,waitingOwners,startWaiting,stopWaiting,countWaiting,waitingGui=bind({},false,false)
eq(#waitingOwners,1);eq(waitingOwners[1],waiting)
startWaiting();check(not waiting.Running);joined,left=countWaiting();eq(joined,0);eq(left,0)
eq(waitingGui:GetAttribute("TT_SubmarineClientReady"),nil);stopWaiting();joined,left=countWaiting();eq(joined,0);eq(left,0);waitingGui:Destroy()
-- Execute the real title UI-failure branch in isolation, including the
-- native Workspace flags, before any handoff event is allowed to fire.
local menuSource=fs.readFile("src/menu/MenuExperience.client.luau")
i=assert(menuSource:find("local function fireVoyage()",1,true))
j=assert(menuSource:find("\n\tif audio ~= nil then",i,true)) -- next non-indented branch
local releaseStart=assert(menuSource:find("local function releaseTitleObservers()",1,true))
local releaseEnd=assert(menuSource:find("\nscript.Destroying:Connect(releaseTitleObservers)",releaseStart,true))
-- Include the actual title lifecycle helper, not a no-op stub, so the
-- isolated handoff fixture retains the real cleanup ordering.
local early=menuSource:sub(releaseStart,releaseEnd-1).."\n"..menuSource:sub(i,j-1).."\nend\nreturn fireVoyage"
local handoff=r.Instance.new("Folder");local releases=0;local fires=0;local disconnectedTitles=0
local cloud=r.Instance.new("Clouds");cloud.Enabled=false;cloud.Parent=handoff
local titleConnections={{Disconnect=function()disconnectedTitles+=1 end}}
local titleClouds={[cloud]=true}
ws:SetAttribute("StormMenuActive",true);ws:SetAttribute("MenuAudioActive",true)
local actualEarly=luau.load(early,{environment={
 Workspace=ws,handoffFolder=handoff,voyaging=false,menu=nil,sceneController=nil,
 titleConnections=titleConnections,titleClouds=titleClouds,
 audio={destroy=function()releases+=1;ws:SetAttribute("MenuAudioActive",false)end},
 setStage=function()end,stopStormVfx=function()end,destroyStormVfx=function()end,
 voyageEvent={Fire=function()
  check(ws:GetAttribute("MenuAudioActive")==false);check(ws:GetAttribute("StormMenuActive")==false)
  eq(disconnectedTitles,1);check(cloud.Enabled);eq(next(titleConnections),nil);eq(next(titleClouds),nil)
  fires+=1
 end},
}})()
actualEarly();eq(releases,1);eq(fires,1);eq(handoff:GetAttribute("VoyageStarted"),true);actualEarly();eq(releases,1);eq(fires,1);eq(disconnectedTitles,1);check(cloud.Enabled)
handoff:Destroy();p:Destroy();players:Destroy();ws:Destroy()
print("Actual client binding/title fallback + independent lifecycle total: "..n.." checks passed")
