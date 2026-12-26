--!nonstrict
-- Server-only ephemeral interaction, never persisted in the player's profile.
-- An NPC open is only a scoped permission to access its menu. A mutation
-- must also pass the existing durable economy, ownership, balance and epoch
-- checks and current physical proximity. The client cannot grant itself a
-- lease, move a marker, fabricate a context or choose another plot's vendor.
local Merchant=if script and script.Parent then require(game:GetService("ReplicatedStorage"):WaitForChild("AquariumShared"):WaitForChild("MerchantCatalog"))else require("./MerchantCatalog")
local S={};S.__index=S
local function finite(n)return type(n)=="number"and n==n and math.abs(n)<math.huge end
local function uidValid(uid)return finite(uid)and uid>0 and uid<9007199254740992 and uid%1==0 end
local function genValid(gen)return finite(gen)and gen>=1 and gen<=1e12 and gen%1==0 end
local function plotValid(id)return type(id)=="string"and (id:match("^Plot0[1-9]$")~=nil or id=="Plot10")end
local function associated(uid,gen,ctx)return uidValid(uid)and genValid(gen)and type(ctx)=="table"and ctx.Generation==gen and ctx.OwnerUserId==uid and plotValid(ctx.PlotId)end
local function bump(e)e.Revision+=1 end
function S.new(opts)
 opts=opts or {};assert(type(opts.Now)=="function","Merchant service requires trusted server clock")
 local duration=opts.Duration or 90;assert(finite(duration)and duration>=10 and duration<=180,"Invalid merchant session duration")
 return setmetatable({Now=opts.Now,Duration=duration,Entries={},LastTime=nil},S)
end
function S:_clock()
 local ok,now=pcall(self.Now)
 if not ok or not finite(now)or now<0 then return nil end
 if self.LastTime and now<self.LastTime then now=self.LastTime end
 self.LastTime=now;return now
end
local function revoke(e)
 if e.ActiveMerchantId~=nil or e.ExpiresAt~=nil then e.ActiveMerchantId=nil;e.ExpiresAt=nil;bump(e)end
end
-- The trusted context is rebuilt on the server on every open, snapshot and
-- mutation. A stale client generation cannot invalidate a current valid
-- lease; only a matching actual current admission can replace it.
function S:_refresh(uid,gen,ctx,now)
 if not associated(uid,gen,ctx)then return nil end
 local e=self.Entries[uid]
 if not e or e.Generation~=gen or e.PlotId~=ctx.PlotId then e={Generation=gen,PlotId=ctx.PlotId,Revision=0};self.Entries[uid]=e end
 local near=nil
 if now and Merchant.IsMerchant(ctx.NearMerchantId)and Merchant.CanInteract(ctx.NearMerchantId,ctx)then near=ctx.NearMerchantId end
 if e.NearMerchantId~=near then e.NearMerchantId=near;bump(e)end
 if not now or (e.ActiveMerchantId and (near~=e.ActiveMerchantId or not finite(e.ExpiresAt)or now>=e.ExpiresAt))then revoke(e)end
 return e
end
function S:Open(uid,gen,id,ctx)
 if not associated(uid,gen,ctx)then return false,"StalePlot"end
 if not Merchant.IsMerchant(id)then return false,"InvalidMerchant"end
 local now=self:_clock();local e=self:_refresh(uid,gen,ctx,now)
 if not e or not now then return false,"MerchantUnavailable"end
 local allowed,reason=Merchant.CanInteract(id,ctx);if not allowed then return false,reason end
 e.ActiveMerchantId=id;e.ExpiresAt=now+self.Duration;bump(e)
 return true,"Ok"
end
function S:Authorize(uid,gen,action,ctx)
 local merchant=Merchant.RequiredMerchant(action)
 if not merchant then return false end
 local now=self:_clock();local e=self:_refresh(uid,gen,ctx,now)
 if not now or not e or e.ActiveMerchantId~=merchant or e.NearMerchantId~=merchant or not finite(e.ExpiresAt)or now>=e.ExpiresAt then return false end
 -- Authorized near-merchant activity extends the inactivity window. Merely
 -- standing nearby / requesting snapshots never opens or renews it.
 local expire=now+self.Duration
 if expire~=e.ExpiresAt then e.ExpiresAt=expire;bump(e)end
 return true
end
function S:Snapshot(uid,gen,ctx)
 local now=self:_clock();local e=self:_refresh(uid,gen,ctx,now)
 if not e then return {Generation=(if genValid(gen)then gen else 0),Revision=0}end
 -- No reference to private internal lease records reaches a client.
 return {Generation=e.Generation,PlotId=e.PlotId,Revision=e.Revision,NearMerchantId=e.NearMerchantId,ActiveMerchantId=e.ActiveMerchantId,MerchantExpiresAt=e.ExpiresAt}
end
function S:Close(uid,gen)
 if not uidValid(uid)or not genValid(gen)then return false end
 local e=self.Entries[uid];if not e or e.Generation~=gen then return false end
 revoke(e);return true
end
function S:Remove(uid)
 if not uidValid(uid)then return false end
 local had=self.Entries[uid]~=nil;self.Entries[uid]=nil;return had
end
return S
