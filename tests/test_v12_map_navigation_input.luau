-- Exact local chart routing + real remappable keyboard/controller events.
-- Offline native-shaped input services, not a Studio/physical gamepad claim.
local r=require("@lune/roblox")
Vector3,CFrame,Vector2,Enum=r.Vector3,r.CFrame,r.Vector2,r.Enum
local Nav=require("../src/submarine/SubmarineMapNavigation")
local C=require("../src/submarine/SubmarineConfig")
local W=require("../src/overhaul_world/WorldConfig")
local Map=require("../src/overhaul_ui/OverhaulUIMapRules")
local Catalog=require("../src/aquarium/AquariumCatalog")
local Client=require("../src/submarine/SubmarineClientController")
local n=0
local function check(x,m)n+=1;assert(x,m or ("check "..n))end
local function eq(a,b,m)check(a==b,m or (tostring(a).." != "..tostring(b)))end
local function near(a,b)check(math.abs(a-b)<1e-4,tostring(a).." != "..tostring(b))end
local V=Vector3.new
local function state(frame,p,phase,trip)
 return {FrameId=frame,VehicleId="map-world:7:1",Generation=1,InputEpoch=1,Revision=1,OwnerUserId=7,
  WorldSessionId="map-world",Phase=phase or "Flight",ExpeditionId=trip or "map-world:7:1:trip:1",
  Position=p,Pose=CFrame.lookAt(p,p+V(1,0,0)),DockPosition=V(185,-10,-48),DockId="Plot01"}
end
local fresh=V(438,-30,128);local salt=V(300,-20,-260)
local k=state("KRAKEN-04",fresh)
local route,why=Nav.New(k,salt,"Reef waypoint")
check(route~=nil,why)
local view=Nav.Resolve(route,k);check(view and view.ViaGate)
eq(view.Position,salt)
local clearance=W.Gate.HalfLength+C.getFrame(k.FrameId).BodySize.Z*.5+2
local enter=V(W.Gate.Center.X,W.Gate.Center.Y,W.Gate.BoundaryZ+clearance)
local leave=V(W.Gate.Center.X,W.Gate.Center.Y,W.Gate.BoundaryZ-clearance)
eq(view.Next,enter);eq(view.Path[2],leave);eq(view.Path[3],salt)
near(view.Distance,(enter-fresh).Magnitude)
near(view.RouteDistance,(enter-fresh).Magnitude+(leave-enter).Magnitude+(salt-leave).Magnitude)
check(view.RouteDistance>(salt-fresh).Magnitude)
local ok,reason=W.CanTraverse(C.getFrame(k.FrameId),fresh,salt,C.getFrame(k.FrameId).BodySize*.5)
check(not ok and reason=="UseWaterGate","straight line through the separating rock is unsafe")
check(W.CanTraverse(C.getFrame(k.FrameId),enter,leave,C.getFrame(k.FrameId).BodySize*.5),"actual gate stage clear at nominal aligned hull")
-- Approaching slightly off the staging center points to the real gate
-- instead of cutting diagonally through the slab, then whole hull exits.
k.Position=enter+V(12,0,1);view=Nav.Resolve(route,k);eq(view.Next,enter)
k.Position=enter;view=Nav.Resolve(route,k);eq(view.Next,leave);eq(view.Path[2],salt)
k.Position=V(235,-14,-145.5);view=Nav.Resolve(route,k);eq(view.Next,leave);check(view.ViaGate)
k.Position=leave;view=Nav.Resolve(route,k);eq(view.Next,salt);check(not view.ViaGate)
k.Position=salt;view=Nav.Resolve(route,k);check(view.Arrived);near(view.Distance,0);eq(view.Bearing,nil)
-- Reverse path uses exact opposite gate side and no fictitious land.
local rev=Nav.New(k,fresh,"Fresh point");check(rev~=nil)
view=Nav.Resolve(rev,k);eq(view.Next,leave);eq(view.Path[2],enter);eq(view.Path[3],fresh)
k.Position=leave;eq(Nav.Resolve(rev,k).Next,enter)
k.Position=V(235,-14,-143);eq(Nav.Resolve(rev,k).Next,enter)
k.Position=enter;eq(Nav.Resolve(rev,k).Next,fresh)
-- Direct same-water navigation, true 3D distance/bearing; no autosteering.
local guppy=state("GUPPY-01",V(245,-14,95));local north=V(245,-17,65)
route=Nav.New(guppy,north,"<Wave>\n");check(route~=nil)
view=Nav.Resolve(route,guppy);eq(view.Name,"Wave");eq(view.Position,north);check(not view.ViaGate);near(view.Bearing,0);near(view.Distance,(north-guppy.Position).Magnitude)
local dto=Nav.NavigationState(guppy,view);near(dto.Heading,90);eq(dto.Position,guppy.Position);eq(dto.Frame,C.getFrame(guppy.FrameId));eq(dto.Waypoint,view)
-- Same source shoreline/floor/certification rules for click and central
-- route, plus exact opening slab/hull constraints.
local blocked={
 {guppy,salt,"SaltwaterCertificationRequired"},
 {state("MANTA-02",salt),fresh,"FreshwaterCertificationRequired"},
 {state("TORTOISE-03",fresh),salt,"SaltwaterCertificationRequired"},
 {guppy,V(0,-12,0),"Land"},
 {guppy,V(245,-26.9,95),"SeabedClearance"},
 {guppy,V(245,1,95),"OutsideWater"},
 {guppy,V(500,-100,220),"SeabedClearance"},
 {state("KRAKEN-04",fresh),V(180,-14,-143),"UseWaterGate"},
 {guppy,V(700,-10,95),"OutsideWater"},
}
for _,b in ipairs(blocked)do local out,err=Nav.New(b[1],b[2],"Blocked");check(not out,"invalid destination accepted: "..tostring(b[2]));eq(err,b[3])end
check(not Nav.New(guppy,{X=245,Y=-14,Z=65},"non-native vector"))
check(not Nav.New(guppy,V(0/0,-14,65),"invalid number"))
check(not Nav.New(nil,north))
check(not Nav.ValidateDestination(42,north))
-- Every actual valid map click stays the same physical X/Z and depth.
local bounds=Map.Bounds(W)
for _,frame in ipairs({"GUPPY-01","MANTA-02","TORTOISE-03","KRAKEN-04"})do
 local p=if frame=="MANTA-02"then salt else fresh
 local st=state(frame,p);local u,v=Map.Project(bounds,p);local pl=Nav.NavigationState(st,nil)
 local target=Map.WaypointAt(W,pl,u,v);check(target~=nil)
 if typeof(target)~="Vector3"then target=V(target.X,target.Y,target.Z)end
 near(target.X,p.X);near(target.Z,p.Z);check(Nav.New(st,target)~=nil,"chart click accepted by exact central guard")
end
-- One dock-planned destination may transition into its next trip.
-- Active destinations never survive terminal or same-generation trip rollover.
local dock=state("GUPPY-01",V(185,-10,-48),"Docked");dock.ExpeditionId=nil
route=Nav.New(dock,north,"Next launch");check(route and route.PendingDeparture)
view=Nav.Resolve(route,dock);eq(view.Pending,true);check(Nav.Observe(route,dock))
local first=table.clone(dock);first.Phase="Flight";first.ExpeditionId="trip:1";first.Pose=CFrame.new(first.Position)
check(Nav.Observe(route,first));eq(route.PendingDeparture,false);eq(route.ExpeditionId,first.ExpeditionId)
check(Nav.Resolve(route,first)~=nil)
local firstCapture=table.clone(first);firstCapture.Phase="Capture";check(Nav.Resolve(route,firstCapture)~=nil)
for _,phase in ipairs({"Crash","Docking","Docked","Removed"})do local invalid=table.clone(first);invalid.Phase=phase;check(not Nav.Matches(route,invalid));check(not Nav.Resolve(route,invalid))end
for key,value in pairs({ExpeditionId="trip:2",Generation=2,FrameId="TORTOISE-03",WorldSessionId="different-world",VehicleId="different-vehicle",CrashRecoveryPending=true})do local invalid=table.clone(first);invalid[key]=value;check(not Nav.Matches(route,invalid));check(not Nav.Resolve(route,invalid))end
local invalid=table.clone(first);invalid.ExpeditionId=nil;check(not Nav.CanOpen(invalid))
local nextDock=table.clone(dock);nextDock.ExpeditionId="trip:1"
local secondPending=Nav.New(nextDock,north);check(secondPending~=nil)
local unexpected=table.clone(first);unexpected.ExpeditionId="trip:1";check(not Nav.Observe(secondPending,unexpected))
unexpected.ExpeditionId="trip:2";check(Nav.Observe(secondPending,unexpected));eq(secondPending.ExpeditionId,"trip:2")
-- Actual Client.start signal handlers, semantic map binding, exact press
-- latch, normal Menu/gamepad unchanged, modal/focus/textbox/phase gates.
local function signal()
 local list={};return {Connect=function(_,fn)table.insert(list,fn);return {Disconnect=function()end}end,
  Fire=function(_,...)for _,fn in ipairs(list)do fn(...)end end}
end
local focusedBox,title=false,false;local keysDown={};local now=100
local world={GetAttribute=function(_,key)if key=="TT_V12WorldSessionId"then return "map-world"elseif key=="StormMenuActive"then return title end end,GetServerTimeNow=function()return now end}
local fleet={Parent=world};local attributes={TT_V12OwnerUserId=7,TT_V12VehicleId="map-world:7:1",TT_V12Generation=1,TT_V12FrameId="GUPPY-01"}
local carrier={Parent=fleet,IsA=function(_,c)return c=="Model"end,GetAttribute=function(_,k)return attributes[k]end}
local root={Parent=carrier,IsA=function(_,c)return c=="BasePart"end}
function carrier:FindFirstChild(n)return n=="SubRoot"and root or nil end
function fleet:GetChildren()return {carrier}end
function world:FindFirstChild(n)return n=="V12Submarines"and fleet or nil end
local player={UserId=7,GetAttribute=function()return nil end,CharacterRemoving=signal(),FindFirstChildOfClass=function()return nil end}
local input={GamepadEnabled=false,GetFocusedTextBox=function()return if focusedBox then {}else nil end,
 IsKeyDown=function(_,key)return keysDown[key.Name]==true end,GetGamepadState=function()return {}end}
for _,name in ipairs({"InputBegan","InputEnded","InputChanged","WindowFocusReleased","WindowFocused","TextBoxFocused"})do input[name]=signal()end
local run={Heartbeat=signal(),BindToRenderStep=function()end,UnbindFromRenderStep=function()end}
local sends={};local remotes={SubState={OnClientEvent=signal()},SubResult={OnClientEvent=signal()}}
for _,name in ipairs({"SubInput","SubRelease","SubAction"})do remotes[name]={FireServer=function(_,...)sends[#sends+1]={Name=name,Args={...}}end}end
local panel=nil;local mini=false;local toggles,menu,release=0,0,0;local c
c=Client.new({Player=player,World=world,UserInputService=input,RunService=run,Remotes=remotes,
 ReleaseAction=function()release+=1 end,CaptureAction=function(action)if action=="Menu"then menu+=1 end;return true end,
 MapModalOpen=function()return panel=="Map"end,
 MapAction=function()
  toggles+=1
  if panel=="Map"then panel=nil;mini=false;c:setContext("Flight");c:setInputEnabled(true)
  else mini=not mini end
  return true
 end})
c:start()
local st=state("GUPPY-01",V(245,-14,95));remotes.SubState.OnClientEvent:Fire(st)
eq(c.Bindings.Map,"M");eq(c.Bindings.Menu,"T");check(Catalog.ValidBindings(c.Bindings))
local function key(n,kind)return {KeyCode=Enum.KeyCode[n],UserInputType=kind or Enum.UserInputType.Keyboard}end
local function press(n,processed)keysDown[n]=true;input.InputBegan:Fire(key(n),processed==true)end
local function up(n)keysDown[n]=nil;input.InputEnded:Fire(key(n))end
local function tap(n)press(n);up(n)end
press("W");eq(c.Sources.Surge.Key_W,1)
press("M");eq(toggles,1);check(mini);eq(c.Sources.Surge.Key_W,1,"mini map nonmodal: no held movement interrupted")
press("M");eq(toggles,1,"held map input toggles once");up("M");tap("M");eq(toggles,2);check(not mini)
press("M",true);press("M");eq(toggles,2,"consumed press cannot become a second unconsumed held press");up("M")
tap("T");eq(menu,1,"Menu key genuinely separate")
input.InputBegan:Fire(key("ButtonSelect",Enum.UserInputType.Gamepad1),false);eq(menu,2,"gamepad opens existing More route, no new D-pad/Select conflict")
-- Full chart modal disables flight and neutralizes movement; only its
-- verified close hotkey may bypass that blocked context.
panel="Map";mini=true;c:setContext("InteractionModal");c:setInputEnabled(false);check(release>0 and c.Sources.Surge==nil)
tap("M");eq(toggles,3);check(panel==nil and not mini and c.Enabled)
panel="Other";mini=true;c:setContext("InteractionModal");c:setInputEnabled(false)
tap("M");eq(toggles,3,"other modal cannot open or toggle mini")
panel=nil;c:setContext("Flight");c:setInputEnabled(true)
focusedBox=true;tap("M");eq(toggles,3);focusedBox=false
title=true;tap("M");eq(toggles,3);title=false
input.WindowFocusReleased:Fire();press("M");eq(toggles,3)
input.WindowFocused:Fire();press("M");eq(toggles,3,"held on window re-entry suppressed until physical release");up("M");tap("M");eq(toggles,4)
-- A processed chart button touch is not routed to keyboard map or fish
-- selection. UI itself owns touch Activated and gamepad More selection.
input.InputBegan:Fire({KeyCode=Enum.KeyCode.ButtonA,UserInputType=Enum.UserInputType.Touch,Position=V(20,20,0)},true)
eq(toggles,4)
local remap=table.clone(c.Bindings);remap.Map="W";remap.Forward="M"
check(c:setControlBindings(remap,"Standard") and Catalog.ValidBindings(c.Bindings))
tap("M");eq(toggles,4,"previous M binding is now genuine Forward, not a hardcoded map toggle")
-- W was released by the focus handoff, but is physically down while the
-- remap arrives. A confirmed new Map binding must not open on repeat.
keysDown.W=true
local swap=table.clone(c.Bindings);swap.Map="M";swap.Forward="W";check(c:setControlBindings(swap,"Standard"));check(c:setControlBindings(remap,"Standard"))
press("W");eq(toggles,4,"accepted binding edge latches currently held new key");up("W")
press("W");eq(toggles,5);press("W");eq(toggles,5);up("W")
local old=c.State.Revision
for _,phase in ipairs({"Crash","Docking"})do st=table.clone(st);old+=1;st.Revision=old;st.Phase=phase;remotes.SubState.OnClientEvent:Fire(st);tap("W");eq(toggles,5)end
st=table.clone(st);old+=1;st.Revision=old;st.Phase="Docked";st.CrashRecoveryPending=true;remotes.SubState.OnClientEvent:Fire(st);tap("W");eq(toggles,5)
st=table.clone(st);old+=1;st.Revision=old;st.CrashRecoveryPending=false;remotes.SubState.OnClientEvent:Fire(st);tap("W");eq(toggles,6,"accepted docked map can open for next launch")
c:destroy()
for _,packet in ipairs(sends)do check(packet.Name=="SubRelease","map never creates server waypoint, action, steering or teleport")end
print("Exact v1.2 local map/navigation/input:",n,"checks")
