--!nonstrict
-- Actual typed future visitor source for larger independent same-place floors.
-- No active Roblox NPC/controller binding or fake vertical position lerp.
local V={}
V.NativeReleaseAllowed=false
local MAX_STEPS,MAX_ANCHORS,MAX_EDGES,MAX_TOURS=96,128,256,12
local F={F01=true,F02=true,F03=true,F04=true,F05=true}
local function finite(v)return type(v)=="number" and v==v and math.abs(v)<math.huge end
-- All deadlines use one monotonically rebased trusted clock per controller.
-- If the raw clock epoch moves backward, keep elapsed time already observed
-- and resume from its new epoch. The rollback itself contributes no time;
-- actual arrival/recovery proof remains the only authorization.
local function monotonicClock(self,raw)
 local offset=self.ClockOffset or 0
 if self.ClockRaw~=nil and raw<self.ClockRaw then offset=self.ClockNow-raw end
 local now=raw+offset
 if not finite(offset)or not finite(now)then return nil end
 if self.ClockNow~=nil then now=math.max(now,self.ClockNow)end
 self.ClockRaw=raw;self.ClockOffset=offset;self.ClockNow=now;return now
end
local function int(v)return finite(v)and v>=0 and v%1==0 and v<2^53 end
local function id(v)return type(v)=="string"and #v>0 and #v<=128 and not string.find(v,"|",1,true)end
local function sha(v)return type(v)=="string"and #v==64 and string.match(v,"^[a-f0-9]+$")~=nil end
local function array(t,max)
 if type(t)~="table"or #t<1 or #t>max then return false end
 local n=0;for k in pairs(t)do if not int(k)or k<1 or k>#t then return false end;n+=1 end;return n==#t
end
local function lk(c)
 if type(c)~="table"or not id(c.PlotId)or not int(c.OwnerUserId)or c.OwnerUserId<=0 or not int(c.PlotGeneration)or not int(c.RouteRevision)or not sha(c.SourceSHA256)or not sha(c.LayoutSHA256)or not sha(c.PhysicalRouteProofSHA256)then return nil end
 return table.concat({tostring(c.OwnerUserId),c.PlotId,tostring(c.PlotGeneration),tostring(c.RouteRevision),c.SourceSHA256,c.LayoutSHA256,c.PhysicalRouteProofSHA256},"|")
end
local function pos(p)
 return type(p)=="table"and finite(p.X)and finite(p.Y)and finite(p.Z)
end
local function validFloor(c,f)
 local x=type(c.Floors)=="table"and c.Floors[f]
 if not F[f]or type(x)~="table"or x.Accessible~=true or x.PublicOpen~=true or x.PhysicalRouteVerified~=true or not id(x.ZoneId)or not finite(x.DeckY)or not id(x.ArrivalAnchorId)or type(x.Anchors)~="table"or type(x.Edges)~="table"then return nil end
 return x
end
local function anchor(c,f,a)
 local z=validFloor(c,f);local p=z and z.Anchors[a]
 if not id(a)or type(p)~="table"or not id(p.ProofId)or not pos(p.Position)or math.abs(p.Position.Y-z.DeckY)>.05 or p.SupportVerified~=true then return nil end
 return p,z
end
local function edge(c,f,a,b,pid)
 local p,z=anchor(c,f,a);local q=anchor(c,f,b)
 if not p or not q or not id(pid)then return nil end
 local map=z.Edges;local r=map[pid]
 if type(r)~="table"or r.PhysicalProofVerified~=true or r.NoBuildRequired~=true or not finite(r.MinClearance)or r.MinClearance<3-1e-5 or not finite(r.Length)or r.Length<=0 or r.Length>500 then return nil end
 if not ((r.From==a and r.To==b)or (r.Bidirectional==true and r.From==b and r.To==a))then return nil end
 return r
end
local function boundedGraph(c)
 if type(c.Floors)~="table"then return false end
 local seen={};local count=0
 for f,z in pairs(c.Floors)do
  if not F[f]or type(z)~="table"or not id(z.ZoneId)or seen[z.ZoneId]then return false end;seen[z.ZoneId]=true;count+=1
  if count>5 or type(z.Anchors)~="table"or type(z.Edges)~="table"then return false end
  local n,m=0,0;for k in pairs(z.Anchors)do n+=1;if not id(k)or n>MAX_ANCHORS then return false end end;for k in pairs(z.Edges)do m+=1;if not id(k)or m>MAX_EDGES then return false end end
 end
 return count>0
end
-- Accept ONLY provider-built immutable geometry proof and actual current
-- owner/public availability. The graph is not supplied by a client. All
-- Walks are same-floor actual proven six-wide links, never a vertical lerp.
function V.ValidateTour(c,tour)
 local lease=lk(c)
 if not lease or c.TrustedActualRouteGraph~=true or c.ActualAvailabilityLeaseVerified~=true or not int(c.ProfileRevision)or c.PublicAdmissionVerified~=true or c.ExactActorAdmissionVerified~=true or not id(c.ActorId)or not boundedGraph(c)or not array(tour,MAX_STEPS)then return nil,"unverified-tour-context"end
 local steps={};local floor=c.StartFloor;local at=c.StartAnchorId;local cabin=nil;local exterior=c.StartOutside==true
 if exterior then if c.ExteriorPairedEntryVerified~=true or not id(c.ExteriorZoneId)or not id(c.ExteriorAnchorId)or at~=c.ExteriorAnchorId then return nil,"unverified-exterior-entry"end;floor=nil
 else if not anchor(c,floor,at)then return nil,"unverified-start-anchor"end end
 for i,raw in ipairs(tour)do
  if type(raw)~="table"then return nil,"bad-step"end
  local kind=raw.Kind;local s={Kind=kind,Index=i,Timeout=20}
  if kind=="PairedLobbyEnter" then
   local z=validFloor(c,"F01")
   if not exterior or cabin or c.ExteriorPairedEntryVerified~=true or not z or raw.ToAnchor~=z.FrontArrivalAnchorId or not anchor(c,"F01",raw.ToAnchor)or raw.ProofId~=c.EntryPairProofId then return nil,"invalid-paired-entry"end
   s.FromZoneId=c.ExteriorZoneId;s.ToZoneId=z.ZoneId;s.ToFloor="F01";s.ToAnchor=raw.ToAnchor;s.ProofId=raw.ProofId;s.Timeout=12;floor="F01";at=raw.ToAnchor;exterior=false
  elseif kind=="Walk"then
   if exterior or cabin or raw.FloorId~=floor or raw.FromAnchor~=at then return nil,"invalid-walk-state"end
   local e=edge(c,floor,at,raw.ToAnchor,raw.ProofId);if not e then return nil,"unproven-walk-edge"end
   s.FloorId=floor;s.ZoneId=c.Floors[floor].ZoneId;s.FromAnchor=at;s.ToAnchor=raw.ToAnchor;s.ProofId=raw.ProofId;s.Timeout=math.min(180,math.max(12,e.Length/2+12));at=raw.ToAnchor
  elseif kind=="Inspect"then
   local e=type(c.Exhibits)=="table"and c.Exhibits[raw.ExhibitId]
   if exterior or cabin or raw.FloorId~=floor or raw.AnchorId~=at or not id(raw.ExhibitId)or type(e)~="table"or e.Available~=true or e.FloorId~=floor or e.AnchorId~=at or e.PhysicalViewVerified~=true or e.EffectiveOwnedOrPublic~=true or raw.ProofId~=e.ProofId then return nil,"unverified-inspection"end
   s.FloorId=floor;s.ZoneId=c.Floors[floor].ZoneId;s.ToAnchor=at;s.ExhibitId=raw.ExhibitId;s.ProofId=raw.ProofId;s.Dwell=math.clamp(finite(raw.Dwell)and raw.Dwell or 3,1.5,6);s.Timeout=s.Dwell+8
  elseif kind=="Board"then
   local z=validFloor(c,floor);local target=validFloor(c,raw.ToFloor)
   if exterior or cabin or not z or not target or floor==raw.ToFloor or raw.FromFloor~=floor or at~=z.ArrivalAnchorId or raw.ProofId~=z.PhysicalLiftDockProofId or c.PhysicalLiftCommissioned~=true then return nil,"unverified-board"end
   s.FromFloor=floor;s.ToFloor=raw.ToFloor;s.FromZoneId=z.ZoneId;s.ToZoneId=target.ZoneId;s.FromAnchor=at;s.ProofId=raw.ProofId;s.Timeout=30;cabin={From=floor,To=raw.ToFloor,Ridden=false};at=nil
  elseif kind=="Ride"then
   if not cabin or cabin.Ridden or raw.FromFloor~=cabin.From or raw.ToFloor~=cabin.To or raw.ProofId~=c.PhysicalLiftRouteProofId then return nil,"invalid-typed-ride"end
   s.FromFloor=cabin.From;s.ToFloor=cabin.To;s.FromZoneId=c.Floors[cabin.From].ZoneId;s.ToZoneId=c.Floors[cabin.To].ZoneId;s.ProofId=raw.ProofId;s.Timeout=60;cabin.Ridden=true
  elseif kind=="Exit"then
   local z=validFloor(c,raw.FloorId)
   if not cabin or not cabin.Ridden or not z or raw.FloorId~=cabin.To or raw.ToAnchor~=z.ArrivalAnchorId or raw.ProofId~=z.PhysicalLiftDockProofId or not anchor(c,raw.FloorId,raw.ToAnchor)then return nil,"invalid-typed-exit"end
   s.ToFloor=cabin.To;s.ToZoneId=z.ZoneId;s.ToAnchor=raw.ToAnchor;s.ProofId=raw.ProofId;s.Timeout=20;floor=cabin.To;at=raw.ToAnchor;cabin=nil
  elseif kind=="PairedLobbyExit"then
   local z=validFloor(c,"F01")
   if exterior or cabin or floor~="F01"or not z or at~=z.FrontArrivalAnchorId or c.ExteriorPairedEntryVerified~=true or raw.ProofId~=c.EntryPairProofId or raw.ToAnchor~=c.ExteriorAnchorId then return nil,"invalid-paired-exit"end
   s.FromFloor="F01";s.FromZoneId=z.ZoneId;s.ToZoneId=c.ExteriorZoneId;s.ToAnchor=c.ExteriorAnchorId;s.ProofId=raw.ProofId;s.Timeout=12;floor=nil;at=raw.ToAnchor;exterior=true
  else return nil,"unknown-step"end
  if not id(s.ProofId)then return nil,"missing-step-proof"end
  steps[i]=s
 end
 if cabin or not exterior or steps[#steps].Kind~="PairedLobbyExit"then return nil,"tour-must-return-via-protected-exterior"end
 return {ActorId=c.ActorId,OwnerUserId=c.OwnerUserId,AdmissionProfileRevision=c.ProfileRevision,PlotId=c.PlotId,LeaseKey=lease,Steps=steps,PhysicalRouteProofSHA256=c.PhysicalRouteProofSHA256,SourceOnly=true},"ok"
end
-- Bounded deterministic path selection over the supplied exact trusted
-- graph only. No pathfinding through player geometry, no novel direct
-- shortcut, and no cross-floor interpolation. Each exact split edge
-- carries its actual parent edge support/clearance proof.
local function appendWalk(out,c,f,a,b)
 if a==b then return true end
 local z=validFloor(c,f);if not z or not anchor(c,f,a)or not anchor(c,f,b)then return false end
 local edges={};for pid in pairs(z.Edges)do edges[#edges+1]=pid end;table.sort(edges)
 local queue={a};local head=1;local from={};local seen={[a]=true}
 while head<=#queue and head<=MAX_ANCHORS do
  local u=queue[head];head+=1
  if u==b then break end
  for _,pid in ipairs(edges)do
   local r=z.Edges[pid];local v=if type(r)=="table"and r.From==u then r.To elseif type(r)=="table"and r.Bidirectional==true and r.To==u then r.From else nil
   if v and not seen[v]and edge(c,f,u,v,pid)then seen[v]=true;from[v]={Anchor=u,ProofId=pid};queue[#queue+1]=v end
  end
 end
 if not seen[b]then return false end
 local path={};local u=b
 while u~=a do local q=from[u];if not q or #path>=MAX_STEPS then return false end;path[#path+1]={Kind="Walk",FloorId=f,FromAnchor=q.Anchor,ToAnchor=u,ProofId=q.ProofId};u=q.Anchor end
 if #out+#path>MAX_STEPS then return false end
 for i=#path,1,-1 do out[#out+1]=path[i]end;return true
end
function V.BuildDefaultTour(c)
 if not lk(c)or c.TrustedActualRouteGraph~=true or c.ActualAvailabilityLeaseVerified~=true or not int(c.ProfileRevision)or c.PublicAdmissionVerified~=true or c.ExactActorAdmissionVerified~=true or not boundedGraph(c)or c.StartOutside~=true or c.ExteriorPairedEntryVerified~=true then return nil,"unverified-provider"end
 local z=validFloor(c,"F01");if not z then return nil,"lobby-not-public"end
 local out={{Kind="PairedLobbyEnter",ToAnchor=z.FrontArrivalAnchorId,ProofId=c.EntryPairProofId}};local floor="F01";local at=z.FrontArrivalAnchorId
 local function travel(target)
  if target==floor then return true end
  local from=validFloor(c,floor);local to=validFloor(c,target)
  if not from or not to or c.PhysicalLiftCommissioned~=true or not appendWalk(out,c,floor,at,from.ArrivalAnchorId)or #out+3>MAX_STEPS then return false end
  out[#out+1]={Kind="Board",FromFloor=floor,ToFloor=target,ProofId=from.PhysicalLiftDockProofId}
  out[#out+1]={Kind="Ride",FromFloor=floor,ToFloor=target,ProofId=c.PhysicalLiftRouteProofId}
  out[#out+1]={Kind="Exit",FloorId=target,ToAnchor=to.ArrivalAnchorId,ProofId=to.PhysicalLiftDockProofId}
  floor=target;at=to.ArrivalAnchorId;return true
 end
 -- Only server-selected publicly unlocked floors. Never infer availability
 -- from a painted floor, owner purchase bits sent to client, or a list of
 -- fish preview meshes. Multiple server tours may choose different floors.
 local selected={"F01"};local seen={F01=true}
 if c.VisitFloorIds~=nil then
  if not array(c.VisitFloorIds,5)then return nil,"bad-selected-floors"end
  for _,f in ipairs(c.VisitFloorIds)do if not validFloor(c,f)then return nil,"ineligible-selected-floor"end;if not seen[f]then selected[#selected+1]=f;seen[f]=true end end
 end
 local ex={};for k in pairs(type(c.Exhibits)=="table"and c.Exhibits or {})do if not id(k)or #ex>=MAX_ANCHORS then return nil,"bad-or-too-many-exhibits"end;ex[#ex+1]=k end;table.sort(ex)
 for _,target in ipairs(selected)do
  if not travel(target)then return nil,"no-verified-lift-or-walk-route"end
  local found=false
  for _,eid in ipairs(ex)do
   local e=c.Exhibits[eid]
   if type(e)=="table"and e.Available==true and e.EffectiveOwnedOrPublic==true and e.PhysicalViewVerified==true and e.FloorId==floor and anchor(c,floor,e.AnchorId)then
    if not appendWalk(out,c,floor,at,e.AnchorId)then return nil,"no-viewing-route"end
    out[#out+1]={Kind="Inspect",FloorId=floor,AnchorId=e.AnchorId,ExhibitId=eid,ProofId=e.ProofId,Dwell=3};at=e.AnchorId;found=true;break
   end
  end
  if not found then local ff=c.Floors[floor];local dest=ff.ScenicAnchorId;if not dest or not anchor(c,floor,dest)then return nil,"no-verified-floor-visit"end;if not appendWalk(out,c,floor,at,dest)then return nil,"no-scenic-route"end;at=dest end
 end
 if not travel("F01")or not appendWalk(out,c,"F01",at,z.FrontArrivalAnchorId)or #out+1>MAX_STEPS then return nil,"no-safe-return"end
 out[#out+1]={Kind="PairedLobbyExit",ToAnchor=c.ExteriorAnchorId,ProofId=c.EntryPairProofId}
 local verified,why=V.ValidateTour(c,out);if not verified then return nil,why end
 return out,"ok"
end
local function call(o,n,...)
 local f=o and o[n];if type(f)~="function"then return false,nil end;return pcall(f,o,...)
end
local function oktrue(o,n,...)local ok,v=call(o,n,...);return ok and v==true end
local Controller={};Controller.__index=Controller
function V.newController(driver)
 assert(type(driver)=="table")
 return setmetatable({Driver=driver,Active={},PlotCounts={},NextToken=0,LastTick=-math.huge},Controller)
end
-- `ReadTrustedTour` reads exact verified current actor, source, geometry,
-- effective paid/public permissions and actual physical current placement.
-- No Remote payload supplies route data, floor or trusted proof.
function Controller:Admit(actor,now)
 if not id(actor)or not finite(now)or self.Active[actor]then return nil,"busy-or-invalid"end
 now=monotonicClock(self,now);if now==nil then return nil,"invalid-clock"end
 local ok,c,t=call(self.Driver,"ReadTrustedTour",actor)
 if not ok or type(c)~="table"or c.ActorId~=actor then return nil,"untrusted-provider"end
 if t==nil then local why;t,why=V.BuildDefaultTour(c);if not t then return nil,why end end
 local plan,why=V.ValidateTour(c,t);if not plan then return nil,why end
 if self.Active[actor]then return nil,"busy-or-invalid"end
 local count=self.PlotCounts[plan.PlotId]or 0;if count>=MAX_TOURS then return nil,"tour-budget"end
 self.NextToken+=1;local r={Plan=plan,Token=self.NextToken,Index=1,Phase="Running",Started=now,StepStarted=now};self.Active[actor]=r;self.PlotCounts[plan.PlotId]=count+1
 -- Driver must physically start the typed action and reserve protected return
 -- access before movement. Failure enters safe recovery, never fake completion.
 if not oktrue(self.Driver,"PinReturnAndBeginStep",r,plan.Steps[1])then
  r.Phase="Recovering";r.RecoveryRetryAt=now+1;r.RecoveryRequested=oktrue(self.Driver,"RecoverToVerifiedRefuge",r)
  return nil,"physical-start-failed-recovering"
 end
 return r.Token,"admitted"
end
local function recover(self,r)
 if r.Phase~="Recovering"then r.Phase="Recovering";r.RecoveryRetryAt=self.LastTick+1;r.RecoveryRequested=oktrue(self.Driver,"RecoverToVerifiedRefuge",r)end
end
function Controller:Cancel(actor)local r=self.Active[actor];if not r then return false end;recover(self,r);return true end
local function completed(r,s,o)
 if o.Completed~=true or o.ExactActorPhysicalObservation~=true then return false end
 if s.Kind=="Walk"or s.Kind=="Inspect"then return o.ActualFloorId==s.FloorId and o.ActualZoneId==s.ZoneId and o.ActualAnchorId==s.ToAnchor and o.SupportVerified==true and (s.Kind~="Inspect"or o.ActualInspectionComplete==true)end
 if s.Kind=="Board"then return int(o.PhysicalCabLeaseToken)and o.PhysicalCabLeaseToken>=1 and id(o.PhysicalCabinId)and o.CabReturnPinned==true and o.ActualCabActorBoarded==true and o.ActualCabSeatReserved==true and o.PhysicallyDockedFloorId==s.FromFloor and o.DoorInterlockVerified==true end
 if s.Kind=="Ride"then return r.CabLeaseToken~=nil and o.PhysicalCabLeaseToken==r.CabLeaseToken and o.PhysicalCabinId==r.CabinId and o.CabReturnPinned==true and o.ActualCabActorBoarded==true and o.PhysicallyDockedFloorId==s.ToFloor and o.ActualZoneId==s.ToZoneId and o.DoorInterlockVerified==true and o.ActualDockSupportVerified==true end
 if s.Kind=="Exit"then return r.CabLeaseToken~=nil and o.PhysicalCabLeaseToken==r.CabLeaseToken and o.PhysicalCabinId==r.CabinId and o.CabReturnPinned==true and o.ActualCabActorExited==true and o.ActualFloorId==s.ToFloor and o.ActualZoneId==s.ToZoneId and o.ActualAnchorId==s.ToAnchor and o.SupportVerified==true end
 if s.Kind=="PairedLobbyEnter"or s.Kind=="PairedLobbyExit"then return o.ExactPairedArrivalVerified==true and o.ActualZoneId==s.ToZoneId and o.ActualAnchorId==s.ToAnchor and o.SupportVerified==true end
 return false
end
function Controller:Tick(now)
 if not finite(now)then return end
 now=monotonicClock(self,now);if now==nil or now-self.LastTick<.199 then return end;self.LastTick=now
 for actor,r in pairs(self.Active)do
  local ok,o=call(self.Driver,"ReadActualVisitorObservation",r)
  local exact=ok and type(o)=="table"and o.ActorId==actor and o.Token==r.Token and o.LeaseKey==r.Plan.LeaseKey
  local valid=exact and o.ReturnPinIntact==true
  if r.Phase=="Running"then
   local s=r.Plan.Steps[r.Index]
   if not valid or o.RoutePermissionStillValid~=true or o.Index~=r.Index then recover(self,r)
   elseif completed(r,s,o) and (s.Kind~="Inspect"or now-r.StepStarted>=s.Dwell)then
    if s.Kind=="Board"then r.CabLeaseToken=o.PhysicalCabLeaseToken;r.CabinId=o.PhysicalCabinId elseif s.Kind=="Exit"then r.CabLeaseToken=nil;r.CabinId=nil end
    if r.Index==#r.Plan.Steps then r.Phase="Complete"
    else r.Index+=1;r.StepStarted=now;if not oktrue(self.Driver,"BeginActualTypedStep",r,r.Plan.Steps[r.Index])then recover(self,r)end end
   elseif now-r.StepStarted>=s.Timeout then recover(self,r)end
  end
  if r.Phase=="Complete"and not valid and not (exact and o.ActualSafeExitOrExactActorRemoval==true and o.ExactActorPhysicalObservation==true)then recover(self,r)end
  -- No synthetic arrival, deletion, cross-floor pose, or pin release on an
  -- observation timeout. Driver actual exit or exact removal/refuge evidence.
  if exact and (r.Phase=="Recovering"or r.Phase=="Complete")and o.ExactActorPhysicalObservation==true and o.ActualSafeExitOrExactActorRemoval==true and oktrue(self.Driver,"ReleaseVerifiedVisitorPins",r)then
   self.Active[actor]=nil;self.PlotCounts[r.Plan.PlotId]=math.max(0,(self.PlotCounts[r.Plan.PlotId]or 1)-1)
  elseif r.Phase=="Recovering"and (not r.RecoveryRequested or not valid)and now>=(r.RecoveryRetryAt or 0)then
   r.RecoveryRetryAt=now+1;r.RecoveryRequested=oktrue(self.Driver,"RecoverToVerifiedRefuge",r)
  end
 end
end
-- Per-view visibility budget only for client-owned cosmetic rendering of
-- actual replicated actor poses; never unparent shared authoritative NPCs,
-- manipulate cab motion or extrapolate avatars vertically. Economy separate.
function V.SelectVisibleActualActors(view,actors,mobile)
 if type(view)~="table"or view.LocalStreamReady~=true or view.ExactCurrentZoneVerified~=true or not id(view.ZoneId)or not F[view.FloorId]or type(actors)~="table"then return {}end
 local k=lk(view);if not k then return {}end
 local byId={};local visited=0
 for _,a in ipairs(actors)do
  visited+=1;if visited>MAX_TOURS then break end
  if type(a)=="table"and id(a.ActorId)and a.LeaseKey==k and a.ActualPoseVerified==true and a.SourceStreamReady==true and not byId[a.ActorId]then
   local onFloor=a.InMovingCab~=true and a.ActualFloorId==view.FloorId and a.ActualZoneId==view.ZoneId
   local inCab=a.InMovingCab==true and view.ActualCabinViewVerified==true and int(view.PhysicalCabLeaseToken)and view.PhysicalCabLeaseToken>=1 and id(view.PhysicalCabinId)and a.PhysicalCabLeaseToken==view.PhysicalCabLeaseToken and a.PhysicalCabinId==view.PhysicalCabinId
   if onFloor or inCab then byId[a.ActorId]=a.ActorId end
  end
 end
 local out={};for a in pairs(byId)do out[#out+1]=a end;table.sort(out);while #out>(mobile and 6 or 8)do out[#out]=nil end;return out
end
function V.LeaseKey(c)return lk(c)end
function V.BindNative()return nil,"actual-native-visitor-commissioning-required"end
return V
