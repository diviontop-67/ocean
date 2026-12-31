--!nonstrict
-- Narrow local aquarium-only presentation adapter. Only existing verified
-- native audio provider may eventually play a cue. No automatic binding,
-- remote, loop, native asset ID, gameplay action or shared controller edit.
local M={SourceOnly=true,NativeActivationAllowed=false}
local A={};A.__index=A
local scopeKeys={"WorldSessionId","OwnerUserId","PlotId","PlotGeneration","RouteRevision","SourceSHA256","LayoutSHA256","CharacterId","FloorId"}
local function int(x,lo)return type(x)=="number"and x==x and x%1==0 and x>=lo and x<=9007199254740991 end
local function id(x,max)return type(x)=="string"and #x>0 and #x<=max and x:match("^[%w_:%-%.]+$")~=nil end
local function hash(x)return type(x)=="string"and #x==64 and x:match("^[a-f0-9]+$")~=nil end
local function floor(x)return type(x)=="string"and x:match("^F0[1-5]$")~=nil end
local function call(p,k,...)
 local fn=p[k];if type(fn)~="function"then return nil end
 local ok,v=pcall(fn,p,...);return if ok then v else nil
end
local function scope(x)
 if type(x)~="table"or not id(x.WorldSessionId,128)or not int(x.OwnerUserId,1)or not id(x.PlotId,32)or not x.PlotId:match("^Plot0[1-6]$")or not int(x.PlotGeneration,1)or not int(x.RouteRevision,0)or not hash(x.SourceSHA256)or not hash(x.LayoutSHA256)or not id(x.CharacterId,128)or not floor(x.FloorId)or not int(x.ProfileRevision,0)then return nil end
 local s={ProfileRevision=x.ProfileRevision,Character=x.Character};for _,k in ipairs(scopeKeys)do s[k]=x[k]end;return s
end
local function same(a,b)
 if not a or not b then return false end
 for _,k in ipairs(scopeKeys)do if a[k]~=b[k]then return false end end
 return a.Character~=nil and a.Character==b.Character and a.ProfileRevision==b.ProfileRevision
end
local function current(p)
 local c=call(p,"ReadCurrentContext");local s=scope(c)
 if not s or c.OwnerAdmitted~=true or c.Alive~=true or c.StreamReady~=true or c.ModalOpen~=false or s.Character==nil then return nil end
 return s
end
local function leaseKey(s)return table.concat({s.PlotId,tostring(s.PlotGeneration),tostring(s.RouteRevision),s.SourceSHA256,s.LayoutSHA256},"|")end
local function session(s)return table.concat({s.WorldSessionId,tostring(s.OwnerUserId),s.PlotId,tostring(s.PlotGeneration),s.CharacterId},"|")end
local function currentLift(p,r)
 local c=call(p,"ReadCurrentLiftContext");local s=scope(c)
 if not s or c.ActualActorAdmitted~=true or c.Alive~=true or c.StreamReady~=true or c.ModalOpen~=false or s.Character==nil or c.ActorId~=r.ActorId or c.Token~=r.Token or c.LeaseKey~=r.LeaseKey or c.OriginFloorId~=r.OriginFloorId or c.DestinationFloorId~=r.DestinationFloorId or s.FloorId~=r.DestinationFloorId or leaseKey(s)~=r.LeaseKey then return nil end
 if c.LiftControllerEpoch~=nil and not id(c.LiftControllerEpoch,128)then return nil end
 s.LiftControllerEpoch=c.LiftControllerEpoch
 return s
end
local function validHabitat(p,m,c)
 local v=call(p,"ReadActualHabitatCueProof",m.EventId);local s=scope(v)
 return same(c,s)and v.EventId==m.EventId and v.Sequence==m.Sequence and v.SubjectId==m.SubjectId and v.SubjectGeneration==m.SubjectGeneration and v.Confirmed==true and v.ActualHabitatVisible==true and v.StreamReady==true
end
function M.new(provider,opts)
 if type(provider)~="table"or type(provider.ReadCurrentContext)~="function"or type(provider.ReadCurrentLiftContext)~="function"or type(provider.ReadActualHabitatCueProof)~="function"or type(provider.ReadActualLiftCueProof)~="function"or type(provider.PlayVerifiedCue)~="function"then return nil,"MissingVerifiedSoundProvider"end
 return setmetatable({Provider=provider,Enabled=type(opts)=="table"and opts.EnableSourcePresentation==true,Destroyed=false,HabitatSession=nil,HighestHabitat=0,LiftSession=nil,HighestLift=0},A)
end
-- Actual HarborScenePresentationBinding's PresentVerifiedCue callback may call
-- this ONLY for its existing Habitat "Water" semantic slot. The separate
-- continuous Aquarium region ambience is deliberately never touched.
function A:HandleHarborCue(m,sound)
 if not self.Enabled or self.Destroyed or sound~="Water"or type(m)~="table"or m.Kind~="Habitat"or not id(m.EventId,128)or not int(m.Sequence,1)or not id(m.SubjectId,128)or not int(m.SubjectGeneration,1)then return false end
 local c=current(self.Provider);local ms=scope(m)
 if not c or not ms or ms.ProfileRevision>c.ProfileRevision then return false end
 -- HarborScenes permits a newer profile revision while the same verified
 -- scene/character is current; anchor/cue proof must match this fresh revision.
 ms.ProfileRevision=c.ProfileRevision
 if not same(c,ms)or not validHabitat(self.Provider,m,c)or not same(c,current(self.Provider))then return false end
 local k=session(c)
 if self.HabitatSession~=k then self.HabitatSession=k;self.HighestHabitat=0 end
 if m.Sequence<=self.HighestHabitat then return false end
 self.HighestHabitat=m.Sequence
 -- Let the existing verified, bounded audio player decide missing assets,
 -- ranking, user volume and actual playback; never retry a consumed event.
 return call(self.Provider,"PlayVerifiedCue","Aquarium.GalleryBubbles","Habitat:"..k..":"..m.EventId,.32)==true
end
-- Caller must be the trusted authenticated arrival receipt bridge, NOT the
-- overlay, ETA, loading callback or input handler. Active is the actual accepted
-- streaming client record, never locally fabricated from this receipt.
function A:HandleLiftArrival(r,active)
 if not self.Enabled or self.Destroyed or type(r)~="table"or type(active)~="table"or not id(r.ActorId,128)or not int(r.Token,1)or r.Token~=active.Token or type(r.LeaseKey)~="string"or #r.LeaseKey>512 or r.LeaseKey~=active.LeaseKey or not floor(r.OriginFloorId)or not floor(r.DestinationFloorId)or r.OriginFloorId==r.DestinationFloorId or r.DestinationFloorId~=active.Floor or active.Reported~=true or r.Phase~="OpenDestination"or r.ActualDestinationDoorOpenVerified~=true or r.ActualDestinationDockVerified~=true or r.ReturnOrLobby~=false then return false end
 local c=currentLift(self.Provider,r);if not c then return false end
 local v=call(self.Provider,"ReadActualLiftCueProof",r.Token,r.LeaseKey);local s=scope(v)
 if not same(c,s)or v.ActorId~=r.ActorId or v.Token~=r.Token or v.LeaseKey~=r.LeaseKey or v.OriginFloorId~=r.OriginFloorId or v.DestinationFloorId~=r.DestinationFloorId or v.Phase~="OpenDestination"or v.ActualDestinationDoorOpenVerified~=true or v.ActualDestinationDockVerified~=true or v.ReturnOrLobby~=false or v.LiftControllerEpoch~=c.LiftControllerEpoch then return false end
 local fresh=currentLift(self.Provider,r);if not same(c,fresh)or fresh.LiftControllerEpoch~=c.LiftControllerEpoch then return false end
 -- Current actual actor/world/source lease is verified before accepting a new
 -- transport epoch. A new controller can restart tokens; old receipts still
 -- fail exact current active/token/lease/actual opening checks.
 local epoch=if c.LiftControllerEpoch then "epoch:"..c.LiftControllerEpoch else "legacy"
 local k=session(c).."|"..r.ActorId.."|"..r.LeaseKey.."|"..epoch
 if self.LiftSession~=k then self.LiftSession=k;self.HighestLift=0 end
 if r.Token<=self.HighestLift then return false end
 self.HighestLift=r.Token
 return call(self.Provider,"PlayVerifiedCue","Lift.Arrival","LiftArrival:"..epoch..":"..r.LeaseKey..":"..r.Token..":"..r.ActorId,.62)==true
end
function A:Destroy()self.Destroyed=true;self.Provider={}end
function M.BindNative()return nil,"trusted-native-sound-template-and-actual-arrival-commissioning-required"end
return table.freeze(M)
