-- Actual deterministic quest definitions + actual accepted sonar proof path.
-- Aquarium transaction boundary is independently exercised by durable
-- retention tests; this fixture deliberately observes immutable server calls.
local Roblox=require('@lune/roblox')
local V,CF=Roblox.Vector3,Roblox.CFrame
local Q=require('../src/aquarium/RetentionQuestRules')
local C=require('../src/aquarium/AquariumCatalog')
local P=require('../src/aquarium/AquariumProfile')
local Creature=require('../src/subcapture/CreatureCatalog')
local World=require('../src/overhaul_world/WorldConfig')
local Encounter=require('../src/subcapture/CreatureEncounterService')
local Capture=require('../src/subcapture/SubCaptureService')
local Research=require('../src/aquarium/ResearchProgressionService')
local checks=0
local function check(value,msg)checks+=1;assert(value,msg or 'check '..checks)end
local function eq(a,b,msg)check(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a))end
local function vector(a)return V.new(a.X,a.Y,a.Z)end
local function totalXP(rows)local n=0;for _,r in ipairs(rows)do n+=r.XP or 0;eq(r.Coins or 0,0,'repeatable quest never creates new Coins')end;return n end
local function sumKeys(rows)local t={};for _,r in ipairs(rows)do check(not t[r.Id],'unique active IDs');t[r.Id]=true end;return t end
for i,id in ipairs(Creature.Order)do eq(Q.OrdinarySpecies[i],id,'canonical ordinary roster')end
eq(#Q.OrdinarySpecies,#Creature.Order);check(not table.find(Q.OrdinarySpecies,'MIREMAW'))
local newIDs={};local oldIDs={}
for day=19000,19365 do
 local old=Q.Templates('Daily',day,1,nil,C);eq(#old,3,'legacy count')
 eq(old[1].Id,'Capture3');eq(old[2].Id,'Visitors10')
 eq(old[3].Id,if day%2==0 then 'Sonar5'else 'Collect1','legacy exact deterministic rotation');eq(totalXP(old),115)
 local focus=Q.FocusZone({OwnedFrames={['GUPPY-01']={}}},day)
 check(focus=='SunlitShelf'or focus=='Rootmaze','starter only')
 local rows=Q.Templates('Daily',day,2,focus,C);eq(#rows,3);eq(totalXP(rows),115)
 local set=sumKeys(rows)
 check(set.Banked3 and set.AquariumVisitors10 and (set.FieldJournal or set.CollectIncome));check(not set.Capture3)
 if set.FieldJournal then
  eq(rows[3].ZoneId,focus);eq(rows[3].Counter,'ZoneScan_'..focus)
  eq(Q.Templates('Daily',day,2,focus,C)[3].ZoneId,focus,'frozen variant')
  for _,site in ipairs(World.GetSpawnSites(focus))do check(World.CanOccupy('GUPPY-01',vector(site.Position)),'starter survey sites reachable')end
 end
 for id in pairs(set)do newIDs[id]=true end;for id in pairs(sumKeys(old))do oldIDs[id]=true end
end
for id in pairs(newIDs)do check(not oldIDs[id],'legacy/new IDs cannot conflict')end
eq(totalXP(Q.Templates('Weekly',0,1,nil,C)),400)
local weekly=Q.Templates('Weekly',1,2,nil,C);eq(totalXP(weekly),400);eq(weekly[3].Id,'BankedSpecies2')
local monthly=Q.Templates('Monthly',1,2,nil,C);eq(totalXP(monthly),200);eq(#monthly,3)
eq(#Q.Templates('Monthly',1,1,nil,C),0,'no invented previous monthly plans')
eq(#Q.Templates('Daily',1,999,nil,C),0,'unknown schema no plan')
local all=Q.AllDefinitions('Daily',C);sumKeys(all);eq(Q.Definition('Daily','FieldJournal',C).XP,35)
eq(Q.Definition('Daily','Capture3',C).Goal,3);eq(Q.Definition('Daily','Collect1',C).XP,35)
eq(Q.Definition('Weekly','Event3',C).XP,160);eq(Q.Definition('Monthly','Banked30',C).Goal,30)
check(Q.Definition('Daily','Untrusted',C)==nil)
local acquired={OwnedFrames={['GUPPY-01']={},['MANTA-02']={},['KRAKEN-04']={}},Milestones={SaltwaterSurvey=true,DeepGrottoSurvey=true}}
local zones={};for day=0,31,2 do zones[Q.FocusZone(acquired,day)]=true end
check(zones.SunlitShelf and zones.Rootmaze and zones.SaltglassReach and zones.DeepGrotto,'eligible real regions after ownership/surveys')
for _,site in ipairs(World.GetSpawnSites('SaltglassReach'))do check(World.CanOccupy('MANTA-02',vector(site.Position)),'salt survey reachable certified owned frame')end
for _,site in ipairs(World.GetSpawnSites('DeepGrotto'))do check(World.CanOccupy('KRAKEN-04',vector(site.Position)),'deep survey reachable certified owned frame')end
local gated={OwnedFrames={['GUPPY-01']={},['MANTA-02']={},['KRAKEN-04']={}},Milestones={}}
for day=0,31,2 do local z=Q.FocusZone(gated,day);check(z=='SunlitShelf'or z=='Rootmaze','survey progression must already be unlocked')end
eq(Q.Progress(Q.Definition('Daily','Banked3',C),{Captures=40}),0,'unbanked captures not progress')
eq(Q.Progress(Q.Definition('Daily','Banked3',C),{BankedFish=2}),2)
eq(Q.Progress(Q.Definition('Daily','Banked3',C),{BankedFish=10}),3)
eq(Q.Progress(Q.Definition('Daily','Banked3',C),{BankedFish=0/0}),0)
eq(Q.Progress(weekly[3],{BankedSpecies_PEBBLEFIN=999,BankedSpecies_MIREMAW=1,BankedSpecies_UNKNOWN=1}),1,'no rare Apex or arbitrary species count')
eq(Q.Progress(weekly[3],{BankedSpecies_PEBBLEFIN=1,BankedSpecies_DARTFIN=1}),2)
local aq=monthly[3]
eq(Q.Progress(aq,{Visitors=125,ExhibitedSpecies_PEBBLEFIN=10}),50,'alternatives max, not additive')
eq(Q.Progress(aq,{Visitors=250}),100)
eq(Q.Progress(aq,{ExhibitedSpecies_PEBBLEFIN=1,ExhibitedSpecies_DARTFIN=1}),100)
eq(Q.Progress(aq,{ExhibitedSpecies_PEBBLEFIN=100,ExhibitedSpecies_MIREMAW=1}),50,'repeated assignments and Apex not two species')
eq(Q.ProgressDetail(aq,{Visitors=125,ExhibitedSpecies_PEBBLEFIN=10}),'Simulated visitors 125/250 · OR species displayed 1/2')
-- Production capture service creates the proof using only actual canonical
-- encounter registry search results. Research accepts only matching actor /
-- world / credentialed habitat, not a client-provided target or position.
local day=20000;local now=day*86400+100
local uid,worldId=777,'retention-proof-world'
local a={OwnerUserId=uid,WorldSessionId=worldId,Generation=1,VehicleId='vehicle',ExpeditionId='vehicle:trip:1',PlotGeneration=1,FrameId='GUPPY-01',Phase='Flight',WaterType='Freshwater',RegionId='StormglassBasin',Hull=100,Velocity=V.zero}
local shelf=vector(World.GetSpawnSites('SunlitShelf')[1].Position);local roots=vector(World.GetSpawnSites('Rootmaze')[1].Position)
local function move(pos)
 a.Position=pos;a.Pose=CF.new(pos)
end
move(roots)
local vehicle={}
function vehicle:GetState(u)return if u==uid then a else nil end
function vehicle:GetPlotGeneration(u,g)return if u==uid and g==a.Generation then a.PlotGeneration else nil end
function vehicle:IsActive(u,g)return u==uid and a.Generation==g and (a.Phase=='Flight'or a.Phase=='Capture')end
local field={Id='FieldJournal',ZoneId='SunlitShelf',PeriodKey=day,Goal=1,Progress=0,Claimed=false}
local owner={OwnerUserId=uid,Generation=1,ActiveFrame='GUPPY-01',Tier=1,PodCount=0,PodCapacity=3,Quests={Daily={field},Achievements={{Id='FirstContact',Goal=1,Progress=1}}}}
local calls={};local aquarium={}
function aquarium:GetAdmission(u)return if u==uid then {Generation=1}else nil end
function aquarium:GetOwnerState(u)return if u==uid then owner else nil end
function aquarium:AwardMilestone(u,g,key,kind,value)
 check(u==uid and g==1,'exact admitted owner')
 table.insert(calls,{Key=key,Kind=kind,Value=value})
 if kind=='HabitatScan' then
  eq(value.ZoneId,field.ZoneId);eq(value.DayKey,day)
  field.Progress=1
 end
 return true,{Kind=kind,Value=value}
end
local clear=true;local enc=Encounter.new({Now=function()return now end,ClearPath=function()return clear end,WorldId=worldId});enc:ConfigureWorld(World)
local research=Research.new({Aquarium=aquarium,Vehicle=vehicle,World=World,WorldId=worldId,Now=function()return now end,Spawn=function(f)f()end})
local proofs={}
local service=Capture.new({Now=function()return now end,ClearPath=function()return clear end,Vehicle=vehicle,Aquarium=aquarium,Encounter=enc,Spawn=function(f)f()end,OnSonar=function(u,p)
 table.insert(proofs,p);check(research:OnSonar(u,p));return true
end})
local seq=0
local function scan(extra)
 seq+=1
 local snap=service:Snapshot(uid);local payload={SessionId=snap.SessionId,Sequence=seq,Action='Sonar'}
 if extra then for k,v in pairs(extra)do payload[k]=v end end
 return service:Handle(uid,payload)
end
check(scan());check(proofs[1].ObservedZones.Rootmaze==true and proofs[1].Count>0,'actual rootmaze included registry fish')
eq(#calls,0,'wrong pinned habitat no award')
now+=6
check(not scan({ObservedZones={SunlitShelf=true}}),'client request cannot include proof')
eq(#proofs,1)
move(shelf)
a.WaterType='Saltwater';local priorProofs=#proofs;local bad,why=scan();check(not bad and why=='StaleVehicle','canonical actual water mismatch denied');eq(#proofs,priorProofs,'wrong water no proof');eq(#calls,0)
a.WaterType='Freshwater';now+=6
local entities=enc.Entities;enc.Entities={}
check(scan());eq(proofs[#proofs].Count,0,'empty scan no reward');eq(#calls,0);enc.Entities=entities
now+=6
-- Canonical open water, close enough to hear actual shelf fish but outside
-- the shelf ring, must not fulfill the region visit.
move(V.new(160,-10,55));check(World.ZoneAt(a.Position)==nil)
check(scan());check(proofs[#proofs].ObservedZones.SunlitShelf==true,'actual shelf echo outside ring');eq(#calls,0)
now+=6;move(shelf)
check(scan());local p=proofs[#proofs]
check(p.ObservedZones.SunlitShelf==true and p.Count>0,'actual included ordinary shelf contact')
eq(#calls,1);eq(calls[1].Kind,'HabitatScan');eq(calls[1].Key,'rf/'..day..'/SunlitShelf')
eq(field.Progress,1);check(service:Snapshot(uid).ObservedZones==nil,'proof not leaked to client DTO')
check(not research:OnSonar(uid,p),'duplicate accepted scan cannot replay')
now+=6;check(scan());eq(#calls,1,'later valid scan does not farm daily')
-- Malformed, out-of-day and unauthorized direct server proof are defensively
-- rejected even though no client path calls Research.OnSonar directly.
field.Progress=0
local sid=service:Snapshot(uid).SessionId
check(not research:OnSonar(uid,{SessionId='wrong',Sequence=999,HasPebblefin=true,Count=2,ObservedZones={SunlitShelf=true}}))
check(research:OnSonar(uid,{SessionId=sid,Sequence=100,HasPebblefin=false,Count=2,ObservedZones={SunlitShelf=true,Bogus=true}}));eq(#calls,1)
a.FrameId='MANTA-02';owner.ActiveFrame='MANTA-02';check(research:OnSonar(uid,{SessionId=sid,Sequence=101,HasPebblefin=false,Count=2,ObservedZones={SunlitShelf=true}}));eq(#calls,1,'actual wrong certification rejected')
a.FrameId='GUPPY-01';owner.ActiveFrame='GUPPY-01';now=(day+1)*86400+1
check(research:OnSonar(uid,{SessionId=sid,Sequence=102,HasPebblefin=false,Count=2,ObservedZones={SunlitShelf=true}}));eq(#calls,1,'old day proof cannot credit next day')
research:Destroy();service:RemovePlayer(uid)
-- End-to-end actual durable service: real profile admission + production
-- encounter search/capture proof + research queue + immutable milestone
-- transaction + real owner claim. No fabricated banked counter or reward.
local Store=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local realId=778;local t=day*86400+150;local serial=0;local db={Rows={}}
function db:GetAsync(k)return P.Copy(self.Rows[k])end
function db:UpdateAsync(k,f)local result=f(P.Copy(self.Rows[k]));if result then self.Rows[k]=P.Copy(result);return P.Copy(result)end end
local store=Store.new({Backend=db,StoreName=Store.StoreName,Clock=function()return t end,Token=function()serial+=1;return 'retention-lease-'..serial end,JobId='retention-proof',LegacyReader=function()return true,{Version=1,Status='Complete'}end})
local real=A.new({Store=store,Clock=function()return t end,AuthorizeOwner=function()return true end,IsDocked=function()return true end,CanCapture=function()return true end})
local admitted,admission=real:Admit(realId);check(admitted,'actual durable new profile admitted')
local function view()return assert(real:GetOwnerState(realId))end
local function fieldRow()
 for _,q in ipairs(view().Quests.Daily)do if q.Id=='FieldJournal'then return q end end
end
local initial=assert(fieldRow());eq(initial.ZoneId,'SunlitShelf');eq(initial.Progress,0)
local actual={OwnerUserId=realId,WorldSessionId=worldId,Generation=1,VehicleId='real',ExpeditionId='real:trip:1',PlotGeneration=admission.Generation,FrameId='GUPPY-01',Phase='Flight',WaterType='Freshwater',RegionId='StormglassBasin',Hull=100,Velocity=V.zero,Position=shelf,Pose=CF.new(shelf)}
local rv={}
function rv:GetState(u)return if u==realId then actual else nil end
function rv:GetPlotGeneration(u,g)return if u==realId and g==actual.Generation then actual.PlotGeneration else nil end
function rv:IsActive(u,g)return u==realId and actual.Generation==g and actual.Phase=='Flight'end
local re=Encounter.new({Now=function()return t end,ClearPath=function()return true end,WorldId=worldId});re:ConfigureWorld(World)
local callbacks=0
local rr=Research.new({Aquarium=real,Vehicle=rv,World=World,WorldId=worldId,Now=function()return t end,Spawn=function(f)f()end,OnChanged=function(_,r)if r.Kind=='HabitatScan'then callbacks+=1 end end})
local rs=Capture.new({Now=function()return t end,ClearPath=function()return true end,Vehicle=rv,Aquarium=real,Encounter=re,Spawn=function(f)f()end,OnSonar=function(u,proof)check(rr:OnSonar(u,proof),'actual accepted research proof');return true end})
local trip=rs:Snapshot(realId).SessionId
check(rs:Handle(realId,{SessionId=trip,Sequence=1,Action='Sonar'}),'actual sonar accepted')
-- Multiple exact accepted intents are serialized, never independently yielded
-- from the same pulse; drain the next pending milestone through the real step.
rr:Step({realId})
eq(fieldRow().Progress,1,'real durable field milestone recorded')
eq(callbacks,1,'one durable proof receipt')
local before=view();local req={Generation=admission.Generation,Sequence=before.NextSequence,RequestId='field-claim-1',Action='ClaimQuest',Payload={Kind='Daily',QuestId='FieldJournal',PeriodKey=day}}
local claim=real:ApplyOwner(realId,req);check(claim.Ok,'actual owner field quest claimed: '..tostring(claim.Reason));eq(claim.Result.XPAwarded,35)
eq(view().Aquarium.XP,before.Aquarium.XP+35,'no automatic or duplicate award')
eq(view().Coins,before.Coins,'field journal no Coins inflation')
local replay=real:ApplyOwner(realId,req);check(replay.Ok and replay.Replayed==true,'same confirmed claim receipt replay')
eq(view().Aquarium.XP,before.Aquarium.XP+35,'replay cannot grant again')
t+=6;check(rs:Handle(realId,{SessionId=trip,Sequence=2,Action='Sonar'}));eq(callbacks,1,'claimed quest no more persistence')
local forged=real:ApplyOwner(realId,{Generation=admission.Generation,Sequence=view().NextSequence,RequestId='forged-progress',Action='HabitatScan',Payload={ZoneId='SunlitShelf',DayKey=day}})
check(not forged.Ok,'owner action cannot submit habitat proof')
local wrong,why=real:AwardMilestone(realId,admission.Generation,'wrong-habitat','HabitatScan',{ZoneId='Rootmaze',DayKey=day})
check(not wrong and why=='QuestProofUnavailable','durable exact pinned habitat revalidated')
local expired,oldWhy=real:AwardMilestone(realId,admission.Generation,'expired-habitat','HabitatScan',{ZoneId='SunlitShelf',DayKey=day-1})
check(not expired and oldWhy=='QuestPeriodExpired','durable wrong day rejected')
rr:Destroy();rs:RemovePlayer(realId);check(real:Release(realId,admission.Generation),'durable proof profile released')
print('V12 retention templates and actual sonar field-journal proofs:',checks,'checks')
