local M=require('../src/overhaul_world/HarborMotion')
local n=0
for key,c in pairs(M.Clips) do
 n+=1
 assert(c.First==0 and c.Duration==c.Last/c.FPS and c.Native=="Unverified")
 local last=-1
 for _,event in ipairs(c.Events) do assert(event[1]>last and event[1]<=c.Last);last=event[1] end
 local p,q={},{}
 for i=0,c.Last*2 do
  assert(M.sample(key,i/60,p,false))
  for field,v in pairs(p) do assert(v==v and math.abs(v)<(if field=="Offset" then 19 else 4),key) end
 end
 if c.Loop then
  M.sample(key,0,q,false)
  for k,v in pairs(q) do assert(math.abs(v-p[k])<1e-6,key) end
 end
 assert(M.sample(key,0,q,true) and next(q)==nil)
end
assert(n==26 and not M.new("R6"))
local s=M.new("R15")
assert(not M.play(s,"missing",0))
M.play(s,"start",0);M.step(s,.41);assert(s.Base=="walk")
M.play(s,"wave",1);M.play(s,"wave",1.1);assert(s.At==1)
assert(M.step(s,1.7).RightShoulder>1)
M.play(s,"point",2);M.step(s,4);assert(not s.Action and s.Base=="walk")
M.play(s,"stop",4);M.step(s,5);assert(tostring(s.Base)=="idle")
M.close(s);M.close(s);assert(not M.step(s,6) and not M.play(s,"idle",7))
local fx=M.effects(1)
local restores=0
local function restore()restores+=1 end
local function draw(_,p)assert(p.Alpha>=0 and p.Alpha<=1)end
assert(fx.play(1,"shop",0,draw,restore,false,true))
assert(not fx.play(2,"arrival",0,draw,restore,false))
fx.tick(.1);fx.tick(.21);fx.clear();assert(restores==1)
assert(not fx.play(2,"focus",0,draw,restore,true))
assert(fx.play(1,"arrival",0,draw,restore,false))
fx.clear();fx.clear();assert(restores==2)
print(n,"motion sources sampled at 60 Hz")
