-- Executes the actual menu handoff and actual preload/queue cancellation
-- using a bounded fake scheduler and engine-shaped dependency adapters.
local fs=require("@lune/fs");local luau=require("@lune/luau")
local checks=0;local function ck(v,m)checks+=1;assert(v,m)end
local loader=fs.readFile("src/menu/MenuBootLoader.luau")
local source=loader:sub(assert(loader:find("local function titlePreloadCancelled",1,true)),assert(loader:find("local function fadeOutFallback",1,true))-1)
local now=0;local mode=nil;local queue={}
local function spawn(fn)queue[#queue+1]={thread=coroutine.create(fn),at=now}end
local function wait(d)return coroutine.yield(d or .02)end
local function tick(duration)
	local untilAt=now+duration
	while true do
		local i0=nil
		for i,row in ipairs(queue)do if row.at<=untilAt and (not i0 or row.at<queue[i0].at)then i0=i end end
		if not i0 then break end
		local row=table.remove(queue,i0);now=row.at
		local ok,d=coroutine.resume(row.thread);ck(ok,tostring(d))
		if coroutine.status(row.thread)~="dead"then queue[#queue+1]={thread=row.thread,at=now+(d or .02)}end
	end
	now=untilAt
end
local provider={RequestQueueSize=40,Calls=0,Delay=10}
function provider:PreloadAsync(chunk,callback)
	self.Calls+=1
	ck(#chunk<=24,"actual preload chunks bounded")
	wait(self.Delay)
	for _,item in ipairs(chunk)do callback(item,"Success")end
end
local telemetry=0
local funcs=luau.load(source.."\nreturn {Preload=preloadBatch,Settle=waitQueueSettle}",{environment={
 MenuBootLoader={detectArrivalMode=function()return mode end,PreloadChunkSize=24,QueueStableFrames=2,QueueSettleTimeout=20},
 ContentProvider=provider,Enum={AssetFetchStatus={Success="Success"}},task={spawn=spawn,wait=wait},os={clock=function()return now end},
 setTelemetry=function()telemetry+=1 end,setProgress=function()end,enterArrivalMode=function(ctrl,v)ctrl._arrivalMode=v end,
}})()
local items={};for i=1,60 do items[i]="item"..i end
local function ctrl()return {_stats={total=0,processed=0,succeeded=0,failed=0}}end
local c=ctrl();local done,timeout=nil,nil
spawn(function()done,timeout=funcs.Preload(c,items,90,"scene-content")end)
tick(.1);ck(provider.Calls==1 and done==nil,"title provider is blocked")
mode="Game";tick(.1);ck(done==false and timeout==false and c._arrivalMode=="Game"and c._abandonedTitlePreload,"immediate game switch, not timeout")
local before=telemetry;tick(15);ck(c._stats.processed==0 and telemetry==before and provider.Calls==1,"late title result cannot mutate game gate")
mode=nil;c=ctrl();local settled=nil
spawn(function()settled=funcs.Settle(c,20,true)end)
tick(.1);mode="Game";tick(.1);ck(settled==false and c._abandonedTitlePreload,"title queue settle interrupted")
c=ctrl();c._arrivalMode="Game";provider.Delay=.01;done=nil
spawn(function()done,timeout=funcs.Preload(c,items,2,"game-content")end)
tick(.2);ck(done==true and timeout==false and c._stats.succeeded==60 and provider.Calls==4,"game preload remains measured, 3 batches")

local experience=fs.readFile("src/menu/MenuExperience.client.luau")
local prefix=experience:sub(assert(experience:find("local function ensureVoyageSignal",1,true)),assert(experience:find("local rfMenu =",1,true))-1)
-- The early return is mapped to a value; no Menu assets/dependency access is
-- provided in this test. The handoff uses only actual per-player attributes.
prefix=prefix:gsub("if directArrival%(%)then return end","if directArrival()then return true end")
local attrs={TT_GameplayExperience="SubmarineV12"};local pAttrs={VoyageMode="Game"};local stage,signalCount=nil,0
local event={IsA=function(_,k)return k=="BindableEvent"end,Fire=function()signalCount+=1 end}
local folder:any={a={}}
function folder:FindFirstChild(n)ck(n=="VoyageStarted");return event end
function folder:GetAttribute(n)return self.a[n]end
function folder:SetAttribute(n,v)self.a[n]=v end
local ws={GetAttribute=function(_,k)return attrs[k]end,SetAttribute=function(_,k,v)attrs[k]=v end}
local player={GetAttribute=function(_,k)return pAttrs[k]end}
local run=luau.load(prefix.."\nreturn false",{environment={Workspace=ws,player=player,ReplicatedFirst={FindFirstChild=function()return folder end},setStage=function(s)stage=s end}})
ck(run()==true and stage=="gameplay"and attrs.StormMenuActive==false and folder.a.VoyageStarted==true and signalCount==1,"confirmed game arrives without title dependency build")
pAttrs.VoyageMode=nil;attrs.VoyageRuntimeMode="Game";ck(run()==false and signalCount==1,"server role is not an individual admit")
pAttrs.VoyageMode="Game";pAttrs.VoyageError="Denied";ck(run()==false and signalCount==1,"rejected player is not admitted by title handoff")
print("Actual boot cancellation and direct arrival: "..checks.." checks")

-- Check that a queued thunder cue from a previous title epoch cannot fire
-- after Stop->Start, even when a restarted visual object reports _started.
local vfxSource=fs.readFile("src/menu/MenuStormVfx.luau")
local a=assert(vfxSource:find("function MenuStormVfx:_playThunder",1,true))
local b=assert(vfxSource:find("\nfunction MenuStormVfx:",a+1,true))
local thunder=vfxSource:sub(a,b-1)
local queued={};local fired=0;local world={CurrentCamera={CFrame={Position=0}}}
local dummy={}
function dummy:Stop()end
function dummy:Play()fired+=1 end
local vfx=luau.load("local MenuStormVfx={}\n"..thunder.."\nreturn MenuStormVfx",{environment={Workspace=world,THUNDER_SPEED_STUDS=100,SoundService={},task={delay=function(_,cb)queued[#queued+1]=cb end},typeof=type}})()
local fake=setmetatable({ _camera=world.CurrentCamera,_playEpoch=0,_started=true,_thunderIds={close="source-only fixture"},_players={dummy},_soundPool={},_thunderBusy={}},{__index=vfx})
local point=setmetatable({},{__sub=function()return {Magnitude=10}end})
fake:_playThunder(point,1);ck(#queued==1 and fired==0)
fake._started=false;fake._playEpoch+=1;fake._started=true
queued[1]();ck(fired==0,"stale epoch cannot invoke delayed thunder")
fake:_playThunder(point,1);queued[2]();ck(fired==1,"current epoch still plays")
print("Actual delayed visual/audio callback epoch checked")
-- A stale UI deadline cannot unlock the next request with the same text.
local menuSource=fs.readFile("src/menu/MenuUI.luau")
local start=assert(menuSource:find("function Controller:_setVoyageBusy",1,true))
local finish=assert(menuSource:find("function Controller:_clearVoyageBusy",start,true))
local code=menuSource:sub(start,finish-1)
local pending={}
local ctl=luau.load("local Controller={}\n"..code.."\nreturn Controller",{environment={task={delay=function(n,cb)ck(n==20);pending[#pending+1]=cb end}}})()
local errors=0;local attr={};local fake=setmetatable({player={GetAttribute=function(_,k)return attr[k]end},
 _setVoyageStatus=function()end,setInputLocked=function()end,_refreshVoyageVisibility=function()end,_applyControlLock=function()end,
 _showVoyageError=function(self,msg)errors+=1;ck(msg:find("not confirmed",1,true)~=nil);self._voyageBusy=nil end},{__index=ctl})
fake:_setVoyageBusy("joining");fake:_setVoyageBusy("joining");pending[1]();ck(errors==0)
pending[2]();ck(errors==1)
fake:_setVoyageBusy("joining");attr.VoyageMode="Game";pending[3]();ck(errors==1)
attr.VoyageMode=nil;attr.VoyageReturnStatus="Returning";fake:_setVoyageBusy("joining");pending[4]();ck(errors==1)
print("MenuUI exact bounded response watchdog and stale request token passed")

-- Menu polling is owned by browser-page generation, and actual remote
-- discovery subscribes before checking the late-arriving folder children.
local ma=assert(menuSource:find("function Controller:_startLobbyPageRefresh",1,true))
local mb=assert(menuSource:find("function Controller:_showVoyagePage",ma,true))
local va=assert(menuSource:find("function Controller:_ensureVoyageRemotes",1,true))
local vb=assert(menuSource:find("-- Manual teleport blue overlay",va,true))
local listText=assert(menuSource:match("local VOYAGE_REMOTE_NAMES = %b{}"));local remoteNames=luau.load(listText.."\nreturn VOYAGE_REMOTE_NAMES")();ck(#remoteNames==21)
local function signal()
 local o:any={listeners={}}
 function o:Connect(fn)
  local row:any={active=true,fn=fn}
  function row:Disconnect()self.active=false end
  table.insert(self.listeners,row);return row
 end
 function o:fire(v)for _,row in ipairs(self.listeners)do if row.active then row.fn(v)end end end
 return o
end
local root:any={ChildAdded=signal(),children={}}
function root:FindFirstChild(k)return self.children[k]end
local now2=0;local timers={};local requests=0
local actual=luau.load("local Controller={}\n"..menuSource:sub(ma,mb-1)..menuSource:sub(va,vb-1).."\nreturn Controller",{environment={LOBBY_REFRESH_SECONDS=2,ReplicatedStorage=root,VOYAGE_REMOTE_NAMES=remoteNames,
 os={clock=function()return now2 end},task={delay=function(_,cb)timers[#timers+1]=cb end}}})()
local object:any=setmetatable({_connections={},_voyagePage="lobbies",_lobbyRefreshAt=0,_requestLobbyList=function(self)requests+=1;self._lobbyRefreshAt=now2 end},{__index=actual})
object:_startLobbyPageRefresh();ck(#timers==1);now2=2;timers[1]();ck(requests==1 and #timers==2)
object._voyagePage=nil;now2=4;timers[2]();ck(requests==1 and #timers==2,"no title page polling")
object._voyagePage="lobbies";object:_startLobbyPageRefresh();local stale=timers[3]
object:_startLobbyPageRefresh();now2=6;stale();ck(requests==1,"stale browser epoch suppressed")
timers[4]();ck(requests==2 and #timers==5)
object._voyageBusy="Joining";now2=8;timers[5]();ck(requests==2 and #timers==6)
object._destroyed=true;timers[6]();ck(#timers==6,"destroy stops recurring page work")

local discovery:any=setmetatable({_connections={}},{__index=actual});discovery:_observeVoyageRemotes()
ck(discovery._voyageRootDiscovery~=nil and discovery._voyageRemotes==nil)
local folder2:any={Name="VoyageRemotes",ChildAdded=signal(),children={}}
function folder2:IsA(k)return k=="Folder"end
function folder2:FindFirstChild(k)return self.children[k]end
root.children.VoyageRemotes=folder2;root.ChildAdded:fire(folder2)
ck(discovery._voyageFolderDiscovery~=nil and discovery._voyageRemotes==nil)
for i,k in ipairs(remoteNames)do
 local remote:any={Name=k,OnClientEvent=signal(),IsA=function(_,c)return c=="RemoteEvent"end}
 folder2.children[k]=remote;folder2.ChildAdded:fire(remote)
 if i<#remoteNames then ck(discovery._voyageRemotes==nil,"partial remote bundle not accepted")end
end
ck(discovery._voyageBound==true and discovery._voyageRootDiscovery==nil and discovery._voyageFolderDiscovery==nil,"exact completed bundle binds once without polls")
ck(#discovery._connections==9)
root.ChildAdded:fire(folder2);ck(#discovery._connections==9,"late signal cannot duplicate bindings")
print("Actual page-scoped browser refresh and delayed remote readiness passed")
