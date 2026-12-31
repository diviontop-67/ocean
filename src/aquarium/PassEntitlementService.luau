--!nonstrict
-- Server-only, admission-scoped pass verifier. No durable ownership, no grant
-- from a purchase-finished boolean, no client entitlement assertions, and no
-- Marketplace calls in DataStore UpdateAsync transforms. Every earning action
-- must use CheckOwned/GetMoneyEntitlement outside its transaction; Snapshot is
-- strictly a last-observed display state, not a permission or money multiplier.
local Catalog=if script and script.Parent then require(game:GetService("ReplicatedStorage"):WaitForChild("AquariumShared"):WaitForChild("MonetizationCatalog")) else require("./MonetizationCatalog")
local E={};E.__index=E
local function integer(v,lo,hi)return type(v)=="number" and v>=lo and v<=hi and v==math.floor(v)end
local function token(v,limit)return type(v)=="string" and #v>=1 and #v<=limit end
local function exactPlayerUid(player,uid)
 local ok,value=pcall(function()return player.UserId end)
 return ok and integer(value,1,9007199254740991) and value==uid
end
local function safeClock(clock)
 local ok,v=pcall(clock)
 return if ok and type(v)=="number" and v==v and v>=0 and v<=1e12 then v else nil
end
local function safeBool(fn,...)
 local ok,v=pcall(fn,...);return ok and v==true
end
function E.new(opts)
 assert(type(opts)=="table" and type(opts.Clock)=="function" and type(opts.GetCurrentPlayer)=="function"
  and type(opts.IsAdmissionCurrent)=="function","Exact server player and admission validators mandatory")
 local supplied=if opts.ConfiguredIds~=nil then opts.ConfiguredIds else Catalog.ConfiguredIds
 local ids,why=Catalog.ValidateConfiguredIds(supplied)
 -- Configuration errors are fail-closed without blocking the free game.
 local invalid=ids==nil
 return setmetatable({
  Marketplace=opts.MarketplaceService,Clock=opts.Clock,GetCurrentPlayer=opts.GetCurrentPlayer,
  IsAdmissionCurrent=opts.IsAdmissionCurrent,OnChanged=opts.OnChanged,
  GamePassInfoType=opts.GamePassInfoType,ConfiguredIds=ids or table.freeze({}),
  ConfigurationError=if invalid then why else nil,PlatformDisabled=opts.PlatformDisabled==true,
  Admissions={},Destroyed=false,RevisionCounter=0,
 },E)
end
function E:_id(key)
 if self.PlatformDisabled then return nil end
 return Catalog.GetConfiguredId(key,self.ConfiguredIds)
end
function E:_matches(a,uid,generation,worldId,plotId)
 return a~=nil and a.Uid==uid and a.Generation==generation and a.WorldSessionId==worldId and a.PlotId==plotId
end
function E:_current(a)
 if self.Destroyed or not a or self.Admissions[a.Uid]~=a then return false end
 local ok,p=pcall(self.GetCurrentPlayer,a.Uid)
 return ok and p==a.Player and safeBool(self.IsAdmissionCurrent,a.Uid,a.Generation,a.WorldSessionId,a.Player,a.PlotId)
end
function E:_notify(a)
 if type(self.OnChanged)~="function" or not self:_current(a) then return end
 -- Trusted sync sink only, never receives a Player instance or authorization proof.
 pcall(self.OnChanged,a.Uid,a.Generation,a.WorldSessionId,self:Snapshot(a.Uid,a.Generation))
end
function E:_changed(a)
 -- A transient vehicle/lease recovery can re-admit the exact same plot,
 -- generation and player. Do not reset the public ordering epoch in that
 -- case: delayed old snapshots must lose to the newly admitted record.
 self.RevisionCounter+=1;a.Revision=self.RevisionCounter;self:_notify(a)
end
function E:Admit(player,uid,generation,worldId,plotId)
 if self.Destroyed or player==nil or not integer(uid,1,9007199254740991) or not integer(generation,1,1e12)
  or not token(worldId,128) or not token(plotId,64) then return false,"InvalidAdmission"end
 local ok,p=pcall(self.GetCurrentPlayer,uid)
 if not ok or p~=player or not safeBool(self.IsAdmissionCurrent,uid,generation,worldId,player,plotId) then return false,"StaleAdmission"end
 local old=self.Admissions[uid]
 if self:_matches(old,uid,generation,worldId,plotId) and old.Player==player then return true,"Ok"end
 local a={Uid=uid,Player=player,Generation=generation,WorldSessionId=worldId,PlotId=plotId,Rows={},Revision=0}
 for _,key in ipairs(Catalog.Order)do
  a.Rows[key]={Status=if self:_id(key)then "Unverified"else "Disabled",Revision=0,Checking=false}
 end
 self.Admissions[uid]=a
 self:_changed(a)
 return true,"Ok"
end
function E:Remove(uid,generation,worldId,plotId)
 local a=self.Admissions[uid]
 if not self:_matches(a,uid,generation,worldId,plotId)then return false,"StaleAdmission"end
 self.Admissions[uid]=nil
 return true,"Ok"
end
function E:Snapshot(uid,generation)
 local a=self.Admissions[uid]
 if not a or a.Generation~=generation or not self:_current(a)then return nil end
 local offers={}
 for _,key in ipairs(Catalog.Order)do
  local d=Catalog.Get(key);local row=a.Rows[key];local id=self:_id(key)
  local status=if id then (if row.Checking then "Unverified"else row.Status)else "Disabled"
  local multiplier=if key~="DoubleMoney" then nil elseif status=="Owned"then 2 elseif status=="Disabled"or status=="NotOwned"then 1 else nil
  offers[key]={
   Key=key,Name=d.Name,Description=d.Description,Kind=d.Kind,Icon=d.Icon,
   Status=status,PassId=id,Multiplier=multiplier,CheckedAt=if row.Checking then nil else row.CheckedAt,Checking=row.Checking==true,
   TrialActive=row.TrialActive==true,
   CanPrompt=id~=nil and status=="NotOwned"and row.TrialActive~=true and not row.Checking,
  }
 end
 return {SchemaVersion=1,OwnerUserId=uid,Generation=generation,WorldSessionId=a.WorldSessionId,PlotId=a.PlotId,Revision=a.Revision,Offers=offers}
end
function E:GetMoneyStatus(uid,generation)
 local snap=self:Snapshot(uid,generation)
 return snap and snap.Offers.DoubleMoney or nil
end
function E:CheckOwned(uid,generation,key)
 local id=self:_id(key)
 if not id then return "Disabled"end
 local a=self.Admissions[uid]
 if not a or a.Generation~=generation or not self:_current(a)then return "Unavailable"end
 local row=a.Rows[key]
 if not row or row.Checking then return "Unavailable"end
 local start=safeClock(self.Clock)
 if not start or not exactPlayerUid(a.Player,uid) then
  row.Revision+=1;row.Status="Unavailable";row.CheckedAt=nil;row.TrialActive=false;self:_changed(a)
  return "Unavailable"
 end
 row.Revision+=1
 local rev=row.Revision
 row.Checking=true;self:_changed(a)
 -- Current Roblox pass guide (free trials) requires explicit permanent Owned.
 -- UserOwnsGamePassAsync can be true during a trial and must NEVER be fallback.
 local ok,proof=pcall(function()
  return self.Marketplace:GetPassOwnershipAsync(a.Player,id)
 end)
 local checked=safeClock(self.Clock)
 if row.Revision~=rev then return "Unavailable"end
 row.Checking=false
 if not self:_current(a) or not exactPlayerUid(a.Player,uid) then
  row.Status="Unavailable";row.TrialActive=false;row.CheckedAt=nil
  return "Unavailable"
 end
 local status="Unavailable";local trial=false
 if ok and type(proof)=="table" and type(proof.Owned)=="boolean" and type(proof.Active)=="boolean"
  and checked~=nil and checked>=start and checked-start<=15 then
  if proof.Owned==true and proof.Active==true then status="Owned"
  else status="NotOwned";trial=proof.Owned==false and proof.Active==true end
 end
 row.Status=status;row.TrialActive=trial;row.CheckedAt=if status~="Unavailable"then checked else nil
 self:_changed(a)
 return status
end
function E:GetMoneyEntitlement(uid,admission)
 if not self:_id("DoubleMoney")then return "Disabled"end
 if type(admission)~="table"then return "Unavailable"end
 local a=self.Admissions[uid]
 if not a or a.Generation~=admission.Generation or a.PlotId~=admission.PlotId
  or (admission.UserId~=nil and admission.UserId~=uid) then return "Unavailable"end
 return self:CheckOwned(uid,a.Generation,"DoubleMoney")
end
-- Only called from a verified server marketplace signal. The signal's true
-- boolean can also represent a trial activation. Invalidate old display and
-- query permanent ownership again; a stale in-flight proof is ignored.
function E:OnPurchaseFinished(player,passId,purchased)
 if purchased~=true or not Catalog.ValidPassId(passId) then return false,"Ignored"end
 local ok,uid=pcall(function()return player.UserId end)
 if not ok or not integer(uid,1,9007199254740991) then return false,"Ignored"end
 local a=self.Admissions[uid]
 if not a or a.Player~=player or not self:_current(a) then return false,"StaleAdmission"end
 local key=nil
 for _,k in ipairs(Catalog.Order)do if self:_id(k)==passId then key=k;break end end
 if not key then return false,"Ignored"end
 local row=a.Rows[key]
 row.Revision+=1;row.Checking=false;row.Status="Unverified";row.CheckedAt=nil;row.TrialActive=false
 self:_changed(a)
 return true,self:CheckOwned(uid,a.Generation,key)
end
-- Optional Shop request preflight. No platform prompt here. The wrapper must
-- still match the explicit local request, validate the fresh real local price,
-- and drop the permit if the menu closes or the admission changes.
function E:AuthorizePrompt(uid,generation,worldId,key,player)
 local id=self:_id(key)
 if not id then return false,nil,"Disabled"end
 local a=self.Admissions[uid]
 if not a or a.Generation~=generation or a.WorldSessionId~=worldId or a.Player~=player or not self:_current(a)
  or not exactPlayerUid(player,uid)then return false,nil,"StaleAdmission"end
 local status=self:CheckOwned(uid,generation,key)
 if status~="NotOwned"then return false,nil,status end
 if not self:_current(a) or not exactPlayerUid(player,uid)then return false,nil,"StaleAdmission"end
 local row=a.Rows[key]
 if row.TrialActive or row.Checking then return false,nil,if row.TrialActive then "TrialActive"else "Unavailable"end
 local revision=row.Revision
 local started=safeClock(self.Clock)
 if not started or self.GamePassInfoType==nil then return false,nil,"Unavailable"end
 row.Checking=true;self:_changed(a)
 local ok,info=pcall(function()
  return self.Marketplace:GetProductInfoAsync(id,self.GamePassInfoType)
 end)
 local ended=safeClock(self.Clock)
 if row.Revision~=revision then return false,nil,"StaleOffer"end
 row.Checking=false
 if not self:_current(a) or not exactPlayerUid(player,uid) then return false,nil,"StaleAdmission"end
 self:_changed(a)
 if not ended or ended<started or ended-started>15 or not ok or type(info)~="table"
  or type(info.IsForSale)~="boolean"or (info.TargetId~=nil and info.TargetId~=id)then return false,nil,"Unavailable"end
 if info.IsForSale~=true then return false,nil,"NotForSale"end
 if row.Status~="NotOwned"or row.TrialActive then return false,nil,"StaleOffer"end
 -- Do not publish server/global PriceInRobux; the player validates local price.
 return true,id,"Ok"
end
function E:Destroy()
 self.Destroyed=true;table.clear(self.Admissions)
end
return table.freeze(E)
