-- Actual HarborScenes source plus a source-shaped trusted current owner/anchor/
-- camera adapter. No Studio, native remotes, camera bootstrap or fake assets.
local rb=require('@lune/roblox');local CF=rb.CFrame;local fs=require('@lune/fs');local Scenes=require('../src/overhaul_world/HarborScenes')
local code=assert(loadstring(fs.readFile('src/overhaul_world/HarborScenePresentationBinding.luau')))
local env:{[string]:any}={script={Parent={HarborScenes='HarborScenes'}},require=function()return Scenes end,typeof=typeof}
local dynamicEnvironment:any=setmetatable(env,{__index=getfenv()});setfenv(code,dynamicEnvironment);local M=code()
local n=0;local function ck(v,l)n+=1;assert(v,l or ('check '..n))end;local function eq(a,b,l)ck(a==b,(l or '')..' expected '..tostring(b)..' got '..tostring(a))end
local keys={'WorldSessionId','OwnerUserId','PlotId','PlotGeneration','RouteRevision','SourceSHA256','LayoutSHA256','CharacterId','ProfileRevision','FloorId'}
local start=CF.new(1,2,3);local startFocus=CF.new(1,2,-3);local from=CF.new(4,5,6);local to=CF.new(7,8,9);local focus=CF.new(1,2,2)
local function fixture(opt)
 local actor={};local c={WorldSessionId='session-1',OwnerUserId=7,PlotId='Plot03',PlotGeneration=4,RouteRevision=8,SourceSHA256=string.rep('a',64),LayoutSHA256=string.rep('b',64),CharacterId='character-7',Character=actor,FloorId='F01',ProfileRevision=15,OwnerAdmitted=true,Alive=true,ModalOpen=false,StreamReady=true,OptIn=true,ReducedMotion=false}
 local state:{[string]:any}={Cam={CFrame=start,Focus=startFocus,CameraSubject=actor,CameraType='Custom',FieldOfView=77},CurrentLease=nil,Seq=0,Acquire=0,Release=0,Fallback=0,Clear=0,Cue=0,Inline=0,Caption=0,Reads=0,Events={},Current=c,Anchors=true,Pose=true,LeaseCurrent=true,Faults={}}
 local p={};local function scopeCopy(x)local r={};for _,k in ipairs(keys)do r[k]=x[k]end;return r end
 function p:ReadCurrentContext()state.Reads+=1;if state.Faults.Context then error('context fault')end;return state.Current end
 function p:ReadConfirmedMoment(eventId)if state.OnReadMoment then state.OnReadMoment()end;return state.Events[eventId]end
 function p:ReadVerifiedAnchors(e,ctx)
  if state.OnReadAnchor then state.OnReadAnchor()end;if not state.Anchors then return nil end
  local r=scopeCopy(ctx);r.SubjectId=e.SubjectId;r.SubjectGeneration=e.SubjectGeneration;r.SourceVerified=true;r.ActualVisible=true;r.StreamReady=true;r.From=from;r.To=to;r.Focus=focus;r.ClearAnchorPairVerified=true;r.SafeFrameVerified=true;r.InlineVerified=true;r.InlineSubject={};for k,v in pairs(state.AnchorOverrides or{})do r[k]=v end
  return r
 end
 function p:ReadCurrentCamera()return state.Cam end
 function p:AcquireCameraLease(e,ctx)state.Acquire+=1;if state.Faults.Acquire then return nil end;local l={Token='lease-'..state.Acquire,Camera=state.Cam};state.CurrentLease=l;if state.OnAcquire then state.OnAcquire()end;return l end
 function p:CameraLeaseCurrent(token,cam)return state.LeaseCurrent and state.CurrentLease~=nil and state.CurrentLease.Token==token and state.CurrentLease.Camera==cam and state.Cam==cam end
 function p:ReleaseCameraLease(token,cam)state.Release+=1;if state.CurrentLease and state.CurrentLease.Token==token and state.CurrentLease.Camera==cam then state.CurrentLease=nil end end
 function p:VerifyCameraPose(e,ctx,pose,fo,d)if state.Faults.Pose then error('pose fault')end;if state.OnPose then state.OnPose()end;return state.Pose and fo==focus and typeof(pose)=='CFrame'end
 function p:PresentCaption(e,text)state.Caption+=1;state.LastCaption=text end
 function p:PresentCaptionOnly(e,text)state.Fallback+=1;state.LastFallback=text end
 function p:PresentVerifiedCue()state.Cue+=1 end
 function p:PresentVerifiedInline(e,subject,t,b)state.Inline+=1;if state.OnInline then state.OnInline()end end
 function p:ClearOwnedPresentation(e)state.Clear+=1;if state.Faults.Clear then error('clear fault')end end
 function state:newMoment(kind,overrides)
  self.Seq+=1;local e=scopeCopy(self.Current);e.EventId='moment-'..self.Seq;e.Sequence=self.Seq;e.Kind=kind;e.SubjectId='subject-'..kind;e.SubjectGeneration=3;e.Confirmed=true;for k,v in pairs(overrides or{})do e[k]=v end;self.Events[e.EventId]=e;return e.EventId
 end
 local b=assert(M.new(p,{EnableSourcePresentation=opt~=false,Scriptable='Scriptable'}));return b,state,p
end
local function restored(s,cam)
 cam=cam or s.Cam;eq(cam.CFrame,start);eq(cam.Focus,startFocus);eq(cam.CameraType,'Custom');eq(cam.CameraSubject,s.Current.Character);eq(cam.FieldOfView,77)
end
ck(M.SourceOnly and not M.NativeActivationAllowed);eq(M.BindNative(),nil)
local disabled,ds=fixture(false);eq(disabled:Present(ds:newMoment('Welcome'),0),nil);eq(ds.Reads,0);eq(ds.Acquire,0);eq(ds.Fallback,0);disabled:Destroy()
-- Exact five existing timeline durations, verified actual camera anchors and inline.
for kind,shot in pairs(Scenes.Shots)do
 local b,s=fixture();local event=s:newMoment(kind);local h,why=b:Present(event,0);ck(h,why);eq(why,'Playing')
 if shot.Inline then eq(s.Acquire,0);restored(s);ck(s.Inline>0)else eq(s.Acquire,1);eq(s.Cam.CameraType,'Scriptable');eq(s.Cam.CFrame,from);eq(s.Cam.Focus,focus)end
 ck(b:Step(shot.At));eq(s.LastCaption,shot.Text);eq(s.Cue,1);ck(b:Step(shot.At+.01));eq(s.Cue,1);ck(b:Step(shot.Duration-.01));ck(not b:Step(shot.Duration));restored(s);eq(s.Release,if shot.Inline then 0 else 1);eq(s.Clear,1);ck(not b:Skip(h));eq(b:Present(event,shot.Duration+1),nil);eq(b:Present(s:newMoment(kind),shot.Duration+2),nil);b:Destroy()
end
-- Duplicate event or another same-kind confirmation must not stop a current shot.
local b,s=fixture();local h=assert(b:Present(s:newMoment('Welcome'),0));eq(b:Present(s:newMoment('Welcome'),.1),nil);ck(b:Step(.2));eq(s.Release,0);local h2=assert(b:Present(s:newMoment('Floor'),1));ck(not b:Skip(h));ck(not b:Step(9)) -- elapsed beyond duration
restored(s);eq(s.Release,2);eq(s.Clear,2);b:Destroy()
-- Stale/mismatched/unknown read-only moments never touch camera or captions.
for _,bad in ipairs({{OwnerUserId=8},{PlotGeneration=3},{RouteRevision=7},{SourceSHA256=string.rep('c',64)},{LayoutSHA256=string.rep('c',64)},{CharacterId='old'},{FloorId='F02'},{ProfileRevision=14},{Confirmed=false},{Kind='Unknown'},{SubjectId='bad space'},{SubjectGeneration=0},{Sequence=0}})do
 local x,t=fixture();eq(x:Present(t:newMoment('Welcome',bad),0),nil);eq(t.Acquire,0);eq(t.Fallback,0);restored(t);x:Destroy()
end
-- Caption-only when actual anchors/streaming/camera/opt-in/reduced-motion are
-- unavailable; never manufacture camera transforms or mark absent fish visible.
local setups={function(t)t.Current.ReducedMotion=true end,function(t)t.Current.OptIn=false end,function(t)t.Current.StreamReady=false end,function(t)t.Anchors=false end,function(t)t.Faults.Acquire=true end,function(t)t.AnchorOverrides={SubjectGeneration=2}end,function(t)t.AnchorOverrides={ActualVisible=false}end,function(t)t.AnchorOverrides={SafeFrameVerified=false}end,function(t)t.AnchorOverrides={Focus='not-cframe'}end}
for _,setup in ipairs(setups)do local x,t=fixture();setup(t);local h,r=x:Present(t:newMoment('Welcome'),0);eq(h,nil);eq(r,'CaptionOnly');eq(t.Fallback,1);eq(t.LastFallback,Scenes.Shots.Welcome.Text);restored(t);eq(x:Present(t:newMoment('Welcome'),1),nil);eq(t.Fallback,1);x:Destroy()end
-- Hidden inline research uses existing once-only fallback with zero camera lease.
local x,t=fixture();t.AnchorOverrides={InlineVerified=false};eq(x:Present(t:newMoment('Research'),0),nil);eq(t.Fallback,1);eq(t.Acquire,0);restored(t);x:Destroy()
-- Skip, lost actual anchors, current owner invalidation, stream loss, camera
-- lease failure, input preference/modal/death/respawn, and provider faults.
for _,setup in ipairs({function(t)t.Anchors=false end,function(t)t.Current.StreamReady=false end,function(t)t.Current.ModalOpen=true end,function(t)t.Current.Alive=false end,function(t)t.Current.PlotGeneration+=1 end,function(t)t.Current.RouteRevision+=1 end,function(t)t.Current.FloorId='F02'end,function(t)t.Current.ProfileRevision-=1 end,function(t)t.Pose=false end,function(t)t.Faults.Pose=true end,function(t)t.Faults.Context=true end})do
 local a,z=fixture();local token=assert(a:Present(z:newMoment('Exhibit'),0));setup(z);ck(not a:Step(1));restored(z);eq(z.Release,1);ck(not a:Skip(token));a:Destroy()
end
local a,z=fixture();local token=assert(a:Present(z:newMoment('Exhibit'),0));ck(a:Step(.4));ck(a:Skip(token));restored(z);eq(z.Release,1);ck(not a:Skip(token));a:Destroy()
-- External camera ownership takes priority. A prior token cannot restore the
-- externally commandeered camera's new CFrame/type/focus/subject.
local a,z=fixture();local token=assert(a:Present(z:newMoment('Welcome'),0));z.LeaseCurrent=false;z.Cam.CFrame=CF.new(99,9,9);z.Cam.Focus=CF.new(98,8,8);z.Cam.CameraType='External';z.Cam.CameraSubject='external';ck(not a:Step(.5));eq(z.Cam.CFrame,CF.new(99,9,9));eq(z.Cam.Focus,CF.new(98,8,8));eq(z.Cam.CameraType,'External');eq(z.Cam.CameraSubject,'external');eq(z.Release,1);a:Destroy()
local aa,zz=fixture();local h3=assert(aa:Present(zz:newMoment('Welcome'),0));local old=zz.Cam;zz.Cam={CFrame=CF.new(8,9,10),Focus=CF.new(9,8,7),CameraType='New',CameraSubject='new',FieldOfView=60};ck(not aa:Step(.5));eq(zz.Cam.CameraType,'New');eq(zz.Cam.CFrame,CF.new(8,9,10));eq(old.CameraType,'Scriptable');eq(zz.Release,1);aa:Destroy()
-- Provider cleanup fault cannot trap camera, same scope allows newer profile
-- with verified current anchors; old owner/session event cannot reset new.
local k,u=fixture();local q=assert(k:Present(u:newMoment('Habitat'),0));u.Current.ProfileRevision+=1;ck(k:Step(.5));u.Faults.Clear=true;ck(k:Skip(q));restored(u);eq(u.Release,1);k:Destroy()
local f,g=fixture();local p=assert(f:Present(g:newMoment('Welcome'),0));local oldEvent=g:newMoment('Floor');g.Current.WorldSessionId='session-2';g.Current.PlotGeneration+=1;eq(f:Present(oldEvent,1),nil);restored(g);ck(not f:Skip(p));local p2=assert(f:Present(g:newMoment('Welcome'),2));ck(f:Skip(p2));restored(g);f:Destroy()
-- Explicit preference revocation stops active timelines immediately; initial
-- opt-out remains one caption, and mandatory non-optional Exhibit/Research
-- keep their original behavior when only the optional scene preference changes.
local badOptions:{any}={true,false,1,'invalid',function()end}
for _,bad in ipairs(badOptions)do local ok,result,why=pcall(M.new,{},bad);ck(ok);eq(result,nil);eq(why,'InvalidPresentationOptions')end
for _,kind in ipairs({'Welcome','Floor','Habitat'})do
 local a,s=fixture();local h=assert(a:Present(s:newMoment(kind),0));ck(a:Step(.2));s.Current.OptIn=false;ck(not a:Step(.4));restored(s);eq(s.Release,1);eq(s.Clear,1);eq(s.Cue,0);ck(not a:Skip(h));ck(not a:Step(.5));a:Destroy()
end
for kind,shot in pairs(Scenes.Shots)do
 local a,s=fixture();local h=assert(a:Present(s:newMoment(kind),0));s.Current.ReducedMotion=true;ck(not a:Step(.12));restored(s);eq(s.Release,if shot.Inline then 0 else 1);eq(s.Clear,1);ck(not a:Skip(h));a:Destroy()
end
for _,kind in ipairs({'Exhibit','Research'})do
 local a,s=fixture();local h=assert(a:Present(s:newMoment(kind),0));s.Current.OptIn=false;ck(a:Step(.2));ck(a:Skip(h));restored(s);a:Destroy()
end
-- Live preference change during resolving/lease callbacks: before mode
-- writes -> one honest caption fallback (never abandon acquired camera).
for _,setup in ipairs({
 function(s)s.OnReadMoment=function()s.Current.OptIn=false end end,
 function(s)s.OnReadAnchor=function()s.Current.OptIn=false end end,
 function(s)s.OnAcquire=function()s.Current.ReducedMotion=true end end,
})do
 local a,s=fixture();setup(s);local h,why=a:Present(s:newMoment('Welcome'),0);eq(h,nil);eq(why,'CaptionOnly');eq(s.Fallback,1);restored(s);eq(s.Release,s.Acquire);eq(s.Cue,0);a:Destroy()
end
do local a,s=fixture();local h=assert(a:Present(s:newMoment('Exhibit'),0));s.OnPose=function()s.Current.ReducedMotion=true end;ck(not a:Step(.4));restored(s);eq(s.Release,1);eq(s.Clear,1);eq(s.Cue,0);ck(not a:Skip(h));a:Destroy()end
do local a,s=fixture();local h=assert(a:Present(s:newMoment('Research'),0));s.OnInline=function()s.Current.ReducedMotion=true end;ck(not a:Step(.2));restored(s);eq(s.Release,0);eq(s.Clear,1);eq(s.Cue,0);ck(not a:Skip(h));a:Destroy()end
print('PASS HarborScenes owner-confirmed presentation binding',n,'checks; exact five timelines, current anchor/lease/FOV/Focus restoration, once-only safe caption fallback; no native bootstrap')
