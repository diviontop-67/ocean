--!nonstrict
local C=require('../src/aquarium/AquariumCatalog')
local Creature=require('../src/subcapture/CreatureCatalog')
local P=require('../src/aquarium/AquariumProfile')
local R=require('../src/aquarium/AquariumRules')
local Plot=require('../src/aquarium/PlotRegistry')
local Store=require('../src/aquarium/ProfileStore')
local Legacy=require('../src/aquarium/LegacyMigration')
local A=require('../src/aquarium/AquariumService')
local checks=0
local function check(cond,msg) checks+=1; assert(cond,msg or ('check '..checks)) end
local function eq(x,y,label) check(x==y, (label or '')..' expected '..tostring(y)..' got '..tostring(x)) end
local function deepEq(a,b) if type(a)~=type(b) then return false end; if type(a)~='table' then return a==b end; for k,v in pairs(a) do if not deepEq(v,b[k]) then return false end end; for k in pairs(b) do if a[k]==nil then return false end end; return true end
local function backend(data)
 local b={Data=data or {},Reads=0,Writes=0,FailRead=false,FailBefore=false,FailAfter=false,DoubleEval=false}
 function b:GetAsync(key) self.Reads+=1; if self.FailRead then error('read unavailable') end; return P.Copy(self.Data[key]) end
 function b:UpdateAsync(key,fn)
  if self.FailBefore then self.FailBefore=false; error('write unavailable') end
  local old=P.Copy(self.Data[key]); if self.DoubleEval then fn(P.Copy(old)) end
  local result=fn(old); if result==nil then return nil end
  self.Data[key]=P.Copy(result); self.Writes+=1
  if self.FailAfter then self.FailAfter=false; error('unknown write acknowledgement') end
  return P.Copy(result)
 end
 return b
end
local now=1700000000; local uid=101
local oldProfile={SchemaVersion=3,Marks=8129,CaptainXP=1350,CaptainRank=7,UnlockedCosmetics={SailTrim_Stormwoven=true},EquippedCosmetics={SailTrim='SailTrim_Stormwoven'},Atlas={DiscoveredFish={Cod=true}},TutorialSeen={Chart=true},Settings={MusicVolume=.3,ReducedMotion=true},VoyageLogbook={{Outcome='Returned',SessionId='prior'}}}
local oldFishing={Version=1,Catches={{CatchId='C_A12345',Species='Cod',Weight=2.5}},Baits={Worm=4},RodsOwned={Basic=true,Reinforced=true},EquippedRod='Reinforced',Stats={TotalCatches=20}}
local legacyP=backend({User_101={Data=P.Copy(oldProfile),SessionLock={Token='old-lock',ExpiresAt=now+15}}})
local legacyF=backend({Player_101=P.Copy(oldFishing)})
local oldSnapshotP=P.Copy(legacyP.Data); local oldSnapshotF=P.Copy(legacyF.Data)
local current=backend(); current.DoubleEval=true
local reads=Legacy.new(legacyP,legacyF,function() return now end)
local serial=0
local function makeStore(job)
 return Store.new({Backend=current,StoreName=Store.StoreName,Clock=function() return now end,Token=function() serial+=1; return 'lease-'..serial end,JobId=job,LegacyReader=reads})
end
local context={Own=true,Docked=true,Capture=true}
local function makeService(job)
 local store=makeStore(job)
 return A.new({Store=store,Clock=function()return now end,AuthorizeOwner=function()return context.Own end,IsDocked=function()return context.Docked end,CanCapture=function()return context.Capture end,FilterName=function(_,_)return 'Filtered Reef' end}),store
end
-- Values from single canonical source, exact six GDD ordinary species.
local expected={PEBBLEFIN={50,3},DARTFIN={90,7},BRISTLEBACK={180,14},NEEDLEFIN={220,17},ANCHORJAW={240,18},GLOWGILL={260,22}}
for id,v in pairs(C.Species) do local src=Creature.Species[id]; eq(v.Name,src.Name); eq(v.Water,src.WaterType); eq(v.Coins,src.Sell); eq(v.Attraction,src.Attraction); eq(v.Rarity,src.Rarity); if expected[id] then eq(v.Coins,expected[id][1]);eq(v.Attraction,expected[id][2]) end end
for id,v in pairs(Creature.Size) do eq(C.SizeValue[id],v.ValueScale);eq(C.SizeAppeal[id],v.AppealBonus) end
eq(C.MaxPlots,6); eq(C.StartCoins,150); eq(C.OfflineCapSeconds,21600)
-- Six independent owners, slot overflow, restore/release, stale admission.
local service,store=makeService('server-a')
local gens={}
for i=101,106 do local ok,v=service:Admit(i); check(ok,tostring(v)); gens[i]=v.Generation; eq(v.PlotId,string.format('Plot%02d',i-100)); eq(service:GetOwnerState(i).Coins,150); eq(service:GetOwnerState(i).OwnerUserId,i); eq(service:GetOwnerState(i).PodCapacity,3); eq(service:GetOwnerState(i).Aquarium.Level,1) end
local ok,reason=service:Admit(107); check(not ok);eq(reason,'IslandFull');eq(#service:GetPublicPlotList(),6)
local mig=current.Data.User_101.Data.Migration; eq(mig.Status,'Complete'); check(deepEq(mig.LegacyProfile,oldProfile)); check(deepEq(mig.LegacyFishing,oldFishing)); eq(mig.CompatibleSettings.MusicVolume,.3)
check(deepEq(legacyP.Data,oldSnapshotP)); check(deepEq(legacyF.Data,oldSnapshotF)); eq(legacyP.Writes,0);eq(legacyF.Writes,0)
local own=service:GetOwnerState(101); check(own.LegacyAccount.UnlockedCosmetics.SailTrim_Stormwoven); eq(own.ResearchStars,0);eq(own.FishIndex.Cod,nil)
local other,otherStore=makeService('server-b'); local locked,why=other:Admit(101); check(not locked);eq(why,'ProfileLocked')
local released=service:Release(106,gens[106]);check(released); local a,v=service:Admit(107);check(a);eq(v.PlotId,'Plot06');check(v.Generation~=gens[106]);check(not service:Release(106,gens[106]));eq(service:GetAdmission(107).Generation,v.Generation)
-- New namespace refuses accidental wrong name; legacy read failure doesn't
-- create a new default or claim owner plot.
check(not pcall(Store.new,{Backend=current,StoreName=Legacy.ProfileStoreName,Clock=function()return now end,Token=function()return 'oops' end,LegacyReader=reads}))
legacyP.FailRead=true; local blocked,err=other:Admit(109);check(not blocked);eq(err,'LegacyReadUnavailable');eq(current.Data.User_109,nil);eq(other:GetAdmission(109),nil);legacyP.FailRead=false
-- Existing migrated users do not depend on a live old-store read on rejoin.
local function cmd(i,action,payload,seq,req,gen)
 local s=service:GetOwnerState(i); local k=seq or s.NextSequence; return service:ApplyOwner(i,{Generation=gen or s.Generation,Sequence=k,RequestId=req or ('request-'..k),Action=action,Payload=payload or {}})
end
local gen=gens[101]
context.Capture=false;local cap,why=service:SecureSpecimen(uid,gen,'capture/world/0','PEBBLEFIN','Standard','GUPPY-01');check(not cap);eq(why,'InvalidServerContext');context.Capture=true
-- Captures durable and one exact owner even if another client claims same ID.
local captureIds={}
for i,species in ipairs({'PEBBLEFIN','DARTFIN','BRISTLEBACK'}) do
 local id='capture/world/'..i; local captured,r=service:SecureSpecimen(uid,gen,id,species,'Standard','GUPPY-01',1,'Perfect');check(captured,tostring(r));captureIds[i]=r.SpecimenId
 eq(service:GetOwnerState(uid).Specimens[r.SpecimenId].Location,'Pod')
 local again,duplicate=service:SecureSpecimen(uid,gen,id,species,'Standard','GUPPY-01',1,'Perfect');check(again);eq(duplicate.SpecimenId,r.SpecimenId)
 local stolen,st=service:SecureSpecimen(102,gens[102],id,species,'Standard','GUPPY-01',1,'Perfect');check(not stolen);eq(st,'TargetClaimed')
end
local p=service:GetOwnerState(uid);eq(p.PodCount,3);eq(p.ResearchStars,3);eq(p.FishIndex.PEBBLEFIN.Count,1);eq(p.Coins,150)
local full,fullReason=service:SecureSpecimen(uid,gen,'capture/world/full','PEBBLEFIN','Standard','GUPPY-01');check(not full);eq(fullReason,'SpecimenPodsFull')
local salted,saltReason=service:SecureSpecimen(102,gens[102],'capture/world/salt','NEEDLEFIN','Standard','GUPPY-01');check(not salted);eq(saltReason,'WaterCertificationRequired')
context.Docked=false;local unloaded,ur=service:Unload(uid,gen,'unload/world/1');check(not unloaded);eq(ur,'InvalidServerContext');context.Docked=true
unloaded,ur=service:Unload(uid,gen,'unload/world/1');check(unloaded);eq(ur.Count,3);eq(service:GetOwnerState(uid).PodCount,0);for _,id in ipairs(captureIds) do eq(service:GetOwnerState(uid).Specimens[id].Location,'Stored') end
local ok2,ur2=service:Unload(uid,gen,'unload/world/1');check(ok2);eq(ur2.Count,3)
-- Exact plot and context gates, public DTO excludes private balance/specimens.
local stolenWrite=cmd(102,'Exhibit',{SpecimenId=captureIds[1],TankId='TankStarterA'});check(not stolenWrite.Ok);eq(stolenWrite.Reason,'UnknownSpecimen')
local forged=cmd(uid,'Exhibit',{OwnerUserId=102,SpecimenId=captureIds[1],TankId='TankStarterA'});check(not forged.Ok);eq(forged.Reason,'BadPayload')
context.Own=false;eq(cmd(uid,'Exhibit',{SpecimenId=captureIds[1],TankId='TankStarterA'}).Reason,'OwnerInteractionRequired');context.Own=true
local before=service:GetOwnerState(uid);local seq=before.NextSequence
local exhibit=cmd(uid,'Exhibit',{SpecimenId=captureIds[1],TankId='TankStarterA'},seq,'exhibit-one');check(exhibit.Ok,tostring(exhibit.Reason));eq(exhibit.State.Aquarium.XP,50)
local replay=cmd(uid,'Exhibit',{SpecimenId=captureIds[1],TankId='TankStarterA'},seq,'exhibit-one');check(replay.Ok);eq(replay.Revision,exhibit.Revision);eq(replay.State.Aquarium.XP,50)
eq(cmd(uid,'Exhibit',{SpecimenId=captureIds[2],TankId='TankStarterB'},seq,'exhibit-one').Reason,'TransactionConflict')
local public=service:GetPublicPlot('Plot01');eq(public.OwnerUserId,uid);eq(public.Coins,nil);eq(public.Specimens,nil);eq(public.Tanks.TankStarterA.Specimen.SpeciesId,'PEBBLEFIN');eq(public.Tanks.TankStarterA.Specimen.Id,nil);eq(public.Tanks.TankStarterB.Specimen,nil)
local second=cmd(uid,'Exhibit',{SpecimenId=captureIds[2],TankId='TankStarterA'});check(second.Ok,tostring(second.Reason));eq(second.State.Aquarium.XP,100)
local multiTank=second.State.Aquarium.Tanks.TankStarterA;eq(multiTank.SpecimenId,nil);eq(#multiTank.SpecimenIds,2)
local multiPublic=service:GetPublicPlot('Plot01').Tanks.TankStarterA;eq(multiPublic.Specimen,nil);eq(#multiPublic.Specimens,2);eq(multiPublic.FishCount,2);eq(multiPublic.Capacity,8);eq(multiPublic.Specimens[1].Id,nil);eq(multiPublic.Specimens[2].Id,nil)
check(cmd(uid,'Exhibit',{SpecimenId=captureIds[2],TankId='TankStarterB'}).Ok);eq(service:GetOwnerState(uid).Aquarium.XP,100);eq(service:GetOwnerState(uid).Aquarium.Tanks.TankStarterA.SpecimenId,captureIds[1]);eq(service:GetOwnerState(uid).Aquarium.Tanks.TankStarterA.SpecimenIds,nil)
check(cmd(uid,'Store',{SpecimenId=captureIds[1]}).Ok);check(cmd(uid,'Exhibit',{SpecimenId=captureIds[1],TankId='TankStarterA'}).Ok);eq(service:GetOwnerState(uid).Aquarium.XP,100)
check(cmd(uid,'Feature',{SpecimenId=captureIds[1]}).Ok);eq(cmd(uid,'Sell',{SpecimenId=captureIds[1]}).Reason,'ConfirmRareSale')
local sell=cmd(uid,'Sell',{SpecimenId=captureIds[1],Confirm=true});check(sell.Ok);eq(sell.Result.CoinsAwarded,50);eq(sell.State.Specimens[captureIds[1]],nil);check(sell.State.FishIndex.PEBBLEFIN~=nil)
-- Before-commit failure and unknown acknowledgement; no optimistic success,
-- identical retry recovers exactly the one committed sale/award.
current.FailBefore=true; local s0=service:GetOwnerState(uid); local reqSeq=s0.NextSequence
local failed=cmd(uid,'Sell',{SpecimenId=captureIds[3],Confirm=true},reqSeq,'sale-pending');check(not failed.Ok);eq(failed.Reason,'SavePending');eq(service:GetOwnerState(uid).Coins,s0.Coins)
local busy=cmd(uid,'CollectIncome',{},reqSeq,'other');check(not busy.Ok);eq(busy.Reason,'SavePending')
local saved=cmd(uid,'Sell',{SpecimenId=captureIds[3],Confirm=true},reqSeq,'sale-pending');check(saved.Ok);eq(saved.State.Coins,s0.Coins+180)
current.FailAfter=true; local rseq=service:GetOwnerState(uid).NextSequence
local rename=cmd(uid,'RenameAquarium',{Name='raw name'},rseq,'rename');check(not rename.Ok);eq(rename.Reason,'SavePending');eq(service:GetOwnerState(uid).Aquarium.Name,'Stormglass Aquarium')
local confirm=cmd(uid,'RenameAquarium',{Name='raw name'},rseq,'rename');check(confirm.Ok);eq(confirm.State.Aquarium.Name,'Filtered Reef');eq(current.Data.User_101.Data.Aquarium.Name,'Filtered Reef')
check(not string.find(current.Data.User_101.Data.Receipts['owner:'..rseq].Fingerprint,'raw name',1,true))
-- Actual wet habitat certification and tank compatibility with no fake fish.
local compatible,problem=C.Compatible('NEEDLEFIN','Standard','TankStarterA');check(not compatible);eq(problem,'IncompatibleWater')
compatible,problem=C.Compatible('MIREMAW','Large','TankStarterA');check(not compatible);eq(problem,'ApexTankRequired')
compatible,problem=C.Compatible('BRISTLEBACK','Large','TankStarterA');check(not compatible);eq(problem,'LargerTankRequired')
check(C.Compatible('BRISTLEBACK','Large','TankReefA'));check(C.Compatible('NEEDLEFIN','Standard','TankBrineA'))
-- Honest exact visitor equation, offline cap, collect durable once.
local forecast=service:GetOwnerState(uid).Aquarium;eq(forecast.VisitorsPerMin,2);eq(forecast.CoinsPerMin,12)
now+=30;eq(service:GetOwnerState(uid).Aquarium.UnclaimedCoins,6)
local collect=cmd(uid,'CollectIncome');check(collect.Ok);eq(collect.Result.CoinsAwarded,6)
local priorCoins=collect.State.Coins
check(service:Release(uid,gen));legacyP.FailRead=true;legacyF.FailRead=true
now+=24*3600
local rejoin,admission=other:Admit(uid);check(rejoin,tostring(admission));eq(admission.OfflineEarned,4320);local new=other:GetOwnerState(uid);eq(new.Coins,priorCoins);eq(new.Aquarium.UnclaimedCoins,4320);eq(new.Aquarium.Name,'Filtered Reef');eq(new.Specimens[captureIds[2]].Location,'Exhibited'); check(deepEq(current.Data.User_101.Data.Migration.LegacyProfile,oldProfile));eq(legacyP.Writes,0);eq(legacyF.Writes,0)
legacyP.FailRead=false;legacyF.FailRead=false
-- Old owner cannot mutate after freeing slot. Rejoin same account uses new
-- durable snapshot, not prior object's transient slot/model state.
check(not service:ApplyOwner(uid,{Generation=gen,Sequence=999,RequestId='old',Action='CollectIncome',Payload={}}).Ok)
-- Pure progression: exact XP/stars gate, fixed room sockets, optional treats.
local sim=P.New(999,now); sim.Coins=20000
local function act(a,d) local ok,r=R.ApplyOwner(sim,a,d or {},now);check(ok,tostring(r));return r end
for _,sp in ipairs({'PEBBLEFIN','DARTFIN','BRISTLEBACK'}) do local ok,r=R.SecureSpecimen(sim,sp,'Standard','GUPPY-01',1,'Secure',now);check(ok,tostring(r)) end
check(R.Unload(sim,now));check(R.Milestone(sim,'Event','Stormfront',now));check(R.Milestone(sim,'Event','Whirlpool',now));eq(sim.Tier,2);eq(sim.ResearchStars,5)
act('BuyFrame',{FrameId='MANTA-02'});act('BuyModule',{FrameId='GUPPY-01',ModuleId='SonarLens'});check(sim.OwnedFrames['GUPPY-01'].Modules.SonarLens==1)
local no,why=R.ApplyOwner(sim,'BuyRoom',{RoomId='ReefWing'},now);check(not no);eq(why,'AquariumLevelRequired')
sim.Aquarium.XP=250;sim.Aquarium.Level=2;act('BuyRoom',{RoomId='ReefWing'});check(sim.Aquarium.Tanks.TankReefA~=nil);eq(sim.Aquarium.XP,325)
act('BuyDecoration',{SocketId='Decor_ReefWing_01',DecorId='RiverPlant',Rotation=90});eq(sim.Aquarium.Decorations.Decor_ReefWing_01.Rotation,90)
no,why=R.ApplyOwner(sim,'BuyDecoration',{SocketId='Decor_ReefWing_01',DecorId='ViewingBench',Rotation=0},now);check(not no);eq(why,'SocketOccupied')
act('RotateDecoration',{SocketId='Decor_ReefWing_01',Rotation=180});act('RemoveDecoration',{SocketId='Decor_ReefWing_01'})
local firstId;for id,s in pairs(sim.Specimens) do if s.SpeciesId=='PEBBLEFIN' then firstId=id end end
act('Exhibit',{SpecimenId=firstId,TankId='TankReefA'});act('BuyTreat',{});act('UseTreat',{SpecimenId=firstId});eq(sim.Aquarium.Treats,0);local enhanced=R.Forecast(sim,now).AttractionPoints;eq(enhanced-R.Forecast(sim,now+90).AttractionPoints,3)
local earned=R.Accrue(sim,now+120);check(earned>0);eq(sim.Aquarium.TreatUntil[firstId],nil)
local valid,why=P.Validate(sim,999);check(valid,why)
local corrupt=P.Copy(sim);corrupt.Aquarium.Tanks.TankStarterA.SpecimenId=firstId;local good=P.Validate(corrupt,999);check(not good)
-- Across arbitrary clock fractions, accrual only server elapsed/cap, never client values.
for i=1,180 do R.Accrue(sim,now+120+i);check(sim.Aquarium.VisitorSeconds>=0 and sim.Aquarium.VisitorSeconds<60);check(P.Validate(sim,999)) end
print('Aquarium v1.2 foundation: '..checks..' assertions passed')
