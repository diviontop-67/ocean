--!nonstrict
-- Transport-agnostic authority. Client mutations must route only ApplyOwner
-- with authenticated Player.UserId. Capture/milestone methods are server-only.
local C=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('AquariumCatalog')) else require('./AquariumCatalog')
local P=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('AquariumProfile')) else require('./AquariumProfile')
local R=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('AquariumRules')) else require('./AquariumRules')
local Slots=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('PlotRegistry')) else require('./PlotRegistry')
local Gear=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('GearCatalog')) else require('./GearCatalog')
local Growth=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('LateAquariumGrowth')) else require('./LateAquariumGrowth')
local A={}; A.__index=A
local ownerActions={Exhibit=true,Store=true,Sell=true,Feature=true,FavouriteSpecimen=true,CollectIncome=true,BuyRoom=true,BuyTank=true,RemoveTank=true,BuyDecoration=true,RotateDecoration=true,RemoveDecoration=true,BuyTreat=true,UseTreat=true,RenameAquarium=true,BuyFrame=true,SelectFrame=true,LevelFrame=true,PromoteFrame=true,BuyModule=true,EquipModule=true,RemoveModule=true,BuyWeapon=true,EquipWeapon=true,RemoveWeapon=true,UpgradeWeapon=true,ClaimQuest=true,SkipTutorial=true,ClaimDailyReward=true,UpdatePreferences=true,RemapControl=true,ResetControls=true,ResolveCrash=true,BuyAccreditation=true}
local fleetActions={BuyFrame=true,SelectFrame=true,LevelFrame=true,PromoteFrame=true,BuyModule=true,EquipModule=true,RemoveModule=true,BuyWeapon=true,EquipWeapon=true,RemoveWeapon=true,UpgradeWeapon=true}
local moneyActions={Sell=true,CollectIncome=true}
local fields={Exhibit={SpecimenId=true,TankId=true},Store={SpecimenId=true},Sell={SpecimenId=true,Confirm=true},Feature={SpecimenId=true},FavouriteSpecimen={SpecimenId=true,Favourite=true},CollectIncome={},BuyRoom={RoomId=true,WaterType=true},BuyTank={TankId=true},RemoveTank={TankId=true},BuyDecoration={SocketId=true,DecorId=true,Rotation=true},RotateDecoration={SocketId=true,Rotation=true},RemoveDecoration={SocketId=true},BuyTreat={},UseTreat={SpecimenId=true},RenameAquarium={Name=true},BuyFrame={FrameId=true},SelectFrame={FrameId=true},LevelFrame={FrameId=true},PromoteFrame={FrameId=true},BuyModule={FrameId=true,ModuleId=true},EquipModule={FrameId=true,ModuleId=true},RemoveModule={FrameId=true,ModuleId=true},BuyWeapon={WeaponId=true},EquipWeapon={FrameId=true,Slot=true,ItemId=true},RemoveWeapon={FrameId=true,Slot=true},UpgradeWeapon={ItemId=true},ClaimQuest={Kind=true,QuestId=true,PeriodKey=true},SkipTutorial={},ClaimDailyReward={DayKey=true,TrackIndex=true},UpdatePreferences={Key=true,Value=true},RemapControl={Action=true,Key=true},ResetControls={},ResolveCrash={EscrowId=true,Choice=true},BuyAccreditation={ExpectedTier=true}}
local commandFields={Generation=true,Sequence=true,RequestId=true,Action=true,Payload=true}
fields.Sell.BaseOnly=true;fields.CollectIncome.BaseOnly=true

local function safeFlag(fn,...) local ok,v=pcall(fn,...); return ok and v==true end
local function nameDigest(s)
 local a,b=131,65599
 for i=1,#s do local c=string.byte(s,i); a=(a*257+c)%2147483647; b=(b*263+c)%2147483629 end
 return string.format('%d:%d:%d',#s,a,b)
end
local function fingerprint(action,d)
	local fields={action}; local keys={}
	if type(d)~='table' then return nil end
	for k,v in pairs(d) do
		if type(k)~='string' or #k>32 or (type(v)~='string' and type(v)~='number' and type(v)~='boolean') or #keys>=12 then return nil end
		if type(v)=='string' and (#v>100 or utf8.len(v)==nil) then return nil end
		if type(v)=='number' and (v~=v or math.abs(v)>1e12) then return nil end
		table.insert(keys,k)
	end
	table.sort(keys)
	for _,k in ipairs(keys) do local v=d[k]; local s=if action=='RenameAquarium' and k=='Name' and type(v)=='string' then nameDigest(v) else tostring(v); table.insert(fields,k..'='..type(v)..':'..#s..':'..s) end
	return table.concat(fields,'|')
end
local function failure(reason,seq,id,generation) return {Ok=false,Reason=if type(reason)=='table' then reason.Reason else reason,Result=if type(reason)=='table' then reason else nil,Sequence=seq,RequestId=id,Generation=generation} end
function A.new(opts)
	assert(opts and opts.Store and type(opts.Clock)=='function' and type(opts.AuthorizeOwner)=='function' and type(opts.IsDocked)=='function' and type(opts.CanCapture)=='function','Require real server admission/context validators')
	return setmetatable({Store=opts.Store,Clock=opts.Clock,Plots=Slots.new(opts.Capacity or C.MaxPlots),AuthorizeOwner=opts.AuthorizeOwner,IsDocked=opts.IsDocked,CanCapture=opts.CanCapture,FilterName=opts.FilterName,GetMoneyEntitlement=opts.GetMoneyEntitlement,GetMoneyStatus=opts.GetMoneyStatus,VerifyGearUse=opts.VerifyGearUse,VerifyExpedition=opts.VerifyExpedition,CanSettleRetrievedReceipt=opts.CanSettleRetrievedReceipt,CanSettleCrashReceipt=opts.CanSettleCrashReceipt,VerifyCrash=opts.VerifyCrash,CrashPending={},CrashIntent={},Admissions={},OfflineReturns={},Leaving={},Claims={},ClaimCount=0,ServerReceipts={},ServerReceiptCount=0,InFlight={}},A)
end
function A:GetAdmission(uid) return self.Plots:GetAdmission(uid) end
function A:Admit(uid)
	if self.Leaving[uid] then local ok=self.Store:Release(uid); if not ok then return false,'ReleasePending' end; self.Leaving[uid]=nil end
	local old=self:GetAdmission(uid);if old then
  if not self.Store:HasActiveLease(uid)then local renewed,reason=self.Store:RenewOwnLease(uid);if not renewed then return false,reason end end
  return true,old
 end
	local reserved=self.Admissions[uid]
	if not reserved then local ok,s=self.Plots:Reserve(uid); if not ok then return false,s end; reserved=s; self.Admissions[uid]=s end
	local ok,data,earned,firstVisit,day1Return=self.Store:Acquire(uid)
	if self.Admissions[uid]~=reserved then self.Store:Release(uid); return false,'StaleAdmission' end
	if not ok then
		if data~='LoadPending' and data~='ProfileBusy' then self.Admissions[uid]=nil; self.Plots:Release(uid,reserved.Generation) end
		return false,data
	end
	local activated,admission=self.Plots:Activate(uid,reserved.Generation)
	if not activated then self.Store:Release(uid); return false,admission end
	admission.OfflineEarned=earned or 0;admission.FirstVisit=firstVisit==true;admission.Day1Return=day1Return==true
	self.OfflineReturns[uid]={BaseCoinsEarned=admission.OfflineEarned,Generation=admission.Generation,PlotId=admission.PlotId}
	return true,admission
end
function A:Release(uid,generation)
 if self.CrashIntent[uid]or self.CrashPending[uid]then return false,'CrashSettlementPending'end
	local reserved=self.Admissions[uid]
	if not reserved or reserved.Generation~=generation then return false,'StalePlot' end
	self.Admissions[uid]=nil;self.OfflineReturns[uid]=nil; self.Plots:Release(uid,generation); self.Leaving[uid]=true
	if self.InFlight[uid] then return false,'ReleasePending' end
	local ok,reason=self.Store:Release(uid); if ok then self.Leaving[uid]=nil end; return ok,reason
end
function A:CancelAdmission(uid)
 local s=self.Admissions[uid]; if not s then return true end
 return self:Release(uid,s.Generation)
end
function A:RetryRelease(uid)
	if not self.Leaving[uid] then return true end
	if self.InFlight[uid] then return false,'ProfileBusy' end
	local ok,why=self.Store:Release(uid); if ok then self.Leaving[uid]=nil end; return ok,why
end
function A:_finish(uid)
	self.InFlight[uid]=nil
	if self.Leaving[uid] then self:RetryRelease(uid) end
end
function A:GetOwnerState(uid)
	local admission=self:GetAdmission(uid); if not admission then return nil end
	local v=self.Store:View(uid); if not v then return nil end; v.PlotId=admission.PlotId; v.Generation=admission.Generation
 local returned=self.OfflineReturns[uid];if returned and returned.Generation==admission.Generation and returned.PlotId==admission.PlotId then v.OfflineReturn=P.Copy(returned)end
 -- Previous verification is display-only. Never use this advisory status
 -- to authorize an award. Nil integration means commerce is disabled.
 local status=if type(self.GetMoneyEntitlement)=='function'then 'Unverified'else 'Disabled';local checkedAt=nil;local checking=false
 if type(self.GetMoneyEntitlement)=='function'and type(self.GetMoneyStatus)=='function'then
  local ok,b=pcall(self.GetMoneyStatus,uid,admission);local s=ok and type(b)=='table'and b.Status
  if s=='Owned'or s=='NotOwned'or s=='Disabled'or s=='Unavailable'or s=='Unverified'then status=s;checking=b.Checking==true;checkedAt=if P.Int(b.CheckedAt,0,1e12)then b.CheckedAt else nil;if checking and status~='Disabled'then status='Unverified'end end
 end
 local multiplier=if status=='Owned'then 2 elseif status=='NotOwned'or status=='Disabled'then 1 else nil
 v.MoneyBenefit={Status=status,Multiplier=multiplier,CheckedAt=checkedAt,Checking=checking}
 if multiplier then
  local room=math.max(0,Growth.MaxCoins-v.Coins);v.Aquarium.CollectPreviewCoins=math.min(v.Aquarium.UnclaimedCoins,math.floor(room/multiplier))*multiplier
  for _,specimen in pairs(v.Specimens)do if specimen.SaleCoins and specimen.Sellable and (specimen.Location=='Exhibited'or specimen.Location=='Stored')and specimen.SaleCoins*multiplier<=room then specimen.SalePreviewCoins=specimen.SaleCoins*multiplier end end
 end
 return v
end
function A:GetCaptureState(uid)
 local admission=self:GetAdmission(uid);if not admission then return nil end
 local v=self.Store:CaptureView(uid);if not v then return nil end
 v.PlotId=admission.PlotId;v.Generation=admission.Generation;return v
end
-- Server-only detached evidence for reusable lure recipes. Exact admitted
-- generation and live profile lease are required, even for the free recipe.
function A:GetBaitUnlocks(uid,generation)
 local admission=self:GetAdmission(uid)
 if not admission or admission.Generation~=generation then return nil end
 return self.Store:ReadBaitUnlocks(uid)
end
function A:GetPublicPlot(plotId)
	local slot=self.Plots:GetPlot(plotId); if not slot then return nil end
	local uid=slot.UserId
	local public={PlotId=plotId,Generation=slot.Generation,Revision=0,Occupied=slot.Ready==true}
	if not slot.Ready or not uid then return public end
	local p=self:GetOwnerState(uid); if not p then public.Loading=true; return public end
	public.OwnerUserId=uid; public.Name=p.Aquarium.Name; public.Rooms=P.Copy(p.Aquarium.Rooms); public.Tanks={}; public.Decorations=P.Copy(p.Aquarium.Decorations); public.VisitorsPerMin=p.Aquarium.VisitorsPerMin; public.VisibleVisitorTarget=p.Aquarium.VisibleVisitorTarget; public.Prestige=p.Aquarium.Prestige; public.Revision=p.Revision; public.Level=p.Aquarium.Level;public.Accreditation=p.Aquarium.Accreditation;public.AccreditationName=p.Aquarium.AccreditationView.Name;public.TrophyTitle=if p.Trophies.MiremawKeeper then C.MiremawTrophyTitle else nil
 local featured=p.Aquarium.FeaturedSpecimenId and p.Specimens[p.Aquarium.FeaturedSpecimenId]; if featured then public.Featured={SpeciesId=featured.SpeciesId,SizeClass=featured.SizeClass,Rarity=featured.Rarity,Name=C.Species[featured.SpeciesId].Name} end
	for id,t in pairs(p.Aquarium.Tanks) do
		local specimen=t.SpecimenId and p.Specimens[t.SpecimenId]; local row={RoomId=t.RoomId,WaterType=t.WaterType,SizeClass=t.SizeClass}
		if specimen then row.Specimen={SpeciesId=specimen.SpeciesId,SizeClass=specimen.SizeClass,Count=specimen.Count,Quality=specimen.Quality,Featured=p.Aquarium.FeaturedSpecimenId==specimen.Id,TreatActive=(p.Aquarium.TreatUntil[specimen.Id] or 0)>self.Clock(),TreatEndsAt=p.Aquarium.TreatUntil[specimen.Id]} end
		public.Tanks[id]=row
	end
	return public
end
function A:GetPublicPlotList() local rows={}; for _,slot in ipairs(self.Plots:List()) do table.insert(rows,self:GetPublicPlot(slot.PlotId)) end; return rows end
function A:ApplyOwner(uid,command)
	if type(command)~='table' then return failure('BadRequest') end
	local seq,id,action=command.Sequence,command.RequestId,command.Action
 local function fail(reason) return failure(reason,if P.Int(seq,1,1e12)then seq else nil,if P.Id(id) and #id<=64 then id else nil,if P.Int(command.Generation,0,1e12)then command.Generation else nil) end
 local n=0;for k in pairs(command)do n+=1;if n>5 or not commandFields[k]then return fail('BadRequest')end end
 if not P.Int(seq,1,1e12) or not P.Id(id) or #id>64 or type(action)~='string' or not ownerActions[action] or not P.Int(command.Generation,0,1e12) then return fail('BadRequest') end
	local admission=self:GetAdmission(uid)
	if not admission or command.Generation~=admission.Generation then return fail('StalePlot') end
	if self.InFlight[uid] then return fail('ProfileBusy') end
	local raw=if command.Payload==nil then {}else command.Payload;local fp=fingerprint(action,raw);if not fp then return fail('BadPayload')end
 for k in pairs(raw)do if not fields[action][k]then return fail('BadPayload')end end
 if moneyActions[action]and raw.BaseOnly~=nil and type(raw.BaseOnly)~='boolean'then return fail('BadPayload')end
	-- Client cannot assert owner, destination plot, namespace, or filtered text.
	if raw.OwnerUserId~=nil or raw.UserId~=nil or raw.PlotId~=nil or raw.FilteredName~=nil then return fail('BadPayload') end
	local data=self.Store:Get(uid); if not data then return fail('ProfileUnavailable') end
	local key='owner:'..seq; local composite=id..'|'..fp
	local prior=data.Receipts[key]
 -- For an ambiguous write, reconcile the exact request before lookup or
 -- proximity checks. A recorded payout is immutable; it is not an occasion
 -- to rerun entitlement verification or recompute the amount.
 if moneyActions[action]and not prior then
  self.InFlight[uid]=true;local resolved,why=self.Store:ResolveMatchingPending(uid,key,composite);self:_finish(uid)
  if not resolved then return fail(why)end
  if not self.Plots:Owns(uid,admission.PlotId,admission.Generation)then return fail('StalePlot')end
  data=self.Store:Get(uid);if not data then return fail('ProfileUnavailable')end;prior=data.Receipts[key]
 end
	if prior then
		if prior.Fingerprint~=composite then return fail('TransactionConflict') end
		return {Ok=true,Generation=admission.Generation,Sequence=seq,RequestId=id,Revision=prior.Revision,Result=P.Copy(prior.Result),State=self:GetOwnerState(uid),Replayed=true}
	end
	if self.CrashPending[uid]or self.CrashIntent[uid] then return fail('CrashSettlementPending')end
	if data.CrashRecovery and action~='ResolveCrash' then return fail('CrashRecoveryRequired')end
	if seq<data.NextSequence then return fail('StaleSequence') end
	if seq~=data.NextSequence then return fail('SequenceMismatch') end
	if not safeFlag(self.AuthorizeOwner,uid,action,raw,admission) then return fail('OwnerInteractionRequired') end
	if (fleetActions[action] or action=='ResolveCrash') and not safeFlag(self.IsDocked,uid,admission.Generation) then return fail('DockRequired') end
	self.InFlight[uid]=true
	local payload=P.Copy(raw)
 local authority=nil
 if moneyActions[action]then
  local status='Disabled'
  if type(self.GetMoneyEntitlement)=='function'then
   local checked,value=pcall(self.GetMoneyEntitlement,uid,admission)
   status=if checked and (value=='Owned'or value=='NotOwned'or value=='Disabled'or value=='Unavailable')then value else 'Unavailable'
  end
  -- The genuine platform check can yield. Recheck *all* mutation gates
  -- against present authority, not the before-yield snapshot.
  if not self.Plots:Owns(uid,admission.PlotId,admission.Generation)then self:_finish(uid);return fail('StalePlot')end
  if not self.Store:HasActiveLease(uid)then self:_finish(uid);return fail('ProfileUnavailable')end
  if self.CrashPending[uid]or self.CrashIntent[uid]then self:_finish(uid);return fail('CrashSettlementPending')end
  local fresh=self.Store:Get(uid)
  if not fresh then self:_finish(uid);return fail('ProfileUnavailable')end
  if fresh.CrashRecovery then self:_finish(uid);return fail('CrashRecoveryRequired')end
  if fresh.NextSequence~=seq then self:_finish(uid);return fail('SequenceMismatch')end
  if not safeFlag(self.AuthorizeOwner,uid,action,raw,admission)then self:_finish(uid);return fail('OwnerInteractionRequired')end
  if status=='Unavailable'and raw.BaseOnly~=true then self:_finish(uid);return fail('MoneyBenefitUnavailable')end
  authority={MoneyMultiplier=if status=='Owned'then 2 else 1,MoneyBenefitStatus=status,BaseOnlyConfirmed=status=='Unavailable'and raw.BaseOnly==true}
 end
	if action=='RenameAquarium' then
		if type(self.FilterName)~='function' or type(payload.Name)~='string' or #payload.Name>40 then self:_finish(uid); return fail('NameFilterUnavailable') end
		local ok,v=pcall(self.FilterName,uid,payload.Name); if not ok or type(v)~='string' or #v<1 or #v>40 then self:_finish(uid); return fail('NameFilterUnavailable') end
		payload={FilteredName=v}
	end
	-- Name filter can yield, so recheck admission after its completion.
	if not self.Plots:Owns(uid,admission.PlotId,admission.Generation) then self:_finish(uid); return fail('StalePlot') end
	local ok,result=self.Store:Transact(uid,key,composite,function(p,now)
		if p.NextSequence~=seq then return false,'SequenceMismatch' end
		local success,value=R.ApplyOwner(p,action,payload,now,authority); if not success then return false,value end
		p.NextSequence+=1; value.Sequence=seq; value.RequestId=id; return true,value
	end)
	self:_finish(uid)
	if not ok then return fail(result) end
	return {Ok=true,Generation=admission.Generation,Sequence=seq,RequestId=id,Revision=result.Revision,Result=result,State=self:GetOwnerState(uid)}
end
function A:_serverTransaction(uid,generation,receiptId,kind,args,mutation,requireContext)
	local admission=self:GetAdmission(uid)
	if not admission or generation~=admission.Generation then return false,'StalePlot' end
	if self.InFlight[uid] then return false,'ProfileBusy' end
	if not P.Id(receiptId) or #receiptId>88 then return false,'InvalidReceipt' end
	local fp=fingerprint(kind,args); if not fp then return false,'InvalidReceipt' end
	local key='server:'..receiptId
 local liveKey=tostring(uid)..':'..receiptId
 local known=self.ServerReceipts[liveKey]
 if known then
  if known.Fingerprint~=fp then return false,'TransactionConflict' end
  if known.Receipt then return true,P.Copy(known.Receipt) end
 elseif self.ServerReceiptCount>=20000 then return false,'ReceiptRegistryFull' end
 local p=self.Store:Get(uid); if not p then return false,'ProfileUnavailable' end
	local prior=p.Receipts[key]
	if prior then if prior.Fingerprint~=fp then return false,'TransactionConflict' end; return true,P.Copy(prior.Result) end
	if requireContext and not requireContext() then return false,'InvalidServerContext' end
	if not known then known={Fingerprint=fp}; self.ServerReceipts[liveKey]=known; self.ServerReceiptCount+=1 end
 self.InFlight[uid]=true
	local ok,result=self.Store:Transact(uid,key,fp,function(profile,now)
		local success,value=mutation(profile,now); if success then value.ReceiptId=receiptId end; return success,value
	end)
	if ok then known.Receipt=P.Copy(result)
 elseif result~='SavePending' and result~='ProfileBusy' and result~='ProfileUnavailable' and result~='LeaseLost' and result~='LeaseExpired' then self.ServerReceipts[liveKey]=nil; self.ServerReceiptCount-=1 end
 self:_finish(uid); return ok,result
end
function A:CanSecureSpecimen(uid,generation,frameId,speciesId,sizeClass,schoolCount,schoolSizes,expeditionId)
 local a=self:GetAdmission(uid);if not a or a.Generation~=generation then return false,'StalePlot'end
 if self.CrashPending[uid]or self.CrashIntent[uid] then return false,'CrashSettlementPending'end
 if self.VerifyExpedition and (not P.ExpeditionParts(expeditionId,uid) or not safeFlag(self.VerifyExpedition,uid,generation,expeditionId))then return false,'InvalidExpedition'end
 return self.Store:ReadCanSecureSpecimen(uid,speciesId,sizeClass,frameId,schoolCount or 1,schoolSizes,expeditionId)
end
function A:SecureSpecimen(uid,generation,receiptId,speciesId,sizeClass,frameId,schoolCount,quality,schoolSizes,expeditionId)
 schoolCount=schoolCount or 1;quality=quality or 'Secure'
 local admission=self:GetAdmission(uid);if not admission or admission.Generation~=generation then return false,'StalePlot'end
 if not P.Id(receiptId)or #receiptId>88 then return false,'InvalidReceipt'end
 if expeditionId~=nil and not P.ExpeditionParts(expeditionId,uid) then return false,'InvalidExpedition'end
 if self.VerifyExpedition and expeditionId==nil then return false,'InvalidExpedition'end
 local args={SpeciesId=speciesId,SizeClass=sizeClass,FrameId=frameId,SchoolCount=schoolCount,Quality=quality,SchoolSizes=schoolSizes,ExpeditionId=expeditionId}
 local fp=fingerprint('Capture',args);if not fp then return false,'InvalidCapture'end
 local profile=self.Store:Get(uid);if not profile then return false,'ProfileUnavailable'end
 -- Finalized trips, including recovered/left crash escrow, must be rejected
 -- BEFORE even an in-memory cached capture receipt can be acknowledged.
 if self.CrashPending[uid] or profile.CrashRecovery or (expeditionId and P.IsFinalized(profile,expeditionId))then return false,'ExpeditionFinalized'end
 local claim=self.Claims[receiptId]
 if claim then
  if claim.Owner~=uid or claim.Fingerprint~=fp then return false,'TargetClaimed'end
  if claim.Receipt then return true,P.Copy(claim.Receipt)end
 else
  if self.ClaimCount>=10000 then return false,'CaptureRegistryFull'end
  claim={Owner=uid,Fingerprint=fp,ExpeditionId=expeditionId};self.Claims[receiptId]=claim;self.ClaimCount+=1
 end
 if not claim.Authorized then
  local current=not self.VerifyExpedition or safeFlag(self.VerifyExpedition,uid,generation,expeditionId)
  local active=not self.CrashIntent[uid] and current and safeFlag(self.CanCapture,uid,generation,frameId,expeditionId)
  local settlingCrash=expeditionId~=nil and type(self.CanSettleCrashReceipt)=='function' and safeFlag(self.CanSettleCrashReceipt,uid,generation,frameId,receiptId,expeditionId)
  -- Retrieval completed on the authoritative server before an ordinary
  -- return/disconnect; the persistence task may begin only after phase exit.
  -- Exact immutable Pending proof (not a client claim) bridges that race.
  -- During a trusted crash, only the stricter explicit predeath proof applies.
  local settlingRetrieved=not self.CrashIntent[uid] and expeditionId~=nil and type(self.CanSettleRetrievedReceipt)=='function' and safeFlag(self.CanSettleRetrievedReceipt,uid,generation,frameId,receiptId,expeditionId)
  if not active and not settlingCrash and not settlingRetrieved then self.Claims[receiptId]=nil;self.ClaimCount-=1;return false,'InvalidServerContext'end
  claim.Authorized=true
 end
 local ok,result=self:_serverTransaction(uid,generation,receiptId,'Capture',args,function(p,now)return R.SecureSpecimen(p,speciesId,sizeClass,frameId,schoolCount,quality,now,schoolSizes,expeditionId)end,nil)
 if ok then claim.Receipt=P.Copy(result)
 elseif result~='SavePending'and result~='ProfileBusy'and result~='ProfileUnavailable'and result~='LeaseExpired'and result~='LeaseLost'then self.Claims[receiptId]=nil;self.ClaimCount-=1 end
 return ok,result
end
function A:GetFrameTuning(uid,generation,frameId)
 local admission=self:GetAdmission(uid);if not admission or admission.Generation~=generation then return nil end
 return self.Store:ReadFrameTuning(uid,frameId)
end
function A:GetEquippedGear(uid,generation,frameId,slot)
 local admission=self:GetAdmission(uid);if not admission or admission.Generation~=generation then return nil end
 return self.Store:ReadEquippedGear(uid,frameId,slot)
end
function A:RecordGearUse(uid,generation,receiptId,itemId,amount,proof)
 -- Server-only abstract progression. A separate authoritative game action
 -- owner must verify the exact immutable accepted-use batch. No client route.
 if not P.Id(itemId) or not P.Int(amount,1,10) or type(self.VerifyGearUse)~='function' then return false,'InvalidGearUse' end
 return self:_serverTransaction(uid,generation,receiptId,'GearUse',{ItemId=itemId,Amount=amount},function(p,now)
  R.Accrue(p,now);return Gear.RecordUse(p,itemId,amount)
 end,function()return safeFlag(self.VerifyGearUse,uid,generation,itemId,amount,proof)end)
end
function A:CanStartMiremaw(uid,generation)
 local admission=self:GetAdmission(uid); if not admission or admission.Generation~=generation then return false,{{Kind='StalePlot'}} end
 return self.Store:ReadCanStartMiremaw(uid)
end
function A:GetCaptureReceipt(uid,receiptId)
 local claim=self.Claims[receiptId];if claim and claim.Owner~=uid then return nil end
 local p=self.Store:Get(uid);if not p or self.CrashPending[uid] or p.CrashRecovery then return nil end
 local r=p.Receipts['server:'..tostring(receiptId)]
 local result=(claim and claim.Receipt)or (r and r.Result)
 if result and result.SpecimenId and (not result.ExpeditionId or not P.IsFinalized(p,result.ExpeditionId))then return P.Copy(result)end
 return nil
end
function A:Unload(uid,generation,receiptId,expeditionId)
 if self.CrashPending[uid]or self.CrashIntent[uid]then return false,'CrashSettlementPending'end
 if expeditionId~=nil and not P.ExpeditionParts(expeditionId,uid)then return false,'InvalidExpedition'end
 return self:_serverTransaction(uid,generation,receiptId,'Unload',{ExpeditionId=expeditionId},function(p,now)return R.Unload(p,now,expeditionId)end,function()return safeFlag(self.IsDocked,uid,generation) and (expeditionId==nil or not self.VerifyExpedition or safeFlag(self.VerifyExpedition,uid,generation,expeditionId))end)
end
function A:MarkCrashStarted(uid,generation,receiptId,expeditionId)
 local a=self:GetAdmission(uid);if not a or a.Generation~=generation then return false,'StalePlot'end
 if not P.Id(receiptId)or #receiptId>88 or not P.ExpeditionParts(expeditionId,uid)or type(self.VerifyCrash)~='function' or not safeFlag(self.VerifyCrash,uid,generation,expeditionId,receiptId)then return false,'InvalidCrashProof'end
 local old=self.CrashIntent[uid]
 if old then return old.ReceiptId==receiptId and old.ExpeditionId==expeditionId, 'CrashSettlementPending'end
 self.CrashIntent[uid]={ReceiptId=receiptId,ExpeditionId=expeditionId}
 return true
end
function A:PrepareCrashCargo(uid,generation,receiptId,expeditionId)
 local marked,why=self:MarkCrashStarted(uid,generation,receiptId,expeditionId);if not marked then return false,why end
 local prior=self.CrashPending[uid];if prior and (prior.ReceiptId~=receiptId or prior.ExpeditionId~=expeditionId)then return false,'CrashSettlementPending'end
 -- This barrier is raised before any yielding operation. Central waits for
 -- earlier accepted immutable capture receipt reconciliation before calling.
 self.CrashPending[uid]={ReceiptId=receiptId,ExpeditionId=expeditionId}
 if self.InFlight[uid]then return false,'ProfileBusy'end
 local resolved,reason=self.Store:ResolvePending(uid);if not resolved then return false,reason end
 local ok,result=self:_serverTransaction(uid,generation,receiptId,'CrashCargo',{ExpeditionId=expeditionId},function(p,now)return R.PrepareCrashCargo(p,receiptId,expeditionId,now)end,nil)
 if ok then self.CrashPending[uid]=nil;self.CrashIntent[uid]=nil end
 return ok,result
end
function A:AwardMilestone(uid,generation,receiptId,kind,value)
	-- No client remote; caller must have validated the matching real action.
	local args={Kind=kind,Value=value}
 if kind=='HabitatScan'then
  if type(value)~='table'or not C.ValidQuestFocusZone(value.ZoneId)or not P.Int(value.DayKey,0,1e9)then return false,'InvalidMilestone'end
  for key in pairs(value)do if key~='ZoneId'and key~='DayKey'then return false,'InvalidMilestone'end end
  value=P.Copy(value);args={Kind=kind,ZoneId=value.ZoneId,DayKey=value.DayKey}
 end
	return self:_serverTransaction(uid,generation,receiptId,'Milestone',args,function(p,now) return R.Milestone(p,kind,value,now) end,nil)
end
function A:Checkpoint(uid)
	if not self:GetAdmission(uid) then return false,'StalePlot' end
	if self.InFlight[uid] then return false,'ProfileBusy' end
	self.InFlight[uid]=true; local ok,value=self.Store:Checkpoint(uid); self:_finish(uid); return ok,value
end
return A
