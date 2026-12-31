-- Actual title reveal/observer/controller functions, native-shaped clocks,
-- clouds and cameras. This is a source lifecycle check, not a Studio playtest.
local fs=require("@lune/fs")
local luau=require("@lune/luau")
local src=fs.readFile("src/menu/MenuExperience.client.luau")
local ctrl=fs.readFile("src/menu/MenuSceneController.luau")
local function part(source,start,stop)
 local a=assert(source:find(start,1,true));local b=assert(source:find(stop,a+#start,true));return source:sub(a,b-1)
end
local checks=0;local function check(value,msg)checks+=1;assert(value,msg)end
local reveal=part(src,"local function reveal()","\nif menu ~= nil then\n")
for _,waits in ipairs({1,2,3})do
 local log={};local function mark(k)return function()table.insert(log,k)end end
 local m={isReducedMotion=function()return false end,showMenu=mark("show"),notifyMenuVisible=mark("visible"),revealMenuOptions=mark("options")}
 local step,leave=luau.load("local revealed,voyaging=false,false\n"..reveal.."\nreturn reveal,function()voyaging=true end",{environment={
 getMenuBootLoader=function()return nil end,task={wait=coroutine.yield},setStage=mark("stage"),Workspace={CurrentCamera={}},menu=m,
 audio={startMenuReveal=mark("audio"),setInteractive=mark("interactive")},sceneController={setCameraAtClose=mark("close"),setSceneMotionPaused=function(_,v)check(v==false,"reveal releases cover motion only");table.insert(log,"motion")end,moveCameraToReveal=mark("pull")},
 hideUiBoardArt=mark("hide"),updateBoardPlacement=mark("project"),getVoyageMode=function()return "Game"end,startStormVfx=mark("storm"),
 }})()
 local thread=coroutine.create(step)
 for i=1,waits do local ok,dt=coroutine.resume(thread);check(ok and type(dt)=="number","production reveal reached requested yield");if i==1 then check(table.find(log,"motion")~=nil and table.find(log,"visible")==nil,"motion begins under original pre-roll before visible report")end end
 leave();local before=#log;local ok,e=coroutine.resume(thread)
 check(ok and coroutine.status(thread)=="dead"and #log==before,"arrival wins at reveal yield "..waits..": "..tostring(e))
end
local ownerSrc=part(src,"local titleConnections = {}","script.Destroying:Connect(releaseTitleObservers)")
local track,suppress,release,leave=luau.load("local voyaging=false\n"..ownerSrc.."\nreturn trackTitle,suppressTitleCloud,releaseTitleObservers,function()voyaging=true end")()
local function cloud(en)return {Parent={},Enabled=en,IsA=function(_,class)return class=="Clouds"end}end
local on,off,late,newOwner=cloud(true),cloud(false),cloud(true),cloud(true)
local c={calls=0,Disconnect=function(self)self.calls+=1 end};track(c)
for _,v in ipairs({on,off,late,newOwner})do suppress(v)end
check(not on.Enabled and not off.Enabled and not late.Enabled,"title hides only relevant cloud visuals")
newOwner.Enabled=true;leave();release();release()
check(on.Enabled and not off.Enabled and late.Enabled and newOwner.Enabled and c.calls==1,"restore originally enabled and disconnect once")
local later=cloud(true);suppress(later);track(c);check(later.Enabled and c.calls==2,"no title takeover after handoff")
local swap=part(ctrl,"\tif self._cameraState ~= \"none\" and","\n\t-- Camera: advance")
local releases=part(ctrl,"function MenuSceneController._releaseCamera(","function MenuSceneController.getCameraState(")
local M={};local world={};local enums={CameraType={Custom="Custom",Scriptable="Scriptable"}}
local runSwap=luau.load(releases.."\nreturn function(self)\n"..swap.."\nend",{environment={MenuSceneController=M,Workspace=world,Enum=enums,CamCfg={GameplayDefaultFOV=70}}})()
local old={Parent={},CameraType="Scriptable",FieldOfView=38,CameraSubject={}}
local new={Parent={},CameraType="Custom",FieldOfView=81,CameraSubject={}};world.CurrentCamera=new
local actor={};local char={FindFirstChildOfClass=function()return actor end}
local self=setmetatable({_cameraState="close",_camera=old,_snapshot={camera=old,cameraType="Custom",fieldOfView=75,cameraSubject=actor},scene={revealCameraCFrame=1,lookAtCFrame=2,revealFOV=38}},{__index=M})
runSwap(self);check(old.CameraType=="Custom"and old.FieldOfView==75 and old.CameraSubject==actor and new.CameraType=="Scriptable","replacement releases previous owner then takes current camera")
self:restoreGameplayCamera(nil,char)
check(new.CameraType=="Custom"and new.FieldOfView==81 and new.CameraSubject==actor and self._camera==nil,"restore active replacement camera and snapshot")
print("V1.2 TITLE OWNERSHIP",checks,"checks")

-- Actual centralized scene step: exact absolute times and native-shaped work
-- adapters. No geometry or visible wave cadence changed by this gate.
local stepSrc=part(ctrl,"function MenuSceneController._step(","function MenuSceneController._advanceTransition(")
local pauseSrc=part(ctrl,"function MenuSceneController.setSceneMotionPaused(","function MenuSceneController.setReducedMotion(")
local count={wave=0,hero=0,caustic=0,camera=0};local lastTime=nil;local t=0
local function noop()end
local methods:any={}
luau.load(stepSrc..pauseSrc,{environment={MenuSceneController=methods,Workspace={},Motion={Water={WaveUpdateHz=45,CausticUpdateHz=12}},
 applyWarmFlicker=noop,applySway=noop,applyWaterDrift=noop,applyShipRide=noop,
 applyWaterWaves=function(_,at)count.wave+=1;lastTime=at end,applyOverhaulHeroes=function()count.hero+=1 end,applyCausticScroll=function()count.caustic+=1 end}})()
local controller:any=setmetatable({destroyed=false,scene={folder={Parent={}}},_cameraState="none",_transition={},_sceneMotionPaused=true,
 _now=function()return t end,_advanceTransition=function()count.camera+=1 end},{__index=methods})
for i=1,180 do t=i/60;controller:_step(1/60)end
check(count.wave==0 and count.hero==0 and count.caustic==0 and count.camera==180,"three seconds fully covered avoid all wave/hero/caustic calls without interrupting camera")
controller:setSceneMotionPaused(false);t=3.01;controller:_step(.01)
check(count.wave==1 and count.hero==1 and count.caustic==1 and lastTime==t,"first visible update uses exact current time without replay")
local oldBucket=controller._waterBucket
t=3.011;controller:_step(.001);check(count.wave==1 and count.hero==2 and controller._waterBucket==oldBucket,"existing visible 45Hz cutoff unchanged")
t=3.05;controller:_step(.039);check(count.wave==2 and count.hero==3 and lastTime==t,"visible motion advances normally")
controller:setSceneMotionPaused(true);t=3.1;controller:_step(.05);check(count.wave==2 and count.hero==3)
controller:setSceneMotionPaused(false);controller:setSceneMotionPaused(false);t=3.101;controller:_step(.001)
check(count.wave==3 and lastTime==t,"resumed bucket refreshes once, repeated release idempotent")
local legacy:any=setmetatable({destroyed=false,scene={folder={Parent={}}},_cameraState="none",_now=function()return t end},{__index=methods})
legacy:_step(.01);check(count.wave==4,"unpaused legacy/default animation behavior retained")
print("Actual covered title motion: "..checks.." assertions; source counts only, not native FPS")

-- An actual cover reference disappearing or becoming translucent releases
-- even without a successful title reveal signal. No default/legacy guess.
local covering=true;controller._sceneMotionCover=function()return covering end
controller:setSceneMotionPaused(true);t=4;controller:_step(.01);check(count.wave==4)
covering=false;t=4.01;controller:_step(.01);check(count.wave==5 and lastTime==t and controller._sceneMotionCover==nil,"lost cover immediately resumes and releases references")
local coverSrc=part(src,"local function opaqueTitleCover()","local camera = Workspace.CurrentCamera")
local mode="SubmarineV12"
local playerGui:any={}
local gui:any={Parent=playerGui,Enabled=true,IsA=function(_,k)return k=="ScreenGui"end}
local rootFrame:any={Parent=gui,Visible=true,GroupTransparency=0,IsA=function(_,k)return k=="GuiObject"or k=="CanvasGroup"end}
local bg:any={Parent=rootFrame,Visible=true,BackgroundTransparency=0,IsA=function(_,k)return k=="Frame"end}
function playerGui:FindFirstChild(k)return if k=="BootScreen"then gui else nil end
function gui:FindFirstChild(k)return if k=="BootRoot"then rootFrame else nil end
function rootFrame:FindFirstChild(k)return if k=="FullScreenBackground"then bg else nil end
local coverFn=luau.load(coverSrc.."\nreturn opaqueTitleCover",{environment={Workspace={GetAttribute=function()return mode end},player={FindFirstChildOfClass=function()return playerGui end}}})()
local cover=coverFn();check(cover and cover(),"exact opaque background qualifies")
bg.BackgroundTransparency=.02;check(not cover()and coverFn()==nil,"fallback fade visible immediately")
bg.BackgroundTransparency=0;rootFrame.GroupTransparency=.01;check(not cover()and coverFn()==nil,"canvas fade immediately")
rootFrame.GroupTransparency=0;gui.Enabled=false;check(not cover()and coverFn()==nil,"disabled cover resumes")
gui.Enabled=true;gui.Parent=nil;check(not cover()and coverFn()==nil,"detached cover never qualifies")
gui.Parent=playerGui;mode="Legacy";check(coverFn()==nil,"legacy path unchanged")
print("Actual exact cover admission and automatic fade/loss recovery: "..checks.." assertions")
