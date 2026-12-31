-- Actual canonical aquarium data with isolated collection-data presentation.
-- Source-only work counts, no held controls, account, native UI/FPS claim.
local fs=require('@lune/fs');local luau=require('@lune/luau')
local C=require('../src/aquarium/AquariumCatalog');local Creature=require('../src/subcapture/CreatureCatalog')
local stats={Sorts=0,Hist=0,Fits=0}
local tableEnv=table.clone(table)
tableEnv.sort=function(rows,cmp)stats.Sorts+=1;return table.sort(rows,cmp)end
local modules={OverhaulUITheme={Colors={}},OverhaulUIModel={exactNumber=tostring},OverhaulUICollectionViewRules={},CreatureCatalog=Creature}
local names={};for k in pairs(modules)do names[k]=k end
local V=luau.load(fs.readFile('src/overhaul_ui/OverhaulUICollectionViews.luau'),{environment={table=tableEnv,script={Parent=names},require=function(k)return assert(modules[k],k)end,
 game={GetService=function()return {WaitForChild=function(_,name)return if name=='SubcaptureShared'then {WaitForChild=function(_,key)return key end}else name end}end}}})()
local cat=table.clone(C);cat.Occupancy=table.clone(C.Occupancy)
cat.SchoolHistogram=function(...)stats.Hist+=1;return C.SchoolHistogram(...)end
cat.Occupancy.CanAccept=function(...)stats.Fits+=1;return C.Occupancy.CanAccept(...)end
local n=0;local function ck(v,m)n+=1;assert(v,m or tostring(n))end
local order=table.clone(Creature.Order);table.insert(order,'ZEBRAANGELFISH');table.insert(order,'MIREMAW')
local rank={};for i,id in ipairs(order)do rank[id]=i end
local function less(a,b)
 if a.Location~=b.Location then return a.Location<b.Location end
 if a.SpeciesId~=b.SpeciesId then
  local x,y=rank[a.SpeciesId] or 99,rank[b.SpeciesId] or 99
  return if x==y then a.SpeciesId<b.SpeciesId else x<y
 end
 local function time(v)return if type(v)=='number'and v==v and math.abs(v)<=1e12 then v else -math.huge end
 local x,y=time(a.CapturedAt),time(b.CapturedAt)
 return if x==y then a.Id<b.Id else x>y
end
local function equal(a,b)
 ck(#a==#b,'exact row count parity')
 for i,row in ipairs(a)do
  local other=b[i];ck(row.Id==other.Id and row.Location==other.Location and row.SpeciesId==other.SpeciesId and row.SaleCoins==other.SaleCoins and row.MassKg==other.MassKg and row.Favourite==other.Favourite)
  for k,v in pairs(row.Histogram)do ck(v==other.Histogram[k])end
 end
end
local function sorted(rows)local out=table.clone(rows);table.sort(out,less);return out end
local function specimen(id,sp,loc,size,count,at)
 return {Id=id,SpeciesId=sp,Location=loc,SizeClass=size,Count=count,CapturedAt=at,SaleCoins=53,MassKg=2,Quality='Secure',Sellable=true}
end
local p={Specimens={}}
for i=1,600 do
 local id=string.format('fish_%04d',i)
 local location=({'Stored','Exhibited','Pod','CrashEscrow'})[i%4+1]
 p.Specimens[id]=specimen(id,Creature.Order[i%#Creature.Order+1],location,if i%3==0 then 'Small'else'Standard',1,(i*17)%601)
end
local first=V.specimenRows(p,cat);ck(#first==600);equal(first,sorted(first))
local before=stats.Sorts
for _=1,40 do local rows=V.specimenRows(p,cat);equal(rows,first)end
local repeated=stats.Sorts-before
print('Actual stable full collection order',repeated,'table.sort calls for 40 repeated 600-row renders')
ck(repeated==0,'same verified current sort order should not sort again')
local id=first[1].Id;p.Specimens[id].SaleCoins=241;p.Specimens[id].Favourite=true
local fresh=V.specimenRows(p,cat);ck(fresh[1].Id==id and fresh[1].SaleCoins==241 and fresh[1].Favourite,'nonorder sale/favourite data always freshly projected')
fresh[1].SaleCoins=9;ck(V.specimenRows(p,cat)[1].SaleCoins==241,'display mutations cannot alter authoritative source or later rows')
p.Specimens[id].Location='Pod';p.Specimens[id].CapturedAt=999999
local changed=V.specimenRows(p,cat);equal(changed,sorted(changed))
p.Specimens[id].SpeciesId=Creature.Order[1];p.Specimens[id].Location='Stored';p.Specimens[id].CapturedAt=999999
changed=V.specimenRows(p,cat);equal(changed,sorted(changed))
p.Specimens[id].CapturedAt=0/0;equal(V.specimenRows(p,cat),sorted(V.specimenRows(p,cat)))
p.Specimens[id].CapturedAt=math.huge;equal(V.specimenRows(p,cat),sorted(V.specimenRows(p,cat)))
p.Specimens[id].SizeClass='Invalid';local invalid=V.specimenRows(p,cat);ck(#invalid==599);equal(invalid,sorted(invalid))
p.Specimens[id]=specimen(id,Creature.Order[1],'Stored','Small',1,1)
local whole=V.specimenRows(p,cat);local expected={}
for _,r in ipairs(whole)do if r.Location=='Stored'then expected[#expected+1]=r end end
local hist=stats.Hist;local stored=V.specimenRows(p,cat,{Location='Stored'});equal(stored,expected)
ck(stats.Hist-hist==#stored,'location prefilter skips normalization of unrelated rows')
local selectedIds={};for i=1,3 do selectedIds[stored[i].Id]=true end
hist=stats.Hist;local trip=V.tripRows(p,cat,selectedIds);equal(trip,{stored[1],stored[2],stored[3]})
ck(stats.Hist-hist==3,'trip inventory normalizes only current receipt rows')
local other={Specimens={unique=specimen('unique',Creature.Order[1],'Stored','Small',1,4)}}
local otherRows=V.specimenRows(other,cat);ck(#otherRows==1 and otherRows[1].Id=='unique','cache must not import prior collection IDs');equal(V.specimenRows(p,cat),whole)

-- Reference original trial packing, using the same actual canonical domain.
local function reference(q)
 local out={Count=0,Species=0,Capacity=0};local seen={};local byId={};local rows=V.specimenRows(q,cat)
 for _,row in ipairs(rows)do byId[row.Id]=row end
 for tankId,tank in pairs(q.Aquarium.Tanks)do
  local plan=cat.Occupancy.Plan(tankId,tank,q.Specimens,cat)
  if plan then
   out.Capacity+=plan.Capacity
   for _,key in ipairs(cat.Occupancy.ReadIds(tank)or {})do
    local r=byId[key]
    if r and r.Location=='Exhibited'and r.TankId==tankId then
     out.Count+=r.Count;if not seen[r.SpeciesId]then seen[r.SpeciesId]=true;out.Species+=1 end
     if key==q.Aquarium.FeaturedSpecimenId then out.Feature=r end
    end
   end
  end
 end
 out.Theme=out.Species>=3
 if not out.Theme and out.Capacity>=3 then
  local trials={};local possible=out.Species
  for _,entry in ipairs(rows)do
   if entry.Location~='Stored'or seen[entry.SpeciesId]then continue end
   for tankId,tank in pairs(q.Aquarium.Tanks)do
    local trial=trials[tankId]or table.clone(tank)
    if cat.Occupancy.CanAccept(tankId,trial,q.Specimens,q.Specimens[entry.Id],cat)then
     local ids=cat.Occupancy.ReadIds(trial);table.insert(ids,entry.Id)
     if cat.Occupancy.WriteIds(trial,ids)then trials[tankId]=trial;seen[entry.SpeciesId]=true;possible+=1;break end
    end
   end
   if possible>=3 then out.Theme=true;break end
  end
 end
 return out
end
local function parity(q)
 local oldCount=stats.Fits;local expect=reference(q);local beforeFits=stats.Fits
 local actual=V.showcase(q,cat)
 ck(actual.Count==expect.Count and actual.Species==expect.Species and actual.Capacity==expect.Capacity and actual.Theme==expect.Theme)
 ck((actual.Feature and actual.Feature.Id)==(expect.Feature and expect.Feature.Id))
 return beforeFits-oldCount,stats.Fits-beforeFits,actual
end
local full={Specimens={},Aquarium={Tanks={TankStarterA={WaterType='Freshwater',SpecimenId='display'}},FeaturedSpecimenId='display'}}
full.Specimens.display=specimen('display','PEBBLEFIN','Exhibited','Standard',7,100);full.Specimens.display.TankId='TankStarterA'
ck(cat.Occupancy.Plan('TankStarterA',full.Aquarium.Tanks.TankStarterA,full.Specimens,cat)~=nil)
for i=1,300 do local key='stored_'..i;full.Specimens[key]=specimen(key,Creature.Order[2+i%5],'Stored','Small',2,i)end
local old,new,actual=parity(full)
print('Canonical full-tank repeated shape trial queries',old,'->',new)
ck(old>=300 and new<=5 and not actual.Theme,'identical rejected shapes at unchanged local trial do not repeat packing')
for seed=1,48 do
 local q={Specimens={},Aquarium={Tanks={TankStarterA={WaterType='Freshwater'},TankBrineA={WaterType='Saltwater'}}}}
 for i=1,35 do
  local key=string.format('shape_%02d_%02d',seed,i);q.Specimens[key]=specimen(key,Creature.Order[(i+seed)%#Creature.Order+1],'Stored',if i%3==0 then 'Small'elseif i%3==1 then 'Standard'else'Large',i%4+1,i*seed)
 end
 parity(q)
end
print('PASS exact collection order, filters, local trial memo',n,'checks; no stale owner data or actual FPS claim')
