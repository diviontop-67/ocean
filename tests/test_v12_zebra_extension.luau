-- Actual compatibility-disabled -> enabled fixture -> compatibility-disabled
-- durable lifecycle. Only local in-memory backend and native geometry adapter;
-- no live data or asset IDs. The production source flag remains false.
local rb=require("@lune/roblox");Vector3,CFrame=rb.Vector3,rb.CFrame
local V,CF=Vector3,CFrame
local Fish=require("../src/subcapture/CreatureCatalog")
local World=require("../src/overhaul_world/WorldConfig")
local Encounter=require("../src/subcapture/CreatureEncounterService")
local Capture=require("../src/subcapture/SubCaptureService")
local CR=require("../src/subcapture/CaptureRules")
local Skill=require("../src/subcapture/CaptureSkillRules")
local Vehicle=require("../src/submarine/SubmarineSessionService")
local A=require("../src/aquarium/AquariumService")
local P=require("../src/aquarium/AquariumProfile")
local C=require("../src/aquarium/AquariumCatalog")
local R=require("../src/aquarium/AquariumRules")
local Q=require("../src/aquarium/RetentionQuestRules")
local Store=require("../src/aquarium/ProfileStore")
local Gallery=require("../src/overhaul_ui/OverhaulUICollectionViews")
local Lure=require("../src/subcapture/CreatureLureRules")
local fs=require("@lune/fs");local serde=require("@lune/serde");local proc=require("@lune/process")
local n=0;local function ck(b,m)n+=1;assert(b,m or tostring(n))end
local function eq(a,b,m)ck(a==b,(m or "").." got "..tostring(a).." expected "..tostring(b))end
local function count(t)local x=0;for _ in pairs(t)do x+=1 end;return x end
local function same(a,b)
 if type(a)~=type(b)then return false end
 if type(a)~="table"then return a==b end
 for k,v in pairs(a)do if not same(v,b[k])then return false end end
 for k in pairs(b)do if a[k]==nil then return false end end;return true
end
local function vec(x)return if typeof(x)=="Vector3"then x else V.new(x.X,x.Y,x.Z)end
local now=1800000000;local uid1,uid2=709,710;local worldId="zebra-local-fixture"
local damage=0;local block=false
local function clear(a,b)return not block or(a-b).Magnitude<.01 end
local function ecology()
 local e=Encounter.new({Now=function()return now end,WorldId=worldId,ClearPath=clear,Damage=function(_,_,amount)damage+=amount;return true end,
  ValidPosition=function(p,r,z)local region=World.RegionAt(p);return region and region.WaterType==z.WaterType and World.IsSpawnSiteSafe({ZoneId=z.Id,Position=p,SafeRadius=r},r)==true end,
  ValidCreatureSweep=function(a,b,r,h,z)return World.WaterSegment(a,b,r,h,World.RegionAt(a).Id,z.Id)==true end})
 e:ConfigureWorld(World);return e
end
eq(Fish.ZebraEnabled,false,"checked-in release gate must remain OFF")
eq(#Fish.Order,6);eq(#Fish.TemplateKeys(),21);eq(#World.SpawnSites,32);eq(#World.GetEncounterSpawnSites(false),32)
local zebra=assert(Fish.Get("ZEBRAANGELFISH"));eq(zebra.WaterType,"Freshwater");eq(zebra.Rarity,"Uncommon");eq(zebra.Model,"Fish_ZebraAngelfish_A");eq(zebra.Damage,0);ck(zebra.Passive)
ck(not Fish.InZone("ZEBRAANGELFISH","Rootmaze","Freshwater"));eq(C.SpecimenMassGrams("ZEBRAANGELFISH","Standard",1,nil),2400)
local old=P.New(uid1,now,{Version=1,Status="Complete"});ck(P.Validate(old,uid1))
local oldUnchanged=P.Copy(old)
local allowed,why=R.CanSecureSpecimen(old,"ZEBRAANGELFISH","Standard","GUPPY-01",1,nil,nil);ck(not allowed);eq(why,"SpeciesNotEnabled")
ck(same(old,oldUnchanged),"default-off request can't mutate old profile")
local hidden=Gallery.indexRows(R.View(old,now),C);eq(hidden.Total,6);eq(#hidden.Rows,7)
local off=ecology();eq(count(off.SpawnSlots),32)
ck(not off:Spawn({SpeciesId="ZEBRAANGELFISH",ZoneId="Rootmaze",Position=vec(World.ZebraSpawnSites[1].Position),SizeClass="Standard"}))
local oldSlots={}
for name,row in pairs(off.SpawnSlots)do oldSlots[name]=P.Copy(row.Spec);ck(row.Spec.SpeciesId~="ZEBRAANGELFISH")end
ck(not Lure.Profile("ZEBRAANGELFISH"));ck(not R.BaitUnlocks(old).Recipes.ZEBRAANGELFISH)
-- This isolated fixture explicitly exercises the future enabled build. No
-- runtime remote or actual configuration ever sets this flag in production.
Fish.ZebraEnabled=true
eq(#Fish.Order,6);eq(#Fish.TemplateKeys(),24);eq(#World.SpawnSites,32);eq(#World.GetEncounterSpawnSites(true),34)
local en=ecology();eq(count(en.SpawnSlots),34)
for name,spec in pairs(oldSlots)do ck(same(en.SpawnSlots[name].Spec,spec),"old slot ID, seed, school and position unchanged")end
for _,site in ipairs(World.ZebraSpawnSites)do
 local pos=vec(site.Position);ck(World.IsSpawnSiteSafe(site,10));eq(World.ZoneAt(pos).Id,"Rootmaze");eq(World.RegionAt(pos).WaterType,"Freshwater")
 local row=en.SpawnSlots[site.Id];local e=assert(en:Get(row.EntityId));eq(e.SpeciesId,"ZEBRAANGELFISH");eq(e.SchoolId,nil)
 ck((e.Position-pos).Magnitude<.01);local r,h=en:_bodyExtent(zebra,e.SizeClass)
 ck(r<=3.29 and h<=3.29);ck(World.WaterSegment(e.Position,e.Position,r,h,World.RegionAt(pos).Id,"Rootmaze"))
end
ck(not Fish.InZone("ZEBRAANGELFISH","SunlitShelf","Freshwater"));ck(not Fish.InZone("ZEBRAANGELFISH","SaltglassReach","Saltwater"))
local enabledIndex=Gallery.indexRows(R.View(old,now),C);eq(enabledIndex.Total,7);eq(#enabledIndex.Rows,8);ck(not enabledIndex.Rows[7].Discovered and enabledIndex.Rows[7].Name==nil)
eq(Skill.Profile("ZEBRAANGELFISH").Duration,12.5);eq(CR.WindowSeconds(zebra,"GUPPY-01"),12)
local noSchool,schoolWhy=R.CanSecureSpecimen(old,"ZEBRAANGELFISH","Standard","GUPPY-01",2,nil,nil);ck(not noSchool);eq(schoolWhy,"InvalidSchoolCount")
-- Actual private accepted passive bright-light flee is genuine, no damage.
local flee=ecology();local f=assert(flee:Get(flee.SpawnSlots.ZebraRootWest01.EntityId))
local rp=f.Position+V.new(1,0,0)
local fauxActor={OwnerUserId=999,VehicleId="fixture",ExpeditionId="fixture-trip",WorldSessionId=worldId,Generation=1,Phase="Flight",Pose=CF.new(rp),Position=rp,Velocity=V.zero,WaterType="Freshwater",SearchLightBright=true}
local seenTell,seenEscape=false,false
for _=1,65 do now+=.1;flee:SetActors({fauxActor});flee:Step()
 if f.State=="TELL"then seenTell=true;eq(f.Telegraph.Kind,"Escape")end
 if f.State=="ESCAPE"then seenEscape=true end
 local r,h=flee:_bodyExtent(zebra,f.SizeClass);ck(World.WaterSegment(f.Position,f.Position,r,h,World.RegionAt(f.Position).Id,"Rootmaze"),"all actual moving body remains wet and in rootmaze")
end
ck(seenTell and seenEscape and damage==0,"actual passive behavior, no hostile attack")
-- Real paired admitted carriers, explicit contact to actual authored spawn.
local target=assert(en:Get(en.SpawnSlots.ZebraRootEast01.EntityId))
local stage=CF.new(target.Position-CR.DefaultAim("GUPPY-01"))
ck(World.CanOccupy("GUPPY-01",stage.Position))
local db={Rows={},Writes=0,FailAfter=false}
function db:GetAsync(k)return P.Copy(self.Rows[k])end
function db:UpdateAsync(k,fn)
 local prior=P.Copy(self.Rows[k]);fn(P.Copy(prior));local r=fn(prior)
 if r then self.Rows[k]=P.Copy(r);self.Writes+=1 end
 if self.FailAfter and r then self.FailAfter=false;error("fixture lost after-write ack")end
 return P.Copy(r)
end
local token=0
local function newStore()
 return Store.new({StoreName=Store.StoreName,Backend=db,Clock=function()return math.floor(now)end,Token=function()token+=1;return "zebra-lease-"..token end,LegacyReader=function()return true,{Version=1,Status="Complete"}end})
end
local store=newStore();local vehicle,capture,aq
local online={[uid1]=true,[uid2]=true};local actionSeq={};local requestSeq={};local dockPending={};local receipts={}
local function actor(u)return assert(vehicle:GetState(u))end
local function owner(u)return assert(aq:GetOwnerState(u))end
local function settle(u)
 local q=dockPending[u]
 if q and not capture:HasPendingCapture(u,q.ExpeditionId)then
  local ok=aq:Unload(u,q.PlotGeneration,q.ReceiptId,q.ExpeditionId)
  if ok then ck(vehicle:CompleteDockTransaction(u,q.Generation,q.ReceiptId,true));dockPending[u]=nil end
 end
end
aq=A.new({Store=store,Clock=function()return math.floor(now)end,
 AuthorizeOwner=function(u)return online[u]==true and actor(u).Phase=="Docked"end,
 IsDocked=function(u,g)local a=actor(u);return vehicle:GetPlotGeneration(u,a.Generation)==g and vehicle:IsDocked(u,a.Generation)end,
 CanCapture=function(u,g,frame,exp)local a=actor(u);return vehicle:GetPlotGeneration(u,a.Generation)==g and a.FrameId==frame and a.ExpeditionId==exp and vehicle:CanCapture(u,a.Generation)end,
 VerifyExpedition=function(u,g,exp)local a=actor(u);return vehicle:GetPlotGeneration(u,a.Generation)==g and a.ExpeditionId==exp end,
 CanSettleRetrievedReceipt=function(...)return capture:CanSettleRetrievedReceipt(...)end})
vehicle=Vehicle.new({Now=function()return now end,WorldSessionId=worldId,CurrentAdmission=function(u,g,plot)local ad=aq:GetAdmission(u);return online[u] and ad and ad.Generation==g and ad.PlotId==plot end,
 OwnsFrame=function(u,g,frame)local p=owner(u);return p.Generation==g and p.OwnedFrames[frame]~=nil end,FrameTuning=function(...)return aq:GetFrameTuning(...)end,
 DockPose=function()return stage end,RegionAt=function(p)return World.RegionAt(p)end,CreateVehicle=function(u,frame,pose,id)return {Root={Pose=pose,Id=id,Uid=u}}end,
 MoveVehicle=function(h,p)h.Root.Pose=p;return true end,DestroyVehicle=function(h)h.Destroyed=true end,
 FilterMotion=function(_,frame,oldMotion,newMotion)return World.CanTraverse(frame,oldMotion.Pose.Position,newMotion.Pose.Position)and newMotion or oldMotion end,CanBoard=function()return true end,OnBoard=function()return true end,OnExit=function()end,
 OnDocked=function(u,g,pg,receipt,reason,exp)dockPending[u]={Generation=g,PlotGeneration=pg,ReceiptId=receipt,ExpeditionId=exp};settle(u);return true end})
local proofs={}
capture=Capture.new({Now=function()return now end,Vehicle=vehicle,Aquarium=aq,Encounter=en,ClearPath=clear,Spawn=function(fn)fn()end,
 OnSonar=function(u,p)proofs[u]=P.Copy(p);return true end,
 OnSecured=function(u,p,d)table.insert(receipts,{Uid=u,Public=P.Copy(p),Durable=P.Copy(d)})end})
local function admit(u)
 local ok,a=aq:Admit(u);ck(ok);ck(vehicle:Admit(u,a,owner(u).ActiveFrame));actionSeq[u]=0;requestSeq[u]=0
end
local function act(u,action,value)
 actionSeq[u]+=1;return vehicle:HandleAction(u,{Generation=actor(u).Generation,RequestId=actionSeq[u],Action=action,Value=value})
end
for _,u in ipairs({uid1,uid2})do admit(u);ck(act(u,"Board"));ck(act(u,"SearchLight",false));eq(actor(u).Phase,"Flight")end
local function advance(dt)now+=dt;vehicle:Step(dt);en:SetActors(vehicle:GetAllStates());capture:Step({uid1,uid2});settle(uid1);settle(uid2)end
local function step(seconds)for _=1,math.ceil(seconds*60)do advance(1/60)end end
local function req(u,action,extra)
 requestSeq[u]+=1;local v=capture:Snapshot(u);local p={Action=action,SessionId=v.SessionId,Sequence=requestSeq[u]}
 for k,x in pairs(extra or{})do p[k]=x end
 return capture:Handle(u,p)
end
advance(0)
local pre1=store:Get(uid1);local pre2=store:Get(uid2);local writes=db.Writes
ck(req(uid1,"Sonar"));local scan=capture:Snapshot(uid1);ck(type(scan.Sonar)=="table"and #scan.Sonar>0)
for _,r in ipairs(scan.Sonar)do ck(r.Id==nil and r.SpeciesId==nil and r.Position==nil and r.TargetId==nil,"no exact hidden target leak")end
ck(proofs[uid1]~=nil);eq(db.Writes,writes)
ck(not req(uid1,"DeployLure",{SpeciesId="ZEBRAANGELFISH"}));eq(capture:Snapshot(uid1).LureRecipes.ZEBRAANGELFISH,nil)
-- Both actual owners choose the real fish; exclusive claims and skill.
for _,u in ipairs({uid1,uid2})do ck(req(u,"Enter",{TargetId=target.Id}));ck(req(u,"Grab"))end
step(CR.Device("GUPPY-01").Deploy+.12)
local winner=assert(target.ClaimOwner);local loser=if winner==uid1 then uid2 else uid1
eq(target.ClaimStage,"Stabilizing");eq(capture:Snapshot(winner).Phase,"CHALLENGE");ck(capture:Snapshot(loser).Phase~="CHALLENGE")
eq(db.Writes,writes);ck(same(store:Get(uid1),pre1)and same(store:Get(uid2),pre2))
local initial=assert(capture:Snapshot(winner).Challenge);eq(initial.EndsAt-initial.StartedAt,12.5)
ck(not req(loser,"ChallengeHold",{ChallengeId=initial.Id,Held=true}));ck(not req(winner,"ChallengeHold",{ChallengeId=initial.Id,Held=true,Progress01=1}))
local held=false;local history={};local nextInput,nextSample=now,now
for _=1,math.ceil((initial.EndsAt-now+.4)*60)do
 local v=capture:Snapshot(winner)
 if v.Phase~="CHALLENGE"then eq(v.Phase,"RETRIEVING");break end
 local c=assert(v.Challenge);eq(c.Id,initial.Id)
 if now+.00001>=nextSample then table.insert(history,{At=now,Target=c.Target01,Center=c.BandCenter01});nextSample+=.1 end
 if now+.00001>=nextInput then
  local sample=history[1];local prior=nil
  for i=1,#history do if history[i].At<=now-.12+.00001 then prior=sample;sample=history[i]else break end end
  local movement=prior and(sample.Target-prior.Target)/math.max(.10,sample.At-prior.At)or 0
  local predict=math.clamp(sample.Target+movement*.21,.07,.93)
  if predict-sample.Center>.018 then held=true elseif predict-sample.Center<-.018 then held=false end
  local accepted,reason=req(winner,"ChallengeHold",{ChallengeId=c.Id,Held=held});if not accepted then ck(capture:Snapshot(winner).Phase=="RETRIEVING",tostring(reason))end
  nextInput+=.15
 end
 advance(1/60)
end
eq(capture:Snapshot(winner).Phase,"RETRIEVING");eq(target.ClaimStage,"Retrieving");eq(db.Writes,writes);eq(#receipts,0)
local endAt=target.ClaimEndsAt;local exp=actor(winner).ExpeditionId
db.FailAfter=true;step(math.max(.03,endAt-now+.1))
ck(capture:HasPendingCapture(winner,exp));eq(#receipts,0)
ck(vehicle:EmergencyRecall(winner,actor(winner).Generation,"ZebraFixtureReturn"));ck(dockPending[winner]~=nil,"normal dock waits for pending accepted retrieval")
step(2.4);eq(#receipts,1);eq(receipts[1].Uid,winner);eq(receipts[1].Durable.SpeciesId,"ZEBRAANGELFISH")
eq(receipts[1].Durable.Location,"Pod");eq(receipts[1].Durable.Count,1);eq(receipts[1].Durable.ExpeditionId,exp)
local specimenId=receipts[1].Durable.SpecimenId
local stored=store:Get(winner);eq(stored.Specimens[specimenId].Location,"Stored");eq(stored.FishIndex.ZEBRAANGELFISH.Count,1)
eq(stored.Quests.Achievements.Counters.BankedSpecies_ZEBRAANGELFISH,1);eq(stored.Quests.Achievements.Counters.BankedFish,1);eq(stored.ResearchStars,1)
ck(P.Validate(stored,winner));ck(not store:Get(loser).FishIndex.ZEBRAANGELFISH);ck(not R.BaitUnlocks(stored).Recipes.ZEBRAANGELFISH)
eq(Q.Distinct(stored.Quests.Achievements.Counters,"BankedSpecies_"),1)
local sameReceipt,reason=aq:SecureSpecimen(winner,owner(winner).Generation,receipts[1].Durable.ReceiptId,"ZEBRAANGELFISH",target.SizeClass,"GUPPY-01",1,receipts[1].Durable.Quality,nil,exp);ck(not sameReceipt);eq(reason,"ExpeditionFinalized")
-- Existing boss prerequisite deliberately remains original six, even with
-- new actual discovery. A fifth extension never substitutes a core fish.
local boss=P.New(999,math.floor(now));boss.Tier=4;boss.ActiveFrame="KRAKEN-04";boss.OwnedFrames["KRAKEN-04"]={Modules={HullReinforcement=1,PressureSeal=1}};boss.Milestones.DeepGrottoSurvey=true
for _,id in ipairs({"PEBBLEFIN","DARTFIN","BRISTLEBACK","ANCHORJAW","ZEBRAANGELFISH"})do boss.FishIndex[id]={FirstAt=math.floor(now),BestSize="Standard",Count=1}end
local okBoss,missing=R.CanStartMiremaw(boss);ck(not okBoss);eq(missing[1].Kind,"FishIndex");eq(missing[1].Current,4)
boss.FishIndex.NEEDLEFIN={FirstAt=math.floor(now),BestSize="Standard",Count=1};ck(R.CanStartMiremaw(boss))
-- Compatibility-off build reads/retains and displays genuinely earned fish.
Fish.ZebraEnabled=false;ck(not Fish.IsEncounterEnabled("ZEBRAANGELFISH"));eq(#Fish.TemplateKeys(),21)
local reconciled=assert(P.Reconcile(stored,winner,math.floor(now)));ck(same(stored,reconciled),"same schema source-compatible no field loss")
local gal=Gallery.indexRows(R.View(reconciled,now),C);eq(gal.Total,7);eq(gal.Rows[7].Name,"Zebra Angelfish");eq(gal.Rows[7].Lifetime,1)
local legacy=Gallery.indexRows(R.View(old,now),C);eq(legacy.Total,6)
local oldSlot=store.Entries[winner];local stale=newStore();stale.Entries[winner]=P.Copy(oldSlot)
local g=owner(winner).Generation;ck(aq:Release(winner,g));online[winner]=false
local renewed=newStore();local acquired,data=renewed:Acquire(winner);ck(acquired);eq(data.Specimens[specimenId].Location,"Stored");eq(data.FishIndex.ZEBRAANGELFISH.Count,1)
local beforeStale=db.Writes;local staleOK=stale:Transact(winner,"server:stale-zebra","stale",function(p)p.Coins=0;return true,{}end)
ck(not staleOK and db.Writes==beforeStale,"old lease cannot overwrite newer compatible Zebra profile")
ck(renewed:Release(winner))
-- Existing pre-extension catalog rejects unknown profile at acquire without
-- overwriting it. Actual prior source is independently checked by the optional
-- git-pinned verification tool using the fixture envelope below.
local priorEnvelope=P.Copy(db.Rows["User_"..winner]);local speciesMap:any=C.Species;local known=speciesMap.ZEBRAANGELFISH;speciesMap.ZEBRAANGELFISH=nil
local oldReader=newStore();local oldWrites=db.Writes;local oldOK,oldReason=oldReader:Acquire(winner)
ck(not oldOK and (oldReason=="InvalidSpecimen"or oldReason=="InvalidFishIndex"));eq(db.Writes,oldWrites);ck(same(db.Rows["User_"..winner],priorEnvelope),"unrecognized extension cannot be deleted or starter-reset")
speciesMap.ZEBRAANGELFISH=known
local finalReader=newStore();ck(finalReader:Acquire(winner));ck(finalReader:Release(winner))
if proc.args[1]then fs.writeFile(proc.args[1],serde.encode("json",{Uid=winner,Now=math.floor(now),Envelope=db.Rows["User_"..winner]}))end
eq(Fish.ZebraEnabled,false,"fixture restores checked-in disabled release state")
print("V12 optional Zebra actual encounter/capture/lease compatibility: "..n.." assertions; "..db.Writes.." durable fixture writes; one genuine secured+banked receipt")
