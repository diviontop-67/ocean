--!nonstrict
-- Isolated local builder controller. Never binds global input, remotes,
-- shared legacy HUD, currency/entitlements, or actual native placement.
local Rules=require(script.Parent.OverhaulAquariumDesignRules)
local Controller={};Controller.__index=Controller
local function validLease(n)
 return type(n)=="number"and n==n and n>=1 and n<=9007199254740991 and n==math.floor(n)
end
local function optionCopy(o)
 if not o then return nil end
 return{ObjectId=o.ObjectId,AssetId=o.AssetId,Name=o.Name,Kind=o.Kind,FootprintHalfX=o.FootprintHalfX,FootprintHalfZ=o.FootprintHalfZ,Movable=o.Movable,BlockReason=o.BlockReason,ReservationOnly=o.ReservationOnly}
end
local function moveCopy(p)
 if not p then return nil end
 return {ObjectId=p.ObjectId,AssetId=p.AssetId,X=p.X,Z=p.Z,Yaw=p.Yaw}
end
local function snapshotKey(s)
 local parts={s.FloorId,s.LayoutRevision,s.ProfileRevision,tostring(s.SourceOnly),tostring(s.NativeActivationAllowed)}
 for _,o in ipairs(s.Options)do table.insert(parts,table.concat({o.ObjectId,o.AssetId,o.Name,o.Kind,o.FootprintHalfX,o.FootprintHalfZ,tostring(o.Movable),tostring(o.BlockReason),tostring(o.ReservationOnly)},"\0"))end
 for _,p in ipairs(s.Positions)do table.insert(parts,table.concat({p.ObjectId,p.AssetId,p.X,p.Z,p.Yaw},"\0"))end
 return table.concat(parts,"\1")
end
local function requestCopy(r)
 local ms={}
 for _,m in ipairs(r.Moves)do table.insert(ms,moveCopy(m))end
 return {ExpectedLayoutRevision=r.ExpectedLayoutRevision,ExpectedProfileRevision=r.ExpectedProfileRevision,Moves=ms}
end
-- Real Roblox task.delay or an explicitly supplied test/adapter scheduler.
-- Refuse to start an operation that cannot have its uncertainty bounded.
local function armRequestTimeout(deps,expire)
 local schedule=deps.ScheduleRequestTimeout or (task and task.delay)
 if type(schedule)~="function"then return false end
 local ok,result=pcall(schedule,12,expire);return ok and result~=false
end
function Controller.new(deps)
 deps=deps or {}
 return setmetatable({Deps=deps,Destroyed=false,Opened=false,Scope=0,Session=0,Serial=0,Snapshot=nil,SnapshotKey=nil,
  Draft=Rules.newDraft(),Selected=nil,InFlight=nil,Accepted=nil,Status="Cancelled",LocalBlocked=false,NeedsRefresh=false,CommitPending=false,
  GhostKey=nil,ViewKey=nil,GhostMode=nil,RefreshPending=false,RefreshFlight=nil},Controller)
end
function Controller:canEdit()
 return self.Opened and not self.Destroyed and not self.CommitPending and not self.NeedsRefresh
end
function Controller:currentRequest()
 return Rules.request(self.Snapshot,self.Draft)
end
function Controller:canCommit()
 -- Disabled in the source edition. Only a separately commissioned, explicit
 -- client deployment AND an authenticated server approval could enable this.
 if Rules.NativeActivationAllowed~=true or self.Deps.NativeCommitEnabled~=true
 or not self:canEdit()or self.LocalBlocked or not self.Accepted or self.InFlight~=nil
 or not self.Snapshot or self.Snapshot.NativeActivationAllowed~=true
 or self.Accepted.NativeActivationAllowed~=true or type(self.Deps.RequestCommit)~="function"then return false end
 return self.Accepted.Key==Rules.requestKey(self:currentRequest())
end
function Controller:statusText()
 if self.Selected and self.Selected.ReservationOnly then
  if self.Status=="PreviewValid"or self.Status=="ReadyToApply"then return "Future space fits. Not built."end
  if self.Status=="PlacementPending"then return "Checking future tank space…"end
  if self.Status=="NoLayoutChange"or self.Status=="ChooseLocation"then return "Choose future space. Not built."end
 end
 return Rules.reasonText(self.Status)
end
function Controller:ghost()
 local p=self.Draft.Active;local o=self.Selected
 if not self.Opened or self.Destroyed or not p or not o or not o.Movable or self.NeedsRefresh or self.LocalBlocked then return nil end
 local state="Unchecked"
 if self.Status=="PlacementPending"then state="Pending"
 elseif self.Status=="PreviewValid"or self.Status=="ReadyToApply"then state="Valid"
 elseif self.Status~="ChooseLocation"and self.Status~="NoLayoutChange"and self.Status~="Cancelled"and self.Status~="Saving"and self.Status~="LayoutUpdated"then state="Invalid"end
 return {FloorId=self.Snapshot.FloorId,ObjectId=p.ObjectId,AssetId=p.AssetId,X=p.X,Z=p.Z,Yaw=p.Yaw,UnitsPerStud=self.Snapshot.UnitsPerStud,
  FootprintHalfX=o.FootprintHalfX,FootprintHalfZ=o.FootprintHalfZ,ReservationOnly=o.ReservationOnly,FootprintOnly=o.ReservationOnly,State=state,Reason=self:statusText()}
end
function Controller:view()
 local options={}
 if self.Snapshot then for _,o in ipairs(self.Snapshot.Options)do table.insert(options,optionCopy(o))end end
 return {Opened=self.Opened and not self.Destroyed,FloorId=self.Snapshot and self.Snapshot.FloorId or nil,Options=options,Selected=optionCopy(self.Selected),
  Status=self.Status,StatusText=self:statusText(),DraftCount=Rules.count(self.Draft),CanEdit=self:canEdit(),
  CanRotate=self:canEdit()and self.Selected~=nil and self.Selected.Movable and self.Draft.Active~=nil and not self.LocalBlocked,
  CanCommit=self:canCommit(),NeedsRefresh=self.NeedsRefresh,RefreshPending=self.RefreshPending,CommitPending=self.CommitPending,GhostMode=self.GhostMode,SourceOnly=not Rules.NativeActivationAllowed,
  Ghost=self:ghost(),Revision=self.Snapshot and self.Snapshot.LayoutRevision or nil}
end
function Controller:publish()
 local g=self:ghost()
 local gkey=g and table.concat({g.FloorId,g.ObjectId,g.AssetId,g.X,g.Z,g.Yaw,tostring(g.ReservationOnly),g.State,g.Reason},"|")or ""
 if self.GhostKey~=gkey then
  self.GhostKey=gkey
  self.GhostMode=nil
  if type(self.Deps.SetGhost)=="function"then
   local ok,shown,mode=pcall(self.Deps.SetGhost,g)
   if ok and shown==true and (mode=="FutureReservationFootprint"or mode=="OwnedFootprintFallback"or mode=="OwnedVisualGhost")then self.GhostMode=mode end
  end
 end
 local v=self:view()
 local key=table.concat({tostring(v.Opened),tostring(self.SnapshotKey),self.Selected and self.Selected.ObjectId or "",self.Selected and self.Selected.AssetId or "",
  v.Status,tostring(v.DraftCount),tostring(v.CanEdit),tostring(v.CanRotate),tostring(v.CanCommit),tostring(v.NeedsRefresh),tostring(v.RefreshPending),tostring(v.CommitPending),tostring(v.GhostMode),gkey},"|")
 if self.ViewKey~=key then
  self.ViewKey=key
  if type(self.Deps.OnChanged)=="function"then pcall(self.Deps.OnChanged,v)end
 end
end
-- scope is a trusted adapter-local monotonically increasing lease/session id;
-- it is never passed inside the domain request. Rebind with a new scope when
-- player, plot generation or active floor changes. Stale snapshots fail closed.
function Controller:open(raw,scope)
 if self.Destroyed or not validLease(scope)or scope<self.Scope then return false,"StaleOwnerProfile"end
 local s=Rules.snapshot(raw)
 if not s then return false,"InvalidSnapshot"end
 local key=snapshotKey(s)
 if scope==self.Scope and self.Snapshot then
  if not self.Opened or s.FloorId~=self.Snapshot.FloorId then return false,"WrongOwnerFloor"end
  if s.LayoutRevision<self.Snapshot.LayoutRevision then return false,"StaleLayoutRevision"end
  if s.ProfileRevision<self.Snapshot.ProfileRevision then return false,"StaleOwnerProfile"end
  if s.LayoutRevision==self.Snapshot.LayoutRevision and s.ProfileRevision==self.Snapshot.ProfileRevision then
   if key~=self.SnapshotKey then return false,"InvalidSnapshot"end
   -- An identical authoritative refresh after uncertain commit is a
   -- valid outcome too; drop the uncertain draft rather than leave the
   -- editor wedged. Ordinary repeated snapshots continue to preserve drafts.
   if not(self.NeedsRefresh and self.RefreshPending)then return true end
  end
 end
 self.Scope=scope;self.Session+=1
 self.Snapshot=s;self.SnapshotKey=key;self.Opened=true;self.Draft=Rules.newDraft();self.Selected=nil;self.InFlight=nil;self.Accepted=nil
 self.LocalBlocked=false;self.NeedsRefresh=false;self.RefreshPending=false;self.RefreshFlight=nil;self.CommitPending=false;self.Status="Cancelled"
 self:publish();return true
end
function Controller:close()
 if self.Destroyed then return false end
 self.Session+=1;self.Opened=false;self.Draft=Rules.newDraft();self.Selected=nil;self.InFlight=nil;self.Accepted=nil
 self.LocalBlocked=false;self.NeedsRefresh=false;self.RefreshPending=false;self.RefreshFlight=nil;self.CommitPending=false;self.Status="Cancelled"
 self:publish();return true
end
function Controller:Destroy()
 if self.Destroyed then return end
 self:close();self.Destroyed=true;self.Deps={}
end
function Controller:finishPreview(flight,raw)
 if self.Destroyed or not self.Opened or self.InFlight~=flight or self.Session~=flight.Session then return false end
 self.InFlight=nil
 local request=self:currentRequest();local key=Rules.requestKey(request)
 if self.LocalBlocked or not request then self:publish();return false end
 if key~=flight.Key then
  -- Obsolete request result must not recolor current ghost or authorize a save.
  self:startPreview()
  return false
 end
 local result=Rules.previewReply(self.Snapshot,flight.Request,raw)
 self.Accepted=nil
 if not result then
  self.Status="PreviewUnavailable"
 elseif result.Ok then
  self.Accepted={Key=flight.Key,Request=requestCopy(flight.Request),NativeActivationAllowed=result.NativeActivationAllowed}
  self.Status=if self:canCommit()then "ReadyToApply"else"PreviewValid"
 else
  self.Status=result.Reason
  self.NeedsRefresh=Rules.needsRefresh(result.Reason)
 end
 self:publish()
 return result~=nil and result.Ok==true
end
function Controller:startPreview()
 if not self:canEdit()or self.LocalBlocked then self:publish();return false end
 local req=self:currentRequest();self.Accepted=nil
 if not req then
  self.Status=if self.Selected then "NoLayoutChange"else"Cancelled"
  self:publish();return true
 end
 self.Status="PlacementPending"
 if self.InFlight~=nil then self:publish();return true end
 local key=Rules.requestKey(req);self.Serial+=1
 local flight={Session=self.Session,Serial=self.Serial,Key=key,Request=requestCopy(req)}
 self.InFlight=flight
 self:publish()
 if type(self.Deps.RequestPreview)~="function"then
  return self:finishPreview(flight,nil)
 end
 local function expire()
  if self.Destroyed or not self.Opened or self.InFlight~=flight or self.Session~=flight.Session then return end
  self.InFlight=nil;self.Accepted=nil
  -- Timeout is uncertainty, not a negative server answer. Never submit
  -- another coalesced draft until the player explicitly requests a retry.
  if not self.LocalBlocked and self:currentRequest()then self.Status="PreviewUnavailable"end
  self:publish()
 end
 if self.InFlight~=flight or self.Session~=flight.Session then return false end
 local armed=armRequestTimeout(self.Deps,expire)
 if not armed or self.InFlight~=flight then expire();return false end
 -- Exactly three request fields; outside correlation remains in this closure.
 -- Keep an independent protected copy to defeat accidental transport mutation.
 local ok,result=pcall(self.Deps.RequestPreview,requestCopy(req),function(data)
  return self:finishPreview(flight,data)
 end)
 if (not ok or result==false)and self.InFlight==flight then
  self:finishPreview(flight,nil)
  return false
 end
 return true
end
function Controller:select(objectId,assetId)
 if not self:canEdit()or not self.Snapshot then return false,self.Status end
 local option=Rules.option(self.Snapshot,objectId,assetId)
 self.Selected=option
 if not option then
  self.Draft.Active=nil;self.LocalBlocked=true;self.Accepted=nil;self.Status="NoSelection";self:publish();return false,self.Status
 end
 if not option.Movable then
  self.Draft.Active=nil;self.LocalBlocked=true;self.Accepted=nil;self.Status=option.BlockReason or "ImmutableCanonicalTank";self:publish();return false,self.Status
 end
 local priorKey=Rules.requestKey(self:currentRequest())
 local ok,changed=Rules.select(self.Draft,self.Snapshot,option)
 if not ok then self.LocalBlocked=true;self.Accepted=nil;self.Status=changed;self.Draft.Active=nil;self:publish();return false,changed end
 self.LocalBlocked=false
 if changed then self:startPreview()
 elseif self.Draft.Active==nil then
  self.Status="ChooseLocation";self.Accepted=nil;self:publish()
 elseif self.Accepted and self.Accepted.Key==priorKey then
  self.Status=if self:canCommit()then"ReadyToApply"else"PreviewValid";self:publish()
 elseif self.InFlight then
  self.Status="PlacementPending";self:publish()
 elseif self:currentRequest()then self:startPreview()
 else self.Status="NoLayoutChange";self:publish()end
 return true
end
function Controller:point(xHalfStud,zHalfStud)
 if not self:canEdit()or not self.Selected or not self.Selected.Movable then return false,self.Status end
 local previous=self.Draft.Active or self.Draft.MovesByObject[self.Selected.ObjectId]or self.Snapshot.PositionsById[self.Selected.ObjectId]
 local yaw=previous and previous.Yaw or 0
 local p=Rules.placement(self.Selected,xHalfStud,zHalfStud,yaw,self.Snapshot)
 if not p then
  self.LocalBlocked=true;self.Accepted=nil;self.Draft.Active=nil;self.Status="InvalidSnappedPlacement";self:publish()
  return false,self.Status
 end
 local recovering=self.LocalBlocked
 self.LocalBlocked=false
 local ok,changed=Rules.stage(self.Draft,self.Snapshot,p)
 if not ok then self.LocalBlocked=true;self.Draft.Active=nil;self.Accepted=nil;self.Status=changed;self:publish();return false,changed end
 if changed or recovering then self:startPreview()
 else self:publish()end
 return true
end
function Controller:rotate(direction)
 if not self:canEdit()or self.LocalBlocked or not self.Selected or not self.Selected.Movable or not self.Draft.Active then return false,self.Status end
 if direction~=1 and direction~=-1 then return false,"InvalidSnappedPlacement"end
 local active=self.Draft.Active
 local p=Rules.placement(self.Selected,active.X,active.Z,(active.Yaw+direction)%4,self.Snapshot)
 if not p then return false,"InvalidSnappedPlacement"end
 local ok,changed=Rules.stage(self.Draft,self.Snapshot,p)
 if not ok then self.Status=changed;self.LocalBlocked=true;self.Accepted=nil;self:publish();return false,changed end
 if changed then self:startPreview()else self:publish()end
 return true
end
function Controller:cancel()
 if not self.Opened or self.Destroyed or self.CommitPending then return false end
 self.Session+=1;self.InFlight=nil;self.Accepted=nil;self.Draft=Rules.newDraft();self.Selected=nil;self.LocalBlocked=false
 self.RefreshPending=false;self.RefreshFlight=nil
 if not self.NeedsRefresh then self.Status="Cancelled"end
 self:publish();return true
end
function Controller:retry()
 if not self:canEdit() or self.LocalBlocked or self.InFlight~=nil or not self:currentRequest()then return false end
 return self:startPreview()
end
function Controller:refresh()
 if not self.Opened or self.Destroyed or self.CommitPending or self.RefreshPending or not self.NeedsRefresh or type(self.Deps.RequestRefresh)~="function"then return false end
 -- No price/authority asserted. One refresh in flight per current session.
 -- Adapter supplies a verified snapshot or calls done for failure/retry.
 local flight={Session=self.Session,Scope=self.Scope};self.RefreshFlight=flight;self.RefreshPending=true;self:publish()
 local function finish()
  if self.Destroyed or self.Session~=flight.Session or self.Scope~=flight.Scope or self.RefreshFlight~=flight then return false end
  self.RefreshPending=false;self.RefreshFlight=nil;self:publish();return true
 end
 -- Lost or delayed callbacks must not wedge REFRESHING, nor may an
 -- earlier expired refresh clear a newer request in the same session.
 if self.RefreshFlight~=flight then return false end
 local armed=armRequestTimeout(self.Deps,finish)
 if not armed or self.RefreshFlight~=flight then finish();return false end
 local ok,rv=pcall(self.Deps.RequestRefresh,finish)
 if (not ok or rv==false)and self.Session==flight.Session then finish();return false end
 return true
end
function Controller:commit()
 if not self:canCommit()then
  -- Never claim persistence from an uncommissioned preview.
  return false,"NativeModularLayoutDisabled"
 end
 -- Future explicitly commissioned deployment: identical server-approved
 -- request; trusted adapter applies CAS and returns a NEW authoritative DTO.
 local req=requestCopy(self.Accepted.Request);local session=self.Session;local scope=self.Scope
 self.CommitPending=true;self.Status="Saving";self:publish()
 local answered=false
 local function expire()
  if answered or self.Destroyed or self.Session~=session or self.Scope~=scope then return end
  answered=true;self.CommitPending=false;self.Accepted=nil
  self.Status="PreviewUnavailable";self.NeedsRefresh=true;self:publish()
 end
 -- Bound uncertainty without resending, claiming success, or changing the
 -- source-only/native admission gates. Only a fresh authoritative snapshot
 -- can restore editing, including the unchanged revision after no commit.
 local schedule=self.Deps.ScheduleCommitTimeout or (task and task.delay)
 if type(schedule)~="function"then expire();return false end
 local scheduled=pcall(schedule,12,expire)
 if not scheduled or answered then expire();return false end
 local ok,result=pcall(self.Deps.RequestCommit,requestCopy(req),function(reply)
  if answered or self.Destroyed or self.Session~=session or self.Scope~=scope then return end
  answered=true;self.CommitPending=false;self.Accepted=nil
  local r=Rules.previewReply(self.Snapshot,req,type(reply)=="table"and reply.Receipt or nil)
  if r and r.Ok and type(reply.Snapshot)=="table"then
   local s=Rules.snapshot(reply.Snapshot)
   if s and s.FloorId==self.Snapshot.FloorId and s.LayoutRevision>req.ExpectedLayoutRevision and s.ProfileRevision>=req.ExpectedProfileRevision then
    -- Actual confirmed snapshot must contain exactly all requested positions.
    local confirmed=true
    for _,m in ipairs(req.Moves)do if not Rules.samePosition(s.PositionsById[m.ObjectId],m)then confirmed=false;break end end
    if confirmed and self:open(reply.Snapshot,scope)then self.Status="LayoutUpdated";self:publish();return end
   end
  end
  self.Status=if r and not r.Ok then r.Reason else"PreviewUnavailable"
  self.NeedsRefresh=true;self:publish()
 end)
 if(not ok or result==false)and not answered and self.Session==session then
  expire();return false
 end
 return true
end
return Controller
