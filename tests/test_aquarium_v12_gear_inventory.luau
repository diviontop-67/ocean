--!nonstrict
-- Actual fixed abstract inventory, durable legacy migration, and owner
-- transaction proof. No combat parameters or weapon mechanics tested here.
local G=require('../src/aquarium/GearCatalog')
local P=require('../src/aquarium/AquariumProfile')
local C=require('../src/aquarium/AquariumCatalog')
local R=require('../src/aquarium/AquariumRules')
local A=require('../src/aquarium/AquariumService')
local Store=require('../src/aquarium/ProfileStore')
local checks=0;local function check(v,msg)checks+=1;assert(v,msg or 'check '..checks)end;local function eq(x,y,msg)check(x==y,(msg or '')..' expected '..tostring(y)..' got '..tostring(x))end
local function same(a,b)if type(a)~=type(b)then return false end;if type(a)~='table'then return a==b end;for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local energy={BubbleRepeater=2,SonicDisruptor=3,TetherHarpoon=4,ArcLance=5}
local baseCapacity={['GUPPY-01']=4,['MANTA-02']=6,['TORTOISE-03']=8,['KRAKEN-04']=10}
local expected={['GUPPY-01']={'BubbleRepeater','BubbleRepeater'},['MANTA-02']={'BubbleRepeater','SonicDisruptor'},['TORTOISE-03']={'SonicDisruptor','TetherHarpoon'},['KRAKEN-04']={'TetherHarpoon','ArcLance'}}
local now=1700500000
for id,n in pairs(energy)do eq(G.Items[id].EnergyCost,n)end
local roleExpected={['GUPPY-01']='Collector',['MANTA-02']='Scout',['TORTOISE-03']='Defense',['KRAKEN-04']='Attack'}
local roleView=R.UnlockView(P.New(997,now));for f,role in pairs(roleExpected)do eq(C.Frames[f].Role,role);eq(roleView[f].Role,role);eq(roleView[f].RoleDescription,C.Frames[f].RoleDescription)end
local function owned()return {Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={},OwnedModules={}}end
local function assertFixed(p)
 check(G.Validate(p,p.OwnerUserId));local seen={}
 for f,row in pairs(p.OwnedFrames)do
  local slots=p.Gear.Loadouts[f];check(slots and slots.Slot1 and slots.Slot2 and slots.Slot1~=slots.Slot2)
  for i,id in ipairs({slots.Slot1,slots.Slot2})do eq(p.Gear.Items[id].WeaponId,expected[f][i]);check(not seen[id]);seen[id]=true end
  eq(G.Used(p.Gear,slots),energy[expected[f][1]]+energy[expected[f][2]]);check(G.Used(p.Gear,slots)<=G.Capacity(f,row.Rank))
 end
end
-- Fresh starter and every actual frame purchase; exactly two unique items
-- per owned frame, existing price and energy. All rank capacities unchanged.
local p=P.New(998,now);eq(p.SchemaVersion,3);eq(p.Coins,C.StartCoins);assertFixed(p);eq(p.Gear.Loadouts['GUPPY-01'].Slot1,'Gear_998_1');eq(p.Gear.Loadouts['GUPPY-01'].Slot2,G.IncludedId(998,'GUPPY-01',2));p.Tier=4;p.ResearchStars=16;p.Coins=100000
local original=P.Copy(p.Gear.Loadouts['GUPPY-01'])
for _,f in ipairs(G.FrameOrder)do
 for rank=1,3 do eq(G.Capacity(f,rank),baseCapacity[f]+rank-1)end
 if f~='GUPPY-01'then local before=p.Coins;local ok,r=R.ApplyOwner(p,'BuyFrame',{FrameId=f},now);check(ok,tostring(r));eq(r.CoinsSpent,C.Frames[f].Price);eq(p.Coins,before-C.Frames[f].Price);assertFixed(p)end
end
check(same(original,p.Gear.Loadouts['GUPPY-01']));local all=P.Copy(p.Gear)
for _,f in ipairs(G.FrameOrder)do
 check(R.ApplyOwner(p,'SelectFrame',{FrameId=f},now));check(same(p.Gear,all),'selection does not grant or move items')
 for i=1,2 do local g=G.GetEquipped(p,f,i);eq(g.WeaponId,expected[f][i]);eq(g.ItemId,p.Gear.Loadouts[f]['Slot'..i]);eq(g.FrameId,f);eq(g.Slot,i)end
 for _,other in ipairs(G.FrameOrder)do if other~=f then eq(G.GetEquipped(p,other,1),nil)end end
 eq(G.GetEquipped(p,f,3),nil);eq(G.GetEquipped(p,f,0),nil)
end
for _,action in ipairs({'BuyWeapon','EquipWeapon','RemoveWeapon'})do local before=P.Copy(p);local ok,why=G.Apply(p,action,{WeaponId='ArcLance',FrameId='GUPPY-01',Slot=1,ItemId='Gear_998_1'});check(not ok);eq(why,'FixedLoadout');check(same(p,before))end
local corrupt=P.Copy(p);corrupt.Gear.Loadouts['KRAKEN-04'].Slot1=corrupt.Gear.Loadouts['GUPPY-01'].Slot1;check(not G.Validate(corrupt,998));eq(G.GetEquipped(corrupt,'KRAKEN-04',1),nil);eq(P.Reconcile(corrupt,998,now),nil)
corrupt=P.Copy(p);corrupt.Gear.Loadouts['KRAKEN-04'].Slot2=nil;check(not G.Validate(corrupt,998));eq(P.Reconcile(corrupt,998,now),nil)
local carry=P.Copy(p);carry.Gear.Loadouts['KRAKEN-04'].Slot2=carry.Gear.Loadouts['KRAKEN-04'].Slot1;check(not G.Validate(carry,998));eq(G.GetEquipped(carry,'KRAKEN-04',2),nil)
local cross=P.Copy(p);cross.ActiveFrame='MANTA-02';cross.Gear.Loadouts['MANTA-02'].Slot1=cross.Gear.Loadouts['GUPPY-01'].Slot1;check(not G.Validate(cross,998));eq(G.GetEquipped(cross,'MANTA-02',1),nil,'same-type cross-frame duplicate rejected hot path')
local noMoney=P.New(999,now);noMoney.Tier=4;noMoney.ResearchStars=16;noMoney.Coins=0;local b=P.Copy(noMoney.Gear);local one,why=R.ApplyOwner(noMoney,'BuyFrame',{FrameId='MANTA-02'},now);check(not one);eq(why,'InsufficientCoins');check(same(noMoney.Gear,b));eq(noMoney.OwnedFrames['MANTA-02'],nil)
-- A fully populated genuine V2 shape (24 historical items, eight/type),
-- including old compatible/incompatible assignments, money and old receipts.
local uid=901;local old=P.New(uid,now,{Version=1,Status='Complete'});old.SchemaVersion=2;old.Gear=G.NewLegacy(uid);old.Coins=9876;old.Tier=4;old.ResearchStars=16;old.Revision=12;old.NextSequence=8
for _,f in ipairs(G.FrameOrder)do old.OwnedFrames[f]=owned();if f~='GUPPY-01'then old.Gear.Loadouts[f]={}end end
local function legacyId(i)return 'Gear_'..uid..'_'..i end
for i=2,24 do local id=legacyId(i);local w=if i<=8 then 'BubbleRepeater' elseif i<=16 then 'SonicDisruptor' else 'TetherHarpoon';old.Gear.Items[id]={ItemId=id,WeaponId=w,Level=if i%3==0 then 3 else 1,Proficiency=i*7}end
old.Gear.NextId=25
old.Gear.Loadouts['GUPPY-01']={Slot1=legacyId(9)} -- previously owned but wrong fixed type
old.Gear.Loadouts['MANTA-02']={Slot1=legacyId(2),Slot2=legacyId(10)} -- exact compatible should be preserved
old.Gear.Loadouts['TORTOISE-03']={Slot1=legacyId(3),Slot2=legacyId(17)}
old.Gear.Loadouts['KRAKEN-04']={Slot1=legacyId(18),Slot2=legacyId(19)}
local oldRequest='old-purchase';local fp=oldRequest..'|BuyWeapon|WeaponId=string:'..#'BubbleRepeater'..':BubbleRepeater'
P.Remember(old,'owner:7',fp,{Action='BuyWeapon',ItemId=legacyId(8),WeaponId='BubbleRepeater',CoinsSpent=250,Sequence=7,RequestId=oldRequest,Revision=12})
check(G.ValidateLegacy(old,uid));local originalOld=P.Copy(old);local migrated,reason=P.Reconcile(old,uid,now);check(migrated,tostring(reason));eq(migrated.SchemaVersion,3);check(same(old,originalOld),'raw old profile unchanged');eq(migrated.Coins,old.Coins);eq(migrated.NextSequence,old.NextSequence);eq(migrated.Revision,old.Revision);eq(migrated.Gear.NextId,25);check(same(migrated.Receipts,old.Receipts));check(same(migrated.ReceiptOrder,old.ReceiptOrder));assertFixed(migrated)
for id,item in pairs(old.Gear.Items)do check(same(migrated.Gear.Items[id],item),'legacy physical item preserved exactly')end
for _,f in ipairs({'MANTA-02','TORTOISE-03','KRAKEN-04'})do for i=1,2 do local key='Slot'..i;local id=old.Gear.Loadouts[f][key];if id and old.Gear.Items[id].WeaponId==expected[f][i]then eq(migrated.Gear.Loadouts[f][key],id)end end end
local view=G.View(migrated);eq(view.FixedLoadout,true);eq(view.Loadouts['KRAKEN-04'].Slot2,G.IncludedId(uid,'KRAKEN-04',2));eq(view.Inventory[view.Loadouts['KRAKEN-04'].Slot2].WeaponId,'ArcLance');local assignedCount,archiveCount=0,0;local archiveId=nil
for id,row in pairs(view.Inventory)do if row.Assigned then assignedCount+=1;check(not row.Archived)else archiveCount+=1;check(row.Archived and not row.Upgradeable and row.NextUpgradeCost==nil);archiveId=id end end
eq(assignedCount,8);eq(archiveCount,17);for _,d in pairs(view.Catalog)do eq(d.Purchasable,false)end
check(same(P.Reconcile(migrated,uid,now),migrated),'idempotent schema 3')

-- Swapping two same-type *historical* IDs without duplicating either also
-- fails the independently persisted frame/slot binding. No automatic repair.
local swapped=P.Copy(migrated);local ga=swapped.Gear.Loadouts['GUPPY-01'];local ma=swapped.Gear.Loadouts['MANTA-02'];ga.Slot1,ma.Slot1=ma.Slot1,ga.Slot1;swapped.ActiveFrame='MANTA-02';check(not G.Validate(swapped,uid));eq(G.GetEquipped(swapped,'MANTA-02',1),nil);eq(P.Reconcile(swapped,uid,now),nil)

local invalid=P.Copy(old);invalid.Gear.Loadouts['MANTA-02'].Slot1=legacyId(9);eq(P.Reconcile(invalid,uid,now),nil,'legacy duplicates fail closed')
invalid=P.Copy(migrated);invalid.SchemaVersion=4;eq(P.Reconcile(invalid,uid,now),nil,'future schema rejected');invalid=P.Copy(migrated);invalid.Gear.FixedLoadoutVersion=nil;eq(P.Reconcile(invalid,uid,now),nil,'current schema never auto regrant')
-- Real memory-backed durable entrypoint. Historical exact retired receipt
-- replay immutable; fresh retired actions do not debit/write/advance seq.
local db={Rows={['User_'..uid]={Data=P.Copy(old)}},FailAfter=false,FailBefore=false,Writes=0};function db:GetAsync(k)return P.Copy(self.Rows[k])end;function db:UpdateAsync(k,fn)if self.FailBefore then self.FailBefore=false;error('prewrite failure')end;local v=fn(P.Copy(self.Rows[k]));if v then self.Rows[k]=P.Copy(v);self.Writes+=1 end;if self.FailAfter then self.FailAfter=false;error('lost response')end;return P.Copy(v)end
local tokens,authorizes=0,0;local proofRegistry={};local docked=true;local allowed=true
local function setup(job)
 local s=Store.new({Backend=db,StoreName=Store.StoreName,Clock=function()return now end,Token=function()tokens+=1;return 'fixed-token-'..tokens end,JobId=job,LegacyReader=function()return true,{Version=1,Status='Complete'}end})
 local a=A.new({Store=s,Clock=function()return now end,AuthorizeOwner=function()authorizes+=1;return allowed end,IsDocked=function()return docked end,CanCapture=function()return true end,VerifyGearUse=function(u,g,id,n,proof)return proofRegistry[proof]==u..':'..g..':'..id..':'..n end})
 return a,s
end
local a,s=setup('fixed-a');local admitted,ad=a:Admit(uid);check(admitted,tostring(ad));local gen=ad.Generation;local state=a:GetOwnerState(uid);eq(state.SchemaVersion,3);eq(state.Coins,old.Coins);local serial=0
local function op(action,data,seq,req,who,generation)
 local id=who or uid;local p=a:GetOwnerState(id);serial+=1;return a:ApplyOwner(id,{Generation=generation or gen,Sequence=seq or p.NextSequence,RequestId=req or ('fixed-op-'..serial),Action=action,Payload=data})
end
local writes=db.Writes;local auth=authorizes;allowed=false;docked=false
local replay=op('BuyWeapon',{WeaponId='BubbleRepeater'},7,oldRequest);check(replay.Ok and replay.Replayed);eq(replay.Result.ItemId,legacyId(8));eq(replay.State.Coins,old.Coins);eq(db.Writes,writes);eq(authorizes,auth)
eq(op('BuyWeapon',{WeaponId='ArcLance'},7,oldRequest).Reason,'TransactionConflict')
for _,action in ipairs({'BuyWeapon','EquipWeapon','RemoveWeapon'})do local payload=if action=='BuyWeapon'then {WeaponId='ArcLance'}elseif action=='EquipWeapon'then {FrameId='KRAKEN-04',Slot=1,ItemId=legacyId(3)}else {FrameId='GUPPY-01',Slot=2};eq(op(action,payload).Reason,'FixedLoadout')end
eq(db.Writes,writes);eq(authorizes,auth);eq(a:GetOwnerState(uid).NextSequence,state.NextSequence);eq(a:GetOwnerState(uid).Coins,state.Coins)
eq(op('EquipWeapon',{FrameId='GUPPY-01',Slot=1,ItemId='Gear_2_1',OwnerUserId=uid}).Reason,'BadPayload')
allowed=true;docked=true
eq(op('UpgradeWeapon',{ItemId=archiveId}).Reason,'ArchivedGearReadOnly');eq(a:GetOwnerState(uid).Coins,state.Coins)
-- Historical server-only use can still settle an archived item, without a
-- new client equip or downgrade. Exact receipt replay only once.
local item=a:GetOwnerState(uid).Gear.Inventory[archiveId];local before=item.Proficiency;local proof={};proofRegistry[proof]=uid..':'..gen..':'..archiveId..':8';check(not a:RecordGearUse(uid,gen,'bad-proof',archiveId,8,{}));local got,r=a:RecordGearUse(uid,gen,'old-use',archiveId,8,proof);check(got);eq(r.Proficiency,math.min(G.MaxProficiency,before+8));local again,ar=a:RecordGearUse(uid,gen,'old-use',archiveId,8,proof);check(again);eq(ar.Proficiency,r.Proficiency)
-- New owner receives two slots; actual BuyFrame failure before/after ack,
-- exact durable receipt retry, one charge and only one stable set of gear.
local newUid=902;local seed=P.New(newUid,now,{Version=1,Status='Complete'});seed.Tier=3;seed.ResearchStars=10;seed.Coins=3000;db.Rows['User_'..newUid]={Data=seed};local yes,newAd=a:Admit(newUid);check(yes);local newGen=newAd.Generation;local beforeNew=a:GetOwnerState(newUid);local seq=beforeNew.NextSequence
allowed=false;eq(op('BuyFrame',{FrameId='MANTA-02'},seq,'blocked',newUid,newGen).Reason,'OwnerInteractionRequired');allowed=true;docked=false;eq(op('BuyFrame',{FrameId='MANTA-02'},seq,'undocked',newUid,newGen).Reason,'DockRequired');docked=true
local exactReq='atomic-buy-frame';db.FailBefore=true;local aborted=op('BuyFrame',{FrameId='MANTA-02'},seq,exactReq,newUid,newGen);check(not aborted.Ok);eq(aborted.Reason,'SavePending');eq(db.Rows['User_'..newUid].Data.OwnedFrames['MANTA-02'],nil);eq(db.Rows['User_'..newUid].Data.Coins,beforeNew.Coins)
db.FailAfter=true;local lost=op('BuyFrame',{FrameId='MANTA-02'},seq,exactReq,newUid,newGen);check(not lost.Ok);eq(lost.Reason,'SavePending');eq(a:GetOwnerState(newUid).OwnedFrames['MANTA-02'],nil)
local recovered=op('BuyFrame',{FrameId='MANTA-02'},seq,exactReq,newUid,newGen);check(recovered.Ok,tostring(recovered.Reason));eq(recovered.State.Coins,beforeNew.Coins-C.Frames['MANTA-02'].Price);local fixed=P.Copy(recovered.State.Gear.Loadouts['MANTA-02']);check(fixed.Slot1 and fixed.Slot2 and fixed.Slot1~=fixed.Slot2)
local re=op('BuyFrame',{FrameId='MANTA-02'},seq,exactReq,newUid,newGen);check(re.Ok and re.Replayed);eq(re.State.Coins,recovered.State.Coins);check(same(re.State.Gear.Loadouts['MANTA-02'],fixed))
local selected=op('SelectFrame',{FrameId='MANTA-02'},nil,nil,newUid,newGen);check(selected.Ok);eq(a:GetEquippedGear(newUid,newGen,'MANTA-02',1).ItemId,fixed.Slot1);eq(a:GetEquippedGear(newUid,newGen,'MANTA-02',2).ItemId,fixed.Slot2);eq(a:GetEquippedGear(newUid,newGen,'GUPPY-01',1),nil);eq(a:GetEquippedGear(newUid,newGen+1,'MANTA-02',1),nil)
local ownedGear=selected.State.Gear.Inventory[fixed.Slot2];eq(op('UpgradeWeapon',{ItemId=fixed.Slot2},nil,nil,newUid,newGen).Reason,'GearProficiencyRequired');local pr={};proofRegistry[pr]=newUid..':'..newGen..':'..fixed.Slot2..':8';check(a:RecordGearUse(newUid,newGen,'fixed-use',fixed.Slot2,8,pr));local upgrade=op('UpgradeWeapon',{ItemId=fixed.Slot2},nil,nil,newUid,newGen);check(upgrade.Ok);eq(upgrade.Result.Level,2);eq(upgrade.Result.CoinsSpent,G.Items[ownedGear.WeaponId].UpgradeCosts[1]);eq(upgrade.State.Gear.Loadouts['MANTA-02'].Slot2,fixed.Slot2)
check(a:Release(newUid,newGen));local other=setup('fixed-b');local joined,new=other:Admit(newUid);check(joined);local after=other:GetOwnerState(newUid);check(same(after.Gear.Loadouts['MANTA-02'],upgrade.State.Gear.Loadouts['MANTA-02']));eq(after.Gear.Inventory[fixed.Slot2].Level,2);eq(after.Gear.Inventory[fixed.Slot2].Proficiency,8)
-- Pre-gear V1 additive migration preserves actual collection and exact coins.
local pre=P.New(903,now,{Version=1,Status='Complete',LegacyProfileFound=true,LegacyProfile={Marks=799,UnlockedCosmetics={Old=true}}});pre.Coins=987;local caught,rec=R.SecureSpecimen(pre,'PEBBLEFIN','Standard','GUPPY-01',1,'Secure',now);check(caught);check(R.Unload(pre,now));check(R.ApplyOwner(pre,'Exhibit',{SpecimenId=rec.SpecimenId,TankId='TankStarterA'},now));pre.Gear=nil;pre.SchemaVersion=1;local afterV1,pwhy=P.Reconcile(pre,903,now);check(afterV1,tostring(pwhy));eq(afterV1.SchemaVersion,3);eq(afterV1.Coins,987);eq(afterV1.Specimens[rec.SpecimenId].Location,'Exhibited');assertFixed(afterV1);check(same(P.Reconcile(afterV1,903,now),afterV1))
print('Fixed fictional gear inventory / migration / durable owner entry: '..checks..' assertions passed')
