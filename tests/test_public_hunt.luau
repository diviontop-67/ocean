local R=require('../src/overhaul_ui/OverhaulUICollectionViewRules')
local rows={{TankId='A',DisplayIndex=1,SpeciesId='PEBBLEFIN'},{TankId='B',DisplayIndex=1,SpeciesId='PEBBLEFIN'}}
for i=1,6 do
 local p={Occupied=true,OwnerUserId=i,Generation=2,PlotId='Plot0'..i}
 local h,item=R.hunt(p,rows)
 assert(item==rows[1] and R.hunt(p,rows,h)==h)
 local _,second=R.hunt(p,rows,h,true);assert(second==rows[2])
 assert(not R.hunt(p,{rows[1]},h))
 p.OwnerUserId=if i==1 then 2 else 1
 assert(R.hunt(p,rows,h)~=h)
 p.Occupied=false;assert(not R.hunt(p,rows,h))
end
