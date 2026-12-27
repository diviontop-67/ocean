local r=require('@lune/roblox')
local F=require('../src/overhaul_world/VisualFrustum');local V,V2,CF=r.Vector3,r.Vector2,r.CFrame
local n=0;local function check(ok,msg)n+=1;assert(ok,msg or tostring(n))end
local function diag(vertical,aspect)
 local tv=math.tan(math.rad(vertical)*.5)
 return math.deg(2*math.atan(tv*math.sqrt(1+aspect*aspect)))
end
local function cam(pose,vertical,fullAspect,safeAspect)
 return {CFrame=pose,ViewportSize=V2.new(800*safeAspect,800),FieldOfView=vertical,DiagonalFieldOfView=diag(vertical,fullAspect),FieldOfViewMode={Name='Vertical'},ProjectionType={Name='Perspective'},ViewStretch=1}
end
local c=cam(CF.new(),70,16/9,16/9);local v=F.Capture(c,false);check(v~=nil)
check(F.Capture(c,true)==nil);check(F.Capture(c,nil)==nil);check(F.Capture(nil,false)==nil)
for _,bad in ipairs({{'FieldOfViewMode',{Name='Diagonal'}},{'ProjectionType',{Name='Orthographic'}},{'ViewStretch',1.05},{'FieldOfView',0/0},{'DiagonalFieldOfView',1},{'ViewportSize',V2.new(0,100)},{'CFrame',CF.new(0/0,0,0)}})do
 local clone=table.clone(c);clone[bad[1]]=bad[2];check(F.Capture(clone,false)==nil,bad[1]);check(not F.DefinitelyOutside(nil,V.new(0,0,100),2))
end
check(not F.DefinitelyOutside(v,V.new(0,0,-100),1));check(F.DefinitelyOutside(v,V.new(0,0,100),1));check(not F.DefinitelyOutside(v,V.new(0,0,10),1));check(not F.DefinitelyOutside(v,V.new(0,0,100),100))
check(not F.DefinitelyOutside(v,V.new(0,0,100),-1));check(not F.DefinitelyOutside(v,V.new(0/0,0,100),1));check(not F.DefinitelyOutside({},V.new(0,0,100),1))
check(F.DefinitelyOutside(v,V.new(200,0,-50),2));check(F.DefinitelyOutside(v,V.new(-200,0,-50),2))
check(not F.CanSleep(v,V.new(-200,0,-50),2,V.new(200,0,-50),2), 'crossing through view')
check(F.CanSleep(v,V.new(200,0,-50),2,V.new(210,10,-40),3),'same separating plane')
check(not F.CanSleep(v,V.new(200,0,-50),2,nil,nil),'first render fail open');check(not F.CanSleep(v,V.new(200,0,-50),2,V.new(0,0,-50),2),'last rendered pose visible')
check(not F.CanSleep(v,V.new(200,0,-50),2,V.new(5,0,5),2),'old sphere near')
-- Verify known exact analytic frustum planes independently of helper padding.
-- Any returned outside sphere must be wholly outside one original plane.
local seed=137;local function rand()seed=(seed*16807)%2147483647;return seed/2147483647 end
local function outsideTrue(q,rad,tanX,tanY)
 local x,y,d=q.X,q.Y,-q.Z
 return d < -rad or math.abs(x)-tanX*d>rad*math.sqrt(1+tanX*tanX) or math.abs(y)-tanY*d>rad*math.sqrt(1+tanY*tanY)
end
local function inTrue(q,tanX,tanY)
 local d=-q.Z;return d>=0 and math.abs(q.X)<=d*tanX and math.abs(q.Y)<=d*tanY
end
local slept=0;local awake=0;local sleptSwept=0
-- Extreme true diagonal accepted but safe area badly mismatched: disable side
-- planes when angular padding would cross 90 degrees, never cap narrower.
local extreme=F.Capture(cam(CF.new(),120,84,5),false);assert(extreme)
check(not F.DefinitelyOutside(extreme,V.new(12000,0,-100),0));check(F.DefinitelyOutside(extreme,V.new(0,0,100),2))
for _,aspect in ipairs({.38,.75,1,1.333,1.777,2.4,3.9,6.5})do
 for _,vertical in ipairs({15,35,57,70,100,120})do
  for _,safeScale in ipairs({.73,1,1.2})do
   local pose=CF.new(24,-16,4)*CF.Angles(rand()*2,rand()*6,rand()*1.7)
   local full=cam(pose,vertical,aspect,aspect*safeScale)
   local vv=F.Capture(full,false)
   if not vv then continue end
   local ty=math.tan(math.rad(vertical)*.5);local tx=ty*aspect
   for j=1,180 do
    local q=V.new((rand()-.5)*420,(rand()-.5)*300,(rand()-.5)*400);local rr=rand()*42
    local p=pose:PointToWorldSpace(q)
    local outside=F.DefinitelyOutside(vv,p,rr)
    if outside then check(outsideTrue(q,rr,tx,ty),'native true unpadded sphere intersects');slept+=1 else awake+=1 end
    local q2=q+V.new((rand()-.5)*240,(rand()-.5)*240,(rand()-.5)*240);local rr2=rand()*35
    local p2=pose:PointToWorldSpace(q2)
    if F.CanSleep(vv,p,rr,p2,rr2)then
     sleptSwept+=1
     for k=0,16 do
      local t=k/16;local qc=q:Lerp(q2,t);local r0=rr+(rr2-rr)*t
      check(outsideTrue(qc,r0,tx,ty),'swept sphere reenters true frustum')
     end
    end
   end
   -- even with safe area narrower than fullscreen, an actual full-frame point
   -- at 99% right/left/top/bottom and giant sphere spanning the corner stays awake.
   for _,q in ipairs({V.new(80*tx*.99,0,-80),V.new(-80*tx*.99,0,-80),V.new(0,80*ty*.99,-80),V.new(0,-80*ty*.99,-80),V.new(80*tx*.99,80*ty*.99,-80)})do
    check(inTrue(q,tx,ty));check(not F.DefinitelyOutside(vv,pose:PointToWorldSpace(q),0));check(not F.DefinitelyOutside(vv,pose:PointToWorldSpace(q*1.03),30))
   end
  end
 end
end
check(slept>100 and awake>100 and sleptSwept>100)
print('V12 conservative cosmetic frustum',n,'assertions; point/sphere asleep',slept,'awake',awake,'swept sleep',sleptSwept,'no real frustum intersections')
