--!nonstrict
-- Actual canonical merchant partition and ephemeral server authority. No native
-- NPC click or DataStore mocked as an upload; actual transaction integration
-- below uses the existing in-memory backend and real AquariumService rules.
local Catalog=require('../src/aquarium/MerchantCatalog')
local S=require('../src/aquarium/MerchantAccessService')
local Profile=require('../src/aquarium/AquariumProfile')
local Store=require('../src/aquarium/ProfileStore')
local Aquarium=require('../src/aquarium/AquariumService')
local Rules=require('../src/aquarium/AquariumRules')
local n=0;local function ok(v,m)n+=1;assert(v,m or ('check '..n))end;local function eq(a,b,m)ok(a==b,(m or '')..' got '..tostring(a)..' expected '..tostring(b))end
local now=1000;local access=S.new({Now=function()return now end,Duration=90})
local function context(uid,gen,plot,id,own,docked,living)return {OwnerUserId=uid,Generation=gen,PlotId=plot,NearMerchantId=id,OwnPlot=own==true,Docked=docked~=false,Living=living~=false}end
local expected={FrameDealer={'BuyFrame','SelectFrame'},FrameEngineer={'LevelFrame','PromoteFrame'},UtilityDealer={'BuyModule','EquipModule','RemoveModule'},GearDealer={'UpgradeWeapon'},AquariumContractor={'BuyAccreditation','BuyRoom','BuyTank','RemoveTank','BuyDecoration','RotateDecoration','RemoveDecoration'}}
eq(#Catalog.Ids,5);for _,id in ipairs(Catalog.Ids)do ok(Catalog.IsMerchant(id));eq(Catalog.RequiresOwnPlot(id),id=='AquariumContractor');for _,action in ipairs(expected[id])do eq(Catalog.RequiredMerchant(action),id)end end
for _,v in ipairs({'Garage','OpenGarage','BuyTreat','Exhibit','Sell','CollectIncome','ClaimQuest','UpdatePreferences','ResolveCrash','BuyWeapon','EquipWeapon','RemoveWeapon'})do eq(Catalog.RequiredMerchant(v),nil)end
ok(not Catalog.IsMerchant({}));ok(not Catalog.IsMerchant('garbage'))
-- Six independently accepted owners; proximity alone is NOT a merchant grant.
for i=1,6 do
 local uid=100+i;local c=context(uid,1,string.format('Plot%02d',i),'FrameDealer',false)
 eq(access:Snapshot(uid,1,c).NearMerchantId,'FrameDealer');eq(access:Snapshot(uid,1,c).ActiveMerchantId,nil)
 ok(not access:Authorize(uid,1,'BuyFrame',c));ok(access:Open(uid,1,'FrameDealer',c));eq(access:Snapshot(uid,1,c).ActiveMerchantId,'FrameDealer');ok(access:Authorize(uid,1,'BuyFrame',c));ok(access:Authorize(uid,1,'SelectFrame',c));ok(not access:Authorize(uid,1,'BuyModule',c))
end
for i=1,6 do local uid=100+i;local c=context(uid,1,string.format('Plot%02d',i),'FrameDealer',false);ok(access:Authorize(uid,1,'BuyFrame',c))end
local c=context(101,1,'Plot01','FrameDealer',false);local rev=access:Snapshot(101,1,c).Revision
-- No cross-UID, wrong gen or spoofed context; a stale call cannot revoke the
-- current legitimate other owner. No client-supplied ActiveMerchantId trusted.
ok(not access:Open(102,1,'FrameDealer',c));ok(not access:Authorize(102,1,'BuyFrame',c));ok(not access:Open(101,2,'FrameDealer',c));ok(not access:Authorize(101,2,'BuyFrame',c));eq(access:Snapshot(101,1,c).Revision,rev)
local stranger=context(999,1,'Plot01','FrameDealer',false);stranger.ActiveMerchantId='FrameDealer';ok(not access:Authorize(999,1,'BuyFrame',stranger))
-- Walking away, switching merchant, terminal/vehicle/dead state revokes.
local gone=context(101,1,'Plot01',nil,false);eq(access:Snapshot(101,1,gone).ActiveMerchantId,nil);ok(not access:Authorize(101,1,'BuyFrame',c));ok(access:Open(101,1,'FrameDealer',c))
local mech=context(101,1,'Plot01','FrameEngineer',false);ok(not access:Authorize(101,1,'LevelFrame',mech));eq(access:Snapshot(101,1,mech).ActiveMerchantId,nil);ok(access:Open(101,1,'FrameEngineer',mech));ok(access:Authorize(101,1,'LevelFrame',mech));ok(not access:Authorize(101,1,'BuyFrame',mech))
local dead=context(101,1,'Plot01','FrameEngineer',false,true,false);ok(not access:Authorize(101,1,'LevelFrame',dead));ok(not access:Open(101,1,'FrameEngineer',dead));eq(access:Snapshot(101,1,dead).ActiveMerchantId,nil)
local flooded=context(101,1,'Plot01','FrameEngineer',false,false,true);ok(not access:Open(101,1,'FrameEngineer',flooded));ok(not access:Authorize(101,1,'LevelFrame',flooded))
-- Own plot contractor only, exact physical near id; visitor has no purchase.
local own=context(101,1,'Plot01','AquariumContractor',true);local visiting=context(101,1,'Plot01','AquariumContractor',false)
ok(not access:Open(101,1,'AquariumContractor',visiting));ok(access:Open(101,1,'AquariumContractor',own));ok(access:Authorize(101,1,'BuyRoom',own));ok(access:Authorize(101,1,'BuyTank',own));ok(not access:Authorize(101,1,'BuyFrame',own));ok(not access:Authorize(101,1,'BuyRoom',visiting));eq(access:Snapshot(101,1,visiting).ActiveMerchantId,nil)
-- Ephemeral expiry: idle reads never renew; actual authorized in-category
-- activity while physically admitted extends inactivity only. Exact boundary.
ok(access:Open(101,1,'AquariumContractor',own));local expires=access:Snapshot(101,1,own).MerchantExpiresAt;eq(expires,now+90)
now+=89;eq(access:Snapshot(101,1,own).MerchantExpiresAt,expires);now+=1;ok(not access:Authorize(101,1,'BuyRoom',own));eq(access:Snapshot(101,1,own).ActiveMerchantId,nil)
ok(access:Open(101,1,'AquariumContractor',own));now+=60;ok(access:Authorize(101,1,'BuyRoom',own));eq(access:Snapshot(101,1,own).MerchantExpiresAt,now+90)
-- Same numeric generation on a different real slot cannot preserve grant;
-- old cross-plot request context is invalidated by new authoritative context.
local sameGenOtherPlot=context(101,1,'Plot03','AquariumContractor',true);eq(access:Snapshot(101,1,sameGenOtherPlot).PlotId,'Plot03');eq(access:Snapshot(101,1,sameGenOtherPlot).ActiveMerchantId,nil);ok(not access:Authorize(101,1,'BuyTank',sameGenOtherPlot));ok(access:Open(101,1,'AquariumContractor',sameGenOtherPlot))
local newGeneration=context(101,2,'Plot03','AquariumContractor',true);eq(access:Snapshot(101,2,newGeneration).ActiveMerchantId,nil);ok(not access:Authorize(101,2,'BuyTank',newGeneration));ok(access:Open(101,2,'AquariumContractor',newGeneration));ok(not access:Close(101,1));ok(access:Close(101,2));ok(not access:Authorize(101,2,'BuyTank',newGeneration));ok(access:Remove(101));eq(access:Snapshot(101,2,newGeneration).ActiveMerchantId,nil)
-- NaN/invalid network shapes never allocate access. Returned snapshot is a
-- copy, not a writable reference to server action authority.
ok(not access:Open(0,1,'FrameDealer',c));ok(not access:Open(102,0,'FrameDealer',c));ok(not access:Open(0/0,1,'FrameDealer',c));ok(not access:Open(102,math.huge,'FrameDealer',c));ok(not access:Open(102,1,{},c));local a2=context(102,1,'Plot02','FrameDealer',false);now+=1;ok(access:Open(102,1,'FrameDealer',a2));local snap=access:Snapshot(102,1,a2);snap.ActiveMerchantId='GearDealer';snap.MerchantExpiresAt=math.huge;ok(not access:Authorize(102,1,'BuyWeapon',a2));eq(access:Snapshot(102,1,a2).ActiveMerchantId,'FrameDealer')
now=0/0;ok(not access:Authorize(102,1,'BuyFrame',a2));eq(access:Snapshot(102,1,a2).ActiveMerchantId,nil)
print('Merchant ephemeral proof: '..n..' checks (actual six owner/session/category/TTL/plot/proximity/mutation gate)')
-- Exercise actual durable owner purchase route using earned coins and six
-- admitted profiles, not just boolean merchant gates. Persisted data is a
-- fixture only; no live DataStore or existing user save changes.
now=1700500000;local serial=0;local db={Data={}}
function db:GetAsync(key)return Profile.Copy(self.Data[key])end
function db:UpdateAsync(key,fn)local r=fn(Profile.Copy(self.Data[key]));if r then self.Data[key]=Profile.Copy(r);return Profile.Copy(r)end end
local store=Store.new({Backend=db,StoreName=Store.StoreName,Clock=function()return now end,Token=function()serial+=1;return 'merchant-test-'..serial end,JobId='merchant-test',LegacyReader=function()return true,{Version=1,Status='Complete'}end})
local leases=S.new({Now=function()return now end,Duration=90});local actual={};local a
local function trusted(uid,ad)return actual[uid]and Profile.Copy(actual[uid])or {OwnerUserId=uid,Generation=ad.Generation,PlotId=ad.PlotId,Docked=false,Living=false}end
a=Aquarium.new({Store=store,Clock=function()return now end,Capacity=6,CanCapture=function()return true end,IsDocked=function(uid)return actual[uid]and actual[uid].Docked==true end,
 AuthorizeOwner=function(uid,action,payload,ad)local ctx=trusted(uid,ad);if Catalog.RequiredMerchant(action)then return leases:Authorize(uid,ad.Generation,action,ctx)end;return ctx.OwnPlot==true and ctx.Living==true and ctx.Docked==true end})
local ads={};for i=1,6 do local uid=600+i;local result,ad=a:Admit(uid);ok(result,tostring(ad));ads[uid]=ad;actual[uid]=context(uid,ad.Generation,ad.PlotId,nil,true)end
local uid=601;local ad=ads[uid];local function owner(id)return assert(a:GetOwnerState(id or uid))end
local req=0;local function command(id,action,payload)local p=owner(id);req+=1;return {Generation=ads[id].Generation,Sequence=p.NextSequence,RequestId='merchant-fixture-'..req,Action=action,Payload=payload or {}}end
local function send(id,action,payload)local c=command(id,action,payload);return a:ApplyOwner(id,c),c end
local function denied(id,action,payload)local before=owner(id);local r=send(id,action,payload);ok(not r.Ok);eq(r.Reason,'OwnerInteractionRequired');local after=owner(id);eq(after.Coins,before.Coins);eq(after.NextSequence,before.NextSequence);eq(after.Revision,before.Revision);return r end
-- Acquire real Coins through existing capture/unload/sell path, not injected
-- money. No upgrades are possible before actual matching NPC interaction.
local ids={};for i,s in ipairs({'PEBBLEFIN','DARTFIN','BRISTLEBACK'})do local success,r=a:SecureSpecimen(uid,ad.Generation,'merchant/catch/'..i,s,'Standard','GUPPY-01');ok(success,tostring(r));table.insert(ids,r.SpecimenId)end
ok(a:Unload(uid,ad.Generation,'merchant/unload/1'));for _,id in ipairs(ids)do local result=send(uid,'Sell',{SpecimenId=id,Confirm=true});ok(result.Ok,result.Reason)end
ok(owner().Coins>=200);local otherCoins=owner(602).Coins
actual[uid]=context(uid,ad.Generation,ad.PlotId,'UtilityDealer',false);denied(uid,'BuyModule',{FrameId='GUPPY-01',ModuleId='SonarLens'})
local beforeOpen=owner().Coins;ok(leases:Open(uid,ad.Generation,'UtilityDealer',trusted(uid,ad)));eq(owner().Coins,beforeOpen)
-- Being near a valid merchant for a different category is not authorization.
denied(uid,'BuyFrame',{FrameId='MANTA-02'})
local bought,c=send(uid,'BuyModule',{FrameId='GUPPY-01',ModuleId='SonarLens'});ok(bought.Ok,bought.Reason);eq(bought.Result.CoinsSpent,200);eq(bought.State.Coins,beforeOpen-200);eq(bought.State.OwnedFrames['GUPPY-01'].OwnedModules.SonarLens,1);eq(owner(602).Coins,otherCoins)
actual[uid]=context(uid,ad.Generation,ad.PlotId,nil,true);eq(leases:Snapshot(uid,ad.Generation,trusted(uid,ad)).ActiveMerchantId,nil)
local replay=a:ApplyOwner(uid,c);ok(replay.Ok and replay.Replayed);eq(replay.State.Coins,bought.State.Coins);eq(replay.State.NextSequence,bought.State.NextSequence)
denied(uid,'BuyModule',{FrameId='GUPPY-01',ModuleId='DriveFin'});denied(uid,'BuyTank',{TankId='TankStarterC'})
-- Contractor interaction on a foreign plot fails before any charge or room
-- mutation, even after client-like forged ActiveMerchantId in local context.
actual[uid]=context(uid,ad.Generation,ad.PlotId,'AquariumContractor',false);actual[uid].ActiveMerchantId='AquariumContractor';ok(not leases:Open(uid,ad.Generation,'AquariumContractor',trusted(uid,ad)));denied(uid,'BuyTank',{TankId='TankStarterC'})
actual[uid]=context(uid,ad.Generation,ad.PlotId,'UtilityDealer',false);ok(leases:Open(uid,ad.Generation,'UtilityDealer',trusted(uid,ad)));ok(a:Release(uid,ad.Generation));leases:Remove(uid);local reok,re=a:Admit(uid);ok(reok);ads[uid]=re;actual[uid]=context(uid,re.Generation,re.PlotId,'UtilityDealer',false);eq(leases:Snapshot(uid,re.Generation,trusted(uid,re)).ActiveMerchantId,nil);denied(uid,'BuyModule',{FrameId='GUPPY-01',ModuleId='DriveFin'});eq(owner().OwnedFrames['GUPPY-01'].OwnedModules.SonarLens,1);eq(owner().Coins,bought.State.Coins)
-- Actual tutorial defaults and sufficient-cost route are truthful vendor keys.
local p=Profile.New(901,now,{Version=1,Status='Complete'});p.Milestones.Boarded=true;p.Milestones.Moved=true;local c0=p.Quests.Achievements.Counters;c0.FirstContact=1;c0.Captures=1;c0.Unloaded=1;c0.NewExhibits=1;c0.Collections=1
p.Coins=199;p.Aquarium.UnclaimedCoins=0;eq(Rules.TutorialView(p).Target,'BoardingPoint');p.Aquarium.UnclaimedCoins=1;eq(Rules.TutorialView(p).Target,'OwnRegister')
p.Coins=200;p.Aquarium.UnclaimedCoins=0;eq(Rules.TutorialView(p).Target,'UtilityDealer');p.Coins=350;eq(Rules.TutorialView(p).Target,'OwnAquariumContractor');p.Coins=1200;p.Aquarium.Level=2;eq(Rules.TutorialView(p).Title,'Open Reef Wing');eq(Rules.TutorialView(p).Target,'OwnAquariumContractor');c0.Upgrades=1;ok(Rules.TutorialView(p).Completed)
print('Merchant transactional + tutorial proof total: '..n..' checks; six actual independent profiles, no open/spend bypass, durable retry and owner rejoin')
