--!nonstrict
-- Owner-scoped presentation-only bridge to existing HarborScenes timelines.
-- No game boot, input lock, remote, native binding or invented anchor positions.
-- A future trusted adapter must supply confirmed owner moments, exact current
-- visibly streamed anchors and exclusive camera leases. Source preview disabled
-- unless explicitly requested; native commissioning always remains disabled.
local offlineRequire:any=require
local Scenes=if script and script.Parent then require(script.Parent.HarborScenes)else offlineRequire('./HarborScenes')
local M={SourceOnly=true,NativeActivationAllowed=false};local B={};B.__index=B
local function finite(v)return type(v)=='number'and v==v and v>-math.huge and v<math.huge end
local function int(v,min)return finite(v)and v%1==0 and v>=min and v<=9007199254740991 end
local function id(v,max)return type(v)=='string'and #v>0 and #v<=max and v:match('^[%w_:%-%.]+$')~=nil end
local function hash(v)return type(v)=='string'and #v==64 and v:match('^[a-f0-9]+$')~=nil end
local scopeKeys={'WorldSessionId','OwnerUserId','PlotId','PlotGeneration','RouteRevision','SourceSHA256','LayoutSHA256','CharacterId','FloorId'}
local function scope(x)
 if type(x)~='table'or not id(x.WorldSessionId,128)or not int(x.OwnerUserId,1)or type(x.PlotId)~='string'or not x.PlotId:match('^Plot0[1-6]$')or not int(x.PlotGeneration,1)or not int(x.RouteRevision,0)or not hash(x.SourceSHA256)or not hash(x.LayoutSHA256)or not id(x.CharacterId,128)or type(x.FloorId)~='string'or not x.FloorId:match('^F0[1-5]$')or not int(x.ProfileRevision,0)then return nil end
 local r={ProfileRevision=x.ProfileRevision};for _,k in ipairs(scopeKeys)do r[k]=x[k]end;return r
end
local function same(a,b)
 if not a or not b then return false end;for _,k in ipairs(scopeKeys)do if a[k]~=b[k]then return false end end;return true
end
local function motionAllowed(c,kind)
 local optional=kind=='Welcome'or kind=='Floor'or kind=='Habitat'
 return c~=nil and not c.ReducedMotion and (not optional or c.OptIn)
end
local function sessionKey(s)return table.concat({s.WorldSessionId,tostring(s.OwnerUserId),s.PlotId,tostring(s.PlotGeneration),s.CharacterId},'|')end
local function cf(x)
 if typeof(x)~='CFrame'then return false end
 local values={x:GetComponents()};for _,v in ipairs(values)do if not finite(v)then return false end end;return #values==12
end
local function call(p,key,...)
 local f=p[key];if type(f)~='function'then return false,nil end;return pcall(f,p,...)
end
local function yes(p,key,...)local ok,v=call(p,key,...);return ok and v==true end
local function current(p)
 local ok,x=call(p,'ReadCurrentContext');local s=if ok then scope(x)else nil
 if not s or x.OwnerAdmitted~=true or x.Alive~=true or x.ModalOpen~=false or x.Character==nil then return nil end
 s.Character=x.Character;s.StreamReady=x.StreamReady==true;s.ReducedMotion=x.ReducedMotion==true;s.OptIn=x.OptIn==true;return s
end
local function moment(p,eventId,c)
 local ok,x=call(p,'ReadConfirmedMoment',eventId);local s=if ok then scope(x)else nil
 if not s or not same(s,c)or s.ProfileRevision~=c.ProfileRevision or x.Confirmed~=true or x.EventId~=eventId or not int(x.Sequence,1)or not Scenes.Shots[x.Kind]or not id(x.SubjectId,128)or not int(x.SubjectGeneration,1)then return nil end
 s.EventId=eventId;s.Sequence=x.Sequence;s.Kind=x.Kind;s.SubjectId=x.SubjectId;s.SubjectGeneration=x.SubjectGeneration;s.Character=c.Character;return s
end
local function anchor(p,r,c)
 if not c.StreamReady then return nil end
 local ok,x=call(p,'ReadVerifiedAnchors',r.Moment,c);local s=if ok then scope(x)else nil
 if not s or not same(s,c)or s.ProfileRevision~=c.ProfileRevision or x.SourceVerified~=true or x.ActualVisible~=true or x.StreamReady~=true or x.SubjectId~=r.Moment.SubjectId or x.SubjectGeneration~=r.Moment.SubjectGeneration then return nil end
 if Scenes.Shots[r.Moment.Kind].Inline then
  if x.InlineVerified~=true or x.InlineSubject==nil then return nil end
  return {InlineSubject=x.InlineSubject}
 end
 if not cf(x.From)or not cf(x.To)or not cf(x.Focus)or x.ClearAnchorPairVerified~=true or x.SafeFrameVerified~=true then return nil end
 return {From=x.From,To=x.To,Focus=x.Focus}
end
function B:currentRun(r)
 if self.Run~=r then return nil end
 local c=current(self.Provider)
 if not same(c,r.Moment)or c.Character~=r.Moment.Character or c.ProfileRevision<r.Moment.ProfileRevision then return nil end
 return c
end
function B:motionRun(r)
 local c=self:currentRun(r)
 return if motionAllowed(c,r.Moment.Kind)then c else nil
end
function B:leaseCurrent(r)
 if not r.Lease then return false end
 local ok,cam=call(self.Provider,'ReadCurrentCamera');if not ok or cam~=r.Lease.Camera then return false end
 return yes(self.Provider,'CameraLeaseCurrent',r.Lease.Token,r.Lease.Camera,r.Moment)
end
function B:release(r)
 if not r or r.Released then return end;r.Released=true
 if r.Lease then
  -- Never overwrite a replacement/current camera after another owner acquires it.
  -- HarborScenes itself restores CFrame/Subject/Type through the guarded proxy.
  if self:leaseCurrent(r) and r.StartFocus then pcall(function()r.Lease.Camera.Focus=r.StartFocus end)end
  call(self.Provider,'ReleaseCameraLease',r.Lease.Token,r.Lease.Camera,r.Moment)
  r.Lease=nil
 end
end
function B:acquire(r,c)
 local ok,l=call(self.Provider,'AcquireCameraLease',r.Moment,c)
 if not ok or type(l)~='table'or not id(l.Token,128)or l.Camera==nil then return false end
 r.Lease={Token=l.Token,Camera=l.Camera};local latest=self:motionRun(r)
 if not latest or not self:leaseCurrent(r)then self:release(r);return false end
 local got,start,focus=pcall(function()return l.Camera.CFrame,l.Camera.Focus end)
 if not got or not cf(start)or not cf(focus)then self:release(r);return false end
 r.StartCFrame=start;r.StartFocus=focus
 -- Guard every read/write: a prior scene token must never restore a newer
 -- owner's camera after a current-camera/lease change. No input/FOV changes.
 r.Proxy=setmetatable({}, {__index=function(_,k)
  if k=='CFrame'or k=='CameraType'or k=='CameraSubject'then return l.Camera[k]end;return nil
 end,__newindex=function(_,k,v)
  if not self:leaseCurrent(r)then return end
  if k=='CFrame'or k=='CameraType'or k=='CameraSubject'then
   l.Camera[k]=v
   if k=='CFrame'then
    local focusValue=if v==r.StartCFrame then r.StartFocus elseif r.Anchor then r.Anchor.Focus else nil
    if cf(focusValue)then l.Camera.Focus=focusValue end
   end
  end
 end})
 return true
end
function M.new(provider,opts)
 if type(provider)~='table'then return nil,'MissingPresentationProvider'end
 if opts~=nil and type(opts)~='table'then return nil,'InvalidPresentationOptions'end
 opts=opts or {};local self=setmetatable({Provider=provider,Enabled=opts.EnableSourcePresentation==true,Run=nil,Session=nil,Highest=0,SeenKinds={},Destroyed=false},B)
 local adapter={scriptable=opts.Scriptable or Enum.CameraType.Scriptable}
 adapter.valid=function(owner,character)local r=self.Run;return r~=nil and r.Moment.OwnerUserId==owner and r.Moment.Character==character and (if r.CaptionOnly then self:currentRun(r)~=nil else self:motionRun(r)~=nil)end
 adapter.camera=function()local r=self.Run;return if r and self:leaseCurrent(r)then r.Proxy else nil end
 adapter.resolve=function(def,owner)
  local r=self.Run;if not r or r.Moment.OwnerUserId~=owner then return nil end
  local c=self:motionRun(r);local a=if c then anchor(provider,r,c)else nil;if not a or not self:motionRun(r)then return nil end
  r.Anchor=a
  -- Research is inline only. Return the verified inline subject (not made-up
  -- world CFrames) because HarborScenes only uses anchor presence inline.
  if def.Inline then return a.InlineSubject,a.InlineSubject end
  return a.From,a.To
 end
 adapter.clearSight=function(pose,def)local r=self.Run;local c=if r then self:motionRun(r)else nil;return r~=nil and c~=nil and self:leaseCurrent(r)and cf(pose)and yes(provider,'VerifyCameraPose',r.Moment,c,pose,r.Anchor.Focus,def)and self:motionRun(r)~=nil end
 adapter.caption=function(text)local r=self.Run;if r and self:motionRun(r)then call(provider,'PresentCaption',r.Moment,text)end end
 adapter.toast=function(text)local r=self.Run;if r and self:currentRun(r)and not r.FallbackPresented then r.FallbackPresented=true;call(provider,'PresentCaptionOnly',r.Moment,text)end end
 adapter.inline=function(travel,back)local r=self.Run;if r and self:motionRun(r)and r.Anchor and r.Anchor.InlineSubject then call(provider,'PresentVerifiedInline',r.Moment,r.Anchor.InlineSubject,travel,back)end end
 adapter.cue=function(sound,actor,gesture)local r=self.Run;if r and self:motionRun(r)then call(provider,'PresentVerifiedCue',r.Moment,sound,actor,gesture)end end
 adapter.clear=function(key)local r=self.Run;if r and r.Moment.Kind==key then call(provider,'ClearOwnedPresentation',r.Moment);self:release(r)end end
 self.Driver=Scenes.new(adapter);return self
end
function B:stop()
 local r=self.Run;if not r then return false end
 if r.Token then self.Driver.skip(r.Token)end;self:release(r);self.Run=nil;return true
end
function B:Present(eventId,now)
 if self.Destroyed or not self.Enabled or not id(eventId,128)or not finite(now)then return nil,'PresentationDisabledOrInvalid'end
 local c=current(self.Provider);if not c then self:stop();return nil,'OwnerContextUnavailable'end
 local key=sessionKey(c)
 if self.Session~=key then self:stop();self.Driver.close();self.Session=key;self.Highest=0;table.clear(self.SeenKinds)end
 local e=moment(self.Provider,eventId,c);if not e or e.Sequence<=self.Highest then return nil,'UnverifiedOrStaleMoment'end
 local latest=current(self.Provider);if not same(latest,c)or latest.Character~=c.Character or latest.ProfileRevision~=c.ProfileRevision then return nil,'OwnerContextChanged'end
 self.Highest=e.Sequence
 if self.SeenKinds[e.Kind]then return nil,'AlreadyPresentedOrUnavailable'end
 self.SeenKinds[e.Kind]=true;self:stop();local r:any={Moment=e};self.Run=r
 local def=Scenes.Shots[e.Kind];local reduced=not motionAllowed(latest,e.Kind)
 if not reduced then r.Anchor=anchor(self.Provider,r,latest);if not r.Anchor or not self:motionRun(r)then reduced=true end end
 if not reduced and not def.Inline and not self:acquire(r,latest)then reduced=true end
 -- Preference can change while the trusted provider yields on an anchor or
 -- camera lease. Recheck before any camera-mode write, but allow the existing
 -- single caption fallback for a still-current owner who opted out.
 if not self:motionRun(r)then reduced=true end
 r.CaptionOnly=reduced
 if reduced and r.Lease then self:release(r)end
 -- Existing driver owns durations, easing, skip, once-per-scene and teardown.
 local token=self.Driver.begin(e.Kind,e.OwnerUserId,e.Character,now,reduced)
 if not token then self:release(r);self.Run=nil;return nil,if r.FallbackPresented then 'CaptionOnly'else 'AlreadyPresentedOrUnavailable'end
 r.Token=token;return token,'Playing'
end
function B:Step(now)
 if self.Destroyed or not self.Enabled then return false end
 local r=self.Run;if not r or not r.Token then return false end
 -- Stop immediately when a live preference revokes camera/inline motion.
 -- Restoration stays guarded by the camera lease, NOT the now-revoked
 -- preference, so the old camera type, subject, pose and focus are restored.
 if not self:motionRun(r)then self:stop();return false end
 if not self.Driver.tick(r.Token,now)then self:release(r);if self.Run==r then self.Run=nil end;return false end
 -- A provider callback may change preferences during this frame.
 if not self:motionRun(r)then self:stop();return false end
 return true
end
function B:Skip(token)
 local r=self.Run;if self.Destroyed or not r or token~=r.Token then return false end
 return self:stop()
end
function B:Destroy()
 if self.Destroyed then return end;self:stop();self.Driver.close();self.Destroyed=true;self.Enabled=false;self.Provider={}
end
function M.BindNative()return nil,'verified-native-owner-event-and-camera-anchor-commissioning-required'end
return table.freeze(M)
