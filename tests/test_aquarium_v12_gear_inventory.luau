--!nonstrict
-- Abstract fictional item inventory, budget and persistence, not combat tests.
local G=require('../src/aquarium/GearCatalog')
local P=require('../src/aquarium/AquariumProfile')
local C=require('../src/aquarium/AquariumCatalog')
local R=require('../src/aquarium/AquariumRules')
local A=require('../src/aquarium/AquariumService')
local Store=require('../src/aquarium/ProfileStore')
local checks=0;local function check(v,msg)checks+=1;assert(v,msg or 'check '..checks)end;local function eq(x,y,msg)check(x==y,(msg or '')..' expected '..tostring(y)..' got '..tostring(x))end
local energy={BubbleRepeater=2,SonicDisruptor=3,TetherHarpoon=4,ArcLance=5}
local baseCapacity={['GUPPY-01']=4,['MANTA-02']=6,['TORTOISE-03']=8,['KRAKEN-04']=10}
local now=1700500000
for id,n in pairs(energy)do eq(G.Items[id].EnergyCost,n)end
-- Enumerate every two-slot combination and rank of all four frames against
-- their exact abstract budget, including empty, same-type distinct items.
for frameId,base in pairs(baseCapacity)do for rank=1,3 do
 eq(G.Capacity(frameId,rank),base+rank-1)
 for _,id1 in ipairs(G.Order)do for _,id2 in ipairs(G.Order)do
  local p=P.New(998,now);p.Tier=4;p.Coins=100000
  for id in pairs(G.BaseCapacity)do if not p.OwnedFrames[id]then p.OwnedFrames[id]={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={}};p.Gear.Loadouts[id]={}end end
  p.OwnedFrames[frameId].Rank=rank
  local ok,a=G.Apply(p,'BuyWeapon',{WeaponId=id1});check(ok);local ok2,b=G.Apply(p,'BuyWeapon',{WeaponId=id2});check(ok2);check(a.ItemId~=b.ItemId)
  local slots=p.Gear.Loadouts[frameId];slots.Slot1=nil;slots.Slot2=nil
  local first,reason=G.Apply(p,'EquipWeapon',{FrameId=frameId,Slot=1,ItemId=a.ItemId})
  if energy[id1]>base+rank-1 then check(not first);eq(reason.Used,energy[id1]);eq(reason.Capacity,base+rank-1)
  else
   check(first);local second,info=G.Apply(p,'EquipWeapon',{FrameId=frameId,Slot=2,ItemId=b.ItemId});local expected=energy[id1]+energy[id2]<=base+rank-1;eq(second,expected)
   if expected then eq(info.EnergyUsed,energy[id1]+energy[id2]);eq(slots.Slot2,b.ItemId)else eq(info.Reason,'EnergyOverCapacity');eq(info.Used,energy[id1]+energy[id2]);eq(info.Capacity,base+rank-1);eq(slots.Slot2,nil);eq(slots.Slot1,a.ItemId)end
  end
  check(G.Validate(p,998))
 end end
end end
-- Actual datastore transaction path; no synthetic currency in player loop.
local db={Rows={},FailAfter=false};function db:GetAsync(k)return P.Copy(self.Rows[k])end;function db:UpdateAsync(k,fn)local v=fn(P.Copy(self.Rows[k]));if v then self.Rows[k]=P.Copy(v)end;if self.FailAfter then self.FailAfter=false;error('lost response')end;return P.Copy(v)end
local tokens=0;local proofRegistry={}
local function setup(job)
 local s=Store.new({Backend=db,StoreName=Store.StoreName,Clock=function()return now end,Token=function()tokens+=1;return 'token-'..tokens end,JobId=job,LegacyReader=function()return true,{Version=1,Status='Complete'}end})
 local a=A.new({Store=s,Clock=function()return now end,AuthorizeOwner=function()return true end,IsDocked=function()return true end,CanCapture=function()return true end,VerifyGearUse=function(uid,generation,itemId,count,proof)return proofRegistry[proof]==uid..':'..generation..':'..itemId..':'..count end})
 return a,s
end
local a,s=setup('gear-a');local uid=901;local admitted,ad=a:Admit(uid);check(admitted);local gen=ad.Generation;local starter='Gear_'..uid..'_1';local state=a:GetOwnerState(uid)
eq(state.Gear.OwnedCounts.BubbleRepeater,1);eq(state.Gear.Loadouts['GUPPY-01'].Slot1,starter);eq(state.Gear.Loadouts['GUPPY-01'].Slot2,nil);eq(state.Gear.Loadouts['GUPPY-01'].EnergyUsed,2);eq(state.Gear.Loadouts['GUPPY-01'].EnergyCapacity,4);eq(state.Gear.Inventory[starter].Level,1)
local serial=0
local function op(action,data,seq,req)local p=a:GetOwnerState(uid);serial+=1;return a:ApplyOwner(uid,{Generation=gen,Sequence=seq or p.NextSequence,RequestId=req or ('op-'..serial),Action=action,Payload=data})end
local function must(action,data)local r=op(action,data);check(r.Ok,tostring(r.Reason));return r end
local function trip(n)
 for i,sp in ipairs({'PEBBLEFIN','DARTFIN','BRISTLEBACK'})do local ok,r=a:SecureSpecimen(uid,gen,'gear/capture/'..n..'/'..i,sp,'Standard','GUPPY-01');check(ok,tostring(r))end
 check(a:Unload(uid,gen,'gear/unload/'..n));local p=a:GetOwnerState(uid)
 for id,x in pairs(p.Specimens)do if x.Location=='Stored' and x.Sellable then must('Sell',{SpecimenId=id,Confirm=true})end end
end
eq(op('BuyWeapon',{WeaponId='BubbleRepeater'}).Reason,'InsufficientCoins');eq(op('BuyWeapon',{WeaponId='ArcLance'}).Reason,'GearResearchRequired');trip(1)
local second=must('BuyWeapon',{WeaponId='BubbleRepeater'}).Result.ItemId;check(second~=starter);local equipped=must('EquipWeapon',{FrameId='GUPPY-01',Slot=2,ItemId=second});eq(equipped.Result.EnergyUsed,4);eq(equipped.State.Gear.OwnedCounts.BubbleRepeater,2)
eq(op('EquipWeapon',{FrameId='GUPPY-01',Slot=2,ItemId=starter}).Reason,'GearAlreadyEquipped');eq(op('EquipWeapon',{FrameId='GUPPY-01',Slot=3,ItemId=second}).Reason,'InvalidSlot');eq(op('EquipWeapon',{FrameId='GUPPY-01',Slot=1,ItemId='Gear_999_1'}).Reason,'GearNotOwned')
trip(2);local sonic=must('BuyWeapon',{WeaponId='SonicDisruptor'}).Result.ItemId
local over=op('EquipWeapon',{FrameId='GUPPY-01',Slot=2,ItemId=sonic});check(not over.Ok);eq(over.Reason,'EnergyOverCapacity');eq(over.Result.Used,5);eq(over.Result.Capacity,4);eq(a:GetOwnerState(uid).Gear.Loadouts['GUPPY-01'].Slot2,second)
must('RemoveWeapon',{FrameId='GUPPY-01',Slot=1});must('EquipWeapon',{FrameId='GUPPY-01',Slot=2,ItemId=sonic});eq(a:GetOwnerState(uid).Gear.Loadouts['GUPPY-01'].EnergyUsed,3)
local gear=a:GetEquippedGear(uid,gen,'GUPPY-01',2);eq(gear.ItemId,sonic);eq(gear.WeaponId,'SonicDisruptor');eq(gear.Level,1);eq(a:GetEquippedGear(uid,gen+1,'GUPPY-01',2),nil);eq(a:GetEquippedGear(uid,gen,'MANTA-02',2),nil)
local denied,why=a:RecordGearUse(uid,gen,'gear/proficiency/fake',sonic,8,{});check(not denied);eq(why,'InvalidServerContext')
local proof={};proofRegistry[proof]=uid..':'..gen..':'..sonic..':8';local credited,r=a:RecordGearUse(uid,gen,'gear/proficiency/real1',sonic,8,proof);check(credited);eq(r.Proficiency,8)
local again,replay=a:RecordGearUse(uid,gen,'gear/proficiency/real1',sonic,8,proof);check(again);eq(replay.Proficiency,8);eq(a:GetOwnerState(uid).Gear.Inventory[sonic].Proficiency,8)
trip(3);trip(4);local up=must('UpgradeWeapon',{ItemId=sonic});eq(up.Result.Level,2);eq(up.Result.EnergyCost,3);eq(up.State.Gear.Inventory[sonic].Proficiency,8);eq(up.State.Gear.Loadouts['GUPPY-01'].EnergyUsed,3)
local tooSoon=op('UpgradeWeapon',{ItemId=sonic});eq(tooSoon.Reason,'GearProficiencyRequired');eq(tooSoon.Result.Current,8);eq(tooSoon.Result.Required,24)
-- Historical trusted use batch survives explicit remove before persistence.
local historical={};proofRegistry[historical]=uid..':'..gen..':'..sonic..':10';must('RemoveWeapon',{FrameId='GUPPY-01',Slot=2});local saved,h=a:RecordGearUse(uid,gen,'gear/proficiency/historical',sonic,10,historical);check(saved);eq(h.Proficiency,18)
local invalid,iv=a:RecordGearUse(uid,gen,'gear/proficiency/invalid',sonic,11,historical);check(not invalid);eq(iv,'InvalidGearUse')
-- Ambiguous purchase: exactly one physical item after durable receipt retry.
trip(5);local prior=a:GetOwnerState(uid);local seq=prior.NextSequence;db.FailAfter=true
local lost=op('BuyWeapon',{WeaponId='BubbleRepeater'},seq,'purchase-ambiguous');check(not lost.Ok);eq(lost.Reason,'SavePending');eq(a:GetOwnerState(uid).Gear.OwnedCounts.BubbleRepeater,2)
local recovered=op('BuyWeapon',{WeaponId='BubbleRepeater'},seq,'purchase-ambiguous');check(recovered.Ok);eq(recovered.State.Gear.OwnedCounts.BubbleRepeater,3);eq(recovered.State.Coins,prior.Coins-250)
check(a:Release(uid,gen));local other,otherStore=setup('gear-b');local rejoin,new=other:Admit(uid);check(rejoin);local persisted=other:GetOwnerState(uid);eq(persisted.Gear.OwnedCounts.BubbleRepeater,3);eq(persisted.Gear.Inventory[sonic].Level,2);eq(persisted.Gear.Inventory[sonic].Proficiency,18);eq(persisted.Gear.Loadouts['GUPPY-01'].Slot1,nil);eq(persisted.Gear.Loadouts['GUPPY-01'].Slot2,nil)
-- Explicit pre-gear V1 to V2 migration preserves a nonempty collection and
-- Coins, saved legacy record, frame data. Adds only one starter once.
local old=P.New(902,now,{Version=1,Status='Complete',LegacyProfileFound=true,LegacyProfile={Marks=799,UnlockedCosmetics={Old=true}}});old.Coins=987;local captured,rec=R.SecureSpecimen(old,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',now);check(captured);check(R.Unload(old,now));check(R.ApplyOwner(old,'Exhibit',{SpecimenId=rec.SpecimenId,TankId='TankStarterA'},now));old.Gear=nil;old.SchemaVersion=1;db.Rows.User_902={Data=P.Copy(old)}
local migrated,ma=other:Admit(902);check(migrated);local after=other:GetOwnerState(902);eq(after.SchemaVersion,2);eq(after.Coins,987);eq(after.Specimens[rec.SpecimenId].Location,'Exhibited');eq(after.Gear.OwnedCounts.BubbleRepeater,1);eq(after.Gear.Loadouts['GUPPY-01'].Slot1,'Gear_902_1');check(after.LegacyAccount.UnlockedCosmetics.Old);check(other:Release(902,ma.Generation));local rj=other:Admit(902);check(rj);eq(other:GetOwnerState(902).Gear.OwnedCounts.BubbleRepeater,1)
print('Abstract fictional gear inventory: '..checks..' assertions passed')
