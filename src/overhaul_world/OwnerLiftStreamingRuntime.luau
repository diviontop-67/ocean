--!nonstrict
-- Supported Roblox engine seams. No current bootstrap binding, no Remote
-- creation, no floor destruction and no native authority here. The tests
-- inject native-shaped adapters; official methods are invoked only inside
-- explicitly supplied engine adapter closures, not by requiring this module.
local Runtime={}
Runtime.NativeReleaseAllowed=false
local MAX_ASSET_IDS=32
local function safe(fn,...) if type(fn)~="function" then return false,nil end;return pcall(fn,...) end
local function send(deps,actor,event,...)
 local ok,v=safe(deps.Send,actor,event,...);return ok and v==true
end
-- `Schedule` is task.spawn passed by future commissioned binding. Roblox
-- Player:RequestStreamAroundAsync(position, timeout): no ready Boolean.
-- Completion only frees the single worker; never sends readiness or opens.
function Runtime.NewServerIO(deps)
 assert(type(deps)=="table" and type(deps.Schedule)=="function" and type(deps.ResolvePlayer)=="function" and type(deps.Vector)=="function")
 local io={Jobs={}}
 local function startRequest(self,actor,token,key,floor,plan)
  local allowed,yes=safe(deps.IsWarmStillAuthorized,actor,token,key)
  if not allowed or yes~=true then return false end
  local ok,p=safe(deps.ResolvePlayer,actor);if not ok or not p then return false end
  local x=plan.DestinationPosition;local job:any={Actor=actor,Token=token,Key=key,Cancelled=false,Pending=nil};self.Jobs[actor]=job
  local okSchedule=safe(deps.Schedule,function()
   local permitted,current=safe(deps.IsWarmStillAuthorized,actor,token,key)
   local success,pos=safe(deps.Vector,x.X,x.Y,x.Z)
   if not job.Cancelled and permitted and current==true and success then pcall(function() p:RequestStreamAroundAsync(pos,8) end) end
   if self.Jobs[actor]~=job then return end
   self.Jobs[actor]=nil
   local pending=job.Pending
   -- At most one yielding stream request per actor. No repeated Warm message.
   if pending then startRequest(self,table.unpack(pending)) end
  end)
  if not okSchedule and self.Jobs[actor]==job then self.Jobs[actor]=nil;return false end
  return true
 end
 function io:StartWarm(actor,token,key,floor,plan)
  local allowed,yes=safe(deps.IsWarmStillAuthorized,actor,token,key)
  if not allowed or yes~=true then return false end
  if not send(deps,actor,"Warm",token,key,floor,plan) then return false end
  local old=self.Jobs[actor]
  if old then old.Pending={actor,token,key,floor,plan};return true end
  return startRequest(self,actor,token,key,floor,plan)
 end
 function io:CancelWarm(actor,token,key)
  local j=self.Jobs[actor]
  if j and j.Token==token and j.Key==key then j.Cancelled=true end
  if j and j.Pending and j.Pending[2]==token and j.Pending[3]==key then j.Pending=nil end
  return send(deps,actor,"CancelWarm",token,key)
 end
 function io:SetLiftLoadingVisible(actor,visible,token,floor) return send(deps,actor,"Overlay",visible,token,floor) end
 -- No event registration or native activation here. Explicit future
 -- commissioned transport opts in to the optional verified presentation cue.
 if deps.EnableVerifiedArrivalReceipts==true then
  function io:NotifyVerifiedDestinationOpened(actor,receipt)
   if type(receipt)~="table"or receipt.ActorId~=actor or receipt.Phase~="OpenDestination"or receipt.ReturnOrLobby~=false or receipt.ActualDestinationDoorOpenVerified~=true or receipt.ActualDestinationDockVerified~=true then return false end
   local token=receipt.Token;local key=receipt.LeaseKey
   if type(actor)~="string"or #actor==0 or #actor>128 or string.find(actor,"|",1,true) or type(token)~="number"or token~=token or token<1 or token>=2^53 or token%1~=0 or type(key)~="string"or #key>512 then return false end
   local plot,gen,rev,source,layout=string.match(key,"^([^|]+)|(%d+)|(%d+)|([a-f0-9]+)|([a-f0-9]+)$")
   local g,r=tonumber(gen),tonumber(rev)
   if not plot or #plot==0 or #plot>128 or not g or not r or g>=2^53 or r>=2^53 or tostring(g)~=gen or tostring(r)~=rev or #source~=64 or #layout~=64 then return false end
   local a,b=receipt.OriginFloorId,receipt.DestinationFloorId
   if type(a)~="string"or type(b)~="string"or not string.match(a,"^F0[1-5]$")or not string.match(b,"^F0[1-5]$")or a==b then return false end
   local fields={ActorId=true,Token=true,LeaseKey=true,OriginFloorId=true,DestinationFloorId=true,Phase=true,ActualDestinationDoorOpenVerified=true,ActualDestinationDockVerified=true,ReturnOrLobby=true}
   local count=0;for k in pairs(receipt)do if not fields[k]then return false end;count+=1 end;if count~=9 then return false end
   return send(deps,actor,"Lift.Arrival",table.clone(receipt))
  end
 end
 return io
end
-- `ObserveCriticalMarker`: direct, already-indexed actual floor/landing
-- source objects only; exact source/layout/generation/revision/marker ID,
-- class and descendant of trusted plot model must be checked by caller.
-- Engine readiness is NOT inferred from a single preload callback.
function Runtime.NewClientIO(deps)
 assert(type(deps)=="table" and deps.ContentProvider and type(deps.Schedule)=="function")
 local io={}
 function io:LeaseMatches(key,token,floor,zone) local ok,v=safe(deps.LeaseMatches,key,token,floor,zone);return ok and v==true end
 function io:ObserveCriticalMarker(id,key,floor,zone) local ok,v=safe(deps.ObserveCriticalMarker,id,key,floor,zone);return ok and v==true end
 function io:AssetSucceeded(id)
  local ok,v=pcall(function() return deps.ContentProvider:GetAssetFetchStatus(id) end)
  -- Actual binding supplies Enum.AssetFetchStatus.Success, never truthy
  -- string/Requested/Failure or generic RequestQueueSize.
  return ok and deps.AssetFetchSuccess~=nil and v==deps.AssetFetchSuccess
 end
 function io:BeginCriticalPreload(ids,done)
  if type(ids)~="table" or #ids>MAX_ASSET_IDS or type(done)~="function" then return false end
  local batch=table.clone(ids)
  if #batch==0 then done();return true end
  local ok=safe(deps.Schedule,function()
   pcall(function() deps.ContentProvider:PreloadAsync(batch,function(_assetId,_finalStatus) end) end)
   -- Per-ID final success is independently read during bounded probes.
   done()
  end)
  return ok
 end
 function io:ReportReadiness(token,key,ready) local ok,v=safe(deps.SendReadiness,token,key,ready);return ok and v==true end
 function io:SetLiftLoadingVisible(visible,token,floor) local ok,v=safe(deps.SetLiftLoadingVisible,visible,token,floor);return ok and v==true end
 function io:RetireLiftLoading(token) return safe(deps.RetireLiftLoading,token) end
 return io
end
-- Only a later reviewed and commissioned bootstrap can replace this gate.
-- It must verify real moving cab, native stream/collision/doors/refuge pins,
-- independently authoritative permission and current ownership lease, exact
-- player removal/reassignment, and separate client-owned decorative models.
-- No support to set this through user request, config attr or remote.
function Runtime.BindNative() return nil,"native-commissioning-required" end
return Runtime
