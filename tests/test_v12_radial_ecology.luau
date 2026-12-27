--!nonstrict
-- Actual world/encounter/rules/capture/events. Native solid queries are
-- injected instruments here; a Studio Blockcast/Overlap gate is still needed.
local rb=require('@lune/roblox');local V,C=rb.Vector3,rb.CFrame
local W=require('../src/overhaul_world/WorldConfig')
local Catalog=require('../src/subcapture/CreatureCatalog')
local Encounter=require('../src/subcapture/CreatureEncounterService')
local Capture=require('../src/subcapture/SubCaptureService')
local Events=require('../src/aquarium/EnvironmentalEventService')
local now=1000;local n=0
local function ck(x,m)n+=1;assert(x,m or ('check '..n))end
local function eq(a,b,m)ck(a==b,(m or 'equal')..': '..tostring(a)..' / '..tostring(b))end
local function v(t)return if typeof(t)=='Vector3' then t else V.new(t.X,t.Y,t.Z)end
local function count(t)local k=0;for _ in pairs(t)do k+=1 end;return k end
local checks={Position=0,Sweep=0,Boss=0,BossSweep=0,Raw=0};local native=true
local enc=Encounter.new({Now=function()return now end,WorldId='radial',ClearPath=function()checks.Raw+=1;return native end,
 ValidPosition=function(p,r,z)checks.Position+=1;ck(r>0 and r<=12 and W.RegionContainsDisk(z.WaterType=='Freshwater'and'StormglassBasin'or'SaltglassReach',p,r),'native ordinary receives full actual extent');return native end,
 ValidCreatureSweep=function(a,b,r,h,z)checks.Sweep+=1;ck(r==h and r>0 and r<=12,'ordinary complete enclosing sphere');local region=assert(W.RegionAt(a));ck(W.WaterSegment(a,b,r,h,region.Id,z.Id),'actual ordinary native sweep preceded by canonical continuous body');return native end,
 ValidBossBody=function(p,r,h,z)checks.Boss+=1;ck(z.Id=='DeepGrotto'and r>31 and r<32 and h==10.3,'full actual MIREMAW native body, not capped small overlap');return native end,
 ValidBossSweep=function(a,b,r,h,z)checks.BossSweep+=1;ck(r>31 and r<32 and h==10.3 and z.Id=='DeepGrotto');ck(W.WaterSegment(a,b,r,h,'StormglassBasin',z.Id),'boss native swept complete known water envelope');return native end})
enc:ConfigureWorld(W)
eq(count(enc.Entities),32,'all canonical ordinary spawn slots populated');eq(count(enc.SpawnSlots),32)
local expected={PEBBLEFIN=8,DARTFIN=7,BRISTLEBACK=3,ANCHORJAW=6,NEEDLEFIN=4,GLOWGILL=4};local totals,schools,first,travel={},{},{},{}
for _,site in ipairs(W.SpawnSites)do
 local slot=assert(enc.SpawnSlots[site.Id]);local e=assert(enc:Get(slot.EntityId));local zone=assert(enc:ResolveZone(e.Position,e.WaterType));eq(e.SpawnSlot,site.Id,'immutable authored slot');eq(e.SpeciesId,string.upper(site.SpeciesId));eq(zone.Id,site.ZoneId);eq(e.SchoolId,site.SchoolId);eq(e.Position,v(site.Position),'initial actual authored point retained')
 local radius,half=enc:_bodyExtent(assert(Catalog.Get(e.SpeciesId)),e.SizeClass);ck(W.WaterSegment(e.Position,e.Position,radius,half,assert(W.RegionAt(e.Position)).Id,e.ZoneId),'initial full visible fish fits water and habitat')
 totals[e.SpeciesId]=(totals[e.SpeciesId]or 0)+1;if e.SchoolId then schools[e.SchoolId]=(schools[e.SchoolId]or 0)+1 end
 first[e.Id]=e.Position;travel[e.Id]=0
end
for id,k in pairs(expected)do eq(totals[id],k,'unchanged species roster')end;eq(count(schools),2);for _,k in pairs(schools)do eq(k,4,'actual compact school members retained')end
local function actor(uid,p,water,frame)
 return {OwnerUserId=uid,Generation=1,WorldSessionId='radial',VehicleId='sub'..uid,ExpeditionId='sub'..uid..':trip:1',Phase='Flight',FrameId=frame or'GUPPY-01',Pose=C.new(p),Position=p,WaterType=water or'Freshwater',RegionId=water=='Saltwater'and'SaltglassReach'or'StormglassBasin',Hull=100,Velocity=V.zero,SearchLightBright=false}
end
local shelf=v(W.GetZone('SunlitShelf').ReferencePosition)
local root=v(W.GetZone('Rootmaze').ReferencePosition)
local salt=v(W.GetZone('SaltglassReach').ReferencePosition)
local apex=v(W.MiremawAnchor)
local actors={actor(1,shelf),actor(2,shelf+V.new(15,0,6)),actor(3,root,nil,'TORTOISE-03'),actor(4,root+V.new(8,0,6),nil,'TORTOISE-03'),actor(5,salt,'Saltwater','MANTA-02'),actor(6,apex+V.new(8,0,0),nil,'KRAKEN-04')}
for _,a in ipairs(actors)do ck(W.CanOccupy(a.FrameId,a.Position),'real allowed actor center in certified region')end
enc:SetActors(actors);eq(count(enc.Actors),6)
local giant=assert(enc:EnsureBoss(6,actors[6],true));ck(giant.PrivateOwner==6 and enc:CanSee(6,giant)and not enc:CanSee(5,giant));eq(giant.Position,apex);eq(count(enc.Entities),33)
first[giant.Id]=giant.Position;travel[giant.Id]=0
-- Same water across the real habitat seam is valid for contact; bait and
-- ordinary home movement remain strictly in their particular habitat.
local a,b=V.new(280.5,-22,20),V.new(291,-22,20)
eq(W.ZoneAt(a).Id,'SunlitShelf');eq(W.ZoneAt(b).Id,'Rootmaze');ck(enc:WaterPath(a,b),'same-water cross-habitat actual contact allowed');ck(not enc:WaterPath(a,b,'SunlitShelf'),'lure cannot cross habitat ring')
local inner,outer=V.new(-350,-35,20),V.new(350,-35,20)
eq(W.ZoneAt(inner).Id,'Rootmaze');eq(W.ZoneAt(outer).Id,'Rootmaze');ck(not enc:WaterPath(inner,outer),'two wet endpoints cannot tunnel through dry island/inner bottom')
ck(not enc:WaterPath(V.new(235,-14,-140),V.new(235,-14,-150)),'waterborne contact cannot cross salinity gate');ck(not enc:WaterPath(V.new(580,-12,20),V.new(579,-12,20)),'outer circular boundary not AABB corner')
ck(not enc:WaterPath(shelf,V.new(shelf.X,-37,shelf.Z)),'seabed not transparent to canonical segment')
ck(not enc:ResolveZone(V.new(0,-14,142.5),'Freshwater'),'old broad AABB center not actual Shelf')
local bogus=actor(99,V.new(160,-14,20));bogus.ZoneId='SunlitShelf';enc:SetActors({bogus});ck(enc.Actors[99]and enc.Actors[99].ZoneId==nil,'stale zone attribute cannot invent habitat')
bogus.Pose=C.new(0,-12,0);enc:SetActors({bogus});eq(enc.Actors[99],nil,'dry actor excluded')
bogus.Pose=C.new(shelf);bogus.WaterType='Saltwater';enc:SetActors({bogus});eq(enc.Actors[99],nil,'water mismatch excluded')
enc:SetActors(actors)
-- Every accepted movement over five minutes certifies full swept body and
-- retained exact habitat. All fish & giant retain animated travel.
local began=os.clock();local movedSteps=0
for i=1,2000 do
 now+=.15;enc:Step()
 for id,e in pairs(enc.Entities)do
  local p=first[id];ck(p~=nil,'no new respawn/reroll in simulation');local z=assert(enc:ResolveZone(e.Position,e.WaterType));eq(z.Id,e.ZoneId,'full world shape on every actual movement')
  local r,h=enc:_bodyExtent(assert(Catalog.Get(e.SpeciesId)),e.SizeClass);local region=assert(W.RegionAt(p));ck(W.WaterSegment(p,e.Position,r,h,region.Id,z.Id),'actual moving complete body no clipping')
  if e.SpeciesId=='MIREMAW'then ck(enc:_bossPositionSafe(e.Position),'actual bounded underwater arena')end
  local d=(e.Position-p).Magnitude;travel[id]+=d;if d>0 then movedSteps+=1 end;first[id]=e.Position
 end
end
local minTravel=math.huge;for id,total in pairs(travel)do ck(total>8,'no stationary fish for five minutes: '..id);minTravel=math.min(minTravel,total) end
eq(count(enc.Entities),33);ck(checks.Sweep>10000 and checks.BossSweep>500 and checks.Boss==1,'real complete native callback path exercised')
print('Radial 300s actual ecology',movedSteps,'moving frames; minimum creature travel',minTravel,'studs; elapsed',os.clock()-began)
-- Native obstruction blocks *every* nonzero movement including small
-- displacement; no radial clamp/teleport when a real obstacle intervenes.
local any=enc:Get(enc.SpawnSlots.ShelfPebble01.EntityId);local before=any.Position;native=false;now+=.15;enc:Step();eq(any.Position,before,'native blocked whole movement');native=true
-- Lure true habitat and trip cooldown are revalidated at the radial seam.
local lurer=actor(1,a);enc:SetActors({lurer});local ok,l=enc:DeployLure(1,lurer,'PEBBLEFIN');ck(ok,l);eq(l.Position,a)
lurer.Pose=C.new(b);lurer.Position=b;enc:SetActors({lurer});eq(enc:LureFor(1,lurer),nil,'crossing actual habitat retires bait');ck(enc:LureReadyAt(1)>now,'no free cooldown reset');now+=45.1;local wrong,why=enc:DeployLure(1,lurer,'PEBBLEFIN');ck(not wrong and why=='LureHabitat','bait not allowed by stale box')
-- A real capture request uses the existing reach and owner authority, no
-- extra same-habitat restriction or target certificate. No durable reward.
local e=assert(enc:Spawn({SpeciesId='PEBBLEFIN',ZoneId='SunlitShelf',Center=a,Position=a,SizeClass='Standard'}));local at=actor(88,b);at.PlotGeneration=7;at.Pose=C.lookAt(b,a)
local vehicle={};function vehicle:GetState(uid)return uid==88 and at or nil end
function vehicle:GetPlotGeneration(uid,gen)return uid==88 and gen==1 and 7 or nil end
function vehicle:SetCaptureMode(uid,gen,on)if uid~=88 or gen~=1 then return false end;at.Phase=on and'Capture'or'Flight';return true end
local aquarium={};function aquarium:GetAdmission(uid)return uid==88 and {Generation=7}or nil end
function aquarium:GetOwnerState(uid)return uid==88 and {OwnerUserId=88,Generation=7,ActiveFrame='GUPPY-01',PodCount=0,PodCapacity=3}or nil end
local service=Capture.new({Now=function()return now end,Vehicle=vehicle,Encounter=enc,Aquarium=aquarium,ClearPath=function()return true end})
ck(service:Handle(88,{Action='Enter',TargetId=e.Id,SessionId=at.ExpeditionId,Sequence=1}),'actual same-water cross-ring Enter');eq(service:Snapshot(88).Phase,'AIM');ck(not e.Claim,'no premature claim');ck(service:Handle(88,{Action='Cancel',SessionId=at.ExpeditionId,Sequence=2}));eq(at.Phase,'Flight')
-- Authored event disks and effect depth are exact, not obsolete rectangles.
local eventService=Events.new({World=W,WorldId='radial',Now=function()return now end,GetActors=function()return {}end})
local sites=0
for kind,list in pairs(W.EventSites)do
 for _,s in ipairs(list)do
  sites+=1;local p=v(s.C);local region=assert(W.RegionAt(p));eq(region.WaterType,s.W);ck(W.RegionContainsDisk(region,p,s.R),'full actual event disk');local floor=assert(W.MaxFloorInDisk(p,s.R));ck(p.Y>=floor)
  local event={Center=p,Radius=s.R,RegionId=region.Id,WaterType=s.W,DepthMin=kind=='Stormfront'and -52 or -62,DepthMax=-3}
  for j=0,71 do local ang=j*math.pi/36;local horizontal=V.new(math.cos(ang),0,math.sin(ang))
   for _,fraction in ipairs({0,.25,.5,.75,.999})do local q=p+horizontal*s.R*fraction;ck(eventService:_inside(event,q),'whole certified event disk at authored signed depth')
    local below=V.new(q.X,W.FloorAt(q)-1,q.Z);ck(not eventService:_inside(event,below),'effect clipped against true floor')
   end
  end
  ck(not eventService:_inside(event,p+V.new(s.R+.1,0,0)),'outside genuine disk no current')
 end
end
eq(sites,9);eventService:Destroy()
-- Pending/claimed boss identity remains private; new trip arena uses fresh
-- ID. Legacy private lifecycle suite covers actual durable pending paths.
local old=giant.Id;local replacement=actor(6,apex+V.new(8,0,0),nil,'KRAKEN-04');replacement.ExpeditionId='sub6:trip:2'
local nextBoss=assert(enc:EnsureBoss(6,replacement,true));ck(nextBoss.Id~=old and enc:Get(old)==nil and nextBoss.BossProgress==0,'new trip gets fresh certified private boss')
ck(not enc:EnsureBoss(90,actor(90,V.new(580,-78.5,253),nil,'KRAKEN-04'),true),'old rectangular boss region outside actual ocean')
print('V12 exact radial ecology, swept native envelope, capture seam and event sites:',n,'checks',checks.Sweep,'ordinary sweeps',checks.BossSweep,'boss sweeps')
