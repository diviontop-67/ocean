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
 return pcall(function()return backend:UpdateAsync(key,function(old,keyInfo)
  local value=fn(old)
  if value==nil then return nil end
  -- Preserve existing DataStore key user association and metadata. New
  -- legitimate profile keys are associated with their owning UserId.
  if keyInfo then return value,keyInfo:GetUserIds(),keyInfo:GetMetadata()end
  local uid=tonumber(string.match(key,'^User_(%d+)$'));return value,if uid then {uid}else nil
 end)end)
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
 local p,why=P.Reconcile(old.Data,uid,now,store.ConstructionDomain)
 if p and e.Data and p.Revision<e.Data.Revision then return nil,'RevisionRegression'end
 return p,why
end
local function fenceInvalid(e,reason)
 if reason=='RevisionRegression' or reason=='MalformedEnvelope' or reason=='SchemaOrOwnerMismatch'then
  e.Ready=false;e.RecoveryDenied=true;e.RecoveryDeniedReason=reason
  return true
 end
 return false
end
local function owns(envelope,uid,token,now)
	return type(envelope)=='table' and type(envelope.Data)=='table' and envelope.Data.OwnerUserId==uid and validLock(envelope.SessionLock) and envelope.SessionLock.Token==token and envelope.SessionLock.ExpiresAt>now
end
local function envelope(p,token,job,now) return {Data=p,SessionLock={Token=token,JobId=job,ExpiresAt=now+S.LeaseSeconds}} end
function S.new(opts)
	assert(type(opts)=='table' and opts.Backend and type(opts.Clock)=='function' and type(opts.Token)=='function' and type(opts.LegacyReader)=='function','Injected new namespace, server clock, unique token and read-only migration are mandatory')
	assert(opts.StoreName==S.StoreName,'Unsafe store namespace')
	return setmetatable({Backend=opts.Backend,Clock=opts.Clock,Token=opts.Token,JobId=opts.JobId or 'test',LegacyReader=opts.LegacyReader,GetOptions=opts.GetOptions,CanWrite=opts.CanWrite,MeasureSize=opts.MeasureSize,ConstructionDomain=opts.ConstructionDomain,Entries={}},S)
end
function S:_now() local n=self.Clock(); assert(P.Int(n,0,1e12),'Invalid server clock'); return n end
function S:_budgetAvailable() if type(self.CanWrite)~='function'then return true end;local ok,allowed=pcall(self.CanWrite);return ok and allowed==true end
function S:_allowWrite(e,urgent,settlement)
 if not urgent and not self:_budgetAvailable()then return false end
 if type(self.MeasureSize)=='function' then
  local now=self:_now();if not e.WindowAt or now-e.WindowAt>=60 then e.WindowAt=now;e.WindowBytes=0 end
  local estimated=e.Bytes or 4096
  -- Leave room for one dock or crash settlement. Keep a normal write
  -- possible even when the profile itself exceeds half the budget.
  local limit=S.MaxNonUrgentBytesPerMinute
  -- Reserve only if two ordinary writes (admission + edit) and the
  -- settlement fit. Never starve the first edit on a large profile.
  if not urgent and not settlement and 3*estimated<=limit then limit-=estimated end
  if not urgent and (e.WindowBytes or 0)+estimated>limit then return false end
  e.WindowBytes=(e.WindowBytes or 0)+estimated
 end
 return true
end
function S:_measured(value)
 if type(self.MeasureSize)~='function'then return true,nil end
 local ok,n=pcall(self.MeasureSize,value);if not ok or not P.Int(n,1,S.MaxProfileBytes)then return false,nil end;return true,n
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
 local now=self:_now();if now<(e.NextRecoveryAt or 0)then return false,'SavePending'end
 e.NextRecoveryAt=now+3
 if not self:_allowWrite(e,false)then return false,'SavePending'end
 local token=e.Token;local key,fp=e.PendingKey,e.PendingFingerprint
 e.Busy=true;local rejection=nil;local measured=nil
 local ok,result=safeCall(self.Backend,self:_key(uid),function(old)
  local at=self:_now();rejection=nil
  if old~=nil and not validEnvelope(old)then rejection='MalformedEnvelope';return nil end
  if old==nil or old.Data.OwnerUserId~=uid or not old.SessionLock or old.SessionLock.Token~=token then rejection='LeaseLost';return nil end
  local p,why=storedProfile(self,e,old,uid,at);if not p then rejection=why;return nil end
  local r=key and p.Receipts[key];if r and r.Fingerprint~=fp then rejection='TransactionConflict';return nil end
  -- Pure lease-only renewal; do not mint another visit or change income,
  -- receipts or revision. The next actual checkpoint handles accrual.
  local out=envelope(p,token,self.JobId,at);local fits,size=self:_measured(out);if not fits then rejection='ProfileTooLarge';return nil end;measured=size;return out
 end)
 e.Busy=false
 if ok and owns(result,uid,token,self:_now())then
  local receipt=key and result.Data.Receipts[key]
  e.Data=P.Copy(result.Data);e.Ready=true;e.LeaseUntil=result.SessionLock.ExpiresAt;e.Bytes=measured or e.Bytes;e.PendingKey=nil;e.PendingFingerprint=nil;e.NextRecoveryAt=nil
  return true,{Recovered=true,Pending=false,Committed=receipt~=nil,Receipt=if receipt then P.Copy(receipt.Result)else nil}
 end
 if ok and rejection then
  if fenceInvalid(e,rejection) or rejection=='LeaseLost' or rejection=='TransactionConflict'then e.Ready=false;e.RecoveryDenied=true;e.RecoveryDeniedReason=rejection;return false,'LeaseLost'end
  return false,rejection
 end
 return false,'SavePending'
end
function S:Acquire(uid)
	if not P.Int(uid,1,9007199254740991) then return false,'InvalidUser' end
	local current=self.Entries[uid];if current and current.Data then
  if current.Ready and current.LeaseUntil>self:_now()then return true,P.Copy(current.Data),0 end
  local renewed,why=self:RenewOwnLease(uid);if not renewed then return false,why end;return true,P.Copy(current.Data),0
 end
	if current and current.Busy then return false,'ProfileBusy' end
	local token=if current then current.Token else self.Token()
	if not P.Id(token) then return false,'InvalidLeaseToken' end
	local e=current or {Token=token,Ready=false}; self.Entries[uid]=e; e.Busy=true
	-- Initial migration preflight outside the yielding-forbidden UpdateAsync transform.
 if not self:_budgetAvailable()then e.Busy=false;return false,'LoadPending' end
 local readOK, preflight=pcall(function() return self.Backend:GetAsync(self:_key(uid),self.GetOptions) end)
 if not readOK then e.Busy=false; return false,'LoadPending' end
 local migration=nil
 if preflight==nil then
  local called, migrated, value=pcall(self.LegacyReader,uid)
  if not called or not migrated or type(value)~='table' or value.Status~='Complete' or value.Version~=1 then e.Busy=false; self.Entries[uid]=nil; return false,if called and type(value)=='string' then value else 'LegacyReadUnavailable' end
  migration=value
 end
 local rejection=nil
 if not self:_allowWrite(e,false) then e.Busy=false;return false,'LoadPending' end
 local measured=nil
 local ok,result=safeCall(self.Backend,self:_key(uid),function(old)
  local now=self:_now();rejection=nil
		if old~=nil and not validEnvelope(old) then rejection='MalformedEnvelope'; return nil end
		local lock=old and old.SessionLock
		if lock and lock.ExpiresAt>now and lock.Token~=token then rejection='ProfileLocked'; return nil end
		local p,reason=P.Reconcile(old and old.Data,uid,now,self.ConstructionDomain); if not p then rejection=reason; return nil end
        if old==nil then if not migration then rejection='MigrationReadRequired'; return nil end; p.Migration=P.Copy(migration);p.Preferences=C.NewPreferences(migration.CompatibleSettings) end
        if type(p.Migration)~='table' or p.Migration.Status~='Complete' or p.Migration.Version~=1 then rejection='MigrationRequired'; return nil end
		-- Persist cap-limited accrual before announcing new owner. If prior
		-- Acquire wrote but its response was lost, same token is idempotent.
		local earned=R.Accrue(p,now)
  local sameToken=old and type(lock)=='table' and lock.Token==token
  local firstVisit=false;local day1Return=false
  if sameToken then
   if P.Int(old.AcquireEarned,0,1e12)then earned=old.AcquireEarned end
   firstVisit=old.AcquireFirstVisit==true;day1Return=old.AcquireDay1Return==true
  else
   local day=P.Day(now);local stats=p.Analytics
   firstVisit=stats.Visits==0 and not stats.HistoricalUnknown
   if not stats.HistoricalUnknown and not stats.Day1Returned and day==stats.FirstPlayDay+1 and stats.Visits>=1 then stats.Day1Returned=true;day1Return=true end
   stats.Visits+=1;stats.LastVisitDay=math.max(stats.LastVisitDay,day)
  end
  local out=envelope(p,token,self.JobId,now);out.AcquireEarned=earned;out.AcquireFirstVisit=firstVisit;out.AcquireDay1Return=day1Return;local fits,size=self:_measured(out);if not fits then rejection='ProfileTooLarge';return nil end;measured=size;return out
	end)
	e.Busy=false
	if ok and owns(result,uid,token,self:_now()) then e.Data=P.Copy(result.Data); e.Ready=true; e.LeaseUntil=result.SessionLock.ExpiresAt;e.Bytes=measured or e.Bytes; if measured then e.WindowBytes=math.max(e.WindowBytes or 0,measured)end;return true,P.Copy(e.Data),result.AcquireEarned or 0,result.AcquireFirstVisit==true,result.AcquireDay1Return==true end
	if ok and rejection then self.Entries[uid]=nil; return false,rejection end
	-- Keep same lease token for ambiguous commit; never grant plot/profile.
	return false,'LoadPending'
end
function S:Transact(uid,key,fingerprint,mutation,writeClass,includeProfile)
	local e=self.Entries[uid]
	if not e or not e.Data then return false,'ProfileUnavailable' end
	if e.Busy then return false,'ProfileBusy' end
	if not e.Ready or e.LeaseUntil<=self:_now() then local renewed,why=self:RenewOwnLease(uid);if not renewed then return false,why end end
	if e.PendingKey and (e.PendingKey~=key or e.PendingFingerprint~=fingerprint) then return false,'SavePending' end
	if not P.Id(key) or type(fingerprint)~='string' or #fingerprint>1200 then return false,'InvalidTransaction' end
 local estimated=e.Bytes or 4096
 if not self:_allowWrite(e,false,writeClass=='Settlement')then return false,'SavePending' end
 e.Busy=true; e.PendingKey=key; e.PendingFingerprint=fingerprint;e.PendingClass=writeClass
	local rejection=nil; local token=e.Token;local measured=nil
	local ok,result=safeCall(self.Backend,self:_key(uid),function(old)
  local now=self:_now();rejection=nil
		if not owns(old,uid,token,now) then rejection='LeaseLost'; return nil end
		local p,reason=storedProfile(self,e,old,uid,now); if not p then rejection=reason; return nil end
		local prior=p.Receipts[key]
		if prior then
			if prior.Fingerprint~=fingerprint then rejection='TransactionConflict'; return nil end
			local out=envelope(p,token,self.JobId,now);local fits,size=self:_measured(out);if not fits then rejection='ProfileTooLarge';return nil end;measured=size;return out
		end
		local worked,accepted,receipt=pcall(mutation,p,now)
		if not worked then rejection='MutationFailed'; return nil end
		if not accepted then rejection=receipt or 'Rejected'; return nil end
		if type(receipt)~='table' then rejection='InvalidReceipt'; return nil end
		p.Revision+=1; receipt.Revision=p.Revision
		P.Remember(p,key,fingerprint,receipt)
		local valid,why=P.Validate(p,uid,self.ConstructionDomain); if not valid then rejection=why or 'InvariantFailed'; return nil end
  local out=envelope(p,token,self.JobId,now);local fits,size=self:_measured(out);if not fits then rejection='ProfileTooLarge';return nil end;measured=size;return out
	end)
	e.Busy=false
	if ok and owns(result,uid,token,self:_now()) then
		local saved=result.Data.Receipts[key]
		if saved and saved.Fingerprint==fingerprint then
			e.Data=P.Copy(result.Data); e.LeaseUntil=result.SessionLock.ExpiresAt;e.Bytes=measured or e.Bytes; e.PendingKey=nil; e.PendingFingerprint=nil
			-- Existing direct callers still receive the full detached third result.
			-- Services needing only the receipt opt out of the redundant copy.
			return true,P.Copy(saved.Result),if includeProfile==false then nil else P.Copy(e.Data)
		end
	end
	if ok and rejection then
		-- A cancelled transform writes no bytes. Keep the reservation for
		-- ambiguous backend results until we know what was committed.
		if e.WindowBytes then e.WindowBytes=math.max(0,e.WindowBytes-estimated)end
		e.PendingKey=nil; e.PendingFingerprint=nil; fenceInvalid(e,rejection); if rejection=='LeaseLost' then e.Ready=false end; return false,rejection
	end
	return false,'SavePending'
end
function S:ResolvePending(uid)
 local e=self.Entries[uid];if not e or not e.Data then return false,'ProfileUnavailable'end
 if e.Busy then return false,'ProfileBusy'end
 if not e.Ready or e.LeaseUntil<=self:_now()then return self:RenewOwnLease(uid)end
 if not e.PendingKey then return true,{Pending=false}end
 local token,key,fp=e.Token,e.PendingKey,e.PendingFingerprint
 local now=self:_now(); if e.LeaseUntil<=now then return false,'LeaseExpired' end
 if not self:_allowWrite(e,e.LeaseUntil-now<=40)then return false,'SavePending' end
 e.Busy=true; local rejection=nil;local measured=nil
 local ok,result=safeCall(self.Backend,self:_key(uid),function(old)
  local at=self:_now(); if not owns(old,uid,token,at) then rejection='LeaseLost';return nil end
  local p,why=storedProfile(self,e,old,uid,at); if not p then rejection=why; return nil end
  local r=p.Receipts[key]; if r and r.Fingerprint~=fp then rejection='TransactionConflict'; return nil end
  local out=envelope(p,token,self.JobId,at);local fits,size=self:_measured(out);if not fits then rejection='ProfileTooLarge';return nil end;measured=size;return out
 end)
 e.Busy=false
 if ok and owns(result,uid,token,self:_now()) then
  e.Data=P.Copy(result.Data);e.LeaseUntil=result.SessionLock.ExpiresAt;e.Bytes=measured or e.Bytes
  local r=e.Data.Receipts[key];e.PendingKey=nil;e.PendingFingerprint=nil
  return true,{Pending=false,Committed=r~=nil,Receipt=if r then P.Copy(r.Result) else nil}
 end
 if ok then fenceInvalid(e,rejection);if rejection=='LeaseLost' then e.Ready=false end end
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
 if not self:_allowWrite(e,e.LeaseUntil-now<=40)then return false,'BudgetLow' end
 e.Busy=true; local token=e.Token; local rejection=nil;local measured=nil
	local ok,result=safeCall(self.Backend,self:_key(uid),function(old)
  local now=self:_now();if not owns(old,uid,token,now) then rejection='LeaseLost'; return nil end
		local p,reason=storedProfile(self,e,old,uid,now); if not p then rejection=reason; return nil end
		R.Accrue(p,now);p.Revision+=1;local out=envelope(p,token,self.JobId,now);local fits,size=self:_measured(out);if not fits then rejection='ProfileTooLarge';return nil end;measured=size;return out
	end)
	e.Busy=false
	if ok and owns(result,uid,token,self:_now()) then e.Data=P.Copy(result.Data); e.LeaseUntil=result.SessionLock.ExpiresAt;e.Bytes=measured or e.Bytes;return true,P.Copy(e.Data) end
	if ok then fenceInvalid(e,rejection);if rejection=='LeaseLost' then e.Ready=false end end
	return false,rejection or 'SavePending'
end
function S:Release(uid)
	local e=self.Entries[uid]; if not e then return true end
	if e.Busy then return false,'ProfileBusy' end
 if e.RecoveryDenied then return self:DetachLostLease(uid) end
 local token=e.Token; e.Busy=true
	-- Resolve durable state from storage itself, not a stale local copy. If a
	-- prior transaction response was ambiguous, whichever result actually
	-- committed remains authoritative and is preserved on release/rejoin.
	local rejection=nil
	local ok,result=safeCall(self.Backend,self:_key(uid),function(old)
  local now=self:_now();rejection=nil
  if old~=nil and not validEnvelope(old)then rejection='MalformedEnvelope';return nil end
  if old==nil and e.Data then rejection='MalformedEnvelope';return nil end
  if not old or not old.SessionLock or old.SessionLock.Token~=token then rejection='AlreadyReleased';return nil end
		local p,why=storedProfile(self,e,old,uid,now); if not p then rejection=why; return nil end
		R.Accrue(p,now); p.Revision+=1; return {Data=p}
	end)
	e.Busy=false
	if ok and (rejection=='AlreadyReleased' or (validEnvelope(result) and result.SessionLock==nil and result.Data.OwnerUserId==uid)) then self.Entries[uid]=nil; return true end
	if ok then fenceInvalid(e,rejection) end
	return false,rejection or 'ReleasePending'
end
return S
