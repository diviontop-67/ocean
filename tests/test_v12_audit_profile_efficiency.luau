-- P1/P2: six real admitted profiles + actual vehicle Session snapshots at
-- 1/250/1000 specimens, counted owner-view construction and exact public
-- projection equality. Native physics/network and production timing excluded.
local rb=require('@lune/roblox');Vector3=rb.Vector3;CFrame=rb.CFrame
local serde=require('@lune/serde')
local C=require('../src/aquarium/AquariumCatalog')
local P=require('../src/aquarium/AquariumProfile')
local R=require('../src/aquarium/AquariumRules')
local S=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local Vehicle=require('../src/submarine/SubmarineSessionService')
local n=0;local function check(x,m)n+=1;assert(x,m or tostring(n))end
local function equal(x,y)
 if type(x)~=type(y)then return false end;if type(x)~='table'then return x==y end
 for k,v in pairs(x)do if not equal(v,y[k])then return false end end
 for k in pairs(y)do if x[k]==nil then return false end end;return true
end
-- Previous full-owner public projection, independently retained here for
-- equality with the new bounded path, including all optional fields.
local function priorPublic(p,ad,now)
 local public={PlotId=ad.PlotId,Generation=ad.Generation,Revision=p.Revision,Occupied=true,OwnerUserId=p.OwnerUserId,
  Name=p.Aquarium.Name,Rooms=P.Copy(p.Aquarium.Rooms),Tanks={},Decorations=P.Copy(p.Aquarium.Decorations),VisitorsPerMin=p.Aquarium.VisitorsPerMin,
  VisibleVisitorTarget=p.Aquarium.VisibleVisitorTarget,Prestige=p.Aquarium.Prestige,Level=p.Aquarium.Level,Accreditation=p.Aquarium.Accreditation,
  AccreditationName=p.Aquarium.AccreditationView.Name,TrophyTitle=if p.Trophies.MiremawKeeper then C.MiremawTrophyTitle else nil}
 local featured=p.Aquarium.FeaturedSpecimenId and p.Specimens[p.Aquarium.FeaturedSpecimenId];if featured then public.Featured={SpeciesId=featured.SpeciesId,SizeClass=featured.SizeClass,Rarity=featured.Rarity,Name=C.Species[featured.SpeciesId].Name}end
 for id,t in pairs(p.Aquarium.Tanks)do
  local specimen=t.SpecimenId and p.Specimens[t.SpecimenId];local row={RoomId=t.RoomId,WaterType=t.WaterType,SizeClass=t.SizeClass,Capacity=C.TankCapacity(id),FishCount=specimen and specimen.Count or 0,UsedUnits=specimen and C.SpecimenSize(specimen.SpeciesId,specimen.SizeClass)*specimen.Count or 0}
  if specimen then row.Specimen={SpeciesId=specimen.SpeciesId,SizeClass=specimen.SizeClass,Count=specimen.Count,SchoolSizes=specimen.SchoolSizes,Quality=specimen.Quality,Featured=p.Aquarium.FeaturedSpecimenId==specimen.Id,TreatActive=(p.Aquarium.TreatUntil[specimen.Id]or 0)>now,TreatEndsAt=p.Aquarium.TreatUntil[specimen.Id]}end
  public.Tanks[id]=row
 end
 return public
end
local originalView=R.View;local originalCapture=R.CaptureView;local originalResearch=R.ResearchView;local originalEvidence=R.ResearchEvidence
local fullBuilds,capBuilds,researchBuilds,evidenceBuilds=0,0,0,0
R.View=function(...)fullBuilds+=1;return originalView(...)end
R.CaptureView=function(...)capBuilds+=1;return originalCapture(...)end
R.ResearchView=function(...)researchBuilds+=1;return originalResearch(...)end
R.ResearchEvidence=function(...)evidenceBuilds+=1;return originalEvidence(...)end
local function researchParity(view,full)
 for _,key in ipairs({'OwnerUserId','Revision','ActiveFrame','Tier','Surveys'})do check(equal(view[key],full[key]),'exact research '..key)end
 check(view.Tutorial.Id==full.Tutorial.Id and view.Tutorial.Skipped==full.Tutorial.Skipped,'exact tutorial state')
 check(view.Quests.DailyKey==full.Quests.DailyKey,'exact current UTC quest day')
 for _,kind in ipairs({'Daily','Achievements'})do
  local wanted=0
  for _,row in ipairs(full.Quests[kind])do
   if (kind=='Daily'and (row.Id=='Sonar5'or row.Id=='FieldJournal'))or(row.Id=='FirstContact'and kind=='Achievements')then
    wanted+=1;local found=nil;for _,r in ipairs(view.Quests[kind])do if r.Id==row.Id then found=r;break end end
    check(found~=nil,'actual relevant quest present');for _,k in ipairs({'Id','Goal','Progress','Claimed','ZoneId','PeriodKey'})do check(equal(found[k],row[k]),'exact quest '..k)end
   end
  end
  check(#view.Quests[kind]==wanted,'no unrelated private quests projected')
 end
 check(view.Specimens==nil and view.Coins==nil and view.Gear==nil and view.Aquarium==nil,'research projection no private inventory')
end
for _,count in ipairs({1,250,1000})do
 local now=math.floor(1800000000/86400)*86400+86380;local db={Rows={},Writes=0};local serial=0
 function db:GetAsync(k)return P.Copy(self.Rows[k])end
 function db:UpdateAsync(k,fn)local v=fn(P.Copy(self.Rows[k]));if v then self.Rows[k]=P.Copy(v);self.Writes+=1;return P.Copy(v)end end
 local clock=function()return math.floor(now)end
 local store=S.new({StoreName=S.StoreName,Backend=db,Clock=clock,Token=function()serial+=1;return 'profile-audit-'..count..'-'..serial end,LegacyReader=function()return true,{Version=1,Status='Complete'}end})
 local a=A.new({Store=store,Clock=clock,AuthorizeOwner=function()return true end,IsDocked=function()return true end,CanCapture=function()return true end})
 local ownerCalls=0;local oldGet=a.GetOwnerState;a.GetOwnerState=function(self,id)ownerCalls+=1;return oldGet(self,id)end
 local admissions={};local plotIndex={};local uids={}
 for j=1,6 do
  local uid=10000+count*10+j;uids[j]=uid;local p=P.New(uid,clock(),{Version=1,Status='Complete'})
  p.FishIndex.PEBBLEFIN={Count=count,FirstAt=clock(),BestSize='Standard'};p.FirstExhibits.PEBBLEFIN=true
  for i=1,count do
   local id='Specimen_'..uid..'_'..i;p.Specimens[id]={Id=id,SpeciesId='PEBBLEFIN',SizeClass='Standard',Count=1,Quality='Secure',CapturedAt=clock(),Location=if i==1 then 'Exhibited'else 'Stored',TankId=if i==1 then 'TankStarterA'else nil,MassGrams=C.SpecimenMassGrams('PEBBLEFIN','Standard',1,nil)}
  end
  local first='Specimen_'..uid..'_1';p.Aquarium.Tanks.TankStarterA.SpecimenId=first;p.Aquarium.FeaturedSpecimenId=first;p.Aquarium.TreatUntil[first]=now+15;p.NextSpecimen=count+1;p.SpecimenHighWater=count
  check(P.Validate(p,uid));db.Rows['User_'..uid]={Data=p};local ok,ad=a:Admit(uid);check(ok,tostring(ad));admissions[uid]=ad;plotIndex[uid]=j
 end
 local proofCalls,published=0,0
 local vehicle=Vehicle.new({Now=function()return now end,WorldSessionId='audit-scale-'..count,
  CurrentAdmission=function(uid,g,plot)local ad=a:GetAdmission(uid);return ad~=nil and ad.Generation==g and ad.PlotId==plot and store:HasActiveLease(uid)end,
  OwnsFrame=function(uid,g,id)return a:GetFrameProof(uid,g,id)end,
  AutoStabilisePreference=function(uid,g)return a:GetAutoStabilisePreference(uid,g)end,
  DockPose=function(uid)return CFrame.new(plotIndex[uid]*30,-10,0)end,RegionAt=function()return {Id='Fresh',WaterType='Freshwater'}end,
  CreateVehicle=function(_,_,pose)return {Root={Pose=pose}}end,MoveVehicle=function(h,p)h.Root.Pose=p;return true end,DestroyVehicle=function()end,
  FilterMotion=function(_,_,_,candidate)return candidate end,OnBoard=function()return true end,OnExit=function()return true end,
  CanBoard=function(uid,plot,_,id)proofCalls+=1;local p=a:GetBoardingProof(uid);return p~=nil and p.OwnerUserId==uid and p.PlotId==plot and p.ActiveFrame==id end,
  PublishState=function(uid,state)check(uid==state.OwnerUserId);published+=1 end})
 local baseline=fullBuilds;local baseCalls=ownerCalls
 for _,uid in ipairs(uids)do local ok,why=vehicle:Admit(uid,admissions[uid],'GUPPY-01');check(ok,why)end
 local start=os.clock()
 for i=1,10 do
  now+=.1;vehicle:Step(.1)
  for _,uid in ipairs(uids)do local s=vehicle:GetState(uid);check(s and s.CanBoard,'real active exact boarding proof')end
  local states=vehicle:GetAllStates();check(#states==6,'six admitted docked vehicle snapshots')
 end
 local ms=(os.clock()-start)*1000
 check(ownerCalls==baseCalls and fullBuilds==baseline,'zero owner inventory builds from routine vehicle snapshots at '..count)
 check(proofCalls>=120,'actual repeated boarding proof calls')
 local beforeCap=capBuilds;for _=1,20 do for _,uid in ipairs(uids)do local v=a:GetCaptureState(uid);check(v and v.Specimens==nil and v.OwnerUserId==uid,'small detached capture view')end end
 check(capBuilds-beforeCap==6,'one bounded capture projection per immutable profile data, not every snapshot')
 local eBefore,rBefore=evidenceBuilds,researchBuilds
 for _=1,20 do for _,uid in ipairs(uids)do local v=a:GetResearchState(uid);check(v and v.OwnerUserId==uid and v.Generation==admissions[uid].Generation and v.Specimens==nil,'actual routine research projection')end end
 check(evidenceBuilds-eBefore==6 and researchBuilds-rBefore==6,'one actual evidence scan/data, exact same-second research cache')
 check(fullBuilds==baseline and ownerCalls==baseCalls,'research heartbeat also never builds full private view')
 local first=a:GetCaptureState(uids[1]);first.Gear.Loadouts['GUPPY-01'].Slot1='injected';check(a:GetCaptureState(uids[1]).Gear.Loadouts['GUPPY-01'].Slot1~='injected','callers cannot mutate cached gear proof')
 local publicBytes,ownerBytes=0,0
 for _,uid in ipairs(uids)do
  local ad=admissions[uid];local full=a:GetOwnerState(uid);local detached=store:Get(uid);local actual=a:GetPublicPlot(ad.PlotId)
  check(equal(actual,priorPublic(full,ad,clock())),'exact old public projection parity '..count)
  researchParity(a:GetResearchState(uid),full)
  ownerBytes+=#serde.encode('json',full);publicBytes+=#serde.encode('json',actual)
  local target='Specimen_'..uid..'_1';local proof=a:GetInteractionProof(uid,ad.Generation,target);check(proof and proof.Specimens[target].TankId=='TankStarterA');check(a:GetInteractionProof(uid,ad.Generation+1,target)==nil,'stale interaction rejected')
  actual.Tanks.TankStarterA.Specimen.SpeciesId='INJECTED';check(a:GetPublicPlot(ad.PlotId).Tanks.TankStarterA.Specimen.SpeciesId=='PEBBLEFIN'and equal(detached,store:Get(uid)),'no public view mutation or state leak')
 end
 baseline=fullBuilds;baseCalls=ownerCalls;local pstart=os.clock();for _=1,10 do check(#a:GetPublicPlotList()==6,'six bounded public rows')end
 check(fullBuilds==baseline and ownerCalls==baseCalls,'public list never builds private inventories');local pms=(os.clock()-pstart)*1000
 -- Time-dependent forecast still exactly equal after real treat expiration.
 now+=20;local uid=uids[1];local ad=admissions[uid];local after=a:GetPublicPlot(ad.PlotId);local timedFull=a:GetOwnerState(uid);check(equal(after,priorPublic(timedFull,ad,clock())),'time-dependent public accrual/treat parity')
 local stillResearch=a:GetResearchState(uid);researchParity(stillResearch,timedFull);check(stillResearch.Quests.DailyKey==P.Day(clock()),'actual UTC rollover not cached to yesterday');check(evidenceBuilds==eBefore+6,'clock rollover no repeat full collection scan')
 -- Private preference commits exactly one result snapshot, public content
 -- does not become dirty merely because the durable revision advanced.
 local prev=a:GetPublicPlot(ad.PlotId);local prevRevision=prev.Revision
 beforeCap=capBuilds;local cmd={Generation=ad.Generation,Sequence=store:Get(uid).NextSequence,RequestId='private-pref-'..count,Action='UpdatePreferences',Payload={Key='MusicVolume',Value=.32}}
 local ack=a:ApplyOwner(uid,cmd);check(ack.Ok and ack.State.Preferences.MusicVolume==.32,'one actual durable preference receipt')
 local updated=a:GetPublicPlot(ad.PlotId);check(updated.Revision>prevRevision and A.SamePublicPlot(prev,updated),'private-only revision no semantic plot repaint')
 local changed=a:GetCaptureState(uid);check(changed.Revision==updated.Revision and capBuilds>beforeCap,'new confirmed data invalidates cached projection')
 local beforeReplay=db.Writes;local again=a:ApplyOwner(uid,cmd);check(again.Ok and again.Replayed and db.Writes==beforeReplay,'same actual receipt no double durable write')
 local exhibit=a:GetInteractionProof(uid,ad.Generation,'Specimen_'..uid..'_1');check(exhibit~=nil)
 local c2={Generation=ad.Generation,Sequence=store:Get(uid).NextSequence,RequestId='store-exhibit-'..count,Action='Store',Payload={SpecimenId='Specimen_'..uid..'_1'}}
 local moved=a:ApplyOwner(uid,c2);check(moved.Ok and not A.SamePublicPlot(updated,a:GetPublicPlot(ad.PlotId)),'actual display change dirties public plot')
 check(a:GetInteractionProof(uid,ad.Generation,'Specimen_'..uid..'_1')==nil,'stored specimen cannot masquerade as displayed')
 now+=121;for _,id in ipairs(uids)do local g=admissions[id].Generation;check(a:GetBoardingProof(id)==nil and a:GetCaptureState(id)==nil and a:GetResearchState(id)==nil,'expired lease denies cheap reads');check(not a:GetFrameProof(id,g,'GUPPY-01')and a:GetAutoStabilisePreference(id,g)==nil,'lease gating preserved')end
 print(('SIZE=%d each ×6: %d actual CanBoard calls, zero full owner builds; 60 public rows %.2fms; vehicle snapshots %.2fms; owner JSON six=%dB public six=%dB (local serialization only)'):format(count,proofCalls,pms,ms,ownerBytes,publicBytes))
end
R.View=originalView;R.CaptureView=originalCapture;R.ResearchView=originalResearch;R.ResearchEvidence=originalEvidence
print('P1/P2 actual six-owner lease/projection/cache/public dirty-state regressions: '..n..' checks')
