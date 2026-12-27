local R=require("../src/overhaul_world/WorldEventVisualRules")
local count=0
local function chk(x,m)count+=1;assert(x,m)end
local function v(x,y,z)return{X=x,Y=y,Z=z}end
local dto={WorldSessionId="S1",EventId="E1",Kind="Whirlpool",Phase="Warning",RegionId="StormglassBasin",WaterType="Freshwater",Center=v(346,-27,226),Radius=56,WarningAt=10,StartsAt=25,EndsAt=85,DepthMin=-62,DepthMax=-3,Direction=v(1,0,0),Revision=1}
chk(R.Validate(dto,"S1",0),"valid true event")
chk(not R.Validate(dto,"S2",0),"stale session rejected");chk(not R.Validate(dto,"S1",2),"older revision rejected")
chk(R.Phase(dto,15)=="Warning","warning only");chk(R.Phase(dto,28)=="Hidden","no speculative activation")
dto.Phase="Active";dto.Revision=2
for i=0,1000 do
 local t=25+i*.059
 local info=R.Sample(dto,t,v(346,-27,226),"StormglassBasin")
 chk(info.Visible and info.Inside and info.Intensity>0 and info.Intensity<=1,"bounded active real event")
 chk(R.Sample(dto,t,v(346,-27,226),"SaltglassReach").Visible==false,"region discrimination")
 chk(R.Sample(dto,t,v(346,-90,226),"StormglassBasin").Intensity==0,"under event depth unaffected")
 chk(R.Sample(dto,t,v(1000,-10,1000),"StormglassBasin").Visible==false,"distant visual asleep")
end
chk(R.Phase(dto,90)=="Hidden","stale active cannot resurrect")
dto.Phase="Ended";dto.FadeEndsAt=90;dto.Revision=3
chk(R.Validate(dto,"S1",2),"actual ended accepted");local phase,fade=R.Phase(dto,87.5)
chk(phase=="Ended" and math.abs(fade-.5)<.001,"visual fade")
chk(R.Budget(true).Motes<R.Budget(false).Motes,"mobile bounded effects")
-- GDD Stormfront surface weather is a separate local cosmetic strength,
-- never a change to the existing physical underwater current cylinder.
local storm={WorldSessionId="S1",EventId="Storm",Kind="Stormfront",Phase="Warning",RegionId="StormglassBasin",WaterType="Freshwater",
 Center=v(314,-16,116),Radius=88,WarningAt=100,StartsAt=115,EndsAt=190,DepthMin=-52,DepthMax=-3,Direction=v(1,0,0),Revision=4}
chk(R.Validate(storm,"S1",3),"real storm descriptor")
chk(R.SurfaceStorm(storm,99,v(314,6,116),"StormglassBasin")==0,"no prewarning weather")
local early=R.SurfaceStorm(storm,104,v(314,6,116),"StormglassBasin")
local late=R.SurfaceStorm(storm,114,v(314,6,116),"StormglassBasin")
chk(early>0 and late>early and late<.5,"approaching sky/rain ramps through actual Warning")
chk(R.SurfaceStorm(storm,118,v(314,6,116),"StormglassBasin")==0,"expired warning cannot invent active weather")
storm.Phase="Active";storm.Revision=5
local last=0
for t=115,119,.1 do
 local a=R.Sample(storm,t,v(314,6,116),"StormglassBasin")
 chk(a.Intensity==0 and not a.Inside and a.SurfaceStorm>=last and a.SurfaceStorm<=1,"surface strength independent of underwater physics")
 last=a.SurfaceStorm
end
chk(R.SurfaceStorm(storm,124,v(314,6,116),"StormglassBasin")>.99,"full actual storm center")
for _,t in ipairs({115,124,189})do
 local prior=1
 for d=0,120,2 do
  local level=R.SurfaceStorm(storm,t,v(314+d,6,116),"StormglassBasin")
  chk(level>=0 and level<=prior+1e-6,"bounded monotonic actual horizontal visual feather");prior=level
 end
 chk(R.SurfaceStorm(storm,t,v(314,6,116),"SaltglassReach")==0,"no other-region sky/rain")
 chk(R.Sample(storm,t,v(314,-16,116),"StormglassBasin").Intensity==1,"underwater physical active intensity unchanged")
end
chk(R.SurfaceStorm(storm,124,v(500,6,116),"StormglassBasin")==0,"outside weather footprint")
chk(R.SurfaceStorm(storm,191,v(314,6,116),"StormglassBasin")==0,"stale active no sky/rain")
storm.Phase="Ended";storm.FadeEndsAt=196;storm.Revision=6
chk(math.abs(R.SurfaceStorm(storm,193,v(314,6,116),"StormglassBasin")-.5)<.001,"actual ended sky fade")
chk(R.SurfaceStorm(storm,197,v(314,6,116),"StormglassBasin")==0,"event expiry restores local surface")
chk(R.Sample(dto,87.5,v(346,6,226),"StormglassBasin").SurfaceStorm==0,"Whirlpool never invokes storm weather")
-- Absolute epoch, deterministic rare pulse geometry, exact same accepted
-- descriptor. No event damage/authority is changed by this visual helper.
storm.Phase="Active";storm.StartsAt=1800000000;storm.WarningAt=storm.StartsAt-25;storm.EndsAt=storm.StartsAt+75
local visible=0
for i=0,7500 do
 local t=storm.StartsAt+i*.01;local point=v(314,6,116)
 local pulse=R.Lightning(storm,t,point,storm.RegionId,false)
 if pulse then
  visible+=1;local again=R.Lightning(storm,t,point,storm.RegionId,false)
  chk(pulse.X==again.X and pulse.Z==again.Z and pulse.TopY==again.TopY and pulse.Seed==again.Seed,"deterministic time/geometry")
  local d=math.sqrt((pulse.X-314)^2+(pulse.Z-116)^2)
  chk(d>=storm.Radius*.62-.001 and d<=storm.Radius*.84+.001 and pulse.Fade>=0 and pulse.Fade<=1 and pulse.TopY>pulse.BottomY,"bounded distant geometry")
  chk(not R.Lightning(storm,t,v(pulse.X,6,pulse.Z),storm.RegionId,false),"no near-observer strike")
  chk(not R.Lightning(storm,t,v(314,-6,116),storm.RegionId,false),"not underwater")
  chk(not R.Lightning(storm,t,point,"SaltglassReach",false),"never another region")
  chk(not R.Lightning(storm,t,point,storm.RegionId,true),"reduced motion off")
 end
end
chk(visible>100 and visible<400,"rare limited duty cycle")
chk(not R.Lightning(storm,storm.EndsAt,v(314,6,116),storm.RegionId,false),"no expired strike")
print("V12 environmental presentation: "..count.." checks passed")
