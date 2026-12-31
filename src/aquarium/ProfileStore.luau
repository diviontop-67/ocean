--!nonstrict
-- Reuses the old PlayerDataService per-user leased UpdateAsync pattern, but
-- with a separate schema/store and commit-before-publish for aquarium assets.
local P=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('AquariumProfile')) else require('./AquariumProfile')
local R=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('AquariumRules')) else require('./AquariumRules')
local Gear=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('GearCatalog')) else require('./GearCatalog')
local C=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('AquariumCatalog')) else require('./AquariumCatalog')
local S={}; S.__index=S
S.StoreName=P.StoreName
S.LeaseSeconds=120
S.MaxProfileBytes=1000000
S.MaxNonUrgentBytesPerMinute=1800000
local function safeCall(backend,key,fn)
 local possibleCommit=false
 local ok,result=pcall(function()return backend:UpdateAsync(key,function(old,keyInfo)
  local value=fn(old)
  if value==nil then return nil end
  -- Preserve existing DataStore key user association and metadata. New
  -- legitimate profile keys are associated with their owning UserId.
  if keyInfo then
   local users,metadata=keyInfo:GetUserIds(),keyInfo:GetMetadata()
   possibleCommit=true;return value,users,metadata
  end
  local uid=tonumber(string.match(key,'^User_(%d+)$'))
  possibleCommit=true;return value,if uid then {uid}else nil
 end)end)
 -- A returned candidate is not proof of commit. It is evidence that a
 -- lost acknowledgement may conceal a durable receipt requiring prompt
 -- exact-token reconciliation.
 return ok,result,possibleCommit
end
-- A missing lock is the normal released state. A present but malformed lock
-- is not a free slot, even if its timestamp happens to compare as expired.
local function validLock(lock)
 return type(lock)=='table' and P.Id(lock.Token) and P.Int(lock.ExpiresAt,0,1e12+S.LeaseSeconds)
end
local function validEnvelope(old)
 return type(old)=='table' and type(old.Data)=='table' and (old.SessionLock==nil or validLock(old.SessionLock))
end
-- Reconcile(nil) initializes a brand-new player. Only first acquisition can
-- use that path. No established writer may accept an older durable revision.
local function storedProfile(store,e,old,uid,now)
 if not validEnvelope(old)then return nil,'MalformedEnvelope'end
 local called,p,why=pcall(P.Reconcile,old.Data,uid,now,store.ConstructionDomain)
 if not called then return nil,'InvalidStoredProfile'end
 if p and e.Data and p.Revision<e.Data.Revision then return nil,'RevisionRegression'end
 return p,why
end
-- Only failures reading the actual authoritative stored profile (or a
-- confirmed ownership/conflicting-receipt fence) invalidate the local
-- lease. A rejected new mutation must not evict an otherwise valid owner.
local function fenceInvalid(e,reason,invalidStored)
 if invalidStored or reason=='RevisionRegression' or reason=='MalformedEnvelope' or reason=='SchemaOrOwnerMismatch'then
  e.Ready=false;e.RecoveryDenied=true;e.RecoveryDeniedReason=reason or 'InvalidStoredProfile'
  return true
 end
 return false
end
local function validCandidate(store,p,uid)
 local ok,valid,why=pcall(P.Validate,p,uid,store.ConstructionDomain)
 if not ok then return false,'InvariantFailed'end
 return valid,why or 'InvariantFailed'
end
local function owns(envelope,uid,token,now)
	return type(envelope)=='table' and type(envelope.Data)=='table' and envelope.Data.OwnerUserId==uid and validLock(envelope.SessionLock) and envelope.SessionLock.Token==token and envelope.SessionLock.ExpiresAt>now
end
local function envelope(p,token,job,now) return {Data=p,SessionLock={Token=token,JobId=job,ExpiresAt=now+S.LeaseSeconds}} end
function S.new(opts)
	assert(type(opts)=='table' and opts.Backend and type(opts.Clock)=='function' and type(opts.Token)=='function' and type(opts.LegacyReader)=='function','Injected new namespace, server clock, unique token and read-only migration are mandatory')
	assert(opts.StoreName==S.StoreName,'Unsafe store namespace')
	return setmetatable({Backend=opts.Backend,Clock=opts.Clock,Token=opts.Token,JobId=opts.JobId or 'test',LegacyReader=opts.LegacyReader,GetOptions=opts.GetOptions,CanWrite=opts.CanWrite,MeasureSize=opts.MeasureSize,ConstructionDomain=opts.ConstructionDomain,Entries={},AcquireFailures={},AcquireFailureSlots={},AcquireFailureCursor=1},S)
end
function S:_now() local n=self.Clock(); assert(P.Int(n,0,1e12),'Invalid server clock'); return n end
function S:_budgetAvailable() if type(self.CanWrite)~='function'then return true end;local ok,allowed=pcall(self.CanWrite);return ok and allowed==true end
function S:_allowWrite(e,urgent,settlement)
 local now=self:_now()
 local budget=urgent or self:_budgetAvailable()
 local estimated=e.Bytes or 4096
 local measured=type(self.MeasureSize)=='function'
 if measured and (not e.WindowAt or now-e.WindowAt>=60)then e.WindowAt=now;e.WindowBytes=0 end
 local limit=S.MaxNonUrgentBytesPerMinute
 if not urgent and not settlement and 3*estimated<=limit then limit-=estimated end
 local normal=budget and (not measured or urgent or (e.WindowBytes or 0)+estimated<=limit)
 -- Allow one reserved authenticated settlement attempt per minute even
 -- when an ordinary budget hint or byte window would reject. Transport
 -- outages are still honored; an ambiguous write is never refunded.
 local emergency=false
 if not normal then
  if not settlement or (e.SettlementEmergencyAt and now-e.SettlementEmergencyAt<60)then return false end
  e.SettlementEmergencyAt=now;emergency=true
 end
 if measured then e.WindowBytes=(e.WindowBytes or 0)+estimated end
 return true,{At=e.WindowAt,Bytes=if measured then estimated else 0,EmergencyAt=if emergency then now else nil}
end
function S:_refundWrite(e,reservation)
 -- Only a confirmed cancellation writes no bytes. Never clear a charge
 -- from a later window or an ambiguous backend acknowledgement.
 if not reservation then return end
 if reservation.Bytes>0 and e.WindowAt==reservation.At then e.WindowBytes=math.max(0,(e.WindowBytes or 0)-reservation.Bytes)end
 if reservation.EmergencyAt and e.SettlementEmergencyAt==reservation.EmergencyAt then e.SettlementEmergencyAt=nil end
end
-- Reconcile the estimated admission charge with the actual measured
-- envelope. A confirmed transport may grow or shrink the profile. An
-- unknown acknowledgement can increase the estimate but never refund it.
-- A retried UpdateAsync transform may have produced multiple candidate
-- sizes: the largest plausible size is reserved when the ACK is unknown.
-- This remains a local soft preflight, not a native per-key quota promise.
function S:_accountWrite(e,reservation,measured,confirmed)
 if not reservation or reservation.Bytes<=0 then return end
 local actual=if P.Int(measured,1,S.MaxProfileBytes)then measured else reservation.Bytes
 local charged=if confirmed then actual else math.max(actual,reservation.Bytes)
 local now=self:_now()
 if e.WindowAt==reservation.At then
  if now-e.WindowAt>=60 then
   -- The yielding request may have committed near the end, so charge the
   -- possible write in a renewed window rather than forgetting it.
   e.WindowAt=now;e.WindowBytes=charged
  else
   if now<e.WindowAt then e.WindowAt=now end
   e.WindowBytes=math.max(0,(e.WindowBytes or 0)-reservation.Bytes)+charged
  end
 end
end
-- Bounded read-side retry records do not retain player profiles or a
-- lease token unless an earlier write response was actually ambiguous.
local function acquireBackoff(store,uid,e,now,reason)
 local record=store.AcquireFailures[uid]
 local delay=math.min(30,(record and record.Delay or 1.5)*2)
 if not record then
  local at=store.AcquireFailureCursor;local previous=store.AcquireFailureSlots[at]
  if previous and store.AcquireFailures[previous.Uid]==previous then store.AcquireFailures[previous.Uid]=nil end
  record={Uid=uid};store.AcquireFailureSlots[at]=record
  store.AcquireFailureCursor=if at==1024 then 1 else at+1
 end
 record.Delay=delay;record.RetryAt=now+delay;record.Reason=reason;store.AcquireFailures[uid]=record
 if not e.AcquirePending then store.Entries[uid]=nil end
 return false,reason
end
function S:_measured(value)
 if type(self.MeasureSize)~='function'then return true,nil end
 local ok,n=pcall(self.MeasureSize,value);if not ok or not P.Int(n,1,S.MaxProfileBytes)then return false,nil end;return true,n
end
-- Actual store transport failure does not prove absence or failure of a
-- commit. Permit an immediate exact retry (usual lost ACK recovery), then
-- bounded backoff across all normal CAS paths for this one entry. Release
-- is a separate priority lane; it must get a prompt attempt even when a
-- normal reconciliation was throttled. Neither lane resets the lease or
-- the pending transaction identity, and there is never a fallback write.
local function transportReady(e,lane,now)
 local retry=e[lane]
 if not retry then return true end
 if now<retry.At then
  -- Rebase a bounded delay if the injected wall clock moved backwards.
  retry.At=now;retry.RetryAt=now+retry.Delay
 end
 return now>=retry.RetryAt
end
local function transportResult(e,lane,confirmed,now,possibleCommit)
 if confirmed then e[lane]=nil;return end
 local retry=e[lane];local count=math.min(5,(retry and retry.Failures or 0)+1)
 -- The first candidate-producing failure after earlier pre-transform
 -- outages earns one prompt reconciliation, just as an initial lost ACK
 -- does. Never repeatedly waive delay for another possible commit during
 -- the same unresolved failure streak.
 local firstPossible=possibleCommit and not (retry and retry.SawPossibleCommit)
 local delay=if count==1 or firstPossible then 0 else 2^(count-2)
 e[lane]={Failures=count,At=now,Delay=delay,RetryAt=now+delay,SawPossibleCommit=(retry and retry.SawPossibleCommit==true)or possibleCommit==true}
end
function S:_key(uid) return 'User_'..tostring(uid) end
function S:HasActiveLease(uid) local e=self.Entries[uid]; return e~=nil and e.Ready==true and e.LeaseUntil>self:_now() end
function S:ReadFrameTuning(uid,frameId)local e=self.Entries[uid];if not self:HasActiveLease(uid)then return nil end;return C.GetUtilityModifiers(frameId,e.Data.OwnedFrames[frameId])end
function S:ReadEquippedGear(uid,frameId,slot) local e=self.Entries[uid];if not self:HasActiveLease(uid)then return nil end;return Gear.GetEquipped(e.Data,frameId,slot)end
function S:ReadBaitUnlocks(uid)
 local e=self.Entries[uid];if not self:HasActiveLease(uid)then return nil end
 -- Per lease and *confirmed durable* revision. In particular a lost
 -- acknowledgement cannot optimistically unlock a newly banked recipe.
 -- No whole-profile clone, accrual, checkpoint or DataStore call here.
 local cached=e.BaitUnlocks
 if not cached or cached.Revision~=e.Data.Revision then cached=R.BaitUnlocks(e.Data);e.BaitUnlocks=cached end
 return {Recipes=table.clone(cached.Recipes),Revision=cached.Revision}
end
-- Hot vehicle checks use exact lease-protected scalar evidence, never a
-- private owner view, whole inventory copy, forecast or DataStore request.
function S:ReadBoardingProof(uid)
 local e=self.Entries[uid];if not self:HasActiveLease(uid)then return nil end
 local p=e.Data;return {OwnerUserId=p.OwnerUserId,ActiveFrame=p.ActiveFrame,Revision=p.Revision,
  FleetPending=e.PendingKey~=nil and e.PendingClass=='Fleet',
  CrashRecoveryId=p.CrashRecovery and p.CrashRecovery.EscrowId}
end
function S:ReadOwnsFrame(uid,id)
 local e=self.Entries[uid];return self:HasActiveLease(uid)and e.Data.OwnedFrames[id]~=nil
end
function S:ReadAutoStabilisePreference(uid)
 local e=self.Entries[uid];if not self:HasActiveLease(uid)then return nil end
 return e.Data.Preferences.AutoStabilise
end
function S:ReadConstructionEnabled(uid)
 local e=self.Entries[uid];return self:HasActiveLease(uid)and e.Data.SchemaVersion==C.ConstructionSchemaVersion and self.ConstructionDomain~=nil
end
-- Narrow server world projection, never sent as a public DTO. No private
-- inventory, prices, receipt history or uncommissioned tank contents.
-- A single bounded DTO per confirmed data identity and exact display
-- second. Weak source identity cannot keep an obsolete private profile
-- alive; always recheck lease and return detached values. This does NOT
-- cache native placement, connectivity, commission or purchase proof.
local function timedRead(e,field,at,display,build)
 local cache=e[field]
 if not cache or cache.Identity.Data~=e.Data or cache.At~=at or cache.Display~=display then
  cache={Identity=setmetatable({Data=e.Data},{__mode='v'}),At=at,Display=display,Value=build()}
  e[field]=cache
 end
 return P.Copy(cache.Value)
end
function S:ReadConstructionWorldState(uid)
 local e=self.Entries[uid];local at=self:_now()
 if not e or not e.Ready or e.LeaseUntil<=at or e.Data.SchemaVersion~=C.ConstructionSchemaVersion or not self.ConstructionDomain then return nil end
 return timedRead(e,'ConstructionWorldCache',at,at,function()
  local p=e.Data;local a=p.Aquarium;local c=a.Construction;local tanks={};local private={}
  for id in pairs(a.Tanks)do private[id]=true;tanks[id]=R.ExhibitTankView(p,id,at)end
  local effective=if c.PriorEditionPurchasedBits then self.ConstructionDomain:Encode(self.ConstructionDomain:EffectiveOwned(p))else c.PurchasedBits
  if not effective then return nil end
  return {OwnerUserId=uid,Revision=p.Revision,CatalogVersion=c.CatalogVersion,PurchasedBits=effective,DeepWaterChoice=c.DeepWaterChoice,PrivateTanks=private,CompleteRooms=P.Copy(a.Rooms),PublicRooms=P.Copy(c.PublicRooms),PublicTanks=P.Copy(c.PublicTanks),Tanks=tanks,Decorations=P.Copy(a.Decorations)}
 end)
end
function S:ReadSpecimenTank(uid,id)
 local e=self.Entries[uid];if not self:HasActiveLease(uid)or not P.Id(id)then return nil end
 local s=e.Data.Specimens[id];return s and s.TankId or nil
end
function S:PublicView(uid,displayNow)
 local e=self.Entries[uid];local at=self:_now();if not e or not e.Ready or e.LeaseUntil<=at then return nil end
 local display=displayNow or at
 return timedRead(e,'PublicCache',at,display,function()return R.PublicPlotView(e.Data,at,display)end)
end
-- Only server-side command preflight needs these scalar fields and one
-- previously confirmed receipt, never the complete private inventory.
-- The identity and transaction shape are still authenticated by Service.
function S:ReadOwnerActionProof(uid,key)
 local e=self.Entries[uid];if not self:HasActiveLease(uid)then return nil end
 local p=e.Data;local escrow=p.CrashRecovery
 return {SchemaVersion=p.SchemaVersion,Revision=p.Revision,NextSequence=p.NextSequence,
  CrashRecovery=if escrow then {EscrowId=escrow.EscrowId,ExpeditionId=escrow.ExpeditionId}else nil,
  Receipt=if P.Id(key)then P.Copy(p.Receipts[key])else nil}
end
function S:ReadResearchState(uid)
 local e=self.Entries[uid];if not self:HasActiveLease(uid)then return nil end
 local identity=e.ResearchIdentity;local at=self:_now()
 if not identity or identity.Data~=e.Data then
  e.ResearchIdentity=setmetatable({Data=e.Data},{__mode='v'});e.ResearchEvidence=R.ResearchEvidence(e.Data);e.ResearchAt=nil
 end
 -- Exact integer server second preserves any actual UTC/day rollover and
 -- time-dependent tutorial/forecast, without recomputing every vehicle tick.
 if e.ResearchAt~=at then e.ResearchCache=R.ResearchView(e.Data,at,e.ResearchEvidence);e.ResearchAt=at end
 return P.Copy(e.ResearchCache)
end
function S:CaptureView(uid)
 local e=self.Entries[uid];if not self:HasActiveLease(uid)then return nil end
 -- Each confirmed load/transaction/renewal replaces the data table. This
 -- identity cache never observes speculative/unacknowledged mutations;
 -- callers receive detached bounded DTOs and cannot poison the cache.
 local identity=e.CaptureViewIdentity
 if not identity or identity.Data~=e.Data then
  -- Weak identity does not retain an obsolete full inventory while a
  -- docked owner makes changes without subsequently entering capture.
  e.CaptureViewIdentity=setmetatable({Data=e.Data},{__mode='v'});e.CaptureViewCache=R.CaptureView(e.Data)
 end
 return P.Copy(e.CaptureViewCache)
end
function S:ReadCanSecureSpecimen(uid,speciesId,sizeClass,frameId,count,schoolSizes,expeditionId)
 local e=self.Entries[uid];if not self:HasActiveLease(uid)then return false,'ProfileUnavailable'end
 return R.CanSecureSpecimen(e.Data,speciesId,sizeClass,frameId,count,schoolSizes,expeditionId)
end
function S:ReadCanStartMiremaw(uid)
 local e=self.Entries[uid];if not self:HasActiveLease(uid)then return false,{{Kind='ProfileUnavailable'}}end
 return R.CanStartMiremaw(e.Data)
end
function S:Get(uid) local e=self.Entries[uid]; return if e and e.Ready and e.LeaseUntil>self:_now() then P.Copy(e.Data) else nil end
function S:View(uid) local e=self.Entries[uid]; return if e and e.Ready and e.LeaseUntil>self:_now() then R.View(e.Data,self:_now(),self.ConstructionDomain) else nil end
-- A known admitted account whose lease expired during an outage can recover
-- ONLY its exact still-stored token/envelope. This is lease renewal, not a
-- fresh acquisition: never seize another token, absent/malformed data, or a
-- regressed durable revision. Keep ambiguous mutation identity until a
-- successful compare-and-swap rereads the true authoritative receipt.
function S:RenewOwnLease(uid)
 local e=self.Entries[uid]
 if not e or type(e.Data)~='table' or not P.Id(e.Token) then return false,'ProfileUnavailable'end
 if e.RecoveryDenied then return false,'LeaseLost'end
 if e.Busy then return false,'ProfileBusy'end
 if e.Ready and e.LeaseUntil>self:_now() then return true,{Recovered=false,Pending=e.PendingKey~=nil}end
 local now=self:_now();if now<(e.NextRecoveryAt or 0)or not transportReady(e,'WriteRetry',now)then return false,'SavePending'end
 e.NextRecoveryAt=now+3
 local allowed,reservation=self:_allowWrite(e,false);if not allowed then return false,'SavePending'end
 local token=e.Token;local key,fp=e.PendingKey,e.PendingFingerprint
 e.Busy=true;local rejection=nil;local measured=nil;local attemptedMax=nil;local invalidStored=false
 local ok,result,possibleCommit=safeCall(self.Backend,self:_key(uid),function(old)
  local at=self:_now();rejection=nil;invalidStored=false
  if old~=nil and not validEnvelope(old)then rejection='MalformedEnvelope';return nil end
  if old==nil or old.Data.OwnerUserId~=uid or not old.SessionLock or old.SessionLock.Token~=token then rejection='LeaseLost';return nil end
  local p,why=storedProfile(self,e,old,uid,at);if not p then rejection=why;invalidStored=true;return nil end
  local r=key and p.Receipts[key];if r and r.Fingerprint~=fp then rejection='TransactionConflict';return nil end
  -- Pure lease-only renewal; do not mint another visit or change income,
  -- receipts or revision. The next actual checkpoint handles accrual.
  local out=envelope(p,token,self.JobId,at);local fits,size=self:_measured(out);if not fits then rejection='ProfileTooLarge';return nil end;measured=size;if size then attemptedMax=math.max(attemptedMax or 0,size)end;return out
 end)
 e.Busy=false
 if ok and owns(result,uid,token,self:_now())then
  transportResult(e,'WriteRetry',true,self:_now());self:_accountWrite(e,reservation,measured,true)
  local receipt=key and result.Data.Receipts[key]
  e.Data=P.Copy(result.Data);e.Ready=true;e.LeaseUntil=result.SessionLock.ExpiresAt;e.Bytes=measured or e.Bytes;e.PendingKey=nil;e.PendingFingerprint=nil;e.NextRecoveryAt=nil
  return true,{Recovered=true,Pending=false,Committed=receipt~=nil,Receipt=if receipt then P.Copy(receipt.Result)else nil}
 end
 if ok and rejection then
  transportResult(e,'WriteRetry',true,self:_now())
  self:_refundWrite(e,reservation)
  if fenceInvalid(e,rejection,invalidStored) or rejection=='LeaseLost' or rejection=='TransactionConflict'then e.Ready=false;e.RecoveryDenied=true;e.RecoveryDeniedReason=rejection;return false,'LeaseLost'end
  return false,rejection
 end
 transportResult(e,'WriteRetry',false,self:_now(),possibleCommit);self:_accountWrite(e,reservation,if possibleCommit then attemptedMax else nil,false)
 return false,'SavePending'
end
function S:Acquire(uid)
	if not P.Int(uid,1,9007199254740991) then return false,'InvalidUser' end
	local current=self.Entries[uid];if current and current.Data then
  if current.Ready and current.LeaseUntil>self:_now()then return true,P.Copy(current.Data),0 end
  local renewed,why=self:RenewOwnLease(uid);if not renewed then return false,why end;return true,P.Copy(current.Data),0
 end
	if current and current.Busy then return false,'ProfileBusy' end
 local retry=self.AcquireFailures[uid]
 if retry and self:_now()<retry.RetryAt then return false,retry.Reason end
	local token=if current then current.Token else self.Token()
	if not P.Id(token) then return false,'InvalidLeaseToken' end
	local e=current or {Token=token,Ready=false}; self.Entries[uid]=e
 if not transportReady(e,'WriteRetry',self:_now())then return false,'LoadPending'end
 e.Busy=true
	-- Initial migration preflight outside the yielding-forbidden UpdateAsync transform.
 if not self:_budgetAvailable()then e.Busy=false;return false,'LoadPending' end
 local readOK, preflight=pcall(function() return self.Backend:GetAsync(self:_key(uid),self.GetOptions) end)
 if not readOK then e.Busy=false;return acquireBackoff(self,uid,e,self:_now(),'LoadPending')end
 -- Noncached preflight can avoid an unnecessary UpdateAsync on a verified
 -- foreign lease. The later CAS still independently checks ownership.
 local lock=if validEnvelope(preflight)then preflight.SessionLock else nil
 if lock and lock.Token~=token and lock.ExpiresAt>self:_now()then
  e.Busy=false;return acquireBackoff(self,uid,e,self:_now(),'ProfileLocked')
 end
 local migration=nil
 if preflight==nil then
  local called, migrated, value=pcall(self.LegacyReader,uid)
  if not called or not migrated or type(value)~='table' or value.Status~='Complete' or value.Version~=1 then
   e.Busy=false;return acquireBackoff(self,uid,e,self:_now(),if called and type(value)=='string'then value else 'LegacyReadUnavailable')
  end
  migration=value
 end
 local rejection=nil
 local allowed,reservation=self:_allowWrite(e,false);if not allowed then e.Busy=false;return false,'LoadPending'end
 local measured=nil;local attemptedMax=nil
 local ok,result,possibleCommit=safeCall(self.Backend,self:_key(uid),function(old)
  local now=self:_now();rejection=nil
		if old~=nil and not validEnvelope(old) then rejection='MalformedEnvelope'; return nil end
		local lock=old and old.SessionLock
		if lock and lock.ExpiresAt>now and lock.Token~=token then rejection='ProfileLocked'; return nil end
		local called,p,reason=pcall(P.Reconcile,old and old.Data,uid,now,self.ConstructionDomain); if not called or not p then rejection=reason or 'InvalidStoredProfile'; return nil end
        if old==nil then if not migration then rejection='MigrationReadRequired'; return nil end; p.Migration=P.Copy(migration);p.Preferences=C.NewPreferences(migration.CompatibleSettings) end
        if type(p.Migration)~='table' or p.Migration.Status~='Complete' or p.Migration.Version~=1 then rejection='MigrationRequired'; return nil end
		-- Persist cap-limited accrual before announcing new owner. If prior
		-- Acquire wrote but its response was lost, same token is idempotent.
  local sameToken=old and type(lock)=='table' and lock.Token==token
  local function candidate(data,withAccrual)
   local earned=0
   if withAccrual then
    local accrued,value=pcall(R.Accrue,data,now)
    if not accrued then return nil,'InvariantFailed'end
    earned=value
   end
   local firstVisit=false;local day1Return=false
   if sameToken then
    if P.Int(old.AcquireEarned,0,1e12)then earned=old.AcquireEarned end
    firstVisit=old.AcquireFirstVisit==true;day1Return=old.AcquireDay1Return==true
   else
    local day=P.Day(now);local stats=data.Analytics
    firstVisit=stats.Visits==0 and not stats.HistoricalUnknown
    if not stats.HistoricalUnknown and not stats.Day1Returned and day==stats.FirstPlayDay+1 and stats.Visits>=1 then stats.Day1Returned=true;day1Return=true end
    stats.Visits+=1;stats.LastVisitDay=math.max(stats.LastVisitDay,day)
   end
   local valid,why=validCandidate(self,data,uid);if not valid then return nil,why end
   local out=envelope(data,token,self.JobId,now);out.AcquireEarned=earned;out.AcquireFirstVisit=firstVisit;out.AcquireDay1Return=day1Return
   local fits,size=self:_measured(out);if not fits then return nil,'ProfileTooLarge'end
   measured=size;if size then attemptedMax=math.max(attemptedMax or 0,size)end;return out
  end
  local out,cause=candidate(p,true)
  if not out and old and cause=='ProfileTooLarge' then
   -- Existing near-cap profiles may admit without growing optional income
   -- progress. A subsequent owner edit can reduce space; the original
   -- LastIncomeAt and all accrued rights stay exact. Do not compact
   -- unverified history or skip validation of a genuinely too-large base.
   local restored,base=pcall(P.Reconcile,old.Data,uid,now,self.ConstructionDomain)
   if restored and base then out,cause=candidate(base,false)end
  end
  if not out then rejection=cause;return nil end
  return out
	end)
	e.Busy=false
	if ok and owns(result,uid,token,self:_now()) then transportResult(e,'WriteRetry',true,self:_now());self:_accountWrite(e,reservation,measured,true);e.Data=P.Copy(result.Data); e.Ready=true; e.LeaseUntil=result.SessionLock.ExpiresAt;e.Bytes=measured or e.Bytes;e.AcquirePending=nil;self.AcquireFailures[uid]=nil;return true,P.Copy(e.Data),result.AcquireEarned or 0,result.AcquireFirstVisit==true,result.AcquireDay1Return==true end
	if ok and rejection then
  transportResult(e,'WriteRetry',true,self:_now())
  self:_refundWrite(e,reservation)
  return acquireBackoff(self,uid,e,self:_now(),rejection)
 end
	-- Keep same lease token for ambiguous commit; never grant plot/profile.
 e.AcquirePending=true
 transportResult(e,'WriteRetry',false,self:_now(),possibleCommit);self:_accountWrite(e,reservation,if possibleCommit then attemptedMax else nil,false)
 return false,'LoadPending'
end
function S:Transact(uid,key,fingerprint,mutation,writeClass,includeProfile)
	local e=self.Entries[uid]
	if not e or not e.Data then return false,'ProfileUnavailable' end
	if e.Busy then return false,'ProfileBusy' end
	if not e.Ready or e.LeaseUntil<=self:_now() then local renewed,why=self:RenewOwnLease(uid);if not renewed then return false,why end end
	if e.PendingKey and (e.PendingKey~=key or e.PendingFingerprint~=fingerprint) then return false,'SavePending' end
	if not P.Id(key) or type(fingerprint)~='string' or #fingerprint>1200 then return false,'InvalidTransaction' end
 if not transportReady(e,'WriteRetry',self:_now())then return false,'SavePending'end
 local allowed,reservation=self:_allowWrite(e,false,writeClass=='Settlement');if not allowed then return false,'SavePending'end
 e.Busy=true; e.PendingKey=key; e.PendingFingerprint=fingerprint;e.PendingClass=writeClass
	local rejection=nil; local token=e.Token;local measured=nil;local attemptedMax=nil;local invalidStored=false
	local ok,result,possibleCommit=safeCall(self.Backend,self:_key(uid),function(old)
  local now=self:_now();rejection=nil;invalidStored=false
		if old~=nil and not validEnvelope(old)then rejection='MalformedEnvelope';invalidStored=true;return nil end
  if not owns(old,uid,token,now) then rejection='LeaseLost'; return nil end
		local p,reason=storedProfile(self,e,old,uid,now); if not p then rejection=reason;invalidStored=true;return nil end
		local prior=p.Receipts[key]
		if prior then
			if prior.Fingerprint~=fingerprint then rejection='TransactionConflict'; return nil end
			local out=envelope(p,token,self.JobId,now);local fits,size=self:_measured(out);if not fits then rejection='ProfileTooLarge';return nil end;measured=size;if size then attemptedMax=math.max(attemptedMax or 0,size)end;return out
		end
		local worked,accepted,receipt=pcall(mutation,p,now)
		if not worked then rejection='MutationFailed'; return nil end
		if not accepted then rejection=receipt or 'Rejected'; return nil end
		if type(receipt)~='table' then rejection='InvalidReceipt'; return nil end
		p.Revision+=1; receipt.Revision=p.Revision
		P.Remember(p,key,fingerprint,receipt)
		local valid,why=validCandidate(self,p,uid); if not valid then rejection=why; return nil end
  local out=envelope(p,token,self.JobId,now);local fits,size=self:_measured(out);if not fits then rejection='ProfileTooLarge';return nil end;measured=size;if size then attemptedMax=math.max(attemptedMax or 0,size)end;return out
	end)
	e.Busy=false
	if ok and owns(result,uid,token,self:_now()) then
		local saved=result.Data.Receipts[key]
		if saved and saved.Fingerprint==fingerprint then
   transportResult(e,'WriteRetry',true,self:_now());self:_accountWrite(e,reservation,measured,true)
			e.Data=P.Copy(result.Data); e.LeaseUntil=result.SessionLock.ExpiresAt;e.Bytes=measured or e.Bytes; e.PendingKey=nil; e.PendingFingerprint=nil
			-- Existing direct callers still receive the full detached third result.
			-- Services needing only the receipt opt out of the redundant copy.
			return true,P.Copy(saved.Result),if includeProfile==false then nil else P.Copy(e.Data)
		end
	end
	if ok and rejection then
  transportResult(e,'WriteRetry',true,self:_now())
		-- A cancelled transform writes no bytes. Keep the reservation for
		-- ambiguous backend results until we know what was committed.
		self:_refundWrite(e,reservation)
		e.PendingKey=nil; e.PendingFingerprint=nil; if invalidStored then fenceInvalid(e,rejection,true)end
  if rejection=='LeaseLost' then e.Ready=false end; return false,rejection
	end
 transportResult(e,'WriteRetry',false,self:_now(),possibleCommit);self:_accountWrite(e,reservation,if possibleCommit then attemptedMax else nil,false)
	return false,'SavePending'
end
function S:ResolvePending(uid)
 local e=self.Entries[uid];if not e or not e.Data then return false,'ProfileUnavailable'end
 if e.Busy then return false,'ProfileBusy'end
 if not e.Ready or e.LeaseUntil<=self:_now()then return self:RenewOwnLease(uid)end
 if not e.PendingKey then return true,{Pending=false}end
 local token,key,fp=e.Token,e.PendingKey,e.PendingFingerprint
 local now=self:_now(); if e.LeaseUntil<=now then return false,'LeaseExpired' end
 if not transportReady(e,'WriteRetry',now)then return false,'SavePending'end
 local allowed,reservation=self:_allowWrite(e,e.LeaseUntil-now<=40);if not allowed then return false,'SavePending'end
 e.Busy=true; local rejection=nil;local measured=nil;local attemptedMax=nil;local invalidStored=false
 local ok,result,possibleCommit=safeCall(self.Backend,self:_key(uid),function(old)
  local at=self:_now();rejection=nil;invalidStored=false;if old~=nil and not validEnvelope(old)then rejection='MalformedEnvelope';invalidStored=true;return nil end
  if not owns(old,uid,token,at) then rejection='LeaseLost';return nil end
  local p,why=storedProfile(self,e,old,uid,at);if not p then rejection=why;invalidStored=true;return nil end
  local r=p.Receipts[key]; if r and r.Fingerprint~=fp then rejection='TransactionConflict'; return nil end
  local out=envelope(p,token,self.JobId,at);local fits,size=self:_measured(out);if not fits then rejection='ProfileTooLarge';return nil end;measured=size;if size then attemptedMax=math.max(attemptedMax or 0,size)end;return out
 end)
 e.Busy=false
 if ok and owns(result,uid,token,self:_now()) then
  transportResult(e,'WriteRetry',true,self:_now());self:_accountWrite(e,reservation,measured,true)
  e.Data=P.Copy(result.Data);e.LeaseUntil=result.SessionLock.ExpiresAt;e.Bytes=measured or e.Bytes
  local r=e.Data.Receipts[key];e.PendingKey=nil;e.PendingFingerprint=nil
  return true,{Pending=false,Committed=r~=nil,Receipt=if r then P.Copy(r.Result) else nil}
 end
 if ok and rejection then
  transportResult(e,'WriteRetry',true,self:_now())
  self:_refundWrite(e,reservation)
  fenceInvalid(e,rejection,invalidStored)
  if rejection=='LeaseLost' or rejection=='TransactionConflict'then e.Ready=false;e.RecoveryDenied=true;e.RecoveryDeniedReason=rejection end
 else transportResult(e,'WriteRetry',false,self:_now(),possibleCommit);self:_accountWrite(e,reservation,if possibleCommit then attemptedMax else nil,false)end
 return false,rejection or 'SavePending'
end
-- Resolve only the exact ambiguous owner request before doing a fresh
-- external benefit lookup. If it already committed, its durable receipt
-- must be returned even during an entitlement outage or after walking away.
function S:ResolveMatchingPending(uid,key,fingerprint)
 local e=self.Entries[uid];if not e or not e.Data then return false,'ProfileUnavailable'end
 if e.Busy then return false,'ProfileBusy'end
 if not e.PendingKey then return true end
 if e.PendingKey~=key then return false,'SavePending'end
 if e.PendingFingerprint~=fingerprint then return false,'SavePending'end
 return self:ResolvePending(uid)
end
-- Exact, detached authoritative receipt only; never expose mutable cache
-- or regard a missing receipt after a lease outage as a successful mutation.
function S:ReadReceipt(uid,key)
 local e=self.Entries[uid];if not self:HasActiveLease(uid)or not e or type(key)~="string"then return nil end
 local r=e.Data.Receipts[key];return if type(r)=="table"then P.Copy(r)else nil
end
function S:IsFinalizedExpedition(uid,expeditionId)
 local e=self.Entries[uid];return self:HasActiveLease(uid)and e~=nil and P.IsFinalized(e.Data,expeditionId)or false
end
function S:HasPendingTransaction(uid,key,fp)
 local e=self.Entries[uid];return e~=nil and e.PendingKey==key and e.PendingFingerprint==fp
end
-- Only a confirmed same-token renewal denial is terminal; a transient
-- expiry or failed backend call is never permission to discard a lease.
function S:TerminalLeaseLoss(uid)
 local e=self.Entries[uid]
 return e~=nil and e.RecoveryDenied==true,e and e.RecoveryDeniedReason
end
function S:DetachLostLease(uid)
 local e=self.Entries[uid]
 if not e or not e.RecoveryDenied then return false,"LeaseNotTerminal"end
 if e.Busy then return false,"ProfileBusy"end
 -- No backend call and no stale profile write, even if another token now
 -- owns this account. The caller separately retires verified local proof.
 self.Entries[uid]=nil
 return true
end
function S:Checkpoint(uid)
	local e=self.Entries[uid];if not e or not e.Data then return false,'ProfileUnavailable'end
	if e.Busy then return false,'ProfileBusy'end
	if not e.Ready or e.LeaseUntil<=self:_now()then local renewed,why=self:RenewOwnLease(uid);if not renewed then return false,why end end
	if e.PendingKey then local resolved,reason=self:ResolvePending(uid);if not resolved then return false,reason end end
	local now=self:_now(); if e.LeaseUntil<=now then return false,'LeaseExpired' end
 if not transportReady(e,'WriteRetry',now)then return false,'SavePending'end
 local allowed,reservation=self:_allowWrite(e,e.LeaseUntil-now<=40);if not allowed then return false,'BudgetLow'end
 e.Busy=true; local token=e.Token; local rejection=nil;local measured=nil;local attemptedMax=nil;local invalidStored=false
	local ok,result,possibleCommit=safeCall(self.Backend,self:_key(uid),function(old)
  local now=self:_now();rejection=nil;invalidStored=false;if old~=nil and not validEnvelope(old)then rejection='MalformedEnvelope';invalidStored=true;return nil end
  if not owns(old,uid,token,now) then rejection='LeaseLost'; return nil end
		local p,reason=storedProfile(self,e,old,uid,now); if not p then rejection=reason;invalidStored=true;return nil end
		local accrued=pcall(R.Accrue,p,now);if not accrued then rejection='InvariantFailed';return nil end;p.Revision+=1;local valid,why=validCandidate(self,p,uid);if not valid then rejection=why;return nil end
  local out=envelope(p,token,self.JobId,now);local fits,size=self:_measured(out);if not fits then rejection='ProfileTooLarge';return nil end;measured=size;if size then attemptedMax=math.max(attemptedMax or 0,size)end;return out
	end)
	e.Busy=false
	if ok and owns(result,uid,token,self:_now()) then transportResult(e,'WriteRetry',true,self:_now());self:_accountWrite(e,reservation,measured,true);e.Data=P.Copy(result.Data); e.LeaseUntil=result.SessionLock.ExpiresAt;e.Bytes=measured or e.Bytes;return true,P.Copy(e.Data) end
	if ok and rejection then transportResult(e,'WriteRetry',true,self:_now());self:_refundWrite(e,reservation);if invalidStored then fenceInvalid(e,rejection,true)end;if rejection=='LeaseLost' then e.Ready=false end
 else transportResult(e,'WriteRetry',false,self:_now(),possibleCommit);self:_accountWrite(e,reservation,if possibleCommit then attemptedMax else nil,false)end
	return false,rejection or 'SavePending'
end
function S:Release(uid)
	local e=self.Entries[uid]; if not e then return true end
	if e.Busy then return false,'ProfileBusy' end
 if e.RecoveryDenied then return self:DetachLostLease(uid) end
 if not transportReady(e,'ReleaseRetry',self:_now())then return false,'ReleasePending'end
 local token=e.Token; e.Busy=true
	-- Resolve durable state from storage itself, not a stale local copy. If a
	-- prior transaction response was ambiguous, whichever result actually
	-- committed remains authoritative and is preserved on release/rejoin.
	local rejection=nil;local invalidStored=false
	local ok,result,possibleCommit=safeCall(self.Backend,self:_key(uid),function(old)
  local now=self:_now();rejection=nil;invalidStored=false
  if old~=nil and not validEnvelope(old)then rejection='MalformedEnvelope';return nil end
  if old==nil and e.Data then rejection='MalformedEnvelope';return nil end
  if not old or not old.SessionLock or old.SessionLock.Token~=token then rejection='AlreadyReleased';return nil end
		local p,why=storedProfile(self,e,old,uid,now); if not p then rejection=why;invalidStored=true;return nil end
  -- Release may relinquish a valid confirmed profile without advancing
  -- accrual if that optional checkpoint is invalid/too large. The original
  -- income timestamp, all rights, receipts and balances survive exactly;
  -- no speculative cached profile, truncation, or lost-ACK rollback.
  local accrued=pcall(R.Accrue,p,now);p.Revision+=1
  local valid=accrued and validCandidate(self,p,uid)
  local out={Data=p}
  if valid and self:_measured(out) then return out end
  -- Re-read only on the exceptional failed optional checkpoint. Do not
  -- add another full profile copy to every successful normal release.
  local unchanged,cause=storedProfile(self,e,old,uid,now)
  if not unchanged then rejection=cause;invalidStored=true;return nil end
  out={Data=unchanged}
  if not self:_measured(out)then rejection='ProfileTooLarge';return nil end
  return out
	end)
	e.Busy=false
	if ok and (rejection=='AlreadyReleased' or (validEnvelope(result) and result.SessionLock==nil and result.Data.OwnerUserId==uid)) then self.Entries[uid]=nil; return true end
	if ok and rejection then transportResult(e,'ReleaseRetry',true,self:_now());fenceInvalid(e,rejection,invalidStored)
 else transportResult(e,'ReleaseRetry',false,self:_now(),possibleCommit)end
	return false,rejection or 'ReleasePending'
end
return S
