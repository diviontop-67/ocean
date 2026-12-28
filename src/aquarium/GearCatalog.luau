--!nonstrict
-- INVENTORY ONLY: abstract fictional game item ownership and Energy budget.
-- No combat physics, weapon operation, targeting or equipment engineering.
local G={}
G.Order={'BubbleRepeater','SonicDisruptor','TetherHarpoon','ArcLance'}
G.BaseCapacity={['GUPPY-01']=4,['MANTA-02']=6,['TORTOISE-03']=8,['KRAKEN-04']=10}
G.Items={
 BubbleRepeater={Name='Bubble Repeater',EnergyCost=2,Price=250,Tier=1,Requirement='Included with compatible frame',UpgradeCosts={300,700},ProficiencyRequired={8,24}},
 SonicDisruptor={Name='Sonic Disruptor',EnergyCost=3,Price=450,Tier=2,EarlyDiscovery=true,Requirement='Included with compatible frame',UpgradeCosts={500,1000},ProficiencyRequired={8,24}},
 TetherHarpoon={Name='Tether Harpoon',EnergyCost=4,Price=900,Tier=2,Requirement='Included with compatible frame',UpgradeCosts={650,1300},ProficiencyRequired={8,24}},
 ArcLance={Name='Arc Lance',EnergyCost=5,Price=1500,Tier=3,Requirement='Included with compatible frame',UpgradeCosts={800,1600},ProficiencyRequired={8,24}},
}
-- Fixed abstract inventory assignment. Existing item definitions, energy,
-- upgrade costs/proficiency, and all vehicle gameplay remain unchanged.
G.FrameOrder=table.freeze({'GUPPY-01','MANTA-02','TORTOISE-03','KRAKEN-04'})
G.FixedLoadouts=table.freeze({
 ['GUPPY-01']=table.freeze({Slot1='BubbleRepeater',Slot2='BubbleRepeater'}),
 ['MANTA-02']=table.freeze({Slot1='BubbleRepeater',Slot2='SonicDisruptor'}),
 ['TORTOISE-03']=table.freeze({Slot1='SonicDisruptor',Slot2='TetherHarpoon'}),
 ['KRAKEN-04']=table.freeze({Slot1='TetherHarpoon',Slot2='ArcLance'}),
})
G.FixedLoadoutVersion=1
-- Preserve every historically valid purchased item even at the old limits.
-- Only the exact eight frame-included identities may extend that legacy pool.
G.MaxInventory=24;G.MaxPerType=8;G.MaxIncluded=8;G.MaxProficiency=1000
local slotsOrder={'Slot1','Slot2'}
local retired={BuyWeapon=true,EquipWeapon=true,RemoveWeapon=true}
local function integer(n,lo,hi)return type(n)=='number' and n==n and n>=lo and n<=hi and n==math.floor(n)end
local function count(t)local n=0;for _ in pairs(t)do n+=1 end;return n end
local function clone(v)if type(v)~='table'then return v end;local o={};for k,x in pairs(v)do o[k]=clone(x)end;return o end
local function includedId(uid,frameId,slot)return 'FixedGear_'..uid..'_'..frameId..'_'..slot end
G.IncludedId=includedId
function G.IsRetiredAction(action)return retired[action]==true end
function G.NewLegacy(uid)
 local id='Gear_'..uid..'_1'
 return {NextId=2,Items={[id]={ItemId=id,WeaponId='BubbleRepeater',Level=1,Proficiency=0}},Loadouts={['GUPPY-01']={Slot1=id}}}
end
function G.Capacity(frameId,rank)local base=G.BaseCapacity[frameId];if not base or not integer(rank,1,3)then return nil end;return base+rank-1 end
function G.IsUnlocked(p,id)
 local d=G.Items[id];if not d then return false end
 return p.Tier>=d.Tier or (d.EarlyDiscovery==true and (p.FishIndex.DARTFIN~=nil or p.FishIndex.BRISTLEBACK~=nil))
end
function G.Used(gear,loadout)
 if type(gear)~='table'or type(gear.Items)~='table'or type(loadout)~='table'then return nil end
 local total=0
 for _,slot in ipairs(slotsOrder)do local id=loadout[slot];if id then local item=gear.Items[id];local def=item and G.Items[item.WeaponId];if not def then return nil end;total+=def.EnergyCost end end
 return total
end
local function validateItems(p,uid,legacy)
 local gear=p.Gear
 if type(p.OwnedFrames)~='table'or type(gear)~='table'or type(gear.Items)~='table'or type(gear.Loadouts)~='table'
  or not integer(gear.NextId,2,1e12) or count(gear.Items)>G.MaxInventory+(if legacy then 0 else G.MaxIncluded) then return false,'InvalidGearInventory' end
 local starter=gear.Items['Gear_'..uid..'_1'];if type(starter)~='table'or starter.WeaponId~='BubbleRepeater'then return false,'MissingStarterGear' end
 local nByType={};local historical,included=0,0;local special={}
 for id,item in pairs(gear.Items)do
  if type(id)~='string' or type(item)~='table' or item.ItemId~=id or not G.Items[item.WeaponId] or not integer(item.Level,1,3) or not integer(item.Proficiency,0,G.MaxProficiency) then return false,'InvalidGearItem' end
  local serial:string?=string.match(id,'^Gear_'..uid..'_(%d+)$')
  local index=tonumber(serial)
  if index then
   if index>=gear.NextId or not integer(index,1,1e12)then return false,'InvalidGearIdentity' end
   historical+=1;nByType[item.WeaponId]=(nByType[item.WeaponId]or 0)+1
   if historical>G.MaxInventory or nByType[item.WeaponId]>G.MaxPerType then return false,'GearInventoryLimit' end
  else
   if legacy then return false,'InvalidGearIdentity'end
   local frameId,slot=string.match(id,'^FixedGear_'..uid..'_([A-Z]+%-%d+)_([12])$');local ordinal=tonumber(slot)
   local def=frameId and G.FixedLoadouts[frameId]
   if not def or not ordinal or id~=includedId(uid,frameId,ordinal)or not p.OwnedFrames[frameId]or def['Slot'..ordinal]~=item.WeaponId then return false,'InvalidIncludedGearIdentity'end
   included+=1;if included>G.MaxIncluded then return false,'GearInventoryLimit'end
   special[id]={FrameId=frameId,Slot='Slot'..ordinal}
  end
 end
 return true,nil,special
end
local function validateLoadouts(p,uid,legacy)
 local gear=p.Gear;local ok,reason,special=validateItems(p,uid,legacy);if not ok then return false,reason end
 if not legacy and type(gear.FixedBindings)~='table'then return false,'MissingFixedGearBindings'end
 local seen={}
 for frameId in pairs(p.OwnedFrames)do
  if not G.FixedLoadouts[frameId]or type(gear.Loadouts[frameId])~='table'then return false,'MissingGearLoadout'end
 end
 for frameId,slots in pairs(gear.Loadouts)do
  local f=p.OwnedFrames[frameId];local def=G.FixedLoadouts[frameId]
  if not f or not def or type(f)~='table'or type(slots)~='table'then return false,'UnownedFrameLoadout'end
  for slot,id in pairs(slots)do
   local item=type(id)=='string'and gear.Items[id]or nil
   if (slot~='Slot1'and slot~='Slot2')or not item or seen[id]then return false,'DuplicateOrInvalidGearAssignment'end
   if not legacy then
    if item.WeaponId~=def[slot]then return false,'FixedLoadoutMismatch'end
    local binding=gear.FixedBindings[id];local ordinal=if slot=='Slot1'then 1 else 2
    if type(binding)~='table'or binding.FrameId~=frameId or binding.Slot~=ordinal or count(binding)~=2 then return false,'FixedGearBindingMismatch'end
   end
   local inc=special[id];if inc and (inc.FrameId~=frameId or inc.Slot~=slot)then return false,'IncludedGearAssignmentMismatch'end
   seen[id]=true
  end
  if not legacy and (not slots.Slot1 or not slots.Slot2)then return false,'MissingFixedGearSlot'end
  local used,cap=G.Used(gear,slots),G.Capacity(frameId,f.Rank);if not used or not cap or used>cap then return false,'EnergyOverCapacity'end
 end
 for id in pairs(special)do if not seen[id]then return false,'UnassignedIncludedGear'end end
 if not legacy then for id in pairs(gear.FixedBindings)do if not seen[id]then return false,'OrphanFixedGearBinding'end end end
 return true
end
function G.ValidateLegacy(p,uid)
 if type(p.Gear)~='table'or (p.Gear.FixedLoadoutVersion~=nil or p.Gear.FixedBindings~=nil)then return false,'InvalidLegacyGearVersion'end
 return validateLoadouts(p,uid,true)
end
function G.Validate(p,uid)
 if type(p.Gear)~='table'or p.Gear.FixedLoadoutVersion~=G.FixedLoadoutVersion then return false,'InvalidFixedGearVersion'end
 return validateLoadouts(p,uid,false)
end
-- Deterministic preservation: reserve every compatible previous slot first;
-- then the best unused matching historical item (level, earned proficiency,
-- stable ID). Never duplicate/reassign an already fixed item. Unused old
-- items remain owned, read-only until a newly acquired matching frame needs
-- one. New frame-included IDs are stable and don't consume legacy serials.
local function bestAvailable(gear,weaponId,used)
 local best,bestItem=nil,nil
 for id,item in pairs(gear.Items)do
  if not used[id] and item.WeaponId==weaponId and string.sub(id,1,5)=='Gear_' then
   if not bestItem or item.Level>bestItem.Level or (item.Level==bestItem.Level and (item.Proficiency>bestItem.Proficiency or (item.Proficiency==bestItem.Proficiency and id<best)))then best,bestItem=id,item end
  end
 end
 return best
end
local function fillFrame(gear,uid,frameId,load,used,added)
 local def=G.FixedLoadouts[frameId];if not def then return false,'UnknownFrame'end
 for i,slot in ipairs(slotsOrder)do
  if not load[slot]then
   local id=bestAvailable(gear,def[slot],used)
   if not id then
    id=includedId(uid,frameId,i)
    if gear.Items[id]or added[id]then return false,'IncludedGearIdentityConflict'end
    added[id]={ItemId=id,WeaponId=def[slot],Level=1,Proficiency=0}
   end
   load[slot]=id;used[id]=true
  end
 end
 return true
end
function G.MigrateLegacy(p,uid)
 local ok,why=G.ValidateLegacy(p,uid);if not ok then return false,why end
 local gear=p.Gear;local loads,used,added={},{},{}
 for _,frameId in ipairs(G.FrameOrder)do if p.OwnedFrames[frameId]then
  local old=gear.Loadouts[frameId];local load={};loads[frameId]=load
  for _,slot in ipairs(slotsOrder)do local id=old[slot];local item=id and gear.Items[id]
   if item and item.WeaponId==G.FixedLoadouts[frameId][slot]then load[slot]=id;used[id]=true end
  end
 end end
 -- Never mutate the original old blob until every new record is valid.
 for _,frameId in ipairs(G.FrameOrder)do if loads[frameId]then
  local valid,reason=fillFrame(gear,uid,frameId,loads[frameId],used,added);if not valid then return false,reason end
 end end
 local candidate=clone(gear);candidate.Loadouts=loads;candidate.FixedLoadoutVersion=G.FixedLoadoutVersion;candidate.FixedBindings={}
 for frameId,load in pairs(loads)do for ordinal,key in ipairs(slotsOrder)do candidate.FixedBindings[load[key]]={FrameId=frameId,Slot=ordinal}end end
 for id,item in pairs(added)do candidate.Items[id]=item end
 local ok2,reason=validateLoadouts({Gear=candidate,OwnedFrames=p.OwnedFrames},uid,false);if not ok2 then return false,reason end
 p.Gear=candidate;return true
end
function G.New(uid)
 local p={OwnerUserId=uid,OwnedFrames={['GUPPY-01']={Rank=1}},Gear=G.NewLegacy(uid)}
 assert(G.MigrateLegacy(p,uid),'FixedStarterGearInvariant');return p.Gear
end
function G.GrantFrame(p,frameId)
 local gear=p.Gear;local frame=p.OwnedFrames[frameId]
 if gear.FixedLoadoutVersion~=G.FixedLoadoutVersion or not frame or not G.FixedLoadouts[frameId]or gear.Loadouts[frameId]~=nil then return false,'InvalidFixedFrameGrant'end
 local used={};for _,load in pairs(gear.Loadouts)do for _,slot in ipairs(slotsOrder)do if load[slot]then used[load[slot]]=true end end end
 local load,added={},{};local ok,why=fillFrame(gear,p.OwnerUserId,frameId,load,used,added);if not ok then return false,why end
 -- Stage both records on a copy, validate the complete profile's assignment
 -- before committing either. The enclosing frame buy is one durable mutation.
 local candidate=clone(gear);candidate.Loadouts[frameId]=load
 if type(candidate.FixedBindings)~='table'then return false,'MissingFixedGearBindings'end
 for ordinal,key in ipairs(slotsOrder)do if candidate.FixedBindings[load[key]] then return false,'FixedGearAlreadyBound'end;candidate.FixedBindings[load[key]]={FrameId=frameId,Slot=ordinal}end
 for id,item in pairs(added)do candidate.Items[id]=item end
 local valid,reason=G.Validate({Gear=candidate,OwnedFrames=p.OwnedFrames},p.OwnerUserId);if not valid then return false,reason end
 p.Gear=candidate;return true
end
function G.FindAssignment(gear,itemId)
 for frameId,slots in pairs(gear.Loadouts)do for i=1,2 do if slots['Slot'..i]==itemId then return frameId,i end end end
 return nil
end
function G.GetEquipped(p,frameId,slot)
 if frameId~=p.ActiveFrame or not integer(slot,1,2) or not p.OwnedFrames[frameId]then return nil end
 local gear=p.Gear;local def=G.FixedLoadouts[frameId]
 if type(gear)~='table'or gear.FixedLoadoutVersion~=G.FixedLoadoutVersion or not def or type(gear.Loadouts)~='table'or type(gear.Items)~='table'or type(gear.FixedBindings)~='table'then return nil end
 local load=gear.Loadouts[frameId];if type(load)~='table'or not load.Slot1 or not load.Slot2 or load.Slot1==load.Slot2 then return nil end
 -- Hot path exact type/identity fence, no full inventory clone. The durable
 -- profile validator proves global assignment uniqueness at every commit.
 for i,key in ipairs(slotsOrder)do
  local id=load[key];local item=gear.Items[id]
  if type(id)~='string'or type(item)~='table'or item.ItemId~=id or item.WeaponId~=def[key]then return nil end
  local binding=gear.FixedBindings[id];if type(binding)~='table'or binding.FrameId~=frameId or binding.Slot~=i then return nil end
  if string.sub(id,1,10)=='FixedGear_'and id~=includedId(p.OwnerUserId,frameId,i)then return nil end
  -- Fixed catalog has four frames/eight slots: bounded exact identity
  -- rejection even if a corrupt in-memory proof duplicated a same-type item.
  for _,otherFrame in ipairs(G.FrameOrder)do if otherFrame~=frameId then local other=gear.Loadouts[otherFrame];if type(other)=='table'and (other.Slot1==id or other.Slot2==id)then return nil end end end
 end
 local used,cap=G.Used(gear,load),G.Capacity(frameId,p.OwnedFrames[frameId].Rank)
 if not used or not cap or used>cap then return nil end
 local item=gear.Items[load['Slot'..slot]];return {ItemId=item.ItemId,WeaponId=item.WeaponId,Level=item.Level,EnergyCost=G.Items[item.WeaponId].EnergyCost,Proficiency=item.Proficiency,Slot=slot,FrameId=frameId}
end
function G.Apply(p,action,d)
 if G.IsRetiredAction(action)then return false,'FixedLoadout'end
 if action~='UpgradeWeapon'then return false,'UnknownGearAction'end
 local gear=p.Gear;local result={Action=action};local item=gear.Items[d.ItemId];if not item then return false,'GearNotOwned'end
 local frameId,slot=G.FindAssignment(gear,d.ItemId);local fixed=frameId and G.FixedLoadouts[frameId]
 if not fixed or fixed['Slot'..slot]~=item.WeaponId then return false,'ArchivedGearReadOnly'end
 if item.Level>=3 then return false,'GearMaxLevel'end
 local def=G.Items[item.WeaponId];local cost,required=def.UpgradeCosts[item.Level],def.ProficiencyRequired[item.Level]
 if item.Proficiency<required then return false,{Reason='GearProficiencyRequired',Current=item.Proficiency,Required=required}end
 if p.Coins<cost then return false,'InsufficientCoins'end
 p.Coins-=cost;item.Level+=1;result.ItemId=item.ItemId;result.Level=item.Level;result.CoinsSpent=cost;result.EnergyCost=def.EnergyCost;result.FrameId=frameId;result.Slot=slot
 return true,result
end
function G.RecordUse(p,itemId,amount)
 if not integer(amount,1,10) then return false,'InvalidGearUse' end
 local item=p.Gear.Items[itemId];if not item then return false,'GearNotOwned' end
 -- A trusted exact historical batch remains durable even if legacy gear
 -- became archived during migration. No new unassigned use is authorized.
 local before=item.Proficiency;item.Proficiency=math.min(G.MaxProficiency,before+amount)
 return true,{ItemId=itemId,Proficiency=item.Proficiency,Added=item.Proficiency-before}
end
function G.View(p)
 local inventory,loads,catalog,counts,assigned,archived={},{},{},{},{},{}
 for _,id in ipairs(G.Order)do counts[id]=0;assigned[id]=0;archived[id]=0 end
 for id,item in pairs(p.Gear.Items)do
  local d=G.Items[item.WeaponId];local row=clone(item);row.Name=d.Name;row.EnergyCost=d.EnergyCost
  row.EquippedFrameId,row.EquippedSlot=G.FindAssignment(p.Gear,id);row.Assigned=row.EquippedFrameId~=nil;row.Archived=not row.Assigned;row.Upgradeable=row.Assigned and item.Level<3
  if row.Upgradeable then row.NextUpgradeCost=d.UpgradeCosts[item.Level];row.NextProficiencyRequired=d.ProficiencyRequired[item.Level]end
  inventory[id]=row;counts[item.WeaponId]+=1;if row.Assigned then assigned[item.WeaponId]+=1 else archived[item.WeaponId]+=1 end
 end
 for frameId,slots in pairs(p.Gear.Loadouts)do local f=p.OwnedFrames[frameId];local used,cap=G.Used(p.Gear,slots),G.Capacity(frameId,f.Rank);loads[frameId]={Slot1=slots.Slot1,Slot2=slots.Slot2,EnergyUsed=used,EnergyCapacity=cap,Valid=used~=nil and cap~=nil and used<=cap,Fixed=true}end
 for id,d in pairs(G.Items)do local row=clone(d);row.Unlocked=G.IsUnlocked(p,id);row.OwnedCount=counts[id];row.AssignedCount=assigned[id];row.Purchasable=false;catalog[id]=row end
 return {FixedLoadout=true,FixedLoadouts=clone(G.FixedLoadouts),Inventory=inventory,OwnedCounts=counts,AssignedCounts=assigned,ArchivedCounts=archived,Loadouts=loads,Catalog=catalog}
end
return G
