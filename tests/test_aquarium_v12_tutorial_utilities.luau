--!nonstrict
local P=require('../src/aquarium/AquariumProfile')
local C=require('../src/aquarium/AquariumCatalog')
local Store=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local Research=require('../src/aquarium/ResearchProgressionService')
local W=require('../src/overhaul_world/WorldConfig')
local V=require('@lune/roblox').Vector3
local checks=0;local function check(v,msg)checks+=1;assert(v,msg or 'check '..checks)end;local function eq(a,b,msg)check(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a))end
local function approx(a,b)check(math.abs(a-b)<1e-8,tostring(a)..' != '..tostring(b))end
local now=1700700000;local serial=0
local db={Data={},Writes=0};function db:GetAsync(k)return P.Copy(self.Data[k])end;function db:UpdateAsync(k,fn)local v=fn(P.Copy(self.Data[k]));if v then self.Data[k]=P.Copy(v);self.Writes+=1;return P.Copy(v)end end
local actors={};local vehicle={}
function vehicle:GetState(uid)return actors[uid]end
function vehicle:GetPlotGeneration(uid,gen)return if actors[uid] and actors[uid].Generation==gen then actors[uid].PlotGeneration else nil end
function vehicle:IsActive(uid,gen)local a=actors[uid];return a and a.Generation==gen and (a.Phase=='Flight' or a.Phase=='Capture')end
local function setup(job)
 local s=Store.new({Backend=db,StoreName=Store.StoreName,Clock=function()return now end,Token=function()serial+=1;return 'token-'..serial end,JobId=job,LegacyReader=function()return true,{Version=1,Status='Complete'}end})
 return A.new({Store=s,Clock=function()return now end,AuthorizeOwner=function()return true end,IsDocked=function(uid)return actors[uid] and actors[uid].Phase=='Docked'end,CanCapture=function(uid)return actors[uid] and actors[uid].Phase=='Capture'end}),s
end
local a,s=setup('feature-test');local uid,neighbor=601,602;local gen={};local world='tutorial-world'
for _,u in ipairs({uid,neighbor})do local ok,v=a:Admit(u);check(ok);gen[u]=v.Generation;actors[u]={OwnerUserId=u,WorldSessionId=world,VehicleId='vehicle-'..u,Generation=1,PlotGeneration=v.Generation,FrameId='GUPPY-01',Phase='Docked',Position=V.new(205,-15,100),Velocity=V.zero,WaterType='Freshwater',Hull=100}end
local research=Research.new({Aquarium=a,Vehicle=vehicle,World=W,WorldId=world,Now=function()return now end,Spawn=function(f)f()end})
local req=0;local function op(u,action,payload,seq,id)local p=a:GetOwnerState(u);req+=1;return a:ApplyOwner(u,{Sequence=seq or p.NextSequence,Generation=gen[u],RequestId=id or ('ftue-'..req),Action=action,Payload=payload or {}})end
local function must(u,action,payload)local r=op(u,action,payload);check(r.Ok,action..' '..tostring(r.Reason));return r end
local function owner(u)return assert(a:GetOwnerState(u))end
local function tick(dt)now+=dt;research:Step({uid,neighbor})end
local function advance(dt)while dt>0 do local step=math.min(40,dt);tick(step);dt-=step;check(a:Checkpoint(uid));check(a:Checkpoint(neighbor))end end
local function cap(u,id,species)local actor=actors[u];actor.Phase='Capture';local ok,r=a:SecureSpecimen(u,gen[u],id,species,'Standard','GUPPY-01');check(ok,tostring(r));return r.SpecimenId end
local function unload(u,id)actors[u].Phase='Docked';check(a:Unload(u,gen[u],id))end
-- Actual tutorial steps, no client-side skip award or fabricated completion.
eq(owner(uid).Tutorial.Id,'Board');check(not owner(uid).Tutorial.CanSkip);eq(op(uid,'SkipTutorial',{}).Reason,'FirstActionRequired')
actors[uid].Phase='Flight';tick(1);eq(owner(uid).Tutorial.Id,'Move');check(owner(uid).Tutorial.CanSkip)
actors[uid].Position+=V.new(13,0,0);tick(1);eq(owner(uid).Tutorial.Id,'Sonar')
check(not research:OnSonar(uid,{SessionId='forged',Sequence=1,HasPebblefin=true}));eq(owner(uid).Tutorial.Id,'Sonar');check(research:OnSonar(uid,{SessionId=world..':1:vehicle-'..uid,Sequence=1,HasPebblefin=true}));eq(owner(uid).Tutorial.Id,'Capture')
local first=cap(uid,'ftue/catch/1','PEBBLEFIN');eq(owner(uid).Tutorial.Id,'Return');unload(uid,'ftue/unload/1');eq(owner(uid).Tutorial.Id,'Choose')
must(uid,'Exhibit',{SpecimenId=first,TankId='TankStarterA'});eq(owner(uid).Tutorial.Id,'Income');advance(60);check(owner(uid).Aquarium.UnclaimedCoins>=3);must(uid,'CollectIncome');eq(owner(uid).Tutorial.Id,'Upgrade')
-- Actual earned onboarding claims fund accessible first utility.
for _,q in ipairs(owner(uid).Quests.Achievements)do if not q.Claimed and q.Progress>=q.Goal then must(uid,'ClaimQuest',{Kind='Achievements',QuestId=q.Id,PeriodKey=q.PeriodKey})end end
must(uid,'BuyModule',{FrameId='GUPPY-01',ModuleId='SonarLens'});check(owner(uid).Tutorial.Completed);eq(owner(uid).Tutorial.Id,'Complete');eq(a:GetFrameTuning(uid,gen[uid],'GUPPY-01').SonarRange,100)
actors[neighbor].Phase='Flight';tick(1);check(owner(neighbor).Tutorial.CanSkip);local neighborCoins=owner(neighbor).Coins;must(neighbor,'SkipTutorial');check(owner(neighbor).Tutorial.Skipped);eq(owner(neighbor).Coins,neighborCoins);eq(op(neighbor,'SkipTutorial',{}).Reason,'AlreadySkipped')
-- Optional non-streak daily track is once per UTC day and physical quests
-- remain independent. Leave/rejoin after skipped days preserves next step.
local day=owner(uid).DailyRewards;check(day.CanClaim);eq(day.NextIndex,1);local prior=owner(uid).Coins;local seq=owner(uid).NextSequence
local d=op(uid,'ClaimDailyReward',{DayKey=day.DayKey,TrackIndex=1},seq,'daily-one');check(d.Ok);eq(d.Result.CoinsAwarded,25);eq(d.State.Coins,prior+25);check(d.State.DailyRewards.ClaimedToday);local replay=op(uid,'ClaimDailyReward',{DayKey=day.DayKey,TrackIndex=1},seq,'daily-one');check(replay.Ok);eq(replay.State.Coins,prior+25);eq(op(uid,'ClaimDailyReward',{DayKey=day.DayKey,TrackIndex=2}).Reason,'DailyRewardAlreadyClaimed')
-- Supply actual earned money without test admin mutation.
local function trip(n,count)
 local ids={};for i=1,count or 3 do local sp=({'PEBBLEFIN','DARTFIN','BRISTLEBACK'})[(i-1)%3+1];table.insert(ids,cap(uid,'feature/catch/'..n..'/'..i,sp))end;unload(uid,'feature/unload/'..n);return ids
end
for i=1,5 do local ids=trip(i);for _,id in ipairs(ids)do must(uid,'Sell',{SpecimenId=id,Confirm=true})end end
-- Actual utility paid grades separate from slots; tuning changes one named
-- effect each, and reinstall costs nothing. Capacity can't strand pods.
local default=a:GetFrameTuning(uid,gen[uid],'GUPPY-01');eq(default.SonarRange,100);approx(default.AccelerationScale,1);eq(default.OrdinaryPodBonus,0);eq(default.ShieldBonus,0)
must(uid,'BuyModule',{FrameId='GUPPY-01',ModuleId='DriveFin'});local drive=a:GetFrameTuning(uid,gen[uid],'GUPPY-01');approx(drive.AccelerationScale,1.08);eq(drive.SonarRange,100);approx(drive.TurnScale,1)
local podBuy=must(uid,'BuyModule',{FrameId='GUPPY-01',ModuleId='PodRack'});check(not podBuy.Result.Installed);eq(podBuy.State.OwnedFrames['GUPPY-01'].OwnedModules.PodRack,1);eq(podBuy.State.PodCapacity,3);eq(op(uid,'EquipModule',{FrameId='GUPPY-01',ModuleId='PodRack'}).Reason,'ModuleSlotsFull')
local before=owner(uid).Coins;must(uid,'RemoveModule',{FrameId='GUPPY-01',ModuleId='DriveFin'});must(uid,'EquipModule',{FrameId='GUPPY-01',ModuleId='PodRack'});eq(owner(uid).Coins,before);eq(owner(uid).PodCapacity,4);local rack=a:GetFrameTuning(uid,gen[uid],'GUPPY-01');eq(rack.OrdinaryPodBonus,1);approx(rack.TurnScale,.96);approx(rack.AccelerationScale,1)
for i=1,4 do cap(uid,'feature/podfull/'..i,'PEBBLEFIN')end;actors[uid].Phase='Docked';eq(op(uid,'RemoveModule',{FrameId='GUPPY-01',ModuleId='PodRack'}).Reason,'UnloadFirst');unload(uid,'feature/unloadpod');must(uid,'RemoveModule',{FrameId='GUPPY-01',ModuleId='PodRack'});eq(owner(uid).PodCapacity,3);must(uid,'EquipModule',{FrameId='GUPPY-01',ModuleId='DriveFin'});eq(owner(uid).Coins,before);approx(a:GetFrameTuning(uid,gen[uid],'GUPPY-01').AccelerationScale,1.08)
-- Optional physical starter pad: owned only after durable Coin purchase;
-- occupied tank cannot disappear, required rooms' tanks non-removable.
local p=owner(uid);eq(p.Aquarium.Tanks.TankStarterC,nil);check(p.Aquarium.TankRequirements.TankStarterC.CanBuy)
local purchased=must(uid,'BuyTank',{TankId='TankStarterC'});eq(purchased.Result.CoinsSpent,350);check(purchased.State.Aquarium.Tanks.TankStarterC~=nil);eq(op(uid,'BuyTank',{TankId='TankStarterC'}).Reason,'TankOwned');eq(op(uid,'RemoveTank',{TankId='TankStarterA'}).Reason,'TankNotOptional')
local stored;for id,x in pairs(owner(uid).Specimens)do if x.Location=='Stored'then stored=id;break end end;check(stored~=nil);must(uid,'Exhibit',{SpecimenId=stored,TankId='TankStarterC'});eq(op(uid,'RemoveTank',{TankId='TankStarterC'}).Reason,'StoreSpecimenFirst');must(uid,'Store',{SpecimenId=stored});local balance=owner(uid).Coins;must(uid,'RemoveTank',{TankId='TankStarterC'});eq(owner(uid).Coins,balance);eq(owner(uid).Aquarium.Tanks.TankStarterC,nil)
-- Enrichment authoritative and optional; visible cue reflects actual server
-- timed state, no fish maintenance/mandatory death or client reward math.
must(uid,'BuyTreat',{});must(uid,'UseTreat',{SpecimenId=first});eq(owner(uid).Aquarium.Treats,0);local plot=owner(uid).PlotId;local pub=a:GetPublicPlot(plot);check(pub.Tanks.TankStarterA.Specimen.TreatActive);eq(pub.Tanks.TankStarterA.Specimen.TreatEndsAt,now+90);eq(op(uid,'UseTreat',{SpecimenId=first}).Reason,'NoTreat');advance(90);pub=a:GetPublicPlot(plot);eq(pub.Tanks.TankStarterA.Specimen.TreatActive,false);eq(owner(uid).Specimens[first].Location,'Exhibited')
-- Exact grades + permanent rank level gains, no broad all-stat boost.
for frameId in pairs(C.Frames)do for rank=1,3 do for level=1,5 do
 local f={Rank=rank,Level=level,Modules={}}
 local mod=C.GetUtilityModifiers(frameId,f);approx(mod.RoleScale,1+.015*((rank-1)*4+level-1)+.04*(rank-1));eq(mod.SonarRange,90);eq(mod.ShieldBonus,0);approx(mod.AccelerationScale,1)
 f.Modules={DriveFin=rank,SonarLens=rank,ShieldCapacitor=rank,PodRack=rank,HullReinforcement=rank,PressureSeal=rank};mod=C.GetUtilityModifiers(frameId,f);eq(mod.OrdinaryPodBonus,rank);eq(mod.SonarRange,({100,108,116})[rank]);eq(mod.ShieldBonus,({8,14,20})[rank]);eq(mod.HullBonus,if frameId=='KRAKEN-04'then ({10,18,26})[rank]else 0);approx(mod.PressureResistance,if frameId=='KRAKEN-04'then ({.15,.25,.35})[rank]else 0)
end end end
-- Defensive handler unit tests on owned isolated fixture only: malformed
-- fields never trigger storage or reflect arbitrary client tables.
local writes=db.Writes;local e=owner(uid);local function reject(command)local r=a:ApplyOwner(uid,command);check(not r.Ok);check(type(r.Sequence)~='table');check(type(r.RequestId)~='table');check(type(r.Generation)~='table')end
reject({Generation={},Sequence={},Action='CollectIncome',RequestId={}});reject({Generation=e.Generation,Sequence=0/0,Action='CollectIncome',RequestId='bad'});reject({Generation=e.Generation,Sequence=e.NextSequence,Action='CollectIncome',RequestId='bad',Payload={Coins=1000000}});reject({Generation=e.Generation,Sequence=e.NextSequence,Action='BuyTank',RequestId='bad',Payload={TankId='TankStarterC',Price=0}});reject({Generation=e.Generation,Sequence=e.NextSequence,Action='RenameAquarium',RequestId='bad',Payload={Name=string.char(255)}});reject({Generation=e.Generation,Sequence=e.NextSequence,Action='CollectIncome',RequestId='bad',Payload={nested={a=1}}});eq(db.Writes,writes)
check(a:Release(uid,gen[uid]));check(a:Release(neighbor,gen[neighbor]));now+=3*86400;local rejoined,ad=a:Admit(uid);check(rejoined);gen[uid]=ad.Generation;actors[uid].PlotGeneration=gen[uid];eq(owner(uid).DailyRewards.NextIndex,2);check(owner(uid).DailyRewards.CanClaim);check(owner(uid).Tutorial.Completed);local later=must(uid,'ClaimDailyReward',{DayKey=owner(uid).DailyRewards.DayKey,TrackIndex=2});eq(later.Result.CoinsAwarded,40)
local n2,nad=a:Admit(neighbor);check(n2);check(owner(neighbor).Tutorial.Skipped);print('Tutorial, utility, standalone tank, daily track and security: '..checks..' assertions passed')
