--!nonstrict
-- Draft wave 2, read-only projections. No grants, proof, steering, capture,
-- persistence, scheduling, or private peer data. Pure Luau; inputs are the
-- current accepted private/vehicle snapshots and shared world configuration.
local J={}
J.ResearchFreshSeconds=2.5 -- producer publishes at 2 Hz
J.EventNearMargin=32 -- contextual notice only, never participation
J.EventDepthMargin=8
local questKinds={Daily=true,Weekly=true,Monthly=true,Achievements=true,Archived=true}
local periodic={Daily='DailyKey',Weekly='WeeklyKey',Monthly='MonthlyKey'}
local zones={SunlitShelf=true,Rootmaze=true,SaltglassReach=true,DeepGrotto=true}
local sites={{Id='SaltwaterSurvey',Name='Saltglass survey',Point='SaltSurveyPoint',WaterType='Saltwater'},
 {Id='DeepGrottoSurvey',Name='Deep Grotto survey',Point='DeepSurveyPoint',WaterType='Freshwater'}}
local siteBy={};for _,r in ipairs(sites)do siteBy[r.Id]=r end
local eventOrder={'Stormfront','Whirlpool','SiltBloom'}
local eventNames={Stormfront='Stormfront',Whirlpool='Whirlpool',SiltBloom='Silt bloom'}
local eventAdvice={Stormfront='Strong currents. Allow room to steer.',Whirlpool='Inward flow. Stay clear of the center.',SiltBloom='Reduced visibility. Keep a safe course.'}
local unavailable={TierRequired=true,SaltwaterFrameRequired=true,FreshwaterFrameRequired=true,SiteUnreachable=true}
local function finite(n)return type(n)=='number'and n==n and math.abs(n)<math.huge end
local function int(n,lo,hi)return finite(n)and n%1==0 and n>=lo and n<=hi end
local function text(v,max)return type(v)=='string'and #v>0 and #v<=(max or 128)and not v:find('%c')end
local function id(v,max)return text(v,max)and v:match('^[%w_%.:/%-]+$')~=nil end
local function vec(v)return typeof(v)=='Vector3'and finite(v.X)and finite(v.Y)and finite(v.Z)end
local function publicPoint(p,q)
 return (vec(p)or type(p)=='table'and finite(p.X)and finite(p.Y)and finite(p.Z))and vec(q)
  and (p.X-q.X)^2+(p.Y-q.Y)^2+(p.Z-q.Z)^2<=.02^2
end
local function plot(v)return type(v)=='string'and v:match('^Plot0[1-6]$')~=nil end
local function regionAt(world,position)
 if type(world)~='table'or type(world.RegionAt)~='function'or not vec(position)then return nil end
 local ok,r=pcall(world.RegionAt,position);return if ok and type(r)=='table'then r else nil
end
local function owner(ctx)
 if type(ctx)~='table'or not int(ctx.UserId,1,9007199254740991)or not id(ctx.SessionId,128)then return nil end
 local p=ctx.Private
 if type(p)~='table'or p.OwnerUserId~=ctx.UserId or not plot(p.PlotId)or not int(p.Generation,1,1e12)or not int(p.Revision,0,1e12)or (p.SessionId~=nil and p.SessionId~=ctx.SessionId)then return nil end
 return p
end
local function vehicle(ctx)
 if type(ctx)~='table'then return nil end
 local v=ctx.Vehicle
 if type(v)~='table'or v.OwnerUserId~=ctx.UserId or v.WorldSessionId~=ctx.SessionId or not id(v.VehicleId,128)or not int(v.Generation,1,1e12)then return nil end
 return v
end
local function active(v)return v and (v.Phase=='Flight'or v.Phase=='Capture')and finite(v.Hull)and v.Hull>0 and id(v.ExpeditionId,128)end
function J.canOpen(ctx)
 local p,v=owner(ctx),vehicle(ctx);if not p or not v or v.DockId~=p.PlotId or p.CrashRecovery~=nil or v.CrashRecoveryPending==true then return false end
 if v.Phase=='Docked'then return v.DockBusy~=true end
 if not active(v)then return false end
 local c=ctx.Capture
 if type(c)~='table'or c.SessionId~=v.ExpeditionId then return v.Phase=='Flight'end
 return not(c.Saving==true or type(c.Hold)=='table'or c.Phase=='CHALLENGE'or c.Phase=='TETHER'or c.Phase=='DEPLOY'or c.Phase=='RETRIEVING'or c.Phase=='AIM'and c.WindowActive==true)
end
-- The same exact per-period payload consumed by Model:ownerCommand /
-- ClaimQuest. Buttons still require the existing owner-action/pending gate;
-- this does not decide authoritatively whether a player can claim.
function J.questSummary(ctx,kind)
 local out={Rows={},Total=0,Ready=0,Completed=0,Claimed=0,MilestonesTotal=0,MilestonesClaimed=0}
 local p=owner(ctx);if not p or not questKinds[kind]or type(p.Quests)~='table'or type(p.Quests[kind])~='table'then return out end
 local seen={}
 for _,q in ipairs(p.Quests[kind])do
  if type(q)~='table'or not id(q.Id,100)or seen[q.Id]or not text(q.Name,180)or not int(q.Goal,1,1e12)or not int(q.Progress,0,1e12)or type(q.Claimed)~='boolean'
   or not int(q.PeriodKey,0,1e12)or not int(q.Coins,0,1e12)or not int(q.XP,0,1e12)then continue end
  if periodic[kind]and p.Quests[periodic[kind]]~=q.PeriodKey then continue end
  local archived=kind=='Archived'
  if archived then
   local source=q.Id:match('^(%a+):[%w_]+$')
   if not periodic[source]or source~=q.ArchiveSourceKind or q.Archived~=true or q.Count~=q.Goal or q.Claimed or q.Progress~=q.Goal or q.PeriodKey<1 then continue end
  end
  seen[q.Id]=true
  local progress=math.min(q.Progress,q.Goal);local done=progress>=q.Goal;local ready=done and not q.Claimed
  local repeatable=kind=='Achievements'and q.Repeatable==true
  local r={Id=q.Id,Kind=kind,Name=q.Name,Goal=q.Goal,Progress=progress,Claimed=q.Claimed,Ready=ready,Coins=q.Coins,XP=q.XP,PeriodKey=q.PeriodKey,Repeatable=repeatable,
   ProgressUnit=if q.ProgressUnit=='Percent'and q.Goal==100 then 'Percent'else nil,
   Detail=if text(q.Detail,240)then q.Detail else nil,ZoneId=if zones[q.ZoneId]then q.ZoneId else nil,
   Archived=archived,ArchiveSourceKind=if archived then q.ArchiveSourceKind else nil,Count=if archived then q.Count else nil}
  r.ClaimPayload=if ready then {Kind=kind,PeriodKey=q.PeriodKey,QuestId=q.Id}else nil
  table.insert(out.Rows,r);out.Total+=1
  if done then out.Completed+=1 end;if ready then out.Ready+=1 end;if q.Claimed then out.Claimed+=1 end
  if kind=='Achievements'and not repeatable then out.MilestonesTotal+=1;if q.Claimed then out.MilestonesClaimed+=1 end end
 end
 return out
end
function J.questReady(ctx)
 local count=0
 for _,kind in ipairs({'Daily','Weekly','Monthly','Achievements','Archived'})do count+=J.questSummary(ctx,kind).Ready end
 return count
end
-- Research live projection requires an additive, trusted producer envelope.
-- Old packets without trip/plot/clock are NOT live-progress evidence. Durable
-- profile history below remains accessible from current admitted data.
local function researchScope(s,ctx)
 local p,v=owner(ctx),vehicle(ctx)
 return p and v and not p.CrashRecovery and v.CrashRecoveryPending~=true and v.FrameId==p.ActiveFrame and s.WorldSessionId==ctx.SessionId and s.OwnerUserId==ctx.UserId and s.PlotId==p.PlotId and s.PlotId==v.DockId and s.PlotGeneration==p.Generation
  and s.VehicleId==v.VehicleId and s.VehicleGeneration==v.Generation and s.ExpeditionId==v.ExpeditionId
  and ((s.Mode=='Active'and active(v)==true)or (s.Mode=='Docked'and v.Phase=='Docked'and not v.CrashRecoveryPending and not p.CrashRecovery))
end
local function fresh(s,now)return finite(now)and finite(s.ServerTime)and s.ServerTime>=0 and s.ServerTime<=now+.5 and now-s.ServerTime<=J.ResearchFreshSeconds end
local function sameScope(a,b)
 return a.WorldSessionId==b.WorldSessionId and a.OwnerUserId==b.OwnerUserId and a.PlotId==b.PlotId and a.PlotGeneration==b.PlotGeneration and a.VehicleId==b.VehicleId and a.VehicleGeneration==b.VehicleGeneration and a.ExpeditionId==b.ExpeditionId and a.Mode==b.Mode
end
local function sameResearch(a,b)
 if a.SavePending~=b.SavePending or a.NearSiteId~=b.NearSiteId or a.NeedsSonar~=b.NeedsSonar or a.ProgressSeconds~=b.ProgressSeconds or a.RequiredSeconds~=b.RequiredSeconds then return false end
 for id,r in pairs(a.SitesById)do local other=b.SitesById[id];if not other or r.Available~=other.Available or r.Completed~=other.Completed or r.Near~=other.Near or r.UnavailableReason~=other.UnavailableReason or r.RequiredTier~=other.RequiredTier or r.Radius~=other.Radius or a.PendingSurveys[id]~=b.PendingSurveys[id]then return false end end
 return true
end
function J.acceptResearch(raw,ctx,world,now,prior)
 if type(raw)~='table'or not researchScope(raw,ctx)or not fresh(raw,now)or not int(raw.Revision,0,1e12)or type(raw.Sites)~='table'or not int(raw.RequiredSeconds,1,60)
  or not finite(raw.ProgressSeconds)or raw.ProgressSeconds<0 or raw.ProgressSeconds>raw.RequiredSeconds or type(raw.NeedsSonar)~='boolean'or type(raw.PendingSurveys)~='table'or type(raw.SavePending)~='boolean'then return nil end
 local result={WorldSessionId=raw.WorldSessionId,OwnerUserId=raw.OwnerUserId,PlotId=raw.PlotId,PlotGeneration=raw.PlotGeneration,VehicleId=raw.VehicleId,VehicleGeneration=raw.VehicleGeneration,ExpeditionId=raw.ExpeditionId,Mode=raw.Mode,ServerTime=raw.ServerTime,
  Revision=raw.Revision,NearSiteId=raw.NearSiteId,NeedsSonar=raw.NeedsSonar,ProgressSeconds=raw.ProgressSeconds,RequiredSeconds=raw.RequiredSeconds,SavePending=raw.SavePending,Sites={},SitesById={},PendingSurveys={}}
 local count,nearSite=0,nil
 for k,d in pairs(raw.Sites)do
  count+=1;if count>2 or not int(k,1,2)or type(d)~='table'then return nil end
  local def=siteBy[d.Id];local marker=def and world and world[def.Point]
  if not def or result.SitesById[d.Id]or not publicPoint(marker,d.Position) or d.WaterType~=def.WaterType or not finite(d.Radius)or d.Radius<=0 or d.Radius>60
   or type(d.Completed)~='boolean' or type(d.Available)~='boolean'or type(d.Near)~='boolean'or not int(d.RequiredTier,1,20)then return nil end
  if d.Completed and (d.Available or d.Near)or d.Near and not d.Available then return nil end
  if not d.Completed and not d.Available and not unavailable[d.UnavailableReason]then return nil end
  if (d.Available or d.Completed)and d.UnavailableReason~=nil then return nil end
  if d.Near then if nearSite or raw.Mode~='Active'then return nil end;nearSite=d.Id end
  result.SitesById[d.Id]={Id=d.Id,Name=def.Name,Position=d.Position,WaterType=def.WaterType,Radius=d.Radius,Completed=d.Completed,Available=d.Available,Near=d.Near,RequiredTier=d.RequiredTier,UnavailableReason=d.UnavailableReason}
 end
 if count~=2 or nearSite~=raw.NearSiteId then return nil end
 for _,def in ipairs(sites)do table.insert(result.Sites,result.SitesById[def.Id])end
 if nearSite==nil and (raw.ProgressSeconds~=0 or raw.NeedsSonar)or raw.NeedsSonar and raw.ProgressSeconds>0 then return nil end
 for k,val in pairs(raw.PendingSurveys)do if not siteBy[k]or val~=true then return nil end;result.PendingSurveys[k]=true end
 if type(prior)=='table'and sameScope(prior,result)then
  if result.Revision<prior.Revision or result.ServerTime<prior.ServerTime then return nil end
  if result.Revision==prior.Revision and not sameResearch(prior,result)then return nil end
 end
 return result
end
local function lockedText(r)
 if r.UnavailableReason=='TierRequired'then return 'Research tier '..r.RequiredTier..' required' end
 if r.UnavailableReason=='SaltwaterFrameRequired'then return 'Use a saltwater-certified sub' end
 if r.UnavailableReason=='FreshwaterFrameRequired'then return 'Use a freshwater sub' end
 if r.UnavailableReason=='SiteUnreachable'then return 'Current sub cannot reach this site' end
 return 'Availability unconfirmed'
end
function J.surveys(ctx,live,now)
 local p=owner(ctx);if not p then return nil end
 local good=type(live)=='table'and type(live.SitesById)=='table'and type(live.PendingSurveys)=='table'and researchScope(live,ctx)and fresh(live,now)
 local rows={};local count,knownCount=0,0;local v=vehicle(ctx)
 for _,def in ipairs(sites)do
  local r=if good then live.SitesById[def.Id]else nil
  local confirmed=type(p.Surveys)=='table'and p.Surveys[def.Id]==true or r and r.Completed==true or false
  local known=type(p.Surveys)=='table'and type(p.Surveys[def.Id])=='boolean' or r~=nil
  if known then knownCount+=1 end
  local pending=not confirmed and r and live.PendingSurveys[def.Id]==true or false
  -- The two 2 Hz research and vehicle streams are independent. An accepted
  -- old 'Near' flag never directs Hold after the current owner has moved
  -- outside the actual site radius or changed water.
  local atSite=r~=nil and r.Near and active(v) and vec(v.Position)and v.WaterType==r.WaterType and (v.Position-r.Position).Magnitude<=r.Radius
  local status,detail='Unknown','Awaiting research state'
  if confirmed then status,detail='Recorded','Survey recorded';count+=1
  elseif pending then status,detail='Saving','Recording your survey…'
  elseif r and not r.Available then status,detail='Locked',lockedText(r)
  elseif atSite then
   if live.NeedsSonar then status,detail='Scan','Use Sonar at this marker'
   else status,detail='Hold',string.format('Hold position · %.1f / %.1fs',live.ProgressSeconds,live.RequiredSeconds)end
  elseif r and r.Available then status,detail='Available','Find the survey marker'
  elseif known then status,detail='NotRecorded','Survey not yet recorded'end
  table.insert(rows,{Id=def.Id,Name=def.Name,WaterType=def.WaterType,Status=status,Detail=detail,Completed=confirmed,Pending=pending,
   CanGuide=not confirmed and not pending and r~=nil and r.Available and not atSite and J.canOpen(ctx)or false,
   ProgressSeconds=if status=='Hold'then live.ProgressSeconds else nil,RequiredSeconds=if status=='Hold'then live.RequiredSeconds else nil})
 end
 return {Rows=rows,Recorded=count,Known=knownCount,Total=#sites,ResearchStars=if int(p.ResearchStars,0,1e12)then p.ResearchStars else nil,Tier=if int(p.Tier,1,20)then p.Tier else nil,Live=good==true}
end
-- Global event status is public schedule metadata, not private participation.
-- Strictly validate current world, phase and geometry; equal revision may
-- refresh an identical packet but never change its meaning.
local phases={Idle=true,Warning=true,Active=true,Ended=true}
local function sameEvent(a,b)
 for _,k in ipairs({'WorldSessionId','Revision','Phase','EventId','Kind','RegionId','WaterType','Center','Radius','DepthMin','DepthMax','WarningAt','StartsAt','EndsAt'})do if a[k]~=b[k]then return false end end;return true
end
function J.acceptEvent(raw,session,world,now,prior)
 if type(raw)~='table'or not id(session,128)or raw.WorldSessionId~=session or not int(raw.Revision,0,1e12)or not phases[raw.Phase]or not finite(now)then return nil end
 local r={WorldSessionId=session,Revision=raw.Revision,Phase=raw.Phase}
 if raw.Phase~='Idle'then
  if not eventNames[raw.Kind]or not id(raw.EventId,100)or not id(raw.RegionId,100)or not vec(raw.Center)or not finite(raw.Radius)or raw.Radius<=0 or raw.Radius>120
   or not finite(raw.DepthMin)or not finite(raw.DepthMax)or raw.DepthMin>=raw.DepthMax or raw.DepthMax>0 or raw.Center.Y<raw.DepthMin or raw.Center.Y>raw.DepthMax
   or not finite(raw.WarningAt)or not finite(raw.StartsAt)or not finite(raw.EndsAt)or raw.WarningAt<0 or raw.StartsAt<=raw.WarningAt or raw.EndsAt<=raw.StartsAt or raw.StartsAt-raw.WarningAt>60 or raw.EndsAt-raw.StartsAt>180
   or raw.WarningAt>now+.5 then return nil end
  local region=regionAt(world,raw.Center);if not region or region.Id~=raw.RegionId or region.WaterType~=raw.WaterType then return nil end
  if raw.Phase=='Active'and now<raw.StartsAt-.5 or raw.Phase=='Ended'and now<raw.EndsAt-.5 then return nil end
  for _,k in ipairs({'EventId','Kind','RegionId','WaterType','Center','Radius','DepthMin','DepthMax','WarningAt','StartsAt','EndsAt'})do r[k]=raw[k]end
 end
 if type(prior)=='table'and prior.WorldSessionId==session then
  if raw.Revision<prior.Revision or raw.Revision==prior.Revision and not sameEvent(prior,r)then return nil end
 end
 return r
end
local function liveEvent(event,session,now)
 if type(event)~='table'or event.WorldSessionId~=session or not finite(now)then return nil end
 if event.Phase=='Warning'and eventNames[event.Kind]and finite(event.WarningAt)and finite(event.StartsAt)and now>=event.WarningAt and now<event.StartsAt then
  return {Kind=event.Kind,Name=eventNames[event.Kind],RegionId=event.RegionId,Phase='Warning',Remaining=math.max(0,math.ceil(event.StartsAt-now)),TimeLabel='Starts in',Advice=eventAdvice[event.Kind]}
 elseif event.Phase=='Active'and eventNames[event.Kind]and finite(event.StartsAt)and finite(event.EndsAt)and now>=event.StartsAt and now<event.EndsAt then
  return {Kind=event.Kind,Name=eventNames[event.Kind],RegionId=event.RegionId,Phase='Active',Remaining=math.max(0,math.ceil(event.EndsAt-now)),TimeLabel='Ends in',Advice=eventAdvice[event.Kind]}
 end
 return nil
end
-- HUD/modal clock needs only one scalar label at 1 Hz; no rebuild of the
-- durable history, task list or full GUI on each countdown tick.
function J.eventClock(event,session,now)
 local live=liveEvent(event,session,now)
 return if live then live.TimeLabel..' '..tostring(live.Remaining)..'s'else nil
end
function J.eventView(ctx,event,now)
 local p=owner(ctx);if not p then return nil end
 local history={};for _,kind in ipairs(eventOrder)do
  local recorded=type(p.EventsCompleted)=='table'and p.EventsCompleted[kind]
  history[#history+1]={Kind=kind,Name=eventNames[kind],Recorded=recorded==true,Status=if recorded==true then 'Recorded before'elseif recorded==false then 'Not recorded yet'else 'Unknown'}
 end
 local live=liveEvent(event,ctx.SessionId,now)
 return {Live=live,History=history,Status=if live then 'Live'elseif type(event)=='table'and event.WorldSessionId==ctx.SessionId and (event.Phase=='Idle'or event.Phase=='Ended')then 'No active event'else 'Awaiting event update'}
end
function J.nearbyEvent(ctx,event,world,now)
 local p,v=owner(ctx),vehicle(ctx)
 if not p or not active(v)or v.DockId~=p.PlotId or not vec(v.Position)or type(event)~='table'or event.WorldSessionId~=ctx.SessionId or not vec(event.Center)or not finite(event.Radius)or event.Radius<=0 or not finite(event.DepthMin)or not finite(event.DepthMax)then return nil end
 local view=liveEvent(event,ctx.SessionId,now);if not view then return nil end
 local region=regionAt(world,v.Position)
 if not region or region.Id~=event.RegionId or region.WaterType~=event.WaterType or v.RegionId~=region.Id or v.WaterType~=region.WaterType then return nil end
 local y=v.Position.Y;local dx,dz=v.Position.X-event.Center.X,v.Position.Z-event.Center.Z
 local dist=math.sqrt(dx*dx+dz*dz)
 if dist>event.Radius+J.EventNearMargin or y<event.DepthMin-J.EventDepthMargin or y>event.DepthMax+J.EventDepthMargin then return nil end
 local inside=dist<=event.Radius and y>=event.DepthMin and y<=event.DepthMax
 return {Kind=event.Kind,Phase=view.Phase,Inside=inside,Title=view.Name..(if inside and view.Phase=='Warning'then ' forming'elseif inside then ' here'else ' nearby'),Body=if inside then eventAdvice[event.Kind]else 'Check the chart',Distance=dist}
end
return J
