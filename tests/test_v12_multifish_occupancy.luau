--!nonstrict
-- Actual domain and measured source-model geometric evidence, not native QA.
local C=require('../src/aquarium/AquariumCatalog')
local P=require('../src/aquarium/AquariumProfile')
local R=require('../src/aquarium/AquariumRules')
local D=require('../src/aquarium/AquariumConstructionDomain')
local O=C.Occupancy
local Fit=require('../src/overhaul_world/AquariumExhibitRules')
local serde=require('@lune/serde')
local fs=require('@lune/fs')
local now=1700500010
local checks=0
local function ck(x,m)checks+=1;assert(x,m or tostring(checks))end
local function eq(a,b,m)ck(a==b,(m or '')..' got '..tostring(a)..' expected '..tostring(b))end
local function same(a,b)if type(a)~=type(b)then return false end;if type(a)~='table'then return a==b end;for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local function catch(p,species,size,count,hist)
 local ok,r=R.SecureSpecimen(p,species,size,p.ActiveFrame,count or 1,'Secure',now,hist,nil)
 ck(ok,tostring(r));ck(R.Unload(p,now,nil));return r.SpecimenId
end
local function place(p,id,tank)
 local ok,r=R.ApplyOwner(p,'Exhibit',{SpecimenId=id,TankId=tank},now)
 ck(ok,tostring(r));return r
end
local p=P.New(151,now)
local a=p.Aquarium
local ids={}
for i=1,9 do ids[i]=catch(p,'PEBBLEFIN','Small')end
place(p,ids[1],'TankStarterA')
eq(a.Tanks.TankStarterA.SpecimenId,ids[1]);eq(a.Tanks.TankStarterA.SpecimenIds,nil)
local single=R.Forecast(p,now,true)
for i=2,8 do place(p,ids[i],'TankStarterA')end
local plan=assert(O.Plan('TankStarterA',a.Tanks.TankStarterA,p.Specimens,C))
eq(plan.EntryCount,8);eq(plan.FishCount,8);eq(plan.UsedUnits,8);eq(plan.FreeUnits,0)
eq(a.Tanks.TankStarterA.SpecimenId,nil);eq(#a.Tanks.TankStarterA.SpecimenIds,8)
ck(P.Validate(p,p.OwnerUserId))
local before=P.Copy(p)
local ok,why=R.ApplyOwner(p,'Exhibit',{SpecimenId=ids[9],TankId='TankStarterA'},now)
ck(not ok);eq(why,'TankFull');ck(same(p,before),'rejected pure same-clock exhibit unchanged')
eq(a.XP,50,'same species XP once')
local forecast=R.Forecast(p,now,true);eq(forecast.AttractionPoints,single.AttractionPoints*8);ck(forecast.VisitorsPerMin<=C.Rooms.StarterHall.Flow)
local distributed=0;for _,amount in pairs(forecast.EstimatedCoinsPerMin)do distributed+=amount end
eq(distributed,forecast.CoinsPerMin)
local detached=P.Copy(p);ck(same(P.Reconcile(detached,p.OwnerUserId,now),detached))
local pub=R.PublicPlotView(p,now,now);local row=pub.Tanks.TankStarterA
eq(row.FishCount,8);eq(#row.Specimens,8);eq(row.Specimen,nil);for _,v in ipairs(row.Specimens)do eq(v.Id,nil);eq(v.EstimatedCoinsPerMin,nil)end
ck(R.ApplyOwner(p,'Feature',{SpecimenId=ids[1]},now))
a.Treats=2;ck(R.ApplyOwner(p,'UseTreat',{SpecimenId=ids[2]},now));eq(a.TreatUntil[ids[1]],nil);ck(a.TreatUntil[ids[2]]>now)
ck(R.ApplyOwner(p,'Store',{SpecimenId=ids[1]},now));eq(a.FeaturedSpecimenId,nil);eq(#a.Tanks.TankStarterA.SpecimenIds,7)
ck(a.TreatUntil[ids[2]]>now);place(p,ids[1],'TankStarterB');place(p,ids[9],'TankStarterA')
local sold=R.ApplyOwner(p,'Sell',{SpecimenId=ids[2],Confirm=true},now);ck(sold);eq(p.Specimens[ids[2]],nil);eq(a.TreatUntil[ids[2]],nil);eq(#a.Tanks.TankStarterA.SpecimenIds,7)
for i=3,8 do ck(R.ApplyOwner(p,'Store',{SpecimenId=ids[i]},now))end
eq(a.Tanks.TankStarterA.SpecimenId,ids[9]);eq(a.Tanks.TankStarterA.SpecimenIds,nil);ck(P.Validate(p,p.OwnerUserId))
-- Malformed persisted representations are rejected, never repaired by
-- dropping an independently caught specimen or adding fake assignments.
for _,mut in ipairs({
 function(t)t.SpecimenIds={ids[9],ids[1]}end,
 function(t)t.SpecimenId=nil;t.SpecimenIds={ids[9]}end,
 function(t)t.SpecimenId=nil;t.SpecimenIds={ids[9],ids[9]}end,
 function(t)t.SpecimenId=nil;t.SpecimenIds={ids[9],ids[1]}end,
 function(t)t.SpecimenId=nil;t.SpecimenIds={[1]=ids[9],[3]=ids[1]}end,
 function(t)t.SpecimenId=nil;t.SpecimenIds={ids[1],ids[9],Unknown=true}end,
 function(t)t.SpecimenId=nil;t.SpecimenIds={ids[1],ids[9]}end,
})do local q=P.Copy(p);mut(q.Aquarium.Tanks.TankStarterA);ck(not P.Validate(q,q.OwnerUserId))end
-- Mixed-school counts use actual individuals; legacy singular school over
-- new weighted allowance remains valid, but cannot add another specimen.
local q=P.New(152,now);q.Coins=10000;q.Tier=3;ck(R.ApplyOwner(q,'BuyFrame',{FrameId='TORTOISE-03'},now));ck(R.ApplyOwner(q,'SelectFrame',{FrameId='TORTOISE-03'},now));local school=catch(q,'PEBBLEFIN','Large',7)
place(q,school,'TankStarterA')
local sp=assert(O.Plan('TankStarterA',q.Aquarium.Tanks.TankStarterA,q.Specimens,C))
eq(sp.FishCount,7);eq(sp.UsedUnits,8);ck(sp.LegacySchoolOverflow);eq(q.Aquarium.Tanks.TankStarterA.SpecimenId,school);ck(P.Validate(q,152))
local small=catch(q,'PEBBLEFIN','Small')
local allowed,reason=O.CanAccept('TankStarterA',q.Aquarium.Tanks.TankStarterA,q.Specimens,q.Specimens[small],C)
ck(not allowed);eq(reason,'TankFull')
-- School is exactly one attraction contribution, not one per individual.
eq(R.Forecast(q,now,true).AttractionPoints,C.Species.PEBBLEFIN.Attraction+C.SizeAppeal.Large+1)
-- All old schema3/4 multi data survives construction migration; private
-- commissioned proof remains server-gated elsewhere; old rows unchanged.
local kit=D.new({PricingApprovalSHA256=D.SourceSHA256})
local legacy=P.Copy(before)
local upgraded,err=P.Reconcile(legacy,legacy.OwnerUserId,now,kit);ck(upgraded,tostring(err));eq(upgraded.SchemaVersion,4);ck(same(upgraded.Specimens,legacy.Specimens));ck(same(upgraded.Aquarium.Tanks,legacy.Aquarium.Tanks));ck(same(R.Forecast(upgraded,now,true),R.Forecast(legacy,now,true)));ck(same(P.Reconcile(upgraded,upgraded.OwnerUserId,now,kit),upgraded))
-- All tank types actual compatible matrix and disjoint physical cells.
local sizes={'Small','Standard','Large'}
local shapeRows={}
local function cellKey(c)return string.format('%.6f/%.6f/%.6f',c.X,c.Y,c.Z)end
local function cells(plan)
 local f=plan.FullWet
 for i,a in ipairs(plan.Fish)do
  local c=a.Cell
  for _,axis in ipairs({'X','Y','Z'})do ck(math.abs(c['Center'..axis])+c[axis]*.5<=f[axis]*.5+1e-7)end
  if not plan.LegacySingle then shapeRows[cellKey(c)]={Cell=c,Wet=f}end
  for j=i+1,#plan.Fish do local d=plan.Fish[j].Cell;local separate=false;for _,axis in ipairs({'X','Y','Z'})do if math.abs(c['Center'..axis]-d['Center'..axis])>=(c[axis]+d[axis])*.5-1e-7 then separate=true end end;ck(separate,'real exclusive cells')end
 end
end
for id,t in pairs(C.Tanks)do
 for _,water in ipairs(if t.SelectableWater then {'Freshwater','Saltwater'}else {t.WaterType})do
  for species in pairs(C.Species)do for _,size in ipairs(sizes)do
   local entries={};local expected=C.Compatible(species,size,id,water)
   for n=1,O.Capacity(id)+1 do
    entries[n]={SpeciesId=species,SizeClass=size,Count=1}
    local g,why=O.PlanEntries(id,water,entries,C)
    if not g then ck(not expected or n>1);ck(type(why)=='string');break end
    ck(expected);eq(g.FishCount,n);cells(g)
   end
  end end
 end
end
-- Entire source-measured 21 active ordinary + 87 future reserved visual
-- LODs tested against every real multi-cell shape above, no new species
-- activated. Sphere envelope includes actual source motion and center pad.
local data=serde.decode('json',fs.readFile('tests/fixtures/v12_multifish_actual_weighted_mesh_envelopes.json'))
ck(data.SourceOnly and not data.NativeStudioVerified and not data.NewSpeciesEnabled);eq(#data.Rows,108);eq(data.MotionSHA256,serde.hash('sha256',fs.readFile('src/subcapture/CreatureMotion.luau')))
local shapeCount,variantCases,minGap=0,0,math.huge
for _,v in ipairs(data.Rows)do
 local body={X=v.RestSize[1],Y=v.RestSize[2],Z=v.RestSize[3]}
 for _,r in pairs(shapeRows)do
  local lastLength=0
  for _,size in ipairs(sizes)do
   local fit=assert(Fit.CellFit(body,r.Wet,v.Species,size,r.Cell))
   ck(fit.Length>lastLength,'actual size classes remain visibly distinct within a cell');lastLength=fit.Length
   local h,vh=v.HorizontalRadius*fit.Scale,v.VerticalHalf*fit.Scale
   ck(fit.BoundHorizontal>=h-1e-8 and fit.BoundVertical>=vh-1e-8,'measured weighted envelope')
   local gap=math.min(fit.HalfX-fit.RadiusX-h,fit.HalfY-fit.RadiusY-vh,fit.HalfZ-fit.RadiusZ-h)
   ck(gap>=.099,'complete continuous geometric cell margin');minGap=math.min(minGap,gap);variantCases+=1
   for i=0,31 do local pose=Fit.Sample(fit,i*.71,1.34,3,i%2==0);ck(Fit.Contained(fit,pose))end
  end
 end
end
for _ in pairs(shapeRows)do shapeCount+=1 end
-- Actual expanded unified-only Apex source art, three continuous weighted
-- giant LODs, same one giant slot and unchanged old canonical visual fit.
local giantData=data.UnifiedExpandedApex
eq(giantData.NativeVerified,false);eq(#giantData.ContinuousGiantVariants,3)
local oldWet=O.Spec('TankApexA');local expanded=O.UnifiedWetSpec('TankApexA')
eq(oldWet.X,18.9);eq(oldWet.Y,9.5);eq(oldWet.Z,27.4)
eq(expanded.X,20);eq(expanded.Y,11);eq(expanded.Z,28.8);eq(expanded.Capacity,1);eq(O.WetOrigin('TankApexA').Y,13.17)
local one=assert(O.PlanEntries('TankApexA','Freshwater',{{SpeciesId='MIREMAW',SizeClass='Standard',Count=1}},C,true))
ck(one.LegacySingle and one.FullWet==expanded and one.FishCount==1)
ck(O.PlanEntries('TankApexA','Freshwater',{{SpeciesId='MIREMAW',SizeClass='Standard',Count=1},{SpeciesId='MIREMAW',SizeClass='Small',Count=1}},C,true)==nil)
local minApexGap=math.huge
for _,v in ipairs(giantData.ContinuousGiantVariants)do
 local body={X=v.RestSize[1],Y=v.RestSize[2],Z=v.RestSize[3]}
 local legacy=assert(Fit.Fit(body,oldWet,'MIREMAW','Standard'))
 local f=assert(Fit.Fit(body,expanded,'MIREMAW','Standard',true))
 ck(math.abs(legacy.Length-23.016)<.001 and math.abs(f.Length-24)<.001);eq(legacy.RadiusY,.33)
 ck(f.RadiusX>legacy.RadiusX and f.RadiusY>legacy.RadiusY and f.RadiusZ>legacy.RadiusZ)
 ck(Fit.Fit(body,oldWet,'MIREMAW','Standard',true)==nil,'legacy never opts in')
 local gap=math.min(f.HalfX-f.RadiusX-v.CertifiedYawSupportXZ[1]*f.Scale,f.HalfZ-f.RadiusZ-v.CertifiedYawSupportXZ[2]*f.Scale,f.HalfY-f.RadiusY-v.CertifiedVerticalHalf*f.Scale)
 ck(gap>.39,'expanded actual giant continuous source envelope');minApexGap=math.min(minApexGap,gap)
 for i=0,720 do ck(Fit.Contained(f,Fit.Sample(f,i*.13,.23,1,i%2==0)))end
end
print('V12 expanded unified-only Apex actual 3 LOD continuous minimum margin '..minApexGap..'; legacy exact, both single giant.')

-- Canonical bounded replicated roster refuses noncanonical strings and
-- cannot carry a durable private specimen ID.
local raw=assert(O.EncodeDisplay({{SpeciesId='PEBBLEFIN',SizeClass='Small',Count=2,SchoolSizes='2/0/0',Featured=true},{SpeciesId='DARTFIN',SizeClass='Large',Count=1,TreatEndsAt=now}}))
local decoded=assert(O.DecodeDisplay(raw));eq(#decoded,2);eq(decoded[1].SchoolSizes,'2/0/0');eq(decoded[2].TreatEndsAt,now);eq(decoded[1].Id,nil)
for _,bad in ipairs({raw..';',';'..raw,raw..'|private',raw:gsub('PEBBLEFIN','../outside'),raw:gsub('Small','tiny'),string.rep('x',2049)})do ck(O.DecodeDisplay(bad)==nil)end
print('V12 multi-fish actual occupancy/profile/weighted geometry: '..checks..' checks, '..shapeCount..' exclusive cell shapes, '..variantCases..' measured mesh fits, min full-body margin '..minGap)
