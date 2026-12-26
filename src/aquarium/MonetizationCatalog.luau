--!nonstrict
-- Public presentation catalog, never an entitlement or platform purchase grant.
-- No Roblox IDs or price assumptions are supplied with the project. A publisher
-- may explicitly configure an experience-owned pass only after native verify.
local M={}
M.Order=table.freeze({"DoubleMoney"})
M.Status=table.freeze({
 Disabled="Disabled",Unverified="Unverified",Owned="Owned",NotOwned="NotOwned",
 Unavailable="Unavailable",
})
M.ConfiguredIds=table.freeze({}) -- Intentionally inert; no paid pass published.
M.Definitions=table.freeze({
 DoubleMoney=table.freeze({
  Key="DoubleMoney",Name="2× Money",Kind="PermanentPass",
  Description="Double ordinary fish sales and aquarium register cashouts while verified owned. Visitor accrual stays at the ordinary rate. No upfront Coins or bonus to rewards, refunds, Research Stars or XP.",
  Icon="PassDoubleMoney",SupportsPurchase=true,PaidRandom=false,
 }),
})
-- Design notes only. These rows are not offers, are not eligible for purchase,
-- cannot accept configured IDs, and are never sent as an available Shop product.
M.Planned=table.freeze({
 MutationChance2x=table.freeze({Name="2× Mutation Chance",Icon="PassMutationChance",Reason="Dormant until genuine variants, exact disclosed outcome odds, player policy eligibility, and native validation exist",PaidRandom=true}),
 HullLivery=table.freeze({Name="Hull Livery",Icon="PassHullLivery",Reason="Appearance only; no speed, pressure, cargo or capture benefits"}),
 AquariumDecor=table.freeze({Name="Aquarium Décor",Icon="PassAquariumDecor",Reason="Aesthetic only; no visitor-rate or progression advantage"}),
 CollectorArchive=table.freeze({Name="Collector Archive",Icon="PassCollectorArchive",Reason="Optional saved presets and organization; no reduction of free collection capacity"}),
 ResearchEdition=table.freeze({Name="Research Edition",Icon="PassResearchEdition",Reason="Cosmetic role skin after the corresponding freely earnable frame unlock; no premium-only stronger abilities or certifications"}),
})
function M.ValidPassId(id)
 return type(id)=="number" and id>=1 and id<=9007199254740991 and id==math.floor(id)
end
function M.Get(key)
 return if type(key)=="string" then M.Definitions[key] else nil
end
function M.IsSupported(key)
 local d=M.Get(key);return d~=nil and d.SupportsPurchase==true and d.PaidRandom==false
end
function M.ValidateConfiguredIds(ids)
 if type(ids)~="table" then return nil,"InvalidPassConfiguration" end
 local out={}; local seen={}
 for key,id in pairs(ids)do
  if not M.IsSupported(key) or not M.ValidPassId(id) or seen[id]then return nil,"InvalidPassConfiguration"end
  out[key]=id;seen[id]=true
 end
 return table.freeze(out),"Ok"
end
function M.GetConfiguredId(key,ids)
 if not M.IsSupported(key) or type(ids)~="table"then return nil end
 local id=ids[key];return if M.ValidPassId(id)then id else nil
end
-- Presentation only: callers obtain ProductInfo locally via
-- MarketplaceService:GetProductInfoAsync(offer.PassId, Enum.InfoType.GamePass),
-- so PriceInRobux reflects the actual player's regional/personalized price.
-- Never use a server base price, a fallback constant, or this quote for grants.
function M.QuoteFromProductInfo(offer,info)
 if type(offer)~="table" or not M.IsSupported(offer.Key) or not M.ValidPassId(offer.PassId)
  or offer.Status~="NotOwned" or offer.CanPrompt~=true or offer.Checking==true or offer.TrialActive==true then
  return nil,"OfferUnavailable"
 end
 if type(info)~="table" or info.IsForSale~=true
  or (info.TargetId~=nil and info.TargetId~=offer.PassId) then return nil,"OfferUnavailable"end
 local price=info.PriceInRobux
 if type(price)~="number" or price~=math.floor(price) or price<1 or price>1e9 then return nil,"PriceUnavailable"end
 return {PassId=offer.PassId,PriceInRobux=price,IsForSale=true},"Ok"
end
return table.freeze(M)
