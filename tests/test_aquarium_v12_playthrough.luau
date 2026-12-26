--!nonstrict
-- Deterministic timed economy/authority replay; actual profile/plot/transaction
-- modules, mock DataStore transport and explicit successful capture/event proofs.
-- No claim of Roblox live movement, real user timing, NPC or network testing.
local P=require('../src/aquarium/AquariumProfile')
local C=require('../src/aquarium/AquariumCatalog')
local R=require('../src/aquarium/AquariumRules')
local Store=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local serde=require('@lune/serde')
local checks=0
local function check(v,msg) checks+=1;assert(v,msg or 'check '..checks) end
local function eq(a,b,msg) check(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a)) end
local backend={Data={},Writes=0}
function backend:GetAsync(k) return P.Copy(self.Data[k]) end
function backend:UpdateAsync(k,fn) local v=fn(P.Copy(self.Data[k])); if v then self.Data[k]=P.Copy(v);self.Writes+=1; return P.Copy(v) end end
local base=1699963200; local now=base;local token=0
local s=Store.new({Backend=backend,StoreName=Store.StoreName,Clock=function()return now end,Token=function() token+=1; return 'lease-'..token end,JobId='test-playthrough',LegacyReader=function()return true,{Version=1,Status='Complete',LegacyProfileFound=false,LegacyFishingFound=false} end})
local docked={};local eligible={}
local a=A.new({Store=s,Clock=function()return now end,AuthorizeOwner=function(uid)return docked[uid]==true end,IsDocked=function(uid)return docked[uid]==true end,CanCapture=function(uid)return eligible[uid]==true end})
local players={201,202,203,204,205,206};local gen={};local req=0;local history={};local counts={}
for _,uid in ipairs(players) do local ok,v=a:Admit(uid);check(ok,tostring(v));gen[uid]=v.Generation;docked[uid]=true;eligible[uid]=false;counts[uid]={Captures=0,Sales=0,RoomPurchases=0,FramePurchases=0,Upgrades=0,FirstUpgradeAt=nil,ReefAt=nil,MantaAt=nil,BrineAt=nil,FirstExhibitAt=nil,BankedIncome=0} end
local function state(uid) return assert(a:GetOwnerState(uid)) end
local function op(uid,action,payload)
 req+=1;local st=state(uid);return a:ApplyOwner(uid,{Generation=gen[uid],Sequence=st.NextSequence,RequestId='op-'..req,Action=action,Payload=payload or {}})
end
local function must(uid,action,payload) local r=op(uid,action,payload);check(r.Ok,action..': '..tostring(r.Reason));return r end
local function claimAvailable(uid)
 local changed=true;local guard=0
 while changed and guard<80 do
  changed=false;guard+=1
  local st=state(uid)
  for _,kind in ipairs({'Daily','Weekly','Achievements'}) do
   for _,q in ipairs(st.Quests[kind]) do if not q.Claimed and q.Progress>=q.Goal then
    local r=must(uid,'ClaimQuest',{Kind=kind,QuestId=q.Id,PeriodKey=q.PeriodKey});check(r.Result.XPAwarded~=nil);changed=true;break
   end end
   if changed then break end
  end
 end
 check(guard<80,'quest runaway')
end
local function gain(uid,id,kind,value)
 local ok,r=a:AwardMilestone(uid,gen[uid],id,kind,value);check(ok,tostring(r))
end
local function capture(uid,id,species)
 local frame=state(uid).ActiveFrame
 local ok,r=a:SecureSpecimen(uid,gen[uid],id,species,'Standard',frame,1,'Secure');check(ok,tostring(r));counts[uid].Captures+=1;return r.SpecimenId
end
local function collect(uid)
 if state(uid).Aquarium.UnclaimedCoins>0 then local r=must(uid,'CollectIncome');counts[uid].BankedIncome+=r.Result.CoinsAwarded end
end
local function checkpoint()
 for _,uid in ipairs(players) do local ok,r=a:Checkpoint(uid);check(ok,tostring(r));check(P.Validate(s.Entries[uid].Data,uid)) end
end
local function advance(seconds)
 while seconds>0 do local step=math.min(60,seconds);now+=step;seconds-=step;checkpoint() end
end
local function launch(uid) docked[uid]=false;eligible[uid]=true end
local function dock(uid,id)
 eligible[uid]=false;docked[uid]=true;local ok,r=a:Unload(uid,gen[uid],id);check(ok,tostring(r));check(r.Count>0);return r
end
local function firstExhibits(uid)
 local p=state(uid)
 -- Each new species gets a real display if one compatible socket already
 -- exists, even if a less-attractive existing species must move to storage.
 for id,v in pairs(p.Specimens) do
  if v.Location=='Stored' and not s.Entries[uid].Data.FirstExhibits[v.SpeciesId] then
   local target,weak=nil,math.huge
   for tid,t in pairs(p.Aquarium.Tanks) do if C.Compatible(v.SpeciesId,v.SizeClass,tid) then
    local old=t.SpecimenId and p.Specimens[t.SpecimenId]
    local score=old and old.AttractionPoints or -1
    if score<weak then target=tid;weak=score end
   end end
   if target then
    local old=p.Aquarium.Tanks[target].SpecimenId;if old then must(uid,'Store',{SpecimenId=old}) end
    must(uid,'Exhibit',{SpecimenId=id,TankId=target});if not counts[uid].FirstExhibitAt then counts[uid].FirstExhibitAt=now-base end;p=state(uid)
   end
  end
 end
end
local function fillBest(uid)
 local p=state(uid)
 for tid,t in pairs(p.Aquarium.Tanks) do
  local old=t.SpecimenId and p.Specimens[t.SpecimenId];local best=old;local bestScore=old and old.AttractionPoints or -1
  for _,v in pairs(p.Specimens) do if v.Location=='Stored' and C.Compatible(v.SpeciesId,v.SizeClass,tid) and v.AttractionPoints>bestScore then best=v;bestScore=v.AttractionPoints end end
  if best and best~=old then if old then must(uid,'Store',{SpecimenId=old.Id}) end;must(uid,'Exhibit',{SpecimenId=best.Id,TankId=tid});p=state(uid) end
 end
end
local function sellExtra(uid)
 local p=state(uid)
 -- Keep one of each unexhibited salt species for Brine unlock; don't sell
 -- signature specimen. All other stored duplicates can be sold deliberately.
 local held={}
 for id,v in pairs(p.Specimens) do if v.Location=='Stored' and v.Sellable then
  local keep=(v.WaterType=='Saltwater' and not s.Entries[uid].Data.FirstExhibits[v.SpeciesId] and not held[v.SpeciesId])
  if keep then held[v.SpeciesId]=true else must(uid,'Sell',{SpecimenId=id,Confirm=true});counts[uid].Sales+=1 end
 end end
end
local function buy(uid,action,payload)
 local r=op(uid,action,payload)
 if r.Ok then
  if action=='BuyRoom' then counts[uid].RoomPurchases+=1; if payload.RoomId=='ReefWing' then counts[uid].ReefAt=now-base elseif payload.RoomId=='BrineGallery' then counts[uid].BrineAt=now-base end
  elseif action=='BuyFrame' then counts[uid].FramePurchases+=1;if payload.FrameId=='MANTA-02' then counts[uid].MantaAt=now-base end
  else counts[uid].Upgrades+=1;if not counts[uid].FirstUpgradeAt then counts[uid].FirstUpgradeAt=now-base end end
 end
 return r.Ok
end
local function upgradePath(uid)
 local p=state(uid); local preferAquarium=uid%2==1
 if not p.OwnedFrames['GUPPY-01'].Modules.SonarLens and p.Coins>=200 then buy(uid,'BuyModule',{FrameId='GUPPY-01',ModuleId='SonarLens'});p=state(uid) end
 if preferAquarium then
  if p.RoomRequirements.ReefWing.CanBuy then buy(uid,'BuyRoom',{RoomId='ReefWing'});fillBest(uid);p=state(uid) end
  if p.RoomRequirements.BrineGallery.CanBuy then buy(uid,'BuyRoom',{RoomId='BrineGallery'});firstExhibits(uid);fillBest(uid);p=state(uid) end
 end
 if (not preferAquarium or p.Aquarium.Rooms.ReefWing) and not p.OwnedFrames['MANTA-02'] and p.FrameRequirements['MANTA-02'].Unlocked and p.Coins>=C.Frames['MANTA-02'].Price then buy(uid,'BuyFrame',{FrameId='MANTA-02'});p=state(uid) end
 if not preferAquarium and p.RoomRequirements.ReefWing.CanBuy then buy(uid,'BuyRoom',{RoomId='ReefWing'});fillBest(uid);p=state(uid) end
 if not preferAquarium and p.RoomRequirements.BrineGallery.CanBuy then buy(uid,'BuyRoom',{RoomId='BrineGallery'});firstExhibits(uid);fillBest(uid);p=state(uid) end
end
local function summary(minute)
 local out={Minute=minute,Players={}}
 for _,uid in ipairs(players) do
  local p=state(uid);local k=counts[uid];local exhibits=0;for _,t in pairs(p.Aquarium.Tanks) do if t.SpecimenId then exhibits+=1 end end
  local shortNext='Save toward next purchase';if p.RoomRequirements.ReefWing.CanBuy then shortNext='Reef Wing now affordable' elseif p.RoomRequirements.BrineGallery.CanBuy then shortNext='Brine Gallery now affordable' elseif p.FrameRequirements['MANTA-02'].Unlocked and not p.OwnedFrames['MANTA-02'] then shortNext='MANTA-02 savings target' elseif p.Aquarium.Rooms.ReefWing then shortNext='Brine Gallery or fleet progression' end
  out.Players[tostring(uid)]={Coins=p.Coins,XP=p.Aquarium.XP,Level=p.Aquarium.Level,Stars=p.ResearchStars,Tier=p.Tier,Rooms=p.Aquarium.Rooms,Exhibits=exhibits,VisitorRate=p.Aquarium.VisitorsPerMin,CoinsPerMin=p.Aquarium.CoinsPerMin,Visitors=p.Aquarium.LifetimeVisitors,Captures=k.Captures,Sales=k.Sales,Upgrades=k.Upgrades,FirstUpgradeAt=k.FirstUpgradeAt,FirstExhibitAt=k.FirstExhibitAt,ReefAt=k.ReefAt,MantaAt=k.MantaAt,BrineAt=k.BrineAt,BankedIncome=k.BankedIncome,Next=shortNext}
  check(p.Aquarium.VisibleVisitorTarget<=8);eq(a:GetPublicPlot(p.PlotId).VisibleVisitorTarget,p.Aquarium.VisibleVisitorTarget)
 end
 table.insert(history,out)
end
-- First contact + capture at 60s, actual first dock & exhibit at 120s.
for _,uid in ipairs(players) do launch(uid);gain(uid,'sonar/first/'..uid,'Sonar','PEBBLEFIN') end
advance(60)
for _,uid in ipairs(players) do capture(uid,'capture/first/'..uid,'PEBBLEFIN') end
advance(60)
for _,uid in ipairs(players) do dock(uid,'unload/first/'..uid);firstExhibits(uid);claimAvailable(uid);upgradePath(uid);check(counts[uid].FirstUpgradeAt~=nil);check(counts[uid].FirstExhibitAt==120) end
advance(180)
for _,uid in ipairs(players) do collect(uid);claimAvailable(uid) end
summary(5)
-- Five-minute excursions. These are successful-capture proof fixtures, not
-- predicted live catch-rate or actual movement performance. Two economic paths.
for trip=2,24 do
 for _,uid in ipairs(players) do
  local p=state(uid)
  -- Once a frame is owned, alternate salt/fresh trips; ensure survey/first
  -- species become reachable rather than granting hidden currency.
  local choose=if p.OwnedFrames['MANTA-02'] and trip%2==0 then 'MANTA-02' else 'GUPPY-01'
  if p.ActiveFrame~=choose then must(uid,'SelectFrame',{FrameId=choose}) end
  launch(uid);gain(uid,'sonar/'..uid..'/'..trip,'Sonar',if choose=='GUPPY-01' then 'PEBBLEFIN' else 'NEEDLEFIN')
  if trip==2 then gain(uid,'event/'..uid..'/storm','Event','Stormfront') elseif trip==3 then gain(uid,'event/'..uid..'/whirlpool','Event','Whirlpool') elseif trip==5 then gain(uid,'event/'..uid..'/silt','Event','SiltBloom') end
  if choose=='MANTA-02' then gain(uid,'survey/salt/'..uid,'Survey','SaltwaterSurvey') end
 end
 advance(120)
 for _,uid in ipairs(players) do
  local frame=state(uid).ActiveFrame
  if frame=='MANTA-02' then capture(uid,'capture/'..uid..'/'..trip..'/1','NEEDLEFIN');capture(uid,'capture/'..uid..'/'..trip..'/2','GLOWGILL')
  else capture(uid,'capture/'..uid..'/'..trip..'/1','PEBBLEFIN');capture(uid,'capture/'..uid..'/'..trip..'/2','DARTFIN');capture(uid,'capture/'..uid..'/'..trip..'/3','BRISTLEBACK') end
 end
 advance(180)
 for _,uid in ipairs(players) do
  dock(uid,'unload/'..uid..'/'..trip);firstExhibits(uid);fillBest(uid);collect(uid);claimAvailable(uid);upgradePath(uid);fillBest(uid);sellExtra(uid);claimAvailable(uid);upgradePath(uid)
 end
 if trip==3 or trip==6 or trip==12 or trip==24 then summary(trip*5) end
end
-- Timed first loop must provide visible upgrades, not fabricated currency.
for _,uid in ipairs(players) do local p=state(uid);local k=counts[uid];check(k.FirstUpgradeAt<=300);check(k.ReefAt and k.ReefAt<=2700);check(k.MantaAt and k.MantaAt<=3300);if uid%2==1 then check(k.ReefAt<=1800);check(k.ReefAt<k.MantaAt) else check(k.MantaAt<k.ReefAt) end;check(p.Aquarium.Level>=4);check(p.Aquarium.Rooms.BrineGallery,'Brine not reachable within 2h active fixture: '..uid);check(p.Tier>=3);check(p.ResearchStars>=10);check(p.Aquarium.LifetimeVisitors>0) end
-- Continue one real account through the exact sequential noncombat research
-- and aquarium requirement chain. No injection of Coins/XP/stars.
local u=201
local p=state(u); check(not a:CanStartMiremaw(u,gen[u]))
if p.ActiveFrame~='GUPPY-01' then must(u,'SelectFrame',{FrameId='GUPPY-01'}) end
for _=1,4 do must(u,'LevelFrame',{FrameId='GUPPY-01'}) end
must(u,'PromoteFrame',{FrameId='GUPPY-01'})
must(u,'BuyModule',{FrameId='GUPPY-01',ModuleId='ShieldCapacitor'})
check(state(u).OwnedFrames['GUPPY-01'].Rank==2)
launch(u); gain(u,'survey/deep/'..u,'Survey','DeepGrottoSurvey');advance(120)
capture(u,'capture/deep/anchorjaw/'..u,'ANCHORJAW');advance(180);dock(u,'unload/deep/'..u);firstExhibits(u);fillBest(u);sellExtra(u);collect(u);claimAvailable(u)
check(state(u).Tier==4,'Tier4 should unlock through actual owned Rank II, Shield Capacitor, 16 stars and deep survey')
check(not a:CanStartMiremaw(u,gen[u]))
-- Purchase third frame and make a real single-slot school token; no bypass.
check(buy(u,'BuyFrame',{FrameId='TORTOISE-03'}));must(u,'SelectFrame',{FrameId='TORTOISE-03'})
launch(u);advance(120)
local schoolOK,school=a:SecureSpecimen(u,gen[u],'capture/school/'..u,'PEBBLEFIN','Standard','TORTOISE-03',3,'Secure');check(schoolOK,tostring(school));eq(state(u).PodCount,1);eq(state(u).Specimens[school.SpecimenId].Count,3)
advance(180);dock(u,'unload/school/'..u);collect(u);claimAvailable(u);sellExtra(u)
-- Save toward remaining exact listed purchases; active captures + existing
-- earned aquarium income (no offline wait or hidden admin grant).
local route=0
while state(u).Coins<C.Frames['KRAKEN-04'].Price+1000 and route<12 do
 route+=1;must(u,'SelectFrame',{FrameId='MANTA-02'});launch(u);advance(120)
 capture(u,'capture/late/'..u..'/'..route..'/a','NEEDLEFIN');capture(u,'capture/late/'..u..'/'..route..'/b','GLOWGILL');advance(180);dock(u,'unload/late/'..u..'/'..route);collect(u);claimAvailable(u);sellExtra(u)
end
check(route<12,'KRAKEN savings should be reachable through active earned loop')
check(buy(u,'BuyFrame',{FrameId='KRAKEN-04'}));must(u,'SelectFrame',{FrameId='KRAKEN-04'})
check(not a:CanStartMiremaw(u,gen[u]));must(u,'BuyModule',{FrameId='KRAKEN-04',ModuleId='HullReinforcement'});check(not a:CanStartMiremaw(u,gen[u]));must(u,'BuyModule',{FrameId='KRAKEN-04',ModuleId='PressureSeal'});check(a:CanStartMiremaw(u,gen[u]));check(state(u).Miremaw.Eligible)
launch(u);advance(120);local apexId=capture(u,'capture/miremaw/'..u,'MIREMAW');eq(state(u).LargePodCount,1);eq(state(u).PodCount,0);check(not state(u).Aquarium.Rooms.ApexHall);check(not state(u).Miremaw.Eligible);check(not state(u).Miremaw.Completed)
local duplicateOK,dupe=a:SecureSpecimen(u,gen[u],'capture/miremaw/'..u,'MIREMAW','Standard','KRAKEN-04',1,'Secure');check(duplicateOK);eq(dupe.SpecimenId,apexId)
local secondApex,reason=a:SecureSpecimen(u,gen[u],'capture/miremaw/again/'..u,'MIREMAW','Standard','KRAKEN-04',1,'Secure');check(not secondApex);check(reason=='ContainmentUnavailable' or reason=='AlreadyCapturedMiremaw')
local beforeBossCoins=state(u).Coins;check(not state(u).Trophies.MiremawKeeper);advance(180);local bossReturn=dock(u,'unload/apex/'..u);eq(bossReturn.CoinsAwarded,600);eq(state(u).Coins,beforeBossCoins+600);check(state(u).Trophies.MiremawKeeper);eq(state(u).Miremaw.TrophyTitle,'Miremaw Keeper');local duplicateReturn,dr=a:Unload(u,gen[u],'unload/apex/'..u);check(duplicateReturn);eq(dr.CoinsAwarded,600);eq(state(u).Coins,beforeBossCoins+600);must(u,'Exhibit',{SpecimenId=apexId,TankId='TankApexA'});must(u,'Feature',{SpecimenId=apexId});eq(op(u,'Sell',{SpecimenId=apexId,Confirm=true}).Reason,'SignatureExhibitCannotSell')
local apex=a:GetPublicPlot(state(u).PlotId);eq(apex.Tanks.TankApexA.Specimen.SpeciesId,'MIREMAW');check(apex.Tanks.TankApexA.Specimen.Featured);check(state(u).Miremaw.Completed);check(P.Validate(s.Entries[u].Data,u));check(P.Day(now)==P.Day(base),'No calendar progression wall')
local endData={Minute=(now-base)/60,Coins=state(u).Coins,Tier=state(u).Tier,Stars=state(u).ResearchStars,Rooms=state(u).Aquarium.Rooms,Frames=state(u).OwnedFrames,MiremawCompleted=state(u).Miremaw.Completed,VisibleFeatured=apex.Tanks.TankApexA.Specimen.SpeciesId}
-- Other account takes the aquarium investment branch to complete both later
-- GDD wings through actual earned income and sales, no profile injection.
local gallery=202;collect(gallery);check(state(gallery).Aquarium.Level>=5);check(state(gallery).Aquarium.Rooms.BrineGallery)
check(buy(gallery,'BuyRoom',{RoomId='RiverGallery'}));check(state(gallery).Aquarium.Tanks.TankRiverA~=nil)
local gframe=state(gallery).ActiveFrame;if gframe~='GUPPY-01'then must(gallery,'SelectFrame',{FrameId='GUPPY-01'})end
launch(gallery);gain(gallery,'survey/deep/gallery/'..gallery,'Survey','DeepGrottoSurvey');advance(120);local anchor=capture(gallery,'capture/gallery/anchorjaw','ANCHORJAW');advance(180);dock(gallery,'unload/gallery/anchorjaw');collect(gallery);claimAvailable(gallery)
local route2=0
while state(gallery).Coins<C.Rooms.DeepDome.Cost and route2<12 do route2+=1;must(gallery,'SelectFrame',{FrameId='MANTA-02'});launch(gallery);advance(120);capture(gallery,'capture/gallery/'..route2..'/needle','NEEDLEFIN');capture(gallery,'capture/gallery/'..route2..'/glow','GLOWGILL');advance(180);dock(gallery,'unload/gallery/'..route2);collect(gallery);claimAvailable(gallery);sellExtra(gallery)end
check(route2<12);local absent=op(gallery,'BuyRoom',{RoomId='DeepDome'});check(not absent.Ok);eq(absent.Reason,'WaterChoiceRequired')
check(buy(gallery,'BuyRoom',{RoomId='DeepDome',WaterType='Saltwater'}));eq(state(gallery).Aquarium.Tanks.TankDeepA.WaterType,'Saltwater');check(state(gallery).Aquarium.Rooms.RiverGallery and state(gallery).Aquarium.Rooms.DeepDome)
-- An actual saltwater Glowgill may occupy Deep Dome; freshwater Anchorjaw
-- cannot be assigned to that selected water. Catch a new Glowgill if none
-- retained in storage, and explicitly move any exhibit already assigned.
if state(gallery).ActiveFrame~='MANTA-02'then must(gallery,'SelectFrame',{FrameId='MANTA-02'})end
launch(gallery);advance(120);local deepFish=capture(gallery,'capture/gallery/deep-exhibit','GLOWGILL');advance(180);dock(gallery,'unload/gallery/deep-exhibit')
must(gallery,'Exhibit',{SpecimenId=deepFish,TankId='TankDeepA'});local deepPublic=a:GetPublicPlot(state(gallery).PlotId);eq(deepPublic.Tanks.TankDeepA.WaterType,'Saltwater');eq(deepPublic.Tanks.TankDeepA.Specimen.SpeciesId,'GLOWGILL')
check(not C.Compatible('ANCHORJAW','Standard','TankDeepA','Saltwater'));check(C.Compatible('ANCHORJAW','Standard','TankDeepA','Freshwater'));check(not C.Compatible('GLOWGILL','Standard','TankDeepA','Freshwater'));check(C.Compatible('GLOWGILL','Standard','TankDeepA','Saltwater'))
local repeatBuy=op(gallery,'BuyRoom',{RoomId='DeepDome',WaterType='Freshwater'});check(not repeatBuy.Ok);eq(repeatBuy.Reason,'RoomOwned');eq(state(gallery).Aquarium.Tanks.TankDeepA.WaterType,'Saltwater')
local allWings={Minute=(now-base)/60,Rooms=state(gallery).Aquarium.Rooms,DeepWater=deepPublic.Tanks.TankDeepA.WaterType,DeepSpecies=deepPublic.Tanks.TankDeepA.Specimen.SpeciesId,Coins=state(gallery).Coins}
local total={Checks=checks,BackendWrites=backend.Writes,TimingAssumption='Successful capture/event proof fixture, 5-minute trips; transport mock; not a Studio playtest',Snapshots=history,CompleteFleetAndApex=endData,LaterWings=allWings}
print('Aquarium timed playthrough: '..checks..' assertions, '..backend.Writes..' confirmed atomic writes')
print(serde.encode('json',total))
