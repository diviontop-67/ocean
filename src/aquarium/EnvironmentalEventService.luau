--!nonstrict
-- One shared authored-water event, authoritative current/evidence only.
-- Consumed by existing submarine motion, not a competing physics controller.
local V=Vector3 or require('@lune/roblox').Vector3
local E={};E.__index=E
local zero=V.zero
local defs={Stormfront={Warning=15,Duration=75,Required=20},Whirlpool={Warning=15,Duration=60,Required=15},SiltBloom={Warning=12,Duration=75,Required=20}}
-- Sites are canonical WorldConfig records, not old rectangular coordinates
-- retained separately by scheduler. A warning is valid only if its complete
-- disk belongs to one real water region and its center depth is clear.
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<1e12 end
local function validVec(v)return typeof(v)=='Vector3' and finite(v.X) and finite(v.Y) and finite(v.Z) end
local function horizontal(v)return V.new(v.X,0,v.Z)end
local function active(a)return a and (a.Phase=='Flight' or a.Phase=='Capture') and finite(a.Hull) and a.Hull>0 and validVec(a.Position) end
local function copy(v)local out={};for k,x in pairs(v)do out[k]=x end;return out end
local function smooth(t)t=math.clamp(t,0,1);return t*t*(3-2*t)end
function E.new(o)
 assert(o and o.World and type(o.WorldId)=='string' and type(o.Now)=='function' and type(o.GetActors)=='function','Require actual world and server actors')
 local t=o.Now();local self=setmetatable({O=o,Seed=math.max(1,math.floor(tonumber(o.Seed) or 1)%2147483647),NextAt=t+45,LastAt=t,Revision=0,Serial=0,Actors={},Proofs={},Live=true,Sites={}},E)
 assert(type(o.World.EventSites)=='table'and type(o.World.RegionContainsDisk)=='function'and type(o.World.MaxFloorInDisk)=='function','Require canonical complete event disks')
 for kind in pairs(defs)do
  local list=o.World.EventSites[kind];assert(type(list)=='table'and #list==3,'Missing actual event sites: '..kind)
  local checked={}
  for _,s in ipairs(list)do
   local p=s.C
   if not validVec(p)and type(p)=='table'and finite(p.X)and finite(p.Y)and finite(p.Z)then p=V.new(p.X,p.Y,p.Z)end
   assert(validVec(p)and finite(s.R)and s.R>0 and (s.W=='Freshwater'or s.W=='Saltwater'),'Invalid event site')
   local actual=o.World.RegionAt(p);assert(actual and actual.WaterType==s.W,'Event center not in canonical water')
   local frame=if s.W=='Saltwater'then 'MANTA-02'else 'GUPPY-01'
   assert(o.World.CanOccupy(frame,p),'Event center inaccessible')
   assert(o.World.RegionContainsDisk(actual.Id,p,s.R),'Event disk crosses actual water boundary')
   local floor=o.World.MaxFloorInDisk(p,s.R)
   assert(finite(floor)and p.Y>=floor and p.Y<0,'Event disk center depth obstructed by seabed')
   table.insert(checked,{C=p,R=s.R,W=s.W,RegionId=actual.Id})
  end
  self.Sites[kind]=checked
 end
 return self
end
function E:_rng()self.Seed=(self.Seed*48271)%2147483647;return self.Seed/2147483647 end
function E:_pickKind()
 local options={{'Stormfront',4},{'Whirlpool',3},{'SiltBloom',3}};local total=0
 for _,v in ipairs(options)do if not (self.LastKind==v[1] and (self.RunCount or 0)>=2)then total+=v[2]end end
 local roll=self:_rng()*total
 for _,v in ipairs(options)do if not(self.LastKind==v[1] and (self.RunCount or 0)>=2)then roll-=v[2];if roll<=0 then return v[1]end end end
 return 'Stormfront'
end
function E:_inside(e,p)
 if not validVec(p) or p.Y>e.DepthMax or p.Y<e.DepthMin then return false end
 local region=self.O.World.RegionAt(p);if not region or region.Id~=e.RegionId or region.WaterType~=e.WaterType then return false end
 return horizontal(p-e.Center).Magnitude<=e.Radius
end
function E:_start(now)
 local kind=self:_pickKind();local chosen,best=nil,math.huge
 for _,candidate in ipairs(self.Sites[kind])do
  local nearest=math.huge;local safe=true;local present=false
  for _,a in pairs(self.Actors)do if active(a) and a.WaterType==candidate.W then
   local region=self.O.World.RegionAt(a.Position)
   if region and region.Id==candidate.RegionId and region.WaterType==candidate.W then
    present=true;local dist=horizontal(a.Position-candidate.C).Magnitude;nearest=math.min(nearest,dist)
    if kind=='Whirlpool' and dist<candidate.R+22 then safe=false end
   end
  end end
  if present and safe and nearest<=340 then
   local score=math.abs(nearest-(candidate.R+35))+self:_rng()*20
   if score<best then best=score;chosen=candidate end
  end
 end
 if not chosen then self.NextAt=now+15;return false end
 self.Serial+=1;local d=defs[kind];local duration=if kind=='SiltBloom' then 60+math.floor(self:_rng()*31) else d.Duration
 local angle=self:_rng()*math.pi*2;local region=self.O.World.RegionAt(chosen.C)
 self.Revision+=1;self.Event={WorldSessionId=self.O.WorldId,EventId='Event_'..self.Serial..'_'..kind,Kind=kind,Phase='Warning',RegionId=region.Id,WaterType=chosen.W,Center=chosen.C,Radius=chosen.R,DepthMin=if kind=='Stormfront' then -52 else -62,DepthMax=-3,WarningAt=now,StartsAt=now+d.Warning,EndsAt=now+d.Warning+duration,Direction=V.new(math.cos(angle),0,math.sin(angle)),Revision=self.Revision}
 self.Participants={};self.Completed={};self.Proofs={}
 if self.LastKind==kind then self.RunCount=(self.RunCount or 0)+1 else self.LastKind=kind;self.RunCount=1 end
 self.NextAt=now+240+math.floor(self:_rng()*121)
 return true
end
function E:_phase(phase)self.Revision+=1;self.Event.Phase=phase;self.Event.Revision=self.Revision end
function E:Snapshot()
 if not self.Event then return {WorldSessionId=self.O.WorldId,Phase='Idle',Revision=self.Revision,NextWarningAt=self.NextAt} end
 return copy(self.Event)
end
-- Only the requesting owner's evidence accompanies the public weather snapshot.
function E:ownerReport(uid,research)
 local report=self:Snapshot()
 if not report.EventId then return report end
 local participant=self.Participants[uid]
 local actor=self.Actors[uid]
 if not participant or not actor or actor.Generation~=participant.Generation then return report end
 report.ProgressOwner=uid;report.ProgressGeneration=participant.Generation
 if self.Completed[uid] then
  -- The owner can only see an accepted proof from this exact participant
  -- generation; a replacement vehicle's new participation is not that proof.
  local proof=self.Proofs[uid]
  if not proof or proof.EventId~=report.EventId or proof.OwnerUserId~=uid or proof.VehicleGeneration~=participant.Generation then
   report.ProgressOwner=nil;report.ProgressGeneration=nil;return report
  end
  report.Progress=if research:recordedEvent(uid,report.EventId) then 'Confirmed' else 'Pending'
 elseif participant.Failed then report.Progress='Interrupted'
 elseif participant.Seconds>0 then report.Progress='Participating' end
 return report
end
function E:ExternalCurrent(uid,generation,position)
 local e=self.Event;local a=self.Actors[uid];local now=self.O.Now()
 if not self.Live or not e or e.Phase~='Active' or now<e.StartsAt or now>=e.EndsAt or not active(a) or a.Generation~=generation or not self:_inside(e,position) then return zero end
 local offset=horizontal(position-e.Center);local dist=offset.Magnitude;local radial=math.clamp(dist/e.Radius,0,1)
 local edge=smooth((1-radial)*3);local ramp=smooth((now-e.StartsAt)/4)*smooth((e.EndsAt-now)/4);local multiplier=edge*ramp
 if e.Kind=='Stormfront' then return e.Direction*3.6*multiplier
 elseif e.Kind=='SiltBloom' then return (e.Direction*1.15+V.new(0,.25,0))*multiplier end
 local normal=if dist>.01 then offset/dist else zero
 local tangent=V.new(-normal.Z,0,normal.X)
 local core=1-radial
 local current=(-normal*(2+2.5*core)+tangent*(1.2+1.5*core)+V.new(0,.5*core,0))*multiplier
 return if current.Magnitude>5.7 then current.Unit*5.7 else current
end
function E:RecordSonar(uid,generation)
 local e=self.Event;local a=self.Actors[uid];if not e or e.Phase~='Active' or self.O.Now()>=e.EndsAt or not active(a) or a.Generation~=generation or not self:_inside(e,a.Position)then return false end
 local p=self.Participants[uid];if not p or p.Generation~=generation then return false end;p.Scanned=true;return true
end
function E:_qualified(p,e)return not p.Failed and p.Seconds>=defs[e.Kind].Required and (p.Travel>=24 or p.Scanned) end
function E:_complete(uid,a,p,result,at)
 local e=self.Event;if self.Completed[uid] or not p or not a or a.Generation~=p.Generation or a.Hull<=0 or not self:_qualified(p,e)then return end
 local proof=self.Proofs[uid]
 if not proof then proof={WorldSessionId=self.O.WorldId,EventId=e.EventId,Kind=e.Kind,RegionId=e.RegionId,OwnerUserId=uid,VehicleGeneration=p.Generation,ParticipatedSeconds=p.Seconds,CompletedAt=at,Result=result};self.Proofs[uid]=proof end
 if self.O.OnCompleted then local called,accepted=pcall(self.O.OnCompleted,uid,proof);if called and accepted==true then self.Completed[uid]=true end end
end
function E:VerifyCompletion(uid,proof)return self.Proofs[uid]==proof end
function E:_participate(now,dt)
 local e=self.Event
 for uid,a in pairs(self.Actors)do
  local p=self.Participants[uid]
  if p and (a.Phase=='Recall' or a.Hull<=0) then p.Failed=true end
  if active(a) and self:_inside(e,a.Position) then
   if not p or p.Generation~=a.Generation then p={Generation=a.Generation,Seconds=0,Travel=0,Scanned=false};self.Participants[uid]=p end
   p.OutsideAt=nil
   if p.LastPos and p.LastAt and now-p.LastAt<=1.1 then
    local step=(a.Position-p.LastPos).Magnitude
    if step<=45*math.max(.1,dt)+5 then p.Travel+=step;p.Seconds+=dt end
   end
   p.LastPos=a.Position;p.LastAt=now
   if e.Kind=='Whirlpool' and horizontal(a.Position-e.Center).Magnitude<=e.Radius*.20 and now-e.StartsAt>=3 and a.Hull>20 and now>=(p.NextDamageAt or 0) then
    p.NextDamageAt=now+4;if self.O.OnDamage then pcall(self.O.OnDamage,uid,a.Generation,3,'Whirlpool') end
   end
  elseif p and a.Generation==p.Generation and a.Hull>0 then
   p.LastPos=nil;p.LastAt=nil
   if self:_qualified(p,e) then
    p.OutsideAt=p.OutsideAt or now
    -- Safe sustained exit after genuine participation; no forced loitering.
    if now-p.OutsideAt>=5 then self:_complete(uid,a,p,'Escaped',now) end
   end
  end
 end
end
function E:Step()
 if not self.Live then return end
 local now=self.O.Now();local dt=math.clamp(now-self.LastAt,0,.6);self.LastAt=now;self.Actors={}
 for _,a in ipairs(self.O.GetActors() or {})do if a.WorldSessionId==self.O.WorldId and finite(a.OwnerUserId) and finite(a.Generation)then self.Actors[a.OwnerUserId]=a end end
 local e=self.Event
 if not e then if now>=self.NextAt then self:_start(now)end;return end
 if e.Phase=='Warning' and now>=e.StartsAt then self:_phase('Active') end
 if e.Phase=='Active' then
  if now>=e.EndsAt then
   for uid,p in pairs(self.Participants)do local a=self.Actors[uid];if a then self:_complete(uid,a,p,'Survived',now)end end
   self:_phase('Ended');e.FadeEndsAt=now+6
  else self:_participate(now,dt) end
 elseif e.Phase=='Ended' then
  for uid,p in pairs(self.Participants)do local a=self.Actors[uid];if a then self:_complete(uid,a,p,'Survived',now)end end
  if now>=(e.FadeEndsAt or now)then self.Event=nil;self.Revision+=1 end
 end
end
function E:InvalidateParticipant(uid,generation)
 local p=self.Participants and self.Participants[uid];if p and p.Generation==generation and not self.Completed[uid] then p.Failed=true; return true end;return false
end
function E:Destroy()self.Live=false;self.Event=nil;table.clear(self.Actors);table.clear(self.Proofs)end
return E
