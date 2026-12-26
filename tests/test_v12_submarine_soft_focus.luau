--!nonstrict
-- Actual pure rules and production external-camera controller with a
-- native-shaped camera/raycast fixture. No native Studio rendering claim.
-- No gameplay or remote call available to the tested module.
local rb=require('@lune/roblox');local fs=require('@lune/fs');local luau=require('@lune/luau')
local V,CF=rb.Vector3,rb.CFrame
local F=luau.load(fs.readFile('src/submarine/SubmarineSoftFocusRules.luau'),{environment={Vector3=V}})()
local n=0
local function check(v,m)n+=1;assert(v,m or 'check '..n)end
local function eq(a,b,m)check(a==b,(m or '')..' expected '..tostring(b)..' got '..tostring(a))end
local function close(a,b,eps)return (a-b).Magnitude<=(eps or 1e-4)end
local function angle(a,b)return math.acos(math.clamp(a.Unit:Dot(b.Unit),-1,1))end
local function actor()
 return {WorldSessionId='focus-world',VehicleId='focus-world:18:3',ExpeditionId='focus-world:18:3:trip:1',Generation=3,FrameId='GUPPY-01',
  Phase='Flight',Hull=100,Shield=45,Pose=CF.new(0,-10,0)}
end
local a=actor();local clock=100;local origin=a.Pose.Position;local base=origin+V.new(0,0,-1.1);local eye=origin+V.new(0,6,24)
local function row(serial,p,x)
 local r={WorldSessionId=a.WorldSessionId,VehicleId=a.VehicleId,ExpeditionId=a.ExpeditionId,Generation=a.Generation,FrameId=a.FrameId,
  Id='ordinary-visible-fish',SelectionSerial=serial,Position=p or origin+V.new(12,0,-12),ServerTime=clock,RangeLimit=20,Eligible=true,Visible=true}
 for k,v in pairs(x or {})do r[k]=v end;return r
end
local function step(s,r,allow,act)
 return F.Step(s,1/60,act or a,r,clock,allow,base,eye,origin)
end
local function valid(s,serial)
 local offset=step(s,row(serial),true)
 check(s.Active and offset.Magnitude>0,'actual explicit valid focus')
 return offset
end
local function exactlyZero(s,r,allowed,act)
 check(step(s,r,allowed,act)==V.zero and not s.Active,'no visual focus when ineligible')
end
local f=F.new();exactlyZero(f,nil,true)
check(F.Validate(a,row(1),clock,origin),'valid exact manual-focus identity')
local first=valid(f,1);local last=first
for i=1,180 do
 clock+=1/60
 local r=row(1,origin+V.new(12+math.sin(i*.04),1,-12+math.cos(i*.04)))
 local o=step(f,r,true)
 check(f.Active and o.Magnitude<=F.MaxOffset+1e-5,'bounded world look displacement')
 check(angle(base-eye,base+o-eye)<=F.MaxAngle+2e-5,'bounded visual look angle')
 check(math.abs(o:Dot((base-eye).Unit))<1e-4,'perpendicular look only')
 check((o-last).Magnitude<.33,'continuous smooth visual response');last=o
end
-- Losing visibility/eligibility, target or current session at any frame
-- invalidates that explicit serial. It never automatically reacquires.
exactlyZero(f,nil,true);exactlyZero(f,row(1),true);valid(f,2)
exactlyZero(f,row(2,nil,{Visible=false}),true);exactlyZero(f,row(2),true);valid(f,3)
exactlyZero(f,row(3,nil,{Eligible=false}),true);exactlyZero(f,row(3),true);valid(f,4)
exactlyZero(f,row(4,nil,{ServerTime=clock-.46}),true);exactlyZero(f,row(4),true);valid(f,5)
exactlyZero(f,row(5,nil,{ServerTime=clock+.21}),true);exactlyZero(f,row(5),true)
valid(f,6);exactlyZero(f,row(6,origin+V.new(0,0,-25)),true);exactlyZero(f,row(6),true)
valid(f,7);exactlyZero(f,row(7,nil,{RangeLimit=5}),true);exactlyZero(f,row(7),true)
valid(f,8);exactlyZero(f,row(8,nil,{FrameId='MANTA-02'}),true);exactlyZero(f,row(8),true)
valid(f,9);exactlyZero(f,row(9,nil,{WorldSessionId='other-world'}),true)
valid(f,10);exactlyZero(f,row(10,nil,{ExpeditionId='older-expedition'}),true)
valid(f,11);exactlyZero(f,row(11,nil,{VehicleId='other-vehicle'}),true)
valid(f,12);exactlyZero(f,row(12,nil,{Generation=4}),true)
valid(f,13);exactlyZero(f,row(13,nil,{Id='different-id-same-serial'}),true)
valid(f,14);exactlyZero(f,row(13),true)
valid(f,15);exactlyZero(f,row(15),false);exactlyZero(f,row(15),true)
valid(f,16);F.Manual(f);eq(f.Offset,V.zero);check(not f.Active and not F.Offer(f,.01,true),'manual control immediately wins')
exactlyZero(f,row(16),false);exactlyZero(f,row(17),false)
for i=1,25 do F.Offer(f,1/60,true)end
exactlyZero(f,row(17),true);valid(f,18)
local invalids={
 {ServerTime=0/0},{RangeLimit=0},{RangeLimit=math.huge},{Position=V.new(0/0,0,0)},
 {Id=''},{SelectionSerial=-1},{Eligible='yes'},{Visible=1}
}
for i,q in ipairs(invalids)do check(not F.Validate(a,row(30+i,nil,q),clock,origin),'invalid descriptor fails closed')end
local dead=table.clone(a);dead.Hull=0;check(not F.Validate(dead,row(31),clock,origin),'dead actor not eligible')
local crash=table.clone(a);crash.Phase='Crash';check(not F.Validate(crash,row(31),clock,origin))
local dock=table.clone(a);dock.Phase='Docking';check(not F.Validate(dock,row(31),clock,origin))
local escrow=table.clone(a);escrow.CrashRecoveryPending=true;check(not F.Validate(escrow,row(31),clock,origin))
check(not F.Validate(a,row(31),clock,origin+V.new(0,0,50)),'actual replicated root far from accepted state denies focus')
check(F.Desired(eye+V.new(0,0,20),base,eye)==nil,'behind-camera direction denied')
exactlyZero(f,row(18),true,crash);exactlyZero(f,row(18),true)
a=actor();a.ExpeditionId='focus-world:18:3:trip:2';a.VehicleId='focus-world:18:4';a.Generation=4
valid(f,1) -- exact new scope may start with its own serial
local prev=a; a=actor();a.WorldSessionId='new-world';a.ExpeditionId='new-trip';a.VehicleId='new-vehicle'
exactlyZero(f,row(1,nil,{WorldSessionId=prev.WorldSessionId,ExpeditionId=prev.ExpeditionId,VehicleId=prev.VehicleId,Generation=prev.Generation}),true)
valid(f,1)
-- Broad mathematical cap when zoom and horizon change. An actual camera
-- near the hull still gets no more than five degrees of look displacement.
local tests=0
for d=5,54 do
 for side=-10,10 do
  local p=V.new(side*.7,-8,-14)
  local want,forward,cap=F.Desired(p,base,base+V.new(0,0,d))
  check(want and want.Magnitude<=cap+.0001,'angle cap across actual camera distances')
  check(angle(base-(base+V.new(0,0,d)),base+want-(base+V.new(0,0,d)))<=F.MaxAngle+.00002)
  tests+=1
 end
end
-- Exact source CameraController, baseline and optional focus evaluated with
-- same actual carrier pose/clearance/zoom. Any camera position or pose write
-- would fail the comparison. The only new output is final look direction.
local env={Vector3=V,CFrame=CF}
local Math=luau.load(fs.readFile('src/submarine/SubmarineCameraMath.luau'),{environment=env})()
local E=rb.Enum;local obstacle=false;local rayCalls=0
local map={Name='World'};local terrain={Name='Terrain'}
local playerAttrs={}
local reducedNative=false
local player={GetAttribute=function(_,key)return playerAttrs[key]end,Character=nil}
local world={GetAttribute=function()return false end,GetServerTimeNow=function()return clock end}
function world:FindFirstChild(name)return name=='TempestTideV12World'and map or nil end
function world:FindFirstChildOfClass(name)return name=='Terrain'and terrain or nil end
function world:Raycast(from,direction,params)
 rayCalls+=1
 check(params.FilterType==E.RaycastFilterType.Include and params.IgnoreWater and params.RespectCanCollide,'actual camera clearance filter')
 check(params.FilterDescendantsInstances[1]==map and params.FilterDescendantsInstances[2]==terrain)
 if obstacle then return {Distance=direction.Magnitude*.92}end
 return nil
end
local modules={SubmarineCameraMath=Math,SubmarineSoftFocusRules=F}
local Camera=luau.load(fs.readFile('src/submarine/SubmarineCameraController.luau'),{environment={
 Vector3=V,CFrame=CF,Enum=E,RaycastParams={new=function()return {}end},
 script={Parent={WaitForChild=function(_,name)return name end}},require=function(name)return assert(modules[name])end,
 game={GetService=function(_,name)check(name=='GuiService','no other game services');return setmetatable({},{__index=function(_,key)if key=="ReducedMotionEnabled"then return reducedNative end end})end}
}})()
local function cam()
 return {CameraType=E.CameraType.Custom,CameraSubject=nil,FieldOfView=70,CFrame=CF.new(0,-4,24),Focus=CF.new()}
end
a=actor();origin=a.Pose.Position;base=origin+a.Pose.LookVector*1.1
local frame={BodySize=V.new(6.5,6,12)}
local root={CFrame=a.Pose,Parent={}}
local rootBefore=root.CFrame
local permit=true
local data=row(100)
local providerCalls={}
local settings={AimAssist=true,ReducedMotion=false}
local plain=Camera.new({World=world,Player=player,Settings={AimAssist=true}})
local focused=Camera.new({World=world,Player=player,Settings=settings,
 SoftFocusProvider=function(allowed)table.insert(providerCalls,allowed);return data end,
 SoftFocusEnabledProvider=function()return permit end})
local c1,c2=cam(),cam()
local function tick(rawTarget,presentation)
 clock+=1/60
 if data then data.ServerTime=clock end
 world.CurrentCamera=c1;plain:update(1/60,a,root,frame,rawTarget,presentation)
 world.CurrentCamera=c2;focused:update(1/60,a,root,frame,rawTarget,presentation)
 check(close(c1.CFrame.Position,c2.CFrame.Position),'new look-only bias never moves camera position')
 check(math.abs(c1.FieldOfView-c2.FieldOfView)<1e-5,'no focus FOV lock/zoom')
 eq(root.CFrame,rootBefore,'no carrier pose mutation')
 check(close(a.Pose.Position,rootBefore.Position),'no state/aim mutation')
 check((c2.Focus.Position-c1.Focus.Position).Magnitude<=F.MaxOffset+1e-5)
 return angle(c1.CFrame.LookVector,c2.CFrame.LookVector)
end
local raw=origin+V.new(14,0,-10)
for i=1,20 do local diff=tick(raw);check(diff<=F.MaxAngle+.00003,'actual source visible focus angular cap') end
check(focused.Soft.Active and angle(c1.CFrame.LookVector,c2.CFrame.LookVector)>.01,'actual selected fish gently framed')
check(#providerCalls==20,'one optional proof callback per render')
data=nil;local lost=tick(raw);check(lost<.0002 and not focused.Soft.Active,'loss immediately removes target look')
data=row(100);check(tick(raw)<.0002,'same lost explicit serial never reacquires')
data=row(101);tick(raw);check(focused.Soft.Active)
-- Camera orbit, zoom, manual steer suppression all retain user control.
plain:orbitBy(.03,.02);focused:orbitBy(.03,.02);check(tick(raw)<.0002 and providerCalls[#providerCalls]==false,'actual nonzero manual orbit wins')
for _=1,20 do tick(raw)end;check(not focused.Soft.Active,'no soft reacquisition after manual hold')
data=row(102);tick(raw);check(focused.Soft.Active)
plain:zoomBy(2);focused:zoomBy(2);check(tick(raw)<.0002,'actual manual zoom wins')
for _=1,20 do tick(raw)end
data=row(103);tick(raw);check(focused.Soft.Active)
focused:SuppressSoftFocus();check(tick(raw)<.0002 and providerCalls[#providerCalls]==false,'central actual steering can suppress')
for _=1,20 do tick(raw)end
data=row(104);settings.AimAssist=false;check(tick(raw)<.0002 and providerCalls[#providerCalls]==false,'opt-out denies focus')
settings.AimAssist=true;check(tick(raw)<.0002,'opt-in does not resurrect blocked serial')
data=row(105);settings.ReducedMotion=true;check(tick(raw)<.0002,'profile reduced motion exact no focus')
settings.ReducedMotion=false;data=row(106);reducedNative=true;check(tick(raw)<.0002 and providerCalls[#providerCalls]==false,'native Reduce Motion honored')
reducedNative=false;data=row(107);playerAttrs.TT_SubAimAssist=false;check(tick(raw)<.0002,'actual native mirrored opt-out')
playerAttrs.TT_SubAimAssist=nil;data=row(108);permit=false;check(tick(raw)<.0002 and providerCalls[#providerCalls]==false,'modal/input block')
permit=true;data=row(109);tick(raw);check(focused.Soft.Active)
obstacle=true;data=row(109);for _=1,8 do tick(raw)end;obstacle=false -- base pose clearance identical even with focus provider.
-- Legacy raw server target must not make the camera look through cover
-- during an accepted capture phase. Base chase/zoom remains identical.
a.Phase='Capture';data=nil
for _=1,20 do check(tick(raw,{Phase='DEPLOY'})<.0002,'legacy position never drives hidden target look')end
local before=c2.CFrame.Position
world.CurrentCamera=c2;focused:release();eq(c2.CameraType,E.CameraType.Custom);eq(c2.FieldOfView,70)
check(focused.Soft.Offset==V.zero,'release clears optional look')
print(string.format('V12 optional soft focus: %d checks (%d pure angle cases, %d camera clearance queries); no camera position/root/input/aim changes',n,tests,rayCalls))
