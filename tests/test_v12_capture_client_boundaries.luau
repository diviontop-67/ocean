-- Load the entire real client module with a deterministic native-shaped
-- presentation/raycast environment. No native Roblox rendering claim.
local fs=require("@lune/fs");local luau=require("@lune/luau");local rb=require("@lune/roblox")
local V,V2,CF=rb.Vector3,rb.Vector2,rb.CFrame
local Rules=require("../src/subcapture/CaptureRules")
local modules={AquariumCatalog=require("../src/aquarium/AquariumCatalog"),VisualFrustum=require("../src/overhaul_world/VisualFrustum"),CaptureRules=Rules,CreatureCatalog=require("../src/subcapture/CreatureCatalog"),CreatureArtTemplates=require("../src/subcapture/CreatureArtTemplates"),CreatureMotion=require("../src/subcapture/CreatureMotion"),CreatureVfxClient={},CreatureReactionVfxClient={},CreatureReactionVfxRules=require("../src/subcapture/CreatureReactionVfxRules"),CreatureVfxTiming=require("../src/subcapture/CreatureVfxTiming"),ArcadeControlRules=require("../src/subcapture/ArcadeControlRules"),SubmarinePodPresentation={}}
local worldSolid,terrain,invisible={Name="World"},{Name="Terrain"},{Name="InvisibleSubRoot"}
local sid="world-alpha";local uid=18
local player={UserId=uid,GetAttribute=function()return nil end}
local hit=nil;local paramsObserved=nil
local ws={CurrentCamera={CFrame=CF.new(),ViewportSize=V2.new(1000,700),WorldToViewportPoint=function()return V.new(500,350,20),true end}}
function ws:GetAttribute(name)if name=="TT_V12WorldSessionId"then return sid end end
function ws:GetServerTimeNow()return 60 end
function ws:FindFirstChild(name)return name=="TempestTideV12World"and worldSolid or nil end
function ws:FindFirstChildOfClass(name)return name=="Terrain"and terrain or nil end
function ws:Raycast(_,_,params)
 paramsObserved=params
 -- Native-shaped deterministic filter truth: the invisible carrier is not
 -- part of authoritative world/tessellated terrain, unlike a real rock.
 if hit=="Rock" then return {Distance=3,Instance=worldSolid}end
 if hit=="Carrier" and params.FilterType=="Exclude"then return {Distance=2,Instance=invisible}end
 return nil
end
local namespace={WaitForChild=function(_,name)return name end}
local RS={WaitForChild=function()return namespace end}
local services={ReplicatedStorage=RS,RunService={},Workspace=ws,UserInputService={},GuiService={},Players={LocalPlayer=player}}
local mod=luau.load(fs.readFile("src/subcapture/SubCaptureClient.luau"),{environment={game={GetService=function(_,name)return services[name]end},
 require=function(name)return assert(modules[name],name)end,Vector3=V,Vector2=V2,CFrame=CF,Color3=rb.Color3,Enum={RaycastFilterType={Include="Include",Exclude="Exclude"}},
 RaycastParams={new=function()return {}end}}})()
local tripA="world-alpha:18:1:trip:1";local tripB="world-alpha:18:1:trip:2"
local function actor(exp,frame,phase)
 return {OwnerUserId=uid,WorldSessionId=sid,ExpeditionId=exp,FrameId=frame,Phase=phase or "Flight",Pose=CF.new()}
end
local current=actor(tripA,"GUPPY-01");local root=true
local sent,published,retired={},0,0
local c=setmetatable({O={VehicleState=function()return current end,GetVehicleRoot=function()return root and {}or nil end,RequestRemote={FireServer=function(_,p)table.insert(sent,p)end}},
 State={Phase="IDLE",ServerTime=0},Visuals={},SonarBlips={},Sequence=0,LastAimSend=-10,ControlVfx={Update=function(_,rows)assert(#rows==0)end},
 Volume={},Anchor={},Tether={},_syncPods=function()end,_syncSonar=function()end,_publish=function()published+=1 end},mod)
local n=0;local function check(x,m)assert(x,m);n+=1 end
local function dto(exp,frame,time,seq,phase)
 return {SessionId=exp,ExpeditionId=exp,FrameId=frame,ServerTime=time,Sequence=seq,Phase=phase or "IDLE",Creatures={},PodCount=0,PodCapacity=2}
end
check(c:_accept(dto(tripA,"GUPPY-01",10,0)),"actual first matched capture snapshot accepted")
c.Visuals.fish={Model={Destroy=function()retired+=1 end}}
c.SonarBlips[1]={Part={Destroy=function()retired+=1 end}}
c.Selected="fish";c.LastError="old"
current=actor(tripB,"MANTA-02")
-- Cross-remote arrival can put an old capture packet after the new vessel.
check(not c:_accept(dto(tripA,"GUPPY-01",11,19,"AIM")),"stale old trip rejected")
check(c.State.Phase=="IDLE" and c.State.SessionId==nil and c.Sequence==0 and not c.Selected and not c.LastError and retired==2,"new vehicle clears exact old creatures and sonar before packet")
check(not c:Send("Sonar") and #sent==0,"no stale request while waiting for matching repeated snapshot")
check(c:_accept(dto(tripB,"MANTA-02",11.1,0)),"repeated matching current snapshot resync")
check(c:Send("Sonar") and sent[#sent].SessionId==tripB,"manual actual current trip send")
check(not c:_accept(dto(tripB,"GUPPY-01",11.2,99)),"wrong frame denied")
local bad=dto(tripB,"MANTA-02",11.2,999);bad.WorldSessionId="wrong"
check(not c:_accept(bad),"wrong world denied")
check(c:_accept(dto(tripB,"MANTA-02",12,1)),"newer accepted current state")
check(not c:_accept(dto(tripB,"MANTA-02",11.9,0,"AIM")),"older timestamp and server sequence rejected")
check(not c:_accept(dto(tripB,"MANTA-02",12,0,"AIM")),"same-time stale sequence rejected")
check(not c:_acceptAck({SessionId=tripA,Sequence=1,Accepted=false,Reason="stale"}),"old ack ignored")
check(c:_acceptAck({SessionId=tripB,Sequence=1,Accepted=false,Reason="actual"}),"exact current ack")
check(c.LastError=="actual" and not c:_acceptAck({SessionId=tripB,Sequence=1,Accepted=false,Reason="repeat"}),"duplicate ack ignored")
-- Same native screen selection parity: invisible root ignored, real authored
-- rock still obstructs a target, same camera raw viewport coordinates.
local fish={Id="fish",Snapshot={Id="fish",Position=V.new(0,0,-20),Length=3,Claimed=false}}
c.Visuals.fish=fish;hit="Carrier"
check(c:SelectAtScreenPoint(V2.new(500,350)) and c.Selected=="fish","invisible other carrier no longer steals selection")
check(paramsObserved.FilterType=="Include" and paramsObserved.IgnoreWater==true and paramsObserved.RespectCanCollide==true and paramsObserved.FilterDescendantsInstances[1]==worldSolid and paramsObserved.FilterDescendantsInstances[2]==terrain,"native solid filter parity")
hit="Rock";c.Selected=nil
check(not c:SelectAtScreenPoint(V2.new(500,350)) and c.Selected==nil,"actual world solid still occludes selection")
hit=nil
-- Real touch coordinates are CoreUISafeInsets, not device viewport space.
-- A nonzero 11x47 inset deliberately places a different neighboring fish at
-- the same raw viewport pixel. Only the correct projection picks the touch.
local camera=ws.CurrentCamera;local screenCalls,viewportCalls=0,0
camera.WorldToViewportPoint=function(_,point)viewportCalls+=1;return V.new(500+point.X*10,350+point.Y*10,20),true end
camera.WorldToScreenPoint=function(_,point)screenCalls+=1;return V.new(489+point.X*10,303+point.Y*10,20),true end
c.Visuals.neighbor={Id="neighbor",Snapshot={Id="neighbor",Position=V.new(-1.1,-4.7,-20),Length=3,Claimed=false}}
check(c:SelectAtScreenPoint(V2.new(489,303),"CoreUI")and c.Selected=="fish"and screenCalls==2 and viewportCalls==0,"touch with inset selects actual tapped fish, not neighbor")
check(c:SelectAtScreenPoint(V2.new(489,303),"Viewport")and c.Selected=="neighbor"and viewportCalls==2,"mouse/controller viewport uses native raw coordinate")
check(c:SelectAtScreenPoint(V2.new(500,350))and c.Selected=="fish","legacy default is same viewport basis")
local selected=c.Selected;check(not c:SelectAtScreenPoint(V2.new(489,303),"Unknown")and c.Selected==selected,"unknown coordinate space fails closed")
hit="Rock";c.Selected=nil;check(not c:SelectAtScreenPoint(V2.new(489,303),"CoreUI")and c.Selected==nil,"touch projection never bypasses real world LOS")
hit=nil;c.Visuals.neighbor=nil
local aiming=dto(tripB,"MANTA-02",13,1,"AIM");aiming.LocalAim=Rules.DefaultAim("MANTA-02")
check(c:_accept(aiming),"matched aim state")
c.LastAimSend=-10
check(c:SetAim(aiming.LocalAim),"initial explicit local aim")
local at=#sent
for _=1,120 do c.LastAimSend=-10;c:AimDelta(0,0,0)end
check(#sent==at,"neutral idle pad cannot burn remote budget")
c.LastAimSend=-10;c:AimDelta(.15,0,0)
check(#sent==at+1 and sent[#sent].Action=="Aim","real changed aim sent")
-- Packet-before-vehicle legitimate new trip is not adopted from capture
-- channel alone; next repeated matching snapshot resyncs after vehicle.
local tripC="world-alpha:18:2:trip:1"
check(not c:_accept(dto(tripC,"GUPPY-01",14,0,"AIM")),"future capture waiting actual vehicle state")
current=actor(tripC,"GUPPY-01")
c:ObserveVehicle(current)
check(c.State.SessionId==nil and not c:Send("Sonar"),"actual vehicle transition eagerly clears prior aim")
check(c:_accept(dto(tripC,"GUPPY-01",14.1,0)),"actual new trip repeated state accepted")
root=false;c:ObserveVehicle(current)
check(not c:Send("Sonar") and c.State.SessionId==nil,"streamed-out physical carrier clears local capture")
root=true;check(c:_accept(dto(tripC,"GUPPY-01",14.2,0)),"actual carrier returns and repeated state resyncs")
for _,phase in ipairs({"Docking","Crash","Docked"})do
 current.Phase=phase;c:ObserveVehicle(current)
 check(not c:_accept(dto(tripC,"GUPPY-01",15,5,"TETHER")) and not c:Send("Reel",{Intent="Steady"}) and c.State.SessionId==nil,"terminal phase rejects stale capture input/visuals")
end
-- Actual accepted mount VFX asks central for the exact current module cue
-- token and vehicle on both owner and observer paths; absent/wrong gets nil.
local vfx=luau.load(fs.readFile("src/subcapture/CreatureVfxClient.luau"),{environment={game={GetService=function(_,name)return services[name]end},
 require=function(name)return assert(modules[name],name)end,Vector3=V,Vector2=V2,CFrame=CF,Color3=rb.Color3}})()
local origin=V.new(3,4,5);local localCalls,remoteCalls=0,0
local effects=setmetatable({O={
 GetControlOrigin=function(slot,owner,vid,cue)localCalls+=1;return if slot==1 and owner==uid and vid=="own-vehicle"and cue=="own-current" then origin else nil end,
 GetOtherControlOrigin=function(owner,slot,vid,cue)remoteCalls+=1;return if owner==99 and slot==2 and vid=="remote-vehicle"and cue=="remote-current"then origin else nil end,
}},vfx)
check(effects:_origin({OwnerUserId=uid,Slot=1,VehicleId="own-vehicle",Id="own-current"})==origin,"owner effect carries exact current mount token")
check(effects:_origin({OwnerUserId=uid,Slot=1,VehicleId="own-old",Id="own-current"})==nil,"owner vehicle mismatch target-only")
check(effects:_origin({OwnerUserId=99,Slot=2,VehicleId="remote-vehicle",Id="remote-current"})==origin,"observer effect carries exact accepted mount token")
check(effects:_origin({OwnerUserId=99,Slot=2,VehicleId="remote-vehicle",Id="old-cue"})==nil,"observer stale cue target-only")
check(effects:_origin({OwnerUserId=uid,Slot=1,Id="own-current"})==nil and localCalls==2 and remoteCalls==2,"missing identity does not guess source")
print("V12 actual capture client exact trip, ray, aim budget and VFX mount token boundaries:",n)
