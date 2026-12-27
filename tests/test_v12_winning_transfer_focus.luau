-- Full actual client visual source with native-shaped model/clock/ray inputs
-- and actual server-created claim DTOs. Model pivot adapter records actual
-- CFrame output; no native rendering/Studio claim.
local fs=require("@lune/fs");local luau=require("@lune/luau");local rb=require("@lune/roblox")
local V,V2,CF=rb.Vector3,rb.Vector2,rb.CFrame
CFrame,Vector3,Instance=rb.CFrame,rb.Vector3,rb.Instance
local Capture=require("../src/subcapture/CaptureRules")
local Catalog=require("../src/subcapture/CreatureCatalog")
local Creature=require("../src/subcapture/CreatureRules")
local Reaction=require("../src/subcapture/CreatureReactionVfxRules")
local Timing=require("../src/subcapture/CreatureVfxTiming")
local Pods=require("../src/submarine/SubmarinePodPresentation")
local Rig=require("../src/submarine/SubmarineVisualRig")
local actualMotion=require("../src/subcapture/CreatureMotion")
local n=0;local function check(ok,msg)n+=1;assert(ok,msg)end
local function eq(a,b,msg)check(a==b,(msg or "equal")..": "..tostring(a).." vs "..tostring(b))end
local now=1800000000;local uid=18;local sid="world-test";local trip="accepted-trip";local carId="actual-vehicle"
local motionState=nil;local rayCount=0;local block=nil;local onScreen=true
local motion={Apply=function(...)motionState=select(5,...);return actualMotion.Apply(...)end,Reset=actualMotion.Reset}
local namespace={WaitForChild=function(_,name)return name end}
local player={UserId=uid,GetAttribute=function()return nil end}
local world={Name="WorldCollision"};local terrain={Name="Terrain"}
local camera={CFrame=CF.new(0,-8,5),ViewportSize=V2.new(1000,700)}
function camera:WorldToViewportPoint(p)return V.new(500,350,20),onScreen end
local ws={CurrentCamera=camera}
function ws:GetAttribute(k)return if k=="TT_V12WorldSessionId"then sid else nil end
function ws:GetServerTimeNow()return now end
function ws:FindFirstChild(name)return if name=="TempestTideV12World"then world else nil end
function ws:FindFirstChildOfClass(name)return if name=="Terrain"then terrain else nil end
function ws:Raycast(origin,direction,params)
 rayCount+=1
 assert(params.FilterType=="Include"and params.IgnoreWater==true and params.RespectCanCollide==true)
 assert(params.FilterDescendantsInstances[1]==world and params.FilterDescendantsInstances[2]==terrain)
 if block=="Any"or block=="Actor"and (origin-camera.CFrame.Position).Magnitude>.1 then return {Distance=.2,Instance=world}end
 return nil
end
local modules={AquariumCatalog=require("../src/aquarium/AquariumCatalog"),VisualFrustum=require("../src/overhaul_world/VisualFrustum"),CaptureRules=Capture,CreatureCatalog=Catalog,CreatureArtTemplates=require("../src/subcapture/CreatureArtTemplates"),CreatureMotion=motion,CreatureVfxClient={},CreatureReactionVfxClient={},CreatureReactionVfxRules=Reaction,CreatureVfxTiming=Timing,ArcadeControlRules=require("../src/subcapture/ArcadeControlRules"),SubmarinePodPresentation=Pods}
local services={ReplicatedStorage={WaitForChild=function()return namespace end},RunService={},Workspace=ws,UserInputService={},GuiService={ReducedMotionEnabled=false},Players={LocalPlayer=player}}
local Client=luau.load(fs.readFile("src/subcapture/SubCaptureClient.luau"),{environment={
 game={GetService=function(_,name)return services[name]end},require=function(name)return assert(modules[name],name)end,
 Vector3=V,Vector2=V2,CFrame=CF,Color3=rb.Color3,Enum={RaycastFilterType={Include="Include"}},
 RaycastParams={new=function()return {}end}}})()
local nativeFolder=rb.Instance.new("Folder")
local function carrier(frame,owner,vehicle,exp)
 local model=rb.Instance.new("Model");model.Name="ActualCarrier";model.Parent=nativeFolder
 model:SetAttribute("TT_V12FrameId",frame);model:SetAttribute("TT_V12OwnerUserId",owner);model:SetAttribute("TT_V12VehicleId",vehicle)
 model:SetAttribute("TT_V12VisualExpeditionId",exp);model:SetAttribute("TT_V12Phase","Capture")
 local root=rb.Instance.new("Part");root.Name="SubRoot";root.CFrame=CF.new(0,-12,0);root.Parent=model
 -- Real exact artist manifest socket positions, not invented pod waypoint.
 local data=Rig.Get(frame)
 for name,node in pairs(data.Nodes)do if name:match("_SpecimenCenter$")then local a=rb.Instance.new("Attachment");a.Name=name;a.CFrame=node.IdleRoot;a.Parent=root end end
 return model,root
end
local model,root=carrier("GUPPY-01",uid,carId,trip)
local actor={OwnerUserId=uid,VehicleId=carId,Generation=1,FrameId="GUPPY-01",Phase="Capture",Pose=root.CFrame,WorldSessionId=sid,ExpeditionId=trip}
local markerCalls=0;local markerWindow=nil;local markerProgress=0;local rows={}
local folder={Name="ActualClientFolder"};local sent={}
local c=setmetatable({O={VehicleState=function()return actor end,GetVehicleRoot=function()return root end,
 GetCaptureMarkers=function(r,vehicleId,owner)
  markerCalls+=1
  assert(r.Parent:GetAttribute("TT_V12VehicleId")==vehicleId and r.Parent:GetAttribute("TT_V12OwnerUserId")==owner)
  local frame=r.Parent:GetAttribute("TT_V12FrameId");local d=Rig.Get(frame)
  local contact=Rig.Compose(d,Rig.Preset(d,"Closed")).CaptureContact
  return {CaptureContact=r.CFrame*contact,DualNet=false,Phase="RETRIEVING",At=markerWindow.At,EndsAt=markerWindow.Ends,Progress=markerProgress}
 end,RequestRemote={FireServer=function(_,p)table.insert(sent,p)end}},
 State={},Visuals={},Folder=folder,RemoteRoots={},PodVisuals={},SonarBlips={},SnapRing={{},{},{},{},{},{}},GuideRing={},SonarRing={},
 Volume={},Anchor={},Tether={},Selected=nil,Sequence=0,ObservedExpedition=trip,SeenCaptureReceipts={},
 ControlVfx={Update=function()end},
 EncounterVfx={Update=function(_,r)rows=r end,Clear=function()end},
 _syncPods=function()end,_syncSonar=function()end,_publish=function()end},Client)
local function createFish(id,species,pos)
 return Creature.New({Id=id,SpeciesId=species,ZoneId=if species=="MIREMAW"then "DeepGrotto"else "SunlitShelf",Position=pos,Center=pos,HalfExtents=V.new(100,50,100),SizeClass="Standard",Seed=7},now)
end
local function visual(e)
 local backing=rb.Instance.new("Model");backing.Parent=nativeFolder
 local part=rb.Instance.new("Part");part.Parent=backing;part.Transparency=0;part.LocalTransparencyModifier=0
 local wrapper={Parent=folder,Pose=CF.new(e.Position)}
 function wrapper:PivotTo(cf)self.Pose=cf;part.CFrame=cf end
 function wrapper:GetPivot()return self.Pose end
 function wrapper:Destroy()self.Parent=nil;backing:Destroy()end
 local x={Model=wrapper,Parts={part},Template=true,Highlight={},MotionPhase=0,LOD=0,Snapshot=Creature.Snapshot(e),LastSeen=now}
 c.Visuals[e.Id]=x;return x,part
end
local function setState(e,phase)
 local snap=Creature.Snapshot(e)
 c.State={ServerTime=now,Phase=phase,FrameId=actor.FrameId,SessionId=actor.ExpeditionId,ExpeditionId=actor.ExpeditionId,
  WorldSessionId=sid,Sequence=0,Target=snap,PodCount=0,PodCapacity=3,LargePodCount=0,LargePodCapacity=1}
 local x=c.Visuals[e.Id];x.Snapshot=snap;x.LastSeen=now
end
local fish=createFish("actual-fish","PEBBLEFIN",V.new(1,-12,-13))
local x,part=visual(fish)
check(Creature.Claim(fish,"actual-token",uid,now,nil,"Stabilizing",carId,trip,"GUPPY-01"))
for i=1,40 do now+=.1;setState(fish,"CHALLENGE");c:_draw()
 eq(x.DisplayedPosition,fish.Position,"stabilized reserved fish stays actual visible position")
 eq(part.LocalTransparencyModifier,0,"stabilization never hides fish")
 check(motionState~="CAPTURE"and c.LastClaimMarker==nil and x.ClaimMarker==nil,"no pre-win capture motion or pin")
end
eq(markerCalls,0,"no marker query before true win")
check(c.ReceiptCue==nil and #rows==0,"no success cue during challenge")
-- Actual input whitelist is preserved, not a cosmetic grant.
c.State.Challenge={Id="challenge-1"}
check(c:Send("ChallengeHold",{ChallengeId="challenge-1",Held=true}))
eq(sent[#sent].ChallengeId,"challenge-1");eq(sent[#sent].Held,true)
local sends=#sent
check(not c:Send("ChallengeHold",{ChallengeId="wrong",Held=true}))
check(not c:Send("ChallengeHold",{ChallengeId="challenge-1",Held=true,Win=true}))
check(not c:Send("ChallengeHold",{ChallengeId="challenge-1",Held="true"}))
check(not c:Send("Grab",{}))
eq(#sent,sends,"malformed/extra/outside challenge input not sent")
-- Real server win flips stage and only now defines fresh transfer window.
local at=now;local ends=at+.65
check(Creature.BeginRetrieve(fish,"actual-token",uid,at,ends,carId,trip,"GUPPY-01"))
markerWindow={At=at,Ends=ends}
now=at+.15;markerProgress=.23;setState(fish,"RETRIEVING");c:_draw()
check(markerCalls==1 and x.ClaimMarker and c.LastClaimMarker==x.ClaimMarker,"real accepted transfer pins exact pod only now")
eq(motionState,"CAPTURE");check(part.LocalTransparencyModifier<.05,"grip initially remains visible")
local oldPin=x.ClaimMarker
local contact=root.CFrame*Rig.Compose(Rig.Get("GUPPY-01"),Rig.Preset(Rig.Get("GUPPY-01"),"Closed")).CaptureContact
local podPose=Pods.MarkerPose(root,oldPin.Slot)
now=at+.36;markerProgress=.58;setState(fish,"RETRIEVING");c:_draw()
check((x.DisplayedPosition-contact.Position).Magnitude<.001,"actual composed artist grip, not guessed pod")
check((x.DisplayedPosition-podPose.Position).Magnitude>5,"no full fish lerp across hull toward rear pod")
check(c.ReceiptCue==nil,"still no durable success from transfer")
-- Missing/replaced carrier must not repin to a new socket.
local originalRoot=root
local replacement,newRoot=carrier("GUPPY-01",uid,"different-vehicle",trip)
root=newRoot;local oldCalls=markerCalls;now=at+.46;markerProgress=.72;setState(fish,"RETRIEVING");c:_draw()
eq(markerCalls,oldCalls,"wrong replacement never queries marker")
eq(x.ClaimMarker,oldPin,"no re-pin on replacement vehicle")
eq(x.DisplayedPosition,fish.Position,"missing exact current rig no invented path")
root=originalRoot
-- Remote observer exact expedition is also required.
local remoteModel,remoteRoot=carrier("GUPPY-01",99,"remote-carrier","different-trip")
local remote=createFish("remote-fish","PEBBLEFIN",V.new(4,-12,-12))
local rem=visual(remote)
check(Creature.Claim(remote,"remote-token",99,at,ends,"Retrieving","remote-carrier","remote-trip","GUPPY-01"))
c.RemoteRoots[99]=remoteRoot
now=at+.48;setState(fish,"RETRIEVING");rem.Snapshot=Creature.Snapshot(remote);oldCalls=markerCalls;c:_draw()
check(rem.ClaimMarker==nil,"same remote carrier but unknown/old expedition no pin")
remoteModel:SetAttribute("TT_V12VisualExpeditionId","remote-trip")
now=at+.50;setState(fish,"RETRIEVING");c:_draw()
check(rem.ClaimMarker and rem.ClaimMarker.Root==remoteRoot,"fresh actual remote claim identity allows only exact current root")
-- Legitimate stage finishes only as provisional fade; result receipt path
-- remains existing separate durable pod marker gate.
now=ends;markerProgress=1;setState(fish,"RETRIEVING");c:_draw()
check(part.LocalTransparencyModifier>.99 and c.ReceiptCue==nil,"transfer end hides provisional fish, no success cue")
-- A failed/released fish is visible again at exact server location.
rem.Model:Destroy();c.Visuals[remote.Id]=nil
check(Creature.Release(fish,"actual-token",now+.1))
now+=.1;setState(fish,"MISSED");c:_draw()
eq(x.DisplayedPosition,fish.Position);eq(part.LocalTransparencyModifier,0);check(x.ClaimMarker==nil and motionState~="CAPTURE","released ordinary visual never retains capture motion")
x.Model:Destroy();c.Visuals={};c.LastClaimMarker=nil
-- Giant final accepted containment stays where the 60-stud creature is,
-- never drags the entire mesh through the actual carrier toward its capsule.
model,root=carrier("KRAKEN-04",uid,"kraken-actual",trip)
actor.VehicleId="kraken-actual";actor.FrameId="KRAKEN-04";actor.Pose=root.CFrame
local giant=createFish("real-giant","MIREMAW",V.new(0,-14,-18));giant.BossProgress=2
local gx,gp=visual(giant);at=now;ends=at+1.1;markerWindow={At=at,Ends=ends}
check(Creature.Claim(giant,"giant-token",uid,at,ends,"Retrieving",actor.VehicleId,trip,actor.FrameId))
for i=1,12 do now=at+1.1*i/12;markerProgress=i/12;setState(giant,"RETRIEVING")
 gx.Snapshot.AnchorPoint=giant.Position+V.new(0,2,0);c:_draw()
 eq(gx.DisplayedPosition,giant.Position,"giant contained/faded at true target; no hull clipping path")
end
check(gx.ClaimMarker and gx.ClaimMarker.Slot=="Boss"and gp.LocalTransparencyModifier>.99 and c.ReceiptCue==nil,"exact future durable capsule, no provisional reward")
gx.Model:Destroy();c.Visuals={};c.LastClaimMarker=nil
-- Explicit visible focus: only actual manual pick with actual model and
-- both world rays, freshness, exact accepted actor range and no claim.
model,root=carrier("GUPPY-01",uid,carId,trip)
actor.VehicleId=carId;actor.FrameId="GUPPY-01";actor.Pose=root.CFrame;actor.Phase="Flight"
model:SetAttribute("TT_V12Phase","Flight")
fish=createFish("manual-fish","PEBBLEFIN",V.new(1,-12,-12));x,part=visual(fish)
setState(fish,"IDLE");c.Selected=fish.Id
local function pick()
 onScreen=true;block=nil;part.LocalTransparencyModifier=0
 x.Snapshot.Claimed=false;x.LastSeen=now;c.State.ServerTime=now
 check(c:SelectAtScreenPoint(V2.new(500,350),"Viewport"),"manual actual screen selection")
end
eq(c:GetVisibleFocus(),nil,"automatic selected field alone never acquires focus")
pick();local rays=rayCount
local focus=c:GetVisibleFocus(true)
check(focus and focus.Id==fish.Id and focus.Visible and focus.Eligible and focus.Position==fish.Position,"exact actual visible explicit focus")
eq(rayCount-rays,2,"camera and actor world rays only")
local serial=focus.SelectionSerial
rays=rayCount;eq(c:GetVisibleFocus(false),nil,"settings/manual opt-out retires token");eq(rayCount,rays,"disabled focus performs no rays")
eq(c:GetVisibleFocus(true),nil,"reenable cannot resurrect old click")
pick();focus=c:GetVisibleFocus(true);check(focus and focus.SelectionSerial>serial)
block="Actor";eq(c:GetVisibleFocus(true),nil,"visible screen but actor behind authorized world solid never focuses")
block=nil;eq(c:GetVisibleFocus(true),nil,"loss requires a new explicit choice")
pick();onScreen=false;eq(c:GetVisibleFocus(true),nil,"offscreen retires")
pick();now+=.46;eq(c:GetVisibleFocus(true),nil,"stale snapshot retires");x.LastSeen=now;c.State.ServerTime=now
eq(c:GetVisibleFocus(true),nil,"fresh reappearance does not resurrect")
pick();part.LocalTransparencyModifier=1;eq(c:GetVisibleFocus(true),nil,"actual hidden fish never focus")
pick();x.Snapshot.Claimed=true;eq(c:GetVisibleFocus(true),nil,"exclusive other or local claim is not eligible manual focus")
pick();actor.Generation=2;eq(c:GetVisibleFocus(true),nil,"actual replacement generation no old token")
actor.Generation=1;pick();x.Model.Pose=CF.new(0,-12,-90);eq(c:GetVisibleFocus(true),nil,"actual display outside range cannot focus")
x.Model.Pose=CF.new(fish.Position);pick();check(c:GetVisibleFocus(true)~=nil,"new real manual selection after range returns")
nativeFolder:Destroy()
print("V12 actual client winning transfer + explicit visible focus: "..n.." checks")
