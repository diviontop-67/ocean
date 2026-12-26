-- Actual bait lease/state projection and exact accepted capture request route.
-- Real ProfileStore/AquariumService, world config, creature registry. The
-- vehicle state and datastore are deterministic substitutes for engine I/O.
local rb=require("@lune/roblox")
local V,C=rb.Vector3,rb.CFrame
local P=require("../src/aquarium/AquariumProfile")
local Store=require("../src/aquarium/ProfileStore")
local A=require("../src/aquarium/AquariumService")
local World=require("../src/overhaul_world/WorldConfig")
local Encounter=require("../src/subcapture/CreatureEncounterService")
local Capture=require("../src/subcapture/SubCaptureService")
local n=0;local function check(v,m)assert(v,m or "lure service route");n+=1 end
local function eq(a,b,m)check(a==b,(m or '')..' expected '..tostring(b)..' got '..tostring(a))end
local now=1700000000;local uid,other=711,712;local worldId="actual-lure-test"
local serial=0;local db={Rows={},Reads=0,Writes=0}
function db:GetAsync(k)self.Reads+=1;return P.Copy(self.Rows[k])end
function db:UpdateAsync(k,f)local result=f(P.Copy(self.Rows[k]));if result then self.Rows[k]=P.Copy(result);self.Writes+=1;return P.Copy(result)end end
local function vec(p)return typeof(p)=="Vector3"and p or V.new(p.X,p.Y,p.Z)end
local shelf=vec(World.GetSpawnSites("SunlitShelf")[1].Position)
local actors,admissions={},{}
local function pose(a,position)
 a.Position=position;a.Pose=C.new(position)
 local region=assert(World.RegionAt(position));a.WaterType=region.WaterType;a.RegionId=region.Id
end
local store=Store.new({StoreName=Store.StoreName,Backend=db,Clock=function()return now end,
 Token=function()serial+=1;return "lure-lease-"..serial end,JobId="lure-service-fixture",
 LegacyReader=function()return true,{Version=1,Status="Complete"}end})
local aquarium=A.new({Store=store,Clock=function()return now end,
 AuthorizeOwner=function(u)return actors[u] and actors[u].Phase=="Docked"end,
 IsDocked=function(u)return actors[u] and actors[u].Phase=="Docked"end,
 CanCapture=function(u,_,_,id)return actors[u] and actors[u].Phase=="Capture" and actors[u].ExpeditionId==id end,
 VerifyExpedition=function(u,_,id)return actors[u] and actors[u].ExpeditionId==id end})
for _,u in ipairs({uid,other})do
 local ok,ad=aquarium:Admit(u);check(ok,"real admitted lease")
 admissions[u]=ad.Generation
 actors[u]={OwnerUserId=u,WorldSessionId=worldId,VehicleId=worldId..":"..u..":1",ExpeditionId=worldId..":"..u..":1:trip:1",Generation=1,
  FrameId="GUPPY-01",Phase="Flight",Hull=100,Velocity=V.zero,SearchLightBright=false,SonarRange=90}
 pose(actors[u],shelf+V.new(if u==uid then 0 else 3,0,0))
end
local vehicle={}
function vehicle:GetState(u)return actors[u]end
function vehicle:GetPlotGeneration(u,g)return actors[u] and actors[u].Generation==g and admissions[u] or nil end
local valid=true
local enc=Encounter.new({Now=function()return now end,WorldId=worldId,ClearPath=function()return true end,ValidPosition=function()return valid end})
enc:ConfigureWorld(World)
enc:SetActors({actors[uid],actors[other]})
local svc=Capture.new({Now=function()return now end,ClearPath=function()return true end,Vehicle=vehicle,Aquarium=aquarium,Encounter=enc,Spawn=function(f)f()end})
local seq={[uid]=0,[other]=0}
local function req(u,sp,extra,session)
 seq[u]+=1;local p={Action="DeployLure",SpeciesId=sp,SessionId=session or actors[u].ExpeditionId,Sequence=seq[u]}
 for k,v in pairs(extra or {})do p[k]=v end
 return svc:Handle(u,p)
end
local me=actors[uid]
local function view(u)return svc:Snapshot(u or uid)end
local function denied(sp,reason,extra,session)
 local ok,why=req(uid,sp,extra,session);check(not ok);if reason then eq(why,reason)end
end
local function snapshotStable(raw)
 local after=store:Get(uid)
 eq(after.Revision,raw.Revision,"no profile transaction")
 eq(after.Coins,raw.Coins,"no cost");eq(after.Aquarium.XP,raw.Aquarium.XP,"no XP")
 eq(after.ResearchStars,raw.ResearchStars,"no research reward")
end
local start=view();check(start.LureRecipes.PEBBLEFIN==true and start.LureRecipes.DARTFIN==nil and start.Lure==nil and start.LureReadyAt==0,"real free starter, no fabricated unlock")
local raw=store:Get(uid);local writes=db.Writes;local reads=db.Reads
denied("DARTFIN","RecipeLocked");denied("MIREMAW","InvalidRequest")
denied("unknown","InvalidRequest");denied("PEBBLEFIN","InvalidRequest",{Position=V.new(0,-10,0)})
denied("PEBBLEFIN","InvalidRequest",{Duration=999});denied("PEBBLEFIN","InvalidRequest",{TargetId="hidden"})
denied("PEBBLEFIN","StaleRequest",nil,"wrong-trip")
local holder
for _,e in pairs(enc.Entities)do if e.SpeciesId=="ANCHORJAW"then holder=e;break end end
assert(holder);holder.HoldOwner=uid;holder.HoldEndsAt=now+1
denied("PEBBLEFIN","CaptureBusy");holder.HoldOwner=nil;holder.HoldEndsAt=nil
valid=false;denied("PEBBLEFIN","LureObstructed");eq(view().LureReadyAt,0,"failed real placement uses no cooldown")
valid=true
check(req(uid,"PEBBLEFIN"),"real actual server free starter deployment")
local active=assert(view().Lure)
check(active.SpeciesId=="PEBBLEFIN" and active.Position==me.Pose.Position and active.OwnerUserId==uid and active.VehicleId==me.VehicleId and active.Generation==me.Generation and active.ExpeditionId==me.ExpeditionId and active.WorldSessionId==worldId)
eq(active.StartedAt,now);eq(active.EndsAt,now+12);eq(view().LureReadyAt,now+45)
check(active.TargetId==nil and active.ZoneId==nil and active.RecipeEvidence==nil,"no hidden fish or private evidence")
local foreign=view(other);check(foreign.Lure==nil and foreign.LureReadyAt==0 and foreign.LureRecipes.PEBBLEFIN==true,"other owner receives no active lure")
active.Position=V.new(99,-2,-20);start.LureRecipes.DARTFIN=true
eq(view().Lure.Position,shelf);eq(view().LureRecipes.DARTFIN,nil,"detached map/descriptor")
snapshotStable(raw);eq(db.Writes,writes);eq(db.Reads,reads,"no profile I/O from valid/use/view")
denied("PEBBLEFIN","LureCooling")
local prior=seq[uid];check(not svc:Handle(uid,{Action="DeployLure",SpeciesId="PEBBLEFIN",SessionId=me.ExpeditionId,Sequence=prior}),"no request replay")
pose(me,shelf+V.new(1,0,0));enc:SetActors({me,actors[other]});eq(view().Lure.Position,shelf,"fixed accepted origin, never tracks actor")
now+=3;me.Phase="Capture";denied("PEBBLEFIN","CaptureBusy");eq(view().Lure,nil,"actual phase exit removes former active lure")
me.Phase="Flight";now+=42;check(req(uid,"PEBBLEFIN"),"reuse same earned recipe after exact 45s")
check(not svc:OnCrash(uid,2,me.ExpeditionId),"wrong generation cannot cancel owner's active lure");check(view().Lure~=nil)
check(svc:OnCrash(uid,1,me.ExpeditionId),"actual crash clears active lure");eq(enc:LureFor(uid,me),nil);check(enc:LureReadyAt(uid)>now)
svc:RemovePlayer(uid);me.Generation+=1;me.VehicleId=worldId..":"..uid..":"..me.Generation;me.ExpeditionId=me.VehicleId..":trip:1";seq[uid]=0
enc:SetActors({me,actors[other]})
denied("PEBBLEFIN","LureCooling");check(view().Lure==nil and view().LureReadyAt>now,"same-world reconnect preserves cooldown but removes prior lure")
-- A genuine durable catch is not itself banked. Return via actual normal
-- unload receipt proves a new reusable recipe; no fake profile mutation.
me.Phase="Capture"
local ok,r=aquarium:SecureSpecimen(uid,admissions[uid],"test-dart-banked","DARTFIN","Standard","GUPPY-01",1,"Secure",nil,me.ExpeditionId)
check(ok and r.SpecimenId~=nil,"actual durable ordinary specimen: "..tostring(r))
eq(view().LureRecipes.DARTFIN,nil,"secured-but-unreturned still locked")
me.Phase="Docked";check(aquarium:Unload(uid,admissions[uid],"actual-dock-711",me.ExpeditionId),"genuine normal unload earns recipe")
me.Phase="Flight";me.ExpeditionId=me.VehicleId..":trip:2";seq[uid]=0
now+=45
-- Lease renew through normal admitted profile if needed, not lure.
local admitted,ad=aquarium:Admit(uid);check(admitted and ad.Generation==admissions[uid])
enc:SetActors({me,actors[other]});check(view().LureRecipes.DARTFIN==true and view(other).LureRecipes.DARTFIN==nil,"durable exact owner unlock only")
raw=store:Get(uid);writes=db.Writes;reads=db.Reads
check(req(uid,"DARTFIN"),"actual returned recipe usable without refill or purchase")
eq(view().Lure.SpeciesId,"DARTFIN");snapshotStable(raw);eq(db.Writes,writes);eq(db.Reads,reads)
now+=10;enc:SetActors({me,actors[other]});eq(view().Lure,nil,"actual species duration expires without self-renew")
check(view().LureReadyAt>now,"cooldown still active after plume expires")
-- Actual stale vehicle admission cannot leak recipes or activate a new one.
admissions[uid]+=1
check(view().LureRecipes==nil and view().Lure==nil);denied("DARTFIN","StaleAdmission")
admissions[uid]-=1;now+=121
check(view().LureRecipes==nil and view().Lure==nil,"expired actual profile lease fails closed")
local stale= req(uid,"DARTFIN");check(not stale)
print(("V12 actual reusable lure capture route, lease/proof/fixed origin: %d checks"):format(n))
