local R=require('@lune/roblox');local V,C=R.Vector3,R.CFrame
local World=require('../src/overhaul_world/WorldConfig')
local Catalog=require('../src/subcapture/CreatureCatalog')
local Lure=require('../src/subcapture/CreatureLureRules')
local Encounter=require('../src/subcapture/CreatureEncounterService')
local Rules=require('../src/subcapture/CreatureRules')
local n=0;local function ck(x,m)n+=1;assert(x,m or 'failure')end
local function eq(a,b,m)ck(a==b,(m or 'equal')..': '..tostring(a)..' / '..tostring(b))end
local function v(t)return V.new(t.X,t.Y,t.Z)end
local function count(t)local n=0;for _ in pairs(t)do n+=1 end;return n end
for _,id in ipairs(Catalog.Order)do
 local p=assert(Lure.Profile(id));ck(p.Duration>=8 and p.Duration<=12 and p.MaxFish>=2 and p.MaxFish<=4 and p.Interest<1 and p.Radius<=20,'bounded actual recipe '..id)
end
ck(not Lure.Profile('MIREMAW')and not Lure.Profile('NEW')and Lure.Cooldown==45,'no boss/unknown bait')
local function fixture()
 local now=100;local clear=true;local space=true
 local e=Encounter.new({Now=function()return now end,WorldId='ecology',ClearPath=function()return clear end,ValidPosition=function()return space end})
 e:ConfigureWorld(World)
 local function step(dt,actors)now+=dt;if actors then e:SetActors(actors)end;e:Step()end
 return {Enc=e,Now=function()return now end,Step=step,Clear=function(x)clear=x end,Space=function(x)space=x end}
end
local shelf=v(World.Zones[1].ReferencePosition)
local salt=v(World.Zones[4].ReferencePosition)
local function actor(uid,pos,water,trip)
 return {OwnerUserId=uid,Generation=1,WorldSessionId='ecology',VehicleId='ship/'..uid,ExpeditionId=trip or 'trip/'..uid,Phase='Flight',FrameId=water=='Saltwater'and'MANTA-02'or'GUPPY-01',Pose=C.new(pos),WaterType=water or'Freshwater',Velocity=V.zero,SearchLightBright=false}
end
do
 local f=fixture();local e=f.Enc;local a=actor(1,shelf)
 e:SetActors({a})
 local before=e:_count();local ok,l=e:DeployLure(1,a,'PEBBLEFIN')
 ck(ok and l and l.SpeciesId=='PEBBLEFIN','accepted actual existing-zone free recipe')
 eq(l.Position,a.Pose.Position,'fixed actual carrier center');eq(l.OwnerUserId,1);eq(l.ExpeditionId,a.ExpeditionId);eq(l.Generation,a.Generation);eq(l.WorldSessionId,a.WorldSessionId);eq(l.VehicleId,a.VehicleId)
 eq(l.EndsAt-l.StartedAt,12);eq(e:LureReadyAt(1),145);eq(e:_count(),before,'no spawn')
 ck(l.ZoneId==nil and l.TargetId==nil and l.Recipes==nil,'owner descriptor no private target/authority')
 l.SpeciesId='MIREMAW';eq(e:LureFor(1,a).SpeciesId,'PEBBLEFIN','detached descriptor')
 local ok2,why=e:DeployLure(1,a,'PEBBLEFIN');ck(not ok2 and why=='LureCooling','actual 45s cooldown')
 ck(not e:LureFor(2,actor(2,shelf)),'private owner descriptor')
 a.Phase='Capture';ck(e:LureFor(1,a)==nil and not e.Lures[1],'no active lure during capture')
 a.Phase='Flight';a.ExpeditionId='newTrip';a.Generation=2
 e:SetActors({a});ck(not e:DeployLure(1,a,'PEBBLEFIN')and e:LureReadyAt(1)==145,'trip cannot reset cooldown')
 f.Step(44.99,{a});ck(not e:DeployLure(1,a,'PEBBLEFIN'),'before exact expiry')
 f.Step(.01,{a});ck(e:DeployLure(1,a,'PEBBLEFIN'),'exact cooldown boundary')
 f.Step(12,{a});ck(not e:LureFor(1,a)and not e.Lures[1],'exact active TTL')
 eq(e:_count(),before,'deployment/departure never creates fish')
end
do
 local f=fixture();local e=f.Enc;local a=actor(2,shelf)
 e:SetActors({a})
 local ok,why=e:DeployLure(2,a,'GLOWGILL');ck(not ok and why=='LureHabitat','wrong actual species/zone')
 ck(not e:DeployLure(2,a,'MIREMAW'),'never lure private giant')
 ck(not e:DeployLure(20,a,'PEBBLEFIN'),'wrong owner')
 a.WorldSessionId='other';ck(not e:DeployLure(2,a,'PEBBLEFIN'),'wrong world');a.WorldSessionId='ecology'
 a.Phase='Docked';ck(not e:DeployLure(2,a,'PEBBLEFIN'),'dock rejected');a.Phase='Flight'
 f.Space(false);ok,why=e:DeployLure(2,a,'PEBBLEFIN');ck(not ok and why=='LureObstructed' and e:LureReadyAt(2)==0,'blocked actual placement not charged')
 f.Space(true);f.Clear(false);ck(not e:DeployLure(2,a,'PEBBLEFIN'),'failed clearance');f.Clear(true)
 a.Pose=C.new(0,1,0);ck(not e:DeployLure(2,a,'PEBBLEFIN'),'dry placement rejected')
 a.Pose=C.new(salt);a.WaterType='Saltwater';a.FrameId='MANTA-02';a.SearchLightBright=true
 ok,why=e:DeployLure(2,a,'GLOWGILL');ck(not ok and why=='DimLightRequired','Glow dim approach required')
 a.SearchLightBright=false;a.Velocity=V.new(5,0,0)
 ck(not e:DeployLure(2,a,'GLOWGILL'),'Glow fast approach denied');a.Velocity=V.zero
 ck(e:DeployLure(2,a,'GLOWGILL'),'valid local lure even no fish immediately in range')
 eq(e:LureFor(2,a).EndsAt-f.Now(),11)
 a.Pose=C.new(shelf);a.WaterType='Freshwater';e:SetActors({a});ck(not e.Lures[2],'zone/water departure retires actual marker')
 ck(e:LureReadyAt(2)>f.Now(),'departure does not refill')
end
do
 local f=fixture();local e=f.Enc;local actors={}
 for uid=1,6 do local a=actor(uid,shelf);actors[uid]=a;e:SetActors(actors);ck(e:DeployLure(uid,a,'PEBBLEFIN'),'six actual concurrent owners')end
 eq(count(e.Lures),6);local seventh=actor(7,shelf);ck(not e:DeployLure(7,seventh,'PEBBLEFIN'),'real bounded active cap')
 e:SetActors({});eq(count(e.Lures),0,'departed active markers retired');eq(count(e.LureCooldowns),6,'cooldown survives departure')
 for uid=7,Lure.MaxCooldowns do
  local a=actor(uid,shelf);e:SetActors({a});ck(e:DeployLure(uid,a,'PEBBLEFIN'),'bounded churn');e:RemoveLure(uid)
 end
 eq(count(e.LureCooldowns),Lure.MaxCooldowns,'bounded cooldown ledger')
 local extra=actor(500,shelf);e:SetActors({extra});ck(not e:DeployLure(500,extra,'PEBBLEFIN'),'fail closed churn cap')
 f.Step(45.1,{extra});eq(count(e.LureCooldowns),0,'elapsed cooldowns pruned');ck(e:DeployLure(500,extra,'PEBBLEFIN'),'new owner after prune')
end
local function entity(id,sp,school,pos)
 local s=Catalog.Get(sp);return Rules.New({Id=id,SpeciesId=sp,ZoneId=s.Zones[1],Center=pos,Position=pos,HalfExtents=V.new(15,8,15),SchoolId=school,Seed=31+#id},100)
end
do
 local a={UserId=1,Phase='Flight',Generation=1,VehicleId='v1',ExpeditionId='x1',WorldSessionId='ecology',WaterType='Freshwater',ZoneId='SunlitShelf',BrightLight=false,Speed=0,Position=shelf}
 local l=assert(Lure.New(1,a,'PEBBLEFIN','l1',shelf,100));local fish={}
 for j=1,4 do fish['a'..j]=entity('a'..j,'PEBBLEFIN','schoolA',shelf+V.new(j,0,0)) end
 for j=1,3 do fish['b'..j]=entity('b'..j,'PEBBLEFIN','schoolB',shelf+V.new(j+7,0,0))end
 fish.other=entity('other','DARTFIN',nil,shelf+V.new(1,0,0))
 fish.claimed=entity('claimed','PEBBLEFIN','schoolA',shelf);Rules.Claim(fish.claimed,'claim')
 fish.private=entity('private','PEBBLEFIN','schoolA',shelf);fish.private.PrivateOwner=2
 fish.active=entity('active','PEBBLEFIN','schoolA',shelf);fish.active.State='ACTIVE'
 fish.flee=entity('flee','PEBBLEFIN','schoolA',shelf);fish.flee.TimeoutFleeUntil=110
 fish.owner=entity('owner','PEBBLEFIN','schoolA',shelf);fish.owner.CaptureWindows[2]={Deadline=110}
 local chosen=Lure.Assign({[1]=l},fish,101,function()return true end)
 eq(count(chosen),4,'one actual same-school cap, no fake members')
 for id in pairs(chosen)do ck(id:sub(1,1)=='a' and fish[id].SchoolId=='schoolA','exact first real school')end
 eq(count(Lure.Assign({[1]=l},fish,101,function()return false end)),0,'no influence through cover')
 for _,k in ipairs({'claimed','private','active','flee','owner','other'})do ck(not Lure.Eligible(l,fish[k],101),'never wrong or already engaged '..k)end
 local desired=V.new(1,0,0);local before=fish.a4;local orig=before.Guard
 local biased=Lure.Bias(l,before,desired,1.65,101)
 ck(biased.Magnitude<=1.650001 and biased~=desired and before.Guard==orig and before.State=='CRUISE' and before.Position==shelf+V.new(4,0,0),'bounded pure interest, no mutation/teleport')
 eq(count(Lure.Assign({[1]=l},fish,112,function()return true end)),0,'expiry no selection')
end
-- Actual same frozen-world registry twins, one owner intentionally deploys a
-- lure and remains in Flight. Fish move naturally via normal sampler, not snap.
do
 local f,g=fixture(),fixture();local e=f.Enc;local first
 for _,k in ipairs(World.SpawnSites)do if k.SpeciesId=='Pebblefin'then first=k;break end end
 local x=e.Entities[e.SpawnSlots[first.Id].EntityId];local y=g.Enc.Entities[g.Enc.SpawnSlots[first.Id].EntityId]
 local pos=x.Position+V.new(7,0,0);local a,b=actor(1,pos),actor(1,pos)
 e:SetActors({a});g.Enc:SetActors({b});ck(e:DeployLure(1,a,'PEBBLEFIN'),'real twin lure')
 local d0=(x.Position-pos).Magnitude;local prev=x.Position;local guard=x.Guard;local seen=0;local closer=0
 for i=1,45 do f.Step(.10,{a});g.Step(.10,{b});ck((x.Position-prev).Magnitude<=.28,'actual bounded ordinary movement');prev=x.Position
  if (x.Position-pos).Magnitude<(y.Position-pos).Magnitude-.05 then closer+=1 end
  if x.Position~=y.Position then seen+=1 end
  ck(x.Guard==guard and x.Claim==nil and x.State=='CRUISE','lure never changes Guard/claim/state')
 end
 ck(seen>30 and closer>15 and (x.Position-pos).Magnitude<d0,'actual fish shows meaningful attracted path vs same baseline')
 eq(e:_count(),g.Enc:_count(),'no actual spawn/reroll bonus')
 print('Actual lure movement comparison',seen,closer,'initial',d0,'final lure/baseline',(x.Position-pos).Magnitude,(y.Position-pos).Magnitude)
end
print('V12 reusable ecology lure placement, owner/zone/cruise/expiry tests:',n)
