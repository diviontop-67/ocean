--!nonstrict
-- Transport-agnostic authority. Client mutations must route only ApplyOwner
-- with authenticated Player.UserId. Capture/milestone methods are server-only.
local C=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('AquariumCatalog')) else require('./AquariumCatalog')
local P=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('AquariumProfile')) else require('./AquariumProfile')
local R=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('AquariumRules')) else require('./AquariumRules')
local Slots=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('PlotRegistry')) else require('./PlotRegistry')
local A={}; A.__index=A
local ownerActions={Exhibit=true,Store=true,Sell=true,Feature=true,FavouriteSpecimen=true,CollectIncome=true,BuyRoom=true,BuyDecoration=true,RotateDecoration=true,RemoveDecoration=true,BuyTreat=true,UseTreat=true,RenameAquarium=true,BuyFrame=true,SelectFrame=true,LevelFrame=true,PromoteFrame=true,BuyModule=true,ClaimQuest=true}
local fleetActions={BuyFrame=true,SelectFrame=true,LevelFrame=true,PromoteFrame=true,BuyModule=true}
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
		if type(v)=='string' and #v>100 then return nil end
		if type(v)=='number' and (v~=v or math.abs(v)>1e12) then return nil end
		table.insert(keys,k)
	end
	table.sort(keys)
	for _,k in ipairs(keys) do local v=d[k]; local s=if action=='RenameAquarium' and k=='Name' and type(v)=='string' then nameDigest(v) else tostring(v); table.insert(fields,k..'='..type(v)..':'..#s..':'..s) end
	return table.concat(fields,'|')
end
local function failure(reason,seq,id,generation) return {Ok=false,Reason=reason,Sequence=seq,RequestId=id,Generation=generation} end
function A.new(opts)
	assert(opts and opts.Store and type(opts.Clock)=='function' and type(opts.AuthorizeOwner)=='function' and type(opts.IsDocked)=='function' and type(opts.CanCapture)=='function','Require real server admission/context validators')
	return setmetatable({Store=opts.Store,Clock=opts.Clock,Plots=Slots.new(opts.Capacity or C.MaxPlots),AuthorizeOwner=opts.AuthorizeOwner,IsDocked=opts.IsDocked,CanCapture=opts.CanCapture,FilterName=opts.FilterName,Admissions={},Leaving={},Claims={},ClaimCount=0,ServerReceipts={},ServerReceiptCount=0,InFlight={}},A)
end
function A:GetAdmission(uid) return self.Plots:GetAdmission(uid) end
function A:Admit(uid)
	if self.Leaving[uid] then local ok=self.Store:Release(uid); if not ok then return false,'ReleasePending' end; self.Leaving[uid]=nil end
	local old=self:GetAdmission(uid); if old then if not self.Store:Get(uid) then return false,'ProfileUnavailable' end; return true,old end
	local reserved=self.Admissions[uid]
	if not reserved then local ok,s=self.Plots:Reserve(uid); if not ok then return false,s end; reserved=s; self.Admissions[uid]=s end
	local ok,data,earned=self.Store:Acquire(uid)
	if self.Admissions[uid]~=reserved then self.Store:Release(uid); return false,'StaleAdmission' end
	if not ok then
		if data~='LoadPending' and data~='ProfileBusy' then self.Admissions[uid]=nil; self.Plots:Release(uid,reserved.Generation) end
		return false,data
	end
	local activated,admission=self.Plots:Activate(uid,reserved.Generation)
	if not activated then self.Store:Release(uid); return false,admission end
	admission.OfflineEarned=earned or 0
	return true,admission
end
function A:Release(uid,generation)
	local reserved=self.Admissions[uid]
	if not reserved or reserved.Generation~=generation then return false,'StalePlot' end
	self.Admissions[uid]=nil; self.Plots:Release(uid,generation); self.Leaving[uid]=true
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
	local v=self.Store:View(uid); if not v then return nil end; v.PlotId=admission.PlotId; v.Generation=admission.Generation; return v
end
function A:GetPublicPlot(plotId)
	local slot=self.Plots:GetPlot(plotId); if not slot then return nil end
	local uid=slot.UserId
	local public={PlotId=plotId,Generation=slot.Generation,Revision=0,Occupied=slot.Ready==true}
	if not slot.Ready or not uid then return public end
	local p=self:GetOwnerState(uid); if not p then public.Loading=true; return public end
	public.OwnerUserId=uid; public.Name=p.Aquarium.Name; public.Rooms=P.Copy(p.Aquarium.Rooms); public.Tanks={}; public.Decorations=P.Copy(p.Aquarium.Decorations); public.VisitorsPerMin=p.Aquarium.VisitorsPerMin; public.VisibleVisitorTarget=p.Aquarium.VisibleVisitorTarget; public.Prestige=p.Aquarium.Prestige; public.Revision=p.Revision; public.Level=p.Aquarium.Level
 local featured=p.Aquarium.FeaturedSpecimenId and p.Specimens[p.Aquarium.FeaturedSpecimenId]; if featured then public.Featured={SpeciesId=featured.SpeciesId,SizeClass=featured.SizeClass,Rarity=featured.Rarity,Name=C.Species[featured.SpeciesId].Name} end
	for id,t in pairs(p.Aquarium.Tanks) do
		local specimen=t.SpecimenId and p.Specimens[t.SpecimenId]; local row={RoomId=t.RoomId,WaterType=t.WaterType,SizeClass=t.SizeClass}
		if specimen then row.Specimen={SpeciesId=specimen.SpeciesId,SizeClass=specimen.SizeClass,Count=specimen.Count,Quality=specimen.Quality,Featured=p.Aquarium.FeaturedSpecimenId==specimen.Id} end
		public.Tanks[id]=row
	end
	return public
end
function A:GetPublicPlotList() local rows={}; for _,slot in ipairs(self.Plots:List()) do table.insert(rows,self:GetPublicPlot(slot.PlotId)) end; return rows end
function A:ApplyOwner(uid,command)
	if type(command)~='table' then return failure('BadRequest') end
	local seq,id,action=command.Sequence,command.RequestId,command.Action
 local function fail(reason) return failure(reason,seq,id,command.Generation) end
	if not P.Int(seq,1,1e12) or not P.Id(id) or #id>64 or not ownerActions[action] then return fail('BadRequest') end
	local admission=self:GetAdmission(uid)
	if not admission or command.Generation~=admission.Generation then return fail('StalePlot') end
	if self.InFlight[uid] then return fail('ProfileBusy') end
	local raw=command.Payload or {}; local fp=fingerprint(action,raw); if not fp then return fail('BadPayload') end
	-- Client cannot assert owner, destination plot, namespace, or filtered text.
	if raw.OwnerUserId~=nil or raw.UserId~=nil or raw.PlotId~=nil or raw.FilteredName~=nil then return fail('BadPayload') end
	local data=self.Store:Get(uid); if not data then return fail('ProfileUnavailable') end
	local key='owner:'..seq; local composite=id..'|'..fp
	local prior=data.Receipts[key]
	if prior then
		if prior.Fingerprint~=composite then return fail('TransactionConflict') end
		return {Ok=true,Generation=admission.Generation,Sequence=seq,RequestId=id,Revision=prior.Revision,Result=P.Copy(prior.Result),State=self:GetOwnerState(uid),Replayed=true}
	end
	if seq<data.NextSequence then return fail('StaleSequence') end
	if seq~=data.NextSequence then return fail('SequenceMismatch') end
	if not safeFlag(self.AuthorizeOwner,uid,action,raw,admission) then return fail('OwnerInteractionRequired') end
	if fleetActions[action] and not safeFlag(self.IsDocked,uid,admission.Generation) then return fail('DockRequired') end
	self.InFlight[uid]=true
	local payload=P.Copy(raw)
	if action=='RenameAquarium' then
		if type(self.FilterName)~='function' or type(payload.Name)~='string' or #payload.Name>40 then self:_finish(uid); return fail('NameFilterUnavailable') end
		local ok,v=pcall(self.FilterName,uid,payload.Name); if not ok or type(v)~='string' or #v<1 or #v>40 then self:_finish(uid); return fail('NameFilterUnavailable') end
		payload={FilteredName=v}
	end
	-- Name filter can yield, so recheck admission after its completion.
	if not self.Plots:Owns(uid,admission.PlotId,admission.Generation) then self:_finish(uid); return fail('StalePlot') end
	local ok,result=self.Store:Transact(uid,key,composite,function(p,now)
		if p.NextSequence~=seq then return false,'SequenceMismatch' end
		local success,value=R.ApplyOwner(p,action,payload,now); if not success then return false,value end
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
function A:SecureSpecimen(uid,generation,receiptId,speciesId,sizeClass,frameId,schoolCount,quality)
	schoolCount=schoolCount or 1; quality=quality or 'Secure'
	local admission=self:GetAdmission(uid); if not admission or admission.Generation~=generation then return false,'StalePlot' end
	if not P.Id(receiptId) or #receiptId>88 then return false,'InvalidReceipt' end
	local args={SpeciesId=speciesId,SizeClass=sizeClass,FrameId=frameId,SchoolCount=schoolCount,Quality=quality}
	local fp=fingerprint('Capture',args); if not fp then return false,'InvalidCapture' end
	local claim=self.Claims[receiptId]
	if claim then
		if claim.Owner~=uid or claim.Fingerprint~=fp then return false,'TargetClaimed' end
		if claim.Receipt then return true,P.Copy(claim.Receipt) end
	else
		if self.ClaimCount>=10000 then return false,'CaptureRegistryFull' end
		claim={Owner=uid,Fingerprint=fp}; self.Claims[receiptId]=claim; self.ClaimCount+=1
	end
	-- Check actual capture authority once for new claim. An ambiguous durable
	-- transaction retry may occur after encounter/vehicle state has changed;
	-- same immutable claim can only retry that exact trusted capture.
	if not claim.Authorized then
		if not safeFlag(self.CanCapture,uid,generation,frameId) then self.Claims[receiptId]=nil; self.ClaimCount-=1; return false,'InvalidServerContext' end
		claim.Authorized=true
	end
	local ok,result=self:_serverTransaction(uid,generation,receiptId,'Capture',args,function(p,now) return R.SecureSpecimen(p,speciesId,sizeClass,frameId,schoolCount,quality,now) end,nil)
	if ok then claim.Receipt=P.Copy(result)
	elseif result~='SavePending' and result~='ProfileBusy' and result~='ProfileUnavailable' and result~='LeaseExpired' and result~='LeaseLost' then self.Claims[receiptId]=nil; self.ClaimCount-=1 end
	return ok,result
end
function A:CanStartMiremaw(uid,generation)
 local admission=self:GetAdmission(uid); if not admission or admission.Generation~=generation then return false,{{Kind='StalePlot'}} end
 local p=self.Store:Get(uid); if not p then return false,{{Kind='ProfileUnavailable'}} end
 return R.CanStartMiremaw(p)
end
function A:GetCaptureReceipt(uid,receiptId)
 local claim=self.Claims[receiptId]
 if claim and claim.Owner~=uid then return nil end
 if claim and claim.Receipt then return P.Copy(claim.Receipt) end
 local p=self.Store:Get(uid); local r=p and p.Receipts['server:'..tostring(receiptId)]
 if r and r.Result and r.Result.SpecimenId then return P.Copy(r.Result) end
 return nil
end
function A:Unload(uid,generation,receiptId)
	return self:_serverTransaction(uid,generation,receiptId,'Unload',{},R.Unload,function() return safeFlag(self.IsDocked,uid,generation) end)
end
function A:AwardMilestone(uid,generation,receiptId,kind,value)
	-- No client remote; caller must have validated the matching real action.
	return self:_serverTransaction(uid,generation,receiptId,'Milestone',{Kind=kind,Value=value},function(p,now) return R.Milestone(p,kind,value,now) end,nil)
end
function A:Checkpoint(uid)
	if not self:GetAdmission(uid) then return false,'StalePlot' end
	if self.InFlight[uid] then return false,'ProfileBusy' end
	self.InFlight[uid]=true; local ok,value=self.Store:Checkpoint(uid); self:_finish(uid); return ok,value
end
return A
