--!nonstrict
-- Noncombat, local audible presentation only. No position, target/ping,
-- creature behavior, state mutation, timer, remote or native activation.
local M={SourceOnly=true,NativeActivationAllowed=false};local A={};A.__index=A
local cues={DistantAmbientCall={"Wildlife.LargeDistantCall",.42},SurfaceExhale={"Wildlife.LargeCloseBreath",.45},VisibleWaterPassage={"Wildlife.LargePassingWater",.50}}
local function id(x)return type(x)=="string"and #x>0 and #x<=128 and x:match("^[%w_:%-%.]+$")~=nil end
local function finite(x)return type(x)=="number"and x==x and math.abs(x)<math.huge end
local function int(x)return finite(x)and x%1==0 and x>=1 and x<=9007199254740991 end
local function call(p,k,...)
 local f=p[k];if type(f)~="function"then return nil end
 local ok,v=pcall(f,p,...);return if ok then v else nil
end
local function context(p)
 local v=call(p,"ReadCurrentWildlifeView")
 if type(v)~="table"or not id(v.WorldSessionId)or not id(v.ViewerId)or not id(v.LocalViewId)or not int(v.ViewGeneration)or not int(v.SourceRevision)or v.Alive~=true or v.StreamReady~=true or v.NoncombatPresentation~=true then return nil end
 return {WorldSessionId=v.WorldSessionId,ViewerId=v.ViewerId,LocalViewId=v.LocalViewId,ViewGeneration=v.ViewGeneration,SourceRevision=v.SourceRevision}
end
local function matches(a,b)
 if not a or type(b)~="table"then return false end
 for k,v in pairs(a)do if b[k]~=v then return false end end;return true
end
function M.new(p,opts)
 if type(p)~="table"or type(p.ReadCurrentWildlifeView)~="function"or type(p.ReadConfirmedVisibleWildlifeEvent)~="function"or type(p.ReadCurrentTime)~="function"or type(p.PlayVerifiedCue)~="function"then return nil,"MissingVerifiedWildlifePresentationProvider"end
 return setmetatable({Provider=p,Enabled=type(opts)=="table"and opts.EnableSourcePresentation==true,Destroyed=false,View=nil,Highest=0,LastPlayed=-math.huge},A)
end
function A:Present(eventId)
 if not self.Enabled or self.Destroyed or not id(eventId)then return false end
 local c=context(self.Provider);if not c then return false end
 local e=call(self.Provider,"ReadConfirmedVisibleWildlifeEvent",eventId)
 if not matches(c,e)or e.EventId~=eventId or not id(e.PublicVisualId)or not int(e.PublicVisualGeneration)or not int(e.Sequence)or e.Confirmed~=true or e.ExactSourceVerified~=true or e.ActualAlreadyVisible~=true or e.StreamReady~=true or e.LargeCreatureVerified~=true or e.NoncombatPresentation~=true or e.AmbientOnly~=true then return false end
 local cue=cues[e.Kind];if not cue then return false end
 if e.Kind=="DistantAmbientCall"and e.ApprovedAmbientCall~=true or e.Kind=="SurfaceExhale"and(e.ApprovedAirBreathing~=true or e.ActualVisibleSurfaceExhale~=true)or e.Kind=="VisibleWaterPassage"and e.ActualVisibleWaterPassage~=true then return false end
 local now=call(self.Provider,"ReadCurrentTime")
 if not finite(now)or not finite(e.ObservedAt)or now<e.ObservedAt or now-e.ObservedAt>.8 or not matches(c,context(self.Provider))then return false end
 local key=table.concat({c.WorldSessionId,c.ViewerId,c.LocalViewId,c.ViewGeneration,c.SourceRevision},"|")
 if self.View~=key then self.View=key;self.Highest=0 end
 if e.Sequence<=self.Highest then return false end;self.Highest=e.Sequence
 -- One accepted latest event, shared gap through view changes; no scan,
 -- synthetic repetition, post-stream backlog, or hidden audio location.
 if now-self.LastPlayed<8 then return false end
 self.LastPlayed=now
 return call(self.Provider,"PlayVerifiedCue",cue[1],"WildlifeAmbient:"..key..":"..e.EventId,cue[2])==true
end
function A:Destroy()self.Destroyed=true;self.Provider={}end
function M.BindNative()return nil,"exact-native-visible-noncombat-presentation-and-audio-commissioning-required"end
return table.freeze(M)
