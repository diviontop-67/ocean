--!nonstrict
-- Read-only expedition result presentation. Never reconstruct a catch, payout,
-- or completion from a prior HUD counter or a newer wallet balance.
local UI=if script and script.Parent then require(script.Parent.OverhaulUIModel) else require('./OverhaulUIModel')
local D={};D.__index=D
D.coinText=UI.exactCoins
local RETURN={Return=true,EmergencyRecall=true,RecoveredPods=true}
local function finite(n)return type(n)=="number"and n==n and math.abs(n)<math.huge end
local function int(n,lo,hi)return finite(n)and n%1==0 and n>=lo and n<=hi end
local function id(n,max)return type(n)=="string"and #n>=1 and #n<=(max or 128) end
local function mass(n)
 return finite(n)and n>=0 and n<=1e9 and math.abs(n*1000-math.floor(n*1000+.5))<=.0001
end
local function arrayIds(rows,count)
 if type(rows)~="table"then return nil end
 local out,seen={},{}
 for k,value in pairs(rows)do
  if not int(k,1,count)or not id(value,128)or seen[value]then return nil end
  out[k]=value;seen[value]=true
 end
 if #out~=count then return nil end
 for i=1,count do if out[i]==nil then return nil end end
 return out
end
local function decimal(n)return string.format("%.3f",n):gsub("0+$",""):gsub("%.$","")end
function D.formatKg(n)return if mass(n)then decimal(n).." kg"else nil end
-- Detached allowlist. The durable receipt itself is unmodified. Scope is
-- outside the original Store receipt; it comes from the successful actual
-- matching dock transaction's current server/vehicle/admission delivery.
function D.validate(raw)
 if type(raw)~="table"or not id(raw.WorldSessionId,128)or not int(raw.OwnerUserId,1,9007199254740991)
  or not id(raw.VehicleId,128)or not int(raw.VehicleGeneration,1,1e12)or not int(raw.PlotGeneration,1,1e12)
  or not id(raw.PlotId,20)or not raw.PlotId:match("^Plot0[1-6]$")or not RETURN[raw.ReturnReason]
  or not id(raw.ReceiptId,88)or not int(raw.Revision,1,1e12)or not int(raw.Count,0,32)
  or not int(raw.FishCount,0,1000)or raw.FishCount<raw.Count or not mass(raw.MassKg)
  or not int(raw.CoinsAwarded,0,1e12)or raw.Empty~=(raw.Count==0)
  or (raw.BossReward~=nil and type(raw.BossReward)~="boolean") then return nil end
 local vehiclePrefix=raw.WorldSessionId..":"..tostring(raw.OwnerUserId)..":"..tostring(raw.VehicleGeneration)
 if raw.VehicleId~=vehiclePrefix then return nil end
 local dockPrefix=raw.VehicleId..":dock:"
 local dockSerial=if raw.ReceiptId:sub(1,#dockPrefix)==dockPrefix then tonumber(raw.ReceiptId:sub(#dockPrefix+1))else nil
 if not int(dockSerial,1,1e12)or raw.ReceiptId~=dockPrefix..tostring(dockSerial)then return nil end
 if raw.ExpeditionId==nil then
  if raw.ReturnReason~="RecoveredPods"then return nil end
 else
  local tripPrefix=raw.VehicleId..":trip:"
  local trip=if id(raw.ExpeditionId,128)and raw.ExpeditionId:sub(1,#tripPrefix)==tripPrefix then tonumber(raw.ExpeditionId:sub(#tripPrefix+1))else nil
  if not int(trip,1,1e12)or raw.ExpeditionId~=tripPrefix..tostring(trip)then return nil end
 end
 local ids=arrayIds(raw.UnloadedIds,raw.Count);if not ids then return nil end
 if raw.Empty then
  if raw.FishCount~=0 or raw.MassKg~=0 or raw.CoinsAwarded~=0 or raw.BossReward==true or raw.TrophyId~=nil or raw.TrophyTitle~=nil then return nil end
 elseif raw.FishCount<1 or raw.MassKg<=0 then return nil end
 if raw.BossReward==true then
  if raw.TrophyId~="MiremawKeeper"or not id(raw.TrophyTitle,60)then return nil end
 elseif raw.CoinsAwarded~=0 or raw.TrophyId~=nil or raw.TrophyTitle~=nil then return nil end
 return {WorldSessionId=raw.WorldSessionId,OwnerUserId=raw.OwnerUserId,VehicleId=raw.VehicleId,VehicleGeneration=raw.VehicleGeneration,
  PlotId=raw.PlotId,PlotGeneration=raw.PlotGeneration,ReturnReason=raw.ReturnReason,ReceiptId=raw.ReceiptId,Revision=raw.Revision,DockSerial=dockSerial,
  ExpeditionId=raw.ExpeditionId,UnloadedIds=ids,Count=raw.Count,FishCount=raw.FishCount,MassKg=raw.MassKg,
  CoinsAwarded=raw.CoinsAwarded,Empty=raw.Empty,BossReward=raw.BossReward==true,TrophyId=raw.TrophyId,TrophyTitle=raw.TrophyTitle}
end
-- Three-valued admission: internal candidate may wait for independently
-- replicated first vehicle/profile state; known identity mismatch never waits.
local function compatible(r,model)
 if type(model)~="table"or model.SessionId~=r.WorldSessionId or model.UserId~=r.OwnerUserId then return false end
 local v,p=model.Vehicle,model.Private
 if (v~=nil and type(v)~="table")or (p~=nil and type(p)~="table")then return false end
 if v and (v.WorldSessionId~=r.WorldSessionId or v.OwnerUserId~=r.OwnerUserId or v.VehicleId~=r.VehicleId or v.Generation~=r.VehicleGeneration or v.DockId~=r.PlotId or v.ExpeditionId~=r.ExpeditionId or v.Phase=="Crash"or v.LastRecovery=="Crash"or v.CrashRecoveryPending==true)then return false end
 if p and (p.OwnerUserId~=r.OwnerUserId or p.PlotId~=r.PlotId or p.Generation~=r.PlotGeneration or (p.SessionId~=nil and p.SessionId~=r.WorldSessionId)or p.CrashRecovery~=nil)then return false end
 return true
end
local function settled(r,model)
 if not compatible(r,model)then return false end
 local v,p=model.Vehicle,model.Private
 return type(v)=="table"and v.Phase=="Docked"and v.DockBusy==false and type(p)=="table"
  and int(p.Revision,1,1e12)and p.Revision>=r.Revision
end
local function summary(r)
 return {ReceiptId=r.ReceiptId,PlotId=r.PlotId,Title=if r.ReturnReason=="RecoveredPods"then "CARGO RECOVERED"else "CATCH DELIVERED",
  FishCount=r.FishCount,Count=r.Count,MassKg=r.MassKg,CoinsAwarded=r.CoinsAwarded,BossReward=r.BossReward,
  TrophyTitle=r.TrophyTitle,CountText=tostring(r.FishCount).." fish".."  ·  "..tostring(r.Count)..(if r.Count==1 then " entry"else " entries"),
  MassText=D.formatKg(r.MassKg).."  ·  Stored safely",BonusText=if r.BossReward then r.TrophyTitle..(if r.CoinsAwarded>0 then "  ·  +"..D.coinText(r.CoinsAwarded).." Coins"else "")else nil}
end
function D.new()
 return setmetatable({Pending={},Current=nil,CurrentView=nil,HighestSerial=0,SeenScope=nil,LastAcceptedRevision=0},D)
end
function D:clear()
 self.Pending={};self.Current=nil;self.CurrentView=nil;self.HighestSerial=0;self.SeenScope=nil;self.LastAcceptedRevision=0
end
local function scope(r)return r.WorldSessionId.."|"..r.VehicleId.."|"..r.PlotId.."|"..tostring(r.PlotGeneration)end
function D:_advanceScope(model)
 for i=#self.Pending,1,-1 do if not compatible(self.Pending[i],model)then table.remove(self.Pending,i)end end
 local r=self.Current
 if r and not compatible(r,model)then self.Current=nil;self.CurrentView=nil end
 local v,p=model.Vehicle,model.Private
 if type(v)=="table"and type(p)=="table"then
  local key=tostring(model.SessionId).."|"..tostring(v.VehicleId).."|"..tostring(p.PlotId).."|"..tostring(p.Generation)
  if self.SeenScope~=key then self.SeenScope=key;self.HighestSerial=0;self.LastAcceptedRevision=0 end
 end
end
function D:offer(dto,model)
 local r=D.validate(dto)
 if not r or not compatible(r,model)then return false end
 self:_advanceScope(model)
 local key=scope(r)
 if self.SeenScope==key and (r.DockSerial<=self.HighestSerial or r.Revision<=self.LastAcceptedRevision)then return false end
 for _,prior in ipairs(self.Pending)do
  if prior.ReceiptId==r.ReceiptId or scope(prior)==key and (r.DockSerial<=prior.DockSerial or r.Revision<=prior.Revision)then return false end
 end
 -- A bounded pre-admission queue allows the actual newer return to arrive
 -- before independent first state/profile remotes, even alongside a delayed
 -- earlier generation. Nothing is displayed or played until exact match.
 table.insert(self.Pending,r)
 table.sort(self.Pending,function(a,b)return if a.Revision~=b.Revision then a.Revision>b.Revision else a.VehicleGeneration>b.VehicleGeneration end)
 while #self.Pending>4 do table.remove(self.Pending)end
 return table.find(self.Pending,r)~=nil
end
function D:reconcile(model)
 if type(model)~="table"then return nil end
 self:_advanceScope(model)
 local r=nil
 for i=#self.Pending,1,-1 do
  local candidate=self.Pending[i]
  if scope(candidate)==self.SeenScope and (candidate.DockSerial<=self.HighestSerial or candidate.Revision<=self.LastAcceptedRevision)then table.remove(self.Pending,i)
  elseif settled(candidate,model)then
   if not r or candidate.Revision>r.Revision then r=candidate end
   table.remove(self.Pending,i)
  end
 end
 if not r then return nil end
 local key=scope(r)
 if self.SeenScope~=key then self.SeenScope=key;self.HighestSerial=0;self.LastAcceptedRevision=0 end
 if r.DockSerial<=self.HighestSerial or r.Revision<=self.LastAcceptedRevision then return nil end
 self.HighestSerial=r.DockSerial;self.LastAcceptedRevision=r.Revision
 -- Record empty results too so retries do not produce effects; ordinary
 -- empty return should not summon an unnecessary success panel.
 self.Current=if r.Empty then nil else r
 self.CurrentView=if self.Current then summary(r)else nil
 return r
end
function D:view(model)
 if type(model)~="table"then return nil end
 self:_advanceScope(model)
 local r=self.Current
 return if r and settled(r,model)then self.CurrentView else nil
end
function D:dismiss()
 self.Current=nil;self.CurrentView=nil
end
-- Crash presentation retains the existing immutable owner-decision and
-- server-authorized gate. Missing optional fields are not reconstructed.
function D.crashOffer(offer)
 if type(offer)~="table"or not id(offer.EscrowId,128)or not int(offer.Count,1,1000)or not int(offer.Cost,1,1e12)
  or type(offer.CanAfford)~="boolean"then return nil end
 local entries=if int(offer.SpecimenCount,1,offer.Count)then offer.SpecimenCount else nil
 local kg=if mass(offer.MassKg)and offer.MassKg>0 then offer.MassKg else nil
 return {EscrowId=offer.EscrowId,Count=offer.Count,SpecimenCount=entries,MassKg=kg,Cost=offer.Cost,CanAfford=offer.CanAfford,
  CountText=tostring(offer.Count).." fish"..(if entries then "  ·  "..tostring(entries)..(if entries==1 then " entry"else " entries")else ""),
  MassText=if kg then D.formatKg(kg)else nil}
end
function D.crashDecision(result)
 -- Called only after the existing Model:receipt accepts the exact
 -- immutable ResolveCrash sequence/escrow/choice. This is optional summary
 -- validation, never a replacement for persistence or vehicle unlock.
 if type(result)~="table"or result.Action~="ResolveCrash"or result.Resolved~=true or
  not id(result.EscrowId,128)or not id(result.ExpeditionId,128)or (result.Choice~="Recover"and result.Choice~="Leave")or
  not int(result.Count,1,1000)or not int(result.SpecimenCount,1,result.Count)or not mass(result.MassKg)or result.MassKg<=0 or
  not int(result.CoinsSpent,0,1e12)or not int(result.CoinsAwarded,0,1e12)then return nil end
 local recovered=result.Choice=="Recover";local rows=arrayIds(if recovered then result.RecoveredIds else result.LostIds,result.SpecimenCount)
 if not rows or (recovered and result.LostIds~=nil)or (not recovered and result.RecoveredIds~=nil)or (recovered and result.CoinsSpent<=0)or (not recovered and (result.CoinsSpent~=0 or result.CoinsAwarded~=0 or result.BossReward==true))then return nil end
 if result.BossReward==true then if not recovered or result.TrophyId~="MiremawKeeper"or not id(result.TrophyTitle,60)then return nil end
 elseif result.CoinsAwarded~=0 or result.TrophyId~=nil or result.TrophyTitle~=nil then return nil end
 return {Title=if recovered then "CARGO RECOVERED"else "CARGO LEFT BEHIND",Count=result.Count,SpecimenCount=result.SpecimenCount,MassKg=result.MassKg,
  Recovered=recovered,CoinsSpent=result.CoinsSpent,CoinsAwarded=result.CoinsAwarded,TrophyTitle=result.TrophyTitle,
  Body=tostring(result.Count).." fish · "..D.formatKg(result.MassKg)..(if recovered then " · "..D.coinText(result.CoinsSpent).." Coins paid"else " · Lost, no fee")..
  (if recovered and result.BossReward==true then " · "..result.TrophyTitle..(if result.CoinsAwarded>0 then " +"..D.coinText(result.CoinsAwarded).." Coins"else "")else "")}
end
-- Find a free, actually usable compact card lane rather than cover the
-- existing dock controls or the top status/shortcut row. A transient tiny
-- viewport can defer the card without deleting its confirmed receipt.
function D.cardLayout(safe,blocked,extra,boss,scale)
 if type(safe)~="table"or not finite(safe.X)or not finite(safe.Y)or not finite(safe.W)or not finite(safe.H)or safe.W<180 or safe.H<120 then return nil end
 local margin,gap=8,6
 extra=math.clamp(if finite(extra)then extra else 0,0,12)
 scale=math.clamp(if finite(scale)then scale else 1,1,1.15)
 local add=math.ceil(extra*.45+(scale-1)*12)
 local obstacles={}
 for _,b in ipairs(type(blocked)=="table"and blocked or {})do
  if type(b)=="table"and finite(b.X)and finite(b.Y)and finite(b.W)and finite(b.H)and b.W>0 and b.H>0 then obstacles[#obstacles+1]=b end
 end
 local left,top,right,bottom=safe.X+margin,safe.Y+margin,safe.X+safe.W-margin,safe.Y+safe.H-margin
 local function overlap(r,b)
  return r.X<b.X+b.W+gap and r.X+r.W>b.X-gap and r.Y<b.Y+b.H+gap and r.Y+r.H>b.Y-gap
 end
 local function place(w,h)
  if w>right-left or h>bottom-top then return nil end
  local xs={left,right-w,math.floor((left+right-w)/2+.5)}
  local ys={top,math.min(bottom-h,top+50),bottom-h}
  for _,b in ipairs(obstacles)do
   xs[#xs+1]=b.X+b.W+gap;xs[#xs+1]=b.X-w-gap
   ys[#ys+1]=b.Y+b.H+gap;ys[#ys+1]=b.Y-h-gap
  end
  local best,score=nil,nil
  for _,x0 in ipairs(xs)do for _,y0 in ipairs(ys)do
   local x,y=math.floor(x0+.5),math.floor(y0+.5)
   if x<left or y<top or x+w>right or y+h>bottom then continue end
   local r={X=x,Y=y,W=w,H=h};local okay=true
   for _,b in ipairs(obstacles)do if overlap(r,b)then okay=false;break end end
   if okay then
    local cost=math.abs(y-(top+50))*3+math.abs(x-(right-w))
    if not score or cost<score then best=r;score=cost end
   end
  end end
  return best
 end
 local maxWidth=math.min(334,math.floor(right-left))
 local function vertical(w,compact)
  if w<190 then return nil end
  local a=if compact then math.min(3,add)else add
  local header=if compact then 35+a else (if w<225 then 40+a else 32+a)
  local countH=22+a
  local massH=if compact then 30+a else 20+a
  local rewardH=if boss then (if compact then 32+a else 35+a)else 0
  local buttonY=8+header+countH+massH+rewardH+4
  local h=buttonY+44+8;local r=place(w,h)
  return if r then {Rect=r,Header=header,CountH=countH,MassH=massH,RewardH=rewardH,ButtonY=buttonY,Add=a,Compact=compact}else nil
 end
 for _,want in ipairs({maxWidth,308,280,256,232,212,190})do
  local result=vertical(math.min(want,maxWidth),false);if result then return result end
 end
 -- Very short supported landscape has two actual side lanes. Preserve
 -- full values and 44px actions with a tighter two-line typography box.
 for _,want in ipairs({224,216,212,208,200,190})do
  local result=vertical(math.min(want,maxWidth),true);if result then return result end
 end
 -- A compact horizontal instrument fits the real empty lane between the
 -- top rail and central BOARD action at 640x360; do not cover either.
 -- Separate the count/mass from the actual trophy and two 44px actions.
 for _,w in ipairs({math.min(560,right-left),520,480,440})do
  if w<440 then continue end
  w=math.floor(w);local h=94+math.min(4,add);local r=place(w,h)
  if r then
   local details=math.floor(w*.55)
   return {Rect=r,Banner=true,DetailsWidth=details,ButtonY=if boss then h-50 else math.floor((h-44)/2),Add=math.min(3,add)}
  end
 end
 return nil
end
return D
