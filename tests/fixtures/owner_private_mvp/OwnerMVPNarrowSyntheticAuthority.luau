-- Private test-only facade for the exact existing benign aquarium data rules.
-- This is not AquariumService, not production authority, not an alternative
-- gameplay service. No unrelated action, remote, platform store, or startup.
local M={SyntheticFixtureOnly=true,NativeActivationAllowed=false}
local SYNTHETIC_UID=902001
local fields={BuyConstructionPiece={PieceId=true},Exhibit={SpecimenId=true,TankId=true},Sell={SpecimenId=true,Confirm=true},CollectIncome={}}
local cmdFields={Action=true,Payload=true,Generation=true,Sequence=true,RequestId=true}
local function keysMatch(t,schema)
 if type(t)~='table' or getmetatable(t)~=nil then return false end
 for k in pairs(t)do if not schema[k]then return false end end
 return true
end
local function fingerprint(action,args)
 local order={};for k,v in pairs(args)do
  if type(k)~='string' or #k>32 or (type(v)~='string'and type(v)~='number'and type(v)~='boolean')then return nil end
  if type(v)=='string'and(#v>100 or utf8.len(v)==nil)then return nil end
  if type(v)=='number'and(v~=v or math.abs(v)>1e12)then return nil end
  order[#order+1]=k
 end;table.sort(order);local parts={action}
 for _,k in ipairs(order)do local v=args[k];local str=tostring(v);parts[#parts+1]=k..'='..type(v)..':'..#str..':'..str end
 return table.concat(parts,'|')
end
local function flag(fn,...)
 local ok,value=pcall(fn,...);return ok and value==true
end
function M.ForPrivateSyntheticFixtureOnly(deps)
 local P,R,Slots=assert(deps.Profile),assert(deps.Rules),assert(deps.PlotRegistry)
 local Service={SyntheticFixtureOnly=true,NativeActivationAllowed=false}
 function Service.new(opts)
  assert(opts.IsolatedSyntheticTestConfirmed==true and opts.NativeActivationAllowed==false,'PrivateSyntheticOnly')
  local store,rt=assert(opts.Store),assert(opts.ConstructionRuntime);local domain=assert(store.ConstructionDomain)
  assert(type(opts.Clock)=='function'and type(opts.AuthorizeOwner)=='function'and type(opts.IsDocked)=='function'and opts.Capacity==2)
  local self={Plots=Slots.new(2),AuthorizeOwner=opts.AuthorizeOwner,IsDocked=opts.IsDocked,Admitted=nil,Busy=false}
  function self:GetAdmission(uid)
   if uid~=SYNTHETIC_UID then return nil end;local a=self.Plots:GetAdmission(uid);return if a and self.Admitted and a.Generation==self.Admitted.Generation and store:HasActiveLease(uid) then a else nil
  end
  function self:Admit(uid)
   if uid~=SYNTHETIC_UID then return false,'SyntheticUserOnly'end
   if not flag(rt.IsReady,rt)then return false,'ConstructionWorldUnavailable'end
   if self.Admitted or self.Busy then return false,'AlreadyAdmitted'end
   local ok,s=self.Plots:Reserve(uid);if not ok then return false,s end
   if s.PlotId~='Plot02' then self.Plots:Release(uid,s.Generation);return false,'WrongSyntheticPlot'end
   self.Busy=true;local acquired,why=store:Acquire(uid);self.Busy=false
   if not acquired then self.Plots:Release(uid,s.Generation);return false,why end
   local active,a=self.Plots:Activate(uid,s.Generation);if not active then store:Release(uid);return false,a end
   self.Admitted=a;return true,a
  end
  function self:Release(uid,generation)
   local a=self:GetAdmission(uid);if not a or a.Generation~=generation or self.Busy then return false,'StalePlot'end
   self.Admitted=nil;self.Plots:Release(uid,generation);self.Busy=true;local ok,why=store:Release(uid);self.Busy=false;return ok,why
  end
  function self:GetOwnerState(uid)
   local a=self:GetAdmission(uid);if not a then return nil end
   local v=store:View(uid);if not v then return nil end;v.PlotId=a.PlotId;v.Generation=a.Generation
   if v.Aquarium.ConstructionView then v.Aquarium.ConstructionView.NativeReady=false end
   -- Fixtures use the real existing disabled-money-benefit baseline only.
   for _,row in pairs(v.Specimens)do if row.Sellable and row.SaleCoins and(row.Location=='Exhibited'or row.Location=='Stored')then row.SalePreviewCoins=row.SaleCoins end end
   return v
  end
  function self:GetPublicPlot(plotId)
   local slot=self.Plots:GetPlot(plotId);if not slot then return nil end
   local pub={PlotId=plotId,Generation=slot.Generation,Revision=0,Occupied=slot.Ready==true}
   if not slot.Ready or slot.UserId~=SYNTHETIC_UID then return pub end
   local a=self:GetAdmission(slot.UserId);local row=store:PublicView(slot.UserId,opts.Clock())
   if not a or not row then pub.Loading=true;return pub end
   if not flag(rt.IsPublicReady,rt,slot.UserId,a,row.Revision)then row.Rooms={};row.Tanks={};row.Decorations={};row.Featured=nil;row.VisitorsPerMin=0;row.VisibleVisitorTarget=0;row.Prestige=0 end
   for k,v in pairs(row)do pub[k]=v end
   return pub
  end
  function self:ApplyOwner(uid,c)
   local function fail(reason)return {Ok=false,Reason=reason}end
   if uid~=SYNTHETIC_UID or not keysMatch(c,cmdFields)or type(c.Action)~='string'or not fields[c.Action]or not keysMatch(c.Payload,fields[c.Action])or not P.Int(c.Generation,0,1e12)or not P.Int(c.Sequence,1,1e12)or not P.Id(c.RequestId)or #c.RequestId>64 then return fail('BadRequest')end
   local a=self:GetAdmission(uid);if not a or c.Generation~=a.Generation then return fail('StalePlot')end
   if self.Busy then return fail('ProfileBusy')end
   local raw=P.Copy(c.Payload);local fp=fingerprint(c.Action,raw);if not fp then return fail('BadPayload')end
   local key='owner:'..c.Sequence;local composite=c.RequestId..'|'..fp
   local data=store:ReadOwnerActionProof(uid,key);if not data then return fail('ProfileUnavailable')end
   if data.Receipt then
    if not P.ValidReceipt(data.Receipt,data.Revision)or data.Receipt.Fingerprint~=composite then return fail('TransactionConflict')end
    return {Ok=true,Replayed=true,Result=P.Copy(data.Receipt.Result)}
   end
   if data.NextSequence~=c.Sequence or data.CrashRecovery then return fail('SequenceMismatch')end
   if not flag(self.AuthorizeOwner,uid,c.Action,raw,a)then return fail('SyntheticInteractionRequired')end
   local authority={MoneyMultiplier=1,MoneyBenefitStatus='Disabled',BaseOnlyConfirmed=false}
   if c.Action=='BuyConstructionPiece'then
    if not flag(self.IsDocked,uid,a.Generation)or not flag(rt.CanPurchase,rt,uid,a,raw.PieceId,data.Revision)then return fail('SyntheticPurchaseUnavailable')end
    local fresh=store:ReadOwnerActionProof(uid);if not self:GetAdmission(uid)or not fresh or fresh.Revision~=data.Revision or fresh.NextSequence~=c.Sequence or not flag(self.AuthorizeOwner,uid,c.Action,raw,a)then return fail('StaleConstructionRevision')end
    authority={ConstructionDomain=domain,ConstructionPieceVerified=true}
   end
   self.Busy=true
   local ok,result=store:Transact(uid,key,composite,function(p,now)
    if p.NextSequence~=c.Sequence or p.Revision~=data.Revision then return false,'SequenceMismatch'end
    local accepted,value=R.ApplyOwner(p,c.Action,raw,now,authority);if not accepted then return false,value end
    p.NextSequence+=1;value.Sequence=c.Sequence;value.RequestId=c.RequestId;return true,value
   end,nil,false)
   self.Busy=false
   return if ok then {Ok=true,Result=result} else fail(result)
  end
  function self:CommissionConstruction(uid,generation,rev)
   local a=self:GetAdmission(uid);if not a or a.Generation~=generation or self.Busy or not P.Int(rev,0,1e12)then return false,'StalePlot'end
   local id='construction/'..generation..'/'..rev;local key='server:'..id;local prior=store:ReadReceipt(uid,key)
   if prior then if prior.Result.ReceiptId==id and prior.Result.InstalledRevision==rev then return true,P.Copy(prior.Result)end;return false,'TransactionConflict'end
   local current=store:ReadOwnerActionProof(uid);if not current or current.Revision~=rev or current.CrashRecovery then return false,'StaleInstalledRevision'end
   local called,proof=pcall(rt.ReadCommissionProof,rt,uid,a,rev)
   if not called or not domain:ValidateProofShape(proof)or proof.OwnerUserId~=uid or proof.Generation~=generation or proof.PlotId~=a.PlotId or proof.Revision~=rev then return false,'SyntheticProofRequired'end
   local fp=fingerprint('CommissionConstruction',domain:ProofFingerprint(proof));if not fp then return false,'InvalidReceipt'end
   if not self:GetAdmission(uid)then return false,'StalePlot'end
   self.Busy=true;local ok,result=store:Transact(uid,key,fp,function(p,now)
    if p.Revision~=rev then return false,'StaleInstalledRevision'end
    local accepted,value=R.CommissionConstruction(p,proof,now,domain);if accepted then value.InstalledRevision=rev;value.ReceiptId=id end;return accepted,value
   end,nil,false);self.Busy=false;return ok,result
  end
  function self:Checkpoint(uid)
   if not self:GetAdmission(uid)or self.Busy then return false,'StalePlot'end
   self.Busy=true;local ok,result=store:Checkpoint(uid);self.Busy=false;return ok,result
  end
  return self
 end
 return table.freeze(Service)
end
return table.freeze(M)
