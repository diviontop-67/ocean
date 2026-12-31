-- Executes the actual mode-specific MenuBootLoader functions with strict
-- fake UI/clock/native readiness. No Studio or network publication.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local source=fs.readFile("src/menu/MenuBootLoader.luau")
local start=assert(source:find("local function v12ArrivalMessage",1,true))
local ending=assert(source:find("-- Title / lobby gate:",start,true))
local actual=source:sub(start,ending-1)
local checks=0
local function check(v,m)checks+=1;assert(v,m)end
local mode="SubmarineV12"
local attrs={TT_GameplayExperience=mode,TT_SubmarineRuntimeReady=false,TT_SubmarineRuntimeError="Missing verified art",StormMenuActive=false}
local playerAttrs={VoyageMode="Game"}
local guiAttrs={}
local world={GetAttribute=function(_,k)return attrs[k]end,FindFirstChild=function(_,k)return if k=="TempestTideV12World"and attrs.TT_SubmarineRuntimeReady then {Name=k}else nil end}
local pg={GetAttribute=function(_,k)return guiAttrs[k]end}
local player={GetAttribute=function(_,k)return playerAttrs[k]end,FindFirstChildOfClass=function()return pg end}
local now,spawned,fade,status=0,{},0,nil
local telemetry={}
local interruptPreload,interruptFinalWait
local functions=luau.load(actual.."\nreturn {Complete=completeGateAndFade,Run=runGameArrivalGate}",{environment={
 Workspace=world,Players={LocalPlayer=player},Lighting={},
 MenuBootLoader={LaunchSignalTimeout=10,WorldReadyTimeout=6,GameContentTimeout=5,QueueSettleTimeout=2,FadeDuration=.2,collectContent=function(_,list)list[#list+1]=true end},
 task={wait=function(d)now+=d or .01;if d==.04 and interruptFinalWait then interruptFinalWait();interruptFinalWait=nil end end,spawn=function(fn)spawned[#spawned+1]=fn end},
 os={clock=function()return now end},setPhase=function(ctrl,p)ctrl.Phase=p end,setStatus=function(ctrl,s)status=s end,
 setTelemetry=function(_,k,v)telemetry[k]=v end,setProgress=function(ctrl,p)ctrl.Progress=p end,fadeController=function()fade+=1;return true end,
 destroyController=function(ctrl)ctrl._destroyed=true end,enterArrivalMode=function(ctrl,v)ctrl._arrivalMode=v end,waitForVoyageStarted=function()return true end,
 waitQueueSettle=function()return true end,preloadBatch=function()if interruptPreload then interruptPreload();interruptPreload=nil end;return true,false end,
 -- V12 not permitted to touch legacy ship/tunnel telemetry.
 checkWorldRoots=function()error("legacy world roots must not be consulted")end,checkGameplayTelemetry=function()error("old storm telemetry must not be consulted")end,
 appendTemplateContent=function()end,warn=function()end,
}})()
local function ctrl()return {_arrivalMode="Game",elements={skip={Visible=true},status={Text="Loading"}}}end
local c=ctrl();local reason,timed=functions.Run(c,10)
check(reason=="submarine-runtime-unavailable"and timed,"actual V12 runtime error returned, no title fake readiness")
functions.Complete(c,reason,timed)
check(c._contentGateReady==false and c._allowComplete==false and fade==0 and c.Phase=="error","missing art cannot show Ready or fade")
check(status:find("assets")~=nil and telemetry.LoadingGateTimedOut==true and #spawned==1,"explicit failure status and single conditional late retry")
attrs.TT_SubmarineRuntimeError=nil;attrs.TT_SubmarineRuntimeReady=true
playerAttrs.TT_SubmarinePhase="Docked";guiAttrs.TT_SubmarineClientReady=true
spawned[1]()
check(c._contentGateReady==true and c._allowComplete==true and fade==1 and c.Phase=="ready","actual later verified owner/client readiness permits fade")
c=ctrl();reason,timed=functions.Run(c,now+10)
check(reason=="submarine-ready"and not timed,"actual V12 arrival uses admitted world/client path, no old waves")
guiAttrs.TT_SubmarineClientReady=nil
c=ctrl();reason,timed=functions.Run(c,now+.5)
check(reason=="submarine-admission-timeout"and timed,"server-only readiness is insufficient without client HUD")
playerAttrs.TT_V12AdmissionError="IslandFull"
functions.Complete(c,reason,timed)
check(c._contentGateReady==false and fade==1,"client absent prevents fake completion")
check(status:find("six aquarium plots")~=nil,"actual full-island admission reason visible")
attrs.TT_GameplayExperience=nil
c=ctrl();functions.Complete(c,"legacy-timeout",true)
check(c._contentGateReady==true and fade==2,"legacy timeout behavior retained unchanged")
-- Go ready, then lose readiness during a *successful*, not timed-out, preload.
attrs.TT_GameplayExperience=mode;attrs.TT_SubmarineRuntimeReady=true;guiAttrs.TT_SubmarineClientReady=true
playerAttrs.TT_V12AdmissionError=nil;local previousFades=fade
interruptPreload=function()guiAttrs.TT_SubmarineClientReady=false end
c=ctrl();reason,timed=functions.Run(c,now+10);check(not timed,"content callback completed successfully")
functions.Complete(c,reason,timed)
check(c.Phase=="error" and not c._allowComplete and not c._contentGateReady and fade==previousFades and telemetry.LoadingGateTimedOut==false,"lost admission on success blocks before Ready")
guiAttrs.TT_SubmarineClientReady=true;spawned[#spawned]()
check(fade==previousFades+1 and c.Phase=="ready","late matching owner/UI readiness fades once")
-- Revoke during the very last presentation wait between content and fade.
c=ctrl();reason,timed=functions.Run(c,now+10)
interruptFinalWait=function()attrs.TT_SubmarineRuntimeReady=false end
functions.Complete(c,reason,timed)
check(c.Phase=="error" and fade==previousFades+1,"lost world before fade remains covered")
attrs.TT_SubmarineRuntimeReady=true;spawned[#spawned]()
check(c.Phase=="ready" and fade==previousFades+2,"restored world permits one completion")
print("V1.2 ACTUAL LOADING GATE",checks,"checks")

-- Recovery no longer polls forever and remains an honest halted error.
attrs.TT_GameplayExperience=mode;attrs.TT_SubmarineRuntimeReady=false;attrs.TT_SubmarineRuntimeError="terminal fixture"
c=ctrl();c._deadline=now+1;local pre=now;local oldFades=fade
functions.Complete(c,"submarine-runtime-unavailable",true);spawned[#spawned]()
check(now-pre<32 and now-pre>=30 and status:find("Loading has stopped",1,true)~=nil and c.Phase=="error" and fade==oldFades and not c._v12RecoveryPending,"bounded terminal recovery without false Ready")
print("Additional terminal recovery assertion passed")
