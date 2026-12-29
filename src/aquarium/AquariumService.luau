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
local ownerActions={Exhibit=true,Store=true,Sell=true,Feature=true,FavouriteSpecimen=true,CollectIncome=true,BuyConstructionPiece=true,BuyRoom=true,BuyTank=true,RemoveTank=true,BuyDecoration=true,RotateDecoration=true,RemoveDecoration=true,BuyTreat=true,UseTreat=true,RenameAquarium=true,BuyFrame=true,SelectFrame=true,LevelFrame=true,PromoteFrame=true,BuyModule=true,EquipModule=true,RemoveModule=true,BuyWeapon=true,EquipWeapon=true,RemoveWeapon=true,UpgradeWeapon=true,ClaimQuest=true,SkipTutorial=true,ClaimDailyReward=true,UpdatePreferences=true,RemapControl=true,ResetControls=true,ResolveCrash=true,BuyAccreditation=true}
local fleetActions={BuyFrame=true,SelectFrame=true,LevelFrame=true,PromoteFrame=true,BuyModule=true,EquipModule=true,RemoveModule=true,BuyWeapon=true,EquipWeapon=true,RemoveWeapon=true,UpgradeWeapon=true}
local moneyActions={Sell=true,CollectIncome=true}
local fields={Exhibit={SpecimenId=true,TankId=true},Store={SpecimenId=true},Sell={SpecimenId=true,Confirm=true},Feature={SpecimenId=true},FavouriteSpecimen={SpecimenId=true,Favourite=true},CollectIncome={},BuyConstructionPiece={PieceId=true,WaterType=true},BuyRoom={RoomId=true,WaterType=true},BuyTank={TankId=true},RemoveTank={TankId=true},BuyDecoration={SocketId=true,DecorId=true,Rotation=true},RotateDecoration={SocketId=true,Rotation=true},RemoveDecoration={SocketId=true},BuyTreat={},UseTreat={SpecimenId=true},RenameAquarium={Name=true},BuyFrame={FrameId=true},SelectFrame={FrameId=true},LevelFrame={FrameId=true},PromoteFrame={FrameId=true},BuyModule={FrameId=true,ModuleId=true},EquipModule={FrameId=true,ModuleId=true},RemoveModule={FrameId=true,ModuleId=true},BuyWeapon={WeaponId=true},EquipWeapon={FrameId=true,Slot=true,ItemId=true},RemoveWeapon={FrameId=true,Slot=true},UpgradeWeapon={ItemId=true},ClaimQuest={Kind=true,QuestId=true,PeriodKey=true},SkipTutorial={},ClaimDailyReward={DayKey=true,TrackIndex=true},UpdatePreferences={Key=true,Value=true},RemapControl={Action=true,Key=true},ResetControls={},ResolveCrash={EscrowId=true,Choice=true},BuyAccreditation={ExpectedTier=true}}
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
 local domain=opts.Store.ConstructionDomain;local runtime=opts.ConstructionRuntime
 if domain~=nil then assert(type(runtime)=='table'and type(runtime.IsReady)=='function'and type(runtime.CanPurchase)=='function'and type(runtime.ReadCommissionProof)=='function'and type(runtime.IsPublicReady)=='function','VerifiedConstructionRuntimeRequired')end
	return setmetatable({Store=opts.Store,ConstructionDomain=domain,ConstructionRuntime=runtime,Clock=opts.Clock,Plots=Slots.new(opts.Capacity or C.MaxPlots),AuthorizeOwner=opts.AuthorizeOwner,IsDocked=opts.IsDocked,CanCapture=opts.CanCapture,FilterName=opts.FilterName,GetMoneyEntitlement=opts.GetMoneyEntitlement,GetMoneyStatus=opts.GetMoneyStatus,VerifyGearUse=opts.VerifyGearUse,VerifyMilestone=opts.VerifyMilestone,RequireCaptureProof=opts.RequireCaptureProof==true,VerifyExpedition=opts.VerifyExpedition,CanSettleRetrievedReceipt=opts.CanSettleRetrievedReceipt,CanSettleCrashReceipt=opts.CanSettleCrashReceipt,VerifyCrash=opts.VerifyCrash,CrashPending={},CrashIntent={},CrashDecisions={},LostLeaseAudit={},Admissions={},OfflineReturns={},Leaving={},Claims={},ClaimCount=0,ServerReceipts={},ServerReceiptCount=0,NextRegistryPruneAt=0,InFlight={}},A)
end
local CLAIM_LIMIT,RECEIPT_LIMIT=10000,20000
local RETRY_GRACE=180
local function retryable(reason)
 return reason=='SavePending'or reason=='ProfileBusy'or reason=='ProfileUnavailable'or reason=='LeaseLost'or reason=='LeaseExpired'or reason=='BudgetLow'
end
function A:_dropClaim(id)
 if self.Claims[id]then self.Claims[id]=nil;self.ClaimCount=math.max(0,self.ClaimCount-1)end
end
function A:_dropReceipt(id)
 if self.ServerReceipts[id]then self.ServerReceipts[id]=nil;self.ServerReceiptCount=math.max(0,self.ServerReceiptCount-1)end
end
-- Finalization is the durable replay fence; the next voyage can never
-- regrant the prior creature even after its transient history retires.
function A:_retireExpedition(uid,expedition)
 if not expedition then return end
 for key,row in pairs(self.Claims)do if row.Owner==uid and row.ExpeditionId==expedition then self:_dropClaim(key)end end
 for key,row in pairs(self.ServerReceipts)do if row.Owner==uid and row.Kind=='Capture'and row.ExpeditionId==expedition then self:_dropReceipt(key)end end
end
function A:_retireAdmission(uid,generation,terminal)
 for key,row in pairs(self.Claims)do
  if row.Owner==uid and (row.Generation==generation or terminal)and (terminal or(self.RequireCaptureProof and row.ExpeditionId))then self:_dropClaim(key)end
 end
 for key,row in pairs(self.ServerReceipts)do
  if row.Owner==uid and (row.Generation==generation or terminal)and (terminal or self.RequireCaptureProof)then self:_dropReceipt(key)end
 end
 self.CrashDecisions[uid]=nil
end
-- In-memory history is a retry cache, not a lifetime registry. Retain
-- unresolved exact writes, then expire completed closed-admission records
-- (including historical no-expedition fixture/compatibility receipts) after
-- a bounded grace. Production completed capture and milestone replays are
-- protected by trusted current proof plus durable history/finalization.
function A:_pruneRegistries(force)
 local now=self.Clock()
 if not force and now<self.NextRegistryPruneAt then return end
 self.NextRegistryPruneAt=now+30
 local claimCount,receiptCount=0,0
 for key,row in pairs(self.Claims)do
  local a=self:GetAdmission(row.Owner)
  if row.ExpeditionId and self.RequireCaptureProof and self.Store:IsFinalizedExpedition(row.Owner,row.ExpeditionId)then self.Claims[key]=nil
  elseif row.Receipt and not a and now-(row.At or 0)>=RETRY_GRACE then self.Claims[key]=nil
  else claimCount+=1 end
 end
 local completed={}
 for key,row in pairs(self.ServerReceipts)do
  local a=row.Owner and self:GetAdmission(row.Owner)
  local pending=row.Owner and self.Store:HasPendingTransaction(row.Owner,row.Key,row.Fingerprint)
  if row.Kind=='Capture'and row.Owner and row.ExpeditionId and self.RequireCaptureProof and self.Store:IsFinalizedExpedition(row.Owner,row.ExpeditionId)then self.ServerReceipts[key]=nil
  elseif not row.Receipt and not pending then self.ServerReceipts[key]=nil
  elseif row.Receipt and not a and now-(row.At or 0)>=RETRY_GRACE then self.ServerReceipts[key]=nil
  else
   receiptCount+=1
   if row.Receipt and row.Owner and (not a or self.RequireCaptureProof)then completed[#completed+1]={Key=key,At=row.At or 0}end
  end
 end
 self.ClaimCount=claimCount;self.ServerReceiptCount=receiptCount
 if force and self.ServerReceiptCount>=RECEIPT_LIMIT then
  -- Reserve room for settlements. Completed cache entries may retire;
  -- never discard a real ambiguous in-flight write to make room.
  table.sort(completed,function(a,b)return a.At==b.At and a.Key<b.Key or a.At<b.At end)
  for _,item in ipairs(completed)do
   if self.ServerReceiptCount<RECEIPT_LIMIT-64 then break end
   self:_dropReceipt(item.Key)
  end
 end
end
function A:GetAdmission(uid) return self.Plots:GetAdmission(uid) end
function A:Admit(uid)
 if self.ConstructionDomain then local ok,ready=pcall(self.ConstructionRuntime.IsReady,self.ConstructionRuntime);if not ok or ready~=true then return false,'ConstructionWorldUnavailable'end end
	self:_pruneRegistries(false)
	if self.Leaving[uid] then local generation=self.Leaving[uid];local ok=self.Store:Release(uid); if not ok then return false,'ReleasePending' end; self.Leaving[uid]=nil;self:_retireAdmission(uid,generation,false)end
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
 local terminal=self.Store:TerminalLeaseLoss(uid)
 if terminal then return self:DetachLostAdmission(uid,generation)end
 if self.CrashIntent[uid]or self.CrashPending[uid]then return false,'CrashSettlementPending'end
	local reserved=self.Admissions[uid]
	if not reserved or reserved.Generation~=generation then return false,'StalePlot' end
	self.Admissions[uid]=nil;self.OfflineReturns[uid]=nil; self.Plots:Release(uid,generation); self.Leaving[uid]=generation
	if self.InFlight[uid] then return false,'ReleasePending' end
	local ok,reason=self.Store:Release(uid); if ok then self.Leaving[uid]=nil;self:_retireAdmission(uid,generation,false)end; return ok,reason
end
function A:CancelAdmission(uid)
 local s=self.Admissions[uid]; if not s then return true end
 return self:Release(uid,s.Generation)
end
function A:RetryRelease(uid)
	if not self.Leaving[uid] then return true end
	if self.InFlight[uid] then return false,'ProfileBusy' end
	local generation=self.Leaving[uid];local ok,why=self.Store:Release(uid); if ok then self.Leaving[uid]=nil;self:_retireAdmission(uid,generation,false)end; return ok,why
end
-- A compare-verified terminal token loss is not a save retry. Remove
-- only our stale reservation and immutable local work after proving the
-- store is no longer allowed to mutate. Record exact known death evidence
-- for operator/rightful-owner reconciliation; never ordinary-unload it.
function A:DetachLostAdmission(uid,generation,deathWitness)
 local reserved=self.Admissions[uid]
 if not reserved or reserved.Generation~=generation then return false,'StalePlot'end
 local terminal,why=self.Store:TerminalLeaseLoss(uid)
 if not terminal then return false,'LeaseNotTerminal'end
 if self.InFlight[uid]then return false,'ProfileBusy'end
 local proof=self.CrashPending[uid]or self.CrashIntent[uid]
 if type(deathWitness)=='table'and P.Id(deathWitness.ReceiptId)and P.ExpeditionParts(deathWitness.ExpeditionId,uid)
  and type(self.VerifyCrash)=='function'and safeFlag(self.VerifyCrash,uid,generation,deathWitness.ExpeditionId,deathWitness.ReceiptId)then
  proof={ReceiptId=deathWitness.ReceiptId,ExpeditionId=deathWitness.ExpeditionId,RecoveryId=deathWitness.RecoveryId,Settled=deathWitness.Settled==true}
 end
 local decision=self.CrashDecisions[uid]
 local ok,reason=self.Store:DetachLostLease(uid);if not ok then return false,reason end
 if proof or decision then
  local row={OwnerUserId=uid,PlotId=reserved.PlotId,Generation=generation,At=self.Clock(),Reason=why or 'LeaseLost',
   Death=proof and P.Copy(proof)or nil,Decision=decision and P.Copy(decision)or nil}
  table.insert(self.LostLeaseAudit,row);if #self.LostLeaseAudit>64 then table.remove(self.LostLeaseAudit,1)end
 end
 self.Admissions[uid]=nil;self.OfflineReturns[uid]=nil;self.Leaving[uid]=nil
 self.CrashPending[uid]=nil;self.CrashIntent[uid]=nil
 self.Plots:Release(uid,generation);self:_retireAdmission(uid,generation,true)
 return true,{PlotId=reserved.PlotId,Generation=generation,Death=proof~=nil or decision~=nil}
end
function A:_finish(uid)
	self.InFlight[uid]=nil
	if self.Leaving[uid] then self:RetryRelease(uid) end
end
function A:GetOwnerState(uid)
	local admission=self:GetAdmission(uid); if not admission then return nil end
	local v=self.Store:View(uid); if not v then return nil end; v.PlotId=admission.PlotId; v.Generation=admission.Generation
 if v.Aquarium.ConstructionView then local ok,ready=pcall(self.ConstructionRuntime.IsReady,self.ConstructionRuntime);v.Aquarium.ConstructionView.NativeReady=ok and ready==true;if v.Aquarium.ConstructionView.NativeReady and type(self.ConstructionRuntime.IsPlotReady)=="function"then local checked,installed=pcall(self.ConstructionRuntime.IsPlotReady,self.ConstructionRuntime,uid,admission,v.Revision);v.Aquarium.ConstructionView.NativeReady=checked and installed==true end;if not v.Aquarium.ConstructionView.NativeReady then for _,row in ipairs(v.Aquarium.ConstructionView.Next or {})do row.CanBuy=false end end end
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
-- Routine vehicle snapshots require only the active plot/lease and exact
-- current frame, not the player's entire private aquarium collection.
function A:GetBoardingProof(uid)
 local admission=self:GetAdmission(uid);if not admission then return nil end
 local p=self.Store:ReadBoardingProof(uid);if not p or p.OwnerUserId~=uid then return nil end
 if self.InFlight[uid]=='Fleet' then p.FleetPending=true end
 p.PlotId=admission.PlotId;p.Generation=admission.Generation;return p
end
function A:GetFrameProof(uid,generation,frameId)
 local admission=self:GetAdmission(uid);if not admission or admission.Generation~=generation then return false end
 return self.Store:ReadOwnsFrame(uid,frameId)==true
end
function A:GetAutoStabilisePreference(uid,generation)
 local admission=self:GetAdmission(uid);if not admission or admission.Generation~=generation then return nil end
 return self.Store:ReadAutoStabilisePreference(uid)
end
function A:GetInteractionProof(uid,generation,specimenId)
 local admission=self:GetAdmission(uid);if not admission or admission.Generation~=generation then return nil end
 local granular=self.ConstructionDomain~=nil and self.Store:ReadConstructionEnabled(uid)==true
 local tank=if P.Id(specimenId)then self.Store:ReadSpecimenTank(uid,specimenId)else nil
 if not granular and not tank then return nil end
 return {GranularConstruction=granular or nil,Specimens=if tank then {[specimenId]={TankId=tank}}else {}}
end
-- Revision is a private/durable sequence, not a visual change. This exact
-- bounded public equivalence lets the caller skip redundant public repaints
-- and broadcasts while respecting every semantic field and generation.
function A.SamePublicPlot(a,b)
 if type(a)~='table'or type(b)~='table'then return false end
 local function equal(x,y)
  if type(x)~=type(y)then return false end;if type(x)~='table'then return x==y end
  for k,v in pairs(x)do if not equal(v,y[k])then return false end end
  for k in pairs(y)do if x[k]==nil then return false end end;return true
 end
 for k,v in pairs(a)do if k~='Revision'and not equal(v,b[k])then return false end end
 for k in pairs(b)do if k~='Revision'and a[k]==nil then return false end end
 return true
end
function A:GetResearchState(uid)
 local admission=self:GetAdmission(uid);if not admission then return nil end
 local p=self.Store:ReadResearchState(uid);if not p or p.OwnerUserId~=uid then return nil end
 p.PlotId=admission.PlotId;p.Generation=admission.Generation;return p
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
 local slot=self.Plots:GetPlot(plotId);if not slot then return nil end
 local uid=slot.UserId
 local public={PlotId=plotId,Generation=slot.Generation,Revision=0,Occupied=slot.Ready==true}
 if not slot.Ready or not uid then return public end
 -- The actual admitted profile lease still gates every public projection.
 local p=self.Store:PublicView(uid,self.Clock());if not p then public.Loading=true;return public end
 if p.GranularConstruction then
  local admission=self:GetAdmission(uid);local ready=false
  if admission and self.ConstructionRuntime then local ok,value=pcall(self.ConstructionRuntime.IsPublicReady,self.ConstructionRuntime,uid,admission,p.Revision);ready=ok and value==true end
  if not ready then p.Rooms={};p.Tanks={};p.Decorations={};p.Featured=nil;p.VisitorsPerMin=0;p.VisibleVisitorTarget=0;p.Prestige=0 end
 end
 for k,v in pairs(p)do public[k]=v end
 return public
end
-- Exact current owner+lease projection used only by the server renderer.
function A:GetConstructionWorldState(plotId)
 local slot=self.Plots:GetPlot(plotId)
 if not slot or not slot.Ready or not slot.UserId or not self.ConstructionDomain then return nil end
 local a=self:GetAdmission(slot.UserId);if not a or a.Generation~=slot.Generation or a.PlotId~=plotId then return nil end
 local state=self.Store:ReadConstructionWorldState(slot.UserId)
 if state then state.Generation=a.Generation;state.PlotId=plotId end
 return state
end
function A:GetPublicPlotList() local rows={}; for _,slot in ipairs(self.Plots:List()) do table.insert(rows,self:GetPublicPlot(slot.PlotId)) end; return rows end
-- Exact current-lease confirmed crash decision. Missing escrow is
-- never proof of a debit/disposition; match the original command and
-- its durable receipt, including the owner expedition and choice.
function A:ReadCrashDecision(uid,generation,escrowId,expeditionId)
 local a=self:GetAdmission(uid);local d=self.CrashDecisions[uid]
 if not a or a.Generation~=generation or not d or d.Generation~=generation or d.EscrowId~=escrowId
  or (expeditionId~=nil and d.ExpeditionId~=expeditionId)then return nil end
 local receipt=self.Store:ReadReceipt(uid,d.Key)
 local r=receipt and receipt.Fingerprint==d.Fingerprint and receipt.Result
 if type(r)~='table'or r.Action~='ResolveCrash'or r.Resolved~=true or r.Sequence~=d.Sequence or r.RequestId~=d.RequestId
  or r.EscrowId~=d.EscrowId or r.ExpeditionId~=d.ExpeditionId or r.Choice~=d.Choice then return nil end
 return P.Copy(r)
end
function A:RetireCrashDecision(uid,generation,escrowId,expeditionId)
 if not self:ReadCrashDecision(uid,generation,escrowId,expeditionId)then return false end
 self.CrashDecisions[uid]=nil;return true
end
local function blocksOwnerDuringCrash(escrow:any,action:string):boolean return not not escrow and action~='ResolveCrash'end
function A:ApplyOwner(uid,command)
	if type(command)~='table' then return failure('BadRequest') end
	local seq,id=command.Sequence,command.RequestId;local action:string=command.Action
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
	local key='owner:'..seq; local composite=id..'|'..fp
	local data=self.Store:ReadOwnerActionProof(uid,key); if not data then return fail('ProfileUnavailable') end
	local prior=data.Receipt
 -- For an ambiguous write, reconcile the exact request before lookup or
 -- proximity checks. A recorded payout is immutable; it is not an occasion
 -- to rerun entitlement verification or recompute the amount.
 if (moneyActions[action]or action=='ResolveCrash'or action=='BuyConstructionPiece'or (data.SchemaVersion==C.ConstructionSchemaVersion and (action=='BuyRoom'or action=='BuyTank'or action=='RemoveTank')))and not prior then
  self.InFlight[uid]=true;local resolved,why=self.Store:ResolveMatchingPending(uid,key,composite);self:_finish(uid)
  if not resolved then return fail(why)end
  if not self.Plots:Owns(uid,admission.PlotId,admission.Generation)then return fail('StalePlot')end
  data=self.Store:ReadOwnerActionProof(uid,key);if not data then return fail('ProfileUnavailable')end;prior=data.Receipt
 end
	if prior then
		if not P.ValidReceipt(prior,data.Revision)then return fail('InvalidHistory')end
		if prior.Fingerprint~=composite then return fail('TransactionConflict') end
		return {Ok=true,Generation=admission.Generation,Sequence=seq,RequestId=id,Revision=prior.Revision,Result=P.Copy(prior.Result),State=self:GetOwnerState(uid),Replayed=true}
	end
	-- Keep the exact historical receipt path above for closed V2 requests.
	-- Fresh retired actions never reach authorization, datastore mutation,
	-- proximity lease consumption or a client-selected slot.
	if Gear.IsRetiredAction(action)then return fail('FixedLoadout')end
 if data.SchemaVersion==C.ConstructionSchemaVersion and (action=='BuyRoom'or action=='BuyTank'or action=='RemoveTank')then return fail('GranularConstructionRequired')end
 if action=='BuyConstructionPiece'and (data.SchemaVersion~=C.ConstructionSchemaVersion or not self.ConstructionDomain or not self.ConstructionRuntime)then return fail('GranularConstructionUnavailable')end
	if self.CrashPending[uid]or self.CrashIntent[uid] then return fail('CrashSettlementPending')end
	if blocksOwnerDuringCrash(data.CrashRecovery,action) then return fail('CrashRecoveryRequired')end
	if seq<data.NextSequence then return fail('StaleSequence') end
	if seq~=data.NextSequence then return fail('SequenceMismatch') end
	if not safeFlag(self.AuthorizeOwner,uid,action,raw,admission) then return fail('OwnerInteractionRequired') end
	if (fleetActions[action] or action=='ResolveCrash'or action=='BuyConstructionPiece') and not safeFlag(self.IsDocked,uid,admission.Generation) then return fail('DockRequired') end
 if action=='ResolveCrash'then
  local escrow=data.CrashRecovery
  if type(escrow)~='table'or escrow.EscrowId~=raw.EscrowId or (raw.Choice~='Recover'and raw.Choice~='Leave')then return fail('NoCrashRecovery')end
  self.CrashDecisions[uid]={Generation=admission.Generation,EscrowId=escrow.EscrowId,ExpeditionId=escrow.ExpeditionId,
   Choice=raw.Choice,Sequence=seq,RequestId=id,Key=key,Fingerprint=composite}
 end
	self.InFlight[uid]=if fleetActions[action] then 'Fleet' else true
	local payload=P.Copy(raw)
 local authority=nil
 if action=='BuyConstructionPiece'then
  -- Genuine server-native binding check may yield. Never consume a piece or
  -- wallet from a client assertion; recheck admission, lease, physical
  -- interaction and current revision/sequence after the verifier returns.
  local ok,ready=pcall(self.ConstructionRuntime.CanPurchase,self.ConstructionRuntime,uid,admission,raw.PieceId,data.Revision)
  if not ok or ready~=true then self:_finish(uid);return fail('ConstructionPieceUnavailable')end
  if not self.Plots:Owns(uid,admission.PlotId,admission.Generation)or not self.Store:HasActiveLease(uid)then self:_finish(uid);return fail('StalePlot')end
  local fresh=self.Store:ReadOwnerActionProof(uid)
  if not fresh or fresh.Revision~=data.Revision or fresh.NextSequence~=seq then self:_finish(uid);return fail('StaleConstructionRevision')end
  if fresh.CrashRecovery or self.CrashPending[uid]or self.CrashIntent[uid]then self:_finish(uid);return fail('CrashRecoveryRequired')end
  if not safeFlag(self.AuthorizeOwner,uid,action,raw,admission)or not safeFlag(self.IsDocked,uid,admission.Generation)then self:_finish(uid);return fail('OwnerInteractionRequired')end
  authority={ConstructionDomain=self.ConstructionDomain,ConstructionPieceVerified=true}
 end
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
  local fresh=self.Store:ReadOwnerActionProof(uid)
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
	end,if fleetActions[action] then 'Fleet' else nil,false)
	self:_finish(uid)
	if not ok then
  if action=='ResolveCrash'and not retryable(result)then
   local d=self.CrashDecisions[uid];if d and d.Key==key and d.Fingerprint==composite then self.CrashDecisions[uid]=nil end
  end
  return fail(result)
 end
	return {Ok=true,Generation=admission.Generation,Sequence=seq,RequestId=id,Revision=result.Revision,Result=result,State=self:GetOwnerState(uid)}
end
function A:_serverTransaction(uid,generation,receiptId,kind,args,mutation,requireContext)
 local admission=self:GetAdmission(uid)
 if not admission or generation~=admission.Generation then return false,'StalePlot'end
 if not self.Store:HasActiveLease(uid)then return false,'ProfileUnavailable'end
 if not P.Id(receiptId)or #receiptId>88 then return false,'InvalidReceipt'end
 local fp=fingerprint(kind,args);if not fp then return false,'InvalidReceipt'end
 local key='server:'..receiptId;local liveKey=tostring(uid)..':'..receiptId
 -- Durable match precedes cache allocation/capacity and mutable context.
 local prior=self.Store:ReadReceipt(uid,key)
 if prior then if prior.Fingerprint~=fp then return false,'TransactionConflict'end;return true,P.Copy(prior.Result)end
 local known=self.ServerReceipts[liveKey]
 if known then
  if known.Fingerprint~=fp then return false,'TransactionConflict'end
  if known.Receipt then return true,P.Copy(known.Receipt)end
 end
 if self.InFlight[uid]then return false,'ProfileBusy'end
 if not self.Store:HasActiveLease(uid)then return false,'ProfileUnavailable'end
 if requireContext and not requireContext()then return false,'InvalidServerContext'end
 self:_pruneRegistries(self.ServerReceiptCount>=RECEIPT_LIMIT)
 known=self.ServerReceipts[liveKey]
 self.InFlight[uid]=true
 local ok,result=self.Store:Transact(uid,key,fp,function(profile,now)
  local success,value=mutation(profile,now);if success then value.ReceiptId=receiptId end;return success,value
 end,if kind=='Unload' or kind=='CrashCargo' then 'Settlement' else nil,false)
 -- Only real confirmed receipts or the actual unique pending write
 -- warrant a retry cache entry. No rejected/spurious queue request grows
 -- the registry. Settlement never rejects because history is full.
 if ok or self.Store:HasPendingTransaction(uid,key,fp)then
  if not known then
   if self.ServerReceiptCount<RECEIPT_LIMIT or not ok then
    known={Owner=uid,Generation=generation,Kind=kind,Key=key,Fingerprint=fp,ExpeditionId=args.ExpeditionId,At=self.Clock()}
    self.ServerReceipts[liveKey]=known;self.ServerReceiptCount+=1
   end
  end
  if known and ok then known.Receipt=P.Copy(result);known.At=self.Clock()end
 elseif known then self:_dropReceipt(liveKey)end
 self:_finish(uid);return ok,result
end
-- Server-only current installed-construction commission. No owner remote maps
-- here. Deterministic receipt ID permits exact durable retry after lost ACK.
function A:CommissionConstruction(uid,generation,expectedRevision)
 local admission=self:GetAdmission(uid);if not admission or admission.Generation~=generation then return false,'StalePlot'end
 if not self.ConstructionDomain or not self.ConstructionRuntime or not P.Int(expectedRevision,0,1e12)then return false,'GranularConstructionUnavailable'end
 local receiptId='construction/'..generation..'/'..expectedRevision;local key='server:'..receiptId
 local function prior()
  local saved=self.Store:ReadReceipt(uid,key);if saved then
   local r=saved.Result;if type(r)=='table'and r.Action=='CommissionConstruction'and r.InstalledRevision==expectedRevision and r.ReceiptId==receiptId then return true,P.Copy(r)end
   return false,'TransactionConflict'
  end
  return nil,nil
 end
 local has,result=prior();if has~=nil then return has,result end
 if self.InFlight[uid]or not self.Store:HasActiveLease(uid)then return false,'ProfileBusy'end
 local known=self.ServerReceipts[tostring(uid)..':'..receiptId]
 if known and self.Store:HasPendingTransaction(uid,key,known.Fingerprint)then
  self.InFlight[uid]=true;local ok,why=self.Store:ResolveMatchingPending(uid,key,known.Fingerprint);self:_finish(uid);if not ok then return false,why end
  has,result=prior();if has~=nil then return has,result end
 end
 local p=self.Store:ReadOwnerActionProof(uid);if not p or p.Revision~=expectedRevision or p.SchemaVersion~=C.ConstructionSchemaVersion then return false,'StaleInstalledRevision'end
 if p.CrashRecovery or self.CrashPending[uid]or self.CrashIntent[uid]then return false,'CrashRecoveryRequired'end
 self.InFlight[uid]=true;local ok,proof=pcall(self.ConstructionRuntime.ReadCommissionProof,self.ConstructionRuntime,uid,admission,expectedRevision);self:_finish(uid)
 if not ok or not self.ConstructionDomain:ValidateProofShape(proof)or proof.OwnerUserId~=uid or proof.Generation~=generation or proof.PlotId~=admission.PlotId or proof.Revision~=expectedRevision then return false,'ActualReadinessProofRequired'end
 if not self.Plots:Owns(uid,admission.PlotId,generation)or not self.Store:HasActiveLease(uid)then return false,'StalePlot'end
 local args=self.ConstructionDomain:ProofFingerprint(proof)
 return self:_serverTransaction(uid,generation,receiptId,'CommissionConstruction',args,function(profile,now)
  if profile.Revision~=expectedRevision then return false,'StaleInstalledRevision'end
  local worked,value=R.CommissionConstruction(profile,proof,now,self.ConstructionDomain);if worked then value.InstalledRevision=expectedRevision end;return worked,value
 end,function()return not self.CrashPending[uid]and not self.CrashIntent[uid]end)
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
 local saved=profile.Receipts['server:'..receiptId]
 if saved then if saved.Fingerprint~=fp then return false,'TransactionConflict'end;return true,P.Copy(saved.Result)end
 local claim=self.Claims[receiptId]
 if claim then
  if claim.Owner~=uid or claim.Fingerprint~=fp then return false,'TargetClaimed'end
  if claim.Receipt then return true,P.Copy(claim.Receipt)end
 else
  self:_pruneRegistries(self.ClaimCount>=CLAIM_LIMIT)
  if self.ClaimCount>=CLAIM_LIMIT then return false,'CaptureRegistryFull'end
  claim={Owner=uid,Generation=generation,Fingerprint=fp,ExpeditionId=expeditionId,At=self.Clock()};self.Claims[receiptId]=claim;self.ClaimCount+=1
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
  if self.RequireCaptureProof and not settlingCrash and not settlingRetrieved then active=false end
  if not active and not settlingCrash and not settlingRetrieved then self:_dropClaim(receiptId);return false,'InvalidServerContext'end
  claim.Authorized=true
 end
 local ok,result=self:_serverTransaction(uid,generation,receiptId,'Capture',args,function(p,now)return R.SecureSpecimen(p,speciesId,sizeClass,frameId,schoolCount,quality,now,schoolSizes,expeditionId)end,nil)
 if ok then claim.Receipt=P.Copy(result);claim.At=self.Clock()
 elseif not retryable(result)then self:_dropClaim(receiptId)end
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
 local ok,result=self:_serverTransaction(uid,generation,receiptId,'Unload',{ExpeditionId=expeditionId},function(p,now)return R.Unload(p,now,expeditionId)end,function()return safeFlag(self.IsDocked,uid,generation) and (expeditionId==nil or not self.VerifyExpedition or safeFlag(self.VerifyExpedition,uid,generation,expeditionId))end)
 if ok and expeditionId then self:_retireExpedition(uid,expeditionId)end
 return ok,result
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
 if ok then self.CrashPending[uid]=nil;self.CrashIntent[uid]=nil;self:_retireExpedition(uid,expeditionId)end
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
	return self:_serverTransaction(uid,generation,receiptId,'Milestone',args,function(p,now) return R.Milestone(p,kind,value,now) end,
  if type(self.VerifyMilestone)=='function'then function()return safeFlag(self.VerifyMilestone,uid,generation,receiptId,kind,value)end else nil)
end
function A:Checkpoint(uid)
	if not self:GetAdmission(uid) then return false,'StalePlot' end
	if self.InFlight[uid] then return false,'ProfileBusy' end
	self.InFlight[uid]=true; local ok,value=self.Store:Checkpoint(uid); self:_finish(uid); return ok,value
end
return A
