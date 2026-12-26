--!nonstrict
-- INVENTORY ONLY: abstract fictional game item ownership and Energy budget.
-- No combat physics, weapon operation, targeting or equipment engineering.
local G={}
G.Order={'BubbleRepeater','SonicDisruptor','TetherHarpoon','ArcLance'}
G.BaseCapacity={['GUPPY-01']=4,['MANTA-02']=6,['TORTOISE-03']=8,['KRAKEN-04']=10}
G.Items={
 BubbleRepeater={Name='Bubble Repeater',EnergyCost=2,Price=250,Tier=1,Requirement='Harbor tier',UpgradeCosts={300,700},ProficiencyRequired={8,24}},
 SonicDisruptor={Name='Sonic Disruptor',EnergyCost=3,Price=450,Tier=2,EarlyDiscovery=true,Requirement='First Dartfin/Bristleback discovery or Interceptor tier',UpgradeCosts={500,1000},ProficiencyRequired={8,24}},
 TetherHarpoon={Name='Tether Harpoon',EnergyCost=4,Price=900,Tier=2,Requirement='Interceptor tier',UpgradeCosts={650,1300},ProficiencyRequired={8,24}},
 ArcLance={Name='Arc Lance',EnergyCost=5,Price=1500,Tier=3,Requirement='Collector tier',UpgradeCosts={800,1600},ProficiencyRequired={8,24}},
}
-- GDD specifies Energy, tiers and three levels; unspecified purchase/upgrade
-- prices and proficiency thresholds above are provisional, visible test tuning.
G.MaxInventory=24;G.MaxPerType=8;G.MaxProficiency=1000
local function integer(n,lo,hi)return type(n)=='number' and n==n and n>=lo and n<=hi and n==math.floor(n)end
local function count(t)local n=0;for _ in pairs(t)do n+=1 end;return n end
local function clone(v)if type(v)~='table'then return v end;local o={};for k,x in pairs(v)do o[k]=clone(x)end;return o end
function G.New(uid)
 local id='Gear_'..uid..'_1'
 return {NextId=2,Items={[id]={ItemId=id,WeaponId='BubbleRepeater',Level=1,Proficiency=0}},Loadouts={['GUPPY-01']={Slot1=id}}}
end
function G.Capacity(frameId,rank)local base=G.BaseCapacity[frameId];if not base or not integer(rank,1,3)then return nil end;return base+rank-1 end
function G.IsUnlocked(p,id)
 local d=G.Items[id];if not d then return false end
 return p.Tier>=d.Tier or (d.EarlyDiscovery==true and (p.FishIndex.DARTFIN~=nil or p.FishIndex.BRISTLEBACK~=nil))
end
function G.Used(gear,loadout)
 local total=0
 for _,slot in ipairs({'Slot1','Slot2'})do local id=loadout[slot];if id then local item=gear.Items[id];local def=item and G.Items[item.WeaponId];if not def then return nil end;total+=def.EnergyCost end end
 return total
end
function G.Validate(p,uid)
 local gear=p.Gear
 if type(gear)~='table' or type(gear.Items)~='table' or type(gear.Loadouts)~='table' or not integer(gear.NextId,2,1e12) or count(gear.Items)>G.MaxInventory then return false,'InvalidGearInventory' end
 local starter=gear.Items['Gear_'..uid..'_1'];if not starter or starter.WeaponId~='BubbleRepeater'then return false,'MissingStarterGear' end
 local nByType={};local seen={}
 for id,item in pairs(gear.Items)do
  if type(id)~='string' or type(item)~='table' or item.ItemId~=id or not G.Items[item.WeaponId] or not integer(item.Level,1,3) or not integer(item.Proficiency,0,G.MaxProficiency) then return false,'InvalidGearItem' end
  local index=string.match(id,'^Gear_'..uid..'_(%d+)$');index=tonumber(index);if not index or index>=gear.NextId or not integer(index,1,1e12)then return false,'InvalidGearIdentity' end
  nByType[item.WeaponId]=(nByType[item.WeaponId]or 0)+1;if nByType[item.WeaponId]>G.MaxPerType then return false,'GearInventoryLimit' end
 end
 for frameId in pairs(p.OwnedFrames)do if type(gear.Loadouts[frameId])~='table'then return false,'MissingGearLoadout' end end
 for frameId,slots in pairs(gear.Loadouts)do
  local f=p.OwnedFrames[frameId];if not f or type(slots)~='table'then return false,'UnownedFrameLoadout' end
  for slot,id in pairs(slots)do if (slot~='Slot1' and slot~='Slot2') or type(id)~='string' or not gear.Items[id] or seen[id]then return false,'DuplicateOrInvalidGearAssignment' end;seen[id]=true end
  local used,cap=G.Used(gear,slots),G.Capacity(frameId,f.Rank);if not used or not cap or used>cap then return false,'EnergyOverCapacity' end
 end
 return true
end
function G.FindAssignment(gear,itemId)
 for frameId,slots in pairs(gear.Loadouts)do for i=1,2 do if slots['Slot'..i]==itemId then return frameId,i end end end
 return nil
end
function G.GetEquipped(p,frameId,slot)
 if frameId~=p.ActiveFrame or not integer(slot,1,2) or not p.OwnedFrames[frameId]then return nil end
 local slots=p.Gear.Loadouts[frameId];local used,cap=G.Used(p.Gear,slots),G.Capacity(frameId,p.OwnedFrames[frameId].Rank)
 if not used or not cap or used>cap then return nil end
 local item=p.Gear.Items[slots['Slot'..slot]];if not item then return nil end
 return {ItemId=item.ItemId,WeaponId=item.WeaponId,Level=item.Level,EnergyCost=G.Items[item.WeaponId].EnergyCost,Proficiency=item.Proficiency,Slot=slot,FrameId=frameId}
end
function G.Apply(p,action,d)
 local gear=p.Gear;local result={Action=action}
 if action=='BuyWeapon' then
  local def=G.Items[d.WeaponId];if not def then return false,'UnknownGear' end
  if not G.IsUnlocked(p,d.WeaponId)then return false,'GearResearchRequired' end
  local owned=0;for _,i in pairs(gear.Items)do if i.WeaponId==d.WeaponId then owned+=1 end end
  if count(gear.Items)>=G.MaxInventory or owned>=G.MaxPerType then return false,'GearInventoryLimit' end
  if p.Coins<def.Price then return false,'InsufficientCoins' end
  local id='Gear_'..p.OwnerUserId..'_'..gear.NextId;gear.NextId+=1;p.Coins-=def.Price
  gear.Items[id]={ItemId=id,WeaponId=d.WeaponId,Level=1,Proficiency=0};result.ItemId=id;result.WeaponId=d.WeaponId;result.CoinsSpent=def.Price
 elseif action=='EquipWeapon' or action=='RemoveWeapon' then
  local f=p.OwnedFrames[d.FrameId];if not f then return false,'FrameNotOwned' end
  if not integer(d.Slot,1,2)then return false,'InvalidSlot' end
  local slots=gear.Loadouts[d.FrameId];local key='Slot'..d.Slot
  if action=='RemoveWeapon' then if not slots[key]then return false,'EmptySlot' end;result.ItemId=slots[key];slots[key]=nil
  else
   local item=gear.Items[d.ItemId];if not item then return false,'GearNotOwned' end
   local otherFrame,otherSlot=G.FindAssignment(gear,d.ItemId)
   if otherFrame and (otherFrame~=d.FrameId or otherSlot~=d.Slot)then return false,'GearAlreadyEquipped' end
   -- Explicit selection may replace the selected slot only, never silently
   -- remove the other slot or another frame. Validate proposed cost first.
   local proposal=clone(slots);proposal[key]=d.ItemId
   local used,cap=G.Used(gear,proposal),G.Capacity(d.FrameId,f.Rank)
   if not used or not cap then return false,'InvalidLoadout' end
   if used>cap then return false,{Reason='EnergyOverCapacity',Used=used,Capacity=cap} end
   result.ReplacedItemId=slots[key];slots[key]=d.ItemId;result.ItemId=d.ItemId
  end
  result.FrameId=d.FrameId;result.Slot=d.Slot;result.EnergyUsed=G.Used(gear,slots);result.EnergyCapacity=G.Capacity(d.FrameId,f.Rank)
 elseif action=='UpgradeWeapon'then
  local item=gear.Items[d.ItemId];if not item then return false,'GearNotOwned' end
  if item.Level>=3 then return false,'GearMaxLevel' end
  local def=G.Items[item.WeaponId];local cost,required=def.UpgradeCosts[item.Level],def.ProficiencyRequired[item.Level]
  if item.Proficiency<required then return false,{Reason='GearProficiencyRequired',Current=item.Proficiency,Required=required}end
  if p.Coins<cost then return false,'InsufficientCoins' end
  p.Coins-=cost;item.Level+=1;result.ItemId=item.ItemId;result.Level=item.Level;result.CoinsSpent=cost;result.EnergyCost=def.EnergyCost
 else return false,'UnknownGearAction' end
 return true,result
end
function G.RecordUse(p,itemId,amount)
 if not integer(amount,1,10) then return false,'InvalidGearUse' end
 local item=p.Gear.Items[itemId];if not item then return false,'GearNotOwned' end
 -- A trusted batch proves the item was valid/equipped when its accepted
 -- activity occurred; switching/docking before the durable flush does not
 -- erase legitimately earned proficiency. The item must still be owned.
 local before=item.Proficiency;item.Proficiency=math.min(G.MaxProficiency,before+amount)
 return true,{ItemId=itemId,Proficiency=item.Proficiency,Added=item.Proficiency-before}
end
function G.View(p)
 local inventory,loads,catalog,counts={},{},{},{}
 for _,id in ipairs(G.Order)do counts[id]=0 end
 for id,item in pairs(p.Gear.Items)do
  local d=G.Items[item.WeaponId];local row=clone(item);row.Name=d.Name;row.EnergyCost=d.EnergyCost;row.NextUpgradeCost=d.UpgradeCosts[item.Level];row.NextProficiencyRequired=d.ProficiencyRequired[item.Level];row.EquippedFrameId,row.EquippedSlot=G.FindAssignment(p.Gear,id);inventory[id]=row;counts[item.WeaponId]+=1
 end
 for frameId,slots in pairs(p.Gear.Loadouts)do local f=p.OwnedFrames[frameId];local used,cap=G.Used(p.Gear,slots),G.Capacity(frameId,f.Rank);loads[frameId]={Slot1=slots.Slot1,Slot2=slots.Slot2,EnergyUsed=used,EnergyCapacity=cap,Valid=used~=nil and cap~=nil and used<=cap}end
 for id,d in pairs(G.Items)do local row=clone(d);row.Unlocked=G.IsUnlocked(p,id);row.OwnedCount=counts[id];catalog[id]=row end
 return {Inventory=inventory,OwnedCounts=counts,Loadouts=loads,Catalog=catalog}
end
return G
