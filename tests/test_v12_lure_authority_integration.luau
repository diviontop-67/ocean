--!nonstrict
-- Independent cross-domain server acceptance, using real six-owner vehicle,
-- encounter, capture and leased aquarium services with in-memory backend and
-- deterministic assembly/clearance adapters. No native/live data claims.
local rb=require('@lune/roblox');Vector3,CFrame=rb.Vector3,rb.CFrame
local V,CF=Vector3,CFrame
local World=require('../src/overhaul_world/WorldConfig')
local Vehicle=require('../src/submarine/SubmarineSessionService')
local Encounter=require('../src/subcapture/CreatureEncounterService')
local Capture=require('../src/subcapture/SubCaptureService')
local Lure=require('../src/subcapture/CreatureLureRules')
local P=require('../src/aquarium/AquariumProfile')
local S=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local Fish=require('../src/subcapture/CreatureCatalog')
local checks=0;local function ck(x,m)checks+=1;assert(x,m or ('check '..checks))end
local function eq(a,b,m)ck(a==b,(m or '')..' expected '..tostring(b)..' got '..tostring(a))end
local function same(a,b)if type(a)~=type(b)then return false end;if type(a)~='table'then return a==b end;for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local function count(t)local n=0;for _ in pairs(t)do n+=1 end;return n end
local function vec(p)return if typeof(p)=='Vector3'then p else V.new(p.X,p.Y,p.Z)end
local now=1700020000;local start=now;local worldId='eco-actual';local token=0;local db={Rows={},Writes=0,Calls=0}
function db:GetAsync(k)return P.Copy(self.Rows[k])end
function db:UpdateAsync(k,fn)self.Calls+=1;local v=fn(P.Copy(self.Rows[k]));if v then self.Rows[k]=P.Copy(v);self.Writes+=1;return P.Copy(v)end end
local ids={901,902,903,904,905,906};local online={};local vehicle,capture,aq
local function seed(uid,tier,frame,banks,modules)
 local p=P.New(uid,now,{Version=1,Status='Complete'});p.Tier=tier;p.ResearchStars=if tier==4 then 16 elseif tier==2 then 5 else 0;p.ActiveFrame=frame
 if frame~='GUPPY-01'then p.OwnedFrames[frame]={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules=P.Copy(modules or {}),OwnedModules=P.Copy(modules or {})};assert(require('../src/aquarium/GearCatalog').GrantFrame(p,frame))end
 for _,sp in ipairs(banks)do p.FishIndex[sp]={FirstAt=now,BestSize='Standard',Count=1};p.Quests.Achievements.Counters['BankedSpecies_'..sp]=1 end
 if tier==4 then p.Milestones.DeepGrottoSurvey=true;for _,sp in ipairs(Fish.Order)do p.FishIndex[sp]={FirstAt=now,BestSize='Standard',Count=1}end end
 ck(P.Validate(p,uid));db.Rows['User_'..uid]={Data=p}
end
seed(902,1,'GUPPY-01',{'DARTFIN'})
seed(905,2,'MANTA-02',{'NEEDLEFIN','GLOWGILL'})
seed(906,4,'KRAKEN-04',{'ANCHORJAW'},{HullReinforcement=1,PressureSeal=1})
local stage=vec(World.Zones[1].ReferencePosition);local salt=vec(World.Zones[4].ReferencePosition);local deep=vec(World.MiremawAnchor)+V.new(-20,4,0)
ck(World.ZoneAt(stage).Id=='SunlitShelf' and World.ZoneAt(salt).Id=='SaltglassReach' and World.ZoneAt(deep).Id=='DeepGrotto')
local function dock(uid)return CF.new(if uid==905 then salt elseif uid==906 then deep else stage+V.new((uid-901)*2,0,0))end
local store=S.new({StoreName=S.StoreName,Backend=db,Clock=function()return math.floor(now)end,Token=function()token+=1;return 'eco-lease-'..token end,LegacyReader=function()return true,{Version=1,Status='Complete'}end})
local function admitted(uid,g,plot)local s=aq:GetAdmission(uid);return online[uid]==true and s and s.Generation==g and s.PlotId==plot end
aq=A.new({Store=store,Clock=function()return math.floor(now)end,AuthorizeOwner=function(uid)local s=vehicle:GetState(uid);return s and s.Phase=='Docked'end,
 IsDocked=function(uid,g)local s=vehicle:GetState(uid);return s and vehicle:GetPlotGeneration(uid,s.Generation)==g and vehicle:IsDocked(uid,s.Generation)end,
 CanCapture=function(uid,g,frame,exp)local s=vehicle:GetState(uid);return s and s.FrameId==frame and s.ExpeditionId==exp and vehicle:GetPlotGeneration(uid,s.Generation)==g and vehicle:CanCapture(uid,s.Generation)end})
vehicle=Vehicle.new({Now=function()return now end,WorldSessionId=worldId,CurrentAdmission=admitted,
 OwnsFrame=function(uid,g,frame)local p=aq:GetOwnerState(uid);return p and p.Generation==g and p.OwnedFrames[frame]~=nil end,
 FrameTuning=function(...)return aq:GetFrameTuning(...)end,DockPose=dock,RegionAt=function(p)return World.RegionAt(p)end,
 CreateVehicle=function(uid,frame,pose,id)return {Root={Pose=pose,Uid=uid,Id=id}}end,MoveVehicle=function(h,p)h.Root.Pose=p;return true end,DestroyVehicle=function(h)h.Dead=true end,
 FilterMotion=function(_,frame,old,new)return World.CanTraverse(frame,old.Pose.Position,new.Pose.Position)and new or old end,CanBoard=function()return true end,OnBoard=function()return true end,OnExit=function()end,
 -- This fixture has no cargo across exits; durable crash/economy settlement
 -- is independently exercised by test_v12_capture_challenge_durable.
 OnCrashStarted=function(uid,g,_,exp)capture:OnCrash(uid,g,exp);return true end})
local blocked=false;local blockedPlacement=nil
local function clearPath(a,b)return (b-a).Magnitude<.01 or not blocked end
local enc=Encounter.new({Now=function()return now end,WorldId=worldId,ClearPath=clearPath,
 ValidPosition=function(p,r,z)local region=World.RegionAt(p);return region and z and region.WaterType==z.WaterType and (not blockedPlacement or (p-blockedPlacement).Magnitude>.05)end})
enc:ConfigureWorld(World)
local proofs={};capture=Capture.new({Now=function()return now end,Vehicle=vehicle,Encounter=enc,Aquarium=aq,ClearPath=clearPath,OnSonar=function(uid,row)proofs[uid]=P.Copy(row);return true end})
local actions,requests={},{}
local function carrier(uid)return assert(vehicle:GetState(uid))end
local function state(uid)return assert(store:Get(uid))end
local function act(uid,action,value)actions[uid]=(actions[uid]or 0)+1;return vehicle:HandleAction(uid,{Generation=carrier(uid).Generation,RequestId=actions[uid],Action=action,Value=value})end
local function admit(uid)
 online[uid]=true;local ok,a=aq:Admit(uid);ck(ok);ck(vehicle:Admit(uid,a,state(uid).ActiveFrame));actions[uid]=0;requests[uid]=0;ck(act(uid,'Board'));eq(carrier(uid).Phase,'Flight');return a
end
for _,id in ipairs(ids)do admit(id)end
local function refresh(dt)
 now+=dt or 0;enc:SetActors(vehicle:GetAllStates());local list={};for _,id in ipairs(ids)do if online[id]then table.insert(list,id)end end;capture:Step(list)
end
refresh(0)
local boss=assert(enc:Get(enc.PrivateBoss[906]));eq(boss.PrivateOwner,906);eq(boss.PrivateExpedition,carrier(906).ExpeditionId)
eq(enc.PrivateBoss[901],nil);ck(not enc:CanSee(901,boss));ck(enc:CanSee(906,boss))
local function req(uid,action,extra,override)
 requests[uid]+=1;local q={Action=action,SessionId=carrier(uid).ExpeditionId,Sequence=requests[uid]};for k,v in pairs(extra or {})do q[k]=v end;for k,v in pairs(override or {})do q[k]=v end
 local ok,why=capture:Handle(uid,q);return ok,why,q
end
local function view(uid)return capture:Snapshot(uid)end
local profiles={};for _,id in ipairs(ids)do profiles[id]=state(id)end
local writesBefore,callsBefore=db.Writes,db.Calls;local entityCount=count(enc.Entities)
local function reject(uid,sp,expected,extra,override)
 local p={SpeciesId=sp};for k,v in pairs(extra or {})do p[k]=v end;local ok,why=req(uid,'DeployLure',p,override);ck(not ok);eq(why,expected);eq(view(uid).Lure,nil);eq(view(uid).LureReadyAt,0)
end
reject(901,'DARTFIN','RecipeLocked')
reject(901,'MIREMAW','InvalidRequest');reject(901,'PEBBLEFIN','InvalidRequest',{Position=stage+V.new(100,0,0)})
reject(901,'PEBBLEFIN','StaleRequest',nil,{SessionId='foreign-trip'})
blockedPlacement=carrier(901).Pose.Position;reject(901,'PEBBLEFIN','LureObstructed');blockedPlacement=nil
reject(905,'PEBBLEFIN','LureHabitat');reject(905,'GLOWGILL','DimLightRequired');ck(act(905,'SearchLight',false))
local selected={'PEBBLEFIN','DARTFIN','PEBBLEFIN','PEBBLEFIN','GLOWGILL','ANCHORJAW'}
local lures={}
for i,id in ipairs(ids)do
 local sp=selected[i];local q=view(id);eq(q.LureRecipes[sp],true);eq(q.LureRecipes.MIREMAW,nil)
 local ok,why,packet=req(id,'DeployLure',{SpeciesId=sp});ck(ok,tostring(why));local l=assert(view(id).Lure);lures[id]=l
 eq(l.OwnerUserId,id);eq(l.VehicleId,carrier(id).VehicleId);eq(l.ExpeditionId,carrier(id).ExpeditionId);eq(l.Generation,carrier(id).Generation);eq(l.WorldSessionId,worldId)
 eq(l.Position,carrier(id).Pose.Position);eq(l.SpeciesId,sp);eq(l.EndsAt-l.StartedAt,Lure.Profile(sp).Duration);eq(view(id).LureReadyAt,now+45)
 eq(l.EntityId,nil);eq(l.TargetId,nil);eq(l.Reward,nil);eq(l.Count,nil);eq(l.Guard,nil)
 local repeated,reason=capture:Handle(id,packet);ck(not repeated);eq(reason,'StaleRequest')
 local denied,reason2=req(id,'DeployLure',{SpeciesId=sp});ck(not denied);eq(reason2,'LureCooling');eq(view(id).Lure.Id,l.Id)
 -- Mutating a detached owner snapshot cannot alter the authoritative row.
 local altered=view(id);altered.Lure.Position=V.zero;altered.LureRecipes.MIREMAW=true;eq(view(id).Lure.Position,l.Position);eq(view(id).LureRecipes.MIREMAW,nil)
end
eq(count(enc.Lures),6);eq(count(enc.Entities),entityCount);eq(db.Writes,writesBefore);eq(db.Calls,callsBefore)
for _,id in ipairs(ids)do ck(same(state(id),profiles[id]),'lure deployment cannot mutate durable profile')end
-- Bait is not a target echo or a hidden guaranteed catch. Actual blocked
-- sonar scan reports no creature proof; a subsequent open scan reveals only
-- bounded genuine registry echoes, never foreign private boss or lure IDs.
blocked=true;ck(req(901,'Sonar'));eq(#view(901).Sonar,0);eq(proofs[901].Count,0);eq(proofs[901].HasPebblefin,false);eq(next(proofs[901].ObservedZones),nil)
blocked=false;refresh(5.1);ck(req(901,'Sonar'));local scan=view(901);ck(#scan.Sonar>0 and #scan.Sonar<=8);local countReal=0
for _,r in ipairs(scan.Sonar)do eq(r.SignalKind,'Creature');eq(r.Id,nil);eq(r.TargetId,nil);eq(r.Position,nil);ck(r.Threat~='Giant');countReal+=1 end
eq(proofs[901].Count,countReal);eq(proofs[901].ObservedZones.SunlitShelf,true);ck(req(906,'Sonar'));local hasOwnBoss=false
for _,r in ipairs(view(906).Sonar)do if r.Threat=='Giant'then hasOwnBoss=true end;eq(r.Id,nil);eq(r.Position,nil)end;ck(hasOwnBoss,'actual eligible private giant only at own scan')
eq(db.Writes,writesBefore);eq(db.Calls,callsBefore);for _,id in ipairs(ids)do ck(same(state(id),profiles[id]))end
-- Actual Capture phase removes a lure; no client deployment during skill,
-- and no same-trip reset lets the owner skip the original cooldown.
local first=lures[901];ck(vehicle:SetCaptureMode(901,carrier(901).Generation,true));refresh(0);eq(view(901).Lure,nil);eq(enc.Lures[901],nil)
local allowed,why=req(901,'DeployLure',{SpeciesId='PEBBLEFIN'});ck(not allowed);eq(why,'CaptureBusy')
ck(vehicle:SetCaptureMode(901,carrier(901).Generation,false));refresh(0);allowed,why=req(901,'DeployLure',{SpeciesId='PEBBLEFIN'});ck(not allowed);eq(why,'LureCooling');eq(view(901).LureReadyAt,start+45)
-- Dock exit ends actual marker and preserves cooldown across a fresh trip.
local oldTrip=carrier(902).ExpeditionId;ck(vehicle:EmergencyRecall(902,carrier(902).Generation,'FixtureNormalRecall'));refresh(0);eq(view(902).Lure,nil);eq(enc.Lures[902],nil);ck(act(902,'Board'));requests[902]=0;ck(carrier(902).ExpeditionId~=oldTrip)
allowed,why=req(902,'DeployLure',{SpeciesId='DARTFIN'}, {SessionId=oldTrip});ck(not allowed);eq(why,'StaleRequest');allowed,why=req(902,'DeployLure',{SpeciesId='DARTFIN'});ck(not allowed);eq(why,'LureCooling')
-- Genuine zero hull crash removes exact active lure immediately. No new
-- marker or scan can survive death; no durable fish to settle in fixture.
for _=1,4 do local s=carrier(903);if s.Phase=='Flight'then ck(vehicle:ApplyDamage(903,s.Generation,100,'Creature:Fixture'))end end
eq(carrier(903).Phase,'Crash');refresh(0);eq(view(903).Lure,nil);eq(enc.Lures[903],nil);eq(view(903).SonarAt,nil)
-- Actual disconnect/rejoin same-world fresh plot generation. Only the old
-- unexpired cooldown persists, and old expedition cannot regain a marker.
local leave=carrier(904);local pg=aq:GetAdmission(904).Generation;ck(capture:RemovePlayer(904)~=false);ck(vehicle:Remove(904,leave.Generation,'Disconnect'));online[904]=nil;ck(aq:Release(904,pg));refresh(0);eq(enc.Lures[904],nil);eq(enc:LureReadyAt(904),start+45)
admit(904);ck(carrier(904).Generation~=leave.Generation);ck(carrier(904).ExpeditionId~=leave.ExpeditionId);allowed,why=req(904,'DeployLure',{SpeciesId='PEBBLEFIN'}, {SessionId=leave.ExpeditionId});ck(not allowed);eq(why,'StaleRequest');allowed,why=req(904,'DeployLure',{SpeciesId='PEBBLEFIN'});ck(not allowed);eq(why,'LureCooling')
refresh(13);eq(count(enc.Lures),0);eq(enc:LureReadyAt(904),start+45)
refresh(27);eq(count(enc.LureCooldowns),0);ck(req(904,'DeployLure',{SpeciesId='PEBBLEFIN'}));ck(view(904).Lure.Id~=lures[904].Id)
-- Live profile lease expires: fail closed without an implicit refresh,
-- even for free starter recipe and already valid current actor identity.
refresh(121);local beforeExpiry=db.Writes;eq(aq:GetBaitUnlocks(904,aq:GetAdmission(904).Generation),nil)
allowed,why=req(904,'DeployLure',{SpeciesId='PEBBLEFIN'});ck(not allowed);eq(why,'OwnerNotReady');eq(view(904).LureRecipes,nil);eq(view(904).Lure,nil);eq(db.Writes,beforeExpiry)
print('V12 real six-owner lure/bait/profile/sonar lifecycle integration: '..checks..' checks; zero deployment writes')
