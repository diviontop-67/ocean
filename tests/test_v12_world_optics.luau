local O=require("../src/overhaul_world/WorldOpticsRules")
local n=0
local function chk(x,m)n+=1;assert(x,m)end
local function v(x,y,z)return{X=x,Y=y,Z=z}end
for a=0,360,5 do for h=3,90,3 do
 local A,H=math.rad(a),math.rad(h)
 local sun=v(math.cos(A)*math.cos(H),math.sin(H),math.sin(A)*math.cos(H))
 local d,e=O.RefractedSunDirection(sun)
 chk(d and d.Y<0 and e>0,"ray through water, no upward shafts")
 chk(math.abs(d.X*d.X+d.Y*d.Y+d.Z*d.Z-1)<1e-6,"normalized refraction")
 chk(math.abs(d.X+.75*sun.X)<1e-6 and math.abs(d.Z+.75*sun.Z)<1e-6,"physical stylized Snell ratio")
end end
chk(O.RefractedSunDirection(v(1,-1,0))==nil,"night rays disabled")
chk(O.RefractedSunDirection(v(0,0,0))==nil,"invalid direction safe")
for h=.1,1,.1 do
 local previous=1
 for d=0,145,.5 do
  local clear=O.LightTransmission(d,h,nil,0);local silt=O.LightTransmission(d,h,"SiltBloom",1);local storm=O.LightTransmission(d,h,"Stormfront",1)
  chk(clear<=previous+1e-8 and clear>=0 and clear<=1,"monotonic depth light attenuation")
  chk(silt<clear and storm<clear,"actual event attenuates shafts")
  chk(O.CausticTransmission(d,h,nil,0)<=clear,"caustics attenuate more than shafts")
  previous=clear
 end
end
chk(O.CausticTransmission(65,1,nil,0)==0,"deep no fake sunlight caustic wallpaper")
print("V12 optical depth and event polish: "..n.." checks passed")
