-- Exact source terrain parity on authored map under movement. This counts
-- work calls only; never claims native frame rate, draw count or performance.
local R=require('../src/overhaul_ui/OverhaulUIMiniMapRules')
local World=require('../src/overhaul_world/WorldConfig')
local function wrap(version)
 local cfg=table.clone(World);cfg.Version=version
 local counter={Calls=0}
 cfg.FootprintIntervals=function(a,b)counter.Calls+=1;return World.FootprintIntervals(a,b)end
 return cfg,counter
end
local memoCfg,memoCounter=wrap(World.Version)
local rawCfg,rawCounter=wrap(nil)
local memo=assert(R.Geography(memoCfg));local raw=assert(R.Geography(rawCfg))
local checks=0;local function ck(ok,msg)checks+=1;assert(ok,msg or tostring(checks))end
local function equal(a,b)
 ck(#a==#b,'same exact shape count')
 for i,row in ipairs(a)do
  for k,v in pairs(row)do ck(v==b[i][k],'same authored terrain position, size and type')end
  for k,v in pairs(b[i])do ck(v==row[k],'no omitted terrain property')end
 end
end
-- Many actual horizontally changing 2-stud centers, plus different vertical
-- cuts, repeated coastal boundaries and all source sample classes.
local horizontal=0
for _,z in ipairs({-230,-100,0,115,300})do
 for x=-300,300,10 do
  local c={X=x,Y=-12,Z=z};equal(R.Spans(memo,c,R.Range),R.Spans(raw,c,R.Range));horizontal+=1
 end
end
local first,second=memoCounter.Calls,rawCounter.Calls
ck(first<second*.25,'at least 75% fewer exact repeated Z footprint calls')
-- Force bounded FIFO churn with varied vertical centers; revisit earlier
-- coordinates. No loss of precision, no stale geometry, no row truncation.
for z=-340,550,26 do local c={X=195,Y=-12,Z=z};equal(R.Spans(memo,c,R.Range),R.Spans(raw,c,R.Range))end
local c={X=0,Y=-15,Z=0};equal(R.Spans(memo,c,R.Range),R.Spans(raw,c,R.Range))
local before=memoCounter.Calls
memoCfg.Version+=1;local changed=R.Geography(memoCfg);ck(changed~=memo,'authored version replaces cached geometry')
equal(R.Spans(changed,c,R.Range),R.Spans(raw,c,R.Range));ck(memoCounter.Calls>before,'new authored version performs fresh exact footprint reads')
print('Minimap band memo exact terrain parity',checks,'assertions',horizontal,'horizontal centers',first,'vs',second,'footprint calls; native FPS not measured')
