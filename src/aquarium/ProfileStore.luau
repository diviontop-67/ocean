--!nonstrict
-- Reuses the old PlayerDataService per-user leased UpdateAsync pattern, but
-- with a separate schema/store and commit-before-publish for aquarium assets.
local P=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('AquariumProfile')) else require('./AquariumProfile')
local R=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('AquariumRules')) else require('./AquariumRules')
local S={}; S.__index=S
S.StoreName=P.StoreName
S.LeaseSeconds=120
local function safeCall(backend,key,fn) return pcall(function() return backend:UpdateAsync(key,fn) end) end
local function owns(envelope,uid,token,now)
	return type(envelope)=='table' and type(envelope.Data)=='table' and envelope.Data.OwnerUserId==uid and type(envelope.SessionLock)=='table' and envelope.SessionLock.Token==token and type(envelope.SessionLock.ExpiresAt)=='number' and envelope.SessionLock.ExpiresAt>now
end
local function envelope(p,token,job,now) return {Data=p,SessionLock={Token=token,JobId=job,ExpiresAt=now+S.LeaseSeconds}} end
function S.new(opts)
	assert(type(opts)=='table' and opts.Backend and type(opts.Clock)=='function' and type(opts.Token)=='function' and type(opts.LegacyReader)=='function','Injected new namespace, server clock, unique token and read-only migration are mandatory')
	assert(opts.StoreName==S.StoreName,'Unsafe store namespace')
	return setmetatable({Backend=opts.Backend,Clock=opts.Clock,Token=opts.Token,JobId=opts.JobId or 'test',LegacyReader=opts.LegacyReader,Entries={}},S)
end
function S:_now() local n=self.Clock(); assert(P.Int(n,0,1e12),'Invalid server clock'); return n end
function S:_key(uid) return 'User_'..tostring(uid) end
function S:HasActiveLease(uid) local e=self.Entries[uid]; return e~=nil and e.Ready==true and e.LeaseUntil>self:_now() end
function S:Get(uid) local e=self.Entries[uid]; return if e and e.Ready and e.LeaseUntil>self:_now() then P.Copy(e.Data) else nil end
function S:View(uid) local e=self.Entries[uid]; return if e and e.Ready and e.LeaseUntil>self:_now() then R.View(e.Data,self:_now()) else nil end
function S:Acquire(uid)
	if not P.Int(uid,1,9007199254740991) then return false,'InvalidUser' end
	local current=self.Entries[uid]; if current and current.Ready then if current.LeaseUntil>self:_now() then return true,P.Copy(current.Data),0 else return false,'LeaseExpired' end end
	if current and current.Busy then return false,'ProfileBusy' end
	local token=if current then current.Token else self.Token()
	if not P.Id(token) then return false,'InvalidLeaseToken' end
	local e=current or {Token=token,Ready=false}; self.Entries[uid]=e; e.Busy=true
	-- Initial migration preflight outside the yielding-forbidden UpdateAsync transform.
 local readOK, preflight=pcall(function() return self.Backend:GetAsync(self:_key(uid)) end)
 if not readOK then e.Busy=false; return false,'LoadPending' end
 local migration=nil
 if preflight==nil then
  local called, migrated, value=pcall(self.LegacyReader,uid)
  if not called or not migrated or type(value)~='table' or value.Status~='Complete' or value.Version~=1 then e.Busy=false; self.Entries[uid]=nil; return false,if called and type(value)=='string' then value else 'LegacyReadUnavailable' end
  migration=value
 end
 local now=self:_now(); local rejection=nil
	local ok,result=safeCall(self.Backend,self:_key(uid),function(old)
		rejection=nil
		if old~=nil and (type(old)~='table' or type(old.Data)~='table') then rejection='MalformedEnvelope'; return nil end
		local lock=old and old.SessionLock
		if type(lock)=='table' and (lock.ExpiresAt or 0)>now and lock.Token~=token then rejection='ProfileLocked'; return nil end
		local p,reason=P.Reconcile(old and old.Data,uid,now); if not p then rejection=reason; return nil end
        if old==nil then if not migration then rejection='MigrationReadRequired'; return nil end; p.Migration=P.Copy(migration) end
        if type(p.Migration)~='table' or p.Migration.Status~='Complete' or p.Migration.Version~=1 then rejection='MigrationRequired'; return nil end
		-- Persist cap-limited accrual before announcing new owner. If prior
		-- Acquire wrote but its response was lost, same token is idempotent.
		local earned=R.Accrue(p,now)
		if old and type(lock)=='table' and lock.Token==token and P.Int(old.AcquireEarned,0,1e12) then earned=old.AcquireEarned end
		local out=envelope(p,token,self.JobId,now); out.AcquireEarned=earned; return out
	end)
	e.Busy=false
	if ok and owns(result,uid,token,now) then e.Data=P.Copy(result.Data); e.Ready=true; e.LeaseUntil=result.SessionLock.ExpiresAt; return true,P.Copy(e.Data),result.AcquireEarned or 0 end
	if ok and rejection then self.Entries[uid]=nil; return false,rejection end
	-- Keep same lease token for ambiguous commit; never grant plot/profile.
	return false,'LoadPending'
end
function S:Transact(uid,key,fingerprint,mutation)
	local e=self.Entries[uid]
	if not e or not e.Ready then return false,'ProfileUnavailable' end
	if e.Busy then return false,'ProfileBusy' end
	if e.LeaseUntil<=self:_now() then return false,'LeaseExpired' end
	if e.PendingKey and (e.PendingKey~=key or e.PendingFingerprint~=fingerprint) then return false,'SavePending' end
	if not P.Id(key) or type(fingerprint)~='string' or #fingerprint>1200 then return false,'InvalidTransaction' end
	e.Busy=true; e.PendingKey=key; e.PendingFingerprint=fingerprint
	local now=self:_now(); local rejection=nil; local token=e.Token
	local ok,result=safeCall(self.Backend,self:_key(uid),function(old)
		rejection=nil
		if not owns(old,uid,token,now) then rejection='LeaseLost'; return nil end
		local p,reason=P.Reconcile(old.Data,uid,now); if not p then rejection=reason; return nil end
		local prior=p.Receipts[key]
		if prior then
			if prior.Fingerprint~=fingerprint then rejection='TransactionConflict'; return nil end
			return envelope(p,token,self.JobId,now)
		end
		local worked,accepted,receipt=pcall(mutation,p,now)
		if not worked then rejection='MutationFailed'; return nil end
		if not accepted then rejection=receipt or 'Rejected'; return nil end
		if type(receipt)~='table' then rejection='InvalidReceipt'; return nil end
		p.Revision+=1; receipt.Revision=p.Revision
		P.Remember(p,key,fingerprint,receipt)
		local valid,why=P.Validate(p,uid); if not valid then rejection=why or 'InvariantFailed'; return nil end
		return envelope(p,token,self.JobId,now)
	end)
	e.Busy=false
	if ok and owns(result,uid,token,now) then
		local saved=result.Data.Receipts[key]
		if saved and saved.Fingerprint==fingerprint then
			e.Data=P.Copy(result.Data); e.LeaseUntil=result.SessionLock.ExpiresAt; e.PendingKey=nil; e.PendingFingerprint=nil
			return true,P.Copy(saved.Result),P.Copy(e.Data)
		end
	end
	if ok and rejection then e.PendingKey=nil; e.PendingFingerprint=nil; if rejection=='LeaseLost' then e.Ready=false end; return false,rejection end
	return false,'SavePending'
end
function S:ResolvePending(uid)
 local e=self.Entries[uid]; if not e or not e.Ready then return false,'ProfileUnavailable' end
 if e.Busy then return false,'ProfileBusy' end
 if not e.PendingKey then return true,{Pending=false} end
 local token,key,fp=e.Token,e.PendingKey,e.PendingFingerprint
 local now=self:_now(); if e.LeaseUntil<=now then return false,'LeaseExpired' end
 e.Busy=true; local rejection=nil
 local ok,result=safeCall(self.Backend,self:_key(uid),function(old)
  local at=self:_now(); if not owns(old,uid,token,at) then rejection='LeaseLost';return nil end
  local p,why=P.Reconcile(old.Data,uid,at); if not p then rejection=why; return nil end
  local r=p.Receipts[key]; if r and r.Fingerprint~=fp then rejection='TransactionConflict'; return nil end
  return envelope(p,token,self.JobId,at)
 end)
 e.Busy=false
 if ok and owns(result,uid,token,self:_now()) then
  e.Data=P.Copy(result.Data);e.LeaseUntil=result.SessionLock.ExpiresAt
  local r=e.Data.Receipts[key];e.PendingKey=nil;e.PendingFingerprint=nil
  return true,{Pending=false,Committed=r~=nil,Receipt=if r then P.Copy(r.Result) else nil}
 end
 if ok and rejection=='LeaseLost' then e.Ready=false end
 return false,rejection or 'SavePending'
end
function S:Checkpoint(uid)
	local e=self.Entries[uid]; if not e or not e.Ready then return false,'ProfileUnavailable' end
	if e.Busy then return false,'ProfileBusy' end
	if e.PendingKey then local resolved,reason=self:ResolvePending(uid); if not resolved then return false,reason end end
	local now=self:_now(); if e.LeaseUntil<=now then return false,'LeaseExpired' end
	e.Busy=true; local token=e.Token; local rejection=nil
	local ok,result=safeCall(self.Backend,self:_key(uid),function(old)
		if not owns(old,uid,token,now) then rejection='LeaseLost'; return nil end
		local p,reason=P.Reconcile(old.Data,uid,now); if not p then rejection=reason; return nil end
		R.Accrue(p,now); p.Revision+=1; return envelope(p,token,self.JobId,now)
	end)
	e.Busy=false
	if ok and owns(result,uid,token,now) then e.Data=P.Copy(result.Data); e.LeaseUntil=result.SessionLock.ExpiresAt; return true,P.Copy(e.Data) end
	if ok and rejection=='LeaseLost' then e.Ready=false end
	return false,rejection or 'SavePending'
end
function S:Release(uid)
	local e=self.Entries[uid]; if not e then return true end
	if e.Busy then return false,'ProfileBusy' end
	local now=self:_now(); local token=e.Token; e.Busy=true
	-- Resolve durable state from storage itself, not a stale local copy. If a
	-- prior transaction response was ambiguous, whichever result actually
	-- committed remains authoritative and is preserved on release/rejoin.
	local rejection=nil
	local ok,result=safeCall(self.Backend,self:_key(uid),function(old)
		if type(old)~='table' or type(old.SessionLock)~='table' or old.SessionLock.Token~=token then rejection='AlreadyReleased'; return nil end
		local p,why=P.Reconcile(old.Data,uid,now); if not p then rejection=why; return nil end
		R.Accrue(p,now); p.Revision+=1; return {Data=p}
	end)
	e.Busy=false
	if (ok and type(result)=='table' and not result.SessionLock and result.Data.OwnerUserId==uid) or (ok and rejection=='AlreadyReleased') then self.Entries[uid]=nil; return true end
	return false,rejection or 'ReleasePending'
end
return S
