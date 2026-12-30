local M=require('../src/overhaul_world/OwnerAmbientWildlifeSoundPresentation')
local n=0;local function ck(v)n+=1;assert(v,"check "..n)end
local function fixture(on)
 local c={WorldSessionId="session",ViewerId="viewer",LocalViewId="public-view",ViewGeneration=2,SourceRevision=1,Alive=true,StreamReady=true,NoncombatPresentation=true}
 local e=table.clone(c);e.EventId="event-1";e.Sequence=1;e.PublicVisualId="visible-actual";e.PublicVisualGeneration=3;e.Confirmed=true;e.ExactSourceVerified=true;e.ActualAlreadyVisible=true;e.LargeCreatureVerified=true;e.AmbientOnly=true;e.Kind="DistantAmbientCall";e.ApprovedAmbientCall=true;e.ActualVisibleSurfaceExhale=true;e.ApprovedAirBreathing=true;e.ActualVisibleWaterPassage=true;e.ObservedAt=10
 local t:{[string]:any}={Context=c,Event=e,Now=10,Calls={}}
 local p={}
 function p:ReadCurrentWildlifeView()return t.Context end
 function p:ReadConfirmedVisibleWildlifeEvent(k)if t.Reassign then t.Context.ViewGeneration+=1 end;return t.Event end
 function p:ReadCurrentTime()return t.Now end
 function p:PlayVerifiedCue(key,event,gain)table.insert(t.Calls,{key,event,gain});return true end
 return assert(M.new(p,{EnableSourcePresentation=on~=false})),t
end
ck(M.SourceOnly and not M.NativeActivationAllowed and M.BindNative()==nil)
do local a,t=fixture(false);ck(not a:Present(t.Event.EventId));ck(#t.Calls==0)end
for kind,key in pairs({DistantAmbientCall="Wildlife.LargeDistantCall",SurfaceExhale="Wildlife.LargeCloseBreath",VisibleWaterPassage="Wildlife.LargePassingWater"})do
 local a,t=fixture();t.Event.Kind=kind;ck(a:Present(t.Event.EventId));ck(t.Calls[1][1]==key);ck(not a:Present(t.Event.EventId));ck(#t.Calls==1);a:Destroy();ck(not a:Present(t.Event.EventId))
end
local deny:{{any}}={{"Kind","Attack"},{"Kind","warning"},{"Confirmed",false},{"ExactSourceVerified",false},{"ActualAlreadyVisible",false},{"StreamReady",false},{"LargeCreatureVerified",false},{"NoncombatPresentation",false},{"AmbientOnly",false},{"ApprovedAmbientCall",false},{"WorldSessionId","stale"},{"ViewGeneration",1},{"ViewerId","other"},{"SourceRevision",2},{"ObservedAt",8},{"ObservedAt",11},{"PublicVisualId",""},{"PublicVisualGeneration",0},{"EventId","old"},{"Sequence",0}}
for _,r in ipairs(deny)do local a,t=fixture();t.Event[r[1]]=r[2];ck(not a:Present("event-1"));ck(#t.Calls==0)end
do local a,t=fixture();t.Event.Kind="SurfaceExhale";t.Event.ApprovedAirBreathing=false;ck(not a:Present("event-1"));t.Event.ApprovedAirBreathing=true;t.Event.ActualVisibleSurfaceExhale=false;ck(not a:Present("event-1"));ck(#t.Calls==0)end
do local a,t=fixture();t.Event.Kind="VisibleWaterPassage";t.Event.ActualVisibleWaterPassage=false;ck(not a:Present("event-1"));ck(#t.Calls==0)end
do local a,t=fixture();t.Reassign=true;ck(not a:Present("event-1"));ck(#t.Calls==0)end
do local a,t=fixture();ck(a:Present("event-1"));t.Event.Sequence=2;t.Event.EventId="event-2";t.Now=11;t.Event.ObservedAt=11;ck(not a:Present("event-2"));t.Now=20;t.Event.ObservedAt=20;ck(not a:Present("event-2"));t.Event.Sequence=3;t.Event.EventId="event-3";ck(a:Present("event-3"));ck(#t.Calls==2)end
print("PASS owner large wildlife local ambient source bridge",n,"checks; verified actual visible noncombat presentation only, no native activation or hidden directional cue")
