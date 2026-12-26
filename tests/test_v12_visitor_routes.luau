local R=require("../src/overhaul_world/VisitorRouteRules")
local c=0
local function chk(x,m) c+=1;assert(x,m) end
for _,near in ipairs({false,true}) do for _,mobile in ipairs({false,true}) do for n=-3,15 do
	local v=R.VisibleCount(n,mobile,near)
	chk(v>=0 and v<=(mobile and 6 or 8),"bounded visible visitor cap")
	if not near then chk(v==0,"distant aquarium receives no visitors") end
end end end
local function p(x,y,z) return {X=x,Y=y,Z=z} end
local route=R.Build({{Position=p(0,0,0)},{Position=p(3,0,0)},{Position=p(3,0,6),Inspect=true,Dwell=3,LookAt=p(5,0,6),InspectKey="TankStarterA",Species="Pebblefin"},{Position=p(3,0,0)},{Position=p(0,0,0)}},3)
chk(route.Duration==9,"continuous walk and 3-second meaningful inspect")
local a=R.Sample(route,.5);chk(a.Walking and math.abs(a.Position.X-1.5)<1e-5,"actual linear path progress")
local b=R.Sample(route,4.2);chk(b.Inspect and b.Species=="Pebblefin" and b.LookAt.X==5,"inspection is at actual occupied target")
local d=R.Sample(route,8.9);chk(d.Walking and d.Position.X<1,"walk returns through entrance route")
for t=0,route.Duration*10,.037 do
	local v=R.Sample(route,t);chk(v and v.Position.X>=0 and v.Position.X<=3 and v.Position.Z>=0 and v.Position.Z<=6,"loop stays physical route")
end
chk(R.VisibleCount(80,false,true)==8,"six plots do not multiply per-client cap")
chk(R.VisibleCount(80,true,true)==6,"mobile global cap")
chk(R.VisibleCount(0,false,true)==0,"no fake visitors if server rate zero")
print("V12 visitor routes: "..c.." checks passed")
