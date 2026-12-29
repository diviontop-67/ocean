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
 audio={startMenuReveal=mark("audio"),setInteractive=mark("interactive")},sceneController={setCameraAtClose=mark("close"),moveCameraToReveal=mark("pull")},
 hideUiBoardArt=mark("hide"),updateBoardPlacement=mark("project"),getVoyageMode=function()return "Game"end,startStormVfx=mark("storm"),
 }})()
 local thread=coroutine.create(step)
 for i=1,waits do local ok,dt=coroutine.resume(thread);check(ok and type(dt)=="number","production reveal reached requested yield")end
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
