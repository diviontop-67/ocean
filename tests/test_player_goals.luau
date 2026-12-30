local U=require('../src/overhaul_ui/OverhaulUIModel')
local C=require('../src/aquarium/AquariumCatalog')
local m=U.new(7);m.Catalog=C;m:setSession('one')
local p={OwnerUserId=7,Generation=1,Revision=1,PlotId='Plot01',FishIndex={PEBBLEFIN={BestSize='Small',Count=1}},Specimens={},Aquarium={Tanks={}}}
assert(m:profile(p) and m:track('Record','PEBBLEFIN') and not m.Goal.Done)
p.FishIndex.PEBBLEFIN.BestSize='Large';p.Revision+=1
assert(m:profile(p) and m.Goal.Done and not m:track('Record','PEBBLEFIN'))
assert(m:track('Display','PEBBLEFIN') and not m.Goal.Done)
p.Specimens.x={SpeciesId='PEBBLEFIN',Location='Exhibited',TankId='TankStarterA'}
assert(m:profile(p) and not m.Goal.Done)
p.Aquarium.Tanks.TankStarterA={SpecimenId='x'}
assert(m:profile(p) and m.Goal.Done)
p.Specimens.x=nil;assert(m:profile(p) and not m.Goal.Done)
local new=table.clone(p);new.Generation=2
assert(m:profile(new) and not m.Goal)
assert(m:track('Display','PEBBLEFIN'));m:setSession('two');assert(not m.Goal)
