-- Source-only exact confirmed context + arrival receipts, no actual native
-- assets or remote transport. Test existing HarborScenes semantic names.
local S=require('../src/overhaul_world/OwnerAquariumSoundPresentation')
local Scenes=require('../src/overhaul_world/HarborScenes')
local n=0
local function ck(v,label)n+=1;assert(v,label or ("case "..n))end
local function eq(a,b)ck(a==b,tostring(a).." expected "..tostring(b))end
local function fixture(enabled)
 local c={WorldSessionId="session01",OwnerUserId=17,PlotId="Plot02",PlotGeneration=3,RouteRevision=4,SourceSHA256=string.rep("a",64),LayoutSHA256=string.rep("b",64),CharacterId="character-17",Character={},FloorId="F05",ProfileRevision=12,OwnerAdmitted=true,Alive=true,StreamReady=true,ModalOpen=false}
 local t:{[string]:any}={Context=c,Shots={},ReadCount=0,Fail=false}
 local p={}
 function p:ReadCurrentContext()t.ReadCount+=1;if t.ThrowContext then error("lost context")end;return t.Context end
 function p:ReadActualHabitatCueProof(e)if t.ReassignHabitat then t.Context.PlotGeneration+=1 end;return t.Habitat end
 function p:ReadCurrentLiftContext()
  t.ReadCount+=1;if t.ThrowContext then error("lost context")end
  local l=table.clone(t.Context);local actual=t.LiftContext
  for k,v in pairs(actual)do l[k]=v end
  return l
 end
 function p:ReadActualLiftCueProof(token,k)if t.ReassignLift then t.Context.Character={}end;return t.Lift end
 function p:PlayVerifiedCue(cue,eventId,gain)if t.ThrowPlay then error("native missing")end;table.insert(t.Shots,{cue,eventId,gain});return not t.Fail end
 local function move(v,extra)local r=table.clone(v);for k,a in pairs(extra)do r[k]=a end;return r end
 t.M=move(c,{Kind="Habitat",EventId="habitat-1",Sequence=1,SubjectId="wet-habitat",SubjectGeneration=2})
 t.Habitat=move(t.M,{Confirmed=true,ActualHabitatVisible=true,StreamReady=true})
 t.Receipt={ActorId="17",Token=81,LeaseKey=table.concat({c.PlotId,c.PlotGeneration,c.RouteRevision,c.SourceSHA256,c.LayoutSHA256},"|"),OriginFloorId="F04",DestinationFloorId="F05",Phase="OpenDestination",ActualDestinationDoorOpenVerified=true,ActualDestinationDockVerified=true,ReturnOrLobby=false}
 t.Active={Token=t.Receipt.Token,LeaseKey=t.Receipt.LeaseKey,Floor="F05",Reported=true}
 t.LiftContext={ActorId="17",Token=81,LeaseKey=t.Receipt.LeaseKey,OriginFloorId="F04",DestinationFloorId="F05",ActualActorAdmitted=true}
 t.Lift=move(c,t.Receipt)
 return assert(S.new(p,{EnableSourcePresentation=enabled~=false})),t,p
end
ck(S.SourceOnly and not S.NativeActivationAllowed);eq(S.BindNative(),nil)
eq(Scenes.Shots.Habitat.Sound,"Water");eq(Scenes.Shots.Floor.Sound,"Lift")
local a,t=fixture(false);ck(not a:HandleHarborCue(t.M,"Water"));ck(not a:HandleLiftArrival(t.Receipt,t.Active));eq(t.ReadCount,0);eq(#t.Shots,0);a:Destroy()
local a,t=fixture()
ck(not a:HandleHarborCue(t.M,"Lift"));eq(t.ReadCount,0)
ck(a:HandleHarborCue(t.M,Scenes.Shots.Habitat.Sound));eq(#t.Shots,1);eq(t.Shots[1][1],"Aquarium.GalleryBubbles");eq(t.Shots[1][3],.32)
ck(not a:HandleHarborCue(t.M,"Water"));eq(#t.Shots,1)
ck(a:HandleLiftArrival(t.Receipt,t.Active));eq(#t.Shots,2);eq(t.Shots[2][1],"Lift.Arrival");eq(t.Shots[2][3],.62)
ck(not a:HandleLiftArrival(t.Receipt,t.Active));eq(#t.Shots,2)
a:Destroy();ck(not a:HandleLiftArrival(t.Receipt,t.Active));ck(not a:HandleHarborCue(t.M,"Water"))
local harborBad:{{any}}={{"Kind","Floor"},{"EventId",""},{"EventId","other"},{"Sequence",0},{"Sequence",2},{"SubjectId","different"},{"SubjectGeneration",3},{"OwnerUserId",18},{"CharacterId","old"},{"PlotId","Plot01"},{"PlotGeneration",2},{"RouteRevision",3},{"FloorId","F02"},{"ProfileRevision",13},{"WorldSessionId","old"},{"SourceSHA256",string.rep("c",64)},{"LayoutSHA256",string.rep("c",64)}}
for _,r in ipairs(harborBad)do local b,s=fixture();s.M[r[1]]=r[2];ck(not b:HandleHarborCue(s.M,"Water"));eq(#s.Shots,0)end
local receiptBad:{{any}}={{"ActorId","18"},{"Token",0},{"Token",82},{"LeaseKey","bad"},{"OriginFloorId","F05"},{"OriginFloorId","F03"},{"DestinationFloorId","F04"},{"Phase","Overlay"},{"Phase","Returning"},{"ActualDestinationDoorOpenVerified",false},{"ActualDestinationDockVerified",false},{"ReturnOrLobby",true}}
for _,r in ipairs(receiptBad)do local b,s=fixture();s.Receipt[r[1]]=r[2];ck(not b:HandleLiftArrival(s.Receipt,s.Active));eq(#s.Shots,0)end
local proofBad:{{any}}={{"ActualHabitatVisible",false},{"Confirmed",false},{"StreamReady",false},{"SubjectId","old"},{"CharacterId","old"},{"ProfileRevision",11},{"Sequence",0},{"EventId","different"},{"FloorId","F02"},{"PlotGeneration",4}}
for _,r in ipairs(proofBad)do local b,s=fixture();s.Habitat[r[1]]=r[2];ck(not b:HandleHarborCue(s.M,"Water"));eq(#s.Shots,0)end
local physicalBad:{{any}}={{"ActualDestinationDoorOpenVerified",false},{"ActualDestinationDockVerified",false},{"ReturnOrLobby",true},{"Phase","Returning"},{"Token",82},{"OriginFloorId","F03"},{"DestinationFloorId","F03"},{"ActorId","18"},{"LeaseKey","bad"},{"PlotGeneration",4},{"CharacterId","old"}}
for _,r in ipairs(physicalBad)do local b,s=fixture();s.Lift[r[1]]=r[2];ck(not b:HandleLiftArrival(s.Receipt,s.Active));eq(#s.Shots,0)end
local currentBad:{{any}}={{"FloorId","F04"},{"Alive",false},{"StreamReady",false},{"ModalOpen",true},{"OwnerUserId",18},{"CharacterId","old"},{"RouteRevision",5},{"PlotGeneration",4},{"ProfileRevision",11}}
for _,r in ipairs(currentBad)do local b,s=fixture();s.Context[r[1]]=r[2];ck(not b:HandleLiftArrival(s.Receipt,s.Active));ck(not b:HandleHarborCue(s.M,"Water"));eq(#s.Shots,0)end
local activeBad:{{any}}={{"Reported",false},{"Token",19},{"LeaseKey","old"},{"Floor","F03"}}
for _,r in ipairs(activeBad)do local b,s=fixture();s.Active[r[1]]=r[2];ck(not b:HandleLiftArrival(s.Receipt,s.Active));eq(#s.Shots,0)end
local b,s=fixture();s.ReassignHabitat=true;ck(not b:HandleHarborCue(s.M,"Water"));eq(#s.Shots,0)
local b,s=fixture();s.ReassignLift=true;ck(not b:HandleLiftArrival(s.Receipt,s.Active));eq(#s.Shots,0)
local b,s=fixture();s.ThrowContext=true;ck(not b:HandleHarborCue(s.M,"Water"));ck(not b:HandleLiftArrival(s.Receipt,s.Active));eq(#s.Shots,0)
local b,s=fixture();s.Fail=true;ck(not b:HandleHarborCue(s.M,"Water"));eq(#s.Shots,1);s.Fail=false;ck(not b:HandleHarborCue(s.M,"Water"));eq(#s.Shots,1)
local b,s=fixture();s.ThrowPlay=true;ck(not b:HandleLiftArrival(s.Receipt,s.Active));s.ThrowPlay=false;ck(not b:HandleLiftArrival(s.Receipt,s.Active));eq(#s.Shots,0)
-- New verified physical destination and actual event sequence can play again.
local b,s=fixture();ck(b:HandleLiftArrival(s.Receipt,s.Active));s.Receipt.Token=82;s.Active.Token=82;s.Lift.Token=82;s.LiftContext.Token=82;ck(b:HandleLiftArrival(s.Receipt,s.Active));eq(#s.Shots,2)
-- Public passenger is a separate actual authenticated local actor, not the
-- leased plot owner. Only their exact admission/arrival can play.
local b,s=fixture();s.Receipt.ActorId="99";s.Lift.ActorId="99";s.LiftContext.ActorId="99";s.Context.OwnerAdmitted=false;ck(b:HandleLiftArrival(s.Receipt,s.Active));ck(not b:HandleHarborCue(s.M,"Water"));eq(#s.Shots,1)
local b,s=fixture();s.LiftContext.ActualActorAdmitted=false;ck(not b:HandleLiftArrival(s.Receipt,s.Active));eq(#s.Shots,0)
local b,s=fixture();s.LiftContext.Token=82;ck(not b:HandleLiftArrival(s.Receipt,s.Active));eq(#s.Shots,0)
local b,s=fixture();s.LiftContext.ActorId="98";ck(not b:HandleLiftArrival(s.Receipt,s.Active));eq(#s.Shots,0)
-- A fresh trusted runtime/world lease may restart its token sequence.
-- A delayed old arrival remains incompatible with the current active token/lease.
do local a,t=fixture();ck(a:HandleLiftArrival(t.Receipt,t.Active));local old=table.clone(t.Receipt)
 t.Context.WorldSessionId="fresh-runtime";t.Context.PlotGeneration=4;t.Receipt.Token=1;t.Receipt.LeaseKey=table.concat({t.Context.PlotId,4,t.Context.RouteRevision,t.Context.SourceSHA256,t.Context.LayoutSHA256},"|")
 t.Active.Token=1;t.Active.LeaseKey=t.Receipt.LeaseKey;t.LiftContext.Token=1;t.LiftContext.LeaseKey=t.Receipt.LeaseKey
 t.Lift.WorldSessionId=t.Context.WorldSessionId;t.Lift.PlotGeneration=4;t.Lift.Token=1;t.Lift.LeaseKey=t.Receipt.LeaseKey
 ck(not a:HandleLiftArrival(old,t.Active));ck(a:HandleLiftArrival(t.Receipt,t.Active));ck(not a:HandleLiftArrival(t.Receipt,t.Active));eq(#t.Shots,2)
end
-- Recheck newer current profile and matching actual streamed habitat; duplicate
-- old scene event does not replay even if verified profile changed.
local b,s=fixture();s.Context.ProfileRevision=13;s.Habitat.ProfileRevision=13;ck(b:HandleHarborCue(s.M,"Water"));s.Context.ProfileRevision=14;s.Habitat.ProfileRevision=14;ck(not b:HandleHarborCue(s.M,"Water"));eq(#s.Shots,1)
-- Real existing scene timeline + real owner-confirmed camera binding, using
-- the adapter's exact PresentVerifiedCue seam. Floor's old synthetic scene
-- "Lift" signal is deliberately not a physical arrival receipt.
do
 local rb=require('@lune/roblox');local CF=rb.CFrame;local fs=require('@lune/fs')
 local code=assert(loadstring(fs.readFile('src/overhaul_world/HarborScenePresentationBinding.luau')))
 local env:{[string]:any}={script={Parent={HarborScenes='HarborScenes'}},require=function()return Scenes end,typeof=typeof}
 local e:any=setmetatable(env,{__index=getfenv()});setfenv(code,e);local Binding=code()
 local a,t,p=fixture();t.Context.OptIn=true;t.Context.ReducedMotion=false
 local start=CF.new(0,3,0);local focus=CF.new(0,2,4)
 local cam={CFrame=start,Focus=focus,CameraSubject=t.Context.Character,CameraType='Custom'}
 local lease=nil;local cc=0;local fallback=0;local f=CF.new(2,3,4);local goal=CF.new(4,3,6)
 local provider:any=p
 function provider:ReadConfirmedMoment(k)local m=table.clone(t.M);m.Confirmed=true;return if m.EventId==k then m else nil end
 function provider:ReadVerifiedAnchors(m,c)local r=table.clone(t.Context);r.SubjectId=m.SubjectId;r.SubjectGeneration=m.SubjectGeneration;r.SourceVerified=true;r.ActualVisible=true;r.StreamReady=true;r.From=f;r.To=goal;r.Focus=focus;r.ClearAnchorPairVerified=true;r.SafeFrameVerified=true;return r end
 function provider:ReadCurrentCamera()return cam end
 function provider:AcquireCameraLease(m,c)cc+=1;lease='lease-'..cc;return {Token=lease,Camera=cam}end
 function provider:CameraLeaseCurrent(token,camera)return lease==token and cam==camera end
 function provider:ReleaseCameraLease(token)if lease==token then lease=nil end end
 function provider:VerifyCameraPose()return true end
 function provider:PresentCaption()end
 function provider:PresentCaptionOnly()fallback+=1 end
 function provider:ClearOwnedPresentation()end
 function provider:PresentVerifiedCue(m,sound)a:HandleHarborCue(m,sound)end
 local b=assert(Binding.new(provider,{EnableSourcePresentation=true,Scriptable='Scriptable'}))
 local token=assert(b:Present(t.M.EventId,0));eq(#t.Shots,0);ck(b:Step(.9));eq(#t.Shots,0);ck(b:Step(1));eq(#t.Shots,1);eq(t.Shots[1][1],'Aquarium.GalleryBubbles');ck(b:Step(1.01));eq(#t.Shots,1);ck(b:Skip(token));eq(cam.CFrame,start)
 t.M.Kind='Floor';t.M.Sequence=2;t.M.EventId='floor-2';local tok=assert(b:Present(t.M.EventId,10));ck(b:Step(10.7));eq(#t.Shots,1);ck(b:Skip(tok));eq(cam.CFrame,start)
 b:Destroy()
 -- Caption fallback does not manufacture habitat audio.
 b=assert(Binding.new(provider,{EnableSourcePresentation=true,Scriptable='Scriptable'}));t.Context.ReducedMotion=true;t.M.Kind='Habitat';t.M.EventId='fallback-3';t.M.Sequence=3
 local h,why=b:Present(t.M.EventId,20);eq(h,nil);eq(why,'CaptionOnly');eq(fallback,1);eq(#t.Shots,1);b:Destroy();a:Destroy()
end
print("PASS aquarium-only confirmed habitat/arrival cue bridge",n,"checks; exact scope, physical arrival, stale/duplicate rejection and source-only disabled native")

do local a,t=fixture();t.LiftContext.LiftControllerEpoch="first-controller";t.Lift.LiftControllerEpoch="first-controller";ck(a:HandleLiftArrival(t.Receipt,t.Active))
 t.Receipt.Token=1;t.Active.Token=1;t.LiftContext.Token=1;t.Lift.Token=1
 t.LiftContext.LiftControllerEpoch="new-controller";ck(not a:HandleLiftArrival(t.Receipt,t.Active))
 t.Lift.LiftControllerEpoch="new-controller";ck(a:HandleLiftArrival(t.Receipt,t.Active));ck(not a:HandleLiftArrival(t.Receipt,t.Active));eq(#t.Shots,2)
end
