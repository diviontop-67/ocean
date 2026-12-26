local R=require("../src/overhaul_world/AquariumExhibitRules")
local count=0
local function chk(x,m)count+=1;assert(x,m)end
local function v(x,y,z)return{X=x,Y=y,Z=z}end
local tanks={v(7.2,4.0,4.2),v(9.6,5.1,5.2),v(13.3,7.2,8.2)}
for _,tank in ipairs(tanks) do
 for _,body in ipairs({v(5,2,1.7),v(11,4,.8),v(7,5,2.8),v(3,3,3)}) do
  for _,size in ipairs({"Small","Standard","Large"}) do
   local fit=R.Fit(body,tank,"Pebblefin",size);chk(fit and fit.Scale>0,"real mesh scales safely")
   for t=0,50,.111 do
    local p=R.Sample(fit,t,2.1,1,false);chk(R.Contained(fit,p),"normal exhibit path physically fits glass")
   end
  end
 end
end
local apex=R.Fit(v(60,20.6,14),v(18.9,9.5,27.4),"MIREMAW","Apex")
chk(apex and apex.Boss and apex.Length>=20 and apex.Length<=24,"giant exhibit retains substantial silhouette")
for t=0,180,.05 do chk(R.Contained(apex,R.Sample(apex,t,0,0,false)),"Apex 60-stud master scaled safely into panorama") end
chk(R.Fit(v(0,2,2),v(4,4,4),"Pebblefin","Small")==nil,"unknown invalid source art rejected")
print("V12 exhibit fit: "..count.." checks passed")
